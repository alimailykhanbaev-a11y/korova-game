shader_type spatial;
render_mode cull_back;
// Один слой ворса йети (их несколько: layer 0..1). Слой раздут вдоль нормали и чуть провисает вниз,
// по шуму остаются только ворсинки — к кончикам их меньше. На коже, когтях и во рту слоёв нет.
uniform float layer = 0.5;
uniform float fur_len = 0.06;
// раскачка ворса: sway — инерция тела (метры, в осях модели, ставит скрипт), wind — шевеление ветром. 0 = неподвижно.
uniform vec3 sway = vec3(0.0);
uniform float wind = 0.0;
varying vec3 rp;
varying vec3 vc;
varying float fm;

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
	vc = pow(COLOR.rgb, vec3(2.2));
	fm = 1.0 - smoothstep(0.05, 0.6, CUSTOM0.w);
	float len = fur_len * (0.7 + 0.6 * vnoise(rp * 9.0));
	// у лица шерсть короткая, чтобы не лезла на глаза и рот
	len *= mix(0.25, 1.0, smoothstep(0.85, 1.4, length((rp - vec3(0.0, 1.98, 0.60)) / vec3(0.22, 0.26, 0.22))));
	VERTEX += NORMAL * len * layer * fm;
	VERTEX.y -= len * 0.8 * layer * layer * fm;
	float tip = layer * layer * fm * len / fur_len;
	VERTEX += sway * tip;
	VERTEX += wind * 0.012 * tip * vec3(sin(TIME * 2.3 + rp.y * 7.0 + rp.x * 5.0), 0.0, cos(TIME * 1.9 + rp.y * 6.0 + rp.z * 5.0));
}

void fragment() {
	if (fm < 0.5) discard;
	float far = length(VERTEX);
	if (far > 30.0) discard;
	// тонкие волоски: мелкий шум (2–3 мм), чуть вытянут вниз; крупный шум задаёт только пряди-пучки
	vec3 q = rp * vec3(430.0, 170.0, 430.0);
	float hair = vnoise(q) * 0.75 + vnoise(q * 2.1 + 5.0) * 0.25;
	float clump = vnoise(rp * vec3(26.0, 9.0, 26.0));
	float th = 0.34 + layer * 0.52 - clump * 0.10;
	// вдали волоски сливаются: порог ниже, чтобы не рябило
	th = mix(th, 0.25 + layer * 0.45, clamp(far / 12.0, 0.0, 1.0));
	if (hair < th) discard;
	// у корней темнее (тень в глубине шерсти), к кончикам светлее
	float ao = mix(0.50, 1.06, pow(layer, 0.8));
	ALBEDO = vc * ao * (0.90 + 0.20 * clump) * (0.94 + 0.12 * hair);
	ROUGHNESS = 0.85;
	SPECULAR = 0.12;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	vec3 lc = LIGHT_COLOR / PI;
	float d = clamp((ndl + 0.5) / 1.5, 0.0, 1.0);
	DIFFUSE_LIGHT += d * ATTENUATION * lc;
	DIFFUSE_LIGHT += (1.0 - d) * vec3(0.03, 0.06, 0.12) * ATTENUATION * lc;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	DIFFUSE_LIGHT += rim * (0.2 + 0.8 * clamp(ndl + 0.5, 0.0, 1.0)) * 0.6 * ATTENUATION * lc;
}
