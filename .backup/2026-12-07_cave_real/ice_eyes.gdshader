shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;
// Светящийся глаз йети в темноте для сценки (scripts/ice_scene.gd): только глаз и веко, без тела.
// blink: 1 — веко закрыто (тёмный овал с едва видным краем), 0 — открыт. side: +1 левый, -1 правый (нахмурен к переносице).
uniform float blink = 1.0;
uniform float glow = 2.2;
uniform float side = 1.0;
float aa(float e, float x) { float w = max(fwidth(x), 0.004); return smoothstep(e - w, e + w, x); }
void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.4;
	p.x *= side;                              // x — наружу
	p.y = -p.y;                               // y — вверх
	float e = length(vec2(p.x / 1.0, p.y / 0.66));
	float body = 1.0 - aa(1.0, e);            // овал глаза
	float r = length(p - vec2(0.05, 0.0));
	float an = atan(p.y, p.x);
	float ray = 0.8 + 0.2 * sin(an * 19.0 + sin(an * 7.0) * 2.0);
	vec3 iris = mix(vec3(0.25, 0.65, 0.95), vec3(0.8, 0.97, 1.0), smoothstep(0.5, 0.15, r)) * ray;
	vec3 col = mix(vec3(0.003, 0.008, 0.014), iris * glow * 0.6, 1.0 - aa(0.50, r));
	col = mix(col, vec3(0.0), 1.0 - aa(0.15, r));              // зрачок
	float top = mix(1.2, -1.0, blink) + 0.34 * p.x;            // веко: внутренний край ниже — хмурый взгляд
	float lid = aa(top, p.y);
	vec3 lidc = vec3(0.012, 0.016, 0.028) * (0.8 + 0.4 * smoothstep(-0.7, 0.7, p.y));
	float rim = (1.0 - aa(0.04, abs(top - p.y))) * body * (1.0 - blink * 0.4);
	col = mix(col, lidc, lid);
	col += vec3(0.25, 0.5, 0.8) * rim * 0.25 * glow;
	float edge = aa(0.9, e) * (1.0 - aa(1.0, e));
	col += vec3(0.04, 0.07, 0.11) * edge * blink;               // закрытый: слабый светлый ободок
	ALBEDO = col;
	ALPHA = body;
}
