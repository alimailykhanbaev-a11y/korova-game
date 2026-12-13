extends Control
## Выбор внешности в лобби: карточка с вкладками «Кожа, Куртка, Глаза, Рот, Голова».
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
const TABS := ["Кожа", "Куртка", "Глаза", "Рот", "Голова"]
const CARD := Vector2(580, 600)

var tab := 0
var on := [0, 0, 0, 0, 0]
var hot := -1                  # под мышью: номер, 100 — «Готово», 200+ — вкладка
var grow := []
var _bold: FontVariation

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	_bold = FontVariation.new()
	_bold.base_font = FONT
	_bold.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 700}
	for i in 24:
		grow.append(0.0)

func count(t := -1) -> int:
	return [Outfit.SKINS, Outfit.JACKETS, Outfit.EYES, Outfit.MOUTHS, Outfit.HATS][tab if t < 0 else t].size()

func title() -> String:
	var l: Array = [Outfit.SKINS, Outfit.JACKETS, Outfit.EYES, Outfit.MOUTHS, Outfit.HATS][tab]
	return l[on[tab]][0] if tab < 2 else l[on[tab]]

## Сколько плиток в ряду: чем больше вариантов, тем мельче плитки (всё влезает без прокрутки).
func cols() -> int:
	var n := count()
	return 4 if n <= 12 else 6

func tile() -> Vector2:
	var n := count()
	if tab == 1:
		return Vector2(154, 140) if n <= 6 else Vector2(116, 96)
	return Vector2(116, 116) if n <= 8 else (Vector2(80, 80) if n <= 18 else Vector2(72, 72))

## Во сколько раз уменьшить рисунок на плитке.
func shrink() -> float:
	return tile().y / (140.0 if tab == 1 else 116.0)

func k() -> float:
	return minf(size.y / 900.0, size.x / 1200.0)

func card() -> Rect2:
	return Rect2(Vector2(size.x / k() - CARD.x - 60.0, (size.y / k() - CARD.y) * 0.5), CARD)

func spot(i: int) -> Vector2:
	var t := tile() + Vector2(14, 14)
	var rows := (count() + cols() - 1) / cols()
	return card().position + Vector2(CARD.x * 0.5 + (i % cols() - (cols() - 1) * 0.5) * t.x, 262.0 + (i / cols() - (rows - 1) * 0.5) * t.y + (14.0 if tab == 1 and rows < 3 else 0.0))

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
		var sc := shrink()
		draw_set_transform(m * k() * (1.0 - sc), 0.0, Vector2.ONE * k() * sc)
		match tab:
			0:
				draw_circle(m, 37.0, INK, true, -1.0, true)
				draw_circle(m, 33.0, Outfit.SKINS[i][1], true, -1.0, true)
			1: _jacket(i, m)
			2: _eyes(i, m)
			3: _mouth(i, m)
			4: _hat(i, m)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * k())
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
		if i >= 8:
			_eye_new(i, p, side)
			continue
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

func _shape(c: Vector2, pts: PackedVector2Array, col: Color) -> void:
	var v := PackedVector2Array()
	for q in pts:
		v.append(c + q)
	draw_colored_polygon(v, col)

func _star(c: Vector2, r1: float, r2: float, col: Color) -> void:
	var p := PackedVector2Array()
	for j in 10:
		var a := -PI * 0.5 + TAU * j / 10.0
		p.append(Vector2(cos(a), sin(a)) * (r1 if j % 2 == 0 else r2))
	_shape(c, p, col)

func _heart(c: Vector2, r: float, col: Color) -> void:
	var p := PackedVector2Array()
	for j in 32:
		var t := TAU * j / 32.0
		p.append(Vector2(16.0 * pow(sin(t), 3.0), -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t))) * r / 16.0)
	_shape(c, p, col)

## Новые глаза (8 и дальше).
func _eye_new(i: int, p: Vector2, side: float) -> void:
	var white := Color(0.97, 0.95, 0.92)
	match i:
		8:
			draw_circle(p, 17.0, white, true, -1.0, true)
			_star(p, 12.0, 5.5, INK)
		9:
			draw_circle(p, 17.0, white, true, -1.0, true)
			_heart(p + Vector2(0, 1), 11.0, Color(0.88, 0.16, 0.26))
		10:
			draw_circle(p, 17.0, white, true, -1.0, true)
			var pts := PackedVector2Array()
			for j in 40:
				var f := j / 39.0
				pts.append(p + Vector2.from_angle(f * TAU * 2.2 * side) * f * 14.0)
			draw_polyline(pts, INK, 2.6, true)
		11:
			for d in [Vector2(9, 9), Vector2(9, -9)]:
				draw_line(p - d, p + d, INK, 6.0, true)
		12:
			draw_circle(p, 20.0, white, true, -1.0, true)
			draw_circle(p + Vector2(0, 2), 14.0, Color(0.30, 0.56, 0.88), true, -1.0, true)
			draw_circle(p + Vector2(0, 2), 7.0, INK, true, -1.0, true)
			draw_circle(p + Vector2(5, -5), 4.5, white, true, -1.0, true)
		13:
			draw_circle(p, 16.0, white, true, -1.0, true)
			draw_circle(p, 8.0, INK, true, -1.0, true)
			draw_line(p + Vector2(-17.0 * side, -27), p + Vector2(10.0 * side, -18), INK, 6.0, true)
		14:
			draw_circle(p, 17.0, Color(0.40, 0.95, 0.90), true, -1.0, true)
			draw_circle(p, 11.0, Color(0.80, 1.0, 0.98), true, -1.0, true)
		15:
			draw_circle(p, 17.0, Color(0.15, 0.16, 0.24), true, -1.0, true)
			for d in [Vector2(6, 6), Vector2(6, -6)]:
				draw_line(p - d, p + d, Color(0.95, 0.90, 0.80), 3.0, true)

## Голова с тем, что на ней.
func _hat(i: int, m: Vector2) -> void:
	var f := m + Vector2(0, 16)
	_box(Rect2(f - Vector2(40, 30), Vector2(80, 60)), INK, 28)
	_box(Rect2(f - Vector2(37, 27), Vector2(74, 54)), _skin(), 25)
	for side: float in [-1.0, 1.0]:
		draw_circle(f + Vector2(16.0 * side, 2), 7.0, Color(0.97, 0.95, 0.92), true, -1.0, true)
		draw_circle(f + Vector2(16.0 * side, 2), 3.5, INK, true, -1.0, true)
	var top := f.y - 27.0
	var line := func(a: Vector2, b: Vector2, w: float, col: Color) -> void: draw_line(a, b, col, w, true)
	match i:
		1:
			for x in [-34.0, -22.0, -10.0, 2.0, 14.0, 26.0]:
				_shape(Vector2(m.x + x + 4.0, top + 6.0), PackedVector2Array([Vector2(-8, 0), Vector2(8, 0), Vector2(x * 0.3, -22.0 - absf(x) * 0.15)]), Color(0.68, 0.83, 0.93))
			_box(Rect2(m.x - 36, top - 2, 72, 10), Color(0.68, 0.83, 0.93), 5)
		2:
			draw_circle(Vector2(m.x, top + 8), 34.0, Color(0.80, 0.24, 0.26), true, -1.0, true)
			_box(Rect2(m.x - 38, top + 2, 76, 14), Color(0.94, 0.88, 0.76), 7)
			draw_circle(Vector2(m.x, top - 28), 9.0, Color(0.94, 0.88, 0.76), true, -1.0, true)
		3:
			_shape(Vector2(m.x, top), PackedVector2Array([Vector2(-26, 4), Vector2(26, 4), Vector2(20, -34), Vector2(-20, -34)]), Color(0.56, 0.60, 0.65))
			line.call(Vector2(m.x - 27, top + 2), Vector2(m.x + 27, top + 2), 5.0, Color(0.42, 0.45, 0.50))
		4:
			_box(Rect2(m.x - 20, top - 40, 40, 42), Color(0.17, 0.15, 0.21), 4)
			_box(Rect2(m.x - 20, top - 8, 40, 8), Color(0.74, 0.20, 0.24), 2)
			_box(Rect2(m.x - 34, top - 1, 68, 6), Color(0.17, 0.15, 0.21), 3)
		5:
			_shape(Vector2(m.x, top), PackedVector2Array([Vector2(-24, 2), Vector2(24, 2), Vector2(6, -44), Vector2(-2, -44)]), Color(0.24, 0.27, 0.60))
			_box(Rect2(m.x - 38, top - 1, 76, 6), Color(0.24, 0.27, 0.60), 3)
			_star(Vector2(m.x - 6, top - 14), 5.0, 2.2, Color(0.96, 0.78, 0.26))
			_star(Vector2(m.x + 8, top - 26), 4.0, 1.8, Color(0.96, 0.78, 0.26))
		6:
			_shape(Vector2(m.x, top + 2), PackedVector2Array([Vector2(-22, 0), Vector2(22, 0), Vector2(24, -26), Vector2(12, -12), Vector2(0, -30), Vector2(-12, -12), Vector2(-24, -26)]), Color(0.96, 0.76, 0.24))
			draw_circle(Vector2(m.x, top - 6), 4.0, Color(0.85, 0.16, 0.24), true, -1.0, true)
		7:
			draw_circle(Vector2(m.x, top + 8), 33.0, Color(0.88, 0.30, 0.26), true, -1.0, true)
			_box(Rect2(m.x - 38, top + 4, 76, 10), Color(0.98, 0.80, 0.28), 5)
			line.call(Vector2(m.x, top - 24), Vector2(m.x, top - 34), 3.0, INK)
			line.call(Vector2(m.x - 22, top - 36), Vector2(m.x + 22, top - 32), 5.0, Color(0.26, 0.52, 0.82))
		8:
			_box(Rect2(m.x - 36, top - 2, 72, 12), Color(0.80, 0.50, 0.22), 6)
			draw_arc(Vector2(m.x - 2, top - 14), 12.0, PI * 0.5, PI * 2.2, 20, Color(0.80, 0.50, 0.22), 10.0, true)
		9:
			draw_circle(Vector2(m.x, top + 8), 34.0, Color(0.36, 0.25, 0.20), true, -1.0, true)
			_box(Rect2(m.x - 40, top + 2, 80, 16), Color(0.55, 0.36, 0.22), 8)
			for side: float in [-1.0, 1.0]:
				_box(Rect2(m.x + side * 40 - 8, top + 10, 16, 34), Color(0.55, 0.36, 0.22), 8)
		10:
			_box(Rect2(m.x - 20, top - 26, 40, 28), Color(0.62, 0.40, 0.22), 10)
			draw_arc(Vector2(m.x, top - 18), 46.0, PI * 0.25, PI * 0.75, 20, Color(0.62, 0.40, 0.22), 8.0, true)
			_box(Rect2(m.x - 20, top - 6, 40, 6), Color(0.30, 0.20, 0.14), 2)
		11:
			draw_arc(Vector2(m.x, top - 18), 22.0, 0.0, TAU, 32, Color(1.0, 0.86, 0.40), 5.0, true)
		12:
			for q in [Vector2(-34, 14), Vector2(-30, -4), Vector2(-16, -14), Vector2(0, -18), Vector2(16, -14), Vector2(30, -4), Vector2(34, 14)]:
				draw_circle(Vector2(m.x, top) + q, 14.0, Color(0.26, 0.17, 0.13), true, -1.0, true)
		13:
			for x in [-12.0, 0.0, 12.0]:
				_shape(Vector2(m.x + x, top + 4), PackedVector2Array([Vector2(-6, 0), Vector2(6, 0), Vector2(0, -24)]), Color(0.36, 0.78, 0.38))
		14:
			draw_circle(Vector2(m.x, top + 8), 33.0, Color(0.20, 0.32, 0.62), true, -1.0, true)
			_box(Rect2(m.x - 22, top - 22, 44, 30), Color(0.96, 0.96, 0.93), 12)
			_shape(Vector2(m.x, top - 4), PackedVector2Array([Vector2(-10, 4), Vector2(10, 4), Vector2(0, -14)]), Color(0.20, 0.32, 0.62))
			_box(Rect2(m.x - 30, top + 4, 60, 8), Color(0.20, 0.32, 0.62), 4)
		15:
			for side: float in [-1.0, 1.0]:
				draw_circle(Vector2(m.x + 30.0 * side, top - 6), 9.0, Color(0.97, 0.97, 0.95), true, -1.0, true)
			draw_arc(f, 36.0, PI + 0.1, TAU - 0.1, 24, Color(0.97, 0.97, 0.95), 14.0, true)
			for side: float in [-1.0, 1.0]:
				_box(Rect2(m.x + 37.0 * side - 7, f.y - 14, 14, 40), Color(0.97, 0.97, 0.95), 7)
		16:
			for x in [-30.0, -18.0, -6.0, 6.0, 18.0, 30.0]:
				_shape(Vector2(m.x + x, top + 6), PackedVector2Array([Vector2(-8, 0), Vector2(8, 0), Vector2(x * 0.4, -26)]), Color(0.98, 0.82, 0.30))
			_box(Rect2(m.x - 38, top + 2, 76, 10), Color(0.18, 0.22, 0.42), 4)
			_box(Rect2(m.x - 12, top + 1, 24, 12), Color(0.78, 0.80, 0.84), 3)
		17:
			for q in [Vector2(-32, 12), Vector2(-26, -4), Vector2(-12, -10), Vector2(4, -11), Vector2(20, -8), Vector2(32, 2), Vector2(36, 16)]:
				draw_circle(Vector2(m.x, top) + q, 11.0, Color(0.46, 0.32, 0.18), true, -1.0, true)
		18:
			for x in [-28.0, -17.0, -6.0, 6.0, 17.0, 28.0]:
				_shape(Vector2(m.x + x, top + 6), PackedVector2Array([Vector2(-7, 0), Vector2(7, 0), Vector2(0, -18)]), _skin())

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
	var low := 50.0 if i in [1, 6] else 42.0
	var wide := 38.0 if i in [1, 6] else 31.0
	# рукава и тело: сначала тёмный контур, потом цвет
	for pass_i in 2:
		var g := 3.0 if pass_i == 0 else 0.0
		for s: float in [-1.0, 1.0]:
			draw_line(m + Vector2(26 * s, -26), m + Vector2(50 * s, 24), INK if pass_i == 0 else a, 24.0 + g * 2.0, true)
			draw_circle(m + Vector2(50 * s, 24), 12.0 + g, INK if pass_i == 0 else a, true, -1.0, true)
	for s: float in [-1.0, 1.0]:
		var cu: Color = [b, b, e, b, a, e, a, _skin(), _skin(), b, a, _skin()][i]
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
		6:
			# халат: распахнут, внутри голубая кофта, ниже брюки; отвороты
			_poly(m, [Vector2(-13, -40), Vector2(13, -40), Vector2(10, 42), Vector2(-10, 42)], e)
			_box(Rect2(m + Vector2(-10, 20), Vector2(20, 22)), Color(0.50, 0.33, 0.19), 2)
			for sx: float in [-1.0, 1.0]:
				_poly(m, [Vector2(13 * sx, -40), Vector2(24 * sx, -38), Vector2(13 * sx, -4)], b)
				draw_line(m + Vector2(12 * sx, -40), m + Vector2(11 * sx, 42), INK, 2.0, true)
			_box(Rect2(m + Vector2(16, -22), Vector2(11, 10)), b, 2)
			draw_line(m + Vector2(20, -26), m + Vector2(20, -16), Color(0.20, 0.36, 0.72), 2.5, true)
		7:
			for sx: float in [-1.0, 1.0]:
				_poly(m, [Vector2(14 * sx, -38), Vector2(28 * sx, -38), Vector2(32 * sx, 20), Vector2(14 * sx, 20)], e)
			_box(Rect2(m + Vector2(-31, 22), Vector2(62, 20)), b, 6)
		8:
			_box(Rect2(m + Vector2(-31, 22), Vector2(62, 20)), b, 6)
			draw_arc(m + Vector2(0, -42), 13.0, 0.2, PI - 0.2, 16, a.darkened(0.15), 4.0, true)
			for sx: float in [-1.0, 1.0]:
				draw_line(m + Vector2(18 * sx, -40), m + Vector2(16 * sx, 14), e.darkened(0.2), 7.0, true)
		9:
			_poly(m, [Vector2(-28, -42), Vector2(28, -42), Vector2(32, -14), Vector2(-32, -14)], b)
			draw_line(m + Vector2(0, -40), m + Vector2(0, 40), b, 3.0, true)
			_box(Rect2(m + Vector2(-20, -54), Vector2(40, 16)), e, 8)
		10:
			_poly(m, [Vector2(-13, -40), Vector2(13, -40), Vector2(0, -16)], _skin())
			_box(Rect2(m + Vector2(-31, 22), Vector2(62, 20)), b, 6)
		11:
			_box(Rect2(m + Vector2(-31, 22), Vector2(62, 20)), b, 6)
			draw_arc(m + Vector2(0, -42), 13.0, 0.2, PI - 0.2, 16, a.darkened(0.2), 4.0, true)
