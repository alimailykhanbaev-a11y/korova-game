extends Node
## Проверка термоса сверх полной полоски: -- --thermostest --seed=5 --hour=12 --weather=clear, снимки в LT_OUT=папка
var main: Node3D
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout
func snap(nm: String) -> void:
	if OS.has_environment("LT_OUT"):
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OS.get_environment("LT_OUT") + "/" + nm + ".png")
func _ready() -> void:
	await wait(3.0)
	var S: Node = main.survival
	S.slots = [{"id": "thermos", "n": 3}, null, null, null]
	S.selected = 0
	S.warmth = 100.0
	for k in 3:
		var w0: float = S.warmth
		print("ТЕРМОС ", k + 1, ": можно ", S.can_use_loot())
		S.use()
		await wait(0.1)
		print("  тепло ", snappedf(w0, 0.1), " → ", snappedf(S.warmth, 0.1), " осталось ", S.count("thermos"))
		await wait(2.5)
		await snap("thermos_%d" % (k + 1))
	S.warmth = 180.0
	S.slots = [{"id": "thermos", "n": 2}, null, null, null]
	S.use()
	await wait(0.1)
	print("со 180: ", snappedf(S.warmth, 0.1), "; при 200 можно ещё: ", S.can_use_loot())
	await wait(2.5)
	print("у огня: костёр ", S.near_fire, " жаровня ", S.near_brazier, " тепло ", snappedf(S.warmth, 0.1))
	var H: CharacterBody3D = main.hero
	var p: Vector2 = main.terrain.SPAWN + Vector2(0, -60)
	H.global_position = Vector3(p.x, main.terrain.height_at(p.x, p.y) + 0.5, p.y)
	await wait(1.0)
	var w1: float = S.warmth
	await wait(5.0)
	print("вдали: костёр ", S.near_fire, " жаровня ", S.near_brazier, " холод ", snappedf(S.cold_rate, 0.01), "/с, за 5 с: ", snappedf(w1, 0.1), " → ", snappedf(S.warmth, 0.1))
	await snap("thermos_hud")
	get_tree().quit()
