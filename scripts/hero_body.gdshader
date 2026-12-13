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
	if (kind == 6 || kind == 7) pants = lin(vec3(0.50, 0.33, 0.19));   // коричневые брюки
	if (kind == 11) pants = trim;                                     // комбинезон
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
		// пальто учёного: длинное, спереди вырез с кофтой, светлые отвороты, кармашек с ручкой
		col = mix(col, jacket, step(0.20, p.y) * (1.0 - arm));
		float v = 0.03 + 0.12 * smoothstep(0.50, 0.82, p.y);
		float op = front * (1.0 - edge(v, p.x)) * edge(0.50, p.y);
		float ring = 1.0 - edge(0.030, length(vec2(length(p.xz) - 0.262, cy - 0.825)));
		col = mix(col, extra_c, max(op, ring) * (1.0 - slv));
		float lap = front * (1.0 - edge(0.024, abs(p.x - v - 0.028))) * edge(0.50, p.y) * (1.0 - edge(0.83, p.y));
		col = mix(col, trim, lap * (1.0 - ring));
		vec2 pk = vec2(rp.x - 0.21, p.y - 0.62);
		float pocket = front * step(abs(pk.x), 0.05) * step(abs(pk.y), 0.045) * (1.0 - step(abs(pk.x), 0.044) * step(pk.y, 0.039) * step(-0.039, pk.y));
		col = mix(col, trim * 0.8, pocket);
		col = mix(col, lin(vec3(0.25, 0.42, 0.78)), front * step(abs(rp.x - 0.235), 0.006) * step(0.62, p.y) * step(p.y, 0.69));
		col = mix(col, mix(jacket, trim, edge(0.90, h) * 0.5), arm);
	} else if (kind == 7 || kind == 9) {
		// рубашка с галстуком (7) и футболка (9): короткий рукав, дальше голая рука
		float waist = kind == 7 ? 0.43 : 0.30;
		col = mix(col, jacket, edge(waist, p.y));
		float ring = 1.0 - edge(0.024, length(vec2(length(p.xz) - 0.262, cy - 0.828)));
		col = mix(col, kind == 7 ? jacket * 0.92 : trim, ring * (1.0 - slv));
		if (kind == 7) {
			col = mix(col, lin(vec3(0.16, 0.13, 0.12)), edge(0.405, p.y) - edge(0.44, p.y));     // ремень
			col = mix(col, lin(vec3(0.85, 0.80, 0.70)), front * (edge(0.405, p.y) - edge(0.44, p.y)) * (1.0 - edge(0.035, p.x)));   // пряжка
			float w = mix(0.008, 0.046, smoothstep(0.47, 0.53, p.y)) * (1.0 - 0.55 * smoothstep(0.56, 0.76, p.y));
			w = p.y > 0.765 ? 0.028 : w;
			float tie = front * (1.0 - edge(w, p.x)) * step(0.47, p.y) * step(p.y, 0.81);
			col = mix(col, extra_c, tie);
		}
		vec3 sc = mix(jacket, kind == 7 ? jacket * 0.9 : trim, edge(0.47, h));
		sc = mix(sc, skin_c, edge(0.51, h));
		col = mix(col, sc, slv);
	} else if (kind == 8) {
		// оранжевая парка: длинная, молния, капюшон с меховой опушкой
		float bell = edge(0.335, length(p.xz)) * step(0.19, p.y);
		col = mix(col, jacket, max(bell, smoothstep(0.30, 0.32, p.y) * (1.0 - arm)));
		col = mix(col, trim, bell * (1.0 - edge(0.262, p.y)) * (1.0 - arm));
		col = mix(col, jacket, edge(0.79, p.y) * (1.0 - arm));
		col = mix(col, trim * 0.7, front * (1.0 - edge(0.007, p.x)) * step(0.26, p.y) * step(p.y, 0.80));
		float hood = step(length((p - vec3(0.0, 0.765, 0.285)) / vec3(0.24, 0.14, 0.14)), 1.0);
		col = mix(col, jacket * 0.88, hood * (1.0 - slv));
		float fur = 1.0 - edge(0.072, length(vec2(length(p.xz) - 0.265, cy - 0.842)));
		col = mix(col, extra_c, fur * (1.0 - slv));
		float curl = sin(rp.x * 90.0) * sin(rp.y * 90.0 + 0.7) * sin(rp.z * 90.0 + 1.4);
		col *= 1.0 - 0.12 * fur * smoothstep(0.1, -0.5, curl) * (1.0 - slv);
		col = mix(col, mix(jacket, trim, edge(0.86, h)), arm);
	} else if (kind == 10) {
		// свитер с чёрным зигзагом
		col = mix(col, jacket, smoothstep(0.375, 0.385, p.y));
		float ang = atan(rp.x, rp.z) / 6.2831853;
		float tri = abs(fract(ang * 9.0) - 0.5) * 2.0;
		float zig = 1.0 - edge(0.024, abs(p.y - (0.555 + 0.055 * tri)));
		col = mix(col, trim, zig * (1.0 - slv));
		float clr = 1.0 - edge(0.060, min(length(vec2(length(p.xz) - 0.270, cy - 0.815)), length(vec2(length(p.xz) - 0.256, cy - 0.856))));
		col = mix(col, jacket, slv);
		float rib = 0.5 + 0.5 * sin(atan(rp.x, rp.z) * 34.0);
		float ribs = max(clr, 1.0 - smoothstep(0.375, 0.385, p.y)) * (1.0 - slv) * step(0.295, p.y);
		col *= 1.0 - 0.16 * rib * ribs;
	} else if (kind == 11) {
		// комбинезон на лямках поверх рубашки
		col = mix(col, jacket, edge(0.30, p.y));
		float denim = 1.0 - edge(0.47, p.y);
		denim = max(denim, front * (1.0 - edge(0.16, p.x)) * (1.0 - edge(0.69, p.y)));
		float strap = (1.0 - edge(0.030, abs(p.x - 0.135))) * step(0.46, p.y) * (1.0 - arm);
		denim = max(denim, strap * (1.0 - slv));
		col = mix(col, trim, denim * (1.0 - arm));
		vec2 pk = vec2(p.x, p.y - 0.56);
		float pocket = front * step(abs(pk.x), 0.08) * step(abs(pk.y), 0.05) * (1.0 - step(abs(pk.x), 0.073) * step(abs(pk.y), 0.043));
		col = mix(col, trim * 0.7, pocket);
		col = mix(col, jacket, arm);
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
