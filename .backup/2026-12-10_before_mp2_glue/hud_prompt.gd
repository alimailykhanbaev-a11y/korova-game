extends Control
## Над ячейками: название выбранного предмета и подсказка — клавиша на белой кнопочке и что она делает.

const FONT := preload("res://assets/fonts/Rubik.ttf")
const Loot := preload("res://scripts/loot.gd")
const Magic := preload("res://scripts/magic_look.gd")
const RARE_C := Color(0.62, 0.86, 1.0)    # редкие — голубое название, суперредкие — переливается сиянием
const NAMES := {"brazier": "Жаровня", "fuel": "Ветки", "berry": "Ягоды"}
const NAME_Y := 133.0           # середина названия от низа экрана
const PROMPT_Y := 175.0         # середина подсказки от низа экрана
const KEY := 30.0               # размер клавиши
const GAP := 10.0               # от клавиши до слов
const BETWEEN := 30.0           # между двумя подсказками
const INK := Color(0.13, 0.14, 0.2)

var item := ""                  # что выбрано
var prompts := []               # [[клавиша, слова], ...]
var name_t := 0.0               # плавное появление
var prompt_t := 0.0
var _shown := []                # что рисуем, пока подсказка тает
var _bold: FontVariation
var _text: FontVariation

func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bold = _font(600)
	_text = _font(500)

func _font(w: int) -> FontVariation:
	var f := FontVariation.new()
	f.base_font = FONT
	f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): w}
	return f

## Выбранный предмет и подсказки вида «E — поставить на землю».
func put(id: String, lines: Array) -> void:
	if id != item:
		item = id
		name_t = 0.0
		queue_redraw()
	var list := []
	for l: String in lines:
		var q := l.split(" — ", true, 1)
		if q.size() == 2:
			list.append([q[0], q[1].left(1).to_upper() + q[1].substr(1)])
	if list != prompts:
		prompts = list
		if not list.is_empty():
			_shown = list
			prompt_t = minf(prompt_t, 0.4)
		queue_redraw()

func _process(delta: float) -> void:
	var n := move_toward(name_t, 1.0 if item != "" else 0.0, delta * 6.0)
	var p := move_toward(prompt_t, 0.0 if prompts.is_empty() else 1.0, delta * 6.0)
	if n != name_t or p != prompt_t or _tier() == 2:
		name_t = n
		prompt_t = p
		queue_redraw()

func _tier() -> int:
	return Loot.ITEMS[item].tier if Loot.ITEMS.has(item) else 0

## Слова с мягкой тенью вместо жёсткой обводки.
func _say(f: Font, s: String, size_px: int, pos: Vector2, c: Color, a: float) -> void:
	for i in 3:
		draw_string_outline(f, pos + Vector2(0, 1.5), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, 3 + i * 4, Color(0.04, 0.05, 0.1, 0.17 * a))
	draw_string(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, Color(c, a))

func _width(f: Font, s: String, size_px: int) -> float:
	return f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x

## Низ букв, чтобы строка стояла серединой на y.
func _base(f: Font, size_px: int, y: float) -> float:
	return y + (f.get_ascent(size_px) - f.get_descent(size_px)) * 0.5

func _key(s: String, x: float, y: float, w: float, a: float) -> void:
	var r := Rect2(x, y - KEY * 0.5, w, KEY)
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(9)
	sb.corner_detail = 10
	# нижняя грань клавиши
	sb.bg_color = Color(0.55, 0.58, 0.68, a)
	sb.shadow_color = Color(0.04, 0.05, 0.1, 0.28 * a)
	sb.shadow_size = 5
	sb.shadow_offset = Vector2(0, 2)
	draw_style_box(sb, Rect2(r.position + Vector2(0, 3), r.size))
	var top := StyleBoxFlat.new()
	top.set_corner_radius_all(9)
	top.corner_detail = 10
	top.bg_color = Color(1, 1, 1, a)
	draw_style_box(top, r)
	draw_string(_bold, Vector2(x + (w - _width(_bold, s, 18)) * 0.5, _base(_bold, 18, y)), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(INK, a))

func _draw() -> void:
	var mid := size.x * 0.5
	if item != "" and name_t > 0.0:
		var s: String = Loot.ITEMS[item].name if Loot.ITEMS.has(item) else NAMES.get(item, item)
		var e := smoothstep(0.0, 1.0, name_t)
		var c := Color(1, 1, 1)
		match _tier():
			1: c = RARE_C
			2: c = Magic.shimmer(Time.get_ticks_msec() * 0.001).lightened(0.35)
		_say(_bold, s, 23, Vector2(mid - _width(_bold, s, 23) * 0.5, _base(_bold, 23, size.y - NAME_Y + 5.0 * (1.0 - e))), c, e)
	if prompt_t > 0.0:
		var e := smoothstep(0.0, 1.0, prompt_t)
		var total := BETWEEN * maxf(0.0, _shown.size() - 1)
		for q in _shown:
			total += _key_w(q[0]) + GAP + _width(_text, q[1], 19)
		var x := mid - total * 0.5
		var y := size.y - PROMPT_Y + 5.0 * (1.0 - e)
		for q in _shown:
			var kw := _key_w(q[0])
			_key(q[0], x, y, kw, e)
			x += kw + GAP
			_say(_text, q[1], 19, Vector2(x, _base(_text, 19, y)), Color(1, 1, 1), e)
			x += _width(_text, q[1], 19) + BETWEEN

func _key_w(s: String) -> float:
	return maxf(KEY, _width(_bold, s, 18) + 18.0)
