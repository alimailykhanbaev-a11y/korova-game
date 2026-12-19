shader_type spatial;
render_mode cull_back;
// Один слой ворса горного козла (слоёв несколько: layer 0..1, scripts/goat.gd).
// В Blender мех — волоски-частицы, в игру они не переходят: здесь их заменяют раздутые слои с дырками-шумом.
// CUSTOM0.xyz — место вершины в покое (шум не плывёт, когда козёл двигается), CUSTOM0.w — длина шерсти 0..1
// (на морде короткая, на боках и «штанах» длинная).
uniform float layer = 0.5;
uniform float fur_len = 0.08;
uniform vec3 sway = vec3(0.0);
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
	vc = COLOR.rgb;
	fm = CUSTOM0.w;
	float len = fur_len * fm * (0.6 + 0.8 * vnoise(rp * 7.0));
	VERTEX += NORMAL * len * layer;
	VERTEX.y -= len * 1.1 * layer * layer;          // длинная шерсть свисает
	VERTEX += sway * layer * layer * fm;
}

void fragment() {
	if (fm < 0.05) discard;
	float far = length(VERTEX);
	if (far > 30.0) discard;
	// волоски вытянуты вниз (пряди), крупный шум — пучки
	vec3 q = rp * vec3(300.0, 90.0, 300.0);
	float hair = vnoise(q) * 0.75 + vnoise(q * 2.1 + 5.0) * 0.25;
	float clump = vnoise(rp * vec3(22.0, 7.0, 22.0));
	float th = 0.3 + layer * 0.55 - clump * 0.12;
	th = mix(th, 0.22 + layer * 0.45, clamp(far / 12.0, 0.0, 1.0));
	if (hair < th) discard;
	float ao = mix(0.55, 1.04, pow(layer, 0.8));
	ALBEDO = vc * ao * (0.9 + 0.2 * clump) * (0.94 + 0.12 * hair);
	ROUGHNESS = 0.9;
	SPECULAR = 0.1;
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
