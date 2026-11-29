extends Control
## In-game overlay: health, dash readiness, coins, floor, enemies left, and
## short banner messages.
##
## Reads everything from EventBus and RunState. The one direct gameplay
## reference is the player (received through EventBus.player_spawned), used
## only to poll the dash cooldown, which changes every frame and would be
## wasteful to broadcast as a signal.

const ENEMY_COUNT_INTERVAL: float = 0.25
const LOW_HEALTH_RATIO: float = 0.34

var _player: Player
var _hit_flash: float = 0.0
var _health_ratio: float = 1.0
var _enemy_count_left: float = 0.0
var _banner_tween: Tween

@onready var _health_bar: ProgressBar = %HealthBar
@onready var _health_label: Label = %HealthLabel
@onready var _dash_bar: ProgressBar = %DashBar
@onready var _floor_label: Label = %FloorLabel
@onready var _coins_label: Label = %CoinsLabel
@onready var _enemies_label: Label = %EnemiesLabel
@onready var _banner: Label = %Banner
@onready var _vignette: ColorRect = %Vignette


func _ready() -> void:
	EventBus.player_spawned.connect(func(player: Node2D) -> void: _player = player as Player)
	EventBus.player_health_changed.connect(_on_health_changed)
	EventBus.player_damaged.connect(func(_info: DamageInfo) -> void: _hit_flash = 1.0)
	EventBus.level_started.connect(_on_level_started)
	EventBus.level_cleared.connect(show_banner.bind("Floor cleared - find the exit", 2.5))
	EventBus.upgrade_acquired.connect(
		func(upgrade: UpgradeData) -> void: show_banner("%s acquired" % upgrade.display_name, 2.0))
	RunState.coins_changed.connect(_on_coins_changed)
	_on_coins_changed(RunState.coins)
	_banner.modulate.a = 0.0


func _process(delta: float) -> void:
	if is_instance_valid(_player):
		_dash_bar.value = _player.get_dash_ready_ratio()

	_enemy_count_left -= delta
	if _enemy_count_left <= 0.0:
		_enemy_count_left = ENEMY_COUNT_INTERVAL
		# Counted from the group rather than reported by the level, so the HUD
		# works in any scene that has enemies in it.
		var count := get_tree().get_nodes_in_group(&"enemies").size()
		_enemies_label.text = "Enemies: %d" % count if count > 0 else "Area clear"

	# Edge glow: a decaying flash per hit, plus a slow pulse at low health.
	_hit_flash = maxf(0.0, _hit_flash - delta * 2.5)
	var pulse := 0.0
	if _health_ratio > 0.0 and _health_ratio <= LOW_HEALTH_RATIO:
		pulse = 0.25 + 0.15 * sin(Time.get_ticks_msec() / 1000.0 * 5.0)
	(_vignette.material as ShaderMaterial).set_shader_parameter(&"intensity", maxf(_hit_flash * 0.8, pulse))


## Shows a centred message that fades out after [param duration] seconds.
func show_banner(text: String, duration: float = 2.0) -> void:
	_banner.text = text
	if _banner_tween != null:
		_banner_tween.kill()
	_banner.modulate.a = 1.0
	_banner_tween = create_tween()
	_banner_tween.tween_interval(duration)
	_banner_tween.tween_property(_banner, "modulate:a", 0.0, 0.6)


func _on_health_changed(current: float, maximum: float) -> void:
	_health_bar.max_value = maximum
	_health_bar.value = current
	_health_label.text = "%d / %d" % [ceili(current), ceili(maximum)]
	_health_ratio = current / maximum if maximum > 0.0 else 0.0


func _on_coins_changed(coins: int) -> void:
	_coins_label.text = "Coins: %d" % coins


func _on_level_started(floor_number: int, level_name: String) -> void:
	_floor_label.text = "Floor %d - %s" % [floor_number, level_name]
	show_banner("Floor %d\n%s" % [floor_number, level_name], 2.2)
	_enemy_count_left = 0.0
