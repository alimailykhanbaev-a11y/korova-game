shader_type spatial;
render_mode cull_back;
// Йети: мех (основа под слоями ворса yeti_shell), голая кожа, когти/клыки, рот.
// Всё по исходной позе (CUSTOM0.xyz). CUSTOM0.w: 0 мех, 1 кожа, 2 коготь/клык, 3 рот.
varying vec3 rp;
varying float kind;
varying vec3 vc;
varying float furry;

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
// клетки Вороного: x — до ближней точки, y — до второй (трещины там, где они равны)
vec2 voro(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	float d1 = 8.0;
	float d2 = 8.0;
	for (int k = -1; k <= 1; k++) for (int j = -1; j <= 1; j++) for (int h = -1; h <= 1; h++) {
		vec3 g = vec3(float(h), float(j), float(k));
		float d = length(g + hash33(i + g) * 0.85 - f);
		if (d < d1) { d2 = d1; d1 = d; } else if (d < d2) { d2 = d; }
	}
	return vec2(d1, d2);
}
// кожа как у слона: сетка глубоких бороздок (неровные многоугольники ~6–9 мм) и поперечные складки
float skin_groove(vec3 p) {
	vec3 wp = p + (vec3(vnoise(p * 28.0), vnoise(p * 28.0 + 7.0), vnoise(p * 28.0 + 13.0)) - 0.5) * 0.014;
	vec2 v = voro(wp * vec3(95.0, 110.0, 95.0));
	float net = mix(1.0, smoothstep(0.0, 0.30, v.y - v.x), 0.65);          // мягкие широкие бороздки
	float fold = smoothstep(0.0, 0.45, abs(sin(wp.y * 170.0 + vnoise(p * 12.0) * 8.0)));
	float fold2 = smoothstep(0.0, 0.5, abs(sin(wp.y * 420.0 + wp.x * 60.0 + vnoise(p * 20.0) * 6.0)));
	fold = min(fold, mix(1.0, fold2, 0.5));
	fold = mix(1.0, fold, 0.35 + 0.65 * smoothstep(0.30, 0.60, vnoise(p * 8.0)));   // складки гуще местами
	return net * mix(1.0, fold, 0.9);
}
float skin_h(vec3 p) {
	return skin_groove(p) * 0.8 + vnoise(p * 38.0) * 0.2;
}

void vertex() {
	rp = CUSTOM0.xyz;
	kind = CUSTOM0.w;
	vc = pow(COLOR.rgb, vec3(2.2));
}

void fragment() {
	float is_fur = 1.0 - smoothstep(0.1, 0.9, kind);
	float is_hard = smoothstep(1.5, 2.0, kind) * (1.0 - smoothstep(2.5, 3.0, kind));
	float far = clamp(length(VERTEX) / 16.0, 0.0, 1.0);
	// ворс под слоями: длинные вертикальные пряди
	vec3 q = rp * vec3(380.0, 150.0, 380.0);
	float strand = mix(vnoise(q), 0.5, far);
	float clump = vnoise(vec3(rp.x * 14.0, rp.y * 4.0, rp.z * 14.0));
	vec3 col = vc * mix(1.0, 0.50 + strand * 0.22 + clump * 0.16, is_fur);     // основа под ворсом — темнее, это глубина шерсти
	// кожа: кожистые бугорки, бороздки, поры, пятна (по исходной позе — не плывёт)
	float is_skin = (1.0 - is_fur) * (1.0 - is_hard);
	vec3 sg = vec3(0.0);
	if (is_skin > 0.02 && far < 0.9) {
		float e = 0.0009;
		float h0 = skin_h(rp);
		sg = vec3(skin_h(rp + vec3(e, 0, 0)) - h0, skin_h(rp + vec3(0, e, 0)) - h0, skin_h(rp + vec3(0, 0, e)) - h0) / e;
		float gr = skin_groove(rp);
		float mott = vnoise(rp * 16.0);
		vec3 sc = col * mix(0.66, 1.0, gr);                                   // в бороздках темнее
		sc = mix(sc, sc * 1.18 + vec3(0.015), smoothstep(0.75, 1.0, gr) * 0.5);   // на буграх чуть светлее, «пыльно»
		sc *= mix(vec3(0.90, 0.92, 0.98), vec3(1.06, 1.03, 1.02), mott);
		col = mix(col, sc, is_skin * (1.0 - far));
	}
	ALBEDO = col;
	vec3 bump = vec3(vnoise(q + 7.0), vnoise(q + 19.0), vnoise(q + 31.0)) - 0.5;
	vec3 bk = vec3(vnoise(rp * 90.0 + 3.0), vnoise(rp * 90.0 + 11.0), vnoise(rp * 90.0 + 23.0)) - 0.5;
	vec3 gv = (VIEW_MATRIX * MODEL_MATRIX * vec4(sg, 0.0)).xyz;
	gv -= NORMAL * dot(gv, NORMAL);
	NORMAL = normalize(NORMAL + bump * 0.45 * is_fur * (1.0 - far) - gv * 0.0016 * (1.0 - is_fur) * (1.0 - is_hard));
	ROUGHNESS = mix(mix(0.95, 0.86, 1.0 - is_fur), 0.25, is_hard);
	SPECULAR = mix(mix(0.05, 0.22, 1.0 - is_fur), 0.6, is_hard);
	furry = is_fur;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	vec3 lc = LIGHT_COLOR / PI;
	// мех пропускает свет: мягкий охват, на теневой стороне голубоватый
	float w = mix(0.15, 0.5, furry);
	float d = clamp((ndl + w) / (1.0 + w), 0.0, 1.0);
	DIFFUSE_LIGHT += d * ATTENUATION * lc;
	DIFFUSE_LIGHT += (1.0 - d) * vec3(0.03, 0.06, 0.12) * furry * ATTENUATION * lc;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	DIFFUSE_LIGHT += rim * (0.2 + 0.8 * clamp(ndl + 0.5, 0.0, 1.0)) * furry * 0.7 * ATTENUATION * lc;
	vec3 h = normalize(VIEW + LIGHT);
	float nh = max(dot(NORMAL, h), 0.0);
	SPECULAR_LIGHT += pow(nh, mix(80.0, 10.0, ROUGHNESS)) * mix(0.6, 0.02, ROUGHNESS) * ATTENUATION * lc * step(0.0, ndl) * SPECULAR_AMOUNT;
}
