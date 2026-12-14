extends Node
## Сетевая проверка жестов (14.12.2026). Хост: INTRO_SKIP=1 … -- --host --autostart=2 --seed=5 --emotenet=ПАПКА
## Гость: -- --join=127.0.0.1:24680 --emotenet=ПАПКА. Гость делает все жесты (+ мусор и спам), хост снимает куклу гостя.
var main: Node3D
var dir := ""
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout

func _ready() -> void:
	while main.hero == null or main.hero.in_scene or get_tree().root.has_node("LoadScreen") or main.netgame == null or main.netgame.puppets.is_empty():
		await wait(0.5)
	await wait(5.0)
	DirAccess.make_dir_recursive_absolute(dir)
	if Net.is_host:
		await _host()
	else:
		await _guest()

func _guest() -> void:
	var H: CharacterBody3D = main.hero
	var f: CharacterBody3D = main.netgame.puppets.values()[0]
	print("GUEST до друга ", snappedf(f.global_position.distance_to(H.global_position), 0.01), " м")
	H.cam_yaw = atan2(-(f.global_position.x - H.global_position.x), -(f.global_position.z - H.global_position.z))
	await wait(1.0)
	for id: String in H.Emote.IDS:
		print("GUEST жест ", id, ": ", H.start_emote(id), " (друг в цели: ", H.emote_with != null, ")")
		await wait(4.0 if id != "dance" else 3.0)
		if id == "dance":
			H.stop_emote()
			await wait(1.0)
	# мусор и спам: хост должен всё это отбросить
	Net.send_event("emote", ["rm -rf", 0])
	Net.send_event("emote", [42, 0])
	Net.send_event("emote", ["wave"])
	Net.send_event("emote", "wave")
	Net.send_event("emote", ["wave", "x"])
	await wait(1.0)
	for i in 10:
		Net.send_event("emote", ["clap", 0])
	await wait(3.0)
	print("GUEST готово")
	get_tree().quit()

func _host() -> void:
	var ng: Node = main.netgame
	var p: CharacterBody3D = ng.puppets.values()[0]
	var H: CharacterBody3D = main.hero
	var cam := Camera3D.new()
	cam.fov = 45
	main.add_child(cam)
	H.set_first_person(true)
	var shot := {}
	var seen := []
	var last := ""
	var ok_before := 0
	var t := 0.0
	var stage_ok := -1
	while t < 60.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		if not is_instance_valid(p):
			break
		if p.emote != last:
			last = p.emote
			if last != "":
				seen.append(last)
				print("HOST кукла гостя начала жест: ", last, (" с целью " + str(p.emote_with.nick if p.emote_with else "воздух") if last == "hug" else ""))
			else:
				print("HOST кукла гостя закончила жест")
		if p.emote != "" and p.emote != "hug" or (p.emote == "hug" and p.emote_t > 1.8):
			if not shot.has(p.emote) and p.emote_t > 1.0:
				shot[p.emote] = true
				var b := Basis(Vector3.UP, p.model.global_rotation.y + PI * 0.8)
				cam.global_position = p.global_position + Vector3(0, 1.0, 0) + b * Vector3(0, 0.15, 2.6)
				cam.look_at(p.global_position + Vector3(0, 0.7, 0))
				cam.current = true
				H.camera.current = false
				for k in 3:
					await get_tree().process_frame
				await RenderingServer.frame_post_draw
				main.get_viewport().get_texture().get_image().save_png(dir + "/net_" + p.emote + ".png")
				H.camera.current = true
				cam.current = false
		if t > 30.0 and ng.emote_ok != stage_ok:
			stage_ok = ng.emote_ok
	print("HOST жесты кукла показала: ", seen)
	print("HOST принято жестов всего: ", ng.emote_ok, " (ожидаем 6 + 1 из 10 подряд = 7, мусор не считается)")
	get_tree().quit()
