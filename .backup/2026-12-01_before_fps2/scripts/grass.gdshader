shader_type spatial;
render_mode cull_disabled;
// Пучки травы: качаются на ветру, плавно исчезают вдали. Цвет — от земли под ними.

uniform float wind = 0.12;
uniform float fade_start = 65.0;
uniform float fade_end = 90.0;
varying float hfac;
varying vec3 inst_col;

void vertex() {
	hfac = UV.y;
	inst_col = pow(COLOR.rgb, vec3(2.2));
	vec3 wp = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float t = TIME;
	float w = sin(t * 1.7 + wp.x * 0.31 + wp.z * 0.23) + 0.45 * sin(t * 3.3 + wp.x * 0.9 - wp.z * 0.6);
	float bend = hfac * hfac;
	VERTEX.x += w * wind * bend;
	VERTEX.z += w * wind * 0.5 * bend;
	float d = length(wp - CAMERA_POSITION_WORLD);
	VERTEX *= 1.0 - smoothstep(fade_start, fade_end, d);
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	ALBEDO = inst_col * mix(0.55, 1.2, hfac);
	ROUGHNESS = 0.9;
	SPECULAR = 0.15;
	BACKLIGHT = vec3(0.25, 0.35, 0.1) * hfac;
}
