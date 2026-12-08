shader_type spatial;
render_mode unshaded, cull_front;
// Обводка тела; у расстёгнутого ворота тоньше, чтобы внутри не было чёрных клочков.
uniform int kind = 0;
uniform vec4 ink : source_color = vec4(0.1, 0.08, 0.12, 1.0);
void vertex() {
	vec3 p = CUSTOM0.xyz;
	float o = 0.125 * pow(clamp((p.y - 0.815) / 0.075, 0.0, 1.3), 0.8) - abs(p.x);
	float v = step(p.z, -0.02) * smoothstep(0.78, 0.81, p.y) * smoothstep(-0.05, -0.028, o);
	VERTEX += NORMAL * mix(0.011, 0.0, kind == 0 ? v : 0.0);
}
void fragment() { ALBEDO = ink.rgb; }
