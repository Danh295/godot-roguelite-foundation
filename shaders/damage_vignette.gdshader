shader_type canvas_item;
// Coloured screen-edge glow. The HUD drives `intensity` on hits and at low health.

uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform vec4 color : source_color = vec4(0.9, 0.1, 0.15, 1.0);

void fragment() {
	float distance_from_center = length(UV - vec2(0.5)) * 1.4142;
	COLOR = vec4(color.rgb, smoothstep(0.45, 1.0, distance_from_center) * intensity);
}
