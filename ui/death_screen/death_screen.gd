class_name DeathScreen
extends Control
## Shown when the player dies: a summary and the retry / quit choice.

signal retry_requested
signal quit_requested

## Seconds between dying and the screen appearing, so the death itself is seen.
@export var appear_delay: float = 0.9

var _tween: Tween

@onready var _stats_label: Label = %StatsLabel
@onready var _retry_button: Button = %RetryButton
@onready var _quit_button: Button = %QuitButton


func _ready() -> void:
	_retry_button.pressed.connect(func() -> void: retry_requested.emit())
	_quit_button.pressed.connect(func() -> void: quit_requested.emit())
	UiKit.wire_feedback(self)
	hide()


func open() -> void:
	_stats_label.text = "Floor %d      Kills: %d      Coins kept: %d" % [
		RunState.floor_index + 1, RunState.kills, RunState.coins]
	modulate.a = 0.0
	# Invisible is not the same as inert: the cursor is usually right here
	# (the player was just shooting), so a stray click must not retry or quit
	# before the screen can be seen.
	_set_buttons_enabled(false)
	show()
	_kill_tween()
	_tween = create_tween()
	# Real time: the killing blow triggers a hit-stop, and the screen should
	# not take ten times longer to appear because of it.
	_tween.set_ignore_time_scale(true)
	_tween.tween_interval(appear_delay)
	_tween.tween_property(self, "modulate:a", 1.0, 0.35)
	_tween.tween_callback(func() -> void:
		_set_buttons_enabled(true)
		_retry_button.grab_focus())


func close() -> void:
	_kill_tween()
	hide()


func _set_buttons_enabled(enabled: bool) -> void:
	_retry_button.disabled = not enabled
	_quit_button.disabled = not enabled


func _kill_tween() -> void:
	if _tween != null:
		_tween.kill()
		_tween = null
