class_name BotPlayerInput
extends ScriptedPlayerInput
## A crude autoplayer: kites the nearest enemy, shoots it, dashes now and
## then, and walks to [member goal] when nothing is left to fight.
##
## It exists to exercise the real game loop unattended (see soak_test.gd),
## not to play well.

## Callable(from: Vector2, to: Vector2) -> PackedVector2Array, e.g. Level.find_path.
var navigator: Callable = Callable()
## Where to go when there are no enemies (the level exit).
var goal: Vector2 = Vector2.INF
var preferred_distance: float = 210.0

var _dash_left: float = 1.5


func _physics_process(delta: float) -> void:
	var body := get_parent() as Node2D
	if body == null:
		return
	var enemy := _nearest_enemy(body)
	if enemy != null:
		var to_enemy := enemy.global_position - body.global_position
		var distance := to_enemy.length()
		var sees_enemy := _has_line_of_sight(body, enemy.global_position)
		aim = to_enemy
		shoot_held = sees_enemy and distance < 520.0
		# Kiting around a wall would mean shooting the wall forever.
		if not sees_enemy or distance > preferred_distance + 60.0:
			move = _direction_to(body, enemy.global_position)
		elif distance < preferred_distance - 60.0:
			move = -to_enemy.normalized()
		else:
			move = to_enemy.orthogonal().normalized()
	else:
		shoot_held = false
		var has_goal := goal.is_finite() and body.global_position.distance_to(goal) > 10.0
		move = _direction_to(body, goal) if has_goal else Vector2.ZERO

	_dash_left -= delta
	if _dash_left <= 0.0:
		_dash_left = randf_range(1.5, 3.0)
		press(&"dash")


func _nearest_enemy(body: Node2D) -> Node2D:
	var nearest: Node2D = null
	var nearest_distance := INF
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var candidate := node as Node2D
		if candidate == null:
			continue
		var distance := body.global_position.distance_squared_to(candidate.global_position)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = candidate
	return nearest


func _has_line_of_sight(body: Node2D, point: Vector2) -> bool:
	var query := PhysicsRayQueryParameters2D.create(body.global_position, point, Layers.WORLD)
	return body.get_world_2d().direct_space_state.intersect_ray(query).is_empty()


func _direction_to(body: Node2D, point: Vector2) -> Vector2:
	if navigator.is_valid():
		var path: PackedVector2Array = navigator.call(body.global_position, point)
		# path[0] is the cell we are standing in; steer for the one after it.
		if path.size() > 1:
			return body.global_position.direction_to(path[1])
	return body.global_position.direction_to(point)
