extends Label
## World-space hint text that always shows the *current* key bindings.

const _TEMPLATE := "Move: %s %s %s %s      Shoot: %s      Dash: %s      Use portal: %s"


func _ready() -> void:
	Settings.bindings_changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	text = _TEMPLATE % [
		Settings.get_binding_text(&"move_up"), Settings.get_binding_text(&"move_left"),
		Settings.get_binding_text(&"move_down"), Settings.get_binding_text(&"move_right"),
		Settings.get_binding_text(&"shoot"), Settings.get_binding_text(&"dash"),
		Settings.get_binding_text(&"interact"),
	]
