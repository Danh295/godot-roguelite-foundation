shader_type canvas_item;
// Swirling exit portal. open 0 = dim and slow (locked), 1 = bright and fast.

uniform vec4 color : source_color = vec4(0.35, 1.0, 0.6, 1.0);
uniform float open : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float radius = length(p);
	float angle = atan(p.y, p.x);
	float swirl = sin(angle * 3.0 + radius * 9.0 - TIME * mix(1.0, 5.0, open)) * 0.5 + 0.5;
	float disc = smoothstep(1.0, 0.9, radius);
	float rim = smoothstep(0.7, 0.92, radius);
	float core = smoothstep(0.9, 0.0, radius);
	float alpha = disc * (0.2 + 0.6 * swirl * core + 0.5 * rim);
	COLOR = vec4(color.rgb * (0.6 + 0.7 * swirl), alpha * mix(0.5, 1.0, open));
}
