shader_type spatial;
render_mode cull_disabled;
// Лёгкий глянцевый лёд пещеры и глыбы у корабля: без чтения экрана, дёшево.
// alpha = 1 — сплошной (стены), меньше — прозрачные глыбы. Яркость слоёв — от шума.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float alpha = 0.7;
uniform vec3 deep : source_color = vec3(0.50, 0.68, 0.80);
uniform vec3 shallow : source_color = vec3(0.88, 0.96, 1.0);
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float n1 = texture(noise_tex, wpos.xz * 0.05 + wpos.y * 0.03).r;
	float n2 = texture(noise_tex, wpos.zy * 0.16 + wpos.x * 0.02).r;
	float fr = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	vec3 c = mix(deep, shallow, smoothstep(0.25, 0.8, n1 * 0.6 + n2 * 0.5));
	c = mix(c, shallow, fr * 0.6);
	ALBEDO = c;
	ROUGHNESS = 0.05 + n2 * 0.06;
	SPECULAR = 0.9;
	METALLIC = 0.0;
	EMISSION = deep * (0.12 + n2 * 0.1) + shallow * fr * 0.12;
	ALPHA = mix(alpha, 1.0, fr);
}
