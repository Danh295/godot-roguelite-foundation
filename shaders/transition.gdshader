shader_type canvas_item;
// Iris wipe used by SceneManager. progress 0 = fully open, 1 = fully covered.

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec4 color : source_color = vec4(0.02, 0.02, 0.04, 1.0);
// Width / height of the rect, so the iris stays circular.
uniform float aspect = 1.7778;
uniform float softness = 0.04;

void fragment() {
	vec2 p = UV - vec2(0.5);
	p.x *= aspect;
	float max_radius = length(vec2(0.5 * aspect, 0.5)) + softness;
	float radius = (1.0 - progress) * max_radius;
	float alpha = smoothstep(radius - softness, radius, length(p));
	// step() guarantees a pixel-perfect clear screen at rest.
	COLOR = vec4(color.rgb, alpha * step(0.0001, progress));
}
