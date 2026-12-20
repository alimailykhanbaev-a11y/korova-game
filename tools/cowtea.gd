extends Node
## Корова на вершине пьёт чай: Godot --path . -- --cowtea=.shots/cow --seed=5
## Кадры 1600×900 без интерфейса: сбоку, спереди, 3/4 — в покое (sip 0) и с чашкой у рта (sip 1); в лог — где копыто, чашка, рот, ноги.
## CT=sip — только числа (без кадров).
var main: Node3D
var dir := ""
var cam: Camera3D
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout
func _hide_ui(n: Node) -> void:
	for c in n.get_children():
		if c is CanvasLayer:
			c.visible = false
		_hide_ui(c)
func snap(n: String) -> void:
	main.survival.warmth = main.survival.WARMTH_MAX
	cam.current = true
	_hide_ui(main)
	await wait(0.2)
	RenderingServer.force_draw()
	get_viewport().get_texture().get_image().save_png(dir + "/" + n + ".png")
	print("кадр ", n)
func _ready() -> void:
	await wait(1.0)
	DirAccess.make_dir_recursive_absolute(dir)
	get_window().size = Vector2i(1600, 900)
	var T: Node3D = main.terrain
	main.atmo.auto_weather = false
	main.atmo.hour = 13.0
	main.atmo.time_running = false
	main.atmo.set_weather(0, true)
	var sm: Vector2 = T.SUMMIT
	main._jump(Vector2(sm.x, sm.y + 30.0))
	main.hero.controls_enabled = false
	var S: Node3D = null
	for i in 200:
		for c in main.get_children():
			if c.has_method("_build_cow"):
				S = c
		if S != null:
			break
		await wait(0.1)
	if S == null:
		print("нет вершины")
		get_tree().quit()
		return
	main.hero.visible = false
	main.hero.global_position = S.base + Vector3(12, 1, 14)
	cam = Camera3D.new()
	cam.fov = 40.0
	add_child(cam)
	await wait(2.0)
	var tz: float = S.TABLE_Z
	var c0: Vector3 = S.base + Vector3(0, S.DECK_Y + 1.45, tz - 0.9)    # грудь коровы
	for sp in [0.0, 1.0]:
		S.pose["SipForce"] = sp
		await wait(0.3)
		_report(S, sp)
		if OS.get_environment("CT") == "sip":
			continue
		var tag := "sip%d" % int(sp)
		for v in [["side", Vector3(-3.6, 0.2, 0.3), Vector3.ZERO], ["front", Vector3(0.0, 0.6, 3.8), Vector3.ZERO], ["q34", Vector3(-2.4, 0.5, 2.6), Vector3.ZERO],
				["mouth", Vector3(-1.4, 0.9, 1.2), Vector3(0, 0.75, 0.6)], ["legs", Vector3(-1.9, -0.9, 1.0), Vector3(0, -0.9, 0.5)]]:
			cam.global_position = c0 + v[1]
			cam.look_at(c0 + v[2])
			await snap("%s_%s" % [tag, v[0]])
	S.pose["SipForce"] = -1.0
	get_tree().quit()

func _bone(S: Node3D, n: String) -> Transform3D:
	return S.cow_skel.global_transform * S.cow_skel.get_bone_global_pose(S.cow_skel.find_bone(n))

func _report(S: Node3D, sp: float) -> void:
	var b: Vector3 = S.base
	var r := func(v: Vector3) -> String: return str((v - b).snapped(Vector3.ONE * 0.01))
	print("--- sip ", sp, " (коорд. от избушки; стол: верх y=", S.DECK_Y + S.TABLE_Y + 0.045, " z ", S.TABLE_Z - 0.55, "..", S.TABLE_Z + 0.55, "; лавка: верх y=", S.DECK_Y + 0.6, " z ", S.TABLE_Z - 1.45, "..", S.TABLE_Z - 0.75, ")")
	for n in ["FrontUpperLeg.R", "FrontLowerLeg.R", "FF.R", "FrontUpperLeg.L", "FrontLowerLeg.L", "FF.L", "BackUpperLeg.L", "BackLowerLeg.L", "FFB.L", "BackLowerLeg.R", "Head", "Tail1"]:
		var g := _bone(S, n)
		print("  ", n, " o=", r.call(g.origin), " y=", g.basis.y.normalized().snapped(Vector3.ONE * 0.01))
	print("  cup=", r.call(S.cup.global_position))
