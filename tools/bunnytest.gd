extends Node
## Проверка зайчика: -- --bunnytest --shot=movie --seed=5 --nocold --hour=13 [BT_OUT=папка для снимков]
var main: Node3D
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout
func snap(nm: String) -> void:
	if OS.has_environment("BT_OUT"):
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OS.get_environment("BT_OUT") + "/" + nm + ".png")
func put(p: Vector2, yaw: float) -> void:
	var H: CharacterBody3D = main.hero
	H.model.visible = false
	H.global_position = Vector3(p.x, main.terrain.height_at(p.x, p.y) + 0.3, p.y)
	H.velocity = Vector3.ZERO
	H.cam_yaw = yaw
func look_yaw(from: Vector2, to: Vector2) -> float:
	return atan2(-(to.x - from.x), -(to.y - from.y))
func aim_snap(e: Dictionary, nm: String, d: float) -> void:
	var bp: Vector2 = e.pos
	var hp := bp + Vector2(0, 1) * d
	put(hp, 0.0)
	main.hero.cam_pitch = -0.12 if d > 3.0 else -0.3
	await wait(0.12)
	await snap(nm)
func cam_shots(e: Dictionary) -> void:
	# крупные кадры свободной камерой: сбоку, спереди, в прыжке
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.fov = 45.0
	cam.make_current()
	var n := e.node as Node3D
	var f := Vector3(sin(e.yaw), 0, cos(e.yaw))
	var r := Vector3(f.z, 0, -f.x)
	var c := n.global_position + Vector3(0, 0.25, 0)
	cam.global_position = c + r * 1.1 + Vector3(0, 0.1, 0)
	cam.look_at(c)
	await wait(0.2)
	await snap("c1_side")
	cam.global_position = c + f * 1.1 + Vector3(0, 0.15, 0)
	cam.look_at(c)
	await wait(0.2)
	await snap("c2_front")
	# прыжок: ставим состояние HOP
	var pos: Vector2 = e.pos
	var to: Vector2 = pos - Vector2(f.x, f.z) * 1.5
	e.hp = Vector2(1e6, 1e6)
	main.bunnies._go(e, to)
	e.state = 1
	e.after = 0
	for i in 3:
		await wait(0.14)
		f = Vector3(sin(e.yaw), 0, cos(e.yaw))
		r = Vector3(f.z, 0, -f.x)
		cam.global_position = n.global_position + r * 1.6 + Vector3(0, 0.3, 0)
		cam.look_at(n.global_position + Vector3(0, 0.25, 0))
		await snap("c3_hop%d" % i)
	cam.queue_free()

# ---------- кадры движения: боковая камера, замедление, снимок по условию ----------
var mcam: Camera3D
var cam_fwd := 0.0       # > 0 — крупно на передние лапы (смещение камеры вперёд, м)
var gt := 0.0            # игровое время внутри watch (с учётом замедления)
func hide_ui() -> void:
	for c in main.get_children():
		if c is CanvasLayer:
			c.visible = false
func follow(e: Dictionary, dist: float) -> void:
	if mcam == null:
		mcam = Camera3D.new()
		mcam.fov = 38.0
		main.add_child(mcam)
		mcam.make_current()
	var y: float = e.hop_yaw if (e.state == 1 and e.has("hop_yaw")) else e.yaw
	var r := Vector3(cos(y), 0, -sin(y))
	var pp: Vector2 = e.pos
	var g := Vector3(pp.x, main.terrain.height_at(pp.x, pp.y), pp.y)
	var f := Vector3(sin(y), 0, cos(y)) * cam_fwd
	var up := Vector3(0, e.lift, 0)
	mcam.global_position = g + f + up + r * dist + Vector3(0, 0.28 if cam_fwd == 0.0 else 0.16, 0)
	mcam.look_at(g + f + up + Vector3(0, 0.2 if cam_fwd == 0.0 else 0.13, 0))
## rules: [[имя, Callable]] — снимок, когда условие впервые истинно; выход — когда все сняты, stop() истинно или кадры кончились.
func watch(e: Dictionary, rules: Array, max_frames: int, dist: float, pre: Callable, stop: Callable) -> void:
	var done := {}
	Engine.time_scale = 0.3
	for i in max_frames:
		await get_tree().process_frame
		gt += get_process_delta_time()
		if pre.is_valid():
			pre.call()
		follow(e, dist)
		await RenderingServer.frame_post_draw
		for r in rules:
			if not done.has(r[0]) and r[1].call():
				done[r[0]] = true
				get_viewport().get_texture().get_image().save_png(OS.get_environment("BT_OUT") + "/" + r[0] + ".png")
				print("КАДР ", r[0], " состояние=", e.state, " фаза=", e.hph, " lift=", snappedf(e.lift, 0.01), " зазоры_см=", gaps(e))
		if done.size() >= rules.size() or (stop.is_valid() and stop.call()):
			break
	Engine.time_scale = 1.0
	print("watch: снято ", done.keys(), " из ", rules.size())
func hop_k(e: Dictionary) -> float:
	return e.hph_t / (0.26 + 0.05 * e.hop_len)
func trail(e: Dictionary, d: Vector2) -> void:
	var bp: Vector2 = e.pos
	put(bp - d * 6.0, look_yaw(bp - d * 6.0, bp))
func clear_dir(e: Dictionary) -> Vector2:
	var bp: Vector2 = e.pos
	for a in 16:
		var d := Vector2(0, 1).rotated(a * TAU / 16.0)
		var ok := true
		for k in range(1, 9):
			if main.bunnies._blocked(e, bp + d * k * 1.6, 0.9):
				ok = false
		if ok:
			return d
	return Vector2(0, 1)
func reset_bunny(e: Dictionary) -> void:
	e.state = 0
	e.pause = 0.0
	e.ser = 0
	e.prev_chain = false
	e.ate = false
	e.cool = 3.0
	e.pos = e.home
	e.lift = 0.0
	e.gave = false
	e.idle_k = -1
	e.idle_n = 100.0
func motion_hop(e: Dictionary) -> void:
	hide_ui()
	reset_bunny(e)
	e.gave = true            # пробные пробежки не должны раздавать ветки
	var d := clear_dir(e)
	var bp: Vector2 = e.pos
	e.yaw = atan2(d.x, d.y) + 1.2        # чтобы был и поворот на месте
	e.dest = bp + d * 13.0
	e.base = e.hn
	e.state = 2
	var rules := [
		["m_crouch", func(): return e.state == 1 and e.hph == 1 and e.hph_t >= 0.08],
		["m_apex", func(): return e.state == 1 and e.hph == 2 and hop_k(e) > 0.42 and hop_k(e) < 0.52],
		["m_land", func(): return e.state == 1 and e.hph == 3 and e.hph_t >= 0.03],
		["m_series2_apex", func(): return e.state == 1 and e.hph == 2 and e.hn - e.base >= 2 and hop_k(e) > 0.42],
		["m_stand", func(): return e.state == 2 and e.pause > 0.2 and e.col > 0.9],
	]
	await watch(e, rules, 4000, 1.5, func(): trail(e, d), func(): return e.state == 3)
	reset_bunny(e)
## Зазоры над землёй (см): задняя L, задняя R, передняя L, передняя R, корпус.
func gaps(e: Dictionary) -> Array:
	var B: Node3D = main.bunnies
	var out := [1e9, 1e9, 1e9, 1e9, 1e9]
	var body := e.body as Node3D
	var n := e.node as Node3D
	for i in e.pts.size():
		var w: Vector3 = n.transform * (body.transform * (e.pts[i] - Vector3(0, B.PIV, 0)))
		var g: int = B._rig.groups[i]
		out[g] = minf(out[g], (w.y - main.terrain.height_at(w.x, w.z)) * 100.0)
	for g in 5:
		out[g] = snappedf(out[g], 0.1)
	return out

## Боковые крупные кадры лапок (l_*.png).
## Зайчик на самом ровном месте с чистой дорожкой — чтобы боковые кадры не заслонял склон.
func flat_bunny() -> Dictionary:
	var best: Dictionary = {}
	var bn := 0.0
	for c: Dictionary in main.bunnies.list:
		var p: Vector2 = c.home
		var d := clear_dir(c)
		var side := Vector2(d.y, -d.x)
		var ny := 1.0
		for q: Vector2 in [p, p + d, p + d * 2.0, p + side * 1.5, p + side * 0.8, p - side * 0.8]:
			ny = minf(ny, main.terrain.normal_at(q.x, q.y).y)
		var open: bool = not main.bunnies._blocked(c, p + d * 1.5, 0.9) and not main.bunnies._blocked(c, p + side * 1.6, 0.4) and not main.bunnies._blocked(c, p, 0.9)
		if open and ny > bn and p.distance_to(main.bunnies.list[0].home) < 400.0:
			bn = ny
			best = c
	print("РОВНОЕ МЕСТО: normal.y=", bn)
	return best

func motion_legs(e: Dictionary) -> void:
	hide_ui()
	reset_bunny(e)
	var d := clear_dir(e)
	var bp: Vector2 = e.pos
	e.yaw = atan2(d.x, d.y)
	await wait(0.4)
	await watch(e, [["l_sit", func(): return e.state == 0]], 100, 1.45, func(): e.idle_n = 100.0, Callable())
	main.bunnies._go(e, bp + d * 1.7)
	e.hp = Vector2(1e6, 1e6)
	e.state = 1
	e.after = 0
	var rules := [
		["l_crouch", func(): return e.state == 1 and e.hph == 1 and e.hph_t >= e.pre_dur - 0.02],
		["l_push", func(): return e.state == 1 and e.hph == 2 and hop_k(e) >= 0.14 and hop_k(e) < 0.3],
		["l_apex", func(): return e.state == 1 and e.hph == 2 and hop_k(e) >= 0.45],
		["l_touch", func(): return e.state == 1 and e.hph == 2 and hop_k(e) >= 0.92],
		["l_land", func(): return e.state == 1 and e.hph == 3 and e.hph_t >= 0.08],
	]
	await watch(e, rules, 2000, 1.7, func(): e.idle_n = 100.0, func(): return e.state == 0)
	# ещё прыжок: крупно передние лапы
	reset_bunny(e)
	e.yaw = atan2(d.x, d.y)
	main.bunnies._go(e, bp + d * 1.7)
	e.hp = Vector2(1e6, 1e6)
	e.state = 1
	e.after = 0
	cam_fwd = 0.12
	var front := []
	for r: Array in rules:
		if r[0] in ["l_push", "l_apex", "l_touch"]:
			front.append([str(r[0]).replace("l_", "lf_"), r[1]])
	await watch(e, front, 2000, 0.85, func(): e.idle_n = 100.0, func(): return e.state == 0)
	cam_fwd = 0.0
	for k: Array in [[0, "l_stand", 2.0, "col"], [1, "l_wash", 2.0, "wash"]]:
		reset_bunny(e)
		e.cool = 50.0
		e.idle_k = k[0]
		e.idle_c = 0.0
		e.idle_d = k[2]
		var key: String = k[3]
		await watch(e, [[k[1], func(): return e[key] > 0.98 and e.idle_c > 0.6]], 1500, 1.45, Callable(), Callable())
	reset_bunny(e)

func motion_trunk(e: Dictionary) -> void:
	reset_bunny(e)
	e.gave = true
	var bp: Vector2 = e.pos
	var best: Array = []
	var bd := 1e9
	for o: Array in e.obs:
		var dd: float = (o[0] as Vector2).distance_to(bp)
		if dd > 6.0 and dd < bd and o[1] > 0.3:
			bd = dd
			best = o
	if best.is_empty():
		return
	var tp: Vector2 = best[0]
	var rad: float = best[1]
	var d := (tp - bp).normalized()
	e.pos = tp - d * (rad + 3.5)
	e.yaw = atan2(d.x, d.y)
	e.dest = tp + d * (rad + 3.0)
	e.state = 2
	e.after = 2
	print("СТВОЛ радиус ", rad, " зайчик от ствола ", (e.pos as Vector2).distance_to(tp))
	var rules := [["m_trunk", func():
		for o: Array in e.obs:
			if (o[0] as Vector2).distance_to(e.pos) < o[1] + 0.9 and e.state == 1 and e.hph >= 2:
				return true
		return false]]
	await watch(e, rules, 4000, 1.6, func(): trail(e, d), func(): return e.state == 3)
	reset_bunny(e)

## FPS рядом с зайцами: 40 штук в кадре — сидят, потом прыгают.
func fps_test() -> void:
	var B: Node3D = main.bunnies
	var c: Vector2 = B.list[0].home
	var n := mini(40, B.list.size())
	for i in n:
		var e: Dictionary = B.list[i]
		e.pos = c + Vector2((i % 8 - 3.5) * 0.9, (i / 8 - 2) * 0.9)
		e.home = e.pos
		e.cool = 1000.0
		e.yaw = 0.0
		e.erase("placed")
	put(c + Vector2(0, 14.0), look_yaw(c + Vector2(0, 14.0), c))
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.make_current()
	var g := Vector3(c.x, main.terrain.height_at(c.x, c.y), c.y)
	cam.global_position = g + Vector3(0, 2.6, 6.5)
	cam.look_at(g)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	await wait(3.0)
	for mode in ["сидят", "прыгают"]:
		var t0 := Time.get_ticks_usec()
		var frames := 0
		var cpu := 0.0
		while Time.get_ticks_usec() - t0 < 6000000:
			if mode == "прыгают":
				for i in n:
					var e: Dictionary = B.list[i]
					if e.state == 0:
						var to: Vector2 = e.home if (e.pos as Vector2).distance_to(e.home) > 0.3 else e.home + Vector2(0, 0.6)
						e.hp = Vector2(1e6, 1e6)
						B._go(e, to)
						e.state = 1
						e.after = 0
						e.cool = 1000.0
			await get_tree().process_frame
			frames += 1
			cpu += Performance.get_monitor(Performance.TIME_PROCESS)
		var sec := (Time.get_ticks_usec() - t0) / 1000000.0
		print("FPS (%d зайцев %s): %.1f, process %.2f мс" % [n, mode, frames / sec, cpu / frames * 1000.0])
	await snap("fps_view")

func _ready() -> void:
	await wait(3.0)
	var H: CharacterBody3D = main.hero
	H.model.visible = false
	var S: Node = main.survival
	var B: Node3D = main.bunnies
	var l := 1
	for k in main.terrain.loc_count():
		if main.terrain.is_snow_forest(k):
			l = k
	main.locations.load_now(l)
	main.locations.advance(l)
	await wait(2.0)
	print("ЗАЙЧИКОВ в локации %d: %d" % [l, B.list.size()])
	if B.list.is_empty():
		get_tree().quit()
		return
	if OS.has_environment("BT_FPS"):
		await fps_test()
		get_tree().quit()
		return
	if OS.has_environment("BT_LEGS"):      # короткий прогон: только крупные кадры лапок
		var lb := flat_bunny()
		var lp: Vector2 = lb.home
		put(lp + Vector2(0, 14), look_yaw(lp + Vector2(0, 14), lp))
		await wait(3.0)
		await motion_legs(lb)
		get_tree().quit()
		return
	var e: Dictionary = B.list[0]
	var bp: Vector2 = e.pos
	var side := Vector2(0, 1)
	var hp := bp + side * 12.0
	H.set_first_person(true)
	put(hp, look_yaw(hp, bp))
	H.spring.spring_length = 3.0
	await wait(1.5)
	await aim_snap(e, "1_far", 7.0)
	await wait(1.5)
	await aim_snap(e, "2_sit", 4.5)
	await wait(1.5)
	await aim_snap(e, "3_close", 2.2)
	bp = e.pos
	hp = bp + Vector2(1.9, 0)
	put(hp, look_yaw(hp, bp))
	main.hero.cam_pitch = -0.2
	await wait(0.3)
	await snap("3b_side")
	await cam_shots(e)
	if mcam == null:
		pass
	var fb := flat_bunny()
	if not fb.is_empty():
		e = fb                     # все крупные кадры и кормление — на ровном месте
		var fp: Vector2 = fb.home
		put(fp + Vector2(0, 14), look_yaw(fp + Vector2(0, 14), fp))
		await wait(3.0)
		await motion_legs(fb)
	await motion_hop(e)
	await motion_trunk(e)
	if mcam != null:
		mcam.queue_free()
		mcam = null
	await wait(1.5)
	# бросаем ягоду рядом с зайчиком (как после Q), сами стоим далеко
	bp = e.pos
	hp = bp + side * 11.0
	put(hp, look_yaw(hp, bp))
	H.set_first_person(true)
	H.spring.spring_length = 3.0
	await wait(2.5)
	bp = e.pos
	var at := Vector3(bp.x + 1.8, 0, bp.y + 1.2)
	at.y = main.terrain.height_at(at.x, at.z)
	main.berries.add_thrown(at, main.terrain.normal_at(at.x, at.z), 0.5)
	print("ЯГОДА брошена, зайчик в %.1f м от игрока" % bp.distance_to(hp))
	await snap("4_thrown")
	var tt := 0.0
	gt = 0.0
	e.cool = 0.0
	var eat_rules := [
		["l_step", func(): return e.state == 5 and e.pause <= 0.0 and e.lift > 0.008],
		["l_eat", func(): return e.state == 6 and not e.ate and e.eatw > 0.98],
		["l_joy", func(): return e.state == 7 and e.lift > 0.3],
		["m_come", func(): return e.state == 1 and e.after == 5 and e.hph == 2 and hop_k(e) > 0.42],
		["m_eat", func(): return e.state == 6 and not e.ate and e.eatw > 0.95],
		["m_eat_up", func(): return e.state == 6 and e.ate and e.eatw < 0.5],
		["m_joy_crouch", func(): return e.state == 7 and e.joy > 0.2 and e.sy < 0.97],
		["m_joy_apex", func(): return e.state == 7 and e.lift > 0.38],
		["m_joy_land", func(): return e.state == 7 and e.joy > 0.9 and e.lift < 0.01 and e.sy < 0.97],
	]
	await watch(e, eat_rules, 6000, 1.7, Callable(), func(): return e.fed and e.state == 2)
	if mcam != null:
		mcam.queue_free()
		mcam = null
	H.set_first_person(true)
	tt = gt
	print("НАКОРМЛЕН=", e.fed, " за ", tt, " с; ветки: ", e.sticks)
	H.set_first_person(true)
	var fuel0: int = main.fuel.items.size()
	await wait(0.25)
	await snap("5_fed")
	await wait(0.35)
	await snap("5_joy")
	# идём за зайчиком
	var t := 0.0
	var shots := 0
	while t < 40.0 and not e.gave:
		await wait(0.25)
		t += 0.25
		bp = e.pos
		var dest: Vector2 = e.dest
		var dir := (dest - bp).normalized() if bp.distance_to(dest) > 0.5 else Vector2(0, 1)
		hp = bp - dir * 4.5
		if e.state == 3:
			hp = bp - dir * 4.0
		put(hp, look_yaw(hp, bp))
		H.spring.spring_length = 3.0
		if int(t * 4.0) % 24 == 0 and shots < 3:
			shots += 1
			await snap("6_run%d" % shots)
	print("ВЕТКИ появились: ", e.gave, " охапок добавилось: ", main.fuel.items.size() - fuel0, " за ", t, " с; расстояние зайчика от дома ", (e.pos as Vector2).distance_to(e.home))
	await wait(0.6)
	var c := Vector2.ZERO
	for s: Vector2 in e.sticks:
		c += s
	c /= e.sticks.size()
	var hp2: Vector2 = c + ((e.home as Vector2) - c).normalized() * 6.0
	put(hp2, look_yaw(hp2, c))
	await wait(0.8)
	await snap("7_sticks")
	await wait(4.0)
	await snap("8_back")
	print("ПОСЛЕ: состояние=", e.state, " сохранение=", B.state())
	var dist: float = (e.pos as Vector2).distance_to(e.home)
	print("ДОМОЙ: до дома ", dist)
	get_tree().quit()
