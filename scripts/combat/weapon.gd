class_name Weapon
extends Node2D
## Fires [Projectile]s. Used unchanged by the player and by ranged enemies.
##
## Knows nothing about stats or input: its owner writes the numbers below and
## calls [method try_fire].

signal fired(direction: Vector2)

@export var projectile_scene: PackedScene
@export var team: Layers.Team = Layers.Team.PLAYER
@export var damage: float = 1.0
## Shots per second.
@export var fire_rate: float = 4.0
@export var projectile_speed: float = 620.0
@export var projectile_count: int = 1
## Degrees between neighbouring projectiles of one volley.
@export var spread_degrees: float = 10.0
@export var projectile_lifetime: float = 1.3
@export var pierce: int = 0
@export var knockback: float = 140.0
@export_range(0.0, 1.0) var crit_chance: float = 0.0
@export var projectile_color: Color = Color(1.0, 0.9, 0.4)
## Distance from our origin at which projectiles appear.
@export var muzzle_offset: float = 16.0

## Where projectiles are parented. Resolved lazily; assign to override.
var projectile_parent: Node

var _cooldown: float = 0.0


func _physics_process(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)


func can_fire() -> bool:
	return _cooldown <= 0.0 and projectile_scene != null


## Fires if the cooldown allows. Returns whether a volley was fired.
func try_fire(direction: Vector2) -> bool:
	if not can_fire() or direction == Vector2.ZERO:
		return false
	fire(direction)
	_cooldown = 1.0 / maxf(fire_rate, 0.01)
	return true


## Fires immediately, ignoring the cooldown (enemy attack states pace themselves).
func fire(direction: Vector2) -> void:
	if projectile_scene == null:
		return
	var parent := _resolve_parent()
	var count := maxi(1, projectile_count)
	for i in count:
		var offset := deg_to_rad(spread_degrees) * (i - (count - 1) / 2.0)
		var shot_direction := direction.normalized().rotated(offset)
		var projectile := projectile_scene.instantiate() as Projectile
		projectile.team = team
		projectile.damage = damage
		projectile.knockback_force = knockback
		projectile.crit_chance = crit_chance
		projectile.pierce = pierce
		projectile.lifetime = projectile_lifetime
		projectile.color = projectile_color
		projectile.velocity = shot_direction * projectile_speed
		projectile.source = owner if owner != null else get_parent()
		parent.add_child(projectile)
		projectile.global_position = global_position + shot_direction * muzzle_offset
	fired.emit(direction)


func _resolve_parent() -> Node:
	if is_instance_valid(projectile_parent):
		return projectile_parent
	# Levels expose a container in this group so bullets die with the level.
	var container := get_tree().get_first_node_in_group(&"projectile_container")
	if container != null:
		return container
	return get_tree().current_scene if get_tree().current_scene != null else get_tree().root
