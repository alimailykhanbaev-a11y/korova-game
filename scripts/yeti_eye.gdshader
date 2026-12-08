shader_type spatial;
// Глаз йети: маленький, тёмный, ледяная радужка чуть светится; веко нахмурено к переносице.
// UV: x наружу, y вверх, 1 — край видимой половины.
instance uniform float blink = 0.0;
instance uniform float glow = 1.6;
float aa(float e, float x) { float w = max(fwidth(x), 0.004); return smoothstep(e - w, e + w, x); }
void fragment() {
	vec2 p = UV;
	vec2 d = p - vec2(-0.12, -0.05);
	float r = length(d);
	float an = atan(d.y, d.x);
	float ray = 0.8 + 0.2 * sin(an * 19.0 + sin(an * 7.0) * 2.0);
	vec3 iris = mix(vec3(0.25, 0.62, 0.85), vec3(0.70, 0.92, 1.0), smoothstep(0.55, 0.25, r)) * ray;
	vec3 col = mix(vec3(0.03, 0.05, 0.07), iris, 1.0 - aa(0.62, r));
	col = mix(col, vec3(0.005), 1.0 - aa(0.20, r));
	float hl = 1.0 - aa(0.10, length(p - vec2(-0.30, 0.30)));
	col = mix(col, vec3(1.0), hl);
	float top = mix(1.5, -1.1, blink);   // веки — настоящие, на лице
	float lid = aa(top, p.y);
	col = mix(col, vec3(0.06, 0.06, 0.09), lid);
	ALBEDO = col;
	float ring = (1.0 - aa(0.62, r)) * aa(0.20, r);
	EMISSION = (vec3(0.35, 0.75, 1.0) * ring * ray * glow + vec3(0.3) * hl) * (1.0 - lid);
	ROUGHNESS = mix(0.08, 0.8, lid);
	SPECULAR = mix(0.6, 0.1, lid);
}
