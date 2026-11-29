class_name Game
extends Node
## Composition root of a run: owns the player and the current level, and
## moves the run through its phases.
##
## It is UI-agnostic. Screens (and the soak-test bot) observe its signals and
## call its public methods; the game never reaches into a screen. So the
## whole loop can be driven without any UI present.
##
## Save policy: the run is written at *checkpoints* only (start of each
## floor, and on death). Quitting mid-floor resumes from the floor's start,
## which keeps saves simple and closes "quit to undo a bad fight" loopholes.

## The player reached the exit and must pick (or skip) one of [param choices].
signal upgrade_offered(choices: Array[UpgradeData], reroll_cost: int)
signal upgrade_phase_ended
signal phase_changed(phase: Phase)
signal level_loaded(level: Level)

enum Phase { LOADING, PLAYING, CHOOSING_UPGRADE, DEAD }

const MAIN_MENU_SCENE: String = "res://ui/main_menu/main_menu.tscn"
const UPGRADE_CHOICE_COUNT: int = 3

@export var run_config: RunConfig
@export var player_scene: PackedScene

var phase: Phase = Phase.LOADING
var level: Level
var player: Player

@onready var world: Node2D = $World


func _ready() -> void:
	if not RunState.is_active:
		RunState.start_new_run()
	player = player_scene.instantiate() as Player
	# The run's stat sheet, so upgrades follow the player between levels.
	player.setup(RunState.stats)
	world.add_child(player)
	player.died.connect(_on_player_died)
	_load_current_level()
	SaveManager.save_game()


# --- Public API used by UI screens and bots --------------------------------

## Takes [param upgrade] (or skips with null) and moves on to the next floor.
func choose_upgrade(upgrade: UpgradeData) -> void:
	if phase != Phase.CHOOSING_UPGRADE:
		return
	if upgrade != null:
		RunState.add_upgrade(upgrade)
	upgrade_phase_ended.emit()
	_advance_floor()


## Pays for a new set of choices. Returns false if the player cannot afford it.
func reroll_upgrades() -> bool:
	if phase != Phase.CHOOSING_UPGRADE or not RunState.try_reroll():
		return false
	upgrade_offered.emit(RunState.roll_upgrade_choices(UPGRADE_CHOICE_COUNT), RunState.get_reroll_cost())
	return true


## Respawns at the start of the current floor (same seed, same layout).
func retry_floor() -> void:
	if phase != Phase.DEAD or SceneManager.is_transitioning:
		return
	_set_phase(Phase.LOADING)
	SceneManager.transition(_load_current_level)


func quit_to_menu() -> void:
	if SceneManager.is_transitioning:
		return
	# Frozen while the screen closes (see _advance_floor); the tree is
	# unpaused at the midpoint, just before the scene is replaced.
	get_tree().paused = true
	SceneManager.transition(func() -> void:
		get_tree().paused = false
		get_tree().change_scene_to_file(MAIN_MENU_SCENE))


# --- Flow ------------------------------------------------------------------

func _load_current_level() -> void:
	if level != null:
		world.remove_child(level)
		level.queue_free()
		level = null
	var definition := run_config.get_level(RunState.floor_index) if run_config != null else null
	if definition == null or definition.scene == null:
		push_error("Game: no level configured for floor %d" % RunState.floor_index)
		return
	level = definition.scene.instantiate() as Level
	level.setup(definition, RunState.floor_index, RunState.get_floor_seed())
	world.add_child(level)
	# Draw the level beneath the player.
	world.move_child(level, 0)
	level.exit_reached.connect(_on_exit_reached)

	if player.is_dead():
		player.revive(level.get_player_spawn())
	else:
		player.global_position = level.get_player_spawn()
		player.velocity = Vector2.ZERO
	# Snap rather than glide across the whole map from the previous level.
	player.camera.reset_smoothing()
	if RunState.player_health > 0.0:
		player.health.set_current_health(RunState.player_health)
	level.set_target(player)
	_set_phase(Phase.PLAYING)
	level_loaded.emit(level)
	EventBus.level_started.emit(RunState.floor_index + 1, definition.display_name)
	EventBus.music_requested.emit(definition.music)


func _on_exit_reached() -> void:
	if phase != Phase.PLAYING or SceneManager.is_transitioning:
		return
	EventBus.exit_entered.emit()
	var choices: Array[UpgradeData] = []
	if level.definition.grants_upgrade:
		choices = RunState.roll_upgrade_choices(UPGRADE_CHOICE_COUNT)
	# Nothing to offer (level opted out, or every upgrade is maxed).
	if choices.is_empty():
		_advance_floor()
		return
	_set_phase(Phase.CHOOSING_UPGRADE)
	get_tree().paused = true
	upgrade_offered.emit(choices, RunState.get_reroll_cost())


func _advance_floor() -> void:
	_set_phase(Phase.LOADING)
	# Checkpoint: carry current health into the next floor.
	RunState.player_health = player.health.current_health
	RunState.advance_floor()
	SaveManager.save_game()
	# The world stays frozen until the screen is covered. Otherwise a bullet
	# already in flight could kill the player during the fade, after the
	# floor was counted as cleared and the checkpoint written.
	get_tree().paused = true
	SceneManager.transition(func() -> void:
		get_tree().paused = false
		_load_current_level())


func _on_player_died() -> void:
	# Only a death during play counts. Anything else is a transition artefact.
	if phase != Phase.PLAYING:
		return
	# Applied and saved immediately so quitting from the death screen cannot
	# dodge the penalty. Done before the phase change so listeners (the death
	# screen) read the post-penalty numbers.
	RunState.apply_death_penalty()
	SaveManager.save_game()
	_set_phase(Phase.DEAD)


func _set_phase(new_phase: Phase) -> void:
	phase = new_phase
	phase_changed.emit(phase)
