extends GutTest
## RunState: run lifecycle, coins, upgrades and its save sections.

const TEST_PATH := "user://test_run_state.json"

var _original_path: String


func before_all() -> void:
	_original_path = SaveManager.save_path
	SaveManager.save_path = TEST_PATH


func before_each() -> void:
	SaveManager.delete_save()
	RunState.start_new_run(1234)


func after_all() -> void:
	SaveManager.delete_save()
	SaveManager.save_path = _original_path
	RunState.start_new_run(0)
	RunState.is_active = false


func _first_upgrade() -> UpgradeData:
	return RunState.database.get_upgrade(&"sharp_rounds")


func test_new_run_resets_progress_but_keeps_meta() -> void:
	RunState.add_coins(50)
	RunState.advance_floor()
	RunState.add_upgrade(_first_upgrade())
	var best := RunState.best_floor
	RunState.start_new_run(1)
	assert_true(RunState.is_active)
	assert_eq(RunState.floor_index, 0)
	assert_eq(RunState.coins, 0)
	assert_true(RunState.inventory.is_empty())
	assert_eq(RunState.best_floor, best, "meta progress survives a new run")
	assert_eq(RunState.stats.get_stat(StatIds.DAMAGE), 1.0, "upgrade modifiers are gone")


func test_database_is_populated_from_the_resources_folder() -> void:
	assert_gt(RunState.database.size(), 5)


func test_coins_add_spend_and_never_go_negative() -> void:
	watch_signals(RunState)
	RunState.add_coins(10)
	assert_signal_emitted_with_parameters(RunState, "coins_changed", [10])
	assert_false(RunState.spend_coins(11))
	assert_eq(RunState.coins, 10)
	assert_true(RunState.spend_coins(4))
	assert_eq(RunState.coins, 6)
	RunState.add_coins(-100)
	assert_eq(RunState.coins, 0)


func test_coin_pickups_are_banked_with_the_coin_gain_stat() -> void:
	EventBus.pickup_collected.emit(&"coin", 4, Vector2.ZERO)
	assert_eq(RunState.coins, 4)
	RunState.add_upgrade(RunState.database.get_upgrade(&"lucky_coin"))
	EventBus.pickup_collected.emit(&"coin", 4, Vector2.ZERO)
	assert_eq(RunState.coins, 9, "4 + 4 * 1.25")
	EventBus.pickup_collected.emit(&"health", 4, Vector2.ZERO)
	assert_eq(RunState.coins, 9, "other pickup kinds are not coins")


func test_adding_an_upgrade_updates_stats_and_announces_it() -> void:
	watch_signals(EventBus)
	watch_signals(RunState)
	assert_true(RunState.add_upgrade(_first_upgrade()))
	assert_eq(RunState.stats.get_stat(StatIds.DAMAGE), 2.0)
	assert_signal_emitted_with_parameters(EventBus, "upgrade_acquired", [_first_upgrade()])
	assert_signal_emitted(RunState, "inventory_changed")


func test_maxed_upgrade_is_refused_without_announcement() -> void:
	var cannon := RunState.database.get_upgrade(&"glass_cannon")
	assert_true(RunState.add_upgrade(cannon))
	watch_signals(EventBus)
	assert_false(RunState.add_upgrade(cannon))
	assert_signal_not_emitted(EventBus, "upgrade_acquired")


func test_floor_seed_is_stable_per_floor_and_differs_between_floors() -> void:
	var first := RunState.get_floor_seed()
	assert_eq(RunState.get_floor_seed(), first)
	RunState.advance_floor()
	assert_ne(RunState.get_floor_seed(), first)
	assert_eq(RunState.best_floor >= 1, true)


func test_upgrade_offers_are_stable_until_rerolled() -> void:
	var first := RunState.roll_upgrade_choices(3)
	assert_eq(first.size(), 3)
	assert_eq(RunState.roll_upgrade_choices(3), first, "reloading must not change the offer")
	assert_false(RunState.try_reroll(), "cannot afford it")
	RunState.add_coins(RunState.get_reroll_cost())
	var cost := RunState.get_reroll_cost()
	assert_true(RunState.try_reroll())
	assert_eq(RunState.coins, 0)
	assert_gt(RunState.get_reroll_cost(), cost, "rerolls get more expensive")
	assert_ne(RunState.roll_upgrade_choices(3), first)


func test_death_penalty_halves_coins_and_counts_the_death() -> void:
	RunState.add_coins(11)
	RunState.player_health = 2.0
	var deaths := RunState.deaths
	RunState.apply_death_penalty()
	assert_eq(RunState.coins, 5)
	assert_eq(RunState.deaths, deaths + 1)
	assert_lt(RunState.player_health, 0.0, "respawn at full health")


func test_kills_are_counted_from_the_event_bus() -> void:
	var total := RunState.total_kills
	var dummy := Node2D.new()
	autofree(dummy)
	EventBus.enemy_died.emit(dummy)
	assert_eq(RunState.kills, 1)
	assert_eq(RunState.total_kills, total + 1)


func test_full_run_round_trips_through_the_save_file() -> void:
	RunState.add_coins(23)
	RunState.advance_floor()
	RunState.advance_floor()
	RunState.add_upgrade(_first_upgrade())
	RunState.add_upgrade(_first_upgrade())
	RunState.add_upgrade(RunState.database.get_upgrade(&"vitality"))
	RunState.player_health = 3.0
	var floor_seed := RunState.get_floor_seed()
	var offer := RunState.roll_upgrade_choices(3)
	assert_eq(SaveManager.save_game(), OK)

	RunState.start_new_run(999)
	assert_eq(RunState.coins, 0)

	assert_true(SaveManager.load_game())
	assert_true(RunState.is_active)
	assert_eq(RunState.floor_index, 2)
	assert_eq(RunState.coins, 23)
	assert_eq(RunState.player_health, 3.0)
	assert_eq(RunState.inventory.get_count(&"sharp_rounds"), 2)
	assert_eq(RunState.inventory.get_count(&"vitality"), 1)
	assert_eq(RunState.stats.get_stat(StatIds.DAMAGE), 3.0, "stats are rebuilt from the loaded inventory")
	assert_eq(RunState.stats.get_stat(StatIds.MAX_HEALTH), 8.0)
	assert_eq(RunState.get_floor_seed(), floor_seed, "same seed means the same level after loading")
	assert_eq(RunState.roll_upgrade_choices(3), offer)


func test_loading_a_save_with_a_removed_upgrade_skips_it() -> void:
	var file := FileAccess.open(TEST_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify({
		"version": SaveManager.SAVE_VERSION,
		"sections": {"run": {"active": true, "floor": 1, "coins": 3,
				"inventory": {"sharp_rounds": 1, "item_cut_from_the_game": 2}}},
	}))
	file.close()
	assert_true(SaveManager.load_game())
	assert_engine_error_count(0)
	assert_eq(RunState.inventory.get_count(&"sharp_rounds"), 1)
	assert_eq(RunState.inventory.get_total_count(), 1)
	assert_eq(RunState.coins, 3)
