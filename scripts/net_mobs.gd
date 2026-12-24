extends Node
## Существа по сети (этап 2). Создаёт net_game.gd. Все события этого файла — с префиксом "mob_".
## Хост решает всё: олени (чанки считают по ВСЕМ игрокам, включая кукол клиентов) и йети (слышит/видит всех).
## Клиент видит кукол: олени (10 раз/с, `mob_deer`) и йети (20 раз/с, `mob_yeti`, ноги и руки считает сам по IK).
## Всё, что существо делает с игроком, хост шлёт событием именно ему (mob_hit / mob_vel / mob_hold / mob_free),
## а применяет его компьютер к своему герою.
## Птицы-крикуны: крик клиента уходит хосту (mob_scream). Белки (замёрзшие в стене) — декор, у каждого свои.

const Yeti := preload("res://scripts/yeti.gd")
const WerDeer := preload("res://scripts/werdeer.gd")
const Goat := preload("res://scripts/goat.gd")
const Guard := preload("res://scripts/guard.gd")
const DEER_DT := 0.1
const YETI_DT := 0.05
const MOB_R := 380.0            # оленей дальше этого от всех игроков не рассылаем
const YETI_SHOW := 240.0        # клиент: йети-куклу делаем, только если он ближе

var main: Node3D
var ng: Node                    # net_game.gd
var _deer := {}                 # клиент: id оленя на хосте → кукла
var _deer_seen := {}
var _goat := {}                 # клиент: id козла на хосте → кукла (шлём вместе с оленями, «mob_goat»)
var _goat_seen := {}
var _guard := {}                # клиент: id каменного стража на хосте → кукла («mob_guard», 10 раз/с)
var _guard_seen := {}
var _deer_t := 0.0
var _yeti_t := 0.0
var _yeti: Node3D               # клиент: кукла йети
var _yeti_seen := 0.0
var _far_p: AudioStreamPlayer3D
var _dbg_t := 0.0

func setup(m: Node3D, g: Node) -> void:
	main = m
	ng = g
	Net.event_in.connect(_on_event)
	if Net.is_host:
		main.chunks.spawned.connect(_on_spawned)
		for d: Node3D in main.deer:
			_hook_deer(d)
	_test_hooks()

# ---------- хост: подключаем существ ----------
func _on_spawned(kind: String, n: Node3D) -> void:
	if kind == "deer":
		_hook_deer(n)
	elif kind == "yeti":
		_hook_yeti(n)
	elif kind == "guard":
		n.id_of = ng.id_of
		n.hero_of = ng.hero_of

func _hook_deer(d: Node3D) -> void:
	# удар оленя по гостю — ему же и сообщение; обида на гостя — «бежит за тобой» тоже ему
	d.hit_hero.connect(func(h: Node3D, dmg: float) -> void:
		if h.get("puppet") == true:
			Net.send_event("toast", "Олень-оборотень ударил! −%d" % int(dmg), h.net_id))
	d.transformed.connect(func(n: bool) -> void:
		var g: Variant = d.grudge
		if n and g != null and is_instance_valid(g) and g.get("puppet") == true and not g.dead \
				and main.terrain.location_at(g.global_position.x, g.global_position.z) == d.home_loc:
			Net.send_event("toast", "Олень, которого ты ударил, бежит за тобой!", g.net_id))

func _hook_yeti(y: Node3D) -> void:
	y.me = main.hero
	y.id_of = ng.id_of
	y.hero_of = ng.hero_of

# ---------- кадр ----------
func _physics_process(delta: float) -> void:
	_dbg_t += delta
	if _dbg_t > 3.0 and "--mpyeti" in OS.get_cmdline_user_args():
		_dbg_t = 0.0
		var hp: Vector3 = main.hero.global_position
		if Net.is_host:
			var ys: Array = main.chunks.alive("yeti")
			var pl: Array = []
			for h: Node3D in main.people():
				pl.append(snappedf(h.global_position.distance_to(ys[0].global_position), 1.0) if not ys.is_empty() else -1)
			print("[сеть-тест] хост: йети=", ys.size(), " состояние=", Yeti.NAMES[ys[0].state] if not ys.is_empty() else "-", " дист до игроков=", pl)
		else:
			print("[сеть-тест] гость: я=", hp.round(), " в Царстве=", main.terrain.in_kingdom(hp.x, hp.z, 60.0), " кукла йети=", _yeti != null, " у дома=", snappedf(Vector2(hp.x - main.yeti_den.x, hp.z - main.yeti_den.z).length(), 1.0))
	if Net.is_host:
		_deer_t += delta
		if _deer_t >= DEER_DT:
			_deer_t = 0.0
			_send_deer()
			_send_goats()
			_send_guards()
		_yeti_t += delta
		if _yeti_t >= YETI_DT:
			_yeti_t = 0.0
			_send_yeti()
	else:
		_prune_deer(delta)
		_prune_goats(delta)
		_prune_guards(delta)
		_yeti_tick(delta)

# ---------- олени ----------
func mob_by_id(id: int) -> Node3D:
	var n: Variant = instance_from_id(id) if Net.is_host else _deer.get(id)
	return n if n is Node3D and is_instance_valid(n) else null

func _send_deer() -> void:
	if Net.order.size() < 2:
		return
	var list := []
	var who: Array = main.people()
	for d: Node3D in main.deer:
		if not is_instance_valid(d) or d.puppet:
			continue
		var near := false
		for h: Node3D in who:
			if h.global_position.distance_to(d.global_position) < MOB_R:
				near = true
				break
		if near:
			list.append([d.get_instance_id(), d.global_position, d.yaw, d.state, d.night, d.rng.seed])
	Net.send_fast("mob_deer", list)

func _apply_deer(list: Array) -> void:
	for e: Array in list:
		var id: int = e[0]
		var d: Node3D = _deer.get(id)
		if d == null or not is_instance_valid(d):
			d = WerDeer.new()
			d.puppet = true
			main.add_child(d)
			d.setup(main.terrain, main.atmo, [], main._deer_safe, e[1], int(e[5]))
			d.position = e[1]
			_deer[id] = d
			main.deer.append(d)
		d.puppet_set(e[1], e[2], e[3], e[4])
		_deer_seen[id] = 0.0

# ---------- горные козлы ----------
func _send_goats() -> void:
	if Net.order.size() < 2 or main.goats.is_empty():
		return
	var list := []
	var who: Array = main.people()
	for g: Node3D in main.goats:
		if not is_instance_valid(g) or g.puppet:
			continue
		for h: Node3D in who:
			if h.global_position.distance_to(g.global_position) < MOB_R:
				list.append([g.get_instance_id(), g.global_position, g.yaw, g.state, g.rng.seed])
				break
	Net.send_fast("mob_goat", list)

func _apply_goats(list: Array) -> void:
	for e: Array in list:
		var id: int = e[0]
		var g: Node3D = _goat.get(id)
		if g == null or not is_instance_valid(g):
			g = Goat.new()
			g.puppet = true
			main.add_child(g)
			g.setup(main.terrain, [], e[1], int(e[4]))
			g.position = e[1]
			_goat[id] = g
			main.goats.append(g)
		g.puppet_set(e[1], e[2], e[3])
		_goat_seen[id] = 0.0

# ---------- каменные стражи ----------
func _send_guards() -> void:
	if Net.order.size() < 2 or main.guards.is_empty():
		return
	var list := []
	var who: Array = main.people()
	for g: Node3D in main.guards:
		if not is_instance_valid(g) or g.puppet:
			continue
		for h: Node3D in who:
			if h.global_position.distance_to(g.global_position) < MOB_R:
				list.append([g.get_instance_id(), g.rng.seed, g.home, g.net_pack()])
				break
	Net.send_fast("mob_guard", list)

func _apply_guards(list: Array) -> void:
	for e: Array in list:
		var id: int = e[0]
		var g: Node3D = _guard.get(id)
		var pk: Array = e[3]
		if g == null or not is_instance_valid(g):
			g = Guard.new()
			g.puppet = true
			main.add_child(g)
			g.setup(main.terrain, [], pk[0], int(e[1]))
			g.home = e[2]
			g.teleport(pk[0])
			g.me = main.hero
			g.hero_of = ng.hero_of
			g.id_of = ng.id_of
			_guard[id] = g
			main.guards.append(g)
		g.net_apply(pk)
		_guard_seen[id] = 0.0

func _prune_guards(delta: float) -> void:
	for id: int in _guard_seen.keys():
		_guard_seen[id] += delta
		if _guard_seen[id] > 1.5:
			var g: Node3D = _guard.get(id)
			if g != null and is_instance_valid(g):
				main.guards.erase(g)
				g.queue_free()
			_guard.erase(id)
			_guard_seen.erase(id)

func _prune_goats(delta: float) -> void:
	for id: int in _goat_seen.keys():
		_goat_seen[id] += delta
		if _goat_seen[id] > 1.5:
			var g: Node3D = _goat.get(id)
			if g != null and is_instance_valid(g):
				main.goats.erase(g)
				g.queue_free()
			_goat.erase(id)
			_goat_seen.erase(id)

func _prune_deer(delta: float) -> void:
	for id: int in _deer_seen.keys():
		_deer_seen[id] += delta
		if _deer_seen[id] > 1.5:
			var d: Node3D = _deer.get(id)
			if d != null and is_instance_valid(d):
				main.deer.erase(d)
				d.queue_free()
			_deer.erase(id)
			_deer_seen.erase(id)

## Свой удар по оленю-кукле: хост решает, что с ним.
func strike_mob(d: Node3D, dir: Vector3) -> void:
	for id: int in _deer:
		if _deer[id] == d:
			Net.send_event("mob_strike", [id, dir], 1)
			return

## Клиент засиделся ночью на месте — просит хоста прислать оленя.
func hide_request(pos: Vector3) -> void:
	Net.send_event("mob_hide", pos, 1)

func _host_hide(from: int, pos: Vector3) -> void:
	var best: Node3D = null
	for d: Node3D in main.deer:
		if not is_instance_valid(d) or d.puppet or not d.night:
			continue
		if d.state in [WerDeer.CHASE_S, WerDeer.ATTACK, WerDeer.STARE, WerDeer.HUNT] and d.global_position.distance_to(pos) < 80.0:
			return        # его и так уже нашли или ищут
		if d.state != WerDeer.TRANSFORM and d.state not in [WerDeer.CHASE_S, WerDeer.ATTACK, WerDeer.STARE, WerDeer.HUNT] \
				and main.terrain.is_snow_forest(d.home_loc) and (best == null or d.global_position.distance_to(pos) < best.global_position.distance_to(pos)):
			best = d
	if best != null:
		print("[сеть] олень идёт искать игрока ", Net.name_of(from))
		best.start_hunt(pos)

# ---------- йети ----------
func _send_yeti() -> void:
	if Net.order.size() < 2:
		return
	var ys: Array = main.chunks.alive("yeti")
	if ys.is_empty():
		return
	var y: Node3D = ys[0]
	var a: Array = y.net_pack()
	a.push_front(y.rng.seed)
	Net.send_fast("mob_yeti", a)

func _yeti_apply(a: Array) -> void:
	var hero: Node3D = main.hero
	_yeti_seen = 0.0
	var pos: Vector3 = a[1]
	var near: bool = Vector2(pos.x - hero.global_position.x, pos.z - hero.global_position.z).length() < YETI_SHOW \
			and main.terrain.in_kingdom(hero.global_position.x, hero.global_position.z, 60.0)
	if _yeti == null:
		if not near or hero.in_scene:
			return
		_yeti = Yeti.new()
		_yeti.puppet = true
		main.add_child(_yeti)
		_yeti.setup(main.terrain, [], pos, int(a[0]))
		_yeti.me = hero
		_yeti.id_of = ng.id_of
		_yeti.hero_of = ng.hero_of
		print("[сеть] кукла йети появилась в ", pos.round())
	elif not near:
		_yeti_drop()
		return
	_yeti.net_apply(a.slice(1))

func _yeti_drop() -> void:
	if _yeti != null and is_instance_valid(_yeti):
		_yeti.queue_free()
	_yeti = null

func _yeti_tick(delta: float) -> void:
	if _yeti == null:
		return
	_yeti_seen += delta
	if not is_instance_valid(_yeti) or _yeti_seen > 1.5:
		_yeti_drop()
		return
	_yeti.visible = not main.hero.in_scene          # сценка входа показывает своего йети

## Издалека слышен рёв (йети на хосте, у клиента его нет рядом).
func far_roar(pos: Vector3, idx: int, pitch: float) -> void:
	var hero: Node3D = main.hero
	if not main.terrain.in_kingdom(hero.global_position.x, hero.global_position.z):
		return
	Yeti._load_sounds()
	if _far_p == null:
		_far_p = AudioStreamPlayer3D.new()
		_far_p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		_far_p.max_db = 6.0
		_far_p.max_distance = 10000.0
		_far_p.panning_strength = 0.7
		main.add_child(_far_p)
	var d := Vector2(pos.x - hero.global_position.x, pos.z - hero.global_position.z).length()
	_far_p.global_position = pos
	_far_p.stream = Yeti.S_FAR[idx % Yeti.S_FAR.size()]
	_far_p.pitch_scale = pitch
	_far_p.volume_db = 6.0 - 10.0 * maxf(0.0, log(maxf(d, 1.0) / 150.0) / log(10.0))
	_far_p.play()

## Клиент: шум (треск льда) и крик птицы слышит хост — йети там.
func send_noise(at: Vector3, r: float) -> void:
	Net.send_event("mob_noise", [at, r], 1)

func send_scream(at: Vector3, call: bool) -> void:
	Net.send_event("mob_scream", [at, call], 1)

# ---------- события ----------
func _on_event(from: int, kind: String, d: Variant) -> void:
	if not kind.begins_with("mob_"):
		return
	var hero: CharacterBody3D = main.hero
	match kind:
		# --- к хосту ---
		"mob_strike":
			if Net.is_host:
				var a: Array = d
				var dn := mob_by_id(int(a[0]))
				var who: Node3D = ng.hero_of(from)
				if dn != null and who != null and dn in main.deer:
					var was_night: bool = dn.night
					dn.take_strike(who, a[1])
					if not was_night:
						Net.send_event("toast", "Олень испугался и убежал", from)
		"mob_hide":
			if Net.is_host:
				_host_hide(from, d)
		"mob_den":                      # клиент вошёл в Царство льда: йети ставит хост, даже если сам там не был
			if Net.is_host and main.den_n < 0:
				main.place_den.call_deferred(int(d))
		"mob_noise":
			if Net.is_host:
				var a: Array = d
				for y in main.chunks.alive("yeti"):
					y.hear(a[0], a[1])
		"mob_scream":
			if Net.is_host:
				var a: Array = d
				main._on_bird_scream(a[0], a[1])
		# --- к клиентам ---
		"mob_deer":
			if from == 1 and not Net.is_host:
				_apply_deer(d)
		"mob_goat":
			if from == 1 and not Net.is_host:
				_apply_goats(d)
		"mob_guard":
			if from == 1 and not Net.is_host:
				_apply_guards(d)
		"mob_yeti":
			if from == 1 and not Net.is_host:
				_yeti_apply(d)
		"mob_ysay":
			if _yeti != null and is_instance_valid(_yeti) and from == 1:
				_yeti._say(d[0], d[1])
		"mob_yroar":
			if from == 1 and not Net.is_host:
				far_roar(d[0], int(d[1]), float(d[2]))
		# --- к тому, на кого направлено (хозяин героя применяет) ---
		"mob_hit":
			var a: Array = d
			print("[сеть] удар йети по мне: −", a[0])
			if float(a[0]) >= hero.hp:
				hero.death_cause = a[2]
			hero.take_hit(a[0], a[1])
		"mob_vel":
			if not hero.dead:
				hero.velocity = d
		"mob_hold":
			if not hero.dead and not hero.in_scene:
				if hero.knock_t <= 0.0:
					hero.knock(Vector3.ZERO, 0.3)
				hero.knock_t = 0.3
				hero.velocity = Vector3.ZERO
				hero.global_position = d
		"mob_free":
			hero.knock_t = 0.0

# ---------- только для проверок ----------
## --mpyeti: через 5 с все прыгают в Царство льда; хост встаёт в 70 м от йети, гость — в 60 м с другой стороны и бежит к нему.
## --mphour=ЧАС: хост ставит время суток. --mpdeer: все прыгают в Снежный лес к ближайшему оленю (хост — к первому, гость рядом).
func _test_hooks() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--mpyeti":
			get_tree().create_timer(1.0).timeout.connect(_test_yeti)
		elif a.begins_with("--mphour=") and Net.is_host:
			var hh := a.substr(9).to_float()
			get_tree().create_timer(3.0).timeout.connect(func() -> void: main.atmo.hour = hh)
		elif a.begins_with("--mpstrike="):      # --mpstrike=сек: гость бьёт ближайшего оленя-куклу; хост печатает, кто у ближайшего оленя в обиде
			get_tree().create_timer(a.substr(11).to_float()).timeout.connect(_test_strike)
		elif a == "--mpdeer":
			get_tree().create_timer(5.0).timeout.connect(_test_deer)

func _test_yeti() -> void:
	if Net.is_host and "--mpyetiguest" in OS.get_cmdline_user_args():
		return          # хост остаётся снаружи: йети должен появиться из-за гостя
	var hero: CharacterBody3D = main.hero
	var n: int = main.entry_pass(hero.global_position)
	var ex: Vector2 = main.IceKingdom.pass_exit(main.terrain, n)
	main.level = 2
	main.locations.start_at(2, Vector3(ex.x, main.terrain.height_at(ex.x, ex.y), ex.y))      # как при загрузке сохранения: без сценки входа
	main.chunks.clear_below(2)
	hero.on_ice = true
	main.place_den(n)
	var yp: Vector3 = main.yeti_den
	main.locations.load_around(yp, 150.0)
	print("[сеть-тест] ", Net.my_name, " йети дома в ", yp.round(), " уровень ", main.level)
	main.survival.no_cold = true
	var ya: float = main.den_info[1]
	var off := Vector3(sin(ya), 0, cos(ya)) * (100.0 if Net.is_host else 45.0)
	var to := yp + off
	var waited := 0.0
	while not main.terrain.ready_at(to.x, to.z) and waited < 25.0:       # ждём, пока под ногами появится земля
		await get_tree().create_timer(0.5).timeout
		waited += 0.5
	await get_tree().create_timer(1.0).timeout
	to.y = main.terrain.height_at(to.x, to.z) + 1.0
	hero.global_position = to
	hero.velocity = Vector3.ZERO
	if not Net.is_host:
		hero.auto_walk = true
		hero.auto_run = true
		hero.auto_yaw = ya       # к йети (он между героем и логовом)

func _test_deer() -> void:
	var hero: CharacterBody3D = main.hero
	main.survival.no_cold = true
	var z := 2000.0
	while z > -2000.0 and main.terrain.location_at(0.0, z) != 1:
		z -= 50.0
	var sp := Vector3(0, 0, z - 200.0)
	sp.y = main.terrain.height_at(sp.x, sp.z)
	main.level = 1
	main.locations.start_at(1, sp)
	main.chunks.clear_below(1)
	var waited := 0.0
	while main.deer.is_empty() and waited < 30.0:
		await get_tree().create_timer(0.5).timeout
		waited += 0.5
		hero.global_position = sp + Vector3(0, 2, 0)
	await get_tree().create_timer(1.0).timeout
	var best: Node3D = null
	for d: Node3D in main.deer:
		if best == null or d.global_position.distance_to(hero.global_position) < best.global_position.distance_to(hero.global_position):
			best = d
	if best == null:
		print("[сеть-тест] ", Net.my_name, " оленей рядом нет")
		return
	var p := best.global_position + Vector3(6 if Net.is_host else -6, 0, 3)
	hero.global_position = Vector3(p.x, main.terrain.height_at(p.x, p.z) + 1.0, p.z)
	print("[сеть-тест] ", Net.my_name, " олень рядом: ", best.global_position.round())

func _test_strike() -> void:
	var hero: Node3D = main.hero
	var best: Node3D = null
	for d: Node3D in main.deer:
		if is_instance_valid(d) and (best == null or d.global_position.distance_to(hero.global_position) < best.global_position.distance_to(hero.global_position)):
			best = d
	if best == null:
		print("[сеть-тест] ", Net.my_name, " оленя рядом нет")
		return
	if not Net.is_host:
		print("[сеть-тест] гость бьёт оленя (кукла=", best.get("puppet"), ")")
		main._on_deer_struck(best, (best.global_position - hero.global_position).normalized())
	await get_tree().create_timer(3.0).timeout
	var n := 0
	for d: Node3D in main.deer:
		var g: Variant = d.get("grudge") if is_instance_valid(d) else null
		if g != null:
			n += 1
			print("[сеть-тест] ", Net.my_name, " олень в обиде на: ", g.nick if "nick" in g else str(g), " (у оленя в ", d.global_position.round(), ")")
	print("[сеть-тест] ", Net.my_name, " оленей с обидой: ", n)
