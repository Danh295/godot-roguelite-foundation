extends Node
## Hit-stop and screen-shake service, plus the one table that decides how much
## of each every gameplay event gets.
##
## Gameplay never calls this directly: it emits EventBus signals and this file
## translates them into feel. To retune the game's "juice", edit FEEL below. To
## remove it entirely, delete this autoload; nothing else references it except
## ShakeCamera, which simply stops shaking.

## Emitted with a trauma amount in 0..1, already scaled by the user's setting.
signal shake_requested(trauma: float)

## event -> [hit-stop seconds, shake trauma]
const FEEL: Dictionary[StringName, Array] = {
	&"enemy_hit": [0.03, 0.12],
	&"enemy_died": [0.07, 0.3],
	&"player_damaged": [0.12, 0.55],
	&"player_died": [0.35, 0.9],
	&"player_dashed": [0.0, 0.08],
	&"player_shot": [0.0, 0.035],
	&"level_cleared": [0.18, 0.25],
}

## Time scale during a hit-stop. Not zero: a crawl reads better than a freeze
## and keeps physics callbacks flowing.
const HIT_STOP_TIME_SCALE: float = 0.05

## Master switch. Tests turn this off so awaited timers are not slowed down.
var enabled: bool = true

var _stop_until_msec: int = 0
var _stopped: bool = false


func _ready() -> void:
	# Must keep ticking while the tree is paused or time is scaled.
	process_mode = Node.PROCESS_MODE_ALWAYS
	EventBus.enemy_hit.connect(func(_enemy: Node2D, _info: DamageInfo) -> void: apply(&"enemy_hit"))
	EventBus.enemy_died.connect(func(_enemy: Node2D) -> void: apply(&"enemy_died"))
	EventBus.player_damaged.connect(func(_info: DamageInfo) -> void: apply(&"player_damaged"))
	EventBus.player_died.connect(apply.bind(&"player_died"))
	EventBus.player_dashed.connect(apply.bind(&"player_dashed"))
	EventBus.player_shot.connect(apply.bind(&"player_shot"))
	EventBus.level_cleared.connect(apply.bind(&"level_cleared"))


func _process(_delta: float) -> void:
	# A real-time deadline (not a scaled timer) so overlapping requests extend
	# the stop instead of stacking, and nothing can leave the game frozen.
	if _stopped and Time.get_ticks_msec() >= _stop_until_msec:
		_stopped = false
		Engine.time_scale = 1.0


## Applies the feel entry registered for [param event], if any.
func apply(event: StringName) -> void:
	var entry: Array = FEEL.get(event, [])
	if entry.is_empty():
		return
	hit_stop(entry[0])
	shake(entry[1])


## Briefly slows time. [param duration] is in real seconds.
func hit_stop(duration: float) -> void:
	if not enabled or duration <= 0.0:
		return
	_stop_until_msec = maxi(_stop_until_msec, Time.get_ticks_msec() + int(duration * 1000.0))
	_stopped = true
	Engine.time_scale = HIT_STOP_TIME_SCALE


## Asks any listening camera to add [param trauma] (0..1).
func shake(trauma: float) -> void:
	if not enabled or trauma <= 0.0:
		return
	var scaled := trauma * Settings.screen_shake
	if scaled > 0.0:
		shake_requested.emit(scaled)


func is_hit_stopped() -> bool:
	return _stopped
