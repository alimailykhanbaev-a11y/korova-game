extends Node
## Озёра Царства льда: снимки и проверка. -- --laketest --shot=movie --seed=5 --pos=0,-300 --hour=13
## LAKE_OUT — папка для снимков, LAKE_MODE=look — только снимки.
var main: Node3D
var out := OS.get_environment("LAKE_OUT")
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout
var cam: Camera3D
func snap(nm: String, from: Vector3, to: Vector3) -> void:
	if out == "":
		return
	if cam == null:
		cam = Camera3D.new()
		cam.far = 6000.0
		cam.fov = 70
		main.add_child(cam)
	cam.current = true
	cam.global_position = from
	cam.look_at(to)
	await wait(1.2)
	get_viewport().get_texture().get_image().save_png(out + "/" + nm + ".png")
	print("снимок ", nm)
func put(p: Vector3) -> void:
	main.hero.global_position = p
	main.hero.velocity = Vector3.ZERO
func shore(L: Array, an: float, off: float, up: float) -> Vector3:
	var T: Node3D = main.terrain
	var p: Vector3 = L[0]
	var d := Vector3(cos(an), 0, sin(an))
	var r := 0.0
	while T.lake_e(L, p.x + d.x * r, p.z + d.z * r) < off and r < 120.0:
		r += 0.5
	var q := p + d * r
	q.y = maxf(T.height_at(q.x, q.z), p.y) + up
	return q
func looks() -> void:
	var T: Node3D = main.terrain
	for k in [0, 4, T.lakes.size() - 5]:
		var L: Array = T.lakes[k]
		put(shore(L, 1.2, 8.0, 0.6))
		await wait(1.0)
		await snap("l%d_far" % k, shore(L, 1.2, 20.0, 14.0), L[0])
		await snap("l%d_shore" % k, shore(L, 1.2, 3.0, 1.8), L[0] + Vector3(0, 0.5, 0))
		await snap("l%d_edge" % k, shore(L, 1.2, 4.0, 3.0), shore(L, 1.0, -1.0, 0.0))
		await snap("l%d_top" % k, L[0] + Vector3(0, 75, 1), L[0])
func play() -> void:
	var T: Node3D = main.terrain
	var H: CharacterBody3D = main.hero
	var S: Node = main.survival
	var K: Node3D = main.locations.kingdom
	var lk: Array = K._lakes[0]
	var c: Vector3 = lk[0][0]
	var bp: Vector3 = c + lk[7]
	H.set_flying(false)
	# место на тонком льду в 8 м от глыбы
	var dir := Vector3(0, 0, 1)
	var A := bp + dir * 8.0 + Vector3(0, 0.25, 0)
	put(A)
	await wait(1.0)
	print("A) встал: трещин ", lk[3].size(), " в воде ", H.in_water, " на льду ", H.is_on_floor())
	await snap("crack_top", A + Vector3(0.3, 3.2, 1.6), A)
	var n0: int = lk[3].size()
	H.set_flying(true)
	put(c + Vector3(0, 60, 0))
	await wait(1.0)
	await snap("crack_low", A + Vector3(1.4, 1.1, 2.6), A)
	Engine.time_scale = 8.0
	await wait(70.0)
	Engine.time_scale = 1.0
	print("B) через 70 с трещин ", lk[3].size(), " (было ", n0, ") — не восстановилась: ", lk[3].size() == n0)
	H.in_water = false
	S.warmth = 80.0
	S.no_cold = false
	H.set_flying(false)
	put(A)
	S.warmth = 80.0
	var max_drop := 0.0
	for i in 12:
		await wait(0.05)
		max_drop = maxf(max_drop, c.y - H.global_position.y)
		if H.in_water:
			break
	print("C) второй раз: в воде ", H.in_water, " тепло 80 -> ", snappedf(S.warmth, 0.1))
	H.set_flying(true)
	put(c + Vector3(0, 60, 0))
	await wait(1.5)
	await snap("hole_top", A + Vector3(0.3, 4.2, 2.6), A)
	await snap("hole_low", A + Vector3(1.6, 1.5, 3.6), A - Vector3(0, 0.3, 0))
	var cells := 0
	for q in lk[2]:
		cells += 1 if q[2] else 0
	Engine.time_scale = 8.0
	await wait(70.0)
	Engine.time_scale = 1.0
	var cells2 := 0
	for q in lk[2]:
		cells2 += 1 if q[2] else 0
	print("D) пролом через 70 с: ячеек ", cells, " -> ", cells2)
	# стоит на месте
	S.no_cold = true
	H.set_flying(false)
	H.in_water = false
	put(bp - dir * 9.0 + Vector3(0, 0.25, 0))
	var t := 0.0
	while not H.in_water and t < 6.0:
		await wait(0.1)
		t += 0.1
	print("E) стоял на месте — провалился через ", snappedf(t, 0.1))
	# выбраться Пробелом
	await wait(0.8)
	H.controls_enabled = true
	H.auto_yaw = PI
	H.auto_walk = true
	key(KEY_SPACE, true)
	var ok := false
	for i in 60:
		await wait(0.1)
		if not H.in_water and H.is_on_floor():
			ok = true
			break
	key(KEY_SPACE, false)
	H.auto_walk = false
	H.controls_enabled = false
	print("F) выбрался из воды: ", ok, " y=", snappedf(H.global_position.y - c.y, 0.01))
	# бегом через озеро
	var lk2: Array = K._lakes[1]
	var c2: Vector3 = lk2[0][0]
	put(c2 + Vector3(6, 0.3, lk2[0][1] * 0.7))
	H.velocity = Vector3(0, 0, -6)
	H.auto_yaw = 0.0
	H.auto_walk = true
	H.auto_run = true
	var fell := false
	for i in 30:
		await wait(0.1)
		fell = fell or H.in_water
	H.auto_walk = false
	H.auto_run = false
	print("G) пробежал по прямой: провалился ", fell, " трещин за ним ", lk2[3].size())
	await snap("trail", c2 + Vector3(12, 7, lk2[0][1] * 0.75), c2 + Vector3(6, 0, 3))
	# глыба
	main.atmo.hour = 13.0
	await snap("block", bp + Vector3(2.6, 1.7, 3.0), bp + Vector3(0, 0.5, 0))
	await snap("block_far", bp + Vector3(8, 3.0, 12.0), bp + Vector3(0, 0.5, 0))
	put(bp + Vector3(0, 0.25, 2.1))
	H.velocity = Vector3.ZERO
	S.slots = [{"id": "brazier", "n": 1}, null, null, null]
	await wait(0.5)
	print("H) у глыбы: на льду ", H.is_on_floor(), " в воде ", H.in_water, " трещин ", lk[3].size())
	H.first_person = true
	H.cam_yaw = 0.0
	H.cam_pitch = -0.35
	H.camera.current = true
	for i in 3:
		H.want_throw = true
		await wait(0.9)
		print("   удар ", i + 1, ": под прицелом ", H.aim_beast, " глыб ", K._blocks.size(), " трещин ", lk[3].size(), " в воде ", H.in_water)
		if i == 1:
			H.camera.current = true
			await wait(0.2)
			if out != "":
				get_viewport().get_texture().get_image().save_png(out + "/block_hit.png")
	await wait(1.0)
	print("I) деревяшек у героя: ", S.count("fuel"), ", простоял у глыбы в воде ", H.in_water)
	if out != "":
		get_viewport().get_texture().get_image().save_png(out + "/block_after.png")
	H.global_position = bp + Vector3(0, 0.3, 0)
	await wait(0.6)
	print('   прошёл по месту глыбы: деревяшек ', S.count('fuel'))
	# ходом назад по своим же следам
	var e := 0
	for L in K._lakes:
		if L[7].is_finite() and T.lake_e(L[0], L[0][0].x + L[7].x, L[0][0].z + L[7].z) > -5.0:
			e += 1
	print("J) озёр ", K._lakes.size(), " у проходов ", T.gates.size(), " глыб ", K._blocks.size(), " глыб слишком близко к берегу ", e)

## Лёд у глыбы: ломается под ногами, а деревяшки потом плавают.
func block_play() -> void:
	var H: CharacterBody3D = main.hero
	var S: Node = main.survival
	var K: Node3D = main.locations.kingdom
	var lk: Array = K._lakes[0]
	var bp: Vector3 = lk[0][0] + lk[7]
	S.no_cold = true
	H.set_flying(false)
	H.first_person = true
	H.cam_yaw = 0.0
	H.cam_pitch = -0.35
	put(bp + Vector3(0, 0.1, 2.1))
	await wait(0.5)
	print("1) встал у глыбы: на льду ", H.is_on_floor(), " трещин ", lk[3].size())
	await snap("b_crack", bp + Vector3(3.0, 2.4, 4.5), bp)
	H.camera.current = true
	var hits := 0
	var t := 0.0
	while not H.in_water and t < 6.0:
		if hits < 2:
			H.want_throw = true
			hits += 1
		await wait(0.9)
		t += 0.9
	print("2) ударов ", hits, ", провалился: ", H.in_water, " через ", t)
	H.set_flying(true)
	put(bp + Vector3(0, 40, 0))
	for o in [Vector3(1.2, 0, 0), Vector3(-1.2, 0, 0)]:
		K.break_ice(bp + o)
	await snap("b_hole", bp + Vector3(3.0, 2.4, 4.5), bp)
	if not K._blocks.is_empty():
		for i in 3:
			for b in K._blocks.duplicate():
				if b[4] == lk:
					K.hit_block(b[0])
	await wait(1.0)
	for it in K.fuel.items:
		if not it[3] and it[1].distance_to(bp) < 4.0:
			print("3) деревяшка ниже льда на ", snappedf(bp.y - it[2].global_position.y, 0.01))
	await snap("b_loot", bp + Vector3(2.0, 2.4, 3.0), bp)
	H.set_flying(false)
	H.in_water = false
	S.slots = [{"id": "brazier", "n": 1}, null, null, null]
	put(bp + Vector3(0, -0.3, 0))
	await wait(0.8)
	print("4) подобрал из воды: ", S.count("fuel"), " в воде ", H.in_water)

func key(k: Key, on: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = k
	ev.keycode = k
	ev.pressed = on
	Input.parse_input_event(ev)

func _ready() -> void:
	await wait(2.0)
	main.hero.controls_enabled = false
	for m in OS.get_environment("LAKE_MODE").split(","):
		if m == "look":
			await looks()
		if m == "fps":
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
			Engine.max_fps = 0
			for k in [0, 4, main.terrain.lakes.size() - 5]:
				var L: Array = main.terrain.lakes[k]
				main.hero.set_flying(true)
				put(L[0] + Vector3(0, 2.2, L[1] * 0.5))
				main.hero.cam_yaw = 0.0
				main.hero.cam_pitch = -0.3
				await wait(2.0)
				var f0 := Engine.get_frames_drawn()
				await wait(3.0)
				print("озеро ", k, ": кадров/с ", (Engine.get_frames_drawn() - f0) / 3)
		if m == "block":
			await block_play()
		if m == "play":
			await play()
	get_tree().quit()
