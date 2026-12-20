shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_front, shadows_disabled, fog_disabled;
// Тонкая светлая обводка вещи под прицелом — снаружи её обычной тёмной обводки (та ~0.005–0.01 в единицах модели).
// Толщина светлой полоски — около пикселя-двух на любом расстоянии.
// 20.12.2026: обводка прозрачная (ALPHA) — прозрачное не отбрасывает тень. Раньше она была непрозрачной и попадала
// в проход теней: там «камера» — это солнце, расстояние огромное, оболочка раздувалась на метры и бросала
// большую тёмную тень вокруг вещи. Расстояние ещё и ограничено.
uniform vec3 ink : source_color = vec3(1.0, 0.83, 0.42);   // тёплая кремово-жёлтая: белая терялась на яркой траве
uniform float pad = 0.010;     // в единицах модели: чтобы вылезти из-за тёмной обводки
uniform float width = 0.0065;  // доля расстояния до камеры
void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float d = min(length(wp - CAMERA_POSITION_WORLD), 12.0);
	float s = max(length(MODEL_MATRIX[0].xyz), 0.001);
	VERTEX += NORMAL * (pad + width * d / s);
}
void fragment() {
	ALBEDO = ink;
	ALPHA = 0.9;
}
