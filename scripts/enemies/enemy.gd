class_name Enemy
extends CharacterBody2D
## Shared enemy body: applies [EnemyData], offers movement/sensing helpers to
## its states, and reacts to damage. All *behaviour* lives in the states under
## the child StateMachine.
##
## Dependencies are injected by whoever spawns it:
## - [member target]: what to hunt (anything Node2D; optionally with is_dead()).
## - [member path_provider]: pathfinding. Without one it walks straight.

signal died(enemy: Enemy)

const REPATH_INTERVAL: float = 0.35
const WAYPOINT_REACHED_DISTANCE: float = 14.0

@export var data: EnemyData

var target: Node2D
## Callable(from: Vector2, to: Vector2) -> PackedVector2Array of world points.
var path_provider: Callable = Callable()
## Difficulty scaling, set before the node enters the tree.
var health_multiplier: float = 1.0
var damage_multiplier: float = 1.0
## Shared between states so an interrupted attack still respects its cooldown.
var attack_cooldown_left: float = 0.0

var _path: PackedVector2Array = PackedVector2Array()
var _path_index: int = 0
var _repath_left: float = 0.0

@onready var health: HealthComponent = $HealthComponent
@onready var hurtbox: Hurtbox = $Hurtbox
@onready var contact_hitbox: Hitbox = $ContactHitbox
@onready var state_machine: StateMachine = $StateMachine
@onready var visual: ShapeVisual = $Visual
@onready var body_shape: CollisionShape2D = $CollisionShape2D


func _ready() -> void:
	add_to_group(&"enemies")
	collision_layer = Layers.ENEMY_BODY
	# Enemies block each other so a crowd spreads out instead of stacking.
	collision_mask = Layers.WORLD | Layers.ENEMY_BODY
	if data == null:
		push_warning("Enemy '%s' has no EnemyData; using defaults" % name)
		data = EnemyData.new()
	_apply_data()
	health.damaged.connect(_on_damaged)
	health.died.connect(_on_died)
	visual.appear()


func _physics_process(delta: float) -> void:
	attack_cooldown_left = maxf(0.0, attack_cooldown_left - delta)


# --- Sensing ---------------------------------------------------------------

func has_target() -> bool:
	if not is_instance_valid(target):
		return false
	# Duck-typed so targets need not be a Player (decoys, turrets, ...).
	return not (target.has_method(&"is_dead") and target.call(&"is_dead"))


func distance_to_target() -> float:
	return global_position.distance_to(target.global_position) if has_target() else INF


func direction_to_target() -> Vector2:
	return global_position.direction_to(target.global_position) if has_target() else Vector2.ZERO


## True if no world geometry lies between us and the target.
func has_line_of_sight() -> bool:
	if not has_target():
		return false
	var query := PhysicsRayQueryParameters2D.create(global_position, target.global_position, Layers.WORLD)
	return get_world_2d().direct_space_state.intersect_ray(query).is_empty()


# --- Movement helpers (states decide when; these decide how) ----------------

## Accelerates towards [param desired_velocity].
func steer(desired_velocity: Vector2, delta: float) -> void:
	velocity = velocity.move_toward(desired_velocity, data.acceleration * delta)


func brake(delta: float, strength: float = 1.0) -> void:
	velocity = velocity.move_toward(Vector2.ZERO, data.acceleration * strength * delta)


## Steers along a path to [param destination], going straight when it can see it.
func navigate_to(destination: Vector2, speed: float, delta: float) -> void:
	var waypoint := _next_waypoint(destination, delta)
	steer(global_position.direction_to(waypoint) * speed, delta)


func face(direction: Vector2) -> void:
	if direction != Vector2.ZERO:
		visual.rotation = direction.angle()


# --- Internals -------------------------------------------------------------

func _apply_data() -> void:
	health.max_health = data.max_health * health_multiplier
	health.reset()
	contact_hitbox.damage = data.contact_damage * damage_multiplier
	contact_hitbox.source = self
	# Shapes are created here rather than edited in the scene: sub-resources of
	# a PackedScene are shared, so resizing one would resize every instance.
	body_shape.shape = _circle(data.radius)
	($Hurtbox/CollisionShape2D as CollisionShape2D).shape = _circle(data.radius + 2.0)
	($ContactHitbox/CollisionShape2D as CollisionShape2D).shape = _circle(data.radius)
	visual.shape = data.shape
	visual.radius = data.radius
	visual.color = data.color


func _circle(radius: float) -> CircleShape2D:
	var circle := CircleShape2D.new()
	circle.radius = radius
	return circle


func _next_waypoint(destination: Vector2, delta: float) -> Vector2:
	_repath_left -= delta
	if _repath_left <= 0.0:
		_repath_left = REPATH_INTERVAL
		_path = PackedVector2Array()
		_path_index = 0
		# Only pay for pathfinding when the straight line is blocked.
		var query := PhysicsRayQueryParameters2D.create(global_position, destination, Layers.WORLD)
		var blocked := not get_world_2d().direct_space_state.intersect_ray(query).is_empty()
		if blocked and path_provider.is_valid():
			_path = path_provider.call(global_position, destination)
			# The first point is the centre of the cell we already stand in;
			# walking back to it on every repath would make movement stutter.
			_path_index = 1 if _path.size() > 1 else 0
	while _path_index < _path.size() \
			and global_position.distance_to(_path[_path_index]) < WAYPOINT_REACHED_DISTANCE:
		_path_index += 1
	return _path[_path_index] if _path_index < _path.size() else destination


func _on_damaged(info: DamageInfo) -> void:
	velocity += info.knockback * data.knockback_scale
	visual.flash()
	visual.punch()
	EventBus.enemy_hit.emit(self, info)
	if not health.is_dead() and data.stun_time > 0.0 and state_machine.has_state(&"Stunned"):
		state_machine.transition_to(&"Stunned")


func _on_died(_info: DamageInfo) -> void:
	if state_machine.has_state(&"Dead"):
		state_machine.transition_to(&"Dead")
	else:
		queue_free()
	died.emit(self)
	EventBus.enemy_died.emit(self)
