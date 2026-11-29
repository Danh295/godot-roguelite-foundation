class_name FxDirector
extends Node2D
## Spawns all one-off visual effects (particle bursts, damage numbers) in
## response to EventBus events.
##
## Gameplay code contains no effect spawning at all: remove this node and the
## game plays identically, only drier. To restyle the game's effects, this is
## the one file to edit.

@export var burst_scene: PackedScene
@export var show_damage_numbers: bool = true

const PLAYER_COLOR := Color(0.4, 0.92, 1.0)
const COIN_COLOR := Color(1.0, 0.85, 0.3)
const HEAL_COLOR := Color(0.5, 1.0, 0.6)
const CRIT_COLOR := Color(1.0, 0.85, 0.3)


func _ready() -> void:
	# Above the level and the actors.
	z_index = 20
	EventBus.enemy_hit.connect(_on_enemy_hit)
	EventBus.enemy_died.connect(_on_enemy_died)
	EventBus.player_damaged.connect(_on_player_damaged)
	EventBus.player_died.connect(_on_player_died)
	EventBus.projectile_hit_world.connect(func(at: Vector2, color: Color) -> void: burst(at, color, 6, 120.0, 4.0))
	EventBus.pickup_collected.connect(_on_pickup_collected)


## Spawns a particle burst at world position [param at].
func burst(at: Vector2, color: Color, count: int = 10, speed: float = 160.0, size: float = 4.0) -> void:
	if burst_scene == null:
		return
	var particles := burst_scene.instantiate() as BurstParticles
	add_child(particles)
	particles.global_position = at
	particles.play(color, count, speed, size)


## Spawns a floating label at world position [param at].
func floating_text(content: String, at: Vector2, color: Color = Color.WHITE, font_size: int = 16) -> void:
	var label := FloatingText.new()
	add_child(label)
	label.play(content, to_local(at), color, font_size)


func _on_enemy_hit(enemy: Node2D, info: DamageInfo) -> void:
	burst(info.position, _color_of(enemy), 8, 170.0, 5.0)
	if show_damage_numbers:
		var amount := ("%d" % roundi(info.amount)) if is_equal_approx(info.amount, roundf(info.amount)) else ("%.1f" % info.amount)
		if info.is_crit:
			floating_text(amount + "!", info.position, CRIT_COLOR, 22)
		else:
			floating_text(amount, info.position)


func _on_enemy_died(enemy: Node2D) -> void:
	burst(enemy.global_position, _color_of(enemy), 26, 280.0, 8.0)


func _on_player_damaged(info: DamageInfo) -> void:
	burst(info.position, Color(1.0, 0.35, 0.4), 14, 220.0, 6.0)


func _on_player_died() -> void:
	var player := get_tree().get_first_node_in_group(&"player") as Node2D
	if player != null:
		burst(player.global_position, PLAYER_COLOR, 44, 360.0, 9.0)


func _on_pickup_collected(kind: StringName, amount: int, at: Vector2) -> void:
	var color := HEAL_COLOR if kind == &"health" else COIN_COLOR
	burst(at, color, 6, 100.0, 4.0)
	if kind == &"health":
		floating_text("+%d" % amount, at, HEAL_COLOR, 18)


## Enemies expose their colour through their data; anything else is white.
func _color_of(node: Node2D) -> Color:
	var data: Variant = node.get(&"data")
	return (data as EnemyData).color if data is EnemyData else Color.WHITE
