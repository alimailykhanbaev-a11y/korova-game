extends Node
## Сетевая проверка выхода на круг (13.12.2026): хост — --host, прыгает 0 → 1, стоит, сходит, встаёт снова (улетает к 0).
## Друг (--join) стоит у пада 1 и пишет: заряд пада 1, где кукла хоста. Запуск: -- --portalnet=ПАПКА (с INTRO_SKIP=1).
var main: Node3D
var dir := ""
var P: Node3D

func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout

func _ready() -> void:
	for ch in main.get_children():
		if ch.get_script() != null and str(ch.get_script().resource_path).ends_with("portals.gd"):
			P = ch
	var T: Node3D = main.terrain
	while main.hero == null or main.hero.in_scene or not main.hero.controls_enabled or get_tree().root.has_node("LoadScreen"):
		await wait(0.3)
	await wait(2.0)
	var h: CharacterBody3D = main.hero
	var p0: Vector3 = T.portals[0][0]
	var p1: Vector3 = T.portals[1][0]
	var f1: Vector2 = T.portals[1][1]
	var fv := Vector3(f1.x, 0, f1.y)
	if Net.is_host:
		main.locations.load_around(p0, 60.0)
		h.global_position = p0 + Vector3(0, 3, 0)
		await wait(6.0)
		var g0: Vector3 = P.spot(0)
		h.global_position = g0 + Vector3(0, 1.2, 0)
		await wait(3.0)
		var g1: Vector3 = P.spot(1)
		print("PNET хост прилетел: от центра пада 1 ", Vector2(h.global_position.x - g1.x, h.global_position.z - g1.z).length())
		await wait(5.0)
		h.global_position = g1 + fv * 5.0 + Vector3(0, 1.0, 0)
		await wait(2.0)
		h.global_position = g1 + Vector3(0, 1.2, 0)
		await wait(4.0)
		print("PNET хост снова встал — у пада 0? ", Vector2(h.global_position.x - g0.x, h.global_position.z - g0.z).length() < 3.0)
		await wait(3.0)
	else:
		main.locations.load_around(p1, 60.0)
		h.global_position = p1 + fv * 7.0 + Vector3(0, 2, 0)
		await wait(3.0)
		var g1: Vector3 = P.spot(1)
		h.global_position = g1 + fv * 6.5 + Vector3(0, 1.0, 0)
		h.cam_yaw = atan2(fv.x, fv.z)
		for k in 36:
			await wait(0.5)
			var hp: Variant = null
			for pp: CharacterBody3D in main.netgame.puppets.values():
				hp = Vector2(pp.global_position.x - g1.x, pp.global_position.z - g1.z).length()
			print("PNET друг t=", k * 0.5, " заряд пада1 ", snappedf(P.charge[1], 0.01), " хост от центра пада1 ", snappedf(hp, 0.01) if hp != null else null)
			if k == 14:
				var fc := Camera3D.new()
				main.add_child(fc)
				fc.global_position = g1 + fv * 6.0 + Vector3(-fv.z, 0, fv.x) * 2.5 + Vector3(0, 2.8, 0)
				fc.look_at(g1 + Vector3(0, 1.0, 0), Vector3.UP)
				fc.current = true
				await wait(0.3)
				DirAccess.make_dir_recursive_absolute(dir)
				get_viewport().get_texture().get_image().save_png(dir + "/friend_sees_host_on_pad.png")
				fc.queue_free()
	get_tree().quit()
