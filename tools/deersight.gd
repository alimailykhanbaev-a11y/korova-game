extends Node
## Проверка зрения оленей и поиска засидевшегося игрока: -- --deersight --shot=movie --seed=5 --nocold --hour=21.2
var main: Node3D
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout
func flat(p: Vector3) -> Vector3:
	return Vector3(p.x, main.terrain.height_at(p.x, p.z), p.z)
func _ready() -> void:
	await wait(3.0)
	var H: CharacterBody3D = main.hero
	var T: Node3D = main.terrain
	main.survival.no_cold = true
	main.locations.load_now(1)
	main.locations.advance(1)
	await wait(1.0)
	seed(1)
	var c: Vector2 = T.loc_rect(1).get_center()
	for i in 400:
		var x := c.x + randf_range(-400, 400)
		var z := c.y + randf_range(-150, 150)
		if T.location_at(x, z) == 1 and T.normal_at(x, z).y > 0.9 and not T.near_crevasse(x, z, 30.0):
			H.global_position = flat(Vector3(x, 0, z)) + Vector3(0, 0.4, 0)
			break
	H.velocity = Vector3.ZERO
	H.hp = 9000.0
	await wait(8.0)
	print("УРОВЕНЬ ", main.level, " час ", snappedf(main.atmo.hour, 0.1), " оленей ", main.deer.size())
	# 1. поле зрения: ставим оленя вокруг героя и поворачиваем
	var d: Node3D = null
	for q in main.deer:
		if is_instance_valid(q) and q.night and (d == null or q.h_dist < d.h_dist):
			d = q
	var keep: Vector3 = d.position
	d.set_process(false)
	d.state = 3
	d.look_yaw = 0.0
	var front := 0; var front_n := 0; var back := 0; var hidden := 0; var hid_n := 0
	for i in 120:
		var a := TAU * i / 120.0
		d.position = flat(H.global_position + Vector3(cos(a), 0, sin(a)) * (8.0 + i % 5 * 4.0))
		var v: Vector3 = H.global_position - d.position
		var blocked := false
		for s: Vector3 in T.solids_near(H.global_position.x, H.global_position.z, 30.0):
			var p := Vector2(s.x, s.y)
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, Vector2(d.position.x, d.position.z), Vector2(H.global_position.x, H.global_position.z))) < s.z * 0.85:
				blocked = true
		d.yaw = atan2(-v.x, -v.z)
		if blocked:
			hid_n += 1
			hidden += int(d._can_see(H))
		else:
			front_n += 1
			front += int(d._can_see(H))
		for off in [1.3, -1.3, PI]:
			d.yaw = atan2(-v.x, -v.z) + off
			back += int(d._can_see(H))
	print("ЛИЦОМ видит %d из %d; за стволом видит %d из %d; боком/спиной видит %d из 360" % [front, front_n, hidden, hid_n, back])
	# дальность: с каждого расстояния смотрим с 60 сторон
	var lv: float = main.atmo.level
	for storm: float in [0.0, 1.0]:
		main.atmo.level = storm
		var line := ""
		for dist: float in [10.0, 15.0, 19.0, 21.0, 25.0, 30.0, 35.0, 39.0, 41.0, 45.0, 60.0]:
			var n := 0
			for i in 60:
				var a := TAU * i / 60.0
				d.position = flat(H.global_position + Vector3(cos(a), 0, sin(a)) * dist)
				var v: Vector3 = H.global_position - d.position
				d.yaw = atan2(-v.x, -v.z)
				n += int(d._can_see(H))
			line += "%d м: %d/60  " % [dist, n]
		print("ДАЛЬНОСТЬ, ", "метель: " if storm > 0.5 else "ясно: ", line)
	main.atmo.level = lv
	d.position = keep
	d.set_process(true)
	# 2. засиделся
	for q in main.deer:
		if is_instance_valid(q) and q.state in [4, 5, 6]:
			q.state = 3
	var t0 := Time.get_ticks_msec()
	var was := false
	var found := false
	var mind := INF
	var lg := 0
	while Time.get_ticks_msec() - t0 < 75000 and not found:
		await get_tree().process_frame
		for q in main.deer:
			if not is_instance_valid(q):
				continue
			if q.state == 9:
				mind = minf(mind, q.h_dist)
				if not was:
					was = true
					print("ПОШЁЛ ИСКАТЬ на ", (Time.get_ticks_msec() - t0) / 1000.0, " с, с расстояния ", snappedf(q.h_dist, 1.0))
		if Time.get_ticks_msec() - t0 > lg:
			lg += 5000
			print("  t=", lg / 1000 - 5, " hide_h=", snappedf(main.hide_h, 0.01), " ближе всего искал на ", snappedf(mind, 0.1), " гонятся ", main.deer.filter(func(q: Variant) -> bool: return is_instance_valid(q) and q.state in [4, 6]).size(), " кадров/с ", Engine.get_frames_per_second())
		if H.hp < 9000.0:
			found = true
			print("НАШЁЛ И УДАРИЛ на ", (Time.get_ticks_msec() - t0) / 1000.0, " с; поиск был: ", was)
	get_tree().quit()
