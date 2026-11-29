extends GutTest
## Enemy state transitions on the real scenes, driven by a stand-in target.

const CHASER_SCENE: PackedScene = preload("res://scenes/enemies/enemy_chaser.tscn")
const SHOOTER_SCENE: PackedScene = preload("res://scenes/enemies/enemy_shooter.tscn")
const BRUTE_DATA: EnemyData = preload("res://resources/enemies/brute.tres")

var _root: Node2D
var _target: Node2D


func before_all() -> void:
	GameFeel.enabled = false


func after_all() -> void:
	GameFeel.enabled = true


func before_each() -> void:
	_root = Node2D.new()
	add_child_autofree(_root)
	_target = Node2D.new()
	_root.add_child(_target)


func _spawn(scene: PackedScene, at: Vector2, data: EnemyData = null) -> Enemy:
	var enemy := scene.instantiate() as Enemy
	if data != null:
		enemy.data = data
	enemy.target = _target
	enemy.position = at
	_root.add_child(enemy)
	return enemy


func _state(enemy: Enemy) -> StringName:
	return enemy.state_machine.get_current_state_name()


func _is_in(enemy: Enemy, state: StringName) -> Callable:
	return func() -> bool: return _state(enemy) == state


func test_data_is_applied_with_difficulty_scaling() -> void:
	var enemy := CHASER_SCENE.instantiate() as Enemy
	enemy.health_multiplier = 2.0
	enemy.damage_multiplier = 1.5
	_root.add_child(enemy)
	assert_eq(enemy.health.max_health, enemy.data.max_health * 2.0)
	assert_eq(enemy.health.current_health, enemy.health.max_health)
	assert_eq(enemy.contact_hitbox.damage, enemy.data.contact_damage * 1.5)
	assert_eq(enemy.visual.color, enemy.data.color)


func test_idle_until_target_is_in_aggro_range() -> void:
	_target.position = Vector2(2000, 0)
	var enemy := _spawn(CHASER_SCENE, Vector2.ZERO)
	await wait_seconds(0.5)
	assert_eq(_state(enemy), &"Idle")
	_target.position = Vector2(250, 0)
	await wait_until(_is_in(enemy, &"Chase"), 1.0)
	assert_eq(_state(enemy), &"Chase")


func test_chaser_closes_distance_then_attacks_then_resumes() -> void:
	_target.position = Vector2(250, 0)
	var enemy := _spawn(CHASER_SCENE, Vector2.ZERO)
	watch_signals(enemy.state_machine)
	await wait_until(_is_in(enemy, &"Attack"), 3.0)
	assert_eq(_state(enemy), &"Attack")
	assert_gt(enemy.global_position.x, 100.0, "it walked towards the target first")
	await wait_until(_is_in(enemy, &"Chase"), 3.0)
	assert_eq(_state(enemy), &"Chase")
	assert_gt(enemy.attack_cooldown_left, 0.0, "attack must start its cooldown")


func test_walls_block_line_of_sight() -> void:
	var wall := StaticBody2D.new()
	wall.collision_layer = Layers.WORLD
	wall.position = Vector2(120, 0)
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(20, 400)
	shape.shape = rect
	wall.add_child(shape)
	_root.add_child(wall)
	_target.position = Vector2(240, 0)
	var enemy := _spawn(CHASER_SCENE, Vector2.ZERO)
	await wait_seconds(0.5)
	assert_false(enemy.has_line_of_sight())
	assert_eq(_state(enemy), &"Idle", "cannot notice a target it cannot see")


func test_hit_stuns_then_recovers() -> void:
	_target.position = Vector2(300, 0)
	var enemy := _spawn(CHASER_SCENE, Vector2.ZERO)
	await wait_until(_is_in(enemy, &"Chase"), 1.0)
	enemy.health.apply_damage(DamageInfo.new(1.0, Vector2(-300, 0)))
	assert_eq(_state(enemy), &"Stunned")
	assert_lt(enemy.velocity.x, 0.0, "knockback applied")
	await wait_until(_is_in(enemy, &"Chase"), 1.0)
	assert_eq(_state(enemy), &"Chase")


func test_stun_immune_variant_is_data_only() -> void:
	_target.position = Vector2(300, 0)
	var enemy := _spawn(CHASER_SCENE, Vector2.ZERO, BRUTE_DATA)
	await wait_until(_is_in(enemy, &"Chase"), 1.0)
	enemy.health.apply_damage(DamageInfo.new(1.0))
	assert_eq(_state(enemy), &"Chase", "stun_time 0 means hits do not interrupt")
	assert_eq(enemy.health.max_health, BRUTE_DATA.max_health)


func test_lethal_hit_enters_dead_emits_once_and_frees() -> void:
	var enemy := _spawn(CHASER_SCENE, Vector2.ZERO)
	watch_signals(enemy)
	watch_signals(EventBus)
	enemy.health.apply_damage(DamageInfo.new(999.0))
	assert_eq(_state(enemy), &"Dead")
	assert_signal_emit_count(enemy, "died", 1)
	assert_signal_emitted_with_parameters(EventBus, "enemy_died", [enemy])
	assert_false(enemy.is_in_group(&"enemies"), "dead enemies stop counting immediately")
	await wait_seconds(0.5)
	assert_freed(enemy, "enemy")


func test_shooter_keeps_distance_and_fires_projectiles() -> void:
	_target.position = Vector2(220, 0)
	var enemy := _spawn(SHOOTER_SCENE, Vector2.ZERO)
	watch_signals(EventBus)
	await wait_until(_is_in(enemy, &"Shoot"), 3.0)
	assert_eq(_state(enemy), &"Shoot")
	await wait_until(_is_in(enemy, &"KeepDistance"), 3.0)
	assert_signal_emitted(EventBus, "enemy_shot")
	var projectiles := get_tree().get_nodes_in_group(&"enemies").size()
	assert_eq(projectiles, 1, "sanity: only the shooter is in the enemies group")
	var found := false
	for node in get_tree().root.find_children("*", "Area2D", true, false):
		if node is Projectile and (node as Projectile).team == Layers.Team.ENEMY:
			found = true
			node.queue_free()
	assert_true(found, "an enemy-team projectile exists")


func test_shooter_backs_away_when_crowded() -> void:
	_target.position = Vector2(60, 0)
	var enemy := _spawn(SHOOTER_SCENE, Vector2.ZERO)
	await wait_until(func() -> bool: return enemy.global_position.x < -20.0, 3.0)
	assert_lt(enemy.global_position.x, -20.0)


func test_target_dying_sends_chaser_back_to_idle() -> void:
	_target.position = Vector2(300, 0)
	var enemy := _spawn(CHASER_SCENE, Vector2.ZERO)
	await wait_until(_is_in(enemy, &"Chase"), 1.0)
	_target.free()
	await wait_until(_is_in(enemy, &"Idle"), 1.0)
	assert_eq(_state(enemy), &"Idle")


func test_path_provider_is_used_when_the_direct_line_is_blocked() -> void:
	var wall := StaticBody2D.new()
	wall.collision_layer = Layers.WORLD
	wall.position = Vector2(100, 0)
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(20, 200)
	shape.shape = rect
	wall.add_child(shape)
	_root.add_child(wall)
	_target.position = Vector2(200, 0)
	var enemy := _spawn(CHASER_SCENE, Vector2.ZERO)
	var calls := [0]
	enemy.path_provider = func(_from: Vector2, _to: Vector2) -> PackedVector2Array:
		calls[0] += 1
		return PackedVector2Array([Vector2(0, 160), Vector2(200, 160), Vector2(200, 0)])
	enemy.state_machine.transition_to(&"Chase")
	await wait_until(func() -> bool: return enemy.global_position.y > 60.0, 3.0)
	assert_gt(calls[0], 0)
	assert_gt(enemy.global_position.y, 60.0, "followed the detour instead of pushing into the wall")


func _spawn_player(at: Vector2) -> Player:
	var player := load("res://scenes/player/player.tscn").instantiate() as Player
	var input := ScriptedPlayerInput.new()
	player.input = input
	player.add_child(input)
	player.position = at
	_root.add_child(player)
	return player


func test_chaser_hurts_the_real_player_and_knocks_them_back() -> void:
	var player := _spawn_player(Vector2(200, 0))
	_target.free()
	var enemy := CHASER_SCENE.instantiate() as Enemy
	enemy.target = player
	_root.add_child(enemy)
	watch_signals(EventBus)
	await wait_until(func() -> bool: return player.health.current_health < player.health.max_health, 5.0)
	assert_lt(player.health.current_health, player.health.max_health)
	assert_signal_emitted(EventBus, "player_damaged")
	assert_true(player.health.is_invulnerable(), "post-hit invulnerability started")


func test_shooter_projectile_hurts_the_real_player() -> void:
	var player := _spawn_player(Vector2(220, 0))
	_target.free()
	var enemy := SHOOTER_SCENE.instantiate() as Enemy
	enemy.target = player
	_root.add_child(enemy)
	await wait_until(func() -> bool: return player.health.current_health < player.health.max_health, 6.0)
	assert_lt(player.health.current_health, player.health.max_health)


func test_dashing_player_takes_no_contact_damage() -> void:
	var player := _spawn_player(Vector2.ZERO)
	_target.free()
	var enemy := CHASER_SCENE.instantiate() as Enemy
	enemy.position = Vector2(8, 0)
	_root.add_child(enemy)
	player.health.invulnerable = true
	await wait_seconds(0.4)
	assert_eq(player.health.current_health, player.health.max_health)
	player.health.invulnerable = false
	await wait_until(func() -> bool: return player.health.current_health < player.health.max_health, 2.0)
	assert_lt(player.health.current_health, player.health.max_health, "lingering contact hits once the dash ends")


func test_bare_base_scene_runs_alone_and_stun_falls_back_to_the_initial_state() -> void:
	# The base scene has Idle, Stunned and Dead only: nothing to chase with.
	var base := load("res://scenes/enemies/enemy_base.tscn").instantiate() as Enemy
	base.data = BRUTE_DATA.duplicate() as EnemyData
	base.data.stun_time = 0.05
	base.target = _target
	_target.position = Vector2(100, 0)
	_root.add_child(base)
	await wait_seconds(0.4)
	assert_eq(_state(base), &"Idle", "no wake state to go to, so it stays idle without erroring")
	base.health.apply_damage(DamageInfo.new(1.0))
	assert_eq(_state(base), &"Stunned")
	await wait_until(_is_in(base, &"Idle"), 1.0)
	assert_eq(_state(base), &"Idle")
	assert_engine_error_count(0)
