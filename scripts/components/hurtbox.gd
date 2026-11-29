class_name Hurtbox
extends Area2D
## The area that can be hit. Forwards hits to a [HealthComponent].
##
## Passive by design: it never scans for anything. Hitboxes find hurtboxes.

## Emitted only for hits that dealt damage.
signal hit_received(info: DamageInfo)

@export var team: Layers.Team = Layers.Team.ENEMY
@export var health: HealthComponent


func _ready() -> void:
	collision_layer = Layers.hurtbox_layer(team)
	collision_mask = 0
	monitoring = false
	monitorable = true


## Called by a [Hitbox]. Returns the damage dealt.
func receive_hit(info: DamageInfo) -> float:
	if health == null:
		return 0.0
	var dealt := health.apply_damage(info)
	if dealt > 0.0:
		hit_received.emit(info)
	return dealt
