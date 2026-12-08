extends Control
## Что сейчас действует: картинка вещи и кольцо, которое убывает. Над полосками здоровья и тепла, без слов.

const R := 25.0
const GAP := 14.0

var icons: Node
var list := []                 # [[вид, осталось, всего], ...]

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR

func put(l: Array) -> void:
	if l.is_empty() and list.is_empty():
		return
	list = l
	queue_redraw()

func _draw() -> void:
	var x := R + 2.0
	for q in list:
		var c := Vector2(x, size.y - R - 2.0)
		draw_circle(c, R, Color(0.05, 0.05, 0.08, 0.5))
		if icons and icons.tex.has(q[0]):
			draw_texture_rect(icons.tex[q[0]], Rect2(c - Vector2.ONE * 19.0, Vector2.ONE * 38.0), false)
		var k: float = clampf(q[1] / q[2], 0.0, 1.0)
		# в конце мигает
		var a := 1.0 if q[1] > 6.0 else 0.55 + 0.45 * sin(q[1] * 9.0)
		draw_arc(c, R - 2.0, -PI * 0.5, -PI * 0.5 + TAU * k, 48, Color(1, 1, 1, a), 3.5, true)
		x += R * 2.0 + GAP
