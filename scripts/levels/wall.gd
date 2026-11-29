@tool
class_name Wall
extends StaticBody2D
## A rectangular wall for handcrafted levels: set [member size] in the
## inspector and it draws itself and builds its own collider.

@export var size: Vector2 = Vector2(64.0, 64.0):
	set(value):
		size = value
		_refresh()
@export var color: Color = Color(0.3, 0.34, 0.45):
	set(value):
		color = value
		queue_redraw()
@export var face_color: Color = Color(0.2, 0.23, 0.32):
	set(value):
		face_color = value
		queue_redraw()

var _shape: CollisionShape2D


func _ready() -> void:
	collision_layer = Layers.WORLD
	collision_mask = 0
	# Created in code (and left unowned, so it is never saved into the scene):
	# the collider can then never disagree with the drawn size.
	_shape = CollisionShape2D.new()
	_shape.shape = RectangleShape2D.new()
	add_child(_shape)
	_refresh()


func _draw() -> void:
	var rect := Rect2(-size * 0.5, size)
	draw_rect(rect, color)
	var face_height := minf(12.0, size.y * 0.4)
	draw_rect(Rect2(Vector2(rect.position.x, rect.end.y - face_height), Vector2(size.x, face_height)), face_color)


func _refresh() -> void:
	if _shape != null:
		(_shape.shape as RectangleShape2D).size = size
	queue_redraw()
