extends Node3D
## Отсчёт прямо на жаровне: бирка над ручкой, повёрнутая к камере этого игрока.
## Видна, только пока жаровня горит; вокруг числа тает огненная полоска.

const FONT := preload("res://assets/fonts/Rubik.ttf")
const W := 0.21
const H := 0.12
const FADE_FROM := 10.0        # дальше бирка тает
const FADE_TO := 14.0
const LOW := 10.0              # последние секунды: красная и пульсирует

var brazier: Node3D
var label: Label3D
var mat: ShaderMaterial
var full := 1.0                # сколько было, когда подкинули (полная полоска)
var alpha := 0.0
var t := 0.0

func setup(b: Node3D) -> void:
	brazier = b
	top_level = true
	process_priority = 100      # после камеры
	visible = false
	var plate := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(W, H)
	plate.mesh = q
	plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, fog_disabled, depth_draw_never, shadows_disabled;
uniform vec2 box = vec2(0.21, 0.12);
uniform float left = 1.0;
uniform float alpha = 1.0;
uniform vec3 fire : source_color = vec3(1.0, 0.6, 0.2);
void fragment() {
	vec2 p = (UV - 0.5) * box;
	p.y = -p.y;
	vec2 b = box * 0.5 - 0.004;
	float r = b.y;
	vec2 d = abs(p) - b + r;
	float sd = length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - r;
	float aa = max(fwidth(sd), 0.0004);
	float plate = 1.0 - smoothstep(-aa, aa, sd);
	// полоска по краю: путь по «таблетке» от верха по часовой стрелке
	float sx = b.x - r;
	float arc = PI * r;
	float total = 4.0 * sx + 2.0 * arc;
	float s;
	if (abs(p.x) <= sx) {
		s = p.y > 0.0 ? p.x : 2.0 * sx + arc - p.x;
	} else if (p.x > 0.0) {
		s = sx + atan(p.x - sx, p.y) * r;
	} else {
		s = 3.0 * sx + arc + (PI - atan(-p.x - sx, p.y)) * r;
	}
	s = fract(s / total);
	float ring = 1.0 - smoothstep(0.0035 - aa, 0.0035 + aa, abs(sd + 0.009));
	float on = 1.0 - smoothstep(left - 0.004, left + 0.004, s);
	vec3 bg = mix(vec3(0.030, 0.016, 0.012), vec3(0.085, 0.035, 0.018), UV.y);
	ALBEDO = mix(mix(bg, vec3(0.16, 0.10, 0.08), ring * 0.6), fire, ring * on);
	ALPHA = plate * mix(0.95, 1.0, ring * on) * alpha;
}"""
	mat = ShaderMaterial.new()
	mat.shader = sh
	mat.render_priority = 5     # поверх огня и дыма
	mat.set_shader_parameter("box", Vector2(W, H))
	plate.material_override = mat
	add_child(plate)
	var f := FontVariation.new()
	f.base_font = FONT
	var ts := TextServerManager.get_primary_interface()
	f.variation_opentype = {ts.name_to_tag("wght"): 600}
	f.opentype_features = {ts.name_to_tag("tnum"): 1}     # цифры одной ширины — число не дрожит
	label = Label3D.new()
	label.font = f
	label.font_size = 96
	label.outline_size = 0
	label.shaded = false
	label.double_sided = false
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	label.render_priority = 6
	label.position = Vector3(0, 0, 0.002)
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(label)

func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	t += delta
	var left: float = brazier.time_left()
	if brazier.ember:
		left = 9999.0          # уголёк: горит без конца
	var at: Vector3 = brazier.basket.global_position
	var to := cam.global_position - at
	var d := to.length()
	var want := 0.0
	if brazier.lit and brazier.holder == null:
		full = 1.0 if brazier.ember else maxf(full, left)
		want = 1.0 - smoothstep(FADE_FROM, FADE_TO, d)
	alpha = move_toward(alpha, want, delta * 4.0)
	visible = alpha > 0.01 and d > 0.4
	if not brazier.lit:
		full = 1.0
	if not visible:
		return
	# издалека бирка чуть крупнее, чтобы число читалось
	var k := clampf(d / 2.6, 1.0, 2.2)
	var low := left < LOW
	if low:
		k *= 1.0 + 0.05 * sin(t * 7.0)
	# над самой ручкой: не тонет в земле и не закрывает огонь
	global_position = at + to / d * 0.03 + Vector3(0, 0.03 + H * 0.5 * k, 0)
	global_basis = cam.global_basis      # ровно к экрану, без перекоса у краёв
	scale = Vector3.ONE * k
	if brazier.lit:
		var s := int(ceil(left))
		label.text = "∞" if brazier.ember else "%d:%02d" % [s / 60, s % 60]
		label.pixel_size = 0.00066 if s < 600 or brazier.ember else 0.00054     # длинное число — мельче
	var hot := Color(1.0, 0.3, 0.2) if low else Color(1.0, 0.62, 0.2)
	mat.set_shader_parameter("left", 1.0 if brazier.ember else clampf(left / full, 0.0, 1.0))
	mat.set_shader_parameter("alpha", alpha)
	mat.set_shader_parameter("fire", hot)
	label.modulate = Color(Color(1.0, 0.36, 0.24) if low else Color(1.0, 0.92, 0.76), alpha)
