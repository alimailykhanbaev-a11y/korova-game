shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
// Море облаков под вершиной: крупный мягкий слой, кремовый свет и розовая тень, плывёт медленно.

uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform vec3 cream : source_color = vec3(0.95, 0.93, 0.92);
uniform vec3 pink : source_color = vec3(0.85, 0.76, 0.81);
uniform float scale = 1100.0;
uniform float speed = 0.004;
uniform float cover = 0.46;
uniform float alpha_k = 0.9;
uniform vec2 sun_off = vec2(0.012, 0.006);
uniform float seed_off = 0.0;

varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float fbm(vec2 uv) {
	return texture(noise, uv).r * 0.78 + texture(noise, uv * 2.6 + 0.31).r * 0.22;
}

void fragment() {
	vec2 uv = wp.xz / scale + vec2(TIME * speed, TIME * speed * 0.45) + seed_off;
	float n = fbm(uv);
	float n2 = fbm(uv + sun_off);
	float a = smoothstep(cover, cover + 0.3, n);
	// сторона от солнца темнее: розовая тень в ложбинах, кремовый верх
	float lit = clamp(0.62 + (n2 - n) * 3.5 + (n - cover) * 0.9, 0.0, 1.0);
	vec3 col = mix(pink, cream, lit);
	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	v.xyz /= v.w;
	float fade = clamp((VERTEX.z - v.z) / 45.0, 0.0, 1.0);
	float nearf = smoothstep(25.0, 140.0, length(VERTEX));
	ALBEDO = col;
	ALPHA = a * alpha_k * fade * nearf;
}
