extends Node
const Guard := preload("res://scripts/guard.gd")
## Проверка каменного стража (scripts/guard.gd):
## ~/Applications/Godot.app/Contents/MacOS/Godot --path . -- --guardtest=.shots/guard --seed=5 --nocold --hour=12 --weather=clear
## Прыгает на «Крутые скалы» к стражу из плана чанков, встаёт на его полке в ~14 м и:
##  1) смотрит на него — страж должен стоять; 2) отворачивается — страж идёт; на полпути снова смотрит — замирает;
##  3) отворачивается — страж доходит, хватает и бросает. Печатает, насколько сдвинулся, дальность броска и урон.
var main: Node3D
var dir := ""
var g: Node3D
var hero: CharacterBody3D
var pick := 0                       # --guardpick=N: какого по счёту стража взять (разные места)
var gap_max := 0.0                  # насколько подошвы стража ушли в землю (+) / висят (−) — худшее
var gap_min := 0.0

## Подошвы стража относительно земли под ними (м): + висит, − утонула.
func feet_gap() -> Array:
	var r := []
	for n in ["Foot.L", "Foot.R"]:
		var p: Vector3 = g.skel.global_transform * g.skel.get_bone_global_pose(g.B[n]).origin
		var sole: float = p.y - Guard.ANKLE * g.S
		# земля — как её рисует и ловит физика (сетка 2 м), а не гладкая height_at
		r.append(sole - (g._ground(p.x, p.z, p.y)[0] as Vector3).y)
	return r

func track_feet() -> void:
	if g == null or g.frozen:
		return
	var fg := feet_gap()
	for v: float in fg:
		gap_max = maxf(gap_max, v)
		gap_min = minf(gap_min, v)
		if v < -0.1:
			var ff: Array = g.feet
			print("[страж-тест] подошва в земле ", snappedf(v, 0.01), " ", fg.map(func(x: float) -> float: return snappedf(x, 0.01)), " шаг в воздухе ", [ff[0][3], ff[1][3]], " скорость ", snappedf(g.vel.length(), 0.1), " ", g.NAMES[g.state])
			break

func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout

func snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir + "/" + n + ".png")

## Снимок своей камерой (логика стража смотрит в камеру героя, не в эту).
func shot(n: String, from: Vector3, at: Vector3, fov := 55.0) -> void:
	var cam := Camera3D.new()
	get_tree().root.add_child(cam)
	cam.global_position = from
	cam.look_at(at)
	cam.fov = fov
	var old := get_viewport().get_camera_3d()
	cam.make_current()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir + "/" + n + ".png")
	if old:
		old.make_current()
	cam.queue_free()

## Сбоку от стража и героя: видно обоих.
func side(n: String) -> void:
	var a: Vector3 = g.global_position
	var b: Vector3 = hero.global_position
	var mid := (a + b) * 0.5
	var ab := Vector3(b.x - a.x, 0, b.z - a.z)
	var s := Vector3(-ab.z, 0, ab.x).normalized() if ab.length() > 0.1 else Vector3.RIGHT
	# сторона, где ниже (снаружи полки), — оттуда видно, а не из скалы
	var t: Node3D = main.terrain
	if t.height_at(mid.x - s.x * 10.0, mid.z - s.z * 10.0) < t.height_at(mid.x + s.x * 10.0, mid.z + s.z * 10.0):
		s = -s
	var d := maxf(9.0, ab.length() * 0.9 + 6.0)
	await shot(n, mid + s * d + Vector3(0, 3.5, 0), mid + Vector3(0, 2.0, 0))

func look_at_guard(on: bool) -> void:
	var to: Vector3 = g.global_position - hero.global_position
	hero.cam_yaw = atan2(-to.x, -to.z) + (0.0 if on else PI)
	hero.cam_pitch = -0.12
	hero.model.rotation.y = hero.cam_yaw

func flat_d() -> float:
	var a: Vector3 = g.global_position
	var b: Vector3 = hero.global_position
	return Vector2(a.x - b.x, a.z - b.z).length()

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--guardpick="):
			pick = int(a.substr(12))
	DirAccess.make_dir_recursive_absolute(dir)
	await wait(3.0)
	hero = main.hero
	main.survival.no_cold = true
	hero.set_first_person(false)
	hero.spring.spring_length = 5.0
	var ch: Node = main.chunks
	var found := []
	for cz in ch.N:
		for cx in ch.N:
			for e in ch._plan(Vector2i(cx, cz)):
				if e[0] == "guard":
					found.append(Vector3(e[1]))
	print("[страж-тест] стражей по плану: ", found.size(), " первые: ", found.slice(0, 3).map(func(v: Vector3) -> Vector3: return v.round()))
	if found.is_empty():
		get_tree().quit()
		return
	# сначала к нижним (ближе к входу на Крутые скалы)
	found.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.z > b.z)
	var tr: Node3D = main.terrain
	var ready := false
	for gp: Vector3 in found.slice(pick, pick + 6):
		main._jump(Vector2(gp.x + 35.0, gp.z))
		hero.velocity = Vector3.ZERO
		var tt := 0.0
		# вход в новую локацию — сценка (герой в ней «в кадре нет»): ждём, пока кончится
		await wait(1.0)
		while hero.in_scene and tt < 40.0:
			await wait(0.5)
			tt += 0.5
		print("[страж-тест] сценка входа кончилась через ", tt, " с")
		tt = 0.0
		g = null
		while tt < 12.0 and g == null:
			await wait(0.25)
			tt += 0.25
			for n: Node3D in main.guards:
				if is_instance_valid(n) and Vector2(n.home.x - gp.x, n.home.z - gp.z).length() < 50.0:
					g = n
		if g == null:
			print("[страж-тест] у ", gp.round(), " страж не появился")
			continue
		for n: Node3D in main.guards:
			n.cool_t = 1e9                 # все стоят, пока выбираем место
		# место на той же полке в 11–16 м, куда стражу есть дорога
		var spot := Vector3.INF
		for r: float in [14.0, 12.0, 16.0, 11.0]:
			for i in 32:
				var a := TAU * i / 32.0
				var p: Vector3 = g.home + Vector3(cos(a), 0, sin(a)) * r
				p.y = tr.height_at(p.x, p.z)
				if absf(p.y - g.home.y) < 1.2 and g._ok(p.x, p.z) and g._path_ok(g.home, p, true):
					spot = p
					break
			if spot != Vector3.INF:
				break
		if spot == Vector3.INF:
			print("[страж-тест] у ", g.home.round(), " нет места на полке — следующий")
			continue
		hero.global_position = spot + Vector3(0, 0.3, 0)
		hero.velocity = Vector3.ZERO
		print("[страж-тест] страж ", g.home.round(), " герой ", spot.round(), " до него ", snappedf(flat_d(), 0.1), " м")
		ready = true
		break
	if not ready:
		get_tree().quit()
		return
	await wait(1.0)
	# 1) смотрит — стоит
	look_at_guard(true)
	await wait(0.3)
	g.cool_t = 0.0
	var p0: Vector3 = g.global_position
	await wait(4.0)
	print("[страж-тест] 1) смотрю 4 с: сдвинулся на ", snappedf(g.global_position.distance_to(p0), 0.01), " м, замер=", g.frozen, " состояние ", Guard.G_NAMES[g.g_state])
	await snap("01_look_stands")
	await shot("c0_stone_close", g.global_position + Vector3(sin(g.yaw), 0, cos(g.yaw)) * 7.0 + Vector3(0, 2.6, 0), g.global_position + Vector3(0, 1.9, 0), 50.0)
	await shot("c1_body_side", g.global_position + Vector3(cos(g.yaw), 0, -sin(g.yaw)) * 7.0 + Vector3(0, 2.6, 0), g.global_position + Vector3(0, 1.9, 0), 50.0)
	print("[страж-тест] стоит: подошвы над землёй ", feet_gap().map(func(v: float) -> float: return snappedf(v, 0.01)), " м")
	# 2) отвернулся — идёт
	look_at_guard(false)
	var d0 := flat_d()
	var t := 0.0
	var shot_walk := false
	while flat_d() > d0 * 0.5 and t < 25.0:
		await wait(0.1)
		t += 0.1
		track_feet()
		if not shot_walk and flat_d() < d0 * 0.75:
			shot_walk = true
			await side("02_turned_away_walks")
		if fmod(t, 1.0) < 0.1:
			print("[страж-тест] 2) отвернулся ", snappedf(t, 0.1), " с: до героя ", snappedf(flat_d(), 0.1), " м, ", Guard.G_NAMES[g.g_state], " замер=", g.frozen,
				" | герой ", hero.global_position.round(), " сценка=", hero.in_scene, " лежит=", hero.limp(), " страж ", g.global_position.round(), " cool ", snappedf(g.cool_t, 0.1))
	print("[страж-тест] 2) прошёл ", snappedf(d0 - flat_d(), 0.1), " м за ", snappedf(t, 0.1), " с")
	# на полпути оглянулся — замер в шаге
	look_at_guard(true)
	await wait(0.2)
	p0 = g.global_position
	await snap("03_look_back_frozen")
	await wait(2.5)
	print("[страж-тест] 2б) оглянулся: за 2,5 с сдвинулся на ", snappedf(g.global_position.distance_to(p0), 0.01), " м, замер=", g.frozen)
	await side("03b_frozen_side")
	# 3) снова отвернулся — дойдёт и бросит
	look_at_guard(false)
	var hp0: float = hero.hp
	t = 0.0
	var miss := 0
	var last_atk := ""
	var last_pos: Vector3 = g.global_position
	var jump_max := 0.0
	var tick := Time.get_ticks_msec()
	while g.held == null and t < 25.0:
		await wait(0.05)
		t += 0.05
		track_feet()
		var now := Time.get_ticks_msec()
		jump_max = maxf(jump_max, g.global_position.distance_to(last_pos) / maxf(0.016, (now - tick) / 1000.0))
		tick = now
		last_pos = g.global_position
		if g.atk == "grab_miss" and last_atk != "grab_miss" and g.state == Guard.ATTACK:
			miss += 1
		last_atk = g.atk if g.state == Guard.ATTACK else ""
	if g.held == null:
		print("[страж-тест] 3) НЕ СХВАТИЛ за 25 с: до героя ", snappedf(flat_d(), 0.1), " м, ", Guard.G_NAMES[g.g_state], " застрял ", snappedf(g.stuck_t, 0.1))
		await side("04_fail")
		get_tree().quit()
		return
	print("[страж-тест] 3) схватил через ", snappedf(t, 0.1), " с; промахов до этого ", miss, "; самая большая скорость ", snappedf(jump_max, 0.1), " м/с (скачок/телепорт — это >10); подошвы ", snappedf(gap_min, 0.01), "…", snappedf(gap_max, 0.01), " м")
	var hand: Vector3 = g.skel.global_transform * g.skel.get_bone_global_pose(g.B["Hand.R"]).origin
	print("[страж-тест] хват: герой от ладони ", snappedf(hand.distance_to(hero.global_position + Vector3(0, 0.9, 0)), 0.01), " м (до подтяжки)")
	await wait(0.12)
	hand = g.skel.global_transform * g.skel.get_bone_global_pose(g.B["Hand.R"]).origin
	print("[страж-тест] через 0,12 с: грудь героя от кисти ", snappedf(hand.distance_to(hero.global_position + Vector3(0, 0.9, 0)), 0.01), " м")
	await wait(0.8)
	await side("04_grab")
	var hf: Vector3 = (g.skel.global_position - hero.global_position)
	var mb: Basis = hero.model.global_transform.basis
	print("[страж-тест] держит: герой ног над землёй ", snappedf(hero.global_position.y - main.terrain.height_at(hero.global_position.x, hero.global_position.z), 0.1),
		" м, вертикаль героя ", snappedf(rad_to_deg(mb.y.normalized().angle_to(Vector3.UP)), 1.0), "°, лицом к стражу ",
		snappedf(rad_to_deg((-mb.z).normalized().angle_to(Vector3(hf.x, 0, hf.z).normalized())), 1.0), "°")
	var gp0: Vector3 = g.global_position
	var fwd := Vector3(sin(g.yaw), 0, cos(g.yaw))
	var rgt := Vector3(-fwd.z, 0, fwd.x)
	await shot("04b_grab_close", gp0 + fwd * 2.5 - rgt * 6.5 + Vector3(0, 2.8, 0), hero.global_position + Vector3(0, 0.6, 0), 50.0)
	var pr := 1.4
	while g.held != null and g.atk_t < 1.9:
		await get_tree().process_frame
		if g.atk_t > pr:
			pr += 0.1
			var hl: Vector3 = g.skel.global_transform.affine_inverse() * (g.skel.global_transform * g.skel.get_bone_global_pose(g.B["Hand.R"]).origin)
			print("[страж-тест] замах t=", snappedf(g.atk_t, 0.01), " кисть в осях стража ", hl.snapped(Vector3.ONE * 0.01), " act ", g.act[7] if g.act.size() > 7 else "-")
	var gf := Vector3(sin(g.yaw), 0, cos(g.yaw))
	await shot("04c_windup", g.global_position + Vector3(gf.z, 0, -gf.x) * 9.0 + Vector3(0, 3.0, 0), g.global_position + Vector3(0, 2.6, 0), 55.0)
	while g.held != null:
		await get_tree().process_frame
	var tp: Vector3 = hero.global_position
	var tv: Vector3 = hero.velocity
	print("[страж-тест] бросок из ", tp.round(), " скорость ", tv.round())
	await wait(0.35)
	var s := Vector3(tv.z, 0, -tv.x).normalized()
	await shot("05_thrown_air", tp + s * 16.0 + Vector3(tv.x, 0, tv.z).normalized() * 6.0 + Vector3(0, 4.0, 0), hero.global_position, 60.0)
	var landed := Vector3.INF
	t = 0.35
	while t < 10.0:
		await wait(0.05)
		t += 0.05
		if landed == Vector3.INF and hero.is_on_floor() and t > 0.5:
			landed = hero.global_position
			print("[страж-тест] приземлился через ", snappedf(t, 0.05), " с: по горизонтали ", snappedf(Vector2(landed.x - tp.x, landed.z - tp.z).length(), 0.1), " м, ниже на ", snappedf(tp.y - landed.y, 0.1), " м")
		if landed != Vector3.INF and Vector2(hero.velocity.x, hero.velocity.z).length() < 0.3:
			break
	var stop: Vector3 = hero.global_position
	print("[страж-тест] остановился: от места броска ", snappedf(Vector2(stop.x - tp.x, stop.z - tp.z).length(), 0.1), " м по горизонтали, ниже на ", snappedf(tp.y - stop.y, 0.1), " м; ХП ", hp0, " → ", hero.hp, " мёртв=", hero.dead)
	await shot("06_landed", stop + Vector3(0, 6.0, 0) + (tp - stop).normalized() * 6.0, stop, 60.0)
	gap_min = 0.0
	gap_max = 0.0
	for i in 40:
		await wait(0.1)
		track_feet()
	print("[страж-тест] уходит: подошвы ", snappedf(gap_min, 0.01), "…", snappedf(gap_max, 0.01), " м; снова схватил? ", g.held != null)
	print("[страж-тест] после броска: ", Guard.G_NAMES[g.g_state], " остывать ещё ", snappedf(g.cool_t, 0.1), " с, до дома ", snappedf(Vector2(g.global_position.x - g.home.x, g.global_position.z - g.home.z).length(), 0.1), " м")
	await shot("07_guard_goes_home", g.global_position + Vector3(8, 4, 8), g.global_position + Vector3(0, 2, 0), 60.0)
	print("[страж-тест] ГОТОВО")
	get_tree().quit()
