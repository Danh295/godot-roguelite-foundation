class_name InputBuffer
extends RefCounted
## Remembers presses for a short window so an action pressed slightly too
## early still happens (e.g. dash pressed 0.1 s before its cooldown ends).

## Seconds a press stays valid.
var window: float

var _time_left: Dictionary[StringName, float] = {}


func _init(p_window: float = 0.12) -> void:
	window = p_window


func press(action: StringName) -> void:
	_time_left[action] = window


func tick(delta: float) -> void:
	for action: StringName in _time_left.keys():
		_time_left[action] -= delta
		if _time_left[action] <= 0.0:
			_time_left.erase(action)


func is_buffered(action: StringName) -> bool:
	return _time_left.has(action)


## Returns true once per buffered press, then forgets it.
func consume(action: StringName) -> bool:
	return _time_left.erase(action)


func clear() -> void:
	_time_left.clear()
