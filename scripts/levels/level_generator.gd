class_name LevelGenerator
extends RefCounted
## Rooms-and-corridors dungeon generator.
##
## A pure function of (config, seed): no nodes, no globals, no engine RNG
## state. That makes layouts reproducible (retry a floor, share a seed) and
## testable without a scene tree.
##
## Algorithm: scatter non-overlapping rooms, then link each room to the
## nearest room that is already linked. Building a tree this way guarantees
## every room is reachable; a few extra corridors then add loops.

const _MAX_PLACEMENT_ATTEMPTS: int = 300


static func generate(config: LevelGenConfig, level_seed: int) -> LevelLayout:
	var rng := RandomNumberGenerator.new()
	rng.seed = level_seed
	var layout := LevelLayout.new(config.map_size.x, config.map_size.y, config.tile_size)

	_place_rooms(layout, config, rng)
	for room in layout.rooms:
		_carve_rect(layout, room)
	_connect_rooms(layout, config, rng)
	_choose_start_and_exit(layout)
	return layout


static func _place_rooms(layout: LevelLayout, config: LevelGenConfig, rng: RandomNumberGenerator) -> void:
	var wanted := rng.randi_range(config.room_count.x, maxi(config.room_count.x, config.room_count.y))
	for attempt in _MAX_PLACEMENT_ATTEMPTS:
		if layout.rooms.size() >= wanted:
			break
		var size := Vector2i(
			rng.randi_range(config.room_min_size.x, maxi(config.room_min_size.x, config.room_max_size.x)),
			rng.randi_range(config.room_min_size.y, maxi(config.room_min_size.y, config.room_max_size.y)))
		var max_position := config.map_size - size - Vector2i.ONE
		if max_position.x < 1 or max_position.y < 1:
			continue
		var room := Rect2i(Vector2i(rng.randi_range(1, max_position.x), rng.randi_range(1, max_position.y)), size)
		var padded := room.grow(config.room_margin)
		var overlaps := false
		for other in layout.rooms:
			if padded.intersects(other):
				overlaps = true
				break
		if not overlaps:
			layout.rooms.append(room)
	# A level needs somewhere to start and somewhere to go. If the config is
	# too cramped for random placement, fall back to two fixed rooms.
	if layout.rooms.size() < 2:
		layout.rooms.clear()
		var half := config.map_size / 2
		layout.rooms.append(Rect2i(Vector2i(1, 1), (half - Vector2i(2, 2)).max(Vector2i(3, 3))))
		layout.rooms.append(Rect2i(half + Vector2i.ONE, (half - Vector2i(3, 3)).max(Vector2i(3, 3))))


static func _connect_rooms(layout: LevelLayout, config: LevelGenConfig, rng: RandomNumberGenerator) -> void:
	for i in range(1, layout.rooms.size()):
		var nearest := 0
		var nearest_distance := INF
		for j in i:
			var distance := Vector2(layout.rooms[i].get_center()).distance_to(Vector2(layout.rooms[j].get_center()))
			if distance < nearest_distance:
				nearest_distance = distance
				nearest = j
		_carve_corridor(layout, layout.rooms[i].get_center(), layout.rooms[nearest].get_center(), config.corridor_width, rng)
	for i in layout.rooms.size():
		if layout.rooms.size() > 2 and rng.randf() < config.extra_corridor_chance:
			var other := rng.randi_range(0, layout.rooms.size() - 1)
			if other != i:
				_carve_corridor(layout, layout.rooms[i].get_center(), layout.rooms[other].get_center(), config.corridor_width, rng)


## L-shaped corridor; which leg comes first is random so levels do not all
## lean the same way.
static func _carve_corridor(layout: LevelLayout, from: Vector2i, to: Vector2i, width: int, rng: RandomNumberGenerator) -> void:
	var corner := Vector2i(to.x, from.y) if rng.randf() < 0.5 else Vector2i(from.x, to.y)
	_carve_line(layout, from, corner, width)
	_carve_line(layout, corner, to, width)


static func _carve_line(layout: LevelLayout, from: Vector2i, to: Vector2i, width: int) -> void:
	var top_left := Vector2i(mini(from.x, to.x), mini(from.y, to.y))
	var bottom_right := Vector2i(maxi(from.x, to.x), maxi(from.y, to.y))
	_carve_rect(layout, Rect2i(top_left, bottom_right - top_left + Vector2i(width, width)))


static func _carve_rect(layout: LevelLayout, rect: Rect2i) -> void:
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			layout.set_floor(Vector2i(x, y))


## Start in the first room; exit in the room that is the longest *walk* away
## (not straight-line), so the player crosses most of the level.
static func _choose_start_and_exit(layout: LevelLayout) -> void:
	layout.start_room = 0
	var distances := layout.get_distances_from(layout.get_start_cell())
	var farthest := -1
	for i in range(1, layout.rooms.size()):
		var distance: int = distances.get(layout.rooms[i].get_center(), -1)
		if distance > farthest:
			farthest = distance
			layout.exit_room = i
