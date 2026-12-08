shader_type spatial;
render_mode cull_disabled;
// Деревья, кусты и камни Снежного леса: обычная модель, а на всём, что смотрит вверх, лежит снег.
// Хвоя снизу тёмно-зелёная, сверху засыпана.

uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float cut = 0.0;        // > 0 — листва: прозрачное отсекаем
uniform float amount = 0.5;     // сколько снега
uniform float vcol = 0.0;

varying vec3 wn;
varying vec3 wp;

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x), mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x), mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 t = texture(tex, UV) * tint;
	t.rgb *= mix(vec3(1.0), COLOR.rgb, vcol);
	float nz = vnoise(wp * 0.9) - 0.5;
	float up = normalize(wn).y;
	float k = smoothstep(1.0 - amount - 0.3, 1.0 - amount + 0.3, up + nz * 0.7);
	if (cut > 0.0) {
		// снизу видна хвоя, сверху и сбоку — снег
		float above = normalize(CAMERA_POSITION_WORLD - wp).y;
		k *= mix(0.18, 1.0, smoothstep(-0.45, 0.2, above));
	}
	ALBEDO = mix(t.rgb * vec3(0.85, 0.95, 0.95) * (0.85 + nz * 0.5), vec3(0.86, 0.91, 0.98), k * 0.9);
	ROUGHNESS = mix(1.0, 0.75, k);
	SPECULAR = 0.2;
	if (cut > 0.0) {
		ALPHA = t.a;
		ALPHA_SCISSOR_THRESHOLD = cut;
	}
}
