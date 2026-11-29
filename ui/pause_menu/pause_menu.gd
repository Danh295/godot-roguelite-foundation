class_name PauseMenu
extends Control
## Pause overlay: resume, settings, quit, and a list of held upgrades.
##
## Owns the "pause" input action. Whether pausing is currently allowed is
## decided by [member can_pause], injected by whoever hosts the menu.

signal quit_requested

## Callable() -> bool. Defaults to "always".
var can_pause: Callable = func() -> bool: return true

@onready var _resume_button: Button = %ResumeButton
@onready var _settings_button: Button = %SettingsButton
@onready var _quit_button: Button = %QuitButton
@onready var _inventory_label: Label = %InventoryLabel
@onready var _settings_menu: SettingsMenu = %SettingsMenu


func _ready() -> void:
	# Must receive input while the tree is paused, or it could never unpause.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_resume_button.pressed.connect(resume)
	_settings_button.pressed.connect(_settings_menu.open)
	_quit_button.pressed.connect(_on_quit_pressed)
	_settings_menu.closed.connect(_settings_button.grab_focus)
	UiKit.wire_feedback(self)
	hide()


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"pause") or _settings_menu.visible:
		return
	if visible:
		resume()
	elif can_pause.call():
		open()
	else:
		return
	get_viewport().set_input_as_handled()


func open() -> void:
	get_tree().paused = true
	_inventory_label.text = _describe_inventory()
	show()
	_resume_button.grab_focus()


func resume() -> void:
	hide()
	get_tree().paused = false


func _on_quit_pressed() -> void:
	hide()
	quit_requested.emit()


func _describe_inventory() -> String:
	if RunState.inventory.is_empty():
		return "No upgrades yet."
	var lines := PackedStringArray()
	for upgrade in RunState.inventory.get_items():
		lines.append("%s x%d   (%s)" % [
			upgrade.display_name, RunState.inventory.get_count(upgrade.id),
			", ".join(upgrade.describe_modifiers())])
	return "\n".join(lines)
