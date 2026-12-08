shader_type spatial;
render_mode diffuse_lambert_wrap;
// Одежда героя: границы цветов считаются на каждый пиксель по исходной позе (CUSTOM0), поэтому они ровные.
uniform vec3 jacket_c : source_color = vec3(0.93, 0.42, 0.20);
uniform vec3 trim_c : source_color = vec3(0.78, 0.31, 0.14);
uniform vec3 shoulder = vec3(0.29, 0.72, 0.0);
uniform vec3 hand = vec3(0.692, 0.099, -0.021);
varying vec3 rp;

vec3 lin(vec3 c) { return pow(c, vec3(2.2)); }
float edge(float e, float x) { float w = max(fwidth(x), 0.0004); return smoothstep(e - w, e + w, x); }

void vertex() { rp = CUSTOM0.xyz; }

void fragment() {
	vec3 jacket = jacket_c;
	vec3 trim = trim_c;
	vec3 pants = lin(vec3(0.36, 0.45, 0.66));
	vec3 boot = lin(vec3(0.45, 0.29, 0.20));
	vec3 sole = lin(vec3(0.28, 0.18, 0.13));
	float arm = step(5.0, abs(rp.x));
	vec3 p = vec3(abs(rp.x) - 10.0 * arm, rp.yz);
	vec3 col = mix(pants, trim, edge(0.295, p.y));
	col = mix(col, jacket, edge(0.372, p.y));
	col = mix(col, trim, edge(0.752, p.y));
	col = mix(boot, col, edge(0.150, p.y));
	col = mix(sole, col, edge(0.034, p.y));
	// рукав и манжета
	vec3 ax = hand - shoulder;
	float h = dot(p - shoulder, ax) / dot(ax, ax);
	col = mix(col, mix(jacket, trim, edge(0.895, h)), arm);
	ALBEDO = col;
	ROUGHNESS = 0.78;
	SPECULAR = 0.15;
	RIM = 0.12;
	RIM_TINT = 0.6;
}
