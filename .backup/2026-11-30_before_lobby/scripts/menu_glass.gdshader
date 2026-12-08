shader_type canvas_item;
// Пластина меню: матовое стекло (размытый фон) или сплошной цвет, мягкая тень, тонкая светлая кромка.

uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform vec2 size = vec2(300.0, 70.0);   // вместе с полями
uniform float pad = 30.0;
uniform float radius = 30.0;
uniform vec4 top : source_color = vec4(1.0);
uniform vec4 bottom : source_color = vec4(1.0);
uniform vec4 hot : source_color = vec4(1.0);
uniform float hover = 0.0;
uniform float shadow = 0.28;
uniform float rim = 0.35;

float box(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	vec2 p = (UV - 0.5) * size;
	vec2 b = size * 0.5 - pad;
	float d = box(p, b, radius);
	float ins = 1.0 - smoothstep(-0.7, 0.7, d);
	float y = clamp(p.y / (2.0 * b.y) + 0.5, 0.0, 1.0);
	vec4 tint = mix(mix(top, bottom, y), hot, hover);
	vec3 bg = vec3(0.0);
	for (int i = 0; i < 9; i++) {
		vec2 o = vec2(float(i % 3) - 1.0, float(i / 3) - 1.0) * SCREEN_PIXEL_SIZE * 9.0;
		bg += textureLod(screen, SCREEN_UV + o, 3.5).rgb;
	}
	bg /= 9.0;
	vec3 col = mix(bg, tint.rgb, tint.a);
	float edge = smoothstep(-2.2, -0.6, d) * ins;
	col += edge * rim * mix(1.0, 0.25, y);
	float ds = box(p - vec2(0.0, 7.0), b, radius);
	float sh = shadow * pow(clamp(1.0 - ds / (pad - 8.0), 0.0, 1.0), 2.0);
	COLOR = vec4(mix(vec3(0.02, 0.05, 0.08), col, ins), mix(sh, 1.0, ins) * COLOR.a);
}
