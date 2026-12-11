shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;
// Мягкий закрученный свет внутри кольца портала (мультяшно, без текстур)
uniform vec3 col_a : source_color = vec3(0.25, 0.85, 1.0);
uniform vec3 col_b : source_color = vec3(0.75, 0.35, 1.0);
uniform float fade = 1.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float sw = sin(a * 3.0 + r * 7.0 - TIME * 2.2) * 0.5 + 0.5;
	float sw2 = sin(a * 5.0 - r * 11.0 + TIME * 1.7) * 0.5 + 0.5;
	float body = smoothstep(1.0, 0.72, r);
	float core = smoothstep(0.55, 0.0, r);
	vec3 c = mix(col_a, col_b, sw * 0.8 + r * 0.3);
	ALBEDO = min(c * (0.55 + 0.4 * sw2) + core * vec3(0.5), vec3(1.0));
	ALPHA = body * (0.72 + 0.2 * sw) * fade;
}
