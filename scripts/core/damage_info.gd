class_name DamageInfo
extends RefCounted
## Value object describing one hit, passed Hitbox -> Hurtbox -> HealthComponent.
##
## A dedicated type (rather than a bare float) means knockback, crits, sources
## and future fields such as damage types travel without changing signatures.

var amount: float = 0.0
## Impulse applied to the victim, in pixels/second.
var knockback: Vector2 = Vector2.ZERO
## Who is responsible (the shooter, not the bullet). May be null or freed.
var source: Node = null
var is_crit: bool = false
## World position of the impact, for FX.
var position: Vector2 = Vector2.ZERO


func _init(p_amount: float = 0.0, p_knockback: Vector2 = Vector2.ZERO, p_source: Node = null) -> void:
	amount = p_amount
	knockback = p_knockback
	source = p_source
