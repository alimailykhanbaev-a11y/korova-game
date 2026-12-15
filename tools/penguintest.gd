extends Node
## Проверка пингвинов: Godot --path . -- --penguintest=.shots --seed=5 --pos=0,-700 --shot=movie
## Фиксированные позы (ходьба, лечь, скольжение, встать, кувырок) спереди/сбоку/от 1-го лица, потом удар героя на склоне.
## Кадры: <папка>/penguin_*.png
var main: Node3D
var dir := ""
var cam: Camera3D
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout
func snap(n: String) -> void:
	await wait(0.25)
	RenderingServer.force_draw()
	get_viewport().get_texture().get_image().save_png(dir + "/penguin_" + n + ".png")
func put(p: Vector3) -> void:
	main.locations.load_around(p, 80.0)
	for i in 100:
		if main.terrain.ready_at(p.x, p.z):
			break
		await wait(0.1)
	main.hero.global_position = p
	main.hero.velocity = Vector3.ZERO
## камера в системе склона: a — вдоль спуска (вперёд), b — вбок, c — вверх; смотрит на точку + look_up
func view(at: Vector3, I: Dictionary, a: float, b: float, c: float, look_up := 0.25) -> void:
	cam.global_position = at + I.tdn * a + I.side * b + Vector3.UP * c
	cam.look_at(at + Vector3.UP * look_up)
func _ready() -> void:
	await wait(9.0)
	DirAccess.make_dir_recursive_absolute(dir)
	var T: Node3D = main.terrain
	var H: CharacterBody3D = main.hero
	var PM: Node3D = main.penguins
	if PM == null or PM.pgs.is_empty():
		print("пингвинов нет (склонов ", T.slides.size(), ")")
		get_tree().quit()
		return
	H.controls_enabled = false
	cam = Camera3D.new()
	cam.far = 2000.0
	cam.fov = 60.0
	add_child(cam)
	cam.make_current()
	for p in PM.pgs:
		p.frozen = true
		p.state = 0
	var S: Dictionary = T.slides[0]
	var I: Dictionary = PM.info[0]
	var K: Node3D = main.locations.kingdom
	var mp: Vector3 = K.slide_point(0, 0.3, 0.0)
	await put(Vector3(mp.x + I.side.x * 14.0, mp.y + 2.0, mp.z + I.side.z * 14.0))
	var s0 := 40.0
	var P0 = PM.force(0, 1, 0.0, s0, 0.0, 0.5, 0.0)
	# --- ходьба: 3 кадра сбоку и спереди
	for k in 3:
		var t := 0.15 * k
		PM.force(0, 1, t, s0, 0.0, 0.5, PI * 0.5)       # идёт поперёк склона (вбок)
		await wait(0.1)
		view(P0.pos, I, 0.0, 2.2, 0.55)
		await snap("walk%d_side" % k)
	PM.force(0, 1, 0.45, s0, 0.0, 0.5, 0.0)
	await wait(0.1)
	view(P0.pos, I, -2.0, 0.5, 0.7)                     # перед ним (он идёт вниз, мы ниже по склону... спереди)
	view(P0.pos, I, 2.0, 0.4, 0.7)
	await snap("walk_front")
	# --- лечь
	for t in [0.1, 0.3, 0.42, 0.5, 0.7]:
		PM.force(0, 2, t, s0, 0.0, 0.0, 0.0)
		await wait(0.1)
		view(P0.pos, I, 0.0, 1.8, 0.45)
		await snap("lie_%03d_side" % int(t * 100))
	# --- скольжение
	PM.force(0, 3, 1.0, s0, 0.0, 9.0, 0.0)
	await wait(0.1)
	view(P0.pos, I, 0.0, 1.8, 0.45)
	await snap("slide_side")
	view(P0.pos, I, 2.5, 0.3, 0.8)
	await snap("slide_front")
	view(P0.pos, I, -3.0, 0.0, 1.0)
	await snap("slide_back")
	view(P0.pos, I, 10.0, 3.0, 2.5)
	await snap("slide_far10m")
	view(P0.pos, I, 0.0, 1.3, 0.12, 0.1)
	await snap("slide_ice_level")
	# от 1-го лица: камера на высоте глаз героя на склоне, пингвин в 3 м впереди
	var eye: Vector3 = P0.pos + I.tdn * 3.0 + Vector3.UP * 0.97
	cam.global_position = eye
	cam.look_at(P0.pos + Vector3.UP * 0.15)
	await snap("slide_firstperson")
	# --- встать
	for t in [0.1, 0.4, 0.55, 0.75, 1.0]:
		PM.force(0, 4, t, s0, 0.0, 0.0, 0.0)
		await wait(0.1)
		view(P0.pos, I, 0.0, 1.8, 0.45)
		await snap("stand_%03d_side" % int(t * 100))
	# --- кувырок после удара
	for t in [0.04, 0.2, 0.35, 0.5, 0.9]:
		PM.force(0, 5, t, s0, 0.0, 6.0, 0.0)
		await wait(0.1)
		view(P0.pos, I, 0.0, 2.5, 0.8)
		await snap("tumble_%03d_side" % int(t * 100))
	# --- 10 пингвинов рядом: FPS, видны все
	var cnt := 0
	for p in PM.pgs:
		if cnt >= 10:
			break
		p.slide = 0
		PM.force(p.id, 3, 1.0, 20.0 + (cnt % 5) * 5.0, -3.0 + (cnt / 5) * 6.0, 8.0, 0.0)
		cnt += 1
	await wait(1.5)
	var mid: Vector3 = K.slide_point(0, 0.45, 0.0)
	view(K.slide_point(0, 0.3, 0.0), I, -14.0, 0.0, 6.0, 0.5)
	await wait(1.0)
	print("пингвинов в кадре: ", cnt, " FPS=", Engine.get_frames_per_second())
	await snap("crowd")
	for p in PM.pgs:
		p.state = 0
		p.frozen = true
	# --- удар: герой стоит на склоне, пингвин мчится сверху; неподвижная боковая камера, кадр каждые 0.05 с
	for fr in [0.5, 0.7]:
		await run_hit(fr, I, K, PM, H, "%d" % int(fr * 100))
	get_tree().quit()
func run_hit(frac: float, I: Dictionary, K: Node3D, PM: Node3D, H: CharacterBody3D, tag: String) -> void:
	var hp: Vector3 = K.slide_point(0, frac, 0.0)
	var hs: float = frac * I.len
	await put(hp + Vector3.UP * 0.5)
	await wait(1.0)
	var pg = PM.pgs[0]
	pg.slide = 0
	PM.force(0, 3, 0.0, maxf(hs - 22.0, 0.5), 0.0, 1.0, 0.0)
	pg.frozen = false
	pg.vmax = 9.5
	pg.u_goal = 0.0
	var hp0 := H.global_position
	var cam_at: Vector3 = hp + I.side * 10.0 + Vector3.UP * 2.0
	cam.global_position = cam_at
	cam.look_at(hp - I.tdn * 3.0 + Vector3.UP * 1.0)
	var hit_t := -1.0
	var frames := 0
	var maxy := 0.0
	var vy := 0.0
	var t0 := Time.get_ticks_msec() / 1000.0
	while Time.get_ticks_msec() / 1000.0 - t0 < 12.0:
		await get_tree().process_frame
		cam.look_at(H.global_position + Vector3.UP * 0.8)
		maxy = maxf(maxy, H.global_position.y - hp0.y)
		if pg.state == 5 and hit_t < 0.0:
			hit_t = Time.get_ticks_msec() / 1000.0
			vy = H.velocity.y
			print("удар ", tag, "%: v героя ", H.velocity.snapped(Vector3.ONE * 0.1))
		if hit_t > 0.0 and frames % 3 == 0 and frames < 16:
			var br: Node3D = main.brazier.pivot
			print("  [рука] кадр ", frames, " рука-герой ", (H.hold_xf.origin - H.global_position).snapped(Vector3.ONE * 0.01), " жаровня-рука ", (br.global_position - H.hold_xf.origin).snapped(Vector3.ONE * 0.01), " видна ", br.visible, " holding ", H.holding, " velocity ", H.velocity.snapped(Vector3.ONE * 0.1))
		if hit_t > 0.0:
			if Time.get_ticks_msec() / 1000.0 - hit_t > 1.6 or frames >= 16:
				break
			if (Time.get_ticks_msec() / 1000.0 - hit_t) >= frames * 0.1:
				RenderingServer.force_draw()
				get_viewport().get_texture().get_image().save_png(dir + "/penguin_hit%s_%02d.png" % [tag, frames])
				frames += 1
	await wait(1.5)
	var d3 := H.global_position - hp0
	print("удар ", tag, "%: унесло вдоль склона ", snappedf(d3.dot(I.tdn), 0.1), " м, макс. подъём ", snappedf(maxy, 0.1), " м, v.y при ударе ", snappedf(vy, 0.1), "; был удар: ", hit_t > 0.0)
	pg.state = 0
	pg.frozen = true
