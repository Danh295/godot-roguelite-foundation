extends GutTest
## UI screens: each one in isolation, then wired to the real game.

const MAIN_MENU: PackedScene = preload("res://ui/main_menu/main_menu.tscn")
const SETTINGS_MENU: PackedScene = preload("res://ui/settings/settings_menu.tscn")
const HUD: PackedScene = preload("res://ui/hud/hud.tscn")
const UPGRADE_SCREEN: PackedScene = preload("res://ui/upgrade_screen/upgrade_screen.tscn")
const PAUSE_MENU: PackedScene = preload("res://ui/pause_menu/pause_menu.tscn")
const DEATH_SCREEN: PackedScene = preload("res://ui/death_screen/death_screen.tscn")
const GAME_SCENE: PackedScene = preload("res://scenes/game/game.tscn")
const SAVE_PATH := "user://test_ui_save.json"
const SETTINGS_PATH := "user://test_ui_settings.cfg"

var _original_save_path: String
var _original_settings_path: String
var _original_fade: float


func before_all() -> void:
	_original_save_path = SaveManager.save_path
	_original_settings_path = Settings.settings_path
	_original_fade = SceneManager.fade_duration
	SaveManager.save_path = SAVE_PATH
	Settings.settings_path = SETTINGS_PATH
	SceneManager.fade_duration = 0.0
	GameFeel.enabled = false


func before_each() -> void:
	SaveManager.delete_save()
	DirAccess.remove_absolute(SETTINGS_PATH)
	Settings.reset_to_defaults()
	RunState.start_new_run(321)


func after_each() -> void:
	get_tree().paused = false


func after_all() -> void:
	SaveManager.delete_save()
	DirAccess.remove_absolute(SETTINGS_PATH)
	SaveManager.save_path = _original_save_path
	Settings.settings_path = _original_settings_path
	Settings.load_settings()
	SceneManager.fade_duration = _original_fade
	GameFeel.enabled = true
	AudioManager.stop_music(0.0)
	RunState.start_new_run(0)
	RunState.is_active = false


func _key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	return event


func _action_event(action: StringName) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	return event


# --- Main menu -------------------------------------------------------------

func test_main_menu_disables_continue_without_a_save() -> void:
	var menu := MAIN_MENU.instantiate() as Control
	add_child_autofree(menu)
	assert_true((menu.get_node("%ContinueButton") as Button).disabled)
	assert_false((menu.get_node("%NewRunButton") as Button).disabled)
	assert_false(RunState.is_active, "no run is active on a fresh menu")
	assert_eq(AudioManager.current_music, &"menu")


func test_main_menu_offers_continue_with_the_saved_floor() -> void:
	RunState.advance_floor()
	RunState.advance_floor()
	SaveManager.save_game()
	RunState.start_new_run(5)
	var menu := MAIN_MENU.instantiate() as Control
	add_child_autofree(menu)
	var button := menu.get_node("%ContinueButton") as Button
	assert_false(button.disabled)
	assert_string_contains(button.text, "floor 3")
	assert_eq(RunState.floor_index, 2, "the menu loaded the checkpoint from disk")


func test_main_menu_ignores_a_save_without_an_active_run() -> void:
	RunState.is_active = false
	SaveManager.save_game()
	var menu := MAIN_MENU.instantiate() as Control
	add_child_autofree(menu)
	assert_true((menu.get_node("%ContinueButton") as Button).disabled)


func test_main_menu_opens_settings() -> void:
	var menu := MAIN_MENU.instantiate() as Control
	add_child_autofree(menu)
	var settings := menu.get_node("%SettingsMenu") as SettingsMenu
	assert_false(settings.visible)
	(menu.get_node("%SettingsButton") as Button).pressed.emit()
	assert_true(settings.visible)


# --- Settings --------------------------------------------------------------

func _open_settings() -> SettingsMenu:
	var menu := SETTINGS_MENU.instantiate() as SettingsMenu
	add_child_autofree(menu)
	menu.open()
	return menu


func test_settings_builds_a_row_per_bus_and_action() -> void:
	var menu := _open_settings()
	assert_eq(menu.get_node("%VolumeRows").get_child_count(), Settings.BUSES.size() * 2)
	assert_eq(menu.get_node("%BindingRows").get_child_count(), Settings.REMAPPABLE_ACTIONS.size() * 2)


func test_settings_shows_current_values_and_writes_changes_back() -> void:
	Settings.set_volume(&"Music", 0.35)
	var menu := _open_settings()
	var music_slider := menu.get_node("%VolumeRows").get_child(3) as HSlider
	assert_almost_eq(music_slider.value, 0.35, 0.001)
	music_slider.value = 0.7
	assert_almost_eq(Settings.get_volume(&"Music"), 0.7, 0.001)
	(menu.get_node("%ShakeSlider") as HSlider).value = 0.25
	assert_almost_eq(Settings.screen_shake, 0.25, 0.001)
	(menu.get_node("%FullscreenToggle") as CheckButton).button_pressed = true
	assert_true(Settings.fullscreen)


func test_settings_rebinds_the_clicked_action_to_the_next_key() -> void:
	var menu := _open_settings()
	var dash_button := menu.get_node("%BindingRows").get_child(11) as Button
	assert_eq(dash_button.text, "Space")
	dash_button.pressed.emit()
	assert_true(menu.is_listening())
	assert_eq(dash_button.text, "Press a key...")
	menu._input(_key(KEY_F))
	assert_false(menu.is_listening())
	assert_eq(dash_button.text, "F")
	assert_eq(Settings.get_binding_text(&"dash"), "F")


func test_settings_escape_cancels_a_rebind_without_closing() -> void:
	var menu := _open_settings()
	menu.start_listening(&"dash")
	menu._input(_key(KEY_ESCAPE))
	assert_false(menu.is_listening())
	assert_eq(Settings.get_binding_text(&"dash"), "Space")
	assert_true(menu.visible, "the first Esc only cancels the capture")


func test_settings_captures_mouse_buttons_too() -> void:
	var menu := _open_settings()
	menu.start_listening(&"dash")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_RIGHT
	click.pressed = true
	menu._input(click)
	assert_eq(Settings.get_binding_text(&"dash"), "Mouse Right")


func test_settings_close_saves_and_emits() -> void:
	var menu := _open_settings()
	Settings.set_volume(&"SFX", 0.15)
	watch_signals(menu)
	(menu.get_node("%BackButton") as Button).pressed.emit()
	assert_false(menu.visible)
	assert_signal_emit_count(menu, "closed", 1)
	assert_true(FileAccess.file_exists(SETTINGS_PATH))
	Settings.reset_to_defaults()
	Settings.load_settings()
	assert_almost_eq(Settings.get_volume(&"SFX"), 0.15, 0.001)


func test_settings_cancel_action_closes_the_menu() -> void:
	var menu := _open_settings()
	menu._input(_action_event(&"ui_cancel"))
	assert_false(menu.visible)


func test_settings_ignores_the_mouse_wheel_while_capturing() -> void:
	var menu := _open_settings()
	menu.start_listening(&"dash")
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	menu._input(wheel)
	assert_true(menu.is_listening(), "still waiting for a real button")
	assert_eq(Settings.get_binding_text(&"dash"), "Space")


func test_settings_reset_restores_defaults_in_the_ui() -> void:
	var menu := _open_settings()
	Settings.rebind_action(&"dash", _key(KEY_F))
	Settings.set_volume(&"Master", 0.1)
	(menu.get_node("%ResetButton") as Button).pressed.emit()
	assert_eq((menu.get_node("%BindingRows").get_child(11) as Button).text, "Space")
	assert_almost_eq((menu.get_node("%VolumeRows").get_child(1) as HSlider).value,
			Settings.DEFAULT_VOLUMES[&"Master"], 0.001)


# --- HUD -------------------------------------------------------------------

func test_hud_reflects_health_coins_and_floor_events() -> void:
	var hud := HUD.instantiate() as Control
	add_child_autofree(hud)
	EventBus.player_health_changed.emit(2.0, 8.0)
	assert_eq((hud.get_node("%HealthBar") as ProgressBar).value, 2.0)
	assert_eq((hud.get_node("%HealthBar") as ProgressBar).max_value, 8.0)
	assert_eq((hud.get_node("%HealthLabel") as Label).text, "2 / 8")
	RunState.add_coins(12)
	assert_eq((hud.get_node("%CoinsLabel") as Label).text, "Coins: 12")
	EventBus.level_started.emit(4, "Ember Vaults")
	assert_eq((hud.get_node("%FloorLabel") as Label).text, "Floor 4 - Ember Vaults")
	var banner := hud.get_node("%Banner") as Label
	assert_string_contains(banner.text, "Ember Vaults")
	assert_eq(banner.modulate.a, 1.0)


func test_hud_never_blocks_mouse_input() -> void:
	var hud := HUD.instantiate() as Control
	add_child_autofree(hud)
	var blocking: Array[String] = []
	for node: Node in [hud] + hud.find_children("*", "Control", true, false):
		# Labels ignore the mouse by default; everything else must be told to.
		if (node as Control).mouse_filter == Control.MOUSE_FILTER_STOP:
			blocking.append(String(node.name))
	assert_eq(blocking, [] as Array[String], "these HUD nodes would swallow clicks meant for shooting")


# --- Upgrade screen --------------------------------------------------------

func test_upgrade_screen_builds_cards_and_reports_the_choice() -> void:
	var screen := UPGRADE_SCREEN.instantiate() as UpgradeScreen
	add_child_autofree(screen)
	assert_false(screen.visible)
	var choices := RunState.roll_upgrade_choices(3)
	RunState.add_upgrade(choices[1])
	screen.open(choices, 5)
	assert_true(screen.visible)
	assert_eq(screen.get_card_count(), 3)
	var card := screen.get_node("%Cards").get_child(1) as UpgradeCard
	assert_eq((card.get_node("%NameLabel") as Label).text, choices[1].display_name)
	assert_string_contains((card.get_node("%OwnedLabel") as Label).text, "Owned: 1")
	assert_eq((card.get_node("%StatsLabel") as Label).text, "\n".join(choices[1].describe_modifiers()))
	watch_signals(screen)
	(card.get_node("%TakeButton") as Button).pressed.emit()
	assert_signal_emitted_with_parameters(screen, "upgrade_chosen", [choices[1]])


func test_upgrade_screen_reroll_and_skip() -> void:
	var screen := UPGRADE_SCREEN.instantiate() as UpgradeScreen
	add_child_autofree(screen)
	var choices := RunState.roll_upgrade_choices(3)
	screen.open(choices, 5)
	var reroll := screen.get_node("%RerollButton") as Button
	assert_true(reroll.disabled, "cannot afford a reroll with no coins")
	RunState.add_coins(9)
	screen.open(choices, 5)
	assert_false(reroll.disabled)
	assert_eq(screen.get_card_count(), 3, "reopening replaces the cards instead of adding to them")
	watch_signals(screen)
	reroll.pressed.emit()
	assert_signal_emitted(screen, "reroll_requested")
	(screen.get_node("%SkipButton") as Button).pressed.emit()
	assert_signal_emitted_with_parameters(screen, "upgrade_chosen", [null])


# --- Pause menu ------------------------------------------------------------

func test_pause_menu_pauses_and_resumes_the_tree() -> void:
	var menu := PAUSE_MENU.instantiate() as PauseMenu
	add_child_autofree(menu)
	menu._unhandled_input(_action_event(&"pause"))
	assert_true(menu.visible)
	assert_true(get_tree().paused)
	menu._unhandled_input(_action_event(&"pause"))
	assert_false(menu.visible)
	assert_false(get_tree().paused)


func test_pause_menu_respects_can_pause() -> void:
	var menu := PAUSE_MENU.instantiate() as PauseMenu
	add_child_autofree(menu)
	menu.can_pause = func() -> bool: return false
	menu._unhandled_input(_action_event(&"pause"))
	assert_false(menu.visible)
	assert_false(get_tree().paused)


func test_pause_menu_lists_held_upgrades() -> void:
	var menu := PAUSE_MENU.instantiate() as PauseMenu
	add_child_autofree(menu)
	menu.open()
	assert_eq((menu.get_node("%InventoryLabel") as Label).text, "No upgrades yet.")
	menu.resume()
	RunState.add_upgrade(RunState.database.get_upgrade(&"sharp_rounds"))
	RunState.add_upgrade(RunState.database.get_upgrade(&"sharp_rounds"))
	menu.open()
	assert_string_contains((menu.get_node("%InventoryLabel") as Label).text, "Sharp Rounds x2")
	menu.resume()


func test_pause_menu_quit_emits_and_hides() -> void:
	var menu := PAUSE_MENU.instantiate() as PauseMenu
	add_child_autofree(menu)
	menu.open()
	watch_signals(menu)
	(menu.get_node("%QuitButton") as Button).pressed.emit()
	assert_signal_emitted(menu, "quit_requested")
	assert_false(menu.visible)


# --- Death screen ----------------------------------------------------------

func test_death_screen_fades_in_and_reports_buttons() -> void:
	var screen := DEATH_SCREEN.instantiate() as DeathScreen
	screen.appear_delay = 0.05
	add_child_autofree(screen)
	screen.open()
	assert_true(screen.visible)
	assert_eq(screen.modulate.a, 0.0, "starts transparent")
	assert_true((screen.get_node("%RetryButton") as Button).disabled, "inert while invisible")
	assert_true((screen.get_node("%QuitButton") as Button).disabled)
	await wait_until(func() -> bool: return screen.modulate.a >= 1.0, 2.0)
	assert_eq(screen.modulate.a, 1.0)
	await wait_process_frames(2)
	assert_false((screen.get_node("%RetryButton") as Button).disabled)
	watch_signals(screen)
	(screen.get_node("%RetryButton") as Button).pressed.emit()
	(screen.get_node("%QuitButton") as Button).pressed.emit()
	assert_signal_emitted(screen, "retry_requested")
	assert_signal_emitted(screen, "quit_requested")
	screen.close()
	assert_false(screen.visible)


# --- Screens wired to the real game ----------------------------------------

func _start_game() -> Game:
	var game := GAME_SCENE.instantiate() as Game
	# A fixed run, so editing the shipped run config cannot break UI tests.
	var config := RunConfig.new()
	var intro: Array[LevelDefinition] = [load("res://resources/levels/hub.tres")]
	var loop: Array[LevelDefinition] = [load("res://resources/levels/caverns.tres")]
	config.intro_levels = intro
	config.loop_levels = loop
	game.run_config = config
	add_child_autofree(game)
	game.player.set_input(ScriptedPlayerInput.new())
	return game


func test_game_ui_shows_upgrade_screen_and_card_click_advances_the_run() -> void:
	var game := _start_game()
	var screen := game.get_node("UI/UpgradeScreen") as UpgradeScreen
	for child in game.level.enemies.get_children():
		(child as Enemy).health.apply_damage(DamageInfo.new(9999.0))
	game.player.global_position = game.level.exit.global_position
	await wait_until(game.level.exit.is_player_inside, 1.0)
	game.level.exit.try_enter()
	assert_true(screen.visible)
	assert_eq(screen.get_card_count(), 3)
	var card := screen.get_node("%Cards").get_child(0) as UpgradeCard
	(card.get_node("%TakeButton") as Button).pressed.emit()
	assert_false(screen.visible)
	assert_eq(RunState.inventory.get_count(card.upgrade.id), 1)
	await wait_until(func() -> bool: return game.phase == Game.Phase.PLAYING, 2.0)
	assert_eq(RunState.floor_index, 1)


func test_game_ui_death_screen_shows_post_penalty_coins_and_retry_works() -> void:
	var game := _start_game()
	var screen := game.get_node("UI/DeathScreen") as DeathScreen
	RunState.add_coins(10)
	game.player.health.apply_damage(DamageInfo.new(9999.0))
	assert_true(screen.visible)
	assert_string_contains((screen.get_node("%StatsLabel") as Label).text, "Coins kept: 5")
	game.retry_floor()
	await wait_until(func() -> bool: return game.phase == Game.Phase.PLAYING, 2.0)
	assert_false(screen.visible)
	assert_false(game.player.is_dead())


func test_game_ui_pause_is_blocked_outside_of_play() -> void:
	var game := _start_game()
	var pause := game.get_node("UI/PauseMenu") as PauseMenu
	game.player.health.apply_damage(DamageInfo.new(9999.0))
	pause._unhandled_input(_action_event(&"pause"))
	assert_false(pause.visible, "no pausing on the death screen")
	assert_false(get_tree().paused)


func test_hud_in_game_tracks_the_real_player() -> void:
	var game := _start_game()
	var hud := game.get_node("UI/HUD") as Control
	assert_eq((hud.get_node("%HealthLabel") as Label).text, "6 / 6")
	game.player.health.apply_damage(DamageInfo.new(2.0))
	assert_eq((hud.get_node("%HealthLabel") as Label).text, "4 / 6")
	assert_string_contains((hud.get_node("%FloorLabel") as Label).text, "Training Yard")
