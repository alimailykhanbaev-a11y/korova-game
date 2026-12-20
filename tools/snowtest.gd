extends Node
## Проверка снежков и новых кнопок капкана:
## INTRO_SKIP=1 Godot --path . -- --snowtest=ПАПКА --seed=5 --nocold --hour=12
## Кадры: лепка (сбоку и от первого лица), снежок в руке, полёт, попадание в бота, экран с 1/2/3 кусками и тающий,
## капкан: полоска при нажатиях Пробела (сколько нажатий до свободы — в лог).
var main: Node3D
var dir := ""
var cam: Camera3D

func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout
func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
func snap(nm: String) -> void:
	main.place_title.visible = false
	await RenderingServer.frame_post_draw
	main.get_viewport().get_texture().get_image().save_png(dir + "/" + nm + ".png")
	print("КАДР ", nm)
func space() -> void:
	for on in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = KEY_SPACE
		e.keycode = KEY_SPACE
		e.pressed = on
		Input.parse_input_event(e)
		await frames(2)

func _ready() -> void:
	while main.hero == null or main.hero.in_scene or main.intro_on or get_tree().root.has_node("LoadScreen"):
		await wait(0.5)
	await wait(2.0)
	dir = dir if dir != "" else ProjectSettings.globalize_path("res://.shots/snow")
	DirAccess.make_dir_recursive_absolute(dir)
	var H: CharacterBody3D = main.hero
	H.visible = true
	H.controls_enabled = true
	main.place_title.visible = false
	main.survival.selected = 0
	for i in 4:
		if main.survival.slots[i] == null:
			main.survival.selected = i
			break
	main.brazier.drop_at(H)
	main.locations.load_now(1)
	main.locations.advance(1)
	await wait(1.0)
	var wt0 := 0.0
	while (H.in_scene or main.crossing) and wt0 < 40.0:
		await space()          # пропустить сценку входа
		await wait(0.5)
		wt0 += 0.5
	print("СЦЕНКА прошла: ", not H.in_scene)
	await wait(1.0)
	H.controls_enabled = true
	# ровное место в снегу
	var tr: Node3D = main.terrain
	var best := Vector3.INF
	var p0: Vector3 = H.global_position
	if tr.snow_at(p0.x, p0.z, p0.y) > 0.6:
		best = p0 + Vector3(4, 0, 4)
		best.y = tr.height_at(best.x, best.z)
	for i in (0 if best != Vector3.INF else 3000):
		var a := i * 2.399
		var r := 4.0 + i * 0.25
		var x := p0.x + cos(a) * r
		var z := p0.z + sin(a) * r
		if not tr.ready_at(x, z):
			continue
		var y: float = tr.height_at(x, z)
		var y2: float = tr.height_at(x + 6.0, z)
		var y3: float = tr.height_at(x, z - 8.0)
		if tr.snow_at(x, z, y) > 0.9 and absf(y2 - y) < 0.6 and absf(y3 - y) < 0.8:
			best = Vector3(x, y, z)
			break
	print("СНЕГ место: ", best)
	if best == Vector3.INF:
		best = p0
	main.locations.load_around(best, 60.0)
	await wait(1.5)
	H.global_position = best + Vector3(0, 0.4, 0)
	H.velocity = Vector3.ZERO
	H.cam_yaw = 0.0
	await wait(1.0)
	var S: Node3D = main.snow
	cam = Camera3D.new()
	cam.fov = 50
	main.add_child(cam)
	# бот-друг в 7 м перед героем
	main.add_bot(1.0)
	await wait(0.5)
	var bot: CharacterBody3D = get_tree().get_nodes_in_group("bot")[-1].body
	for bn in get_tree().get_nodes_in_group("bot"):
		bn.set_physics_process(false)
	var bp: Vector3 = H.global_position + Vector3(0, 0, -7.0)
	bot.global_position = Vector3(bp.x, tr.height_at(bp.x, bp.z) + 0.2, bp.z)
	bot.velocity = Vector3.ZERO
	bot.model.rotation.y = PI
	await wait(0.6)

	# --- лепка ---
	H.set_first_person(true)
	H.cam_pitch = -0.95
	await frames(4)
	print("СНЕГ под прицелом: ", S._snow_ahead(), " можно: ", S._can_make(), " ctrl=", H.controls_enabled, " ui=", H.ui_paused, " limp=", H.limp(), " scene=", H.in_scene, " grip=", H.grip, " held=", main.survival.held_id(), " sleep=", main.sleeping, " cam=", get_viewport().get_camera_3d().get_path(), " snow_at=", tr.snow_at(H.global_position.x, H.global_position.z, H.global_position.y), " intro=", main.intro_on)
	S.test_make = true
	await wait(0.9)
	await snap("01_lepka_fp")
	H.set_first_person(false)
	await wait(0.2)
	cam.global_position = H.global_position + Vector3(1.6, 1.3, -1.6)
	cam.look_at(H.global_position + Vector3(0, 0.9, 0))
	cam.current = true
	await frames(2)
	await snap("02_lepka_sboku")
	cam.current = false
	H.camera.current = true
	var wt := 0.0
	while not S.has_ball and wt < 5.0:
		await frames(1)
		wt += get_process_delta_time()
	if not S.has_ball:
		print("СНЕЖОК не слепился — даём в руку для кадров")
		S.has_ball = true
	S.test_make = false
	print("СНЕЖОК готов")
	H.set_first_person(true)
	H.cam_pitch = -0.15
	await wait(0.5)
	await snap("03_snezhok_v_ruke_fp")
	H.set_first_person(false)
	await wait(0.4)
	await snap("04_snezhok_v_ruke_3e")
	# --- бросок в бота ---
	H.set_first_person(true)
	var to: Vector3 = bot.global_position + Vector3(0, 1.1, 0) - H.camera.global_position
	H.cam_yaw = atan2(-to.x, -to.z)
	H.cam_pitch = atan2(to.y, Vector2(to.x, to.z).length()) + 0.03
	await frames(3)
	S.throw()
	cam.global_position = H.global_position + Vector3(3.5, 1.4, -3.5)
	cam.look_at(H.global_position + Vector3(0, 1.1, -3.5))
	cam.current = true
	await wait(0.12)
	await snap("05_polyot")
	await wait(0.13)
	await snap("06_polyot2")
	await wait(0.12)
	await snap("07_popal")
	print("СНЕЖОК попал в бота: ", S.last_hit == bot, " (", S.last_hit, ")")
	cam.current = false
	H.camera.current = true
	# --- снег на экране (как будто попали в своего героя) ---
	H.cam_yaw = 0.0
	H.cam_pitch = 0.0
	await wait(0.3)
	S.hit_me(Vector3(0, 0, 1))
	await wait(0.15)
	await snap("10_ekran_1")
	S.hit_me(Vector3(0, 0, 1))
	await wait(0.15)
	await snap("11_ekran_2")
	S.hit_me(Vector3(0, 0, 1))
	await wait(0.15)
	await snap("12_ekran_3")
	await wait(1.2)
	await snap("13_taet")
	await wait(0.8)
	await snap("14_chisto")
	# --- капкан: Пробел много раз ---
	var T: Node3D = main.traps
	var q: Variant = T.add_test(H.global_position.x + 0.17, H.global_position.z - 0.0, 0)
	T._snap_host(q, H, 1.0)
	await wait(1.4)
	H.cam_pitch = -0.6
	await frames(3)
	await snap("20_kapkan_0")
	var n := 0
	while H.trap_id >= 0 and H.trap_exit < 0.0 and n < 60:
		await space()
		n += 1
		await wait(0.18)
		if n == 8:
			await snap("21_kapkan_polovina")
	print("КАПКАН: нажатий Пробела до свободы: ", n, " help_k=", H.help_k)
	await wait(0.3)
	await snap("22_kapkan_svoboden")
	get_tree().quit()
