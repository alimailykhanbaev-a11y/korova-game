shader_type spatial;
render_mode cull_disabled;
// Гладкий камень пещеры: слои породы, потёки воды, шершавость. Без углов.
// COLOR.r — затенение в углублениях.

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D noise_normal : hint_normal, repeat_enable, filter_linear_mipmap;
varying vec3 wpos;
varying vec3 wnorm;

float tri(vec3 p, vec3 w) {
	return texture(noise_tex, p.zy).r * w.x + texture(noise_tex, p.xz).r * w.y + texture(noise_tex, p.xy).r * w.z;
}

void vertex() {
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
	float big = tri(wpos * 0.04, w);
	float mid = tri(wpos * 0.2, w);
	float fine = tri(wpos * 1.1, w);
	float strata = texture(noise_tex, vec2((wpos.x + wpos.z) * 0.012, wpos.y * 0.11 + big * 0.12)).r;
	float wet = smoothstep(0.52, 0.66, texture(noise_tex, vec2((wpos.x - wpos.z) * 0.11, wpos.y * 0.015)).r) * (1.0 - abs(n.y));

	vec3 col = mix(vec3(0.135, 0.115, 0.10), vec3(0.27, 0.235, 0.20), smoothstep(0.3, 0.7, strata * 0.55 + big * 0.45));
	col *= 0.72 + mid * 0.35 + fine * 0.25;
	col = mix(col, col * vec3(0.55, 0.57, 0.6), wet);
	col = mix(col, col * vec3(0.85, 1.0, 0.75), smoothstep(0.55, 0.7, mid) * 0.5);
	col *= mix(0.45, 1.0, COLOR.r);

	float k1 = 0.35;
	float k2 = 1.5;
	vec2 a = (texture(noise_normal, wpos.zy * k1).xy + texture(noise_normal, wpos.zy * k2).xy * 0.5) * 2.0 - 1.5;
	vec2 b = (texture(noise_normal, wpos.xz * k1).xy + texture(noise_normal, wpos.xz * k2).xy * 0.5) * 2.0 - 1.5;
	vec2 c = (texture(noise_normal, wpos.xy * k1).xy + texture(noise_normal, wpos.xy * k2).xy * 0.5) * 2.0 - 1.5;
	vec3 bump = vec3(0.0, a.y, a.x) * w.x + vec3(b.x, 0.0, b.y) * w.y + vec3(c.x, c.y, 0.0) * w.z;
	ALBEDO = col;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n + bump * 0.4), 0.0)).xyz);
	ROUGHNESS = mix(0.92, 0.35, wet);
	SPECULAR = mix(0.25, 0.5, wet);
	AO = mix(0.5, 1.0, COLOR.r);
}
