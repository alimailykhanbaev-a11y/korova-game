// Общее для меха оленя: deer_fur (основа и кожа) и deer_shell (слои ворса).
// Всё по исходной позе (CUSTOM0.xyz), поэтому рисунок не «плывёт» при движении.
// CUSTOM0.w: 0 мех, 1 нос/копыто, 2 рог, 3 рот, 4 зуб. UV.x — длина ворса (0 — голая кожа), у рога UV.y — от основания к кончику.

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

// куда уложена шерсть (в осях модели: +z — к морде): по телу назад, по ногам вниз, по шее к груди, на голове к ушам
vec3 deer_comb(vec3 p) {
	vec3 body = vec3(0.0, -0.30, -1.0);
	vec3 leg = vec3(0.0, -1.0, -0.15);
	vec3 neck = vec3(0.0, -0.75, -0.55);
	vec3 head = vec3(0.0, 0.25, -1.0);
	float legk = 1.0 - smoothstep(0.50, 0.64, p.y);
	float neckk = smoothstep(0.24, 0.36, p.z) * smoothstep(0.86, 0.98, p.y);
	float headk = smoothstep(1.16, 1.24, p.y) * smoothstep(0.34, 0.42, p.z);
	vec3 c = mix(mix(mix(body, leg, legk), neck, neckk), head, headk);
	c = mix(c, vec3(0.0, -1.0, -0.4), 1.0 - smoothstep(0.08, 0.14, length(p - vec3(0.0, 0.89, -0.47))));   // хвост вниз
	return normalize(c);
}

// анизотропный шум: штрихи вытянуты вдоль шерсти
float deer_hair(vec3 p, float sc) {
	vec3 c = deer_comb(p);
	vec3 q = p * sc;
	q -= c * dot(q, c) * 0.72;
	return vnoise(q) * 0.7 + vnoise(q * 2.3 + 11.0) * 0.3;
}

// впалые бока и щёки ночью, днём рожки толще (бархат) — общее для основы и слоёв, чтобы ворс не отрывался от тела
vec3 deer_deform(vec3 p, float kind, vec3 nrm, float nt) {
	float body = smoothstep(0.50, 0.62, p.y) * (1.0 - smoothstep(1.05, 1.2, p.y)) * (1.0 - smoothstep(0.36, 0.44, p.z));
	float waist = body * (1.0 - smoothstep(0.0, 0.2, abs(p.z + 0.06)));
	float cheek = 1.0 - smoothstep(0.4, 1.2, length((vec3(abs(p.x), p.yz) - vec3(0.125, 1.262, 0.545)) / vec3(0.06, 0.06, 0.09)));
	vec3 o = nrm * (1.0 - nt) * 0.007 * step(1.5, kind) * (1.0 - step(2.5, kind));
	o -= nrm * nt * (body * 0.012 + waist * 0.036 + cheek * 0.030) * (1.0 - step(0.5, kind));
	return o;
}

// цвет шерсти: зональная окраска волоса (тёмные кончики по спине), пятна оленёнка, ночное потемнение
vec3 deer_coat(vec3 p, vec3 vc, float nt, float hair, float far) {
	vec3 col = vc;
	float big = vnoise(p * 6.0);                       // крупные переливы рыжего
	float mid = vnoise(p * vec3(30.0, 18.0, 30.0));
	col *= 0.90 + big * 0.14 + mid * 0.06;
	col = mix(col, col * vec3(1.08, 0.98, 0.86), smoothstep(0.55, 0.8, big) * 0.5);   // местами золотистее
	// чепрак: на спине волосы с тёмным кончиком — «седина» в коричневом
	float back = smoothstep(0.84, 0.98, p.y) * (1.0 - smoothstep(1.06, 1.14, p.y)) * (1.0 - smoothstep(0.30, 0.45, p.z));
	float grizzle = smoothstep(0.45, 0.85, hair);
	col = mix(col, col * mix(1.0, 0.62 + 0.25 * mid, grizzle), back * (1.0 - far * 0.5));
	// белые пятна оленёнка: края рваные по ворсу
	vec3 g = vec3(0.0, p.y * 10.5, p.z * 9.0);
	float row = floor(g.y);
	g.z += 0.5 * mod(row, 2.0);
	vec2 cell = vec2(row, floor(g.z));
	float side = step(0.0, p.x);
	float r1 = hash3(vec3(cell, 3.0 + side));
	float r2 = hash3(vec3(cell, 9.0 + side));
	vec2 f = fract(g.yz) - 0.5 + (vec2(r1, r2) - 0.5) * 0.42;
	float spot = 1.0 - smoothstep(0.15 + r1 * 0.10, 0.25 + r1 * 0.10, length(f * vec2(1.0, 1.12)) + (hair - 0.5) * 0.09 * (1.0 - far));
	float sback = smoothstep(0.77, 0.83, p.y) * (1.0 - smoothstep(1.0, 1.05, p.y)) * smoothstep(-0.46, -0.40, p.z) * (1.0 - smoothstep(0.16, 0.24, p.z)) * smoothstep(0.04, 0.07, abs(p.x));
	col = mix(col, vec3(0.90, 0.84, 0.72) * (0.92 + 0.12 * hair), spot * sback * 0.92);
	// ночь: шерсть темнее и холоднее, на ногах и морде почти чёрная, по бокам тёмные полосы
	float lum = dot(col, vec3(0.3, 0.55, 0.15));
	vec3 dark = mix(col, vec3(lum), 0.18) * vec3(0.46, 0.34, 0.30);   // ржавее и ~30% темнее
	vec3 sp = vec3(abs(p.x), p.yz);
	float socket = 1.0 - smoothstep(0.65, 1.5, length((sp - vec3(0.1245, 1.364, 0.572)) / vec3(0.085, 0.098, 0.085)));
	dark *= 1.0 - 0.85 * socket;
	dark += vec3(0.10, 0.012, 0.004) * (1.0 - smoothstep(0.9, 2.6, length((sp - vec3(0.1245, 1.366, 0.566)) / vec3(0.06, 0.07, 0.06)))) * (1.0 - socket);   // красный отсвет глаз на шерсти
	dark *= 1.0 - 0.30 * smoothstep(0.80, 1.0, p.y) * (1.0 - smoothstep(1.12, 1.2, p.y)) * smoothstep(0.0, 0.3, p.z);   // спина и холка темнее
	dark *= 1.0 - 0.45 * (1.0 - smoothstep(0.15, 0.55, p.y));
	dark *= 1.0 - 0.35 * smoothstep(0.56, 0.72, p.z);
	float streak = smoothstep(0.52, 0.8, vnoise(vec3(p.x * 22.0, p.y * 5.0, p.z * 22.0)));
	dark *= 1.0 - 0.35 * streak;
	return mix(col, dark, nt);
}
