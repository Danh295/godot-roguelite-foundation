class_name Hitbox
extends Area2D
## An area that damages opposing [Hurtbox]es it overlaps.
##
## Collision bits come from [member team], never from the scene file.

## Emitted only when the hit dealt damage (not when the target was invulnerable).
signal hit_landed(hurtbox: Hurtbox, info: DamageInfo)

@export var team: Layers.Team = Layers.Team.ENEMY
@export var damage: float = 1.0
## Knockback impulse in pixels/second.
@export var knockback_force: float = 0.0
@export_range(0.0, 1.0) var crit_chance: float = 0.0
@export var crit_multiplier: float = 2.0
## Seconds before a hurtbox that stays inside can be hit again.
## 0 = one hit per overlap (projectiles); >0 = lingering contact damage.
@export var rehit_interval: float = 0.0

## Who gets credit for the damage. Defaults to this node.
var source: Node

# hurtbox instance id -> seconds until it may be hit again
var _rehit_timers: Dictionary[int, float] = {}


func _ready() -> void:
	collision_layer = 0
	collision_mask = Layers.hitbox_mask(team)
	monitorable = false
	area_entered.connect(_on_area_entered)
	set_physics_process(rehit_interval > 0.0)


func _physics_process(delta: float) -> void:
	# Disabled hitboxes (e.g. on a dying enemy) may not query overlaps.
	if not monitoring:
		return
	for id: int in _rehit_timers.keys():
		_rehit_timers[id] -= delta
	var overlapping: Dictionary[int, bool] = {}
	for area in get_overlapping_areas():
		if area is not Hurtbox:
			continue
		var id := area.get_instance_id()
		overlapping[id] = true
		# The interval only starts on a hit that landed, so a blocked hit
		# (dash i-frames) does not buy the target extra immunity.
		if _rehit_timers.get(id, 0.0) <= 0.0 and deliver(area as Hurtbox) > 0.0:
			_rehit_timers[id] = rehit_interval
	for id: int in _rehit_timers.keys():
		if not overlapping.has(id) and _rehit_timers[id] <= 0.0:
			_rehit_timers.erase(id)


## Switches sides at runtime (set before add_child() where possible).
func set_team(new_team: Layers.Team) -> void:
	team = new_team
	collision_mask = (collision_mask & Layers.WORLD) | Layers.hitbox_mask(team)


## Hits [param hurtbox] now. Returns the damage dealt.
func deliver(hurtbox: Hurtbox) -> float:
	var info := make_damage_info(hurtbox)
	var dealt := hurtbox.receive_hit(info)
	if dealt > 0.0:
		hit_landed.emit(hurtbox, info)
	return dealt


func make_damage_info(hurtbox: Hurtbox) -> DamageInfo:
	var credited: Node = source if is_instance_valid(source) else self
	var info := DamageInfo.new(damage, _knockback_direction(hurtbox) * knockback_force, credited)
	if crit_chance > 0.0 and randf() < crit_chance:
		info.amount *= crit_multiplier
		info.is_crit = true
	info.position = hurtbox.global_position
	return info


## Overridden by projectiles, which push along their flight path instead.
func _knockback_direction(hurtbox: Hurtbox) -> Vector2:
	return global_position.direction_to(hurtbox.global_position)


func _on_area_entered(area: Area2D) -> void:
	# A projectile freed by an earlier hit this frame must not hit again.
	if area is not Hurtbox or is_queued_for_deletion():
		return
	if rehit_interval > 0.0:
		var id := area.get_instance_id()
		if _rehit_timers.get(id, 0.0) > 0.0:
			return
		if deliver(area as Hurtbox) > 0.0:
			_rehit_timers[id] = rehit_interval
		return
	deliver(area as Hurtbox)
