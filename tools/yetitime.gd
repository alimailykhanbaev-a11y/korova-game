extends Node
## Замер (08.12.2026): за сколько йети доходит от логова до героя, который стоит у выхода прохода в Царство льда.
## Godot --path . -- --yetitime --seed=5 --pos=0,-300 ; YT_N=номер прохода (по умолчанию первый в Царстве), YT_SCALE=ускорение времени.
var main: Node3D
const IceKingdom := preload("res://scripts/icekingdom.gd")

func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout

func _put(p: Vector3) -> void:
	main.hero.global_position = Vector3(p.x, main.terrain.height_at(p.x, p.z) + 0.3, p.z)
	main.hero.velocity = Vector3.ZERO

func _ready() -> void:
	await wait(1.0)
	main.hero.controls_enabled = false
	var T: Node3D = main.terrain
	var want := int(OS.get_environment("YT_N")) if OS.has_environment("YT_N") else -1
	var d: Array = []
	var n := -1
	for i in T.tunnels.size():
		if T.tunnels[i][5] != T._king - 1 or (want >= 0 and i != want):
			continue
		d = main.place_den(i)
		if d.size() == 2:
			n = i
			break
	if d.size() != 2:
		print("yetitime: логова нет")
		get_tree().quit()
		return
	var e: Vector2 = IceKingdom.pass_exit(T, n)
	var ep := Vector3(e.x, 0, e.y)
	main.locations.load_around(Vector3(e.x, T.height_at(e.x, e.y), e.y), 150.0)
	# шаг внутрь Царства от выхода
	for k in 20:
		if T.in_kingdom(ep.x, ep.z, 10.0):
			break
		ep += Vector3((d[0] as Vector2).x - e.x, 0, (d[0] as Vector2).y - e.y).normalized() * 10.0
	_put(ep)
	await wait(2.0)
	_put(ep)
	main.hunt_was_in = false     # как будто только что вошёл: ждёт 60–120 с
	var dist0 := (d[0] as Vector2).distance_to(Vector2(ep.x, ep.z))
	print("yetitime: проход ", n, ", логово в ", snappedf(dist0, 1.0), " м от героя")
	Engine.time_scale = float(OS.get_environment("YT_SCALE")) if OS.has_environment("YT_SCALE") else 3.0
	var t0 := Time.get_ticks_msec()
	var gt := 0.0
	var shown := -1
	while gt < 1200.0:
		await wait(5.0)
		gt += 5.0
		var hp: Vector3 = main.hero.global_position
		if hp.distance_to(ep) > 3.0:
			_put(ep)
		var ys: Array = main.chunks.alive("yeti")
		var yp: Vector3 = ys[0].skel.global_position if ys.size() > 0 else main.yeti_v
		var dd := Vector2(yp.x - ep.x, yp.z - ep.z).length()
		var st: String = ys[0].NAMES[ys[0].state] if ys.size() > 0 else "не загружен"
		if int(gt) % 30 == 0:
			print("yetitime: ", int(gt), " с  до героя ", int(dd), " м  ", st, "  ждёт ", snappedf(main.hunt_wait, 1.0))
		if ys.size() > 0 and int(gt) % 30 == 0:
			var y: Node3D = ys[0]
			var c: Vector3 = y.skel.global_position
			var fan := ""
			var base := atan2(ep.x - c.x, ep.z - c.z)
			for o in [0.0, 0.7, -0.7, 1.6, -1.6, 3.14]:
				var b: Vector3 = c + Vector3(sin(base + o), 0, cos(base + o)) * 11.0
				fan += "%s%s/%s " % [o, "+" if y._ok(b.x, b.z, true) else "-", "+" if y._path_ok(c, b, true) else "-"]
			var fw := Vector2(ep.x - c.x, ep.z - c.z).normalized()
			var chk := ""
			for k in [1.0, 5.0, 15.0, 30.0, 50.0]:
				var q: Vector2 = Vector2(c.x, c.z) + fw * k
				chk += "%d:k%s w%s l%s c%s n%.2f " % [k, int(T.in_kingdom(q.x, q.y, 15.0)), int(T.in_wall(q.x, q.y, 12.0)), int(T.in_lake(q.x, q.y, 7.5)), int(T.near_crevasse(q.x, q.y, 11.0)), T.normal_at(q.x, q.y).y]
			print("   line: ", chk, " step->", main._yeti_step(c, Vector2(ep.x, ep.z), 1.0).round())
			print("   dbg: hs=", snappedf(main.hunt_stuck, 0.1), " hero_wall=", T.in_wall(ep.x, ep.z, 12.0), " hero_k15=", T.in_kingdom(ep.x, ep.z, 15.0), " c=", c.round(), " goal=", y.hunt_goal.round(), " steer=", y.steer, " stuck=", snappedf(y.stuck_t, 0.1), " wall=", T.in_wall(c.x, c.z, 12.0), " ny=", snappedf(T.normal_at(c.x, c.z).y, 0.01), " kingdom=", T.in_kingdom(c.x, c.z, 15.0), " fan ", fan)
		if ys.size() > 0 and shown < 0:
			shown = int(gt)
			print("yetitime: появился рядом на ", int(gt), " с, до героя ", int(dd), " м")
		if ys.size() > 0 and (ys[0].state in [3, 4] or dd < 6.0):
			print("yetitime: НАШЁЛ за ", int(gt), " с (", snappedf(gt / 60.0, 0.1), " мин), состояние ", st, ", до героя ", int(dd), " м")
			break
	if gt >= 1200.0:
		print("yetitime: за 20 мин не дошёл")
	print("yetitime: реального времени ", (Time.get_ticks_msec() - t0) / 1000, " с")
	Engine.time_scale = 1.0
	get_tree().quit()
