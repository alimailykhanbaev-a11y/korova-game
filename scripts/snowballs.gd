extends Node3D
## Снежки (решение пользователя 20.12.2026).
## Лепить: смотришь на снег под ногами (близко) и держишь «Слепить снежок» (C) ~2 с — ладонь мнёт снег, ком растёт.
## Без снега не лепится (против спама). В руке один снежок; «Бросить» (Q) — летит дугой туда, куда смотришь.
## Попал в друга: у него удар (тряска, лёгкий толчок, «плюх») и кусок снега на экране (scripts/snow_screen.gd):
## каждое попадание — новая часть экрана, 3 попадания — не видно ничего; кусок тает сам ~2 с.
## По сети: бросок видят все (sb_throw), попадание решает бросивший (sb_hit), эффект — у того, в кого попали.
## Лепку видно всем: герой держит «snowball» (hold_item едет в state), размер кома — по sb_mk.

const Keys := preload("res://scripts/keys.gd")
const SnowScreen := preload("res://scripts/snow_screen.gd")

const MAKE_S := 2.0            # сколько лепить
const REACH := 2.4             # снег не дальше стольких метров от ног
const SPEED := 23.0            # скорость броска (дуга: падает туда, куда прицел)
const RANGE := 38.0            # дальше прицел не ищет — летит в эту точку в воздухе
const G := Vector3(0, -11.0, 0)
const R := 0.075               # радиус снежка
const BODY_R := 0.42           # попадание: ближе этого к оси тела
const LIFE := 4.0
const SND_HIT := preload("res://assets/sounds/snowball_hit.ogg")      # «плюх» (CC0, Freesound #378059)
const SND_PACK := [preload("res://assets/sounds/step_snow1.ogg"), preload("res://assets/sounds/step_snow2.ogg"),
	preload("res://assets/sounds/step_snow3.ogg"), preload("res://assets/sounds/step_snow4.ogg")]

var main: Node3D
var hero: CharacterBody3D
var screen: Control            # куски снега на экране (свой герой)
var make_t := -1.0             # лепит: секунды (−1 — нет)
var has_ball := false
var can_here := false          # смотрит на снег рядом (для подсказки)
var _pack_snd := 0.0
var _flying: Array = []        # [{pos, vel, by, t, node, real}]
var _hand := {}                # герой → снежок в ладони
var _remote_make := {}         # чужой герой → [начал (сек), готов]
var _mesh: SphereMesh
var _mat: StandardMaterial3D
var _puff_mat: StandardMaterial3D
var _crumbs: CPUParticles3D
var test_make := false         # [тест] «держит C»
var last_hit: Node             # [тест] в кого попал последний снежок

func setup(m: Node3D) -> void:
	main = m
	hero = m.hero
	process_physics_priority = 100      # после героя: ладонь уже на месте
	_mesh = SphereMesh.new()
	_mesh.radius = R
	_mesh.height = R * 2.0
	_mesh.radial_segments = 14
	_mesh.rings = 8
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = Color(0.94, 0.97, 1.0)
	_mat.roughness = 0.95
	_mat.rim_enabled = true
	_mat.rim = 0.35
	_mesh.material = _mat
	_puff_mat = StandardMaterial3D.new()
	_puff_mat.albedo_color = Color(0.95, 0.97, 1.0)
	_puff_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_puff_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_puff_mat.vertex_color_use_as_albedo = true
	_crumbs = _make_puff(14, 0.5)
	_crumbs.one_shot = false
	_crumbs.emitting = false
	_crumbs.initial_velocity_max = 0.6
	_crumbs.gravity = Vector3(0, -6.0, 0)
	add_child(_crumbs)
	var layer := CanvasLayer.new()
	layer.layer = 4
	add_child(layer)
	screen = SnowScreen.new()
	layer.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if Net.active:
		Net.event_in.connect(_on_event)

# ---------- лепка ----------
func _can_make() -> bool:
	var h := hero
	if h == null or not h.controls_enabled or h.ui_paused or h.limp() or h.dead or h.in_scene or h.flying:
		return false
	if h.carrying != null or h.carried_by != 0 or h.grip != h.G_NONE or h.trap_id >= 0 or not h.ladder.is_empty() or h.eat_t > 0.0:
		return false
	if main.survival == null or main.survival.held_id() == "brazier" or main.sleeping:
		return false
	if main.photo != null and main.photo.active():
		return false
	return true

## Под прицелом снег рядом с ногами.
func _snow_ahead() -> bool:
	var cam: Transform3D = hero.camera.global_transform
	var cd := -cam.basis.z
	var from: Vector3 = cam.origin + cd * hero.spring.get_hit_length()
	var hit: Dictionary = hero._ray_ground(from, from + cd * (REACH + 2.0))
	if hit.is_empty() or not hit.collider.has_meta("ground") or hit.normal.y < 0.6:
		return false
	var p: Vector3 = hit.position
	if p.distance_to(hero.global_position) > REACH:
		return false
	var tr: Node = main.terrain
	if tr == null:
		return true
	if tr.has_method("in_cave") and tr.in_cave(p.x, p.z):
		return false
	return tr.snow_at(p.x, p.z, p.y) > 0.5

func _physics_process(delta: float) -> void:
	if hero == null:
		return
	var ok := _can_make()
	can_here = ok and not has_ball and _snow_ahead()
	var want := ok and not has_ball and (Keys.held("snow") or test_make)
	if want and (make_t >= 0.0 or can_here):
		if make_t < 0.0:
			make_t = 0.0
			_send("sb_mk", [Net.my_id() if Net.active else 0, 1])
		make_t += delta
		_pack_snd -= delta
		if _pack_snd <= 0.0:
			_pack_snd = 0.42
			_play(SND_PACK.pick_random(), hero.global_position + Vector3(0, 1.0, 0), -20.0, randf_range(1.25, 1.45))
		if make_t >= MAKE_S:
			make_t = -1.0
			has_ball = true
			_play(SND_PACK.pick_random(), hero.global_position + Vector3(0, 1.0, 0), -16.0, 1.6)
			_send("sb_mk", [Net.my_id() if Net.active else 0, 2])
	elif make_t >= 0.0:
		make_t = -1.0                  # отпустил или отвернулся — снег рассыпался
		_send("sb_mk", [Net.my_id() if Net.active else 0, 0])
	if not ok and has_ball and (hero.limp() or hero.dead or hero.grip != hero.G_NONE or hero.carried_by != 0):
		has_ball = false               # упал, повис на ледорубах — снежок выронил
		_send("sb_mk", [Net.my_id() if Net.active else 0, 0])
	hero.snow_make = make_t / MAKE_S if make_t >= 0.0 else -1.0
	screen.make_k = hero.snow_make
	_hands(delta)
	_fly(delta)

## Свой герой держит снежок (main.gd подставляет его в hold_item).
func busy() -> bool:
	return has_ball or make_t >= 0.0

## Снежок в ладони у всех, у кого hold_item == "snowball".
func _hands(delta: float) -> void:
	var tm := Time.get_ticks_msec() * 0.001
	var crumbs_at := Vector3.INF
	for h: CharacterBody3D in main.people():
		if not is_instance_valid(h):
			continue
		var mi: MeshInstance3D = _hand.get(h)
		var show: bool = h.hold_item == "snowball" and h.holding and not h.dead and h.hands.size() > 1
		if not show:
			if mi != null:
				mi.visible = false
			continue
		if mi == null:
			mi = MeshInstance3D.new()
			mi.mesh = _mesh
			mi.top_level = true
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			_hand[h] = mi
		mi.visible = true
		var k := 1.0          # насколько слеплен
		if h == hero:
			k = hero.snow_make if make_t >= 0.0 else 1.0
		elif _remote_make.has(h):
			var q: Array = _remote_make[h]
			k = 1.0 if q[1] else clampf((tm - float(q[0])) / MAKE_S, 0.0, 1.0)
		var hx: Transform3D = h.hands[1].global_transform
		var n := hx.basis.z.normalized()
		var sc := lerpf(0.4, 1.0, k)
		var sq := 0.0
		if k < 1.0:
			sq = absf(sin(tm * 9.0)) * 0.18          # мнёт: ком сплющивается в такт ладони
			crumbs_at = hx * h.PALM + n * R if h == hero or crumbs_at == Vector3.INF else crumbs_at
		var b := Basis(Vector3.UP, tm * 0.3 if k >= 1.0 else 0.0)
		b = b.scaled(Vector3(sc * (1.0 + sq * 0.5), sc * (1.0 - sq), sc * (1.0 + sq * 0.5)))
		mi.global_transform = Transform3D(b, hx * h.PALM + n * (R * sc * (1.0 - sq) + 0.01))
	_crumbs.emitting = crumbs_at != Vector3.INF
	if crumbs_at != Vector3.INF:
		_crumbs.global_position = crumbs_at
	for h in _hand.keys():
		if not is_instance_valid(h):
			(_hand[h] as Node).queue_free()
			_hand.erase(h)

# ---------- бросок ----------
func _unhandled_input(e: InputEvent) -> void:
	if has_ball and Keys.hit(e, "throw") and _can_make() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		get_viewport().set_input_as_handled()
		throw()

## Бросить снежок туда, куда смотришь (дугой).
func throw() -> void:
	if not has_ball:
		return
	has_ball = false
	var cam: Transform3D = hero.camera.global_transform
	var aim: Dictionary = hero.look_at_point(RANGE)
	var from: Vector3 = hero.toss_from()
	var way: Vector3 = aim.pos - from
	if way.dot(-cam.basis.z) < 0.5:
		way = -cam.basis.z * 6.0          # прицел за спиной (вид сбоку) — просто вперёд
	var T := clampf(way.length() / SPEED, 0.06, 1.8)
	var vel := way / T - G * T * 0.5
	hero.toss_swing("snowball")
	_play(SND_PACK.pick_random(), from, -22.0, 1.9)
	_spawn(from, vel, hero, true)
	_send("sb_throw", [Net.my_id() if Net.active else 0, from, vel])

func _spawn(from: Vector3, vel: Vector3, by: CharacterBody3D, real: bool) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh
	mi.top_level = true
	add_child(mi)
	mi.global_position = from
	_flying.append({"pos": from, "vel": vel, "by": by, "t": 0.0, "node": mi, "real": real})

func _fly(d: float) -> void:
	for i in range(_flying.size() - 1, -1, -1):
		var b: Dictionary = _flying[i]
		b.t += d
		var p: Vector3 = b.pos
		var to: Vector3 = p + b.vel * d + G * d * d * 0.5
		b.vel += G * d
		var done := false
		# в игрока (не в себя)
		for h: CharacterBody3D in main.people():
			if h == b.by or not is_instance_valid(h) or (h.dead and not h.downed):
				continue
			var a: Vector3 = h.global_position + Vector3(0, 0.25, 0)
			var c: Vector3 = h.global_position + Vector3(0, 1.55, 0)
			var hit := _seg_seg(p, to, a, c)
			if hit[0] < BODY_R + R:
				if b.real:
					var dir: Vector3 = (b.vel as Vector3).normalized()
					_send("sb_hit", [_id(h), hit[1], dir])
					_on_hit(h, hit[1], dir)
				done = true
				break
		if not done:
			var g: Dictionary = hero._ray_ground(p, to + (to - p).normalized() * R)
			if not g.is_empty():
				_puff(g.position, 10, 0.8)
				_play(SND_PACK.pick_random(), g.position, -22.0, 1.5)
				done = true
		if done or b.t > LIFE:
			(b.node as Node).queue_free()
			_flying.remove_at(i)
			continue
		b.pos = to
		(b.node as Node3D).global_position = to

## Ближайшие точки двух отрезков: [расстояние, точка на первом].
static func _seg_seg(p1: Vector3, q1: Vector3, p2: Vector3, q2: Vector3) -> Array:
	var best := [INF, p1]
	for k in 7:
		var x: Vector3 = p1.lerp(q1, k / 6.0)
		var ab := q2 - p2
		var t := clampf((x - p2).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var dd := x.distance_to(p2 + ab * t)
		if dd < best[0]:
			best = [dd, x]
	return best

## Попадание (у всех): «плюх», облачко снега. У того, в кого попали, — удар и снег на экране.
func _on_hit(h: CharacterBody3D, at: Vector3, dir: Vector3) -> void:
	last_hit = h
	_puff(at, 22, 1.6)
	_play(SND_HIT, at, -4.0, randf_range(0.9, 1.1))
	if h != hero:
		return
	hit_me(dir)

## Попали в своего героя.
func hit_me(dir: Vector3) -> void:
	screen.splat()
	hero.hit_shake = maxf(hero.hit_shake, 0.75)
	var flat := Vector3(dir.x, 0, dir.z).normalized()
	# лёгкий толчок, только если стоит на земле (на ледорубах, лестнице, в капкане — не сбивает)
	if hero.grip == hero.G_NONE and hero.ladder.is_empty() and hero.trap_id < 0 and hero.carried_by == 0 and not hero.limp() and hero.is_on_floor():
		hero.knock(flat * 2.6 + Vector3.UP * 1.2, 0.16)

# ---------- сеть ----------
func _id(h: Node) -> int:
	return main.netgame.id_of(h) if main.netgame != null else -1

func _send(kind: String, d: Array) -> void:
	if Net.active:
		Net.send_event(kind, d)

func _on_event(from: int, kind: String, d: Variant) -> void:
	if not kind.begins_with("sb_") or main.netgame == null:
		return
	var a: Array = d
	match kind:
		"sb_mk":
			var h: CharacterBody3D = main.netgame.hero_of(from)
			if h == null or h == hero:
				return
			if int(a[1]) == 1:
				_remote_make[h] = [Time.get_ticks_msec() * 0.001, false]
			elif int(a[1]) == 2:
				_remote_make[h] = [0.0, true]
			else:
				_remote_make.erase(h)
		"sb_throw":
			var h2: CharacterBody3D = main.netgame.hero_of(from)
			if h2 == null or h2 == hero:
				return
			_remote_make.erase(h2)
			h2.toss_swing("snowball")
			_spawn(a[1], a[2], h2, false)
		"sb_hit":
			var v: CharacterBody3D = main.netgame.hero_of(int(a[0]))
			if v == null:
				return
			_on_hit(v, a[1], a[2])

# ---------- эффекты ----------
func _make_puff(n: int, spd: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var m := SphereMesh.new()
	m.radius = 0.025
	m.height = 0.05
	m.radial_segments = 6
	m.rings = 3
	m.material = _puff_mat
	p.mesh = m
	p.amount = n
	p.lifetime = 0.7
	p.explosiveness = 0.95
	p.one_shot = true
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = spd * 0.4
	p.initial_velocity_max = spd
	p.gravity = Vector3(0, -7.0, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.6
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.95))
	g.set_color(1, Color(1, 1, 1, 0.0))
	p.color_ramp = g
	return p

func _puff(at: Vector3, n: int, spd: float) -> void:
	var p := _make_puff(n, spd)
	add_child(p)
	p.global_position = at
	p.emitting = true
	get_tree().create_timer(1.2).timeout.connect(p.queue_free)

func _play(st: AudioStream, at: Vector3, db: float, pitch: float) -> void:
	var a := AudioStreamPlayer3D.new()
	a.stream = st
	a.volume_db = db
	a.pitch_scale = pitch
	a.max_distance = 40.0
	add_child(a)
	a.global_position = at
	a.play()
	a.finished.connect(a.queue_free)
