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
var idx := 0                   # номер пещеры в terrain.cave_list
var ice := false               # ледяная: часть свода и стен — лёд
var ice_mat: ShaderMaterial
var ice_wall: ShaderMaterial
var cpos := Vector3.ZERO
var cin := Vector2.ZERO
var chw := 4.0
var cmid := 25.0
var crad := 10.0
var cdome := 8.5
var am := 0.0                  # где кончается открытый спуск и начинается крыша (подземная)
var pit := false               # подземная: спуск в земле и зал под поверхностью
var tun0 := 5.6
var tun1 := 4.6

func _fy(a: float) -> float:
	return terrain.cave_floor(a, idx)

func _cp(a: float, s: float) -> Vector3:
	return terrain.cave_point(a, s, idx)

func _sdf(a: float, s: float) -> float:
	return terrain.cave_sdf(a, s, idx)

func _cl(x: float, z: float) -> Vector2:
	return terrain.cave_local(x, z, idx)

func setup(tr: Node3D, index := 0) -> void:
	terrain = tr
	idx = index
	var c: Array = terrain.cave_list[idx]
	cpos = c[0]
	cin = c[1]
	chw = c[2]
	cmid = c[3]
	crad = c[4]
	cdome = c[5]
	ice = c[6]
	pit = c[7]
	if pit:
		tun0 = 3.6
		tun1 = 3.3
	if ice:
		ice_mat = ShaderMaterial.new()
		ice_mat.shader = load("res://scripts/ice_cheap.gdshader")
		ice_mat.set_shader_parameter("alpha", 1.0)
		ice_mat.set_shader_parameter("noise_tex", terrain.ground_mat.get_shader_parameter("noise_tex"))
		ice_wall = ShaderMaterial.new()
		ice_wall.shader = load("res://scripts/cave_ice.gdshader")
		for k in ["noise_tex", "noise_normal"]:
			ice_wall.set_shader_parameter(k, terrain.ground_mat.get_shader_parameter(k))
	soft.seed = 22 + idx * 31
	soft.frequency = 0.09
	rock_mat = ShaderMaterial.new()
	rock_mat.shader = load("res://scripts/rock.gdshader")
	for k in ["noise_tex", "noise_normal"]:
		rock_mat.set_shader_parameter(k, terrain.ground_mat.get_shader_parameter(k))
	if pit:
		_find_mouth()
	_inner()
	_floor_mesh()
	if not pit:
		_skin()
	else:
		_skin_pit()
	var body := StaticBody3D.new()
	body.set_meta("stone", true)      # звук шагов
	var cs := CollisionShape3D.new()
	var sh := ConcavePolygonShape3D.new()
	sh.backface_collision = true
	sh.set_faces(faces)
	cs.shape = sh
	body.add_child(cs)
	add_child(body)
	if not pit:
		_boulders()
	else:
		_mouth()
	_drips()
	_dark()

## Точка на полу пещеры.
func point(a: float, s: float) -> Vector3:
	var p: Vector3 = _cp(a, s)
	if pit and _sdf(a, s) < 0.5:
		p.y = _floor_y(a, s)
		return p
	p.y = maxf(terrain.height_at(p.x, p.z), _floor_y(a, s)) if _sdf(a, s) < 0.5 else terrain.height_at(p.x, p.z)
	return p

## Насколько глубоко внутри (0 — снаружи, 1 — в зале).
func depth(p: Vector3) -> float:
	var q: Vector2 = _cl(p.x, p.z)
	if _sdf(q.x, q.y) > 0.0 or p.y > _fy(q.x) + 10.0:
		return 0.0
	return smoothstep(9.0, 15.0, q.x) if pit else smoothstep(1.0, 12.0, q.x)

func _hw(a: float) -> float:
	var c: float = chw if a < cmid else 0.0
	var d: float = a - cmid
	return maxf(c, sqrt(maxf(0.0, crad * crad - d * d)))

func _ceil(a: float) -> float:
	var d: float = (a - cmid) / crad
	var dome := cdome * sqrt(maxf(0.0, 1.0 - d * d))
	return maxf(lerpf(tun0, tun1, smoothstep(0.0, 8.0, a)) if a < cmid else 0.0, dome)

func _put(st: SurfaceTool, tri: Array) -> void:
	if (tri[1] - tri[0]).cross(tri[2] - tri[0]).length() < 0.0005:
		return
	for v: Vector3 in tri:
		st.set_color(Color.WHITE)
		st.add_vertex(v)
		faces.append(v)

## Пол: чуть бугристый камень, у входа сходит на нет.
func _floor_y(a: float, s: float) -> float:
	var p: Vector3 = _cp(a, s)
	var n := soft.get_noise_2d(p.x * 2.2, p.z * 2.2) * 0.5 + 0.5
	var side := smoothstep(-2.2, 0.3, _sdf(a, s))        # у стен пол приподнят
	return _fy(a) - 0.02 + smoothstep(0.0, 4.0, a) * (n * 0.28 + side * 0.4)

func _floor_mesh() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var step := 0.5
	var a_max := 36.5 if not pit else cmid + crad + 2.0
	var s_half := 12.0 if not pit else crad + 2.0
	for i in int(a_max / step):
		for j in int(s_half * 2.0 / step):
			var a := i * step
			var s := j * step - s_half
			if _sdf(a + step * 0.5, s + step * 0.5) > 1.6:
				continue
			if pit and a + step < am - 0.5:
				continue          # открытая часть спуска: пол — сама земля
			var q := []
			for d in [[0, 0], [0, 1], [1, 0], [1, 1]]:
				var p: Vector3 = _cp(a + d[0] * step, s + d[1] * step)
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
	var dmat: Material = ice_mat if ice else rock_mat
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
			var base: Vector3 = _cp(a, s)
			base.y = _floor_y(a, s) - 0.12
			xfs[k].append(Transform3D(Basis(Vector3.UP, r.randf() * TAU) * Basis.from_scale(Vector3(wide * 1.15, down, wide * 1.15)), base))
			var cyl := CylinderShape3D.new()
			cyl.radius = wide * 0.75
			cyl.height = down
			var so := body.create_shape_owner(body)
			body.shape_owner_set_transform(so, Transform3D(Basis.IDENTITY, base + Vector3(0, down * 0.5, 0)))
			body.shape_owner_add_shape(so, cyl)
	for i in (170 if ice else 70):
		# пучками под сводом
		var a := r.randf_range(9.0, cmid + crad * 0.75)
		var s := r.randf_range(-0.85, 0.85) * _hw(a)
		if soft.get_noise_2d(a * 4.0, s * 4.0) < 0.02:
			continue
		for n in r.randi_range(2, 4):
			var a2 := a + r.randf_range(-0.9, 0.9)
			var s2 := clampf(s + r.randf_range(-0.9, 0.9), -_hw(a2) * 0.9, _hw(a2) * 0.9)
			var room := _ceil(a2) * 0.3
			put.call(a2, s2, r.randf_range(0.10, 0.28), r.randf_range(0.5, 1.0) * minf(room, 4.2 if ice else 2.2), 0.0)
	var fixed := [[19.0, -5.6, 0.45, 1.6, 1.3], [20.0, -6.4, 0.3, 1.0, 0.8],
			[27.5, -8.0, 0.5, 1.6, 1.6], [28.4, -7.2, 0.3, 1.2, 0.7], [22.0, 7.6, 0.4, 1.3, 1.1], [14.0, 3.0, 0.28, 0.9, 0.6], [11.5, -3.1, 0.3, 0.8, 0.5]]
	if ice:
		fixed = [[21.0, -8.5, 0.6, 2.2, 1.8], [22.2, -7.6, 0.35, 1.3, 1.0], [24.0, 9.6, 0.55, 2.0, 1.7], [25.0, 8.8, 0.3, 1.2, 0.9], [38.0, -7.0, 0.6, 2.4, 2.0], [37.0, 6.5, 0.4, 1.6, 1.2]]
	for q in fixed:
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
		mmi.material_override = dmat
		mmi.visibility_range_end = 120.0
		add_child(mmi)
	# обкатанные камни у стен
	for q in [[7.0, 3.1, 0.6], [8.2, 3.4, 0.35], [16.5, -5.0, 0.8], [17.6, -4.6, 0.4], [24.0, 9.0, 0.9], [13.0, -3.4, 0.5]]:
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
	var p: Vector3 = _cp(a, -_hw(a) * cos(phi))
	p.y = _fy(a) + y
	# неровности: у входа ноль, чтобы сошлось с краем скалы
	var k := smoothstep(0.0, 2.5, a) * smoothstep(0.0, 0.15, minf(f, 1.0 - f)) * smoothstep(cmid + crad, cmid + crad - 2.0, a)
	# крупные вздутия и ниши, поверх — мелкие бугры
	var n := soft.get_noise_3d(p.x * 1.5, p.y * 2.0, p.z * 1.5) * 1.5 + soft.get_noise_3d(p.x * 5.0, p.y * 7.0, p.z * 5.0) * 0.4
	var mid: Vector3 = _cp(a, 0.0)
	mid.y = _fy(a) + 1.5
	var res := p + (p - mid).normalized() * n * k
	if pit:
		res.y = minf(res.y, terrain.pre_height_at(res.x, res.z) - 0.3)
	return res

func _rings() -> Array:
	var out := []
	var a := 0.0
	var end: float = cmid + crad
	while a < end - 3.0:
		out.append(a)
		a += 0.5
	for x in [3.0, 2.0, 1.2, 0.6, 0.2, 0.0]:
		out.append(end - x)
	return out

## Сколько льда на стене в точке (a — вглубь, f — доля по арке): большие плавные пласты, выше — чаще.
func _ice_val(a: float, f: float) -> float:
	var n := soft.get_noise_2d(a * 0.9 + 40.0, f * 9.0 + 7.0) * 0.5 + 0.5
	var up := 1.0 - absf(f - 0.5) * 2.0
	return clampf(n * 1.1 + up * 0.55 - 0.35, 0.0, 1.0)

func _inner() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var rs := _rings()
	for r in rs.size() - 1:
		if pit and rs[r] < am:
			continue          # открытая часть спуска — стенок нет, только земля
		for k in RING:
			var f0 := float(k) / RING
			var f1 := float(k + 1) / RING
			var A := _arch(rs[r], f0)
			var B := _arch(rs[r], f1)
			var C := _arch(rs[r + 1], f0)
			var D := _arch(rs[r + 1], f1)
			if ice:
				var ta := smoothstep(2.0, 6.0, rs[r]) if rs[r] > 0.0 else 0.0
				var tb := smoothstep(2.0, 6.0, rs[r + 1])
				_put_c(st, [A, B, C], [_ice_val(rs[r], f0) * ta, _ice_val(rs[r], f1) * ta, _ice_val(rs[r + 1], f0) * tb])
				_put_c(st, [B, D, C], [_ice_val(rs[r], f1) * ta, _ice_val(rs[r + 1], f1) * tb, _ice_val(rs[r + 1], f0) * tb])
			else:
				_put(st, [A, B, C])
				_put(st, [B, D, C])
	_mesh(st, ice_wall if ice else rock_mat)

func _put_c(st: SurfaceTool, tri: Array, ices: Array) -> void:
	if (tri[1] - tri[0]).cross(tri[2] - tri[0]).length() < 0.0005:
		return
	for i in 3:
		st.set_color(Color(1.0, ices[i], 0.0))
		st.add_vertex(tri[i])
		faces.append(tri[i])

## Верх скалы над пещерой: прежний склон, а у входа — каменный козырёк.
func _top(a: float, s: float) -> Vector3:
	var p: Vector3 = _cp(a, s)
	var sd: float = _sdf(a, s)
	var y: float = terrain.pre_height_at(p.x, p.z) - 0.6 * smoothstep(5.0, 6.5, sd) + 0.04
	var half := _hw(clampf(a, 0.0, cmid)) + 4.6
	var e := 1.0 - pow(s / half, 2.0)
	if e > 0.0 and a <= cmid + 1.0:
		var lump := soft.get_noise_2d(p.x * 2.0, p.z * 2.0) * 1.2
		y = maxf(y, cpos.y - 1.0 + (_ceil(a) + 3.4 + lump * 1.6) * pow(e, 0.5))
	elif sd < 0.0:
		y = maxf(y, cpos.y + _ceil(a) + 1.5)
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
			if _sdf(a + 0.5, s + 0.5) > 6.0:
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
	return p - Vector3(cin.x, 0, cin.y) * maxf(k, 0.0)

func _low(s: float) -> Vector3:
	var p: Vector3 = _cp(0.0, s)
	var hw := _hw(0.0)
	p.y = cpos.y - 4.0
	if absf(s) < hw:
		p.y = cpos.y - 0.8 + (_ceil(0.0) + 0.8) * pow(sqrt(1.0 - pow(s / hw, 2.0)), 0.75)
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
	rp.ambient_color = Color(0.64, 0.68, 0.74) if ice else Color(0.66, 0.6, 0.54)
	rp.ambient_color_energy = 0.85
	rp.blend_distance = 7.0
	rp.size = Vector3(32.0, 30.0, 44.0)
	rp.max_distance = 40.0
	rp.cull_mask = 0
	add_child(rp)
	rp.global_position = _cp(cmid - 2.5, 0.0) + Vector3(0, _fy(cmid - 2.5) + 0.5, 0)
	rp.rotation.y = atan2(cin.x, cin.y)

## Тёмная тень на спуске: открытая часть уходит во мрак, снаружи вход почти не виден.
func _mouth() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := 20
	var cols := 12
	var P := []
	for i in rows + 1:
		var a := -3.0 + i * (am + 3.0) / rows
		var rp := []
		for j in cols + 1:
			var s := (float(j) / cols * 2.0 - 1.0) * (chw + 3.4)
			var p: Vector3 = _cp(a, s)
			p.y = terrain.height_at(p.x, p.z) + 0.07
			var al := smoothstep(-2.0, am, a) * smoothstep(chw + 3.4, chw - 0.3, absf(s)) * 0.95
			rp.append([p, al])
		P.append(rp)
	for i in rows:
		for j in cols:
			for t in [[[i, j], [i + 1, j], [i, j + 1]], [[i, j + 1], [i + 1, j], [i + 1, j + 1]]]:
				for e in t:
					st.set_color(Color(0.02, 0.02, 0.03, P[e[0]][e[1]][1]))
					st.add_vertex(P[e[0]][e[1]][0])
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 160.0
	add_child(mi)

## Где кончается открытый спуск: первое место, где над полом уже хватает земли под крышу и свод.
func _find_mouth() -> void:
	am = 0.0
	var a := 0.0
	while a < cmid - crad:
		var p := _cp(a, 0.0)
		if terrain.pre_height_at(p.x, p.z) - _fy(a) >= tun0 + 1.2:
			am = a
			break
		a += 0.5
		am = a
	print("пещера ", idx, ": крыша начинается на ", snappedf(am, 0.1), " м от входа")

func _top_pit(a: float, s: float) -> Vector3:
	var p: Vector3 = _cp(a, s)
	var sd: float = _sdf(a, s)
	var y: float = terrain.pre_height_at(p.x, p.z) - 0.6 * smoothstep(5.0, 6.5, sd) + 0.04
	if sd < 0.5:
		y = maxf(y, _fy(a) + _ceil(a) + 1.2)
	p.y = y
	return p

## Крыша подземной пещеры: поверхность земли, как была, над вырезанным залом; у входа — скальная стенка с проёмом-аркой.
func _skin_pit() -> void:
	var rock := SurfaceTool.new()
	rock.begin(Mesh.PRIMITIVE_TRIANGLES)
	rock.set_smooth_group(0)
	var land := SurfaceTool.new()
	land.begin(Mesh.PRIMITIVE_TRIANGLES)
	land.set_smooth_group(0)
	var a0 := floorf(am)
	for i in int(52.0 - a0):
		for j in 44:
			var a := a0 + i
			var s := float(j) - 22.0
			if _sdf(a + 0.5, s + 0.5) > 6.0 or a + 1.0 <= am:
				continue
			var q := [_top_pit(maxf(a, am), s), _top_pit(maxf(a, am), s + 1.0), _top_pit(a + 1.0, s), _top_pit(a + 1.0, s + 1.0)]
			for tri in [[q[0], q[2], q[1]], [q[1], q[2], q[3]]]:
				var ny := absf((tri[1] - tri[0]).cross(tri[2] - tri[0]).normalized().y)
				for v: Vector3 in tri:
					land.set_color(terrain._ground_color(v.x, v.z, v.y, ny))
					land.add_vertex(v)
					faces.append(v)
	# стенка у входа: сверху — край крыши, снизу — арка проёма и (по бокам) вырезанная земля
	var W := chw + 6.0
	var N := 40
	for k in N:
		var s0 := lerpf(-W, W, float(k) / N)
		var s1 := lerpf(-W, W, float(k + 1) / N)
		var A := _top_pit(am, s0)
		var B := _top_pit(am, s1)
		var C := _mouth_low(s0)
		var D := _mouth_low(s1)
		A.y = maxf(A.y, C.y)
		B.y = maxf(B.y, D.y)
		var rows := 6
		for r in rows:
			var f0 := float(r) / rows
			var f1 := float(r + 1) / rows
			var q := [A.lerp(C, f0), B.lerp(D, f0), A.lerp(C, f1), B.lerp(D, f1)]
			for tri in [[q[0], q[1], q[2]], [q[1], q[3], q[2]]]:
				if (tri[1] - tri[0]).cross(tri[2] - tri[0]).length() < 0.0005:
					continue
				for v: Vector3 in tri:
					# цвет окружающей земли, чтобы стенка не выделялась
					land.set_color(terrain._ground_color(v.x, v.z, v.y, 0.75))
					land.add_vertex(v)
					faces.append(v)
	var lm := _mesh(land, terrain.ground_mat)
	lm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED

func _mouth_low(s: float) -> Vector3:
	var p: Vector3 = _cp(am, s)
	if absf(s) < chw:
		p.y = _fy(am) - 0.8 + (_ceil(am) + 0.8) * pow(sqrt(1.0 - pow(s / chw, 2.0)), 0.75)
	else:
		p.y = terrain.height_at(p.x, p.z)
	return p
