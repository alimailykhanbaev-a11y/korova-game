extends Node
## Проверка: олени не проходят сквозь деревья и камни.
## -- --deertrees --shot=movie --seed=5 --nocold --hour=13 [DT_OFF=1 — как было раньше, без обхода] [DT_OUT=папка]
## Меряем по настоящим телам (физика): сколько раз середина оленя оказалась внутри ствола/камня.
var main: Node3D
var inside := 0
var checks := 0
var who := {}
var walked := 0.0
var last := {}
var on := false
var heads := 0
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout
func snap(nm: String) -> void:
	if OS.has_environment("DT_OUT"):
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OS.get_environment("DT_OUT") + "/" + nm + ".png")
func _physics_process(_d: float) -> void:
	if OS.has_environment("DT_OFF"):
		main.terrain._solids = {}
	if not on:
		return
	var sp := main.get_world_3d().direct_space_state
	for d in main.deer:
		if not is_instance_valid(d) or not main.locations.near_ready(d.global_position, 5.0):
			continue
		if last.has(d):
			walked += minf(5.0, Vector2(d.position.x - last[d].x, d.position.z - last[d].z).length())
		last[d] = d.position
		var q := PhysicsPointQueryParameters3D.new()
		q.position = d.global_position + Vector3(0, 0.9, 0)
		checks += 1
		if d.up_k < 0.1:
			var qh := PhysicsPointQueryParameters3D.new()
			qh.position = d.global_position + Vector3(-sin(d.yaw), 1.0, -cos(d.yaw)) * Vector3(0.85, 1, 0.85)
			for r in sp.intersect_point(qh):
				if r.collider is StaticBody3D and not r.collider.has_meta("ground") and not r.collider.has_meta("leaf"):
					heads += 1
					break
		for r in sp.intersect_point(q):
			if r.collider is StaticBody3D and not r.collider.has_meta("ground") and not r.collider.has_meta("leaf"):
				inside += 1
				who[d] = true
				break
func phase(nm: String, s: float) -> void:
	heads = 0; inside = 0; checks = 0; walked = 0.0; who = {}; last = {}
	on = true
	var hits := 0
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < s * 1000.0:
		await get_tree().process_frame
		if main.hero.hp < 9000.0:
			hits += 1
		main.hero.hp = 9000.0
	on = false
	var tm := Time.get_ticks_usec()
	for k in 20:
		for d in near_hero():
			d._think(0.004)
	print("  морда в дереве: ", heads, "; олени думают за кадр все разом: ", (Time.get_ticks_usec() - tm) / 20000.0, " мс")
	print("%s: оленей %d, прошли всего %.0f м, внутри дерева %d из %d замеров, разных оленей %d, ударов по герою %d, кадров/с %.0f" % [nm, main.deer.size(), walked, inside, checks, who.size(), hits, Engine.get_frames_per_second()])
func near_hero() -> Array:
	var out: Array = main.deer.filter(func(x: Variant) -> bool: return is_instance_valid(x))
	var hp: Vector3 = main.hero.global_position
	out.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_to(hp) < b.global_position.distance_to(hp))
	return out
func _ready() -> void:
	await wait(4.0)
	var H: CharacterBody3D = main.hero
	main.survival.no_cold = true
	main.locations.load_now(1)
	main.locations.advance(1)
	await wait(1.0)
	var r: Rect2 = main.terrain.loc_rect(1)
	var c: Vector2 = r.get_center()
	seed(1)
	for i in 400:
		var x := c.x + randf_range(-400, 400)
		var z := c.y + randf_range(-150, 150)
		if main.terrain.location_at(x, z) == 1 and main.terrain.normal_at(x, z).y > 0.9 and not main.terrain.near_crevasse(x, z, 30.0):
			H.global_position = Vector3(x, main.terrain.height_at(x, z) + 0.4, z)
			H.velocity = Vector3.ZERO
			break
	await wait(12.0)
	print("герой ", H.global_position.round(), " стволов рядом ", main.terrain.solids_near(H.global_position.x, H.global_position.z, 30.0).size())
	await phase("ДЕНЬ, бродят", 40.0)
	for d in near_hero().slice(0, 15):
		d._start_flee()
	await phase("ДЕНЬ, убегают", 14.0)
	await snap("flee")
	main.atmo.hour = 21.2
	H.hp = 9000.0
	await wait(4.0)
	var n := 0
	for d in near_hero().slice(0, 10):
		d.grudge = H
		d.state = 4
		n += 1
	await phase("НОЧЬ, гонятся", 45.0)
	var ds := []
	for d in near_hero().slice(0, 10):
		ds.append(snappedf(d.global_position.distance_to(H.global_position), 0.1))
	print("расстояния до героя у ", n, " погонщиков: ", ds)
	await snap("night")
	get_tree().quit()
