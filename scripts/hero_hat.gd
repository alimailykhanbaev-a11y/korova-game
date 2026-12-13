extends RefCounted
## Что на голове героя: шапки, шляпы, причёски и странные штуки (просьба пользователя 13.12.2026).
## Порядок — outfit.gd HATS (номер хранится в настройках: новые добавлять только в конец).
## Голова — scripts/hero_head.gd: низ в нуле узла head, макушка на H, лицо смотрит в −Z.
## Шапки и волосы — «оболочка» по форме самой головы (_shell), поэтому сидят плотно, без щелей.

const Head := preload("res://scripts/hero_head.gd")
const Bucket := preload("res://scripts/bucket_hat.gd")
const H := Head.H
const D := Head.DEEP

static func build(hero: Node3D, head: Node3D, k: int) -> Node3D:
	var root := Node3D.new()
	head.add_child(root)
	match k:
		1: _scientist(hero, root)
		2: _beanie(hero, root)
		3: _bucket(hero, root)
		4: _top_hat(hero, root)
		5: _wizard(hero, root)
		6: _crown(hero, root)
		7: _propeller(hero, root)
		8: _quiff(hero, root)
		9: _ushanka(hero, root)
		10: _cowboy(hero, root)
		11: _halo(hero, root)
		12: _afro(hero, root)
		13: _mohawk(hero, root)
		14: _flowerpot(hero, root)
		15: _cake(hero, root)
		16: _nest(hero, root)
	return root

## Пропеллер крутится, нимб покачивается, свечка мерцает.
static func spin(hat: Node3D, d: float) -> void:
	if hat == null or not hat.has_meta("anim"):
		return
	var t: float = hat.get_meta("t", 0.0) + d
	hat.set_meta("t", t)
	var n: Node3D = hat.get_meta("anim")
	match hat.get_meta("kind", -1):
		7: n.rotation.y += d * 14.0
		11: n.position.y = n.get_meta("y0") + sin(t * 2.2) * 0.012
		15: n.scale = Vector3.ONE * (1.0 + sin(t * 23.0) * 0.08 + sin(t * 37.0) * 0.05)

# ---------- общие кусочки ----------
static func _m(hero: Node3D, c: Color, rough := 0.75, metal := 0.0) -> StandardMaterial3D:
	var m: StandardMaterial3D = hero._bit_mat(c, rough)
	m.metallic = metal
	return m

## Светится само, без обводки.
static func _glow(hero: Node3D, c: Color, e := 1.6) -> StandardMaterial3D:
	var m: StandardMaterial3D = hero._mat(c, 0.5)
	m.next_pass = null
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = e
	return m

static func _p(hero: Node3D, at: Node3D, mesh: Mesh, mat: Material, pos := Vector3.ZERO, rot := Vector3.ZERO, sc := Vector3.ONE) -> MeshInstance3D:
	var mi: MeshInstance3D = hero._part(at, mesh, mat, pos)
	mi.rotation = rot
	mi.scale = sc
	return mi

static func _sph(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 24
	s.rings = 12
	return s

static func _cyl(top: float, bot: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bot
	c.height = h
	c.radial_segments = 32
	c.rings = 1
	return c

static func _torus(R: float, r: float) -> TorusMesh:
	var t := TorusMesh.new()
	t.inner_radius = R - r
	t.outer_radius = R + r
	t.rings = 40
	t.ring_segments = 12
	return t

## Узел, повёрнутый так, что его +Y смотрит вдоль dir.
static func _along(at: Node3D, pos: Vector3, dir: Vector3) -> Node3D:
	var n := Node3D.new()
	at.add_child(n)
	n.position = pos
	n.basis = Basis(Quaternion(Vector3.UP, dir.normalized()))
	return n

## Конус-шип от точки base вдоль dir.
static func _spike(hero: Node3D, at: Node3D, base: Vector3, dir: Vector3, len: float, r: float, mat: Material) -> void:
	var n := _along(at, base, dir)
	_p(hero, n, _cyl(0.0, r, len), mat, Vector3(0, len * 0.5, 0))

## Точка на голове: a — угол от лица (0 — перед, PI — затылок, плюс — вправо), h — высота 0..1, out — на сколько над кожей.
static func on_head(a: float, h: float, out := 0.0) -> Vector3:
	var n := _n2(h)
	var w := Head.half_w(h) * H + n.x * out
	return Vector3(sin(a) * w, h * H + n.y * out, -cos(a) * w * D)

## Наружу от головы в этой точке.
static func head_dir(a: float, h: float) -> Vector3:
	var n := _n2(h)
	return Vector3(sin(a) * n.x, n.y, -cos(a) * n.x / D).normalized()

## Нормаль профиля головы (вширь, вверх) на высоте h.
static func _n2(h: float) -> Vector2:
	var w := Head.half_w(h) / Head.R
	var u := 2.0 * h - 1.0
	return Vector2(pow(w, Head.SQ - 1.0) / Head.R, 2.0 * pow(absf(u), Head.SQ - 1.0) * signf(u)).normalized()

## Шапка или волосы по форме головы: всё выше линии, которая спереди на высоте front, сзади — back.
## lift — насколько шапка выше головы на макушке (вязаная шапка не прилегает плотно).
static func _shell(front: float, back: float, out: float, lift := 0.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var S := 64
	var N := 22
	for i in N + 1:
		for j in S + 1:
			var an := TAU * j / S
			var h0 := lerpf(front, back, 0.5 + 0.5 * sin(an))
			var f := 1.0 - pow(1.0 - float(i) / N, 1.5)
			var h := lerpf(h0, 1.0, f)
			var n := _n2(h)
			var w := Head.half_w(h) * H + n.x * out
			var up := lift * sin(f * PI * 0.5)
			st.set_normal(Vector3(cos(an) * n.x, n.y + lift * 2.0 * f, sin(an) * n.x / D).normalized())
			st.add_vertex(Vector3(cos(an) * w, h * H + n.y * out + up, sin(an) * w * D))
	for i in N:
		for j in S:
			var p := i * (S + 1) + j
			for q in [p, p + 1, p + S + 1, p + 1, p + S + 2, p + S + 1]:
				st.add_index(q)
	return st.commit()

## Валик по краю шапки (замкнутое кольцо).
static func _rim(front: float, back: float, out: float, r: float) -> ArrayMesh:
	var pts: Array[Vector3] = []
	for j in 64:
		var an := TAU * j / 64
		var h0 := lerpf(front, back, 0.5 + 0.5 * sin(an))
		var n := _n2(h0)
		var w := Head.half_w(h0) * H + n.x * out
		pts.append(Vector3(cos(an) * w, h0 * H + n.y * out, sin(an) * w * D))
	return _loop(pts, r)

## Трубка по замкнутому кругу точек.
static func _loop(pts: Array[Vector3], r: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var S := 10
	var N := pts.size()
	for i in N + 1:
		var c := pts[i % N]
		var dir := (pts[(i + 1) % N] - pts[(i + N - 1) % N]).normalized()
		var a := dir.cross(Vector3.UP).normalized()
		var b := a.cross(dir).normalized()
		for j in S + 1:
			var an := TAU * j / S
			var n := a * cos(an) + b * sin(an)
			st.set_normal(n)
			st.add_vertex(c + n * r)
	for i in N:
		for j in S:
			var p := i * (S + 1) + j
			for q in [p, p + 1, p + S + 1, p + 1, p + S + 2, p + S + 1]:
				st.add_index(q)
	return st.commit()

## Трубка по точкам с разной толщиной, конец закрыт шариком.
static func _horn(pts: Array[Vector3], rad: Array[float]) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var S := 12
	var N := pts.size() - 1
	for i in N + 1:
		var dir := (pts[mini(i + 1, N)] - pts[maxi(i - 1, 0)]).normalized()
		var a := dir.cross(Vector3.RIGHT if absf(dir.x) < 0.9 else Vector3.UP).normalized()
		var b := a.cross(dir).normalized()
		for j in S + 1:
			var an := TAU * j / S
			var n := a * cos(an) + b * sin(an)
			st.set_normal(n)
			st.add_vertex(pts[i] + n * rad[i])
	for i in N:
		for j in S:
			var p := i * (S + 1) + j
			for q in [p, p + 1, p + S + 1, p + 1, p + S + 2, p + S + 1]:
				st.add_index(q)
	var m := st.commit()
	var tip := _sph(rad[N])
	var arr := tip.get_mesh_arrays()
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in v.size():
		v[i] += pts[N]
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TANGENT] = null
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

# ---------- головные уборы ----------
## Волосы безумного учёного: светло-голубые, торчат шипами назад и вверх.
static func _scientist(hero: Node3D, r: Node3D) -> void:
	var hair := _m(hero, Color(0.68, 0.83, 0.93), 0.8)
	_p(hero, r, _shell(0.93, 0.42, 0.014), hair)
	for q in [[0.75, 0.50, 0.17], [1.25, 0.52, 0.19], [1.75, 0.55, 0.20], [2.25, 0.52, 0.19], [2.75, 0.48, 0.18], [PI, 0.50, 0.17],
			[0.95, 0.75, 0.16], [1.55, 0.78, 0.19], [2.15, 0.78, 0.19], [2.70, 0.74, 0.17],
			[1.20, 0.93, 0.15], [2.0, 0.92, 0.16], [PI, 0.80, 0.15]]:
		for s: float in ([1.0] if q[0] == PI else [-1.0, 1.0]):
			var a: float = q[0] * s
			var dir := head_dir(a, q[1]) * 0.45 + Vector3(0, 0.75, 0.55)
			_spike(hero, r, on_head(a, q[1], 0.006), dir, q[2], 0.045, hair)

## Вязаная шапка с помпоном.
static func _beanie(hero: Node3D, r: Node3D) -> void:
	var red := _m(hero, Color(0.80, 0.24, 0.26), 0.9)
	var cream := _m(hero, Color(0.94, 0.88, 0.76), 0.95)
	_p(hero, r, _shell(0.86, 0.62, 0.026, 0.07), red)
	_p(hero, r, _rim(0.86, 0.62, 0.030, 0.026), cream)
	_p(hero, r, _sph(0.068), cream, Vector3(0, H + 0.14, 0.01))

## Ведро — прежняя голова героя (scripts/bucket_hat.gd), стоит набекрень.
static func _bucket(hero: Node3D, r: Node3D) -> void:
	var n := Node3D.new()
	r.add_child(n)
	n.position = Vector3(0.02, H - 0.035, 0.0)
	n.rotation = Vector3(0.10, 0.0, -0.16)
	n.scale = Vector3.ONE * 0.50
	Bucket.new().build(hero, n, false)

## Цилиндр.
static func _top_hat(hero: Node3D, r: Node3D) -> void:
	var n := Node3D.new()
	r.add_child(n)
	n.position = Vector3(0, H - 0.02, 0.01)
	n.rotation.z = -0.10
	var dark := _m(hero, Color(0.17, 0.15, 0.21), 0.6)
	_p(hero, n, _cyl(0.25, 0.25, 0.018), dark, Vector3.ZERO, Vector3.ZERO, Vector3(1, 1, D))
	_p(hero, n, _cyl(0.155, 0.145, 0.25), dark, Vector3(0, 0.125, 0), Vector3.ZERO, Vector3(1, 1, D))
	_p(hero, n, _cyl(0.149, 0.149, 0.045), _m(hero, Color(0.74, 0.20, 0.24)), Vector3(0, 0.035, 0), Vector3.ZERO, Vector3(1, 1, D))

## Колпак волшебника со звёздами, кончик загнут.
static func _wizard(hero: Node3D, r: Node3D) -> void:
	var blue := _m(hero, Color(0.24, 0.27, 0.60), 0.8)
	var gold := _m(hero, Color(0.96, 0.78, 0.26), 0.5, 0.3)
	var n := Node3D.new()
	r.add_child(n)
	n.position = Vector3(0, H - 0.03, 0.02)
	_p(hero, n, _cyl(0.29, 0.29, 0.014), blue, Vector3.ZERO, Vector3.ZERO, Vector3(1, 1, D))
	_p(hero, n, _cyl(0.07, 0.17, 0.24), blue, Vector3(0, 0.12, 0))
	var tip := _along(n, Vector3(0, 0.235, 0), Vector3(0.0, 1.0, 0.45))
	_p(hero, tip, _cyl(0.0, 0.072, 0.17), blue, Vector3(0, 0.08, 0))
	_p(hero, tip, _sph(0.028), gold, Vector3(0, 0.17, 0))
	for q in [[-0.5, 0.06, 0.030], [0.6, 0.10, 0.024], [0.1, 0.17, 0.020], [-1.6, 0.04, 0.022]]:
		var a: float = q[0]
		var y: float = q[1]
		var rr := lerpf(0.17, 0.07, y / 0.24) + 0.004
		var s := _p(hero, n, Head.star_mesh(q[2], q[2] * 0.45, 0.008), gold, Vector3(sin(a) * rr, y, -cos(a) * rr))
		s.rotation.y = -a
		s.rotation.x = -0.4

## Золотая корона с камушками.
static func _crown(hero: Node3D, r: Node3D) -> void:
	var gold := _m(hero, Color(0.96, 0.76, 0.24), 0.35, 0.6)
	var n := Node3D.new()
	r.add_child(n)
	n.position = Vector3(0, H - 0.005, 0.01)
	n.rotation.z = 0.08
	n.scale = Vector3(1, 1, D)
	_p(hero, n, _cyl(0.135, 0.125, 0.06), gold, Vector3(0, 0.03, 0))
	for i in 6:
		var a := TAU * i / 6.0
		var p := Vector3(sin(a) * 0.13, 0.06, -cos(a) * 0.13)
		_p(hero, n, _cyl(0.0, 0.042, 0.09), gold, p + Vector3(0, 0.04, 0))
		_p(hero, n, _sph(0.018), gold, p + Vector3(0, 0.09, 0))
		var gem := _p(hero, n, _sph(0.017), _m(hero, [Color(0.85, 0.16, 0.24), Color(0.20, 0.52, 0.86)][i % 2], 0.2), Vector3(sin(a) * 0.137, 0.03, -cos(a) * 0.137))
		gem.scale = Vector3(1, 1, 0.6)
		gem.rotation.y = -a

## Кепка с пропеллером (крутится).
static func _propeller(hero: Node3D, r: Node3D) -> void:
	var cols := [Color(0.88, 0.30, 0.26), Color(0.98, 0.80, 0.28), Color(0.26, 0.52, 0.82), Color(0.36, 0.66, 0.34)]
	_p(hero, r, _shell(0.84, 0.66, 0.018), _m(hero, cols[0], 0.8))
	_p(hero, r, _rim(0.84, 0.66, 0.022, 0.014), _m(hero, cols[1], 0.8))
	# козырёк
	_p(hero, r, _cyl(0.085, 0.085, 0.012), _m(hero, cols[2], 0.8), on_head(0, 0.84, 0.03) + Vector3(0, 0.0, -0.02), Vector3(0.22, 0, 0), Vector3(1.25, 1, 0.8))
	var top := Vector3(0, H + 0.018, 0)
	_p(hero, r, _cyl(0.008, 0.008, 0.07), _m(hero, Color(0.7, 0.7, 0.74), 0.4, 0.5), top + Vector3(0, 0.035, 0))
	var sp := Node3D.new()
	r.add_child(sp)
	sp.position = top + Vector3(0, 0.07, 0)
	_p(hero, sp, _sph(0.018), _m(hero, cols[1]))
	for s: float in [-1.0, 1.0]:
		var b := BoxMesh.new()
		b.size = Vector3(0.13, 0.008, 0.04)
		_p(hero, sp, b, _m(hero, cols[2] if s > 0 else cols[3]), Vector3(0.075 * s, 0, 0), Vector3(0.35 * s, 0, 0))
	r.set_meta("anim", sp)

## Короткие волосы и большой чуб-волна надо лбом.
static func _quiff(hero: Node3D, r: Node3D) -> void:
	var hair := _m(hero, Color(0.80, 0.50, 0.22), 0.8)
	_p(hero, r, _shell(0.90, 0.48, 0.012), hair)
	# завиток: от макушки вверх, вперёд над лбом и кончиком вниз; толстый у корня, тонкий на конце
	var pts: Array[Vector3] = [Vector3(0, H - 0.02, -0.04), Vector3(0, H + 0.05, -0.08), Vector3(0, H + 0.10, -0.14),
			Vector3(0, H + 0.12, -0.21), Vector3(0, H + 0.10, -0.27), Vector3(0, H + 0.065, -0.29)]
	var rad: Array[float] = [0.075, 0.07, 0.06, 0.045, 0.03, 0.016]
	var fine: Array[Vector3] = []
	var fr: Array[float] = []
	for k in 30:
		var f := k / 29.0 * 5.0
		var a := mini(int(f), 4)
		fine.append(pts[a].lerp(pts[a + 1], f - a))
		fr.append(lerpf(rad[a], rad[a + 1], f - a))
	_p(hero, r, _horn(fine, fr), hair, Vector3.ZERO, Vector3.ZERO, Vector3(1.5, 1, 1))

## Шапка-ушанка с ушами набок.
static func _ushanka(hero: Node3D, r: Node3D) -> void:
	var fur := _m(hero, Color(0.55, 0.36, 0.22), 0.95)
	var cloth := _m(hero, Color(0.36, 0.25, 0.20), 0.9)
	_p(hero, r, _shell(0.84, 0.60, 0.032, 0.035), cloth)
	_p(hero, r, _rim(0.84, 0.60, 0.040, 0.034), fur)
	# козырёк из меха, поднят
	_p(hero, r, _sph(0.11), fur, on_head(0, 0.86, 0.05) + Vector3(0, 0.02, -0.015), Vector3(-0.3, 0, 0), Vector3(1.4, 0.55, 0.45))
	for s: float in [-1.0, 1.0]:
		var e := _p(hero, r, _sph(0.075), fur, on_head(1.75 * s, 0.62, 0.05) + Vector3(0, -0.04, 0.02), Vector3(0, 0, 0.5 * s), Vector3(0.45, 1.25, 0.85))
		e.rotation.y = 0.2 * s

## Ковбойская шляпа.
static func _cowboy(hero: Node3D, r: Node3D) -> void:
	var leather := _m(hero, Color(0.62, 0.40, 0.22), 0.8)
	var n := Node3D.new()
	r.add_child(n)
	n.position = Vector3(0, H - 0.025, 0.02)
	n.rotation = Vector3(-0.08, 0, 0.06)
	# поля загнуты вверх по бокам
	for s: float in [-1.0, 1.0]:
		_p(hero, n, _sph(0.15), leather, Vector3(0.13 * s, 0.03, 0), Vector3(0, 0, 0.38 * s), Vector3(1.0, 0.09, 1.5))
	_p(hero, n, _sph(0.22), leather, Vector3.ZERO, Vector3.ZERO, Vector3(1.1, 0.09, 1.05))
	_p(hero, n, _cyl(0.125, 0.155, 0.14), leather, Vector3(0, 0.07, 0), Vector3.ZERO, Vector3(1, 1, 1.05))
	_p(hero, n, _sph(0.125), leather, Vector3(0, 0.13, 0), Vector3.ZERO, Vector3(1, 0.32, 1.05))
	_p(hero, n, _cyl(0.152, 0.157, 0.03), _m(hero, Color(0.30, 0.20, 0.14)), Vector3(0, 0.025, 0), Vector3.ZERO, Vector3(1, 1, 1.05))

## Нимб над головой, светится и покачивается.
static func _halo(hero: Node3D, r: Node3D) -> void:
	var n := Node3D.new()
	r.add_child(n)
	n.position = Vector3(0, H + 0.11, 0.02)
	n.set_meta("y0", n.position.y)
	n.rotation.x = -0.15
	_p(hero, n, _torus(0.15, 0.018), _glow(hero, Color(1.0, 0.86, 0.40), 1.8), Vector3.ZERO, Vector3.ZERO, Vector3(1, 1, D))
	r.set_meta("anim", n)

## Пышная причёска-облако.
static func _afro(hero: Node3D, r: Node3D) -> void:
	var hair := _m(hero, Color(0.26, 0.17, 0.13), 0.95)
	_p(hero, r, _shell(0.88, 0.40, 0.03), hair)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 46:
		var a := rng.randf_range(-PI, PI)
		var h := rng.randf_range(0.55, 1.0)
		if absf(a) < 0.9 and h < 0.88:
			h = rng.randf_range(0.9, 1.0)
		_p(hero, r, _sph(rng.randf_range(0.065, 0.085)), hair, on_head(a, h, 0.05))

## Ирокез: гребень шипов ото лба до затылка.
static func _mohawk(hero: Node3D, r: Node3D) -> void:
	var hair := _m(hero, Color(0.36, 0.78, 0.38), 0.8)
	for i in 9:
		var f := i / 8.0
		var a := 0.0 if f < 0.35 else PI
		var h := lerpf(0.88, 1.0, f / 0.35) if f < 0.35 else lerpf(1.0, 0.60, (f - 0.35) / 0.65)
		var base := on_head(a, h)
		if f >= 0.35 and f < 0.42:
			base = Vector3(0, H, 0)
		var dir := head_dir(a, h) + Vector3(0, 0.5, 0.25)
		_spike(hero, r, base, dir, lerpf(0.13, 0.19, sin(f * PI)), 0.042, hair)

## Горшок с цветком.
static func _flowerpot(hero: Node3D, r: Node3D) -> void:
	var n := Node3D.new()
	r.add_child(n)
	n.position = Vector3(0, H - 0.015, 0.01)
	n.rotation.z = 0.08
	var clay := _m(hero, Color(0.80, 0.44, 0.28), 0.9)
	_p(hero, n, _cyl(0.125, 0.095, 0.13), clay, Vector3(0, 0.065, 0))
	_p(hero, n, _cyl(0.138, 0.138, 0.035), clay, Vector3(0, 0.125, 0))
	_p(hero, n, _cyl(0.118, 0.118, 0.01), _m(hero, Color(0.30, 0.20, 0.14), 1.0), Vector3(0, 0.14, 0))
	var green := _m(hero, Color(0.36, 0.64, 0.30), 0.8)
	var pts: Array[Vector3] = []
	for i in 12:
		var f := i / 11.0
		pts.append(Vector3(sin(f * 2.2) * 0.03, 0.13 + f * 0.20, 0))
	_p(hero, n, Head.tube(pts, 0.012), green)
	for s: float in [-1.0, 1.0]:
		_p(hero, n, _sph(0.04), green, Vector3(0.04 * s, 0.22, 0), Vector3(0, 0, -0.6 * s), Vector3(1.4, 0.45, 0.8))
	var fl := Vector3(sin(2.2) * 0.03, 0.34, 0)
	for i in 6:
		var a := TAU * i / 6.0
		_p(hero, n, _sph(0.032), _m(hero, Color(0.94, 0.48, 0.66)), fl + Vector3(cos(a) * 0.04, sin(a) * 0.04, 0), Vector3.ZERO, Vector3(1, 1, 0.5))
	_p(hero, n, _sph(0.026), _m(hero, Color(0.98, 0.82, 0.30)), fl + Vector3(0, 0, -0.012))

## Тортик со свечкой (огонёк мерцает).
static func _cake(hero: Node3D, r: Node3D) -> void:
	var n := Node3D.new()
	r.add_child(n)
	n.position = Vector3(0, H - 0.01, 0.0)
	var pink := _m(hero, Color(0.95, 0.66, 0.74), 0.8)
	var cream := _m(hero, Color(0.98, 0.94, 0.86), 0.7)
	_p(hero, n, _cyl(0.15, 0.15, 0.07), pink, Vector3(0, 0.035, 0))
	_p(hero, n, _torus(0.15, 0.016), cream, Vector3(0, 0.07, 0))
	_p(hero, n, _cyl(0.10, 0.10, 0.06), cream, Vector3(0, 0.10, 0))
	_p(hero, n, _torus(0.10, 0.013), pink, Vector3(0, 0.13, 0))
	for i in 8:
		var a := TAU * i / 8.0
		_p(hero, n, _sph(0.016), _m(hero, Color(0.86, 0.18, 0.26), 0.4), Vector3(cos(a) * 0.15, 0.073, sin(a) * 0.15))
	_p(hero, n, _cyl(0.011, 0.011, 0.08), _m(hero, Color(0.56, 0.74, 0.92)), Vector3(0, 0.17, 0))
	var fl := Node3D.new()
	n.add_child(fl)
	fl.position = Vector3(0, 0.225, 0)
	_p(hero, fl, _sph(0.016), _glow(hero, Color(1.0, 0.72, 0.30), 2.4), Vector3(0, 0.01, 0), Vector3.ZERO, Vector3(1, 1.7, 1))
	r.set_meta("anim", fl)

## Гнездо с птенцом и яйцом.
static func _nest(hero: Node3D, r: Node3D) -> void:
	var n := Node3D.new()
	r.add_child(n)
	n.position = Vector3(0, H - 0.01, 0.02)
	var twig := _m(hero, Color(0.52, 0.36, 0.20), 1.0)
	_p(hero, n, _torus(0.12, 0.045), twig, Vector3(0, 0.03, 0), Vector3.ZERO, Vector3(1, 0.8, 1))
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in 14:
		var a := TAU * i / 14.0
		var c := CapsuleMesh.new()
		c.radius = 0.008
		c.height = 0.12
		_p(hero, n, c, twig, Vector3(cos(a) * 0.13, 0.04 + rng.randf_range(-0.02, 0.02), sin(a) * 0.13), Vector3(rng.randf_range(-0.5, 0.5), -a, PI * 0.5 + rng.randf_range(-0.4, 0.4)))
	var yel := _m(hero, Color(0.99, 0.84, 0.30))
	_p(hero, n, _sph(0.065), yel, Vector3(-0.02, 0.07, 0.0), Vector3.ZERO, Vector3(1, 1.05, 1))
	_p(hero, n, _sph(0.045), yel, Vector3(-0.02, 0.15, -0.01))
	var beak := _along(n, Vector3(-0.02, 0.145, -0.05), Vector3(0, -0.2, -1))
	_p(hero, beak, _cyl(0.0, 0.016, 0.035), _m(hero, Color(0.95, 0.55, 0.20)), Vector3(0, 0.012, 0))
	for s: float in [-1.0, 1.0]:
		_p(hero, n, _sph(0.009), _m(hero, Color(0.06, 0.05, 0.07), 0.3), Vector3(-0.02 + 0.02 * s, 0.163, -0.042))
	_p(hero, n, _sph(0.04), _m(hero, Color(0.80, 0.92, 0.96), 0.5), Vector3(0.07, 0.06, 0.04), Vector3(0.3, 0, -0.4), Vector3(0.85, 1.15, 0.85))
