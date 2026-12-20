extends Control
## Снег на экране после попадания снежком (scripts/snowballs.gd).
## Каждое попадание залепляет новую часть экрана: левую, правую, середину — три вместе закрывают всё.
## Кусок шлёпается (чуть больше и сразу садится), держится ~1,2 с, потом сползает вниз и тает — всего ~2 с.
## Ещё рисует кружок лепки снежка у прицела (make_k: 0…1, −1 — не лепит).

const HOLD := 1.2
const MELT := 0.85
const SNOW := Color(0.95, 0.97, 1.0)
const SHADE := Color(0.78, 0.85, 0.94)
const EDGE := Color(0.70, 0.78, 0.90)

## Части экрана: центр и полуоси (доли ширины/высоты). Вместе с волнистым краем закрывают весь экран.
const ZONES := [
	[Vector2(0.12, 0.45), Vector2(0.34, 0.85)],
	[Vector2(0.88, 0.55), Vector2(0.34, 0.85)],
	[Vector2(0.50, 0.50), Vector2(0.27, 0.86)],
]

var make_k := -1.0
var blobs: Array = []          # {zone, t, seed}
var _next := 0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

## Новое попадание: следующая свободная часть (все заняты — обновляется самая старая).
func splat() -> void:
	var used := {}
	for b: Dictionary in blobs:
		used[b.zone] = b
	var z := -1
	for i in 3:
		var c := (_next + i) % 3
		if not used.has(c):
			z = c
			break
	if z < 0:
		var old: Dictionary = blobs[0]
		for b: Dictionary in blobs:
			if b.t > old.t:
				old = b
		blobs.erase(old)
		z = old.zone
	_next = (z + 1) % 3
	blobs.append({"zone": z, "t": 0.0, "seed": randi()})

func covered() -> int:
	return blobs.size()

func _process(delta: float) -> void:
	for i in range(blobs.size() - 1, -1, -1):
		blobs[i].t += delta
		if blobs[i].t > HOLD + MELT:
			blobs.remove_at(i)
	if blobs.is_empty():
		_next = 0
	queue_redraw()

func _blob_pts(c: Vector2, r: Vector2, rng: RandomNumberGenerator, k: float) -> PackedVector2Array:
	var ph := [rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU]
	var pts := PackedVector2Array()
	for i in 56:
		var a := TAU * i / 56.0
		var w := 1.0 + 0.07 * sin(a * 3.0 + ph[0]) + 0.05 * sin(a * 7.0 + ph[1]) + 0.03 * sin(a * 13.0 + ph[2])
		pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y) * w * k)
	return pts

func _draw() -> void:
	var vs := size
	for b: Dictionary in blobs:
		var t: float = b.t
		var z: Array = ZONES[b.zone]
		var rng := RandomNumberGenerator.new()
		rng.seed = b.seed
		var pop := 1.0 + 0.12 * exp(-t * 18.0) * cos(t * 30.0)        # шлёп: чуть больше и садится
		var melt := clampf((t - HOLD) / MELT, 0.0, 1.0)
		var a := 1.0 - melt * melt
		var slide := Vector2(0, melt * melt * vs.y * 0.18)                # сползает
		var c: Vector2 = Vector2(z[0].x * vs.x, z[0].y * vs.y) + slide
		var r: Vector2 = Vector2(z[1].x * vs.x, z[1].y * vs.y) * (1.0 - melt * 0.25)
		var outer := _blob_pts(c, r, rng, pop)
		draw_colored_polygon(outer, Color(EDGE, 0.92 * a))
		draw_colored_polygon(_blob_pts(c + Vector2(0, -r.y * 0.02), r, rng, pop * 0.95), Color(SHADE, 0.97 * a))
		draw_colored_polygon(_blob_pts(c + Vector2(-r.x * 0.05, -r.y * 0.06), r, rng, pop * 0.84), Color(SNOW, a))
		# комки и крошки по краю
		for i in 14:
			var ang := rng.randf() * TAU
			var rr := rng.randf_range(0.9, 1.08)
			var p := c + Vector2(cos(ang) * r.x, sin(ang) * r.y) * rr * pop
			var s := rng.randf_range(0.03, 0.07) * minf(vs.x, vs.y)
			draw_circle(p + Vector2(0, s * 0.15), s, Color(EDGE, 0.9 * a))
			draw_circle(p, s * 0.9, Color(SNOW, a))
		for i in 18:
			var ang2 := rng.randf() * TAU
			var p2 := c + Vector2(cos(ang2) * r.x, sin(ang2) * r.y) * rng.randf_range(1.05, 1.3) * pop
			draw_circle(p2 + Vector2(0, melt * 30.0), rng.randf_range(3.0, 9.0), Color(SNOW, 0.85 * a))
		# блики и вмятины — чтобы читалось как мокрый снег, а не белая заливка
		for i in 7:
			var q := c + Vector2(rng.randf_range(-0.55, 0.55) * r.x, rng.randf_range(-0.55, 0.55) * r.y)
			var s2 := rng.randf_range(0.04, 0.1) * minf(vs.x, vs.y)
			draw_circle(q + Vector2(s2 * 0.2, s2 * 0.25), s2, Color(SHADE, 0.55 * a))
			draw_circle(q, s2 * 0.8, Color(1, 1, 1, 0.6 * a))
		# тает: капли ползут вниз
		if melt > 0.0:
			for i in 6:
				var x := c.x + rng.randf_range(-0.6, 0.6) * r.x
				var y0 := c.y + r.y * rng.randf_range(0.3, 0.7)
				draw_line(Vector2(x, y0), Vector2(x, y0 + melt * vs.y * 0.12), Color(SHADE, 0.7 * a), 6.0, true)
	if make_k >= 0.0:
		var cc := vs * 0.5 + Vector2(0, 46)
		draw_arc(cc, 15.0, 0.0, TAU, 40, Color(0.1, 0.12, 0.18, 0.45), 6.0, true)
		draw_arc(cc, 15.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(make_k, 0.0, 1.0), 40, Color(0.95, 0.97, 1.0, 0.95), 4.0, true)
