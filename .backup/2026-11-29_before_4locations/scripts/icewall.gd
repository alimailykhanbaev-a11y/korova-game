extends Node3D
## Ледяная стена вокруг горы — граница «Подножия» и «Ледника». Это отдельная модель, стоящая
## на склоне: столбы льда с обоих боков, снег поверху. В ней сквозные проходы двух видов:
## ледяная арка и расщелина. Земля под стеной не прорезана, тропы ровняет terrain._carve_passes.

const STEP_FAR := 2.6          # шаг столбцов вдоль стены
const STEP_NEAR := 0.9         # шаг у проходов
const SEG := 48                # на сколько кусков разрезана стена
const ROWS := 9                # вершин на боку
const ARCH_H := 8.5
const DEEP := 7.0              # насколько стена уходит под землю

var terrain: Node3D
var rng := RandomNumberGenerator.new()
var cells := FastNoiseLite.new()
var soft := FastNoiseLite.new()
var mat: StandardMaterial3D

func setup(tr: Node3D) -> void:
	terrain = tr
	rng.seed = 515
	# ячейки дают ледяные глыбы с рёбрами, мягкий шум — общую неровность
	cells.seed = 4
	cells.noise_type = FastNoiseLite.TYPE_CELLULAR
	cells.cellular_return_type = FastNoiseLite.RETURN_CELL_VALUE
	cells.frequency = 0.11
	soft.seed = 9
	soft.frequency = 0.035
	mat = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.38
	mat.metallic_specular = 0.55
	mat.rim_enabled = true
	mat.rim = 0.25
	_build_wall()
	_debris()
	for t in terrain.tunnels:
		_flags(t)

# ---------------- стена ----------------

## Где идёт столбец относительно ближайшего прохода: [проход, расстояние вбок] .
func _near_pass(a: float) -> Array:
	var best: Array = []
	var bd := INF
	var u := Vector3(cos(a), 0, sin(a))
	var p: Vector3 = u * terrain.ring_r(a)
	for t in terrain.tunnels:
		var d: Vector3 = p - t[1]
		d.y = 0.0
		var side: float = absf(d.dot(Vector3(-t[2].z, 0, t[2].x)))
		if d.length() < 60.0 and side < bd:
			bd = side
			best = t
	return [best, bd]

func _floor(t: Array, p: Vector3) -> float:
	return t[1].y + (p - t[1]).dot(t[2]) * t[3]

func _build_wall() -> void:
	var angs := PackedFloat32Array()
	var a := 0.0
	while a < TAU - 0.0005:
		angs.append(a)
		a += (STEP_NEAR if _near_pass(a)[1] < 20.0 else STEP_FAR) / terrain.ring_r(a)
	var cols: Array = []
	for ang in angs:
		cols.append(_column(ang))
	var n := cols.size()
	var per := int(ceil(float(n) / SEG))
	for s0 in range(0, n, per):
		_segment(cols, s0, mini(s0 + per, n))

## Замкнутый контур стены в одном месте: наружный бок снизу вверх, верх, внутренний бок, низ.
func _column(a: float) -> PackedVector3Array:
	var u := Vector3(cos(a), 0, sin(a))
	var r: float = terrain.ring_r(a)
	var T: float = terrain.WALL_T * (0.95 + 0.14 * soft.get_noise_2d(u.x * 300.0, u.z * 300.0))
	var gnd := func(s: float) -> float:
		var q := u * (r + s)
		return terrain.height_at(q.x, q.z)
	var g_out: float = maxf(gnd.call(2.0), gnd.call(9.0))
	var g_in: float = maxf(gnd.call(-T), gnd.call(-T - 8.0))
	# высота: плавные волны, зубцы и отдельные глыбы повыше
	var base: float = maxf(g_out + 27.0, g_in + 17.0)
	var top: float = base + soft.get_noise_2d(u.x * 900.0, u.z * 900.0) * 9.0 + 3.0
	var np := _near_pass(a)
	var t: Array = np[0]
	var side: float = np[1]
	var raise := 0.0           # свод арки
	var open := false
	if not t.is_empty():
		var hw: float = terrain.PASS_HW + soft.get_noise_2d(u.x * 4000.0, u.z * 4000.0) * 0.8
		if t[4] == 0:
			if side < hw:
				raise = ARCH_H * sqrt(1.0 - pow(side / hw, 2.0)) + 0.4
		else:
			var f: float = _floor(t, u * (r - T * 0.5))
			if side < hw:
				open = true
			else:
				# расщелина расширяется кверху
				top = lerpf(f, top, sqrt(clampf((side - hw) / 7.0, 0.0, 1.0)))
	var out := PackedVector3Array()
	var lo_out: float = minf(gnd.call(0.0), gnd.call(5.0)) - DEEP
	var lo_in: float = minf(gnd.call(-T), gnd.call(-T - 6.0)) - DEEP
	var put := func(s: float, y: float, bump: float) -> void:
		var q := u * (r + s)
		q.y = y
		var c := cells.get_noise_3d(q.x, q.y * 0.55, q.z)
		var m := soft.get_noise_3d(q.x * 2.0, q.y * 2.0, q.z * 2.0)
		q += u * (c * 3.0 + m * 2.2) * bump
		out.append(q)
	var b_out := lo_out
	var b_in := lo_in
	if raise > 0.0:
		b_out = _floor(t, u * r) + raise
		b_in = _floor(t, u * (r - T)) + raise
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
		var q := u * (r - T * f)
		put.call(-T * f, top + (0.0 if open else 1.6 + cells.get_noise_2d(q.x, q.z) * 2.6), 0.4)
	for k in ROWS:
		var f := 1.0 - float(k) / (ROWS - 1)
		put.call(lerpf(-T - 3.2, -T - 0.6, sqrt(f)), lerpf(b_in, top, f), (-0.5 if raise > 0.0 and k == ROWS - 1 else -1.0))
	for k in 4:
		var f := (k + 1) / 5.0
		var q := u * (r - T * (1.0 - f))
		var y := lerpf(b_in, b_out, f)
		if raise > 0.0:
			y = _floor(t, q) + raise + cells.get_noise_3d(q.x, 3.0, q.z) * 0.7
		put.call(-T * (1.0 - f), y, 0.0)
	return out

func _segment(cols: Array, i0: int, i1: int) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)      # гранёный лёд
	var faces := PackedVector3Array()
	var m := (cols[0] as PackedVector3Array).size()
	for i in range(i0, i1):
		var A: PackedVector3Array = cols[i]
		var B: PackedVector3Array = cols[(i + 1) % cols.size()]
		for k in m:
			var k2 := (k + 1) % m
			for tri in [[A[k], B[k], A[k2]], [B[k], B[k2], A[k2]]]:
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
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	add_child(mi)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := ConcavePolygonShape3D.new()
	sh.backface_collision = true
	sh.set_faces(faces)
	cs.shape = sh
	body.add_child(cs)
	add_child(body)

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

## Обвалившиеся глыбы льда у подножия с обеих сторон.
func _debris() -> void:
	for kind in 4:
		var pts := PackedVector3Array()
		for i in 14:
			var d := Vector3(rng.randfn(), rng.randfn() * 0.8, rng.randfn()).normalized()
			pts.append(d * Vector3(1.0, rng.randf_range(0.6, 0.95), rng.randf_range(0.7, 1.0)))
		var hull := ConvexPolygonShape3D.new()
		hull.points = pts
		var fc := _hull_mesh(pts)
		var body := StaticBody3D.new()
		var by := {}
		for i in 330:
			var a := rng.randf() * TAU
			var r: float = terrain.ring_r(a)
			var outer := rng.randf() < 0.6
			var s: float = (2.0 + absf(rng.randfn()) * 7.0) if outer else (-terrain.WALL_T - 2.0 - absf(rng.randfn()) * 6.0)
			# обвалы собираются кучами
			if soft.get_noise_2d(cos(a) * 1500.0, sin(a) * 1500.0) < -0.05:
				continue
			var p := Vector2(cos(a), sin(a)) * (r + s)
			if terrain.in_tunnel(p.x, p.y, 3.5):
				continue
			var sc := rng.randf_range(0.5, 1.4) if rng.randf() < 0.7 else rng.randf_range(1.6, 3.6)
			var b := Basis.from_euler(Vector3(rng.randf_range(-0.4, 0.4), rng.randf() * TAU, rng.randf_range(-0.4, 0.4))).scaled(Vector3.ONE * sc)
			var xf := Transform3D(b, Vector3(p.x, terrain.height_at(p.x, p.y) + sc * 0.15, p.y))
			var key := int(a / TAU * 24.0)
			if not by.has(key):
				by[key] = []
			by[key].append(xf)
			if sc > 0.8:
				var cs := CollisionShape3D.new()
				cs.shape = hull
				cs.transform = xf
				body.add_child(cs)
		add_child(body)
		for key in by:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = fc
			mm.instance_count = by[key].size()
			for i in by[key].size():
				mm.set_instance_transform(i, by[key][i])
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.material_override = mat
			mmi.visibility_range_end = 900.0
			add_child(mmi)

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
			var p: Vector3 = t[1] + t[2] * along + side * sgn * (terrain.PASS_HW - 0.6)
			p.y = terrain.height_at(p.x, p.z)
			var pole := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.05
			cm.bottom_radius = 0.08
			cm.height = 4.0
			cm.radial_segments = 6
			pole.mesh = cm
			pole.material_override = wood
			add_child(pole)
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
