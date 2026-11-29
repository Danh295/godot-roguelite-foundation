class_name HealthComponent
extends Node
## Hit points, damage intake, healing and invulnerability.
##
## A plain Node with no physics or rendering dependency, so the damage rules
## can be unit-tested without building a scene.

signal health_changed(current: float, maximum: float)
## Emitted for every hit that dealt damage, including the lethal one.
signal damaged(info: DamageInfo)
signal healed(amount: float)
## Emitted exactly once, when health reaches zero.
signal died(info: DamageInfo)
signal revived

@export var max_health: float = 10.0
## Seconds of invulnerability granted after each hit (0 = none).
@export var invulnerability_time: float = 0.0

var current_health: float = 0.0
## External invulnerability switch (e.g. while dashing). Independent of the
## post-hit timer so the two never cancel each other.
var invulnerable: bool = false

var _iframes_left: float = 0.0
var _dead: bool = false


func _ready() -> void:
	reset()


func _physics_process(delta: float) -> void:
	tick(delta)


## Advances the post-hit invulnerability timer. Public so tests can drive time.
func tick(delta: float) -> void:
	if _iframes_left > 0.0:
		_iframes_left = maxf(0.0, _iframes_left - delta)


## Applies [param info]. Returns the damage actually dealt (0 if ignored), so
## callers such as projectiles can tell a real hit from a blocked one.
func apply_damage(info: DamageInfo) -> float:
	if info == null or info.amount <= 0.0 or _dead or is_invulnerable():
		return 0.0
	var dealt := minf(info.amount, current_health)
	current_health -= dealt
	_iframes_left = invulnerability_time
	# Flag death before emitting so `damaged` listeners can ask is_dead().
	_dead = current_health <= 0.0
	damaged.emit(info)
	health_changed.emit(current_health, max_health)
	if _dead:
		died.emit(info)
	return dealt


## Restores up to [param amount]. Returns the amount actually restored.
func heal(amount: float) -> float:
	if _dead or amount <= 0.0:
		return 0.0
	var restored := minf(amount, max_health - current_health)
	if restored <= 0.0:
		return 0.0
	current_health += restored
	healed.emit(restored)
	health_changed.emit(current_health, max_health)
	return restored


## Changes the cap. With [param grant_difference] an increase also heals by the
## amount gained, so a "+max health" upgrade feels like a reward immediately.
func set_max_health(value: float, grant_difference: bool = true) -> void:
	var new_max := maxf(1.0, value)
	var difference := new_max - max_health
	max_health = new_max
	if grant_difference and difference > 0.0 and not _dead:
		current_health += difference
	current_health = minf(current_health, max_health)
	health_changed.emit(current_health, max_health)


## Sets health directly (used when restoring a save). Clamped to 1..max so a
## bad value can never load the player in dead.
func set_current_health(value: float) -> void:
	current_health = clampf(value, 1.0, max_health)
	health_changed.emit(current_health, max_health)


## Back to full health and alive.
func reset() -> void:
	var was_dead := _dead
	_dead = false
	_iframes_left = 0.0
	current_health = max_health
	health_changed.emit(current_health, max_health)
	if was_dead:
		revived.emit()


func is_dead() -> bool:
	return _dead


func is_invulnerable() -> bool:
	return invulnerable or _iframes_left > 0.0


func get_ratio() -> float:
	return current_health / max_health if max_health > 0.0 else 0.0
