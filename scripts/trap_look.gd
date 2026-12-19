extends RefCounted
## Вид капкана охотника (всё кодом, как у остальных вещей): две дуги-полукольца с толстыми скруглёнными зубьями,
## тарелочка, две плоские V-пружины, цепь к колышку или петлёй вокруг ствола, снежный горбик-присыпка (3 вида).
## Меши общие на все капканы; на каждый капкан — лёгкий узел из ~6 частей (строится только вблизи, см. traps.gd).
## Размеры: дуги Ø0,23 каждая, раскрытый — 0,40 м в ширину, высота зубьев ~0,07 м. Цвета — палитра леса (арт-план 18.12.2026).
## Координаты узла: x — поперёк дуг, z — вдоль шарниров, y — вверх; (0,0,0) — центр тарелочки на земле.

const G := 0.085               # половина зазора между шарнирами = радиус ноги, которую берут дуги
const R := 0.115               # радиус полукольца дуги
const ROD := 0.012             # толщина прута
const TEETH := 7               # зубьев на дугу
const IRON := Color(0.23, 0.20, 0.19)
const RUST_A := Color(0.36, 0.15, 0.07)      # #7A3B1F
const RUST_B := Color(0.46, 0.22, 0.10)      # #9C5530
const WORN := Color(0.788, 0.824, 0.855)        # #C9D2DA
const WOOD := Color(0.29, 0.18, 0.118)          # #4A2E1E
const RAG := Color(0.557, 0.165, 0.118)         # #8E2A1E
const SNOW_C := Color(0.863, 0.898, 0.941)      # #DCE5F0
const SNOW_D := Color(0.62, 0.71, 0.84)         # тени снега #9FB4D6
const MAX_LINKS := 18
const LINK_PITCH := 0.06

static var _mat := {}
static var _mesh := {}

# ---------- материалы ----------
static func outline() -> StandardMaterial3D:
	if not _mat.has("ol"):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(0.1, 0.08, 0.12)
		m.cull_mode = BaseMaterial3D.CULL_FRONT
		m.grow = true
		m.grow_amount = 0.005
		_mat["ol"] = m
	return _mat["ol"]

static func iron_mat() -> StandardMaterial3D:
	if not _mat.has("iron"):
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.roughness = 0.8
		m.metallic = 0.12
		m.metallic_specular = 0.3
		m.next_pass = outline()
		_mat["iron"] = m
	return _mat["iron"]

## Стёртые кончики зубьев: единственное, что блестит. Три материала с разными фазами вспышки (общие на все капканы).
static func glint_mat(i: int) -> StandardMaterial3D:
	var key := "gl%d" % (i % 3)
	if not _mat.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = WORN
		m.roughness = 0.25
		m.metallic = 0.6
		m.emission_enabled = true
		m.emission = Color(1.0, 0.98, 0.92)
		m.emission_energy_multiplier = 0.0
		m.next_pass = outline()
		_mat[key] = m
	return _mat[key]

static func wood_mat() -> StandardMaterial3D:
	if not _mat.has("wood"):
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.albedo_color = Color.WHITE
		m.roughness = 1.0
		_mat["wood"] = m
	return _mat["wood"]

static func rag_mat() -> StandardMaterial3D:
	if not _mat.has("rag"):
		var m := StandardMaterial3D.new()
		m.albedo_color = RAG
		m.roughness = 1.0
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mat["rag"] = m
	return _mat["rag"]

static func snow_mat() -> StandardMaterial3D:
	if not _mat.has("snow"):
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.albedo_color = Color(0.93, 0.95, 0.97)
		m.roughness = 1.0
		m.metallic_specular = 0.2
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
		_mat["snow"] = m
	return _mat["snow"]

# ---------- примитивы ----------
static func _h(a: float, b: float, c := 0.0) -> float:
	return fposmod(sin(a * 127.1 + b * 311.7 + c * 74.7) * 43758.5453, 1.0)

## Цвет железа в точке: ржавые пятна ~35%, остальное тёмная сталь.
static func _iron_at(p: Vector3, s: float, rusty := 0.35) -> Color:
	var n := _h(floorf(p.x * 22.0), floorf(p.z * 22.0), s) * 0.6 + _h(floorf(p.y * 30.0 + p.x * 9.0), floorf(p.z * 9.0), s + 3.0) * 0.4
	var c := IRON.lerp(Color(0.2, 0.185, 0.18), _h(p.x * 40.0, p.z * 40.0, s))
	if n > 1.0 - rusty:
		c = c.lerp(RUST_A.lerp(RUST_B, _h(p.x * 15.0, p.y * 15.0, s + 9.0)), clampf((n - (1.0 - rusty)) / 0.12, 0.0, 1.0))
	return c

## Треугольник, повёрнутый наружу от точки inside (чтобы не гадать с порядком обхода).
static func _out(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color, inside: Vector3) -> void:
	# Godot: лицевая сторона — обход ПО часовой. Нормаль наружу (от inside), вершины — в обратном порядку креста.
	if (b - a).cross(c - a).dot((a + b + c) / 3.0 - inside) < 0.0:
		_add_tri_cw(st, a, c, b, ca, cc, cb)
	else:
		_add_tri_cw(st, a, b, c, ca, cb, cc)

## Треугольник с нормалью (b−a)×(c−a), выведенный по часовой (лицом в сторону нормали).
static func _add_tri_cw(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	var n := (b - a).cross(c - a).normalized()
	for v: Array in [[a, ca], [c, cc], [b, cb]]:
		st.set_color(v[1])
		st.set_normal(n)
		st.add_vertex(v[0])

static func _add_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	var n := (b - a).cross(c - a).normalized()
	for v: Array in [[a, ca], [b, cb], [c, cc]]:
		st.set_color(v[1])
		st.set_normal(n)
		st.add_vertex(v[0])

## Труба по ломаной с радиусом r (гладкие нормали). tip_worn — доля у конца, стёртая до блеска (для зубьев).
static func _tube(st: SurfaceTool, pts: Array, r: float, sd: float, sides := 6, rust := 0.35, worn_edge := 0.0) -> void:
	var rings := []
	for i in pts.size():
		var t: Vector3 = (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var up := Vector3.UP if absf(t.y) < 0.9 else Vector3.RIGHT
		var a := t.cross(up).normalized()
		var b := t.cross(a).normalized()
		var ring := []
		for k in sides:
			var an := TAU * k / sides
			var nrm := a * cos(an) + b * sin(an)
			var col := _iron_at(pts[i] + nrm * r, sd, rust)
			# стёртая кромка: верх прута (нормаль вверх) светлее
			if worn_edge > 0.0 and nrm.y > 0.55:
				col = col.lerp(WORN, worn_edge * clampf((nrm.y - 0.55) * 3.0, 0.0, 1.0))
			ring.append([pts[i] + nrm * r, nrm, col])
		rings.append(ring)
	for i in pts.size() - 1:
		for k in sides:
			var k2 := (k + 1) % sides
			var q0: Array = rings[i][k]
			var q1: Array = rings[i][k2]
			var q2: Array = rings[i + 1][k]
			var q3: Array = rings[i + 1][k2]
			for tri: Array in [[q0, q2, q1], [q1, q2, q3]]:
				for v: Array in tri:
					st.set_color(v[2])
					st.set_normal(v[1])
					st.add_vertex(v[0])

## Закрытый скруглённый зуб: широкий конус с острием-шариком r_tip, от основания по направлению dir.
static func _tooth(st: SurfaceTool, st_tip: SurfaceTool, base: Vector3, dir: Vector3, len: float, r0: float, sd: float) -> void:
	var up := Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT
	var a := dir.cross(up).normalized()
	var b := dir.cross(a).normalized()
	var sides := 5
	var r_t := 0.0045
	var mid := base + dir * len * 0.78
	var tip := base + dir * len
	for k in sides:
		var a0 := TAU * k / sides
		var a1 := TAU * (k + 1) / sides
		var n0 := a * cos(a0) + b * sin(a0)
		var n1 := a * cos(a1) + b * sin(a1)
		var p0 := base + n0 * r0
		var p1 := base + n1 * r0
		var m0 := mid + n0 * r_t * 1.6
		var m1 := mid + n1 * r_t * 1.6
		var c0 := _iron_at(p0, sd, 0.3)
		var c1 := _iron_at(p1, sd, 0.3)
		var ax := base + dir * len * 0.4
		_out(st, p0, m0, p1, c0, c0, c1, ax)
		_out(st, p1, m0, m1, c1, c0, c1, ax)
		# стёртый кончик — отдельная поверхность (блестит)
		_out(st_tip, m0, tip, m1, WORN, WORN, WORN, base + dir * len * 0.4)
	# основание зуба закрыто прутом — донышко не нужно

static func _box(st: SurfaceTool, c: Vector3, sz: Vector3, rot: float, sd: float, rust := 0.5) -> void:
	var h := sz * 0.5
	var bs := Basis(Vector3.UP, rot)
	var corners := []
	for i in 8:
		corners.append(c + bs * Vector3(h.x * (1 if i & 1 else -1), h.y * (1 if i & 2 else -1), h.z * (1 if i & 4 else -1)))
	var faces := [[1, 3, 7, 5], [0, 4, 6, 2], [2, 6, 7, 3], [0, 1, 5, 4], [4, 5, 7, 6], [0, 2, 3, 1]]
	for f: Array in faces:
		var p: Array = f.map(func(i: int) -> Vector3: return corners[i])
		var col := _iron_at((p[0] + p[2]) * 0.5, sd, rust)
		_out(st, p[0], p[1], p[2], col, col, col, c)
		_out(st, p[0], p[2], p[3], col, col, col, c)

static func _cyl(st: SurfaceTool, c: Vector3, r0: float, r1: float, hgt: float, sd: float, sides := 10, rust := 0.4) -> void:
	for k in sides:
		var a0 := TAU * k / sides
		var a1 := TAU * (k + 1) / sides
		var p00 := c + Vector3(cos(a0) * r0, 0, sin(a0) * r0)
		var p01 := c + Vector3(cos(a1) * r0, 0, sin(a1) * r0)
		var p10 := c + Vector3(cos(a0) * r1, hgt, sin(a0) * r1)
		var p11 := c + Vector3(cos(a1) * r1, hgt, sin(a1) * r1)
		var col := Color(0.35, 0.29, 0.25).lerp(_iron_at(p10, sd, rust), 0.35)      # кромка #5A4A40
		var ax := c + Vector3(0, hgt * 0.5, 0)
		_out(st, p00, p10, p01, col, col, col, ax)
		_out(st, p01, p10, p11, col, col, col, ax)
		var tc := Color(0.23, 0.20, 0.19).lerp(_iron_at(c + Vector3(0, hgt, 0), sd + 2.0, rust), 0.4).lerp(WORN, 0.18)       # центр #3A3430
		_out(st, c + Vector3(0, hgt, 0), p11, p10, tc, tc, tc, c)

# ---------- меши ----------
static func jaw_meshes() -> Array:
	if _mesh.has("jaw"):
		return _mesh["jaw"]
	var st := SurfaceTool.new()
	var tp := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	tp.begin(Mesh.PRIMITIVE_TRIANGLES)
	var arc := []
	for i in 17:
		var f := PI * i / 16.0
		arc.append(Vector3(R * sin(f), ROD * 0.9, -R * cos(f)))
	_tube(st, arc, ROD, 1.0, 6, 0.35, 0.8)
	_tube(st, [Vector3(0, ROD * 0.9, -R - 0.004), Vector3(0, ROD * 0.9, R + 0.004)], ROD * 1.05, 2.0, 6, 0.4, 0.5)   # шарнирный пруток
	for i in TEETH:
		var f := PI * (i + 0.5) / TEETH
		var base := Vector3(R * sin(f), ROD * 0.9, -R * cos(f))
		var radial := Vector3(sin(f), 0, -cos(f))
		var dir := (-radial * 0.5 + Vector3(0, 0.86, 0)).normalized()
		_tooth(st, tp, base, dir, 0.034, 0.0135, 3.0 + i)
	var m := ArrayMesh.new()
	st.commit(m)
	tp.commit(m)
	_mesh["jaw"] = [m]
	return _mesh["jaw"]

static func base_mesh() -> Mesh:
	if _mesh.has("base"):
		return _mesh["base"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_cyl(st, Vector3(0, 0.004, 0), 0.052, 0.04, 0.032, 5.0, 12)          # тарелочка Ø8 см
	# рамка: две поперечины у шарниров и скобы
	for sz in [-1.0, 1.0]:
		_box(st, Vector3(0, 0.006, sz * (R + 0.012)), Vector3(G * 2.0 + 0.02, 0.012, 0.02), 0.0, 6.0 + sz)
		_box(st, Vector3(0, 0.012, sz * 0.05), Vector3(0.045, 0.02, 0.06), 0.0, 8.0)
	# V-пружины по бокам из прута 1,2 см: железо с ржавчиной, как дуги
	for sz in [-1.0, 1.0]:
		for sx in [-1.0, 1.0]:
			var a := Vector3(0, 0.016, sz * (R + 0.02))
			var b := Vector3(sx * 0.15, 0.016, sz * (R + 0.05))
			var m1 := (a + b) * 0.5 + Vector3(0, 0.004, sz * 0.006)
			_tube(st, [a, m1, b], 0.006, 11.0 + sx + sz, 5, 0.6, 0.0)
	var m := st.commit()
	_mesh["base"] = m
	return m

static func link_mesh() -> Mesh:
	if _mesh.has("link"):
		return _mesh["link"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := []
	for i in 13:
		var a := TAU * i / 12.0
		pts.append(Vector3(cos(a) * 0.04, 0, sin(a) * 0.024))
	_tube(st, pts, 0.0075, 4.0, 5, 0.35, 0.0)
	var m := st.commit()
	_mesh["link"] = m
	return m

static func stake_mesh() -> Mesh:
	if _mesh.has("stake"):
		return _mesh["stake"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 7
	var top := 0.0
	var bot := -0.17
	for k in sides:
		var a0 := TAU * k / sides
		var a1 := TAU * (k + 1) / sides
		var p00 := Vector3(cos(a0) * 0.022, top, sin(a0) * 0.022)
		var p01 := Vector3(cos(a1) * 0.022, top, sin(a1) * 0.022)
		var p10 := Vector3(cos(a0) * 0.014, bot, sin(a0) * 0.014)
		var p11 := Vector3(cos(a1) * 0.014, bot, sin(a1) * 0.014)
		var n := Vector3(cos((a0 + a1) * 0.5), 0.1, sin((a0 + a1) * 0.5)).normalized()
		var c := WOOD.lightened(0.25).lerp(Color(0.25, 0.15, 0.10), _h(k, 1.0) * 0.5)
		for v: Array in [[p00, c], [p10, c], [p01, c], [p01, c], [p10, c], [p11, c]]:
			st.set_color(v[1])
			st.set_normal(n)
			st.add_vertex(v[0])
		var cc := Color(0.42, 0.29, 0.20)           # торец #6B4A32
		_out(st, Vector3(0, top + 0.008, 0), p01, p00, cc, cc, cc, Vector3(0, bot, 0))
	var m := st.commit()
	_mesh["stake"] = m
	return m

static func ring_mesh() -> Mesh:
	if _mesh.has("ring"):
		return _mesh["ring"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := []
	for i in 13:
		var a := TAU * i / 12.0
		pts.append(Vector3(cos(a) * 0.026, 0, sin(a) * 0.026))
	_tube(st, pts, 0.0065, 6.0, 5, 0.7, 0.0)
	var m := st.commit()
	_mesh["ring"] = m
	return m

## Петля вокруг ствола радиусом rad (единичного радиуса; масштабируется).
static func loop_mesh() -> Mesh:
	if _mesh.has("loop"):
		return _mesh["loop"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := []
	for i in 25:
		var a := TAU * i / 24.0
		pts.append(Vector3(cos(a), 0, sin(a)))
	_tube(st, pts, 0.012, 7.0, 5, 0.65, 0.0)
	var m := st.commit()
	_mesh["loop"] = m
	return m

static func rag_mesh() -> Mesh:
	if _mesh.has("ragm"):
		return _mesh["ragm"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# тряпочка 5×10 см, чуть изогнута и треплется по краю
	var w := 0.05
	var cols := [Vector3(0, 0, 0), Vector3(0.006, -0.05, 0.012), Vector3(-0.004, -0.10, 0.02)]
	for i in 2:
		var a0: Vector3 = cols[i]
		var a1: Vector3 = cols[i + 1]
		var w0 := w * (1.0 - 0.1 * i)
		var w1 := w * (0.9 - 0.18 * i)
		var c0 := RAG.lightened(0.0 + 0.05 * i)
		var c1 := RAG.darkened(0.12 * (i + 1))
		_add_tri(st, a0 + Vector3(-w0 * 0.5, 0, 0), a0 + Vector3(w0 * 0.5, 0, 0), a1 + Vector3(-w1 * 0.5, 0, 0), c0, c0, c1)
		_add_tri(st, a0 + Vector3(w0 * 0.5, 0, 0), a1 + Vector3(w1 * 0.5, 0, 0), a1 + Vector3(-w1 * 0.5, 0, 0), c0, c1, c1)
	var m := st.commit()
	_mesh["ragm"] = m
	return m

## Снежный горбик. Вид: 0 — основной (торчат кромка одной дуги и 2–3 зуба), 1 — прикрыта половина дуги, 2 — свежий, почти открытый.
## Рельеф мягкий, у ямки темнее (AO); края уходят в землю, поэтому z-fighting нет.
static func mound_mesh(kind: int) -> Mesh:
	var key := "mound%d" % kind
	if _mesh.has(key):
		return _mesh[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var N := 18
	var Rm := 0.44
	var hs := PackedFloat32Array()
	hs.resize((N + 1) * (N + 1))
	var cs := PackedColorArray()
	cs.resize((N + 1) * (N + 1))
	for j in N + 1:
		for i in N + 1:
			var x := (float(i) / N - 0.5) * 2.0 * Rm
			var z := (float(j) / N - 0.5) * 2.0 * Rm
			var r := Vector2(x, z).length() / Rm
			var base := smoothstep(1.0, 0.6, r)                        # общий горб, пологий край
			var bump := 0.0
			var lo := 0.0                                              # насколько открыто
			match kind:
				0:
					bump = 0.080 * base
					# ямка со стороны −x: открывает одну дугу
					lo = smoothstep(0.0, -0.26, x) * smoothstep(0.30, 0.08, absf(z))
					bump -= lo * 0.09
				1:
					bump = 0.072 * base
					lo = smoothstep(0.0, -0.18, x)                     # половина дуги открыта
					bump -= lo * 0.06
				2:
					bump = 0.050 * base                                 # свежий, только кромки в снегу
					lo = smoothstep(0.38, 0.12, r)
					bump -= lo * 0.025
			bump += (_h(i, j, kind) - 0.5) * 0.012 * base
			var edge := smoothstep(1.0, 0.82, r)
			var hgt := bump * edge - 0.02 * (1.0 - edge)               # край на 2 см в земле
			hs[j * (N + 1) + i] = maxf(hgt, -0.02)
			var shade := clampf(lo * 0.5 + (1.0 - base) * 0.25 + (1.0 - smoothstep(0.0, 0.07, hgt)) * 0.3, 0.0, 0.8)
			var cl := Color(0.92, 0.95, 1.0).lerp(SNOW_D, shade * 0.55)
			cl.a = 1.0
			cs[j * (N + 1) + i] = cl
	for j in N:
		for i in N:
			var idx := [[i, j], [i + 1, j], [i, j + 1], [i + 1, j + 1]]
			var pp := []
			for q: Array in idx:
				var x := (float(q[0]) / N - 0.5) * 2.0 * Rm
				var z := (float(q[1]) / N - 0.5) * 2.0 * Rm
				pp.append(Vector3(x, hs[q[1] * (N + 1) + q[0]], z))
			var ci := [cs[j * (N + 1) + i], cs[j * (N + 1) + i + 1], cs[(j + 1) * (N + 1) + i], cs[(j + 1) * (N + 1) + i + 1]]
			_out(st, pp[0], pp[2], pp[1], ci[0], ci[2], ci[1], Vector3(0, -1, 0) + pp[0])
			_out(st, pp[1], pp[2], pp[3], ci[1], ci[2], ci[3], Vector3(0, -1, 0) + pp[1])
	st.generate_normals()
	var m := st.commit()
	_mesh[key] = m
	return m

# ---------- сборка капкана ----------
## Узел капкана. info: {"kind": вид присыпки 0–2, "rag": тряпочка, "tree": ствол (Vector3 в мире: x,z,радиус) или null,
## "anchor": место колышка в мире, "seed": число}. Узел ставится в мир потом; цепь строит traps.gd (нужна высота земли).
static func build(info: Dictionary) -> Node3D:
	var root := Node3D.new()
	var sd: int = info.get("seed", 0)
	var iron := iron_mat()
	var base := MeshInstance3D.new()
	base.name = "Base"
	base.mesh = base_mesh()
	base.material_override = iron
	base.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(base)
	for s in 2:
		var pivot := Node3D.new()
		pivot.name = "Jaw%d" % s
		pivot.position = Vector3(G if s == 0 else -G, 0.014 + 0.007 * s, 0)
		if s == 1:
			pivot.scale.x = -1.0              # зеркало: винтовое зеркало по x, поэтому порядок обхода переворачиваем у материала
		root.add_child(pivot)
		var mi := MeshInstance3D.new()
		mi.mesh = jaw_meshes()[0]
		mi.set_surface_override_material(0, iron)
		mi.set_surface_override_material(1, glint_mat(sd + s))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.name = "M"
		pivot.add_child(mi)
	set_jaw(root, 0.0)
	return root

## Положение дуг: k = 0 — раскрыты плашмя, 1 — сомкнуты вертикально вокруг ноги, 2 — схлопнуты плашмя (без ноги).
static func set_jaw(root: Node3D, k: float) -> void:
	var ang := k * PI * 0.5
	var a: Node3D = root.get_node("Jaw0")
	var b: Node3D = root.get_node("Jaw1")
	a.rotation.z = ang
	b.rotation.z = -ang
	if k > 1.0:
		a.position.y = 0.014 + 0.0
		b.position.y = 0.014 + 0.016

static func glint(root: Node3D, on: bool) -> void:
	for s in 2:
		root.get_node("Jaw%d/M" % s).set_surface_override_material(1, glint_mat(0) if on else iron_mat())
