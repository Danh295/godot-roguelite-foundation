class_name Level
extends Node2D
## Contract and shared logic for every level, handcrafted or generated.
##
## A level scene inherits scenes/levels/level_base.tscn, which provides the
## nodes this script expects: Enemies, Pickups, Projectiles, PlayerSpawn, Exit.
## Handcrafted levels just place walls and enemies; generated levels override
## [method _build]. Either way this script tracks the enemies, drops loot and
## unlocks the exit.

## All enemies are dead.
signal cleared
## The player used the (unlocked) exit.
signal exit_reached

@export var pickup_scene: PackedScene

var definition: LevelDefinition
var floor_number: int = 0
var level_seed: int = 0
var rng: RandomNumberGenerator = RandomNumberGenerator.new()

var _alive: int = 0
var _target: Node2D

@onready var enemies: Node2D = $Enemies
@onready var pickups: Node2D = $Pickups
@onready var projectiles: Node2D = $Projectiles
@onready var player_spawn: Marker2D = $PlayerSpawn
@onready var exit: ExitPortal = $Exit


## Called by whoever instantiates the level, before it enters the tree.
func setup(p_definition: LevelDefinition, p_floor_number: int, p_seed: int) -> void:
	definition = p_definition
	floor_number = p_floor_number
	level_seed = p_seed


func _ready() -> void:
	rng.seed = level_seed
	# Weapons look this group up so bullets are freed together with the level.
	projectiles.add_to_group(&"projectile_container")
	_build()
	for child in enemies.get_children():
		if child is Enemy:
			_register_enemy(child as Enemy)
	exit.entered.connect(func() -> void: exit_reached.emit())
	exit.set_locked(_alive > 0)


## Override to construct geometry and spawn enemies before the level starts.
func _build() -> void:
	pass


## Points every enemy (current and future) at [param target].
func set_target(target: Node2D) -> void:
	_target = target
	for child in enemies.get_children():
		if child is Enemy:
			(child as Enemy).target = target


func get_player_spawn() -> Vector2:
	return player_spawn.global_position


func get_enemies_alive() -> int:
	return _alive


## World-space path between two points. The base level has no navigation
## data and returns an empty path, which enemies treat as "walk straight".
func find_path(_from: Vector2, _to: Vector2) -> PackedVector2Array:
	return PackedVector2Array()


## Instantiates, scales, wires and registers one enemy.
func spawn_enemy(scene: PackedScene, at: Vector2, data_override: EnemyData = null) -> Enemy:
	var enemy := scene.instantiate() as Enemy
	if enemy == null:
		push_error("Level: spawn scene '%s' is not an Enemy" % scene.resource_path)
		return null
	if data_override != null:
		enemy.data = data_override
	if definition != null:
		enemy.health_multiplier = definition.get_health_multiplier(floor_number)
		enemy.damage_multiplier = definition.get_damage_multiplier(floor_number)
	enemy.position = at
	enemy.target = _target
	enemies.add_child(enemy)
	_register_enemy(enemy)
	exit.set_locked(true)
	return enemy


func _register_enemy(enemy: Enemy) -> void:
	# Generated levels register on spawn and _ready() then walks the children:
	# never count one enemy twice.
	if enemy.died.is_connected(_on_enemy_died):
		return
	_alive += 1
	enemy.path_provider = find_path
	enemy.target = _target
	enemy.died.connect(_on_enemy_died)


func _on_enemy_died(enemy: Enemy) -> void:
	_alive -= 1
	_drop_loot(enemy)
	if _alive <= 0:
		exit.set_locked(false)
		cleared.emit()
		EventBus.level_cleared.emit()


func _drop_loot(enemy: Enemy) -> void:
	if pickup_scene == null:
		return
	for i in rng.randi_range(enemy.data.coins_min, enemy.data.coins_max):
		_spawn_pickup(&"coin", enemy.global_position)
	if rng.randf() < enemy.data.heart_chance:
		_spawn_pickup(&"health", enemy.global_position)


func _spawn_pickup(kind: StringName, at: Vector2) -> void:
	var pickup := pickup_scene.instantiate() as Pickup
	pickup.kind = kind
	pickup.position = pickups.to_local(at)
	# A little burst so drops fan out instead of stacking on one pixel.
	pickup.velocity = Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(40.0, 150.0)
	# Added immediately, even though we are inside a physics callback: a
	# pickup has no physics object, and deferring would leak it if the level
	# is freed before the deferred call runs.
	pickups.add_child(pickup)
