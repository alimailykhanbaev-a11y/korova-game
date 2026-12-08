shader_type spatial;
render_mode cull_disabled;
// Тёмный камень логова йети: слои породы, снег на верхних гранях (как камни Царства льда).
// COLOR.g — яркость (в тоннеле убывает вглубь до полной черноты).

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D noise_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform float snow_add = 0.0;
varying vec3 wpos;
varying vec3 wnorm;
varying float ly;

float tri(vec3 p, vec3 w) {
	return texture(noise_tex, p.zy).r * w.x + texture(noise_tex, p.xz).r * w.y + texture(noise_tex, p.xy).r * w.z;
}

void vertex() {
	ly = VERTEX.y;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec3 n = normalize(wnorm);
	if (!FRONT_FACING) {
		n = -n;
	}
	vec3 w = pow(abs(n), vec3(4.0));
	w /= w.x + w.y + w.z;
	float big = tri(wpos * 0.05, w);
	float mid = tri(wpos * 0.22, w);
	float fine = tri(wpos * 1.1, w);
	float strata = texture(noise_tex, vec2((wpos.x + wpos.z) * 0.02, wpos.y * 0.16 + big * 0.2)).r;
	vec3 rock = mix(vec3(0.15, 0.15, 0.17), vec3(0.34, 0.34, 0.37), smoothstep(0.3, 0.7, strata * 0.5 + big * 0.5));
	rock *= 0.75 + mid * 0.35 + fine * 0.22;
	float snow = smoothstep(0.52, 0.78, n.y + (mid - 0.5) * 0.45 + (fine - 0.5) * 0.15);
	snow = clamp(snow + snow_add, 0.0, 1.0) * COLOR.b;
	vec3 snow_c = vec3(0.84, 0.90, 0.98) * (0.94 + mid * 0.1);
	vec3 col = mix(rock, snow_c, snow);
	// иней в щербинах
	col = mix(col, vec3(0.70, 0.82, 0.95), smoothstep(0.62, 0.8, fine) * 0.25 * (1.0 - snow));
	col *= COLOR.g;
	vec2 a = (texture(noise_normal, wpos.zy * 0.4).xy * 2.0 - 1.0);
	vec2 b = (texture(noise_normal, wpos.xz * 0.4).xy * 2.0 - 1.0);
	vec2 c = (texture(noise_normal, wpos.xy * 0.4).xy * 2.0 - 1.0);
	vec3 bump = vec3(0.0, a.y, a.x) * w.x + vec3(b.x, 0.0, b.y) * w.y + vec3(c.x, c.y, 0.0) * w.z;
	ALBEDO = col;
	EMISSION = snow_c * snow * 0.16 * COLOR.g;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n + bump * 0.35 * (1.0 - snow * 0.6)), 0.0)).xyz);
	ROUGHNESS = mix(0.9, 0.85, snow);
	SPECULAR = 0.2 * COLOR.g;
}
