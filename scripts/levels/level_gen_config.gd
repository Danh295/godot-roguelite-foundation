class_name LevelGenConfig
extends Resource
## Tuning knobs for [LevelGenerator]. All sizes are in tiles.

@export var map_size: Vector2i = Vector2i(64, 44)
## Minimum and maximum number of rooms (x = min, y = max).
@export var room_count: Vector2i = Vector2i(6, 9)
@export var room_min_size: Vector2i = Vector2i(7, 6)
@export var room_max_size: Vector2i = Vector2i(13, 10)
## Wall tiles kept between neighbouring rooms.
@export var room_margin: int = 2
@export var corridor_width: int = 2
## Chance per room of one extra corridor, creating loops to flank through.
@export_range(0.0, 1.0) var extra_corridor_chance: float = 0.3
## Pixels per tile.
@export var tile_size: int = 32
