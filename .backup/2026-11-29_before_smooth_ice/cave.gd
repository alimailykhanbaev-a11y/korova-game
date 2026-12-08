extends Node3D
## Пещера в горе 6: ~110 м над лагерем, смотрит на лагерь. Место и форма — terrain.cave (всегда одни и те же).
## Земля под пещерой вырезана до пола (terrain._carve_cave), а здесь — свод, стены и склон поверх.
## a — метры вглубь от входа, s — метры вбок. Что внутри — добавлять через point(a, s).

const A_END := 43.0
const S_END := 19.0
const RING := 22               # точек в арке
var terrain: Node3D
var cells := FastNoiseLite.new()
var soft := FastNoiseLite.new()
var faces := PackedVector3Array()
var inside_k := 0.0

func setup(tr: Node3D) -> void:
	terrain = tr
	cells.seed = 21
	cells.noise_type = FastNoiseLite.TYPE_CELLULAR
	cells.cellular_return_type = FastNoiseLite.RETURN_CELL_VALUE
	cells.frequency = 0.22
	soft.seed = 22
	soft.frequency = 0.09
	_inner()
	_skin()
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := ConcavePolygonShape3D.new()
	sh.backface_collision = true
	sh.set_faces(faces)
	cs.shape = sh
	body.add_child(cs)
	add_child(body)
	_boulders()
	_dark()

## Точка на полу пещеры.
func point(a: float, s: float) -> Vector3:
	var p: Vector3 = terrain.cave_point(a, s)
	p.y = terrain.height_at(p.x, p.z)
	return p

## Насколько глубоко внутри (0 — снаружи, 1 — в зале).
func depth(p: Vector3) -> float:
	var q: Vector2 = terrain.cave_local(p.x, p.z)
	if terrain.cave_sdf(q.x, q.y) > 0.0 or p.y > terrain.cave_pos.y + 10.0:
		return 0.0
	return smoothstep(1.0, 12.0, q.x)

func _hw(a: float) -> float:
	var c: float = terrain.CAVE_HW if a < terrain.CAVE_MID else 0.0
	var d: float = a - terrain.CAVE_MID
	return maxf(c, sqrt(maxf(0.0, terrain.CAVE_R * terrain.CAVE_R - d * d)))

func _ceil(a: float) -> float:
	var d: float = (a - terrain.CAVE_MID) / terrain.CAVE_R
	var dome := 8.5 * sqrt(maxf(0.0, 1.0 - d * d))
	return maxf(lerpf(5.6, 4.6, smoothstep(0.0, 8.0, a)) if a < terrain.CAVE_MID else 0.0, dome)

func _mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.95
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func _rock(p: Vector3) -> Color:
	var v := cells.get_noise_3d(p.x, p.y, p.z) * 0.5 + 0.5
	var band := soft.get_noise_2d(p.y * 8.0, (p.x + p.z) * 0.4) * 0.5 + 0.5
	return Color(0.36, 0.33, 0.31).lerp(Color(0.52, 0.48, 0.44), v * 0.6 + band * 0.4)

func _put(st: SurfaceTool, tri: Array) -> void:
	if (tri[1] - tri[0]).cross(tri[2] - tri[0]).length() < 0.0005:
		return
	var c := _rock((tri[0] + tri[1] + tri[2]) / 3.0)
	for v: Vector3 in tri:
		st.set_color(c)
		st.add_vertex(v)
		faces.append(v)

func _mesh(st: SurfaceTool, mat: Material) -> MeshInstance3D:
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	add_child(mi)
	return mi

## Точка свода: доля по арке f 0..1 слева направо.
func _arch(a: float, f: float) -> Vector3:
	var phi := PI * f
	var y := -0.8 + (_ceil(a) + 0.8) * pow(sin(phi), 0.75)
	var p: Vector3 = terrain.cave_point(a, -_hw(a) * cos(phi))
	p.y = terrain.cave_pos.y + y
	# неровности: у входа ноль, чтобы сошлось с краем скалы
	var k := smoothstep(0.0, 2.5, a) * smoothstep(0.0, 0.15, minf(f, 1.0 - f)) * smoothstep(terrain.CAVE_MID + terrain.CAVE_R, terrain.CAVE_MID + terrain.CAVE_R - 2.0, a)
	var n := cells.get_noise_3d(p.x, p.y, p.z) * 0.55 + soft.get_noise_3d(p.x * 2.0, p.y * 2.0, p.z * 2.0) * 0.8
	var mid: Vector3 = terrain.cave_point(a, 0.0)
	mid.y = terrain.cave_pos.y + 1.5
	return p + (p - mid).normalized() * n * k

func _rings() -> Array:
	var out := []
	var a := 0.0
	var end: float = terrain.CAVE_MID + terrain.CAVE_R
	while a < end - 3.0:
		out.append(a)
		a += 1.0
	for x in [3.0, 2.0, 1.2, 0.6, 0.2, 0.0]:
		out.append(end - x)
	return out

func _inner() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var rs := _rings()
	for r in rs.size() - 1:
		for k in RING:
			var f0 := float(k) / RING
			var f1 := float(k + 1) / RING
			var A := _arch(rs[r], f0)
			var B := _arch(rs[r], f1)
			var C := _arch(rs[r + 1], f0)
			var D := _arch(rs[r + 1], f1)
			_put(st, [A, B, C])
			_put(st, [B, D, C])
	_mesh(st, _mat())

## Верх скалы над пещерой: прежний склон, а у входа — каменный козырёк.
func _top(a: float, s: float) -> Vector3:
	var p: Vector3 = terrain.cave_point(a, s)
	var sd: float = terrain.cave_sdf(a, s)
	var y: float = terrain.pre_height_at(p.x, p.z) - 0.6 * smoothstep(5.0, 6.5, sd) + 0.04
	var half := _hw(clampf(a, 0.0, terrain.CAVE_MID)) + 4.6
	var e := 1.0 - pow(s / half, 2.0)
	if e > 0.0 and a <= terrain.CAVE_MID + 1.0:
		var lump := cells.get_noise_2d(p.x * 1.5, p.z * 1.5) * 0.7 + soft.get_noise_2d(p.x * 2.0, p.z * 2.0) * 0.8
		y = maxf(y, terrain.cave_pos.y - 1.0 + (_ceil(a) + 3.4 + lump * 1.6) * pow(e, 0.5))
	elif sd < 0.0:
		y = maxf(y, terrain.cave_pos.y + _ceil(a) + 1.5)
	p.y = y
	return p

func _skin() -> void:
	var rock := SurfaceTool.new()
	rock.begin(Mesh.PRIMITIVE_TRIANGLES)
	rock.set_smooth_group(-1)
	var land := SurfaceTool.new()
	land.begin(Mesh.PRIMITIVE_TRIANGLES)
	land.set_smooth_group(0)
	var na := int(A_END)
	var ns := int(S_END * 2.0)
	for i in na:
		for j in ns:
			var a := float(i)
			var s := j - S_END
			if terrain.cave_sdf(a + 0.5, s + 0.5) > 6.0:
				continue
			var q := [_top(a, s), _top(a, s + 1.0), _top(a + 1.0, s), _top(a + 1.0, s + 1.0)]
			var lift := 0.0
			for v: Vector3 in q:
				lift = maxf(lift, v.y - terrain.pre_height_at(v.x, v.z))
			for tri in [[q[0], q[2], q[1]], [q[1], q[2], q[3]]]:
				if lift > 0.5:
					_put(rock, tri)
				else:
					var ny := absf((tri[1] - tri[0]).cross(tri[2] - tri[0]).normalized().y)
					for v: Vector3 in tri:
						land.set_color(terrain._ground_color(v.x, v.z, v.y, ny))
						land.add_vertex(v)
						faces.append(v)
	# передняя грань: от козырька до арки
	var N := 48
	var half := S_END - 8.0
	for k in N:
		var s0 := lerpf(-half, half, float(k) / N)
		var s1 := lerpf(-half, half, float(k + 1) / N)
		var A := _top(0.0, s0)
		var B := _top(0.0, s1)
		var C := _low(s0)
		var D := _low(s1)
		A.y = maxf(A.y, C.y)
		B.y = maxf(B.y, D.y)
		var rows := 7
		for r in rows:
			var f0 := float(r) / rows
			var f1 := float(r + 1) / rows
			var q := [_face(A, C, f0), _face(B, D, f0), _face(A, C, f1), _face(B, D, f1)]
			_put(rock, [q[0], q[1], q[2]])
			_put(rock, [q[1], q[3], q[2]])
	_mesh(rock, _mat())
	var lm := _mesh(land, terrain.ground_mat)
	lm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED

## Бугристый фасад: между козырьком и аркой скала выпирает наружу.
func _face(top: Vector3, low: Vector3, f: float) -> Vector3:
	var p := top.lerp(low, f)
	var n := 1.1 + cells.get_noise_3d(p.x * 1.2, p.y * 1.2, p.z * 1.2) * 1.1 + soft.get_noise_3d(p.x * 2.5, p.y * 2.5, p.z * 2.5) * 1.2
	var k := sin(PI * f) * n * clampf((top.y - low.y) / 3.0, 0.0, 1.0)
	return p - Vector3(terrain.cave_in.x, 0, terrain.cave_in.y) * maxf(k, 0.0)

func _low(s: float) -> Vector3:
	var p: Vector3 = terrain.cave_point(0.0, s)
	var hw := _hw(0.0)
	p.y = terrain.cave_pos.y - 4.0
	if absf(s) < hw:
		p.y = terrain.cave_pos.y - 0.8 + (_ceil(0.0) + 0.8) * pow(sqrt(1.0 - pow(s / hw, 2.0)), 0.75)
	return p

## Валуны по бокам от входа.
func _boulders() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 66
	var by := {}
	for d in [[-1.0, -6.6, 2.2], [0.5, 6.9, 2.6], [-3.5, -8.0, 1.4], [-3.0, 8.4, 1.6], [-6.0, 6.8, 0.9], [-5.5, -6.5, 1.0], [2.0, -8.6, 2.8], [2.5, 9.2, 2.4]]:
		var p := point(d[0], d[1])
		var path: String = terrain.N + terrain.ROCKS[r.randi() % terrain.ROCKS.size()] + ".glb"
		if not by.has(path):
			by[path] = []
		by[path].append(Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * d[2]), p - Vector3(0, 0.35 * d[2], 0)))
	for path in by:
		terrain._nature_cell([path, by[path], 900.0, Vector2(1.05, 1.6), true, 0.0, ""], by[path], self)

## Внутри не светит небо: полумрак, у входа светлее.
func _dark() -> void:
	var rp := ReflectionProbe.new()
	rp.update_mode = ReflectionProbe.UPDATE_ONCE
	rp.interior = true
	rp.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	rp.ambient_color = Color(0.66, 0.6, 0.54)
	rp.ambient_color_energy = 0.45
	rp.blend_distance = 7.0
	rp.size = Vector3(24.0, 14.0, 40.0)
	rp.max_distance = 40.0
	rp.cull_mask = 0
	add_child(rp)
	rp.global_position = terrain.cave_point(20.5, 0.0) + Vector3(0, terrain.cave_pos.y + 4.5, 0)
	rp.rotation.y = atan2(terrain.cave_in.x, terrain.cave_in.y)
