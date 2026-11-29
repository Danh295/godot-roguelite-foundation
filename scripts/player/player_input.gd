class_name PlayerInput
extends Node
## The player's only source of input.
##
## Everything the player reads comes through this node, so tests and bots can
## replace it with a scripted subclass (see Player.set_input) without faking
## global Input state.

## Emitted on the frame a buffered action is pressed.
signal action_pressed(action: StringName)

const BUFFERED_ACTIONS: Array[StringName] = [&"dash", &"shoot"]
const STICK_DEADZONE: float = 0.3

# Whichever device aimed last wins, so a resting mouse does not fight a stick.
var _aiming_with_stick: bool = false


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_aiming_with_stick = false
	for action in BUFFERED_ACTIONS:
		if event.is_action_pressed(action):
			action_pressed.emit(action)


func get_move_vector() -> Vector2:
	return Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")


## Unit vector the player is aiming along. Returns [param fallback] when there
## is no usable aim (mouse exactly on the player, stick at rest).
func get_aim_direction(from: Node2D, fallback: Vector2) -> Vector2:
	var stick := Input.get_vector(&"aim_left", &"aim_right", &"aim_up", &"aim_down")
	if stick.length() > STICK_DEADZONE:
		_aiming_with_stick = true
		return stick.normalized()
	if _aiming_with_stick:
		return fallback
	var to_mouse := from.get_global_mouse_position() - from.global_position
	return to_mouse.normalized() if to_mouse.length() > 4.0 else fallback


func is_shoot_held() -> bool:
	return Input.is_action_pressed(&"shoot")
