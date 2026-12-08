shader_type spatial;
// Земля: базовый цвет из вершин + детали из шума (пятна, проплешины, полосы на скалах, неровности).

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D noise_normal : hint_normal, repeat_enable, filter_linear_mipmap;

varying vec3 wpos;
varying vec3 wnorm;

vec3 to_linear(vec3 c) {
	return pow(c, vec3(2.2));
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
	float n_tiny = texture(noise_tex, wpos.xz * 2.2 + 0.13).r;

	// насколько это трава / снег / скала
	float grass = clamp((base.g - max(base.r, base.b)) * 6.0, 0.0, 1.0);
	float snow = clamp((min(base.r, min(base.g, base.b)) - 0.55) * 4.0, 0.0, 1.0);
	float slope = 1.0 - clamp(wnorm.y, 0.0, 1.0);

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
	float strata = texture(noise_tex, vec2((wpos.x + wpos.z) * 0.05, wpos.y * 0.35)).r;
	col = mix(col, col * (0.75 + strata * 0.5), smoothstep(0.2, 0.45, slope) * (1.0 - snow));
	// снег: лёгкие голубые тени в ямках
	col = mix(col, col * vec3(0.86, 0.92, 1.05), snow * (1.0 - n_mid) * 0.6);

	// ---- где можно стоять: рыхлая зернистая земля; где нельзя — гладкий склон ----
	// герой стоит на склонах до 42 градусов (cos 42 = 0.743)
	float walk = smoothstep(0.72, 0.765, normalize(wnorm).y);
	// рыхлое: мелкие комочки, крошки и бугорки
	float g1 = texture(noise_tex, wpos.xz * 1.6 + 0.21).r;
	float g2 = texture(noise_tex, wpos.xz * 4.5 + 0.57).r;
	float crumbs = smoothstep(0.62, 0.72, g2) - smoothstep(0.25, 0.32, g2) * 0.6;
	vec3 loose = col * (1.06 + (g1 - 0.5) * 0.4 + crumbs * 0.3);
	// гладкое: ровный цвет без пятен, чуть темнее и прохладнее, как отполированный ветром склон
	vec3 base_smooth = base * (1.0 + (n_big - 0.5) * 0.18);
	vec3 slick = mix(base_smooth, col, 0.1) * vec3(0.7, 0.75, 0.84);
	slick = mix(slick, slick * vec3(0.9, 0.96, 1.08), snow);   // снег на крутизне — как лёд
	col = mix(slick, loose, walk);
	// тонкая тёмная кромка по краю площадки — видно, где кончается опора
	float edge = walk * (1.0 - walk) * 4.0;
	col *= 1.0 - edge * 0.22;

	ALBEDO = col;
	ROUGHNESS = mix(mix(0.45, 0.25, snow), mix(1.0, 0.75, snow), walk);
	SPECULAR = mix(mix(0.45, 0.65, snow), mix(0.2, 0.45, snow), walk);
	vec3 nm_soft = texture(noise_normal, wpos.xz * 0.12).rgb;
	vec3 nm_rough = texture(noise_normal, wpos.xz * 2.2).rgb;
	NORMAL_MAP = mix(nm_soft, nm_rough, walk);
	NORMAL_MAP_DEPTH = mix(0.1, mix(2.6, 1.6, snow), walk);
}
