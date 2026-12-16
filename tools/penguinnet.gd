extends Node
## Сеть, пингвины (16.12.2026): оба в Царстве льда у горки 0; хост сбивает КЛИЕНТА пингвином, клиент печатает оглушение и скольжение.
## Запуск: INTRO_SKIP=1 Godot --path . -- --host --autostart=2 --penguinnet --seed=5 --pos=0,-700  и  ... -- --join=127.0.0.1:24680 --penguinnet --seed=5 --pos=0,-700
var main: Node3D
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout
func _ready() -> void:
	while main.hero == null or main.hero.in_scene or not main.hero.controls_enabled or get_tree().root.has_node("LoadScreen"):
		await wait(0.5)
	await wait(26.0)
	while main.hero.in_scene or not main.hero.controls_enabled or get_tree().root.has_node("LoadScreen"):
		await wait(0.5)
	var H: CharacterBody3D = main.hero
	var T: Node3D = main.terrain
	var rc: Rect2 = T.loc_rect(T._king)
	main._jump(Vector2(0, rc.position.y + rc.size.y * 0.5))        # оба в Царство льда (зерно у всех от хоста)
	var t_w := 0.0
	while main.penguins == null and t_w < 60.0:
		await wait(1.0)
		t_w += 1.0
	await wait(6.0)
	var PM: Node3D = main.penguins
	var K: Node3D = main.locations.kingdom
	var I: Dictionary = PM.info[0]
	var hp: Vector3 = K.slide_point(0, 0.5, 0.0)
	var mine: Vector3 = hp + (I.side * (-2.0 if Net.is_host else 2.0)) + Vector3.UP * 0.5
	main.locations.load_around(hp, 100.0)
	await wait(3.0)
	H.global_position = mine
	H.velocity = Vector3.ZERO
	H.controls_enabled = false
	if Net.is_host:                                                  # ждём куклу клиента рядом (до 120 с)
		var tw := 0.0
		while tw < 120.0:
			await wait(1.0)
			tw += 1.0
			if not main.netgame.puppets.is_empty() and main.netgame.puppets.values()[0].global_position.distance_to(mine) < 15.0:
				break
	else:
		await wait(3.0)
	print("NET ", "хост" if Net.is_host else "клиент", " пингвины: горки ", PM.n_slide, " дикие ", PM.n_wild, " моя поз ", H.global_position.snapped(Vector3.ONE * 0.1))
	if Net.is_host:
		var f: CharacterBody3D = main.netgame.puppets.values()[0]
		print("NET кукла клиента на горке: ", f.global_position.snapped(Vector3.ONE * 0.1))
		for p in PM.pgs:
			if p.slide == 0:
				p.frozen = true
		var P = PM.force(0, 3, 1.0, 0.0, 0.0, 9.0, 0.0)
		P.s = (f.global_position - hp).dot(I.tdn) + PM.info[0].len * 0.5 - 14.0
		P.u = (f.global_position - hp).dot(I.side)
		P.u_goal = P.u
		P.frozen = false
		await wait(8.0)
		print("NET хост: пингвин s=", snappedf(P.s, 0.1), " st=", P.state)
	else:
		var y0 := H.global_position
		var hit := -1.0
		var t0 := Time.get_ticks_msec() / 1000.0
		while Time.get_ticks_msec() / 1000.0 - t0 < 100.0 and (hit < 0.0 or Time.get_ticks_msec() / 1000.0 - t0 - hit < 7.0):
			await wait(0.25)
			var now := Time.get_ticks_msec() / 1000.0 - t0
			if hit < 0.0 and (H.stun_t > 0.0 or H.knock_t > 0.0):
				hit = now
				print("NET клиент: сбит на ", snappedf(now, 0.1), " c")
			if hit > 0.0 and now - hit < 6.0:
				print("NET  +", snappedf(now - hit, 0.1), " stun=", snappedf(H.stun_t, 0.1), " v=", snappedf(Vector2(H.velocity.x, H.velocity.z).length(), 0.1), " вниз=", snappedf((H.global_position - y0).dot(I.tdn), 0.1), " моделей пингвинов ", PM.get_child_count())
		if hit < 0.0:
			print("NET клиент: НЕ сбит")
	await wait(1.0)
	get_tree().quit()
