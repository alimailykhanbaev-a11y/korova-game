extends Node3D
## Ледяная стена поперёк горы, от края до края карты, — граница двух локаций. Это отдельная модель,
## стоящая на склоне: гладкий полупрозрачный лёд (scripts/ice.gdshader), снег поверху. В ней сквозные проходы двух видов:
## ледяная арка и расщелина. Земля под стеной не прорезана, тропы ровняет terrain._carve_passes.
## Когда все герои прошли наверх, проходы заваливает льдом (seal) — назад пути нет.

const Blob := preload("res://scripts/blob.gd")
const Squirrel := preload("res://scripts/squirrel.gd")
const STEP_FAR := 1.8          # шаг столбцов вдоль стены
const STEP_NEAR := 0.5         # шаг у проходов
const SEG_LEN := 64            # столбцов в одном куске
const ROWS := 15                # вершин на боку
const STEP_LIP := 0.16         # шаг у самых кромок проходов
const ARCH_H := 8.5
const ARCH_HW := 5.7           # полуширина арки у основания
const ARCH_BASE := 1.5         # основание арки — под землёй
const LIP_R := 2.0             # скругление кромки арки
const SLIT_R := 3.0            # скругление углов расщелины
const SLIT_W := 7.0            # на столько расщелина расширяется кверху
const SLIT_POW := 2.2
const LIP := [12.0, 28.0, 46.0, 66.0, 90.0]     # вершины по дуге кромки
const N_TOP := 13              # вершин поперёк верха
const N_LOW := 15              # вершин поперёк низа
const DEEP := 7.0              # насколько стена уходит под землю
const EDGE := 2240.0           # докуда тянется (за край карты)

var terrain: Node3D
var w := 0                     # номер стены
var rng := RandomNumberGenerator.new()
var soft := FastNoiseLite.new()
var calm := FastNoiseLite.new()   # то же, но без мелких складок — у проходов
var mat: ShaderMaterial
var shadow_mat: StandardMaterial3D
var my_tunnels := []
var col_root: Node3D           # столкновения и мелочь — убираются, когда локация далеко
var sealed := false
var _segs := []
var _meshes: Array[MeshInstance3D] = []
var _deb := []

func _init() -> void:
	soft.seed = 9
	soft.frequency = 0.035
	calm.frequency = 0.035
	calm.fractal_octaves = 2

func setup(tr: Node3D, index: int) -> void:
	terrain = tr
	w = index
	rng.seed = hash([515, w, terrain.world_seed])
	soft.seed = 9 + (terrain.world_seed & 0xffff)
	calm.seed = soft.seed
	for t in terrain.tunnels:
		if t[5] == w:
			my_tunnels.append(t)
	mat = ShaderMaterial.new()
	mat.shader = load("res://scripts/ice.gdshader")
	for k in ["noise_tex", "noise_normal"]:
		mat.set_shader_parameter(k, terrain.ground_mat.get_shader_parameter(k))
	mat.render_priority = -20      # раньше снежинок и дыма
	shadow_mat = StandardMaterial3D.new()
	shadow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	col_root = Node3D.new()
	add_child(col_root)

## Вся тяжёлая работа — в потоке.
func compute() -> void:
	var xs := PackedFloat32Array()
	var x := -EDGE
	while x < EDGE:
		xs.append(x)
		var np := _near_pass(x)
		var sd: float = np[1]
		if sd > 3.6 and sd < (9.0 if np[0].is_empty() or np[0][4] == 0 else 16.0):
			x += STEP_LIP
		else:
			x += 0.3 if sd < 3.6 else (STEP_NEAR if sd < 24.0 else STEP_FAR)
	var cols: Array = []
	for c in xs:
		cols.append(_column(c))
	for s0 in range(0, cols.size() - 1, SEG_LEN):
		_segs.append(_segment(cols, s0, mini(s0 + SEG_LEN, cols.size() - 1)))
	_plan_debris()
	for t in my_tunnels:
		if t[4] == 1 and terrain.is_snow_forest(w + 1):
			_sq[t[0]] = _plan_squirrel(t)

var _sq := {}                 # проход → где во льду белка (пусто — льда рядом нет)

## Что поставить в сцену — мелкими делами для главного потока.
func jobs() -> Array:
	var out := []
	for s in _segs:
		out.append(func() -> void: _put_segment(s))
	for d in _deb:
		for key in d[2]:
			out.append(func() -> void: _put_debris(d, key))
	for t in my_tunnels:
		out.append(func() -> void: _flags(t))
		# переход в Снежный лес через трещину: во льду всегда замёрзла белка с орехом
		if t[4] == 1 and terrain.is_snow_forest(w + 1):
			out.append(func() -> void: _frozen_squirrel(t))
	return out

# ---------------- стена ----------------

## Ближайший проход: [проход, расстояние вбок].
func _near_pass(x: float) -> Array:
	var best: Array = []
	var bd := INF
	for t in my_tunnels:
		var side: float = absf(x - t[0])
		if side < 60.0 and side < bd:
			bd = side
			best = t
	return [best, bd]

func _floor(t: Array, p: Vector3) -> float:
	return t[1].y + (t[1].z - p.z) * t[3]

func _thick(x: float) -> float:
	return terrain.WALL_T * (0.95 + 0.14 * soft.get_noise_2d(x * 0.34, w * 90.0))

## Высота гребня стены (без прохода): плавные волны, зубцы и отдельные глыбы повыше.
func _top(x: float) -> float:
	var r: float = terrain.wall_z(w, x)
	var T := _thick(x)
	var g_out: float = maxf(terrain.wall_ground(x, r + 2.0), terrain.wall_ground(x, r + 9.0))
	var g_in: float = maxf(maxf(terrain.wall_ground(x, r - T), terrain.wall_ground(x, r - T - 8.0)), terrain.wall_ground(x, r - T - 16.0))
	return maxf(g_out + 27.0, g_in + 17.0) + soft.get_noise_2d(x * 1.02, w * 90.0) * 9.0 + 3.0

## Замкнутый контур стены в одном месте: наружный бок снизу вверх, верх, внутренний бок, низ.
## Проходы: высота низа (арка) и верха (расщелина) меняется плавно и вдоль, и поперёк стены, у поверхности стены
## проход расходится по дуге — поэтому кромки круглые и лёд на них не тянется.
func _column(x: float) -> Array:
	var u := Vector3(0, 0, 1)
	var r: float = terrain.wall_z(w, x)
	var at := func(s: float) -> Vector3: return Vector3(x, 0, r + s)
	var T := _thick(x)
	var gnd := func(s: float) -> float:
		return terrain.wall_ground(x, r + s)
	var full := _top(x)
	var np := _near_pass(x)
	var t: Array = np[0]
	var side: float = np[1]
	var arch: bool = not t.is_empty() and t[4] == 0 and side < ARCH_HW + LIP_R + 2.0
	var slit: bool = not t.is_empty() and t[4] == 1 and side < terrain.PASS_HW + SLIT_R + SLIT_W + 4.0
	var lo_out: float = minf(gnd.call(0.0), gnd.call(5.0)) - DEEP
	var lo_in: float = minf(gnd.call(-T), gnd.call(-T - 6.0)) - DEEP
	# низ и верх стены в точке z; f — насколько проход тут шире (у кромки)
	var bottom := func(z: float, f: float, lo: float) -> float:
		if not arch:
			return lo
		var hw: float = ARCH_HW + f + calm.get_noise_2d(z * 2.5, w * 90.0 + t[0]) * 0.4
		var q := side / hw
		var y := (-ARCH_BASE + (ARCH_H + ARCH_BASE + f) * pow(1.0 - q * q, 0.7)) if q < 1.0 else (-ARCH_BASE - (side - hw) * 14.0)
		return maxf(lo, _floor(t, Vector3(x, 0, z)) + y)
	var upper := func(z: float, f: float, lo: float, cap: float) -> float:
		if not slit:
			return cap
		var hw: float = terrain.PASS_HW + f + calm.get_noise_2d(z * 2.5, w * 90.0 + t[0]) * 0.4
		var fl := _floor(t, Vector3(x, 0, z)) - 1.5
		var k := (side - hw) / SLIT_W
		if k < 0.0:
			return maxf(lo - 2.0, fl + k * (full - fl) * SLIT_POW)
		return lerpf(fl, cap, 1.0 - pow(1.0 - minf(k, 1.0), SLIT_POW))
	# большие волны, вертикальные натёки и мелкая рябь; у проходов (wild → 0) спокойнее, иначе складки ломают кромку
	var wild := smoothstep(16.0, 34.0, side)
	var wave := func(s: float, y: float) -> float:
		var z := r + s
		var v := 0.0
		if wild > 0.0:
			var m := soft.get_noise_3d(x * 1.6, y * 1.1, z * 1.6)
			var fl := soft.get_noise_3d(x * 5.0, y * 0.8, z * 5.0 + 300.0)
			var rp := soft.get_noise_3d(x * 8.0, y * 6.0, z * 8.0 + 700.0)
			v = (m * 4.2 + fl * 2.0 + rp * 0.5) * wild
		if wild < 1.0:
			var m := calm.get_noise_3d(x * 1.6, y * 1.1, z * 1.6)
			var fl := calm.get_noise_3d(x * 2.6, y * 0.8, z * 2.0 + 300.0)
			v += (m * 3.6 + fl * 0.7) * (1.0 - wild)
		return v
	# внизу стена чуть шире, вверху козырёк (f — доля высоты)
	var lean := func(f: float) -> float: return lerpf(3.2, 0.6, sqrt(f)) - 3.0 * pow(f, 7.0)
	var out := PackedVector3Array()
	var cols := PackedColorArray()
	var put := func(s: float, y: float, vault: float) -> void:
		var q: Vector3 = at.call(s)
		q.y = y
		out.append(q)
		# к гребню и к краям расщелины лёд тоньше, сквозь него светит
		var g: float = lerpf(lo_out, lo_in, clampf(-s / T, 0.0, 1.0))
		var thin := smoothstep(0.45, 1.0, (y - g) / maxf(1.0, full - g))
		if slit:
			thin = maxf(thin, 0.75 * smoothstep(SLIT_W + SLIT_R + 4.0, 0.0, side - terrain.PASS_HW))
		var dirt := smoothstep(0.64, 0.85, soft.get_noise_3d(q.x * 0.7 + 90.0, q.y * 3.0, q.z * 0.7) * 0.5 + 0.5)
		cols.append(Color(dirt, thin, vault))
	# где поверхность бока на высоте y
	var skin := func(inner: int, y: float) -> float:
		var lo := lo_in if inner else lo_out
		var sg := -1.0 if inner else 1.0
		var s: float = (-T if inner else 0.0) + sg * lean.call(clampf((y - lo) / maxf(1.0, full - lo), 0.0, 1.0))
		return s + sg * wave.call(s, y)
	# концы боков: высота зависит от места, место — от высоты, поэтому уточняем
	var ends := []
	for inner in 2:
		var lo := lo_in if inner else lo_out
		var s0 := -T if inner else 0.0
		var b: float = bottom.call(r + s0, LIP_R, lo)
		var tp: float = upper.call(r + s0, SLIT_R, lo, full)
		for n in 3:
			b = bottom.call(r + skin.call(inner, b), LIP_R, lo)
			tp = upper.call(r + skin.call(inner, tp), SLIT_R, lo, full)
		ends.append([b, maxf(tp, lo - 2.0)])
	# поверхность между боками (верх или низ): у кромок — по дуге радиуса rad, отсчитанной от самого бока
	# на этой же высоте, в середине — ровно. from — с какого бока начинать. Точки [место, высота, глубина].
	var across := func(top: bool, from: int, n: int, rad: float) -> Array:
		var pts := []
		pts.resize(n)
		var c := LIP.size()
		for q in c:
			var d := rad * (1.0 - cos(deg_to_rad(LIP[q])))
			var f := rad * (1.0 - sin(deg_to_rad(LIP[q])))
			for e in 2:
				var inner: int = from if e == 0 else 1 - from
				var lo := lo_in if inner else lo_out
				var y: float = ends[inner][0 if not top else 1]
				var s := 0.0
				for k in 3:
					s = skin.call(inner, y) + (d if inner else -d)
					y = upper.call(r + s, f, lo, full) if top else bottom.call(r + s, f, lo)
				pts[q if e == 0 else n - 1 - q] = [s, y, d]
		var a: float = pts[c - 1][0]
		var b: float = pts[n - c][0]
		for q in range(c, n - c):
			var k := float(q - c + 1) / (n - 2 * c + 1)
			var s := lerpf(a, b, k)
			var lo := lerpf(lo_out, lo_in, k if from == 0 else 1.0 - k)
			pts[q] = [s, upper.call(r + s, 0.0, lo, full) if top else bottom.call(r + s, 0.0, lo), rad + minf(k, 1.0 - k) * absf(b - a)]
		return pts
	for inner in 2:
		# бок: снаружи снизу вверх, изнутри сверху вниз
		for k in ROWS:
			var f := float(k) / (ROWS - 1)
			var y := lerpf(ends[inner][0], ends[inner][1], 1.0 - f if inner else f)
			put.call(skin.call(inner, y), y, 0.0)
		if inner == 0:
			for q: Array in across.call(true, 0, N_TOP, SLIT_R):
				var hump: float = (1.3 + soft.get_noise_2d(x * 2.0, (r + q[0]) * 2.0) * 2.0) * smoothstep(0.0, 5.0, q[2])
				put.call(q[0], q[1] + hump * smoothstep(0.0, 1.0, (side - terrain.PASS_HW - SLIT_W) / 4.0 if slit else 1.0), 0.0)
	# низ: земля под стеной или свод арки
	for q: Array in across.call(false, 1, N_LOW, LIP_R):
		put.call(q[0], q[1], smoothstep(0.0, 5.0, q[2]))
	return [out, cols, arch]

func _segment(cols: Array, i0: int, i1: int) -> Array:
	var m := (cols[0][0] as PackedVector3Array).size()
	var vs := PackedVector3Array()
	var norms := PackedVector3Array()
	var cs := PackedColorArray()
	var ids := PackedInt32Array()
	var faces := PackedVector3Array()
	for i in range(i0, i1 + 1):
		vs.append_array(cols[i][0])
		cs.append_array(cols[i][1])
	norms.resize(vs.size())
	# нормаль вершины — сумма всех граней вокруг (и соседнего куска тоже): гладко и без перекосов
	for i in range(maxi(i0 - 1, 0), mini(i1 + 1, cols.size() - 1)):
		var A: PackedVector3Array = cols[i][0]
		var B: PackedVector3Array = cols[i + 1][0]
		var inside := i >= i0 and i < i1
		var o := (i - i0) * m
		for k in m:
			var k2 := (k + 1) % m
			var n1 := (B[k] - A[k]).cross(A[k2] - A[k])
			var n2 := (B[k2] - B[k]).cross(A[k2] - B[k])
			if i >= i0:
				norms[o + k] += n1
				norms[o + k2] += n1 + n2
			if i < i1:
				norms[o + m + k] += n1 + n2
				norms[o + m + k2] += n2
			# низ вдали от арок весь под землёй — граней не нужно
			if inside and (k < m - N_LOW or cols[i][2] or cols[i + 1][2]):
				if n1.length() >= 0.001:
					ids.append_array([o + k, o + k2, o + m + k])
					faces.append_array([A[k], A[k2], B[k]])
				if n2.length() >= 0.001:
					ids.append_array([o + m + k, o + k2, o + m + k2])
					faces.append_array([B[k], A[k2], B[k2]])
	for i in norms.size():
		norms[i] = norms[i].normalized() if norms[i].length() > 0.00001 else Vector3.UP
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cs
	arr[Mesh.ARRAY_INDEX] = ids
	return [arr, faces]

func _put_segment(s: Array) -> void:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, s[0])
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	add_child(mi)
	_shadow(mi)
	_meshes.append(mi)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := ConcavePolygonShape3D.new()
	sh.backface_collision = true
	sh.set_faces(s[1])
	cs.shape = sh
	body.add_child(cs)
	col_root.add_child(body)

## Прозрачные материалы тени не бросают — тень даёт невидимый двойник.
func _shadow(mi: GeometryInstance3D) -> void:
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sh := mi.duplicate() as GeometryInstance3D
	sh.material_override = shadow_mat
	sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	sh.position = Vector3.ZERO
	mi.add_child(sh)

# ---------------- обломки и вешки ----------------

## Обвалившиеся глыбы льда у подножия с обеих сторон.
func _plan_debris() -> void:
	for kind in 4:
		var sd := rng.randi() & 0xffff
		var by := {}
		for i in 300:
			var x := rng.randf_range(-1990.0, 1990.0)
			var outer := rng.randf() < 0.6
			var s: float = (2.0 + absf(rng.randfn()) * 7.0) if outer else (-terrain.WALL_T - 2.0 - absf(rng.randfn()) * 6.0)
			# обвалы собираются кучами
			if soft.get_noise_2d(x * 1.7, w * 70.0) < -0.05:
				continue
			var p := Vector2(x, terrain.wall_z(w, x) + s)
			if terrain.in_tunnel(p.x, p.y, 3.5) or terrain.in_lake(p.x, p.y, 2.0):
				continue
			var sc := rng.randf_range(0.5, 1.4) if rng.randf() < 0.7 else rng.randf_range(1.6, 3.6)
			var b := Basis.from_euler(Vector3(rng.randf_range(-0.4, 0.4), rng.randf() * TAU, rng.randf_range(-0.4, 0.4))).scaled(Vector3.ONE * sc)
			var key := int((x + 2000.0) / 250.0)
			if not by.has(key):
				by[key] = []
			by[key].append(Transform3D(b, Vector3(p.x, terrain.wall_ground(p.x, p.y) + sc * 0.15, p.y)))
		_deb.append([Blob.mesh(sd), Blob.points(sd), by])

func _put_debris(d: Array, key: int) -> void:
	var hull := ConvexPolygonShape3D.new()
	hull.points = d[1]
	var body := StaticBody3D.new()
	for xf: Transform3D in d[2][key]:
		if xf.basis.get_scale().x > 0.8:
			var so := body.create_shape_owner(body)
			body.shape_owner_set_transform(so, xf)
			body.shape_owner_add_shape(so, hull)
	col_root.add_child(body)
	_blocks(d[0], d[2][key], col_root).visibility_range_end = 900.0

func _blocks(mesh: Mesh, xfs: Array, parent: Node3D) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	parent.add_child(mmi)
	_shadow(mmi)
	return mmi

# ---------------- белка во льду ----------------

const SQ_SCALE := 0.18      # белка как настоящая: около 40 см с хвостом, орех около 11 см
const SQ_H := 1.2           # высота над дорожкой — на уровне глаз героя

## Где поверхность льда вокруг точки o в сторону out: (ближнее, дальнее) расстояние; дальнее 0 — льда нет.
func _ice_depth(near: PackedVector3Array, o: Vector3, out: Vector3) -> Vector2:
	var res := Vector2(INF, 0.0)
	for h: float in [-0.2, -0.05, 0.1, 0.25]:
		for d: float in [-0.35, -0.17, 0.0, 0.17, 0.35]:
			var p := o + Vector3(0, h, d)
			var hit := INF
			for i in range(0, near.size(), 3):
				var r: Variant = Geometry3D.ray_intersects_triangle(p, out, near[i], near[i + 1], near[i + 2])
				if r != null:
					hit = minf(hit, (r as Vector3).distance_to(p))
			if hit < 12.0:
				res = Vector2(minf(res.x, hit), maxf(res.y, hit))
	return res

## Найти место белки в толще льда (в потоке: перебирает много треугольников).
func _plan_squirrel(t: Array) -> Array:
	var sgn := 1.0 if hash([t[0], w]) % 2 == 0 else -1.0     # слева или справа
	var along: float = terrain.WALL_T * 0.42
	var c: Vector3 = t[1] + t[2] * along
	c.y = terrain.wall_ground(c.x, c.z)
	# поверхность стенки: лучи из середины прохода, берём самое глубокое место
	var out := Vector3(sgn, 0, 0)
	var near := PackedVector3Array()
	for sg in _segs:
		var f: PackedVector3Array = sg[1]
		for i in range(0, f.size(), 3):
			var m := (f[i] + f[i + 1] + f[i + 2]) / 3.0
			if absf(m.x - c.x) < 14.0 and absf(m.z - c.z) < 30.0:
				near.append_array([f[i], f[i + 1], f[i + 2]])
	# белка маленькая, поэтому меряем лёд только вокруг неё
	var y := c.y + SQ_H
	var r0 := _ice_depth(near, Vector3(c.x, y, c.z), out)
	if r0.y == 0.0:
		return []
	for d: float in [-0.3, 0.0, 0.3]:
		y = maxf(y, terrain.wall_ground(c.x + out.x * (r0.y + 0.2), c.z + d) + 0.25)
	var r1 := _ice_depth(near, Vector3(c.x, y, c.z), out)
	if r1.y == 0.0:
		return []
	return [sgn, c, y, r1]

func _frozen_squirrel(t: Array) -> void:
	var q: Array = _sq.get(t[0], [])
	if q.is_empty():
		return
	var sgn: float = q[0]
	var c: Vector3 = q[1]
	var y: float = q[2]
	var out := Vector3(sgn, 0, 0)
	var front: float = q[3].x
	var deep: float = q[3].y
	# белка целиком за поверхностью льда
	var at := c + out * (deep + 0.16)
	at.y = y
	var slope := Basis(Vector3(0, 0, 1), atan(t[3]) * 0.8 * -sgn + 0.10)
	var sq := MeshInstance3D.new()
	sq.mesh = Squirrel.mesh()
	sq.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sq.layers = 8      # свой слой (4-й): слой 2 камера от первого лица прячет вместе с телом героя
	col_root.add_child(sq)
	sq.global_transform = Transform3D(Basis(Vector3(0, 0, sgn), Vector3.UP, Vector3(-sgn, 0, 0)) * slope.scaled(Vector3.ONE * SQ_SCALE), at)
	# свет только для белки — чтобы её было видно в глубине льда
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(0.85, 0.95, 1.0)
	lamp.light_energy = 1.4
	lamp.omni_range = 5.0
	lamp.light_cull_mask = 8
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 60.0
	col_root.add_child(lamp)
	lamp.global_position = at - out * 1.8 + Vector3(0, 0.9, 0)
	var win := c + out * (deep + front) * 0.5
	win.y = at.y
	for mi in _meshes:
		if mi.get_aabb().grow(4.0).has_point(win):
			mi.set_instance_shader_parameter("window_at", Vector4(win.x, win.y, win.z, 2.2))
	if OS.is_debug_build():
		print("белка во льду: ", at.snapped(Vector3.ONE * 0.1), " проход ", c.snapped(Vector3.ONE * 0.1), " стенка ", snappedf(front, 0.1), "–", snappedf(deep, 0.1))

# ---------------- обвал: назад пути нет ----------------

var _rain := {}
const FALL_T := 0.62
func _rain_step(dt: float) -> void:
	_rain.t += dt
	var mm: MultiMesh = _rain.mm
	var live := false
	for i in _rain.xfs.size():
		var q: Array = _rain.from[i]
		var xf: Transform3D = _rain.xfs[i]
		var k := clampf((_rain.t - q[0]) / FALL_T, 0.0, 1.0)
		if k < 1.0:
			live = true
			xf.origin.y += q[1] * (1.0 - k * k)
			xf.basis = Basis(q[2], q[3] * (1.0 - k)) * xf.basis
			if k <= 0.0:
				xf.basis = xf.basis.scaled(Vector3.ONE * 0.001)      # ещё не отвалилась от края
		else:
			# чуть просел и встал
			var u: float = (_rain.t - q[0] - FALL_T)
			if u < 0.5:
				live = true
				xf.origin.y += sin(u * 22.0) * 0.10 * (1.0 - u * 2.0)
		mm.set_instance_transform(i, xf)
	if not live:
		_rain = {}

var later := []               # остальные завалы — по одному за кадр
func _process(dt: float) -> void:
	if not _rain.is_empty():
		_rain_step(dt)
	if not later.is_empty():
		(later.pop_front() as Callable).call()

## Завалить все проходы. near — где обвал видно (там глыбы падают на глазах).
## Возвращает точку этого обвала (для тряски и снежной пыли).
func seal(near: Vector3) -> Vector3:
	sealed = true
	var best: Array = []
	for t in my_tunnels:
		if best.is_empty() or absf(t[0] - near.x) < absf(best[0] - near.x):
			best = t
	_plug(best, true)
	for t in my_tunnels:
		if t != best:
			later.append(_plug.bind(t, false))
	var c: Vector3 = best[1] + best[2] * (terrain.WALL_T - 4.0)
	c.y = _floor(best, c) + 3.0
	return c

var _plug_mesh: Mesh
var _plug_points: PackedVector3Array
func _plug(t: Array, animate: bool) -> void:
	if _plug_mesh == null:
		var sd := rng.randi() & 0xffff
		_plug_mesh = Blob.mesh(sd)
		_plug_points = Blob.points(sd, 0.45, Vector3(1.0, 0.78, 0.88), 2)
	var mesh := _plug_mesh
	var xfs := []
	# у арки — до свода, у расщелины — почти доверху, она кверху шире
	var top := 9.0 if t[4] == 0 else 60.0
	var rim := INF                 # выше краёв трещины глыбы не торчат
	var deep := [30.0, 30.0]       # глубина трещины слева и справа
	if t[4] == 1:
		var f0 := _floor(t, t[1] + t[2] * (terrain.WALL_T * 0.5))
		for i in 2:
			var e := INF
			for d: float in [7.0, 9.0, 11.0, 13.0]:
				e = minf(e, _top(t[0] + (terrain.PASS_HW + d) * (-1.0 if i == 0 else 1.0)))
			rim = minf(rim, e)
			deep[i] = maxf(8.0, e - f0)
	var y := 0.6
	while y < top:
		var hl: float = terrain.PASS_HW + (0.0 if t[4] == 0 else SLIT_W * (1.0 - pow(1.0 - minf(1.0, y / deep[0]), 1.0 / SLIT_POW)))
		var hw: float = terrain.PASS_HW + (0.0 if t[4] == 0 else SLIT_W * (1.0 - pow(1.0 - minf(1.0, y / deep[1]), 1.0 / SLIT_POW)))
		if t[4] == 0:
			# арка кверху уже — глыбы не лезут в лёд над ней
			hl = maxf(0.6, ARCH_HW * sqrt(maxf(0.0, 1.0 - pow(minf(1.0, (y + ARCH_BASE) / (ARCH_H + ARCH_BASE)), 1.0 / 0.7))) - 0.4)
			hw = hl
		for along in [terrain.WALL_T - 2.0, terrain.WALL_T - 6.5, 3.0, 8.0]:
			var x := -hl
			while x < hw + 0.5:
				var sc := rng.randf_range(1.9, 2.8)
				var p: Vector3 = t[1] + t[2] * (along + rng.randf_range(-1.0, 1.0)) + Vector3(x + rng.randf_range(-0.4, 0.4), 0, 0)
				p.y = _floor(t, p) + y + rng.randf_range(-0.4, 0.4)
				var bs := Basis.from_euler(Vector3(rng.randf_range(-0.5, 0.5), rng.randf() * TAU, rng.randf_range(-0.5, 0.5))).scaled(Vector3.ONE * sc)
				if p.y + sc * 1.2 < rim - 3.0:
					xfs.append(Transform3D(bs, p))
				x += 2.6
		y += 2.4
	var mmi := _blocks(mesh, xfs, self)
	if animate:
		# глыбы сыплются по одной: нижние раньше, каждая со своим поворотом
		var lo := INF
		var hi := -INF
		for xf: Transform3D in xfs:
			lo = minf(lo, xf.origin.y)
			hi = maxf(hi, xf.origin.y)
		_rain = {"mm": mmi.multimesh, "xfs": xfs, "t": 0.0, "from": []}
		for xf: Transform3D in xfs:
			var k: float = (xf.origin.y - lo) / maxf(1.0, hi - lo)
			_rain.from.append([k * 0.75 + rng.randf() * 0.22, rng.randf_range(17.0, 24.0), Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized(), rng.randf_range(-2.0, 2.0)])
		_rain_step(0.0)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(26.0, 50.0, terrain.WALL_T - 2.0)
	cs.shape = box
	body.add_child(cs)
	body.position = t[1] + t[2] * (terrain.WALL_T * 0.5) + Vector3(0, 20.0, 0)
	# глыбы, торчащие из коробки наружу, твёрдые сами — иначе в передние можно войти
	for xf: Transform3D in xfs:
		var along: float = (xf.origin - t[1]).dot(t[2])
		var r: float = xf.basis.get_scale().x * 1.3
		var up: float = xf.origin.y - t[1].y
		if along - r > 1.0 and along + r < terrain.WALL_T - 1.0 and up + r < 45.0:
			continue
		# размер вшит в точки: физика не любит растянутые формы
		var pts := PackedVector3Array()
		for q in _plug_points:
			pts.append(xf.basis * q)
		var hull := ConvexPolygonShape3D.new()
		hull.points = pts
		var hs := CollisionShape3D.new()
		hs.shape = hull
		hs.position = xf.origin - body.position
		body.add_child(hs)
	add_child(body)

## Локация ушла далеко вниз: остаётся только вид стены.
func visual_only() -> void:
	if is_instance_valid(col_root):
		col_root.queue_free()

## Вешки с флажками по бокам тропы — проход заметно издали, с обеих сторон.
func _flags(t: Array) -> void:
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.36, 0.25, 0.17)
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color(0.9, 0.25, 0.12)
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	var side := Vector3(-t[2].z, 0, t[2].x)
	for along in [-32.0, -13.0, terrain.WALL_T + 14.0, terrain.WALL_T + 34.0]:
		for sgn in [-1.0, 1.0]:
			var p: Vector3 = t[1] + t[2] * along + side * sgn * ((terrain.PASS_HW - 0.6))
			p.y = terrain.wall_ground(p.x, p.z)
			var lake = terrain.lake_at(p.x, p.z)
			if lake != null:
				p.y = lake[0].y      # вешки вмёрзли в лёд озера
			var pole := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.05
			cm.bottom_radius = 0.08
			cm.height = 4.0
			cm.radial_segments = 6
			pole.mesh = cm
			pole.material_override = wood
			col_root.add_child(pole)
			pole.global_position = p + Vector3(0, 1.7, 0)
			pole.rotation = Vector3(rng.randf_range(-0.06, 0.06), rng.randf() * TAU, rng.randf_range(-0.06, 0.06))
			var fl := MeshInstance3D.new()
			var pm := PrismMesh.new()
			pm.size = Vector3(0.75, 1.1, 0.03)
			fl.mesh = pm
			fl.material_override = cloth
			fl.position = Vector3(0.55, 1.55, 0)
			fl.rotation.z = -PI / 2
			pole.add_child(fl)
