shader_type spatial;
// Земля: базовый цвет из вершин + детали из шума (пятна, проплешины, полосы на скалах, неровности).

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D noise_normal : hint_normal, repeat_enable, filter_linear_mipmap;

uniform vec2 crag_n = vec2(-100000.0, 0.0);   // верхняя стена Крутых скал: z посередине и прогиб (наверху — нет)
uniform float crag_z = -100000.0;   // севернее (меньше z) — горная местность Вершины: переходы мягче

varying vec3 wpos;
varying vec3 wnorm;

float crag_top(vec3 p) {
	return smoothstep(crag_n.x + 60.0, crag_n.x + 220.0, p.z + crag_n.y * p.x * p.x);
}

vec3 to_linear(vec3 c) {
	return pow(c, vec3(2.2));
}

float tri(vec3 p, vec3 w) {
	return texture(noise_tex, p.zy).r * w.x + texture(noise_tex, p.xz).r * w.y + texture(noise_tex, p.xy).r * w.z;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = NORMAL;
}

void fragment() {
	vec3 base = to_linear(COLOR.rgb);
	float n_big = texture(noise_tex, wpos.xz * 0.011).r;
	float n_mid = texture(noise_tex, wpos.xz * 0.07 + 0.31).r;
	float n_small = texture(noise_tex, wpos.xz * 0.45 + 0.77).r;
	// мелочь вдали всё равно не видна — там её не считаем (видеокарте вдвое легче)
	float near = 1.0 - smoothstep(45.0, 80.0, length(VERTEX));
	float n_tiny = 0.5;
	if (near > 0.0) {
		n_tiny = mix(0.5, texture(noise_tex, wpos.xz * 2.2 + 0.13).r, near);
	}

	// насколько это трава / снег / скала
	float grass = clamp((base.g - max(base.r, base.b)) * 6.0, 0.0, 1.0);
	float snow = clamp((min(base.r, min(base.g, base.b)) - 0.55) * 4.0, 0.0, 1.0);
	float slope = 1.0 - clamp(wnorm.y, 0.0, 1.0);
	// Вершина: граница снег/камень считаем здесь, по пикселям: шум 2–4 м + наклон, мягкие языки, а не грани сетки
	float ckc = smoothstep(crag_z + 50.0, crag_z - 150.0, wpos.z) * crag_top(wpos);
	if (ckc > 0.01 && COLOR.a > 0.99) {
		float sv = clamp((min(COLOR.r, min(COLOR.g, COLOR.b)) - 0.4) / 0.5, 0.0, 1.0);
		float nb = texture(noise_tex, wpos.xz * 0.31 + 0.5).r;
		float nc = texture(noise_tex, wpos.xz * 0.19 + 0.2).r;
		float ny2 = normalize(wnorm).y;
		float sk2 = smoothstep(0.35, 0.65, sv + (nb - 0.5) * 0.55 + (nc - 0.5) * 0.3) * smoothstep(0.55, 0.8, ny2 + (nb - 0.5) * 0.12);
		// полки (где можно стоять) всегда под снегом, стенки — тёмный камень: опору видно издалека (19.12.2026)
		sk2 = max(sk2, smoothstep(0.78, 0.88, ny2) * 0.95);
		vec3 st = mix(to_linear(vec3(0.227, 0.212, 0.251)), to_linear(vec3(0.42, 0.40, 0.44)), clamp(n_mid * 0.9 + nb * 0.3, 0.0, 1.0));
		st = mix(st, to_linear(vec3(0.333, 0.314, 0.353)), smoothstep(0.55, 0.8, nc) * 0.6);
		vec3 sn = to_linear(vec3(0.93, 0.95, 1.0));
		base = mix(base, mix(st, sn, sk2), ckc);
		snow = mix(snow, clamp((min(base.r, min(base.g, base.b)) - 0.55) * 4.0, 0.0, 1.0), ckc);
	}

	vec3 col = base;
	// пятна и оттенки
	col *= 1.0 + (n_big - 0.5) * 0.35 + (n_mid - 0.5) * 0.3 + (n_small - 0.5) * 0.22 + (n_tiny - 0.5) * 0.18;
	// на траве: сухие желтоватые проплешины и тёмные сочные пятна
	vec3 dry = col * vec3(1.35, 1.12, 0.55);
	vec3 lush = col * vec3(0.72, 0.92, 0.7);
	col = mix(col, dry, smoothstep(0.58, 0.72, n_mid) * grass * 0.8);
	col = mix(col, lush, smoothstep(0.45, 0.3, n_big) * grass * 0.6);
	// земля проглядывает сквозь траву мелкими пятнышками
	col = mix(col, to_linear(vec3(0.45, 0.36, 0.24)), smoothstep(0.7, 0.8, n_small * 0.6 + n_tiny * 0.4) * grass * 0.55);
	// скалы: слоистые полосы
	float rocky = smoothstep(0.2, 0.45, slope) * (1.0 - snow);
	if (rocky > 0.0) {
		float strata = texture(noise_tex, vec2((wpos.x + wpos.z) * 0.05, wpos.y * 0.35)).r;
		col = mix(col, col * (0.75 + strata * 0.5), rocky);
	}
	// снег: лёгкие голубые тени в ямках
	col = mix(col, col * vec3(0.86, 0.92, 1.05), snow * (1.0 - n_mid) * 0.6);

	// ---- где можно стоять: рыхлая зернистая земля; где нельзя — гладкий склон ----
	// герой стоит на склонах до 42 градусов (cos 42 = 0.743)
	float ck = smoothstep(crag_z + 50.0, crag_z - 150.0, wpos.z) * crag_top(wpos);
	float walk = smoothstep(mix(0.72, 0.64, ck), mix(0.765, 0.84, ck), normalize(wnorm).y);
	// рыхлое: мелкие комочки, крошки и бугорки
	float g1 = 0.5;
	float crumbs = -0.6;
	if (near * walk > 0.0) {
		g1 = mix(0.5, texture(noise_tex, wpos.xz * 1.6 + 0.21).r, near);
		float g2 = texture(noise_tex, wpos.xz * 4.5 + 0.57).r;
		crumbs = mix(-0.6, smoothstep(0.62, 0.72, g2) - smoothstep(0.25, 0.32, g2) * 0.6, near);
	}
	vec3 loose = col * (1.06 + (g1 - 0.5) * 0.4 + crumbs * 0.3);
	// гладкое: ровный цвет без пятен, чуть темнее и прохладнее, как отполированный ветром склон
	vec3 base_smooth = base * (1.0 + (n_big - 0.5) * 0.18);
	vec3 slick = mix(base_smooth, col, mix(0.1, 0.6, ck)) * mix(vec3(0.7, 0.75, 0.84), vec3(0.92, 0.94, 0.97), ck);
	slick = mix(slick, slick * vec3(0.9, 0.96, 1.08), snow);   // снег на крутизне — как лёд
	col = mix(slick, loose, walk);
	// тонкая тёмная кромка по краю площадки — видно, где кончается опора
	float edge = walk * (1.0 - walk) * 4.0;
	col *= 1.0 - edge * mix(0.22, 0.05, ck);

	// ---- голый лёд (Царство льда): гладкий, голубой, видна глубина ----
	float ice = 1.0 - COLOR.a;
	float ice_rough = 0.16;
	if (ice > 0.01) {
		vec3 vw = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
		vec3 rd = refract(-vw, normalize(wnorm), 1.0 / 1.31);
		vec3 tw = pow(abs(normalize(wnorm)), vec3(4.0));
		tw /= tw.x + tw.y + tw.z;
		float veil = 0.0;
		float crack = 0.0;
		for (int i = 0; i < 3; i++) {
			float d = 0.4 + float(i) * 1.3;
			vec3 q3 = wpos + rd * d;
			float k = exp(-d * 0.3);
			veil += tri(q3 * 0.013 + float(i) * 0.37, tw) * k;
			float l = tri(q3 * 0.012 + float(i) * 0.23 + 0.4, tw);
			crack += smoothstep(0.004, 0.0, abs(l - 0.5)) * k;
		}
		float m = smoothstep(0.45, 1.25, veil);
		vec3 ic = mix(vec3(0.06, 0.25, 0.40), vec3(0.40, 0.72, 0.85), m);
		ic = mix(ic, vec3(0.80, 0.93, 0.98), clamp(crack, 0.0, 1.0) * 0.3);
		float fr = pow(1.0 - clamp(dot(normalize(wnorm), vw), 0.0, 1.0), 4.0);
		ic = mix(ic, vec3(0.66, 0.84, 0.95), fr * 0.5);
		// снежная пороша по краям
		float powder = smoothstep(0.35, 0.75, ice + (n_small - 0.5) * 0.5 + (n_mid - 0.5) * 0.4);
		ice = powder;
		col = mix(mix(to_linear(vec3(0.90, 0.94, 1.0)), col, 0.5), ic, powder);
		ice_rough = 0.14 + n_small * 0.12;
	}

	ALBEDO = col;
	ROUGHNESS = mix(mix(0.45, 0.25, snow), mix(1.0, 0.75, snow), walk);
	SPECULAR = mix(mix(0.45, 0.65, snow), mix(0.2, 0.45, snow), walk);
	vec3 nm_soft = texture(noise_normal, wpos.xz * 0.12).rgb;
	float fine = walk * near;
	vec3 nm_rough = vec3(0.5, 0.5, 1.0);
	if (fine > 0.0) {
		nm_rough = mix(nm_rough, texture(noise_normal, wpos.xz * 2.2).rgb, near);
	}
	NORMAL_MAP = mix(nm_soft, nm_rough, walk);
	NORMAL_MAP_DEPTH = mix(0.1, mix(2.6, 1.6, snow), walk) * (1.0 - ice * 0.94);
	ROUGHNESS = mix(ROUGHNESS, ice_rough, ice);
	SPECULAR = mix(SPECULAR, 0.55, ice);
}
