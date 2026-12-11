shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
// Лёгкий столб энергии над кругом телепорта: полосы бегут вверх, наверху растворяется.
uniform vec3 col : source_color = vec3(0.65, 0.3, 1.0);
instance uniform float fade = 0.0;

void fragment() {
	float h = 1.0 - UV.y;           // 0 внизу, 1 вверху
	float streak = sin(UV.x * 40.0 + sin(h * 6.0 + TIME) * 1.5) * 0.5 + 0.5;
	float flow = sin(h * 12.0 - TIME * 3.0 + UV.x * 18.0) * 0.5 + 0.5;
	float a = pow(1.0 - h, 1.3) * (0.16 + 0.3 * streak * flow);
	ALBEDO = mix(col, vec3(1.0, 0.7, 1.0), flow * 0.35) * fade;
	ALPHA = a * smoothstep(0.0, 0.04, h) * fade;
}
