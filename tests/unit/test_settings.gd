extends GutTest
## Settings: volumes reach the buses, bindings rebind and everything persists.

const TEST_PATH := "user://test_settings.cfg"

var _original_path: String


func before_all() -> void:
	_original_path = Settings.settings_path


func before_each() -> void:
	Settings.settings_path = TEST_PATH
	DirAccess.remove_absolute(TEST_PATH)
	Settings.reset_to_defaults()


func after_all() -> void:
	DirAccess.remove_absolute(TEST_PATH)
	Settings.settings_path = _original_path
	Settings.load_settings()


func _key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	return event


func test_bus_layout_has_music_and_sfx_buses() -> void:
	assert_ne(AudioServer.get_bus_index(&"Music"), -1)
	assert_ne(AudioServer.get_bus_index(&"SFX"), -1)


func test_volume_is_applied_to_the_bus() -> void:
	Settings.set_volume(&"Music", 0.5)
	var index := AudioServer.get_bus_index(&"Music")
	assert_almost_eq(AudioServer.get_bus_volume_db(index), linear_to_db(0.5), 0.01)
	assert_false(AudioServer.is_bus_mute(index))


func test_zero_volume_mutes_instead_of_negative_infinity() -> void:
	Settings.set_volume(&"SFX", 0.0)
	var index := AudioServer.get_bus_index(&"SFX")
	assert_true(AudioServer.is_bus_mute(index))
	assert_gt(AudioServer.get_bus_volume_db(index), -100.0)


func test_volume_is_clamped() -> void:
	Settings.set_volume(&"Master", 7.0)
	assert_eq(Settings.get_volume(&"Master"), 1.0)


func test_rebind_replaces_keyboard_event_but_keeps_gamepad() -> void:
	Settings.rebind_action(&"dash", _key(KEY_F))
	var events := InputMap.action_get_events(&"dash")
	var keys := events.filter(func(e: InputEvent) -> bool: return e is InputEventKey)
	var pads := events.filter(func(e: InputEvent) -> bool: return e is InputEventJoypadButton)
	assert_eq(keys.size(), 1)
	assert_eq((keys[0] as InputEventKey).physical_keycode, KEY_F)
	assert_eq(pads.size(), 1, "gamepad binding must survive a key rebind")
	assert_eq(Settings.get_binding_text(&"dash"), "F")


func test_rebind_steals_key_from_other_action() -> void:
	# E is "interact" by default.
	Settings.rebind_action(&"dash", _key(KEY_E))
	assert_eq(Settings.get_binding_text(&"dash"), "E")
	assert_eq(Settings.get_binding_text(&"interact"), "Unbound")


func test_mouse_button_can_be_bound() -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_RIGHT
	Settings.rebind_action(&"dash", click)
	assert_eq(Settings.get_binding_text(&"dash"), "Mouse Right")


func test_reset_bindings_restores_project_defaults() -> void:
	Settings.rebind_action(&"dash", _key(KEY_F))
	Settings.reset_bindings()
	assert_eq(Settings.get_binding_text(&"dash"), "Space")


func test_settings_round_trip_through_file() -> void:
	Settings.set_volume(&"Music", 0.25)
	Settings.set_screen_shake(0.4)
	Settings.rebind_action(&"shoot", _key(KEY_J))
	assert_eq(Settings.save_settings(), OK)

	Settings.reset_to_defaults()
	assert_eq(Settings.get_binding_text(&"shoot"), "Mouse Left")

	Settings.load_settings()
	assert_almost_eq(Settings.get_volume(&"Music"), 0.25, 0.001)
	assert_almost_eq(Settings.screen_shake, 0.4, 0.001)
	assert_eq(Settings.get_binding_text(&"shoot"), "J")


func test_missing_file_falls_back_to_defaults() -> void:
	Settings.set_volume(&"Music", 0.1)
	Settings.load_settings()
	assert_almost_eq(Settings.get_volume(&"Music"), Settings.DEFAULT_VOLUMES[&"Music"], 0.001)


func test_every_remappable_action_exists_in_input_map() -> void:
	for action in Settings.REMAPPABLE_ACTIONS:
		assert_true(InputMap.has_action(action), "missing action %s" % action)
