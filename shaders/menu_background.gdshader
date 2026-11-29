shader_type canvas_item;
// Slow drifting gradient with a faint scrolling grid, for menu backdrops.

uniform vec4 top_color : source_color = vec4(0.05, 0.07, 0.13, 1.0);
uniform vec4 bottom_color : source_color = vec4(0.1, 0.05, 0.14, 1.0);
uniform vec4 grid_color : source_color = vec4(0.4, 0.8, 1.0, 1.0);

void fragment() {
	float wave = sin((UV.x + UV.y) * 4.0 + TIME * 0.3) * 0.5 + 0.5;
	vec3 base = mix(top_color.rgb, bottom_color.rgb, clamp(UV.y + wave * 0.15, 0.0, 1.0));
	vec2 cell = fract((UV + vec2(TIME * 0.01, TIME * 0.006)) * vec2(24.0, 13.5));
	float line = max(step(0.97, cell.x), step(0.97, cell.y));
	COLOR = vec4(base + grid_color.rgb * line * 0.05, 1.0);
}
