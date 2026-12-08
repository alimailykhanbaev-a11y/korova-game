extends Node
## Проверка йети в игре: YETILOG=1 Godot --path . [--write-movie f.avi --fixed-fps 30] -- --yetitest --shot=movie --seed=5 --pos=0,-300
## Камера следит за ближайшим йети: сбоку у ног, спереди, крупно ступни, потом герой подходит — йети смотрит на него.
## В консоль: «REC кадр» — с какого кадра начинается съёмка (обрезать видео), yeti … — насколько ноги в земле.
var main: Node3D
var cam := Camera3D.new()
var y: Node3D

func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout

func _ready() -> void:
	var H: CharacterBody3D = main.hero
	await wait(1.0)
	H.controls_enabled = false
	# йети появляется только после входа в Царство льда: ставим логово и йети сами и переходим к нему
	var dn: Array = main.place_den(main.entry_pass(H.global_position))
	if dn.size() == 2 and not main.chunks.FIXED.is_empty():
		var yp: Vector3 = main.chunks.FIXED[0][1]
		main.locations.load_around(yp, 150.0)
		H.global_position = Vector3(yp.x + 30.0, main.terrain.height_at(yp.x + 30.0, yp.z) + 0.5, yp.z)
		H.velocity = Vector3.ZERO
	for i in 40:
		var ys: Array = main.chunks.alive("yeti")
		if ys.size() > 0:
			ys.sort_custom(func(a, b): return a.global_position.distance_to(H.global_position) < b.global_position.distance_to(H.global_position))
			y = ys[0]
			break
		await wait(0.5)
	if y == null:
		print("yetitest: йети рядом нет, всего в мире ", main.chunks.total("yeti"))
		get_tree().quit()
		return
	print("yetitest: йети в мире ", main.chunks.total("yeti"), ", ближайший ", y.skel.global_position.round())
	# герой в стороне, чтобы не мешал
	var c: Vector3 = y.skel.global_position
	_put_hero(c + Vector3(70, 0, 0))
	main.locations.load_around(c, 120.0)
	await wait(3.0)
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	main.add_child(cam)
	cam.fov = 45
	cam.make_current()
	main.atmo.hour = 12.0
	_walk_to(18.0)
	print("REC ", Engine.get_frames_drawn())
	print("fps у йети ", Engine.get_frames_per_second())
	await _follow(7.0, PI / 2, 4.2, 0.9, 0.9)      # сбоку
	print("fps у йети (сбоку) ", Engine.get_frames_per_second())
	if OS.get_environment("YT_FPS") == "1":
		for yy in main.chunks.alive("yeti"):
			yy.body.visible = false
		await _follow(3.0, PI / 2, 4.2, 0.9, 0.9)
		print("fps без йети (сбоку) ", Engine.get_frames_per_second())
		for yy in main.chunks.alive("yeti"):
			yy.body.visible = true
		await _follow(3.0, PI / 2, 4.2, 0.9, 0.9)
		print("fps снова с йети ", Engine.get_frames_per_second())
	_walk_to(18.0)
	await _follow(6.0, 0.5, 5.5, 1.5, 1.3)         # спереди 3/4
	_walk_to(14.0)
	await _follow(5.0, 1.9, 2.2, 0.45, 0.25)       # крупно ступни
	# герой подходит
	y.target = Vector3.INF
	var cc: Vector3 = y.skel.global_position
	var side := Basis(Vector3.UP, y.yaw) * Vector3(sin(0.9), 0, cos(0.9))
	_put_hero(cc + side * 7.0)
	await _follow(7.0, 0.9, 7.5, 0.9, 1.4)
	print("REC_END ", Engine.get_frames_drawn(), " fps ", Engine.get_frames_per_second())
	get_tree().quit()

func _put_hero(p: Vector3) -> void:
	var H: CharacterBody3D = main.hero
	H.global_position = Vector3(p.x, main.terrain.height_at(p.x, p.z) + 0.3, p.z)
	H.velocity = Vector3.ZERO

## Задать йети цель впереди, на свободной дороге.
func _walk_to(dist: float) -> void:
	var c: Vector3 = y.skel.global_position
	for i in 24:
		var a: float = y.yaw + (i % 2 * 2 - 1) * (i / 2) * 0.3
		var p := c + Vector3(sin(a), 0, cos(a)) * dist
		p.y = main.terrain.height_at(p.x, p.z)
		if y._ok(p.x, p.z) and y._path_ok(c, p):
			y.target = p
			y.idle_t = 99.0
			return
	print("yetitest: некуда идти")

func _follow(dur: float, ang: float, dist: float, h: float, ly: float) -> void:
	var tt := 0.0
	while tt < dur:
		var c: Vector3 = y.skel.global_position
		c.y = y.hip_y - 1.02 * y.S
		var b := Basis(Vector3.UP, y.yaw)
		var ys: float = y.S
		var p: Vector3 = c + b * Vector3(sin(ang), 0, cos(ang)) * dist * ys
		var gy: float = main.terrain.height_at(p.x, p.z)
		cam.global_position = Vector3(p.x, maxf(c.y, gy) + h * y.S, p.z)
		cam.look_at(c + Vector3(0, ly * y.S, 0))
		await get_tree().process_frame
		tt += get_process_delta_time()
		if y.target == Vector3.INF and y.watch == null:
			_walk_to(15.0)
