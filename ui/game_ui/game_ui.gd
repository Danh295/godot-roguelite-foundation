extends CanvasLayer
## Hosts the in-game screens and is the *only* place that connects them to
## [Game]. Screens stay ignorant of the game, the game stays ignorant of the
## screens; delete this node and the game still runs (the soak test does
## exactly that kind of UI-less driving).

@export var game: Game

@onready var _hud: Control = $HUD
@onready var _upgrade_screen: UpgradeScreen = $UpgradeScreen
@onready var _death_screen: DeathScreen = $DeathScreen
@onready var _pause_menu: PauseMenu = $PauseMenu


func _ready() -> void:
	# The upgrade and pause screens work while the tree is paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	# The HUD should freeze with the game (its dash bar and pulses are gameplay).
	_hud.process_mode = Node.PROCESS_MODE_PAUSABLE
	if game == null:
		push_warning("GameUI: no Game assigned; screens will not be wired")
		return
	game.upgrade_offered.connect(_upgrade_screen.open)
	game.upgrade_phase_ended.connect(_upgrade_screen.close)
	game.phase_changed.connect(_on_phase_changed)
	_upgrade_screen.upgrade_chosen.connect(game.choose_upgrade)
	_upgrade_screen.reroll_requested.connect(_on_reroll_requested)
	_death_screen.retry_requested.connect(game.retry_floor)
	_death_screen.quit_requested.connect(game.quit_to_menu)
	_pause_menu.quit_requested.connect(game.quit_to_menu)
	_pause_menu.can_pause = func() -> bool:
		return game.phase == Game.Phase.PLAYING and not SceneManager.is_transitioning


func _on_phase_changed(phase: Game.Phase) -> void:
	if phase == Game.Phase.DEAD:
		_death_screen.open()
	else:
		_death_screen.close()


func _on_reroll_requested() -> void:
	if not game.reroll_upgrades():
		EventBus.ui_feedback.emit(&"error")
