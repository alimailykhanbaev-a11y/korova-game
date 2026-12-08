shader_type spatial;
render_mode cull_back;
// Мех оленя: мягкий свет, ворсинки, пушистая светлая кромка, белые пятнышки на спине.
// Всё считается по исходной позе (CUSTOM0.xyz), поэтому рисунок не «плывёт» при движении.
// CUSTOM0.w: 0 мех, 1 нос/копыто, 2 рог, 3 рот, 4 зуб (виден только ночью).
instance uniform float night = 0.0;

varying vec3 rp;
varying float kind;
varying vec3 vc;
varying float furry;
varying float nk;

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
	rp = CUSTOM0.xyz;
	kind = CUSTOM0.w;
	vc = pow(COLOR.rgb, vec3(2.2));
	// ночью бока и шея впалые
	float body = smoothstep(0.50, 0.62, rp.y) * (1.0 - smoothstep(1.05, 1.2, rp.y)) * (1.0 - smoothstep(0.36, 0.44, rp.z));
	float waist = body * (1.0 - smoothstep(0.0, 0.2, abs(rp.z + 0.06)));
	float cheek = 1.0 - smoothstep(0.4, 1.2, length((vec3(abs(rp.x), rp.yz) - vec3(0.125, 1.262, 0.545)) / vec3(0.06, 0.06, 0.09)));
	VERTEX += NORMAL * (1.0 - night) * 0.009 * step(1.5, kind) * (1.0 - step(2.5, kind)) * (1.0 - smoothstep(2.2, 2.45, rp.y));      // днём рожки короткие и толстенькие
	VERTEX -= NORMAL * night * (body * 0.012 + waist * 0.036 + cheek * 0.030) * (1.0 - step(0.5, kind));
}

void fragment() {
	float n = night;
	nk = n;
	float is_fur = 1.0 - smoothstep(0.2, 0.6, kind);
	float is_nose = smoothstep(0.3, 0.8, kind) * (1.0 - smoothstep(1.2, 1.8, kind));
	float is_horn = smoothstep(1.2, 1.8, kind) * (1.0 - smoothstep(2.2, 2.8, kind));
	float is_tooth = step(3.5, kind);
	if (is_tooth > 0.5 && n < 0.5) discard;
	vec3 col = vc;
	// ворс: тонкие штрихи, вытянутые назад
	vec3 q = vec3(rp.x * 95.0, rp.y * 60.0 + rp.z * 10.0, rp.z * 34.0);
	float far = clamp(length(VERTEX) / 14.0, 0.0, 1.0);
	float strand = mix(vnoise(q), 0.5, far);
	float tuft = vnoise(rp * 13.0);
	col *= mix(1.0, 0.80 + strand * 0.26 + tuft * 0.14, is_fur);
	// белые пятнышки по спине и бокам
	vec3 g = vec3(0.0, rp.y * 10.5, rp.z * 9.0);
	float row = floor(g.y);
	g.z += 0.5 * mod(row, 2.0);
	vec2 cell = vec2(row, floor(g.z));
	float side = step(0.0, rp.x);
	float r1 = hash3(vec3(cell, 3.0 + side));
	float r2 = hash3(vec3(cell, 9.0 + side));
	vec2 f = fract(g.yz) - 0.5 + (vec2(r1, r2) - 0.5) * 0.42;
	float spot = 1.0 - smoothstep(0.17 + r1 * 0.10, 0.25 + r1 * 0.10, length(f * vec2(1.0, 1.12)) + (strand - 0.5) * 0.05);
	float back = smoothstep(0.77, 0.83, rp.y) * (1.0 - smoothstep(1.0, 1.05, rp.y)) * smoothstep(-0.46, -0.40, rp.z) * (1.0 - smoothstep(0.16, 0.24, rp.z)) * smoothstep(0.04, 0.07, abs(rp.x));
	col = mix(col, vec3(0.93, 0.86, 0.73), spot * back * is_fur * 0.92);
	// ночь: шерсть темнее и холоднее, вокруг глаз тень, пятна серые
	float lum = dot(col, vec3(0.3, 0.55, 0.15));
	vec3 dark = mix(col, vec3(lum), 0.28) * vec3(0.58, 0.52, 0.52);
	vec3 sp = vec3(abs(rp.x), rp.yz);
	float socket = 1.0 - smoothstep(0.65, 1.5, length((sp - vec3(0.130, 1.362, 0.575)) / vec3(0.085, 0.098, 0.085)));
	dark *= 1.0 - 0.85 * socket;
	// снизу по ногам и по морде — почти чёрное
	dark *= 1.0 - 0.45 * (1.0 - smoothstep(0.15, 0.55, rp.y));
	dark *= 1.0 - 0.35 * smoothstep(0.56, 0.72, rp.z) * is_fur;
	float streak = smoothstep(0.52, 0.8, vnoise(vec3(rp.x * 22.0, rp.y * 5.0, rp.z * 22.0)));
	dark *= 1.0 - 0.35 * streak * is_fur;
	dark = mix(dark, col * vec3(0.8, 0.74, 0.62), is_tooth);
	dark = mix(dark, col * vec3(0.38, 0.34, 0.34), is_horn);
	col = mix(col, dark, n);
	// рот — тонкая улыбка
	float ax = abs(rp.x);
	float smile = 1.262 - 0.020 * smoothstep(0.0, 0.02, ax) + mix(0.030, -0.030, night) * smoothstep(0.025, 0.075, ax);
	float line = 1.0 - smoothstep(0.0025, 0.0055, abs(rp.y - smile));
	line *= smoothstep(0.705, 0.72, rp.z) * is_fur;
	float phil = (1.0 - smoothstep(0.002, 0.005, ax)) * smoothstep(1.255, 1.262, rp.y) * (1.0 - smoothstep(1.30, 1.31, rp.y)) * smoothstep(0.70, 0.72, rp.z) * is_fur;
	col = mix(col, vec3(0.06, 0.025, 0.02), max(line, phil) * 0.85 * (1.0 - far * 0.6));
	// кольца и бороздки рога
	float groove = vnoise(vec3(rp.x * 60.0, rp.y * 14.0, rp.z * 60.0));
	col *= mix(1.0, 0.72 + groove * 0.45, is_horn);
	// мягкие складки: ниже брюха и под подбородком темнее
	float ao = mix(0.72, 1.0, smoothstep(0.44, 0.80, rp.y)) ;
	ao = mix(1.0, ao, smoothstep(0.35, 0.5, rp.y) * (1.0 - smoothstep(0.15, 0.22, abs(rp.x))) * is_fur);
	ao *= mix(1.0, 0.66, (1.0 - smoothstep(0.0, 0.09, length((rp - vec3(0.0, 1.13, 0.46)) * vec3(0.5, 1.0, 0.6)))) * is_fur);
	ALBEDO = col * ao;
	// в тёмном лесу ночной олень всё-таки виден: холодный отсвет снега и кромка
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2);
	EMISSION = n * (col * vec3(0.07, 0.08, 0.12) + vec3(0.030, 0.040, 0.065) * edge * mix(0.5, 1.0, is_fur)) * (1.0 - is_tooth * 0.5);
	// ворс чуть шевелит нормаль
	vec3 bump = vec3(vnoise(q + 7.0), vnoise(q + 19.0), vnoise(q + 31.0)) - 0.5;
	NORMAL = normalize(NORMAL + bump * 0.30 * is_fur * (1.0 - far));
	ROUGHNESS = mix(0.9, 0.28, is_nose);
	SPECULAR = mix(0.1, 0.5, is_nose);
	furry = is_fur;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	vec3 lc = LIGHT_COLOR / PI;
	float w = 0.35;
	float d = clamp((ndl + w) / (1.0 + w), 0.0, 1.0);
	d = mix(d, smoothstep(0.03, 0.8, d), 0.45);
	DIFFUSE_LIGHT += d * ATTENUATION * lc;
	// пушистая кромка
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.6);
	DIFFUSE_LIGHT += rim * (0.25 + 0.75 * clamp(ndl + 0.6, 0.0, 1.0)) * furry * mix(0.55, 0.9, nk) * ATTENUATION * lc;
	vec3 h = normalize(VIEW + LIGHT);
	float nh = max(dot(NORMAL, h), 0.0);
	SPECULAR_LIGHT += pow(nh, mix(60.0, 12.0, ROUGHNESS)) * mix(0.5, 0.03, ROUGHNESS) * ATTENUATION * lc * step(0.0, ndl) * SPECULAR_AMOUNT;
}
