extends RefCounted
## Как выглядят вещи-лут: те же пухлые гладкие модели с контуром, что в items_look.gd.
## Одна модель на всё: в мире, в руке и на картинке в ячейке. Стоит вдоль Y, середина в нуле, высота около 1.

const Look := preload("res://scripts/items_look.gd")
const Trees := preload("res://scripts/trees.gd")
const Magic := preload("res://scripts/magic_look.gd")
## Суперредкие: у них свой материал со светящимися прожилками и сияние вокруг (scripts/magic_look.gd).
const MAGIC := ["dragonpepper", "ember", "mittens", "compass", "cloud", "bird", "bird_held"]
## Светятся только частями (альфа в цвете вершин < 1): лёд у сосульки, иней у кирки. Сила свечения — GLOW_E.
const PART_GLOW := {"icicle": 0.15, "icicle_lit": 2.6, "pickaxe": 0.9}
const MEAT := Color(0.36, 0.13, 0.08)
const MEAT_2 := Color(0.52, 0.21, 0.12)
const CHOCO := Color(0.36, 0.19, 0.11)
const PEPPER := Color(0.74, 0.14, 0.08)        # сушёный красный
const DRAGON := Color(0.16, 0.08, 0.20)        # чёрно-фиолетовый
const DRAGON_2 := Color(0.30, 0.14, 0.36)
const ICE := Color(0.62, 0.86, 0.98)
const ICE_GLOW := Color(0.55, 0.92, 1.0)
const JELLY := Color(0.86, 0.16, 0.30)         # ягодное
const JELLY_2 := Color(0.62, 0.05, 0.18)
const MALLOW := Color(0.99, 0.97, 0.93)
const TOAST := Color(0.80, 0.50, 0.20)
const CRYSTAL := Color(0.70, 0.88, 1.0)        # иней на зачарованных ледорубах
const CRYSTAL_2 := Color(0.50, 0.80, 1.0)
const FROST := Color(0.75, 0.93, 1.0)
# походное снаряжение прошлых искателей — как компас: латунь, кожа, бумага, бечёвка, шерсть
const BRASS := Color(0.84, 0.64, 0.30)
const LEATHER := Color(0.50, 0.31, 0.16)
const STITCH := Color(0.92, 0.80, 0.56)
const PAPER := Color(0.93, 0.87, 0.72)
const KRAFT := Color(0.74, 0.54, 0.31)
const FOIL := Color(0.80, 0.83, 0.87)
const TWINE := Color(0.80, 0.66, 0.42)
const CLOTH := Color(0.62, 0.33, 0.24)
const WOOL := Color(0.26, 0.15, 0.34)
const WOOL_2 := Color(0.38, 0.23, 0.48)
const LIGHT_E := 2.2           # сосулька светит так ярко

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
	if id == "boombox":
		return preload("res://scripts/boombox.gd").make(s, w)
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
		"icicle", "icicle_lit":
			_icicle(b)
		"dragonpepper":
			_dragon(b)
		"marshmallow":
			_marshmallow(b)
		"jelly":
			_jelly(b)
		"pickaxe":
			_pickaxe(b)
		"ember":
			_ember(b)
		"mittens":
			_mittens(b)
		"compass":
			_compass(b)
		"cloud":
			_cloud(b)
		"bird":
			_bird(b)
		"bird_held":
			_bird_held(b)
		"camera":
			_camera(b)
		"notebook":
			_notebook(b)
	if id in MAGIC or PART_GLOW.has(id):
		for i in b.v.size():
			b.v[i] *= s
		var mm := MeshInstance3D.new()
		var gm := Magic.glow_mat(Look.outline(w))
		if PART_GLOW.has(id):
			gm.set_shader_parameter("glow", PART_GLOW[id])
		mm.mesh = b.commit(gm)
		return mm
	var mi := _done(b, s, w, 0.3 if id in ["thermos", "pepper", "camera"] else (0.5 if id == "notebook" else (0.12 if id == "jelly" else 0.65)))
	var m := mi.mesh.surface_get_material(0) as StandardMaterial3D
	match id:
		"marshmallow":
			_glow(m, Color(1.0, 0.55, 0.2), 0.12)   # горячий — чуть тлеет
		"jelly":
			m.metallic_specular = 0.9                # глянцевое
	return mi

## Свечение поверх цвета вершин.
static func _glow(m: StandardMaterial3D, c: Color, e: float) -> void:
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = e
	m.metallic_specular = 0.8

## Свет у вещи (горящая сосулька) или null.
static func light(id: String) -> OmniLight3D:
	if id != "icicle_lit":
		return null
	var lt := OmniLight3D.new()
	lt.light_color = ICE_GLOW
	lt.light_energy = LIGHT_E
	lt.omni_range = 11.0
	lt.omni_attenuation = 1.2
	lt.shadow_enabled = false
	return lt

## То, что герой кладёт в рот. Термос не едят — из него пьют.
static func piece(id: String, w: float) -> MeshInstance3D:
	var b = Trees.Builder.new()
	match id:
		"chocolate":
			box(b, Vector3.ZERO, Vector3(0.5, 0.5, 0.22), CHOCO, CHOCO.lightened(0.1), 0.35)
		"pepper":
			_pepper(b)
		"dragonpepper":
			_dragon(b)
		"marshmallow":
			Look.ball(b, Vector3.ZERO, Vector3(0.42, 0.42, 0.42), MALLOW)
			Look.ball(b, Vector3(0, 0.12, 0), Vector3(0.40, 0.26, 0.40), TOAST)
		"jelly":
			box(b, Vector3.ZERO, Vector3(0.42, 0.40, 0.42), JELLY, JELLY_2, 0.55)
		_:
			_strip(b, Vector3.ZERO, 0.5, 0.0, 0.0)
	return _done(b, 0.11, w, 0.5)

static func juice(id: String) -> Color:
	return {"chocolate": CHOCO, "pepper": PEPPER, "dragonpepper": DRAGON, "marshmallow": MALLOW, "jelly": JELLY}.get(id, MEAT_2)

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

## Вяленое мясо: свёрток из вощёной бумаги, перевязан бечёвкой, сверху торчат полоски мяса.
static func _jerky(b) -> void:
	_strip(b, Vector3(-0.12, 0.16, 0.0), 0.30, -0.08, 0.0)
	_strip(b, Vector3(0.13, 0.13, 0.02), 0.28, 0.10, 1.7)
	_strip(b, Vector3(0.0, 0.20, 0.06), 0.32, 0.01, 3.1)
	# бумажный кулёк: снизу шире, сверху смят и раскрыт
	b._ball(3, func(p: Vector3) -> Vector3:
		var m := maxf(absf(p.x), maxf(absf(p.y), absf(p.z)))
		var q := (p / m).lerp(p, 0.35)
		var t := q.y * 0.5 + 0.5                        # 0 низ … 1 верх
		var wide := 1.0 - 0.12 * t + 0.05 * sin(q.x * 9.0 + q.z * 5.0) * t
		var y := -0.22 + q.y * 0.28 + 0.05 * sin(q.x * 7.0) * smoothstep(0.7, 1.0, t)
		return Vector3(q.x * 0.31 * wide, y, q.z * 0.17 * wide),
		func(_q: Vector3, p: Vector3) -> Color:
			var crease := 0.5 + 0.5 * sin(p.x * 13.0 + p.y * 4.0)
			return PAPER.darkened(0.12).lerp(PAPER, 0.35 + 0.4 * (p.y * 0.5 + 0.5) + 0.25 * crease))
	# бечёвка в два витка и узелок спереди
	for y in [-0.24, -0.17]:
		var path := []
		var rad := []
		var col := []
		for i in 33:
			var a := TAU * i / 32.0
			path.append(Vector3(cos(a) * 0.305, y, sin(a) * 0.168))
			rad.append(0.018)
			col.append(TWINE if i % 4 < 2 else TWINE.darkened(0.18))
		Look.tube(b, path, rad, col, 6)
	Look.ball(b, Vector3(0.0, -0.205, 0.175), Vector3(0.04, 0.035, 0.03), TWINE)
	for sx in [-1.0, 1.0]:
		Look.tube(b, [Vector3(0.0, -0.21, 0.18), Vector3(sx * 0.04, -0.27, 0.19), Vector3(sx * 0.05, -0.33, 0.185)], [0.015, 0.013, 0.0], [TWINE, TWINE, TWINE.darkened(0.2)], 5)

## Шоколад: плитка в обёртке из коричневой бумаги, фольга надорвана, на обёртке штамп-колокольчик.
static func _chocolate(b) -> void:
	box(b, Vector3(0, 0.10, 0), Vector3(0.31, 0.38, 0.055), CHOCO.darkened(0.15), CHOCO, 0.12)
	for i in 2:
		for j in 2:
			box(b, Vector3(-0.15 + 0.30 * i, 0.15 + 0.23 * j, 0.0), Vector3(0.13, 0.10, 0.10), CHOCO, CHOCO.lightened(0.14), 0.3)
	# рваная фольга
	box(b, Vector3(0, -0.01, 0), Vector3(0.335, 0.07, 0.105), FOIL, FOIL.lightened(0.25), 0.15,
		func(q: Vector3) -> Vector3: return q + Vector3(0, 0.035 * sin(q.x * 38.0) * smoothstep(-0.02, 0.06, q.y), 0))
	# обёртка — крафт-бумага
	box(b, Vector3(0, -0.25, 0), Vector3(0.345, 0.25, 0.12), KRAFT.darkened(0.12), KRAFT, 0.15)
	box(b, Vector3(0, -0.26, 0), Vector3(0.20, 0.12, 0.128), PAPER, PAPER.lightened(0.1), 0.5)
	# латунный колокольчик-штамп
	var prof := []
	var c := []
	for q in [[0.0005, 0.06, BRASS], [0.03, 0.05, BRASS], [0.045, 0.0, BRASS], [0.07, -0.06, BRASS.lightened(0.15)], [0.0005, -0.06, BRASS.darkened(0.2)]]:
		prof.append(Vector2(q[0], q[1]))
		c.append(q[2])
	var o: int = b.v.size()
	Look.lathe(b, prof, c, 16)
	for i in range(o, b.v.size()):
		var v: Vector3 = b.v[i]
		b.v[i] = Vector3(v.x, -0.24 + v.y, 0.14 + v.z * 0.25)
	Look.ball(b, Vector3(0, -0.315, 0.142), Vector3(0.018, 0.018, 0.01), BRASS.darkened(0.3))

## Термос: старая жестяная фляга в кожаном чехле со строчкой, латунная крышка-кружка, кожаная ручка.
static func _thermos(b) -> void:
	var tin := Color(0.34, 0.42, 0.32)     # старая армейская эмаль
	var tin2 := Color(0.44, 0.53, 0.40)
	var prof := []
	var col := []
	for q in [[0.0005, 0.50, BRASS.darkened(0.1)], [0.12, 0.498, BRASS], [0.155, 0.48, BRASS], [0.165, 0.44, BRASS.lightened(0.1)], [0.165, 0.30, BRASS], [0.17, 0.285, BRASS.darkened(0.25)],
			[0.15, 0.27, tin], [0.17, 0.24, tin2], [0.215, 0.17, tin2], [0.225, 0.10, tin],
			[0.226, 0.09, LEATHER.darkened(0.2)], [0.24, 0.08, LEATHER], [0.242, -0.24, LEATHER], [0.24, -0.26, LEATHER.darkened(0.2)], [0.226, -0.27, tin],
			[0.226, -0.42, tin], [0.21, -0.48, tin.darkened(0.2)], [0.15, -0.5, tin.darkened(0.3)], [0.0005, -0.5, tin.darkened(0.3)]]:
		prof.append(Vector2(q[0], q[1]))
		col.append(q[2])
	Look.lathe(b, prof, col, 32)
	# строчка по краям чехла
	for y in [0.055, -0.225]:
		for k in 18:
			var a := TAU * k / 18.0
			Look.ball(b, Vector3(cos(a) * 0.244, y, sin(a) * 0.244), Vector3(0.012, 0.016, 0.012), STITCH)
	# кожаный ремешок-ручка сбоку
	var path := []
	var rad := []
	col = []
	for i in 13:
		var a := PI * i / 12.0
		path.append(Vector3(0.23 + sin(a) * 0.15, 0.05 - (1.0 - cos(a)) * 0.13, 0))
		rad.append(0.034)
		col.append(LEATHER.darkened(0.1))
	Look.tube(b, path, rad, col, 8)

## Перчик: сушёный, красный, морщинистый, хвостик перевязан бечёвкой с петелькой.
static func _pepper(b) -> void:
	var path := []
	var rad := []
	var col := []
	for i in 19:
		var t := i / 18.0
		path.append(Vector3(0.20 * t * t * t - 0.03, 0.27 - 0.74 * t, 0.05 * sin(t * PI)))
		rad.append(0.0 if i == 0 or i == 18 else 0.15 * pow(sin(PI * clampf(0.16 + 0.84 * t, 0.0, 1.0)), 0.6) * (1.0 - 0.30 * t) * (1.0 + 0.04 * sin(t * 13.0)))
		col.append(PEPPER.lerp(PEPPER.darkened(0.2), 0.25 + 0.25 * sin(t * 13.0)).lerp(Color(0.55, 0.10, 0.06), t * 0.5))
	Look.tube(b, path, rad, col, 16)
	var st := Color(0.30, 0.36, 0.14)
	Look.ball(b, Vector3(-0.03, 0.265, 0), Vector3(0.11, 0.05, 0.11), st)
	Look.tube(b, [Vector3(-0.03, 0.27, 0), Vector3(-0.04, 0.36, 0), Vector3(-0.08, 0.44, 0), Vector3(-0.09, 0.445, 0)], [0.04, 0.034, 0.04, 0.0], [st, st, st, Look.CUT], 8)
	# бечёвка: виток на хвостике и петелька вверх
	var lp := []
	var lr := []
	var lc := []
	for i in 17:
		var a := TAU * i / 16.0
		lp.append(Vector3(-0.035 + cos(a) * 0.05, 0.33, sin(a) * 0.05))
		lr.append(0.015)
		lc.append(TWINE)
	Look.tube(b, lp, lr, lc, 5)
	lp = []
	lr = []
	lc = []
	for i in 13:
		var a := PI * i / 12.0
		lp.append(Vector3(0.015 + sin(a) * 0.07, 0.33 + (1.0 - cos(a)) * 0.08, 0.0))
		lr.append(0.013)
		lc.append(TWINE)
	Look.tube(b, lp, lr, lc, 5)

## Сосулька-факел: ледяной клинок остриём вверх, низ обмотан тряпкой и бечёвкой, чтобы держать.
## Лёд светится (альфа в цвете вершин < 1), тряпка — нет.
static func _icicle(b) -> void:
	var path := []
	var rad := []
	var col := []
	for i in 21:
		var t := i / 20.0
		path.append(Vector3(0.02 * sin(t * 5.0), -0.30 + t * 0.80, 0.015 * cos(t * 4.0)))
		rad.append(0.0 if i == 20 else (0.10 if i == 0 else 0.13 * pow(1.0 - t, 0.75) * (1.0 + 0.13 * sin(t * 21.0))))
		var c := ICE.lerp(Color(0.84, 0.94, 1.0), t)
		c.a = 0.35 + 0.3 * t
		col.append(c)
	Look.tube(b, path, rad, col, 14)
	# наплывы льда по бокам
	for q in [[Vector3(0.10, 0.05, 0.02), 0.20], [Vector3(-0.09, -0.05, -0.03), 0.16]]:
		var at: Vector3 = q[0]
		var l: float = q[1]
		var c := Color(ICE, 0.45)
		Look.tube(b, [at, at + Vector3(signf(at.x) * 0.03, l * 0.5, 0), at + Vector3(signf(at.x) * 0.04, l, 0)], [0.05, 0.03, 0.0], [c, c, Color(0.93, 0.98, 1.0, 0.5)], 8)
	# тряпичная обмотка
	var prof := []
	var pc := []
	for i in 9:
		var t := i / 8.0
		var y := -0.18 - t * 0.32
		prof.append(Vector2(0.115 + 0.012 * sin(t * 18.0), y))
		pc.append(CLOTH.lerp(CLOTH.darkened(0.25), 0.5 + 0.5 * sin(t * 18.0)))
	prof[0] = Vector2(0.0005, -0.17)
	prof[8] = Vector2(0.0005, -0.50)
	prof.insert(1, Vector2(0.10, -0.17))
	pc.insert(1, CLOTH)
	prof.insert(prof.size() - 1, Vector2(0.10, -0.50))
	pc.insert(pc.size() - 1, CLOTH.darkened(0.3))
	Look.lathe(b, prof, pc, 14)
	for y in [-0.22, -0.34, -0.46]:
		Look.ring(b, y, 0.122, 0.014, TWINE)

## Маршмеллоу на строганой палочке: пухлый белый цилиндрик с мягкими краями, бока слегка подрумянены пятнами,
## сверху из него торчит кончик палочки.
static func _marshmallow(b) -> void:
	Look.tube(b, [Vector3(0, -0.5, 0), Vector3(0.012, -0.1, 0), Vector3(0, 0.47, 0)], [0.03, 0.028, 0.02], [Look.DRY, Look.DRY_2, Look.CUT], 6)
	Look.ball(b, Vector3(0.026, -0.22, 0.0), Vector3(0.02, 0.03, 0.02), Look.BARK)
	Look.tube(b, [Vector3(0, -0.5, 0), Vector3(0, -0.36, 0)], [0.034, 0.034], [Look.BARK, Look.BARK], 6)
	b._ball(3, func(p: Vector3) -> Vector3:
		var q := p.normalized()
		var y := q.y
		var flat := Vector2(q.x, q.z)
		var rr := flat.length()
		var dir := flat / rr if rr > 0.0001 else Vector2.ZERO
		# скруглённый цилиндр: бока почти прямые, края мягкие
		var side := pow(maxf(0.0, 1.0 - pow(absf(y), 5.0)), 0.2)
		var r := 0.17 * side * (1.0 + 0.03 * sin(atan2(q.z, q.x) * 3.0 + y * 2.0))
		return Vector3(dir.x * r, 0.25 + y * 0.15, dir.y * r),
		func(_q: Vector3, p: Vector3) -> Color:
			var q := p.normalized()
			var a := atan2(q.z, q.x)
			var patch := smoothstep(0.35, 0.9, 0.5 + 0.5 * sin(a * 2.0 + 0.7) * cos(q.y * 2.5)) * smoothstep(-0.6, 0.4, q.y)
			var top := smoothstep(0.75, 1.0, q.y) * 0.35
			return MALLOW.lerp(Color(0.93, 0.74, 0.46), patch * 0.85).lerp(Color(0.97, 0.88, 0.72), top))

## Прыгучее желе: настоящее желе из формочки — ягодная горка с рёбрышками, глянцевая, сверху ягодка,
## стоит на жестяной тарелочке.
static func _jelly(b) -> void:
	var tin := Color(0.70, 0.74, 0.78)
	var prof := []
	var c := []
	for q in [[0.0005, 0.30, JELLY.lightened(0.35)], [0.10, 0.295, JELLY.lightened(0.3)], [0.17, 0.27, JELLY.lightened(0.2)], [0.21, 0.20, JELLY.lightened(0.1)], [0.235, 0.10, JELLY],
			[0.27, -0.02, JELLY], [0.30, -0.16, JELLY.darkened(0.1)], [0.31, -0.24, JELLY.darkened(0.2)], [0.0005, -0.24, JELLY.darkened(0.3)]]:
		prof.append(Vector2(q[0], q[1]))
		c.append(q[2])
	var o: int = b.v.size()
	Look.lathe(b, prof, c, 40)
	# рёбрышки формочки
	for i in range(o, b.v.size()):
		var v: Vector3 = b.v[i]
		var a := atan2(v.z, v.x)
		var k := 1.0 + 0.07 * cos(a * 8.0) * smoothstep(0.29, 0.12, v.y)
		b.v[i] = Vector3(v.x * k, v.y, v.z * k)
	# блик
	Look.tube(b, [Vector3(-0.10, 0.25, 0.14), Vector3(-0.18, 0.12, 0.17), Vector3(-0.24, -0.05, 0.18)], [0.012, 0.02, 0.0], [Color.WHITE, Color(1, 0.85, 0.9), JELLY], 6)
	# ягодка с листиком
	Look.ball(b, Vector3(0, 0.36, 0), Vector3(0.065, 0.065, 0.065), JELLY_2)
	Look.ball(b, Vector3(0.025, 0.39, 0.03), Vector3(0.015, 0.012, 0.012), Color(1, 0.7, 0.75))
	Look.tube(b, [Vector3(0, 0.42, 0), Vector3(0.05, 0.46, 0.0)], [0.02, 0.0], [Look.LEAF_C, Look.LEAF_C], 6)
	# жестяная тарелочка
	prof = []
	c = []
	for q in [[0.0005, -0.24, tin], [0.33, -0.24, tin.lightened(0.1)], [0.40, -0.22, tin.lightened(0.2)], [0.41, -0.26, tin], [0.34, -0.30, tin.darkened(0.2)], [0.0005, -0.30, tin.darkened(0.25)]]:
		prof.append(Vector2(q[0], q[1]))
		c.append(q[2])
	Look.lathe(b, prof, c, 28)

## Магическая кирка: старый ледоруб — деревянная рукоять в кожаных обмотках, железная головка с инеем на кромках.
## Иней светится (альфа в цвете вершин).
static func _pickaxe(b) -> void:
	var iron := Color(0.38, 0.42, 0.48)
	var iron2 := Color(0.55, 0.60, 0.66)
	Look.tube(b, [Vector3(0, -0.5, 0), Vector3(0.01, 0.0, 0), Vector3(0, 0.36, 0)], [0.036, 0.034, 0.032], [Look.WOOD.darkened(0.2), Look.WOOD, Look.WOOD.lightened(0.05)], 10)
	Look.ball(b, Vector3(0, -0.47, 0), Vector3(0.045, 0.06, 0.045), iron)
	for y in [-0.36, -0.29, -0.22, -0.15]:
		Look.ring(b, y, 0.037, 0.016, LEATHER)
	# головка: клюв в одну сторону, лопатка в другую, обе с инеем на кромке
	var path := []
	var rad := []
	var col := []
	for i in 9:
		var t := i / 8.0
		path.append(Vector3(0.40 * t, 0.40 - 0.14 * t * t, 0))
		rad.append(0.0 if i == 8 else 0.065 * (1.0 - 0.75 * t))
		col.append(iron.lerp(Color(FROST, 0.3), smoothstep(0.55, 1.0, t)))
	Look.tube(b, path, rad, col, 6)
	box(b, Vector3(-0.24, 0.40, 0), Vector3(0.17, 0.05, 0.075), iron, iron2, 0.25,
		func(q: Vector3) -> Vector3: return q + Vector3(0, -0.12 * pow(maxf(0.0, -q.x - 0.07) / 0.34, 2.0), (q.z) * (1.0 + (-q.x - 0.07) * 1.6) - q.z))
	Look.ball(b, Vector3(-0.41, 0.375, 0), Vector3(0.025, 0.05, 0.10), Color(FROST, 0.3))
	Look.ball(b, Vector3(0, 0.40, 0), Vector3(0.085, 0.10, 0.08), iron2)

# ---------- суперредкие ----------
## Драконий перчик: чёрно-фиолетовый, перекрученный, по нему ползут ядовито-зелёные трещины, хвостик — сухая когтистая лапка.
static func _dragon(b) -> void:
	b._ball(4, func(p: Vector3) -> Vector3:
		var q := p.normalized()
		var t := 0.5 - 0.5 * q.y                     # 0 у хвостика … 1 кончик
		var c := Vector3(0.24 * sin(t * 2.4) * t, 0.30 - 0.76 * t, 0.05 * sin(t * PI))
		var r := 0.16 * pow(sin(PI * clampf(0.10 + 0.9 * t, 0.0, 1.0)), 0.55) * (1.0 - 0.5 * t)
		var a := atan2(q.z, q.x) + t * 4.0          # перекручен
		var ribs := 1.0 + 0.12 * cos(a * 4.0)
		var d := Vector2(q.x, q.z).normalized() * r * ribs
		return c + Vector3(d.x, 0.0, d.y),
		func(_q: Vector3, p: Vector3) -> Color:
			var q := p.normalized()
			var t := 0.5 - 0.5 * q.y
			var a := atan2(q.z, q.x) + t * 4.0
			var v := absf(sin(a * 2.0 + sin(t * 17.0) * 1.3)) * absf(sin(t * 9.0 + a))
			var crack := 1.0 - smoothstep(0.03, 0.12, v)
			var c := DRAGON.lerp(DRAGON_2, 0.5 + 0.5 * cos(a * 4.0)).lerp(Color(Magic.TEAL, 0.0), crack)
			c.a = 1.0 - crack
			return c)
	var st := Color(0.12, 0.16, 0.10)
	Look.ball(b, Vector3(0, 0.30, 0), Vector3(0.11, 0.05, 0.11), st)
	# когтистая лапка
	for k in 3:
		var a := TAU * k / 3.0 + 0.3
		var d := Vector3(cos(a), 0, sin(a))
		Look.tube(b, [Vector3(0, 0.31, 0) + d * 0.04, Vector3(0, 0.38, 0) + d * 0.08, Vector3(0, 0.45, 0) + d * 0.07, Vector3(0, 0.47, 0) + d * 0.02],
			[0.03, 0.022, 0.014, 0.0], [st, st, st.lightened(0.15), Color(0.85, 0.80, 0.70)], 6)

## Негаснущий уголёк: бугристый чёрный кусок, по нему бегут трещинки — светятся ядовито-зелёным и фиолетовым.
static func _ember(b) -> void:
	b._ball(3, func(p: Vector3) -> Vector3:
		var q := p.normalized()
		var bump := 1.0 + 0.13 * sin(q.x * 5.0 + q.y * 3.0) * cos(q.z * 4.0 - q.x * 2.0) + 0.07 * sin(q.y * 11.0 + q.z * 7.0)
		return q * Vector3(0.42, 0.36, 0.40) * bump,
		func(_q: Vector3, p: Vector3) -> Color:
			var q := p.normalized()
			var v := absf(sin(q.x * 9.0 + q.y * 6.0 + 1.0) * sin(q.z * 8.0 - q.y * 5.0))
			var vein := 1.0 - smoothstep(0.08, 0.22, v)
			var hot := Magic.TEAL.lerp(Magic.VIOLET, smoothstep(-0.3, 0.6, q.y))
			var c := Color(0.11, 0.09, 0.12).lerp(hot, vein)
			c.a = 1.0 - vein
			return c)

## Рукавицы горного деда: старые вязаные варежки тёмно-фиолетовой шерсти, светлые манжеты, связаны шнурком.
## На тыльной стороне вышита ёлочка ядовито-зелёной ниткой — она светится.
static func _mittens(b) -> void:
	for sx in [-1.0, 1.0]:
		var x: float = sx * 0.21
		var bend := func(q: Vector3) -> Vector3: return q + Vector3(sx * 0.03 * q.y, 0, 0)
		# ладонь: вязка — поперечные рубчики
		b._ball(3, func(p: Vector3) -> Vector3:
			var m := maxf(absf(p.x), maxf(absf(p.y), absf(p.z)))
			var q := Vector3(x, 0.08, 0) + (p / m).lerp(p, 0.7) * Vector3(0.17, 0.27, 0.09)
			return bend.call(q),
			func(q: Vector3, _p: Vector3) -> Color:
				var rib := 0.5 + 0.5 * sin(q.y * 70.0 + sin(q.x * 40.0) * 1.5)
				return WOOL.lerp(WOOL_2, rib * 0.6))
		# большой палец
		Look.tube(b, [Vector3(x - sx * 0.14, -0.02, 0.0), Vector3(x - sx * 0.22, 0.10, 0.0), Vector3(x - sx * 0.22, 0.17, 0.0)], [0.075, 0.065, 0.0], [WOOL, WOOL_2, WOOL_2], 10)
		# манжета в рубчик
		b._ball(3, func(p: Vector3) -> Vector3:
			var m := maxf(absf(p.x), maxf(absf(p.y), absf(p.z)))
			return Vector3(x, -0.26, 0) + (p / m).lerp(p, 0.5) * Vector3(0.18, 0.09, 0.10),
			func(q: Vector3, _p: Vector3) -> Color:
				return Color(0.90, 0.85, 0.74).lerp(Color(0.78, 0.72, 0.60), 0.5 + 0.5 * sin(q.x * 90.0)))
		# ёлочка: стебель и три пары веточек, светится
		var g := Color(Magic.TEAL, 0.0)
		var z := 0.095
		Look.tube(b, [Vector3(x, -0.06, z), Vector3(x, 0.25, z)], [0.012, 0.012], [g, g], 5)
		for k in 3:
			var y := 0.0 + k * 0.08
			for s2 in [-1.0, 1.0]:
				Look.tube(b, [Vector3(x, y + 0.05, z), Vector3(x + s2 * 0.07, y, z - 0.005)], [0.011, 0.009], [g, g], 5)
	# шнурок между манжетами
	var path := []
	var rad := []
	var col := []
	for i in 13:
		var t := i / 12.0
		path.append(Vector3(lerpf(-0.21, 0.21, t), -0.33 - sin(t * PI) * 0.10, -0.02))
		rad.append(0.014)
		col.append(Color(0.80, 0.74, 0.62))
	Look.tube(b, path, rad, col, 5)

## Древесный компас: латунная оправа со светящимся кольцом, светлый циферблат. Стрелку (веточку) рисует needle().
static func _compass(b) -> void:
	var brass := Color(0.84, 0.64, 0.30)
	var brass2 := Color(0.62, 0.44, 0.20)
	var face := Color(0.95, 0.91, 0.80)
	var prof := []
	var col := []
	for q in [[0.0005, -0.16, brass2], [0.40, -0.16, brass2], [0.47, -0.10, brass], [0.49, 0.02, brass], [0.47, 0.10, brass.lightened(0.2)], [0.42, 0.11, brass],
			[0.40, 0.03, face.darkened(0.1)], [0.36, 0.03, face], [0.31, 0.03, Color(Magic.TEAL, 0.0)], [0.27, 0.03, Color(Magic.VIOLET, 0.0)], [0.24, 0.03, face], [0.0005, 0.03, face]]:
		prof.append(Vector2(q[0], q[1]))
		col.append(q[2])
	prof.reverse()             # как у термоса: сверху вниз
	col.reverse()
	Look.lathe(b, prof, col, 32)
	# ушко для шнурка
	var path := []
	var rad := []
	var c2 := []
	for i in 13:
		var a := PI * (i / 12.0 - 0.5)
		path.append(Vector3(0.49 + cos(a) * 0.09, 0.0, sin(a) * 0.09))
		rad.append(0.028)
		c2.append(brass)
	Look.tube(b, path, rad, c2, 8)

## Стрелка компаса — живая веточка с листком на конце (вдоль -Z). Лист — отдельно: его цвет меняется (зелёный / золотой).
static func needle(s: float, w: float) -> Array:
	var b = Trees.Builder.new()
	# вся веточка с листком помещается внутри циферблата (радиус 0.40), ничего не торчит за оправу
	Look.tube(b, [Vector3(0, 0, 0.17), Vector3(0.015, 0, 0.0), Vector3(-0.008, 0, -0.13), Vector3(0, 0, -0.17)], [0.026, 0.03, 0.022, 0.0], [Look.BARK, Look.BARK_2, Look.BARK, Look.BARK], 8)
	Look.ball(b, Vector3(0, 0.0, 0), Vector3(0.042, 0.042, 0.042), Look.BARK_2)
	for i in b.v.size():
		b.v[i] *= s
	var twig := MeshInstance3D.new()
	twig.mesh = b.commit(Look.paint(w))
	var lb = Trees.Builder.new()
	lb._ball(2, func(p: Vector3) -> Vector3:
		var q := p.normalized()
		var wdt := 0.09 * sqrt(maxf(0.0, 1.0 - q.z * q.z))
		return Vector3(q.x * wdt, q.y * 0.02, q.z * 0.11 - 0.27),
		func(_q: Vector3, _p: Vector3) -> Color: return Color.WHITE)
	for i in lb.v.size():
		lb.v[i] *= s
	var leaf_m := StandardMaterial3D.new()
	leaf_m.albedo_color = Look.LEAF_C
	leaf_m.emission_enabled = true
	leaf_m.emission = Look.LEAF_C
	leaf_m.emission_energy_multiplier = 0.3
	leaf_m.next_pass = Look.outline(w)
	var leaf := MeshInstance3D.new()
	leaf.mesh = lb.commit(leaf_m)
	var n := Node3D.new()
	n.add_child(twig)
	n.add_child(leaf)
	return [n, leaf_m, leaf]

## Ручное облачко: маленькая грозовая туча — серо-фиолетовые клубы, тёмное брюхо, под ним зелёная молния;
## вниз свисает бечёвка с деревянной палочкой-ручкой.
static func _cloud(b) -> void:
	for q in [[Vector3(0, 0.08, 0), 0.30], [Vector3(-0.28, 0.0, 0.02), 0.22], [Vector3(0.29, 0.01, -0.02), 0.24], [Vector3(0.10, 0.25, 0.04), 0.21],
			[Vector3(-0.13, 0.22, -0.05), 0.19], [Vector3(0.02, 0.02, 0.18), 0.2], [Vector3(-0.02, 0.04, -0.17), 0.2]]:
		var at: Vector3 = q[0]
		var rr: float = q[1]
		b._ball(2, func(p: Vector3) -> Vector3: return at + p.normalized() * rr * (1.0 + 0.06 * sin(p.x * 7.0 + p.z * 5.0)),
			func(qq: Vector3, _p: Vector3) -> Color:
				var under := 1.0 - smoothstep(-0.14, 0.10, qq.y)
				return Color(0.50, 0.47, 0.60).lerp(Color(0.66, 0.63, 0.76), smoothstep(0.1, 0.45, qq.y)).lerp(Color(0.18, 0.15, 0.25), under * 0.9))
	# молния
	var g := Color(Magic.TEAL, 0.0)
	Look.tube(b, [Vector3(0.10, -0.10, 0.05), Vector3(0.05, -0.20, 0.06), Vector3(0.12, -0.24, 0.06), Vector3(0.06, -0.36, 0.07)], [0.022, 0.02, 0.018, 0.0], [g, g, g, g], 5)
	# бечёвка и палочка-ручка
	Look.tube(b, [Vector3(0, -0.12, 0), Vector3(0.03, -0.3, 0), Vector3(-0.02, -0.46, 0)], [0.012, 0.012, 0.012], [TWINE, TWINE, TWINE], 5)
	Look.tube(b, [Vector3(-0.09, -0.47, 0), Vector3(0.05, -0.475, 0)], [0.024, 0.024], [Look.WOOD, Look.WOOD], 6)

## Птица-крикун: пухлая тёмная горная птичка, похожая на совёнка — тёмно-серое оперение с фиолетовым отливом,
## светлое брюшко, взъерошенный хохолок. Глаза светятся ядовито-зелёным. Смотрит вдоль -Z, лапки внизу.
const BIRD := Color(0.19, 0.16, 0.24)
const BIRD_2 := Color(0.33, 0.28, 0.40)
const BIRD_BELLY := Color(0.82, 0.76, 0.66)
const BIRD_BEAK := Color(0.88, 0.60, 0.22)
## held — птица в кулаке: крылья плотно прижаты, хвост опущен вниз (торчит из-под кулака), лапок не видно.
static func _bird(b, held := false) -> void:
	# тело: на брюшке крапинки
	b._ball(3, func(p: Vector3) -> Vector3: return Vector3(0, -0.06, 0.06) + p.normalized() * Vector3(0.30, 0.30, 0.36),
		func(q: Vector3, _p: Vector3) -> Color:
			var belly := smoothstep(0.0, -0.6, q.y + q.z * 0.6)
			var dots := smoothstep(0.85, 0.95, sin(q.x * 60.0) * sin(q.y * 55.0)) * belly
			return BIRD.lerp(BIRD_2, 0.5 + 0.5 * q.y).lerp(BIRD_BELLY, belly).lerp(BIRD_2, dots * 0.7))
	# голова — большая, как у совёнка
	b._ball(3, func(p: Vector3) -> Vector3: return Vector3(0, 0.22, -0.15) + p.normalized() * Vector3(0.23, 0.21, 0.21),
		func(q: Vector3, _p: Vector3) -> Color: return BIRD_2.lerp(BIRD_BELLY.darkened(0.15), smoothstep(-0.25, -0.75, q.y + q.z * 0.3) * 0.6))
	# светлые «очки» вокруг глаз
	for sx in [-1.0, 1.0]:
		Look.ball(b, Vector3(sx * 0.10, 0.25, -0.31), Vector3(0.085, 0.085, 0.03), BIRD_BELLY)
	# клюв крючком
	Look.tube(b, [Vector3(0, 0.20, -0.34), Vector3(0, 0.18, -0.41), Vector3(0, 0.13, -0.44)], [0.045, 0.03, 0.0], [BIRD_BEAK, BIRD_BEAK, BIRD_BEAK.darkened(0.3)], 8)
	# глаза: светящаяся зелёная радужка, чёрный зрачок
	for sx in [-1.0, 1.0]:
		Look.ball(b, Vector3(sx * 0.10, 0.255, -0.335), Vector3(0.05, 0.05, 0.02), Color(Magic.TEAL, 0.0))
		Look.ball(b, Vector3(sx * 0.10, 0.255, -0.352), Vector3(0.022, 0.026, 0.01), Color(0.03, 0.02, 0.04))
	# хохолок: взъерошенные тёмные пёрышки
	for k in 4:
		var a := (k - 1.5) * 0.32
		var root := Vector3(sin(a) * 0.06, 0.40, -0.13)
		Look.tube(b, [root, root + Vector3(sin(a) * 0.05, 0.09, 0.04), root + Vector3(sin(a) * 0.10, 0.14, 0.12)], [0.032, 0.022, 0.0],
			[BIRD_2, BIRD, BIRD.darkened(0.3)], 6)
	# крылья: прижаты к бокам, кончики темнее (в кулаке — короче, не выходят за тельце)
	var wl := 0.14 if held else 0.27
	var wx := 0.25 if held else 0.28
	for sx in [-1.0, 1.0]:
		b._ball(2, func(p: Vector3) -> Vector3:
			var q := p.normalized()
			return Vector3(sx * (wx + q.x * sx * 0.05), -0.02 + q.y * 0.17 + q.z * 0.06, 0.10 + q.z * wl),
			func(q: Vector3, _p: Vector3) -> Color: return BIRD_2.lerp(BIRD.darkened(0.3), smoothstep(0.2, 0.95, q.z)))
	# хвост
	if held:
		# опущен вниз — торчит из-под кулака
		for k in 3:
			var x := (k - 1) * 0.08
			Look.tube(b, [Vector3(x * 0.4, -0.28, 0.12), Vector3(x, -0.44, 0.16), Vector3(x * 1.3, -0.58, 0.20)], [0.06, 0.05, 0.0],
				[BIRD, BIRD_2, BIRD.darkened(0.3)], 6)
		return
	for k in 3:
		var x := (k - 1) * 0.09
		Look.tube(b, [Vector3(x * 0.4, -0.04, 0.36), Vector3(x, 0.03, 0.50), Vector3(x * 1.3, 0.09, 0.60)], [0.06, 0.05, 0.0],
			[BIRD, BIRD_2, BIRD.darkened(0.3)], 6)
	# лапки
	for sx in [-1.0, 1.0]:
		var top := Vector3(sx * 0.09, -0.30, 0.05)
		var foot := Vector3(sx * 0.09, -0.48, 0.02)
		Look.tube(b, [top, foot], [0.025, 0.02], [BIRD_BEAK, BIRD_BEAK], 6)
		for an in [-0.5, 0.0, 0.5]:
			Look.tube(b, [foot, foot + Vector3(sin(an) * 0.08, -0.01, -cos(an) * 0.08)], [0.018, 0.008], [BIRD_BEAK, BIRD_BEAK], 5)

## Птица в кулаке — своя форма, чтобы её можно было обхватить: тельце — пухлый цилиндрик (крылья прижаты,
## видны только цветом), сверху круглая голова с клювом, светящимися глазами и хохолком, снизу хвостик.
## Стоит вдоль Y, смотрит вдоль -Z.
static func _bird_held(b) -> void:
	# тельце
	b._ball(3, func(p: Vector3) -> Vector3:
		var q := p.normalized()
		var y := q.y
		var flat := Vector2(q.x, q.z)
		var rr := flat.length()
		var dir := flat / rr if rr > 0.0001 else Vector2.ZERO
		var side := pow(maxf(0.0, 1.0 - pow(absf(y), 4.0)), 0.25)
		var r := 0.22 * side * (1.0 - 0.10 * maxf(0.0, y))
		return Vector3(dir.x * r, -0.17 + y * 0.30, dir.y * r),
		func(q: Vector3, _p: Vector3) -> Color:
			var front := smoothstep(0.02, 0.18, -q.z) * smoothstep(0.17, 0.05, absf(q.x))
			var wing := smoothstep(0.10, 0.19, absf(q.x)) * smoothstep(0.08, -0.12, q.y)
			var c := BIRD_2.lerp(BIRD, 0.5 - q.y * 0.8).lerp(BIRD_BELLY, front)
			return c.lerp(BIRD.darkened(0.25), wing * 0.7))
	# голова
	b._ball(3, func(p: Vector3) -> Vector3: return Vector3(0, 0.25, -0.02) + p.normalized() * Vector3(0.20, 0.19, 0.19),
		func(q: Vector3, _p: Vector3) -> Color: return BIRD_2.lerp(BIRD_BELLY.darkened(0.15), smoothstep(0.12, 0.05, q.y) * smoothstep(0.0, -0.15, q.z) * 0.6))
	for sx in [-1.0, 1.0]:
		Look.ball(b, Vector3(sx * 0.085, 0.27, -0.165), Vector3(0.075, 0.075, 0.03), BIRD_BELLY)
		Look.ball(b, Vector3(sx * 0.085, 0.275, -0.19), Vector3(0.045, 0.045, 0.018), Color(Magic.TEAL, 0.0))
		Look.ball(b, Vector3(sx * 0.085, 0.275, -0.205), Vector3(0.02, 0.024, 0.008), Color(0.03, 0.02, 0.04))
	Look.tube(b, [Vector3(0, 0.22, -0.19), Vector3(0, 0.20, -0.26), Vector3(0, 0.15, -0.28)], [0.04, 0.026, 0.0], [BIRD_BEAK, BIRD_BEAK, BIRD_BEAK.darkened(0.3)], 8)
	for k in 3:
		var a := (k - 1) * 0.35
		var root := Vector3(sin(a) * 0.05, 0.42, 0.0)
		Look.tube(b, [root, root + Vector3(sin(a) * 0.04, 0.07, 0.03), root + Vector3(sin(a) * 0.08, 0.11, 0.09)], [0.028, 0.02, 0.0], [BIRD_2, BIRD, BIRD.darkened(0.3)], 6)
	# хвостик вниз-назад
	for k in 3:
		var x := (k - 1) * 0.06
		Look.tube(b, [Vector3(x * 0.4, -0.40, 0.12), Vector3(x, -0.50, 0.17), Vector3(x * 1.2, -0.58, 0.21)], [0.045, 0.04, 0.0], [BIRD, BIRD_2, BIRD.darkened(0.3)], 6)

# ---------- рюкзак прошлого искателя ----------
## Старый походный рюкзак: брезент, кожаные ремни с латунными пряжками, сверху скатка-одеяло, сбоку карман.
## open — клапан откинут, внутри темно (уже открыли). Стоит вдоль Y на земле: низ около -0.5, спинка к +Z.
const CANVAS := Color(0.47, 0.43, 0.30)
const CANVAS_2 := Color(0.58, 0.53, 0.38)
const BLANKET := Color(0.62, 0.22, 0.18)
static func pack(s: float, w: float, open := false) -> MeshInstance3D:
	var b = Trees.Builder.new()
	# мешок — пухлый, к низу шире
	b._ball(3, func(p: Vector3) -> Vector3:
		var m := maxf(absf(p.x), maxf(absf(p.y), absf(p.z)))
		var q := (p / m).lerp(p, 0.45)
		var t := q.y * 0.5 + 0.5
		var wide := 1.0 + 0.12 * (1.0 - t)
		return Vector3(q.x * 0.34 * wide, -0.12 + q.y * 0.36, q.z * 0.24 * wide + 0.02 * sin(q.x * 3.0)),
		func(_q: Vector3, p: Vector3) -> Color:
			var fold := 0.5 + 0.5 * sin(p.x * 9.0 + p.y * 3.0)
			return CANVAS.lerp(CANVAS_2, 0.3 + 0.4 * (p.y * 0.5 + 0.5)).darkened(0.08 * fold))
	if open:
		# горловина открыта: тёмное нутро
		Look.ball(b, Vector3(0, 0.23, -0.01), Vector3(0.26, 0.04, 0.17), Color(0.12, 0.10, 0.08))
		# клапан откинут назад и свисает по спинке
		box(b, Vector3(0, 0.10, 0.27), Vector3(0.30, 0.20, 0.03), CANVAS.darkened(0.1), CANVAS_2, 0.4,
			func(q: Vector3) -> Vector3: return q + Vector3(0, 0, 0.04 * (0.10 - q.y)))
	else:
		# клапан сверху и спереди
		box(b, Vector3(0, 0.17, -0.06), Vector3(0.32, 0.09, 0.21), CANVAS_2.darkened(0.05), CANVAS_2, 0.5,
			func(q: Vector3) -> Vector3: return q + Vector3(0, -0.5 * maxf(0.0, -q.z - 0.05) * 1.2, 0))
		# скатка-одеяло поверх
		var path := []
		var rad := []
		var col := []
		for i in 9:
			var t := i / 8.0
			path.append(Vector3(lerpf(-0.36, 0.36, t), 0.30, 0.02))
			rad.append(0.085 if i > 0 and i < 8 else 0.07)
			col.append(BLANKET.lerp(BLANKET.lightened(0.15), 0.5 + 0.5 * sin(t * 20.0)))
		Look.tube(b, path, rad, col, 12)
		for x in [-0.2, 0.2]:
			var lp := []
			var lr := []
			var lc := []
			for i in 13:
				var a := TAU * i / 12.0
				lp.append(Vector3(x, 0.30 + sin(a) * 0.095, 0.02 + cos(a) * 0.095))
				lr.append(0.018)
				lc.append(LEATHER)
			Look.tube(b, lp, lr, lc, 5)
	# два ремня спереди с латунными пряжками
	for x in [-0.15, 0.15]:
		Look.tube(b, [Vector3(x, 0.14, -0.27), Vector3(x, -0.02, -0.285), Vector3(x, -0.16, -0.28)], [0.02, 0.02, 0.02], [LEATHER, LEATHER, LEATHER.darkened(0.15)], 4)
		box(b, Vector3(x, -0.02, -0.295), Vector3(0.035, 0.028, 0.012), BRASS, BRASS.lightened(0.2), 0.3)
	# карман сбоку
	box(b, Vector3(0.37, -0.20, 0.0), Vector3(0.06, 0.13, 0.13), CANVAS.darkened(0.12), CANVAS, 0.6)
	# лямки сзади
	for x in [-0.14, 0.14]:
		Look.tube(b, [Vector3(x, 0.18, 0.25), Vector3(x * 1.1, 0.0, 0.31), Vector3(x, -0.30, 0.27)], [0.025, 0.026, 0.025], [LEATHER, LEATHER, LEATHER], 5)
	var mi := _done(b, s, w, 0.85)
	return mi

# ---------- фотоаппарат (20.12.2026) ----------
## Плёночная мыльница: пухлый мятный корпус с кремовой крышкой, кожаная накладка, большой объектив,
## окошко вспышки, красная кнопка затвора, ремешок на запястье. Ширина 1 (вдоль X), объектив смотрит в −Z.
const CAM_BODY := Color(0.38, 0.70, 0.68)
const CAM_BODY_2 := Color(0.52, 0.80, 0.76)
const CAM_TOP := Color(0.95, 0.89, 0.76)
const CAM_DARK := Color(0.16, 0.15, 0.17)
const CAM_SILVER := Color(0.78, 0.80, 0.83)
const CAM_GLASS := Color(0.12, 0.20, 0.34)
const CAM_RED := Color(0.90, 0.24, 0.20)
const CAM_LENS := Vector3(0.10, -0.04, -0.17)    # середина объектива на передней стенке
static func _camera(b) -> void:
	# корпус и кремовая крышка
	box(b, Vector3(0, -0.04, 0), Vector3(0.50, 0.26, 0.17), CAM_BODY.darkened(0.08), CAM_BODY_2, 0.42)
	box(b, Vector3(0, 0.22, 0), Vector3(0.48, 0.07, 0.165), CAM_TOP.darkened(0.06), CAM_TOP, 0.45)
	# кожаная накладка под пальцы (слева, если смотреть спереди)
	box(b, Vector3(-0.33, -0.06, -0.16), Vector3(0.14, 0.22, 0.025), LEATHER.darkened(0.15), LEATHER, 0.5)
	# объектив: серебряный тубус, тёмное кольцо, синее стекло с бликом
	var c := CAM_LENS
	var path := []
	var rad := []
	var col := []
	for q in [[0.0, 0.0005, CAM_DARK], [0.0, 0.215, CAM_DARK], [0.03, 0.225, CAM_SILVER.darkened(0.25)], [0.10, 0.215, CAM_SILVER],
			[0.16, 0.205, CAM_SILVER.lightened(0.1)], [0.19, 0.215, CAM_SILVER.lightened(0.2)], [0.215, 0.20, CAM_SILVER], [0.225, 0.17, CAM_DARK],
			[0.215, 0.135, CAM_DARK], [0.21, 0.13, CAM_GLASS], [0.20, 0.08, CAM_GLASS.lightened(0.15)], [0.195, 0.0005, CAM_GLASS.lightened(0.2)]]:
		path.append(c + Vector3(0, 0, -q[0]))
		rad.append(q[1])
		col.append(q[2])
	Look.tube(b, path, rad, col, 28)
	Look.ball(b, c + Vector3(-0.05, 0.05, -0.205), Vector3(0.035, 0.028, 0.01), Color(0.85, 0.93, 1.0))
	# окошко вспышки и окошко видоискателя спереди
	box(b, Vector3(0.33, 0.19, -0.165), Vector3(0.12, 0.05, 0.02), Color(0.86, 0.88, 0.92), Color.WHITE, 0.5)
	box(b, Vector3(-0.14, 0.19, -0.165), Vector3(0.06, 0.04, 0.02), CAM_GLASS, CAM_GLASS.lightened(0.2), 0.5)
	# сзади: глазок видоискателя и окошко счётчика кадров
	box(b, Vector3(-0.14, 0.19, 0.17), Vector3(0.07, 0.05, 0.03), CAM_DARK, CAM_DARK.lightened(0.15), 0.5)
	box(b, Vector3(0.25, -0.02, 0.165), Vector3(0.10, 0.06, 0.015), CAM_DARK, Color(0.95, 0.60, 0.25), 0.5)
	# кнопка затвора и колёсико перемотки
	Look.ball(b, Vector3(0.30, 0.30, 0.0), Vector3(0.065, 0.04, 0.065), CAM_RED)
	Look.ball(b, Vector3(-0.32, 0.29, 0.02), Vector3(0.08, 0.03, 0.08), CAM_DARK.lightened(0.1))
	# ремешок-петля на правом боку
	path = []
	rad = []
	col = []
	for i in 15:
		var a := PI * (i / 14.0 - 0.5)
		path.append(Vector3(0.50 + cos(a) * 0.10, 0.05 + sin(a) * 0.10, 0.0))
		rad.append(0.022)
		col.append(CAM_RED.darkened(0.3))
	Look.tube(b, path, rad, col, 8)

# ---------- записки путника (20.12.2026): потрёпанный блокнот в кожаной обложке ----------
const BOOK_COVER := Color(0.50, 0.25, 0.16)     # рыже-коричневая кожа
const BOOK_COVER_2 := Color(0.64, 0.35, 0.21)
const BOOK_RIBBON := Color(0.86, 0.22, 0.20)
const BOOK_BAND := Color(0.20, 0.15, 0.13)
## Стоит вдоль Y (высота 1), обложка смотрит в +Z, корешок слева (−X).
static func _notebook(b) -> void:
	# задняя и передняя обложки, корешок
	box(b, Vector3(0.0, 0.0, -0.078), Vector3(0.37, 0.5, 0.024), BOOK_COVER.darkened(0.2), BOOK_COVER, 0.3)
	box(b, Vector3(0.0, 0.0, 0.078), Vector3(0.37, 0.5, 0.024), BOOK_COVER.darkened(0.08), BOOK_COVER_2, 0.3)
	box(b, Vector3(-0.355, 0.0, 0.0), Vector3(0.035, 0.5, 0.098), BOOK_COVER.darkened(0.25), BOOK_COVER.darkened(0.05), 0.5)
	# пачка страниц, чуть неровная, и пара листков торчит сверху
	box(b, Vector3(0.015, 0.0, 0.0), Vector3(0.345, 0.475, 0.058), PAPER.darkened(0.12), PAPER, 0.2)
	var tilt := func(a: float, c: Vector3) -> Callable:
		return func(q: Vector3) -> Vector3: return c + (q - c).rotated(Vector3.BACK, a)
	box(b, Vector3(0.12, 0.47, 0.02), Vector3(0.11, 0.05, 0.004), PAPER.lightened(0.05), PAPER.lightened(0.15), 0.3, tilt.call(0.16, Vector3(0.12, 0.47, 0.02)))
	box(b, Vector3(-0.12, 0.475, -0.03), Vector3(0.07, 0.04, 0.004), Color(0.95, 0.84, 0.55), Color(0.98, 0.90, 0.62), 0.3, tilt.call(-0.2, Vector3(-0.12, 0.475, -0.03)))
	# латунные уголки на обложке
	for y in [-1.0, 1.0]:
		box(b, Vector3(0.335, 0.465 * y, 0.0), Vector3(0.045, 0.045, 0.106), BRASS.darkened(0.15), BRASS.lightened(0.1), 0.5)
	# резинка-застёжка поперёк обложки
	box(b, Vector3(0.24, 0.0, 0.106), Vector3(0.026, 0.505, 0.007), BOOK_BAND, BOOK_BAND.lightened(0.15), 0.5)
	box(b, Vector3(0.24, 0.0, -0.106), Vector3(0.026, 0.505, 0.007), BOOK_BAND, BOOK_BAND.lightened(0.15), 0.5)
	# наклейка «коровья шкура» (20.12.2026, по замечанию: прежнее круглое пятно читалось как череп): кремовый
	# прямоугольный ярлык, на нём одна большая неровная клякса у угла и одна маленькая наискосок — без «лица»
	var crm := Color(0.949, 0.902, 0.80)          # #F2E6CC
	var blk := Color(0.165, 0.118, 0.094)         # #2A1E18
	box(b, Vector3(-0.06, 0.08, 0.103), Vector3(0.175, 0.15, 0.005), crm.darkened(0.06), crm, 0.25)
	Look.ball(b, Vector3(-0.14, 0.15, 0.108), Vector3(0.075, 0.055, 0.004), blk)
	Look.ball(b, Vector3(-0.085, 0.115, 0.108), Vector3(0.06, 0.05, 0.004), blk)
	Look.ball(b, Vector3(-0.17, 0.085, 0.108), Vector3(0.04, 0.045, 0.004), blk)
	Look.ball(b, Vector3(-0.05, 0.175, 0.108), Vector3(0.035, 0.03, 0.004), blk)
	Look.ball(b, Vector3(0.04, -0.01, 0.108), Vector3(0.05, 0.03, 0.004), blk)
	Look.ball(b, Vector3(0.07, 0.015, 0.108), Vector3(0.028, 0.022, 0.004), blk)
	# потёртая полоска-заплатка внизу обложки
	box(b, Vector3(-0.08, -0.30, 0.103), Vector3(0.17, 0.05, 0.006), CLOTH.lightened(0.1), STITCH, 0.4)
	# красная ленточка-закладка свисает снизу
	box(b, Vector3(0.08, -0.56, 0.0), Vector3(0.022, 0.085, 0.004), BOOK_RIBBON.darkened(0.2), BOOK_RIBBON, 0.4, tilt.call(0.12, Vector3(0.08, -0.48, 0.0)))
