extends Node
## Headless soak test: a bot plays the real game and the process exits with
## a summary. This is how "the game runs without errors" is checked beyond
## the main menu.
##
##     godot --headless res://scenes/debug/soak_test.tscn -- --duration=60 --seed=7
##
## Any engine error or warning printed during the run is a bug. Uses its own
## save file, so a real save is never touched.

const GAME_SCENE: PackedScene = preload("res://scenes/game/game.tscn")
const SOAK_SAVE_PATH: String = "user://soak_save.json"

var duration: float = 30.0
var run_seed: int = 12345

var _game: Game
var _bot: BotPlayerInput
var _elapsed: float = 0.0
var _deaths: int = 0
var _finished: bool = false


func _ready() -> void:
	# The upgrade screen pauses the tree; the driver must keep running.
	process_mode = Node.PROCESS_MODE_ALWAYS
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--duration="):
			duration = argument.trim_prefix("--duration=").to_float()
		elif argument.begins_with("--seed="):
			run_seed = argument.trim_prefix("--seed=").to_int()

	SaveManager.save_path = SOAK_SAVE_PATH
	SaveManager.delete_save()
	SceneManager.fade_duration = 0.05
	RunState.start_new_run(run_seed)

	_game = GAME_SCENE.instantiate() as Game
	add_child(_game)
	_bot = BotPlayerInput.new()
	_game.player.set_input(_bot)
	_game.level_loaded.connect(_on_level_loaded)
	_game.upgrade_offered.connect(_on_upgrade_offered)
	EventBus.player_died.connect(_on_player_died)
	_on_level_loaded(_game.level)
	print("[soak] started: duration=%.0fs seed=%d" % [duration, run_seed])


func _physics_process(delta: float) -> void:
	if _finished:
		return
	_elapsed += delta
	if _game.phase == Game.Phase.PLAYING and _game.level != null:
		_game.level.exit.try_enter()
	if _elapsed >= duration:
		_finish()


func _on_level_loaded(level: Level) -> void:
	_bot.navigator = level.find_path
	_bot.goal = level.exit.global_position
	print("[soak] floor %d '%s': %d enemies" % [
		RunState.floor_index + 1, level.definition.display_name, level.get_enemies_alive()])


func _on_upgrade_offered(choices: Array[UpgradeData], _reroll_cost: int) -> void:
	print("[soak] took upgrade '%s'" % choices[0].id)
	_game.choose_upgrade.call_deferred(choices[0])


func _on_player_died() -> void:
	_deaths += 1
	# Process-always timer: the death may land during a hit-stop.
	await get_tree().create_timer(0.5, true, false, true).timeout
	if not _finished:
		_game.retry_floor()


func _finish() -> void:
	_finished = true
	print("[soak] done: reached floor %d, kills=%d, deaths=%d, coins=%d, upgrades=%d" % [
		RunState.floor_index + 1, RunState.kills, _deaths, RunState.coins,
		RunState.inventory.get_total_count()])
	SaveManager.delete_save()
	Engine.time_scale = 1.0
	get_tree().quit(0)
