shader_type spatial;
render_mode cull_back;
// Мультяшные деревья, кусты и камни: мягкий свет, подсветка листвы насквозь, лёгкий ветер.
// COLOR.rgb — цвет, COLOR.a — листва (1) или кора/камень (0).

uniform float snow_cut = 0.0;   // выше — снег только на верхушках (скалы Вершины)
uniform float snow = 0.0;       // засыпано снегом
uniform float lichen = 0.0;     // редкий охристый лишайник (гранит Вершины)
uniform float moss = 0.0;       // мох сверху (камни)
uniform float sway = 0.0;       // качается на ветру

varying vec3 wn;
varying vec3 wp;
varying vec3 vc;
varying float leaf;
varying float under;

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x), mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x), mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	vec3 org = MODEL_MATRIX[3].xyz;
	// каждое дерево чуть своего оттенка
	float id = fract(sin(dot(org.xz, vec2(12.9898, 78.233))) * 43758.5);
	vc = pow(COLOR.rgb, vec3(2.2)) * mix(vec3(0.82, 0.86, 0.95), vec3(1.16, 1.08, 0.92), id);
	leaf = COLOR.a;
	float h = max(VERTEX.y - 1.0, 0.0);
	float t = TIME * 1.1 + org.x * 0.13 + org.z * 0.11;
	VERTEX.x += (sin(t) + sin(t * 2.3 + VERTEX.y) * 0.35) * h * 0.010 * sway;
	VERTEX.z += cos(t * 0.8) * h * 0.007 * sway;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(wn);
	float big = vnoise(wp * 0.8);
	float small = vnoise(wp * mix(vec3(5.0, 1.6, 5.0), vec3(3.2), leaf));
	vec3 col = vc * (0.84 + big * 0.2 + small * 0.14);
	// полоски коры
	float bark = (1.0 - leaf) * sway;
	float grain = vnoise(vec3(wp.x * 7.0, wp.y * 0.9, wp.z * 7.0));
	col *= 1.0 - bark * 0.32 * smoothstep(0.5, 0.75, grain);
	float mk = moss * smoothstep(0.35, 0.8, n.y + (big - 0.5) * 0.7);
	col = mix(col, vec3(0.13, 0.25, 0.06) * (0.8 + small * 0.4), mk * 0.75);
	float lk = lichen * smoothstep(0.78, 0.92, vnoise(wp * 0.35 + 7.0)) * smoothstep(0.2, 0.3, n.y) * smoothstep(0.75, 0.6, n.y);
	col = mix(col, vec3(0.43, 0.35, 0.18) * (0.9 + small * 0.2), lk * 0.4);
	// в снегах хвоя холоднее и спокойнее
	col = mix(col, mix(vec3(dot(col, vec3(0.3, 0.6, 0.1))), col, 0.6) * vec3(0.75, 0.95, 1.1), snow * leaf);
	float k = snow * smoothstep(0.1 + snow_cut, 0.55 + snow_cut, n.y + (big - 0.5) * 0.5 + (small - 0.5) * 0.15 + (vnoise(wp * 0.21) - 0.5) * 0.5);
	ALBEDO = mix(col, mix(vec3(0.88, 0.93, 1.0), vec3(0.94, 0.92, 0.88), snow_cut * 3.0), k * 0.95);
	ROUGHNESS = mix(0.85, 0.7, k);
	SPECULAR = 0.25;
	under = leaf * (1.0 - k);
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	vec3 lc = LIGHT_COLOR / PI;
	// мягкий переход от света к тени
	float w = mix(0.12, 0.35, leaf);
	float d = clamp((ndl + w) / (1.0 + w), 0.0, 1.0);
	DIFFUSE_LIGHT += mix(d, smoothstep(0.05, 0.75, d), 0.5) * ATTENUATION * lc;
	// солнце сквозь листву и светлая кромка
	float back = pow(clamp(dot(VIEW, -LIGHT), 0.0, 1.0), 3.0) * 0.6;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0) * clamp(ndl + 0.5, 0.0, 1.0);
	DIFFUSE_LIGHT += (back * under * vec3(1.1, 1.2, 0.5) + rim * 0.35 * (0.3 + under)) * ATTENUATION * lc;
	// свет, просочившийся сквозь крону на её изнанку
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += clamp(0.3 - ndl, 0.0, 1.0) * 0.22 * under * lc * clamp(dot(lc, vec3(0.33)), 0.0, 1.0) * vec3(0.95, 1.1, 0.75);
	}
	vec3 h = normalize(VIEW + LIGHT);
	SPECULAR_LIGHT += pow(max(dot(NORMAL, h), 0.0), 24.0) * 0.05 * ATTENUATION * lc * step(0.0, ndl);
}
