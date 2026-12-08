extends Node
## Проверка суперредких: -- --supertest --seed=5 --hour=12 --weather=clear, снимки в LT_OUT=папка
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
func _ready() -> void:
	await wait(3.0)
	var H: CharacterBody3D = main.hero
	var S: Node = main.survival
	var B: Node3D = main.brazier
	var sp: Vector2 = main.terrain.SPAWN
	# ряд суперредких на земле: днём и ночью
	S.slots = [null, null, null, null]
	H.set_first_person(true)
	H.global_position = Vector3(sp.x + 1.5, main.terrain.height_at(sp.x + 1.5, sp.y - 9.0) + 0.3, sp.y - 9.0)
	H.cam_yaw = 0.0
	H.cam_pitch = -0.4
	await wait(1.0)
	await snap("super_ground_day")
	main.atmo.hour = 22.5
	await wait(1.0)
	await snap("super_ground_night")
	main.atmo.hour = 12.0
	var base := Vector3(sp.x, 0, sp.y - 60.0)
	base.y = main.terrain.height_at(base.x, base.z) + 0.4
	for id: String in ["ember", "mittens", "compass", "cloud", "dragonpepper"]:
		S.slots = [{"id": id, "n": 1}, {"id": "jelly", "n": 1}, {"id": "icicle", "n": 1}, null]
		S.selected = 0
		H.global_position = base
		H.velocity = Vector3.ZERO
		fp(H)
		await wait(0.8)
		await snap("hold_%s_fp" % id)
		tp(H)
		await wait(0.6)
		await snap("hold_%s_tp" % id)
	# компас: показывает на ветки, на сухие дрова — золотом
	S.slots = [{"id": "compass", "n": 1}, null, null, null]
	S.selected = 0
	fp(H)
	await wait(1.0)
	print("КОМПАС: цель ", S.compass_to, " золото ", S.compass_gold, " до ", snappedf(S.compass_d, 0.1), " м")
	main.loot.add("drywood", Vector2(base.x + 30.0, base.z - 20.0))
	await wait(0.6)
	print("  + сухие дрова в 36 м: золото ", S.compass_gold, " до ", snappedf(S.compass_d, 0.1), " м")
	H.cam_pitch = -0.7
	await wait(0.3)
	await snap("compass_gold_fp")
	# рукавицы: надеть, сил тратится вдвое меньше, ячейка свободна; снять — в пустую ячейку
	S.slots = [{"id": "mittens", "n": 1}, null, null, null]
	S.selected = 0
	print("РУКАВИЦЫ: подсказка ", S.use_hint())
	S.use()
	await wait(0.2)
	print("  надел: усталость ×", H.tire, " ячейки ", S.slots, " бафы ", S.buff_list(), " подсказка ", S.use_hint())
	tp(H)
	await wait(0.5)
	await snap("mittens_on_tp")
	S.use()
	print("  снял: ", S.slots, " усталость ×", H.tire)
	# облачко: выпустить, падение с 25 м без урона
	S.slots = [{"id": "cloud", "n": 1}, null, null, null]
	S.selected = 0
	S.use()
	await wait(1.5)
	tp(H, 2.2)
	await wait(1.0)
	await snap("cloud_out_tp")
	H.hp = 100.0
	H.global_position = base + Vector3(0, 25.0, 0)
	H.velocity = Vector3.ZERO
	H.fall_h = 0.0
	await wait(1.0)
	await snap("cloud_dive_tp")
	await wait(2.5)
	print("ОБЛАЧКО: упал с 25 м, хп ", H.hp, " бафы ", S.buffs.keys(), " подсказка ", S.use_hint())
	S.use()
	print("  позвал: ", S.slots, " облачко ", H.cloud_node != null)
	H.hp = 100.0
	H.global_position = base + Vector3(0, 25.0, 0)
	H.velocity = Vector3.ZERO
	H.fall_h = 0.0
	await wait(3.5)
	print("  без облачка с 25 м: хп ", H.hp)
	H.hp = 100.0
	# уголёк в жаровню
	main.atmo.hour = 21.0
	B.give(H)
	S.slots = [{"id": "brazier", "n": 1}, {"id": "ember", "n": 1}, null, null]
	S.selected = 0
	fp(H)
	H.cam_pitch = -0.5
	await wait(0.3)
	S.use()
	await wait(0.5)
	S.selected = 1
	print("УГОЛЁК: подсказка ", S.use_hint(), " жаровня горит ", B.lit)
	S.use()
	await wait(0.3)
	var b0: float = B.burn
	await wait(2.0)
	print("  положил: горит ", B.lit, " уголёк ", B.ember, " топливо тратится ", B.burn != b0, " ячейки ", S.slots, " подсказка ", S.use_hint())
	tp(H, 2.4)
	await wait(0.8)
	await snap("ember_brazier_tp")
	S.use()
	await wait(0.3)
	print("  достал: горит ", B.lit, " уголёк ", B.ember, " ячейки ", S.slots)
	# сон с угольком
	S.selected = 0
	S.use()
	print("  снова положил: уголёк ", B.ember)
	var night: Dictionary = S.sleep_until_morning()
	print("  ночь с угольком: проспал ", snappedf(night.hours, 0.1), " ч, вся ночь ", night.full)
	get_tree().quit()
