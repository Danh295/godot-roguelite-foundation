class_name LevelRenderer
extends Node2D
## Draws a [LevelLayout] with flat rectangles. Stands in for a TileMapLayer,
## which would need a texture atlas (the project ships no image files).

var layout: LevelLayout
var floor_color: Color = Color(0.13, 0.15, 0.2)
var floor_accent_color: Color = Color(0.15, 0.17, 0.23)
var wall_color: Color = Color(0.3, 0.34, 0.45)
var wall_face_color: Color = Color(0.2, 0.23, 0.32)


func _draw() -> void:
	if layout == null:
		return
	var tile := float(layout.tile_size)
	var size := Vector2(tile, tile)
	for y in layout.height:
		for x in layout.width:
			var cell := Vector2i(x, y)
			var origin := Vector2(cell) * tile
			if layout.is_floor(cell):
				# Checkerboard: gives the eye a reference for speed while moving.
				draw_rect(Rect2(origin, size), floor_accent_color if (x + y) % 2 == 0 else floor_color)
			elif _touches_floor(cell):
				draw_rect(Rect2(origin, size), wall_color)
				# Darker band where a wall faces the floor below it: cheap depth.
				if layout.is_floor(cell + Vector2i.DOWN):
					draw_rect(Rect2(origin + Vector2(0.0, tile * 0.6), Vector2(tile, tile * 0.4)), wall_face_color)


func _touches_floor(cell: Vector2i) -> bool:
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if layout.is_floor(cell + Vector2i(dx, dy)):
				return true
	return false
