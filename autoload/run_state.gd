extends Node
## State of the current run, plus lifetime ("meta") statistics.
##
## Lives in an autoload because it must survive level swaps and the trip
## through the main menu. It owns the upgrade database, the inventory and the
## player's stat sheet, and registers itself with SaveManager.

signal run_started
signal coins_changed(coins: int)
signal floor_changed(floor_index: int)
signal inventory_changed

const UPGRADE_DIRECTORY: String = "res://resources/upgrades"
const BASE_STATS: BaseStats = preload("res://resources/player/player_base_stats.tres")
## Fraction of coins kept after dying.
const DEATH_COIN_KEEP_RATIO: float = 0.5
# JSON stores numbers as doubles; stay well inside exact-integer range.
const _MAX_SEED: int = 2147483647

var database: UpgradeDatabase = UpgradeDatabase.new()
var inventory: Inventory = Inventory.new()
var stats: StatSheet

var is_active: bool = false
## 0-based index into the RunConfig's level sequence.
var floor_index: int = 0
var run_seed: int = 0
var coins: int = 0
var kills: int = 0
## Player health at the last checkpoint. Negative means "full".
var player_health: float = -1.0

# Meta progression (persists across runs).
var best_floor: int = 0
var total_kills: int = 0
var deaths: int = 0

var _rerolls_this_floor: int = 0


func _ready() -> void:
	database.load_directory(UPGRADE_DIRECTORY)
	stats = StatSheet.new(BASE_STATS.values)
	inventory.changed.connect(_on_inventory_changed)
	SaveManager.register_section(&"run", _save_run, _load_run)
	SaveManager.register_section(&"meta", _save_meta, _load_meta)
	EventBus.pickup_collected.connect(_on_pickup_collected)
	EventBus.enemy_died.connect(_on_enemy_died)


## Resets run data (meta statistics are kept). Pass a seed for a reproducible run.
func start_new_run(new_seed: int = -1) -> void:
	is_active = true
	floor_index = 0
	run_seed = new_seed if new_seed >= 0 else randi() % _MAX_SEED
	coins = 0
	kills = 0
	player_health = -1.0
	_rerolls_this_floor = 0
	inventory.clear()
	coins_changed.emit(coins)
	floor_changed.emit(floor_index)
	run_started.emit()


## Deterministic per-floor seed: retrying a floor replays the same layout.
func get_floor_seed() -> int:
	return hash([run_seed, floor_index]) % _MAX_SEED


func advance_floor() -> void:
	floor_index += 1
	_rerolls_this_floor = 0
	best_floor = maxi(best_floor, floor_index)
	floor_changed.emit(floor_index)


# --- Coins -----------------------------------------------------------------

func add_coins(amount: int) -> void:
	if amount == 0:
		return
	coins = maxi(0, coins + amount)
	coins_changed.emit(coins)


## Returns false and changes nothing if the player cannot afford it.
func spend_coins(amount: int) -> bool:
	if amount > coins:
		return false
	add_coins(-amount)
	return true


func apply_death_penalty() -> void:
	deaths += 1
	player_health = -1.0
	var kept := int(coins * DEATH_COIN_KEEP_RATIO)
	add_coins(kept - coins)


# --- Upgrades --------------------------------------------------------------

## Adds an upgrade to the inventory and announces it. Returns false if maxed.
func add_upgrade(upgrade: UpgradeData) -> bool:
	if not inventory.add(upgrade):
		return false
	EventBus.upgrade_acquired.emit(upgrade)
	return true


## Seeded by run, floor and reroll count, so reloading a save offers the same
## upgrades (no save-scumming) while a paid reroll offers different ones.
func roll_upgrade_choices(count: int = 3) -> Array[UpgradeData]:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([run_seed, floor_index, _rerolls_this_floor, "upgrades"])
	return database.roll_choices(rng, count, inventory)


func get_reroll_cost() -> int:
	return 5 * (_rerolls_this_floor + 1)


## Pays for a reroll. The next [method roll_upgrade_choices] differs.
func try_reroll() -> bool:
	if not spend_coins(get_reroll_cost()):
		return false
	_rerolls_this_floor += 1
	return true


# --- Internals -------------------------------------------------------------

func _on_inventory_changed() -> void:
	stats.set_modifiers(inventory.get_modifiers())
	inventory_changed.emit()


func _on_pickup_collected(kind: StringName, amount: int, _at: Vector2) -> void:
	if kind == &"coin":
		add_coins(roundi(amount * stats.get_stat(StatIds.COIN_GAIN, 1.0)))


func _on_enemy_died(_enemy: Node2D) -> void:
	kills += 1
	total_kills += 1


func _save_run() -> Dictionary:
	return {
		"active": is_active,
		"floor": floor_index,
		"seed": run_seed,
		"coins": coins,
		"kills": kills,
		"player_health": player_health,
		"rerolls": _rerolls_this_floor,
		"inventory": inventory.to_dict(),
	}


func _load_run(data: Dictionary) -> void:
	# Every value is cast: JSON hands back floats, and a hand-edited or
	# older file may be missing keys.
	var active: Variant = data.get("active")
	is_active = active is bool and active
	floor_index = maxi(0, int(_number(data, "floor", 0.0)))
	run_seed = int(_number(data, "seed", 0.0))
	coins = maxi(0, int(_number(data, "coins", 0.0)))
	kills = maxi(0, int(_number(data, "kills", 0.0)))
	player_health = _number(data, "player_health", -1.0)
	_rerolls_this_floor = maxi(0, int(_number(data, "rerolls", 0.0)))
	var stacks: Variant = data.get("inventory", {})
	var unknown := inventory.load_dict(stacks as Dictionary if stacks is Dictionary else {}, database)
	if not unknown.is_empty():
		push_warning("RunState: save referenced unknown upgrades, skipped: %s" % [unknown])
	coins_changed.emit(coins)
	floor_changed.emit(floor_index)


func _save_meta() -> Dictionary:
	return {"best_floor": best_floor, "total_kills": total_kills, "deaths": deaths}


func _load_meta(data: Dictionary) -> void:
	best_floor = maxi(0, int(_number(data, "best_floor", 0.0)))
	total_kills = maxi(0, int(_number(data, "total_kills", 0.0)))
	deaths = maxi(0, int(_number(data, "deaths", 0.0)))


## Reads a number from loaded data, tolerating a missing key or a value of
## the wrong type (null, string, list) in a hand-edited or damaged file.
func _number(data: Dictionary, key: String, fallback: float) -> float:
	var value: Variant = data.get(key)
	return float(value) if value is float or value is int else fallback
