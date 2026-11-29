class_name UpgradeDatabase
extends RefCounted
## Registry of every [UpgradeData], discovered by scanning a folder.
##
## Scanning (instead of a hand-maintained list) is what makes "add a .tres,
## get an item" true: there is no second place to register it.

var _by_id: Dictionary[StringName, UpgradeData] = {}


## Loads every UpgradeData under [param path]. Returns how many were added.
func load_directory(path: String) -> int:
	var files := DirAccess.get_files_at(path)
	# Sorted so offers are reproducible from a seed on every platform.
	files.sort()
	var added := 0
	for file in files:
		# Exported builds list resources as "name.tres.remap".
		var resource_file := file.trim_suffix(".remap")
		if resource_file.get_extension() not in ["tres", "res"]:
			continue
		var upgrade := load(path.path_join(resource_file)) as UpgradeData
		if upgrade != null and register(upgrade):
			added += 1
	return added


## Adds one upgrade. Rejects empty and duplicate ids, because ids are save keys.
func register(upgrade: UpgradeData) -> bool:
	if upgrade == null or upgrade.id == &"":
		push_warning("UpgradeDatabase: ignoring an upgrade with an empty id (%s)" % (upgrade.resource_path if upgrade != null else "null"))
		return false
	if _by_id.has(upgrade.id):
		push_warning("UpgradeDatabase: duplicate upgrade id '%s' (%s)" % [upgrade.id, upgrade.resource_path])
		return false
	_by_id[upgrade.id] = upgrade
	return true


func get_upgrade(id: StringName) -> UpgradeData:
	return _by_id.get(id)


func get_all() -> Array[UpgradeData]:
	var all: Array[UpgradeData] = []
	all.assign(_by_id.values())
	return all


func size() -> int:
	return _by_id.size()


## Picks up to [param count] distinct upgrades, weighted by rarity, skipping
## any that [param inventory] already holds at max stacks.
func roll_choices(rng: RandomNumberGenerator, count: int, inventory: Inventory = null) -> Array[UpgradeData]:
	var pool: Array[UpgradeData] = []
	for upgrade in get_all():
		if inventory == null or inventory.can_add(upgrade):
			pool.append(upgrade)
	var choices: Array[UpgradeData] = []
	while choices.size() < count and not pool.is_empty():
		var weights := PackedFloat32Array()
		for upgrade in pool:
			weights.append(upgrade.get_weight())
		var index := rng.rand_weighted(weights)
		choices.append(pool[index])
		pool.remove_at(index)
	return choices
