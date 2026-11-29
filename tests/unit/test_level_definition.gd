extends GutTest
## Spawn budgeting, difficulty scaling and run sequencing, plus validation of
## the shipped level resources.

const CHASER: PackedScene = preload("res://scenes/enemies/enemy_chaser.tscn")
const RUN_CONFIG: RunConfig = preload("res://resources/run/default_run.tres")


func _entry(cost: int, weight: float = 1.0, min_floor: int = 0) -> SpawnEntry:
	var entry := SpawnEntry.new()
	entry.scene = CHASER
	entry.cost = cost
	entry.weight = weight
	entry.min_floor = min_floor
	return entry


func _definition(entries: Array[SpawnEntry]) -> LevelDefinition:
	var definition := LevelDefinition.new()
	definition.spawn_table = entries
	definition.enemy_budget_base = 6
	definition.enemy_budget_per_floor = 2.0
	return definition


func _rng(rng_seed: int = 1) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	return rng


func test_budget_and_multipliers_grow_with_floor() -> void:
	var definition := _definition([])
	assert_eq(definition.get_enemy_budget(0), 6)
	assert_eq(definition.get_enemy_budget(3), 12)
	assert_eq(definition.get_health_multiplier(0), 1.0)
	assert_almost_eq(definition.get_health_multiplier(5), 1.6, 0.0001)


func test_spawns_spend_exactly_the_budget() -> void:
	var entries: Array[SpawnEntry] = [_entry(1)]
	assert_eq(_definition(entries).roll_spawns(0, _rng()).size(), 6)
	entries = [_entry(4)]
	assert_eq(_definition(entries).roll_spawns(0, _rng()).size(), 1, "6 budget buys one cost-4 enemy")


func test_expensive_entries_stop_being_picked_when_unaffordable() -> void:
	var cheap := _entry(1, 0.001)
	var costly := _entry(4, 1000.0)
	var entries: Array[SpawnEntry] = [cheap, costly]
	var spawns := _definition(entries).roll_spawns(0, _rng())
	var spent := 0
	for spawn in spawns:
		spent += spawn.cost
	assert_eq(spent, 6, "leftover budget is filled with whatever is still affordable")


func test_min_floor_gates_entries() -> void:
	var late := _entry(1, 1.0, 3)
	var entries: Array[SpawnEntry] = [late]
	var definition := _definition(entries)
	assert_eq(definition.roll_spawns(2, _rng()).size(), 0)
	assert_gt(definition.roll_spawns(3, _rng()).size(), 0)


func test_max_enemies_caps_the_crowd() -> void:
	var entries: Array[SpawnEntry] = [_entry(1)]
	var definition := _definition(entries)
	definition.max_enemies = 10
	assert_eq(definition.roll_spawns(500, _rng()).size(), 10)


func test_empty_or_broken_tables_spawn_nothing() -> void:
	assert_eq(_definition([]).roll_spawns(0, _rng()).size(), 0)
	var sceneless := SpawnEntry.new()
	var entries: Array[SpawnEntry] = [sceneless, null]
	assert_eq(_definition(entries).roll_spawns(0, _rng()).size(), 0)


func test_spawn_rolls_are_deterministic() -> void:
	var entries: Array[SpawnEntry] = [_entry(1), _entry(2), _entry(3)]
	var definition := _definition(entries)
	assert_eq(definition.roll_spawns(4, _rng(8)), definition.roll_spawns(4, _rng(8)))


func test_run_plays_intro_once_then_cycles_the_loop() -> void:
	var a := LevelDefinition.new()
	var b := LevelDefinition.new()
	var c := LevelDefinition.new()
	var config := RunConfig.new()
	var intro: Array[LevelDefinition] = [a]
	var loop: Array[LevelDefinition] = [b, c]
	config.intro_levels = intro
	config.loop_levels = loop
	assert_eq(config.get_level(0), a)
	assert_eq(config.get_level(1), b)
	assert_eq(config.get_level(2), c)
	assert_eq(config.get_level(3), b)
	assert_eq(config.get_level(40), c)


func test_run_without_levels_returns_null() -> void:
	assert_null(RunConfig.new().get_level(0))


func test_shipped_run_config_is_complete() -> void:
	assert_gt(RUN_CONFIG.intro_levels.size(), 0)
	assert_gt(RUN_CONFIG.loop_levels.size(), 0)
	var definitions: Array[LevelDefinition] = []
	definitions.append_array(RUN_CONFIG.intro_levels)
	definitions.append_array(RUN_CONFIG.loop_levels)
	for definition in definitions:
		var where := "level '%s'" % definition.id
		assert_ne(definition.id, &"", "a level definition has no id")
		assert_not_null(definition.scene, where + " has no scene")
		var instance := definition.scene.instantiate()
		assert_true(instance is Level, where + ": scene root must be a Level")
		if instance is ProceduralLevel:
			assert_not_null(definition.gen_config, where + " is procedural but has no gen_config")
			assert_gt(definition.roll_spawns(0, _rng()).size(), 0, where + " spawns nothing on its first floor")
		instance.free()
