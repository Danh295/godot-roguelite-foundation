class_name ExitPortal
extends Area2D
## The way out of a level. Locked until the level says otherwise; once
## unlocked the player stands in it and presses "interact".
##
## Requiring a key press (rather than leaving on touch) lets the player
## finish collecting loot before moving on.

signal entered

@export var locked_color: Color = Color(0.45, 0.45, 0.5)
@export var open_color: Color = Color(0.35, 1.0, 0.6)

var locked: bool = true

var _player_inside: bool = false

@onready var _swirl: ColorRect = $Swirl
@onready var _prompt: Label = $Prompt


func _ready() -> void:
	collision_layer = 0
	collision_mask = Layers.PLAYER_BODY
	body_entered.connect(func(_body: Node2D) -> void: _set_player_inside(true))
	body_exited.connect(func(_body: Node2D) -> void: _set_player_inside(false))
	Settings.bindings_changed.connect(_refresh)
	# Each portal needs its own material: the shared one would open them all.
	_swirl.material = _swirl.material.duplicate()
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"interact"):
		try_enter()


func set_locked(value: bool) -> void:
	var was_locked := locked
	locked = value
	if not is_node_ready():
		return
	_refresh()
	if was_locked and not locked:
		# Pop when it opens so the player's eye is drawn to the way out.
		_swirl.pivot_offset = _swirl.size * 0.5
		_swirl.scale = Vector2.ONE * 1.6
		create_tween().tween_property(_swirl, "scale", Vector2.ONE, 0.45) \
			.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


## Uses the portal if it is open and the player is standing in it. Public so
## bots and tests can use it without synthesising input. Returns success.
func try_enter() -> bool:
	if locked or not _player_inside:
		return false
	entered.emit()
	return true


func is_player_inside() -> bool:
	return _player_inside


func _set_player_inside(value: bool) -> void:
	_player_inside = value
	_refresh()


func _refresh() -> void:
	var shader_material := _swirl.material as ShaderMaterial
	shader_material.set_shader_parameter(&"open", 0.0 if locked else 1.0)
	shader_material.set_shader_parameter(&"color", locked_color if locked else open_color)
	_prompt.visible = _player_inside
	_prompt.text = "Defeat all enemies" if locked else "[%s] Descend" % Settings.get_binding_text(&"interact")
