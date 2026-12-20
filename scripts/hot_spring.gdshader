shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, specular_schlick_ggx;
// Горячий источник (scripts/hot_spring.gd): тёплая бирюзовая вода — мультяшно, мягко.
// В середине глубже и темнее, у камней светлее, по краю тонкая пена, медленные круги ряби
// и всплывающие пузырьки. UV — метры от середины, radius — радиус воды.

uniform float radius = 2.0;
uniform vec3 deep_col : source_color = vec3(0.07, 0.50, 0.58);
uniform vec3 mid_col : source_color = vec3(0.22, 0.74, 0.74);
uniform vec3 edge_col : source_color = vec3(0.62, 0.92, 0.86);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// пузырёк всплывает и лопается: кружочек появляется и расходится
float bubbles(vec2 p, float t) {
	vec2 c = floor(p);
	vec2 f = fract(p) - 0.5;
	float h = hash(c);
	float ph = fract(t * (0.35 + h * 0.3) + h * 7.0);
	vec2 o = (vec2(hash(c + 3.1), hash(c + 8.7)) - 0.5) * 0.5;
	float rr = ph * 0.32;
	float ring = smoothstep(0.035, 0.0, abs(length(f - o) - rr)) * (1.0 - ph);
	return ring * step(0.55, h);
}

void fragment() {
	vec2 p = UV;
	float d = length(p) / radius;          // 0 — середина, 1 — камни
	float t = TIME;
	// цвет: глубина к середине
	vec3 col = mix(deep_col, mid_col, smoothstep(0.0, 0.75, d));
	col = mix(col, edge_col, smoothstep(0.72, 0.98, d));
	// мягкие круги ряби от середины (источник бьёт со дна)
	float rip = sin(length(p) * 5.0 - t * 1.6) * 0.5 + 0.5;
	rip *= smoothstep(1.0, 0.25, d);
	col += vec3(0.08, 0.10, 0.09) * smoothstep(0.75, 1.0, rip);
	// пузырьки
	float b = bubbles(p * 2.2, t) + bubbles(p * 3.1 + 11.0, t * 1.3) * 0.7;
	col = mix(col, vec3(0.88, 1.0, 0.97), clamp(b, 0.0, 1.0) * 0.8 * smoothstep(1.0, 0.6, d));
	// пена у камней
	float foam = smoothstep(0.86, 0.97, d) * (0.6 + 0.4 * sin(atan(p.y, p.x) * 9.0 + t * 0.7));
	col = mix(col, vec3(0.95, 0.98, 0.97), foam * 0.75);
	// нормаль: лёгкая рябь для бликов
	float e = 0.05;
	float h0 = sin(length(p) * 5.0 - t * 1.6);
	float hx = sin(length(p + vec2(e, 0.0)) * 5.0 - t * 1.6);
	float hz = sin(length(p + vec2(0.0, e)) * 5.0 - t * 1.6);
	vec3 n = normalize(vec3(-(hx - h0) * 0.04, 1.0, -(hz - h0) * 0.04) / 1.0);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = col;
	ROUGHNESS = 0.18;
	SPECULAR = 0.55;
	// чуть светится изнутри — тёплая, живая, видна и в сумерках
	EMISSION = col * 0.22;
}
