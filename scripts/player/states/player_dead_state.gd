extends PlayerState
## No control, no collisions, until Player.revive() moves us back to Move.


func enter(_msg: Dictionary = {}) -> void:
	player.velocity = Vector2.ZERO
	player.buffer.clear()
	player.visual.visible = false
	# Deferred: we may be inside the physics callback that delivered the hit.
	player.hurtbox.set_deferred(&"monitorable", false)


func exit() -> void:
	player.visual.visible = true
	player.hurtbox.set_deferred(&"monitorable", true)
