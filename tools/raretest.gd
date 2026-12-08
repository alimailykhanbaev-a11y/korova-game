extends Node
## Проверка редких вещей: -- --raretest --seed=5 --hour=12 --weather=clear, снимки в LT_OUT=папка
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
	H.cam_yaw = 0.0
	H.cam_pitch = -0.12
	H.model.rotation.y = 0.0
	H.spring.spring_length = 0.0
func jump_h(H: CharacterBody3D) -> float:
	await wait(0.5)
	var y0: float = H.global_position.y
	var top := y0
	H.jump_once = true
	for i in 70:
		await get_tree().physics_frame
		top = maxf(top, H.global_position.y)
	return top - y0
func _ready() -> void:
	await wait(3.0)
	var H: CharacterBody3D = main.hero
	var S: Node = main.survival
	var L: Node3D = main.loot
	var sp: Vector2 = main.terrain.SPAWN
	# ряд редких на земле
	S.slots = [null, null, null, null]
	H.set_first_person(true)
	H.global_position = Vector3(sp.x + 2.0, main.terrain.height_at(sp.x + 2.0, sp.y - 5.0) + 0.3, sp.y - 5.0)
	H.cam_yaw = 0.0
	H.cam_pitch = -0.45
	await wait(1.0)
	await snap("rare_ground")
	var base := Vector3(sp.x - 6.0, 0, sp.y + 4.0)
	base.y = main.terrain.height_at(base.x, base.z) + 0.3
	for id: String in ["icicle", "dragonpepper", "marshmallow", "jelly", "pickaxe"]:
		S.slots = [{"id": id, "n": 2}, null, null, null]
		S.selected = 0
		H.global_position = base
		H.velocity = Vector3.ZERO
		fp(H)
		await wait(0.8)
		await snap("hold_%s_fp" % id)
		tp(H)
		await wait(0.8)
		await snap("hold_%s_tp" % id)
	# желе: прыжок
	S.clear_buffs()
	H.global_position = Vector3(sp.x, main.terrain.height_at(sp.x, sp.y - 60.0) + 0.4, sp.y - 60.0)
	fp(H)
	var h0: float = await jump_h(H)
	S.slots = [{"id": "jelly", "n": 1}, null, null, null]
	S.use()
	await wait(2.0)
	var h1: float = await jump_h(H)
	print("ЖЕЛЕ: прыжок ", snappedf(h0, 0.01), " → ", snappedf(h1, 0.01), " м, бафы ", S.buffs.keys())
	# маршмеллоу
	H.hp = 30.0
	S.warmth = 40.0
	S.slots = [{"id": "marshmallow", "n": 2}, null, null, null]
	S.use()
	await wait(2.0)
	print("МАРШМЕЛЛОУ: хп ", H.hp, " тепло ", snappedf(S.warmth, 0.1), "; при полных можно ещё: ", S.can_use_loot(), " осталось ", S.count("marshmallow"))
	# драконий перчик — вдали от огня
	var p := Vector2(sp.x, sp.y - 60.0)
	H.global_position = Vector3(p.x, main.terrain.height_at(p.x, p.y) + 0.5, p.y)
	await wait(1.0)
	S.warmth = 60.0
	S.slots = [{"id": "dragonpepper", "n": 1}, null, null, null]
	S.use()
	await wait(2.0)
	var w0: float = S.warmth
	tp(H, 1.2)
	await wait(3.0)
	print("ДРАКОНИЙ ПЕРЧИК: холод ", S.cold_rate, " тепло ", snappedf(w0, 0.1), " → ", snappedf(S.warmth, 0.1), " дым ", H.breath != null and H.breath.emitting)
	await snap("dragon_smoke_tp")
	S.buffs.erase("dragonpepper")
	# кирка
	S.slots = [{"id": "pickaxe", "n": 1}, null, null, null]
	S.use()
	await wait(0.3)
	print("КИРКА: усталость ×", H.tire, " кристалл ", H.crystal_on, " осталось ", S.count("pickaxe"), " бафы ", S.buff_list())
	tp(H, 2.6)
	await wait(0.8)
	await snap("pickaxe_tp")
	fp(H)
	await wait(0.6)
	await snap("pickaxe_fp")
	S.buffs["pickaxe"] = 0.4
	await wait(0.8)
	print("КИРКА кончилась: усталость ×", H.tire, " кристалл ", H.crystal_on)
	# сосулька: ночью
	main.atmo.hour = 22.5
	S.slots = [{"id": "icicle", "n": 2}, null, null, null]
	S.selected = 0
	print("СОСУЛЬКА: можно зажечь при стопке 2: ", S.can_use_loot(), " подсказка ", S.use_hint())
	S.use()
	print("  после: ", S.slots)
	S.slots = [{"id": "icicle", "n": 1}, null, null, null]
	S.use()
	print("  одна: ", S.slots, " бросить можно ", S.can_toss())
	tp(H, 2.6)
	await wait(1.5)
	await snap("icicle_night_tp")
	fp(H)
	H.cam_pitch = -0.5
	var before: int = L.items.size()
	S.toss(0.6)
	await wait(2.0)
	var it: Array = L.items[-1]
	print("  бросил: на земле ", it[0], " светит ещё ", snappedf(it[5], 0.1), " новых ", L.items.size() - before, " в руке «", S.held_id(), "»")
	await snap("icicle_thrown")
	H.global_position = it[1] + Vector3(0, 0.3, 1.0)
	H.cam_pitch = -0.8
	await wait(0.5)
	S.take()
	print("  поднял: ", S.slots)
	S.slots[0].t = 0.3
	await wait(0.6)
	print("  погасла: ", S.slots)
	get_tree().quit()
