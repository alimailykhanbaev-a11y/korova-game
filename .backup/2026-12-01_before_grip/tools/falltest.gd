extends Node
## Проверка урона от падения: -- --falltest --shot=movie --seed=5 --nocold --hour=13
var main: Node3D
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout
func _ready() -> void:
	await wait(3.0)
	var H: CharacterBody3D = main.hero
	var T: Node3D = main.terrain
	var got := []
	H.fell.connect(func(h: float, d: float) -> void: got.append([snappedf(h, 0.1), snappedf(d, 0.1)]))
	# ровное открытое место у лагеря
	var sp := Vector2(T.SPAWN.x, T.SPAWN.y)
	for i in 4000:
		var q := sp + Vector2(randf_range(-60, 60), randf_range(-60, 60))
		var hit: Dictionary = H._ray(Vector3(q.x, T.height_at(q.x, q.y) + 60, q.y), Vector3(q.x, T.height_at(q.x, q.y) - 2, q.y))
		if hit and hit.collider.has_meta("ground") and hit.normal.y > 0.98:
			sp = q
			break
	var g: float = T.height_at(sp.x, sp.y)
	for m in [1.2, 5.0, 9.5, 12.0, 15.0, 20.0, 30.0, 40.0]:
		got.clear()
		H.heal_full()
		H.knock_t = 0.0
		H.velocity = Vector3.ZERO
		H.global_position = Vector3(sp.x, g + m, sp.y)
		var cause := ""
		for i in 200:
			await get_tree().physics_frame
			if H.dead and cause == "":
				cause = main.fade_label.text
			if H.is_on_floor() and i > 10:
				break
		await wait(0.2)
		print("ПАДЕНИЕ %.1f м: удар %s  хп %.0f  умер %s %s" % [m, got, H.hp, H.dead, main.fade_label.text if H.dead else ""])
	await wait(7.0)
	print("ПОСЛЕ СМЕРТИ: хп %.0f умер %s управление %s" % [H.hp, H.dead, H.controls_enabled])
	# бросок ледорубов: в землю под ногами не спасает, в стену спасает
	for mode in ["пол", "стена"]:
		got.clear()
		H.heal_full()
		H.knock_t = 0.0
		H.velocity = Vector3.ZERO
		H.global_position = Vector3(sp.x, g + (25.0 if mode == "пол" else 45.0), sp.y)
		for i in 300:
			await get_tree().physics_frame
			if H.grip == H.G_NONE and H.fall_h > (17.0 if mode == "пол" else 20.0) and H.fall_h < 21.5:
				H.anchor = Vector3(sp.x, g, sp.y) if mode == "пол" else H.global_position + Vector3(0, 1, -1)
				H.anchor_n = Vector3.UP if mode == "пол" else Vector3.BACK
				H.grip = H.G_FLY
				H.grip_t = 0.0
			if H.grip == H.G_HANG or H.dead or (H.is_on_floor() and H.grip == H.G_NONE and i > 30):
				break
		await wait(0.2)
		print("ЛЕДОРУБ %s: удар %s хп %.0f grip %d" % [mode, got, H.hp, H.grip])
		H.grip = H.G_NONE
	# крутые склоны: поставили и пусть съезжает
	var n_s := 0
	for i in 40000:
		var q := sp + Vector2(randf_range(-600, 600), randf_range(-700, 100))
		if T.normal_at(q.x, q.y).y > 0.62:
			continue
		got.clear()
		H.heal_full()
		H.knock_t = 0.0
		H.velocity = Vector3.ZERO
		H.global_position = Vector3(q.x, T.height_at(q.x, q.y) + 0.6, q.y)
		var y0: float = H.global_position.y
		await wait(4.0)
		print("СКЛОН ny %.2f: спустился %.1f м, удары %s хп %.0f" % [T.normal_at(q.x, q.y).y, y0 - H.global_position.y, got, H.hp])
		if H.dead:
			await wait(6.5)
		n_s += 1
		if n_s >= 8:
			break
	# прогулка по горе бегом: ложного урона быть не должно
	for k in 4:
		got.clear()
		H.heal_full()
		H.velocity = Vector3.ZERO
		main._jump(sp + Vector2(0, -60.0 * k))
		H.auto_yaw = k * PI * 0.5
		H.auto_walk = true
		H.auto_run = true
		H.auto_jump_every = 2.0
		await wait(6.0)
		print("БЕГ %d: удары %s хп %.0f" % [k, got, H.hp])
	get_tree().quit()
