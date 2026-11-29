class_name ProceduralLevel
extends Level
## A [Level] whose geometry, navigation and population come from
## [LevelGenerator]. The layout is fully determined by Level.level_seed.

var layout: LevelLayout

var _astar: AStarGrid2D = AStarGrid2D.new()


func _build() -> void:
	var config := definition.gen_config if definition != null else null
	if config == null:
		# No definition at all is the normal standalone (F6) case; a definition
		# that forgot its config is a data mistake worth flagging.
		if definition != null:
			push_warning("ProceduralLevel: level '%s' has no gen_config; using defaults" % definition.id)
		config = LevelGenConfig.new()
	layout = LevelGenerator.generate(config, level_seed)
	_build_walls()
	_build_navigation()
	_build_renderer()
	player_spawn.position = layout.cell_center(layout.get_start_cell())
	exit.position = layout.cell_center(layout.get_exit_cell())
	_spawn_enemies()


func find_path(from: Vector2, to: Vector2) -> PackedVector2Array:
	var start := layout.cell_at(to_local(from))
	var goal := layout.cell_at(to_local(to))
	if not layout.is_floor(start) or not layout.is_floor(goal):
		return PackedVector2Array()
	var path := _astar.get_point_path(start, goal)
	for i in path.size():
		path[i] = to_global(path[i])
	return path


## One collision rectangle per horizontal run of wall tiles. Only walls that
## touch floor get a collider: the solid interior can never be reached.
func _build_walls() -> void:
	var body := StaticBody2D.new()
	body.name = "Walls"
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	add_child(body)
	move_child(body, 0)
	var tile := float(layout.tile_size)
	for y in layout.height:
		var run_start := -1
		for x in layout.width + 1:
			var solid := x < layout.width and _is_boundary_wall(Vector2i(x, y))
			if solid and run_start < 0:
				run_start = x
			elif not solid and run_start >= 0:
				var shape := CollisionShape2D.new()
				var rectangle := RectangleShape2D.new()
				rectangle.size = Vector2((x - run_start) * tile, tile)
				shape.shape = rectangle
				shape.position = Vector2((run_start + x) * 0.5 * tile, (y + 0.5) * tile)
				body.add_child(shape)
				run_start = -1


func _is_boundary_wall(cell: Vector2i) -> bool:
	if layout.is_floor(cell):
		return false
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if layout.is_floor(cell + Vector2i(dx, dy)):
				return true
	return false


## AStarGrid2D rather than NavigationServer: the map already is a grid, so
## there is nothing to bake and it behaves identically when headless.
func _build_navigation() -> void:
	_astar.region = Rect2i(0, 0, layout.width, layout.height)
	_astar.cell_size = Vector2(layout.tile_size, layout.tile_size)
	_astar.offset = _astar.cell_size * 0.5
	# No corner cutting: bodies have width and would snag on wall corners.
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_astar.update()
	for y in layout.height:
		for x in layout.width:
			if not layout.is_floor(Vector2i(x, y)):
				_astar.set_point_solid(Vector2i(x, y), true)


func _build_renderer() -> void:
	var renderer := LevelRenderer.new()
	renderer.name = "Geometry"
	renderer.layout = layout
	if definition != null:
		renderer.floor_color = definition.floor_color
		renderer.floor_accent_color = definition.floor_accent_color
		renderer.wall_color = definition.wall_color
		renderer.wall_face_color = definition.wall_face_color
	add_child(renderer)
	move_child(renderer, 0)


func _spawn_enemies() -> void:
	if definition == null:
		return
	var spawns := definition.roll_spawns(floor_number, rng)
	var cells := layout.get_spawn_cells()
	# Fisher-Yates with our own rng: Array.shuffle() uses the global one and
	# would break seed determinism.
	for i in range(cells.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap := cells[i]
		cells[i] = cells[j]
		cells[j] = swap
	for i in mini(spawns.size(), cells.size()):
		spawn_enemy(spawns[i].scene, layout.cell_center(cells[i]), spawns[i].data)
