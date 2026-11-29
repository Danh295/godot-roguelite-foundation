extends GutTest
## The whole loop on the real game scene: clear, exit, upgrade, descend,
## checkpoint save, die, retry.

const GAME_SCENE: PackedScene = preload("res://scenes/game/game.tscn")
const TEST_PATH := "user://test_game_flow.json"

var _original_path: String
var _original_fade: float
var _game: Game


func before_all() -> void:
	_original_path = SaveManager.save_path
	_original_fade = SceneManager.fade_duration
	SaveManager.save_path = TEST_PATH
	SceneManager.fade_duration = 0.0
	GameFeel.enabled = false


func before_each() -> void:
	SaveManager.delete_save()
	RunState.start_new_run(777)
	_game = _make_game()
	add_child_autofree(_game)
	var input := ScriptedPlayerInput.new()
	_game.player.set_input(input)


func after_each() -> void:
	get_tree().paused = false


func after_all() -> void:
	SaveManager.delete_save()
	SaveManager.save_path = _original_path
	SceneManager.fade_duration = _original_fade
	GameFeel.enabled = true
	RunState.start_new_run(0)
	RunState.is_active = false


## The game on a fixed two-level run (handcrafted hub, then generated floors),
## so these tests keep passing when the shipped run config is edited.
func _make_game() -> Game:
	var config := RunConfig.new()
	var intro: Array[LevelDefinition] = [load("res://resources/levels/hub.tres")]
	var loop: Array[LevelDefinition] = [load("res://resources/levels/caverns.tres")]
	config.intro_levels = intro
	config.loop_levels = loop
	var game := GAME_SCENE.instantiate() as Game
	game.run_config = config
	return game


func _kill_all_enemies() -> void:
	for child in _game.level.enemies.get_children():
		(child as Enemy).health.apply_damage(DamageInfo.new(9999.0))


## Clears the level and walks through the exit, stopping at the upgrade offer.
func _reach_exit() -> void:
	_kill_all_enemies()
	_game.player.global_position = _game.level.exit.global_position
	await wait_until(_game.level.exit.is_player_inside, 1.0)
	_game.level.exit.try_enter()


func _wait_for_playing() -> void:
	await wait_until(func() -> bool: return _game.phase == Game.Phase.PLAYING, 2.0)


func test_run_starts_in_the_hub_with_the_player_at_spawn() -> void:
	assert_eq(_game.phase, Game.Phase.PLAYING)
	assert_eq(_game.level.definition.id, &"hub")
	assert_eq(_game.player.global_position, _game.level.get_player_spawn())
	assert_true(SaveManager.has_save(), "starting a run writes the first checkpoint")
	for child in _game.level.enemies.get_children():
		assert_eq((child as Enemy).target, _game.player)


func test_player_uses_the_runs_stat_sheet() -> void:
	assert_eq(_game.player.stats, RunState.stats)
	RunState.add_upgrade(RunState.database.get_upgrade(&"sharp_rounds"))
	assert_eq(_game.player.weapon.damage, 2.0)


func test_exit_offers_upgrades_and_pauses() -> void:
	watch_signals(_game)
	await _reach_exit()
	assert_eq(_game.phase, Game.Phase.CHOOSING_UPGRADE)
	assert_true(get_tree().paused)
	assert_signal_emit_count(_game, "upgrade_offered", 1)
	var choices: Array = get_signal_parameters(_game, "upgrade_offered")[0]
	assert_eq(choices.size(), Game.UPGRADE_CHOICE_COUNT)
	get_tree().paused = false


func test_choosing_an_upgrade_advances_to_a_generated_floor_and_saves() -> void:
	watch_signals(_game)
	await _reach_exit()
	var choice: UpgradeData = get_signal_parameters(_game, "upgrade_offered")[0][0]
	_game.choose_upgrade(choice)
	assert_false(get_tree().paused)
	await _wait_for_playing()

	assert_eq(RunState.floor_index, 1)
	assert_eq(RunState.inventory.get_count(choice.id), 1)
	assert_true(_game.level is ProceduralLevel)
	assert_gt(_game.level.get_enemies_alive(), 0)
	assert_eq(_game.player.global_position, _game.level.get_player_spawn())
	assert_eq(get_tree().get_nodes_in_group(&"projectile_container").size(), 1, "old level is gone")

	var saved := SaveManager.read_save()
	assert_eq(int(saved["sections"]["run"]["floor"]), 1)
	assert_eq(int(saved["sections"]["run"]["inventory"][String(choice.id)]), 1)


func test_skipping_the_upgrade_still_advances() -> void:
	await _reach_exit()
	_game.choose_upgrade(null)
	await _wait_for_playing()
	assert_eq(RunState.floor_index, 1)
	assert_true(RunState.inventory.is_empty())


func test_reroll_costs_coins_and_changes_the_offer() -> void:
	watch_signals(_game)
	await _reach_exit()
	assert_false(_game.reroll_upgrades(), "no coins yet")
	RunState.add_coins(50)
	assert_true(_game.reroll_upgrades())
	assert_signal_emit_count(_game, "upgrade_offered", 2)
	assert_lt(RunState.coins, 50)
	assert_ne(get_signal_parameters(_game, "upgrade_offered", 0)[0], get_signal_parameters(_game, "upgrade_offered", 1)[0])
	get_tree().paused = false


func test_health_carries_over_between_floors() -> void:
	_game.player.health.apply_damage(DamageInfo.new(2.0))
	var health := _game.player.health.current_health
	await _reach_exit()
	_game.choose_upgrade(null)
	await _wait_for_playing()
	assert_eq(_game.player.health.current_health, health)
	assert_eq(RunState.player_health, health)


func test_death_applies_penalty_saves_and_retry_replays_the_same_floor() -> void:
	await _reach_exit()
	_game.choose_upgrade(null)
	await _wait_for_playing()
	var layout_before := (_game.level as ProceduralLevel).layout.cells
	RunState.add_coins(10)

	_game.player.health.apply_damage(DamageInfo.new(9999.0))
	assert_eq(_game.phase, Game.Phase.DEAD)
	assert_eq(RunState.coins, 5)
	assert_eq(int(SaveManager.read_save()["sections"]["run"]["coins"]), 5, "penalty is saved at once")

	_game.retry_floor()
	await _wait_for_playing()
	assert_false(_game.player.is_dead())
	assert_eq(_game.player.health.current_health, _game.player.health.max_health)
	assert_eq(RunState.floor_index, 1, "same floor")
	assert_eq((_game.level as ProceduralLevel).layout.cells, layout_before, "same seed, same layout")
	assert_eq(_game.player.global_position, _game.level.get_player_spawn())


func test_phase_guards_ignore_out_of_order_calls() -> void:
	_game.choose_upgrade(null)
	_game.retry_floor()
	assert_false(_game.reroll_upgrades())
	assert_eq(_game.phase, Game.Phase.PLAYING)
	assert_eq(RunState.floor_index, 0)


func test_continuing_a_saved_run_resumes_on_the_saved_floor() -> void:
	await _reach_exit()
	var choice := RunState.database.get_upgrade(&"vitality")
	_game.choose_upgrade(choice)
	await _wait_for_playing()
	_game.queue_free()
	await wait_process_frames(2)

	# Simulate a fresh launch: wipe memory, then load from disk.
	RunState.start_new_run(1)
	assert_true(SaveManager.load_game())
	var resumed := _make_game()
	add_child_autofree(resumed)
	assert_eq(RunState.floor_index, 1)
	assert_true(resumed.level is ProceduralLevel)
	assert_eq(resumed.player.health.max_health, 8.0, "upgrade from the save is applied")


func test_world_is_frozen_during_a_real_fade_and_stray_deaths_are_ignored() -> void:
	SceneManager.fade_duration = 0.15
	await _reach_exit()
	_game.choose_upgrade(null)
	assert_eq(_game.phase, Game.Phase.LOADING)
	assert_true(get_tree().paused, "nothing may move while the screen closes")
	var deaths := RunState.deaths
	_game.player.health.apply_damage(DamageInfo.new(9999.0))
	assert_eq(RunState.deaths, deaths, "a death outside of play costs nothing")
	_game.retry_floor()
	_game.quit_to_menu()
	await wait_until(func() -> bool: return _game.phase == Game.Phase.PLAYING, 3.0)
	await wait_until(func() -> bool: return not SceneManager.is_transitioning, 3.0)
	SceneManager.fade_duration = 0.0
	assert_false(get_tree().paused)
	assert_false(_game.player.is_dead(), "revived by the level load")
	assert_eq(RunState.floor_index, 1, "advanced exactly once")


func test_scene_manager_refuses_overlapping_transitions() -> void:
	SceneManager.fade_duration = 0.1
	var ran := [0]
	SceneManager.transition(func() -> void: ran[0] += 1)
	var accepted: bool = await SceneManager.transition(func() -> void: ran[0] += 10)
	assert_false(accepted)
	await wait_until(func() -> bool: return not SceneManager.is_transitioning, 3.0)
	SceneManager.fade_duration = 0.0
	assert_eq(ran[0], 1)
