class_name StatModifier
extends Resource
## One change to one stat. Upgrades are lists of these.

enum Kind {
	## Added to the base value before percentages.
	FLAT,
	## Fraction of (base + flat) added on top: 0.25 = +25%. Percentages from
	## different sources add together rather than compounding.
	PERCENT,
}

## A [StatIds] constant.
@export var stat: StringName
@export var kind: Kind = Kind.FLAT
@export var value: float = 0.0


## Convenience constructor for tests and code-built modifiers.
static func create(p_stat: StringName, p_kind: Kind, p_value: float) -> StatModifier:
	var modifier := StatModifier.new()
	modifier.stat = p_stat
	modifier.kind = p_kind
	modifier.value = p_value
	return modifier
