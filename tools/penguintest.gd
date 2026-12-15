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
	await put(Vector3(mp.x, mp.y + 1.0, mp.z + 30.0))
	var s0 := 100.0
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
	# от 1-го лица: камера на высоте глаз героя на склоне, пингвин в 3 м впереди
	var eye: Vector3 = P0.pos - I.tdn * 3.0 + Vector3.UP * 0.97
	cam.global_position = eye
	cam.look_at(P0.pos + Vector3.UP * 0.1)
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
	# --- 10 пингвинов рядом: FPS
	PM.pgs[0].state = 0
	var cnt := 0
	for p in PM.pgs:
		if cnt >= 10:
			break
		if p.slide == 0 or cnt < PM.pgs.size():
			PM.force(p.id, 3, 1.0, s0 + cnt * 3.0, -4.0 + cnt * 0.9, 8.0, 0.0)
			p.frozen = true
			cnt += 1
	await wait(1.5)
	view(PM.pgs[0].pos, I, -8.0, 4.0, 3.0)
	await wait(1.0)
	print("пингвинов в кадре: ", cnt, " FPS=", Engine.get_frames_per_second())
	await snap("crowd")
	for p in PM.pgs:
		p.state = 0
	# --- удар: герой стоит на склоне, пингвин мчится сверху
	var hs := 150.0
	var hp: Vector3 = K.slide_point(0, hs / I.len, 0.0)
	await put(hp + Vector3.UP * 0.5)
	await wait(1.0)
	var pg = PM.force(0, 3, 0.0, hs - 22.0, 0.0, 9.0, 0.0)
	pg.frozen = false
	pg.vmax = 9.5
	pg.u_goal = 0.0
	var hp0 := H.global_position
	var seen_hit := false
	for i in 40:
		view(H.global_position, I, -7.0, 5.0, 3.0, 0.8)
		if i % 3 == 0:
			await snap("hit_%02d" % i)
		else:
			await wait(0.2)
		if pg.state == 5 and not seen_hit:
			seen_hit = true
			print("удар: v героя ", H.velocity.snapped(Vector3.ONE * 0.1), " knock_t ", snappedf(H.knock_t, 0.01))
		if seen_hit and i > 30:
			break
	var d3 := H.global_position - hp0
	print("героя унесло: вдоль склона ", snappedf(d3.dot(I.tdn), 0.1), " м, вбок ", snappedf(d3.dot(I.side), 0.1), " м; был удар: ", seen_hit)
	get_tree().quit()
