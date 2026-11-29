class_name Player
extends CharacterBody2D
## The player avatar: movement feel, aiming, dash bookkeeping and stat wiring.
##
## Behaviour per state lives in the child StateMachine (Move / Dash / Dead).
## This script holds what the states share. It emits EventBus events but never
## calls audio, UI or game-feel code.
##
## Runs standalone (F6): with no injected [StatSheet] it builds one from
## [member base_stats].

signal died

@export var base_stats: BaseStats

@export_group("Movement")
@export var acceleration: float = 2600.0
@export var friction: float = 2200.0
## Acceleration multiplier while input opposes current velocity. Makes
## reversing direction feel immediate without making top speed twitchy.
@export var turn_boost: float = 1.8

@export_group("Dash")
@export var dash_speed: float = 760.0
@export var dash_duration: float = 0.16
## Fraction of dash speed kept when the dash ends.
@export_range(0.0, 1.0) var dash_exit_speed_ratio: float = 0.45

@export_group("Feel")
## Seconds an early dash/shoot press is remembered.
@export var input_buffer_time: float = 0.12
## Seconds of invulnerability after taking a hit.
@export var hurt_invulnerability: float = 0.7
## Speed (px/s) kicked back per shot.
@export var recoil: float = 26.0

var stats: StatSheet
var buffer: InputBuffer
var input: PlayerInput
var aim_direction: Vector2 = Vector2.RIGHT
var dash_cooldown_left: float = 0.0
## Read by pickups to decide when to fly towards us.
var pickup_radius: float = 80.0

@onready var health: HealthComponent = $HealthComponent
@onready var hurtbox: Hurtbox = $Hurtbox
@onready var weapon: Weapon = $Weapon
@onready var state_machine: StateMachine = $StateMachine
@onready var visual: ShapeVisual = $Visual
@onready var camera: ShakeCamera = $Camera
@onready var dash_trail: CPUParticles2D = $DashTrail


func _ready() -> void:
	add_to_group(&"player")
	collision_layer = Layers.PLAYER_BODY
	collision_mask = Layers.WORLD
	buffer = InputBuffer.new(input_buffer_time)
	if input == null:
		input = $Input as PlayerInput
	input.action_pressed.connect(buffer.press)

	health.invulnerability_time = hurt_invulnerability
	health.damaged.connect(_on_damaged)
	health.died.connect(_on_died)
	health.health_changed.connect(_on_health_changed)
	weapon.fired.connect(_on_weapon_fired)
	EventBus.pickup_collected.connect(_on_pickup_collected)
	EventBus.upgrade_acquired.connect(_on_upgrade_acquired)

	if stats == null:
		var base: Dictionary[StringName, float] = {}
		if base_stats != null:
			base = base_stats.values
		stats = StatSheet.new(base)
	stats.changed.connect(_apply_stats)
	_apply_stats()
	health.reset()
	EventBus.player_spawned.emit(self)


func _physics_process(delta: float) -> void:
	buffer.tick(delta)
	dash_cooldown_left = maxf(0.0, dash_cooldown_left - delta)
	if is_dead():
		return
	aim_direction = input.get_aim_direction(self, aim_direction)
	visual.rotation = aim_direction.angle()
	camera.look_direction = aim_direction
	# Blink while post-hit invulnerable (but not during the dash, which has
	# its own trail) so the player can read their safety window.
	var blinking := health.is_invulnerable() and not health.invulnerable
	visual.modulate.a = 0.35 if blinking and fmod(Time.get_ticks_msec() / 1000.0, 0.16) < 0.08 else 1.0


## Injects the stat sheet to use (typically RunState's, so upgrades persist
## across levels). Safe to call before or after the node is ready.
func setup(sheet: StatSheet) -> void:
	if stats != null and stats.changed.is_connected(_apply_stats):
		stats.changed.disconnect(_apply_stats)
	stats = sheet
	if is_node_ready():
		stats.changed.connect(_apply_stats)
		_apply_stats()


## Swaps the input source (tests, bots, replays). Takes ownership of [param new_input].
func set_input(new_input: PlayerInput) -> void:
	if input != null:
		if buffer != null and input.action_pressed.is_connected(buffer.press):
			input.action_pressed.disconnect(buffer.press)
		input.queue_free()
	input = new_input
	if input.get_parent() == null:
		add_child(input)
	if buffer != null:
		input.action_pressed.connect(buffer.press)


## Steers velocity towards [param direction] at full move speed.
func apply_movement(direction: Vector2, delta: float) -> void:
	var target := direction.limit_length(1.0) * get_move_speed()
	if direction == Vector2.ZERO:
		velocity = velocity.move_toward(Vector2.ZERO, friction * delta)
		return
	var rate := acceleration
	if velocity.dot(target) < 0.0:
		rate *= turn_boost
	velocity = velocity.move_toward(target, rate * delta)


func get_move_speed() -> float:
	return stats.get_stat(StatIds.MOVE_SPEED, 260.0)


func try_shoot() -> bool:
	return weapon.try_fire(aim_direction)


func can_dash() -> bool:
	return dash_cooldown_left <= 0.0 and not is_dead()


func start_dash_cooldown() -> void:
	dash_cooldown_left = stats.get_stat(StatIds.DASH_COOLDOWN, 0.9)


## 0 = just dashed, 1 = ready. For the HUD.
func get_dash_ready_ratio() -> float:
	var total := stats.get_stat(StatIds.DASH_COOLDOWN, 0.9)
	return 1.0 - clampf(dash_cooldown_left / total, 0.0, 1.0) if total > 0.0 else 1.0


func is_dead() -> bool:
	return health.is_dead()


## Brings the player back at [param at] with full health.
func revive(at: Vector2) -> void:
	global_position = at
	velocity = Vector2.ZERO
	dash_cooldown_left = 0.0
	health.reset()
	state_machine.transition_to(&"Move")
	EventBus.player_respawned.emit()


func _apply_stats() -> void:
	health.set_max_health(stats.get_stat(StatIds.MAX_HEALTH, 6.0))
	weapon.damage = stats.get_stat(StatIds.DAMAGE, 1.0)
	weapon.fire_rate = stats.get_stat(StatIds.FIRE_RATE, 4.0)
	weapon.projectile_speed = stats.get_stat(StatIds.PROJECTILE_SPEED, 620.0)
	weapon.projectile_count = roundi(stats.get_stat(StatIds.PROJECTILE_COUNT, 1.0))
	weapon.pierce = roundi(stats.get_stat(StatIds.PIERCE, 0.0))
	weapon.knockback = stats.get_stat(StatIds.KNOCKBACK, 140.0)
	weapon.crit_chance = clampf(stats.get_stat(StatIds.CRIT_CHANCE, 0.0), 0.0, 1.0)
	pickup_radius = stats.get_stat(StatIds.PICKUP_RADIUS, 80.0)


func _on_weapon_fired(direction: Vector2) -> void:
	# Recoil: a small squash plus a nudge against the shot. Cheap, and it is
	# most of what makes the gun feel like it has weight.
	visual.punch(0.14, 0.1)
	velocity -= direction * recoil
	EventBus.player_shot.emit()


func _on_damaged(info: DamageInfo) -> void:
	velocity += info.knockback
	visual.flash(0.2, Color(1.0, 0.3, 0.3))
	EventBus.player_damaged.emit(info)


func _on_died(_info: DamageInfo) -> void:
	state_machine.transition_to(&"Dead")
	EventBus.player_died.emit()
	died.emit()


func _on_health_changed(current: float, maximum: float) -> void:
	EventBus.player_health_changed.emit(current, maximum)


func _on_pickup_collected(kind: StringName, amount: int, _at: Vector2) -> void:
	if kind == &"health":
		health.heal(amount)


func _on_upgrade_acquired(upgrade: UpgradeData) -> void:
	if upgrade.heal_on_pickup > 0.0:
		health.heal(upgrade.heal_on_pickup)
