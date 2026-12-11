shader_type spatial;
render_mode cull_disabled;
// Обшивка разбитой тарелки: тёмный старый металл, швы панелей, фиолетовые неоновые полосы и огоньки.
// COLOR: r — копоть и вмятины у разлома, g — свечение: 1 фиолетовый, 0.6 мигающая лампочка, 0.3 розовый;
// b — 1 гладкая обшивка (швы и полосы по UV: x — угол, y — номер участка профиля), 0.5 пол (клетка).
uniform vec3 steel : source_color = vec3(0.27, 0.28, 0.32);
uniform vec3 teal : source_color = vec3(0.70, 0.22, 1.0);
uniform vec3 pink : source_color = vec3(1.0, 0.25, 0.7);
instance uniform float glow = 1.0;
varying vec3 lpos;

float h21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vn(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(h21(i.xy + i.z * 7.1), h21(i.xy + vec2(1.0, 0.0) + i.z * 7.1), f.x), mix(h21(i.xy + vec2(0.0, 1.0) + i.z * 7.1), h21(i.xy + vec2(1.0, 1.0) + i.z * 7.1), f.x), f.y);
	float b = mix(mix(h21(i.xy + (i.z + 1.0) * 7.1), h21(i.xy + vec2(1.0, 0.0) + (i.z + 1.0) * 7.1), f.x), mix(h21(i.xy + vec2(0.0, 1.0) + (i.z + 1.0) * 7.1), h21(i.xy + vec2(1.0, 1.0) + (i.z + 1.0) * 7.1), f.x), f.y);
	return mix(a, b, f.z);
}

float line(float v, float w) {
	float f = abs(fract(v) - 0.5) * 2.0;     // 1 в серединах панелей, 0 на швах
	return smoothstep(0.0, w, f);
}

float band(float key, float c, float hw) {
	return smoothstep(hw, hw * 0.5, abs(key - c));
}

void vertex() {
	lpos = VERTEX;
}

void fragment() {
	float shell = step(0.75, COLOR.b);
	float deck = step(0.25, COLOR.b) * (1.0 - shell);
	float dmg = COLOR.r;
	float key = UV.y;                 // 0 — верх купола, 8 — верх обода, 9 — обод, 16 — низ
	float cells = UV.x * 32.0;
	float seam = 1.0;
	float emit = 0.0;
	float dots = 0.0;
	if (shell > 0.5) {
		float w1 = clamp(fwidth(cells) * 1.5, 0.04, 0.3);
		float radial = line(cells, w1);
		float ringl = line(key * 0.5 + 0.25, clamp(fwidth(key) * 0.8, 0.03, 0.3));
		seam = mix(1.0, min(radial, ringl), 0.9 * smoothstep(0.5, 1.5, key));
		// неоновые полосы: купол, плечо, обод, днище
		emit = band(key, 2.6, 0.07) * 0.8 + band(key, 5.3, 0.08) + band(key, 9.0, 0.22) * 1.2 + band(key, 12.4, 0.08) * 0.8;
		// окошки на плече
		vec2 cell = vec2(floor(cells), floor(key * 2.0));
		float win = step(0.6, h21(cell + 3.0)) * step(3.5, key) * step(key, 4.7);
		emit += win * line(cells, 0.5) * line(key * 2.0, 0.5) * 0.7;
		// огоньки по ободу: круглые, мигают по очереди
		vec2 dc = vec2(fract(UV.x * 96.0) - 0.5, (key - 7.9) * 3.0);
		dots = smoothstep(0.32, 0.18, length(dc)) * step(0.0, sin(TIME * 2.6 + floor(UV.x * 96.0) * 1.9));
	}
	float padf = step(0.1, COLOR.b) * (1.0 - step(0.25, COLOR.b));
	float pulse = 0.85 + 0.15 * sin(TIME * 2.0 + key * 1.5 + lpos.x * 0.3);
	float gg = COLOR.g;
	float hot = step(0.95, gg);
	float lamp = step(0.5, gg) * (1.0 - hot);
	float rose = step(0.2, gg) * (1.0 - step(0.5, gg));
	float blink = step(0.0, sin(TIME * 3.0 + dot(floor(lpos * 3.0), vec3(1.7, 3.1, 2.3)) * 2.0));
	float g = hot + lamp * blink * 1.2 + rose * 0.9;
	vec3 gcol = mix(teal, pink, max(rose, lamp * step(0.0, sin(dot(floor(lpos * 3.0), vec3(5.0, 1.0, 3.0))))));
	// старость: пятна, нагар у швов, потёртости и царапины
	float n1 = vn(lpos * 0.5);
	float n2 = vn(lpos * 2.4 + 3.0);
	float matte = smoothstep(0.52, 0.68, n1 * 0.7 + n2 * 0.3);
	float scr = pow(vn(vec3(dot(lpos.xz, vec2(0.8, 0.6)) * 14.0, lpos.y * 0.8, lpos.x * 0.3)), 14.0);
	float scr2 = pow(vn(vec3(dot(lpos.xz, vec2(-0.5, 0.86)) * 12.0, lpos.y * 0.7 + 4.0, lpos.z * 0.3)), 14.0);
	float soot = (1.0 - seam) * 0.55 + smoothstep(0.45, 0.8, vn(lpos * vec3(0.8, 0.25, 0.8) + 9.0)) * 0.35;
	vec3 base = steel * (0.8 + 0.4 * n2);
	base *= mix(0.5, 1.0, seam);
	base = mix(base, base * vec3(0.8, 0.74, 0.7), matte * 0.8);
	base *= 1.0 - soot * 0.5;
	base += (scr + scr2) * 0.12 * (1.0 - padf) * (1.0 - deck);
	base = mix(base, steel * 1.7 * (0.8 + 0.4 * n1), padf);     // пад: чистый серый металл
	base = mix(base, vec3(0.03, 0.03, 0.04), dmg * 0.75);
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	// изморозь на верхних плоскостях
	float frost = smoothstep(0.78, 0.97, wn.y) * smoothstep(0.35, 0.7, vn(lpos * 0.7 + 20.0)) * shell * 0.45;
	base = mix(base, vec3(0.55, 0.62, 0.68), frost);
	ALBEDO = base;
	METALLIC = mix(0.55, 0.12, matte * (1.0 - padf)) * (1.0 - dmg) * (1.0 - frost);
	ROUGHNESS = clamp(mix(0.32, 0.8, matte) + soot * 0.2 - (scr + scr2) * 0.4, 0.15, 0.95) + dmg * 0.1 + frost * 0.3;
	SPECULAR = 0.6;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	vec3 sky = mix(vec3(0.07, 0.07, 0.09), vec3(0.34, 0.36, 0.42), wn.y * 0.5 + 0.5);
	EMISSION = base * sky * (1.0 - dmg) * 1.9 + (teal * (emit + dots * 1.3) * 1.7 + gcol * g * 2.4) * glow * pulse * seam;
}
