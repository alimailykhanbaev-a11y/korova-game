extends Node
## Проверка тумана: INTRO_SKIP=1 Godot --path . -- --fogtest=ПАПКА --seed=5 --nocold --hour=12
## Сразу туман в Снежном лесу. Кадры в ПАПКА (по умолчанию .shots/fog_v2): приход 0/25/50/75 с, день,
## сумерки, ночь с жаровней, друг на 4/8/15 м, тень пухлика и коровы на 15 м, от первого лица. В конце — замер FPS.
var main: Node3D
var dir := ""
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout
func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
func snap(nm: String) -> void:
	main.place_title.visible = false
	await RenderingServer.frame_post_draw
	main.get_viewport().get_texture().get_image().save_png(dir + "/" + nm + ".png")

func put(p: Vector3) -> void:
	main.locations.load_around(p, 70.0)
	for i in 100:
		if main.terrain.ready_at(p.x, p.z):
			break
		await wait(0.1)
	main.hero.global_position = Vector3(p.x, main.terrain.height_at(p.x, p.z) + 0.3, p.z)
	main.hero.velocity = Vector3.ZERO

## Средний FPS за sec секунд.
func fps(sec: float) -> float:
	var t := 0.0
	var n := 0
	while t < sec:
		await get_tree().process_frame
		t += get_process_delta_time()
		n += 1
	return n / t

## Повернуть камеру вдоль линии со стволами (want_dir).
func _open_view(H: CharacterBody3D, cam: Camera3D) -> void:
	var best := 0.0
	var bd := -2.0
	for i in 32:
		H.cam_yaw = i * TAU / 32.0
		await frames(2)
		var f: Vector3 = -cam.global_transform.basis.z
		var d := Vector2(f.x, f.z).normalized().dot(want_dir)
		if d > bd:
			bd = d
			best = H.cam_yaw
	H.cam_yaw = best
	await frames(4)

var want_dir := Vector2.RIGHT
func _ready() -> void:
	while main.hero == null or main.hero.in_scene or get_tree().root.has_node("LoadScreen"):
		await wait(0.5)
	await wait(2.0)
	dir = dir if dir != "" else ProjectSettings.globalize_path("res://.shots/fog_v2")
	DirAccess.make_dir_recursive_absolute(dir)
	var H: CharacterBody3D = main.hero
	var A: Node3D = main.atmo
	H.controls_enabled = true
	main.locations.load_now(1)
	main.locations.advance(1)
	await wait(1.0)
	var t0 := 0.0
	while (H.in_scene or main.intro_on) and t0 < 60.0:
		await wait(0.5)
		t0 += 0.5
	await wait(1.5)
	H.visible = true
	# ровное место в лесу: впереди по прямой стволы примерно на 5/10/15/20 м
	var spot := Vector3.ZERO
	var best_sc := -1.0
	for q in main.traps.traps:
		if main.terrain.location_at(q.x, q.z) != 1 or main.terrain.normal_at(q.x, q.z).y < 0.97:
			continue
		for yi in 8:
			var dv := Vector2.from_angle(yi * TAU / 8.0)
			var sc := 0.0
			for dd in [5.0, 10.0, 15.0, 20.0]:
				var pp: Vector2 = Vector2(q.x, q.z) + dv * dd
				for so in main.terrain.solids_near(pp.x, pp.y, dd * 0.0 + 2.5):
					sc += 1.0
					break
			if sc > best_sc:
				best_sc = sc
				spot = Vector3(q.x, 0, q.z)
				want_dir = dv
			if best_sc >= 4.0:
				break
		if best_sc >= 4.0:
			break
	print("ТЕСТ место ", spot, " стволов по линии ", best_sc)
	await put(spot)
	A.auto_weather = false
	A.hour = 12.0
	A.time_running = false
	H.set_first_person(false)
	var bots := get_tree().get_nodes_in_group("bot")
	for bn in bots:
		bn.set_physics_process(false)
		bn.body.set_physics_process(false)
		bn.body.global_position += Vector3(0, 400, 0)
	await wait(3.0)
	# --- FPS без тумана ---
	A.set_weather(A.CLEAR, true)
	A.forest_k = 1.0
	await wait(2.0)
	var f0 := await fps(5.0)
	print("ФПС лес без тумана: ", snappedf(f0, 0.1))
	await _open_view(H, H.camera)
	# --- приход тумана 0/25/50/75 с ---
	A.set_weather(A.FOG)
	A.fog_prog = 0.0
	A.forest_k = 1.0
	var t := 0.0
	for k in [0, 25, 50, 75]:
		await wait(maxf(k - t, 0.0) + (0.2 if k == 0 else 0.0))
		t = float(k) + 0.2
		await frames(3)
		await snap("arrive_%02d" % k)
	await wait(3.0)
	await snap("peak_day")
	var f1 := await fps(5.0)
	print("ФПС лес в густом тумане: ", snappedf(f1, 0.1), " fog_k=", snappedf(A.fog_k, 0.01))
	# --- друг на 4/8/15 м ---
	var b: Node = bots[0]
	var cam: Camera3D = H.camera
	for d in [4.0, 8.0, 15.0]:
		var fwd: Vector3 = -cam.global_transform.basis.z
		fwd.y = 0.0
		fwd = fwd.normalized().rotated(Vector3.UP, 0.12)     # чуть влево: не за героем и не за стволом
		var p: Vector3 = cam.global_position + fwd * d
		b.body.global_position = Vector3(p.x, main.terrain.height_at(p.x, p.z) + 0.2, p.z)
		b.body.velocity = Vector3.ZERO
		await wait(0.8)
		b.body.global_position = Vector3(p.x, main.terrain.height_at(p.x, p.z) + 0.2, p.z)
		await frames(3)
		await snap("friend_%02dm" % int(d))
	b.body.global_position += Vector3(0, 400, 0)
	# --- тени на 15 м ---
	var fwd2: Vector3 = -cam.global_transform.basis.z
	fwd2.y = 0.0
	fwd2 = fwd2.normalized().rotated(Vector3.UP, 0.45)      # заметно вбок от линии стволов
	var sp: Vector3 = cam.global_position + fwd2 * 12.0
	for kind in [0, 1]:
		A.fog_fx.show_shadow(sp, kind, 1.5)
		await wait(0.7)
		await snap("shadow_%s_12m" % ["puff", "cow"][kind])
		await wait(1.2)
	# --- от первого лица ---
	H.set_first_person(true)
	await wait(0.6)
	await snap("first_person")
	H.set_first_person(false)
	# --- сумерки и ночь с жаровней ---
	A.hour = 18.4
	await wait(1.5)
	await snap("dusk")
	A.hour = 23.0
	main.brazier.holder = null
	var lf: Vector3 = (-cam.global_transform.basis.z).rotated(Vector3.UP, 0.25)
	var bp: Vector3 = H.global_position + lf * 6.0
	main.brazier.landed(Vector3(bp.x, main.terrain.height_at(bp.x, bp.z), bp.z))
	main.brazier.burn = 300.0
	main.brazier._set_lit(true)
	await wait(2.0)
	await snap("night_brazier")
	print("ТЕСТ готово")
	get_tree().quit()
