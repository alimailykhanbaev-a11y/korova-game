extends Node
## Пингвины, раунд 4: Godot --path . -- --penguin4test=.shots --seed=5 --pos=0,-700
## Ставит героя у горки в Царстве льда, 30 с считает пингвинов по состояниям (горки/дикие), кадры, потом удар и скольжение.
var main: Node3D
var dir := ""
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout
func snap(n: String) -> void:
	await wait(0.2)
	RenderingServer.force_draw()
	get_viewport().get_texture().get_image().save_png(dir + "/penguin4_" + n + ".png")
func counts(PM: Node3D) -> String:
	var c := {}
	var nodes := 0
	for p in PM.pgs:
		var k := ("горка" if p.slide >= 0 else "дикий") + ":" + str(p.state)
		if p.state != 0:
			c[k] = int(c.get(k, 0)) + 1
		if p.node != null:
			nodes += 1
	return str(c) + " моделей=" + str(nodes) + " fps=" + str(Engine.get_frames_per_second()) + " proc_ms=" + str(snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.1))
func _ready() -> void:
	await wait(9.0)
	DirAccess.make_dir_recursive_absolute(dir)
	var T: Node3D = main.terrain
	var H: CharacterBody3D = main.hero
	var PM: Node3D = main.penguins
	if PM == null or PM.pgs.is_empty():
		print("пингвинов нет")
		get_tree().quit()
		return
	var K: Node3D = main.locations.kingdom
	var S: Dictionary = T.slides[0]
	var I: Dictionary = PM.info[0]
	var top: Vector3 = K.slide_point(0, 0.0, 0.0)
	var mid: Vector3 = K.slide_point(0, 0.5, 0.0)
	H.global_position = mid + I.side * 14.0 + Vector3.UP * 2.0
	H.velocity = Vector3.ZERO
	main.locations.load_around(H.global_position, 120.0)
	for i in 100:
		if T.ready_at(H.global_position.x, H.global_position.z):
			break
		await wait(0.1)
	var cam := Camera3D.new()
	cam.far = 2000.0
	add_child(cam)
	cam.make_current()
	H.controls_enabled = false
	# герой у верха горки 0: 60 с считаем, сколько пингвинов проехало (были в SLIDE на этой горке) и сколько их видно
	H.global_position = top + I.side * 6.0 + I.tdn * -2.0 + Vector3.UP * 2.0
	H.velocity = Vector3.ZERO
	main.locations.load_around(H.global_position, 120.0)
	await wait(2.0)
	print("горок ", T.slides.size(), " длина0 ", S.len, " пингвинов на горке 0: ", PM.pgs.filter(func(q): return q.slide == 0).size())
	var rode := {}
	var maxv := 0
	var shot_n := 0
	for k in 120:
		await wait(0.5)
		for q in PM.pgs:
			if q.slide == 0 and q.state != 0:
				rode[q.id] = true if q.state == 3 or rode.has(q.id) else false
		var vis := 0
		for q in PM.pgs:
			if q.slide == 0 and q.state != 0:
				vis += 1
		maxv = maxi(maxv, vis)
		if k % 20 == 0:
			print("t=", k / 2, " на горке 0 активных ", vis, " ", counts(PM))
		cam.global_position = top + I.side * 9.0 + Vector3.UP * 4.0 - I.tdn * 3.0
		cam.look_at(top + I.tdn * 12.0)
		if vis >= 2 and shot_n < 2 and k > 6 and k % 6 == 0:
			await snap("slide%d" % shot_n)
			shot_n += 1
	var cnt := 0
	for id in rode:
		if rode[id]:
			cnt += 1
	print("за 60 с на горке 0 прокатились ", cnt, " из ", PM.pgs.filter(func(q): return q.slide == 0).size(), "; макс. одновременно ", maxv)
	# дикие: идём к ближайшему (по дому), смотрим группу
	var w = PM.pgs[PM.n_slide]
	var wd := 1e9
	for p in PM.pgs:
		if p.slide < 0 and T.ready_at(p.home.x, p.home.y) and T.normal_at(p.home.x, p.home.y).y < 0.9 and T.normal_at(p.home.x, p.home.y).y > 0.8:
			var d: float = Vector2(p.home.x - H.global_position.x, p.home.y - H.global_position.z).length()
			if d < wd:
				wd = d
				w = p
	print("ближайший дикий: ", snappedf(wd, 1.0), " м, всего диких ", PM.n_wild)
	var hx: float = w.home.x + 9.0
	var hz: float = w.home.y
	main.locations.load_around(Vector3(hx, 0, hz), 150.0)
	for i in 100:
		if T.ready_at(hx, hz):
			break
		await wait(0.1)
	H.global_position = Vector3(hx, T.height_at(hx, hz) + 1.5, hz)
	H.velocity = Vector3.ZERO
	for k in 4:
		await wait(4.0)
		print("дикие t=", k * 4 + 4, " ", counts(PM))
		if w.state != 0:
			cam.global_position = w.pos + Vector3(3.5, 2.0, 3.5)
			cam.look_at(w.pos + Vector3.UP * 0.4)
			if k == 1 or k == 3:
				await snap("wild%d" % k)
	# удар: герой стоит на горке, пингвин мчится сверху
	var hp: Vector3 = K.slide_point(0, 0.5, 0.0)
	main.locations.load_around(hp, 100.0)
	await wait(2.0)
	H.global_position = hp + Vector3.UP * 0.5
	H.velocity = Vector3.ZERO
	await wait(2.0)
	var hs := H.global_position
	await wait(1.0)
	print("герой стоит на горке 1 с: сдвиг ", snappedf(H.global_position.distance_to(hs), 0.01), " м")
	var hu: float = (H.global_position - hp).dot(I.side)
	for p in PM.pgs:
		if p.slide == 0:
			p.frozen = false
	var P = PM.force(0, 3, 1.0, 40.0 + 0.5 * S.len - 40.0 - 0.0, 0.0, 9.0, 0.0)
	P.s = PM.info[0].len * 0.5 - 14.0 + (H.global_position - hp).dot(I.tdn)
	P.u = hu
	P.u_goal = hu
	P.frozen = false
	P.v = 9.0
	var y0 := H.global_position
	var t0 := Time.get_ticks_msec() / 1000.0
	var hit := -1.0
	var shots := 0
	while Time.get_ticks_msec() / 1000.0 - t0 < 10.0:
		await wait(0.1)
		var now := Time.get_ticks_msec() / 1000.0 - t0
		if hit < 0.0 and int(now * 2) % 2 == 0:
			print("  ждём: peng s=", snappedf(P.s, 0.1), " v=", snappedf(P.v, 0.1), " st=", P.state, " dist=", snappedf(P.pos.distance_to(H.global_position), 0.1), " hero_y-pos=", snappedf(H.global_position.y - P.pos.y, 0.1))
		if hit < 0.0 and H.knock_t > 0.0:
			hit = now
			print("удар на ", snappedf(now, 0.1), " c")
		if hit > 0.0:
			cam.global_position = H.global_position + I.side * 7.0 + Vector3.UP * 2.0
			cam.look_at(H.global_position)
			var rel := now - hit
			if shots < 4 and rel > shots * 1.0:
				await snap("hit%d" % shots)
				shots += 1
			print("  +", snappedf(rel, 0.1), " stun=", snappedf(H.stun_t, 0.1), " v=", snappedf(Vector2(H.velocity.x, H.velocity.z).length(), 0.1), " вниз=", snappedf((H.global_position - y0).dot(I.tdn), 0.1), " slip=", snappedf(H.ice_slip, 0.1))
	get_tree().quit()
