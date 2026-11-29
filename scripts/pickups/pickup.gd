class_name Pickup
extends Node2D
## A collectable that flies to the player once inside their pickup radius.
##
## Deliberately not a physics object: a distance check per pickup is cheaper
## than an Area2D each, and loot should never get stuck behind collision.
## What a pickup *does* is decided by listeners of EventBus.pickup_collected
## (RunState banks coins, Player heals), so new kinds need no changes here.

const _COLORS: Dictionary[StringName, Color] = {
	&"coin": Color(1.0, 0.85, 0.3),
	&"health": Color(1.0, 0.35, 0.45),
}

## &"coin" or &"health" out of the box; any StringName works.
@export var kind: StringName = &"coin"
@export var amount: int = 1
@export var magnet_speed: float = 560.0
@export var collect_distance: float = 16.0
## Seconds after spawning before it can be attracted, so drops are seen.
@export var arm_delay: float = 0.25

## Initial scatter velocity, set by the spawner.
var velocity: Vector2 = Vector2.ZERO

var _age: float = 0.0
var _collector: Node2D


func _physics_process(delta: float) -> void:
	_age += delta
	position += velocity * delta
	velocity = velocity.move_toward(Vector2.ZERO, 500.0 * delta)
	# A gentle bob so loot reads as "alive" against the floor.
	scale = Vector2.ONE * (1.0 + 0.12 * sin(_age * 7.0))
	if _age < arm_delay:
		return
	var collector := _get_collector()
	if collector == null:
		return
	var distance := global_position.distance_to(collector.global_position)
	if distance <= collect_distance:
		_collect()
		return
	# Duck-typed: anything in the "player" group with a pickup_radius works.
	var radius: float = collector.get(&"pickup_radius") if collector.get(&"pickup_radius") != null else 80.0
	if distance <= radius:
		# Faster the closer it gets, so it cannot orbit the player forever.
		var pull := magnet_speed * (1.5 - distance / radius)
		global_position = global_position.move_toward(collector.global_position, pull * delta)


func _draw() -> void:
	var color: Color = _COLORS.get(kind, Color.WHITE)
	if kind == &"health":
		draw_rect(Rect2(-3.0, -8.0, 6.0, 16.0), color)
		draw_rect(Rect2(-8.0, -3.0, 16.0, 6.0), color)
	else:
		var diamond := PackedVector2Array([Vector2(0, -7), Vector2(6, 0), Vector2(0, 7), Vector2(-6, 0)])
		draw_colored_polygon(diamond, color)
		draw_line(Vector2(-2, -2), Vector2(1, -5), Color(1, 1, 1, 0.8), 1.5)


func _get_collector() -> Node2D:
	if not is_instance_valid(_collector):
		_collector = get_tree().get_first_node_in_group(&"player") as Node2D
	if _collector != null and _collector.has_method(&"is_dead") and _collector.call(&"is_dead"):
		return null
	return _collector


func _collect() -> void:
	EventBus.pickup_collected.emit(kind, amount, global_position)
	queue_free()
