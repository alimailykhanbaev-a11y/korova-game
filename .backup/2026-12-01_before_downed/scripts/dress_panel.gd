extends Control
## Выбор внешности в лобби: карточка с вкладками «Кожа, Куртка, Глаза, Рот».
## Мышь или стрелки; Tab / Q — вкладка; Enter, E или Esc — готово.

signal picked(tab: int, i: int)
signal tabbed(tab: int)
signal done
signal turn(dx: float)         # тянут мышью мимо карточки — повернуть героя

const Outfit := preload("res://scripts/outfit.gd")
const Head := preload("res://scripts/hero_head.gd")
const FONT := preload("res://assets/fonts/Rubik.ttf")
const INK := Color(0.23, 0.13, 0.08)
const PAGE := Color(0.97, 0.92, 0.81)
const TILE := Color(0.91, 0.84, 0.70)
const SUN := Color(1.0, 0.72, 0.26)
const TABS := ["Кожа", "Куртка", "Глаза", "Рот"]
const CARD := Vector2(580, 600)

var tab := 0
var on := [0, 0, 0, 0]
var hot := -1                  # под мышью: номер, 100 — «Готово», 200+ — вкладка
var grow := []
var _bold: FontVariation

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	_bold = FontVariation.new()
	_bold.base_font = FONT
	_bold.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 700}
	for i in 12:
		grow.append(0.0)

func count(t := -1) -> int:
	return [Outfit.SKINS, Outfit.JACKETS, Outfit.EYES, Outfit.MOUTHS][tab if t < 0 else t].size()

func title() -> String:
	var l: Array = [Outfit.SKINS, Outfit.JACKETS, Outfit.EYES, Outfit.MOUTHS][tab]
	return l[on[tab]][0] if tab < 2 else l[on[tab]]

func cols() -> int:
	return 3 if tab == 1 else 4

func tile() -> Vector2:
	return Vector2(154, 140) if tab == 1 else Vector2(116, 116)

func k() -> float:
	return minf(size.y / 900.0, size.x / 1200.0)

func card() -> Rect2:
	return Rect2(Vector2(size.x / k() - CARD.x - 60.0, (size.y / k() - CARD.y) * 0.5), CARD)

func spot(i: int) -> Vector2:
	var t := tile() + Vector2(14, 14)
	return card().position + Vector2(CARD.x * 0.5 + (i % cols() - (cols() - 1) * 0.5) * t.x, 258.0 + (i / cols() - 0.5) * t.y + (14.0 if tab == 1 else 0.0))

func rect(i: int) -> Rect2:
	return Rect2(spot(i) - tile() * 0.5, tile())

func tab_rect(i: int) -> Rect2:
	var w := (CARD.x - 56.0) / TABS.size()
	return Rect2(card().position + Vector2(28 + w * i + 4, 24), Vector2(w - 8, 56))

func ok_rect() -> Rect2:
	var c := card()
	return Rect2(c.position + Vector2(CARD.x * 0.5 - 120, CARD.y - 92), Vector2(240, 62))

func under(at: Vector2) -> int:
	at /= k()
	for i in TABS.size():
		if tab_rect(i).has_point(at):
			return 200 + i
	for i in count():
		if rect(i).has_point(at):
			return i
	return 100 if ok_rect().has_point(at) else -1

func pick(i: int) -> void:
	on[tab] = posmod(i, count())
	picked.emit(tab, on[tab])

func set_tab(i: int) -> void:
	tab = posmod(i, TABS.size())
	hot = -1
	tabbed.emit(tab)

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		hot = under(e.position)
		mouse_default_cursor_shape = CURSOR_POINTING_HAND if hot >= 0 else CURSOR_ARROW
		if e.button_mask & MOUSE_BUTTON_MASK_LEFT and not card().has_point(e.position / k()):
			turn.emit(e.relative.x)
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		var h := under(e.position)
		if h >= 200:
			set_tab(h - 200)
		elif h == 100:
			done.emit()
		elif h >= 0:
			pick(h)
	accept_event()

func key(e: InputEventKey) -> void:
	match e.physical_keycode:
		KEY_LEFT, KEY_A: pick(on[tab] - 1)
		KEY_RIGHT, KEY_D: pick(on[tab] + 1)
		KEY_UP, KEY_W, KEY_DOWN, KEY_S: pick(on[tab] + cols())
		KEY_TAB: set_tab(tab + (-1 if e.shift_pressed else 1))
		KEY_Q: set_tab(tab - 1)
		KEY_E, KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER:
			if not e.echo:
				done.emit()

func _process(d: float) -> void:
	if not visible:
		return
	for i in grow.size():
		var want := 1.0 if i == on[tab] else (0.5 if i == hot else 0.0)
		grow[i] = lerpf(grow[i], want, 1.0 - exp(-16.0 * d))
	queue_redraw()

func _box(r: Rect2, col: Color, rad: float) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(int(rad))
	sb.corner_detail = 12
	draw_style_box(sb, r)

func _text(s: String, mid: Vector2, px: int, col: Color) -> void:
	var w := _bold.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	draw_string(_bold, mid + Vector2(-w * 0.5, px * 0.36), s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)

func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * k())
	var c := card()
	_box(Rect2(c.position + Vector2(7, 9), c.size), Color(INK, 0.55), 30)
	_box(c.grow(4), INK, 32)
	_box(c, PAGE, 28)
	for i in TABS.size():
		var r := tab_rect(i)
		if i == tab:
			_box(r.grow(3), INK, 19)
			_box(r, SUN, 16)
		elif hot == 200 + i:
			_box(r, Color(INK, 0.10), 16)
		_text(TABS[i], r.get_center(), 24, INK if i == tab else Color(INK, 0.65))
	for i in count():
		var r := rect(i).grow(grow[i] * 3.0)
		if i == on[tab]:
			_box(r.grow(8), SUN, 28)
		_box(r.grow(3), INK if i == on[tab] else Color(INK, 0.55), 23)
		_box(r, TILE, 20)
		var m := r.get_center()
		match tab:
			0:
				draw_circle(m, 37.0, INK, true, -1.0, true)
				draw_circle(m, 33.0, Outfit.SKINS[i][1], true, -1.0, true)
			1: _jacket(i, m)
			2: _eyes(i, m)
			3: _mouth(i, m)
	_text(title(), c.position + Vector2(CARD.x * 0.5, 456), 27, Color(INK, 0.85))
	var b := ok_rect()
	_box(b.grow(4), INK, 24)
	_box(b, SUN.lightened(0.25) if hot == 100 else SUN, 20)
	_text("Готово", b.get_center(), 28, INK)

# ---------- картинки на плитках ----------
func _skin() -> Color:
	return Outfit.SKINS[on[0]][1]

func _face(m: Vector2) -> void:
	_box(Rect2(m - Vector2(49, 41), Vector2(98, 82)), INK, 36)
	_box(Rect2(m - Vector2(46, 38), Vector2(92, 76)), _skin(), 33)

func _eyes(i: int, m: Vector2) -> void:
	_face(m)
	var white := Color(0.97, 0.95, 0.92)
	for side: float in [-1.0, 1.0]:
		var p := m + Vector2(22.0 * side, 0)
		var r: float = [17.0, 0.0, 17.0, 17.0, 17.0, 21.0 if side > 0.0 else 13.0, 0.0, 17.0][i]
		if i == 1:
			draw_circle(p, 9.0, INK, true, -1.0, true)
			continue
		if i == 6:
			draw_arc(p + Vector2(0, 6), 13.0, PI + 0.25, TAU - 0.25, 24, INK, 6.0, true)
			continue
		draw_circle(p, r, white, true, -1.0, true)
		if i == 7:
			_box(Rect2(p - Vector2(4.5, 12.5), Vector2(9, 25)), INK, 4.5)
		else:
			draw_circle(p, r * (0.64 if i == 4 else 0.5), INK, true, -1.0, true)
		if i == 4:
			draw_circle(p + Vector2(4, -5), 4.0, white, true, -1.0, true)
		if i == 2 or i == 3:
			var tilt: float = 0.0 if i == 2 else 0.36 * side
			var pts := PackedVector2Array()
			for j in 25:
				pts.append(p + Vector2.from_angle(PI + PI * j / 24.0 - tilt) * (r + 2.0))
			draw_colored_polygon(pts, _skin())
			var dir := Vector2.from_angle(-tilt) * (r + 1.0)
			draw_line(p - dir, p + dir, INK, 4.0, true)

func _mouth(i: int, m: Vector2) -> void:
	_face(m)
	var light: bool = _skin().get_luminance() < 0.25
	draw_texture_rect(Head._mouth_tex("smile", light, i), Rect2(m - Vector2(64, 60), Vector2(128, 128)), false)

func _poly(m: Vector2, pts: Array, col: Color) -> void:
	var v := PackedVector2Array()
	for q: Vector2 in pts:
		v.append(m + q)
	draw_colored_polygon(v, col)

func _jacket(i: int, m: Vector2) -> void:
	var j: Array = Outfit.JACKETS[i]
	var a: Color = j[2]
	var b: Color = j[3]
	var e: Color = j[4]
	var low := 50.0 if i == 1 else 42.0
	var wide := 38.0 if i == 1 else 31.0
	# рукава и тело: сначала тёмный контур, потом цвет
	for pass_i in 2:
		var g := 3.0 if pass_i == 0 else 0.0
		for s: float in [-1.0, 1.0]:
			draw_line(m + Vector2(26 * s, -26), m + Vector2(50 * s, 24), INK if pass_i == 0 else a, 24.0 + g * 2.0, true)
			draw_circle(m + Vector2(50 * s, 24), 12.0 + g, INK if pass_i == 0 else a, true, -1.0, true)
	for s: float in [-1.0, 1.0]:
		var cu: Color = [b, b, e, b, a, e][i]
		draw_line(m + Vector2(47 * s, 18), m + Vector2(52 * s, 29), cu, 24.0, true)
	for g: float in [3.0, 0.0]:
		_poly(m, [Vector2(-27 - g, -40 - g), Vector2(27 + g, -40 - g), Vector2(32 + g, -4), Vector2(wide + g, low + g), Vector2(-wide - g, low + g), Vector2(-32 - g, -4)], INK if g > 0.0 else a)
	match i:
		0:
			for y in [-18.0, 4.0, 26.0]:
				draw_line(m + Vector2(-31, y), m + Vector2(31, y), b, 4.0, true)
			draw_line(m + Vector2(0, -34), m + Vector2(0, 42), INK, 3.0, true)
			_box(Rect2(m + Vector2(-24, -50), Vector2(48, 16)), b, 8)
		1:
			draw_line(m + Vector2(9, -34), m + Vector2(9, 48), b, 3.0, true)
			for y in [-20.0, 0.0, 20.0, 38.0]:
				draw_circle(m + Vector2(0, y), 5.0, e, true, -1.0, true)
			_box(Rect2(m + Vector2(-28, -54), Vector2(56, 20)), b, 10)
		2:
			_box(Rect2(m + Vector2(-33, 31), Vector2(66, 14)), e, 7)
			_box(Rect2(m + Vector2(-6, -38), Vector2(12, 76)), e, 6)
			for y in [-18.0, 2.0, 22.0]:
				_box(Rect2(m + Vector2(-11, y - 3), Vector2(22, 7)), Color(0.66, 0.46, 0.27), 3)
			for x in [-24.0, -8.0, 8.0, 24.0]:
				draw_circle(m + Vector2(x, -43), 12.0, e, true, -1.0, true)
		3:
			for x in [-22.0, -7.0, 8.0, 23.0]:
				_poly(m, [Vector2(x - 8, 14), Vector2(x, -6), Vector2(x + 8, 14)], e)
			draw_line(m + Vector2(-30, 21), m + Vector2(30, 21), b, 4.0, true)
			draw_line(m + Vector2(-29, -16), m + Vector2(29, -16), b, 4.0, true)
			_box(Rect2(m + Vector2(-25, -54), Vector2(50, 21)), b, 10)
		4:
			for q in [[Vector2(-17, -18), 12.0], [Vector2(15, 12), 15.0], [Vector2(-15, 28), 9.0], [Vector2(20, -24), 6.0], [Vector2(49, 2), 8.0], [Vector2(-46, 8), 7.0]]:
				draw_circle(m + q[0], q[1], b, true, -1.0, true)
			_box(Rect2(m + Vector2(-24, -48), Vector2(48, 12)), e, 6)
			draw_circle(m + Vector2(0, -28), 9.0, INK, true, -1.0, true)
			draw_circle(m + Vector2(0, -28), 7.0, Color(0.80, 0.60, 0.24), true, -1.0, true)
		5:
			_poly(m, [Vector2(-32, -4), Vector2(32, -4), Vector2(31, 42), Vector2(-31, 42)], b)
			draw_line(m + Vector2(-32, -4), m + Vector2(32, -4), e, 5.0, true)
			_box(Rect2(m + Vector2(-19, 10), Vector2(38, 20)), b.lightened(0.15), 6)
			_box(Rect2(m + Vector2(-21, 7), Vector2(42, 9)), a, 4)
			draw_line(m + Vector2(0, -36), m + Vector2(0, -8), INK, 3.0, true)
			_box(Rect2(m + Vector2(-28, -54), Vector2(56, 20)), a.darkened(0.15), 10)
