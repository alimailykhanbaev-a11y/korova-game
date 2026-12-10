extends Node3D
## Пещера в горе 6: ~110 м над лагерем, смотрит на лагерь. Место и форма — terrain.cave (всегда одни и те же).
## Земля под пещерой вырезана до пола (terrain._carve_cave), а здесь — свод, стены и склон поверх.
## a — метры вглубь от входа, s — метры вбок. Что внутри — добавлять через point(a, s).

const A_END := 43.0
const S_END := 19.0
const Blob := preload("res://scripts/blob.gd")
const RING := 56               # точек в арке
var terrain: Node3D
var soft := FastNoiseLite.new()
var faces := PackedVector3Array()
var rock_mat: ShaderMaterial

func setup(tr: Node3D) -> void:
	terrain = tr
	soft.seed = 22
	soft.frequency = 0.09
	rock_mat = ShaderMaterial.new()
	rock_mat.shader = load("res://scripts/rock.gdshader")
	for k in ["noise_tex", "noise_normal"]:
		rock_mat.set_shader_parameter(k, terrain.ground_mat.get_shader_parameter(k))
	_inner()
	_floor_mesh()
	_skin()
	var body := StaticBody3D.new()
	body.set_meta("stone", true)      # звук шагов
	var cs := CollisionShape3D.new()
	var sh := ConcavePolygonShape3D.new()
	sh.backface_collision = true
	sh.set_faces(faces)
	cs.shape = sh
	body.add_child(cs)
	add_child(body)
	_boulders()
	_drips()
	_dark()

## Точка на полу пещеры.
func point(a: float, s: float) -> Vector3:
	var p: Vector3 = terrain.cave_point(a, s)
	p.y = maxf(terrain.height_at(p.x, p.z), _floor_y(a, s)) if terrain.cave_sdf(a, s) < 0.5 else terrain.height_at(p.x, p.z)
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

func _put(st: SurfaceTool, tri: Array) -> void:
	if (tri[1] - tri[0]).cross(tri[2] - tri[0]).length() < 0.0005:
		return
	for v: Vector3 in tri:
		st.set_color(Color.WHITE)
		st.add_vertex(v)
		faces.append(v)

## Пол: чуть бугристый камень, у входа сходит на нет.
func _floor_y(a: float, s: float) -> float:
	var p: Vector3 = terrain.cave_point(a, s)
	var n := soft.get_noise_2d(p.x * 2.2, p.z * 2.2) * 0.5 + 0.5
	var side := smoothstep(-2.2, 0.3, terrain.cave_sdf(a, s))        # у стен пол приподнят
	return terrain.cave_pos.y - 0.02 + smoothstep(0.0, 4.0, a) * (n * 0.28 + side * 0.4)

func _floor_mesh() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var step := 0.5
	for i in int(36.5 / step):
		for j in int(24.0 / step):
			var a := i * step
			var s := j * step - 12.0
			if terrain.cave_sdf(a + step * 0.5, s + step * 0.5) > 1.6:
				continue
			var q := []
			for d in [[0, 0], [0, 1], [1, 0], [1, 1]]:
				var p: Vector3 = terrain.cave_point(a + d[0] * step, s + d[1] * step)
				p.y = _floor_y(a + d[0] * step, s + d[1] * step)
				q.append(p)
			_put(st, [q[0], q[2], q[1]])
			_put(st, [q[1], q[2], q[3]])
	_mesh(st, rock_mat)

## Сталактиты сверху и сталагмиты под ними; в середине зала и прохода пусто.
func _drips() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 77
	var kinds := [_drip_mesh(1), _drip_mesh(2), _drip_mesh(3)]
	var xfs := [[], [], []]
	var body := StaticBody3D.new()
	body.set_meta("stone", true)      # звук шагов
	var put := func(a: float, s: float, wide: float, up: float, down: float) -> void:
		var k := r.randi() % 3
		var hw := _hw(a)
		var f := acos(clampf(-s / hw, -1.0, 1.0)) / PI
		var top := _arch(a, f)
		if up > 0.0:
			xfs[k].append(Transform3D(Basis(Vector3.UP, r.randf() * TAU) * Basis.from_scale(Vector3(wide, -up, wide)) , top + Vector3(0, 0.35, 0)))
		if down > 0.0:
			var base: Vector3 = terrain.cave_point(a, s)
			base.y = _floor_y(a, s) - 0.12
			xfs[k].append(Transform3D(Basis(Vector3.UP, r.randf() * TAU) * Basis.from_scale(Vector3(wide * 1.15, down, wide * 1.15)), base))
			var cyl := CylinderShape3D.new()
			cyl.radius = wide * 0.75
			cyl.height = down
			var so := body.create_shape_owner(body)
			body.shape_owner_set_transform(so, Transform3D(Basis.IDENTITY, base + Vector3(0, down * 0.5, 0)))
			body.shape_owner_add_shape(so, cyl)
	for i in 70:
		# пучками под сводом
		var a := r.randf_range(9.0, terrain.CAVE_MID + 7.5)
		var s := r.randf_range(-0.85, 0.85) * _hw(a)
		if soft.get_noise_2d(a * 4.0, s * 4.0) < 0.02:
			continue
		for n in r.randi_range(2, 4):
			var a2 := a + r.randf_range(-0.9, 0.9)
			var s2 := clampf(s + r.randf_range(-0.9, 0.9), -_hw(a2) * 0.9, _hw(a2) * 0.9)
			var room := _ceil(a2) * 0.3
			put.call(a2, s2, r.randf_range(0.10, 0.28), r.randf_range(0.5, 1.0) * minf(room, 2.2), 0.0)
	for q in [[19.0, -5.6, 0.45, 1.6, 1.3], [20.0, -6.4, 0.3, 1.0, 0.8], [30.5, 5.4, 0.6, 2.4, 1.9], [31.4, 4.2, 0.35, 1.4, 0.9],
			[27.5, -8.0, 0.5, 1.6, 1.6], [28.4, -7.2, 0.3, 1.2, 0.7], [22.0, 7.6, 0.4, 1.3, 1.1], [14.0, 3.0, 0.28, 0.9, 0.6], [11.5, -3.1, 0.3, 0.8, 0.5]]:
		put.call(q[0], q[1], q[2], q[3], q[4])
	for k in 3:
		# у перевёрнутых (сталактитов) грани вывернуты, но камень рисуется с двух сторон
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = kinds[k]
		mm.instance_count = xfs[k].size()
		for i in xfs[k].size():
			mm.set_instance_transform(i, xfs[k][i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = rock_mat
		mmi.visibility_range_end = 120.0
		add_child(mmi)
	# обкатанные камни у стен
	for q in [[7.0, 3.1, 0.6], [8.2, 3.4, 0.35], [16.5, -5.0, 0.8], [17.6, -4.6, 0.4], [33.2, -2.0, 1.0], [32.6, 0.2, 0.5], [24.0, 9.0, 0.9], [13.0, -3.4, 0.5]]:
		var sd := r.randi() & 0xffff
		var xf := Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * q[2]), point(q[0], q[1]) + Vector3(0, 0.2 * q[2], 0))
		var mi := MeshInstance3D.new()
		mi.mesh = Blob.mesh(sd, 0.4, Vector3(1.0, 0.7, 0.85), Color.WHITE)
		mi.material_override = rock_mat
		add_child(mi)
		mi.global_transform = xf
		var hull := ConvexPolygonShape3D.new()
		hull.points = Blob.points(sd, 0.4, Vector3(1.0, 0.7, 0.85))
		var so := body.create_shape_owner(body)
		body.shape_owner_set_transform(so, xf)
		body.shape_owner_add_shape(so, hull)
	add_child(body)

## Оплывший каменный конус высотой 1 и радиусом около 1 у основания.
func _drip_mesh(sd: int) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var seg := 14
	var rows := 14
	var pt := func(i: int, k: int) -> Vector3:
		var t := float(i) / rows
		var an := TAU * float(k % seg) / seg
		var rad := pow(1.0 - t, 1.5) * (1.0 + sin(t * 17.0 + sd * 2.0) * 0.10) + 0.05 * (1.0 - t)
		rad *= 1.0 + soft.get_noise_3d(cos(an) * 12.0, t * 10.0 + sd * 50.0, sin(an) * 12.0) * 0.5
		return Vector3(cos(an) * rad + sin(t * 4.0 + sd) * 0.10 * t, t, sin(an) * rad)
	for i in rows:
		for k in seg:
			var q := [pt.call(i, k), pt.call(i, k + 1), pt.call(i + 1, k), pt.call(i + 1, k + 1)]
			for tri in [[q[0], q[1], q[2]], [q[1], q[3], q[2]]]:
				for v: Vector3 in tri:
					st.set_color(Color.WHITE)
					st.add_vertex(v)
	st.generate_normals()
	return st.commit()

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
	# крупные вздутия и ниши, поверх — мелкие бугры
	var n := soft.get_noise_3d(p.x * 1.5, p.y * 2.0, p.z * 1.5) * 1.5 + soft.get_noise_3d(p.x * 5.0, p.y * 7.0, p.z * 5.0) * 0.4
	var mid: Vector3 = terrain.cave_point(a, 0.0)
	mid.y = terrain.cave_pos.y + 1.5
	return p + (p - mid).normalized() * n * k

func _rings() -> Array:
	var out := []
	var a := 0.0
	var end: float = terrain.CAVE_MID + terrain.CAVE_R
	while a < end - 3.0:
		out.append(a)
		a += 0.5
	for x in [3.0, 2.0, 1.2, 0.6, 0.2, 0.0]:
		out.append(end - x)
	return out

func _inner() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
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
	_mesh(st, rock_mat)

## Верх скалы над пещерой: прежний склон, а у входа — каменный козырёк.
func _top(a: float, s: float) -> Vector3:
	var p: Vector3 = terrain.cave_point(a, s)
	var sd: float = terrain.cave_sdf(a, s)
	var y: float = terrain.pre_height_at(p.x, p.z) - 0.6 * smoothstep(5.0, 6.5, sd) + 0.04
	var half := _hw(clampf(a, 0.0, terrain.CAVE_MID)) + 4.6
	var e := 1.0 - pow(s / half, 2.0)
	if e > 0.0 and a <= terrain.CAVE_MID + 1.0:
		var lump := soft.get_noise_2d(p.x * 2.0, p.z * 2.0) * 1.2
		y = maxf(y, terrain.cave_pos.y - 1.0 + (_ceil(a) + 3.4 + lump * 1.6) * pow(e, 0.5))
	elif sd < 0.0:
		y = maxf(y, terrain.cave_pos.y + _ceil(a) + 1.5)
	p.y = y
	return p

func _skin() -> void:
	var rock := SurfaceTool.new()
	rock.begin(Mesh.PRIMITIVE_TRIANGLES)
	rock.set_smooth_group(0)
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
	var N := 72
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
		var rows := 12
		for r in rows:
			var f0 := float(r) / rows
			var f1 := float(r + 1) / rows
			var q := [_face(A, C, f0), _face(B, D, f0), _face(A, C, f1), _face(B, D, f1)]
			_put(rock, [q[0], q[1], q[2]])
			_put(rock, [q[1], q[3], q[2]])
	_mesh(rock, rock_mat)
	var lm := _mesh(land, terrain.ground_mat)
	lm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED

## Бугристый фасад: между козырьком и аркой скала выпирает наружу.
func _face(top: Vector3, low: Vector3, f: float) -> Vector3:
	var p := top.lerp(low, f)
	var n := 1.1 + soft.get_noise_3d(p.x * 2.5, p.y * 2.5, p.z * 2.5) * 1.7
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
		var path: String = terrain.BARE + terrain.N + terrain.ROCKS[r.randi() % terrain.ROCKS.size()] + ".glb"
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
	rp.ambient_color_energy = 0.85
	rp.blend_distance = 7.0
	rp.size = Vector3(32.0, 30.0, 44.0)
	rp.max_distance = 40.0
	rp.cull_mask = 0
	add_child(rp)
	rp.global_position = terrain.cave_point(22.5, 0.0) + Vector3(0, terrain.cave_pos.y + 0.5, 0)
	rp.rotation.y = atan2(terrain.cave_in.x, terrain.cave_in.y)
