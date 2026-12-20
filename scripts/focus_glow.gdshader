shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
// Слабая подсветка того, что возьмёт E (только у себя): тёплый отсвет по краю вещи. Обводка — focus_line (next_pass).
uniform vec3 tint : source_color = vec3(1.0, 0.76, 0.36);
uniform float base = 0.045;    // чуть светлее вся вещь
uniform float rim = 0.22;      // ярче по краю
void fragment() {
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2);
	ALBEDO = tint * (base + rim * f);
}
