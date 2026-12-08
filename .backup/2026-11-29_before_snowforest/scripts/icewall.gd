extends Node3D
## Ледяная стена поперёк горы, от края до края карты, — граница двух локаций. Это отдельная модель,
## стоящая на склоне: столбы льда с обоих боков, снег поверху. В ней сквозные проходы двух видов:
## ледяная арка и расщелина. Земля под стеной не прорезана, тропы ровняет terrain._carve_passes.
## Когда все герои прошли наверх, проходы заваливает льдом (seal) — назад пути нет.

const STEP_FAR := 2.6          # шаг столбцов вдоль стены
const STEP_NEAR := 0.9         # шаг у проходов
const SEG_LEN := 64            # столбцов в одном куске
const ROWS := 9                # вершин на боку
const ARCH_H := 8.5
const DEEP := 7.0              # насколько стена уходит под землю
const EDGE := 2240.0           # докуда тянется (за край карты)

var terrain: Node3D
var w := 0                     # номер стены
var rng := RandomNumberGenerator.new()
var cells := FastNoiseLite.new()
var soft := FastNoiseLite.new()
var mat: StandardMaterial3D
var my_tunnels := []
var col_root: Node3D           # столкновения и мелочь — убираются, когда локация далеко
var sealed := false
var _segs := []
var _deb := []

func _init() -> void:
	# ячейки дают ледяные глыбы с рёбрами, мягкий шум — общую неровность
	cells.seed = 4
	cells.noise_type = FastNoiseLite.TYPE_CELLULAR
	cells.cellular_return_type = FastNoiseLite.RETURN_CELL_VALUE
	cells.frequency = 0.11
	soft.seed = 9
	soft.frequency = 0.035

func setup(tr: Node3D, index: int) -> void:
	terrain = tr
	w = index
	rng.seed = hash([515, w, terrain.world_seed])
	cells.seed = 4 + (terrain.world_seed & 0xffff)
	soft.seed = 9 + (terrain.world_seed & 0xffff)
	for t in terrain.tunnels:
		if t[5] == w:
			my_tunnels.append(t)
	mat = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.38
	mat.metallic_specular = 0.55
	mat.rim_enabled = true
	mat.rim = 0.25
	col_root = Node3D.new()
	add_child(col_root)

## Вся тяжёлая работа — в потоке.
func compute() -> void:
	var xs := PackedFloat32Array()
	var x := -EDGE
	while x < EDGE:
		xs.append(x)
		x += STEP_NEAR if _near_pass(x)[1] < 20.0 else STEP_FAR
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

## Замкнутый контур стены в одном месте: наружный бок снизу вверх, верх, внутренний бок, низ.
func _column(x: float) -> PackedVector3Array:
	var u := Vector3(0, 0, 1)
	var r: float = terrain.wall_z(w, x)
	var at := func(s: float) -> Vector3: return Vector3(x, 0, r + s)
	var T: float = terrain.WALL_T * (0.95 + 0.14 * soft.get_noise_2d(x * 0.34, w * 90.0))
	var gnd := func(s: float) -> float:
		return terrain.ground_at(x, r + s)
	var g_out: float = maxf(gnd.call(2.0), gnd.call(9.0))
	var g_in: float = maxf(maxf(gnd.call(-T), gnd.call(-T - 8.0)), gnd.call(-T - 16.0))
	# высота: плавные волны, зубцы и отдельные глыбы повыше
	var base: float = maxf(g_out + 27.0, g_in + 17.0)
	var top: float = base + soft.get_noise_2d(x * 1.02, w * 90.0) * 9.0 + 3.0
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
		var c := cells.get_noise_3d(q.x, q.y * 0.55, q.z)
		var m := soft.get_noise_3d(q.x * 2.0, q.y * 2.0, q.z * 2.0)
		q += u * (c * 3.0 + m * 2.2) * bump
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
		put.call(lerpf(3.2, 0.6, sqrt(f)), lerpf(b_out, top, f), (0.5 if raise > 0.0 and k == 0 else 1.0))
	for k in 3:
		var f := (k + 1) / 4.0
		var q: Vector3 = at.call(-T * f)
		put.call(-T * f, top + (0.0 if open else 1.6 + cells.get_noise_2d(q.x, q.z) * 2.6), 0.4)
	for k in ROWS:
		var f := 1.0 - float(k) / (ROWS - 1)
		put.call(lerpf(-T - 3.2, -T - 0.6, sqrt(f)), lerpf(b_in, top, f), (-0.5 if raise > 0.0 and k == ROWS - 1 else -1.0))
	for k in 4:
		var f := (k + 1) / 5.0
		var q: Vector3 = at.call(-T * (1.0 - f))
		var y := lerpf(b_in, b_out, f)
		if raise > 0.0:
			y = _floor(t, q) + raise + cells.get_noise_3d(q.x, 3.0, q.z) * 0.7
		put.call(-T * (1.0 - f), y, 0.0)
	return out

func _segment(cols: Array, i0: int, i1: int) -> Array:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)      # гранёный лёд
	var faces := PackedVector3Array()
	var m := (cols[0] as PackedVector3Array).size()
	for i in range(i0, i1):
		var A: PackedVector3Array = cols[i]
		var B: PackedVector3Array = cols[i + 1]
		for k in m:
			var k2 := (k + 1) % m
			# обход как раньше: стена идёт с запада на восток, поэтому грани развёрнуты
			for tri in [[A[k], A[k2], B[k]], [B[k], A[k2], B[k2]]]:
				var nv: Vector3 = (tri[2] - tri[0]).cross(tri[1] - tri[0])
				if nv.length() < 0.001:
					continue
				nv = nv.normalized()
				var c := _ice((tri[0] + tri[1] + tri[2]) / 3.0, nv.y)
				for v in tri:
					st.set_color(c)
					st.add_vertex(v)
					faces.append(v)
	st.generate_normals()
	return [st.commit_to_arrays(), faces]

func _put_segment(s: Array) -> void:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, s[0])
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	add_child(mi)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := ConcavePolygonShape3D.new()
	sh.backface_collision = true
	sh.set_faces(s[1])
	cs.shape = sh
	body.add_child(cs)
	col_root.add_child(body)

func _ice(p: Vector3, ny: float) -> Color:
	var v := cells.get_noise_3d(p.x * 1.3, p.y * 0.8, p.z * 1.3) * 0.5 + 0.5
	var band := soft.get_noise_2d(p.y * 9.0, (p.x + p.z) * 0.3) * 0.5 + 0.5
	var c := Color(0.50, 0.66, 0.78).lerp(Color(0.76, 0.87, 0.94), v * 0.65 + band * 0.35)
	# вмёрзшие полосы камня и грязи
	var dirt := smoothstep(0.62, 0.8, soft.get_noise_3d(p.x * 0.7 + 90.0, p.y * 3.0, p.z * 0.7) * 0.5 + 0.5)
	c = c.lerp(Color(0.42, 0.42, 0.43), dirt * 0.6)
	c = c.lerp(Color(0.93, 0.96, 1.0), smoothstep(0.35, 0.65, ny))      # снег на полках
	return c.lerp(Color(0.36, 0.56, 0.74), smoothstep(-0.2, -0.8, ny))  # своды — глубокий синий лёд

# ---------------- обломки и вешки ----------------

func _random_hull() -> PackedVector3Array:
	var pts := PackedVector3Array()
	for i in 14:
		var d := Vector3(rng.randfn(), rng.randfn() * 0.8, rng.randfn()).normalized()
		pts.append(d * Vector3(1.0, rng.randf_range(0.6, 0.95), rng.randf_range(0.7, 1.0)))
	return pts

## Обвалившиеся глыбы льда у подножия с обеих сторон.
func _plan_debris() -> void:
	for kind in 4:
		var pts := _random_hull()
		var by := {}
		for i in 300:
			var x := rng.randf_range(-1990.0, 1990.0)
			var outer := rng.randf() < 0.6
			var s: float = (2.0 + absf(rng.randfn()) * 7.0) if outer else (-terrain.WALL_T - 2.0 - absf(rng.randfn()) * 6.0)
			# обвалы собираются кучами
			if soft.get_noise_2d(x * 1.7, w * 70.0) < -0.05:
				continue
			var p := Vector2(x, terrain.wall_z(w, x) + s)
			if terrain.in_tunnel(p.x, p.y, 3.5):
				continue
			var sc := rng.randf_range(0.5, 1.4) if rng.randf() < 0.7 else rng.randf_range(1.6, 3.6)
			var b := Basis.from_euler(Vector3(rng.randf_range(-0.4, 0.4), rng.randf() * TAU, rng.randf_range(-0.4, 0.4))).scaled(Vector3.ONE * sc)
			var key := int((x + 2000.0) / 250.0)
			if not by.has(key):
				by[key] = []
			by[key].append(Transform3D(b, Vector3(p.x, terrain.height_at(p.x, p.y) + sc * 0.15, p.y)))
		_deb.append([_hull_mesh(pts), pts, by])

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
	return mmi

# ---------------- обвал: назад пути нет ----------------

var later := []               # остальные завалы — по одному за кадр
func _process(_dt: float) -> void:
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
		_plug_mesh = _hull_mesh(_random_hull())
	var mesh := _plug_mesh
	var xfs := []
	# у арки — до свода, у расщелины — почти доверху, она кверху шире
	var top := 9.0 if t[4] == 0 else 27.0
	var y := 0.6
	while y < top:
		var hw: float = terrain.PASS_HW + (0.0 if t[4] == 0 else 7.0 * pow(y / 30.0, 2.0))
		for along in [terrain.WALL_T - 2.0, terrain.WALL_T - 6.5, 3.0, 8.0]:
			var x := -hw
			while x < hw + 0.5:
				var sc := rng.randf_range(1.9, 2.8)
				var p: Vector3 = t[1] + t[2] * (along + rng.randf_range(-1.0, 1.0)) + Vector3(x + rng.randf_range(-0.4, 0.4), 0, 0)
				p.y = _floor(t, p) + y + rng.randf_range(-0.4, 0.4)
				xfs.append(Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.5, 0.5), rng.randf() * TAU, rng.randf_range(-0.5, 0.5))).scaled(Vector3.ONE * sc), p))
				x += 2.6
		y += 2.4
	var mmi := _blocks(mesh, xfs, self)
	if animate:
		mmi.position.y = 22.0
		var tw := create_tween()
		tw.tween_property(mmi, "position:y", 0.0, 0.75).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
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

func _hull_mesh(pts: PackedVector3Array) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	# грани выпуклой оболочки перебором: точек мало
	var n := pts.size()
	for i in n:
		for j in range(i + 1, n):
			for k in range(j + 1, n):
				var nv := (pts[j] - pts[i]).cross(pts[k] - pts[i]).normalized()
				var lo := 0.0
				var hi := 0.0
				for p in pts:
					var d := nv.dot(p - pts[i])
					lo = minf(lo, d)
					hi = maxf(hi, d)
				if lo < -0.0001 and hi > 0.0001:
					continue
				var tri := [pts[i], pts[k], pts[j]]
				if hi > 0.0001:
					tri = [pts[i], pts[j], pts[k]]
					nv = -nv
				var c := Color(0.62, 0.77, 0.87).lerp(Color(0.93, 0.96, 1.0), smoothstep(0.3, 0.7, nv.y))
				for v in tri:
					st.set_color(c)
					st.add_vertex(v)
	st.generate_normals()
	return st.commit()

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
			p.y = terrain.height_at(p.x, p.z)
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
