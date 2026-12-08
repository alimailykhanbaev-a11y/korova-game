extends Node
## Проверка сценки Царства льда (scripts/ice_scene.gd) без перехода:
## Godot --path . -- --icescenetest=папка_снимков --shot=movie --seed=5 --pos=0,-300 [--skiptest]
var main: Node3D
var dir := ""
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout
func snap(n: String) -> void:
	RenderingServer.force_draw()
	get_viewport().get_texture().get_image().save_png(dir + "/" + n + ".png")
func key(k: Key) -> void:
	for on in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = k
		e.keycode = k
		e.pressed = on
		Input.parse_input_event(e)
func _at(sc: Node, tt: float) -> void:
	while is_instance_valid(sc) and sc.t < tt:
		await get_tree().process_frame

func _ready() -> void:
	await wait(3.0)
	var H: CharacterBody3D = main.hero
	var T: Node3D = main.terrain
	var ice_passes := []
	for i in T.tunnels.size():
		if T.tunnels[i][5] == T._king - 1:
			ice_passes.append(i)
	ice_passes.sort_custom(func(a: int, b: int) -> bool: return T.tunnels[a][0] < T.tunnels[b][0])
	if "--denonly" in OS.get_cmdline_user_args():
		# расстояния до логова (в чанках) для всех проходов: Godot ... -- --icescenetest=папка --denonly --seed=5 --pos=0,-300
		var IK := preload("res://scripts/icekingdom.gd")
		var row := "ЗЕРНО %d:" % T.world_seed
		for i in ice_passes:
			var d: Array = IK.den_spot(T, i, main.locations.kingdom._p)
			var e: Vector2 = IK.pass_exit(T, i)
			row += " [х%d: %s]" % [int(T.tunnels[i][0]), snappedf(d[0].distance_to(e) / IK.CHUNK_M, 0.1) if d.size() == 2 else "нет"]
		print(row)
		get_tree().quit()
		return
	H.controls_enabled = false
	DirAccess.make_dir_recursive_absolute(dir)
	var sk := "--skiptest" in OS.get_cmdline_user_args()
	var sc := preload("res://scripts/ice_scene.gd").new()
	main.add_child(sc)
	var fin := [false]
	sc.done.connect(func() -> void: fin[0] = true)
	var d := Vector3(0, 0, -1)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pass="):
			sc.pass_n = ice_passes[int(a.substr(7))]      # 0 — крайний западный … 5 — средний … 10 — крайний восточный
	sc.play(main, main.alive(), d)
	print("сценка началась, героев ", sc.actors.size(), " шин ", AudioServer.bus_count)
	if sk:
		await wait(7.0)
		snap("ice_skip_before")
		key(KEY_SPACE)
		await wait(0.5)
		print("пропущено: готово ", fin[0], " управление ", H.controls_enabled, " видно ", H.visible, " камера ", H.camera.current, " слои ", H.collision_layer, " в сценке ", H.in_scene, " hush ", Ambience.hush, " шин ", AudioServer.bus_count)
		snap("ice_skip_after")
		get_tree().quit()
		return
	await wait(1.5)
	snap("v6_1_joy_a")
	await wait(1.5)
	snap("v6_1_joy_b")
	await _at(sc, sc.JOY_S)
	snap("v6_2_cave_first")
	await _at(sc, sc.JOY_S + 1.6)
	snap("v6_2_cave_mid")
	if "--sidetest" in OS.get_cmdline_user_args():
		sc.set_process(false)
		var fw := Vector3(sin(sc.den_yaw), 0, cos(sc.den_yaw))
		var rt := Vector3(fw.z, 0, -fw.x)
		sc.cam.global_position = sc.den_at + rt * 38.0 + fw * 12.0 + Vector3(0, 7.0, 0)
		sc.cam.look_at(sc.den_at + Vector3(0, 3.5, -3.0) , Vector3.UP)
		sc.cam.fov = 55.0
		await wait(0.5)
		snap("v6_2_cave_side")
		sc.cam.global_position = sc.den_at + fw * 34.0 + rt * 20.0 + Vector3(0, 30.0, 0)
		sc.cam.look_at(sc.den_at + Vector3(0, 2.0, -4.0), Vector3.UP)
		await wait(0.5)
		snap("v6_2_cave_top")
		get_tree().quit()
		return
	await _at(sc, sc.WIDE_S - 0.3)
	snap("v6_2_cave_last")
	await _at(sc, sc.WIDE_S)
	snap("v6_3_eyes_first")
	await _at(sc, sc.OPEN_S + 1.0)
	snap("v6_3_eyes_opening")
	await _at(sc, sc.GROWL_S + 0.2)
	snap("v6_3_eyes_open")
	await _at(sc, sc.FADE_S + 0.3)
	snap("v6_4_fade")
	var t0 := Time.get_ticks_msec()
	while not fin[0] and Time.get_ticks_msec() - t0 < 5000:
		await wait(0.1)
	print("сценка кончилась: ", fin[0], " управление ", H.controls_enabled, " видно ", H.visible, " камера ", H.camera.current, " в сценке ", H.in_scene, " hush ", Ambience.hush, " шин ", AudioServer.bus_count)
	get_tree().quit()
