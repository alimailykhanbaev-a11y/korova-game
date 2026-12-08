extends Node
## Проверка хвата: -- --griptest --shot=movie --seed=5 --nocold
var main: Node3D
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout
func key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = down
	Input.parse_input_event(e)
func _ready() -> void:
	await wait(2.5)
	var H: CharacterBody3D = main.hero
	var T: Node3D = main.terrain
	H.controls_enabled = true
	H.set_first_person(true)
	# стена высоко над лагерем и ледяной пол
	var best: Vector3 = H.global_position + Vector3(0, 60, 0)
	box(best + Vector3(0, 0, 2), Vector3(10, 30, 4), "")
	box(best + Vector3(0, -2.5, -3), Vector3(10, 1, 8), "")
	box(best + Vector3(60, -0.5, 0), Vector3(60, 1, 60), "lake")
	await wait(0.3)
	for mode in ["S", "силы", "пробел", "пробел без сил"]:
		var out := Vector3(0, 0, -1)
		H.global_position = best + out * 3.0 + Vector3(0, -1.9, 0)
		H.velocity = Vector3.ZERO
		H.grip = H.G_NONE
		H.stamina = 100.0
		H.cam_yaw = PI
		H.cam_pitch = 0.35
		await wait(0.12)
		H.throw_cd = 0.0
		H.want_throw = true
		await wait(0.9)
		print(mode, ": висит ", H.grip == H.G_HANG, " наклон ", snappedf(H.anchor_n.y, 0.01), " силы ", roundi(H.stamina))
		match mode:
			"S":
				key(KEY_S, true); await wait(1.0); key(KEY_S, false)
				print("   после S держится: ", H.grip == H.G_HANG)
			"силы":
				var t := 0.0
				while H.grip == H.G_HANG and t < 15.0:
					await wait(0.1); t += 0.1
				print("   держался ", snappedf(t, 0.1), " с, силы ", roundi(H.stamina))
			_:
				if mode == "пробел без сил": H.stamina = 8.0
				key(KEY_SPACE, true); await wait(0.1)
				print("   после Пробела держится: ", H.grip == H.G_HANG, " скорость вверх ", snappedf(H.velocity.y, 0.1))
				key(KEY_SPACE, false)
		await wait(0.3)
	# лёд: едет 8 м/с, втыкает ледорубы
	for mode in ["держится", "пробел"]:
		H.global_position = best + Vector3(60, 0.1, 0)
		H.velocity = Vector3.ZERO
		H.stamina = 100.0
		H.cam_yaw = -PI / 2
		H.cam_pitch = -0.4
		H.auto_yaw = INF
		await wait(0.4)
		H.velocity = Vector3(8, 0, 0)
		await wait(0.3)
		print("лёд: скользит ", H.slick, " скорость ", snappedf(H.velocity.length(), 0.1), " прицел лёд ", H.aim_ice, " ", H.aim_ok)
		H.want_throw = true
		await wait(1.0)
		var p: Vector3 = H.global_position
		print("   держится ", H.grip == H.G_HANG and H.cling_ice, " силы ", roundi(H.stamina))
		await wait(1.0)
		print("   сдвиг за 1 с ", snappedf(p.distance_to(H.global_position), 0.01))
		if mode == "пробел":
			key(KEY_SPACE, true); await wait(0.25)
			print("   Пробел: держится ", H.grip == H.G_HANG, " прыгнул ", H.velocity.y > 1.0)
			key(KEY_SPACE, false); await wait(0.1)
			key(KEY_SPACE, true); await wait(0.1)
			print("   второй Пробел: прыгнул ", H.velocity.y > 1.0)
			key(KEY_SPACE, false)
		else:
			var t := 0.0
			while H.grip == H.G_HANG and t < 15.0:
				await wait(0.1); t += 0.1
			print("   силы кончились ещё через ", snappedf(t, 0.1), " с")
	get_tree().quit()

func box(at: Vector3, size: Vector3, meta: String) -> void:
	var b := StaticBody3D.new()
	var c := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	c.shape = sh
	b.add_child(c)
	if meta != "":
		b.set_meta(meta, true)
	main.add_child(b)
	b.global_position = at
