extends Control
## Колесо эмоций: держишь R — круг с шестью жестами, мышь выбирает, отпустил — герой делает жест.
## Пока открыто, камера не крутится (событие мыши забирает это колесо). Рисуется кодом, цвета как в меню (бумага и чернила).

const Emote := preload("res://scripts/hero_emote.gd")
const FONT := preload("res://assets/fonts/Rubik.ttf")
const INK := Color(0.23, 0.13, 0.08)
const SUN := Color(1.0, 0.72, 0.26)
const PAGE := Color(0.97, 0.92, 0.81)
const R_OUT := 240.0
const R_IN := 74.0
const ICON := 136.0           # картинка героя в секторе (assets/ui/emotes/*.png, делает tools/emoteicons.gd)
const DEAD := 34.0            # ближе к центру — ничего не выбрано

var hero: CharacterBody3D
var open := false
var cur := Vector2.ZERO       # «курсор» от центра: копим сдвиги мыши
var sel := -1
var _k := 0.0                 # раскрытие 0…1
var _font: FontVariation
var _icons := {}

signal chosen(id: String)

func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_font = FontVariation.new()
	_font.base_font = FONT
	_font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 700}
	for id: String in Emote.IDS:
		var path := "res://assets/ui/emotes/%s.png" % id
		if ResourceLoader.exists(path):
			_icons[id] = load(path)

func _input(e: InputEvent) -> void:
	if hero == null:
		return
	if e is InputEventKey and e.physical_keycode == KEY_R and not e.echo:
		if e.pressed:
			if not open and _can_open():
				_open()
				get_viewport().set_input_as_handled()
		elif open:
			_close(true)
			get_viewport().set_input_as_handled()
		return
	if not open:
		return
	if e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE:
		_close(false)
		return
	if e is InputEventMouseMotion:
		cur = (cur + e.relative).limit_length(R_OUT)
		_pick()
		get_viewport().set_input_as_handled()
	elif e is InputEventMouseButton:
		get_viewport().set_input_as_handled()

func _can_open() -> bool:
	return Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and hero.can_emote()

func _open() -> void:
	open = true
	cur = Vector2.ZERO
	sel = -1
	_k = 0.0
	visible = true
	hero.emote_wheel = true

func _close(pick: bool) -> void:
	var id := ""
	if pick and sel >= 0:
		id = Emote.IDS[sel]
	open = false
	visible = false
	hero.emote_wheel = false
	if id != "":
		chosen.emit(id)

func _pick() -> void:
	if cur.length() < DEAD:
		sel = -1
		return
	var a := fposmod(cur.angle() + PI * 0.5 + PI / Emote.IDS.size(), TAU)   # 0 — наверху, по часовой
	sel = int(a / (TAU / Emote.IDS.size())) % Emote.IDS.size()

func _process(d: float) -> void:
	if open and not hero.can_emote():
		_close(false)       # что-то случилось (удар, потерял сознание): колесо гаснет
	if open:
		_k = minf(1.0, _k + d / 0.14)
		queue_redraw()

func _sector(i: int, r0: float, r1: float, gap: float) -> PackedVector2Array:
	var n := Emote.IDS.size()
	var a0 := -PI * 0.5 + (i - 0.5) * TAU / n + gap
	var a1 := -PI * 0.5 + (i + 0.5) * TAU / n - gap
	var pts := PackedVector2Array()
	for s in 13:
		var a := lerpf(a0, a1, s / 12.0)
		pts.append(Vector2(cos(a), sin(a)) * r1)
	for s in 13:
		var a := lerpf(a1, a0, s / 12.0)
		pts.append(Vector2(cos(a), sin(a)) * r0)
	return pts

func _draw() -> void:
	if not open:
		return
	var c := size * 0.5
	var sc := 0.7 + 0.3 * smoothstep(0.0, 1.0, _k)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.03, 0.02, 0.35 * _k))   # притемнение
	draw_set_transform(c, 0.0, Vector2(sc, sc))
	var n := Emote.IDS.size()
	for i in n:
		var hot := i == sel
		var grow := 10.0 if hot else 0.0
		var poly := _sector(i, R_IN, R_OUT + grow, 0.02)
		var sh := PackedVector2Array()
		for p in poly:
			sh.append(p + Vector2(3, 7))
		draw_colored_polygon(sh, Color(0, 0, 0, 0.35 * _k))
		draw_colored_polygon(poly, SUN if hot else PAGE)
		var ol := poly.duplicate()
		ol.append(poly[0])
		draw_polyline(ol, INK, 3.0, true)
		var a := -PI * 0.5 + i * TAU / n
		var at := Vector2(cos(a), sin(a)) * (R_IN + R_OUT) * 0.5
		var txt: String = Emote.NAMES[Emote.IDS[i]]
		var fs := 20 if hot else 16
		var tex: Texture2D = _icons.get(Emote.IDS[i])
		var ty := fs * 0.35
		if tex != null:
			var sz := ICON * (1.12 if hot else 1.0)
			draw_texture_rect(tex, Rect2(at + Vector2(-sz * 0.5, -sz * 0.5 - 8.0), Vector2(sz, sz)), false)
			ty = sz * 0.5 + 2.0
		var w := _font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var lx := signf(at.x) * 14.0 if absf(at.x) > 20.0 else 0.0      # подпись уходит от внутреннего круга
		draw_string(_font, at + Vector2(-w * 0.5 + lx, ty), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, INK)
	draw_circle(Vector2.ZERO, R_IN - 8.0, PAGE)
	draw_arc(Vector2.ZERO, R_IN - 8.0, 0.0, TAU, 40, INK, 3.0, true)
	var mid := "Жесты" if sel < 0 else ""
	var mw := _font.get_string_size(mid, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	draw_string(_font, Vector2(-mw * 0.5, 7), mid, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, INK)
	draw_circle(cur.limit_length(R_IN - 14.0) * 0.45, 6.0, INK)   # указатель
