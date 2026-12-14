extends Node
## Проверка жестов (14.12.2026): -- --emotetest=ПАПКА --shot=movie --nocold --hour=12
## Каждый из 6 жестов: снимок от первого лица (как видит игрок) и сбоку (как видят друзья). Плюс проверки: мусорный id, прерывание ходьбой.
var main: Node3D
var dir := ""
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout
func _ready() -> void:
	while main.hero == null or main.hero.in_scene or get_tree().root.has_node("LoadScreen"):
		print("EMOTE ждём: scene=", main.hero.in_scene if main.hero else "-", " ctl=", main.hero.controls_enabled if main.hero else "-", " load=", get_tree().root.has_node("LoadScreen"))
		await wait(2.0)
	await wait(3.0)
	var H: CharacterBody3D = main.hero
	H.controls_enabled = true
	DirAccess.make_dir_recursive_absolute(dir)
	print("EMOTE can=", H.can_emote(), " puppet=", H.puppet, " remote=", H.remote, " scene=", H.in_scene, " dead=", H.dead, " limp=", H.limp(), " fly=", H.flying, " grip=", H.grip, " hold=[", H.hold_item, "] eat=", H.eat_t, " charge=", H.charge, " stun=", H.stun_t, " water=", H.in_water, " knock=", H.knock_t, " asleep=", H.asleep)
	print("EMOTE мусорный id принят: ", H.start_emote("rm -rf"), "; пустой: ", H.start_emote(""))
	var W: Control = main.emote_wheel
	W._open()
	W.cur = Vector2(110, 40)
	W._pick()
	await wait(0.5)
	await RenderingServer.frame_post_draw
	main.get_viewport().get_texture().get_image().save_png(dir + "/koleso.png")
	print("EMOTE колесо выбрало сектор ", W.sel, " камера не крутится (колесо забирает мышь)")
	W._close(false)
	var cam := Camera3D.new()
	cam.fov = 45
	main.add_child(cam)
	H.cam_pitch = -0.1
	var at := {"wave": 1.0, "point": 1.3, "dance": 1.1, "clap": 1.0, "shrug": 1.0, "hug": 2.2}
	for id: String in H.Emote.IDS:
		H.set_first_person(true)
		await wait(0.6)
		print("EMOTE ", id, ": старт ", H.start_emote(id))
		await wait(at[id])
		await RenderingServer.frame_post_draw
		main.get_viewport().get_texture().get_image().save_png(dir + "/" + id + "_1lico.png")
		# сбоку: вторая камера (игровая остаётся первым лицом)
		var b := Basis(Vector3.UP, H.model.global_rotation.y + (PI * 0.8 if id != "point" else PI * 0.5))
		cam.global_position = H.global_position + Vector3(0, 1.0, 0) + b * Vector3(0, 0.15, 2.4)
		cam.look_at(H.global_position + Vector3(0, 0.7, 0))
		cam.current = true
		H.camera.current = false
		for k in 3:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		main.get_viewport().get_texture().get_image().save_png(dir + "/" + id + "_bok.png")
		H.camera.current = true
		cam.current = false
		print("EMOTE ", id, ": идёт ", H.emote, " t=", snappedf(H.emote_t, 0.1))
		if id == "dance":
			H.auto_yaw = H.cam_yaw
			H.auto_walk = true
			await wait(0.6)
			H.auto_walk = false
			print("EMOTE танец прерван ходьбой: ", H.emote == "")
		else:
			await wait(H.Emote.dur(id) - at[id] + 0.5)
			print("EMOTE ", id, " кончился сам: ", H.emote == "")
		await wait(0.6)
	print("EMOTE готово")
	get_tree().quit()
