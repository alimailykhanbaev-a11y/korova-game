extends Node3D
## Край карты: невидимые стенки, а за ними поле, дальняя деревня, ряды деревьев и стога.
## Всё за стенкой только для красоты: туда не пройти.

var terrain: Node3D
var atmo: Node3D
var rng := RandomNumberGenerator.new()
var window_mat: StandardMaterial3D
var night_k := 0.0

func setup(t: Node3D, a: Node3D, village := true) -> void:
	terrain = t
	atmo = a
	rng.seed = 4242
	_build_walls()
	if not village:
		set_process(false)
		return   # на дальних локациях только края карты, деревни и поля нет
	window_mat = StandardMaterial3D.new()
	window_mat.albedo_color = Color(0.25, 0.22, 0.2)
	window_mat.emission_enabled = true
	window_mat.emission = Color(1.0, 0.72, 0.35)
	window_mat.emission_energy_multiplier = 0.0
	_build_village()
	_build_tree_rows()
	_build_haystacks()
	_build_road()

# ---------- стенки ----------
func _build_walls() -> void:
	var T: float = terrain.HALF - terrain.Z_NORTH
	var zm: float = (terrain.HALF + terrain.Z_NORTH) * 0.5
	var S: float = terrain.WALL_SIDE
	var SS: float = terrain.WALL_SOUTH
	var body := StaticBody3D.new()
	body.name = "КрайКарты"
	add_child(body)
	var H := 3200.0
	# юг (за деревней), север, запад, восток
	_wall(body, Vector3(0, H * 0.5 - 50, SS + 5), Vector3(T * 2, H, 10))
	_wall(body, Vector3(0, H * 0.5 - 50, terrain.WALL_NORTH - 5), Vector3(T * 2, H, 10))
	_wall(body, Vector3(-S - 5, H * 0.5 - 50, zm), Vector3(10, H, T + 100))
	_wall(body, Vector3(S + 5, H * 0.5 - 50, zm), Vector3(10, H, T + 100))
	# крышка, чтобы не перепрыгнуть
	_wall(body, Vector3(0, H - 50, zm), Vector3(T * 2, 10, T + 100))

func _wall(body: StaticBody3D, pos: Vector3, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.position = pos
	body.add_child(cs)

# ---------- дальняя деревня ----------
# старое тёмное дерево, мох на крышах, камень
const LOG_COLORS := [Color(0.58, 0.41, 0.26), Color(0.64, 0.47, 0.3), Color(0.52, 0.37, 0.24), Color(0.7, 0.53, 0.35)]
const ROOF_COLORS := [Color(0.3, 0.22, 0.16), Color(0.36, 0.3, 0.22), Color(0.3, 0.33, 0.22), Color(0.26, 0.2, 0.15)]
const STONE := Color(0.5, 0.48, 0.45)

func _build_village() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var win := SurfaceTool.new()
	win.begin(Mesh.PRIMITIVE_TRIANGLES)
	win.set_smooth_group(-1)
	var c: Vector2 = terrain.VILLAGE
	var placed: Array[Vector2] = []
	var chimneys: Array[Vector3] = []
	# деревянная смотровая вышка охотников — видно издалека
	_tower(st, c + Vector2(15, 30))
	placed.append(c + Vector2(15, 30))
	var tries := 0
	while placed.size() < 18 and tries < 400:
		tries += 1
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * 140.0
		var p := c + Vector2(cos(a) * r * 1.3, sin(a) * r)
		var ok := true
		for q in placed:
			if q.distance_to(p) < 22.0:
				ok = false
				break
		if not ok:
			continue
		placed.append(p)
		var yaw := rng.randf() * TAU
		var ch := _cabin(st, win, p, yaw, rng.randf_range(6.0, 9.0), rng.randf_range(5.0, 6.5), rng.randf_range(2.6, 3.3))
		if rng.randf() < 0.6:
			chimneys.append(ch)
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.95
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	add_child(mi)
	var wm := win.commit()
	wm.surface_set_material(0, window_mat)
	var wi := MeshInstance3D.new()
	wi.mesh = wm
	wi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(wi)
	for i in mini(chimneys.size(), 8):
		_smoke(chimneys[i])
	# сосны вокруг избушек
	var trees: Array[Transform3D] = []
	for i in 110:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * 240.0
		var p := c + Vector2(cos(a) * r * 1.3, sin(a) * r)
		var near_house := false
		for q in placed:
			if q.distance_to(p) < 11.0:
				near_house = true
				break
		if near_house:
			continue
		var s := rng.randf_range(1.0, 1.8)
		trees.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(p.x, terrain.ground_at(p.x, p.y) - 0.2, p.y)))
	var k := trees.size() / 3
	_models("res://assets/nature/Pine.glb", trees.slice(0, k))
	_models("res://assets/nature/Pine-699sFuLCN2.glb", trees.slice(k, k * 2))
	_models("res://assets/nature/Tree-QVOop92WmG.glb", trees.slice(k * 2))

## Избушка из брёвен: венцы с выступающими концами, каменный фундамент,
## дощатая крыша с мхом, каменная труба, крылечко и поленница. Возвращает верх трубы.
## porch=false (вершина): без порожка, столбов и бруска-поленницы — там свой настил и поленница.
func _cabin(st: SurfaceTool, win: SurfaceTool, p: Vector2, yaw: float, w: float, d: float, h: float, porch := true) -> Vector3:
	var g: float = terrain.ground_at(p.x, p.y)
	var xf := Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, g, p.y))
	var base_c: Color = LOG_COLORS[rng.randi() % LOG_COLORS.size()]
	var roof_c: Color = ROOF_COLORS[rng.randi() % ROOF_COLORS.size()]
	# каменный фундамент (уходит в землю на склоне)
	_box(st, xf, Vector3(0, -0.6, 0), Vector3(w + 0.3, 1.6, d + 0.3), STONE)
	# брёвна-венцы: по длинным сторонам и по коротким, концы торчат на углах
	var log := 0.34
	var rows := int(h / log)
	for i in rows:
		var y := 0.2 + i * log + log * 0.5
		var col: Color = base_c * rng.randf_range(0.85, 1.12)
		col.a = 1.0
		var off := log * 0.5 if i % 2 == 1 else 0.0
		_box(st, xf, Vector3(0, y, d * 0.5), Vector3(w + 0.7, log * 0.92, log), col)
		_box(st, xf, Vector3(0, y, -d * 0.5), Vector3(w + 0.7, log * 0.92, log), col * 0.95)
		_box(st, xf, Vector3(w * 0.5, y + off * 0.0, 0), Vector3(log, log * 0.92, d + 0.7), col * 0.92)
		_box(st, xf, Vector3(-w * 0.5, y, 0), Vector3(log, log * 0.92, d + 0.7), col * 0.97)
	var top := 0.2 + rows * log
	# фронтоны из досок
	var rh := d * 0.5
	_gable(st, xf, Vector3(-w * 0.5, top, 0), d, rh, base_c * 0.8)
	_gable(st, xf, Vector3(w * 0.5, top, 0), d, rh, base_c * 0.8)
	# крыша: большой свес, тёмные доски, кромка мха. Низ крыши закрыт (подшивка свеса) и лежит прямо на
	# верхнем венце (верх бревна — top − 0.014), без щели между срубом и скатом (20.12.2026)
	var ov := 0.8
	var rb := top - 0.02
	_prism(st, xf, Vector3(0, rb, 0), w + ov * 2.0, d + ov * 2.0, rh + 0.4, roof_c)
	_box(st, xf, Vector3(0, rb + rh + 0.4, 0), Vector3(w + ov * 2.0 + 0.1, 0.22, 0.4), roof_c * 0.8)
	# каменная труба
	var chx := w * 0.5 - 0.9
	_box(st, xf, Vector3(chx, top + rh * 0.6, -d * 0.2), Vector3(0.9, rh * 1.5 + 1.0, 0.9), STONE * 0.9)
	# дверь и крылечко с навесом
	var dx := rng.randf_range(-w * 0.2, w * 0.2)
	_box(st, xf, Vector3(dx, 1.15, d * 0.5 + log * 0.55), Vector3(1.0, 1.9, 0.08), Color(0.25, 0.17, 0.11))
	if porch:
		_box(st, xf, Vector3(dx, 0.15, d * 0.5 + 1.0), Vector3(2.6, 0.2, 1.6), base_c * 0.9)
		for sx in [-1.2, 1.2]:
			_box(st, xf, Vector3(dx + sx, 1.25, d * 0.5 + 1.7), Vector3(0.18, 2.2, 0.18), base_c * 0.75)
	# маленькие окошки с тёмными рамами
	for side in [-1.0, 1.0]:
		var wx: float = -dx * 0.5 + side * w * 0.28
		if absf(wx - dx) < 1.15:          # окно не налезает на дверь (20.12.2026)
			wx = dx + signf(side) * 1.15
		_box(st, xf, Vector3(wx, top * 0.55, d * 0.5 + log * 0.55), Vector3(1.0, 0.95, 0.06), Color(0.22, 0.15, 0.1))
		_box(win, xf, Vector3(wx, top * 0.55, d * 0.5 + log * 0.6), Vector3(0.75, 0.7, 0.06), Color.WHITE)
	_box(st, xf, Vector3(0, top * 0.55, -d * 0.5 - log * 0.55), Vector3(1.0, 0.95, 0.06), Color(0.22, 0.15, 0.1))
	_box(win, xf, Vector3(0, top * 0.55, -d * 0.5 - log * 0.6), Vector3(0.75, 0.7, 0.06), Color.WHITE)
	# поленница у стены
	if rng.randf() < 0.7 and porch:
		var wood := Color(0.6, 0.45, 0.3)
		_box(st, xf, Vector3(-w * 0.5 - 0.7, 0.6, 0), Vector3(0.9, 1.2, d * 0.7), wood)
		_box(st, xf, Vector3(-w * 0.5 - 0.75, 1.3, 0), Vector3(1.2, 0.12, d * 0.8), roof_c)
	return xf * Vector3(chx, top + rh * 1.35 + 0.5, -d * 0.2)

## Треугольный фронтон стены (в плоскости YZ).
func _gable(st: SurfaceTool, xf: Transform3D, base: Vector3, d: float, h: float, col: Color) -> void:
	var a := base + Vector3(0, 0, -d * 0.5)
	var b := base + Vector3(0, 0, d * 0.5)
	var t := base + Vector3(0, h, 0)
	_hint = base - Vector3(signf(base.x), 0, 0)
	_tri(st, xf, a, t, b, col)

## Смотровая вышка из брёвен с площадкой и крышей.
func _tower(st: SurfaceTool, p: Vector2) -> void:
	var g: float = terrain.ground_at(p.x, p.y)
	var xf := Transform3D(Basis(Vector3.UP, 0.4), Vector3(p.x, g, p.y))
	var wood := Color(0.42, 0.3, 0.2)
	var H := 13.0
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_box(st, xf, Vector3(sx * 1.8, H * 0.5 - 0.5, sz * 1.8), Vector3(0.4, H + 1.0, 0.4), wood)
	for y in [3.0, 6.5, 10.0]:
		_box(st, xf, Vector3(0, y, 1.8), Vector3(3.8, 0.22, 0.22), wood * 0.9)
		_box(st, xf, Vector3(0, y, -1.8), Vector3(3.8, 0.22, 0.22), wood * 0.9)
		_box(st, xf, Vector3(1.8, y, 0), Vector3(0.22, 0.22, 3.8), wood * 0.9)
		_box(st, xf, Vector3(-1.8, y, 0), Vector3(0.22, 0.22, 3.8), wood * 0.9)
	_box(st, xf, Vector3(0, H, 0), Vector3(5.0, 0.3, 5.0), wood * 1.1)
	for side in [[0.0, 2.4, 5.0, 0.15], [0.0, -2.4, 5.0, 0.15], [2.4, 0.0, 0.15, 5.0], [-2.4, 0.0, 0.15, 5.0]]:
		_box(st, xf, Vector3(side[0], H + 0.6, side[1]), Vector3(side[2], 1.0, side[3]), wood)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_box(st, xf, Vector3(sx * 2.3, H + 1.6, sz * 2.3), Vector3(0.2, 3.2, 0.2), wood)
	_pyramid(st, xf, Vector3(0, H + 3.2, 0), 6.4, 2.6, Color(0.3, 0.22, 0.16))


func _box(st: SurfaceTool, xf: Transform3D, center: Vector3, size: Vector3, col: Color) -> void:
	var e := size * 0.5
	var c := [
		Vector3(-e.x, -e.y, -e.z), Vector3(e.x, -e.y, -e.z), Vector3(e.x, e.y, -e.z), Vector3(-e.x, e.y, -e.z),
		Vector3(-e.x, -e.y, e.z), Vector3(e.x, -e.y, e.z), Vector3(e.x, e.y, e.z), Vector3(-e.x, e.y, e.z),
	]
	var faces := [[0, 3, 2, 1], [4, 5, 6, 7], [0, 4, 7, 3], [1, 2, 6, 5], [3, 7, 6, 2], [0, 1, 5, 4]]
	_hint = center
	for f in faces:
		_quad(st, xf, center + c[f[0]], center + c[f[1]], center + c[f[2]], center + c[f[3]], col)

func _quad(st: SurfaceTool, xf: Transform3D, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	_tri(st, xf, a, b, c, col)
	_tri(st, xf, a, c, d, col)

var _hint := Vector3.ZERO  # точка внутри фигуры: нормали смотрят от неё наружу

## Треугольник с плоской нормалью наружу (Godot: лицевая сторона — по часовой стрелке).
func _tri(st: SurfaceTool, xf: Transform3D, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	var n := (b - a).cross(c - a).normalized()
	if n.dot((a + b + c) / 3.0 - _hint) < 0.0:
		n = -n
		var t := b
		b = c
		c = t
	st.set_color(col)
	st.set_normal(xf.basis * n)
	st.add_vertex(xf * a)
	st.add_vertex(xf * c)
	st.add_vertex(xf * b)

## Двускатная крыша: конёк вдоль X (или вдоль Z, если along_z).
func _prism(st: SurfaceTool, xf: Transform3D, base: Vector3, w: float, d: float, h: float, col: Color, along_z := false) -> void:
	var x := w * 0.5
	var z := d * 0.5
	var a: Vector3; var b: Vector3; var c: Vector3; var dd: Vector3; var r0: Vector3; var r1: Vector3
	_hint = base + Vector3(0, h * 0.3, 0)
	if not along_z:
		a = Vector3(-x, 0, -z); b = Vector3(x, 0, -z); c = Vector3(x, 0, z); dd = Vector3(-x, 0, z)
		r0 = Vector3(-x, h, 0); r1 = Vector3(x, h, 0)
		_quad(st, xf, base + a, base + r0, base + r1, base + b, col)
		_quad(st, xf, base + c, base + r1, base + r0, base + dd, col)
		_tri(st, xf, base + dd, base + r0, base + a, col.darkened(0.1))
		_tri(st, xf, base + b, base + r1, base + c, col.darkened(0.1))
		_quad(st, xf, base + a, base + b, base + c, base + dd, col.darkened(0.25))   # низ (подшивка свеса)
	else:
		a = Vector3(-z, 0, -x); b = Vector3(z, 0, -x); c = Vector3(z, 0, x); dd = Vector3(-z, 0, x)
		r0 = Vector3(0, h, -x); r1 = Vector3(0, h, x)
		_quad(st, xf, base + b, base + r0, base + r1, base + c, col)
		_quad(st, xf, base + dd, base + r1, base + r0, base + a, col)
		_tri(st, xf, base + a, base + r0, base + b, col.darkened(0.1))
		_tri(st, xf, base + c, base + r1, base + dd, col.darkened(0.1))
		_quad(st, xf, base + a, base + b, base + c, base + dd, col.darkened(0.25))   # низ

func _pyramid(st: SurfaceTool, xf: Transform3D, base: Vector3, w: float, h: float, col: Color) -> void:
	var e := w * 0.5
	var top := base + Vector3(0, h, 0)
	_hint = base + Vector3(0, h * 0.25, 0)
	var p := [base + Vector3(-e, 0, -e), base + Vector3(e, 0, -e), base + Vector3(e, 0, e), base + Vector3(-e, 0, e)]
	for i in 4:
		_tri(st, xf, p[i], top, p[(i + 1) % 4], col)

## Дым из трубы: несколько серых облачков.
func _smoke(pos: Vector3, big := 1.0) -> void:
	var ps := GPUParticles3D.new()
	ps.amount = int(14 * big)
	ps.lifetime = 9.0
	ps.preprocess = 9.0
	ps.position = pos
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0.25, 1, 0)
	pm.spread = 8.0
	pm.initial_velocity_min = 1.2
	pm.initial_velocity_max = 1.8
	pm.gravity = Vector3(0.35, 0.15, 0)
	pm.scale_min = 1.2 * big
	pm.scale_max = 1.8 * big
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.4))
	curve.add_point(Vector2(1, 2.6))
	var ct := CurveTexture.new()
	ct.curve = curve
	pm.scale_curve = ct
	var grad := Gradient.new()
	grad.set_color(0, Color(0.85, 0.85, 0.88, 0.55))
	grad.set_color(1, Color(0.9, 0.9, 0.92, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = grad
	pm.color_ramp = gt
	ps.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(2.2, 2.2)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _puff_tex()
	q.material = m
	ps.draw_pass_1 = q
	ps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ps.visibility_aabb = AABB(Vector3(-15, -2, -15), Vector3(40, 30, 30))
	add_child(ps)

var _puff: ImageTexture
func _puff_tex() -> ImageTexture:
	if _puff:
		return _puff
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var dd := Vector2(x - 15.5, y - 15.5).length() / 15.5
			img.set_pixel(x, y, Color(1, 1, 1, clampf(1.0 - dd, 0.0, 1.0) ** 1.5))
	_puff = ImageTexture.create_from_image(img)
	return _puff

# ---------- поле ----------
## Ряды деревьев вдоль межей — дают глубину полю.
func _build_tree_rows() -> void:
	var cone: Mesh = terrain.Trees.far("pine")
	var round: Mesh = terrain.Trees.far("leafy")
	var a: Array[Transform3D] = []
	var b: Array[Transform3D] = []
	var rows := [
		[Vector2(-600, 1960), Vector2(-120, 2000)],
		[Vector2(220, 1980), Vector2(750, 1930)],
		[Vector2(-420, 2100), Vector2(-430, 2570)],
		[Vector2(380, 2120), Vector2(520, 2620)],
		[Vector2(-900, 2220), Vector2(-500, 2340)],
		[Vector2(700, 2270), Vector2(1200, 2220)],
		[Vector2(-200, 2670), Vector2(400, 2740)],
	]
	for r in rows:
		var p0: Vector2 = r[0]
		var p1: Vector2 = r[1]
		var n := int(p0.distance_to(p1) / 9.0)
		var poplar := rng.randf() < 0.5
		for i in n:
			var p := p0.lerp(p1, (i + rng.randf_range(-0.3, 0.3)) / n)
			var s := rng.randf_range(0.85, 1.2)
			var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * (1.3 if poplar else 1.0), s)), Vector3(p.x, terrain.ground_at(p.x, p.y), p.y))
			if poplar:
				a.append(xf)
			else:
				b.append(xf)
	_multi(cone, a)
	_multi(round, b)

func _build_haystacks() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col := Color(0.86, 0.72, 0.38)
	var seg := 9
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		var r := 1.6
		var p0 := Vector3(cos(a0) * r, 0, sin(a0) * r)
		var p1 := Vector3(cos(a1) * r, 0, sin(a1) * r)
		var m0 := Vector3(cos(a0) * r * 1.05, 1.6, sin(a0) * r * 1.05)
		var m1 := Vector3(cos(a1) * r * 1.05, 1.6, sin(a1) * r * 1.05)
		var top := Vector3(0, 3.4, 0)
		st.set_color(col); st.add_vertex(p0); st.add_vertex(m1); st.add_vertex(p1)
		st.set_color(col); st.add_vertex(p0); st.add_vertex(m0); st.add_vertex(m1)
		st.set_color(col.lightened(0.08)); st.add_vertex(m0); st.add_vertex(top); st.add_vertex(m1)
	st.generate_normals()
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 1.0
	mesh.surface_set_material(0, mat)
	var xfs: Array[Transform3D] = []
	for i in 60:
		var x := rng.randf_range(-1300.0, 1300.0)
		var z := rng.randf_range(terrain.WALL_SOUTH + 40.0, terrain.WALL_SOUTH + 800.0)
		if Vector2(x, z).distance_to(terrain.VILLAGE) < 160.0:
			continue
		var c: Color = terrain._ground_color(x, z, 6.0, 1.0)
		if c.r < c.g:  # стога только на пшенице
			continue
		var s := rng.randf_range(0.8, 1.2)
		xfs.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(x, terrain.ground_at(x, z) - 0.1, z)))
	_multi(mesh, xfs)

## Грунтовая дорога от нашей деревни к дальней.
func _build_road() -> void:
	var pts: Array[Vector2] = []
	var start: Vector2 = terrain.SPAWN + Vector2(0, 30)
	var end: Vector2 = terrain.VILLAGE + Vector2(-10, -60)
	var n := 120
	for i in n + 1:
		var t := float(i) / n
		var p := start.lerp(end, t)
		p.x += sin(t * PI * 2.2) * 35.0 * sin(t * PI)
		pts.append(p)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col := Color(0.6, 0.48, 0.32)
	var w := 1.8
	for i in n:
		var a := pts[i]
		var b := pts[i + 1]
		var side := (b - a).normalized().orthogonal() * w
		var q := [a - side, a + side, b + side, b - side]
		var v := []
		for p in q:
			v.append(Vector3(p.x, terrain.ground_at(p.x, p.y) + 0.12, p.y))
		st.set_normal(Vector3.UP)
		st.set_color(col); st.add_vertex(v[0]); st.add_vertex(v[2]); st.add_vertex(v[1])
		st.set_color(col); st.add_vertex(v[0]); st.add_vertex(v[3]); st.add_vertex(v[2])
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 1.0
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

func _multi(mesh: Mesh, xfs: Array[Transform3D]) -> void:
	if xfs.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)

func _models(path: String, xfs: Array[Transform3D]) -> void:
	if xfs.is_empty():
		return
	var parts: Array = terrain.model(path)[0]
	for p in parts:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = p[0]
		mm.instance_count = xfs.size()
		for i in xfs.size():
			mm.set_instance_transform(i, xfs[i] * p[1])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)

# ---------- окна светятся ночью ----------
func _process(delta: float) -> void:
	if atmo == null:
		return
	var h: float = fmod(atmo.hour, 24.0)
	var target := 1.0 if (h > 18.5 or h < 6.5) else 0.0
	night_k = move_toward(night_k, target, delta * 0.2) if Engine.get_process_frames() > 5 else target
	window_mat.emission_energy_multiplier = night_k * 4.0
	window_mat.albedo_color = Color(0.25, 0.22, 0.2).lerp(Color(1.0, 0.75, 0.4), night_k)
