extends Control
## Большое название места при входе: буквы всплывают одна за другой, у каждого места свои цвета и значок.

const FONT := preload("res://assets/fonts/Rubik.ttf")
const SIZE := 112
const TRACK := 5.0              # просвет между буквами
const MID_Y := 205.0            # середина букв от верха экрана
const STEP := 0.055             # через сколько всплывает следующая буква
const RISE := 0.6               # сколько всплывает одна буква
const HOLD := 2.6
const OUT := 1.3
## верх букв, низ букв, цвет тени, снежная шапка (0–1), значок
const LOOK := {
	"Подножие": [Color(1.0, 0.98, 0.82), Color(0.56, 0.85, 0.32), Color(0.06, 0.20, 0.08), 0.0, "leaf"],
	"Снежный лес": [Color(0.72, 0.97, 0.90), Color(0.28, 0.78, 0.70), Color(0.03, 0.16, 0.22), 1.0, "pine"],
	"Царство льда": [Color(0.93, 0.99, 1.0), Color(0.32, 0.68, 1.0), Color(0.04, 0.12, 0.34), 0.0, "ice"],
	"Вершина": [Color(1.0, 0.97, 0.80), Color(1.0, 0.64, 0.24), Color(0.28, 0.11, 0.05), 0.0, "peak"],
}

var text := ""
var look: Array = LOOK["Подножие"]
var t := -1.0                   # < 0 — не показывается
var font: FontVariation
var xs := PackedFloat32Array()
var width := 0.0
var letters: Control            # сами буквы (с переливом), остальное рисует этот узел
var mat: ShaderMaterial

func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	font = FontVariation.new()
	font.base_font = FONT
	font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 800}
	letters = Control.new()
	letters.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	letters.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
uniform vec4 top : source_color;
uniform vec4 low : source_color;
uniform float y0;
uniform float y1;
uniform float snow;
uniform float glint = -1000.0;
varying vec2 p;
void vertex() { p = VERTEX; }
void fragment() {
	float k = clamp((p.y - y0) / (y1 - y0), 0.0, 1.0);
	vec3 c = mix(top.rgb, low.rgb, smoothstep(0.0, 1.0, k));
	// снег лежит сверху неровной шапкой
	float edge = 0.41 + sin(p.x * 0.085) * 0.055 + sin(p.x * 0.19 + 1.7) * 0.04;
	float cap = 1.0 - smoothstep(edge - 0.015, edge + 0.015, k);
	float under = (1.0 - smoothstep(edge, edge + 0.12, k)) * (1.0 - cap);
	c = mix(c, c * 0.74, under * snow);
	c = mix(c, mix(vec3(1.0), vec3(0.86, 0.93, 1.0), smoothstep(edge - 0.2, edge, k)), cap * snow);
	// блик пробегает по буквам
	float g = exp(-pow((p.x + p.y * 0.45 - glint) / 34.0, 2.0));
	c = mix(c, vec3(1.0), g * 0.75);
	COLOR = vec4(c, texture(TEXTURE, UV).a * COLOR.a);
}"""
	mat.shader = sh
	letters.material = mat
	letters.draw.connect(_draw_letters)
	add_child(letters)

func play(s: String) -> void:
	text = s
	look = LOOK.get(s, LOOK["Подножие"])
	xs.clear()
	width = 0.0
	for i in s.length():
		xs.append(width)
		width += font.get_string_size(s[i], HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE).x + TRACK
	width -= TRACK
	mat.set_shader_parameter("top", look[0])
	mat.set_shader_parameter("low", look[1])
	mat.set_shader_parameter("snow", look[3])
	t = 0.0
	visible = true

func _in_time() -> float:
	return STEP * text.length() + RISE

func _process(delta: float) -> void:
	if t < 0.0:
		return
	t += delta
	var end := _in_time() + HOLD
	modulate.a = 1.0 - smoothstep(end, end + OUT, t)
	if t > end + OUT:
		t = -1.0
		visible = false
		return
	var g := (t - _in_time() + 0.2) / 1.1
	mat.set_shader_parameter("glint", size.x * 0.5 + lerpf(-0.5, 0.5, g) * (width + 400.0))
	queue_redraw()
	letters.queue_redraw()

## Насколько всплыла буква: [непрозрачность, сдвиг вниз].
func _pop(i: int) -> Vector2:
	var q := clampf((t - STEP * i) / RISE, 0.0, 1.0)
	var e := 1.0 - pow(1.0 - q, 3.0)
	return Vector2(smoothstep(0.0, 0.6, q), (1.0 - e) * 34.0 - sin(q * PI) * 5.0)

func _base() -> float:
	return MID_Y + font.get_ascent(SIZE) * 0.36

func _draw_letters() -> void:
	var b := _base()
	mat.set_shader_parameter("y0", b - SIZE * 0.72)
	mat.set_shader_parameter("y1", b + SIZE * 0.06)
	for i in text.length():
		var q := _pop(i)
		letters.draw_string(font, Vector2(size.x * 0.5 - width * 0.5 + xs[i], b + q.y), text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, Color(1, 1, 1, q.x))

func _draw() -> void:
	var b := _base()
	var mid := size.x * 0.5
	# мягкая тень и толщина букв снизу
	for pass_i in 5:
		for i in text.length():
			var q := _pop(i)
			var at := Vector2(mid - width * 0.5 + xs[i], b + q.y)
			if pass_i < 3:
				draw_string_outline(font, at + Vector2(0, 7), text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, 8 + (2 - pass_i) * 12, Color(look[2], 0.14 * q.x))
			else:
				draw_string(font, at + Vector2(0, 7 - (pass_i - 3) * 3.5), text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, Color((look[1] as Color).lerp(look[2], 0.62), q.x))
	# черта со значком под названием
	var e := smoothstep(0.35, 1.25, t)
	if e <= 0.0:
		return
	var c := Vector2(mid, b + 62.0)
	var far := minf(width * 0.42, 330.0) * e
	for s in [-1.0, 1.0]:
		for o in [Vector2(0, 2), Vector2.ZERO]:
			var col: Color = Color(look[2], 0.35) if o != Vector2.ZERO else Color(1, 1, 1, 0.95)
			var x0: float = c.x + s * 42.0
			var x1: float = c.x + s * (42.0 + far)
			# сужается к краю
			draw_colored_polygon(PackedVector2Array([Vector2(x0, c.y - 2.8) + o, Vector2(x1, c.y) + o, Vector2(x0, c.y + 2.8) + o]), Color(col, col.a * e))
			draw_circle(Vector2(x0, c.y) + o, 4.5, Color(col, col.a * e), true, -1.0, true)
	_icon(c + Vector2(0, 2.5), Color(look[2], 0.4 * e))
	_icon(c, Color(1, 1, 1, e))

func _shape(c: Vector2, pts: Array, col: Color) -> void:
	var p := PackedVector2Array()
	for q: Vector2 in pts:
		p.append(c + q)
	draw_colored_polygon(p, col)
	p.append(p[0])
	draw_polyline(p, col, 2.5, true)      # мягкие края

func _icon(c: Vector2, col: Color) -> void:
	match look[4]:
		"pine":
			_shape(c, [Vector2(0, -23), Vector2(10, -8), Vector2(5, -8), Vector2(14, 4), Vector2(7, 4), Vector2(18, 16), Vector2(-18, 16), Vector2(-7, 4), Vector2(-14, 4), Vector2(-5, -8), Vector2(-10, -8)], col)
			_shape(c, [Vector2(-3, 17), Vector2(3, 17), Vector2(3, 23), Vector2(-3, 23)], col)
		"ice":
			_shape(c, [Vector2(0, -23), Vector2(8, -9), Vector2(6, 17), Vector2(-6, 17), Vector2(-8, -9)], col)
			_shape(c, [Vector2(16, -9), Vector2(21, 0), Vector2(16, 17), Vector2(10, 17), Vector2(11, 0)], col)
			_shape(c, [Vector2(-17, -4), Vector2(-11, 3), Vector2(-10, 17), Vector2(-16, 17), Vector2(-21, 5)], col)
		"peak":
			_shape(c, [Vector2(-25, 17), Vector2(-4, -20), Vector2(3, -10), Vector2(8, -15), Vector2(26, 17)], col)
		_:
			for s in [-1.0, 1.0]:
				var p := []
				for i in 13:
					var a := PI * i / 12.0
					p.append(Vector2(s * (1.0 - cos(a)) * 11.0, 9.0 - (1.0 - cos(a)) * 8.0 - sin(a) * 11.0))
				for i in range(11, 0, -1):
					var a := PI * i / 12.0
					p.append(Vector2(s * (1.0 - cos(a)) * 11.0, 9.0 - (1.0 - cos(a)) * 8.0 + sin(a) * 6.0))
				_shape(c, p, col)
			draw_line(c + Vector2(0, 8), c + Vector2(0, 19), col, 4.0, true)
