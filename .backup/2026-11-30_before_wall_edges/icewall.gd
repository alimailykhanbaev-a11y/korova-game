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
const ARCH_H := 8.5
const DEEP := 7.0              # насколько стена уходит под землю
const EDGE := 2240.0           # докуда тянется (за край карты)

var terrain: Node3D
var w := 0                     # номер стены
var rng := RandomNumberGenerator.new()
var soft := FastNoiseLite.new()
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

func setup(tr: Node3D, index: int) -> void:
	terrain = tr
	w = index
	rng.seed = hash([515, w, terrain.world_seed])
	soft.seed = 9 + (terrain.world_seed & 0xffff)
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
		x += STEP_NEAR if _near_pass(x)[1] < 16.0 else STEP_FAR
	var cols: Array = []
	for c in xs:
		cols.append(_column(c))
	for s0 in range(0, cols.size() - 1, SEG_LEN):
		_segs.append(_segment(cols, s0, mini(s0 + SEG_LEN, cols.size() - 1)))
	_plan_debris()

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
func _column(x: float) -> PackedVector3Array:
	var u := Vector3(0, 0, 1)
	var r: float = terrain.wall_z(w, x)
	var at := func(s: float) -> Vector3: return Vector3(x, 0, r + s)
	var T := _thick(x)
	var gnd := func(s: float) -> float:
		return terrain.wall_ground(x, r + s)
	var top := _top(x)
	var np := _near_pass(x)
	var t: Array = np[0]
	var side: float = np[1]
	var raise := 0.0           # свод арки
	var open := false
	if not t.is_empty():
		var hw: float = terrain.PASS_HW + soft.get_noise_2d(x * 4.5, w * 90.0) * 0.8
		if t[4] == 0:
			if side < hw:
				raise = ARCH_H * sqrt(1.0 - pow(side / hw, 2.0)) + 0.4
		else:
			var f: float = _floor(t, at.call(-T * 0.5))
			if side < hw:
				open = true
			else:
				# расщелина расширяется кверху
				top = lerpf(f, top, sqrt(clampf((side - hw) / 7.0, 0.0, 1.0)))
	var out := PackedVector3Array()
	var lo_out: float = minf(gnd.call(0.0), gnd.call(5.0)) - DEEP
	var lo_in: float = minf(gnd.call(-T), gnd.call(-T - 6.0)) - DEEP
	var put := func(s: float, y: float, bump: float) -> void:
		var q: Vector3 = at.call(s)
		q.y = y
		# большие волны, вертикальные натёки и мелкая рябь — без рёбер
		var m := soft.get_noise_3d(q.x * 1.6, q.y * 1.1, q.z * 1.6)
		var fl := soft.get_noise_3d(q.x * 5.0, q.y * 0.8, q.z * 5.0 + 300.0)
		var rp := soft.get_noise_3d(q.x * 8.0, q.y * 6.0, q.z * 8.0 + 700.0)
		q += u * (m * 4.2 + fl * 2.0 + rp * 0.5) * bump
		out.append(q)
	var b_out := lo_out
	var b_in := lo_in
	if raise > 0.0:
		b_out = _floor(t, at.call(0.0)) + raise
		b_in = _floor(t, at.call(-T)) + raise
	if open:
		top = minf(lo_out, lo_in) - 2.0
		b_out = top
		b_in = top
	for k in ROWS:
		var f := float(k) / (ROWS - 1)
		# внизу стена чуть шире, вверху козырёк
		put.call(lerpf(3.2, 0.6, sqrt(f)) - 3.0 * pow(f, 7.0), lerpf(b_out, top, f), (0.5 if raise > 0.0 and k == 0 else 1.0))
	for k in 3:
		var f := (k + 1) / 4.0
		var q: Vector3 = at.call(-T * f)
		put.call(-T * f, top + (0.0 if open else 1.3 + soft.get_noise_2d(q.x * 2.0, q.z * 2.0) * 2.0), 0.4)
	for k in ROWS:
		var f := 1.0 - float(k) / (ROWS - 1)
		put.call(lerpf(-T - 3.2, -T - 0.6, sqrt(f)) + 3.0 * pow(f, 7.0), lerpf(b_in, top, f), (-0.5 if raise > 0.0 and k == ROWS - 1 else -1.0))
	for k in 4:
		var f := (k + 1) / 5.0
		var q: Vector3 = at.call(-T * (1.0 - f))
		var y := lerpf(b_in, b_out, f)
		if raise > 0.0:
			y = _floor(t, q) + raise + soft.get_noise_3d(q.x * 5.0, 3.0, q.z * 5.0) * 0.8
		put.call(-T * (1.0 - f), y, 0.0)
	return out

func _segment(cols: Array, i0: int, i1: int) -> Array:
	var m := (cols[0] as PackedVector3Array).size()
	var vs := PackedVector3Array()
	var norms := PackedVector3Array()
	var cs := PackedColorArray()
	var ids := PackedInt32Array()
	var faces := PackedVector3Array()
	for i in range(i0, i1 + 1):
		var L: PackedVector3Array = cols[maxi(i - 1, 0)]
		var C: PackedVector3Array = cols[i]
		var Rt: PackedVector3Array = cols[mini(i + 1, cols.size() - 1)]
		for k in m:
			vs.append(C[k])
			# общая нормаль на все соседние грани — поверхность выглядит гладкой
			var nv := (Rt[k] - L[k]).cross(C[(k + 1) % m] - C[(k + m - 1) % m])
			norms.append(nv.normalized() if nv.length() > 0.001 else Vector3.UP)
			var thin := 0.0        # к гребню лёд тоньше, сквозь него светит
			if k < ROWS:
				thin = smoothstep(0.45, 1.0, float(k) / (ROWS - 1))
			elif k < ROWS + 3:
				thin = 1.0
			elif k < ROWS * 2 + 3:
				thin = smoothstep(0.45, 1.0, 1.0 - float(k - ROWS - 3) / (ROWS - 1))
			var dirt := smoothstep(0.64, 0.85, soft.get_noise_3d(C[k].x * 0.7 + 90.0, C[k].y * 3.0, C[k].z * 0.7) * 0.5 + 0.5)
			cs.append(Color(dirt, thin, 1.0 if k >= ROWS * 2 + 3 else 0.0))
	for i in range(i0, i1):
		var A: PackedVector3Array = cols[i]
		var B: PackedVector3Array = cols[i + 1]
		for k in m:
			var k2 := (k + 1) % m
			var o := (i - i0) * m
			for t in [[A[k], A[k2], B[k], o + k, o + k2, o + m + k], [B[k], A[k2], B[k2], o + m + k, o + k2, o + m + k2]]:
				if (t[2] - t[0]).cross(t[1] - t[0]).length() < 0.001:
					continue
				ids.append_array([t[3], t[4], t[5]])
				faces.append_array([t[0], t[1], t[2]])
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

func _frozen_squirrel(t: Array) -> void:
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
		return
	for d: float in [-0.3, 0.0, 0.3]:
		y = maxf(y, terrain.wall_ground(c.x + out.x * (r0.y + 0.2), c.z + d) + 0.25)
	var r1 := _ice_depth(near, Vector3(c.x, y, c.z), out)
	if r1.y == 0.0:
		return
	var front := r1.x
	var deep := r1.y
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
func _plug(t: Array, animate: bool) -> void:
	if _plug_mesh == null:
		_plug_mesh = Blob.mesh(rng.randi() & 0xffff)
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
		var hl: float = terrain.PASS_HW + (0.0 if t[4] == 0 else 7.0 * pow(minf(1.0, y / deep[0]), 2.0))
		var hw: float = terrain.PASS_HW + (0.0 if t[4] == 0 else 7.0 * pow(minf(1.0, y / deep[1]), 2.0))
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
	add_child(body)
	body.position = t[1] + t[2] * (terrain.WALL_T * 0.5) + Vector3(0, 20.0, 0)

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
