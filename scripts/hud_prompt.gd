extends Control
## Над ячейками: название выбранного предмета и подсказка — клавиша на белой кнопочке и что она делает.

const FONT := preload("res://assets/fonts/Rubik.ttf")
const Loot := preload("res://scripts/loot.gd")
const Magic := preload("res://scripts/magic_look.gd")
const RARE_C := Color(0.62, 0.86, 1.0)    # редкие — голубое название, суперредкие — переливается сиянием
const NAMES := {"brazier": "Жаровня", "fuel": "Ветки", "berry": "Ягоды"}
## Размеры ниже — при s = 1; main.gd ставит s (интерфейс крупнее, решение 20.12.2026).
## Замечания арт-директора 20.12.2026: строка подсказок не лезет к прицелу — сразу над ячейками
## (верх ячеек — 106 от низа), название — между подсказками и ячейками. Буквы и клавиши — TEXT_K от s.
const NAME_Y := 125.0           # середина названия от низа экрана
const PROMPT_Y := 152.0         # середина подсказки от низа экрана
const TEXT_K := 0.85            # подсказки и название чуть мельче ячеек, чтобы уместиться над ними
const KEY := 30.0               # размер клавиши
const GAP := 10.0               # от клавиши до слов
const BETWEEN := 30.0           # между двумя подсказками
const INK := Color(0.13, 0.14, 0.2)

var s := 1.0:                   # во сколько раз крупнее
	set(v):
		if v != s:
			s = v
			queue_redraw()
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
func _say(f: Font, t: String, size_px: int, pos: Vector2, c: Color, a: float) -> void:
	var k := size_px / 19.0
	for i in 3:
		draw_string_outline(f, pos + Vector2(0, 1.5 * k), t, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, int((3 + i * 4) * k), Color(0.04, 0.05, 0.1, 0.17 * a))
	draw_string(f, pos, t, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, Color(c, a))

func _width(f: Font, t: String, size_px: int) -> float:
	return f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x

## Низ букв, чтобы строка стояла серединой на y.
func _base(f: Font, size_px: int, y: float) -> float:
	return y + (f.get_ascent(size_px) - f.get_descent(size_px)) * 0.5

func _key(t: String, x: float, y: float, w: float, a: float, k: float) -> void:
	var h := KEY * k
	var r := Rect2(x, y - h * 0.5, w, h)
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(int(9 * k))
	sb.corner_detail = 10
	# нижняя грань клавиши
	sb.bg_color = Color(0.55, 0.58, 0.68, a)
	sb.shadow_color = Color(0.04, 0.05, 0.1, 0.28 * a)
	sb.shadow_size = int(5 * k)
	sb.shadow_offset = Vector2(0, 2) * k
	draw_style_box(sb, Rect2(r.position + Vector2(0, 3) * k, r.size))
	var top := StyleBoxFlat.new()
	top.set_corner_radius_all(int(9 * k))
	top.corner_detail = 10
	top.bg_color = Color(1, 1, 1, a)
	draw_style_box(top, r)
	var fs := int(18 * k)
	draw_string(_bold, Vector2(x + (w - _width(_bold, t, fs)) * 0.5, _base(_bold, fs, y)), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(INK, a))

func _draw() -> void:
	var mid := size.x * 0.5
	if item != "" and name_t > 0.0:
		var t: String = Loot.ITEMS[item].name if Loot.ITEMS.has(item) else NAMES.get(item, item)
		var e := smoothstep(0.0, 1.0, name_t)
		var c := Color(1, 1, 1)
		match _tier():
			1: c = RARE_C
			2: c = Magic.shimmer(Time.get_ticks_msec() * 0.001).lightened(0.35)
		var ns := int(23 * s * TEXT_K)
		_say(_bold, t, ns, Vector2(mid - _width(_bold, t, ns) * 0.5, _base(_bold, ns, size.y - NAME_Y * s + 5.0 * s * (1.0 - e))), c, e)
	if prompt_t > 0.0:
		var e := smoothstep(0.0, 1.0, prompt_t)
		# длинные подсказки не вылезают за экран: тогда мельче
		var k := s * TEXT_K
		var total := _total(k)
		if total > size.x - 48.0:
			k *= (size.x - 48.0) / total
			total = _total(k)
		var fs := int(19 * k)
		var x := mid - total * 0.5
		var y := size.y - PROMPT_Y * s + 5.0 * s * (1.0 - e)
		for q in _shown:
			var kw := _key_w(q[0], k)
			_key(q[0], x, y, kw, e, k)
			x += kw + GAP * k
			_say(_text, q[1], fs, Vector2(x, _base(_text, fs, y)), Color(1, 1, 1), e)
			x += _width(_text, q[1], fs) + BETWEEN * k

func _total(k: float) -> float:
	var total := BETWEEN * k * maxf(0.0, _shown.size() - 1)
	for q in _shown:
		total += _key_w(q[0], k) + GAP * k + _width(_text, q[1], int(19 * k))
	return total

func _key_w(t: String, k: float) -> float:
	return maxf(KEY * k, _width(_bold, t, int(18 * k)) + 18.0 * k)
