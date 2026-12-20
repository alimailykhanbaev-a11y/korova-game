extends Control
## Ячейка инвентаря: прозрачная, только белая рамка, номер и рисунок предмета.

const FONT := preload("res://assets/fonts/Rubik.ttf")
const Loot := preload("res://scripts/loot.gd")
const Magic := preload("res://scripts/magic_look.gd")
const RARE_C := Color(0.62, 0.86, 1.0)
const SIDE := 84.0              # при s = 1; main.gd ставит s (интерфейс крупнее, решение 20.12.2026)
const ROUND := 18

var num := 1
var s := 1.0:                   # во сколько раз крупнее
	set(v):
		if v != s:
			s = v
			custom_minimum_size = Vector2(SIDE, SIDE) * s
			queue_redraw()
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
	elif _tier() == 2:
		queue_redraw()         # точка суперредкой переливается

func _tier() -> int:
	return Loot.ITEMS[item.id].tier if item != null and Loot.ITEMS.has(item.id) else 0

func _frame(r: Rect2, w: float, c: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.set_corner_radius_all(int(ROUND * s))
	sb.corner_detail = 12
	sb.set_border_width_all(maxi(1, int(round(w * s))))
	sb.border_color = c
	draw_style_box(sb, r)

func _text(pos: Vector2, t: String, size: int, a: float) -> void:
	draw_string_outline(font, pos, t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, int(4 * s), Color(0.05, 0.05, 0.1, 0.6 * a))
	draw_string(font, pos, t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(1, 1, 1, a))

## Замечания арт-директора 20.12.2026: выбранная — толстая белая рамка (~4 px при 900 строк) и приподнята на ~8 px;
## редкость — не цветом рамки (путалась с выбором), а цветной точкой в правом верхнем углу.
func _draw() -> void:
	var e := smoothstep(0.0, 1.0, k)
	var side := SIDE * s
	var r := Rect2(Vector2(0, -4.5 * e * s), Vector2(side, side)).grow(1.0 * e * s)
	# лёгкая тень под белой линией — иначе на снегу не видно
	_frame(r.grow(1.0 * s), lerpf(2.6, 4.0, e), Color(0.05, 0.06, 0.12, lerpf(0.32, 0.5, e)))
	_frame(r, lerpf(1.2, 2.4, e), Color(1, 1, 1, lerpf(0.6, 1.0, e)))
	if item != null and icons and icons.tex.has(item.id):
		var pad := lerpf(8.0, 6.0, e) * s
		draw_texture_rect(icons.tex[item.id], r.grow(-pad), false)
	var dot := r.position + Vector2(r.size.x - 11.0 * s, 11.0 * s)
	match _tier():
		1:
			draw_circle(dot, 5.5 * s, Color(0.05, 0.06, 0.12, 0.55), true, -1.0, true)
			draw_circle(dot, 4.2 * s, RARE_C, true, -1.0, true)
		2:
			var t := Time.get_ticks_msec() * 0.001
			for i in 3:
				draw_circle(dot, (6.0 + i * 2.5) * s, Color(Magic.shimmer(t, 1.0 + i * 0.6), 0.22 - i * 0.06), true, -1.0, true)
			draw_circle(dot, 5.5 * s, Color(0.05, 0.06, 0.12, 0.5), true, -1.0, true)
			draw_circle(dot, 4.2 * s, Magic.shimmer(t).lightened(0.25), true, -1.0, true)
	_text(r.position + Vector2(10, 22) * s, preload("res://scripts/keys.gd").name("slot%d" % num), int(16 * s), lerpf(0.8, 1.0, e))   # клавиша ячейки из настроек
	if item != null and (item.id in ["fuel", "berry"] or item.n > 1):
		var t := "×%d" % item.n
		var fs := int(19 * s)
		var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		_text(r.end - Vector2(w + 9 * s, 10 * s), t, fs, 1.0)
