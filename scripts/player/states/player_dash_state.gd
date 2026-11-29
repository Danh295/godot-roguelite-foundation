extends PlayerState
## A short, invulnerable burst of speed in a locked direction.

var _time_left: float = 0.0
var _direction: Vector2 = Vector2.RIGHT


func enter(_msg: Dictionary = {}) -> void:
	var move := player.input.get_move_vector()
	# Dashing with no direction held goes where the player is aiming.
	_direction = move.normalized() if move != Vector2.ZERO else player.aim_direction
	_time_left = player.dash_duration
	player.velocity = _direction * player.dash_speed
	player.health.invulnerable = true
	player.dash_trail.emitting = true
	player.visual.punch(0.25, player.dash_duration * 1.5)
	EventBus.player_dashed.emit()


func physics_update(delta: float) -> void:
	player.velocity = _direction * player.dash_speed
	player.move_and_slide()
	_time_left -= delta
	if _time_left <= 0.0:
		transition_to(&"Move")


func exit() -> void:
	player.health.invulnerable = false
	player.dash_trail.emitting = false
	# Keep some momentum so the dash flows into movement instead of stopping dead.
	player.velocity = _direction * player.dash_speed * player.dash_exit_speed_ratio
	player.start_dash_cooldown()
