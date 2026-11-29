extends PlayerState
## Default state: run, shoot, and start a dash.


func physics_update(delta: float) -> void:
	player.apply_movement(player.input.get_move_vector(), delta)
	player.move_and_slide()

	# Holding fires continuously; a buffered tap covers the case where the
	# button was pressed and released just before the weapon was ready.
	if player.input.is_shoot_held() or player.buffer.is_buffered(&"shoot"):
		if player.try_shoot():
			player.buffer.consume(&"shoot")

	# Check legality first so an early press stays buffered until it is legal.
	if player.can_dash() and player.buffer.consume(&"dash"):
		transition_to(&"Dash")
