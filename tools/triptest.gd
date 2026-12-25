extends Node
## Проверка журнала похода (trip_log.gd). Всё с --savefile=путь, --seed=5 --nocold --hour=12.
## Одна игра: --bot --triptest=ПАПКА (прошли, бот погиб, сохранились), потом тот же запуск с --continue --case=cont.
## По сети: хост --host --autostart=2, гость --join=127.0.0.1:ПОРТ, обоим --triptest=ПАПКА --case=late|first|lost
##   late — гость лежит без сознания, хост гибнет первым; first — гость гибнет раньше; lost — хост пропал до итога.
var main: Node3D
var dir := ""

func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout

func say(s: String) -> void:
	print("[поход ", ("хост" if Net.is_host else "гость") if Net.active else "один", " ", "%.1f" % (Time.get_ticks_msec() / 1000.0), "] ", s)

func snap(n: String) -> void:
	RenderingServer.force_draw()
	get_viewport().get_texture().get_image().save_jpg(dir + "/" + n + ".jpg", 0.85)

func walk(h: CharacterBody3D, yaw: float, s: float) -> void:
	h.auto_yaw = yaw
	h.auto_walk = true
	await wait(s)
	h.auto_walk = false

func die(h: CharacterBody3D) -> void:
	h.take_hit(500.0, Vector3.ZERO)
	h.down_left = 0.05

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var case := "save"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--case="):
			case = a.substr(7)
	while main.hero == null or main.hero.in_scene or not main.hero.controls_enabled or get_tree().root.has_node("LoadScreen"):
		await wait(0.5)
	await wait(2.0)
	var H: CharacterBody3D = main.hero
	var T: Node = main.trip
	var got := [0]
	main.trip_summary.connect(func(s: Dictionary) -> void:
		got[0] = 1
		say("ИТОГ " + var_to_str(s).replace("\n", " ")))
	T.done.connect(func(s: Dictionary) -> void: say("готов, смертей %d, в черноте %.2f, с после гибели %.2f" % [s.deaths.size(), main.down_screen.black, main.down_screen.death_t / main.down_screen.death_speed]))
	if case == "save":
		var B: CharacterBody3D = get_tree().get_first_node_in_group("bot").body
		await walk(H, PI, 4.0)
		die(B)
		await wait(1.0)
		die(B)
		await wait(1.0)
		main._save()
		say("сохранено: " + JSON.stringify(main.Save.read().get("trip")))
	elif case == "cont":
		say("восстановлено: " + JSON.stringify(T.state()))
		await walk(H, PI, 2.0)
		var B: CharacterBody3D = get_tree().get_first_node_in_group("bot").body
		B.take_hit(500.0, Vector3.ZERO)      # лежит без сознания, когда гибнет герой
		die(H)
		while not main.wiped:
			await wait(0.1)
		await wait(1.7)
		snap("wipe_1_7s")
		await wait(3.0)
		say("итог отдан %d, экран загрузки %s" % [got[0], get_tree().root.has_node("LoadScreen")])
		var keep: Dictionary = T.state()
		T.restore(null)
		say("старое сохранение без журнала: " + JSON.stringify(T.state()))
		T.restore({"time": "x", "players": {"a": 5}, "deaths": [7, {"nick": "я".repeat(99), "alt": 1e30, "cause": 5}]})
		say("мусор: " + JSON.stringify(T.state()))
		T.restore(keep)
	elif case == "ui":
		# одна игра с ботом до конца: надпись, оба листа, настоящий щелчок по «Новая гора»; --tomenu — «В меню»
		var B: CharacterBody3D = get_tree().get_first_node_in_group("bot").body
		await walk(H, PI, 4.0)
		B.take_hit(500.0, Vector3.ZERO)
		die(H)
		await _follow("ui", "--tomenu" in OS.get_cmdline_user_args())
		return
	elif case == "netui":
		# по сети до новой горы: хост щёлкает «Новая гора», гость ждёт
		await walk(H, PI if Net.is_host else PI * 0.8, 3.0)
		await wait(1.0 if Net.is_host else 4.0)
		die(H)
		await _follow("net_" + ("host" if Net.is_host else "guest"), false)
		return
	else:
		await walk(H, PI if Net.is_host else PI * 0.8, 3.0)
		if Net.is_host:
			if case == "first":
				await wait(6.0)
				die(H)
			else:
				await wait(2.0)
				if case == "lost":
					T.set_physics_process(false)      # хост не успеет разослать итог
				die(H)
			while not main.wiped:
				await wait(0.1)
			if case == "lost":
				var f: CharacterBody3D = main.netgame.puppets.values()[0]
				while f.downed or not f.dead:
					await get_tree().create_timer(0.1).timeout
				await get_tree().create_timer(0.8).timeout
				say("выхожу без итога")
				get_tree().quit()
				return
			await wait(3.0 if got[0] == 0 else 1.0)
			while got[0] == 0:
				await wait(0.2)
			await wait(0.3)
		else:
			if case == "lost":
				var tree := get_tree()
				T.done.connect(func(s: Dictionary) -> void:
					say("свой журнал: " + var_to_str(s).replace("\n", " "))
					tree.create_timer(3.0).timeout.connect(tree.quit))
			if case == "first":
				die(H)
			else:
				H.take_hit(500.0, Vector3.ZERO)      # без сознания: ждёт помощи
			var t := 0.0
			while (T.result.is_empty() if case == "lost" else got[0] == 0) and t < 30.0:
				await wait(0.1)
				t += 0.1
			await wait(1.0)
	get_tree().quit()

func _click(b: Button) -> void:
	var at: Vector2 = b.get_global_transform_with_canvas() * (b.size * 0.5)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = get_viewport().get_screen_transform() * at
		e.global_position = e.position
		Input.parse_input_event(e)
		await wait(0.05)

## Идём по экранам до новой горы; дальше сцена меняется, поэтому конец считает таймер под корнем.
func _follow(n: String, to_menu: bool) -> void:
	while not main.wiped:
		await wait(0.02)
	var t0 := Time.get_ticks_msec()
	await wait(1.7)
	snap(n + "_0_all_dead")
	while main.trip_ui == null:
		await wait(0.02)
	say("итоги открылись через %.2f с, мышь видна %s" % [(Time.get_ticks_msec() - t0) / 1000.0, Input.mouse_mode == Input.MOUSE_MODE_VISIBLE])
	var ui: Node = main.trip_ui
	var f0 := Engine.get_frames_drawn()
	await wait(2.6)
	say("кадров в секунду на итогах: %.0f" % ((Engine.get_frames_drawn() - f0) / 2.6))
	snap(n + "_1_totals")
	await _click(ui.next_btn)
	await wait(0.3)
	say("лист после «Дальше»: %d" % ui.page)
	while not ui.finished():
		await wait(0.1)
	await wait(0.3)
	snap(n + "_2_mountain")
	say("кнопка «Новая гора» %s, «В меню» %s, пауза закрыта %s" % [ui.again_btn.visible, ui.menu_btn.visible, not main.pause.can_open()])
	var tree := get_tree()
	var old: int = main.terrain.world_seed
	var me := "гость" if Net.active and not Net.is_host else "хост/один"
	var scene := tree.current_scene
	var watch := Timer.new()
	watch.wait_time = 0.5
	watch.autostart = true
	var left := [120]
	watch.timeout.connect(func() -> void:
		left[0] -= 1
		var s := tree.current_scene
		var ready_: bool = s != null and not is_same(s, scene) and (to_menu or (s.get("hero") != null and not tree.root.has_node("LoadScreen")))
		if ready_ and Net.active and Net.is_host and not Net.others().is_empty() and left[0] > 0:
			return          # хост ждёт, пока гость догрузится и выйдет сам
		if ready_ or left[0] <= 0:
			print("[поход ", me, "] ", "НОВАЯ СЦЕНА " + s.scene_file_path + (" зерно %d, было %d" % [s.terrain.world_seed, old] if not to_menu else "") if ready_ else "НЕ ДОЖДАЛСЯ")
			tree.quit())
	tree.root.add_child(watch)
	if to_menu:
		await _click(ui.menu_btn)
	elif not Net.active or Net.is_host:
		await wait(2.0)
		await _click(ui.again_btn)
