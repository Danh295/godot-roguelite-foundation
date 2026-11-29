extends GutTest
## Inventory stacking rules, modifier output and (de)serialisation.

var _inventory: Inventory
var _database: UpgradeDatabase


func _upgrade(id: StringName, max_stacks: int = 3, damage: float = 1.0) -> UpgradeData:
	var upgrade := UpgradeData.new()
	upgrade.id = id
	upgrade.display_name = String(id).capitalize()
	upgrade.max_stacks = max_stacks
	var mods: Array[StatModifier] = [StatModifier.create(StatIds.DAMAGE, StatModifier.Kind.FLAT, damage)]
	upgrade.modifiers = mods
	return upgrade


func before_each() -> void:
	_inventory = Inventory.new()
	_database = UpgradeDatabase.new()


func test_starts_empty() -> void:
	assert_true(_inventory.is_empty())
	assert_eq(_inventory.get_total_count(), 0)


func test_add_stacks_the_same_upgrade() -> void:
	var sword := _upgrade(&"sword")
	watch_signals(_inventory)
	assert_true(_inventory.add(sword))
	assert_true(_inventory.add(sword))
	assert_eq(_inventory.get_count(&"sword"), 2)
	assert_eq(_inventory.get_items().size(), 1, "one entry, two stacks")
	assert_signal_emit_count(_inventory, "changed", 2)


func test_max_stacks_is_enforced() -> void:
	var ring := _upgrade(&"ring", 1)
	assert_true(_inventory.add(ring))
	assert_false(_inventory.can_add(ring))
	assert_false(_inventory.add(ring))
	assert_eq(_inventory.get_count(&"ring"), 1)


func test_zero_max_stacks_means_unlimited() -> void:
	var gem := _upgrade(&"gem", 0)
	for i in 20:
		assert_true(_inventory.add(gem))
	assert_eq(_inventory.get_count(&"gem"), 20)


func test_invalid_upgrades_are_rejected() -> void:
	assert_false(_inventory.add(null))
	assert_false(_inventory.add(_upgrade(&"")))
	assert_true(_inventory.is_empty())


func test_modifiers_are_repeated_per_stack() -> void:
	var sword := _upgrade(&"sword", 3, 2.0)
	_inventory.add(sword)
	_inventory.add(sword)
	_inventory.add(_upgrade(&"axe", 3, 5.0))
	var sheet := StatSheet.new()
	sheet.set_modifiers(_inventory.get_modifiers())
	assert_eq(_inventory.get_modifiers().size(), 3)
	assert_eq(sheet.get_stat(StatIds.DAMAGE), 9.0, "2 + 2 + 5")


func test_remove_takes_one_stack_and_drops_empty_entries() -> void:
	var sword := _upgrade(&"sword")
	_inventory.add(sword)
	_inventory.add(sword)
	assert_true(_inventory.remove(&"sword"))
	assert_eq(_inventory.get_count(&"sword"), 1)
	assert_true(_inventory.remove(&"sword"))
	assert_true(_inventory.is_empty())
	assert_false(_inventory.remove(&"sword"))


func test_items_keep_pickup_order() -> void:
	_inventory.add(_upgrade(&"c"))
	_inventory.add(_upgrade(&"a"))
	_inventory.add(_upgrade(&"b"))
	var ids: Array[StringName] = []
	for item in _inventory.get_items():
		ids.append(item.id)
	assert_eq(ids, [&"c", &"a", &"b"] as Array[StringName])


func test_round_trip_through_dictionary() -> void:
	var sword := _upgrade(&"sword")
	var axe := _upgrade(&"axe")
	_database.register(sword)
	_database.register(axe)
	_inventory.add(sword)
	_inventory.add(sword)
	_inventory.add(axe)
	var data := _inventory.to_dict()
	assert_eq(data, {"sword": 2, "axe": 1})

	var restored := Inventory.new()
	var unknown := restored.load_dict(data, _database)
	assert_eq(unknown.size(), 0)
	assert_eq(restored.get_count(&"sword"), 2)
	assert_eq(restored.get_count(&"axe"), 1)


func test_load_survives_json_floats_unknown_ids_and_overfull_stacks() -> void:
	_database.register(_upgrade(&"sword", 2))
	# What a JSON round trip of an old or hand-edited save can look like.
	var data := {"sword": 9.0, "removed_item": 1.0}
	var unknown := _inventory.load_dict(data, _database)
	assert_eq(unknown, [&"removed_item"] as Array[StringName])
	assert_eq(_inventory.get_count(&"sword"), 2, "clamped to max_stacks")
	assert_eq(_inventory.get_count(&"removed_item"), 0)


func test_clear_empties_everything() -> void:
	_inventory.add(_upgrade(&"sword"))
	_inventory.clear()
	assert_true(_inventory.is_empty())
	assert_eq(_inventory.get_modifiers().size(), 0)
