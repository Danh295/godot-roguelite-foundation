@tool
class_name ShapeVisual
extends Node2D
## Draws an entity as a flat primitive, with hit-flash and squash helpers.
##
## Stands in for sprites: the project ships no image files. Replace this node
## with a Sprite2D/AnimatedSprite2D exposing flash() and punch() to reskin an
## entity without touching its logic.

enum Shape { CIRCLE, TRIANGLE, SQUARE, DIAMOND, HEXAGON }

const FLASH_SHADER: Shader = preload("res://shaders/hit_flash.gdshader")

@export var shape: Shape = Shape.CIRCLE:
	set(value):
		shape = value
		queue_redraw()
@export var radius: float = 12.0:
	set(value):
		radius = value
		queue_redraw()
@export var color: Color = Color.WHITE:
	set(value):
		color = value
		queue_redraw()
@export var outline_color: Color = Color(0.0, 0.0, 0.0, 0.55):
	set(value):
		outline_color = value
		queue_redraw()
@export var outline_width: float = 2.0:
	set(value):
		outline_width = value
		queue_redraw()
## Draws a bright wedge on the +X side so facing is readable.
@export var show_facing: bool = false:
	set(value):
		show_facing = value
		queue_redraw()

var _flash_tween: Tween
var _punch_tween: Tween


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	# One material per instance: a shared one would flash every enemy at once.
	var flash_material := ShaderMaterial.new()
	flash_material.shader = FLASH_SHADER
	material = flash_material


func _draw() -> void:
	if shape == Shape.CIRCLE:
		draw_circle(Vector2.ZERO, radius, color)
		if outline_width > 0.0:
			draw_circle(Vector2.ZERO, radius, outline_color, false, outline_width, true)
	else:
		var points := _polygon_points()
		draw_colored_polygon(points, color)
		if outline_width > 0.0:
			points.append(points[0])
			draw_polyline(points, outline_color, outline_width, true)
	if show_facing:
		var tip := Vector2(radius * 1.05, 0.0)
		var wedge := PackedVector2Array([
			tip, Vector2(radius * 0.35, -radius * 0.38), Vector2(radius * 0.35, radius * 0.38),
		])
		draw_colored_polygon(wedge, color.lightened(0.6))


## Flashes towards [param flash_color], fading over [param duration] seconds.
func flash(duration: float = 0.12, flash_color: Color = Color.WHITE) -> void:
	var shader_material := material as ShaderMaterial
	if shader_material == null:
		return
	if _flash_tween != null:
		_flash_tween.kill()
	shader_material.set_shader_parameter(&"flash_color", flash_color)
	shader_material.set_shader_parameter(&"flash", 1.0)
	_flash_tween = create_tween()
	# tween_method: "shader_parameter/flash" is not a tweenable property path
	# until the shader has been compiled (never, when headless).
	_flash_tween.tween_method(
		func(value: float) -> void: shader_material.set_shader_parameter(&"flash", value),
		1.0, 0.0, duration)


## Pops the scale and lets it spring back.
func punch(amount: float = 0.3, duration: float = 0.2) -> void:
	if _punch_tween != null:
		_punch_tween.kill()
	scale = Vector2.ONE * (1.0 + amount)
	_punch_tween = create_tween()
	_punch_tween.tween_property(self, "scale", Vector2.ONE, duration) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Grows in from nothing (spawn). Shares the punch tween so a hit landing
## mid-spawn takes over cleanly instead of fighting it.
func appear(duration: float = 0.25) -> void:
	if _punch_tween != null:
		_punch_tween.kill()
	scale = Vector2.ZERO
	_punch_tween = create_tween()
	_punch_tween.tween_property(self, "scale", Vector2.ONE, duration) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Shrinks and fades out (death). Cancels a running punch so they do not fight
## over the scale. Returns the tween so callers can chain a callback.
func collapse(duration: float = 0.22) -> Tween:
	if _punch_tween != null:
		_punch_tween.kill()
	var tween := create_tween().set_parallel(true)
	tween.tween_property(self, "scale", Vector2.ZERO, duration) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tween.tween_property(self, "modulate:a", 0.0, duration)
	return tween


func _polygon_points() -> PackedVector2Array:
	var sides := 4
	var angle_offset := 0.0
	match shape:
		Shape.TRIANGLE:
			sides = 3
		Shape.SQUARE:
			angle_offset = PI / 4.0
		Shape.DIAMOND:
			sides = 4
		Shape.HEXAGON:
			sides = 6
	var points := PackedVector2Array()
	for i in sides:
		points.append(Vector2.from_angle(angle_offset + TAU * i / sides) * radius)
	return points
