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
	elif case == "film":
		await _film()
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

# ---------- ролик для показа ----------
## Godot --path . --resolution 1280x720 --write-movie ФАЙЛ.avi --fixed-fps 30 -- --triptest=ПАПКА --case=film --seed=1951311 --nocold --hour=12 --savefile=ФАЙЛ
## Герой проходит две стены, на Крутых скалах его добивает козёл; дальше всё показывает сама игра. Прежние смерти двух ботов — для примера.
func mark(n: String) -> void:
	print("[ролик] ", n, " кадр ", Engine.get_frames_drawn())

func _until(f: Callable, s: float) -> bool:
	var t := 0.0
	while t < s:
		if f.call():
			return true
		await wait(0.1)
		t += 0.1
	return false

func _cross(w: int, k: int) -> void:
	var H: CharacterBody3D = main.hero
	var t: Array = main.terrain.tunnels[w * main.terrain.PASS_COUNT + k]
	var q: Vector3 = t[1] - t[2] * 12.0
	main.locations.load_around(q, 200.0)
	H.global_position = Vector3(q.x, main.terrain.height_at(q.x, q.z) + 0.4, q.z)
	H.velocity = Vector3.ZERO
	H.auto_yaw = atan2(-t[2].x, -t[2].z)
	H.auto_walk = true
	H.auto_run = true
	mark("стена %d: %s" % [w, await _until(func() -> bool: return main.level > w, 25.0)])
	H.auto_walk = false
	H.auto_run = false
	await _until(func() -> bool: return not main.crossing and not H.in_scene, 40.0)

func _film() -> void:
	var H: CharacterBody3D = main.hero
	var tr: Node3D = main.terrain
	load("res://scripts/settings.gd").show_fps = false
	await _cross(0, 5)
	await _cross(1, 4)
	await wait(1.5)
	# ровная площадка у лагеря, козёл — в 14 м перед героем
	var base: Vector3 = main.camp.spot(0)
	var spot := base
	var dir_ := Vector3(0, 0, -1)
	var best := -1.0
	for i in 600:
		var a := i * 0.7
		var p := base + Vector3(cos(a), 0, sin(a)) * (8.0 + i * 0.1)
		var d := Vector3(cos(i * 1.3), 0, sin(i * 1.3))
		var low := 1.0
		for j in range(-3, 11):
			var q := p + d * (j * 2.2)
			if tr.in_wall(q.x, q.z, 7.0) or tr.location_at(q.x, q.z) != main.level or tr.near_crevasse(q.x, q.z, 3.0):
				low = -1.0
				break
			low = minf(low, tr.normal_at(q.x, q.z).y - (0.0 if tr.solids_near(q.x, q.z, 1.6).is_empty() else 0.5) - maxf(0.0, absf(tr.height_at(q.x, q.z) - tr.height_at(p.x, p.z)) - 1.4) * 0.4)
		if low > best:
			best = low
			spot = p
			dir_ = d
	H.global_position = Vector3(spot.x, tr.height_at(spot.x, spot.z) + 0.2, spot.z)
	H.velocity = Vector3.ZERO
	H.set_first_person(false)
	H.cam_yaw = atan2(-dir_.x, -dir_.z)
	# двое друзей (боты) погибли раньше
	main.add_bot(1.0)
	main.add_bot(-1.0)
	await wait(0.5)
	var looks := [{"skin_color": Color("6fae3f"), "jacket_kind": 1, "eyes_kind": 3, "mouth_kind": 2, "hat_kind": 5}, {"skin_color": Color("e2574c"), "jacket_kind": 2, "eyes_kind": 5, "mouth_kind": 4, "hat_kind": 4}, {"skin_color": Color("e48bb8"), "jacket_kind": 3, "eyes_kind": 1, "mouth_kind": 6, "hat_kind": 7}]
	var n := 0
	for b in get_tree().get_nodes_in_group("bot"):
		var back := base - dir_ * 45.0 + Vector3(n * 4.0, 0, 0)
		b.body.global_position = Vector3(back.x, tr.height_at(back.x, back.z) + 0.3, back.z)
		main.trip._player(b.body)
		n += 1
	var T: Node = main.trip
	var who := []
	for b in get_tree().get_nodes_in_group("bot"):
		who.append(T.nick_of(b.body))
	for d in [[0, 212.0, 0, "олень"], [1, 455.0, 1, "капкан"], [0, 610.0, 1, "сорвался"]]:
		T.deaths.append({"pid": T.players[who[d[0]]].id, "nick": who[d[0]], "alt": d[1], "zone": d[2], "cause": d[3], "n": T.deaths.size() + 1})
	for b in get_tree().get_nodes_in_group("bot"):
		die(b.body)
	await wait(1.5)
	T.done.connect(func(sum: Dictionary) -> void:       # боты одинаковые — для ролика даём им разные лица
		var i := 0
		for p: Dictionary in sum.players:
			if p.id < 0:
				p.look = looks[i % looks.size()]
				p.jacket = [Color("e8862e"), Color("3e6fd1"), Color("e0b030")][i % 3]
				i += 1)
	var Goat := load("res://scripts/goat.gd")
	var g: Node3D = Goat.new()
	main.add_child(g)
	g.setup(tr, [H], Vector3(spot.x, 0, spot.z) + dir_ * 16.0, 7)
	g.hit_hero.connect(main._on_goat_hit)
	g.yaw = atan2(-dir_.x, -dir_.z)
	main.goats.append(g)
	H.hp = 9.0
	print("[ролик] перепад до козла %.1f м" % (g.position.y - H.global_position.y))
	mark("НАЧАЛО, локация %d, ровность %.2f, живых %d" % [main.level, best, main.alive().size()])
	H.auto_yaw = H.cam_yaw
	H.auto_walk = true
	await wait(1.3)
	H.auto_walk = false
	var hit := await _until(func() -> bool: return g.hit_ok, 12.0)
	mark("козёл попал: %s" % hit)
	print("[ролик] козёл: ", Goat.NAMES[g.state], ", до героя ", H.global_position - g.position)
	if not hit:
		get_tree().quit()
		return
	mark("все погибли: %s" % await _until(func() -> bool: return main.wiped, 20.0))
	while main.trip_ui == null:
		await wait(0.05)
	mark("итоги")
	while not main.trip_ui.finished():
		await wait(0.1)
	mark("гора готова")
	await wait(3.5)
	mark("КОНЕЦ")
	get_tree().quit()
