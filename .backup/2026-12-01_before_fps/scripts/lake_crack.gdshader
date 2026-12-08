shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
// Свежие трещины на льду озера: UV.x — сколько метров от места, где треснуло; растут от него наружу.

uniform sampler2D hole_tex : repeat_disable, filter_linear;
uniform bool has_holes = false;
uniform vec2 hole_min = vec2(0.0);
uniform float hole_size = 1.0;
instance uniform float grow = 10.0;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (UV.x > grow || (has_holes && texture(hole_tex, (wpos.xz - hole_min) / hole_size).r > 0.5)) {
		discard;
	}
	ALBEDO = COLOR.rgb;
	ALPHA = COLOR.a;
	ROUGHNESS = 0.6;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}
