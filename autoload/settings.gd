extends Node
## Persistent user settings: bus volumes, display, accessibility, key bindings.
##
## Defaults for bindings live in project.godot (so they show in the editor's
## Input Map); this service stores only the user's overrides in a ConfigFile.

signal changed(key: StringName)
signal bindings_changed

## Actions offered in the keybinding screen, in display order. Adding an action
## here is all that is needed for it to become rebindable and persisted.
const REMAPPABLE_ACTIONS: Array[StringName] = [
	&"move_up", &"move_down", &"move_left", &"move_right",
	&"shoot", &"dash", &"interact", &"pause",
]
const BUSES: Array[StringName] = [&"Master", &"Music", &"SFX"]
const DEFAULT_VOLUMES: Dictionary[StringName, float] = {&"Master": 0.8, &"Music": 0.6, &"SFX": 0.9}

const _SECTION_AUDIO := "audio"
const _SECTION_DISPLAY := "display"
const _SECTION_GAMEPLAY := "gameplay"
const _SECTION_BINDINGS := "bindings"
const _MOUSE_BUTTON_NAMES: Dictionary[int, String] = {
	MOUSE_BUTTON_LEFT: "Mouse Left",
	MOUSE_BUTTON_RIGHT: "Mouse Right",
	MOUSE_BUTTON_MIDDLE: "Mouse Middle",
	MOUSE_BUTTON_XBUTTON1: "Mouse 4",
	MOUSE_BUTTON_XBUTTON2: "Mouse 5",
}

## Overridable so tests never touch the real settings file.
var settings_path: String = "user://settings.cfg"

var fullscreen: bool = false
## Multiplier for screen shake (0 disables it). An accessibility option.
var screen_shake: float = 1.0

var _volumes: Dictionary[StringName, float] = {}


func _ready() -> void:
	load_settings()


# --- Audio -----------------------------------------------------------------

## [param linear] is 0..1. Values near zero mute the bus instead of asking for
## -inf dB, which some audio drivers handle poorly.
func set_volume(bus: StringName, linear: float) -> void:
	_volumes[bus] = clampf(linear, 0.0, 1.0)
	_apply_volume(bus)
	changed.emit(bus)


func get_volume(bus: StringName) -> float:
	return _volumes.get(bus, DEFAULT_VOLUMES.get(bus, 1.0))


# --- Display / gameplay ----------------------------------------------------

func set_fullscreen(enabled: bool) -> void:
	fullscreen = enabled
	_apply_fullscreen()
	changed.emit(&"fullscreen")


func set_screen_shake(amount: float) -> void:
	screen_shake = clampf(amount, 0.0, 1.0)
	changed.emit(&"screen_shake")


# --- Key bindings ----------------------------------------------------------

## Binds [param event] to [param action], replacing its keyboard/mouse events.
## Gamepad events are left alone so remapping keys never breaks a controller.
## If another remappable action already used the same input it loses it, which
## avoids two actions silently sharing a key.
func rebind_action(action: StringName, event: InputEvent) -> void:
	var clean := _sanitize_event(event)
	if clean == null or not InputMap.has_action(action):
		return
	for other in REMAPPABLE_ACTIONS:
		if other == action:
			continue
		for existing in InputMap.action_get_events(other):
			if _is_rebindable(existing) and existing.is_match(clean):
				InputMap.action_erase_event(other, existing)
	_erase_rebindable_events(action)
	InputMap.action_add_event(action, clean)
	bindings_changed.emit()


func reset_bindings() -> void:
	InputMap.load_from_project_settings()
	bindings_changed.emit()


## Human-readable name of the first keyboard/mouse binding of [param action].
func get_binding_text(action: StringName) -> String:
	if not InputMap.has_action(action):
		return "?"
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			var key := event as InputEventKey
			if key.physical_keycode != KEY_NONE:
				return OS.get_keycode_string(key.physical_keycode)
			return OS.get_keycode_string(key.keycode)
		if event is InputEventMouseButton:
			var index := (event as InputEventMouseButton).button_index
			return _MOUSE_BUTTON_NAMES.get(index, "Mouse %d" % index)
	return "Unbound"


# --- Persistence -----------------------------------------------------------

func save_settings() -> Error:
	var config := ConfigFile.new()
	for bus in BUSES:
		config.set_value(_SECTION_AUDIO, bus, get_volume(bus))
	config.set_value(_SECTION_DISPLAY, "fullscreen", fullscreen)
	config.set_value(_SECTION_GAMEPLAY, "screen_shake", screen_shake)
	for action in REMAPPABLE_ACTIONS:
		var serialized: Array[Dictionary] = []
		for event in InputMap.action_get_events(action):
			if _is_rebindable(event):
				serialized.append(_event_to_dict(event))
		config.set_value(_SECTION_BINDINGS, action, serialized)
	var error := config.save(settings_path)
	if error != OK:
		push_error("Settings: could not write '%s' (error %d)" % [settings_path, error])
	return error


## Loads and applies settings. A missing file is normal (first launch) and
## leaves defaults in place.
func load_settings() -> void:
	var config := ConfigFile.new()
	var error := config.load(settings_path)
	if error != OK and error != ERR_FILE_NOT_FOUND:
		push_warning("Settings: could not read '%s' (error %d), using defaults" % [settings_path, error])
	for bus in BUSES:
		_volumes[bus] = clampf(float(config.get_value(_SECTION_AUDIO, bus, DEFAULT_VOLUMES[bus])), 0.0, 1.0)
		_apply_volume(bus)
	fullscreen = bool(config.get_value(_SECTION_DISPLAY, "fullscreen", false))
	screen_shake = clampf(float(config.get_value(_SECTION_GAMEPLAY, "screen_shake", 1.0)), 0.0, 1.0)
	_apply_fullscreen()
	InputMap.load_from_project_settings()
	for action in REMAPPABLE_ACTIONS:
		if not config.has_section_key(_SECTION_BINDINGS, action) or not InputMap.has_action(action):
			continue
		var stored: Variant = config.get_value(_SECTION_BINDINGS, action)
		if stored is not Array:
			continue
		_erase_rebindable_events(action)
		for entry: Variant in stored:
			var event := _event_from_dict(entry as Dictionary) if entry is Dictionary else null
			if event != null:
				InputMap.action_add_event(action, event)
	bindings_changed.emit()


## Restores every setting to its default (does not write the file).
func reset_to_defaults() -> void:
	for bus in BUSES:
		set_volume(bus, DEFAULT_VOLUMES[bus])
	set_fullscreen(false)
	set_screen_shake(1.0)
	reset_bindings()


# --- Internals -------------------------------------------------------------

func _apply_volume(bus: StringName) -> void:
	var index := AudioServer.get_bus_index(bus)
	if index < 0:
		return
	var linear := get_volume(bus)
	AudioServer.set_bus_mute(index, linear <= 0.001)
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(linear, 0.001)))


func _apply_fullscreen() -> void:
	# There is no window to resize when running headless (CI, tests).
	if DisplayServer.get_name() == "headless":
		return
	var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != mode:
		DisplayServer.window_set_mode(mode)


func _is_rebindable(event: InputEvent) -> bool:
	return event is InputEventKey or event is InputEventMouseButton


func _erase_rebindable_events(action: StringName) -> void:
	for existing in InputMap.action_get_events(action):
		if _is_rebindable(existing):
			InputMap.action_erase_event(action, existing)


## Strips an incoming event down to what identifies the binding, so modifiers
## or "pressed" flags captured during remapping do not leak into the InputMap.
func _sanitize_event(event: InputEvent) -> InputEvent:
	if event is InputEventKey:
		var source := event as InputEventKey
		var key := InputEventKey.new()
		# Physical codes keep WASD in place on non-QWERTY layouts.
		if source.physical_keycode != KEY_NONE:
			key.physical_keycode = source.physical_keycode
		else:
			key.keycode = source.keycode
		return key
	if event is InputEventMouseButton:
		var index := (event as InputEventMouseButton).button_index
		# The wheel reports as buttons 4-7; it is not something to hold down.
		if index >= MOUSE_BUTTON_WHEEL_UP and index <= MOUSE_BUTTON_WHEEL_RIGHT:
			return null
		var button := InputEventMouseButton.new()
		button.button_index = index
		return button
	return null


func _event_to_dict(event: InputEvent) -> Dictionary:
	if event is InputEventKey:
		var key := event as InputEventKey
		return {"type": "key", "physical_keycode": int(key.physical_keycode), "keycode": int(key.keycode)}
	if event is InputEventMouseButton:
		return {"type": "mouse", "button": int((event as InputEventMouseButton).button_index)}
	return {}


func _event_from_dict(data: Dictionary) -> InputEvent:
	match String(data.get("type", "")):
		"key":
			var key := InputEventKey.new()
			key.physical_keycode = int(data.get("physical_keycode", 0)) as Key
			key.keycode = int(data.get("keycode", 0)) as Key
			if key.physical_keycode == KEY_NONE and key.keycode == KEY_NONE:
				return null
			return key
		"mouse":
			var button := InputEventMouseButton.new()
			button.button_index = int(data.get("button", 0)) as MouseButton
			return button if button.button_index != MOUSE_BUTTON_NONE else null
	return null
