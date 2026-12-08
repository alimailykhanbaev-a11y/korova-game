extends Node
## Проверка «без сознания», смерти, наблюдения и оглушения:
## -- --downtest=папка --shot=movie --bot --seed=5 --nocold --hour=12 --savefile=путь
var main: Node3D
var dir := ""
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout
func snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir + "/" + n + ".png")
func bots() -> Array:
	return get_tree().get_nodes_in_group("bot")
func key(k: Key, shift := false) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.shift_pressed = shift
	e.pressed = true
	get_viewport().push_input(e)
func near(B: CharacterBody3D, off: Vector3) -> void:
	var p: Vector3 = main.hero.global_position + off
	B.global_position = Vector3(p.x, main.terrain.height_at(p.x, p.z) + 0.3, p.z)
	B.velocity = Vector3.ZERO
func until(f: Callable, s: float) -> float:
	var t := 0.0
	while not f.call() and t < s:
		await wait(0.1)
		t += 0.1
	return t
func _ready() -> void:
	await wait(2.5)
	var H: CharacterBody3D = main.hero
	H.controls_enabled = true
	H.set_first_person(true)
	var bot: Node = bots()[0]
	var B: CharacterBody3D = bot.body
	bot.set_physics_process(false)
	near(B, Vector3(0, 0, -12))
	if OS.has_environment("KEYS_ONLY"):
		for k in [[KEY_B, false], [KEY_B, true], [KEY_B, true], [KEY_B, true], [KEY_G, false], [KEY_B, true], [KEY_B, false]]:
			var w: int = main.atmo.weather
			key(k[0], k[1])
			await wait(1.6)
			print("Shift+" if k[1] else "", OS.get_keycode_string(k[0]), ": ботов ", bots().size(), " погода ", w, "→", main.atmo.weather, " я лежу ", H.dead, " оглушён ", H.stun_t > 0.0, " бот лежит ", bots().size() > 0 and bots()[0].body.dead)
		get_tree().quit()
		return
	if OS.has_environment("STUN_ONLY"):
		for i in 2:
			near(B, Vector3(0, 0, -3.0)); await wait(0.4)
			bot.punch()
			await until(func(): return H.stun_t > 0.0, 3.0)
			for k in 4:
				await wait([0.15, 0.8, 1.0, 1.2][k]); await snap("s%d_%d" % [i, k])
			await wait(6.0)
		await snap("s_after")
		print("оглушение: после ", main.down_screen.stun_k)
		get_tree().quit()
		return
	# 1. упал, бот поднимает
	main.survival.add_item("berry", 3)
	H.take_hit(500, Vector3(2, 3, 0))
	print("1 без сознания: ", H.downed, " dead ", H.dead)
	await wait(0.35); await snap("01_fall")
	await wait(2.0); await snap("02_down")
	H.down_left = 14.0
	await wait(0.5); await snap("03_down_late")
	H.down_left = 60.0
	bot.set_physics_process(true)
	await until(func(): return H.help_k > 0.5, 15.0)
	await snap("04_helped")
	var tm := await until(func(): return not H.dead, 10.0)
	await wait(1.5); await snap("05_up")
	print("1 поднят: ", not H.dead, " хп ", H.hp, " лежит ", H.lie_k, " камера своя ", H.camera.current, " управление ", H.controls_enabled, " вещи ", main.survival.slots, " поворот ", H.model.rotation, " snap ", H.floor_snap_length)
	# 2. бот без сознания, поднимает герой
	H.cam_yaw = 0.0
	bot.set_physics_process(false)
	near(B, Vector3(0, 0, -5)); await wait(0.5)
	B.faint()
	H.cam_pitch = -0.3
	await wait(1.6); await snap("06_friend")
	print("2 далеко, подсказки ", main.survival.hints())
	near(B, Vector3(0, 0, -1.6)); await wait(0.5)
	H.cam_pitch = -0.7
	print("2 рядом, подсказки ", main.survival.hints())
	main.help_key = true
	await wait(2.2); await snap("07_helping")
	await wait(2.6)
	main.help_key = false
	print("2 бот поднят: ", not B.dead, " хп ", B.hp)
	# 3. удар по боту
	await wait(4.0)
	near(B, Vector3(0, 0, -3.0)); await wait(0.6)
	H.cam_pitch = atan2(-0.6, 3.0)
	await wait(0.3)
	print("3 под прицелом бот: ", H.aim_beast == B)
	H.want_throw = true
	await wait(0.2); await snap("08_hit")
	await wait(0.9)
	print("3 оглушён: ", B.stun_t)
	H.cam_pitch = -0.6
	await wait(0.2); await snap("09_stunned")
	var rest := await until(func(): return B.stun_t <= 0.0 and B.lie_k <= 0.0, 8.0)
	print("3 встал через ещё ", rest, " с")
	# 4. бросок ягодой
	await wait(2.5)
	near(B, Vector3(0, 0, -6.0)); await wait(0.6)
	H.cam_pitch = atan2(-0.6, 6.0)
	await wait(0.3)
	main.survival.selected = 0
	for i in 4:
		if main.survival.slots[i] and main.survival.slots[i].id == "fuel":
			main.survival.selected = i
	await wait(0.4)
	main.survival.toss(1.0)
	await wait(0.8)
	print("4 бросок попал, оглушён: ", B.stun_t)
	await wait(4.5)
	# 5. бот бьёт меня
	near(B, Vector3(0, 0, -3.0)); await wait(0.4)
	bot.punch()
	await wait(1.4); await snap("10_me_stunned")
	print("5 я оглушён: ", H.stun_t, " мёртв ", H.dead)
	await until(func(): return H.stun_t <= 0.0 and H.lie_k <= 0.0, 8.0)
	await wait(0.3); await snap("11_me_up")
	print("5 встал, камера своя ", H.camera.current, " ", H.global_rotation, " ", H.model.rotation)
	# 6. висит на стене — падает и катится
	var best := Vector3.ZERO
	var bs := 0.0
	for i in 1500:
		var a := i * 0.61
		var r := 20.0 + i * 0.2
		var x: float = H.global_position.x + cos(a) * r
		var z: float = H.global_position.z + sin(a) * r
		var n: Vector3 = main.terrain.normal_at(x, z)
		var h0: float = main.terrain.height_at(x, z)
		var f1 := Vector3(n.x, 0, n.z).normalized() * 9.0
		var sc: float = -absf(n.y - 0.80) * 20.0 + minf(8.0, h0 - main.terrain.height_at(x + f1.x, z + f1.z)) + minf(14.0, h0 - main.terrain.height_at(x + f1.x * 2.0, z + f1.z * 2.0))
		if best == Vector3.ZERO or sc > bs:
			bs = sc
			best = Vector3(x, main.terrain.height_at(x, z), z)
	main.locations.load_around(best, 60.0)
	H.global_position = best + Vector3(0, 0.5, 0)
	H.velocity = Vector3.ZERO
	await wait(0.4)
	H.stun_cd = 0.0
	H.grip = H.G_HANG
	H.anchor_n = main.terrain.normal_at(best.x, best.z)
	var y0: float = H.global_position.y
	var p0: Vector3 = H.global_position
	H.stun(H.anchor_n)
	for i in 12:
		await wait(0.25)
		print("   ", snappedf(H.velocity.length(), 0.1), " м/с, пол ", H.is_on_floor(), " стена ", H.is_on_wall(), " n ", snappedf(H.get_floor_normal().y, 0.01), " катится ", snappedf(H.rolling, 0.1))
		if i == 2: await snap("12_roll1")
		if i == 4: await snap("13_roll2")
	print("6 скатился: вниз ", snappedf(y0 - H.global_position.y, 0.1), " м, путь ", snappedf(p0.distance_to(H.global_position), 0.1), " м, склон ", main.terrain.normal_at(best.x, best.z).y, " хп ", H.hp)
	await until(func(): return not H.limp(), 8.0)
	await wait(0.5)
	# 7. смерть и наблюдение, два бота
	main.add_bot(-1.0)
	await wait(0.5)
	print("7 ботов ", bots().size())
	for b in bots(): b.set_physics_process(false)
	near(bots()[0].body, Vector3(6, 0, -6))
	near(bots()[1].body, Vector3(-10, 0, 14))
	H.heal_full()
	H.hp = 1.0
	H.death_cause = H.FALL_CAUSE
	H.take_hit(5, Vector3.ZERO)
	await wait(2.0)
	main.give_key = true
	await wait(1.7)
	main.give_key = false
	print("7 умер: ", H.dead, " ", H.downed)
	await wait(0.9); await snap("14_death1")
	await wait(0.6); await snap("15_death2")
	await wait(2.3); await snap("16_death3")
	await wait(3.0); await snap("17_watch")
	print("7 наблюдает ", main.spectator != null and not main.spectator.own, " за ", main.spectator.who.nick if main.spectator and main.spectator.who else "-", " из ", main.watchable().size())
	key(KEY_D)
	await wait(1.2); await snap("18_watch2")
	print("7 переключил: ", main.spectator.who.nick)
	key(KEY_A); await wait(1.0)
	print("7 назад: ", main.spectator.who.nick, " вещи ", main.survival.slots)
	# друг у костра
	var f: Vector3 = main.camp.spot(0)
	bots()[0].body.global_position = Vector3(f.x, main.terrain.height_at(f.x, f.z) + 0.4, f.z)
	await wait(0.4)
	main.camp.armed = true
	await until(func(): return not H.dead, 6.0)
	await wait(1.4); await snap("19_revived")
	print("8 ожил у костра: ", not H.dead, " хп ", H.hp, " видно ", H.visible, " камера ", H.camera.current, " лежит ", H.lie_k, " управление ", H.controls_enabled, " до костра ", H.global_position.distance_to(main.camp.fire_at))
	# 9. умер бот, герой оживляет у костра
	near(bots()[1].body, Vector3(8, 0, 8))
	bots()[1].body.faint()
	bots()[1].body.down_left = 0.3
	await wait(9.0)
	print("9 бот мёртв→ожил у костра: ", not bots()[1].body.dead)
	# 10. все без сознания
	for b in bots(): b.body.faint()
	H.safe_t = 0.0
	H.take_hit(500, Vector3.ZERO)
	await wait(4.0)
	print("10 все погибли: ", main.wiped, " «", main.down_screen.cause, "»")
	await wait(1.5); await snap("20_all")
	get_tree().quit()
