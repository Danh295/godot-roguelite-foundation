extends EnemyState
## Runs at the target; optionally hands over to an attack state when close.

## State entered when in range, off cooldown and in sight. Empty = never
## attacks (pure contact-damage enemy).
@export var attack_state: StringName = &""
@export var attack_range: float = 90.0
## State entered when the target is lost (dead or freed).
@export var idle_state: StringName = &"Idle"


func physics_update(delta: float) -> void:
	if not enemy.has_target():
		transition_to(idle_state)
		return
	enemy.navigate_to(enemy.target.global_position, enemy.data.move_speed, delta)
	enemy.face(enemy.velocity)
	enemy.move_and_slide()
	if attack_state != &"" and enemy.attack_cooldown_left <= 0.0 \
			and enemy.distance_to_target() <= attack_range and enemy.has_line_of_sight():
		transition_to(attack_state)
