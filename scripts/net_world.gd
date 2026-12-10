extends Node
## Сеть мира (этап 2): опасности, общие у всех игроков. Создаёт main.gd, только если Net.active.
## События с префиксом "w_":
##  w_aval   [x, z, зерно, id цели]  хост → все: лавина (место, вид, кого тянет); накрыло ли — каждый считает сам
##  w_bridge центр мостика            кто провалил → все: мостик рушится у всех
##  w_icicle точка сосульки           кто задел → все: сосулька дрожит и падает; урон — тому, в кого попала (считает он сам)
##  w_ice    [точка, радиус]          пролом льда озера (шаг, жаровня, йети) — у всех
##  w_block  центр глыбы              удар ледорубом по глыбе — у всех (раскололась у одного — у всех)
##  w_lad    низ лестницы (INF — слез) кукла лезет по лестнице
## Обвал проходов после перехода: решается общей группой (main.gd) — у всех сразу.

const Hazards := preload("res://scripts/hazards.gd")
var main: Node3D
var _kg: Node3D
var _lad_sent := Vector3(1e9, 0, 0)
var _log := false      # только --wking: печать событий мира

func setup(m: Node3D) -> void:
	main = m
	main.hazards.netw = self
	Net.event_in.connect(_on_event)
	_test_hooks()

func is_host() -> bool:
	return Net.is_host

func people() -> Array:
	return main.people()

func hero_of(id: int) -> Node3D:
	return main.netgame.hero_of(id)

func id_of(h: Node) -> int:
	return main.netgame.id_of(h)

func send(kind: String, data: Variant) -> void:
	if Net.order.size() > 1:
		Net.send_event(kind, data)

func _physics_process(_d: float) -> void:
	# Царство льда появляется посреди игры: цепляемся к нему, когда оно есть
	var kg: Variant = main.locations.kingdom
	if kg != null and is_instance_valid(kg) and kg != _kg:
		_kg = kg
		kg.ice_broken.connect(func(at: Vector3, r: float) -> void: send("w_ice", [at, r]))
		kg.icicle_shaken.connect(func(at: Vector3) -> void: send("w_icicle", at))
		kg.block_hit.connect(func(c: Vector3) -> void: send("w_block", c))
	# моя лестница
	var h: CharacterBody3D = main.hero
	var bot := Vector3.INF
	if not h.ladder.is_empty():
		bot = h.ladder.bot
	if bot != _lad_sent:
		_lad_sent = bot
		send("w_lad", bot)

func _on_event(from: int, kind: String, d: Variant) -> void:
	if not kind.begins_with("w_"):
		return
	if _log and kind != "w_lad":
		print("[мир-тест] ", Net.my_name, " получил ", kind, " ", str(d).left(60))
	match kind:
		"w_aval":
			if from == 1 and not Net.is_host:
				main.hazards.start_avalanche(null, d)
		"w_bridge":
			main.hazards.net_bridge(d)
		"w_icicle":
			if _kg_ok():
				_kg.net_icicle(d)
		"w_ice":
			if _kg_ok():
				_kg.net_break_ice(d[0], d[1])
		"w_block":
			if _kg_ok():
				_kg.net_hit_block(d)
		"w_lad":
			var p: CharacterBody3D = main.netgame.puppets.get(from)
			if p == null:
				return
			p.ladder = {}
			if (d as Vector3).is_finite():
				for q: Dictionary in main.hero.ladders:
					if (q.bot as Vector3).distance_to(d) < 0.3:
						p.ladder = q
						p._lad_y = p.global_position.y
						break

func _kg_ok() -> bool:
	return _kg != null and is_instance_valid(_kg)

# ---------- только для проверок ----------
## --wcrev=N[,on] через 4 с ставит героя у трещины N (on — прямо на мостик); --waval=сек хост запускает лавину для своего героя;
## --wlad=сек телепорт к первой лестнице Царства льда и лезет вверх; --wprint — раз в 2 с в лог: лавины, мостики.
func _test_hooks() -> void:
	var dbg := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--wcrev="):
			var xs := a.substr(8).split(",")
			var n := xs[0].to_int()
			if xs[0] == "b":      # первая трещина с мостиком
				for i in main.terrain.crevasses.size():
					if main.terrain.crevasses[i][4]:
						n = i
						break
			var on := xs.size() > 1 and xs[1] == "on"
			var walk := xs.size() > 1 and xs[1] == "walk"      # встать у края и идти по мостику
			get_tree().create_timer(4.0).timeout.connect(func() -> void:
				var c: Array = main.terrain.crevasses[n]
				var side := Vector3(-c[1].z, 0, c[1].x)
				var p: Vector3 = c[0] + (Vector3(0, 0.6, 0) if on else side * (c[3] + 6.0))
				main._jump(Vector2(c[0].x, c[0].z))
				await get_tree().create_timer(3.0).timeout
				if on:
					await get_tree().create_timer(10.0).timeout       # хост успел встать рядом
				var w := 0.0
				while w < 40.0:       # ждём землю и мостик под ногами, не давая упасть
					main.hero.global_position = Vector3(p.x, maxf(main.terrain.height_at(p.x, p.z), p.y) + 0.5, p.z)
					main.hero.velocity = Vector3.ZERO
					var found := false
					for br: Array in main.hazards.bridges:
						if Hazards.bkey(br[2]) == Hazards.bkey(c[0]) and is_instance_valid(br[0]):
							found = true
					if found and main.terrain.ready_at(p.x, p.z):
						break
					await get_tree().create_timer(0.5).timeout
					w += 0.5
				if walk:
					await get_tree().create_timer(5.0).timeout       # хост успел встать и смотрит
					main.hero.global_position = Vector3(p.x, maxf(main.terrain.height_at(p.x, p.z), p.y) + 0.5, p.z)
					main.hero.velocity = Vector3.ZERO
				if walk:
					main.hero.auto_walk = true
					main.hero.auto_run = false
					main.hero.auto_yaw = atan2(side.x, side.z)
				print("[мир-тест] ", Net.my_name, " у трещины ", n, " локация ", main.terrain.location_at(p.x, p.z), " мостик=", c[4], " центр=", c[0], " я=", main.hero.global_position))
		elif a.begins_with("--waval="):
			var t := a.substr(8).to_float()
			var tm := Timer.new()
			tm.wait_time = 1.0
			add_child(tm)
			var left := [t]
			tm.timeout.connect(func() -> void:
				left[0] -= 1.0
				if left[0] <= 0.0 and Net.is_host:
					if main.hazards.start_avalanche(main.hero):
						print("[мир-тест] лавина запущена")
						tm.queue_free())
			tm.start()
		elif a == "--wprint":
			dbg = true
		elif a == "--wking":          # оба прыгают в Царство льда: озеро (лёд, глыба, сосулька), потом лестница; действует гость, хост смотрит
			_log = true
			get_tree().create_timer(2.0).timeout.connect(_test_king)
	if dbg:
		var tm2 := Timer.new()
		tm2.wait_time = 2.0
		add_child(tm2)
		tm2.timeout.connect(func() -> void:
			var av := []
			for x in main.hazards.avals:
				av.append((x[0].global_position as Vector3).snapped(Vector3.ONE))
			var br := 0
			for b in main.hazards.bridges:
				if b[6]:
					br += 1
			print("[мир-тест] ", Net.my_name, " я=", main.hero.global_position.snapped(Vector3.ONE), " лавины=", av, " мостиков/упало=", main.hazards.bridges.size(), "/", br, " сломанные=", main.hazards.broken_keys.size()))
		tm2.start()

func _test_king() -> void:
	var hero: CharacterBody3D = main.hero
	var guest := not Net.is_host
	var n: int = main.entry_pass(hero.global_position)
	var ex: Vector2 = main.IceKingdom.pass_exit(main.terrain, n)
	main.level = 2
	main.locations.start_at(2, Vector3(ex.x, main.terrain.height_at(ex.x, ex.y), ex.y))
	main.chunks.clear_below(2)
	hero.on_ice = true
	main.survival.no_cold = true
	main.place_den(n)
	# ближайшее к выходу озеро
	var best: Array = []
	for L: Array in main.terrain.lakes:
		if best.is_empty() or Vector2(L[0].x - ex.x, L[0].z - ex.y).length() < Vector2(best[0].x - ex.x, best[0].z - ex.y).length():
			best = L
	var c: Vector3 = best[0]
	main.locations.load_around(c, 90.0)
	var kg: Node3D = main.locations.kingdom
	if kg == null:
		print("[мир-тест] ", Net.my_name, " Царства льда нет")
		return
	await get_tree().create_timer(3.0).timeout
	print("[мир-тест] ", Net.my_name, " озеро ", c.round(), " глыб ", kg._blocks.size(), " сосулек-клеток ", kg._icicles.size(), " лестниц ", kg.ladders.size())
	# встать у ближайшей глыбы (или на край озера)
	var bp := Vector3.INF
	for b: Array in kg._blocks:
		if bp == Vector3.INF or (b[2] as Vector3).distance_to(c) < bp.distance_to(c):
			bp = b[2]
	var stand: Vector3 = (bp + Vector3(2.5 + (0.0 if guest else 1.5), 1.0, 0.0)) if bp != Vector3.INF else c + Vector3(3, 1.0, 0)
	hero.global_position = stand
	hero.velocity = Vector3.ZERO
	await get_tree().create_timer(10.0 if guest else 28.0).timeout      # хост ждёт и смотрит
	var ice_at := Vector3(stand.x + 1.0, c.y, stand.z + 1.0)
	if guest:
		print("[мир-тест] гость ломает лёд и бьёт глыбу")
		kg.break_ice(ice_at, 1.8)
		for b: Array in kg._blocks:
			if (b[2] as Vector3).distance_to(bp) < 0.5:
				for i in 3:
					await get_tree().create_timer(0.6).timeout
					if is_instance_valid(b[0]):
						kg.hit_block(b[0])
				break
		# сосулька: ближайшая в загруженных клетках
		var iq: Array = []
		for ck: Vector2i in kg._icicles:
			for q: Array in kg._icicles[ck]:
				if q[4] == 0 and (iq.is_empty() or (q[0] as Vector3).distance_to(stand) < (iq[0] as Vector3).distance_to(stand)):
					iq = q
		if not iq.is_empty():
			print("[мир-тест] гость роняет сосульку ", (iq[0] as Vector3).round())
			iq[4] = 1
			iq[5] = kg.ICICLE_SHAKE
			kg.icicle_shaken.emit(iq[0])
	await get_tree().create_timer(8.0).timeout
	var fu := 0
	for it: Array in main.fuel.items:
		if not it[3] and (it[1] as Vector3).distance_to(bp if bp != Vector3.INF else c) < 3.0:
			fu += 1
	var st := -1
	for ck: Vector2i in kg._icicles:
		for q: Array in kg._icicles[ck]:
			if q[4] > 0:
				st = q[4]
	print("[мир-тест] ", Net.my_name, " итог: глыб осталось ", kg._blocks.size(), ", веток у глыбы ", fu, ", сосулька (состояние) ", st)
	# лестница
	if kg.ladders.is_empty():
		print("[мир-тест] ", Net.my_name, " лестниц рядом нет")
		return
	var lq: Dictionary = kg.ladders[0]
	for q: Dictionary in kg.ladders:
		if (q.bot as Vector3).distance_to(c) < (lq.bot as Vector3).distance_to(c):
			lq = q
	main.locations.load_around(lq.bot, 60.0)
	hero.global_position = lq.bot + lq.out * 2.0 + Vector3(0, 1.0, 0)
	hero.velocity = Vector3.ZERO
	await get_tree().create_timer(3.0 if guest else 1.0).timeout
	if guest:
		hero.ladder = lq
		hero.ladder_k = 0.1
		hero.auto_walk = true
		hero.auto_run = false
		print("[мир-тест] гость лезет по лестнице")
	var seen := false
	for i in 28:
		await get_tree().create_timer(1.0).timeout
		for pp: Node in main.netgame.puppets.values():
			if not (pp as CharacterBody3D).ladder.is_empty():
				seen = true
	print("[мир-тест] ", Net.my_name, " кукла на лестнице: ", seen)
