extends Node
## Сетевая проверка капканов. Хост: INTRO_SKIP=1 Godot --path . -- --host --autostart=2 --seed=5 --nocold --hour=12 --trapnet=ПАПКА
## Гость: INTRO_SKIP=1 Godot --path . -- --join=127.0.0.1:24680 --nocold --trapnet=ПАПКА
## Гость идёт на капкан и попадает (решает хост), хост подходит и разжимает (держит E). Кадры: ПАПКА/host (кукла гостя) и ПАПКА/guest (сам гость).
var main: Node3D
var dir := ""
var cam: Camera3D
var _ready_g := false
var _go := false
var _snapped := false
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout
func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
func key(k: Key, on: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = on
	Input.parse_input_event(e)

func L(a: Variant, b: Variant = "", c: Variant = "", d: Variant = "", e: Variant = "", f2: Variant = "", g: Variant = "", h: Variant = "") -> void:
	var msg := str(a) + str(b) + str(c) + str(d) + str(e) + str(f2) + str(g) + str(h)
	print(msg)
	var f := FileAccess.open(dir + "/log.txt", FileAccess.READ_WRITE if FileAccess.file_exists(dir + "/log.txt") else FileAccess.WRITE)
	f.seek_end()
	f.store_line(msg)
	f.close()

func shot(nm: String, v: CharacterBody3D, view: String) -> void:
	var H: CharacterBody3D = main.hero
	H.visible = true
	var b := Basis(Vector3.UP, v.trap_body_yaw if v.trap_id >= 0 else v.model.rotation.y)
	var base := v.global_position
	var c: Vector3 = v.trap_ctr if v.trap_id >= 0 else base
	match view:
		"front":
			cam.global_position = base + b * Vector3(0, 1.25, -2.6)
			cam.look_at(base + Vector3(0, 0.35, 0))
		"side":
			cam.global_position = base + b * Vector3(v.trap_side * 2.5, 1.2, 0)
			cam.look_at(base + Vector3(0, 0.35, 0))
		"side_o":
			cam.global_position = base + b * Vector3(-v.trap_side * 2.5, 1.2, 0)
			cam.look_at(base + Vector3(0, 0.35, 0))
		"close":
			cam.global_position = c + b * Vector3(v.trap_side * 0.45, 0.13, -1.5)
			cam.look_at(c + Vector3(0, 0.1, 0))
	var gy: float = main.terrain.height_at(cam.global_position.x, cam.global_position.z)
	cam.global_position.y = maxf(cam.global_position.y, gy + (0.15 if view == "close" else 1.2))
	cam.look_at(c + Vector3(0, 0.1, 0) if view == "close" else base + Vector3(0, 0.35, 0))
	if view == "fp":
		H.set_first_person(true)
	else:
		cam.current = true
	await frames(3)
	await RenderingServer.frame_post_draw
	main.place_title.visible = false
	main.get_viewport().get_texture().get_image().save_png(dir + "/" + nm + ".png")
	if view == "fp":
		H.set_first_person(false)
	cam.current = false
	H.camera.current = true

func _ready() -> void:
	while main.hero == null or main.hero.in_scene or get_tree().root.has_node("LoadScreen") or main.netgame == null or main.netgame.puppets.is_empty():
		await wait(0.5)
	dir += "/host" if Net.is_host else "/guest"
	DirAccess.make_dir_recursive_absolute(dir)
	Net.event_in.connect(func(_from: int, kind: String, _d: Variant) -> void:
		if kind == "tn_ready":
			_ready_g = true
		elif kind == "tn_go":
			_go = true)
	cam = Camera3D.new()
	cam.fov = 50
	main.add_child(cam)
	var H: CharacterBody3D = main.hero
	H.controls_enabled = true
	main.survival.selected = 3
	main.brazier.drop_at(H)
	H.set_first_person(false)
	await wait(3.0)
	main.locations.load_now(1)
	main.locations.advance(1)
	await wait(2.0)
	var tw := 0.0
	while (H.in_scene or main.intro_on) and tw < 60.0:
		await wait(0.5)
		tw += 0.5
	await wait(1.5)
	H.visible = true
	H.controls_enabled = true
	var T: Node3D = main.traps
	# один и тот же капкан у обоих: первый по номеру среди ровных открытых
	var ids: Array = T.by_id.keys()
	ids.sort()
	var tr: Variant = null
	for id in ids:
		var q: Variant = T.by_id[id]
		if q.why == "земля" and not q.tree and q.nrm.y > 0.97 and main.terrain.location_at(q.x, q.z) == 1 and main.terrain.solids_near(q.x, q.z, 14.0).size() >= 3 and main.terrain.solids_near(q.x, q.z, 5.0).is_empty():
			tr = q
			break
	if tr == null:
		for id in ids:
			var q2: Variant = T.by_id[id]
			if q2.why == "земля" and not q2.tree and main.terrain.location_at(q2.x, q2.z) == 1 and absf(q2.x) < 1500.0 and main.terrain.solids_near(q2.x, q2.z, 2.5).is_empty():
				tr = q2
				break
	L("TRAPNET ", "хост" if Net.is_host else "гость", " капканов ", T.traps.size(), "; цель ", tr.x, ",", tr.z)
	var p := Vector3(tr.x, tr.y, tr.z)
	main.locations.load_around(p, 70.0)
	for i in 60:
		if main.terrain.ready_at(p.x, p.z):
			break
		await wait(0.1)
	if Net.is_host:
		H.global_position = Vector3(p.x - 3.0, tr.y + 0.4, p.z + 3.5)       # хост ждёт в стороне
		H.velocity = Vector3.ZERO
		while not _ready_g:
			await wait(0.5)
		await wait(2.0)
		Net.send_event("tn_go", 1)
		await _host(tr)
	else:
		H.global_position = Vector3(p.x - 0.17, tr.y + 0.4, p.z + 3.0)
		H.velocity = Vector3.ZERO
		H.model.rotation.y = 0.0
		H.cam_yaw = 0.0
		await wait(1.0)
		Net.send_event("tn_ready", 1)
		while not _go:
			await wait(0.3)
		await _guest(tr)
	L("TRAPNET готово")
	get_tree().quit()

func _guest(tr: Variant) -> void:
	var H: CharacterBody3D = main.hero
	H.auto_yaw = 0.0
	H.auto_walk = true
	var t := 0.0
	L("GUEST старт ", H.global_position, " in_scene ", H.in_scene, " pace ", H.pace, str(" ctrl ", H.controls_enabled, " капкан ", Vector3(tr.x, tr.y, tr.z)))
	var dbg := true
	while H.trap_id < 0 and t < 10.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		if dbg and t > 2.0:
			dbg = false
			L("GUEST через 2 с ", H.global_position, " vel ", H.velocity, " floor ", H.is_on_floor(), str(" stun ", H.stun_t, " limp ", H.limp()))
	H.auto_walk = false
	H.auto_yaw = INF
	L("GUEST попал в капкан: ", H.trap_id >= 0, " (через ", snappedf(t, 0.1), " с), hp=", H.hp, " цель шла по x=", H.global_position.x)
	await wait(0.4)
	L("GUEST hp через 0.4 с после щелчка: ", H.hp, " (ждём 95)")
	await shot("g_zazhat_side", H, "side")
	await shot("g_zazhat_front", H, "front")
	await shot("g_zazhat_close", H, "close")
	await shot("g_zazhat_fp", H, "fp")
	# ждём друга; кадры на 50% и после
	var done := {}
	t = 0.0
	var t_first := -1.0
	var hk_log := 0.0
	while H.trap_id >= 0 and t < 25.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		if H.help_k > 0.01 and t_first < 0.0:
			t_first = t
		if t_first >= 0.0 and t - hk_log > 0.5:
			hk_log = t
			L("GUEST help_k=", snappedf(H.help_k, 0.01), " через ", snappedf(t - t_first, 0.1), " с от начала")
		for th in [0.5, 0.9]:
			if H.help_k >= th and not done.has(th):
				done[th] = true
				await shot("g_drug_%02d_side" % int(th * 100), H, "side_o")
	L("GUEST освобождён: ", H.trap_id < 0, " help_k=", snappedf(H.help_k, 0.01), " капкан открыт у меня: ", tr.open)
	await wait(2.0)
	await shot("g_posle_close", H, "close")
	await wait(3.0)

func _host(tr: Variant) -> void:
	var H: CharacterBody3D = main.hero
	var G: CharacterBody3D = main.netgame.puppets.values()[0]
	var t := 0.0
	while G.trap_id < 0 and t < 14.0:
		await get_tree().process_frame
		t += get_process_delta_time()
	L("HOST кукла гостя зажата: ", G.trap_id >= 0, " (через ", snappedf(t, 0.1), " с), капкан сработал у хоста: ", tr.sprung)
	await wait(0.5)
	await shot("h_zazhat_side", G, "side")
	await shot("h_zazhat_front", G, "front")
	await shot("h_zazhat_close", G, "close")
	await wait(2.5)
	await shot("h_dergaetsya_side", G, "side")
	# подходим и держим E
	var sp: Vector3 = G.trap_ctr + Basis(Vector3.UP, G.trap_body_yaw) * Vector3(G.trap_side * 0.75, 0, 0)
	H.global_position = Vector3(sp.x, G.global_position.y + 0.2, sp.z)
	H.cam_yaw = atan2(-(G.global_position.x - sp.x), -(G.global_position.z - sp.z))
	H.velocity = Vector3.ZERO
	await wait(0.6)
	key(KEY_E, true)
	var done := {}
	t = 0.0
	while G.trap_id >= 0 and t < 12.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		for th in [0.01, 0.5, 0.9]:
			if G.help_k >= th and not done.has(th):
				done[th] = true
				await shot("h_drug_%02d_side" % int(th * 100), G, "side_o")
				if th == 0.5:
					await shot("h_drug_50_close", G, "close")
					await shot("h_drug_50_fp", H, "fp")
	key(KEY_E, false)
	L("HOST помог: кукла свободна=", G.trap_id < 0, " капкан открыт=", tr.open, " моя помощь шла ", snappedf(t, 0.1), " с")
	await wait(1.5)
	await shot("h_posle_close", G, "close")
	await wait(3.0)
