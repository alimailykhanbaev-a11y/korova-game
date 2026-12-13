shader_type spatial;
render_mode diffuse_lambert_wrap;
// Одежда героя: границы цветов считаются на каждый пиксель по исходной позе (CUSTOM0), поэтому они ровные.
uniform vec3 jacket_c : source_color = vec3(0.93, 0.42, 0.20);
uniform vec3 trim_c : source_color = vec3(0.78, 0.31, 0.14);
uniform vec3 shoulder = vec3(0.32, 0.74, 0.0);
uniform vec3 hand = vec3(0.623, 0.27, -0.016);
uniform vec3 zip_c : source_color = vec3(0.23, 0.21, 0.23);
uniform int kind = 0;   // какая куртка: порядок — outfit.gd
uniform vec3 extra_c : source_color = vec3(0.93, 0.87, 0.74);
uniform vec3 skin_c : source_color = vec3(0.73, 0.64, 0.90);   // кожа: голые руки у коротких рукавов
varying vec3 rp;

vec3 lin(vec3 c) { return pow(c, vec3(2.2)); }
float edge(float e, float x) { float w = max(fwidth(x), 0.0004); return smoothstep(e - w, e + w, x); }

void vertex() { rp = CUSTOM0.xyz; }

// --- дутая куртка, мультяшная (числа — как puff() в tools/build_hero_body.gd)
float base_sd(vec3 p) {
	vec3 r = vec3(0.385, 0.40, 0.345);
	vec3 q = p - vec3(0.0, 0.56, 0.0);
	float k0 = length(q / r);
	return k0 * (k0 - 1.0) / max(length(q / (r * r)), 0.0001);
}
float seam(float u, float size) { return abs(fract(u + 0.5) - 0.5) * size; }   // метров до ложбинки

void fragment() {
	vec3 jacket = jacket_c;
	vec3 trim = trim_c;
	vec3 pants = lin(vec3(0.20, 0.27, 0.42));
	if (kind == 6) pants = lin(vec3(0.50, 0.33, 0.19));      // коричневые брюки
	if (kind == 7 || kind == 8 || kind == 10 || kind == 11) pants = trim;   // шорты/штаны
	if (kind == 9) pants = jacket;                               // штаны костюма
	vec3 boot = lin(vec3(0.33, 0.21, 0.13));
	vec3 sole = lin(vec3(0.20, 0.13, 0.09));
	vec3 p = vec3(abs(rp.x), rp.yz);
	float arm = step(0.46, p.x);   // рукав
	vec3 col = mix(pants, trim, edge(0.295, p.y));
	col = mix(col, jacket, edge(0.372, p.y));
	col = mix(col, trim, edge(0.812, p.y));
	col = mix(boot, col, edge(0.150, p.y));
	col = mix(sole, col, edge(0.034, p.y));
	// рукав и манжета
	vec3 ax = hand - shoulder;
	float len = length(ax);
	float h = dot(p - shoulder, ax) / (len * len);
	col = mix(col, mix(jacket, trim, edge(0.89, h)), arm);
	float front = step(rp.z, -0.02) * (1.0 - arm);
	float slv = max(arm, smoothstep(0.05, 0.051, base_sd(p)) * step(0.34, p.x) * step(p.y, 0.78) * step(0.50, p.y));
	float cy = p.y + (kind == 2 ? 0.090 : 0.062) * smoothstep(0.02, 0.25, -rp.z);   // рукав целиком
	if (kind == 0) {
	// куртка: в ложбинках между валиками чуть темнее
	float coat = mix(smoothstep(0.366, 0.40, p.y) * (1.0 - smoothstep(0.78, 0.81, p.y)), 1.0 - smoothstep(0.86, 0.89, h), arm);
	vec3 ad = ax / len;
	float at = clamp(h * len, 0.0, len);
	float near = length(p - shoulder - ad * at) - 0.066;
	float w = smoothstep(0.02, 0.10, base_sd(p));
	float sb = seam((p.y - 0.372) / 0.1467, 0.1467);
	float sa = seam((h - 0.89) * len / 0.135, 0.135);
	float dip = mix((1.0 - smoothstep(0.0, 0.032, sb)) * smoothstep(0.01, 0.10, near), (1.0 - smoothstep(0.0, 0.03, sa)) * smoothstep(0.11, 0.21, at), w) * coat;
	col *= 1.0 - 0.22 * dip;
	// молния: тонкая тёмная полоска, над бегунком ворот расходится; внутри подкладка
	front = step(rp.z, -0.02) * smoothstep(0.298, 0.302, p.y) * step(p.y, 0.90) * (1.0 - arm);
	float o = 0.125 * pow(clamp((p.y - 0.815) / 0.075, 0.0, 1.3), 0.8) - p.x;
	float up = smoothstep(0.814, 0.816, p.y);
	col = mix(col, zip_c, front * (1.0 - up) * (1.0 - edge(0.0095, p.x)));
	col = mix(col, trim * 0.7, front * up * edge(-0.006, o));
	col *= 1.0 - 0.28 * front * up * (1.0 - smoothstep(0.0, 0.03, o)) * step(-0.004, o);   // тень под краем ворота
	// шов посередине планки
	col += 0.03 * front * (1.0 - up) * (1.0 - edge(0.002, p.x));
	} else if (kind == 1) {
		// дождевик: подол ниже пояса, кант и планка
		float bell = edge(0.335, length(p.xz)) * step(0.19, p.y);
		col = mix(col, jacket, max(bell, smoothstep(0.30, 0.32, p.y) * (1.0 - arm)));
		col = mix(col, trim, bell * (1.0 - edge(0.262, p.y)) * (1.0 - arm));
		col = mix(col, jacket, edge(0.79, p.y) * (1.0 - arm));
		float pl = abs(p.x - 0.048);
		col *= 1.0 - 0.28 * front * (1.0 - edge(0.004, pl)) * step(0.26, p.y) * step(p.y, 0.81);
		col = mix(col, mix(jacket, trim, edge(0.86, h)), arm);
	} else if (kind == 2) {
		// тулуп: замша и светлая овчина
		float wl = edge(0.278, p.y) * (1.0 - edge(0.400, p.y));
		wl = max(wl, front * (1.0 - edge(0.049, p.x)) * step(0.30, p.y));
		wl = max(wl, 1.0 - edge(0.074, length(vec2(length(p.xz) - 0.262, cy - 0.838))));
		wl = max(wl, step(length(p.xz), 0.335) * step(0.85, cy));
		col = mix(col, jacket, smoothstep(0.275, 0.28, p.y));
		col = mix(col, extra_c, wl * (1.0 - slv));
		col = mix(col, mix(jacket, extra_c, edge(0.815, h)), slv);
		float curl = sin(rp.x * 64.0) * sin(rp.y * 64.0 + 0.7) * sin(rp.z * 64.0 + 1.4);
		col *= 1.0 - 0.10 * smoothstep(0.1, -0.5, curl) * max(wl * (1.0 - slv), slv * edge(0.815, h));
	} else if (kind == 3) {
		// вязаный свитер: узор — горы и точки
		col = mix(col, jacket, smoothstep(0.375, 0.385, p.y));
		float ang = atan(rp.x, rp.z) / 6.2831853;
		float u = fract(ang * 14.0);
		float tri = abs(u - 0.5) * 2.0;
		float b = (1.0 - slv);
		float m1 = edge(0.0, (0.555 + 0.085 * (1.0 - tri)) - p.y) * edge(0.545, p.y);
		float m2 = edge(0.0, (0.610 + 0.085 * (1.0 - tri)) - p.y) * edge(0.0, p.y - (0.588 + 0.085 * (1.0 - tri)));
		col = mix(col, extra_c, max(m1, m2) * b);
		col = mix(col, trim, (edge(0.522, p.y) - edge(0.540, p.y)) * b);
		col = mix(col, trim, (edge(0.712, p.y) - edge(0.730, p.y)) * b);
		vec2 q = vec2((fract(ang * 28.0) - 0.5) * 2.2 * 0.04, p.y - 0.480);
		col = mix(col, extra_c, (1.0 - edge(0.012, length(q))) * b * step(0.45, p.y));
		float clr = 1.0 - edge(0.060, min(length(vec2(length(p.xz) - 0.270, cy - 0.815)), length(vec2(length(p.xz) - 0.256, cy - 0.856))));
		col = mix(col, trim, b * clr);
		vec3 sc = mix(jacket, trim, edge(0.815, h));
		sc = mix(sc, extra_c, edge(0.50, h) - edge(0.58, h));
		sc = mix(sc, trim, (edge(0.46, h) - edge(0.485, h)) + (edge(0.595, h) - edge(0.62, h)));
		col = mix(col, sc, slv);
		float rib = 0.5 + 0.5 * sin(atan(rp.x, rp.z) * 34.0);
		float ribs = max(clr, 1.0 - smoothstep(0.375, 0.385, p.y)) * b * step(0.295, p.y);
		col *= 1.0 - 0.16 * rib * ribs;
	} else if (kind == 4) {
		// под корову: пятна
		float cloth = max(smoothstep(0.30, 0.302, p.y), arm);
		col = mix(col, jacket, cloth);
		vec3 wob = rp + 0.018 * vec3(sin(rp.y * 31.0 + 1.0), sin(rp.z * 29.0 + rp.x * 13.0), sin(rp.x * 27.0 + 2.0));
		float d = 10.0;
		d = min(d, length(wob - vec3(-0.20, 0.64, -0.28)) - 0.115);
		d = min(d, length(wob - vec3(0.23, 0.48, -0.27)) - 0.125);
		d = min(d, length(wob - vec3(-0.07, 0.40, -0.35)) - 0.070);
		d = min(d, length(wob - vec3(0.17, 0.74, -0.22)) - 0.060);
		d = min(d, length(wob - vec3(-0.38, 0.46, 0.06)) - 0.110);
		d = min(d, length(wob - vec3(0.20, 0.64, 0.30)) - 0.130);
		d = min(d, length(wob - vec3(-0.18, 0.45, 0.33)) - 0.120);
		d = min(d, length(wob - vec3(-0.17, 0.74, 0.24)) - 0.070);
		d = min(d, length(wob - vec3(0.36, 0.44, 0.14)) - 0.080);
		d = min(d, length(wob - vec3(0.50, 0.60, -0.04)) - 0.095);
		d = min(d, length(wob - vec3(0.66, 0.40, 0.06)) - 0.080);
		d = min(d, length(wob - vec3(-0.58, 0.54, 0.05)) - 0.095);
		d = min(d, length(wob - vec3(-0.48, 0.66, -0.06)) - 0.060);
		col = mix(col, trim, (1.0 - edge(0.0, d)) * cloth);
		// ошейник под колокольчик
		col = mix(col, extra_c, (edge(0.800, cy) - edge(0.836, cy)) * (1.0 - slv));
	} else if (kind == 6) {
		// халат безумного учёного: белый, длинный, распахнут; внутри голубая кофта, ниже — брюки; отвороты, воротник, карманы
		col = mix(col, jacket, step(0.20, p.y) * (1.0 - arm));
		float v = 0.07 + 0.05 * smoothstep(0.52, 0.84, p.y);
		float op = front * (1.0 - edge(v, p.x)) * edge(0.20, p.y);
		col = mix(col, mix(pants, extra_c, edge(0.37, p.y)), op * (1.0 - slv));
		col = mix(col, lin(vec3(0.16, 0.13, 0.12)), op * (edge(0.35, p.y) - edge(0.375, p.y)) * (1.0 - slv));   // ремень
		float ring = 1.0 - edge(0.026, length(vec2(length(p.xz) - 0.262, cy - 0.826)));
		col = mix(col, extra_c, ring * step(rp.z, 0.10) * (1.0 - slv));
		float lw = 0.06 * smoothstep(0.54, 0.80, p.y);
		float lap = front * edge(v, p.x) * (1.0 - edge(v + lw, p.x)) * edge(0.52, p.y);
		col = mix(col, jacket * 0.93, lap);
		col *= 1.0 - 0.22 * front * (1.0 - edge(0.004, abs(p.x - v - lw))) * edge(0.54, p.y) * (1.0 - edge(0.83, p.y));   // край отворота
		col *= 1.0 - 0.18 * front * (1.0 - edge(0.004, abs(p.x - v))) * edge(0.20, p.y);                                 // край полы
		vec2 pk = vec2(rp.x - 0.20, p.y - 0.64);
		float pocket = front * step(abs(pk.x), 0.045) * step(abs(pk.y), 0.04) * (1.0 - step(abs(pk.x), 0.039) * step(pk.y, 0.034) * step(-0.034, pk.y));
		col = mix(col, trim * 0.85, pocket);
		col = mix(col, lin(vec3(0.20, 0.36, 0.72)), front * step(abs(rp.x - 0.225), 0.006) * step(0.64, p.y) * step(p.y, 0.70));
		vec2 lp = vec2(p.x - 0.235, p.y - 0.33);
		float low = front * step(abs(lp.x), 0.065) * step(abs(lp.y), 0.05) * (1.0 - step(abs(lp.x), 0.059) * step(lp.y, 0.044) * step(-0.044, lp.y));
		col = mix(col, trim * 0.85, low);
		col = mix(col, mix(jacket, trim, edge(0.90, h) * 0.5), arm);
	} else if (kind >= 7) {
		// одежда персонажей (формы — shirt_sd в tools/build_hero_body.gd):
		// 7 — футболка с жилеткой, 8 — футболка с рюкзаком, 9 — костюм ниндзя, 10 — мешковатая кофта, 11 — красная футболка
		bool short_sl = kind == 7 || kind == 8 || kind == 11;
		col = mix(col, jacket, edge(0.30, p.y));
		if (short_sl) {
			col = mix(col, pants, edge(0.205, p.y) * (1.0 - edge(0.30, p.y)));
			col = mix(col, skin_c, edge(0.152, p.y) * (1.0 - edge(0.205, p.y)) * (1.0 - arm));   // голая нога под шортами
			col = mix(col, pants * 0.82, (edge(0.200, p.y) - edge(0.224, p.y)) * (1.0 - arm));   // отворот шорт
		}
		float ring = 1.0 - edge(0.026, length(vec2(length(p.xz) - 0.262, cy - 0.828)));
		float hem = (edge(0.296, p.y) - edge(0.328, p.y)) * (1.0 - slv);
		vec3 sc = jacket;
		if (short_sl) {
			sc = mix(jacket, jacket * 0.84, edge(0.455, h));
			sc = mix(sc, skin_c, edge(0.495, h));
		}
		if (kind == 7) {
			float vest = edge(0.35, p.y) * (1.0 - edge(0.79, p.y)) * (1.0 - slv);
			vest *= max(step(0.0, rp.z), edge(0.15, p.x));
			col = mix(col, extra_c, vest);
			col *= 1.0 - 0.28 * front * (1.0 - edge(0.006, abs(p.x - 0.152))) * edge(0.35, p.y) * (1.0 - edge(0.79, p.y));
			col = mix(col, jacket * 0.82, ring * (1.0 - slv) + hem * (1.0 - vest));
		} else if (kind == 8) {
			col = mix(col, jacket * 0.84, ring * (1.0 - slv) + hem);
			// рюкзак и лямки
			float pk = length((rp - vec3(0.0, 0.54, 0.36)) / vec3(0.235, 0.225, 0.15));
			float pack = (1.0 - edge(1.0, pk)) * step(0.24, rp.z);
			vec3 green = extra_c;
			col = mix(col, green, pack);
			float pocket = (1.0 - edge(1.0, length((rp - vec3(0.0, 0.45, 0.44)) / vec3(0.15, 0.10, 0.08)))) * step(0.36, rp.z);
			col = mix(col, green * 0.78, pocket);
			col = mix(col, green * 0.6, pocket * (1.0 - edge(0.006, abs(p.y - 0.50))) );
			// лямки — та же дуга, что finn_strap() в tools/build_hero_body.gd
			vec2 sq = vec2((p.y - 0.56) / 0.382, rp.z / 0.338);
			float strap = max(length(vec2((length(sq) - 1.0) * 0.33, abs(p.x - 0.17))), 0.42 - p.y);
			col = mix(col, green * 0.72, (1.0 - edge(0.036, strap)) * (1.0 - arm) * (1.0 - pack));
		} else if (kind == 9) {
			// чёрная кокетка, кремовый стоячий ворот, молния, чёрные манжеты; на спине — красная спираль в круге
			float yoke = edge(0.70, p.y + 0.04 * smoothstep(0.0, 0.2, rp.z));
			col = mix(col, trim, yoke * (1.0 - slv));
			float clr = 1.0 - edge(0.062, min(length(vec2(length(p.xz) - 0.268, cy - 0.83)), length(vec2(length(p.xz) - 0.258, cy - 0.865))));
			col = mix(col, extra_c, clr * (1.0 - slv));
			col = mix(col, trim, front * (1.0 - edge(0.018, p.x)) * edge(0.33, p.y) * (1.0 - edge(0.80, p.y)));
			col = mix(col, lin(vec3(0.75, 0.75, 0.78)), front * (1.0 - edge(0.004, p.x)) * edge(0.34, p.y) * (1.0 - edge(0.79, p.y)));
			col = mix(col, trim, hem);
			vec2 sw = vec2(rp.x, p.y - 0.53);
			float sr = length(sw);
			float sa = atan(sw.y, sw.x) / 6.2831853 + 0.5;
			float spiral = 1.0 - edge(0.010, abs(fract(sr / 0.034 - sa) - 0.5) * 0.034 * 2.0);
			float disc = step(0.1, rp.z) * (1.0 - edge(0.105, sr));
			col = mix(col, lin(vec3(0.80, 0.26, 0.18)), disc * max(spiral * step(sr, 0.09), 1.0 - edge(0.012, abs(sr - 0.098))));
			sc = mix(trim, jacket, edge(0.30, h));
			sc = mix(sc, trim, edge(0.80, h));
		} else if (kind == 10) {
			float vw = 0.075 * smoothstep(0.68, 0.84, p.y);
			col = mix(col, skin_c, front * (1.0 - edge(vw, p.x)) * edge(0.69, p.y) * (1.0 - slv));
			col = mix(col, jacket * 0.82, front * (1.0 - edge(0.012, abs(p.x - vw - 0.006))) * edge(0.67, p.y) * (1.0 - slv));
			col = mix(col, jacket * 0.84, hem);
			sc = mix(jacket, jacket * 0.84, edge(0.78, h));
		} else {
			col = mix(col, jacket * 0.82, ring * (1.0 - slv) + hem);
		}
		col = mix(col, sc, slv);
	} else {
		// анорак: верх одного цвета, низ другого, карман-кенгуру
		float line = p.y - 0.600 - 0.10 * p.x * smoothstep(0.1, -0.1, rp.z);
		col = mix(col, trim, smoothstep(0.366, 0.370, p.y));
		col = mix(col, jacket, edge(0.0, line));
		col = mix(col, extra_c, edge(-0.012, line) - edge(0.012, line));
		col = mix(col, jacket, edge(0.79, p.y) * (1.0 - slv));
		col = mix(col, extra_c, (edge(0.296, p.y) - edge(0.370, p.y)));
		vec3 sc = mix(jacket, trim, edge(0.36, h));
		sc = mix(sc, extra_c, max(edge(0.34, h) - edge(0.38, h), edge(0.86, h)));
		col = mix(col, sc, slv);
		vec2 fq = vec2(max(p.x - 0.165, 0.0), max(abs(p.y - 0.545) - 0.010, 0.0));
		col = mix(col, jacket, front * (1.0 - edge(0.028, length(fq))));
		col *= 1.0 - 0.6 * front * step(0.665, p.y) * step(p.y, 0.805) * (1.0 - edge(0.006, p.x));
	}
	ALBEDO = col;
	ROUGHNESS = 0.78;
	RIM = 0.3;
	RIM_TINT = 0.6;
}
