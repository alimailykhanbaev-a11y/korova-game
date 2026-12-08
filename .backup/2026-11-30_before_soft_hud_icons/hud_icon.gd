extends Control
## Рисунок слева от полоски: сердце — здоровье, огонёк — тепло (вместо надписей).

const SIDE := 32.0

var kind := "heart"
var cold := false:          # замерзаем — огонёк синеет вместе с полоской
	set(v):
		if v != cold:
			cold = v
			queue_redraw()

var shape: PackedVector2Array
var inner: PackedVector2Array

func setup(k: String) -> void:
	kind = k
	custom_minimum_size = Vector2(SIDE, SIDE)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if kind == "heart":
		shape = _heart()
	else:
		shape = _flame(Vector2(16, 30), 1.0)
		inner = _flame(Vector2(16.3, 28.5), 0.52)

func _heart() -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 64:
		var t := TAU * i / 64.0
		var x := 16.0 * pow(sin(t), 3.0)
		var y := 13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t)
		out.append(Vector2(16.0 + x * 0.82, 14.8 - y * 0.82))
	return out

## Язык пламени с маленьким язычком сбоку; foot — низ, k — размер.
func _flame(foot: Vector2, k: float) -> PackedVector2Array:
	var c := Curve2D.new()
	c.add_point(Vector2(0, 0), Vector2(6, 0), Vector2(-6, 0))
	c.add_point(Vector2(-10, -10), Vector2(0, 5.5), Vector2(0, -4))
	c.add_point(Vector2(-6.5, -18), Vector2(-2, 3), Vector2(0.3, 2.5))
	c.add_point(Vector2(-3.8, -15), Vector2(-1.6, 0.2), Vector2(2.2, -3.5))
	c.add_point(Vector2(0.5, -28), Vector2(1, 6), Vector2(1, 5))
	c.add_point(Vector2(10, -10), Vector2(0, -6.5), Vector2(0, 5.5))
	c.add_point(Vector2(0, 0), Vector2(6, 0), Vector2(-6, 0))
	var out := PackedVector2Array()
	var pts := c.tessellate(4, 3.0)
	for i in pts.size() - 1:     # последняя точка повторяет первую
		out.append(foot + pts[i] * k)
	return out

func _fill(pts: PackedVector2Array, col: Color) -> void:
	draw_colored_polygon(pts, col)
	var line := pts.duplicate()
	line.append(pts[0])
	draw_polyline(line, col, 1.2, true)     # мягкий край без лесенки

func _draw() -> void:
	# лёгкая тень, чтобы было видно на снегу
	draw_set_transform(Vector2(0, 1.5))
	_fill(shape, Color(0.05, 0.05, 0.08, 0.45))
	draw_set_transform(Vector2.ZERO)
	if kind == "heart":
		_fill(shape, Color(0.88, 0.18, 0.2))
		# блик
		draw_set_transform(Vector2(9.6, 9.6), -0.6, Vector2(1.0, 0.62))
		draw_circle(Vector2.ZERO, 3.2, Color(1, 0.72, 0.7, 0.85), true, -1.0, true)
		draw_set_transform(Vector2.ZERO)
	else:
		_fill(shape, Color(0.45, 0.72, 1.0) if cold else Color(1.0, 0.5, 0.18))
		_fill(inner, Color(0.85, 0.95, 1.0) if cold else Color(1.0, 0.84, 0.35))
