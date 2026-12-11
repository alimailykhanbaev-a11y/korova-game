shader_type spatial;
render_mode cull_disabled;
// Стены ледяной пещеры: камень, на котором местами лежат пласты и наплывы льда. Переход — по шуму, без швов и клеток.
// COLOR.r — затенение в углублениях (как у камня), COLOR.g — сколько тут льда (плавно по вершинам; кромку рисует шум).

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
	vec3 rock = mix(vec3(0.135, 0.12, 0.11), vec3(0.27, 0.25, 0.23), smoothstep(0.3, 0.7, strata * 0.55 + big * 0.45));
	rock *= (0.72 + mid * 0.35 + fine * 0.25) * mix(0.45, 1.0, COLOR.r);

	// где лёд: большие пласты (медленный шум, растянутый по высоте — натёки) плюс вершинная маска
	float flow = texture(noise_tex, vec2((wpos.x + wpos.z) * 0.045, wpos.y * 0.018 + big * 0.1)).r;
	float drip = texture(noise_tex, vec2((wpos.x - wpos.z) * 0.22, wpos.y * 0.035)).r;
	float m = COLOR.g * 1.15 + (flow - 0.5) * 0.9 + (drip - 0.5) * 0.35 + (mid - 0.5) * 0.25;
	float ice = smoothstep(0.46, 0.60, m);
	float frost = smoothstep(0.36, 0.5, m) * (1.0 - ice);

	vec3 icecol = mix(vec3(0.62, 0.77, 0.88), vec3(0.93, 0.97, 1.0), smoothstep(0.25, 0.75, flow * 0.6 + drip * 0.5));
	icecol = mix(icecol, vec3(0.5, 0.68, 0.82), smoothstep(0.55, 0.9, m) * 0.35);
	vec3 col = mix(rock, vec3(0.72, 0.78, 0.84), frost * 0.7);
	col = mix(col, icecol, ice);

	float k1 = 0.35;
	float k2 = 1.5;
	vec2 a = (texture(noise_normal, wpos.zy * k1).xy + texture(noise_normal, wpos.zy * k2).xy * 0.5) * 2.0 - 1.5;
	vec2 b = (texture(noise_normal, wpos.xz * k1).xy + texture(noise_normal, wpos.xz * k2).xy * 0.5) * 2.0 - 1.5;
	vec2 c = (texture(noise_normal, wpos.xy * k1).xy + texture(noise_normal, wpos.xy * k2).xy * 0.5) * 2.0 - 1.5;
	vec3 bump = vec3(0.0, a.y, a.x) * w.x + vec3(b.x, 0.0, b.y) * w.y + vec3(c.x, c.y, 0.0) * w.z;
	// лёд — плавные наплывы: крупный мягкий рельеф вместо мелкой шероховатости
	vec2 sa = texture(noise_normal, wpos.zy * 0.09).xy * 2.0 - 1.0;
	vec2 sb = texture(noise_normal, wpos.xz * 0.09).xy * 2.0 - 1.0;
	vec3 soft = vec3(0.0, sa.y, sa.x) * w.x + vec3(sb.x, 0.0, sb.y) * w.y;
	vec3 bn = mix(bump * 0.4, soft * 0.5, ice);
	ALBEDO = col;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n + bn), 0.0)).xyz);
	ROUGHNESS = mix(0.92, 0.07, ice) - frost * 0.2;
	SPECULAR = mix(0.25, 0.85, ice);
	float fr = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	EMISSION = icecol * ice * (0.05 + fr * 0.12);
	AO = mix(0.5, 1.0, COLOR.r);
}
