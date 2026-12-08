shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;
// Зеркало: картинка с отражённой камеры без повторной цветокоррекции (её сделает общий экран).
uniform sampler2D pic : filter_linear, repeat_disable;
uniform vec4 rect = vec4(0.0, 0.0, 1.0, 1.0);   // какой кусок зеркала снят: середина и размер
uniform vec2 full = vec2(1.0, 1.0);
varying vec2 at;
void vertex() { at = VERTEX.xy; }
void fragment() {
	vec2 uv = vec2(0.5 - (at.x - rect.x) / rect.z, 0.5 - (at.y - rect.y) / rect.w);
	vec3 c = texture(pic, uv).rgb;
	// скошенный край стекла
	vec2 e = full * 0.5 - abs(at);
	float rim = 1.0 - smoothstep(0.018, 0.024, min(e.x, e.y));
	ALBEDO = c * vec3(0.975, 0.99, 1.0) + rim * 0.035;
}
