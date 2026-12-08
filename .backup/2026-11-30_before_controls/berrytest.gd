extends Node
## Проверка ягод и здоровья: -- --berrytest --shot=movie --seed=5 --nocold --hour=13 [BT_OUT=папка для снимков] [--pos=x,z]
var main: Node3D
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout
func snap(nm: String) -> void:
	if OS.has_environment("BT_OUT"):
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OS.get_environment("BT_OUT") + "/" + nm + ".png")
func _ready() -> void:
	await wait(3.0)
	var H: CharacterBody3D = main.hero
	var S: Node = main.survival
	var B: Node3D = main.berries
	if OS.has_environment("BT_LOC"):
		var l := OS.get_environment("BT_LOC").to_int()
		main.locations.load_now(l)
		main.locations.advance(l)
	for l in 4:
		print("КУСТЫ локация %d: %d" % [l, B.bushes.filter(func(b: Array) -> bool: return b[3] == l and not b[2]).size()])
	# само не заживает
	H.hp = 40.0
	H.since_hit = 99.0
	await wait(4.0)
	print("САМО: было 40, через 4 с ", H.hp)
	# к ближайшему кусту
	var home: Vector3 = H.global_position
	if OS.has_environment("BT_LOC"):
		home = B.bushes.filter(func(b: Array) -> bool: return not b[2])[0][0]
	var id := -1
	var bd := INF
	for i in B.bushes.size():
		if not B.bushes[i][2] and B.bushes[i][0].distance_to(home) < bd:
			bd = B.bushes[i][0].distance_to(home)
			id = i
	print("БЛИЖАЙШИЙ куст: %.0f м" % bd)
	var b: Array = B.bushes[id]
	var p: Vector3 = b[0] + Vector3(0, 0, b[4] * 1.1 + 0.7)
	H.global_position = Vector3(p.x, main.terrain.height_at(p.x, p.z) + 0.3, p.z)
	H.velocity = Vector3.ZERO
	H.model.rotation.y = 0.0
	H.cam_yaw = 0.0
	S.selected = 3
	for fp in [true, false]:
		H.set_first_person(fp)
		H.cam_pitch = -0.3
		H.spring.spring_length = 3.5
		H.cam_yaw = 0.0 if fp else 0.9
		await wait(1.2)
		await snap("bush_fp" if fp else "bush_tp")
	print("ПОДСКАЗКА: ", S.use_hint(), "  до куста ", snappedf(H.global_position.distance_to(b[0]), 0.1))
	S.use()
	print("СОБРАЛ: ягод ", S.count("berry"), " куст пуст ", b[2], " подсказка «", S.use_hint(), "»")
	for i in 4:
		if S.slots[i] and S.slots[i].id == "berry":
			S.selected = i
	H.set_first_person(false)
	H.cam_yaw = 2.6
	await wait(0.8)
	print("ПОДСКАЗКА: ", S.use_hint())
	await snap("hold_tp")
	S.use()
	S.use()      # второй раз подряд — ещё жуёт
	print("СЪЕЛ: хп ", H.hp, " осталось ", S.count("berry"))
	await wait(0.4)
	await snap("eat_tp")
	await wait(0.8)
	H.set_first_person(true)
	H.cam_yaw = 0.0
	await wait(0.6)
	await snap("hold_fp")
	S.use()
	await wait(0.4)
	await snap("eat_fp")
	await wait(1.6)
	H.hp = 95.0
	S.use()
	print("СЪЕЛ при 95: хп ", H.hp, " осталось ", S.count("berry"), " в руке «", S.held_id(), "»")
	S.add_item("berry", 2)
	for i in 4:
		if S.slots[i] and S.slots[i].id == "berry":
			S.selected = i
	await wait(1.9)
	S.use()
	print("СЫТЫЙ (100): осталось ", S.count("berry"), " подсказка «", S.use_hint(), "»")
	# сон не лечит
	H.hp = 30.0
	S.warmth = 40.0
	main.atmo.hour = 22.0
	H.global_position = S.fires[0] + Vector3(2.5, 0.5, 0)
	H.velocity = Vector3.ZERO
	S.no_cold = false
	await wait(0.5)
	print("ДО СНА: у костра ", S.near_fire, " время ", main.atmo.clock_text())
	main._on_sleep()
	await wait(2.5)
	print("СОН: хп ", H.hp, " тепло ", S.warmth, " время ", main.atmo.clock_text())
	get_tree().quit()
