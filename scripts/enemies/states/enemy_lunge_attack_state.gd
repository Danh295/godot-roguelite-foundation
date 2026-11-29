extends EnemyState
## Telegraphed melee attack: wind up (readable warning), lunge in a locked
## direction, then recover (the player's opening).

enum Phase { WINDUP, LUNGE, RECOVER }

@export var next_state: StringName = &"Chase"
@export var windup_time: float = 0.4
@export var lunge_speed: float = 430.0
@export var lunge_time: float = 0.22
@export var recover_time: float = 0.45
## Seconds before this enemy may attack again.
@export var cooldown: float = 0.9
@export var telegraph_color: Color = Color(1.0, 0.95, 0.4)

var _phase: Phase = Phase.WINDUP
var _time_left: float = 0.0
var _direction: Vector2 = Vector2.RIGHT


func enter(_msg: Dictionary = {}) -> void:
	_phase = Phase.WINDUP
	_time_left = windup_time
	enemy.visual.flash(windup_time, telegraph_color)
	EventBus.enemy_attack_telegraphed.emit(enemy)


func physics_update(delta: float) -> void:
	_time_left -= delta
	match _phase:
		Phase.WINDUP:
			enemy.brake(delta, 3.0)
			# Keep tracking during the windup; the direction locks on release,
			# which is what makes a well-timed dash work.
			enemy.face(enemy.direction_to_target())
			if _time_left <= 0.0:
				_start_lunge()
		Phase.LUNGE:
			enemy.velocity = _direction * lunge_speed
			if _time_left <= 0.0:
				_phase = Phase.RECOVER
				_time_left = recover_time
				enemy.contact_hitbox.damage = enemy.data.contact_damage * enemy.damage_multiplier
		Phase.RECOVER:
			enemy.brake(delta, 3.0)
			if _time_left <= 0.0:
				transition_to(next_state)
				return
	enemy.move_and_slide()


func exit() -> void:
	# Also reached when a stun interrupts us mid-lunge.
	enemy.contact_hitbox.damage = enemy.data.contact_damage * enemy.damage_multiplier
	enemy.attack_cooldown_left = cooldown


func _start_lunge() -> void:
	_phase = Phase.LUNGE
	_time_left = lunge_time
	_direction = enemy.direction_to_target()
	if _direction == Vector2.ZERO:
		_direction = Vector2.from_angle(enemy.visual.rotation)
	enemy.contact_hitbox.damage = enemy.data.attack_damage * enemy.damage_multiplier
	enemy.visual.punch(0.35)
