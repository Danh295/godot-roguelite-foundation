extends EnemyState
## Terminal state: stop interacting, play a short collapse, free the node.

@export var fade_time: float = 0.22


func enter(_msg: Dictionary = {}) -> void:
	enemy.collision_layer = 0
	enemy.collision_mask = Layers.WORLD
	# Deferred: we are usually inside the area callback that killed us.
	enemy.hurtbox.set_deferred(&"monitorable", false)
	enemy.contact_hitbox.set_deferred(&"monitoring", false)
	enemy.remove_from_group(&"enemies")
	enemy.visual.collapse(fade_time).chain().tween_callback(enemy.queue_free)


func physics_update(delta: float) -> void:
	# Let the killing blow's knockback carry the body a little.
	enemy.brake(delta, 2.0)
	enemy.move_and_slide()
