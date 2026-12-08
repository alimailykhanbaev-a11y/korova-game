shader_type spatial;
// Глаз оленя: днём большой, тёмно-карий, с бликами; моргает (blink).
// Ночью (night) веко хмурится, зрачок — узкий, кольцо вокруг него тлеет красным.
// UV: x наружу, y вверх, 1 — край видимой половины.
instance uniform float night = 0.0;
instance uniform float blink = 0.0;
instance uniform vec2 look = vec2(0.0);

varying float flip;

void vertex() { flip = 1.0 - 2.0 * CUSTOM0.w; }

float aa(float e, float x) { float w = max(fwidth(x), 0.004); return smoothstep(e - w, e + w, x); }

void fragment() {
	vec2 p = UV;
	float n = night;
	vec2 c = vec2(-0.10, -0.02) + look * vec2(flip, 1.0);
	vec2 d = p - c;
	float r = length(d);
	float an = atan(d.y, d.x);
	// днём
	vec3 iris = mix(vec3(0.030, 0.012, 0.008), vec3(0.50, 0.21, 0.07), smoothstep(0.1, -0.65, d.y) * smoothstep(0.9, 0.55, r));
	iris = mix(iris, vec3(0.75, 0.42, 0.18), 0.5 * smoothstep(-0.30, -0.62, d.y) * smoothstep(0.80, 0.6, r));
	vec3 day = mix(vec3(0.008, 0.005, 0.005), iris, smoothstep(0.36, 0.58, r));
	day = mix(day, vec3(0.012, 0.007, 0.006), aa(0.74, r));
	float hl = 1.0 - aa(0.235, length(p - vec2(-0.16 * flip - 0.06, 0.34)));
	hl = max(hl, 0.75 * (1.0 - aa(0.11, length(p - vec2(0.20 * flip - 0.06, -0.30)))));
	day = mix(day, vec3(1.0), hl);
	// ночью
	float slit = length(d * vec2(2.6, 0.95));
	float ring = smoothstep(0.30, 0.40, slit) * (1.0 - smoothstep(0.36, 0.64, r));
	float ray = 0.75 + 0.25 * sin(an * 17.0 + sin(an * 5.0) * 2.0);
	vec3 nt = mix(vec3(0.006, 0.004, 0.005), vec3(0.5, 0.02, 0.01) * ray, ring);
	nt = mix(nt, vec3(0.9), 0.75 * (1.0 - aa(0.09, length(p - vec2(-0.14 * flip - 0.06, 0.16)))));
	vec3 col = mix(day, nt, n);
	// веко: сверху вниз; ночью нахмурено
	float top = mix(1.5, 0.50 + 0.36 * p.x, n);
	top = mix(top, -1.1, blink);
	float lid = aa(top, p.y);
	vec3 lidc = mix(vec3(0.50, 0.27, 0.12), vec3(0.030, 0.024, 0.024), n);
	col = mix(col, lidc, lid);
	// ресницы — тёмная кромка века
	col = mix(col, vec3(0.02, 0.01, 0.01), (1.0 - smoothstep(0.02, 0.10, abs(p.y - top))) * step(p.y, top + 0.1) * max(step(0.01, blink), n));
	ALBEDO = col;
	EMISSION = (vec3(1.0, 0.03, 0.012) * ring * ray * 1.5 * n + vec3(0.25) * hl * (1.0 - n)) * (1.0 - lid);
	ROUGHNESS = mix(0.12, 0.8, lid);
	SPECULAR = mix(0.5, 0.1, lid);
}
