extends Node
## Проверка горячих источников и порывов ветра на Крутых скалах (20.12.2026).
## -- --springtest=ПАПКА [--case=spring|gust] [--si=N] --seed=5 --hour=12
##   spring — герой у источника N: кадры крупно и издали, в воде (глубина), сколько греет.
##   gust   — герой на открытой полке: кадры позёмки перед ударом, насколько снесло; потом у стены.
var main: Node3D
var dir := ""
var case := "spring"
var si := 0
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout

func snap(n: String, cam_at: Vector3, look: Vector3, fov := 60.0) -> void:
	var cam := Camera3D.new()
	cam.far = 3000.0
	cam.fov = fov
	main.add_child(cam)
	cam.global_position = cam_at
	cam.look_at(look, Vector3.UP)
	var old := get_viewport().get_camera_3d()
	cam.make_current()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir + "/" + n + ".png")
	if old:
		old.make_current()
	cam.queue_free()

func space() -> void:
	for on in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = KEY_SPACE
		e.keycode = KEY_SPACE
		e.pressed = on
		Input.parse_input_event(e)
		await get_tree().process_frame
		await get_tree().process_frame

func _hide_ui() -> void:
	for c in main.get_children():
		if c is CanvasLayer:
			c.visible = false

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--case="):
			case = a.substr(7)
		if a.begins_with("--si="):
			si = a.substr(5).to_int()
	DirAccess.make_dir_recursive_absolute(dir)
	await wait(1.5)
	var T: Node3D = main.terrain
	print("[источники] всего ", T.springs.size(), ": ", T.springs.map(func(s: Dictionary) -> String: return "%s r=%.1f" % [Vector3i(s.p), s.r]))
	if T.springs.is_empty() or case == "diag":
		_diag(T)
		get_tree().quit()
		return
	main.survival.no_cold = case == "gust"
	get_window().size = Vector2i(1600, 900)
	var s: Dictionary = T.springs[mini(si, T.springs.size() - 1)]
	var c: Vector3 = s.p
	main._jump(Vector2(c.x + s.r + 4.0, c.z))
	for k in 60:
		if T.ready_at(c.x, c.z) and main.locations.near_ready(Vector3(c.x, 0, c.z), 120.0):
			break
		await wait(0.2)
	await wait(1.0)
	var wt := 0.0
	while (main.hero.in_scene or main.crossing) and wt < 30.0:
		await space()          # пропустить сценку входа в локацию
		await wait(0.5)
		wt += 0.5
	await wait(3.0)
	main.hero.controls_enabled = true
	_hide_ui()
	var H: CharacterBody3D = main.hero
	H.set_first_person(false)
	await call("_" + case, T, s)
	get_tree().quit()

func _spring(T: Node3D, s: Dictionary) -> void:
	var c: Vector3 = s.p
	var r: float = s.r
	var H: CharacterBody3D = main.hero
	# рельеф вокруг: ровно ли (берег) и чаша
	var ring := []
	for i in 8:
		var a := TAU * i / 8.0
		ring.append(snappedf(T.height_at(c.x + cos(a) * (r + 1.5), c.z + sin(a) * (r + 1.5)) - c.y, 0.01))
	print("[источники] берег (r+1.5) относительно воды: ", ring, " дно в середине: ", snappedf(T.height_at(c.x, c.z) - c.y, 0.01))
	H.visible = false
	await snap("01_close", c + Vector3(r + 3.0, 1.7, r + 2.0), c + Vector3(0, 0.2, 0))
	await snap("02_close_low", c + Vector3(-r - 2.2, 0.9, 0.6), c + Vector3(0, 0.3, 0))
	await snap("03_top", c + Vector3(0.5, r * 2.5 + 3.0, r + 3.0), c)
	await snap("04_far", c + Vector3(28.0, 14.0, 22.0), c + Vector3(0, 1.0, 0))
	await snap("05_far2", c + Vector3(-45.0, 22.0, 30.0), c + Vector3(0, 1.0, 0))
	# герой заходит в воду
	H.visible = true
	main.survival.no_cold = false
	H.global_position = c + Vector3(0, 0.6, 0)
	H.velocity = Vector3.ZERO
	await wait(1.5)
	print("[источники] герой в воде: ноги на ", snappedf(H.global_position.y - c.y, 0.01), " от берега, вода на ", T.SPRING_LIP, ", по пояс? ", snappedf(c.y + T.SPRING_LIP - H.global_position.y, 0.01), " м воды")
	main.survival.warmth = 40.0
	var w0: float = main.survival.warmth
	await wait(3.0)
	print("[источники] тепло за 3 с в воде: ", snappedf(w0, 0.1), " → ", snappedf(main.survival.warmth, 0.1), " у огня: ", main.survival.near_fire)
	await snap("06_hero_in", c + Vector3(r + 2.5, 1.6, 1.5), H.global_position + Vector3(0, 0.6, 0))
	H.global_position = c + Vector3(r + 3.5, 0.6, 0)
	await wait(1.0)
	main.survival.warmth = 40.0
	await wait(3.0)
	print("[источники] тепло за 3 с рядом (", r + 3.5, " м): 40 → ", snappedf(main.survival.warmth, 0.1))

func _gust(T: Node3D, s: Dictionary) -> void:
	var c: Vector3 = s.p
	var H: CharacterBody3D = main.hero
	var G: Node3D = main.gust
	# открыто: на берегу источника
	var ang := 2.81
	var p0 := c + Vector3(s.r + 1.5, 0.3, 0)
	H.global_position = p0
	H.velocity = Vector3.ZERO
	await wait(1.0)
	p0 = H.global_position
	G.wait = 999.0
	G.start(ang)
	var dirv: Vector3 = G.dir
	var back := p0 - dirv * 6.0 + Vector3(0, 2.4, 0) + dirv.cross(Vector3.UP) * 3.0
	await wait(1.4)
	await snap("01_warn", back, p0 + dirv * 4.0 + Vector3(0, 0.4, 0), 65.0)
	await wait(0.9)
	await snap("02_warn_late", back, p0 + dirv * 4.0 + Vector3(0, 0.4, 0), 65.0)
	await wait(0.5)
	await snap("03_blow", back, p0 + dirv * 4.0 + Vector3(0, 0.4, 0), 65.0)
	await wait(2.0)
	var moved := H.global_position - p0
	print("[порыв] открыто: снесло на ", snappedf(Vector2(moved.x, moved.z).length(), 0.01), " м по ветру ", snappedf(Vector2(moved.x, moved.z).dot(Vector2(dirv.x, dirv.z)), 0.01), " укрытие=", snappedf(G.shelter, 0.01))
	# у стены: ищем место, где с наветренной стороны земля выше головы
	var wall := Vector3.INF
	for k in 400:
		var a := k * 0.37
		var q := c + Vector3(cos(a), 0, sin(a)) * (5.0 + k * 0.15)
		var y: float = T.height_at(q.x, q.z)
		if T.normal_at(q.x, q.z).y > 0.9 and T.height_at(q.x - dirv.x * 1.0, q.z - dirv.z * 1.0) > y + 1.6 and T.height_at(q.x + dirv.x * 1.0, q.z + dirv.z * 1.0) > y - 0.5:
			wall = Vector3(q.x, y + 0.3, q.z)
			break
	if wall == Vector3.INF:
		print("[порыв] стену рядом не нашли")
		return
	H.global_position = wall
	H.velocity = Vector3.ZERO
	await wait(1.0)
	p0 = H.global_position
	G.start(ang)
	await wait(G.WARN + 0.5)
	var sh: float = G.shelter
	await wait(2.0)
	moved = H.global_position - p0
	print("[порыв] у стены: снесло на ", snappedf(Vector2(moved.x, moved.z).length(), 0.01), " м, укрытие=", snappedf(sh, 0.01))
	await snap("04_wall", p0 + dirv * 4.0 + Vector3(0, 2.0, 0) + dirv.cross(Vector3.UP) * 2.0, p0 + Vector3(0, 0.6, 0))

func _diag(T: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	var cnt := {"loc": 0, "mask": 0, "spread<0.9": 0, "spread<1.5": 0, "spread<2.5": 0, "n<0.55": 0}
	var chunks := 0
	for cz in 16:
		for cx in 16:
			var o := Vector2(-T.HALF + cx * 250.0, T.Z_NORTH + cz * 250.0)
			if not T.is_mountains(T.location_at(o.x + 125.0, o.y + 125.0)):
				continue
			chunks += 1
			for k in 160:
				var p := o + Vector2(rng.randf_range(20.0, 230.0), rng.randf_range(20.0, 230.0))
				if not T.is_mountains(T.location_at(p.x, p.y)):
					continue
				cnt.loc += 1
				if T.crag_mask(p.x, p.y) < 0.5:
					continue
				cnt.mask += 1
				if T.raw_normal(p.x, p.y).y < 0.55:
					cnt["n<0.55"] += 1
					continue
				var y0: float = T.fine_height(p.x, p.y)
				var lo := y0
				var hi := y0
				for ring: float in [2.0, 4.6]:
					for i in 10:
						var a := TAU * i / 10.0
						var h: float = T.fine_height(p.x + cos(a) * ring, p.y + sin(a) * ring)
						lo = minf(lo, h)
						hi = maxf(hi, h)
				var sp := hi - lo
				if sp < 0.9: cnt["spread<0.9"] += 1
				if sp < 1.5: cnt["spread<1.5"] += 1
				if sp < 2.5: cnt["spread<2.5"] += 1
	print("[источники-диаг] чанков гор ", chunks, " ", cnt)
