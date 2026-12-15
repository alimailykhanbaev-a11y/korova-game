extends Node3D
## Пингвины на ледяных склонах Царства льда. Хост считает всех (данные: склон, расстояние s вдоль, смещение u поперёк, скорость v, курс hd),
## клиенты получают пакет mob_peng (10 раз/с, только те, что в 400 м от кого-то из игроков) и подгоняют позицию.
## Модели (penguin.gd) строятся только вблизи (< 130 м), ноги и ласты двигаются только < 80 м, брызги < 40 м.
## Цикл: появился наверху → ковыляет → лёг → скользит (до 10 м/с) → встал, отряхнулся → исчез → через 3–10 с снова наверху.
## Удар (хост): скользящий пингвин врезается в героя → hero.knock(вниз по склону + вверх), без урона; событие mob_pengh всем.
## Допущения: звёздочек нет (stun_stars привязаны к оглушению), «кряк» синтезирован в коде.

const Penguin := preload("res://scripts/penguin.gd")
enum {HIDDEN, WALK, LIE, SLIDE, STAND, TUMBLE}
const LIE_T := 0.7
const STAND_T := 1.4
const TUMBLE_T := 1.5
const WALK_V := 0.3
const FAR_HIDE := 35.0
const SHOW_R := 130.0
const ANIM_R := 80.0
const SEND_R := 400.0
const HIT_CD := 2.0
const KNOCK_UP := 3.5
const SND_SCRAPE := preload("res://assets/sounds/ice_scrape.ogg")
const SND_FLOP := preload("res://assets/sounds/step_snow1.ogg")
const UP := Vector3.UP

class Pg:
	var id := 0
	var slide := 0
	var state := HIDDEN
	var t := 0.0
	var s := 0.0
	var u := 0.0
	var v := 0.0
	var hd := 0.0                   # курс: угол от «вниз по склону» к +u
	var wait := 0.0
	var tgt := Vector2.ZERO
	var walk_for := 4.0
	var vmax := 9.0
	var u_goal := 0.0
	var turn := 0.0
	var ph := 0.0
	var pos := Vector3.ZERO
	var node: Node3D
	var P := {}
	var hit_cd := {}
	var net_s := 0.0
	var net_u := 0.0
	var net_age := 0.0
	var seen := 0.0
	var frozen := false
	var flopped := false
	var leaving := false
	var stop := 0.0
	var rng := RandomNumberGenerator.new()

var kingdom: Node3D
var main: Node3D
var pgs: Array[Pg] = []
var info := []                      # по склонам: {"tdn","side","n","len","hw"}
var is_host := true
var _send_t := 0.0
var _pos_t := 0.0
var _scrape: AudioStreamPlayer3D
var _quack: AudioStreamWAV
var _t := 0.0

func setup(m: Node3D, kg: Node3D) -> void:
	main = m
	kingdom = kg
	is_host = (not Net.active) or Net.is_host
	var slides: Array = kg.slides
	for i in slides.size():
		var S: Dictionary = slides[i]
		var tdn: Vector3 = S.dir
		var side := Vector3(-tdn.z, 0, tdn.x).normalized()
		var n := side.cross(tdn)
		if n.y < 0.0:
			n = -n
		info.append({"tdn": tdn, "side": side, "n": n.normalized(), "len": float(S.len), "hw": float(S.hw)})
		var r := RandomNumberGenerator.new()
		r.seed = 7919 * (i + 3) + 13
		var cnt := r.randi_range(1, 3)
		for k in cnt:
			var p := Pg.new()
			p.id = pgs.size()
			p.slide = i
			p.rng.seed = r.randi()
			p.vmax = r.randf_range(8.0, 10.0)
			p.wait = r.randf_range(0.5, 10.0)
			if is_host and r.randf() < 0.4:                 # часть уже едет
				p.state = SLIDE
				p.s = r.randf_range(10.0, info[i].len - 40.0)
				p.u = r.randf_range(-0.5, 0.5) * info[i].hw
				p.v = r.randf_range(3.0, p.vmax)
			pgs.append(p)
	if Net.active:
		Net.event_in.connect(_on_event)
	print("[пингвины] ", pgs.size(), " на ", slides.size(), " склонах, хост=", is_host)

# ---------- мир ----------
func world_pos(p: Pg) -> Vector3:
	var I: Dictionary = info[p.slide]
	return kingdom.slide_point(p.slide, p.s / I.len, clampf(p.u / I.hw, -1.0, 1.0))

func heading(p: Pg) -> Vector3:
	var I: Dictionary = info[p.slide]
	return (I.tdn * cos(p.hd) + I.side * sin(p.hd)).normalized()

func _heroes() -> Array:
	var a: Array = [main.hero]
	if main.netgame != null and is_host:
		for h in main.netgame.puppets.values():
			a.append(h)
	return a

# ---------- хост: логика ----------
func _new_target(p: Pg) -> void:
	var I: Dictionary = info[p.slide]
	p.tgt = Vector2(clampf(p.s + p.rng.randf_range(-2.0, 4.0), 1.5, 14.0), p.rng.randf_range(-0.55, 0.55) * I.hw)

func _far(p: Pg, heroes: Array) -> bool:
	var q := world_pos(p)
	for h: Node3D in heroes:
		if h != null and is_instance_valid(h) and Vector2(h.global_position.x - q.x, h.global_position.z - q.z).length() < FAR_HIDE:
			return false
	return true

func _step(p: Pg, dt: float, heroes: Array) -> void:
	var I: Dictionary = info[p.slide]
	if p.stop > 0.0:
		p.stop -= dt
		return
	p.t += dt
	match p.state:
		HIDDEN:
			p.wait -= dt
			if p.wait <= 0.0:
				p.s = 3.0
				p.u = 0.0
				if not _far(p, heroes):
					p.wait = 1.0
					return
				p.leaving = false
				p.state = WALK
				p.t = 0.0
				p.s = p.rng.randf_range(2.0, 6.0)
				p.u = p.rng.randf_range(-0.5, 0.5) * I.hw
				p.v = WALK_V
				p.hd = p.rng.randf_range(-1.5, 1.5)
				p.walk_for = p.rng.randf_range(3.0, 7.0)
				_new_target(p)
		WALK:
			var want := atan2(p.tgt.y - p.u, p.tgt.x - p.s)
			p.hd = _turn_to(p.hd, want, 2.0 * dt)
			if Vector2(p.s - p.tgt.x, p.u - p.tgt.y).length() < 0.4 and not p.leaving:
				_new_target(p)
			_move(p, dt)
			if p.leaving:
				if p.t > p.walk_for and (_far(p, heroes) or p.t > 10.0):
					p.state = HIDDEN
					p.wait = p.rng.randf_range(3.0, 10.0)
			elif p.t > p.walk_for:
				p.state = LIE
				p.t = 0.0
				p.v = 0.0
				p.flopped = false
		LIE:
			p.hd = _turn_to(p.hd, 0.0, 7.0 * dt)
			if p.t >= LIE_T:
				p.state = SLIDE
				p.t = 0.0
				p.v = 1.0
				p.u_goal = p.u
		SLIDE, TUMBLE:
			_ride(p, dt)
			if p.state == TUMBLE and p.t >= TUMBLE_T:
				p.state = SLIDE
				p.t = 0.0
		STAND:
			if p.t >= STAND_T:
				p.state = WALK                     # уходит вперевалку к краю, прячется, когда игроков рядом нет
				p.t = 0.0
				p.v = WALK_V
				p.leaving = true
				p.walk_for = p.rng.randf_range(2.0, 3.0)
				var side := 1.0 if p.u >= 0.0 else -1.0
				p.tgt = Vector2(p.s, side * I.hw * 0.76)

func _turn_to(a: float, b: float, d: float) -> float:
	return a + clampf(wrapf(b - a, -PI, PI), -d, d)

func _move(p: Pg, dt: float) -> void:
	var I: Dictionary = info[p.slide]
	p.s = clampf(p.s + cos(p.hd) * p.v * dt, 0.0, I.len - 0.5)
	p.u = clampf(p.u + sin(p.hd) * p.v * dt, -I.hw * 0.78, I.hw * 0.78)

func _ride(p: Pg, dt: float) -> void:
	var I: Dictionary = info[p.slide]
	var cap: float = p.vmax * (0.6 if p.state == TUMBLE else 1.0)
	if p.s > I.len - 18.0:
		p.v = maxf(p.v - 4.0 * dt, 0.0)
	else:
		p.v = move_toward(p.v, cap, 2.6 * dt)
	# подруливает к «своей» линии, иногда меняет её; от краёв отворачивает
	if p.rng.randf() < dt * 0.25:
		p.u_goal = p.rng.randf_range(-0.55, 0.55) * I.hw
	var want := clampf((p.u_goal - p.u) * 0.08, -0.45, 0.45)
	var old := p.hd
	p.hd = _turn_to(p.hd, want, (1.5 if p.state == TUMBLE else 0.6) * dt)
	p.turn = (p.hd - old) / maxf(dt, 0.001)
	_move(p, dt)
	if p.s > I.len - 18.0 and p.v < 1.0 or p.s >= I.len - 0.6:
		p.state = STAND
		p.t = 0.0
		p.v = 0.0
		p.hd = 0.0

func _process(dt: float) -> void:
	if kingdom == null or not is_instance_valid(kingdom) or pgs.is_empty():
		return
	_t += dt
	dt = minf(dt, 0.1)
	var hero: Node3D = main.hero
	var hp := hero.global_position
	_pos_t -= dt
	var tick := _pos_t <= 0.0
	if tick:
		_pos_t = 0.1
	var heroes: Array = _heroes() if is_host else []
	for p in pgs:
		if is_host:
			if not p.frozen:
				_step(p, dt, heroes)
		else:
			_client_step(p, dt)
		if p.state == HIDDEN:
			_drop(p)
			continue
		var d := Vector2(p.pos.x - hp.x, p.pos.z - hp.z).length()
		if not p.frozen and (tick or p.node != null or (p.state == SLIDE and d < 60.0)):
			p.pos = world_pos(p)
			d = Vector2(p.pos.x - hp.x, p.pos.z - hp.z).length()
		if is_host and p.state == SLIDE and not p.frozen:
			_hit_check(p, heroes)
		if d < SHOW_R:
			if p.node == null:
				p.node = Penguin.build()
				p.P = p.node.get_meta("p")
				add_child(p.node)
			_pose(p, dt, d < ANIM_R, d)
		else:
			_drop(p)
	if tick and is_host and Net.active and Net.order.size() > 1:
		_send_t += 0.1
		_send()
	_sound(hp)

func _drop(p: Pg) -> void:
	if p.node != null:
		p.node.queue_free()
		p.node = null
		p.P = {}

# ---------- удар ----------
func _hit_check(p: Pg, heroes: Array) -> void:
	for h: Node3D in heroes:
		if h == null or not is_instance_valid(h) or h.get("dead") == true or h.get("in_scene") == true:
			continue
		var hid := h.get_instance_id()
		if float(h.get_meta("peng_cd", 0.0)) > _t:
			continue
		var dh := Vector2(h.global_position.x - p.pos.x, h.global_position.z - p.pos.z).length()
		if dh > 1.0 or absf(h.global_position.y + 0.5 - p.pos.y) > 1.4:
			continue
		var dir := heading(p)
		var hv := Vector3.ZERO
		if h is CharacterBody3D:
			hv = (h as CharacterBody3D).velocity
		var rel := (dir * p.v - Vector3(hv.x, 0, hv.z)).dot(dir)
		if rel < 4.0:
			continue
		h.set_meta("peng_cd", _t + HIT_CD)
		var I: Dictionary = info[p.slide]
		var hd3 := Vector3(dir.x, 0, dir.z).normalized()
		var kv: Vector3 = hd3 * minf(p.v * 0.8 + 2.0, 10.0) + UP * 5.0 + I.n * 0.5
		var vhit := p.v
		var away := -signf((h.global_position - p.pos).dot(I.side))
		h.knock(kv, 0.9)
		_hit_fx(p, away)
		if Net.active:
			Net.send_event("mob_pengh", p.id)
		print("пингвин #", p.id, " сбил героя: v=", snappedf(vhit, 0.1), " kv=", kv.snapped(Vector3.ONE * 0.1))
		return

func _every() -> Array:
	var a: Array = [main.hero]
	if main.netgame != null:
		a.append_array(main.netgame.puppets.values())
	return a

func _hit_fx(p: Pg, away := 1.0) -> void:
	p.stop = 0.06
	for h: Node3D in _every():
		if is_instance_valid(h) and h.global_position.distance_to(p.pos) < 2.5:
			h.knock_vis = 1.0
	var I: Dictionary = info[p.slide]
	p.u_goal = clampf(p.u + (away if away != 0.0 else 1.0) * 2.0, -I.hw * 0.7, I.hw * 0.7)
	p.state = TUMBLE
	p.t = 0.0
	p.v = p.v * 0.6
	_play3d(_quack_sound(), p.pos, 4.0, 1.0 + p.rng.randf_range(-0.1, 0.15))

# ---------- сеть ----------
func _send() -> void:
	var pts: Array[Vector3] = []
	for h: Node3D in _heroes():
		pts.append(h.global_position)
	var a := PackedFloat32Array()
	for p in pgs:
		if p.state == HIDDEN:
			continue
		var near := false
		for q in pts:
			if Vector2(q.x - p.pos.x, q.z - p.pos.z).length() < SEND_R:
				near = true
				break
		if near:
			a.append_array(PackedFloat32Array([p.id, p.state, p.t, p.s, p.u, p.v, p.hd]))
	Net.send_fast("mob_peng", a)

func _on_event(_from: int, kind: String, d: Variant) -> void:
	match kind:
		"mob_peng":
			if not is_host:
				_apply(d)
		"mob_pengh":
			if not is_host:
				var id := int(d)
				if id >= 0 and id < pgs.size():
					var p: Pg = pgs[id]
					_hit_fx(p)

func _apply(a: PackedFloat32Array) -> void:
	var live := {}
	for k in range(0, a.size() - 6, 7):
		var id := int(a[k])
		if id < 0 or id >= pgs.size():
			continue
		var p: Pg = pgs[id]
		live[id] = true
		var st := int(a[k + 1])
		var fresh := p.state == HIDDEN
		if st != p.state:
			p.state = st
			p.t = a[k + 2]
			p.flopped = false
		p.v = a[k + 5]
		p.hd = a[k + 6]
		p.net_s = a[k + 3]
		p.net_u = a[k + 4]
		p.net_age = 0.0
		p.seen = 0.0
		if fresh or absf(p.s - p.net_s) > 6.0:
			p.s = p.net_s
			p.u = p.net_u
	for p in pgs:                                           # не пришли — их больше нет рядом
		if not live.has(p.id) and p.state != HIDDEN and p.seen > 0.5:
			p.state = HIDDEN

func _client_step(p: Pg, dt: float) -> void:
	if p.state == HIDDEN:
		return
	if p.stop > 0.0:
		p.stop -= dt
		return
	p.t += dt
	p.seen += dt
	p.net_age += dt
	var I: Dictionary = info[p.slide]
	var ts: float = p.net_s + cos(p.hd) * p.v * p.net_age
	var tu: float = p.net_u + sin(p.hd) * p.v * p.net_age
	var k := 1.0 - exp(-10.0 * dt)
	p.s = clampf(lerpf(p.s, ts, k), 0.0, I.len)
	p.u = lerpf(p.u, tu, k)

# ---------- вид ----------
static func _ease(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)

func _pose(p: Pg, dt: float, anim: bool, dist: float) -> void:
	var I: Dictionary = info[p.slide]
	var P: Dictionary = p.P
	var lean: Node3D = P.lean
	var body: Node3D = P.body
	var head: Node3D = P.head
	var fl: Node3D = P.fl
	var fr: Node3D = P.fr
	var ll: Node3D = P.ll
	var lr: Node3D = P.lr
	var spray: CPUParticles3D = P.spray
	const LYING := -1.48
	var t := p.t
	var pitch := 0.0                  # наклон вокруг лап (−85° = лёг на пузо)
	var lift := 0.0
	var roll := 0.0
	var yaw_w := 0.0
	var sq := Vector3.ONE
	var hop := 0.0
	var scl := 1.0
	var head_x := 0.0
	var head_z := 0.0
	var fa := Vector2(0.26, 0.26)     # ласты наружу (лев, прав)
	var fx := Vector2.ZERO            # ласты вперёд/назад
	var foot_x := 0.0
	var spr := false
	var wph := 0.0
	match p.state:
		WALK:
			if not p.frozen:
				p.ph += dt * TAU / 0.5
			wph = p.ph
		LIE:
			var k1 := clampf(t / 0.2, 0.0, 1.0)
			var k2 := _ease((t - 0.2) / 0.25)
			sq = Vector3(1.0 + 0.06 * k1, 1.0 - 0.1 * k1, 1.0 + 0.06 * k1) if k2 <= 0.0 else Vector3.ONE
			pitch = LYING * k2
			lift = 0.155 * k2 + 0.08 * sin(k2 * PI)
			fx = Vector2.ONE * -0.78 * k1 * (1.0 - k2)
			head_x = 0.3 * k1 + 0.65 * k2
			if t > 0.45:
				var e := t - 0.45
				var pulse := sin(PI * clampf(e / 0.16, 0.0, 1.0))
				var reb := sin(PI * clampf((e - 0.16) / 0.14, 0.0, 1.0))
				sq = Vector3(1.0 + 0.1 * pulse, 1.0, 1.0 - 0.15 * pulse + 0.04 * reb)
				foot_x = 0.5 * sin(t * 30.0) * clampf((t - 0.45) / 0.1, 0.0, 1.0)
				if not p.flopped:
					p.flopped = true
					_play3d(SND_FLOP, p.pos, -4.0, 0.7)
			fa = Vector2.ONE * lerpf(0.26, 0.17, k2)
		SLIDE:
			pitch = LYING
			lift = 0.155
			head_x = 0.95
			fa = Vector2.ONE * 0.3
			foot_x = 0.5
			roll = clampf(p.turn * 0.4, -0.25, 0.25)
			if p.v > 6.0:
				var amp := clampf((p.v - 6.0) / 4.0, 0.0, 1.0)
				roll += 0.035 * amp * sin(t * 85.0 + p.id)
				pitch += 0.026 * amp * sin(t * 94.0 + p.id * 2.0)
			spr = p.v > 3.0
			if anim and p.v < 3.0:
				foot_x = 0.4 * sin(t * TAU * 3.0)
		TUMBLE:
			head_x = 0.95
			lift = 0.155
			fa = Vector2.ONE * 0.3
			if t < 0.08:
				sq = Vector3(1.2, 1.0, 0.75)
				pitch = LYING
			elif t < 0.58:
				var e := (t - 0.08) / 0.5
				pitch = LYING - TAU * _ease((e - 0.1) / 0.8)
				hop = 0.5 * 4.0 * e * (1.0 - e)
			else:
				pitch = LYING
				head_z = 0.26 * sin(t * TAU * 3.0) * clampf(1.0 - (t - 0.58) / 0.9, 0.0, 1.0)
			spr = p.v > 3.0 and t > 0.58
		STAND:
			var e := _ease((t - 0.25) / 0.4)
			pitch = LYING * (1.0 - e) + 0.14 * sin(clampf((t - 0.5) / 0.3, 0.0, 1.0) * PI)
			lift = 0.155 * (1.0 - e)
			if t < 0.25:
				fa = Vector2.ONE * (0.17 + 0.18 * clampf(t / 0.2, 0.0, 1.0))
				fx = Vector2.ONE * 0.8 * clampf(t / 0.2, 0.0, 1.0)
			else:
				fa = Vector2.ONE * lerpf(0.35, 0.26, e)
			head_x = 0.95 * (1.0 - e)
			if t > 0.9 and t < 1.3:
				roll = 0.17 * sin(t * 50.0) * (1.0 - (t - 0.9) / 0.4)
				spr = dist < 40.0
	# --- поза ---
	var pos := p.pos
	var face := heading(p)
	var lie_k := clampf(-pitch / 1.48, 0.0, 1.0) if p.state != TUMBLE else 1.0
	var upv := UP.lerp(I.n, 0.15 + 0.85 * lie_k).normalized()
	var fh := (face - upv * face.dot(upv)).normalized()
	var b := Basis.looking_at(fh, upv)
	if absf(roll) > 0.0:
		b = b * Basis(Vector3(0, 0, 1), roll)
	p.node.transform = Transform3D(b.scaled(Vector3.ONE * maxf(scl, 0.01)), pos + upv * hop)
	lean.rotation = Vector3(pitch, 0, 0)
	lean.position = Vector3(0, lift, 0)
	if p.state == TUMBLE and t >= 0.08 and t < 0.58:
		var c := Vector3(0, 0.25, 0)
		lean.position += Basis(Vector3.RIGHT, LYING) * c - Basis(Vector3.RIGHT, pitch) * c
	body.scale = sq
	body.position = Vector3(0, 0.10, -0.17 * (1.0 - sq.z))
	if not anim:
		spray.emitting = false
		return
	# ходьба: крен вокруг опорной лапы
	if p.state == WALK:
		var sn := sin(wph)
		var r := 0.21 * sn
		var sup := -0.075 * signf(sn) if sn != 0.0 else 0.0
		var off := Vector3(sup, 0, 0) - Basis(Vector3(0, 0, 1), r) * Vector3(sup, 0, 0)
		lean.position = Vector3(off.x, off.y + 0.02 * (0.5 - 0.5 * cos(2.0 * wph)), 0)
		lean.rotation = Vector3(0, 0.105 * sin(wph + 1.5), r)
		head_z = -0.4 * 0.21 * sin(wph - 0.5)
		var sw := sin(wph - 0.64)
		fa = Vector2(0.26 + 0.17 * (1.0 - sw), 0.26 + 0.17 * (1.0 + sw))
		ll.position = Vector3(-0.075, 0.095 + 0.03 * maxf(0.0, -sin(wph)), -0.04 * cos(wph))
		lr.position = Vector3(0.075, 0.095 + 0.03 * maxf(0.0, sin(wph)), 0.04 * cos(wph))
		ll.rotation = Vector3.ZERO
		lr.rotation = Vector3.ZERO
		var hl := Vector2(I.tdn.x, I.tdn.z).length()
		var grade: float = I.tdn.y / maxf(hl, 0.01)
		var dr: float = (b.x.x * I.tdn.x + b.x.z * I.tdn.z) / maxf(hl, 0.01) * grade * 0.075
		lr.position.y += maxf(dr, 0.0)
		ll.position.y += maxf(-dr, 0.0)
	else:
		ll.position = Vector3(-0.075, 0.095, 0)
		lr.position = Vector3(0.075, 0.095, 0)
		if p.state == SLIDE or p.state == LIE or p.state == TUMBLE:
			ll.position.x = -0.04
			lr.position.x = 0.04
		ll.rotation = Vector3(foot_x, 0, 0)
		lr.rotation = Vector3(foot_x, 0, 0)
	head.rotation = Vector3(head_x, 0, head_z)
	fl.rotation = Vector3(fx.x, 0, -fa.x)
	fr.rotation = Vector3(fx.y, 0, fa.y)
	spray.emitting = spr and dist < 40.0

# ---------- звук ----------
func _play3d(st: AudioStream, at: Vector3, db: float, pitch: float) -> void:
	var pl := AudioStreamPlayer3D.new()
	pl.stream = st
	pl.volume_db = db
	pl.pitch_scale = pitch
	pl.unit_size = 8.0
	pl.max_distance = 90.0
	add_child(pl)
	pl.global_position = at
	pl.finished.connect(pl.queue_free)
	pl.play()

func _sound(hp: Vector3) -> void:
	var best: Pg
	var bd := 50.0
	for p in pgs:
		if p.state == SLIDE and p.v > 2.0:
			var d := Vector2(p.pos.x - hp.x, p.pos.z - hp.z).length()
			if d < bd:
				bd = d
				best = p
	if best == null:
		if _scrape != null and _scrape.playing:
			_scrape.stop()
		return
	if _scrape == null:
		_scrape = AudioStreamPlayer3D.new()
		var st: AudioStreamOggVorbis = SND_SCRAPE.duplicate()
		st.loop = true
		_scrape.stream = st
		_scrape.unit_size = 6.0
		_scrape.max_distance = 60.0
		add_child(_scrape)
	_scrape.global_position = best.pos
	_scrape.volume_db = -22.0 + best.v * 1.6
	_scrape.pitch_scale = 0.8 + best.v * 0.05
	if not _scrape.playing:
		_scrape.play()

## «Кряк»: пила 440→300 Гц с шумом, огибающая — резкий старт.
func _quack_sound() -> AudioStreamWAV:
	if _quack != null:
		return _quack
	var rate := 22050
	var n := int(rate * 0.3)
	var data := PackedByteArray()
	data.resize(n * 2)
	var ph := 0.0
	var lp := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	for i in n:
		var x := float(i) / n
		var f := lerpf(480.0, 290.0, x) * (1.0 + 0.03 * sin(x * 90.0))
		ph += f / rate
		var saw := fmod(ph, 1.0) * 2.0 - 1.0
		var s := saw * 0.8 + rng.randf_range(-0.25, 0.25)
		lp += (s - lp) * 0.35
		var env := minf(x * 40.0, 1.0) * pow(1.0 - x, 1.5)
		var val := int(clampf(lp * env, -1.0, 1.0) * 30000.0)
		data.encode_s16(i * 2, val)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	_quack = w
	return w

# ---------- для тестов ----------
## Ставит пингвина на склон в нужную позу и замораживает. s, u в метрах.
func force(id: int, state: int, t: float, s: float, u: float, v: float, hd := 0.0) -> Pg:
	var p: Pg = pgs[id]
	p.frozen = true
	p.state = state
	p.t = t
	p.s = s
	p.u = u
	p.v = v
	p.hd = hd
	p.pos = world_pos(p)
	if p.state == WALK:
		p.ph = t * TAU / 0.5
	return p
