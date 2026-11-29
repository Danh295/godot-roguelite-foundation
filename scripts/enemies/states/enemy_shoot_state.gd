extends EnemyState
## Telegraphed ranged attack using the enemy's child [Weapon] node.

@export var next_state: StringName = &"KeepDistance"
@export var windup_time: float = 0.45
@export var burst_count: int = 1
@export var burst_interval: float = 0.18
@export var recover_time: float = 0.3
## Seconds before this enemy may attack again.
@export var cooldown: float = 1.6
@export var telegraph_color: Color = Color(1.0, 0.95, 0.4)

var _weapon: Weapon
var _time_left: float = 0.0
var _shots_left: int = 0
var _recovering: bool = false


func setup() -> void:
	super()
	_weapon = enemy.get_node_or_null(^"Weapon") as Weapon
	if _weapon == null:
		push_warning("%s: the Shoot state needs a child Weapon node on the enemy" % enemy.name)


func enter(_msg: Dictionary = {}) -> void:
	_time_left = windup_time
	_shots_left = burst_count
	_recovering = false
	enemy.visual.flash(windup_time, telegraph_color)
	EventBus.enemy_attack_telegraphed.emit(enemy)


func physics_update(delta: float) -> void:
	enemy.brake(delta, 2.0)
	enemy.move_and_slide()
	if not _recovering:
		enemy.face(enemy.direction_to_target())
	_time_left -= delta
	if _time_left > 0.0:
		return
	if _recovering or _weapon == null or not enemy.has_target():
		transition_to(next_state)
		return
	_fire()
	_shots_left -= 1
	if _shots_left > 0:
		_time_left = burst_interval
	else:
		_recovering = true
		_time_left = recover_time


func exit() -> void:
	enemy.attack_cooldown_left = cooldown


func _fire() -> void:
	_weapon.team = Layers.Team.ENEMY
	_weapon.damage = enemy.data.attack_damage * enemy.damage_multiplier
	_weapon.projectile_speed = enemy.data.projectile_speed
	_weapon.projectile_color = enemy.data.color.lightened(0.35)
	_weapon.fire(enemy.direction_to_target())
	enemy.visual.punch(0.2)
	EventBus.enemy_shot.emit(enemy)
