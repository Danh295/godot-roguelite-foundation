extends GutTest
## Generator guarantees: deterministic, sealed, and fully connected, across
## many seeds and across both shipped configurations.

const SEEDS: int = 40


func _configs() -> Array[LevelGenConfig]:
	var configs: Array[LevelGenConfig] = [LevelGenConfig.new()]
	for path: String in ["res://resources/levels/caverns.tres", "res://resources/levels/vaults.tres"]:
		configs.append((load(path) as LevelDefinition).gen_config)
	return configs


func test_same_seed_gives_identical_layout() -> void:
	var config := LevelGenConfig.new()
	var a := LevelGenerator.generate(config, 12345)
	var b := LevelGenerator.generate(config, 12345)
	assert_eq(a.cells, b.cells)
	assert_eq(a.rooms, b.rooms)
	assert_eq(a.start_room, b.start_room)
	assert_eq(a.exit_room, b.exit_room)


func test_different_seeds_give_different_layouts() -> void:
	var config := LevelGenConfig.new()
	assert_ne(LevelGenerator.generate(config, 1).cells, LevelGenerator.generate(config, 2).cells)


func test_generation_does_not_touch_the_global_rng() -> void:
	seed(4242)
	var expected := randi()
	seed(4242)
	LevelGenerator.generate(LevelGenConfig.new(), 7)
	assert_eq(randi(), expected, "the generator must only use its own seeded RNG")


func test_every_floor_cell_is_reachable_from_the_start() -> void:
	for config in _configs():
		for i in SEEDS:
			var layout := LevelGenerator.generate(config, i * 7919 + 1)
			var reachable := layout.get_distances_from(layout.get_start_cell()).size()
			if reachable != layout.count_floor_cells():
				fail_test("seed %d: %d of %d floor cells reachable" % [i * 7919 + 1, reachable, layout.count_floor_cells()])
				return
	pass_test("all layouts connected")


func test_map_border_is_always_solid() -> void:
	for config in _configs():
		for i in SEEDS:
			var layout := LevelGenerator.generate(config, i + 100)
			for x in layout.width:
				if layout.is_floor(Vector2i(x, 0)) or layout.is_floor(Vector2i(x, layout.height - 1)):
					fail_test("seed %d: floor on the top/bottom border" % (i + 100))
					return
			for y in layout.height:
				if layout.is_floor(Vector2i(0, y)) or layout.is_floor(Vector2i(layout.width - 1, y)):
					fail_test("seed %d: floor on the left/right border" % (i + 100))
					return
	pass_test("all layouts sealed")


func test_room_count_and_start_exit_are_sane() -> void:
	for config in _configs():
		for i in SEEDS:
			var layout := LevelGenerator.generate(config, i + 500)
			assert_gte(layout.rooms.size(), 2)
			assert_lte(layout.rooms.size(), config.room_count.y)
			assert_ne(layout.start_room, layout.exit_room)
			assert_true(layout.is_floor(layout.get_start_cell()))
			assert_true(layout.is_floor(layout.get_exit_cell()))


func test_rooms_do_not_overlap() -> void:
	var layout := LevelGenerator.generate(LevelGenConfig.new(), 77)
	for i in layout.rooms.size():
		for j in range(i + 1, layout.rooms.size()):
			assert_false(layout.rooms[i].intersects(layout.rooms[j]), "rooms %d and %d overlap" % [i, j])


func test_exit_is_the_farthest_room_by_walking_distance() -> void:
	var layout := LevelGenerator.generate(LevelGenConfig.new(), 31337)
	var distances := layout.get_distances_from(layout.get_start_cell())
	var exit_distance: int = distances[layout.get_exit_cell()]
	for i in layout.rooms.size():
		if i != layout.start_room:
			assert_lte(distances[layout.rooms[i].get_center()], exit_distance)


func test_spawn_cells_are_floor_and_outside_the_start_room() -> void:
	var layout := LevelGenerator.generate(LevelGenConfig.new(), 9)
	var cells := layout.get_spawn_cells()
	assert_gt(cells.size(), 0)
	var start := layout.rooms[layout.start_room]
	for cell in cells:
		if not layout.is_floor(cell) or start.has_point(cell):
			fail_test("bad spawn cell %s" % cell)
			return
	pass_test("spawn cells valid")


func test_cramped_config_falls_back_to_two_rooms() -> void:
	var config := LevelGenConfig.new()
	config.map_size = Vector2i(16, 12)
	config.room_min_size = Vector2i(30, 30)
	config.room_max_size = Vector2i(30, 30)
	var layout := LevelGenerator.generate(config, 1)
	assert_eq(layout.rooms.size(), 2)
	assert_eq(layout.get_distances_from(layout.get_start_cell()).size(), layout.count_floor_cells())


func test_cell_and_world_coordinates_round_trip() -> void:
	var layout := LevelLayout.new(10, 10, 32)
	assert_eq(layout.cell_center(Vector2i(2, 3)), Vector2(80, 112))
	assert_eq(layout.cell_at(Vector2(80, 112)), Vector2i(2, 3))
	assert_eq(layout.cell_at(Vector2(95.9, 127.9)), Vector2i(2, 3))
	assert_false(layout.is_floor(Vector2i(-1, 0)), "out of bounds is never floor")
