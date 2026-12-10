extends Node
## Сеть внутри игры (создаёт main.gd, только если Net.active).
## - чужие игроки: герои-«куклы» (hero.puppet), входят в main.people();
## - свой герой шлёт позу 20 раз в секунду;
## - хост решает время суток, погоду и оленей (клиенты видят оленей-кукол);
## - жаровня: кто изменил — шлёт всем её состояние;
## - вышел игрок — кукла исчезает; пропал хост — в меню.
## Ничего про транспорт тут нет: только Net.send_state / send_event / сигналы Net.

const Hero := preload("res://scripts/hero.gd")
const WerDeer := preload("res://scripts/werdeer.gd")
const SEND_DT := 0.05
const MOB_DT := 0.1
const MOB_R := 380.0           # оленей дальше этого от всех игроков не рассылаем

var main: Node3D
var puppets := {}              # id пира → кукла-герой
var _send_t := 0.0
var _env_t := 0.0
var _mob_t := 0.0
var _braz_t := 0.0
var _braz_sig := ""
var _mobs := {}                # клиент: id оленя на хосте → кукла-олень
var _mob_seen := {}
var _corpse := Vector3.INF
var _left := false
var _dbg := "--mpdebug" in OS.get_cmdline_user_args()
var _dbg_t := 0.0

func _debug() -> void:
	var b: Node3D = main.brazier
	var ps := []
	for id: int in puppets:
		var p: CharacterBody3D = puppets[id]
		ps.append("%s@%s dead=%s downed=%s help_k=%s limp=%s" % [p.nick, p.global_position.snapped(Vector3.ONE * 0.1), p.dead, p.downed, snappedf(p.help_k, 0.01), p.limp()])
	var near := 0
	for d: Node3D in main.deer:
		if is_instance_valid(d) and d.global_position.distance_to(main.hero.global_position) < 200.0:
			near += 1
	print("[сеть-отладка] я=", main.hero.global_position.snapped(Vector3.ONE * 0.1), " hp=", snappedf(main.hero.hp, 0.1), " dead=", main.hero.dead, " downed=", main.hero.downed, " куклы=", ps, " олени(всего/рядом)=", main.deer.size(), "/", near,
		" время=", snappedf(main.atmo.hour, 0.01), " погода=", main.atmo.weather, " жаровня у=", id_of(b.holder) if b.holder else 0, " горит=", b.lit)

func setup(m: Node3D) -> void:
	main = m
	Net.state_in.connect(_on_state)
	Net.event_in.connect(_on_event)
	Net.peer_left.connect(_on_left)
	Net.host_lost.connect(_on_lost)
	for id: int in Net.others():
		_add(id)
	if not Net.is_host:
		main.atmo.auto_weather = false
		main.chunks.set_process(false)     # оленей рождает хост
		# жаровня сначала у хоста
		var hp: CharacterBody3D = puppets.get(1)
		if hp != null:
			main.brazier.holder = hp
			for i in main.survival.slots.size():
				if main.survival.slots[i] and main.survival.slots[i].id == "brazier":
					main.survival.slots[i] = null
		_braz_sig = _brazier_sig(_brazier_state())
	_test_hooks()

## Только для проверок: --mpthird (вид со стороны), --mpwalk (идёт вперёд сам), --mpgo=x,z (телепорт через 4 с)
func _test_hooks() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--mpthird":
			main.hero.set_first_person(false)
			main.hero.spring.spring_length = 4.5
			main.hero.cam_pitch = -0.25
		elif a == "--mpwalk":
			main.hero.auto_walk = true
			main.hero.auto_run = true
			main.hero.auto_yaw = 0.0
		elif a.begins_with("--mpplace="):      # через N секунд ставит жаровню (ПКМ), через 3 с ещё раз — разжигает
			get_tree().create_timer(a.substr(10).to_float()).timeout.connect(func() -> void:
				print("[сеть-тест] ", Net.my_name, " ставит жаровню")
				main.survival.use()
				await get_tree().create_timer(3.0).timeout
				main.survival.selected = 1
				main.survival.use()
				print("[сеть-тест] ", Net.my_name, " подкидывает топливо"))
		elif a.begins_with("--mpfaint="):      # через N секунд теряет сознание
			get_tree().create_timer(a.substr(10).to_float()).timeout.connect(func() -> void:
				print("[сеть-тест] ", Net.my_name, " теряет сознание")
				main.hero.take_hit(1000.0, Vector3.ZERO))
		elif a.begins_with("--mphelp="):       # через N секунд держит E (поднимает друга)
			get_tree().create_timer(a.substr(9).to_float()).timeout.connect(func() -> void:
				print("[сеть-тест] ", Net.my_name, " держит E")
				main.help_key = true)
		elif a.begins_with("--mpgo="):
			var xz := a.substr(7).split(",")
			var to := Vector3(xz[0].to_float(), 0, xz[1].to_float())
			if a.begins_with("--mpgo=tun"):      # --mpgo=tun,смещение,боком: у первого прохода
				var tn: Array = main.terrain.tunnels[0]
				var side := Vector3(-tn[2].z, 0, tn[2].x)
				to = tn[1] + tn[2] * (xz[1].to_float() if xz.size() > 1 else 0.0) + side * (xz[2].to_float() if xz.size() > 2 else 0.0)
			get_tree().create_timer(4.0).timeout.connect(func() -> void:
				to.y = main.terrain.height_at(to.x, to.z) + 1.0
				main.hero.global_position = to
				main.hero.velocity = Vector3.ZERO)

func hero_of(id: int) -> CharacterBody3D:
	return main.hero if id == Net.my_id() else puppets.get(id)

func id_of(h: Node) -> int:
	if h == main.hero:
		return Net.my_id()
	for id: int in puppets:
		if puppets[id] == h:
			return id
	return 0

func _add(id: int) -> void:
	if puppets.has(id):
		return
	var h: CharacterBody3D = Hero.new()
	h.remote = true
	h.puppet = true
	h.net_id = id
	h.nick = Net.name_of(id)
	h.wear(Net.roster.get(id, {}).get("look", {}))
	main.add_child(h)
	h.terrain = main.terrain
	h.no_grip = main.terrain.no_grip
	h.collision_layer = 0         # друзья друг друга не толкают
	h.collision_mask = 0
	h.global_position = main.hero.global_position + Vector3(0, 0.3, 0)
	h.remote_hit.connect(_on_remote_hit.bind(id))
	puppets[id] = h
	main.locations.heroes.append(h)
	main.loot.heroes.append(h)
	main.chunks.heroes.append(h)
	main.hero.spring.add_excluded_object(h.get_rid())
	var tag := Label3D.new()
	tag.text = h.nick
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.no_depth_test = false
	tag.font_size = 48
	tag.outline_size = 14
	tag.pixel_size = 0.004
	tag.position = Vector3(0, 1.65, 0)
	h.add_child(tag)

func _on_left(id: int) -> void:
	var h: CharacterBody3D = puppets.get(id)
	if h == null:
		return
	puppets.erase(id)
	# несла жаровню — роняет там, где стоит
	if main.brazier.holder == h:
		main.brazier.drop_at(h)
		_braz_sig = ""
	for arr: Array in [main.locations.heroes, main.loot.heroes, main.chunks.heroes]:
		arr.erase(h)
	if main.hero.helping == h:
		main.hero.helping = null
	main.hero.spring.remove_excluded_object(h.get_rid())
	print("[сеть] игрок вышел: ", h.nick)
	main._toast("%s вышел из игры" % h.nick)
	h.queue_free()

func _on_lost(msg: String) -> void:
	if _left:
		return
	_left = true
	print("[сеть] хост пропал, возвращаемся в меню: ", msg)
	Net.notice = msg
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/menu.tscn")

# ---------- кадр ----------
func _physics_process(delta: float) -> void:
	var hero: CharacterBody3D = main.hero
	# куклы: кого поднимают
	for id: int in puppets:
		var p: CharacterBody3D = puppets[id]
		p.helping = hero_of(p.net_help) if p.net_help != 0 else null
		if p.helping == p:
			p.helping = null
	# своя поза
	if hero.downed or not hero.dead:
		_corpse = hero.global_position
	_send_t += delta
	if _send_t >= SEND_DT:
		_send_t = 0.0
		var s: Array = hero.net_pack()
		if hero.dead and not hero.downed and _corpse.is_finite():
			s[0] = _corpse
			s[1] = Vector3.ZERO
			s[5] = true
		s.append(id_of(hero.helping) if hero.helping != null else 0)
		s.append(1)
		Net.send_state(s)
	if Net.is_host:
		_env_t += delta
		if _env_t >= 1.0:
			_env_t = 0.0
			Net.send_event("env", [main.atmo.day, main.atmo.hour, main.atmo.weather])
		_mob_t += delta
		if _mob_t >= MOB_DT:
			_mob_t = 0.0
			_send_mobs()
	else:
		_prune_mobs(delta)
	if _dbg:
		_dbg_t += delta
		if _dbg_t >= 2.0:
			_dbg_t = 0.0
			_debug()
	_braz_t += delta
	if _braz_t >= 0.1:
		_braz_t = 0.0
		_brazier_watch()

func _on_state(from: int, s: Array) -> void:
	var h: CharacterBody3D = puppets.get(from)
	if h == null or s.size() < 24 or int(s[23]) != 1:
		return
	h.net_apply(s)
	h.net_help = int(s[22])

# ---------- события ----------
func _on_event(from: int, kind: String, d: Variant) -> void:
	match kind:
		"env":
			if from == 1 and not Net.is_host:
				var a: Array = d
				var atmo: Node3D = main.atmo
				var new_day: bool = int(a[0]) != atmo.day
				atmo.day = a[0]
				if new_day or absf(atmo.hour - float(a[1])) > 0.05:
					atmo.hour = a[1]
				if atmo.weather != int(a[2]):
					atmo.set_weather(int(a[2]))
		"mobs":
			if from == 1 and not Net.is_host:
				_apply_mobs(d)
		"hit":
			var a: Array = d
			main.hero.take_hit(a[1], a[0])
		"stun":
			main.hero.stun(d)
		"knock":
			var a: Array = d
			main.hero.knock(a[0], a[1])
		"strike":
			# клиент ударил оленя: хост решает
			var a: Array = d
			var dn := _mob_by_id(int(a[0]))
			if dn != null and Net.is_host and dn in main.deer:
				var was_night: bool = dn.night
				dn.take_strike(hero_of(from) if hero_of(from) != null else main.hero, a[1])
				if not was_night:
					Net.send_event("toast", "Олень испугался и убежал", from)
		"toast":
			main._toast(str(d))
		"braz":
			_apply_brazier(d)
		"newseed":
			if from == 1:
				Net.world_seed = int(d)
				main.Prep.start(get_tree(), int(d))

func _on_remote_hit(kind: String, v: Vector3, a: float, id: int) -> void:
	match kind:
		"hit":
			Net.send_event("hit", [v, a], id)
		"stun":
			Net.send_event("stun", v, id)
		"knock":
			Net.send_event("knock", [v, a], id)

# ---------- олени ----------
func _mob_by_id(id: int) -> Node3D:
	var n: Variant = instance_from_id(id) if Net.is_host else _mobs.get(id)
	return n if n is Node3D and is_instance_valid(n) else null

func _send_mobs() -> void:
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
	Net.send_fast("mobs", list)

func _apply_mobs(list: Array) -> void:
	for e: Array in list:
		var id: int = e[0]
		var d: Node3D = _mobs.get(id)
		if d == null or not is_instance_valid(d):
			d = WerDeer.new()
			d.puppet = true
			main.add_child(d)
			d.setup(main.terrain, main.atmo, [], main._deer_safe, e[1], int(e[5]))
			d.position = e[1]
			_mobs[id] = d
			main.deer.append(d)
		d.puppet_set(e[1], e[2], e[3], e[4])
		_mob_seen[id] = 0.0

func _prune_mobs(delta: float) -> void:
	for id: int in _mob_seen.keys():
		_mob_seen[id] += delta
		if _mob_seen[id] > 1.5:
			var d: Node3D = _mobs.get(id)
			if d != null and is_instance_valid(d):
				main.deer.erase(d)
				d.queue_free()
			_mobs.erase(id)
			_mob_seen.erase(id)

## Свой удар по оленю-кукле: хост решает, что с ним (main._on_deer_struck).
func strike_mob(d: Node3D, dir: Vector3) -> void:
	for id: int in _mobs:
		if _mobs[id] == d:
			Net.send_event("strike", [id, dir], 1)
			return

# ---------- жаровня: у всех одна ----------
func _brazier_state() -> Array:
	var b: Node3D = main.brazier
	return [id_of(b.holder) if b.holder != null else 0, b.flying, b.ground_pos, b.base_y, b.lit, b.burn, b.fuel_in, b.ember, b.sink, b.stuck]

func _brazier_sig(s: Array) -> String:
	return "%s|%s|%s|%s|%s|%s" % [s[0], s[1], (s[2] as Vector3).snapped(Vector3.ONE * 0.05), s[4], s[7], s[9]]

func _brazier_watch() -> void:
	var s := _brazier_state()
	var sig := _brazier_sig(s)
	if sig == _braz_sig:
		return
	_braz_sig = sig
	if Net.order.size() > 1:
		Net.send_event("braz", s)

func _apply_brazier(s: Array) -> void:
	var b: Node3D = main.brazier
	var hid := int(s[0])
	var h: CharacterBody3D = hero_of(hid) if hid != 0 else null
	if hid != 0 and h == null:
		return
	if b.holder != h and h != null:
		b.swing = Vector2.ZERO
		b.swing_v = Vector2.ZERO
		b.last_vel = h.velocity
	b.holder = h
	b.flying = s[1]
	b.ground_pos = s[2]
	b.base_y = s[3]
	b.burn = s[5]
	b.fuel_in = s[6]
	b.sink = s[8]
	b.stuck = s[9]
	if b.ember != bool(s[7]):
		b._show_ember(s[7])
	if b.lit != bool(s[4]):
		b._set_lit(s[4])
	_braz_sig = _brazier_sig(s)
