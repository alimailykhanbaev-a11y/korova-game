extends Node3D
## Просмотр йети отдельно от игры: Godot --path . res://tools/yeti_view.tscn -- --out=папка
## Модель: tools/make_yeti.py → bake_yeti.gd → assets/yeti.res. Мех: yeti_fur + слои yeti_shell, глаза yeti_eye.
const SHELLS := 16
var out := ""
var cam := Camera3D.new()
var sun := DirectionalLight3D.new()
var env := Environment.new()
var skel := Skeleton3D.new()
var body := MeshInstance3D.new()
var B := {}

static func make_mesh() -> Array:
	var m: ArrayMesh = load("res://assets/yeti.res")
	var fur := ShaderMaterial.new()
	fur.shader = load("res://scripts/yeti_fur.gdshader")
	var prev: Material = fur
	var sh: Shader = load("res://scripts/yeti_shell.gdshader")
	for i in SHELLS:
		var s := ShaderMaterial.new()
		s.shader = sh
		s.set_shader_parameter("layer", float(i + 1) / SHELLS)
		s.set_shader_parameter("fur_len", 0.055)
		prev.next_pass = s
		prev = s
	var eye := ShaderMaterial.new()
	eye.shader = load("res://scripts/yeti_eye.gdshader")
	m.surface_set_material(0, fur)
	m.surface_set_material(1, eye)
	var skin := Skin.new()
	var bones: Array = m.get_meta("bones")
	for i in bones.size():
		skin.add_bind(i, Transform3D(Basis(), -Vector3(bones[i][2], bones[i][3], bones[i][4])))
	return [m, skin]

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.substr(6)
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.88, 0.92, 0.98)
	pm.material = mat
	fl.mesh = pm
	add_child(fl)
	sun.rotation_degrees = Vector3(-38, 30, 0)
	sun.shadow_enabled = true
	add_child(sun)
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	env.glow_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	add_child(cam)
	cam.fov = 40
	# герой для масштаба: капсула 1 м
	var hero := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = 0.28
	cm.height = 1.0
	var hm := StandardMaterial3D.new()
	hm.albedo_color = Color(0.68, 0.55, 0.95)
	cm.material = hm
	hero.mesh = cm
	hero.position = Vector3(1.5, 0.5, 0.4)
	add_child(hero)
	var r := make_mesh()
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
	body.mesh = r[0]
	body.skin = r[1]
	skel.add_child(body)
	body.skeleton = NodePath("..")
	_light(false)
	_run()

func _light(n: bool) -> void:
	env.background_color = Color(0.04, 0.06, 0.11) if n else Color(0.60, 0.76, 0.93)
	env.ambient_light_color = Color(0.35, 0.45, 0.75) if n else Color(0.75, 0.84, 1.0)
	env.ambient_light_energy = 0.3 if n else 0.55
	sun.light_color = Color(0.6, 0.72, 1.0) if n else Color(1.0, 0.95, 0.85)
	sun.light_energy = 0.5 if n else 1.25

func _bone(nm: String, rx: float, ry := 0.0, rz := 0.0) -> void:
	skel.set_bone_pose_rotation(B[nm], Quaternion(Basis(Vector3.UP, ry) * Basis(Vector3.RIGHT, rx) * Basis(Vector3.BACK, rz)))

func _shot(nm: String, ang: float, dist: float, y: float, look_y: float) -> void:
	cam.position = Vector3(sin(ang) * dist, y, cos(ang) * dist)
	cam.look_at(Vector3(0, look_y, 0))
	for i in 4: await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out + "/" + nm + ".png")

## крупно лицо: камера вокруг центра лица
func _fshot(nm: String, ang: float, dist: float, dy: float) -> void:
	var c := Vector3(0, 1.99, 0.60)
	cam.position = c + Vector3(sin(ang) * dist, dy, cos(ang) * dist)
	cam.look_at(c)
	for i in 4: await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out + "/" + nm + ".png")

## крупно левая кисть
func _hshot(nm: String, ang: float, dist: float, dy: float) -> void:
	var c := skel.get_bone_global_pose(B["Hand.L"]).origin + Vector3(0, -0.15, 0.03)
	cam.position = c + Vector3(sin(ang) * dist, dy, cos(ang) * dist)
	cam.look_at(c)
	for i in 4: await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out + "/" + nm + ".png")

## сжать кулак: k 0 — раскрыта, 1 — кулак (пальцы гнутся к ладони)
func _fist(k: float) -> void:
	for side in ["L", "R"]:
		var sg := -1.0 if side == "L" else 1.0
		for f in ["Index", "Middle", "Ring", "Pinky"]:
			_bone(f + "1." + side, 0, 0, sg * 1.3 * k)
			_bone(f + "2." + side, 0, 0, sg * 1.5 * k)
		_bone("Thumb1." + side, -0.45 * k, sg * 0.35 * k, sg * 0.25 * k)
		_bone("Thumb2." + side, -0.5 * k, 0, sg * 0.6 * k)

func _run() -> void:
	for i in 10: await RenderingServer.frame_post_draw
	if "--hands" in OS.get_cmdline_user_args():
		await _hshot("h1_out", 1.4, 0.75, 0.0)
		await _hshot("h2_front", 0.0, 0.75, 0.0)
		await _hshot("h3_in", 2.6, 0.70, 0.05)
		await _hshot("h4_low", 0.9, 0.7, -0.35)
		_fist(1.0)
		await _hshot("h5_fist_out", 1.4, 0.75, 0.0)
		await _hshot("h6_fist_front", 0.3, 0.75, 0.0)
		_fist(0.0)
		# хватает: руки вперёд, кисти раскрыты и чуть согнуты
		_bone("UpperArm.L", -0.9, 0, 0.15)
		_bone("UpperArm.R", -0.9, 0, -0.15)
		_bone("ForeArm.L", -0.5)
		_bone("ForeArm.R", -0.5)
		_fist(0.45)
		await _shot("h7_grab", 0.5, 4.0, 1.6, 1.3)
		await _shot("h8_grab_side", 1.57, 3.0, 1.2, 1.0)
		await _shot("h9_grab_back", 2.6, 3.2, 1.4, 1.0)
		get_tree().quit()
		return
	if "--face" in OS.get_cmdline_user_args():
		await _fshot("f1_front", 0.0, 0.9, 0.05)
		await _fshot("f2_34", 0.6, 0.9, 0.08)
		await _fshot("f3_side", 1.3, 0.8, 0.02)
		await _fshot("f4_low", 0.25, 1.0, -0.35)
		_bone("Jaw", 0.38)
		await _fshot("f5_open", 0.0, 0.9, 0.05)
		await _fshot("f6_open34", 0.55, 0.85, 0.10)
		get_tree().quit()
		return
	await _shot("y1_front", 0.0, 6.5, 1.5, 1.25)
	await _shot("y2_34", 0.7, 6.5, 1.6, 1.25)
	await _shot("y3_side", PI / 2, 6.5, 1.4, 1.25)
	await _shot("y4_face", 0.35, 1.7, 2.05, 1.98)
	# грозная поза: голова вниз, руки чуть вперёд и в стороны, пасть приоткрыта
	_bone("Head", 0.15)
	_bone("Chest", 0.12)
	_bone("UpperArm.L", -0.35, 0, 0.25)
	_bone("UpperArm.R", -0.35, 0, -0.25)
	_bone("ForeArm.L", -0.45)
	_bone("ForeArm.R", -0.45)
	_bone("Jaw", 0.25)
	await _shot("y5_pose", 0.45, 5.5, 1.3, 1.3)
	_light(true)
	await _shot("y6_night", 0.3, 5.5, 1.3, 1.4)
	get_tree().quit()
