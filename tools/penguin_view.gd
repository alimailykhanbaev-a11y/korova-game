extends Node3D
## Просмотр модели пингвина отдельно от игры: Godot --path . res://tools/penguin_view.tscn -- --out=ПАПКА
## Кадры: стоит (спереди, 3/4, сбоку, сзади), крупно лицо, лёг на пузо, ласты в стороны, группа.
const Penguin := preload("res://scripts/penguin.gd")
var out := ""
var cam := Camera3D.new()
var sun := DirectionalLight3D.new()
var env := Environment.new()
var pgs: Array[Node3D] = []

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.88, 0.92, 0.98)
	pm.material = m
	fl.mesh = pm
	add_child(fl)
	sun.rotation_degrees = Vector3(-42, 35, 0)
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
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	add_child(cam)
	cam.fov = 35
	for i in 4:
		var p := Penguin.build()
		add_child(p)
		pgs.append(p)
		p.visible = i == 0
	_run()

func _pose(p: Node3D, lie: bool, flaps: float, head_x := 0.0) -> void:
	var P: Dictionary = p.get_meta("p")
	P.lean.rotation = Vector3(-1.48 if lie else 0.0, 0, 0)
	P.lean.position = Vector3(0, 0.155 if lie else 0.0, 0)
	P.head.rotation = Vector3(0.95 if lie else head_x, 0, 0)
	P.fl.rotation = Vector3(0, 0, -flaps)
	P.fr.rotation = Vector3(0, 0, flaps)
	if lie:
		P.ll.position.x = -0.04
		P.lr.position.x = 0.04
		P.ll.rotation = Vector3(0.5, 0, 0)
		P.lr.rotation = Vector3(0.5, 0, 0)

func _shot(nm: String, ang: float, dist: float, y: float, look_y: float) -> void:
	cam.position = Vector3(sin(ang) * dist, y, -cos(ang) * dist)
	cam.look_at(Vector3(0, look_y, 0))
	for i in 4: await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out + "/pv_" + nm + ".png")

func _run() -> void:
	for i in 10: await RenderingServer.frame_post_draw
	var p := pgs[0]
	_pose(p, false, 0.26)
	await _shot("front", 0.0, 2.2, 0.45, 0.28)
	await _shot("q34", 0.8, 2.2, 0.5, 0.28)
	await _shot("side", PI / 2, 2.2, 0.4, 0.28)
	await _shot("back", PI * 0.85, 2.2, 0.5, 0.28)
	await _shot("face", 0.35, 0.9, 0.5, 0.42)
	_pose(p, false, 0.9, -0.3)
	await _shot("flaps", 0.3, 2.2, 0.45, 0.3)
	_pose(p, true, 0.3)
	await _shot("lie", 1.2, 2.0, 0.8, 0.1)
	await _shot("lie_front", 0.15, 1.6, 0.5, 0.15)
	# группа, вид из глаз героя (1.6 м) с 5 м
	var spots := [Vector3(0, 0, 0), Vector3(0.6, 0, 0.4), Vector3(-0.7, 0, 0.2), Vector3(0.1, 0, 1.0)]
	for i in 4:
		pgs[i].visible = true
		pgs[i].position = spots[i]
		pgs[i].rotation.y = [0.0, -0.6, 0.7, 2.6][i]
		_pose(pgs[i], i == 3, 0.26 + 0.2 * i, 0.0)
	await _shot("group", 0.2, 5.0, 1.6, 0.3)
	get_tree().quit()
