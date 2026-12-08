extends Node
## Проверка охоты йети: YETILOG=1 Godot --path . [--write-movie f.avi --fixed-fps 30] -- --yetihunt --shot=movie --seed=5 --pos=0,-300
## Сцены: 1) герой бежит у него за спиной — йети слышит, оборачивается и гонится на четырёх, бьёт;
## 2) каждый удар крупно (наотмашь, сверху, схватить и бросить); 3) птица-крикун — закрывает уши; 4) рёв.
## YH_ONLY=chase|atk|stun|roar — только одна сцена. В консоль: «REC кадр» / «REC_END кадр».
var main: Node3D
var cam := Camera3D.new()
var y: Node3D
var H: CharacterBody3D

func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout

func _ready() -> void:
	H = main.hero
	await wait(1.0)
	H.controls_enabled = false
	# йети появляется только после входа в Царство льда: ставим логово и йети сами и переходим к нему
	var dn: Array = main.place_den(main.entry_pass(H.global_position))
	if dn.size() == 2 and not main.chunks.FIXED.is_empty():
		var yp: Vector3 = main.chunks.FIXED[0][1]
		main.locations.load_around(yp, 150.0)
		H.global_position = Vector3(yp.x + 30.0, main.terrain.height_at(yp.x + 30.0, yp.z) + 0.5, yp.z)
		H.velocity = Vector3.ZERO
	for i in 60:
		var ys: Array = main.chunks.alive("yeti")
		if ys.size() > 0:
			y = ys[0]
			break
		await wait(0.5)
	if y == null:
		print("yetihunt: йети нет, всего в мире ", main.chunks.total("yeti"))
		get_tree().quit()
		return
	var c: Vector3 = y.skel.global_position
	_put_hero(c + Vector3(90, 0, 0))
	main.locations.load_around(c, 160.0)
	await wait(3.0)
	# для съёмки — на открытое ровное место (во все стороны 40 м свободно)
	var open: Vector3 = await _open_spot(c)
	if open != Vector3.INF:
		# йети живёт у логова далеко отсюда и ушёл бы вместе с чанком: переносим его запись на открытое место
		# убираем его как при уходе чанка (запись остаётся), и переносим запись
		for cc in main.chunks._active:
			for pair in main.chunks._active[cc].duplicate():
				if pair[1] == y:
					main.chunks._active[cc].erase(pair)
					pair[0][4] = false
		main.chunks._remove("yeti", y)
		await wait(0.3)
		if not main.chunks.move_fixed("yeti", open):
			print("yetihunt: не удалось перенести запись йети")
			get_tree().quit()
			return
		main.locations.load_around(open, 160.0)
		_put_hero(open + Vector3(90, 0, 0))
		y = null
		for i in 40:
			for yy in main.chunks.alive("yeti"):      # старый узел у логова уходит — берём тот, что ожил у открытого места
				if is_instance_valid(yy) and yy.skel.global_position.distance_to(open) < 150.0:
					y = yy
			if y != null:
				break
			await wait(0.5)
		if y == null:
			print("yetihunt: йети не ожил на открытом месте")
			get_tree().quit()
			return
		await wait(2.0)
		if not is_instance_valid(y):
			print("yetihunt: йети пропал при переносе")
			get_tree().quit()
			return
		y.teleport(open)
		print("yetihunt: открытое место ", open.round())
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	main.add_child(cam)
	cam.fov = 50
	cam.make_current()
	main.atmo.hour = 12.0
	var only := OS.get_environment("YH_ONLY")
	print("REC ", Engine.get_frames_drawn())
	if only in ["", "chase"]:
		await _chase()
	if only in ["", "atk"]:
		for k in ["swipe", "slam", "grab"]:
			await _attack(k)
	if only in ["", "stun"]:
		await _stun()
	if only in ["", "roar"]:
		await _roar()
	if only in ["lake"]:
		await _lake()
	print("REC_END ", Engine.get_frames_drawn(), " fps ", Engine.get_frames_per_second())
	get_tree().quit()

func _process(_dt: float) -> void:
	if cam.is_inside_tree() and not cam.current:
		cam.make_current()     # герой после оглушения включает свою камеру

func _put_hero(p: Vector3) -> void:
	H.global_position = Vector3(p.x, main.terrain.height_at(p.x, p.z) + 0.3, p.z)
	H.velocity = Vector3.ZERO
	H.auto_walk = false
	H.auto_run = false

func _heal() -> void:
	if H.dead:
		H.get_up(100.0)
	H.hp = 100.0
	H.stun_t = 0.0
	H.knock_t = 0.0
	H.safe_t = 0.0

func _open_spot(_c: Vector3) -> Vector3:
	var T: Node3D = main.terrain
	seed(4)
	var tries := 0
	for i in 20000:
		var p := Vector3(randf_range(-1200, 1200), 0, randf_range(-850, -200))
		if not T.in_kingdom(p.x, p.z, 80.0) or T.in_lake(p.x, p.z, 50.0) or T.near_crevasse(p.x, p.z, 50.0):
			continue
		var h0: float = T.height_at(p.x, p.z)
		if T.normal_at(p.x, p.z).y < 0.97 or not y._ok(p.x, p.z):
			continue
		# волны и шпили — это предметы: подгрузить и проверить лучами
		p.y = h0
		main.locations.load_around(p, 120.0)
		await wait(1.0)
		var free := 0
		for a in 8:
			var d := Vector3(sin(a * TAU / 8.0), 0, cos(a * TAU / 8.0))
			if y._path_ok(p, p + d * 35.0, true):
				free += 1
		print("yetihunt: место ", p.round(), " свободно направлений ", free)
		if free >= 3:
			return p
		tries += 1
		if tries > 12:
			break
	return Vector3.INF

## Свободное направление от точки на dist метров (для йети).
func _free_dir(c: Vector3, dist: float, a0: float) -> float:
	for i in 24:
		var a := a0 + (i % 2 * 2 - 1) * (i / 2) * 0.27
		var p := c + Vector3(sin(a), 0, cos(a)) * dist
		if y._path_ok(c, p, true):
			return a
	return INF

func _chase() -> void:
	_heal()
	y.prey = null
	y.seen = false
	y._go(0)
	y.target = Vector3.INF
	y.idle_t = 99.0
	y.roar_cd = 99.0
	var c: Vector3 = y.skel.global_position
	# герой впереди в 14 м, бежит прочь по свободной дороге — йети видит и гонится
	var a := _free_dir(c, 35.0, y.yaw)
	if a == INF:
		a = _free_dir(c, 22.0, y.yaw)
	if a == INF:
		print("yetihunt: некуда бежать, бежим как есть")
		a = y.yaw
	y.yaw = a
	_put_hero(c + Vector3(sin(a), 0, cos(a)) * 14.0)
	await wait(0.3)
	H.auto_yaw = a + PI          # hero: «вперёд» — это −z
	H.auto_run = true
	H.auto_walk = true
	H.auto_stop_at = H.t + 4.0
	var tt := 0.0
	while tt < 16.0:
		_frame_both(14.0)
		await get_tree().process_frame
		tt += get_process_delta_time()
	H.auto_walk = false
	H.auto_run = false

## Камера сбоку от йети (поперёк его бега), в кадре и герой впереди.
func _frame_both(dist: float) -> void:
	var c: Vector3 = y.skel.global_position
	c.y = y.hip_y - 1.0 * y.S
	var hp := H.global_position
	var f := Vector3(sin(y.yaw), 0, cos(y.yaw))
	var side := Vector3(f.z, 0, -f.x)
	var look := c.lerp(hp, 0.3) + Vector3(0, 1.6, 0)
	var p := c + f * 4.0 + side * dist + Vector3(0, 3.0, 0)
	p.y = maxf(p.y, main.terrain.height_at(p.x, p.z) + 2.5)
	cam.global_position = cam.global_position.lerp(p, 0.1) if cam.global_position.distance_to(p) < 25.0 else p
	cam.look_at(look)

func _attack(k: String) -> void:
	_heal()
	var c: Vector3 = y.skel.global_position
	var f := Vector3(sin(y.yaw), 0, cos(y.yaw))
	_put_hero(c + f * 3.2)
	y.force_atk = k
	y.prey = H
	y.seen = true
	y.atk_cd = 0.0
	y.vel = Vector3.ZERO
	y._go(3)
	var tt := 0.0
	var ang := 0.9 if k != "grab" else 1.3
	while tt < 3.6:
		var b := Basis(Vector3.UP, y.yaw)
		var cc: Vector3 = y.skel.global_position
		cc.y = y.hip_y - 1.0 * y.S
		var p := cc + b * Vector3(sin(ang), 0, cos(ang)) * 11.0
		cam.global_position = Vector3(p.x, maxf(cc.y, main.terrain.height_at(p.x, p.z)) + 3.0, p.z)
		cam.look_at(cc + b * Vector3(0, 0, 1.2) * y.S + Vector3(0, 1.5 * y.S, 0))
		await get_tree().process_frame
		tt += get_process_delta_time()
	y.force_atk = ""
	print("после ", k, ": ХП героя ", H.hp)
	y.prey = null
	y.seen = false
	y._go(0)
	y.target = Vector3.INF
	y.idle_t = 99.0
	_put_hero(c + Vector3(60, 0, 0))
	await wait(0.6)

func _stun() -> void:
	_heal()
	var c: Vector3 = y.skel.global_position
	var f := Vector3(sin(y.yaw), 0, cos(y.yaw))
	_put_hero(c + f * 9.0)
	y.deafen(H.global_position)
	var tt := 0.0
	while tt < 11.0:
		var b := Basis(Vector3.UP, y.yaw)
		var cc: Vector3 = y.skel.global_position
		cc.y = y.hip_y - 1.0 * y.S
		var p := cc + b * Vector3(sin(0.5), 0, cos(0.5)) * 9.0
		cam.global_position = Vector3(p.x, maxf(cc.y, main.terrain.height_at(p.x, p.z)) + 2.5, p.z)
		cam.look_at(cc + Vector3(0, 1.7 * y.S, 0))
		await get_tree().process_frame
		tt += get_process_delta_time()
	print("после оглушения: ", y.NAMES[y.state])

func _roar() -> void:
	var c: Vector3 = y.skel.global_position
	_put_hero(c + Vector3(150, 0, 0))
	y.prey = null
	y.seen = false
	y.roar_then = 0
	y._go(6)
	var tt := 0.0
	while tt < 3.8:
		var b := Basis(Vector3.UP, y.yaw)
		var cc: Vector3 = y.skel.global_position
		cc.y = y.hip_y - 1.0 * y.S
		var p := cc + b * Vector3(sin(0.35), 0, cos(0.35)) * 13.0
		cam.global_position = Vector3(p.x, maxf(cc.y, main.terrain.height_at(p.x, p.z)) + 1.2, p.z)
		cam.look_at(cc + Vector3(0, 1.6 * y.S, 0))
		await get_tree().process_frame
		tt += get_process_delta_time()

## Озеро: герой на льду, йети гонится по льду — лёд под ним проламывается.
func _lake() -> void:
	var T: Node3D = main.terrain
	var best: Array = []
	var bd := INF
	var yc: Vector3 = y.skel.global_position
	for L in T.lakes:
		if L.size() == 4 and T.in_kingdom(L[0].x, L[0].z, 30.0) and L[0].distance_to(yc) < bd:
			bd = L[0].distance_to(yc)
			best = L
	if best.is_empty():
		print("yetihunt: озера нет")
		return
	var c: Vector3 = best[0]
	var r: float = best[1]
	main.locations.load_around(c, 160.0)
	_put_hero(c + Vector3(60, 0, 0))
	await wait(4.0)
	# йети на берегу, герой на льду в 12 м от него, ближе к середине
	var shore := Vector3.INF
	for i in 36:
		var a := i * TAU / 36.0
		for k in [1.1, 1.2, 1.3]:
			var p: Vector3 = c + Vector3(cos(a), 0, sin(a)) * r * k
			var on := c + (p - c) * 0.45
			if y._ok(p.x, p.z, true) and not T.in_lake(p.x, p.z) and y._path_ok(p, on, true):
				shore = p
				break
		if shore != Vector3.INF:
			break
	if shore == Vector3.INF:
		print("yetihunt: берега нет")
		return
	y.teleport(shore)
	var to_c := (c - shore) * Vector3(1, 0, 1)
	y.yaw = atan2(to_c.x, to_c.z)
	var hp := shore + to_c.normalized() * minf(16.0, to_c.length() * 0.6)
	H.global_position = Vector3(hp.x, c.y + 0.3, hp.z)
	H.velocity = Vector3.ZERO
	_heal()
	y.prey = H
	y.seen = true
	y._go(3)
	print("yetihunt: озеро ", c.round(), " r ", r, " берег ", shore.round(), " лёд y ", c.y)
	var a0 := shore
	var b0 := hp
	var n := int(ceil(a0.distance_to(b0) / 1.5))
	var prev: float = y._h(a0.x, a0.z)
	for i in range(1, n + 1):
		var p: Vector3 = a0.lerp(b0, float(i) / n)
		print("  точка ", i, " ok ", y._ok(p.x, p.z, true), " h ", snappedf(y._h(p.x, p.z), 0.01), " озеро ", T.in_lake(p.x, p.z), " шаг ", snappedf(y._h(p.x, p.z) - prev, 0.01), " кор ", T.in_kingdom(p.x, p.z, 15.0), " трещ ", T.near_crevasse(p.x, p.z, 6.0 * y.S), " стена ", T.in_wall(p.x, p.z, 12.0))
		prev = y._h(p.x, p.z)
	print("  путь ок ", y._path_ok(a0, b0, true))
	var tt := 0.0
	while tt < 12.0:
		_frame_both(12.0)
		await get_tree().process_frame
		tt += get_process_delta_time()
