shader_type sky;
// Небо: градиент, солнце, луна и звёзды. Цвета задаёт scripts/atmosphere.gd.

uniform vec3 top_color : source_color = vec3(0.28, 0.52, 0.86);
uniform vec3 horizon_color : source_color = vec3(0.74, 0.84, 0.94);
uniform vec3 ground_color : source_color = vec3(0.35, 0.4, 0.42);
uniform vec3 sun_dir = vec3(0.0, 0.5, -0.8);
uniform vec3 sun_color : source_color = vec3(1.0, 0.92, 0.75);
uniform vec3 moon_dir = vec3(-0.45, 0.62, -0.55);
uniform float night = 0.0;
uniform float overcast = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float h = d.y;
	vec3 col = mix(horizon_color, top_color, pow(clamp(h, 0.0, 1.0), 0.55));
	col = mix(col, ground_color, smoothstep(0.0, -0.12, h));

	// солнце
	vec3 sd = normalize(sun_dir);
	float sdot = dot(d, sd);
	float sun_vis = (1.0 - night) * (1.0 - overcast * 0.9) * smoothstep(-0.05, 0.02, sd.y);
	// солнечный диск не идёт в общую подсветку сцены, только виден на небе
	if (AT_CUBEMAP_PASS) { sun_vis *= 0.0; }
	col += sun_color * pow(max(sdot, 0.0), 300.0) * 6.0 * sun_vis;
	col += sun_color * pow(max(sdot, 0.0), 8.0) * 0.35 * sun_vis;

	// луна — напротив солнца
	vec3 md = normalize(moon_dir);
	float mdot = dot(d, md);
	float moon_vis = night * (1.0 - overcast) * smoothstep(-0.05, 0.05, md.y);
	col += vec3(0.85, 0.9, 1.0) * smoothstep(0.9993, 0.9996, mdot) * 1.6 * moon_vis;
	col += vec3(0.4, 0.5, 0.8) * pow(max(mdot, 0.0), 30.0) * 0.15 * moon_vis;

	// звёзды
	if (h > 0.0 && night > 0.01) {
		vec2 uv = vec2(atan(d.x, d.z) * 3.0, asin(h) * 3.0) * 40.0;
		vec2 id = floor(uv);
		vec2 f = fract(uv) - 0.5;
		float r = hash(id);
		vec2 off = vec2(hash(id + 1.7), hash(id + 3.1)) - 0.5;
		float s = step(0.975, r) * smoothstep(0.12, 0.0, length(f - off * 0.6));
		float tw = 0.65 + 0.35 * sin(TIME * (1.5 + r * 4.0) + r * 40.0);
		col += vec3(1.0, 0.97, 0.9) * s * tw * night * (1.0 - overcast) * smoothstep(0.0, 0.15, h) * 1.4;
	}
	COLOR = col;
}
