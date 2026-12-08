shader_type spatial;
render_mode cull_back;
// Один слой ворса оленя (их несколько: layer 0..1, цепочка next_pass — собирает werdeer.gd).
// Шерсть у оленя короткая и лежит: слой поднят вдоль нормали и сильнее уложен вдоль шерсти (deer_comb).
// Длина ворса — UV.x (0 — голая кожа: в ухе, у глаз, нос, копыта). На рогах — бархат, только днём.
instance uniform float night = 0.0;
#include "res://scripts/deer_coat.gdshaderinc"

uniform float layer = 0.5;
uniform float fur_len = 0.016;
uniform float wind = 1.0;
const float SHELL_FAR = 22.0;

varying vec3 rp;
varying vec3 vc;
varying float fm;
varying float horn;

void vertex() {
	rp = CUSTOM0.xyz;
	float kind = CUSTOM0.w;
	vc = pow(COLOR.rgb, vec3(2.2));
	float fur = 1.0 - smoothstep(0.2, 0.6, kind);
	horn = smoothstep(1.2, 1.8, kind) * (1.0 - smoothstep(2.2, 2.8, kind));
	fm = UV.x * (fur + horn * (1.0 - night));
	float len = fur_len * fm * (0.75 + 0.5 * vnoise(rp * 11.0));
	vec3 c = deer_comb(rp);
	c -= NORMAL * dot(c, NORMAL);
	VERTEX += deer_deform(rp, kind, NORMAL, night);
	VERTEX += NORMAL * len * layer * 0.8 + c * len * layer * layer * 1.3;
	VERTEX.y -= len * 0.25 * layer * layer;
	VERTEX += wind * 0.15 * len * layer * layer * vec3(sin(TIME * 2.1 + rp.y * 9.0 + rp.x * 6.0), 0.0, cos(TIME * 1.7 + rp.z * 8.0));
}

void fragment() {
	if (fm < 0.04) discard;
	float dist = length(VERTEX);
	if (dist > SHELL_FAR) discard;
	float fade = smoothstep(SHELL_FAR * 0.6, SHELL_FAR, dist);     // вдали ворс редеет и пропадает
	float hair = deer_hair(rp, mix(620.0, 900.0, horn));
	float clump = vnoise(rp * vec3(55.0, 40.0, 55.0));
	float th = 0.30 + layer * 0.50 - clump * 0.08 + (1.0 - min(fm, 1.0)) * 0.15;
	th = mix(th, 1.05, fade);
	if (hair < th) discard;
	float sh = mix(0.5, 0.9, smoothstep(5.0, 14.0, dist));
	vec3 coat = deer_coat(rp, vc, night, deer_hair(rp, 260.0) * sh + 0.5 * (1.0 - sh), 0.0);
	// у корней темнее (тень в глубине шерсти), к кончикам светлее; кончики волос чуть золотятся
	float ao = mix(0.62, 1.08, pow(layer, 0.8));
	vec3 col = coat * ao * (0.92 + 0.16 * clump);
	col = mix(col, col * vec3(1.10, 1.02, 0.88), layer * layer * 0.4 * (1.0 - night));
	vec3 velvet = vec3(0.36, 0.22, 0.12) * ao;
	col *= mix(1.0, 0.78, night);
	ALBEDO = mix(col, velvet, horn);
	EMISSION = night * col * vec3(0.07, 0.08, 0.12);
	ROUGHNESS = 0.9;
	SPECULAR = 0.1;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	vec3 lc = LIGHT_COLOR / PI;
	float d = clamp((ndl + 0.4) / 1.4, 0.0, 1.0);
	DIFFUSE_LIGHT += d * ATTENUATION * lc;
	DIFFUSE_LIGHT += (1.0 - d) * vec3(0.035, 0.025, 0.02) * ATTENUATION * lc;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	DIFFUSE_LIGHT += rim * (0.2 + 0.8 * clamp(ndl + 0.5, 0.0, 1.0)) * 0.55 * ATTENUATION * lc;
	vec3 h = normalize(VIEW + LIGHT);
	SPECULAR_LIGHT += pow(max(dot(NORMAL, h), 0.0), 18.0) * 0.04 * ATTENUATION * lc * step(0.0, ndl);
}
