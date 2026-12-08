extends Node
## Проверка птицы-крикуна: -- --birdtest --seed=5 --hour=12 --weather=clear, снимки в LT_OUT=папка
var main: Node3D
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout
func snap(nm: String) -> void:
	if OS.has_environment("LT_OUT"):
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OS.get_environment("LT_OUT") + "/" + nm + ".png")
func tp(H: CharacterBody3D, yaw := 2.6) -> void:
	H.set_first_person(false)
	H.cam_yaw = yaw
	H.cam_pitch = -0.15
	H.model.rotation.y = 0.0
	H.spring.spring_length = 2.4
func fp(H: CharacterBody3D) -> void:
	H.set_first_person(true)
	H.cam_pitch = -0.12
	H.spring.spring_length = 0.0
func look(H: CharacterBody3D, at: Vector3) -> void:
	var v: Vector3 = at - H.rig.global_position
	H.cam_yaw = atan2(-v.x, -v.z)
	H.cam_pitch = atan2(v.y, Vector2(v.x, v.z).length())
func bird_i() -> int:
	for i in main.loot.items.size():
		var it: Array = main.loot.items[i]
		if it[0] == "bird" and not it[3]:
			return i
	return -1
func deer_report(at: Vector3, r: float) -> String:
	var out := []
	for d: Node3D in main.deer:
		var dist := d.global_position.distance_to(at)
		if dist < r:
			out.append("%d:%dм" % [d.state, roundi(dist)])
	return str(out)
func _ready() -> void:
	await wait(3.0)
	var H: CharacterBody3D = main.hero
	var S: Node = main.survival
	var L: Node3D = main.loot
	S.no_cold = true
	S.slots = [null, null, null, null]
	# 1. птица на земле, ходит и клюёт
	var i := bird_i()
	var bp: Vector3 = L.items[i][1]
	H.global_position = bp + Vector3(0.0, 0.3, 2.2)
	H.velocity = Vector3.ZERO
	fp(H)
	look(H, bp + Vector3(0, 0.1, 0))
	await wait(1.5)
	await snap("bird_ground")
	var b0: Vector3 = L.items[i][1]
	await wait(3.0)
	print("ПТИЦА на земле: сдвинулась за 3 с на ", snappedf(b0.distance_to(L.items[i][1]), 0.01), " м")
	# 2. бегом — улетает
	bp = L.items[i][1]
	H.global_position = Vector3(bp.x, main.terrain.height_at(bp.x, bp.z + 9.0) + 0.3, bp.z + 9.0)
	H.cam_yaw = 0.0
	H.auto_run = true
	H.auto_walk = true
	for k in 6:
		await wait(0.2)
		print("   бег: скорость ", snappedf(Vector2(H.velocity.x, H.velocity.z).length(), 0.1), " до птицы ", snappedf(Vector2(H.global_position.x - L.items[i][1].x, H.global_position.z - L.items[i][1].z).length(), 0.1), " летит ", L._birds.values()[0].fly if not L._birds.is_empty() else -1.0)
	H.auto_run = false
	H.auto_walk = false
	await wait(1.2)
	print("  бегом подбежал: улетела на ", snappedf(bp.distance_to(L.items[i][1]), 0.1), " м")
	# шагом с 6 м — не улетает
	bp = L.items[i][1]
	H.global_position = Vector3(bp.x, main.terrain.height_at(bp.x, bp.z + 6.0) + 0.3, bp.z + 6.0)
	H.velocity = Vector3.ZERO
	H.cam_yaw = atan2(-(bp.x - H.global_position.x), -(bp.z - H.global_position.z))
	await wait(0.3)
	H.auto_walk = true
	await wait(1.1)
	H.auto_walk = false
	await wait(0.3)
	print("  шагом подошёл до ", snappedf(Vector2(H.global_position.x - L.items[i][1].x, H.global_position.z - L.items[i][1].z).length(), 0.1), " м: птица сдвинулась на ", snappedf(bp.distance_to(L.items[i][1]), 0.1), " м")
	if OS.has_environment("ONLY_RUN"):
		get_tree().quit()
		return
	# 3. шагом — подпускает, E — поймал
	bp = L.items[i][1]
	H.global_position = bp + Vector3(0.0, 0.3, 1.2)
	H.velocity = Vector3.ZERO
	look(H, bp)
	await wait(0.4)
	print("  подсказки рядом: ", S.hints())
	S.take()
	print("  поймал: ", S.slots)
	S.selected = 0
	fp(H)
	H.cam_yaw = 0.0
	await wait(0.8)
	await snap("bird_hold_fp")
	tp(H)
	await wait(0.8)
	await snap("bird_hold_tp")
	# 4. ночь в Снежном лесу: олень гонится — сжал птицу
	main.atmo.hour = 23.0
	var sp: Vector2 = main.terrain.SPAWN
	var f := Vector3.INF
	for k in 200:
		var z := sp.y - 40.0 - k * 15.0
		if main.terrain.location_at(sp.x, z) == 1:
			f = Vector3(sp.x + 60.0, 0, z - 320.0)
			break
	f.y = main.terrain.height_at(f.x, f.z) + 0.5
	H.global_position = f
	H.velocity = Vector3.ZERO
	var d: Node3D = null
	for k in 40:
		await wait(0.5)
		H.hp = 100.0
		var bd := INF
		for q: Node3D in main.deer:
			var dd := q.global_position.distance_to(H.global_position)
			if dd < bd:
				bd = dd
				d = q
		if d and bd < 120.0:
			break
	if d == null:
		print("ОЛЕНЕЙ НЕТ"); get_tree().quit(); return
	for k in 16:          # превращение и экран загрузки
		await wait(0.5)
		H.hp = 100.0
	var dp: Vector3 = d.global_position
	var p := dp + Vector3(14.0, 0, 0)
	H.global_position = Vector3(p.x, main.terrain.height_at(p.x, p.z) + 0.4, p.z)
	H.velocity = Vector3.ZERO
	fp(H)
	look(H, dp + Vector3(0, 1.2, 0))
	for k in 20:
		await wait(0.3)
		H.hp = 100.0
		look(H, d.global_position + Vector3(0, 1.2, 0))
		if d.state == 4:
			break
	print("ОЛЕНИ до крика (состояние:расстояние, 4 — гонится, 8 — бежит прочь): ", deer_report(H.global_position, 60.0))
	await snap("deer_chase")
	H.cam_pitch = -0.25
	S.use()
	await wait(0.45)
	await snap("bird_cry_fp")
	tp(H, 1.2)
	H.spring.spring_length = 4.5
	await wait(0.25)
	await snap("bird_cry_tp")
	await wait(2.5)
	H.hp = 100.0
	print("  после крика: ", deer_report(H.global_position, 80.0), " птица ", S.slots[0])
	await wait(6.0)
	print("  через 9 с: ", deer_report(H.global_position, 120.0), " хп ", H.hp)
	await snap("deer_fled")
	# 5. ещё два крика; потом рискованные
	for k in 2:
		await wait(1.0)
		S.use()
	await wait(1.0)
	print("  три крика: ", S.slots[0], " подсказка «", S.use_hint(), "»")
	S.bird_fate = "pop"
	fp(H)
	H.cam_yaw = 0.0
	S.use()
	await wait(0.25)
	await snap("bird_pop")
	await wait(1.0)
	print("ЛОПНУЛА: ", S.slots)
	await wait(8.0)
	S.bird_fate = "call"
	S.slots = [{"id": "bird", "n": 1, "t": 3.0}, null, null, null]
	H.hp = 100.0
	S.use()
	await wait(0.5)
	tp(H, 1.2)
	H.spring.spring_length = 4.5
	await snap("bird_call")
	print("НАОБОРОТ: ", S.slots, " олени (9 — бегут к месту крика): ", deer_report(H.global_position, 170.0))
	await wait(5.0)
	print("  через 5 с: ", deer_report(H.global_position, 170.0))
	S.bird_fate = "away"
	S.slots = [{"id": "bird", "n": 1, "t": 3.0}, null, null, null]
	main.atmo.hour = 12.0
	fp(H)
	H.cam_yaw = 0.0
	H.cam_pitch = 0.2
	S.use()
	await wait(1.4)
	await snap("bird_away")
	print("УЛЕТЕЛА: ", S.slots)
	get_tree().quit()
