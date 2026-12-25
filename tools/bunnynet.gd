extends Node
## Сетевая проверка зайчика: гость бросает ягоду клавишей Q, решает хост, у обоих должно выйти одно и то же.
## Хост: INTRO_SKIP=1 Godot --path . -- --host --autostart=2 --seed=5 --nocold --hour=12 --bunnynet=ПАПКА
## Гость: INTRO_SKIP=1 Godot --path . -- --join=127.0.0.1:24680 --nocold --bunnynet=ПАПКА
var main: Node3D
var dir := ""
var _ready_g := false
var _go := false

func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout

func L(msg: String) -> void:
	print("BUNNYNET ", "хост " if Net.is_host else "гость ", "[%d с] " % (Time.get_ticks_msec() / 1000), msg)

func key(on: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_Q
	ev.keycode = KEY_Q
	ev.pressed = on
	Input.parse_input_event(ev)

func last_d(e: Dictionary) -> float:
	if main.berries.loose.is_empty():
		return -1.0
	var q: Vector3 = main.berries.loose[-1][0]
	return Vector2(q.x, q.z).distance_to(e.pos)

## Как игрок: навёл прицел на точку, подержал Q, отпустил.
func throw_to(p: Vector2) -> void:
	var H: CharacterBody3D = main.hero
	var eye: Vector3 = H.rig.global_position
	var d := Vector3(p.x, main.terrain.height_at(p.x, p.y), p.y) - eye
	H.cam_yaw = atan2(-d.x, -d.z)
	H.cam_pitch = atan2(d.y, Vector2(d.x, d.z).length())
	await wait(0.3)
	key(true)
	await wait(1.5)
	key(false)
	await wait(1.5)

func snap(nm: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir + "/" + nm + ".png")

func _ready() -> void:
	while main.hero == null or main.hero.in_scene or get_tree().root.has_node("LoadScreen") or main.netgame == null or main.netgame.puppets.is_empty():
		await wait(0.5)
	dir += "/host" if Net.is_host else "/guest"
	DirAccess.make_dir_recursive_absolute(dir)
	Net.event_in.connect(func(_f: int, kind: String, _d: Variant) -> void:
		if kind == "bn_ready":
			_ready_g = true
		elif kind == "bn_go":
			_go = true)
	var H: CharacterBody3D = main.hero
	var B: Node3D = main.bunnies
	var S: Node = main.survival
	L("в игре")
	main.brazier.drop_at(H)
	await wait(2.0)
	var l := 1
	for k in main.terrain.loc_count():
		if main.terrain.is_snow_forest(k):
			l = k
	# грузим кусок леса, а не весь: целиком это дольше 40 с без единого кадра, и связь рвётся
	var mid := Vector2(0, -INF)
	for z in range(1800, -2200, -20):
		if main.terrain.location_at(0.0, float(z)) == l and main.terrain.location_at(0.0, float(z) - 300.0) == l and main.terrain.location_at(0.0, float(z) + 200.0) == l:
			mid = Vector2(0, z)
			break
	main.locations.advance(l)
	for k in 5:      # по частям, чтобы между ними шли кадры
		main.locations.load_around(Vector3(mid.x, 0, mid.y), 70.0 * (k + 1))
		await wait(0.2)
	await wait(2.0)
	L("локация загружена; сценка=%s вступление=%s" % [H.in_scene, main.intro_on])
	var tw := 0.0
	while (H.in_scene or main.intro_on) and tw < 40.0:
		await wait(0.5)
		tw += 0.5
	H.controls_enabled = true
	# один и тот же зайчик у обоих: ровное открытое место, первый по ключу
	var c: Array = B.list.filter(func(q: Dictionary) -> bool:
		var h: Vector2 = q.home
		if h.distance_to(mid) > 340.0:      # только загруженный кусок: у обоих он одинаковый
			return false
		for i in 12:
			var o := h + Vector2(0, i)
			if main.terrain.normal_at(o.x, o.y).y < 0.85 or not main.terrain.solids_near(o.x, o.y, 1.5).is_empty():
				return false
		return true)
	# самый ровный подход; у обоих выбор одинаковый
	var rough := func(q: Dictionary) -> float:
		var worst := 1.0
		for i in 12:
			worst = minf(worst, main.terrain.normal_at(q.home.x, q.home.y + i).y)
		return snappedf(1.0 - worst, 0.001)
	c.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ra: float = rough.call(a)
		var rb: float = rough.call(b)
		return ra < rb or (ra == rb and a.key < b.key))
	L("зайчиков %d, подходящих %d" % [B.list.size(), c.size()])
	if c.is_empty():
		get_tree().quit()
		return
	var e: Dictionary = c[0]
	var home: Vector2 = e.home
	L("цель %s, ветки %s" % [e.key, e.sticks])
	var at := home + (Vector2(3, 13) if Net.is_host else Vector2(0, 9.5))
	main.locations.load_around(Vector3(home.x, 0, home.y), 70.0)
	for i in 60:
		if main.terrain.ready_at(at.x, at.y):
			break
		await wait(0.1)
	H.global_position = Vector3(at.x, main.terrain.height_at(at.x, at.y) + 0.4, at.y)
	H.velocity = Vector3.ZERO
	H.set_first_person(true)
	H.cam_yaw = atan2(-(home.x - at.x), -(home.y - at.y))
	await wait(2.0)
	if Net.is_host:
		while not _ready_g:
			await wait(0.3)
		Net.send_event("bn_go", 1)
	else:
		S.add_item("berry", 6)
		for i in S.slots.size():
			if S.slots[i] != null and S.slots[i].id == "berry":
				S.selected = i
		await wait(1.0)
		Net.send_event("bn_ready", 1)
		while not _go:
			await wait(0.1)
		L("ягод до броска %d" % S.count("berry"))
		await throw_to((e.pos as Vector2) + Vector2(3, 0))       # мимо: ягода в 3 м — брать не должен
		await wait(5.0)
		L("мимо: ягода в %.1f м от зайчика, состояние %d, накормлен=%s (ждём false)" % [last_d(e), e.state, e.fed])
		# к нему; промахнулся — поправил прицел на ошибку, как сделал бы игрок
		var aim: Vector2 = e.pos
		for k in 4:
			var goal: Vector2 = e.pos
			await throw_to(aim)
			await wait(1.0)
			var q: Vector3 = main.berries.loose[-1][0]
			var err := Vector2(q.x, q.z) - goal
			L("бросок %d: промах %.1f м (вбок %.1f, вперёд %.1f), накормлен=%s" % [k + 1, err.length(), err.x, -err.y, e.fed])
			if e.fed or err.length() < 1.0:
				break
			aim -= err
	var fuel0: int = main.fuel.items.size()
	var seen := false
	var lg := 0.0
	var fed := false
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 45000 and not e.gave:
		await get_tree().process_frame
		var t := (Time.get_ticks_msec() - t0) * 0.001
		if t > lg:
			lg = t + 3.0
			var bd: float = -1.0 if main.berries.loose.is_empty() else (e.pos as Vector2).distance_to(Vector2(main.berries.loose[-1][0].x, main.berries.loose[-1][0].z))
			L("  %.0f с: состояние %d, до ягоды %.1f, до игрока %.1f, FPS %d" % [t, e.state, bd, (e.pos as Vector2).distance_to(Vector2(H.global_position.x, H.global_position.z)), Engine.get_frames_per_second()])
		if not seen and not main.berries.loose.is_empty():
			seen = true
			L("ягода на снегу через %.1f с, до зайчика %.1f м" % [t, Vector2(main.berries.loose[-1][0].x, main.berries.loose[-1][0].z).distance_to(e.pos)])
		if not fed and e.fed:
			fed = true
			L("накормлен через %.1f с" % t)
			await snap("fed")
		if fed and not e.gave:      # идём следом, чтобы зайчик не ждал
			var to: Vector2 = e.pos
			var p := Vector2(H.global_position.x, H.global_position.z)
			if p.distance_to(to) > 7.0:
				p = to + (p - to).normalized() * 6.0
				H.global_position = Vector3(p.x, main.terrain.height_at(p.x, p.y) + 0.3, p.y)
				H.velocity = Vector3.ZERO
	L("ИТОГ: накормлен=%s ветки=%s охапок +%d за %.1f с; ягода убрана=%s; ягод в сумке %d; сохранение %s" % [e.fed, e.gave, main.fuel.items.size() - fuel0, (Time.get_ticks_msec() - t0) * 0.001, not main.berries.loose.is_empty() and main.berries.loose[-1][2], S.count("berry"), B.state()])
	var g: Vector2 = e.sticks[0]
	H.cam_yaw = atan2(-(g.x - H.global_position.x), -(g.y - H.global_position.z))
	await wait(0.6)
	await snap("sticks")
	await wait(5.0)               # второй пусть тоже доведёт
	get_tree().quit()
