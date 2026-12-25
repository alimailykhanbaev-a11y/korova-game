extends Node
## Сеть внутри игры (создаёт main.gd, только если Net.active).
## - чужие игроки: герои-«куклы» (hero.puppet), входят в main.people();
## - свой герой шлёт позу 20 раз в секунду;
## - хост решает время суток, погоду, оленей и йети (клиенты видят кукол; всё в net_mobs.gd);
## - жаровня: кто изменил — шлёт всем её состояние;
## - вышел игрок — кукла исчезает; пропал хост — в меню.
## Ничего про транспорт тут нет: только Net.send_state / send_event / сигналы Net.

const Hero := preload("res://scripts/hero.gd")
const NetMobs := preload("res://scripts/net_mobs.gd")
const Emote := preload("res://scripts/hero_emote.gd")
const SEND_DT := 0.05

var main: Node3D
const Voice := preload("res://scripts/voice.gd")
var voice: Node               # голосовой чат (voice.gd)
var puppets := {}              # id пира → кукла-герой
var _send_t := 0.0
var _env_t := 0.0
var mobs: Node                 # существа: олени, йети (net_mobs.gd)
var _braz_t := 0.0
var _braz_sig := ""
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
	mobs = NetMobs.new()
	add_child(mobs)
	mobs.setup(m, self)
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
	voice = Voice.new()
	add_child(voice)
	voice.setup(m, self)
	main.hero.carry_pool = puppets
	main.hero.emote_changed.connect(_on_my_emote)
	main.hero.carry_ask.connect(_on_carry_ask)
	main.hero.carry_let.connect(_on_carry_let)
	main.hero.carry_free.connect(_on_carry_free)
	_test_hooks()

## Только для проверок: --mpthird (вид со стороны), --mpwalk (идёт вперёд сам), --mpgo=x,z (телепорт через 4 с)
func _test_hooks() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--mpthird":
			main.hero.set_first_person(false)
			main.hero.spring.spring_length = 4.5
			main.hero.cam_pitch = -0.25
		elif a.begins_with("--mpside="):     # только проверка: камера со стороны на столько радиан от направления несущего (и у несомого тоже)
			main.hero.dbg_cam_off = a.substr(9).to_float()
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
		elif a.begins_with("--mpcarry="):      # --mpcarry=сек: E (взять друга); --mpthrow=сек,заряд: Q (бросить)
			get_tree().create_timer(a.substr(10).to_float()).timeout.connect(func() -> void:
				while main.hero.in_scene:          # ждём конца вступительной сцены
					await get_tree().create_timer(1.0).timeout
				await get_tree().create_timer(2.0).timeout
				for pp: CharacterBody3D in puppets.values():     # поворачивается к другу
					var to: Vector3 = pp.global_position - main.hero.global_position
					var tb: Vector3 = pp.global_position + Vector3(0, 0.9, 0) - main.hero.camera.global_position
					main.hero.cam_yaw = atan2(-to.x, -to.z)
					main.hero.cam_pitch = atan2(tb.y, Vector2(tb.x, tb.z).length())
				await get_tree().process_frame
				await get_tree().process_frame
				var h1: CharacterBody3D = main.hero
				print("[сеть-тест] ", Net.my_name, " жмёт E (друг рядом: ", h1.carry_candidate() != null, " limp=", h1.limp(), " сцена=", h1.in_scene, " grip=", h1.grip, " pool=", h1.carry_pool.size(), ")")
				main.hero.press_e()
				var tries := 0
				while main.hero.carrying == null and tries < 12:     # друг мог ещё не выйти из заставки — повторяем
					tries += 1
					await get_tree().create_timer(2.5).timeout
					if main.hero.carrying == null:
						main.hero.press_e()
				print("[сеть-тест] ", Net.my_name, " несёт: ", main.hero.carrying != null, " попыток ", tries)
				if OS.get_cmdline_user_args().has("--mpwall"):      # проверка стены: несущий лицом к ближайшей преграде
					var hc: Vector3 = main.hero.global_position + Vector3(0, 0.9, 0)
					var bd := 99.0
					var by := 0.0
					for ang in 24:
						var w: Dictionary = main.hero._wall_hit(hc, hc + Vector3(-sin(ang * 0.2618), 0, -cos(ang * 0.2618)) * 14.0)
						if not w.is_empty() and hc.distance_to(w.position) < bd:
							bd = hc.distance_to(w.position)
							by = ang * 0.2618
					print("[сеть-тест] стена в ", snappedf(bd, 0.1), " м, лицом к ней")
					var wdir := Vector3(-sin(by), 0, -cos(by))
					main.hero.global_position += wdir * maxf(0.0, bd - 1.1)    # подходим к стене на ~1 м
					main.hero.cam_yaw = by
					await get_tree().create_timer(2.0).timeout
				if OS.get_cmdline_user_args().has("--mpuphill"):    # проверка склона: несущий смотрит вверх по склону
					var hp0: Vector3 = main.hero.global_position
					var best := 0.0
					var hp1 := hp0
					for ang in 16:        # ищем рядом склон круче ~0.4 (кольцо 30–70 м)
						for rr in [30.0, 50.0, 70.0]:
							var q := hp0 + Vector3(cos(ang * 0.39) * rr, 0, sin(ang * 0.39) * rr)
							var qg: float = Vector2(main.terrain.height_at(q.x + 2.0, q.z) - main.terrain.height_at(q.x - 2.0, q.z), main.terrain.height_at(q.x, q.z + 2.0) - main.terrain.height_at(q.x, q.z - 2.0)).length() / 4.0
							if qg > best and qg < 0.7:
								best = qg
								hp1 = q
					hp1.y = main.terrain.height_at(hp1.x, hp1.z) + 1.0
					main.hero.global_position = hp1
					await get_tree().create_timer(2.0).timeout
					hp0 = main.hero.global_position
					var gx: float = main.terrain.height_at(hp0.x + 2.0, hp0.z) - main.terrain.height_at(hp0.x - 2.0, hp0.z)
					var gz: float = main.terrain.height_at(hp0.x, hp0.z + 2.0) - main.terrain.height_at(hp0.x, hp0.z - 2.0)
					main.hero.cam_yaw = atan2(-gx, -gz)
					print("[сеть-тест] склон к взгляду: ", snappedf(Vector2(gx, gz).length() / 4.0, 0.01))
				main.hero.model.rotation.y = main.hero.cam_yaw      # тело по взгляду: ракурс одинаков у обоих окон
				main.hero.cam_yaw += main.hero.dbg_cam_off
				if OS.get_cmdline_user_args().has("--mpthird"):     # вид от третьего лица, чтобы снять позу
					main.hero.set_first_person(false))
		elif a.begins_with("--mpthrow="):
			var tp := a.substr(10).split(",")
			get_tree().create_timer(tp[0].to_float()).timeout.connect(func() -> void:
				var w := 0
				while (main.hero.carrying == null or main.hero.in_scene) and w < 60:
					w += 1
					await get_tree().create_timer(1.0).timeout
				await get_tree().create_timer(4.0).timeout
				print("[сеть-тест] ", Net.my_name, " бросает друга, заряд ", tp[1] if tp.size() > 1 else "0", " наклон ", tp[2] if tp.size() > 2 else "0")
				if tp.size() > 2:
					main.hero.cam_pitch = tp[2].to_float()
					await get_tree().process_frame
				var fr: CharacterBody3D = main.hero.carrying
				print("[сеть-тест] прозрачность куклы друга на руках: ", (fr.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).transparency)
				print("[сеть-тест] друг на руках: просвет до земли ", snappedf(fr.global_position.y - main.terrain.height_at(fr.global_position.x, fr.global_position.z), 0.01), " смещение ", fr.global_position - main.hero.global_position, " yaw несущего ", main.hero.model.rotation.y, " cam ", main.hero.cam_yaw, " видим: ", fr.visible, " ", fr.model.visible, " lie_k ", fr.lie_k, " scale ", fr.model.scale)
				main.hero.throw_friend(tp[1].to_float() if tp.size() > 1 else 0.0)
				for i in 4:
					await get_tree().create_timer(1.5).timeout
					if is_instance_valid(fr):
						print("[сеть-тест] через ", 1.5 * (i + 1), " с: друг в ", snappedf(fr.global_position.distance_to(main.hero.global_position), 0.1), " м, лежит: ", fr.limp(), " оглушён: ", snappedf(fr.stun_t, 0.1), " прозрачность куклы: ", (fr.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).transparency))
		elif a.begins_with("--mpescape="):     # --mpescape=сек: несомый реально жмёт пробел (вырывается)
			get_tree().create_timer(a.substr(11).to_float()).timeout.connect(func() -> void:
				var w := 0
				while main.hero.carried_by == 0 and w < 90:
					w += 1
					await get_tree().create_timer(1.0).timeout
				await get_tree().create_timer(6.0).timeout
				for n in 3:
					for down in [true, false]:
						var pe := InputEventKey.new()
						pe.physical_keycode = KEY_SPACE
						pe.keycode = KEY_SPACE
						pe.pressed = down
						Input.parse_input_event(pe)
						await get_tree().create_timer(0.15 if down else 0.8).timeout
					print("[сеть-тест] ", Net.my_name, " пробел №", n + 1, ": несут ", main.hero.carried_by != 0, " рывков ", main.hero.struggle_n))
		elif a.begins_with("--mpfree="):       # через сек вырывается (пробел)
			get_tree().create_timer(a.substr(9).to_float()).timeout.connect(func() -> void:
				print("[сеть-тест] ", Net.my_name, " вырывается, несёт: ", main.hero.carried_by)
				if main.hero.carried_by != 0:
					var h0: CharacterBody3D = main.hero
					var cid: int = h0.carried_by
					h0.end_carried(h0.global_position + Vector3(0, 0, -1.2), Vector3(0, 2.5, 0), false)
					_on_carry_free(cid))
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

## Кто кого несёт: у куклы несущего — ссылка на тело его друга (руки тянутся к настоящему телу, не к формуле).
func _link_carry() -> void:
	for pp: CharacterBody3D in puppets.values():
		pp.carry_node = null
	var me: CharacterBody3D = main.hero
	var all: Array = puppets.values()
	all.append(me)
	for f: CharacterBody3D in all:
		if f.carried_by == 0:
			continue
		var carrier: CharacterBody3D = me if f.carried_by == Net.my_id() else puppets.get(f.carried_by)
		if carrier != null and carrier != f and carrier.carrying == null:
			carrier.carry_node = f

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
	h.collision_layer = 0         # твёрдым становится в _physics_process (_friend_solid)
	h.collision_mask = 0          # сама кукла ни во что не упирается: её двигает сеть
	for c in h.get_children():      # цилиндр по макушку (1.07 м), а не капсула 1.4: на голове стоят, а не парят и не скатываются
		if c is CollisionShape3D and c.shape is CapsuleShape3D:
			var cyl := CylinderShape3D.new()
			cyl.radius = 0.36
			cyl.height = 1.08
			c.shape = cyl
			c.position.y = 0.54
	h.global_position = main.hero.global_position + Vector3(0, 0.3, 0)
	if main.intro_on:
		h.visible = false          # зашёл во время заставки: покажется в её конце
	h.remote_hit.connect(_on_remote_hit.bind(id))
	puppets[id] = h
	main.locations.heroes.append(h)
	main.loot.heroes.append(h)
	main.chunks.heroes.append(h)
	main.hero.spring.add_excluded_object(h.get_rid())
	var tag := Label3D.new()
	tag.text = h.nick
	tag.add_to_group("nametag")     # в густом тумане дальше 8 м гаснет (fog_fx.gd)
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
	if main.hero.carrying == h:
		main.hero.carrying = null
	if main.hero.carried_by == id:         # несший вышел — опускаемся на месте
		main.hero.end_carried(main.hero.global_position, Vector3.ZERO, false)
	main.hero.spring.remove_excluded_object(h.get_rid())
	print("[сеть] игрок вышел: ", h.nick)
	main._toast("%s вышел из игры" % h.nick)
	h.queue_free()

func _on_lost(msg: String) -> void:
	if _left:
		return
	_left = true
	main.trip.host_lost()
	print("[сеть] хост пропал, возвращаемся в меню: ", msg)
	Net.notice = msg
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/menu.tscn")

# ---------- кадр ----------
func _physics_process(delta: float) -> void:
	_link_carry()
	var hero: CharacterBody3D = main.hero
	_friend_solid(hero)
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
		if main.intro_on and not main.intro_pose.is_empty():
			s = main.intro_pose.duplicate()     # своя заставка: друзья видят, что стоим на месте
		if hero.dead and not hero.downed and _corpse.is_finite():
			s[0] = _corpse
			s[1] = Vector3.ZERO
			s[5] = true
		s.append(id_of(hero.helping) if hero.helping != null else 0)
		s.append(1)
		s.append(hero.carried_by)
		s.append(1 if hero.carrying != null else 0)
		s.append(hero.struggle_t)
		s.append(hero.struggle_n)
		Net.send_state(s)
	if Net.is_host:
		_env_t += delta
		if _env_t >= 1.0:
			_env_t = 0.0
			if not main.intro_on:        # во время заставки время суток у хоста «театральное»
				Net.send_event("env", [main.atmo.day, main.atmo.hour, main.atmo.weather, main.atmo.fog_prog])
	if _dbg:
		_dbg_t += delta
		if _dbg_t >= 2.0:
			_dbg_t = 0.0
			_debug()
	_braz_t += delta
	if _braz_t >= 0.1:
		_braz_t = 0.0
		_brazier_watch()

## Друзья — твёрдые: свой герой в них упирается (слой Hero.FRIEND_LAYER).
## Не твёрдые, когда стоят у меня на голове, лежат, несут/несут нас, в сценке, на лестнице или ещё не видны.
func _friend_solid(hero: CharacterBody3D) -> void:
	for id: int in puppets:
		var p: CharacterBody3D = puppets[id]
		var solid: bool = p.visible and p.net_seen and not p.in_scene and not p.limp() \
			and p.carried_by == 0 and hero.carried_by != id \
			and hero.carrying != p and p.ladder.is_empty() \
			and p.global_position.y < hero.global_position.y + 0.6   # стоит у меня на голове — меня не толкает (иначе вдавит под землю)
		p.collision_layer = Hero.FRIEND_LAYER if solid else 0

func _on_state(from: int, s: Array) -> void:
	var h: CharacterBody3D = puppets.get(from)
	if h == null or s.size() < 24 or int(s[23]) != 1:
		return
	h.net_apply(s)
	h.net_help = int(s[22])
	h.carried_by = int(s[24]) if s.size() > 24 else 0
	h.net_carry = s.size() > 25 and int(s[25]) == 1
	h.struggle_t = float(s[26]) if s.size() > 26 else 0.0
	var sn := int(s[27]) if s.size() > 27 else 0
	if sn > h.struggle_n:
		h.struggle_hit = Hero.STRUGGLE_HIT_S
	h.struggle_n = sn

# ---------- события ----------
func _on_event(from: int, kind: String, d: Variant) -> void:
	match kind:
		"env":
			if from == 1 and not Net.is_host and not main.intro_on:
				var a: Array = d
				var atmo: Node3D = main.atmo
				var new_day: bool = int(a[0]) != atmo.day
				atmo.day = a[0]
				if new_day or absf(atmo.hour - float(a[1])) > 0.05:
					atmo.hour = a[1]
				if atmo.weather != int(a[2]):
					atmo.set_weather(int(a[2]))
				if a.size() > 3 and absf(atmo.fog_prog - float(a[3])) > 0.1:
					atmo.fog_prog = float(a[3])      # вошёл во время тумана — получает его сразу
		"hit":
			var a: Array = d
			main.hero.take_hit(a[1], a[0])
		"stun":
			main.hero.stun(d)
		"knock":
			var a: Array = d
			var st := floorf(float(a[1]) / 100.0)
			main.hero.knock(a[0], float(a[1]) - st * 100.0, st)
		"emote":
			_on_emote(from, d)
		"toast":
			main._toast(str(d))
		"carry_req":
			_carry_req(from)
		"carry_ok":
			main.hero.carry_accepted(puppets.get(from))
		"carry_drop":
			_carry_dropped(from, d)
		"carry_free":
			if main.hero.carrying == puppets.get(from):
				main.hero.carrying = null
		"braz":
			_apply_brazier(d)
		"trip_death":
			main.trip.net_death(from, d)
		"trip_sum":
			main.trip.net_sum(from, d)
		"trip_go":
			if from == 1 and main.wiped:
				main.trip_go = true
		"newseed":
			if from == 1:
				Net.world_seed = int(d)
				main.Prep.start(get_tree(), int(d))

## Жест друга: принимаем только известные id, только от самого игрока (from — настоящий отправитель), не чаще ~3 в секунду.
var _emote_at := {}            # id пира → когда пришёл последний жест
var emote_ok := 0              # сколько жестов принято (для проверки --emotenet)
func _on_emote(from: int, d: Variant) -> void:
	var p: CharacterBody3D = puppets.get(from)
	if p == null or not (d is Array) or (d as Array).size() != 2:
		return
	var id: Variant = d[0]
	if not (id is String):
		return
	if id == "":
		p.stop_emote(true)
		return
	if not Emote.valid(id) or not (d[1] is int):
		return
	var now := Time.get_ticks_msec() * 0.001
	if now - float(_emote_at.get(from, -10.0)) < 0.3:
		return
	_emote_at[from] = now
	emote_ok += 1
	p.start_emote(id, true)

func _on_my_emote(id: String) -> void:
	Net.send_event("emote", [id, 0])

func _on_remote_hit(kind: String, v: Vector3, a: float, id: int) -> void:
	match kind:
		"hit":
			Net.send_event("hit", [v, a], id)
		"stun":
			Net.send_event("stun", v, id)
		"knock":
			Net.send_event("knock", [v, a], id)

## Свой удар по оленю-кукле (зовёт main.gd): хост решает, что с ним.
func strike_mob(d: Node3D, dir: Vector3) -> void:
	mobs.strike_mob(d, dir)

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

# ---------- друг на руках (hero.gd, раздел «друг на руках») ----------
# Тело каждого ведёт его хозяин: несущий шлёт запрос другу, друг (если может) садится к нему на руки
# и сам идёт за ним, всем остальным это видно по его позе (поле carried_by в состоянии).

func _on_carry_ask(f: CharacterBody3D) -> void:
	var id := id_of(f)
	if id != 0:
		Net.send_event("carry_req", 0, id)

## Меня просят взять на руки: соглашаюсь, если ничем не занят.
func _carry_req(from: int) -> void:
	var me: CharacterBody3D = main.hero
	var who: CharacterBody3D = puppets.get(from)
	if who == null or me.carried_by != 0 or me.carrying != null or me.in_scene or me.flying or main.sleeping or main.crossing \
			or me.grip != me.G_NONE or not me.ladder.is_empty() or (me.dead and not me.downed) or not me._controls:   # пауза (ui_paused) не мешает: по сети друга в меню можно нести
		return
	if who.global_position.distance_to(me.global_position) > me.CARRY_R + 1.5:
		return
	me.begin_carried(from, who)
	Net.send_event("carry_ok", 0, from)

## Несущий опустил или бросил друга (pos, vel).
func _on_carry_let(f: CharacterBody3D, pos: Vector3, vel: Vector3) -> void:
	var id := id_of(f)
	if id != 0:
		Net.send_event("carry_drop", [pos, vel], id)

func _carry_dropped(from: int, d: Variant) -> void:
	var me: CharacterBody3D = main.hero
	if me.carried_by != from:
		return
	var a: Array = d
	var vel: Vector3 = a[1]
	me.end_carried(a[0], vel, vel.length() > 0.5)

func _on_carry_free(carrier_id: int) -> void:
	if carrier_id != 0:
		Net.send_event("carry_free", 0, carrier_id)
