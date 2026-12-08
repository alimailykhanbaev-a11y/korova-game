extends Node3D
## Фон главного меню: Зорька уходит от лагеря по тропинке на самую вершину, а камера идёт следом.
## Гора тут своя, маленькая (игровая 2,4 км — корова шла бы полчаса). Дошла — затемнение и снова лагерь.

const Atmosphere := preload("res://scripts/atmosphere.gd")
const Grass := preload("res://scripts/grass.gd")
const Trees := preload("res://scripts/trees.gd")

const HILL := Vector2(10, -95)     # середина горы
const HILL_H := 64.0
const HILL_R := 60.0
const STEP := 1.25                 # шаг сетки земли
const GRID := Rect2(-150, -230, 320, 275)
const SNOW_Y := 33.0               # отсюда снег
const CAMP := Vector2(8.6, -5.0)     # палатка
const FIRE := Vector2(8.0, -1.6)
const COW_H := 2.0
const SPEED := 1.7
## где Зорька останавливается: доля пути, сколько секунд, что делает
const STOPS := [[0.0, 4.0, "Eating"], [0.22, 4.5, "Eating"], [0.6, 3.0, "Idle"], [0.985, 9.0, "Idle"]]

var atmo: Node3D
var cam: Camera3D
var cow: Node3D
var anim: AnimationPlayer
var curve := Curve3D.new()
var dist := 0.0
var stop_i := 0
var wait := 0.0
var t := 0.0
var fwd := Vector3.FORWARD
var up := Vector3.UP
var cam_at := Vector3.ZERO
var cam_to := Vector3.ZERO
var cover: ColorRect
var fade_k := 1.0
var fire: OmniLight3D
var hs := PackedFloat32Array()      # высоты земли по сетке
var gw := 0
var rng := RandomNumberGenerator.new()
var nz := FastNoiseLite.new()
var trail := {}                    # клетки 0.5 м → насколько протоптано

func setup() -> void:
	rng.seed = 41
	nz.seed = 9
	nz.frequency = 0.045
	atmo = Atmosphere.new()
	add_child(atmo)
	atmo.setup()
	atmo.hour = 9.4
	atmo.time_running = false
	atmo.auto_weather = false
	atmo.set_weather(0, true)
	atmo.set_process_unhandled_input(false)
	_make_path()
	_ground()
	_far_peaks()
	_grass()
	_nature()
	_camp()
	_cow()
	cam = Camera3D.new()
	cam.fov = 45
	cam.far = 3000.0
	add_child(cam)
	cam.current = true
	atmo.follow = cam
	var layer := CanvasLayer.new()
	layer.layer = 0
	add_child(layer)
	cover = ColorRect.new()
	cover.color = Color(0.06, 0.08, 0.13)
	cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(cover)
	_restart()

# ---------- земля ----------
func _raw(x: float, z: float) -> float:
	var d := Vector2((x - HILL.x) / 1.1, z - HILL.y).length() / HILL_R
	var k := exp(-d * d)
	var y := HILL_H * k
	# мягкие холмики, на самой горе покрупнее
	y += nz.get_noise_2d(x, z) * lerpf(0.9, 4.0, smoothstep(0.1, 0.6, k))
	# пологие холмы по краям, чтобы не было ровного горизонта
	y += 14.0 * exp(-pow((x + 92.0) / 38.0, 2) - pow((z + 110.0) / 60.0, 2))
	y += 16.0 * exp(-pow((x - 118.0) / 38.0, 2) - pow((z + 120.0) / 60.0, 2))
	return y

## Высота земли — из готовой сетки (быстро).
func h(x: float, z: float) -> float:
	var fx := clampf((x - GRID.position.x) / STEP, 0.0, gw - 1.01)
	var fz := clampf((z - GRID.position.y) / STEP, 0.0, hs.size() / gw - 1.01)
	var i := int(fx)
	var j := int(fz)
	var a := lerpf(hs[j * gw + i], hs[j * gw + i + 1], fx - i)
	var b := lerpf(hs[(j + 1) * gw + i], hs[(j + 1) * gw + i + 1], fx - i)
	return lerpf(a, b, fz - j)

func nrm(x: float, z: float) -> Vector3:
	return Vector3(h(x - 0.5, z) - h(x + 0.5, z), 1.0, h(x, z - 0.5) - h(x, z + 0.5)).normalized()

func _make_path() -> void:
	# от лагеря через лужайку, потом серпантином до макушки: [до середины горы, угол]
	var pts := []
	for q in [[97, -3], [89, -5], [81, 1], [73, 9], [65, -4], [57, -22], [50, -8], [45, 14], [39, 26], [34, 8], [29, -22], [24, -36], [19, -4], [14, 34], [9, 22], [2, 0]]:
		var an := deg_to_rad(q[1])
		pts.append(HILL + Vector2(sin(an), cos(an)) * float(q[0]))
	for i in pts.size():
		var a: Vector2 = pts[maxi(i - 1, 0)]
		var b: Vector2 = pts[mini(i + 1, pts.size() - 1)]
		var v := (b - a) / 6.0
		curve.add_point(Vector3(pts[i].x, 0, pts[i].y), Vector3(-v.x, 0, -v.y), Vector3(v.x, 0, v.y))
	var L := curve.get_baked_length()
	var s := 0.0
	while s < L:
		var p := curve.sample_baked(s)
		for iz in range(-4, 5):
			for ix in range(-4, 5):
				var key := Vector2i(roundi(p.x * 2.0) + ix, roundi(p.z * 2.0) + iz)
				var dd := Vector2(key.x * 0.5 - p.x, key.y * 0.5 - p.z).length()
				trail[key] = maxf(trail.get(key, 0.0), 1.0 - smoothstep(0.45, 1.5, dd))
		s += 0.4

func trail_at(x: float, z: float) -> float:
	return trail.get(Vector2i(roundi(x * 2.0), roundi(z * 2.0)), 0.0)

func _color(x: float, z: float, y: float, ny: float) -> Color:
	var n := nz.get_noise_2d(x * 2.3 + 80.0, z * 2.3)
	var c := Color(0.36, 0.56, 0.2).lerp(Color(0.52, 0.66, 0.25), clampf(n + 0.5, 0.0, 1.0))
	c = c.lerp(Color(0.5, 0.46, 0.42), smoothstep(26.0, 31.0, y + n * 6.0))
	c = c.lerp(Color(0.56, 0.51, 0.46), smoothstep(0.76, 0.68, ny) * 0.8)
	c = c.lerp(Color(0.62, 0.49, 0.33), trail_at(x, z) * 0.85)
	var sn := smoothstep(SNOW_Y - 2.0, SNOW_Y + 2.0, y + n * 6.0)
	c = c.lerp(Color(0.95, 0.97, 1.0).lerp(Color(0.36, 0.45, 0.6), trail_at(x, z) * 0.9), sn)   # в снегу — протоптанная дорожка
	return c

func _noise_tex(freq: float, sd: int, normal: bool) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.seed = sd
	n.frequency = freq
	n.fractal_octaves = 4
	var tx := NoiseTexture2D.new()
	tx.width = 512
	tx.height = 512
	tx.seamless = true
	tx.generate_mipmaps = true
	tx.as_normal_map = normal
	tx.bump_strength = 5.0
	tx.noise = n
	return tx

func _grid(x0: float, x1: float, z0: float, z1: float, step: float, hf: Callable, cf: Callable, keep := false) -> ArrayMesh:
	var nx := int((x1 - x0) / step) + 1
	var nzz := int((z1 - z0) / step) + 1
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var cs := PackedColorArray()
	var ids := PackedInt32Array()
	var ha := PackedFloat32Array()
	for j in nzz:
		for i in nx:
			ha.append(hf.call(x0 + i * step, z0 + j * step))
	if keep:
		hs = ha
		gw = nx
	for j in nzz:
		for i in nx:
			var x := x0 + i * step
			var z := z0 + j * step
			var y := ha[j * nx + i]
			var n := Vector3(ha[j * nx + maxi(i - 1, 0)] - ha[j * nx + mini(i + 1, nx - 1)], 2.0 * step,
				ha[maxi(j - 1, 0) * nx + i] - ha[mini(j + 1, nzz - 1) * nx + i]).normalized()
			vs.append(Vector3(x, y, z))
			ns.append(n)
			cs.append(cf.call(x, z, y, n.y))
			if i < nx - 1 and j < nzz - 1:
				var a := j * nx + i
				ids.append_array([a, a + 1, a + nx, a + 1, a + nx + 1, a + nx])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = ns
	arr[Mesh.ARRAY_COLOR] = cs
	arr[Mesh.ARRAY_INDEX] = ids
	arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array()
	var uv := PackedVector2Array()
	for v in vs:
		uv.append(Vector2(v.x, v.z))
	arr[Mesh.ARRAY_TEX_UV] = uv
	var tn := PackedFloat32Array()
	for n in ns:
		tn.append_array([1.0, 0.0, 0.0, 1.0])
	arr[Mesh.ARRAY_TANGENT] = tn
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

func _mesh(m: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	add_child(mi)
	return mi

func _ground() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://scripts/terrain.gdshader")
	mat.set_shader_parameter("noise_tex", _noise_tex(0.02, 3, false))
	mat.set_shader_parameter("noise_normal", _noise_tex(0.03, 7, true))
	_mesh(_grid(GRID.position.x, GRID.end.x, GRID.position.y, GRID.end.y, STEP, _raw, _color, true), mat)

func _far_peaks() -> void:
	var n := FastNoiseLite.new()
	n.seed = 12
	n.frequency = 0.0042
	n.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	n.fractal_octaves = 3
	n.fractal_gain = 0.35
	var hf := func(x: float, z: float) -> float:
		var far := smoothstep(-215.0, -480.0, z)
		var r := n.get_noise_2d(x, z) * 0.5 + 0.5
		return -1.5 + far * (14.0 + 130.0 * r * r)
	var cf := func(x: float, z: float, y: float, _ny: float) -> Color:
		var c := Color(0.34, 0.5, 0.26).lerp(Color(0.45, 0.46, 0.5), smoothstep(22.0, 48.0, y))
		return c.lerp(Color(0.95, 0.97, 1.0), smoothstep(62.0, 80.0, y + sin(x * 0.07) * 5.0))
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 1.0
	var mi := _mesh(_grid(-900, 900, -900, -180, 10.0, hf, cf), mat)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# ---------- трава, цветы, деревья ----------
func _grass() -> void:
	var g := Grass.new()
	var tuft := g._make_tuft()
	g.free()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://scripts/grass.gdshader")
	mat.set_shader_parameter("fade_start", 70.0)
	mat.set_shader_parameter("fade_end", 100.0)
	tuft.surface_set_material(0, mat)
	var xf: Array[Transform3D] = []
	var cs: Array[Color] = []
	var L := curve.get_baked_length()
	for i in 100000:
		# вокруг тропинки, ближе к ней гуще; у лагеря больше всего
		var c := curve.sample_baked(L * 0.62 * pow(rng.randf(), 1.6))
		var a := rng.randf() * TAU
		var r := rng.randf() * 30.0
		var x := c.x + cos(a) * r
		var z := c.z + sin(a) * r * 0.9 + 4.0
		if z > 40.0:
			continue
		var y := h(x, z)
		if Vector2(x, z).distance_to(CAMP) < 2.6 or Vector2(x, z).distance_to(FIRE) < 1.0:
			continue
		if y > SNOW_Y - 5.0 or rng.randf() < trail_at(x, z) * 1.5:
			continue
		var n := nrm(x, z)
		if n.y < 0.72:
			continue
		var s := rng.randf_range(0.7, 1.35)
		xf.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.8, 1.3), s)), Vector3(x, y - 0.03, z)))
		cs.append(_color(x, z, y, n.y) * rng.randf_range(0.88, 1.14))
	_multi(tuft, xf, cs, false)

func _multi(mesh: Mesh, xf: Array[Transform3D], cs: Array[Color], shadow: bool) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not cs.is_empty()
	mm.mesh = mesh
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
		if not cs.is_empty():
			mm.set_instance_color(i, cs[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

## Тропинка рядом?
func _near_trail(x: float, z: float, r: float) -> bool:
	var p := curve.get_closest_point(Vector3(x, 0, z))
	return Vector2(p.x - x, p.z - z).length() < r

func _scatter(name: String, count: int, ok: Callable, s0: float, s1: float, area: Rect2, snowy := false) -> void:
	var xf: Array[Transform3D] = []
	for tries in count * 40:
		if xf.size() >= count:
			break
		var x := rng.randf_range(area.position.x, area.end.x)
		var z := rng.randf_range(area.position.y, area.end.y)
		if not ok.call(x, z, h(x, z)):
			continue
		var near := false
		for o in xf:
			if Vector2(o.origin.x - x, o.origin.z - z).length() < 2.2 * s1:
				near = true
		if near:
			continue
		var s := rng.randf_range(s0, s1)
		xf.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s), Vector3(x, h(x, z) - 0.15, z)))
	_multi(Trees.make(name, snowy)[0], xf, [], true)

## Загородит Зорьку от камеры (камера — ниже по склону, в 12–13 м)?
func _blocks(x: float, z: float) -> bool:
	var s := 0.0
	while s < curve.get_baked_length():
		var p := curve.sample_baked(s)
		var a := Vector2(p.x, p.z)
		var q := Geometry2D.get_closest_point_to_segment(Vector2(x, z), a, a + (a - HILL).normalized() * 17.0)
		if q.distance_to(Vector2(x, z)) < 5.5:
			return true
		s += 3.0
	return false

func _nature() -> void:
	var all := Rect2(-110, -150, 240, 160)
	var green := func(x: float, z: float, y: float) -> bool:
		return y < SNOW_Y - 5.0 and not _blocks(x, z) and Vector2(x, z).distance_to(CAMP) > 6.0
	var white := func(x: float, z: float, y: float) -> bool:
		return y > SNOW_Y + 1.0 and y < 56.0 and not _blocks(x, z)
	for nm in ["Pine", "Pine-79gmlLnweB", "Pine-Zt62gceKXZ"]:
		_scatter(nm, 60, green, 0.7, 1.15, all)
		_scatter(nm, 14, white, 0.55, 0.9, Rect2(-50, -140, 120, 110), true)
	for nm in ["Tree", "Tree-aVOxaHRPWe"]:
		_scatter(nm, 14, green, 0.8, 1.2, Rect2(-60, -60, 140, 70))
	var low := func(x: float, z: float, y: float) -> bool:
		return y < SNOW_Y - 4.0 and not _near_trail(x, z, 3.2) and z < 3.0 and Vector2(x, z).distance_to(CAMP) > 6.0
	_scatter("Bush with Flowers", 26, low, 0.5, 0.8, Rect2(-40, -75, 100, 85))
	_scatter("Rock Medium", 18, low, 0.35, 0.7, Rect2(-40, -75, 100, 85))
	var high := func(x: float, z: float, y: float) -> bool:
		return y > SNOW_Y and y < 60.0 and not _near_trail(x, z, 3.2)
	_scatter("Rock Medium-s1OJ3bBzqc", 16, high, 0.5, 1.0, Rect2(-50, -140, 120, 110), true)
	# цветы
	for path in ["Flower Group", "Flower Single", "Flower Single-GvfHo0roi3"]:
		var ps: PackedScene = load("res://assets/nature/%s.glb" % path)
		if ps == null:
			continue
		for i in 40:
			var c := curve.sample_baked(curve.get_baked_length() * 0.45 * rng.randf())
			var x := c.x + rng.randf_range(-16, 16)
			var z := c.z + rng.randf_range(-10, 14)
			if _near_trail(x, z, 1.4) or h(x, z) > SNOW_Y - 8.0:
				continue
			var f := ps.instantiate()
			add_child(f)
			f.position = Vector3(x, h(x, z) - 0.02, z)
			f.rotation.y = rng.randf() * TAU
			f.scale *= rng.randf_range(0.35, 0.55)

# ---------- лагерь ----------
func _box_of(n: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		var bb := (n.global_transform.affine_inverse() * mi.global_transform) * mi.get_aabb()
		box = bb if first else box.merge(bb)
		first = false
	return box

func _model(path: String, at: Vector2, height: float, yaw: float) -> void:
	var n: Node3D = (load(path) as PackedScene).instantiate()
	add_child(n)
	var box := _box_of(n)
	var k := height / maxf(box.size.y, 0.001)
	n.scale = Vector3.ONE * k
	n.rotation.y = yaw
	n.position = Vector3(at.x, h(at.x, at.y) - box.position.y * k - 0.03, at.y)

func _camp() -> void:
	_model("res://assets/survival/Tent.glb", CAMP, 2.6, -0.5)
	_model("res://assets/survival/Bonfire.glb", FIRE, 0.9, 0.0)
	fire = OmniLight3D.new()
	fire.light_color = Color(1.0, 0.6, 0.3)
	fire.omni_range = 7.0
	fire.position = Vector3(FIRE.x, h(FIRE.x, FIRE.y) + 0.9, FIRE.y)
	add_child(fire)

# ---------- Зорька ----------
## Та же модель, но без граней: нормали усредняются по совпадающим точкам.
func _smooth(m: Mesh) -> ArrayMesh:
	var sum := {}
	for i in m.get_surface_count():
		var a := m.surface_get_arrays(i)
		var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		for j in vs.size():
			var key := (vs[j] * 10000.0).round()
			sum[key] = sum.get(key, Vector3.ZERO) + ns[j]
	var out := ArrayMesh.new()
	for i in m.get_surface_count():
		var a := m.surface_get_arrays(i)
		var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		for j in vs.size():
			var v: Vector3 = sum[(vs[j] * 10000.0).round()]
			if v.length() > 0.01:
				ns[j] = v.normalized()
		a[Mesh.ARRAY_NORMAL] = ns
		a[Mesh.ARRAY_TANGENT] = null
		var flags := 0
		if a[Mesh.ARRAY_BONES] != null and a[Mesh.ARRAY_BONES].size() == vs.size() * 8:
			flags = Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, flags)
		var mat := m.surface_get_material(i)
		if mat is BaseMaterial3D:
			mat = mat.duplicate()
			mat.roughness = 0.95      # шерсть не блестит
			mat.metallic = 0.0
			mat.metallic_specular = 0.15
		out.surface_set_material(i, mat)
	return out

func _cow() -> void:
	cow = (load("res://assets/animals/Cow.glb") as PackedScene).instantiate()
	add_child(cow)
	cow.set_meta("k", COW_H / maxf(_box_of(cow).size.y, 0.001))
	for mi: MeshInstance3D in cow.find_children("*", "MeshInstance3D", true, false):
		mi.mesh = _smooth(mi.mesh)
	anim = cow.find_child("AnimationPlayer", true, false)
	for a in ["Walk", "Eating", "Idle"]:
		anim.get_animation(a).loop_mode = Animation.LOOP_LINEAR

func _restart() -> void:
	dist = 0.0
	stop_i = 0
	wait = 0.0
	anim.play("Walk")
	_place(0.0)
	_camera(0.0)

## Для проверки: сразу поставить Зорьку на долю пути.
func jump(f: float) -> void:
	dist = curve.get_baked_length() * f
	stop_i = STOPS.size()
	_place(0.0)
	_camera(0.0)

func _place(delta: float) -> void:
	var p := curve.sample_baked(dist)
	var q := curve.sample_baked(minf(dist + 0.8, curve.get_baked_length()))
	var b := curve.sample_baked(maxf(dist - 0.8, 0.0))
	p.y = h(p.x, p.z)
	q.y = h(q.x, q.z)
	b.y = h(b.x, b.z)
	var d := (q - b).normalized()
	var k := 1.0 if delta == 0.0 else minf(delta * 4.0, 1.0)
	fwd = fwd.lerp(d, k).normalized()
	up = up.lerp(nrm(p.x, p.z).lerp(Vector3.UP, 0.5), k).normalized()
	var right := up.cross(fwd).normalized()
	cow.basis = Basis(right, fwd.cross(right), fwd).scaled(Vector3.ONE * float(cow.get_meta("k")))
	cow.position = p

## Камера ниже по склону; Зорька в правой половине кадра, слева — место под кнопки.
func _camera(delta: float) -> void:
	var p := cow.position
	var out := Vector2(p.x - HILL.x, p.z - HILL.y)
	# у самой макушки направление «вниз по склону» скачет — держим её с юга
	var o2 := (out + Vector2(0, 14)).normalized()
	var o := Vector3(o2.x, 0, o2.y)
	var right := Vector3.UP.cross(o).normalized()
	var want := p + o * 13.5 + Vector3(0, 0.4, 0) - right * 1.0
	want.y = maxf(want.y, h(want.x, want.z) + 2.2)
	var look := p - right * 3.6 + Vector3(0, 3.6, 0)
	var k := 1.0 if delta == 0.0 else 1.0 - exp(-delta * 1.1)
	cam_at = cam_at.lerp(want, k)
	cam_to = cam_to.lerp(look, k)
	var sway := Vector3(sin(t * 0.23) * 0.25, sin(t * 0.31) * 0.1, 0)
	var at := cam_at + sway
	at.y = maxf(at.y, h(at.x, at.z) + 1.5)
	cam.position = at
	cam.look_at(cam_to)
	# наверху падает лёгкий снежок
	atmo.hero_height = remap(clampf(p.y, SNOW_Y - 4.0, 64.0), SNOW_Y - 4.0, 64.0, 310.0, 420.0)

func _process(delta: float) -> void:
	if cam == null:
		return
	t += delta
	fire.light_energy = 1.6 + sin(t * 9.0) * 0.25 + sin(t * 23.0) * 0.15
	var L := curve.get_baked_length()
	if wait > 0.0:
		wait -= delta
		if wait <= 0.0:
			anim.play("Walk", 0.5)
	elif stop_i < STOPS.size() and dist >= L * STOPS[stop_i][0]:
		wait = STOPS[stop_i][1]
		anim.play(STOPS[stop_i][2], 0.5)
		stop_i += 1
	else:
		dist = minf(dist + SPEED * delta, L)
		_place(delta)
	# на вершине постояла — затемнение и снова лагерь
	var end := dist >= L * 0.985 and stop_i >= STOPS.size() and wait < 2.0
	fade_k = move_toward(fade_k, 1.0 if end else 0.0, delta / 1.5)
	if end and fade_k >= 1.0:
		_restart()
	cover.color.a = fade_k
	_camera(delta)
