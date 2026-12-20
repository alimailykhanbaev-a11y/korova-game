shader_type spatial;
// Глаз каменного стража: в тёмной впадине тлеет янтарный уголёк. glow — ярче, когда идёт, тусклее, когда замер.
// UV: x наружу, y вверх, 1 — край видимой половины (как у глаза йети).
instance uniform float glow = 1.0;
float aa(float e, float x) { float w = max(fwidth(x), 0.004); return smoothstep(e - w, e + w, x); }
void fragment() {
	vec2 p = UV;
	float r = length(p - vec2(-0.08, -0.05));
	float core = 1.0 - aa(0.42, r);
	float hot = 1.0 - aa(0.18, r);
	vec3 col = mix(vec3(0.04, 0.035, 0.035), vec3(0.95, 0.55, 0.15), core);
	col = mix(col, vec3(1.0, 0.85, 0.5), hot);
	ALBEDO = col;
	EMISSION = (vec3(1.0, 0.5, 0.12) * core + vec3(1.0, 0.8, 0.4) * hot) * glow * 1.6;
	ROUGHNESS = 0.7;
	SPECULAR = 0.2;
}
