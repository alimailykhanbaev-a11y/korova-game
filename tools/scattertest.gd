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
	for k in (0 if "--iceonly" in OS.get_cmdline_user_args() else 2):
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
	await ice_check()
	get_tree().quit()

## Царство льда: сколько рюкзаков, лежат ли на земле, открываются ли
func ice_check() -> void:
	var L: Node3D = main.loot
	var tr: Node3D = main.terrain
	var l: int = tr._king
	if l < 0:
		return
	var t0 := Time.get_ticks_msec()
	var pl: Array = L._plan_packs(l)
	print("ЛЁД: рюкзаков ", pl.size(), ", расчёт ", Time.get_ticks_msec() - t0, " мс, повтор тот же: ", str(pl) == str(L._plan_packs(l)))
	var H: CharacterBody3D = main.hero
	for k in 3:
		var p: Vector2 = pl[pl.size() - 1 - k * 40][0]
		main.locations.load_around(Vector3(p.x, tr.height_at(p.x, p.y), p.y), 130.0)
		L.scatter(l)
		var i := -1
		for j in L.packs.size():
			if Vector2(L.packs[j][0].x, L.packs[j][0].z).distance_to(p) < 0.1:
				i = j
		if i < 0:
			print("ЛЁД: рюкзак не найден ", p)
			continue
		H.global_position = L.packs[i][0] + Vector3(0, 1.5, 1.6)
		H.velocity = Vector3.ZERO
		await wait(1.0)
		# первый раз входит заставка Царства льда: пропускаем пробелом
		var lim := Time.get_ticks_msec() + 25000
		while main.crossing and Time.get_ticks_msec() < lim:
			var e := InputEventKey.new()
			e.keycode = KEY_SPACE
			e.physical_keycode = KEY_SPACE
			e.pressed = true
			Input.parse_input_event(e)
			await wait(0.3)
			e = e.duplicate()
			e.pressed = false
			Input.parse_input_event(e)
			await wait(0.3)
		var at: Vector3 = L.packs[i][0]
		print("ЛЁД: рюкзак ", at.round(), " над землёй ", snappedf(at.y - tr.height_at(p.x, p.y), 0.01), " внутри ", L.packs[i][2])
		H.controls_enabled = true
		H.global_position = at + Vector3(0, tr.height_at(at.x, at.z + 1.6) - at.y + 0.2, 1.6)
		H.velocity = Vector3.ZERO
		H.set_first_person(true)
		H.cam_yaw = 0.0
		for j in 6:
			await wait(0.2)
			var to: Vector3 = at + Vector3(0, 0.3, 0) - H.camera.global_position
			H.cam_yaw = atan2(-to.x, -to.z)
			H.cam_pitch = atan2(to.y, Vector2(to.x, to.z).length())
			if H.global_position.distance_to(at) > 2.5:
				var hp := H.global_position
				print("ЛЁД: героя уносит: ", snappedf(hp.distance_to(at), 0.1), " м, скорость ", H.velocity.round(), " на земле ", H.is_on_floor(), " лёд ", snappedf(tr.ice_k(hp.x, hp.z), 0.01), " склон ", snappedf(tr.normal_at(hp.x, hp.z).y, 0.01), " над землёй ", snappedf(hp.y - tr.height_at(hp.x, hp.z), 0.1), " limp ", H.limp())
		await snap("ice%d" % k)
		main.survival.take()
		await wait(1.0)
		print("ЛЁД: открыт ", L.packs[i][3], ", герой в ", snappedf(H.global_position.distance_to(at), 0.1), " м")
	var bad := 0
	var fine := 0
	for pk in L.packs:
		if pk[1] == null or tr.tiles[tr.tile_at(pk[0].x, pk[0].z)] == null or not is_nan(tr.ruin_floor(pk[0].x, pk[0].z)):
			continue
		fine += 1
		if absf(pk[0].y - tr.height_at(pk[0].x, pk[0].z)) > 0.02:
			bad += 1
	# луч сверху: не накрыт ли рюкзак льдиной
	var sp: Array = main.IceKingdom.spots(tr, l)
	var under := 0
	for pk in L.packs:
		if pk[1] == null or pk[4] != l or not tr.ready_at(pk[0].x, pk[0].z):
			continue
		var rq := PhysicsRayQueryParameters3D.create(pk[0] + Vector3(0, 40, 0), pk[0] + Vector3(0, 0.3, 0))
		var hit: Dictionary = L.get_world_3d().direct_space_state.intersect_ray(rq)
		if hit.is_empty() or hit.position.y - pk[0].y < 1.0 or hit.collider == H:
			continue
		under += 1
		var p := Vector2(pk[0].x, pk[0].z)
		var dw := INF
		for w: Array in sp[0]:
			dw = minf(dw, p.distance_to(w[1]))
		var ds := INF
		for c: Vector2 in sp[1]:
			ds = minf(ds, p.distance_to(c))
		print("ЛЁД: накрыт ", pk[0].round(), " высота льда ", snappedf(hit.position.y - pk[0].y, 0.1), " волна ", int(dw), " шпиль ", snappedf(ds, 0.1), " ущелье<20 ", tr.near_crevasse(p.x, p.y, 20.0), " руины ", tr.in_ruin(p.x, p.y, 5.0), " ", hit.collider)
	print("ЛЁД: накрыто льдом ", under)
	print("ЛЁД: на загруженной земле рюкзаков ", fine, ", не на земле ", bad)
