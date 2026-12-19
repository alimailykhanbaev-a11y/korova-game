shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Светлячок: мягкая точка, всегда повёрнута к камере, сама летает и мигает.

uniform float amount = 1.0;
uniform float fogk = 0.0;      // в тумане светлячки мягче и больше (ореол)
varying float blink;
varying vec3 tint;
varying float nearf;

void vertex() {
	vec4 r = INSTANCE_CUSTOM;
	float t = TIME;
	vec3 o = MODEL_MATRIX[3].xyz;
	o.x += sin(t * (0.25 + r.x * 0.3) + r.y * 40.0) * 1.3 + sin(t * 1.1 + r.z * 30.0) * 0.25;
	o.y += sin(t * (0.35 + r.z * 0.3) + r.x * 50.0) * 0.5 + sin(t * 1.7 + r.y * 20.0) * 0.12;
	o.z += cos(t * (0.25 + r.w * 0.3) + r.z * 40.0) * 1.3 + cos(t * 1.3 + r.x * 30.0) * 0.25;
	blink = 0.25 + 0.75 * smoothstep(-0.3, 0.8, sin(t * (0.8 + r.w * 0.9) + r.x * 60.0));
	tint = mix(vec3(1.0, 0.62, 0.12), vec3(0.75, 0.95, 0.2), r.y);
	vec4 v = VIEW_MATRIX * vec4(o, 1.0);
	// вдали не даём точке стать мельче пикселя
	float size = (0.3 + r.z * 0.14) * max(1.0, -v.z / 26.0) * (1.0 + 0.2 * fogk);
	v.xy += VERTEX.xy * size;
	nearf = mix(1.0, smoothstep(1.0, 3.5, -v.z), fogk);   // в тумане ближе 3 м гаснут
	POSITION = PROJECTION_MATRIX * v;
}

void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float halo = pow(clamp(1.0 - d, 0.0, 1.0), mix(2.5, 1.8, fogk)) * (1.0 - 0.45 * fogk);
	float core = smoothstep(0.26, 0.1, d);
	ALBEDO = (tint * halo * 0.9 + mix(tint, vec3(1.0), 0.2) * core * 2.4) * blink * amount * nearf;
}
