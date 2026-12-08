extends RefCounted
## Как выглядят вещи-лут: те же пухлые гладкие модели с контуром, что в items_look.gd.
## Одна модель на всё: в мире, в руке и на картинке в ячейке. Стоит вдоль Y, середина в нуле, высота около 1.

const Look := preload("res://scripts/items_look.gd")
const Trees := preload("res://scripts/trees.gd")
const MEAT := Color(0.36, 0.13, 0.08)
const MEAT_2 := Color(0.52, 0.21, 0.12)
const CHOCO := Color(0.36, 0.19, 0.11)
const PEPPER := Color(0.38, 0.72, 0.16)

## Брусок со скруглёнными краями; bend — гнёт готовую точку.
static func box(b, at: Vector3, half: Vector3, c: Color, c2: Color, soft := 0.4, bend := Callable()) -> void:
	b._ball(3, func(p: Vector3) -> Vector3:
		var m := maxf(absf(p.x), maxf(absf(p.y), absf(p.z)))
		var q := at + (p / m).lerp(p, soft) * half
		return bend.call(q) if bend.is_valid() else q,
		func(_q: Vector3, p: Vector3) -> Color: return c.lerp(c2, clampf(p.y * 0.5 + 0.5, 0.0, 1.0)))

## id — вещь, s — размер в метрах, w — толщина контура.
static func make(id: String, s: float, w: float) -> MeshInstance3D:
	if id == "drywood":
		return Look.bundle(s, s * 0.05, 8, w, true)
	var b = Trees.Builder.new()
	match id:
		"jerky":
			_jerky(b)
		"thermos":
			_thermos(b)
		"chocolate":
			_chocolate(b)
		"pepper":
			_pepper(b)
	return _done(b, s, w, 0.3 if id in ["thermos", "pepper"] else 0.6)

## То, что герой кладёт в рот. Термос не едят — из него пьют.
static func piece(id: String, w: float) -> MeshInstance3D:
	var b = Trees.Builder.new()
	match id:
		"chocolate":
			box(b, Vector3.ZERO, Vector3(0.5, 0.5, 0.22), CHOCO, CHOCO.lightened(0.1), 0.35)
		"pepper":
			_pepper(b)
		_:
			_strip(b, Vector3.ZERO, 0.5, 0.0, 0.0)
	return _done(b, 0.11, w, 0.5)

static func juice(id: String) -> Color:
	return {"chocolate": CHOCO, "pepper": PEPPER}.get(id, MEAT_2)

static func _done(b, s: float, w: float, rough: float) -> MeshInstance3D:
	for i in b.v.size():
		b.v[i] *= s
	var mi := MeshInstance3D.new()
	mi.mesh = b.commit(Look.paint(w, rough))
	return mi

static func _strip(b, at: Vector3, half: float, lean: float, ph: float) -> void:
	b._ball(4, func(p: Vector3) -> Vector3:
		var m := maxf(absf(p.x), maxf(absf(p.y), absf(p.z)))
		var q := (p / m).lerp(p, 0.22)
		var wide := 0.17 * (1.0 + 0.16 * sin(q.y * 7.0 + ph) + 0.10 * sin(q.y * 13.0 + ph * 2.0))
		return at + Vector3(q.x * wide + lean * q.y, q.y * half, q.z * 0.032 + sin(q.y * 3.2 + ph) * 0.05 + q.x * 0.03),
		func(_q: Vector3, p: Vector3) -> Color:
			var k := 0.5 + 0.5 * sin(p.x * 11.0 + p.y * 2.5 + ph)
			return MEAT.lerp(MEAT_2, k).lerp(Color(0.80, 0.50, 0.34), 0.55 * smoothstep(0.93, 1.0, k)))

static func _jerky(b) -> void:
	_strip(b, Vector3(-0.15, 0.0, 0.0), 0.46, -0.10, 0.0)
	_strip(b, Vector3(0.15, -0.02, 0.02), 0.44, 0.12, 1.7)
	_strip(b, Vector3(0.0, 0.03, 0.10), 0.50, 0.01, 3.1)
	# перевязано бечёвкой
	for y in [-0.20, -0.14]:
		var path := []
		var rad := []
		var col := []
		for i in 33:
			var a := TAU * i / 32.0
			path.append(Vector3(cos(a) * 0.29, y, sin(a) * 0.125 + 0.045))
			rad.append(0.03)
			col.append(Look.CUT if i % 4 < 2 else Look.CUT_RING)
		Look.tube(b, path, rad, col, 8)

static func _thermos(b) -> void:
	var cup := Color(0.93, 0.95, 0.97)
	var body := Color(0.16, 0.50, 0.56)
	var dark := Color(0.12, 0.36, 0.43)
	var steel := Color(0.72, 0.76, 0.82)
	var prof := []
	var col := []
	for q in [[0.0005, 0.50, cup], [0.11, 0.498, cup], [0.145, 0.485, cup], [0.16, 0.455, cup], [0.172, 0.27, cup], [0.172, 0.262, steel], [0.196, 0.255, steel], [0.20, 0.20, steel], [0.20, 0.19, body],
			[0.222, 0.17, body], [0.226, 0.10, body], [0.226, 0.0, body], [0.226, -0.02, Look.ORANGE], [0.226, -0.15, Look.ORANGE], [0.226, -0.17, body], [0.226, -0.36, body], [0.226, -0.375, dark], [0.222, -0.45, dark], [0.20, -0.485, dark], [0.15, -0.5, dark], [0.0005, -0.5, dark]]:
		prof.append(Vector2(q[0], q[1]))
		col.append(q[2])
	Look.lathe(b, prof, col, 32)
	# ручка
	var path := []
	var rad := []
	col = []
	for i in 13:
		var a := PI * i / 12.0
		path.append(Vector3(0.20 + sin(a) * 0.17, 0.12 - (1.0 - cos(a)) * 0.20, 0))
		rad.append(0.042)
		col.append(dark)
	Look.tube(b, path, rad, col, 10)

static func _chocolate(b) -> void:
	var wrap := Color(0.80, 0.16, 0.20)
	var foil := Color(0.95, 0.86, 0.55)
	box(b, Vector3(0, 0.10, 0), Vector3(0.31, 0.38, 0.055), CHOCO.darkened(0.15), CHOCO, 0.12)
	for i in 2:
		for j in 2:
			box(b, Vector3(-0.15 + 0.30 * i, 0.15 + 0.23 * j, 0.0), Vector3(0.13, 0.10, 0.10), CHOCO, CHOCO.lightened(0.14), 0.3)
	# фольга и обёртка снизу
	box(b, Vector3(0, -0.01, 0), Vector3(0.335, 0.07, 0.105), foil, foil.lightened(0.2), 0.15)
	box(b, Vector3(0, -0.25, 0), Vector3(0.345, 0.25, 0.12), wrap.darkened(0.1), wrap, 0.15)
	box(b, Vector3(0, -0.25, 0), Vector3(0.22, 0.085, 0.135), Color(0.99, 0.93, 0.80), Color(1, 0.97, 0.88), 0.5)

static func _pepper(b) -> void:
	var path := []
	var rad := []
	var col := []
	# от черенка к кончику
	for i in 19:
		var t := i / 18.0
		path.append(Vector3(0.20 * t * t * t - 0.03, 0.27 - 0.74 * t, 0.05 * sin(t * PI)))
		rad.append(0.0 if i == 0 or i == 18 else 0.155 * pow(sin(PI * clampf(0.16 + 0.84 * t, 0.0, 1.0)), 0.6) * (1.0 - 0.30 * t))
		col.append(PEPPER.lerp(Color(0.62, 0.84, 0.22), t))
	Look.tube(b, path, rad, col, 16)
	var st := Color(0.22, 0.42, 0.14)
	Look.ball(b, Vector3(-0.03, 0.265, 0), Vector3(0.115, 0.055, 0.115), st)
	Look.tube(b, [Vector3(-0.03, 0.27, 0), Vector3(-0.05, 0.37, 0), Vector3(-0.12, 0.46, 0), Vector3(-0.13, 0.465, 0)], [0.045, 0.036, 0.046, 0.0], [st, st, st, Look.CUT], 10)
