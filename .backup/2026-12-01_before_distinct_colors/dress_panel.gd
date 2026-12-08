extends Control
## Выбор внешности в лобби: карточка с кружками цветов. Мышь, стрелки; Enter, E или Esc — готово.

signal picked(i: int)
signal done
signal turn(dx: float)         # тянут мышью мимо карточки — повернуть героя

const Outfit := preload("res://scripts/outfit.gd")
const FONT := preload("res://assets/fonts/Rubik.ttf")
const INK := Color(0.23, 0.13, 0.08)
const PAGE := Color(0.97, 0.92, 0.81)
const SUN := Color(1.0, 0.72, 0.26)
const COLS := 5
const R := 31.0
const STEP := 84.0
const CARD := Vector2(500, 420)

var on := 0
var hot := -1                  # под мышью: номер цвета или 100 — «Готово»
var grow := []
var _bold: FontVariation

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	_bold = FontVariation.new()
	_bold.base_font = FONT
	_bold.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 700}
	for i in Outfit.SKINS.size():
		grow.append(0.0)

func k() -> float:
	return minf(size.y / 900.0, size.x / 1200.0)

func card() -> Rect2:
	return Rect2(Vector2(size.x / k() - CARD.x - 90.0, (900.0 - CARD.y) * 0.5 if size.y / k() < 901.0 else (size.y / k() - CARD.y) * 0.5), CARD)

func spot(i: int) -> Vector2:
	var c := card()
	return c.position + Vector2(CARD.x * 0.5 + (i % COLS - (COLS - 1) * 0.5) * STEP, 138.0 + (i / COLS) * STEP)

func ok_rect() -> Rect2:
	var c := card()
	return Rect2(c.position + Vector2(CARD.x * 0.5 - 110, CARD.y - 92), Vector2(220, 60))

func under(at: Vector2) -> int:
	at /= k()
	for i in Outfit.SKINS.size():
		if at.distance_to(spot(i)) < R + 7.0:
			return i
	return 100 if ok_rect().has_point(at) else -1

func pick(i: int) -> void:
	on = posmod(i, Outfit.SKINS.size())
	picked.emit(on)

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		hot = under(e.position)
		mouse_default_cursor_shape = CURSOR_POINTING_HAND if hot >= 0 else CURSOR_ARROW
		if e.button_mask & MOUSE_BUTTON_MASK_LEFT and not card().has_point(e.position / k()):
			turn.emit(e.relative.x)
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		var h := under(e.position)
		if h == 100:
			done.emit()
		elif h >= 0:
			pick(h)
	accept_event()

func key(e: InputEventKey) -> void:
	match e.physical_keycode:
		KEY_LEFT, KEY_A: pick(on - 1)
		KEY_RIGHT, KEY_D: pick(on + 1)
		KEY_UP, KEY_W, KEY_DOWN, KEY_S: pick(on + COLS)
		KEY_E, KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER:
			if not e.echo:
				done.emit()

func _process(d: float) -> void:
	if not visible:
		return
	for i in grow.size():
		var want := 1.0 if i == on else (0.5 if i == hot else 0.0)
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
	_text("Цвет кожи", c.position + Vector2(CARD.x * 0.5, 58), 38, INK)
	for i in Outfit.SKINS.size():
		var p := spot(i)
		var r: float = R + grow[i] * 5.0
		if i == on:
			draw_circle(p, r + 9.0, SUN, true, -1.0, true)
		draw_circle(p, r + 4.0, INK, true, -1.0, true)
		draw_circle(p, r, Outfit.SKINS[i][1], true, -1.0, true)
	_text(Outfit.SKINS[on][0], c.position + Vector2(CARD.x * 0.5, 284), 26, Color(INK, 0.8))
	var b := ok_rect()
	_box(b.grow(4), INK, 24)
	_box(b, SUN.lightened(0.25) if hot == 100 else SUN, 20)
	_text("Готово", b.get_center(), 28, INK)
