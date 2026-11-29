class_name SettingsMenu
extends Control
## Settings screen: bus volumes, fullscreen, screen shake and key bindings.
##
## One scene, reused by the main menu and the pause menu. Rows are generated
## from Settings.BUSES and Settings.REMAPPABLE_ACTIONS, so a new bus or action
## appears here without editing this scene.

signal closed

const _LISTENING_TEXT := "Press a key..."

var _listening_action: StringName = &""
var _volume_sliders: Dictionary[StringName, HSlider] = {}
var _binding_buttons: Dictionary[StringName, Button] = {}

@onready var _volume_rows: GridContainer = %VolumeRows
@onready var _fullscreen_toggle: CheckButton = %FullscreenToggle
@onready var _shake_slider: HSlider = %ShakeSlider
@onready var _binding_rows: GridContainer = %BindingRows
@onready var _reset_button: Button = %ResetButton
@onready var _back_button: Button = %BackButton


func _ready() -> void:
	# Reachable from the pause menu, where the tree is paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_volume_rows()
	_build_binding_rows()
	_fullscreen_toggle.toggled.connect(Settings.set_fullscreen)
	_shake_slider.value_changed.connect(Settings.set_screen_shake)
	_reset_button.pressed.connect(_on_reset_pressed)
	_back_button.pressed.connect(close)
	Settings.bindings_changed.connect(_refresh_bindings)
	UiKit.wire_feedback(self)
	hide()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if _listening_action != &"":
		_capture_binding(event)
	elif event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		EventBus.ui_feedback.emit(&"back")
		close()


func open() -> void:
	_sync_from_settings()
	show()
	_back_button.grab_focus()


## Hides the screen and writes the settings file.
func close() -> void:
	if not visible:
		return
	_stop_listening()
	Settings.save_settings()
	hide()
	closed.emit()


func is_listening() -> bool:
	return _listening_action != &""


## Starts waiting for the next key or mouse button to bind to [param action].
func start_listening(action: StringName) -> void:
	_stop_listening()
	_listening_action = action
	_binding_buttons[action].text = _LISTENING_TEXT


func _capture_binding(event: InputEvent) -> void:
	var is_key := event is InputEventKey and event.is_pressed() and not event.is_echo()
	var is_click := event is InputEventMouseButton and event.is_pressed() \
			and (event as InputEventMouseButton).button_index not in [
				MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN,
				MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]
	if not is_key and not is_click:
		return
	# Swallow the event either way so it cannot also press a button underneath.
	get_viewport().set_input_as_handled()
	if is_key and (event as InputEventKey).physical_keycode == KEY_ESCAPE:
		_stop_listening()
		return
	var action := _listening_action
	_listening_action = &""
	Settings.rebind_action(action, event)
	_refresh_bindings()


func _stop_listening() -> void:
	_listening_action = &""
	_refresh_bindings()


func _build_volume_rows() -> void:
	for bus in Settings.BUSES:
		var label := Label.new()
		label.text = String(bus)
		_volume_rows.add_child(label)
		var slider := HSlider.new()
		slider.min_value = 0.0
		slider.max_value = 1.0
		slider.step = 0.05
		slider.custom_minimum_size = Vector2(300.0, 0.0)
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.value_changed.connect(_on_volume_changed.bind(bus))
		_volume_rows.add_child(slider)
		_volume_sliders[bus] = slider


func _build_binding_rows() -> void:
	for action in Settings.REMAPPABLE_ACTIONS:
		var label := Label.new()
		label.text = String(action).capitalize()
		_binding_rows.add_child(label)
		var button := Button.new()
		button.custom_minimum_size = Vector2(150.0, 0.0)
		button.pressed.connect(start_listening.bind(action))
		_binding_rows.add_child(button)
		_binding_buttons[action] = button
	_refresh_bindings()


func _sync_from_settings() -> void:
	for bus in Settings.BUSES:
		# set_value_no_signal: showing the stored value is not a user edit.
		_volume_sliders[bus].set_value_no_signal(Settings.get_volume(bus))
	_fullscreen_toggle.set_pressed_no_signal(Settings.fullscreen)
	_shake_slider.set_value_no_signal(Settings.screen_shake)
	_refresh_bindings()


func _refresh_bindings() -> void:
	for action: StringName in _binding_buttons:
		if action != _listening_action:
			_binding_buttons[action].text = Settings.get_binding_text(action)


func _on_volume_changed(value: float, bus: StringName) -> void:
	Settings.set_volume(bus, value)
	# Audible confirmation of the new level while dragging.
	if bus != &"Music":
		EventBus.ui_feedback.emit(&"click")


func _on_reset_pressed() -> void:
	Settings.reset_to_defaults()
	_sync_from_settings()
