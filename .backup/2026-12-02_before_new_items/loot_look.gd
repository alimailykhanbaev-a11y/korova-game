extends RefCounted
## Как выглядят вещи-лут: те же пухлые гладкие модели с контуром, что в items_look.gd.
## Одна модель на всё: в мире, в руке и на картинке в ячейке. Стоит вдоль Y, середина в нуле, высота около 1.

const Look := preload("res://scripts/items_look.gd")
const Trees := preload("res://scripts/trees.gd")
const Magic := preload("res://scripts/magic_look.gd")
## Суперредкие: у них свой материал со светящимися прожилками и сияние вокруг (scripts/magic_look.gd).
const MAGIC := ["dragonpepper", "ember", "mittens", "compass", "cloud", "bird"]
const MEAT := Color(0.36, 0.13, 0.08)
const MEAT_2 := Color(0.52, 0.21, 0.12)
const CHOCO := Color(0.36, 0.19, 0.11)
const PEPPER := Color(0.38, 0.72, 0.16)
const DRAGON := Color(0.80, 0.08, 0.10)
const ICE := Color(0.62, 0.86, 0.98)
const ICE_GLOW := Color(0.55, 0.92, 1.0)
const JELLY := Color(0.95, 0.30, 0.62)
const JELLY_2 := Color(0.58, 0.32, 0.95)
const MALLOW := Color(0.99, 0.97, 0.93)
const TOAST := Color(0.80, 0.50, 0.20)
const CRYSTAL := Color(0.58, 0.44, 1.0)
const CRYSTAL_2 := Color(0.45, 0.95, 1.0)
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
	if id in MAGIC:
		for i in b.v.size():
			b.v[i] *= s
		var mm := MeshInstance3D.new()
		mm.mesh = b.commit(Magic.glow_mat(Look.outline(w)))
		return mm
	var mi := _done(b, s, w, 0.3 if id in ["thermos", "pepper", "dragonpepper"] else (0.12 if id in ["icicle", "icicle_lit", "jelly", "pickaxe"] else 0.6))
	var m := mi.mesh.surface_get_material(0) as StandardMaterial3D
	match id:
		"icicle_lit":
			_glow(m, ICE_GLOW, 2.4)
		"icicle":
			_glow(m, ICE_GLOW, 0.25)
		"pickaxe":
			_glow(m, CRYSTAL, 0.7)
		"marshmallow":
			_glow(m, Color(1.0, 0.55, 0.2), 0.35)   # горячий — чуть тлеет
		"jelly":
			_glow(m, JELLY, 0.25)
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

## Сосулька: толстый ледяной корень наверху, длинное острое жало вниз, по бокам наплывы.
static func _icicle(b) -> void:
	var path := []
	var rad := []
	var col := []
	for i in 21:
		var t := i / 20.0
		path.append(Vector3(0.025 * sin(t * 5.0), 0.5 - t, 0.02 * cos(t * 4.0)))
		var r := 0.0 if i == 0 or i == 20 else 0.15 * pow(1.0 - t, 0.85) * (1.0 + 0.16 * sin(t * 23.0))
		rad.append(r)
		col.append(Color(0.93, 0.98, 1.0).lerp(ICE, t))
	Look.tube(b, path, rad, col, 14)
	# корень, которым висела
	Look.ball(b, Vector3(0, 0.47, 0), Vector3(0.21, 0.07, 0.19), Color(0.95, 0.99, 1.0))
	for q in [[Vector3(0.10, 0.28, 0.02), 0.20], [Vector3(-0.09, 0.12, -0.03), 0.16]]:
		var at: Vector3 = q[0]
		var l: float = q[1]
		Look.tube(b, [at, at + Vector3(signf(at.x) * 0.03, -l * 0.5, 0), at + Vector3(signf(at.x) * 0.04, -l, 0)], [0.05, 0.03, 0.0], [Color(0.93, 0.98, 1.0), ICE, ICE], 8)

## Драконий перчик: красный, изогнутый, с рожками у черенка и жёлтым огоньком на кончике.
static func _dragon(b) -> void:
	var path := []
	var rad := []
	var col := []
	for i in 21:
		var t := i / 20.0
		path.append(Vector3(0.28 * sin(t * 2.2) * t, 0.30 - 0.74 * t, 0.04 * sin(t * PI)))
		rad.append(0.0 if i == 0 or i == 20 else 0.16 * pow(sin(PI * clampf(0.14 + 0.86 * t, 0.0, 1.0)), 0.55) * (1.0 - 0.45 * t))
		var c := DRAGON.lerp(Color(1.0, 0.55, 0.10), smoothstep(0.75, 1.0, t))
		c.a = 1.0 - 0.85 * smoothstep(0.7, 1.0, t)
		col.append(c)
	Look.tube(b, path, rad, col, 16)
	var st := Color(0.15, 0.30, 0.12)
	Look.ball(b, Vector3(0, 0.30, 0), Vector3(0.12, 0.06, 0.12), st)
	Look.tube(b, [Vector3(0, 0.31, 0), Vector3(0.02, 0.40, 0), Vector3(0.07, 0.47, 0)], [0.04, 0.034, 0.0], [st, st, st], 8)
	# рожки
	for sx in [-1.0, 1.0]:
		Look.tube(b, [Vector3(sx * 0.07, 0.27, 0.0), Vector3(sx * 0.15, 0.35, -0.01), Vector3(sx * 0.17, 0.44, -0.04)], [0.035, 0.022, 0.0],
			[Color(0.99, 0.88, 0.62), Color(0.99, 0.88, 0.62), Color(1, 0.95, 0.8)], 8)

## Маршмеллоу на палочке: пухлый, верх поджаристый.
static func _marshmallow(b) -> void:
	Look.tube(b, [Vector3(0, -0.5, 0), Vector3(0.0, 0.0, 0), Vector3(0, 0.22, 0)], [0.028, 0.028, 0.02], [Look.WOOD, Look.WOOD, Look.CUT], 8)
	var prof := []
	var c := []
	for q in [[0.0005, 0.47, TOAST.darkened(0.1)], [0.08, 0.465, TOAST], [0.14, 0.44, TOAST.lightened(0.15)], [0.165, 0.40, Color(0.93, 0.78, 0.52)], [0.17, 0.34, MALLOW], [0.17, 0.12, MALLOW],
			[0.16, 0.08, MALLOW], [0.12, 0.055, MALLOW], [0.0005, 0.05, MALLOW]]:
		prof.append(Vector2(q[0], q[1]))
		c.append(q[2])
	Look.lathe(b, prof, c, 24)

## Желе: дрожащая горка в два цвета на маленьком блюдце.
static func _jelly(b) -> void:
	var prof := []
	var c := []
	for q in [[0.0005, 0.42, JELLY.lightened(0.25)], [0.14, 0.40, JELLY.lightened(0.1)], [0.27, 0.32, JELLY], [0.31, 0.18, JELLY], [0.30, 0.12, JELLY_2], [0.37, 0.02, JELLY_2],
			[0.40, -0.16, JELLY_2.darkened(0.1)], [0.40, -0.20, Color(0.97, 0.97, 1.0)], [0.50, -0.25, Color(0.97, 0.97, 1.0)], [0.49, -0.30, Color(0.85, 0.87, 0.92)], [0.0005, -0.30, Color(0.85, 0.87, 0.92)]]:
		prof.append(Vector2(q[0], q[1]))
		c.append(q[2])
	Look.lathe(b, prof, c, 28)
	Look.ball(b, Vector3(0, 0.45, 0), Vector3(0.08, 0.08, 0.08), Color(1.0, 0.85, 0.3))

## Магическая кирка: деревянная ручка и кристальный клюв с прожилками.
static func _pickaxe(b) -> void:
	Look.tube(b, [Vector3(0, -0.5, 0), Vector3(0, 0.0, 0), Vector3(0, 0.36, 0)], [0.035, 0.034, 0.03], [Look.WOOD.darkened(0.2), Look.WOOD, Look.WOOD], 10)
	Look.ball(b, Vector3(0, -0.46, 0), Vector3(0.05, 0.05, 0.05), CRYSTAL_2)
	# клюв в обе стороны, загнут вниз
	for sx in [-1.0, 1.0]:
		var path := []
		var rad := []
		var col := []
		for i in 9:
			var t := i / 8.0
			path.append(Vector3(sx * 0.40 * t, 0.40 - 0.13 * t * t, 0))
			rad.append(0.0 if i == 8 else 0.075 * (1.0 - 0.8 * t))
			col.append(CRYSTAL.lerp(CRYSTAL_2, t))
		Look.tube(b, path, rad, col, 6)
	Look.ball(b, Vector3(0, 0.40, 0), Vector3(0.10, 0.11, 0.09), CRYSTAL_2.lerp(CRYSTAL, 0.4))

# ---------- суперредкие ----------
## Негаснущий уголёк: бугристый чёрный кусок, по нему бегут светящиеся трещинки — снизу оранжевые, сверху фиолетовые.
static func _ember(b) -> void:
	b._ball(3, func(p: Vector3) -> Vector3:
		var q := p.normalized()
		var bump := 1.0 + 0.13 * sin(q.x * 5.0 + q.y * 3.0) * cos(q.z * 4.0 - q.x * 2.0) + 0.07 * sin(q.y * 11.0 + q.z * 7.0)
		return q * Vector3(0.42, 0.36, 0.40) * bump,
		func(_q: Vector3, p: Vector3) -> Color:
			var q := p.normalized()
			var v := absf(sin(q.x * 9.0 + q.y * 6.0 + 1.0) * sin(q.z * 8.0 - q.y * 5.0))
			var vein := 1.0 - smoothstep(0.08, 0.22, v)
			var hot := Color(1.0, 0.48, 0.12).lerp(Magic.VIOLET, smoothstep(-0.2, 0.6, q.y))
			var c := Color(0.13, 0.11, 0.14).lerp(hot, vein)
			c.a = 1.0 - vein
			return c)

## Рукавицы горного деда: толстые вязаные, красные, с кремовой резинкой, на тыльной стороне светится снежинка.
static func _mittens(b) -> void:
	var red := Color(0.72, 0.12, 0.16)
	var red2 := Color(0.86, 0.22, 0.22)
	var cream := Color(0.96, 0.92, 0.82)
	for sx in [-1.0, 1.0]:
		var x: float = sx * 0.21
		var bend := func(q: Vector3) -> Vector3: return q + Vector3(sx * 0.03 * q.y, 0, 0)
		# ладонь
		box(b, Vector3(x, 0.08, 0), Vector3(0.17, 0.27, 0.09), red, red2, 0.7, bend)
		# большой палец
		Look.tube(b, [Vector3(x - sx * 0.14, -0.02, 0.0), Vector3(x - sx * 0.22, 0.10, 0.0), Vector3(x - sx * 0.22, 0.17, 0.0)], [0.075, 0.065, 0.0], [red, red2, red2], 10)
		# резинка в полоску
		box(b, Vector3(x, -0.26, 0), Vector3(0.175, 0.09, 0.10), cream, cream.darkened(0.08), 0.5)
		box(b, Vector3(x, -0.26, 0), Vector3(0.178, 0.022, 0.102), red, red, 0.5)
		# снежинка: шесть лучиков
		for k in 3:
			var a := PI * k / 3.0
			var d := Vector3(cos(a), sin(a), 0) * 0.085
			var at := Vector3(x, 0.10, 0.092)
			Look.tube(b, [at - d, at, at + d], [0.016, 0.019, 0.016], [Color(Magic.TEAL, 0.0), Color(Magic.TEAL.lightened(0.3), 0.0), Color(Magic.TEAL, 0.0)], 6)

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

## Ручное облачко: пухлые белые клубы, снизу светятся сиреневым, вниз свисает верёвочка.
static func _cloud(b) -> void:
	for q in [[Vector3(0, 0.08, 0), 0.30], [Vector3(-0.28, 0.0, 0.02), 0.22], [Vector3(0.29, 0.01, -0.02), 0.24], [Vector3(0.10, 0.25, 0.04), 0.21],
			[Vector3(-0.13, 0.22, -0.05), 0.19], [Vector3(0.02, 0.02, 0.18), 0.2], [Vector3(-0.02, 0.04, -0.17), 0.2]]:
		var at: Vector3 = q[0]
		var rr: float = q[1]
		b._ball(2, func(p: Vector3) -> Vector3: return at + p.normalized() * rr,
			func(qq: Vector3, _p: Vector3) -> Color:
				var under := 1.0 - smoothstep(-0.12, 0.08, qq.y)
				var c := Color(0.98, 0.99, 1.0).lerp(Magic.VIOLET.lerp(Magic.TEAL, 0.3), under * 0.75)
				c.a = 1.0 - under * 0.55
				return c)
	Look.tube(b, [Vector3(0, -0.12, 0), Vector3(0.03, -0.3, 0), Vector3(-0.02, -0.5, 0)], [0.012, 0.012, 0.012], [Color(0.95, 0.95, 0.98), Color(0.95, 0.95, 0.98), Color(0.95, 0.95, 0.98)], 6)

## Птица-крикун: пухлая, тёмно-синяя спинка, кремовое брюшко, оранжевый клюв и лапки.
## Хохолок, кончики крыльев и хвоста светятся цветами сияния. Смотрит вдоль -Z, лапки внизу.
const BIRD := Color(0.16, 0.20, 0.50)
const BIRD_2 := Color(0.30, 0.42, 0.80)
const BIRD_BELLY := Color(0.98, 0.92, 0.80)
const BIRD_BEAK := Color(1.0, 0.62, 0.12)
static func _bird(b) -> void:
	# тело
	b._ball(3, func(p: Vector3) -> Vector3: return Vector3(0, -0.06, 0.06) + p.normalized() * Vector3(0.29, 0.29, 0.36),
		func(q: Vector3, _p: Vector3) -> Color:
			var belly := smoothstep(0.0, -0.6, q.y + q.z * 0.6)
			return BIRD.lerp(BIRD_2, 0.5 + 0.5 * q.y).lerp(BIRD_BELLY, belly))
	# голова
	b._ball(3, func(p: Vector3) -> Vector3: return Vector3(0, 0.22, -0.17) + p.normalized() * 0.2,
		func(q: Vector3, _p: Vector3) -> Color: return BIRD_2.lerp(BIRD_BELLY, smoothstep(-0.2, -0.8, q.y + q.z * 0.3)))
	# клюв
	Look.tube(b, [Vector3(0, 0.21, -0.33), Vector3(0, 0.20, -0.42), Vector3(0, 0.18, -0.50)], [0.06, 0.035, 0.0], [BIRD_BEAK, BIRD_BEAK, BIRD_BEAK.darkened(0.2)], 10)
	# глаза с бликом
	for sx in [-1.0, 1.0]:
		Look.ball(b, Vector3(sx * 0.12, 0.27, -0.28), Vector3(0.045, 0.05, 0.04), Color(0.05, 0.04, 0.08))
		Look.ball(b, Vector3(sx * 0.135, 0.29, -0.305), Vector3(0.014, 0.014, 0.012), Color.WHITE)
	# хохолок: три светящихся пёрышка
	for k in 3:
		var a := (k - 1) * 0.35
		var root := Vector3(sin(a) * 0.05, 0.38, -0.16)
		Look.tube(b, [root, root + Vector3(sin(a) * 0.05, 0.10, 0.03), root + Vector3(sin(a) * 0.09, 0.17, 0.11)], [0.035, 0.025, 0.0],
			[Color(BIRD_2, 0.7), Color(Magic.TEAL, 0.0), Color(Magic.VIOLET, 0.0)], 8)
	# крылья: прижаты к бокам, кончики светятся
	for sx in [-1.0, 1.0]:
		b._ball(2, func(p: Vector3) -> Vector3:
			var q := p.normalized()
			return Vector3(sx * (0.27 + q.x * sx * 0.05), -0.02 + q.y * 0.17 + q.z * 0.06, 0.12 + q.z * 0.27),
			func(q: Vector3, _p: Vector3) -> Color:
				var tip := smoothstep(0.35, 0.95, q.z)
				var c := BIRD.lerp(Magic.VIOLET, tip)
				c.a = 1.0 - tip * 0.9
				return c)
	# хвост веером
	for k in 3:
		var x := (k - 1) * 0.09
		Look.tube(b, [Vector3(x * 0.4, -0.04, 0.36), Vector3(x, 0.04, 0.50), Vector3(x * 1.3, 0.12, 0.62)], [0.06, 0.055, 0.0],
			[BIRD, Color(Magic.TEAL, 0.25), Color(Magic.TEAL.lerp(Magic.VIOLET, 0.5), 0.0)], 8)
	# лапки
	for sx in [-1.0, 1.0]:
		var top := Vector3(sx * 0.09, -0.30, 0.05)
		var foot := Vector3(sx * 0.09, -0.48, 0.02)
		Look.tube(b, [top, foot], [0.025, 0.02], [BIRD_BEAK, BIRD_BEAK], 6)
		for an in [-0.5, 0.0, 0.5]:
			Look.tube(b, [foot, foot + Vector3(sin(an) * 0.08, -0.01, -cos(an) * 0.08)], [0.018, 0.008], [BIRD_BEAK, BIRD_BEAK], 5)
