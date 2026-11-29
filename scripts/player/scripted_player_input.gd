class_name ScriptedPlayerInput
extends PlayerInput
## A [PlayerInput] driven by code instead of devices.
##
## Used by tests and by the soak-test bot (see scripts/debug). Assign it with
## Player.set_input(). It reads no real input at all.

var move: Vector2 = Vector2.ZERO
var aim: Vector2 = Vector2.RIGHT
var shoot_held: bool = false


func _ready() -> void:
	# The base class listens to real devices; a script must not.
	set_process_unhandled_input(false)


## Simulates a button press of a buffered action (&"dash" or &"shoot").
func press(action: StringName) -> void:
	action_pressed.emit(action)


func get_move_vector() -> Vector2:
	return move.limit_length(1.0)


func get_aim_direction(_from: Node2D, fallback: Vector2) -> Vector2:
	return aim.normalized() if aim != Vector2.ZERO else fallback


func is_shoot_held() -> bool:
	return shoot_held
