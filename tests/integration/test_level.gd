extends GutTest
## Levels as scenes: generated geometry, navigation, population, loot, exit.

const PROCEDURAL_SCENE: PackedScene = preload("res://scenes/levels/procedural_level.tscn")
const HUB_SCENE: PackedScene = preload("res://scenes/levels/level_hub.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const PICKUP_SCENE: PackedScene = preload("res://scenes/pickups/pickup.tscn")
const CAVERNS: LevelDefinition = preload("res://resources/levels/caverns.tres")


func before_all() -> void:
	GameFeel.enabled = false


func after_all() -> void:
	GameFeel.enabled = true


func _procedural(level_seed: int = 42, floor_number: int = 3) -> ProceduralLevel:
	var level := PROCEDURAL_SCENE.instantiate() as ProceduralLevel
	level.setup(CAVERNS, floor_number, level_seed)
	add_child_autofree(level)
	return level


func _enemies(level: Level) -> Array[Enemy]:
	var result: Array[Enemy] = []
	for child in level.enemies.get_children():
		result.append(child as Enemy)
	return result


func _kill_all(level: Level) -> void:
	for enemy in _enemies(level):
		enemy.health.apply_damage(DamageInfo.new(9999.0))


func test_procedural_level_builds_geometry_and_population() -> void:
	var level := _procedural()
	assert_not_null(level.layout)
	assert_gt(level.get_node("Walls").get_child_count(), 10, "wall colliders exist")
	assert_not_null(level.get_node_or_null("Geometry"))
	assert_gt(level.get_enemies_alive(), 0)
	assert_eq(level.get_enemies_alive(), level.enemies.get_child_count(), "no enemy is counted twice")
	assert_true(level.exit.locked)


func test_spawn_and_exit_sit_on_floor_in_different_rooms() -> void:
	var level := _procedural()
	var layout := level.layout
	assert_true(layout.is_floor(layout.cell_at(level.get_player_spawn())))
	assert_true(layout.is_floor(layout.cell_at(level.exit.position)))
	assert_gt(level.get_player_spawn().distance_to(level.exit.position), 200.0)


func test_enemies_spawn_on_floor_away_from_the_player_start() -> void:
	var level := _procedural()
	var start_room := level.layout.rooms[level.layout.start_room]
	for enemy in _enemies(level):
		var cell := level.layout.cell_at(enemy.position)
		assert_true(level.layout.is_floor(cell), "enemy inside a wall at %s" % cell)
		assert_false(start_room.has_point(cell), "enemy in the start room")


func test_same_seed_reproduces_the_level() -> void:
	var first := _procedural(77)
	var second := _procedural(77)
	assert_eq(first.layout.cells, second.layout.cells)
	var first_positions := _enemies(first).map(func(e: Enemy) -> Vector2: return e.position)
	var second_positions := _enemies(second).map(func(e: Enemy) -> Vector2: return e.position)
	assert_eq(first_positions, second_positions)


func test_enemies_are_scaled_by_floor() -> void:
	var level := _procedural(42, 5)
	var enemy := _enemies(level)[0]
	assert_almost_eq(enemy.health.max_health, enemy.data.max_health * CAVERNS.get_health_multiplier(5), 0.001)


func test_pathfinding_connects_spawn_to_exit_over_floor_only() -> void:
	var level := _procedural()
	var path := level.find_path(level.get_player_spawn(), level.exit.global_position)
	assert_gt(path.size(), 5)
	for point in path:
		if not level.layout.is_floor(level.layout.cell_at(point)):
			fail_test("path crosses a wall at %s" % point)
			return
	assert_eq(level.find_path(Vector2(-500, -500), level.exit.global_position).size(), 0,
			"no path from outside the map")


func test_walls_actually_block_movement() -> void:
	var level := _procedural()
	await wait_physics_frames(2)
	# Cast from the spawn far to the left: it must hit the level's own wall.
	var from := level.get_player_spawn()
	var query := PhysicsRayQueryParameters2D.create(from, from + Vector2(-5000, 0), Layers.WORLD)
	var hit := level.get_world_2d().direct_space_state.intersect_ray(query)
	assert_false(hit.is_empty())
	assert_gt(hit["position"].x, 0.0, "the hit is inside the map bounds")


func test_killing_every_enemy_clears_the_level_and_unlocks_the_exit() -> void:
	var level := _procedural()
	watch_signals(level)
	watch_signals(EventBus)
	var enemies := _enemies(level)
	for i in enemies.size() - 1:
		enemies[i].health.apply_damage(DamageInfo.new(9999.0))
	assert_true(level.exit.locked, "one enemy still alive")
	assert_signal_not_emitted(level, "cleared")
	enemies[-1].health.apply_damage(DamageInfo.new(9999.0))
	assert_false(level.exit.locked)
	assert_eq(level.get_enemies_alive(), 0)
	assert_signal_emit_count(level, "cleared", 1)
	assert_signal_emitted(EventBus, "level_cleared")


func test_dead_enemies_drop_loot() -> void:
	var level := _procedural()
	_kill_all(level)
	await wait_physics_frames(2)
	assert_gt(level.pickups.get_child_count(), 0)


func test_exit_needs_unlock_and_the_player_standing_in_it() -> void:
	var level := _procedural()
	var player := PLAYER_SCENE.instantiate() as Player
	add_child_autofree(player)
	watch_signals(level)
	player.global_position = level.exit.global_position
	await wait_until(level.exit.is_player_inside, 1.0)
	assert_false(level.exit.try_enter(), "still locked")
	_kill_all(level)
	assert_true(level.exit.try_enter())
	assert_signal_emit_count(level, "exit_reached", 1)
	player.global_position = level.get_player_spawn()
	await wait_until(func() -> bool: return not level.exit.is_player_inside(), 1.0)
	assert_false(level.exit.try_enter(), "player walked away")


func test_set_target_reaches_existing_and_later_enemies() -> void:
	var level := _procedural()
	var target := Node2D.new()
	add_child_autofree(target)
	level.set_target(target)
	for enemy in _enemies(level):
		assert_eq(enemy.target, target)
	var late := level.spawn_enemy(load("res://scenes/enemies/enemy_chaser.tscn"), level.get_player_spawn())
	assert_eq(late.target, target)
	assert_true(late.path_provider.is_valid(), "spawned enemies get the level's pathfinding")


func test_handcrafted_hub_follows_the_same_contract() -> void:
	var level := HUB_SCENE.instantiate() as Level
	level.setup(load("res://resources/levels/hub.tres"), 0, 1)
	add_child_autofree(level)
	assert_eq(level.get_enemies_alive(), 2, "hand-placed enemies are registered")
	assert_true(level.exit.locked)
	assert_eq(level.find_path(Vector2.ZERO, Vector2.ONE).size(), 0, "no nav data: enemies walk straight")
	watch_signals(level)
	_kill_all(level)
	assert_false(level.exit.locked)
	assert_signal_emitted(level, "cleared")


func test_level_without_enemies_starts_unlocked() -> void:
	var level := load("res://scenes/levels/level_base.tscn").instantiate() as Level
	add_child_autofree(level)
	assert_false(level.exit.locked)


func test_pickup_flies_to_the_player_and_is_collected() -> void:
	var player := PLAYER_SCENE.instantiate() as Player
	add_child_autofree(player)
	var pickup := PICKUP_SCENE.instantiate() as Pickup
	pickup.kind = &"coin"
	pickup.amount = 3
	pickup.position = Vector2(60, 0)
	add_child_autofree(pickup)
	watch_signals(EventBus)
	await wait_for_signal(EventBus.pickup_collected, 2.0)
	var parameters: Array = get_signal_parameters(EventBus, "pickup_collected")
	assert_eq(parameters[0], &"coin")
	assert_eq(parameters[1], 3)
	assert_lt((parameters[2] as Vector2).distance_to(player.global_position), 20.0, "collected at the player")


func test_pickup_outside_the_radius_stays_put() -> void:
	var player := PLAYER_SCENE.instantiate() as Player
	add_child_autofree(player)
	var pickup := PICKUP_SCENE.instantiate() as Pickup
	pickup.position = Vector2(player.pickup_radius + 100.0, 0)
	add_child_autofree(pickup)
	await wait_seconds(0.6)
	assert_almost_eq(pickup.position.x, player.pickup_radius + 100.0, 0.01)
