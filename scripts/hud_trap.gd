extends Control
## Значок капкана внизу справа от панели предметов (от первого лица туловище закрывает ногу, поэтому вид дублируется рисунком).
## Рамка как у ячеек панели; закрытый капкан дёргается на рывке цепи; единственный акцент — оранжевая дуга прогресса разжима
## (друг или сам); на каждом нажатии E значок «пульсирует»; при освобождении капкан раскрывается и значок гаснет.

const INK := Color(0.1, 0.08, 0.12)
const FILL := Color(0.118, 0.165, 0.227, 0.7)        # #1E2A3A α0.7
const IRON := Color(0.227, 0.204, 0.188)             # #3A3430
const TIP := Color(0.788, 0.824, 0.855)              # #C9D2DA
const WARM := Color(0.98, 0.62, 0.22)                # #FA9E38
const S := 110.0
const STEEL := Color(0.788, 0.824, 0.855)           # челюсти #C9D2DA
const RUST := Color(0.612, 0.333, 0.188)            # цепь #9C5530

var main: Node3D
var alpha := 0.0
var open := 0.0              # 0 — закрыт, 1 — раскрыт
var shake := 0.0
var fill := 0.0
var pulse := 0.0
var _last_ph := -1.0
var _last_solo := 0.0
var _t := 0.0

func _ready() -> void:
	custom_minimum_size = Vector2(S, S)
	size = Vector2(S, S)
	pivot_offset = Vector2(S, S) * 0.5
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(delta: float) -> void:
	_t += delta
	var h: CharacterBody3D = main.hero
	var vp := get_viewport_rect().size
	# справа от ячеек, на их высоте (ячейки и подсказки стали крупнее — посередине места нет)
	var k: float = main.hud_scale() if main.has_method("hud_scale") else 1.0
	var c := Vector2(vp.x * 0.5 + 186.0 * k + 24.0 + S * 0.5, vp.y - 64.0 * k)
	position = c - Vector2(S, S) * 0.5 + Vector2(sin(_t * 95.0), cos(_t * 77.0)) * 5.0 * shake
	if h.trap_id >= 0 and h.trap_exit < 0.0:
		alpha = move_toward(alpha, 1.0, delta * 6.0)
		open = move_toward(open, 0.0, delta * 8.0)
		fill = lerpf(fill, h.help_k, minf(1.0, delta * 12.0))
		if h.trap_ph >= 0.12 and _last_ph < 0.12:
			shake = 1.0
		_last_ph = h.trap_ph
		if h.trap_solo > _last_solo + 0.5:
			pulse = 1.0                      # нажал E
		_last_solo = h.trap_solo
	elif h.trap_id >= 0 or alpha > 0.0:
		open = move_toward(open, 1.0, delta * 5.0)
		fill = move_toward(fill, 1.0, delta * 4.0)
		if open >= 1.0:
			alpha = move_toward(alpha, 0.0, delta * 2.5)
		_last_ph = -1.0
		_last_solo = 0.0
	shake = move_toward(shake, 0.0, delta * 4.0)
	pulse = move_toward(pulse, 0.0, delta / 0.12)
	scale = Vector2.ONE * 0.8 * (1.0 + 0.12 * sin(pulse * PI))     # ~88 px
	visible = alpha > 0.01 and h.first_person          # от 3-го лица капкан и так видно
	modulate = Color(1, 1, 1, alpha)
	queue_redraw()

## Челюсть: толстая стальная дуга (сплюснутая «О») с 4–5 треугольными зубьями внутрь; верхние заходят между нижними.
func _jaw(c: Vector2, up: bool, gap: float, tilt: float) -> void:
	var sgn := -1.0 if up else 1.0
	var RX := 34.0
	var RY := 22.0
	var rot := Transform2D(tilt * sgn, c + Vector2(0, sgn * gap))
	var arc := PackedVector2Array()
	for i in 17:
		var a := PI * i / 16.0
		arc.append(rot * Vector2(-cos(a) * RX, sgn * sin(a) * RY))
	draw_polyline(arc, INK, 11.0, true)
	draw_polyline(arc, STEEL, 6.0, true)
	var n := 4 if up else 3
	var tw := 14.0
	for i in n:
		var f := (i + 0.5) / n if up else (i + 1.0) / (n + 1)
		var a := PI * f
		var base := Vector2(-cos(a) * RX, sgn * sin(a) * RY)
		var inw := -base.normalized()
		var side := Vector2(-inw.y, inw.x)
		var b0 := base + inw * 2.5
		var tri := PackedVector2Array([rot * (b0 + side * tw * 0.5), rot * (b0 + inw * 10.0), rot * (b0 - side * tw * 0.5)])
		draw_colored_polygon(tri, STEEL)
		draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2]]), INK, 2.0, true)

func _chain(c: Vector2) -> void:
	var p := c + Vector2(30, 18)
	for k in 3:
		var q := p + Vector2(9, 7) * k
		var ell := PackedVector2Array()
		for j in 13:
			var a := TAU * j / 12.0
			ell.append(q + Vector2(cos(a) * 5.5, sin(a) * 3.5).rotated(0.66 + (PI * 0.5 if k % 2 else 0.0)))
		draw_polyline(ell, INK, 4.5, true)
		draw_polyline(ell, RUST, 2.5, true)

func _draw() -> void:
	var c := Vector2(S, S) * 0.5
	# рамка как у ячеек панели: белая обводка 3 px, тёмно-синяя заливка
	draw_circle(c, 52.0, FILL)
	draw_arc(c, 52.0, 0.0, TAU, 64, Color.WHITE, 3.0, true)
	draw_arc(c, 45.0, 0.0, TAU, 64, Color(0.173, 0.243, 0.333), 8.0, true)        # дорожка #2C3E55
	if fill > 0.01:
		draw_arc(c, 45.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(fill, 0.0, 1.0), 64, WARM, 8.0, true)
	var gap := open * 10.0
	var tilt := open * 0.7
	_chain(c)
	_jaw(c, true, gap, tilt)
	_jaw(c, false, gap, tilt)
