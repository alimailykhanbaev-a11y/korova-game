extends Node
## Проверка капканов: INTRO_SKIP=1 Godot --path . -- --traptest=ПАПКА --seed=5 --nocold --hour=12
## Кадры в ПАПКА (по умолчанию .shots/traps): защёлкивание, рывки, друг 0/50/90/100%, один 30/100%, выход ноги — ракурсы
## спереди / сбоку / сверху / крупно / от первого лица; вид капканов в снегу вблизи, 5 м, 12 м днём и ночью.
## --trapstat — только расчёт: сколько капканов и как часто в них попадает команда (без кадров).
var main: Node3D
var dir := ""
var cam: Camera3D
var _vic: CharacterBody3D
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout
func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
func snap(nm: String) -> void:
	main.place_title.visible = false
	await RenderingServer.frame_post_draw
	main.get_viewport().get_texture().get_image().save_png(dir + "/" + nm + ".png")
func key(k: Key, on: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = on
	Input.parse_input_event(e)

## Камера вокруг героя v (в системе капкана): view = front / side / top / close / fp
func shot(nm: String, v: CharacterBody3D, view: String) -> void:
	var H: CharacterBody3D = main.hero
	H.visible = true
	var yaw: float = v.trap_body_yaw if v.trap_id >= 0 else v.model.rotation.y
	var b := Basis(Vector3.UP, yaw)
	var c: Vector3 = v.trap_ctr if v.trap_id >= 0 else v.global_position
	var base := v.global_position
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
		"top":
			cam.global_position = base + b * Vector3(v.trap_side * 1.8, 2.2, -1.8)
			cam.look_at(base + Vector3(0, 0.3, 0))
		"close":
			cam.global_position = c + b * Vector3(v.trap_side * 0.45, 0.13, -1.5)
			cam.look_at(c + Vector3(0, 0.1, 0))
	var gy: float = main.terrain.height_at(cam.global_position.x, cam.global_position.z)
	cam.global_position.y = maxf(cam.global_position.y, gy + (0.15 if view == "close" else 1.2))
	if view == "close":
		cam.look_at(c + Vector3(0, 0.1, 0))
	elif view != "fp":
		cam.look_at(base + Vector3(0, 0.35, 0))
	if view == "fp":
		v.camera.current = true
		cam.current = false
	else:
		cam.current = true
		v.camera.current = false
		H.camera.current = false if v == H else H.camera.current
	await frames(2)
	if view == "fp":
		await frames(2)
	if nm.begins_with("snap_p") or nm == "snap_350_side":
		print("ТЕСТ-КАМЕРА ", nm, " активна=", get_viewport().get_camera_3d().get_path(), " cam=", cam.get_path(), " model.visible=", v.model.visible, " fp=", v.first_person, " pos ", cam.global_position, " hero ", v.global_position)
	await snap(nm)
	if view != "fp":
		cam.current = false
		H.camera.current = true

func put(p: Vector3) -> void:
	main.locations.load_around(p, 70.0)
	for i in 100:
		if main.terrain.ready_at(p.x, p.z):
			break
		await wait(0.1)
	main.hero.global_position = Vector3(p.x, main.terrain.height_at(p.x, p.z) + 0.3, p.z)
	main.hero.velocity = Vector3.ZERO

func _ready() -> void:
	while main.hero == null or main.hero.in_scene or get_tree().root.has_node("LoadScreen"):
		await wait(0.5)
	await wait(2.0)
	dir = dir if dir != "" else ProjectSettings.globalize_path("res://.shots/traps")
	DirAccess.make_dir_recursive_absolute(dir)
	var H: CharacterBody3D = main.hero
	H.controls_enabled = true
	main.survival.selected = 3
	main.brazier.drop_at(H)
	main.locations.load_now(1)
	main.locations.advance(1)
	await wait(1.0)
	await _calm()
	var T: Node3D = main.traps
	print("КАПКАНЫ всего: ", T.traps.size(), " по причинам: ", T.stats)
	if "--trapstat" in OS.get_cmdline_user_args():
		await _stat()
		get_tree().quit()
		return
	if "--trapleg" in OS.get_cmdline_user_args():
		H.set_physics_process(false)
		H.model.rotation.y = 0.0
		for bone in [1, 2]:
			for x in [-0.4, 0.0, 0.4]:
				for z in [-0.33, 0.0, 0.33]:
					H.skel.set_bone_pose_rotation(bone, H._rot(x, z))
					var gp: Transform3D = H.skel.global_transform * H.skel.get_bone_global_pose(bone)
					var tip: Vector3 = gp * Vector3(0, -0.3, 0)
					var d := tip - H.global_position
					print("НОГА кость ", bone, " x=", x, " z=", z, " стопа: вбок(+x) ", snappedf(d.x, 0.01), " вверх ", snappedf(d.y, 0.01), " назад(+z) ", snappedf(d.z, 0.01))
		get_tree().quit()
		return
	if "--trapfps" in OS.get_cmdline_user_args():
		await _fps()
		get_tree().quit()
		return
	cam = Camera3D.new()
	cam.fov = 50
	main.add_child(cam)
	for bn in get_tree().get_nodes_in_group("bot"):
		bn.set_physics_process(false)
		bn.body.global_position += Vector3(0, 400, 0)
		bn.body.set_physics_process(false)
	H.set_first_person(false)
	# ровный открытый капкан без цепи к дереву
	var tr: Variant = null
	for q in T.traps:
		if q.why == "земля" and not q.tree and not q.sprung and q.nrm.y > 0.985 and q.mound == 0 and main.terrain.location_at(q.x, q.z) == 1 and main.terrain.solids_near(q.x, q.z, 14.0).size() >= 3:
			tr = q
			break
	if tr == null:
		tr = T.traps[0]
	print("ТЕСТ капкан ", tr.x, ",", tr.z, " why=", tr.why)
	await put(Vector3(tr.x, 0, tr.z + 9.0))
	await wait(1.5)
	if not "--trapquick" in OS.get_cmdline_user_args():
		await _look(tr, H)
	await _scenario(tr, H)
	print("ТЕСТ готово")
	get_tree().quit()

## Вид в снегу: вблизи, 5 м, 12 м, днём и ночью с жаровней.
func _look(tr: Variant, H: CharacterBody3D) -> void:
	var T: Node3D = main.traps
	var c := Vector3(tr.x, tr.y, tr.z)
	for mnd in 3:
		var t2: Variant = T.add_test(tr.x + 3.0 + mnd * 4.0, tr.z + 14.0, mnd)
		await put(Vector3(t2.x, 0, t2.z + 3.0))
		await wait(1.0)
		for dd in [0.8, 5.0, 12.0]:
			var p := Vector3(t2.x, t2.y, t2.z)
			var cp := _cam_spot(p, dd, 0.55 + dd * 0.3)
			cam.global_position = cp
			cam.look_at(p + Vector3(0, 0.05, 0))
			cam.current = true
			H.camera.current = false
			await frames(6)
			await snap("sneg_v%d_%dm_den" % [mnd, int(dd)])
			cam.current = false
			H.camera.current = true
	# ночь с жаровней
	var A: Node3D = main.atmo
	var h0: float = A.hour
	A.hour = 23.0
	var br: Node3D = main.brazier
	var t3: Variant = T.by_id.values()[0]
	for q in T.traps:
		if q.mound == 0 and not q.sprung:
			t3 = q
			break
	await put(Vector3(t3.x, 0, t3.z + 5.0))
	br.holder = null
	br.landed(Vector3(t3.x + 1.2, t3.y, t3.z + 1.5))
	br._set_lit(true)
	await wait(2.0)
	for dd in [0.8, 3.0, 5.0]:
		var p2 := Vector3(t3.x, t3.y, t3.z)
		cam.global_position = _cam_spot(p2, dd, 0.5 + dd * 0.3)
		cam.look_at(p2 + Vector3(0, 0.05, 0))
		cam.current = true
		H.camera.current = false
		await frames(6)
		await snap("sneg_noch_%dm" % int(dd))
		cam.current = false
		H.camera.current = true
	A.hour = h0

func _scenario(tr: Variant, H: CharacterBody3D) -> void:
	var T: Node3D = main.traps
	H.set_first_person(true)
	main.atmo.hour = 12.0
	# ---- 1. защёлкивание, свой герой, замедленно ----
	var p := Vector3(tr.x, tr.y, tr.z)
	H.cam_yaw = 0.0
	H.model.rotation.y = 0.0
	H.global_position = p + Vector3(-0.17, 0.2, 0.9)
	H.velocity = Vector3.ZERO
	await wait(1.0)
	# нокаут: руки не должны задираться вверх сами по себе
	H.knock(Vector3(2.5, 3.0, 0.0), 0.5)
	await wait(0.25)
	await shot("nokaut_front", H, "front")
	await wait(2.5)
	H.global_position = p + Vector3(-0.17, 0.2, 0.9)
	H.velocity = Vector3.ZERO
	await wait(1.2)
	print("ТЕСТ-ПОЗА герой ", H.global_position, " капкан ", p, " на полу ", H.is_on_floor())
	await shot("snap_pered_dosnap", H, "side")
	print("ТЕСТ-ПОЗА камера ", cam.global_position, " mask ", cam.cull_mask, " body layers ", H.body_mi.layers, " vis ", H.body_mi.is_visible_in_tree(), " H.visible ", H.visible, " intro ", main.intro_on, " model.pos ", H.model.global_position, " scale ", H.model.scale)
	if "--trapdbg" in OS.get_cmdline_user_args():
		get_tree().quit()
	Engine.time_scale = 0.12
	T._snap_host(tr, H, 1.0)
	for tt in [0.0, 0.03, 0.06, 0.15, 0.3, 0.35, 0.5, 0.8]:
		while H.trap_age < tt:
			await get_tree().process_frame
		for vw in ["side", "front"]:
			await shot("snap_%03d_%s" % [int(tt * 1000), vw], H, vw)
		if tt in [0.06, 0.35]:
			await shot("snap_%03d_close" % int(tt * 1000), H, "close")
			await shot("snap_%03d_top" % int(tt * 1000), H, "top")
		if tt in [0.0, 0.15, 0.3, 0.5, 0.8]:
			await shot("snap_%03d_fp" % int(tt * 1000), H, "fp")
	Engine.time_scale = 1.0
	print("ТЕСТ защёлкнут: trap_id=", H.trap_id, " hp=", H.hp)
	# ---- 2. рывки: три подряд ----
	await wait(1.2)
	Engine.time_scale = 0.08
	for n in 3:
		H.trap_next = 0.0
		H._trap_cd = 0.0
		while H.trap_ph < 0.0 or H.trap_ph > 0.5:
			await get_tree().process_frame
		while H.trap_ph < 0.2:
			await get_tree().process_frame
		print("ТЕСТ-ПИК рывок %d: зазор ступня−капкан %.3f м (ждём ≤0.03), подъём капкана %.3f" % [n, H.trap_tip_y - (H.trap_ctr.y + H.trap_lift), H.trap_lift])
		await shot("yank%d_pik_side" % n, H, "side")
		await shot("yank%d_pik_front" % n, H, "front")
		await shot("yank%d_pik_close" % n, H, "close")
		if n == 0:
			await shot("yank0_pik_top", H, "top")
			await shot("yank0_pik_fp", H, "fp")
		while H.trap_ph < 0.25 and H.trap_ph >= 0.0:
			await get_tree().process_frame
		await shot("yank%d_udar_side" % n, H, "side")
		while H.trap_ph >= 0.0:
			await get_tree().process_frame
	Engine.time_scale = 1.0
	await wait(0.5)
	await shot("zazhat_pokoy_side", H, "side")
	# ---- 3. один: жмёт E ----
	for i in 7:
		H.trap_press()
		await wait(0.3)
	await shot("odin_30_side", H, "side")
	await shot("odin_30_fp", H, "fp")
	await shot("odin_30_front", H, "front")
	await shot("odin_30_close", H, "close")
	while H.help_k < 1.0:
		H.trap_press()
		await wait(0.25)
	await frames(2)
	print("ТЕСТ один: выбрался, trap_exit=", H.trap_exit)
	Engine.time_scale = 0.25
	for tt in [0.1, 0.25, 0.5]:
		while H.trap_exit < tt and H.trap_id >= 0:
			await get_tree().process_frame
		await shot("vyhod_%03d_side" % int(tt * 1000), H, "side")
	Engine.time_scale = 1.0
	await wait(1.5)
	await shot("posle_otkryt_close", H, "close")
	print("ТЕСТ после: trap_id=", H.trap_id, " капкан открыт=", tr.open)
	# ---- 4. друг разжимает (бот зажат, я держу E) ----
	var sp2 := _free_near(tr)
	var q2: Variant = T.add_test(sp2.x, sp2.y, 0)
	main.add_bot(1.0)
	await wait(1.0)
	var bot: CharacterBody3D = get_tree().get_nodes_in_group("bot")[-1].body
	bot.global_position = Vector3(q2.x - 0.17, q2.y + 0.2, q2.z)
	bot.velocity = Vector3.ZERO
	bot.model.rotation.y = 0.0
	await wait(0.7)
	T._snap_host(q2, bot, 1.0)
	await wait(1.2)
	var spb: Vector3 = bot.trap_ctr + Basis(Vector3.UP, bot.trap_body_yaw) * Vector3(bot.trap_side * 0.75, 0, 0)
	H.global_position = Vector3(spb.x, bot.global_position.y + 0.1, spb.z)
	H.cam_yaw = atan2(-(bot.global_position.x - H.global_position.x), -(bot.global_position.z - H.global_position.z))
	H.set_first_person(true)
	await wait(0.5)
	key(KEY_E, true)
	await wait(0.2)
	print("ТЕСТ друг: helping=", H.helping != null, " цель=", H.help_target != null)
	var done := {}
	var t0 := 0.0
	while bot.trap_id >= 0 and t0 < 8.0:
		await get_tree().process_frame
		t0 += get_process_delta_time()
		for th in [0.0, 0.5, 0.9]:
			if bot.help_k >= th and not done.has(th) and (th > 0.0 or true):
				done[th] = true
				await shot("drug_%02d_side" % int(th * 100), bot, "side_o")
				await shot("drug_%02d_front" % int(th * 100), bot, "front")
				await shot("drug_%02d_close" % int(th * 100), bot, "close")
				if th == 0.5:
					await shot("drug_50_top", bot, "top")
					await shot("drug_50_fp", H, "fp")
	print("ТЕСТ друг: help_k=", bot.help_k, " trap_exit=", bot.trap_exit)
	Engine.time_scale = 0.3
	for tt in [0.1, 0.3]:
		while bot.trap_exit < tt and bot.trap_id >= 0:
			await get_tree().process_frame
		await shot("drug_100_vyhod_%03d" % int(tt * 1000), bot, "side_o")
	Engine.time_scale = 1.0
	key(KEY_E, false)
	await wait(1.0)
	# отпустил раньше: ещё один капкан
	var q3: Variant = T.add_test(sp2.x + 4.0, sp2.y, 0)
	bot.global_position = Vector3(q3.x - 0.17, q3.y + 0.2, q3.z)
	bot.velocity = Vector3.ZERO
	await wait(0.6)
	T._snap_host(q3, bot, 1.0)
	await wait(1.0)
	var spb2: Vector3 = bot.trap_ctr + Basis(Vector3.UP, bot.trap_body_yaw) * Vector3(bot.trap_side * 0.75, 0, 0)
	H.global_position = Vector3(spb2.x, bot.global_position.y + 0.1, spb2.z)
	await wait(0.4)
	key(KEY_E, true)
	await wait(1.2)
	key(KEY_E, false)
	await wait(0.5)
	print("ТЕСТ отпустил раньше: help_k=", snappedf(bot.help_k, 0.01), " (откат), всё ещё зажат=", bot.trap_id >= 0)
	await shot("drug_otpustil_side", bot, "side_o")
	# освободить бота для чистоты
	bot.help_k = 1.0
	await wait(1.5)

# ---------- расчёт частоты ----------
## Модель игрока: идёт по лесу и каждые ~VISIT_S секунд выбирает приманку (рюкзак, ветки, куст с ягодами, узкий проход между соснами) в 50 м,
## идёт к ней напрямую с шумом, 8 с топчется в 1,5 м вокруг (берёт, ест) и дальше. Попал — ступня ближе TRIG_R к центру капкана.
const WALK_V := 3.4              # средняя скорость по лесу, м/с (ходьба 4,2 — с поворотами и остановками)
const TICK := 0.5
func _stat() -> void:
	var T: Node3D = main.traps
	var rect: Rect2 = main.terrain.loc_rect(1)
	var baits := []
	for q in T.traps:
		if q.bait != Vector2.INF:
			baits.append(q.bait)
	# приманки без капкана тоже есть (шанс 10–50% отсева): игроки ходят и к ним — берём все точки приманок, у которых капкана нет, в долю
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var minutes := 6.0
	var runs := 150
	for team in [1, 2, 3, 4]:
		var hits := 0
		var times := []
		for run in runs:
			var first := INF
			for pl in team:
				var p := Vector2(rng.randf_range(-1200, 1200), rng.randf_range(rect.position.y + 300, rect.end.y - 300))
				var a := rng.randf() * TAU
				var tt := 0.0
				var goal := Vector2.INF
				var dwell := 0.0
				var seek := rng.randf_range(0.0, 25.0)
				while tt < minutes * 60.0 and tt < first:
					tt += TICK
					if dwell > 0.0:
						dwell -= TICK
						p += Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.0, 0.9) * (1.0 if p.distance_to(goal) < 1.6 else 0.0)
					elif goal != Vector2.INF:
						var to := goal - p
						if to.length() < 0.6:
							dwell = 8.0
							goal = Vector2.INF
							seek = rng.randf_range(15.0, 30.0)
						else:
							a = lerp_angle(a, atan2(to.y, to.x), 0.5) + rng.randfn(0.0, 0.05)
							p += Vector2.from_angle(a) * WALK_V * TICK
					else:
						seek -= TICK
						a += rng.randfn(0.0, 0.2)
						p += Vector2.from_angle(a) * WALK_V * TICK
						if seek <= 0.0:
							var cand := []
							for b: Vector2 in baits:
								if b.distance_to(p) < 50.0:
									cand.append(b)
							seek = 6.0
							if not cand.is_empty():
								goal = cand[rng.randi() % cand.size()]
					for q in T.near_list(Vector3(p.x, 0, p.y), T.TRIG_R + 0.2):
						if Vector2(q.x, q.z).distance_to(p) < T.TRIG_R:
							first = minf(first, tt)
					if p.y < rect.position.y + 100 or p.y > rect.end.y - 100 or absf(p.x) > 1700:
						a += PI
						p += Vector2.from_angle(a) * 4.0
			if first < INF:
				hits += 1
				times.append(first / 60.0)
		var mean_t := 0.0
		for x: float in times:
			mean_t += x
		# если за 6 минут не попал никто — считаем как «в среднем реже раза в 6 мин»
		print("РАСЧЁТ команда %d: за %.0f мин попал хоть кто-то в %d%% прогонов; среднее время до первого %.1f мин (по попавшим)" % [team, minutes, hits * 100 / runs, mean_t / maxf(1.0, times.size())])
	print("РАСЧЁТ плотность: ", T.traps.size(), " на ", snappedf(rect.get_area() / 1000000.0, 0.01), " км², радиус срабатывания ", T.TRIG_R, " м; приманок с капканом ", baits.size())

## Кадры в лесу там, где капканов рядом больше всего: с капканами и без (узлы убраны, проверки выключены).
func _measure(nm: String) -> void:
	var n := 0
	var worst := 0.0
	var t0 := Time.get_ticks_usec()
	var last := t0
	while Time.get_ticks_usec() - t0 < 5000000:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		worst = maxf(worst, (now - last) / 1000.0)
		last = now
		n += 1
	print("КАДРЫ ", nm, ": ", snappedf(n / 5.0, 0.1), " в секунду, худший кадр ", snappedf(worst, 0.1), " мс")

func _fps() -> void:
	var T: Node3D = main.traps
	var H: CharacterBody3D = main.hero
	var best: Variant = null
	var bn := 0
	for q in T.traps:
		var c: int = T.near_list(Vector3(q.x, 0, q.z), 30.0).size()
		if c > bn and main.terrain.solids_near(q.x, q.z, 14.0).size() >= 3:
			bn = c
			best = q
	print("ТЕСТ-FPS место с ", bn, " капканами в 30 м: ", best.x, ",", best.z)
	await put(Vector3(best.x, 0, best.z + 3.0))
	H.set_first_person(true)
	H.cam_yaw = 0.0
	H.cam_pitch = -0.2
	await wait(3.0)
	# стоимость постройки узла капкана
	var t0 := Time.get_ticks_usec()
	var cnt := 0
	for q in T.traps:
		if q.node == null and cnt < 40:
			T._build(q)
			cnt += 1
	print("ТЕСТ-FPS постройка узла: ", snappedf((Time.get_ticks_usec() - t0) / 1000.0 / maxf(1.0, cnt), 0.01), " мс на капкан (", cnt, " шт)")
	for q in T.built.duplicate():
		T._free_node(q)
	T.set_process(false)
	T.set_physics_process(false)
	await _measure("лес БЕЗ капканов (стоя)")
	H.auto_walk = true
	await _measure("лес БЕЗ капканов (идёт)")
	H.auto_walk = false
	await put(Vector3(best.x, 0, best.z + 3.0))
	T.set_process(true)
	T.set_physics_process(true)
	await wait(2.0)
	print("ТЕСТ-FPS узлов построено: ", T.built.size())
	await _measure("лес С капканами (стоя)")
	H.auto_walk = true
	await _measure("лес С капканами (идёт)")

## После входа в локацию играет сценка входа (герой в кино-режиме): ждём, пока кончится, и возвращаем управление.
func _calm() -> void:
	var t := 0.0
	while (main.hero.in_scene or main.intro_on) and t < 60.0:
		await wait(0.5)
		t += 0.5
	await wait(1.5)
	main.hero.visible = true
	main.hero.controls_enabled = true
	main.place_title.visible = false

## Ближайшее к капкану открытое место без стволов в 5 м (для сцен с другом).
func _free_near(tr: Variant) -> Vector2:
	var best := Vector2(tr.x + 3.0, tr.z + 2.0)
	var bd := INF
	for i in 400:
		var a := i * 2.399
		var r := 3.0 + i * 0.08
		var p := Vector2(tr.x, tr.z) + Vector2.from_angle(a) * r
		if main.terrain.solids_near(p.x, p.y, 6.0).is_empty() and main.terrain.normal_at(p.x, p.y).y > 0.95 and main.terrain.location_at(p.x, p.y) == 1:
			return p
	return best

## Точка для камеры на расстоянии dd от p: над землёй, не в стволе и с чистым лучом до цели (перебираем 12 направлений).
func _cam_spot(p: Vector3, dd: float, h: float) -> Vector3:
	var space := main.get_viewport().world_3d.direct_space_state
	for i in 12:
		var a := i * TAU / 12.0 + 0.3
		var c := p + Vector3(cos(a) * dd, 0, sin(a) * dd)
		var gy: float = main.terrain.height_at(c.x, c.z)
		c.y = maxf(p.y + h, gy + 0.5 if dd > 1.0 else gy + 0.3)
		if not main.terrain.solids_near(c.x, c.z, 0.9).is_empty():
			continue
		var q := PhysicsRayQueryParameters3D.create(c, p + Vector3(0, 0.1, 0))
		var hit := space.intersect_ray(q)
		if hit.is_empty() or (hit.position as Vector3).distance_to(c) > c.distance_to(p) * 0.9:
			return c
	return p + Vector3(dd, h, 0)
