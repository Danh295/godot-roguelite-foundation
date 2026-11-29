extends EnemyState
## Ranged positioning: approach to a preferred distance, back off when
## crowded, strafe in between, and hand over to an attack state when ready.

@export var attack_state: StringName = &"Shoot"
@export var idle_state: StringName = &"Idle"
@export var preferred_distance: float = 250.0
## Half-width of the comfortable band around [member preferred_distance].
@export var tolerance: float = 50.0
@export var strafe_speed_ratio: float = 0.6

var _strafe_sign: float = 1.0
var _strafe_flip_left: float = 0.0


func enter(_msg: Dictionary = {}) -> void:
	_strafe_sign = 1.0 if randf() < 0.5 else -1.0
	_strafe_flip_left = randf_range(0.8, 2.0)


func physics_update(delta: float) -> void:
	if not enemy.has_target():
		transition_to(idle_state)
		return
	var distance := enemy.distance_to_target()
	var to_target := enemy.direction_to_target()
	var sees_target := enemy.has_line_of_sight()
	var speed := enemy.data.move_speed

	if not sees_target or distance > preferred_distance + tolerance:
		enemy.navigate_to(enemy.target.global_position, speed, delta)
	elif distance < preferred_distance - tolerance:
		enemy.steer(-to_target * speed, delta)
	else:
		_strafe_flip_left -= delta
		if _strafe_flip_left <= 0.0:
			_strafe_sign = -_strafe_sign
			_strafe_flip_left = randf_range(0.8, 2.0)
		enemy.steer(to_target.orthogonal() * _strafe_sign * speed * strafe_speed_ratio, delta)

	enemy.face(to_target)
	enemy.move_and_slide()
	# Sliding along a wall while strafing looks stuck; turn around instead.
	if enemy.is_on_wall():
		_strafe_sign = -_strafe_sign

	if sees_target and enemy.attack_cooldown_left <= 0.0 \
			and distance <= preferred_distance + tolerance * 2.0:
		transition_to(attack_state)
