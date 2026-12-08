shader_type spatial;
render_mode cull_back;
// Олень: основа меха (сверху — слои ворса deer_shell), кожа (нос, копыта, внутри уха, вокруг глаз), рога, рот.
// Окраска и укладка шерсти — deer_coat.gdshaderinc. Вблизи основа темнее (это глубина шерсти под ворсом),
// вдали ворса нет — основа светлеет до цвета шерсти.
instance uniform float night = 0.0;
#include "res://scripts/deer_coat.gdshaderinc"

const float SHELL_FAR = 22.0;     // дальше слоёв ворса нет (в werdeer.gd — SHELL_RANGE)

varying vec3 rp;
varying float kind;
varying vec3 vc;
varying vec2 fu;
varying float furry;
varying float nk;

vec3 hash33(vec3 p) {
	p = vec3(dot(p, vec3(127.1, 311.7, 74.7)), dot(p, vec3(269.5, 183.3, 246.1)), dot(p, vec3(113.5, 271.9, 124.6)));
	return fract(sin(p) * 43758.5453);
}
// клетки Вороного: x — до ближней точки, y — до второй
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
// мочка носа: бугорки-«булыжники» с влажными бороздками
float nose_h(vec3 p) {
	vec2 v = voro(p * 170.0);
	return smoothstep(0.0, 0.3, v.y - v.x) * 0.85 + vnoise(p * 340.0) * 0.15;
}
// роговое копыто: продольные полоски роста и поперечные кольца
float hoof_h(vec3 p) {
	float a = atan(p.x - sign(p.x) * 0.12, p.z - (p.z > 0.0 ? 0.23 : -0.29));
	return vnoise(vec3(a * 30.0, p.y * 18.0, 0.0)) * 0.7 + 0.3 * abs(sin(p.y * 260.0 + vnoise(p * 80.0) * 3.0));
}
// рог: продольные борозды и бугорки у основания
float horn_h(vec3 p, float along) {
	float g = vnoise(vec3(p.x * 160.0, p.y * 28.0, p.z * 160.0)) * 0.65 + vnoise(vec3(p.x * 380.0, p.y * 70.0, p.z * 380.0)) * 0.35;
	float pearl = smoothstep(0.55, 0.85, vnoise(p * 300.0)) * (1.0 - smoothstep(0.25, 0.6, along));
	return mix(g, 0.5, smoothstep(0.75, 1.0, along) * 0.8) + pearl * 0.5;
}

void vertex() {
	rp = CUSTOM0.xyz;
	kind = CUSTOM0.w;
	vc = pow(COLOR.rgb, vec3(2.2));
	fu = UV;
	VERTEX += deer_deform(rp, kind, NORMAL, night);
}

void fragment() {
	float n = night;
	nk = n;
	float is_fur = 1.0 - smoothstep(0.2, 0.6, kind);
	float is_nose = smoothstep(0.3, 0.8, kind) * (1.0 - smoothstep(1.2, 1.8, kind));
	float is_hoof = is_nose * (1.0 - step(0.2, rp.y));
	is_nose *= step(0.2, rp.y);
	float is_horn = smoothstep(1.2, 1.8, kind) * (1.0 - smoothstep(2.2, 2.8, kind));
	float is_tooth = step(3.5, kind);
	if (is_tooth > 0.5 && n < 0.5) discard;
	float dist = length(VERTEX);
	float far = clamp(dist / 14.0, 0.0, 1.0);
	float shell_k = 1.0 - smoothstep(SHELL_FAR * 0.6, SHELL_FAR, dist);      // насколько сверху есть ворс
	float hair = mix(deer_hair(rp, 260.0), 0.5, far);
	float bare = is_fur * (1.0 - smoothstep(0.05, 0.35, fu.x));             // голая кожа на меху: в ухе, у глаз
	vec3 col = vc;
	vec3 coat = deer_coat(rp, vc, n, hair, far);
	// основа под ворсом: тёмная в глубине, с прядями
	float depth = mix(1.0, 0.60 + 0.25 * hair, shell_k * (1.0 - bare) * smoothstep(0.05, 0.4, fu.x));
	col = mix(col, coat * depth * mix(1.0, 0.86 + hair * 0.24, 1.0 - shell_k), is_fur);
	// голая кожа: в ухе розовая с жилками и тонкими волосками, у глаз тёмное веко
	vec3 ep = vec3(abs(rp.x), rp.yz);
	float eyering = 1.0 - smoothstep(0.95, 1.08, length((ep - vec3(0.1245, 1.366, 0.566)) / vec3(0.068, 0.088, 0.068)));
	float vein = smoothstep(0.08, 0.0, abs(vnoise(rp * vec3(40.0, 90.0, 40.0)) - 0.5)) * (1.0 - far);
	vec3 skin = deer_coat(rp, vc, n, 0.5, far) * (0.92 + 0.10 * vnoise(rp * 140.0)) * mix(vec3(1.0), vec3(0.88, 0.62, 0.66), vein * 0.5);
	skin = mix(skin, vec3(0.10, 0.06, 0.05) * (1.0 - 0.6 * n), eyering * mix(0.6, 0.95, n));
	col = mix(col, skin, bare);
	// нос — тёмная влажная кожа с бугорками, копыта — рог с полосками, рога — борозды
	vec3 sg = vec3(0.0);
	if (is_nose + is_hoof + is_horn > 0.02 && far < 0.9) {
		float e = 0.0007;
		if (is_nose > 0.5) {
			float h0 = nose_h(rp);
			sg = vec3(nose_h(rp + vec3(e, 0, 0)) - h0, nose_h(rp + vec3(0, e, 0)) - h0, nose_h(rp + vec3(0, 0, e)) - h0) / e * 0.18;
			col *= mix(0.70, 1.08, h0);
		} else if (is_hoof > 0.5) {
			float h0 = hoof_h(rp);
			sg = vec3(hoof_h(rp + vec3(e, 0, 0)) - h0, hoof_h(rp + vec3(0, e, 0)) - h0, hoof_h(rp + vec3(0, 0, e)) - h0) / e * 0.25;
			col *= mix(0.75, 1.25, h0);
		} else {
			float h0 = horn_h(rp, fu.y);
			sg = vec3(horn_h(rp + vec3(e, 0, 0), fu.y) - h0, horn_h(rp + vec3(0, e, 0), fu.y) - h0, horn_h(rp + vec3(0, 0, e), fu.y) - h0) / e * 0.35;
			col *= mix(0.62, 1.18, h0);
		}
		sg *= 1.0 - far;
	}
	// рог: ночью голая кость, днём — молодые рожки в бархате (сверху короткий ворс)
	vec3 velvet = vec3(0.34, 0.20, 0.11) * (0.85 + 0.25 * deer_hair(rp, 500.0)) * mix(1.0, 0.75, shell_k);
	float vel = (1.0 - n) * is_horn;
	col = mix(col, velvet, vel);
	col = mix(col, col * vec3(0.72, 0.68, 0.66), n * is_horn);
	col = mix(col, col * vec3(0.8, 0.74, 0.62), is_tooth * n);
	// рот — тонкая улыбка
	float ax = abs(rp.x);
	float smile = 1.262 - 0.020 * smoothstep(0.0, 0.02, ax) + mix(0.030, -0.030, night) * smoothstep(0.025, 0.075, ax);
	float line = 1.0 - smoothstep(0.0025, 0.0055, abs(rp.y - smile));
	line *= smoothstep(0.705, 0.72, rp.z) * is_fur;
	float phil = (1.0 - smoothstep(0.002, 0.005, ax)) * smoothstep(1.255, 1.262, rp.y) * (1.0 - smoothstep(1.30, 1.31, rp.y)) * smoothstep(0.70, 0.72, rp.z) * is_fur;
	col = mix(col, vec3(0.06, 0.025, 0.02), max(line, phil) * 0.85 * (1.0 - far * 0.6));
	// мягкие складки: ниже брюха и под подбородком темнее
	float ao = mix(0.72, 1.0, smoothstep(0.44, 0.80, rp.y));
	ao = mix(1.0, ao, smoothstep(0.35, 0.5, rp.y) * (1.0 - smoothstep(0.15, 0.22, abs(rp.x))) * is_fur);
	ao *= mix(1.0, 0.66, (1.0 - smoothstep(0.0, 0.09, length((rp - vec3(0.0, 1.13, 0.46)) * vec3(0.5, 1.0, 0.6)))) * is_fur);
	ALBEDO = col * ao;
	// в тёмном лесу ночной олень всё-таки виден: холодный отсвет снега и кромка
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2);
	EMISSION = n * (col * vec3(0.07, 0.08, 0.12) + vec3(0.030, 0.040, 0.065) * edge * mix(0.5, 1.0, is_fur)) * (1.0 - is_tooth * 0.5);
	// ворс и кожа шевелят нормаль
	vec3 q = rp * 140.0;
	vec3 bump = vec3(vnoise(q + 7.0), vnoise(q + 19.0), vnoise(q + 31.0)) - 0.5;
	vec3 gv = (VIEW_MATRIX * MODEL_MATRIX * vec4(sg, 0.0)).xyz;
	gv -= NORMAL * dot(gv, NORMAL);
	NORMAL = normalize(NORMAL + bump * 0.30 * (is_fur + vel * 0.6) * (1.0 - far) - gv * 0.0016);
	float tipk = smoothstep(0.55, 1.0, fu.y) * is_horn * n;
	ROUGHNESS = mix(mix(mix(0.92, 0.75, bare), 0.22, is_nose), 0.55, is_hoof);
	ROUGHNESS = mix(ROUGHNESS, mix(0.78, 0.38, tipk), is_horn * n);
	SPECULAR = mix(mix(mix(0.08, mix(0.15, 0.03, n), bare), 0.6, is_nose), 0.35, is_hoof);
	SPECULAR = mix(SPECULAR, mix(0.25, 0.5, tipk), is_horn * n);
	furry = max(is_fur * (1.0 - bare * 0.7), vel);
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	vec3 lc = LIGHT_COLOR / PI;
	float w = mix(0.2, 0.4, furry);
	float d = clamp((ndl + w) / (1.0 + w), 0.0, 1.0);
	d = mix(d, smoothstep(0.03, 0.8, d), 0.35);
	DIFFUSE_LIGHT += d * ATTENUATION * lc;
	DIFFUSE_LIGHT += (1.0 - d) * vec3(0.035, 0.025, 0.02) * furry * ATTENUATION * lc;     // свет сквозь мех — тёплый
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.6);
	DIFFUSE_LIGHT += rim * (0.25 + 0.75 * clamp(ndl + 0.6, 0.0, 1.0)) * furry * mix(0.45, 0.9, nk) * ATTENUATION * lc;
	vec3 h = normalize(VIEW + LIGHT);
	float nh = max(dot(NORMAL, h), 0.0);
	SPECULAR_LIGHT += pow(nh, mix(90.0, 10.0, ROUGHNESS)) * mix(0.9, 0.03, ROUGHNESS) * ATTENUATION * lc * step(0.0, ndl) * SPECULAR_AMOUNT;
}
