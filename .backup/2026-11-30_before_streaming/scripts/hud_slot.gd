extends Control
## Ячейка инвентаря: прозрачная, только белая рамка, номер и рисунок предмета.

const FONT := preload("res://assets/fonts/Rubik.ttf")
const SIDE := 84.0
const ROUND := 18

var num := 1
var item = null                 # {id, n} или null
var selected := false
var icons: Node
var k := 0.0                    # 0 — обычная, 1 — выбрана (плавно)
var font: FontVariation
var _was := ""

func _init() -> void:
	custom_minimum_size = Vector2(SIDE, SIDE)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	font = FontVariation.new()
	font.base_font = FONT
	font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 600}

func put(sl, sel: bool) -> void:
	item = sl
	selected = sel
	var now := "%s %s" % [sl, sel]
	if now != _was:
		_was = now
		queue_redraw()

func _process(delta: float) -> void:
	var to := 1.0 if selected else 0.0
	if k != to:
		k = move_toward(k, to, delta * 8.0)
		queue_redraw()

func _frame(r: Rect2, w: float, c: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.set_corner_radius_all(ROUND)
	sb.corner_detail = 12
	sb.set_border_width_all(int(round(w)))
	sb.border_color = c
	draw_style_box(sb, r)

func _text(pos: Vector2, s: String, size: int, a: float) -> void:
	draw_string_outline(font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, Color(0.05, 0.05, 0.1, 0.6 * a))
	draw_string(font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(1, 1, 1, a))

func _draw() -> void:
	var e := smoothstep(0.0, 1.0, k)
	var r := Rect2(Vector2(0, -6.0 * e), Vector2(SIDE, SIDE)).grow(2.0 * e)
	# лёгкая тень под белой линией — иначе на снегу не видно
	_frame(r.grow(1.0), 4.0 + e * 2.0, Color(0.05, 0.06, 0.12, 0.42))
	_frame(r, 2.0 + e * 2.0, Color(1, 1, 1, lerpf(0.85, 1.0, e)))
	if item != null and icons and icons.tex.has(item.id):
		var pad := lerpf(8.0, 6.0, e)
		draw_texture_rect(icons.tex[item.id], r.grow(-pad), false)
	_text(r.position + Vector2(10, 22), str(num), 16, lerpf(0.8, 1.0, e))
	if item != null and item.id in ["fuel", "berry"]:
		var s := "×%d" % item.n
		var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x
		_text(r.end - Vector2(w + 9, 10), s, 19, 1.0)
