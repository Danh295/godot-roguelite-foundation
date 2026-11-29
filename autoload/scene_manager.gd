extends CanvasLayer
## Scene changes and in-scene swaps behind a shader wipe.
##
## Two entry points share one transition:
## - [method change_scene] swaps the whole scene (menu <-> game).
## - [method transition] runs any callable while the screen is covered
##   (the game uses it to swap levels without leaving its scene).

signal transition_started
## Emitted while the screen is fully covered, after the midpoint action ran.
signal transition_midpoint
signal transition_finished

const TRANSITION_SHADER: Shader = preload("res://shaders/transition.gdshader")

## Seconds for each half of the wipe. Set to 0 for instant swaps (tests).
var fade_duration: float = 0.3
var is_transitioning: bool = false

var _overlay: ColorRect
var _material: ShaderMaterial


func _ready() -> void:
	layer = 100
	# Transitions are started from pause and upgrade screens, so keep running.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_material = ShaderMaterial.new()
	_material.shader = TRANSITION_SHADER
	_overlay = ColorRect.new()
	_overlay.name = "Overlay"
	_overlay.material = _material
	_material.set_shader_parameter(&"progress", 0.0)
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_overlay)
	_overlay.resized.connect(_update_aspect)
	_update_aspect()


## Replaces the current scene with the one at [param path].
func change_scene(path: String) -> bool:
	return await transition(func() -> void:
		var error := get_tree().change_scene_to_file(path)
		if error != OK:
			push_error("SceneManager: could not change scene to '%s' (error %d)" % [path, error])
	)


## Covers the screen, runs [param midpoint_action], then uncovers.
## Returns false, without running the action, if a transition is already in
## progress (so double clicks are harmless). Callers that change state around
## a transition should check [member is_transitioning] first.
func transition(midpoint_action: Callable) -> bool:
	if is_transitioning:
		return false
	is_transitioning = true
	# Swallow clicks so nothing underneath can be pressed mid-swap.
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	transition_started.emit()
	await _animate_to(1.0)
	await midpoint_action.call()
	# change_scene_to_file() is deferred; give the new scene a frame to exist.
	await get_tree().process_frame
	transition_midpoint.emit()
	await _animate_to(0.0)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	is_transitioning = false
	transition_finished.emit()
	return true


func _animate_to(target: float) -> void:
	if fade_duration <= 0.0:
		_material.set_shader_parameter(&"progress", target)
		return
	var tween := create_tween()
	# Hit-stop or pause must never stall a transition halfway.
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
	# tween_method, not tween_property("shader_parameter/..."): the property
	# path only exists once the renderer has compiled the shader, which never
	# happens headless.
	var from: float = _material.get_shader_parameter(&"progress")
	tween.tween_method(_set_progress, from, target, fade_duration) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tween.finished


func _set_progress(value: float) -> void:
	_material.set_shader_parameter(&"progress", value)


func _update_aspect() -> void:
	if _overlay.size.y > 0.0:
		_material.set_shader_parameter(&"aspect", _overlay.size.x / _overlay.size.y)
