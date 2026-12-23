extends Node
## Рюкзаки по карте: -- --scattertest, снимки в LT_OUT
var main: Node3D
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout
func snap(nm: String) -> void:
	if OS.has_environment("LT_OUT"):
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OS.get_environment("LT_OUT") + "/" + nm + ".png")
func _ready() -> void:
	await wait(4.0)
	var L: Node3D = main.loot
	var S: Node = main.survival
	var sp: Vector2 = main.terrain.SPAWN
	var n_in := {}
	var tiers := [0, 0, 0]
	var near := []
	for i in L.packs.size():
		var pk: Array = L.packs[i]
		n_in[pk[2].size()] = n_in.get(pk[2].size(), 0) + 1
		for id: String in pk[2]:
			tiers[L.ITEMS[id].tier] += 1
		near.append([Vector2(pk[0].x, pk[0].z).distance_to(sp), i])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	print("РЮКЗАКОВ: ", L.packs.size(), "  по числу вещей: ", n_in, "  вещей по редкости (об/ред/супер): ", tiers)
	print("БЛИЖАЙШИЕ РЮКЗАКИ: ", near.slice(0, 4).map(func(q: Array) -> String: return "%d м %s" % [int(q[0]), str(L.packs[q[1]][2])]))
	# редкость по высоте рюкзака, все локации сразу (шанс зависит только от высоты)
	var by_h := {}
	for l in main.terrain.loc_count():
		for q: Array in L.plan_packs(l):
			var b := int(main.terrain.coarse_height(q[0].x, q[0].y) / 300.0) * 300
			if not by_h.has(b):
				by_h[b] = [0, 0, 0, 0]
			by_h[b][3] += 1
			for id: String in q[2]:
				by_h[b][L.ITEMS[id].tier] += 1
	var hs := by_h.keys()
	hs.sort()
	for b: int in hs:
		print("ВЫСОТА %d–%d м: рюкзаков %d, вещей об/ред/супер %s" % [b, b + 300, by_h[b][3], str(by_h[b].slice(0, 3))])
	var H: CharacterBody3D = main.hero
	for k in 2:
		var i: int = near[k][1]
		var at: Vector3 = L.packs[i][0]
		H.global_position = at + Vector3(0, 1.0, 1.6)
		H.velocity = Vector3.ZERO
		H.set_first_person(true)
		H.cam_yaw = 0.0
		H.cam_pitch = -0.6
		await wait(1.5)
		print("ПОДСКАЗКИ: ", S.hints())
		await snap("pack%d_closed" % k)
		S.take()
		await wait(1.4)
		await snap("pack%d_open" % k)
		print("ПОДСКАЗКИ ПОСЛЕ: ", S.hints())
	get_tree().quit()
