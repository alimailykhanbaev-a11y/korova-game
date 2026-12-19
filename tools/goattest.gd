extends Node
const Goat := preload("res://scripts/goat.gd")
## Проверка горного козла: таран, отлёт ~10 м, без сознания.
## -- --goattest=папка --shot=movie --seed=5 --nocold --hour=12
## Ставит козла в 14 м перед героем на ровном месте и ждёт удара. Печатает отлёт и сколько лежал.
var main: Node3D
var dir := ""
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout
func snap(n: String) -> void:
	if dir == "":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir + "/" + n + ".png")

## Снимок козла вблизи сбоку: своя камера на один кадр.
func close(g: Node3D, n: String, side := 1.0) -> void:
	if dir == "":
		return
	var cam := Camera3D.new()
	get_tree().root.add_child(cam)
	var r := Vector3(cos(g.yaw), 0, -sin(g.yaw)) * side
	cam.global_position = g.global_position + r * 3.2 + Vector3(0, 1.3, 0)
	cam.look_at(g.global_position + Vector3(0, 0.8, 0))
	cam.fov = 50.0
	var old := get_viewport().get_camera_3d()
	cam.make_current()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir + "/" + n + ".png")
	if old:
		old.make_current()
	cam.queue_free()

func _ready() -> void:
	if dir != "":
		DirAccess.make_dir_recursive_absolute(dir)
	await wait(4.0)
	# где козлы живут на этой карте (по плану чанков)
	var ch: Node = main.chunks
	var found := []
	for cz in ch.N:
		for cx in ch.N:
			for e in ch._plan(Vector2i(cx, cz)):
				if e[0] == "goat":
					found.append(Vector3(e[1]).round())
	print("[козёл-тест] козлов по плану: ", found.size(), " первые: ", found.slice(0, 4))
	var hero: CharacterBody3D = main.hero
	var tr: Node3D = main.terrain
	main.survival.no_cold = true
	hero.set_first_person(false)
	# ровное место недалеко от лагеря
	var base: Vector3 = hero.global_position
	var spot := base
	for i in 60:
		var a := i * 0.7
		var p := base + Vector3(cos(a), 0, sin(a)) * (8.0 + i)
		var ok := true
		for k in 7:
			var q := p + Vector3(0, 0, -k * 4.0)
			if tr.normal_at(q.x, q.z).y < 0.97 or not tr.solids_near(q.x, q.z, 2.0).is_empty():
				ok = false
		if ok:
			spot = p
			break
	hero.global_position = Vector3(spot.x, tr.height_at(spot.x, spot.z) + 0.2, spot.z)
	hero.velocity = Vector3.ZERO
	hero.cam_yaw = 0.0          # смотрит на север (−z), козёл — там
	var gp := spot + Vector3(0, 0, -14.0)
	var g: Node3D = Goat.new()
	main.add_child(g)
	g.setup(tr, [hero], gp, 7)
	g.hit_hero.connect(main._on_goat_hit)
	g.yaw = PI                  # мордой к герою (+z)
	main.goats.append(g)
	print("[козёл-тест] герой ", spot.round(), " козёл ", gp.round(), " ровно=", tr.normal_at(spot.x, spot.z).y)
	await wait(0.6)
	await snap("01_graze")
	await close(g, "c1_graze")
	var t := 0.0
	var shot_alert := false
	var shot_charge := false
	while g.state != Goat.CHARGE and t < 12.0:
		await wait(0.05)
		t += 0.05
		if g.state == Goat.ALERT and g.state_t > 1.3 and not shot_alert:
			shot_alert = true
			await snap("02_alert")
			await close(g, "c2_ram_ready")
	print("[козёл-тест] заметил и разбежался через ", snappedf(t, 0.1), " с")
	t = 0.0
	var shot_run := false
	while not g.hit_ok and t < 4.0:
		if not shot_run and t > 0.5:
			shot_run = true
			await close(g, "c3_run", -1.0)
		await get_tree().process_frame
		t += get_process_delta_time()
		if not shot_charge and g.position.distance_to(hero.global_position) < 6.0:
			shot_charge = true
			await snap("03_charge")
	if not g.hit_ok:
		print("[козёл-тест] ПРОМАХ: не попал за 4 с")
		await wait(1.0)
		get_tree().quit()
		return
	var p0: Vector3 = hero.global_position
	print("[козёл-тест] ПОПАЛ: ХП ", hero.hp, " оглушён ", hero.stun_t)
	await wait(0.25)
	await snap("04_fly")
	var air := 0.25
	var lie := 0.0
	var landed := Vector3.INF
	var stopped := Vector3.INF
	var tt := 0.25
	while tt < 12.0:
		await wait(0.05)
		tt += 0.05
		if landed == Vector3.INF and hero.is_on_floor() and tt > 0.3:
			landed = hero.global_position
			air = tt
		if stopped == Vector3.INF and landed != Vector3.INF and Vector2(hero.velocity.x, hero.velocity.z).length() < 0.2:
			stopped = hero.global_position
			await snap("05_lying")
		if hero.stun_t <= 0.0 and not hero.limp():
			lie = tt
			break
	if stopped == Vector3.INF:
		stopped = hero.global_position
	var fl := Vector2(landed.x - p0.x, landed.z - p0.z).length() if landed != Vector3.INF else -1.0
	var tot := Vector2(stopped.x - p0.x, stopped.z - p0.z).length()
	print("[козёл-тест] в воздухе ", snappedf(air, 0.05), " с, приземлился в ", snappedf(fl, 0.1), " м, остановился в ", snappedf(tot, 0.1), " м")
	print("[козёл-тест] встал через ", snappedf(lie, 0.1), " с после удара; козёл: ", Goat.NAMES[g.state])
	await wait(1.0)
	await snap("06_after")
	await close(g, "c4_after")
	print("[козёл-тест] ГОТОВО")
	get_tree().quit()
