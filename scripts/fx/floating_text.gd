class_name FloatingText
extends Label
## A short text that drifts up, fades and frees itself (damage numbers).

@export var rise: float = 34.0
@export var duration: float = 0.6


## Call after adding to the tree.
func play(content: String, at: Vector2, text_color: Color = Color.WHITE, font_size: int = 16) -> void:
	text = content
	add_theme_font_size_override(&"font_size", font_size)
	add_theme_color_override(&"font_color", text_color)
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# Centre on the hit, with a little scatter so stacked hits stay readable.
	size = Vector2(80.0, 24.0)
	position = at - size * 0.5 + Vector2(randf_range(-10.0, 10.0), -18.0)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(self, "position:y", position.y - rise, duration) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "modulate:a", 0.0, duration).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(queue_free)
