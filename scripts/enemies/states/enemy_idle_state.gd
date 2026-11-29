extends EnemyState
## Stands still until the target comes within aggro range and into view.

## State entered once the target is noticed.
@export var wake_state: StringName = &"Chase"
## Seconds between sight checks; idle enemies are the majority, keep them cheap.
@export var check_interval: float = 0.2

var _check_left: float = 0.0


func enter(_msg: Dictionary = {}) -> void:
	# Stagger checks so a room of enemies does not raycast on the same frame.
	_check_left = randf() * check_interval


func physics_update(delta: float) -> void:
	enemy.brake(delta)
	enemy.move_and_slide()
	_check_left -= delta
	if _check_left > 0.0:
		return
	_check_left = check_interval
	# has_state: the bare base scene has an Idle state but nothing to wake into.
	if machine.has_state(wake_state) and enemy.distance_to_target() <= enemy.data.aggro_range \
			and enemy.has_line_of_sight():
		transition_to(wake_state)
