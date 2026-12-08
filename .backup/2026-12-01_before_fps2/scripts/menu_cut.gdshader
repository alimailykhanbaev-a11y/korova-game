shader_type canvas_item;
// Заголовок, будто вырезан ножницами из коровьей шкуры: неровный край, бурые пятна, тень.
// Вешается на CanvasGroup: пятна ложатся только на белые буквы.

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float rough = 7.0;        // насколько криво вырезано
uniform float k = 1.0;            // масштаб интерфейса
uniform vec4 spot : source_color = vec4(0.30, 0.17, 0.10, 1.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 px = FRAGCOORD.xy / k;
	// раз в четверть секунды край чуть меняется — как рисованный мультик
	float st = floor(TIME * 3.0) * 7.3;
	vec2 o = vec2(vn(px * 0.035 + 3.0), vn(px * 0.035 + 40.0)) - 0.5;
	vec2 o2 = vec2(vn(px * 0.11 + st), vn(px * 0.11 + 90.0 + st)) - 0.5;
	vec2 uv = SCREEN_UV + (o * rough + o2 * rough * 0.22) * k * SCREEN_PIXEL_SIZE;
	vec4 c = textureLod(screen_texture, uv, 0.0);
	if (c.a > 0.0001) {
		c.rgb /= c.a;
	}
	float white = smoothstep(0.75, 0.9, c.b);
	float n = vn(px * 0.0135 + 21.3) * 0.75 + vn(px * 0.04 + 12.0) * 0.25;
	c.rgb = mix(c.rgb, spot.rgb, smoothstep(0.655, 0.67, n) * white);
	c.rgb *= 0.95 + 0.08 * vn(px * 0.6);
	// светлая кромка сверху и мягкая тень снизу
	float up = textureLod(screen_texture, uv - vec2(0.0, -3.0) * k * SCREEN_PIXEL_SIZE, 0.0).a;
	c.rgb *= mix(0.78, 1.0, smoothstep(0.2, 0.8, up));
	float sh = 0.0;
	for (int i = 0; i < 8; i++) {
		float a = float(i) * 0.7854;
		sh += textureLod(screen_texture, uv - (vec2(3.0, 9.0) + vec2(cos(a), sin(a)) * 5.0) * k * SCREEN_PIXEL_SIZE, 0.0).a;
	}
	sh *= 0.125 * 0.42;
	COLOR = vec4(mix(vec3(0.07, 0.05, 0.05), c.rgb, c.a), c.a + sh * (1.0 - c.a));
}
