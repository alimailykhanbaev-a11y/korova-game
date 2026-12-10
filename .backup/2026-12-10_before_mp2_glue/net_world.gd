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

var main: Node3D
var _kg: Node3D
var _lad_sent := Vector3(1e9, 0, 0)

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
			get_tree().create_timer(4.0).timeout.connect(func() -> void:
				var c: Array = main.terrain.crevasses[n]
				var side := Vector3(-c[1].z, 0, c[1].x)
				var p: Vector3 = c[0] + (Vector3(0, 0.6, 0) if on else side * (c[3] + 6.0))
				main._jump(Vector2(c[0].x, c[0].z))
				await get_tree().create_timer(3.0).timeout
				main.hero.global_position = Vector3(p.x, maxf(main.terrain.height_at(p.x, p.z), p.y) + 0.5, p.z)
				main.hero.velocity = Vector3.ZERO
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
