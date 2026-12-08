extends Node
## Проверка кнопок и броска: -- --tosstest --shot=movie --seed=5 --nocold --hour=12 [BT_OUT=папка для снимков]
var main: Node3D
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout
func snap(nm: String) -> void:
	if OS.has_environment("BT_OUT"):
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OS.get_environment("BT_OUT") + "/" + nm + ".png")
func throw_q(hold: float, shot := "") -> void:
	key(KEY_Q)
	if hold > 0.0:
		await wait(hold)
	if shot != "":
		await snap(shot)
	key(KEY_Q, false)
func key(k: Key, down := true) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = 0x0443 as Key      # как на русской раскладке
	e.pressed = down
	main.hero._unhandled_input(e)
func mouse(b: MouseButton) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = b
	e.pressed = true
	main.hero._unhandled_input(e)
func _ready() -> void:
	await wait(3.0)
	var H: CharacterBody3D = main.hero
	var S: Node = main.survival
	var B: Node3D = main.brazier
	var F: Node3D = main.fuel
	H.set_first_person(true)
	H.controls_enabled = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await wait(0.3)
	print("мышь захвачена: ", Input.mouse_mode == Input.MOUSE_MODE_CAPTURED)
	var home: Vector3 = H.global_position
	S.add_item("fuel", 30)
	S.add_item("berry", 30)
	for view in [true, false]:
		H.set_first_person(view)
		for id in ["fuel", "berry", "brazier"]:
			for q in [[0.0, -0.9], [0.8, -0.5], [1.6, -0.28], [3.0, -0.2], [4.5, -0.15], [2.2, 0.1], [0.4, 0.5]]:
				H.global_position = home
				H.velocity = Vector3.ZERO
				for i in 4:
					if S.slots[i] and S.slots[i].id == id:
						S.selected = i
				H.cam_yaw = q[0]
				H.cam_pitch = q[1]
				H.model.rotation.y = q[0]
				await wait(0.7)
				var at: Dictionary = H.look_at_point(S.toss_range(1.0))
				var n0: int = F.items.size()
				var b0: int = main.berries.loose.size()
				await throw_q(1.3)
				if id == "fuel" and view and q[1] == -0.2:
					await wait(0.2)
					await snap("toss")
				await wait(2.0)
				var got := Vector3.INF
				if id == "fuel" and F.items.size() > n0:
					got = F.items[-1][1]
				elif id == "berry" and main.berries.loose.size() > b0:
					got = main.berries.loose[-1][0]
				elif id == "brazier" and not B.flying:
					got = B.ground_pos
				print(view, " ", id, " ", q, " под прицелом ", at.hit, " склон ", snappedf(at.normal.y, 0.01), " далеко ", snappedf(at.pos.distance_to(home), 0.1), " МИМО НА ", snappedf(got.distance_to(at.pos), 0.02) if got != Vector3.INF else "НЕ УПАЛО")
				if id == "brazier":
					H.global_position = B.ground_pos + Vector3(0.8, 0.5, 0)
					H.velocity = Vector3.ZERO
					H.cam_pitch = -0.8
					await wait(0.3)
					key(KEY_E)
					if B.holder != H:
						print("  E не поднял жаровню ", S.hints(), " ", S.slots, H.global_position.distance_to(B.ground_pos))
						B.rescue(H)
						S.add_item("brazier", 1)
	# сила: одна и та же точка в 12 м, держим по-разному
	H.set_first_person(true)
	for id in ["fuel", "brazier"]:
		for hold in [0.0, 0.12, 0.3, 0.5, 0.75, 1.3]:
			H.global_position = home
			H.velocity = Vector3.ZERO
			for i in 4:
				if S.slots[i] and S.slots[i].id == id:
					S.selected = i
			H.cam_yaw = 3.0
			H.cam_pitch = 0.0
			await wait(0.7)
			var n0: int = F.items.size()
			await throw_q(hold, "power%d" % int(hold * 100) if id == "fuel" else "")
			await wait(2.5)
			var got: Vector3 = B.ground_pos if id == "brazier" else F.items[-1][1]
			print("СИЛА ", id, " держал ", hold, " улетело на ", snappedf(Vector2(got.x - home.x, got.z - home.z).length(), 0.1))
			if id == "brazier" and B.holder != H:
				B.rescue(H)
				S.add_item("brazier", 1)
	# передумал: сменил ячейку, пока держал
	key(KEY_Q)
	await wait(0.4)
	var keep: int = S.count("fuel") + S.count("berry")
	S.selected = (S.selected + 1) % 4
	await wait(0.1)
	key(KEY_Q, false)
	print("ПЕРЕДУМАЛ: не бросил ", S.count("fuel") + S.count("berry") == keep and B.holder == H, " charge ", H.charge)
	# взять ветки: сами не подбираются
	H.set_first_person(true)
	H.global_position = home
	H.cam_yaw = 0.0
	H.cam_pitch = -0.9
	for i in 4:
		if S.slots[i] and S.slots[i].id == "fuel":
			S.selected = i
	await wait(0.6)
	await throw_q(0.0)
	await wait(1.2)
	var c0: int = S.count("fuel")
	print("подсказки у веток: ", S.hints())
	await snap("hints")
	key(KEY_E)
	print("E взял ветки: ", S.count("fuel") - c0, ", до E: ", c0)
	# жаровня: поставить под прицел, зажечь, погасить, поднять
	for i in 4:
		if S.slots[i] and S.slots[i].id == "brazier":
			S.selected = i
	H.cam_yaw = 2.0
	H.cam_pitch = -0.75
	await wait(0.6)
	print("подсказки с жаровней: ", S.hints())
	var pl: Dictionary = H.look_at_point(4.5)
	mouse(MOUSE_BUTTON_RIGHT)
	await wait(0.4)
	print("ПКМ поставил: ", B.holder == null, " мимо на ", snappedf(B.ground_pos.distance_to(pl.pos), 0.01))
	for i in 4:
		if S.slots[i] and S.slots[i].id == "fuel":
			S.selected = i
	await wait(0.3)
	print(S.hints())
	mouse(MOUSE_BUTTON_RIGHT)
	print("ПКМ зажёг: ", B.lit)
	S.selected = 0
	await wait(0.4)
	print(S.slots[0], S.hints())
	await snap("lit")
	mouse(MOUSE_BUTTON_RIGHT)
	print("ПКМ погасил: ", not B.lit)
	print(S.hints())
	key(KEY_E)
	print("E поднял: ", B.holder == H)
	# руки: левой тянется, правой нет
	H.cam_pitch = -0.3
	await wait(0.5)
	mouse(MOUSE_BUTTON_LEFT)
	await wait(0.08)
	print("ЛКМ тянется: ", H.grip != H.G_NONE)
	await wait(2.0)
	S.selected = 3
	await wait(0.2)
	mouse(MOUSE_BUTTON_RIGHT)
	await wait(0.08)
	print("ПКМ не тянется: ", H.grip == H.G_NONE)
	get_tree().quit()
