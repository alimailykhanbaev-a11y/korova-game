extends Node3D
## Просмотр оленя отдельно от игры (быстро): Godot --path . res://tools/deer_view.tscn -- --out=папка
class Ground extends Node3D:
	func height_at(_x: float, _z: float) -> float: return 0.0
	func normal_at(_x: float, _z: float) -> Vector3: return Vector3.UP
	func location_at(_x: float, _z: float) -> int: return 1
	func in_wall(_x: float, _z: float, _r: float) -> bool: return false
	func in_tunnel(_x: float, _z: float, _r: float) -> bool: return false
	func solids_near(_x: float, _z: float, _r: float) -> Array: return []
class Atmo extends Node3D:
	var hour := 12.0
	var level := 0.0
	var day := 1
const Deer := preload("res://scripts/werdeer.gd")
var out := ""
var cam := Camera3D.new()
var d: Node3D
var sun := DirectionalLight3D.new()
var env := Environment.new()
var atmo := Atmo.new()

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.substr(6)
	var g := Ground.new()
	add_child(g)
	add_child(atmo)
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
	d = Deer.new()
	add_child(d)
	d.setup(g, atmo, [], func(_p): return false, Vector3.ZERO, 5)
	_light(false)
	_run()

func _light(n: bool) -> void:
	env.background_color = Color(0.05, 0.07, 0.13) if n else Color(0.60, 0.76, 0.93)
	env.ambient_light_color = Color(0.35, 0.45, 0.75) if n else Color(0.75, 0.84, 1.0)
	env.ambient_light_energy = 0.35 if n else 0.55
	sun.light_color = Color(0.6, 0.72, 1.0) if n else Color(1.0, 0.95, 0.85)
	sun.light_energy = 0.55 if n else 1.25

func _shot(nm: String, ang: float, dist: float, y: float, look_y: float, st: int, secs: float, spd := 0.0) -> void:
	var n := int(secs * 60)
	for i in n:
		d.set_process(false)
		d.t += 1.0 / 60
		d.state_t += 1.0 / 60
		d.state = st
		d.visible = true
		d.h_dist = 5.0
		d.rotation.y = 0.0
		d.position = Vector3.ZERO
		d._animate(1.0 / 60, spd)
	cam.position = Vector3(sin(ang) * dist, y, -cos(ang) * dist)
	cam.look_at(Vector3(0, look_y, 0))
	for i in 4: await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out + "/" + nm + ".png")

func _run() -> void:
	for i in 10: await RenderingServer.frame_post_draw
	d.look_t = 99.0
	d.blink_t = 99.0
	await _shot("d1", 0.6, 4.0, 1.5, 0.9, Deer.PROWL, 1.0)
	d.blink_t = 99.0
	await _shot("d2", PI / 2, 4.0, 1.1, 0.9, Deer.WANDER, 1.0, 1.1)
	d.blink_t = 99.0
	await _shot("d3", 0.25, 2.0, 1.45, 1.3, Deer.PROWL, 1.0)
	await _shot("d4", 1.9, 4.0, 1.3, 0.8, Deer.GRAZE, 3.0)
	_light(true)
	d.night = true
	d.up_k = 1.0
	d.horn_k = 1.0
	d.twitch_t = 99.0
	d.blink_t = 99.0
	await _shot("n1", 0.5, 7.0, 1.8, 1.8, Deer.PROWL, 1.0)
	d.blink_t = 99.0
	await _shot("n2", PI / 2, 7.0, 1.6, 1.8, Deer.CHASE_S, 1.1, 6.1)
	d.blink_t = 99.0
	await _shot("n3", 0.25, 2.6, 2.6, 2.45, Deer.CHASE_S, 1.0)
	d.blink_t = 99.0
	await _shot("n4", 0.0, 6.0, 1.2, 1.8, Deer.ATTACK, 1.0)
	d.blink_t = 99.0
	await _shot("n5", 1.1, 1.9, 3.0, 2.75, Deer.PROWL, 1.0)
	get_tree().quit()
