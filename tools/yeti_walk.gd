extends Node3D
## Демо: йети идёт по снегу, шерсть раскачивается. В конце останавливается и рычит.
## Запуск: Godot --path . res://tools/yeti_walk.tscn
## Запись видео: добавить --write-movie ПУТЬ.avi --fixed-fps 30 --resolution 1280x720
const T_CYCLE := 1.4        # полный шаг (левой+правой), с
const LEG := 0.88
const SWING := 0.4          # размах бедра, рад
const END := 19.0
var cam := Camera3D.new()
var sun := DirectionalLight3D.new()
var env := Environment.new()
var skel := Skeleton3D.new()
var body := MeshInstance3D.new()
var B := {}
var rest := {}
var shells: Array[ShaderMaterial] = []
var t := 0.0
var ph := 0.0
var walk := 1.0
var cp0 := Vector3.ZERO   # прошлые положения груди (для инерции)
var cp1 := Vector3.ZERO
var off := Vector3.ZERO
var offv := Vector3.ZERO

func _ready() -> void:
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 400)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.88, 0.92, 0.98)
	mat.roughness = 0.9
	pm.material = mat
	fl.mesh = pm
	add_child(fl)
	_scenery()
	sun.rotation_degrees = Vector3(-38, 30, 0)
	sun.shadow_enabled = true
	sun.light_color = Color(1.0, 0.95, 0.85)
	sun.light_energy = 1.25
	add_child(sun)
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.60, 0.76, 0.93)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.84, 1.0)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	env.glow_enabled = true
	env.fog_enabled = true
	env.fog_light_color = Color(0.75, 0.84, 0.95)
	env.fog_density = 0.012
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	add_child(cam)
	cam.fov = 40
	var r := preload("res://tools/yeti_view.gd").make_mesh()
	var m: Material = (r[0] as ArrayMesh).surface_get_material(0)
	while m.next_pass:
		m = m.next_pass
		shells.append(m)
	add_child(skel)
	var bones: Array = (r[0] as ArrayMesh).get_meta("bones")
	for i in bones.size():
		var b: Array = bones[i]
		skel.add_bone(b[0])
		B[b[0]] = i
		var at := Vector3(b[2], b[3], b[4])
		var par := int(b[1])
		if par >= 0:
			skel.set_bone_parent(i, par)
			at -= Vector3(bones[par][2], bones[par][3], bones[par][4])
		skel.set_bone_rest(i, Transform3D(Basis(), at))
		skel.set_bone_pose_position(i, at)
		rest[b[0]] = at
	body.mesh = r[0]
	body.skin = r[1]
	skel.add_child(body)
	body.skeleton = NodePath("..")
	_snow()

func _scenery() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var rock := StandardMaterial3D.new()
	rock.albedo_color = Color(0.42, 0.45, 0.52)
	var pine := StandardMaterial3D.new()
	pine.albedo_color = Color(0.16, 0.32, 0.30)
	for i in 120:   # камешки вдоль пути — чтобы было видно движение
		var s := MeshInstance3D.new()
		var sm := SphereMesh.new()
		var rr := rng.randf_range(0.05, 0.25)
		sm.radius = rr
		sm.height = rr
		sm.material = rock
		s.mesh = sm
		var x := rng.randf_range(-9, 9)
		if absf(x) < 1.0: x += signf(x) * 1.5
		s.position = Vector3(x, 0.0, rng.randf_range(-12, 40))
		add_child(s)
	for i in 40:   # ёлки по краям
		var e := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		var h := rng.randf_range(3.0, 7.0)
		cm.top_radius = 0.0
		cm.bottom_radius = h * 0.28
		cm.height = h
		cm.material = pine
		e.mesh = cm
		var side := -1.0 if i % 2 == 0 else 1.0
		e.position = Vector3(side * rng.randf_range(7, 22), h * 0.5, rng.randf_range(-15, 45))
		add_child(e)

func _snow() -> void:
	var p := GPUParticles3D.new()
	p.amount = 1500
	p.lifetime = 6.0
	p.preprocess = 6.0
	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pmat.emission_box_extents = Vector3(12, 0.5, 12)
	pmat.gravity = Vector3(0.4, -1.2, 0)
	pmat.initial_velocity_min = 0.0
	pmat.initial_velocity_max = 0.3
	p.process_material = pmat
	var q := SphereMesh.new()
	q.radius = 0.02
	q.height = 0.04
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color.WHITE
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	q.material = sm
	p.draw_pass_1 = q
	p.position = Vector3(0, 7, 8)
	p.visibility_aabb = AABB(Vector3(-15, -10, -15), Vector3(30, 20, 30))
	add_child(p)
	set_meta("snow", p)

func _bone(nm: String, rx: float, ry := 0.0, rz := 0.0) -> void:
	skel.set_bone_pose_rotation(B[nm], Quaternion(Basis(Vector3.UP, ry) * Basis(Vector3.RIGHT, rx) * Basis(Vector3.BACK, rz)))

func _process(dt: float) -> void:
	t += dt
	# с 14.5 с останавливается, с 15.5 рычит
	walk = clampf((14.8 - t) / 0.8, 0.0, 1.0)
	var speed := 2.0 * LEG * sin(SWING) / (T_CYCLE * 0.5)
	ph += TAU / T_CYCLE * dt * walk
	skel.position.z += speed * dt * walk
	var s := sin(ph)
	var c := cos(ph)
	var a := walk
	for side in [["L", 1.0], ["R", -1.0]]:
		var n: String = side[0]
		var k: float = side[1]
		var ss := s * k
		var cc := c * k
		var th := -SWING * ss * a
		var sh := (0.12 + 0.7 * pow(maxf(0.0, cc), 1.5)) * a
		_bone("Thigh." + n, th - 0.05 * (1.0 - a))
		_bone("Shin." + n, sh)
		_bone("Foot." + n, -(th + sh) * 0.8)
	# корпус: тяжёлая раскачка, наклон вперёд
	var bob := (0.035 * cos(2.0 * ph) - 0.03) * a
	skel.set_bone_pose_position(B["Hips"], rest["Hips"] + Vector3(0.025 * s * a, bob, 0))
	skel.set_bone_pose_rotation(B["Hips"], Quaternion(Basis(Vector3.UP, -0.10 * s * a) * Basis(Vector3.BACK, 0.05 * s * a)))
	_bone("Spine", 0.06 * a, 0.06 * s * a)
	# рык
	var roar := clampf((t - 15.5) / 0.6, 0.0, 1.0) * clampf((18.6 - t) / 0.5, 0.0, 1.0)
	roar = roar * roar * (3.0 - 2.0 * roar)
	var shake := sin(t * 38.0) * 0.03 * roar
	_bone("Chest", 0.14 * a - 0.2 * roar + shake, 0.08 * s * a, -0.04 * s * a)
	_bone("Neck", 0.0)
	_bone("Head", 0.05 * a - 0.25 * roar + shake * 1.5, -0.05 * s * a)
	_bone("Jaw", 0.05 + 0.45 * roar)
	for side in [["L", 1.0], ["R", -1.0]]:
		var n: String = side[0]
		var k: float = side[1]
		_bone("UpperArm." + n, 0.32 * s * k * a - 1.1 * roar, 0, (0.12 + 0.55 * roar) * k)
		_bone("ForeArm." + n, -0.3 - 0.18 * s * k * a - 0.5 * roar)
		_bone("Hand." + n, -0.1 * roar)
	_fur(dt)
	_camera()
	var snow: Node3D = get_meta("snow")
	snow.position.z = skel.position.z + 3.0
	if t >= END:
		get_tree().quit()

# инерция шерсти: пружина от ускорения груди
func _fur(dt: float) -> void:
	var p := skel.global_transform * skel.get_bone_global_pose(B["Chest"]).origin
	if t < 0.1:
		cp0 = p
		cp1 = p
	var acc := (p - 2.0 * cp0 + cp1) / (dt * dt)
	cp1 = cp0
	cp0 = p
	offv += (-90.0 * off - 9.0 * offv - acc * 0.6) * dt
	off += offv * dt
	off = off.limit_length(0.07)
	var local := skel.global_transform.basis.inverse() * off
	for m in shells:
		m.set_shader_parameter("sway", local)
		m.set_shader_parameter("wind", 1.0)

# камера: ключи [время, угол вокруг йети, дистанция, высота, куда смотреть по высоте]
const KEYS := [[0.0, 0.25, 6.5, 1.5, 1.2], [5.0, 0.35, 5.5, 1.5, 1.25], [9.0, PI / 2, 5.0, 1.4, 1.2],
	[11.5, 2.4, 3.0, 2.1, 1.6], [13.5, 2.6, 3.0, 2.0, 1.6], [15.0, 0.3, 4.6, 1.4, 1.5], [19.0, 0.2, 4.2, 1.4, 1.55]]

func _camera() -> void:
	var i := 0
	while i < KEYS.size() - 2 and t > KEYS[i + 1][0]:
		i += 1
	var k0: Array = KEYS[i]
	var k1: Array = KEYS[i + 1]
	var f := clampf((t - k0[0]) / (k1[0] - k0[0]), 0.0, 1.0)
	f = f * f * (3.0 - 2.0 * f)
	var ang: float = lerpf(k0[1], k1[1], f)
	var dist: float = lerpf(k0[2], k1[2], f)
	var h: float = lerpf(k0[3], k1[3], f)
	var ly: float = lerpf(k0[4], k1[4], f)
	var c := Vector3(0, 0, skel.position.z)
	cam.position = c + Vector3(sin(ang) * dist, h, cos(ang) * dist)
	cam.look_at(c + Vector3(0, ly, 0))
