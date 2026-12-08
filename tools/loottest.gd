extends Node
## Проверка вещей-лута: -- --loottest --shot=movie --seed=5 --hour=12 --weather=clear, снимки в LT_OUT=папка
var main: Node3D
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout
func snap(nm: String) -> void:
	if OS.has_environment("LT_OUT"):
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OS.get_environment("LT_OUT") + "/" + nm + ".png")
func pick(id: String) -> void:
	var S: Node = main.survival
	for i in 4:
		if S.slots[i] and S.slots[i].id == id:
			S.selected = i
func _ready() -> void:
	await wait(3.0)
	var H: CharacterBody3D = main.hero
	var S: Node = main.survival
	var L: Node3D = main.loot
	print("НА ЗЕМЛЕ: ", L.items.map(func(q: Array) -> String: return q[0]))
	S.selected = 3
	H.set_first_person(true)
	H.global_position = Vector3(1.7, H.global_position.y, main.terrain.SPAWN.y - 1.6)
	H.cam_yaw = 0.0
	H.cam_pitch = -0.62
	await wait(1.0)
	await snap("ground")
	# берёт через E, стопка не больше трёх
	S.slots = [null, null, null, null]
	for id: String in L.ITEMS:
		var p := Vector3.ZERO
		for k in 3:
			for q in L.items:
				if q[0] == id and not q[3]:
					p = q[1]
					break
			H.global_position = p + Vector3(0, 0.3, 1.0)
			H.velocity = Vector3.ZERO
			H.cam_pitch = -0.7
			await wait(0.25)
			var t: Array = S.take_target()
			S.take()
			if k == 0:
				print(id, ": E → ", t.slice(0, 2), " подсказки ", S.hints())
		print("  в ячейках ", S.slots)
		if id == "chocolate":
			S.slots[0] = null      # место для остальных
	S.slots = [null, null, null, null]
	for k in 4:
		print("место для 4-го мяса: ", S.has_room("jerky"), " положил ", S.add_item("jerky", 1), " → ", S.slots[0], S.slots[1])
	S.slots = [{"id": "jerky", "n": 3}, {"id": "jerky", "n": 1}, {"id": "thermos", "n": 1}, {"id": "pepper", "n": 1}]
	print("полно: мясо ", S.has_room("jerky"), " дрова ", S.has_room("drywood"))
	for id: String in ["jerky", "thermos", "chocolate", "pepper", "drywood"]:
		S.slots = [{"id": id, "n": 2}, null, null, null]
		S.selected = 0
		for fp in [true, false]:
			H.set_first_person(fp)
			H.cam_pitch = -0.12
			H.model.rotation.y = 0.0
			H.cam_yaw = 0.0 if fp else 2.6
			H.spring.spring_length = 0.0 if fp else 2.4
			await wait(0.9)
			await snap("hold_%s_%s" % [id, "fp" if fp else "tp"])
		if id == "drywood":
			continue
		for full in [true, false]:
			H.hp = 100.0 if full else 40.0
			S.warmth = 100.0 if full else 30.0
			if full and id in ["jerky", "thermos"]:
				S.use()
				print(id, " при полном: осталось ", S.count(id))
				continue
			if full:
				continue
			var cold0: float = S.cold_rate
			S.use()
			await wait(0.05)
			print(id, ": хп ", H.hp, " тепло ", snappedf(S.warmth, 0.1), " осталось ", S.count(id), " бафы ", S.buffs, " бег×", H.haste, " силы×", H.tire, " холод ", snappedf(cold0, 0.001), "→", snappedf(S.cold_rate, 0.001))
			await wait(0.5)
			await snap("eat_%s_tp" % id)
			await wait(2.0)
	# скорость
	H.set_first_person(true)
	H.cam_pitch = 0.0
	H.global_position = Vector3(0, main.terrain.height_at(0, main.terrain.SPAWN.y - 1.0) + 0.3, main.terrain.SPAWN.y - 1.0)
	for k in 2:
		S.clear_buffs()
		if k == 1:
			S.buffs["chocolate"] = 60.0
			S._apply_buffs()
		H.auto_run = true
		H.auto_stop_at = 0.0
		H.cam_yaw = 0.0
		print("  где ", H.global_position, " ловушка ", H.limp(), H.in_scene, H.grip, " пол ", H.is_on_floor())
		H.auto_walk = true
		await wait(1.6)
		print("бег ", "с шоколадом " if k else "обычный ", snappedf(Vector2(H.velocity.x, H.velocity.z).length(), 0.1))
		H.auto_walk = false
		await wait(0.8)
	H.auto_run = false
	# баф кончается и гаснет сам
	S.buffs = {"chocolate": 0.3, "pepper": 60.0}
	await wait(0.2)
	await snap("buffs")
	await wait(0.6)
	print("после конца: ", S.buffs, " бег×", H.haste)
	# бросок и поднять
	S.slots = [{"id": "thermos", "n": 1}, {"id": "drywood", "n": 3}, {"id": "brazier", "n": 1}, {"id": "fuel", "n": 1}]
	S.selected = 0
	await wait(0.4)
	var before: int = L.state(0).size()
	S.toss(0.5)
	await wait(2.0)
	print("бросил термос: на земле стало больше на ", L.state(0).size() - before, " в руке «", S.held_id(), "»")
	# дрова в жаровню: две порции
	S.selected = 2
	H.cam_pitch = -0.6
	await wait(0.4)
	S.use()
	await wait(0.5)
	S.selected = 1
	print("подсказка: ", S.hints())
	S.use()
	print("сухие дрова: горит ", snappedf(main.brazier.time_left(), 0.1), " с (обычная ", main.brazier.BURN_TIME, "), осталось ", S.count("drywood"))
	S.use()
	print("ещё: ", snappedf(main.brazier.time_left(), 0.1))
	await wait(0.3)
	await snap("brazier")
	# ночь: жаровня сама берёт ветки, потом сухие дрова
	main.brazier.fuel_in = 0
	main.brazier.burn = 5.0
	print("ночью горела ", snappedf(main.brazier.consume(1000.0, S), 0.1), " с из 5 + ветка 45 + дрова 90 = 140")
	# сохранение
	var st: Array = L.state(0)
	L.restore(st)
	print("сохранение: было ", st.size(), " стало ", L.state(0).size())
	S.buffs = {"pepper": 50.0}
	S.lose_all()
	print("смерть: ", S.slots, S.buffs, " бег×", H.haste)
	get_tree().quit()
