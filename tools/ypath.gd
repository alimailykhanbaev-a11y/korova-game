extends Node
## Проверка: йети доходит до героя в обход препятствий, не застревает и не скачет на месте (21.12.2026).
## Godot --path . -- --ypath [--seed=5]   (YETILOG=1 — ещё и строчки про найденные пути)
## Берём точки в 35–70 м от йети, куда напрямик НЕ пройти (волна, шпиль, камни, склон), ставим туда героя,
## йети гонится. Для каждой точки: дошёл/нет, за сколько секунд, сколько секунд упирался, сколько кадров «скакал на месте».
var main: Node3D
var y: Node3D

func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout

func _ready() -> void:
	var H: CharacterBody3D = main.hero
	await wait(1.0)
	H.controls_enabled = false
	var dn: Array = main.place_den(main.entry_pass(H.global_position))
	if dn.size() == 2 and not main.chunks.FIXED.is_empty():
		var yp: Vector3 = main.chunks.FIXED[0][1]
		main.locations.load_around(yp, 180.0)
		H.global_position = Vector3(yp.x + 30.0, main.terrain.height_at(yp.x + 30.0, yp.z) + 0.5, yp.z)
	for i in 60:
		var ys: Array = main.chunks.alive("yeti")
		if ys.size() > 0:
			y = ys[0]
			break
		await wait(0.5)
	if y == null:
		print("YP йети нет")
		get_tree().quit()
		return
	# перенос героя в Царство льда запускает сценку входа, а она заново ставит логово — ждём, пока закончится
	for i in 120:
		await wait(0.5)
		if i > 6 and not main.crossing:
			break
	print("YP сценка входа прошла")
	H.controls_enabled = false
	if not main.chunks.FIXED.is_empty():
		var yp2: Vector3 = main.chunks.FIXED[0][1]
		main.locations.load_around(yp2, 180.0)
		H.global_position = Vector3(yp2.x + 30.0, main.terrain.height_at(yp2.x + 30.0, yp2.z) + 0.5, yp2.z)
		H.velocity = Vector3.ZERO
	y = null
	for i in 40:
		var ys: Array = main.chunks.alive("yeti")
		if ys.size() > 0:
			y = ys[0]
			break
		await wait(0.5)
	if y == null:
		print("YP йети нет после сценки")
		get_tree().quit()
		return
	main.chunks.despawned.connect(func(k: String, n: Node3D) -> void:
		if k == "yeti":
			print("YP chunks убрали йети, герой в ", main.hero.global_position.round(), " йети ", n.global_position.round()))
	y.tree_exiting.connect(func() -> void: print("YP йети выходит из дерева, логово ", main.den_n))
	await wait(3.0)
	var T: Node3D = main.terrain
	var c0: Vector3 = y.skel.global_position
	# точки, куда напрямик не пройти
	var goals: Array[Vector3] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 400:
		if goals.size() >= 4:
			break
		var a := rng.randf() * TAU
		var r := rng.randf_range(35.0, 70.0)
		var p := Vector3(c0.x + cos(a) * r, 0, c0.z + sin(a) * r)
		p.y = T.height_at(p.x, p.z)
		if y._ok(p.x, p.z, true) and not y._path_ok(c0, p, true) and T.location_at(p.x, p.z) == T.location_at(c0.x, c0.z) and not T.in_wall(p.x, p.z, 40.0):
			goals.append(p)
	print("YP старт ", c0.round(), ", точек с препятствием: ", goals.size())
	var ok := 0
	for g in goals:
		H.global_position = c0 + Vector3(0, 2, 0)
		await wait(1.0)
		if not is_instance_valid(y):
			y = null
			for i in 20:
				var ys: Array = main.chunks.alive("yeti")
				if ys.size() > 0:
					y = ys[0]
					break
				await wait(0.5)
			if y == null:
				print("YP йети пропал")
				break
		if y.held != null:
			y._drop()
		y.teleport(c0)
		y._go(0)
		await wait(0.5)
		H.global_position = Vector3(g.x, T.height_at(g.x, g.z) + 0.3, g.z)
		H.velocity = Vector3.ZERO
		H.set("hp", 100.0)
		y.prey = H
		y.noise_at = g
		y._go(3)   # CHASE
		var t0 := Time.get_ticks_msec()
		var blk := 0.0
		var hop := 0
		var worst := 0.0
		var res := "НЕ ДОШЁЛ"
		var last: Vector3 = y.skel.global_position
		var idle := 0.0
		for f in 25 * 60:
			await get_tree().process_frame
			if not is_instance_valid(y):
				res = "йети убран игрой (ушёл с участка)"
				break
			var dt := get_process_delta_time()
			worst = maxf(worst, dt)
			H.global_position = Vector3(g.x, T.height_at(g.x, g.z) + 0.3, g.z)
			H.velocity = Vector3.ZERO
			H.set("hp", 100.0)
			H.set("dead", false)
			var bt: Variant = y.get("blocked_t")
			if bt != null and bt > 0.0:
				blk += dt
			if y.run_k > 0.5 and y.vel.length() < 0.5:
				hop += 1
			var c: Vector3 = y.skel.global_position
			if Vector2(c.x - g.x, c.z - g.z).length() < 3.2 * y.S or y.state == 4:
				res = "дошёл"
				ok += 1
				break
			if y.state in [0, 2] and f > 60:
				# бросил погоню — снова натравить
				y.prey = H
				y.noise_at = g
				y._go(3)
			idle = idle + dt if c.distance_to(last) < 0.05 else 0.0
			last = c
		var c1: Vector3 = y.skel.global_position if is_instance_valid(y) else g
		print("YP цель %s: %s за %.1f с, упирался %.1f с, скакал на месте %d кадров, осталось %.0f м, худший кадр %.0f мс" % [
			g.round(), res, (Time.get_ticks_msec() - t0) / 1000.0, blk, hop, Vector2(c1.x - g.x, c1.z - g.z).length(), worst * 1000.0])
	print("YP ИТОГ: дошёл до %d из %d" % [ok, goals.size()])
	get_tree().quit()
