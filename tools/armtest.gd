extends Node
## Проверка плавности рук: -- --armtest --shot=movie --nocold --hour=12
## Печатает, где запястье дёргается (скачок ускорения) — стоя, на ходу, при еде, при смене предмета.
var main: Node3D
var H: CharacterBody3D
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout
func rel(si: int) -> Vector3:
	var inv: Transform3D = H.model.global_transform.affine_inverse()
	return inv * H.hands[si].global_position
func run(label: String, sec: float, acts := {}) -> void:
	var p := [[], []]
	for i in int(sec * 60):
		if acts.has(i):
			acts[i].call()
		await get_tree().physics_frame
		for si in 2:
			p[si].append(rel(si))
	for si in 2:
		var mv := 0.0
		var ma := 0.0
		var at := 0
		for i in range(2, p[si].size()):
			mv = maxf(mv, (p[si][i] - p[si][i - 1]).length())
			var a: float = (p[si][i] - p[si][i - 1] * 2.0 + p[si][i - 2]).length()
			if a > ma:
				ma = a
				at = i
		print("%s %s: макс. шаг %.1f мм, рывок %.1f мм (кадр %d), сейчас %s" % [label, "лев" if si == 0 else "прав", mv * 1000, ma * 1000, at, p[si][-1]])
func _ready() -> void:
	await wait(3.0)
	H = main.hero
	var S: Node = main.survival
	H.hp = 20.0
	S.add_item("berry", 2)
	var bi := 0
	for i in 4:
		if S.slots[i] and S.slots[i].id == "berry":
			bi = i
	S.selected = 3 if bi != 3 else 2
	for fp in [false, true]:
		H.set_first_person(fp)
		H.cam_yaw = 0.0
		H.model.rotation.y = 0.0
		S.selected = 3 if bi != 3 else 2
		await wait(1.0)
		var n := "1лицо" if fp else "3лицо"
		await run(n + " стоит", 1.0)
		await run(n + " взял ягоду", 1.0, {5: func() -> void: S.selected = bi})
		await run(n + " ест", 2.6, {5: func() -> void:
			H.hp = 20.0
			S.use()})
		H.auto_yaw = 0.0
		S.add_item("berry", 1)
		await run(n + " ест на ходу", 2.6, {5: func() -> void: H.auto_walk = true, 25: func() -> void:
			H.hp = 20.0
			S.use()})
		H.auto_walk = false
		S.add_item("berry", 1)
		await wait(0.8)
		await run(n + " ест и бросил на полпути", 1.5, {5: func() -> void:
			H.hp = 20.0
			S.use(), 30: func() -> void: S.selected = 0})
		S.add_item("berry", 2)
	get_tree().quit()
