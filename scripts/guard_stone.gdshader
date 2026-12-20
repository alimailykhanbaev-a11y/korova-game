shader_type spatial;
render_mode cull_back;
// Каменный страж (scripts/guard.gd): тело йети, но из серого камня — плиты с трещинами,
// снег на плечах и голове, пятна мха. Мультяшно: крупные грани, тёмные швы.
// Узор — по исходной позе (CUSTOM0.xyz), поэтому не плывёт, когда страж шагает. CUSTOM0.w: 0 тело, 1 лицо/кисти/ступни, 2 когти, 3 рот.
instance uniform float tint = 0.0;    // разные стражи чуть разного камня
varying vec3 rp;
varying float kind;
varying vec3 wn;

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
vec3 hash33(vec3 p) {
	p = vec3(dot(p, vec3(127.1, 311.7, 74.7)), dot(p, vec3(269.5, 183.3, 246.1)), dot(p, vec3(113.5, 271.9, 124.6)));
	return fract(sin(p) * 43758.5453);
}
// клетки Вороного: x — до ближней точки, y — до второй (шов там, где они равны); cell — номер ближней клетки
vec3 voro(vec3 x, out vec3 cell) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	float d1 = 8.0;
	float d2 = 8.0;
	cell = i;
	for (int k = -1; k <= 1; k++) for (int j = -1; j <= 1; j++) for (int h = -1; h <= 1; h++) {
		vec3 g = vec3(float(h), float(j), float(k));
		float d = length(g + hash33(i + g) * 0.85 - f);
		if (d < d1) { d2 = d1; d1 = d; cell = i + g; } else if (d < d2) { d2 = d; }
	}
	return vec3(d1, d2, 0.0);
}

void vertex() {
	rp = CUSTOM0.xyz;
	kind = CUSTOM0.w;
	wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	float far = clamp(length(VERTEX) / 40.0, 0.0, 1.0);
	float is_hard = smoothstep(1.5, 2.0, kind) * (1.0 - smoothstep(2.5, 3.0, kind));
	float is_mouth = smoothstep(2.5, 3.0, kind);
	float is_skin = smoothstep(0.1, 0.9, kind) * (1.0 - is_hard) * (1.0 - is_mouth);
	// крупные плиты камня
	vec3 cell;
	vec3 v = voro(rp * vec3(4.2, 3.4, 4.2) + vnoise(rp * 3.0) * 0.4, cell);
	float seam = 1.0 - smoothstep(0.03, 0.11 + far * 0.1, v.y - v.x);
	vec3 ch = hash33(cell + 3.0);
	// длинные трещины: только часть швов крупной сетки, с изломом
	vec3 cell2;
	vec3 v2 = voro(rp * vec3(1.6, 1.2, 1.6) + vnoise(rp * 6.0) * 0.25, cell2);
	float crack = (1.0 - smoothstep(0.0, 0.045, v2.y - v2.x)) * step(0.45, vnoise(rp * 2.3 + 11.0));
	// цвет: тёплый и холодный серый пятнами, у каждой плиты свой оттенок
	float big = vnoise(rp * 2.0 + tint * 7.0);
	vec3 stone = mix(vec3(0.42, 0.42, 0.44), vec3(0.55, 0.53, 0.50), big);
	stone *= 0.86 + ch.x * 0.24;
	stone *= 0.92 + vnoise(rp * 22.0) * 0.14;                 // мелкая зернистость
	stone = mix(stone, stone * vec3(1.08, 1.07, 1.05), is_skin); // лицо и кисти — гладкий камень посветлее
	stone = mix(stone, vec3(0.22, 0.22, 0.24), is_hard);         // когти — тёмный сланец
	stone *= 1.0 - smoothstep(0.6, 0.0, rp.y) * 0.18;           // ноги снизу темнее (земля)
	vec3 col = stone * (1.0 - seam * 0.55 * (1.0 - is_hard));
	col = mix(col, vec3(0.08, 0.08, 0.09), crack * 0.85 * (1.0 - is_hard));
	// мох: пятна на спине, плечах и боках
	float moss_n = vnoise(rp * 5.5 + 21.0) * 0.7 + vnoise(rp * 13.0) * 0.3;
	float moss = smoothstep(0.62, 0.7, moss_n) * smoothstep(0.5, 1.2, rp.y) * (1.0 - is_skin) * (1.0 - is_hard) * (1.0 - is_mouth);
	moss = max(moss, seam * smoothstep(0.55, 0.65, moss_n) * 0.8 * (1.0 - is_hard));     // и в швах
	vec3 moss_c = mix(vec3(0.24, 0.33, 0.14), vec3(0.36, 0.45, 0.18), vnoise(rp * 30.0));
	col = mix(col, moss_c, moss);
	// снег: на том, что смотрит вверх, — плечи, макушка, загривок, локти
	vec3 n = normalize(wn);
	float up = n.y + (vnoise(rp * 9.0) - 0.5) * 0.5;
	float snow = smoothstep(0.45, 0.65, up) * smoothstep(1.2, 1.7, rp.y) * (1.0 - is_hard) * (1.0 - is_mouth);
	snow = max(snow, smoothstep(0.7, 0.85, up) * 0.85 * (1.0 - is_mouth));   // и на любой площадке сверху
	vec3 snow_c = vec3(0.86, 0.91, 0.98);
	col = mix(col, snow_c, snow);
	col = mix(col, vec3(0.05, 0.035, 0.03), is_mouth);
	ALBEDO = col;
	// грани плит слегка развёрнуты — камень гранёный, а не гладкий
	vec3 tilt = (ch - 0.5) * 0.5 * (1.0 - snow) * (1.0 - is_hard) * (1.0 - far);
	vec3 tv = (VIEW_MATRIX * vec4(tilt, 0.0)).xyz;
	NORMAL = normalize(NORMAL + tv);
	ROUGHNESS = mix(mix(0.92, 0.8, is_skin), 0.6, is_hard);
	SPECULAR = mix(0.15, 0.35, is_hard);
	EMISSION = snow_c * snow * 0.08;
}
