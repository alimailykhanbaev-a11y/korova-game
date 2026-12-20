extends Control
## Рисунок слева от полоски: сердце — здоровье, огонёк — тепло, куриная ножка — сытость (вместо надписей).
## Контуры скругляются (_soft), заливка — плавный переход сверху вниз.

const SIDE := 38.0       # размер на экране
const K := SIDE / 44.0   # контуры нарисованы в поле 44×44

var kind := "heart"
var s := 1.0:               # во сколько раз крупнее (main.gd _hud_fit, 20.12.2026)
	set(v):
		if v != s:
			s = v
			custom_minimum_size = Vector2(SIDE, SIDE) * s
			queue_redraw()
var cold := false:          # замерзаем — огонёк синеет вместе с полоской
	set(v):
		if v != cold:
			cold = v
			queue_redraw()

var shape: PackedVector2Array
var mid: PackedVector2Array
var inner: PackedVector2Array

func setup(k: String) -> void:
	kind = k
	custom_minimum_size = Vector2(SIDE, SIDE) * s
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if kind == "heart":
		shape = _soft(_heart(), 3.6, 1.6)
	elif kind == "food":
		# куриная ножка: мясо — пухлая капля, из неё торчит косточка
		shape = _soft(_drop(Vector2(17, 29), 0.95), 2.0, 1.0)
		var t := Transform2D(-0.75, Vector2(16.5, 22.0))
		shape = t * Transform2D(0.0, Vector2(-16.5, -22.0)) * shape
	else:
		shape = _soft(_flame(Vector2(22, 41.5), 1.0), 2.3, 1.8)
		mid = _soft(_drop(Vector2(22.4, 39.2), 0.78), 1.6, 1.0)
		inner = _soft(_drop(Vector2(22.4, 37.6), 0.46), 1.3, 0.6)

func _heart() -> PackedVector2Array:
	var c := Curve2D.new()
	c.add_point(Vector2(22, 12), Vector2(2, -4.5), Vector2(-2, -4.5))
	c.add_point(Vector2(12.2, 5), Vector2(5, 0), Vector2(-5.8, 0))
	c.add_point(Vector2(2, 15.6), Vector2(0, -6), Vector2(0, 9))
	c.add_point(Vector2(22, 40), Vector2(-7, -4.5), Vector2(7, -4.5))
	c.add_point(Vector2(42, 15.6), Vector2(0, 9), Vector2(0, -6))
	c.add_point(Vector2(31.8, 5), Vector2(5.8, 0), Vector2(-5, 0))
	c.add_point(Vector2(22, 12), Vector2(2, -4.5), Vector2(-2, -4.5))
	return _points(c, Vector2.ZERO, 1.0)

## Пухлый язык пламени с маленьким язычком сбоку; foot — низ, k — размер.
func _flame(foot: Vector2, k: float) -> PackedVector2Array:
	var c := Curve2D.new()
	c.add_point(Vector2(0, 0), Vector2(8.5, 0), Vector2(-8.5, 0))
	c.add_point(Vector2(-15, -14), Vector2(0, 7.5), Vector2(0, -5))
	c.add_point(Vector2(-11, -26), Vector2(-2.4, 4), Vector2(1.2, 4))
	c.add_point(Vector2(-6, -22), Vector2(-2.6, 0.4), Vector2(3, -4.5))
	c.add_point(Vector2(1, -40), Vector2(-0.5, 8), Vector2(5, 7.5))
	c.add_point(Vector2(15, -14), Vector2(0, -8), Vector2(0, 7.5))
	c.add_point(Vector2(0, 0), Vector2(8.5, 0), Vector2(-8.5, 0))
	return _points(c, foot, k)

## Капелька — светлая серединка огня.
func _drop(foot: Vector2, k: float) -> PackedVector2Array:
	var c := Curve2D.new()
	c.add_point(Vector2(0, 0), Vector2(7, 0), Vector2(-7, 0))
	c.add_point(Vector2(-12, -11), Vector2(0, 6), Vector2(0, -7))
	c.add_point(Vector2(1, -28), Vector2(-1, 7), Vector2(3, 6))
	c.add_point(Vector2(12, -11), Vector2(0, -6), Vector2(0, 6))
	c.add_point(Vector2(0, 0), Vector2(7, 0), Vector2(-7, 0))
	return _points(c, foot, k)

func _points(c: Curve2D, at: Vector2, k: float) -> PackedVector2Array:
	var pts := c.tessellate(5, 2.0)
	var out := PackedVector2Array()
	for i in pts.size() - 1:     # последняя точка повторяет первую
		out.append(at + pts[i] * k)
	return out

## Скругляет острые кончики (out_r) и ямки (in_r).
func _soft(pts: PackedVector2Array, out_r: float, in_r: float) -> PackedVector2Array:
	var p := pts
	for d in [-out_r, out_r, in_r, -in_r]:
		var r := Geometry2D.offset_polygon(p, d, Geometry2D.JOIN_ROUND)
		if r.is_empty():
			return pts
		p = r[0]
		for q in r:              # при сжатии мог отколоться кусочек — берём главный
			if q.size() > p.size():
				p = q
	return p

func _fill(pts: PackedVector2Array, top: Color, bottom: Color) -> void:
	var y0 := INF
	var y1 := -INF
	for p in pts:
		y0 = minf(y0, p.y)
		y1 = maxf(y1, p.y)
	var cols := PackedColorArray()
	for p in pts:
		cols.append(top.lerp(bottom, (p.y - y0) / (y1 - y0)))
	draw_polygon(pts, cols)
	var line := pts.duplicate()
	line.append(pts[0])
	cols.append(cols[0])
	draw_polyline_colors(line, cols, 1.4, true)     # мягкий край без лесенки

func _at(pos: Vector2, rot := 0.0, sc := Vector2.ONE) -> void:
	draw_set_transform(pos * K * s, rot, sc * K * s)

func _draw() -> void:
	# мягкая тень, чтобы было видно на снегу
	for i in 3:
		_at(Vector2(0, 1.0 + i * 0.7))
		_fill(shape, Color(0.05, 0.04, 0.08, 0.14), Color(0.05, 0.04, 0.08, 0.14))
	_at(Vector2.ZERO)
	if kind == "food":
		# косточка
		var bone := Color(0.98, 0.95, 0.88) if not cold else Color(0.75, 0.73, 0.70)
		draw_line(Vector2(24, 28), Vector2(35, 39), bone, 5.0, true)
		draw_circle(Vector2(37.5, 37.0), 3.4, bone, true, -1.0, true)
		draw_circle(Vector2(33.0, 41.5), 3.4, bone, true, -1.0, true)
		if cold:
			_fill(shape, Color(0.70, 0.58, 0.50), Color(0.52, 0.40, 0.34))
		else:
			_fill(shape, Color(0.93, 0.60, 0.28), Color(0.72, 0.36, 0.14))
			_at(Vector2(13.0, 14.0), -0.75, Vector2(1.0, 0.55))
			draw_circle(Vector2.ZERO, 4.0, Color(1, 0.9, 0.75, 0.7), true, -1.0, true)
	elif kind == "heart":
		_fill(shape, Color(1.0, 0.42, 0.44), Color(0.84, 0.1, 0.22))
		# блик: длинный и точка
		_at(Vector2(11.4, 13.2), -0.75, Vector2(1.0, 0.58))
		draw_circle(Vector2.ZERO, 5.0, Color(1, 0.9, 0.88, 0.8), true, -1.0, true)
		_at(Vector2.ZERO)
		draw_circle(Vector2(7.6, 19.4), 1.5, Color(1, 0.9, 0.88, 0.7), true, -1.0, true)
	elif cold:
		_fill(shape, Color(0.62, 0.84, 1.0), Color(0.3, 0.58, 0.96))
		_fill(mid, Color(0.72, 0.9, 1.0), Color(0.6, 0.84, 1.0))
		_fill(inner, Color(0.95, 0.99, 1.0), Color(0.88, 0.96, 1.0))
	else:
		_fill(shape, Color(1.0, 0.55, 0.16), Color(0.96, 0.3, 0.14))
		_fill(mid, Color(1.0, 0.72, 0.22), Color(1.0, 0.6, 0.16))
		_fill(inner, Color(1.0, 0.95, 0.62), Color(1.0, 0.88, 0.4))
