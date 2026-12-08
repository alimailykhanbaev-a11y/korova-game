shader_type canvas_item;
// Лист плотной бумаги с неровно обрезанным краем (окна меню и кнопка «Назад»).

uniform vec2 size = vec2(300.0, 70.0);   // вместе с полями
uniform float pad = 30.0;
uniform float radius = 18.0;
uniform float rough = 9.0;
uniform vec4 col : source_color = vec4(0.97, 0.92, 0.81, 1.0);
uniform vec4 hot : source_color = vec4(1.0, 0.75, 0.3, 1.0);
uniform float hover = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float box(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

float shape(vec2 p) {
	float n = vn(p * 0.022 + 7.0) * 0.75 + vn(p * 0.09) * 0.25;
	return box(p, size * 0.5 - pad, radius) + n * rough;
}

void fragment() {
	vec2 p = (UV - 0.5) * size;
	float d = shape(p);
	float ins = 1.0 - smoothstep(-0.7, 0.7, d);
	vec3 c = mix(col.rgb, hot.rgb, hover);
	c *= 0.96 + 0.05 * vn(p * 0.5) + 0.03 * vn(p * 0.05);
	c *= mix(0.86, 1.0, smoothstep(0.0, -3.5, shape(p + vec2(0.0, 2.0))));
	float sh = 0.4 * pow(clamp(1.0 - shape(p - vec2(2.0, 8.0)) / (pad - 10.0), 0.0, 1.0), 2.0);
	COLOR = vec4(mix(vec3(0.07, 0.05, 0.04), c, ins), mix(sh, 1.0, ins) * COLOR.a);
}
