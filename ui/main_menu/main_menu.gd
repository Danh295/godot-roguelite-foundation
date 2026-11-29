extends Control
## Title screen: continue a saved run, start a new one, settings, quit.

const GAME_SCENE: String = "res://scenes/game/game.tscn"

@onready var _continue_button: Button = %ContinueButton
@onready var _new_run_button: Button = %NewRunButton
@onready var _settings_button: Button = %SettingsButton
@onready var _quit_button: Button = %QuitButton
@onready var _stats_label: Label = %StatsLabel
@onready var _settings_menu: SettingsMenu = %SettingsMenu


func _ready() -> void:
	# Always re-read the file: coming back from a run, memory holds mid-floor
	# state, and the save file (the last checkpoint) is the truth.
	RunState.is_active = false
	var has_run := SaveManager.has_save() and SaveManager.load_game() and RunState.is_active
	_continue_button.disabled = not has_run
	_continue_button.text = "Continue (floor %d)" % (RunState.floor_index + 1) if has_run else "Continue"
	_stats_label.text = "Best floor: %d      Total kills: %d      Deaths: %d" % [
		RunState.best_floor + 1, RunState.total_kills, RunState.deaths]

	_continue_button.pressed.connect(_on_continue_pressed)
	_new_run_button.pressed.connect(_on_new_run_pressed)
	_settings_button.pressed.connect(_settings_menu.open)
	_quit_button.pressed.connect(func() -> void: get_tree().quit())
	_settings_menu.closed.connect(_settings_button.grab_focus)
	# A browser tab cannot be quit from inside the page.
	_quit_button.visible = not OS.has_feature("web")
	UiKit.wire_feedback(self)
	(_new_run_button if _continue_button.disabled else _continue_button).grab_focus()
	EventBus.music_requested.emit(&"menu")


func _on_continue_pressed() -> void:
	SceneManager.change_scene(GAME_SCENE)


func _on_new_run_pressed() -> void:
	RunState.start_new_run()
	SceneManager.change_scene(GAME_SCENE)
