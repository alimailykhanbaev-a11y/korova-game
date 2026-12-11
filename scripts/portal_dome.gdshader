shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
// Лёгкая линза света над кругом: видна только по краю, по ней бегут тонкие линии.
uniform vec3 col : source_color = vec3(0.6, 0.3, 1.0);
instance uniform float fade = 0.0;
varying vec3 lpos;
void vertex() { lpos = VERTEX; }
void fragment() {
	float fr = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.2);
	float lines = smoothstep(0.9, 1.0, sin(lpos.y * 14.0 - TIME * 1.6) * 0.5 + 0.5);
	ALBEDO = col + vec3(0.3, 0.2, 0.3) * lines;
	ALPHA = clamp(fr * 0.5 + lines * 0.05 + 0.03, 0.0, 0.6) * fade;
}
