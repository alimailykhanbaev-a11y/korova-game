shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_opaque, shadows_disabled;
// Стекло кабины: прозрачное, светлее по краю, голубой отблеск бежит по куполу.
uniform vec3 tint : source_color = vec3(0.62, 0.5, 1.0);
varying vec3 lpos;
void vertex() { lpos = VERTEX; }
void fragment() {
	float fr = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.0);
	float glint = smoothstep(0.85, 1.0, sin((lpos.x + lpos.z) * 2.2 - TIME * 0.9));
	ALBEDO = tint;
	ROUGHNESS = 0.04;
	SPECULAR = 1.0;
	EMISSION = tint * (0.10 + fr * 0.45 + glint * 0.35);
	ALPHA = clamp(0.16 + fr * 0.55 + glint * 0.2, 0.0, 0.85);
}
