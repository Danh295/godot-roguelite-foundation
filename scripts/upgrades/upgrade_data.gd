class_name UpgradeData
extends Resource
## One collectable upgrade, defined entirely as data.
##
## Drop a .tres of this type into res://resources/upgrades/ and it is in the
## game: the database discovers it, the choice screen offers it, the inventory
## stacks it and the save file stores it by [member id].

enum Rarity { COMMON, RARE, EPIC }

## Relative chance of being offered.
const RARITY_WEIGHTS: Dictionary[Rarity, float] = {
	Rarity.COMMON: 60.0,
	Rarity.RARE: 30.0,
	Rarity.EPIC: 10.0,
}
const RARITY_NAMES: Dictionary[Rarity, String] = {
	Rarity.COMMON: "Common",
	Rarity.RARE: "Rare",
	Rarity.EPIC: "Epic",
}
const _STAT_LABELS: Dictionary[StringName, String] = {
	StatIds.MAX_HEALTH: "Max Health",
	StatIds.MOVE_SPEED: "Move Speed",
	StatIds.DAMAGE: "Damage",
	StatIds.FIRE_RATE: "Fire Rate",
	StatIds.PROJECTILE_SPEED: "Projectile Speed",
	StatIds.PROJECTILE_COUNT: "Projectiles",
	StatIds.PIERCE: "Pierce",
	StatIds.KNOCKBACK: "Knockback",
	StatIds.CRIT_CHANCE: "Crit Chance",
	StatIds.DASH_COOLDOWN: "Dash Cooldown",
	StatIds.PICKUP_RADIUS: "Pickup Radius",
	StatIds.COIN_GAIN: "Coin Gain",
}
## Stats stored as a 0..1 fraction; shown as percentage points when flat.
const _FRACTION_STATS: Array[StringName] = [StatIds.CRIT_CHANCE]

## Unique, stable key. Used in save files: never rename a shipped id.
@export var id: StringName
@export var display_name: String = ""
## Optional flavour text. The stat lines are generated, so this may stay empty.
@export_multiline var description: String = ""
@export var color: Color = Color(0.5, 0.8, 1.0)
@export var rarity: Rarity = Rarity.COMMON
## How many copies one run may hold. 0 = unlimited.
@export var max_stacks: int = 5
@export var modifiers: Array[StatModifier] = []
## Health restored at the moment of pickup.
@export var heal_on_pickup: float = 0.0


func get_weight() -> float:
	return RARITY_WEIGHTS.get(rarity, 1.0)


## Human-readable stat lines such as "+25% Damage", generated from
## [member modifiers] so the text can never disagree with the numbers.
func describe_modifiers() -> PackedStringArray:
	var lines := PackedStringArray()
	for modifier in modifiers:
		if modifier == null:
			continue
		var label: String = _STAT_LABELS.get(modifier.stat, String(modifier.stat).capitalize())
		var as_percent := modifier.kind == StatModifier.Kind.PERCENT or modifier.stat in _FRACTION_STATS
		var amount := modifier.value * 100.0 if as_percent else modifier.value
		var number := ("%+d" % roundi(amount)) if is_equal_approx(amount, roundf(amount)) else ("%+.1f" % amount)
		lines.append("%s%s %s" % [number, "%" if as_percent else "", label])
	if heal_on_pickup > 0.0:
		lines.append("Heals %d" % roundi(heal_on_pickup))
	return lines
