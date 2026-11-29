class_name Inventory
extends RefCounted
## The upgrades held during a run, as stacks keyed by upgrade id.
##
## A pure model: no nodes, no UI, no autoloads. RunState owns one and feeds
## its modifiers into the player's [StatSheet].

signal changed

# Insertion-ordered, so the UI lists items in pickup order.
var _items: Dictionary[StringName, UpgradeData] = {}
var _stacks: Dictionary[StringName, int] = {}


func can_add(upgrade: UpgradeData) -> bool:
	if upgrade == null or upgrade.id == &"":
		return false
	return upgrade.max_stacks <= 0 or get_count(upgrade.id) < upgrade.max_stacks


## Adds one stack. Returns false if the upgrade is invalid or already maxed.
func add(upgrade: UpgradeData) -> bool:
	if not can_add(upgrade):
		return false
	_items[upgrade.id] = upgrade
	_stacks[upgrade.id] = get_count(upgrade.id) + 1
	changed.emit()
	return true


## Removes one stack. Returns false if none is held.
func remove(id: StringName) -> bool:
	if get_count(id) <= 0:
		return false
	_stacks[id] -= 1
	if _stacks[id] <= 0:
		_stacks.erase(id)
		_items.erase(id)
	changed.emit()
	return true


func get_count(id: StringName) -> int:
	return _stacks.get(id, 0)


func get_total_count() -> int:
	var total := 0
	for count: int in _stacks.values():
		total += count
	return total


func get_items() -> Array[UpgradeData]:
	var items: Array[UpgradeData] = []
	items.assign(_items.values())
	return items


func is_empty() -> bool:
	return _stacks.is_empty()


func clear() -> void:
	_items.clear()
	_stacks.clear()
	changed.emit()


## Every modifier of every held upgrade, repeated once per stack.
func get_modifiers() -> Array[StatModifier]:
	var result: Array[StatModifier] = []
	for id: StringName in _items:
		for i in _stacks[id]:
			result.append_array(_items[id].modifiers)
	return result


## Serialises to { "upgrade_id": count }.
func to_dict() -> Dictionary:
	var data := {}
	for id: StringName in _stacks:
		data[String(id)] = _stacks[id]
	return data


## Rebuilds from [method to_dict] output, resolving ids through
## [param database]. Returns the ids that could not be resolved (for example
## an upgrade removed from the game since the save was written); those are
## skipped rather than failing the whole load.
func load_dict(data: Dictionary, database: UpgradeDatabase) -> Array[StringName]:
	_items.clear()
	_stacks.clear()
	var unknown: Array[StringName] = []
	for key: Variant in data:
		var id := StringName(str(key))
		var upgrade := database.get_upgrade(id)
		if upgrade == null:
			unknown.append(id)
			continue
		# JSON numbers arrive as floats; anything else is a damaged entry.
		var raw: Variant = data[key]
		var count := int(raw) if raw is float or raw is int else 0
		if upgrade.max_stacks > 0:
			count = mini(count, upgrade.max_stacks)
		if count > 0:
			_items[id] = upgrade
			_stacks[id] = count
	changed.emit()
	return unknown
