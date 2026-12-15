extends Node
## Проверка жестов: -- --emotetest=ПАПКА --shot=movie --nocold --hour=12 (INTRO_SKIP=1)
## Для каждого жеста в нескольких моментах (начало/пик/конец; у танца — 4 доли) держим время жеста и снимаем:
## спереди (*_pered_N.png), сбоку (*_bok_N.png) и от первого лица (*_1lico.png, как видит игрок). Плюс колесо (koleso.png).
var main: Node3D
var dir := ""
const SAMPLES := {
	"wave": [0.3, 1.02, 2.2], "point": [0.2, 1.1, 2.8], "clap": [0.3, 0.52, 2.0],
	"shrug": [0.15, 1.0, 1.9], "dance": []}
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout
func _hold(H: CharacterBody3D, ts: float) -> void:
	for i in 40:
		H.emote_t = ts
		await get_tree().physics_frame
	H.emote_t = ts
func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	main.get_viewport().get_texture().get_image().save_png(dir + "/" + name + ".png")
## Лицо крупно спереди.
func _face_shot(H: CharacterBody3D, cam: Camera3D, name: String) -> void:
	var yaw: float = H.model.global_rotation.y
	var b := Basis(Vector3.UP, yaw + PI)
	var c := H.global_position + Vector3(0, 0.9, 0)
	cam.fov = 30
	cam.global_position = c + b * Vector3(0, 0.05, 1.1)
	cam.look_at(c)
	cam.current = true
	H.camera.current = false
	for f in 3:
		await get_tree().process_frame
	await _snap(name)
	H.camera.current = true
	cam.current = false
	cam.fov = 45

func _ready() -> void:
	while main.hero == null or main.hero.in_scene or get_tree().root.has_node("LoadScreen"):
		await wait(0.5)
	await wait(3.0)
	var H: CharacterBody3D = main.hero
	H.controls_enabled = true
	DirAccess.make_dir_recursive_absolute(dir)
	print("EMOTE мусорный id принят: ", H.start_emote("rm -rf"), "; пустой: ", H.start_emote(""))
	var W: Control = main.emote_wheel
	W._open()
	W.cur = Vector2(120, 60)
	W._pick()
	await wait(0.5)
	await _snap("koleso")
	print("EMOTE колесо: сектор ", W.sel)
	W._close(false)
	var cam := Camera3D.new()
	cam.fov = 45
	main.add_child(cam)
	H.cam_pitch = -0.1
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7)
	for id: String in H.Emote.IDS:
		if only != "" and id != only:
			continue
		H.set_first_person(true)
		await wait(0.6)
		print("EMOTE ", id, ": старт ", H.start_emote(id))
		var ss: Array = SAMPLES[id]
		if id == "dance":
			for k in 16:      # 16 кадров спереди на 8 долей (каждые пол-доли), на долях 4–7 ещё от первого лица
				var ts := k * 0.25
				await _hold(H, ts)
				if k >= 8 and k % 2 == 0:
					await _snap("dance_1lico_%02d" % k)
				var yaw0: float = H.model.global_rotation.y
				var b0 := Basis(Vector3.UP, yaw0 + PI)
				cam.global_position = H.global_position + Vector3(0, 1.0, 0) + b0 * Vector3(0, 0.15, 2.4)
				cam.look_at(H.global_position + Vector3(0, 0.7, 0))
				cam.current = true
				H.camera.current = false
				for f in 3:
					await get_tree().process_frame
				await _snap("dance_pered_%02d" % k)
				if k == 5 or k == 15:
					await _face_shot(H, cam, "dance_face_%02d" % k)
				H.camera.current = true
				cam.current = false
			ss = []
		for k in ss.size():
			await _hold(H, ss[k])
			if only != "":
				var inv: Transform3D = H.model.global_transform.affine_inverse()
				print("EMOTE кисти (модель): Л ", (inv * H.hands[0].global_position).snapped(Vector3.ONE * 0.01), " П ", (inv * H.hands[1].global_position).snapped(Vector3.ONE * 0.01), " w=", H._em_w, " p=", H._em_p)
			if k == 1 or (id == "dance" and k == 0):
				await _snap(id + "_1lico" + ("" if k == 1 else "_0"))
			if k == 1:
				await _face_shot(H, cam, id + "_face")
			var yaw: float = H.model.global_rotation.y
			for v in [["pered", PI], ["bok", PI * 0.5]]:
				var b := Basis(Vector3.UP, yaw + float(v[1]))
				cam.global_position = H.global_position + Vector3(0, 1.0, 0) + b * Vector3(0, 0.15, 2.4)
				cam.look_at(H.global_position + Vector3(0, 0.7, 0))
				cam.current = true
				H.camera.current = false
				for f in 3:
					await get_tree().process_frame
				await _snap("%s_%s_%d" % [id, v[0], k])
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
			H.emote_t = 0.0
			await wait(H.Emote.dur(id) + 0.6)
			print("EMOTE ", id, " кончился сам: ", H.emote == "")
		await wait(0.6)
	print("EMOTE готово")
	get_tree().quit()
