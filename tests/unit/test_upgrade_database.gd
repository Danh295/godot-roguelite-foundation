extends GutTest
## Database discovery and offers, plus validation of every shipped upgrade
## resource (so a broken .tres fails CI instead of failing at runtime).

const UPGRADE_DIR := "res://resources/upgrades"

var _database: UpgradeDatabase


func before_each() -> void:
	_database = UpgradeDatabase.new()


func _upgrade(id: StringName, rarity: UpgradeData.Rarity = UpgradeData.Rarity.COMMON, max_stacks: int = 5) -> UpgradeData:
	var upgrade := UpgradeData.new()
	upgrade.id = id
	upgrade.rarity = rarity
	upgrade.max_stacks = max_stacks
	return upgrade


func _known_stats() -> Array[StringName]:
	var stats: Array[StringName] = []
	var constants: Dictionary = (StatIds as Script).get_script_constant_map()
	for key: String in constants:
		if constants[key] is StringName:
			stats.append(constants[key])
	return stats


func test_loads_every_upgrade_in_the_folder() -> void:
	var count := _database.load_directory(UPGRADE_DIR)
	var files := Array(DirAccess.get_files_at(UPGRADE_DIR)).filter(
		func(file: String) -> bool: return file.ends_with(".tres"))
	assert_gt(count, 0)
	assert_eq(count, files.size(), "every .tres in the folder must load and have a unique id")


func test_shipped_upgrades_are_well_formed() -> void:
	_database.load_directory(UPGRADE_DIR)
	var known := _known_stats()
	for upgrade in _database.get_all():
		var where := "upgrade '%s'" % upgrade.id
		assert_ne(upgrade.display_name, "", where + " needs a display_name")
		assert_gt(upgrade.modifiers.size() + int(upgrade.heal_on_pickup > 0.0), 0, where + " does nothing")
		assert_eq(upgrade.resource_path.get_file().get_basename(), String(upgrade.id),
				where + ": file name should match the id")
		for modifier in upgrade.modifiers:
			assert_not_null(modifier, where + " has an empty modifier slot")
			if modifier != null:
				assert_has(known, modifier.stat, where + " modifies an unknown stat '%s'" % modifier.stat)
				assert_ne(modifier.value, 0.0, where + " has a zero-value modifier")


func test_rejects_duplicate_and_empty_ids() -> void:
	assert_true(_database.register(_upgrade(&"a")))
	assert_false(_database.register(_upgrade(&"a")))
	assert_false(_database.register(_upgrade(&"")))
	assert_eq(_database.size(), 1)
	assert_engine_error_count(0)


func test_lookup_by_id() -> void:
	var a := _upgrade(&"a")
	_database.register(a)
	assert_eq(_database.get_upgrade(&"a"), a)
	assert_null(_database.get_upgrade(&"missing"))


func test_roll_returns_distinct_choices() -> void:
	for id: StringName in [&"a", &"b", &"c", &"d", &"e"]:
		_database.register(_upgrade(id))
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var choices := _database.roll_choices(rng, 3)
	assert_eq(choices.size(), 3)
	var ids := {}
	for choice in choices:
		ids[choice.id] = true
	assert_eq(ids.size(), 3, "no duplicates within one offer")


func test_roll_is_deterministic_for_a_seed() -> void:
	_database.load_directory(UPGRADE_DIR)
	var first := RandomNumberGenerator.new()
	first.seed = 99
	var second := RandomNumberGenerator.new()
	second.seed = 99
	assert_eq(_database.roll_choices(first, 3), _database.roll_choices(second, 3))


func test_roll_skips_maxed_upgrades_and_shrinks_when_pool_is_small() -> void:
	var only := _upgrade(&"only", UpgradeData.Rarity.COMMON, 1)
	var other := _upgrade(&"other")
	_database.register(only)
	_database.register(other)
	var inventory := Inventory.new()
	inventory.add(only)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var choices := _database.roll_choices(rng, 3, inventory)
	assert_eq(choices, [other] as Array[UpgradeData])


func test_rarity_weights_bias_offers() -> void:
	_database.register(_upgrade(&"common", UpgradeData.Rarity.COMMON))
	_database.register(_upgrade(&"epic", UpgradeData.Rarity.EPIC))
	var rng := RandomNumberGenerator.new()
	rng.seed = 2024
	var common_first := 0
	for i in 400:
		if _database.roll_choices(rng, 1)[0].id == &"common":
			common_first += 1
	# Expected ratio is 60:10 (about 343 of 400); leave generous slack.
	assert_between(common_first, 300, 380)


func test_generated_description_matches_modifiers() -> void:
	var upgrade := _upgrade(&"x")
	var mods: Array[StatModifier] = [
		StatModifier.create(StatIds.DAMAGE, StatModifier.Kind.PERCENT, 0.25),
		StatModifier.create(StatIds.MAX_HEALTH, StatModifier.Kind.FLAT, -2.0),
		StatModifier.create(StatIds.CRIT_CHANCE, StatModifier.Kind.FLAT, 0.1),
	]
	upgrade.modifiers = mods
	upgrade.heal_on_pickup = 2.0
	assert_eq(Array(upgrade.describe_modifiers()),
			["+25% Damage", "-2 Max Health", "+10% Crit Chance", "Heals 2"])
