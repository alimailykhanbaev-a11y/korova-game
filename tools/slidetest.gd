extends Node
## Проверка ледяных склонов: Godot --path . -- --slidetest=папка_снимков --seed=5 --pos=0,-700 --shot=movie
## Печатает склоны, идёт пешком вверх и вниз по первому, стоит без ввода, делает снимки.
var main: Node3D
var dir := ""
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout
func snap(n: String) -> void:
	await wait(0.5)
	main.place_title.visible = false
	await wait(0.2)
	RenderingServer.force_draw()
	get_viewport().get_texture().get_image().save_png(dir + "/" + n + ".png")
func key(k: Key, on: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = on
	Input.parse_input_event(e)
func yaw_of(d: Vector2) -> float:
	return atan2(-d.x, -d.y)
func put(p: Vector3) -> void:
	main.locations.load_around(p, 80.0)
	for i in 100:
		if main.terrain.ready_at(p.x, p.z):
			break
		await wait(0.1)
	main.hero.global_position = p
	main.hero.velocity = Vector3.ZERO
func _ready() -> void:
	await wait(3.0)
	var T: Node3D = main.terrain
	var H: CharacterBody3D = main.hero
	H.controls_enabled = true
	DirAccess.make_dir_recursive_absolute(dir)
	print("склонов: ", T.slides.size())
	for i in T.slides.size():
		var S: Dictionary = T.slides[i]
		print("  #", i, " top ", S.top.round(), " bottom ", S.bottom.round(), " w ", snappedf(S.w, 0.1), " dir ", S.dir.snapped(Vector3.ONE * 0.01))
	if T.slides.is_empty():
		get_tree().quit()
		return
	var N := int(OS.get_environment("SLIDE_N")) if OS.get_environment("SLIDE_N") != "" else 0
	var K: Node3D
	var S: Dictionary = T.slides[N]
	var mid: Vector2 = S.p0 + S.d * S.len * 0.5
	await put(Vector3(mid.x, T.height_at(mid.x, mid.y) + 1.0, mid.y))
	await wait(1.0)
	K = main.locations.kingdom
	print("на льду: slick=", H.slick, " ice_k=", T.ice_k(mid.x, mid.y), " высота ", snappedf(H.global_position.y, 0.01), " (льда ", snappedf(K.slide_height(N, 0.5, 0.0), 0.01), ")")
	if OS.get_environment("SLIDE_QUICK") == "":
		# стоит без ввода
		var p0 := H.global_position
		await wait(3.0)
		print("без ввода 3 с: сдвиг ", snappedf(Vector2(H.global_position.x - p0.x, H.global_position.z - p0.z).length(), 0.1), " м")
		# вверх
		H.cam_yaw = yaw_of(-S.d)
		H.cam_pitch = 0.0
		p0 = H.global_position
		key(KEY_W, true)
		await wait(6.0)
		key(KEY_W, false)
		var up := Vector2(H.global_position.x - p0.x, H.global_position.z - p0.z)
		print("вверх 6 с: прошёл ", snappedf(-up.dot(S.d), 0.1), " м вдоль склона")
		# вниз
		H.cam_yaw = yaw_of(S.d)
		p0 = H.global_position
		key(KEY_W, true)
		await wait(4.0)
		key(KEY_W, false)
		var dn := Vector2(H.global_position.x - p0.x, H.global_position.z - p0.z)
		print("вниз 4 с: прошёл ", snappedf(dn.dot(S.d), 0.1), " м вдоль склона")
	# снимки отдельной камерой: сбоку сверху и с земли на нижнем конце
	var cam := Camera3D.new()
	cam.far = 3000.0
	cam.fov = 70.0
	add_child(cam)
	var side := Vector2(-S.d.y, S.d.x)
	var mp: Vector2 = S.p0 + S.d * S.len * 0.5
	var cp: Vector2 = mp + side * 32.0
	await put(Vector3(mp.x, T.height_at(mp.x, mp.y) + 1.0, mp.y))
	cam.global_position = Vector3(cp.x, T.height_at(cp.x, cp.y) + 4.0, cp.y)
	cam.make_current()
	cam.look_at(K.slide_point(N, 0.5, 0.0))
	await wait(9.0)
	await snap("slide_ice_side%d" % N)
	var bp: Vector3 = K.slide_point(N, 0.95, 0.0)
	await put(Vector3(bp.x, bp.y + 1.0, bp.z))
	cam.global_position = bp + Vector3(S.d.x * 6.0, 1.7, S.d.y * 6.0)
	cam.look_at(K.slide_point(N, 0.4, 0.0) + Vector3(0, 1.5, 0))
	await wait(3.0)
	await snap("slide_ice_up%d" % N)
	get_tree().quit()
