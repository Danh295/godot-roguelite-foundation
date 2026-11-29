class_name StatSheet
extends RefCounted
## Computes final stat values from base values plus modifiers.
##
## Formula per stat: (base + sum of FLAT) * (1 + sum of PERCENT), then floored
## by [constant StatIds.MINIMUMS]. Additive percentages keep stacking linear
## and predictable as the item pool grows.

signal changed

var _base: Dictionary[StringName, float] = {}
var _flat: Dictionary[StringName, float] = {}
var _percent: Dictionary[StringName, float] = {}


func _init(base_values: Dictionary[StringName, float] = {}) -> void:
	_base = base_values.duplicate()


func get_base(stat: StringName, fallback: float = 0.0) -> float:
	return _base.get(stat, fallback)


func set_base(stat: StringName, value: float) -> void:
	_base[stat] = value
	changed.emit()


## Final value of [param stat]. [param fallback] is the base used when the
## stat has no base value at all.
func get_stat(stat: StringName, fallback: float = 0.0) -> float:
	var flat: float = _flat.get(stat, 0.0)
	var percent: float = _percent.get(stat, 0.0)
	var value := (get_base(stat, fallback) + flat) * (1.0 + percent)
	return maxf(value, StatIds.MINIMUMS.get(stat, 0.0))


## Replaces all modifiers. Rebuilding from the full list (rather than applying
## deltas) means the sheet can never drift out of sync with the inventory.
func set_modifiers(modifiers: Array[StatModifier]) -> void:
	_flat.clear()
	_percent.clear()
	for modifier in modifiers:
		if modifier == null or modifier.stat == &"":
			continue
		var bucket := _flat if modifier.kind == StatModifier.Kind.FLAT else _percent
		bucket[modifier.stat] = bucket.get(modifier.stat, 0.0) + modifier.value
	changed.emit()
