class_name ShakeCamera
extends Camera2D
## Camera with trauma-based shake and a small look-ahead.
##
## Shake strength is trauma squared: small hits barely register, big ones
## punch, and many small hits cannot add up to a violent camera because
## trauma is clamped to 1.

@export var max_offset: Vector2 = Vector2(22.0, 16.0)
@export var max_roll: float = 0.035
## Trauma lost per second.
@export var decay: float = 1.7
## Pixels the view leads in [member look_direction].
@export var look_ahead_distance: float = 46.0
@export var look_ahead_smoothing: float = 6.0

## Set by the owner (the player's aim). Zero disables look-ahead.
var look_direction: Vector2 = Vector2.ZERO
var trauma: float = 0.0

var _look_offset: Vector2 = Vector2.ZERO


func _ready() -> void:
	# Camera2D ignores its own rotation by default; the roll needs it.
	ignore_rotation = false
	# Looked up by path, not by global name: this script must still compile
	# and work if the GameFeel autoload is removed from the project.
	var feel := get_node_or_null(^"/root/GameFeel")
	if feel != null and feel.has_signal(&"shake_requested"):
		feel.connect(&"shake_requested", add_trauma)


func _process(delta: float) -> void:
	# Undo time scaling so the shake keeps playing through hit-stop, which is
	# exactly when it matters most.
	var real_delta := delta / maxf(Engine.time_scale, 0.001)
	_look_offset = _look_offset.lerp(look_direction * look_ahead_distance,
			clampf(look_ahead_smoothing * real_delta, 0.0, 1.0))
	trauma = maxf(0.0, trauma - decay * real_delta)
	var strength := trauma * trauma
	offset = _look_offset + Vector2(
		max_offset.x * strength * randf_range(-1.0, 1.0),
		max_offset.y * strength * randf_range(-1.0, 1.0))
	rotation = max_roll * strength * randf_range(-1.0, 1.0)


func add_trauma(amount: float) -> void:
	trauma = clampf(trauma + amount, 0.0, 1.0)
