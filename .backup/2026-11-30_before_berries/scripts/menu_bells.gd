extends Node3D
## Кнопки меню: коровьи колокольчики на верёвке между двух кольев. Висят в самом мире, перед камерой.

const FONT := preload("res://assets/fonts/Rubik.ttf")
const DEPTH := 6.0                 # метров от камеры
const ROPE_Y := 560.0              # высота верёвки на экране (из 900)

var cam: Camera3D
var bells := []                    # {node, x, size, ang, vel, hot, mat, label}
var rope := MeshInstance3D.new()
var posts := []
var t := 0.0
var font: FontVariation

func setup(c: Camera3D, names: Array) -> void:
	cam = c
	font = FontVariation.new()
	font.base_font = FONT
	font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 800}
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(0.72, 0.58, 0.4)
	rm.roughness = 1.0
	rope.material_override = rm
	add_child(rope)
	for i in 2:
		posts.append(_post(i))
	var xs := [180.0, 490.0, 775.0]
	var sz := [1.2, 1.16, 1.0]
	for i in names.size():
		_bell(names[i], xs[i], sz[i], i == 0)
	layout()

func _post(i: int) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# чуть кривой кол, гладкий
	var seg := 20
	var rows := 14
	for r in rows + 1:
		var y := 0.22 - r * 0.32
		var rad := 0.115 + r * 0.004 + sin(r * 1.7 + i) * 0.006
		if r == 0:
			rad *= 0.8
		var c := Vector3(sin(r * 0.5 + i * 2.0) * 0.03, y, cos(r * 0.6) * 0.02)
		for k in seg + 1:
			var a := TAU * k / seg
			st.set_color(Color(0.5, 0.35, 0.23) * (0.9 + 0.12 * sin(a * 3.0 + r * 0.4)))
			st.add_vertex(c + Vector3(cos(a), 0, sin(a)) * rad * (1.0 + 0.04 * sin(a * 5.0 + i)))
	for r in rows:
		for k in seg:
			var a := r * (seg + 1) + k
			for q in [a, a + 1, a + seg + 1, a + 1, a + seg + 2, a + seg + 1]:
				st.add_index(q)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.95
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	add_child(mi)
	# срез сверху
	var cap := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.095
	sp.height = 0.09
	var cm := StandardMaterial3D.new()
	cm.albedo_color = Color(0.78, 0.6, 0.4)
	sp.material = cm
	cap.mesh = sp
	cap.position = Vector3(sin(i * 2.0) * 0.03, 0.22, 0.02)
	mi.add_child(cap)
	return mi

## Сплюснутый расширяющийся книзу колокольчик.
func _bell_mesh() -> ArrayMesh:
	var prof := [[0.0, 0.0], [0.0, 0.2], [-0.03, 0.31], [-0.1, 0.37], [-0.3, 0.42], [-0.6, 0.475], [-0.8, 0.52], [-0.87, 0.56], [-0.92, 0.565], [-0.92, 0.5], [-0.6, 0.43], [-0.2, 0.36]]
	var seg := 56
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in prof:
		for k in seg + 1:
			var a := TAU * k / seg
			var cx := cos(a)
			var cz := sin(a)
			# сверхэллипс: почти прямоугольный, с округлыми углами
			var s := pow(pow(absf(cx), 3.2) + pow(absf(cz), 3.2), -1.0 / 3.2)
			st.add_vertex(Vector3(cx * s * p[1], p[0], cz * s * p[1] * 0.55))
	for r in prof.size() - 1:
		for k in seg:
			var a := r * (seg + 1) + k
			for q in [a, a + seg + 1, a + 1, a + 1, a + seg + 1, a + seg + 2]:
				st.add_index(q)
	st.generate_normals()
	return st.commit()

func _bell(text: String, x: float, size: float, main: bool) -> void:
	var pivot := Node3D.new()
	add_child(pivot)
	var body := Node3D.new()
	body.scale = Vector3.ONE * size
	pivot.add_child(body)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.95, 0.62, 0.16) if main else Color(0.74, 0.5, 0.23)
	m.metallic = 0.35
	m.roughness = 0.42
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.emission_enabled = true
	m.emission = Color(1.0, 0.6, 0.15)
	m.emission_energy_multiplier = 0.0
	var mi := MeshInstance3D.new()
	mi.mesh = _bell_mesh()
	mi.material_override = m
	mi.position.y = -0.2
	body.add_child(mi)
	# кожаный ремешок, на котором висит
	var lm := StandardMaterial3D.new()
	lm.albedo_color = Color(0.3, 0.16, 0.09)
	lm.roughness = 0.9
	var ring := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.1
	tor.outer_radius = 0.165
	ring.mesh = tor
	ring.material_override = lm
	ring.rotation.x = PI / 2
	ring.position.y = -0.11
	ring.scale = Vector3(1.0, 1.6, 1.0)
	body.add_child(ring)
	# язычок
	var cl := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.11
	sp.height = 0.22
	cl.mesh = sp
	cl.material_override = lm
	cl.position.y = -1.13
	body.add_child(cl)
	var l := Label3D.new()
	l.text = text
	l.font = font
	l.font_size = 120
	l.outline_size = 0
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 120).x
	l.pixel_size = minf(0.0022, 0.8 / w)
	l.modulate = Color(0.24, 0.11, 0.04) if main else Color(1.0, 0.97, 0.88)
	l.position = Vector3(0, -0.71, 0.3)
	l.rotation.x = -0.09
	l.double_sided = false
	body.add_child(l)
	bells.append({"pivot": pivot, "x": x, "size": size, "ang": 0.0, "vel": randf_range(-0.6, 0.6), "hot": 0.0, "on": false, "mat": m, "clap": cl})

func _at(x: float, y: float, depth := DEPTH) -> Vector3:
	var vp := get_viewport().get_visible_rect().size
	var k := vp.y / 900.0
	return cam.project_position(Vector2(x, y) * k, depth)

func _sag(f: float) -> float:
	return ROPE_Y + sin(f * PI) * 34.0

## Расставить перед камерой (и заново, если поменялся размер окна).
func layout() -> void:
	var x0 := 22.0
	var x1 := 960.0
	posts[0].global_transform = Transform3D(cam.global_basis.rotated(Vector3.UP, 0.3), _at(x0, ROPE_Y))
	posts[1].global_transform = Transform3D(cam.global_basis, _at(x1, ROPE_Y))
	for q in posts:
		q.global_basis = Basis.IDENTITY
	var pts: Array[Vector3] = []
	for i in 41:
		var f := i / 40.0
		pts.append(_at(lerpf(x0, x1, f), _sag(f), DEPTH - 0.12))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in pts:
		for k in 9:
			var a := TAU * k / 8.0
			st.add_vertex(p + (cam.global_basis.y * cos(a) + cam.global_basis.z * sin(a)) * 0.024)
	for r in pts.size() - 1:
		for k in 8:
			var a := r * 9 + k
			for q in [a, a + 1, a + 9, a + 1, a + 10, a + 9]:
				st.add_index(q)
	st.generate_normals()
	rope.mesh = st.commit()
	(rope.material_override as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
	for b in bells:
		b.pivot.global_position = _at(b.x, _sag((b.x - x0) / (x1 - x0)), DEPTH - 0.12)

## Прямоугольник колокольчика в экранных пикселях — туда ложится невидимая кнопка.
func rect(i: int) -> Rect2:
	var b: Dictionary = bells[i]
	var p: Vector3 = b.pivot.global_position
	var s: float = b.size
	var a := cam.unproject_position(p - cam.global_basis.x * 0.56 * s)
	var c := cam.unproject_position(p + cam.global_basis.x * 0.56 * s - cam.global_basis.y * 1.22 * s)
	return Rect2(a, c - a)

func ring(i: int, on: bool) -> void:
	if on and not bells[i].on:
		bells[i].vel += 2.4 * (1.0 if bells[i].ang <= 0.0 else -1.0)
	bells[i].on = on

func _process(delta: float) -> void:
	t += delta
	var dt := minf(delta, 0.05)
	for i in bells.size():
		var b: Dictionary = bells[i]
		var wind := sin(t * 1.1 + i * 1.9) * 0.14 + sin(t * 2.7 + i) * 0.06
		b.vel += (-b.ang * 16.0 - b.vel * 1.1 + wind) * dt
		b.ang += b.vel * dt
		b.hot = move_toward(b.hot, 1.0 if b.on else 0.0, dt * 6.0)
		b.pivot.global_basis = Basis.looking_at(b.pivot.global_position - cam.global_position, cam.global_basis.y) * Basis(Vector3.BACK, b.ang) * Basis(Vector3.UP, sin(t * 0.8 + i * 2.0) * 0.06)
		b.pivot.scale = Vector3.ONE * (1.0 + 0.05 * b.hot)
		b.mat.emission_energy_multiplier = 0.32 * b.hot
		b.clap.position.x = clampf(-b.vel * 0.09, -0.2, 0.2)
