extends Control
## Большое название места при входе: буквы всплывают одна за другой, все белые, у каждого места свой значок.

const FONT := preload("res://assets/fonts/PlaypenSans.ttf")
const SIZE := 124
const TRACK := 7.0              # просвет между буквами
const MID_Y := 205.0            # середина букв от верха экрана
const STEP := 0.055             # через сколько всплывает следующая буква
const RISE := 0.6               # сколько всплывает одна буква
const HOLD := 2.6
const OUT := 1.3
const SHADE := Color(0.10, 0.13, 0.24)      # тень и толщина букв
const ICONS := {"Подножие": "leaf", "Снежный лес": "pine", "Царство льда": "ice", "Вершина": "peak"}

var text := ""
var icon := "leaf"
var t := -1.0                   # < 0 — не показывается
var font: FontVariation
var xs := PackedFloat32Array()
var width := 0.0

func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	font = FontVariation.new()
	font.base_font = FONT
	font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 800}
	font.variation_embolden = 0.7     # ещё толще

func play(s: String) -> void:
	text = s
	icon = ICONS.get(s, "leaf")
	xs.clear()
	width = 0.0
	for i in s.length():
		xs.append(width)
		width += font.get_string_size(s[i], HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE).x + TRACK
	width -= TRACK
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
	queue_redraw()

## Насколько всплыла буква: [непрозрачность, сдвиг вниз].
func _pop(i: int) -> Vector2:
	var q := clampf((t - STEP * i) / RISE, 0.0, 1.0)
	var e := 1.0 - pow(1.0 - q, 3.0)
	return Vector2(smoothstep(0.0, 0.6, q), (1.0 - e) * 34.0 - sin(q * PI) * 5.0)

func _base() -> float:
	return MID_Y + font.get_ascent(SIZE) * 0.36

func _draw() -> void:
	var b := _base()
	var mid := size.x * 0.5
	# мягкая тень и толщина букв снизу
	for pass_i in 6:
		# 0–2 — тень, 3–4 — толщина, 5 — белые буквы
		for i in text.length():
			var q := _pop(i)
			var at := Vector2(mid - width * 0.5 + xs[i], b + q.y)
			if pass_i < 3:
				draw_string_outline(font, at + Vector2(0, 7), text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, 8 + (2 - pass_i) * 12, Color(SHADE, 0.14 * q.x))
			elif pass_i < 5:
				draw_string(font, at + Vector2(0, 7 - (pass_i - 3) * 3.5), text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, Color(SHADE, q.x))
			else:
				draw_string(font, at, text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, Color(1, 1, 1, q.x))
	# черта со значком под названием
	var e := smoothstep(0.35, 1.25, t)
	if e <= 0.0:
		return
	var c := Vector2(mid, b + 62.0)
	var far := minf(width * 0.42, 330.0) * e
	for s in [-1.0, 1.0]:
		for o in [Vector2(0, 2), Vector2.ZERO]:
			var col: Color = Color(SHADE, 0.35) if o != Vector2.ZERO else Color(1, 1, 1, 0.95)
			var x0: float = c.x + s * 42.0
			var x1: float = c.x + s * (42.0 + far)
			# сужается к краю
			draw_colored_polygon(PackedVector2Array([Vector2(x0, c.y - 2.8) + o, Vector2(x1, c.y) + o, Vector2(x0, c.y + 2.8) + o]), Color(col, col.a * e))
			draw_circle(Vector2(x0, c.y) + o, 4.5, Color(col, col.a * e), true, -1.0, true)
	_icon(c + Vector2(0, 2.5), Color(SHADE, 0.4 * e))
	_icon(c, Color(1, 1, 1, e))

func _shape(c: Vector2, pts: Array, col: Color) -> void:
	var p := PackedVector2Array()
	for q: Vector2 in pts:
		p.append(c + q)
	draw_colored_polygon(p, col)
	p.append(p[0])
	draw_polyline(p, col, 2.5, true)      # мягкие края

func _icon(c: Vector2, col: Color) -> void:
	match icon:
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
