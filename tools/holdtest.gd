extends Node
## Все вещи-лут в руке: -- --holdtest --seed=5 --hour=12 --weather=clear, снимки в LT_OUT=папка (HT_ONLY=id,id — только эти)
var main: Node3D
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout
func snap(nm: String) -> void:
	if OS.has_environment("LT_OUT"):
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OS.get_environment("LT_OUT") + "/" + nm + ".png")
func _ready() -> void:
	await wait(3.0)
	var H: CharacterBody3D = main.hero
	var S: Node = main.survival
	S.no_cold = true
	var sp: Vector2 = main.terrain.SPAWN
	var base := Vector3(sp.x, 0, sp.y + 30.0)
	base.y = main.terrain.height_at(base.x, base.z) + 0.4
	var only: Array = OS.get_environment("HT_ONLY").split(",", false) if OS.has_environment("HT_ONLY") else []
	for id: String in main.loot.ITEMS:
		if main.loot.ITEMS[id].get("hidden", false) and id != "icicle_lit" or (not only.is_empty() and id not in only):
			continue
		S.slots = [{"id": id, "n": 1} if id == "bird" else {"id": id, "n": 1, "t": 500.0}, null, null, null]
		S.selected = 0
		H.global_position = base
		H.velocity = Vector3.ZERO
		H.set_first_person(true)
		H.cam_yaw = 0.0
		H.cam_pitch = -0.12
		H.model.rotation.y = 0.0
		H.spring.spring_length = 0.0
		await wait(0.9)
		await snap("fp_" + id)
		if id == "bird":
			S.use()
			await wait(0.3)
			await snap("fp_bird_squeeze")
			await wait(1.5)
		# со стороны: отдельная камера спереди-справа смотрит на руку
		H.set_first_person(false)
		H.cam_yaw = 0.0
		H.cam_pitch = -0.1
		H.spring.spring_length = 3.0
		await wait(0.8)
		var cam := Camera3D.new()
		add_child(cam)
		var hp: Vector3 = H.hands[1].global_position
		var mb: Basis = H.model.global_basis.orthonormalized()
		cam.global_position = hp + mb * Vector3(0.9, 0.35, -1.3)
		cam.look_at(hp + Vector3(0, 0.12, 0))
		cam.fov = 45.0
		cam.current = true
		await wait(0.1)
		await snap("tp_" + id)
		if OS.has_environment("HT_CLOSE"):
			# крупно у кисти: снаружи, изнутри, сверху
			var hb: Basis = H.hands[1].global_basis.orthonormalized()
			var hc: Vector3 = H.hands[1].global_transform * Vector3(0, 0.09, 0.05)
			var k := 0
			H.model.visible = false
			for d in [hb.x + hb.z * 0.3, -hb.x + hb.z * 0.3, hb.z + hb.y * 0.2, -hb.z + hb.x * 0.3]:
				cam.global_position = hc + d.normalized() * 0.55
				cam.look_at(hc, Vector3.UP if absf(d.normalized().y) < 0.9 else hb.y)
				cam.fov = 40.0
				await wait(0.05)
				await snap("c%d_%s" % [k, id])
				k += 1
			H.model.visible = true
		cam.queue_free()
		await wait(0.05)
	get_tree().quit()
