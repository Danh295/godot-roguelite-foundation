shader_type canvas_item;
// Blends whatever is drawn towards a solid colour. Used for hit flashes and
// attack telegraphs on ShapeVisual.

uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0);

void fragment() {
	COLOR = vec4(mix(COLOR.rgb, flash_color.rgb, flash), COLOR.a);
}
