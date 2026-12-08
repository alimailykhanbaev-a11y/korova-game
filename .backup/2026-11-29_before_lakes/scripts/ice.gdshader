shader_type spatial;
render_mode cull_back, depth_draw_always;
// Гладкий полупрозрачный лёд: видна глубина (трещинки и муть внутри), сквозь тонкие места
// проступает то, что сзади, а если солнце с другой стороны — лёд светится изнутри.
// COLOR: r — вмёрзшая грязь, g — насколько тонкий, b — свод прохода.

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D noise_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

instance uniform vec4 window_at = vec4(0.0);     // место (xyz) и радиус, где лёд чистый: видно, что вмёрзло внутрь

uniform float glow = 0.0;        // светится изнутри (шпили и волны Царства льда)
uniform float solid = 0.0;       // 1 — плотный синий лёд, почти не просвечивает
uniform float lake = 0.0;        // лёд озера: без снега, прозрачнее; INSTANCE_CUSTOM.x — треснул

varying float broken;
varying vec3 wpos;
varying vec3 wnorm;
varying float thin;
varying float snow_v;

float tri(vec3 p, vec3 w) {
	return texture(noise_tex, p.zy).r * w.x + texture(noise_tex, p.xz).r * w.y + texture(noise_tex, p.xy).r * w.z;
}

void vertex() {
	broken = INSTANCE_CUSTOM.x * lake;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec3 n = normalize(wnorm);
	vec3 w = pow(abs(n), vec3(4.0));
	w /= w.x + w.y + w.z;
	vec3 vw = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);   // от точки к глазу
	float dist = length(VERTEX);

	float big = tri(wpos * 0.02, w);
	float mid = tri(wpos * vec3(0.05, 0.02, 0.05), w);

	// мягкая рябь поверхности
	vec2 a = texture(noise_normal, wpos.zy * vec2(0.16, 0.07)).xy * 2.0 - 1.0;
	vec2 b = texture(noise_normal, wpos.xz * 0.12).xy * 2.0 - 1.0;
	vec2 c = texture(noise_normal, wpos.xy * vec2(0.16, 0.07)).xy * 2.0 - 1.0;
	vec3 bump = vec3(0.0, a.y, a.x) * w.x + vec3(b.x, 0.0, b.y) * w.y + vec3(c.x, c.y, 0.0) * w.z;
	vec3 nn = normalize(n + bump * 0.22);

	float snow = smoothstep(0.5, 0.78, n.y + (mid - 0.5) * 0.35);

	snow *= 1.0 - lake;
	// что внутри льда: несколько слоёв на разной глубине
	vec3 rd = refract(-vw, nn, 1.0 / 1.31);
	float veil = 0.0;
	float crack = 0.0;
	for (int i = 0; i < 4; i++) {
		float d = 0.5 + float(i) * float(i) * 0.75;
		vec3 q = wpos + rd * d;
		float k = exp(-d * 0.28);
		veil += tri(q * vec3(0.030, 0.013, 0.030) * (1.0 + float(i) * 0.2) + float(i) * 0.37, w) * k;
		float l = tri(q * 0.035 + float(i) * 0.53, w);
		crack += smoothstep(0.010, 0.0, abs(l - 0.5)) * smoothstep(0.5, 0.62, texture(noise_tex, q.xz * 0.02 + q.y * 0.013).r) * k;
	}
	veil = clamp(veil / 2.0, 0.0, 1.0);
	crack *= smoothstep(160.0, 30.0, dist);

	thin = clamp(COLOR.g * (0.65 + big * 0.7), 0.0, 1.0);
	float wd = distance(wpos, window_at.xyz) + (mid - 0.5) * 1.6;
	float clarity = window_at.w > 0.0 ? smoothstep(window_at.w, window_at.w * 0.6, wd) : 0.0;
	float fres = pow(1.0 - clamp(dot(nn, vw), 0.0, 1.0), 4.0);

	vec3 deep = vec3(0.055, 0.23, 0.36);
	vec3 light_c = vec3(0.50, 0.80, 0.90);
	float murk = smoothstep(0.15, 0.95, veil * 0.75 + mid * 0.25);
	vec3 col = mix(deep, light_c, clamp(murk * 0.62 + thin * 0.25, 0.0, 1.0));
	col = mix(col, vec3(0.80, 0.93, 0.98), clamp(crack, 0.0, 1.0) * 0.14);
	col = mix(col, vec3(0.21, 0.23, 0.24), COLOR.r * 0.5);
	col = mix(col, deep * 1.3, COLOR.b * 0.35);

	// то, что видно насквозь: тем меньше, чем дальше оно за поверхностью
	vec3 nv = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
	vec2 uv = SCREEN_UV + (nv.xy - NORMAL.xy) * mix(0.05, 0.015, clarity);
	float z = texture(depth_tex, uv).r;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(uv * 2.0 - 1.0, z, 1.0);
	float gap = max(0.0, length(vp.xyz / vp.w) - dist);
	vec3 behind = textureLod(screen_tex, uv, mix(2.2, 0.0, clarity)).rgb;
	float trans = exp(-gap * 0.16) * 0.55 + thin * 0.30;
	trans = mix(trans, exp(-gap * 0.16) * 0.95, lake);
	trans = mix(trans, exp(-max(gap - 2.2, 0.0) * 0.9), clarity);
	trans = clamp(trans * (1.0 - fres), 0.0, mix(0.6, 0.84, max(clarity, lake))) * (1.0 - snow) * (1.0 - COLOR.r * 0.6);

	trans *= 1.0 - solid;
	col = mix(col, col * vec3(0.62, 0.86, 0.98), solid);
	vec3 snow_c = vec3(0.86, 0.91, 0.98) * (0.94 + mid * 0.12);
	ALBEDO = mix(col * (1.0 - trans), snow_c, snow);
	EMISSION = behind * mix(vec3(0.62, 0.90, 1.0), vec3(0.80, 0.95, 1.0), clarity) * trans;
	EMISSION += vec3(0.05, 0.30, 0.45) * glow * (0.25 + thin) * (0.4 + murk) * (1.0 - snow);
	if (broken > 0.01) {
		// паутина трещин под ногами
		float c1 = abs(texture(noise_tex, wpos.xz * 0.11).r - 0.5);
		float c2 = abs(texture(noise_tex, wpos.zx * 0.17 + 0.4).r - 0.5);
		float web = max(smoothstep(0.035 * broken, 0.0, c1), smoothstep(0.03 * broken, 0.0, c2));
		ALBEDO = mix(ALBEDO, vec3(0.92, 0.97, 1.0), web * 0.9);
		EMISSION *= 1.0 - web;
	}
	ROUGHNESS = mix(0.14 + mid * 0.12, 0.85, snow);
	SPECULAR = mix(0.5, 0.25, snow);
	METALLIC = 0.0;
	NORMAL = normalize(mix(nv, NORMAL, snow * 0.6));
	snow_v = snow;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float att = ATTENUATION;
	vec3 lc = LIGHT_COLOR / PI;
	float wrap = clamp((ndl + 0.25) / 1.25, 0.0, 1.0);
	DIFFUSE_LIGHT += wrap * att * lc;
	// свет с другой стороны проходит сквозь лёд
	float through = LIGHT_IS_DIRECTIONAL ? 1.0 : att;
	float look = pow(clamp(dot(VIEW, -normalize(LIGHT + NORMAL * 0.35)), 0.0, 1.0), 3.0);
	float shade = clamp(-ndl * 0.5 + 0.5, 0.0, 1.0);
	float g = (0.34 * shade + 1.9 * look) * (0.25 + 0.75 * thin) * (1.0 - snow_v * 0.85);
	DIFFUSE_LIGHT += g * through * lc * vec3(0.45, 0.95, 1.15);
	// блик
	vec3 h = normalize(VIEW + LIGHT);
	float sp = pow(max(dot(NORMAL, h), 0.0), mix(140.0, 12.0, ROUGHNESS));
	SPECULAR_LIGHT += sp * att * lc * 0.9 * step(0.0, ndl) * (1.0 - snow_v);
}
