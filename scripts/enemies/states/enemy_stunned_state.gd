extends EnemyState
## Brief hit-stun: slides with its knockback, then resumes.
## Entered by Enemy on every non-lethal hit when EnemyData.stun_time > 0.

@export var next_state: StringName = &"Chase"

var _time_left: float = 0.0


func enter(_msg: Dictionary = {}) -> void:
	_time_left = enemy.data.stun_time


func physics_update(delta: float) -> void:
	enemy.brake(delta, 1.5)
	enemy.move_and_slide()
	_time_left -= delta
	if _time_left <= 0.0:
		# Fall back gracefully if this enemy was assembled without that state.
		transition_to(next_state if machine.has_state(next_state) else &"Idle")
