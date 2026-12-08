shader_type spatial;
render_mode diffuse_lambert_wrap;
// Одежда героя: границы цветов считаются на каждый пиксель по исходной позе (CUSTOM0), поэтому они ровные.
uniform vec3 jacket_c : source_color = vec3(0.93, 0.42, 0.20);
uniform vec3 trim_c : source_color = vec3(0.78, 0.31, 0.14);
uniform vec3 shoulder = vec3(0.32, 0.74, 0.0);
uniform vec3 hand = vec3(0.623, 0.27, -0.016);
uniform vec3 zip_c : source_color = vec3(0.98, 0.86, 0.60);
uniform vec3 shirt_c : source_color = vec3(0.95, 0.89, 0.76);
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
	// молния: светлая планка, над бегунком расходится кантом по краям ворота; внутри свитер
	float front = step(rp.z, -0.02) * smoothstep(0.298, 0.302, p.y) * step(p.y, 0.90) * (1.0 - arm);
	float o = 0.125 * pow(clamp((p.y - 0.685) / 0.18, 0.0, 1.3), 0.8) - p.x;
	float up = smoothstep(0.684, 0.686, p.y);
	col = mix(col, zip_c, front * (1.0 - up) * (1.0 - edge(0.020, p.x)));
	col = mix(col, zip_c, front * up * edge(-0.026, o));
	col = mix(col, shirt_c, front * up * edge(-0.006, o));
	col *= 1.0 - 0.28 * front * up * (1.0 - smoothstep(0.0, 0.03, o)) * step(-0.004, o);   // тень под краем ворота
	// шов посередине планки
	col *= 1.0 - 0.45 * front * (1.0 - up) * (1.0 - edge(0.0035, p.x));
	ALBEDO = col;
	ROUGHNESS = 0.78;
	RIM = 0.3;
	RIM_TINT = 0.6;
}
