class_name LevelLayout
extends RefCounted
## The output of [LevelGenerator]: a grid of floor/wall cells plus the rooms
## that were carved into it. Pure data, no nodes.

var width: int
var height: int
var tile_size: int
## Row-major; 1 = floor, 0 = wall.
var cells: PackedByteArray
var rooms: Array[Rect2i] = []
var start_room: int = 0
var exit_room: int = 0


func _init(p_width: int, p_height: int, p_tile_size: int) -> void:
	width = p_width
	height = p_height
	tile_size = p_tile_size
	cells = PackedByteArray()
	cells.resize(width * height)


func in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height


func is_floor(cell: Vector2i) -> bool:
	return in_bounds(cell) and cells[cell.y * width + cell.x] == 1


## Carves floor. The outermost ring is never carved, so the map is always
## sealed by walls and nothing can leave it.
func set_floor(cell: Vector2i) -> void:
	if cell.x >= 1 and cell.y >= 1 and cell.x < width - 1 and cell.y < height - 1:
		cells[cell.y * width + cell.x] = 1


func cell_center(cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.5)) * tile_size


func cell_at(point: Vector2) -> Vector2i:
	return Vector2i((point / tile_size).floor())


func get_start_cell() -> Vector2i:
	return rooms[start_room].get_center()


func get_exit_cell() -> Vector2i:
	return rooms[exit_room].get_center()


## Floor cells where enemies may appear: inside every room except the start
## room, one tile away from the room's walls.
func get_spawn_cells() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for i in rooms.size():
		if i == start_room:
			continue
		var inner := rooms[i].grow(-1)
		for y in range(inner.position.y, inner.end.y):
			for x in range(inner.position.x, inner.end.x):
				result.append(Vector2i(x, y))
	return result


## Walking distance in tiles from [param origin] to every reachable floor
## cell (4-connected flood fill). Unreachable cells are absent.
func get_distances_from(origin: Vector2i) -> Dictionary[Vector2i, int]:
	var distances: Dictionary[Vector2i, int] = {}
	if not is_floor(origin):
		return distances
	distances[origin] = 0
	var frontier: Array[Vector2i] = [origin]
	var head := 0
	while head < frontier.size():
		var current := frontier[head]
		head += 1
		for offset: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next := current + offset
			if is_floor(next) and not distances.has(next):
				distances[next] = distances[current] + 1
				frontier.append(next)
	return distances


func count_floor_cells() -> int:
	return cells.count(1)
