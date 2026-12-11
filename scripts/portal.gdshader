shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
// Светящийся круг телепорта на полу: фиолетовые кольца бегут к центру, по кругу бежит лучик.
uniform vec3 col_a : source_color = vec3(0.32, 0.05, 0.65);
uniform vec3 col_b : source_color = vec3(0.95, 0.6, 1.0);
uniform vec3 pink : source_color = vec3(1.0, 0.25, 0.7);
instance uniform float fade = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p) * 1.05;
	float a = atan(p.y, p.x);
	float body = smoothstep(1.0, 0.9, r);
	float rim = smoothstep(0.72, 0.97, r) * body;
	float rings = sin(r * 22.0 + TIME * 3.2) * 0.5 + 0.5;
	float spiral = sin(a * 4.0 - r * 9.0 + TIME * 2.4) * 0.5 + 0.5;
	float sweep = smoothstep(0.82, 1.0, sin(a - TIME * 2.2) * 0.5 + 0.5) * smoothstep(0.2, 0.9, r);
	float core = smoothstep(0.55, 0.0, r);
	vec3 c = mix(col_a, col_b, rings * 0.3 + spiral * 0.25 + core * 0.5);
	c += pink * (sweep * 0.5 + rim * 0.2);
	c += col_b * core * (0.3 + 0.2 * sin(TIME * 4.0));
	ALBEDO = c * fade;
	ALPHA = body * (0.55 + 0.25 * spiral + 0.25 * rim) * fade;
}
