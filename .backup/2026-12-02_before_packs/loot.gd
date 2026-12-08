extends Node3D
## Лут: вещи, которые лежат в мире (решено 02.12.2026, раздел «лут» в документе). Любая просто лежит в инвентаре,
## пока игрок сам её не использует (survival.gd). Дебафов нет. Первый шаг: простые вещи в начальном лагере — для проверки.
## У каждой вещи свой номер — в мультиплеере хост будет решать, кто её подобрал.

signal picked(id: int, kind: String, by: Node3D)

const LootLook := preload("res://scripts/loot_look.gd")
const Magic := preload("res://scripts/magic_look.gd")
const PICK_R := 2.0
const SEE_FAR := 110.0
const STACK := 3               # столько одинаковых в одной ячейке

## tier: 0 — нормальный, 1 — редкий, 2 — суперредкий. size — в мире, hand — в руке.
## buff — сколько секунд действует; -1 — навсегда (до смерти, сон не снимает). use: eat / drink / fuel. verb — подсказка правой кнопки, take — что берёт E.
const ITEMS := {
	"jerky": {"name": "Вяленое мясо", "take": "взять мясо", "verb": "съесть", "use": "eat", "tier": 0, "size": 0.36, "hand": 0.24, "heal": 20.0},
	"thermos": {"name": "Термос с чаем", "take": "взять термос", "verb": "выпить чай", "use": "drink", "tier": 0, "size": 0.42, "hand": 0.30, "warm": 50.0},
	"chocolate": {"name": "Шоколад", "take": "взять шоколад", "verb": "съесть", "use": "eat", "tier": 0, "size": 0.36, "hand": 0.24, "buff": 60.0},
	"pepper": {"name": "Перчик", "take": "взять перчик", "verb": "съесть", "use": "eat", "tier": 1, "size": 0.34, "hand": 0.22, "buff": 300.0},
	"drywood": {"name": "Сухие дрова", "take": "взять сухие дрова", "verb": "подкинуть сухие дрова", "use": "fuel", "tier": 0, "size": 0.95, "hand": 0.54, "portions": 2},
	# редкие (02.12.2026): необычные вещи, каких в жизни не встретишь
	"icicle": {"name": "Светящаяся сосулька", "take": "взять сосульку", "verb": "зажечь сосульку", "use": "light", "tier": 1, "size": 0.92, "hand": 0.56, "glow": 600.0},
	"icicle_lit": {"name": "Сосулька светится", "take": "взять светящуюся сосульку", "verb": "", "use": "none", "tier": 1, "size": 0.92, "hand": 0.56, "hidden": true},
	"dragonpepper": {"name": "Драконий перчик", "take": "взять драконий перчик", "verb": "съесть", "use": "eat", "tier": 2, "size": 0.40, "hand": 0.26, "buff": -1.0},
	"marshmallow": {"name": "Вечно горячий маршмеллоу", "take": "взять маршмеллоу", "verb": "съесть", "use": "eat", "tier": 1, "size": 0.56, "hand": 0.36, "heal": 100.0, "warm_full": true},
	"jelly": {"name": "Прыгучее желе", "take": "взять желе", "verb": "съесть", "use": "eat", "tier": 1, "size": 0.34, "hand": 0.21, "buff": 180.0},
	# суперредкие (02.12.2026): магические, вокруг — северное сияние (scripts/magic_look.gd)
	"ember": {"name": "Негаснущий уголёк", "take": "взять уголёк", "verb": "положить уголёк в жаровню", "use": "ember", "tier": 2, "size": 0.32, "hand": 0.22},
	"mittens": {"name": "Рукавицы горного деда", "take": "взять рукавицы", "verb": "надеть рукавицы", "use": "wear", "tier": 2, "size": 0.52, "hand": 0.34, "buff": -1.0},
	"compass": {"name": "Древесный компас", "take": "взять компас", "verb": "", "use": "hold", "tier": 2, "size": 0.36, "hand": 0.19},
	"cloud": {"name": "Ручное облачко", "take": "взять облачко", "verb": "выпустить облачко", "use": "release", "tier": 2, "size": 0.62, "hand": 0.42, "buff": -1.0},
	"bird": {"name": "Птица-крикун", "take": "поймать птицу", "verb": "сжать птицу", "use": "squeeze", "tier": 2, "size": 0.42, "hand": 0.14},
	"pickaxe": {"name": "Магическая кирка", "take": "взять кирку", "verb": "зачаровать ледорубы", "use": "magic", "tier": 1, "size": 0.66, "hand": 0.44, "buff": 180.0},
}
const GLOW_FADE := 30.0        # сосулька: за столько секунд до конца начинает тускнеть

var terrain: Node3D
var items := []                # [вид, точка, узел, взята ли, локация, сколько ещё светит (сосулька)]
var _mesh := {}

func setup(tr: Node3D) -> void:
	terrain = tr

## [проверка] Ряды всех вещей перед героем в начальном лагере, по COPIES штук — только для проверочных запусков (-- --…test).
const COPIES := 3
func lay_for_test() -> void:
	var sp: Vector2 = terrain.SPAWN
	var col := [0, 0, 0]
	for id: String in ITEMS:
		if ITEMS[id].get("hidden", false):
			continue
		var tier: int = ITEMS[id].tier
		var i: int = col[tier]
		col[tier] += 1
		# обычные — первый ряд, редкие — второй, суперредкие — третий
		for k in COPIES:
			add(id, sp + Vector2(-0.8 + i * 1.25, -4.2 - tier * 4.4 - k * 1.1), 0.5 + i * 0.9 + k * 1.3)

# ---------- вещи по всей карте (02.12.2026) ----------
## Когда локация загружается, по ней раскидываются вещи прошлых искателей (по одному разу на локацию).
## Шансы по редкости: на склонах — обычные 60%, редкие 30%, суперредкие 10%; в лагерях на проходах — 40 / 50 / 10.
const PER_LOC := [160, 120, 10, 120]  # сколько вещей в локации (по номеру; дальше — как последняя)
const ODDS_FIELD := [0.6, 0.3, 0.1]
const ODDS_CAMP := [0.4, 0.5, 0.1]
var planned := {}                    # локации, где вещи уже раскиданы

func scatter(loc: int) -> void:
	if planned.has(loc):
		return
	planned[loc] = true
	var r := RandomNumberGenerator.new()
	r.seed = hash([5151, loc, terrain.world_seed])
	var by_tier := [[], [], []]
	for id: String in ITEMS:
		if not ITEMS[id].get("hidden", false):
			by_tier[ITEMS[id].tier].append(id)
	var pick := func(odds: Array) -> String:
		var x := r.randf()
		var t := 0 if x < odds[0] else (1 if x < odds[0] + odds[1] else 2)
		return by_tier[t][r.randi() % by_tier[t].size()]
	# в лагерях на проходах — по вещи у края площадки
	for c in terrain.camps:
		var at: Vector3 = c[0]
		if terrain.location_at(at.x, at.z) == loc:
			var off := Vector2.from_angle(r.randf() * TAU) * r.randf_range(3.0, 4.5)
			add(pick.call(ODDS_CAMP), Vector2(at.x, at.z) + off, r.randf() * TAU)
	if terrain.is_ice_kingdom(loc):
		# в Царстве льда — у вмёрзших вещей
		for q: Vector2 in terrain.relics:
			if r.randf() < 0.5:
				add(pick.call(ODDS_FIELD), q + Vector2.from_angle(r.randf() * TAU) * r.randf_range(3.0, 5.0), r.randf() * TAU)
		return
	var rect: Rect2 = terrain.loc_rect(loc)
	var want: int = PER_LOC[mini(loc, PER_LOC.size() - 1)]
	var got := []
	var tries := 0
	while got.size() < want and tries < want * 60:
		tries += 1
		var p := Vector2(r.randf_range(-1930, 1930), r.randf_range(maxf(rect.position.y, -3930), minf(rect.end.y, 1800)))
		if terrain.location_at(p.x, p.y) != loc or p.distance_to(terrain.SPAWN) < 20.0 or p.distance_to(terrain.SUMMIT) < 30.0:
			continue
		if terrain.in_tunnel(p.x, p.y, 2.0) or terrain.in_camp(p.x, p.y, 2.0) or terrain.in_wall(p.x, p.y, 6.0) or terrain.coarse_normal(p.x, p.y).y < 0.82:
			continue
		if terrain.in_cave(p.x, p.y, 6.0):
			continue
		var close := false
		for q: Vector2 in got:
			if q.distance_to(p) < 35.0:
				close = true
				break
		if close:
			continue
		got.append(p)
		add(pick.call(ODDS_FIELD), p, r.randf() * TAU)

func add(id: String, p: Vector2, yaw := 0.0) -> void:
	_lay(id, Vector3(p.x, terrain.height_at(p.x, p.y), p.y), terrain.normal_at(p.x, p.y), yaw)

func add_thrown(id: String, at: Vector3, nrm: Vector3, yaw: float, glow := 0.0) -> void:
	_lay(id, at, nrm, yaw, glow)

func _lay(id: String, at: Vector3, nrm: Vector3, yaw: float, glow := 0.0) -> void:
	var n := model(id)
	add_child(n)
	n.global_position = at
	var right := nrm.cross(Vector3.FORWARD).normalized()
	n.basis = Basis(right, nrm, right.cross(nrm)) * Basis(Vector3.UP, yaw)
	if id == "bird":
		n.basis = Basis(Vector3.UP, yaw)   # птица стоит прямо на лапках
	items.append([id, at, n, false, terrain.location_at(at.x, at.z), glow])

## Вещь, как она лежит на земле (низ в нуле).
func model(id: String) -> Node3D:
	var s: float = ITEMS[id].size
	if not _mesh.has(id):
		_mesh[id] = LootLook.make(id, s, 0.009 if id == "drywood" else 0.007)
	var mi: MeshInstance3D = _mesh[id].duplicate()
	mi.visibility_range_end = SEE_FAR
	mi.visibility_range_end_margin = 10.0
	match id:
		"thermos", "jelly", "bird":
			mi.position.y = s * 0.5      # стоит
		"ember":
			mi.position.y = s * 0.33
		"compass":
			mi.position.y = s * 0.16     # лежит циферблатом вверх
		"cloud":
			mi.position.y = s * 0.9      # висит над землёй на верёвочке
		"drywood":
			mi.position.y = 0.12
		_:
			# лежит плашмя, чуть приподнят на камешке снега
			mi.rotation.x = -PI * 0.5 + 0.12
			mi.position.y = s * (0.14 if id != "pepper" else 0.16)
	if ITEMS[id].tier == 2 and id not in ["bird", "cloud"]:
		# суперредкие парят над землёй и медленно поворачиваются
		mi.position.y = s * 0.5 + HOVER_H
		match id:
			"compass":
				mi.rotation = Vector3(0.75, 0, 0)       # циферблат виден
			"ember":
				mi.rotation = Vector3.ZERO
			_:
				mi.rotation = Vector3(0, 0, 0.3)        # стоит, чуть наклонён
		mi.set_meta("hover", mi.position.y)
	var n := Node3D.new()
	n.add_child(mi)
	var lt := LootLook.light(id)
	if lt:
		lt.position.y = 0.25
		n.add_child(lt)
	if ITEMS[id].tier == 2:
		n.add_child(Magic.aura())
	return n

## Светящаяся сосулька на земле тоже гаснет через сутки — и тает. Птица-крикун ходит и клюёт.
const HOVER_H := 0.22
func _physics_process(delta: float) -> void:
	var tm := Time.get_ticks_msec() * 0.001
	var eye: Vector3 = heroes[0].global_position if not heroes.is_empty() else Vector3.INF
	for it in items:
		if not it[3] and ITEMS[it[0]].tier == 2 and eye.distance_squared_to(it[1]) < 2500.0:
			var mi: Node3D = (it[2] as Node3D).get_child(0)
			if mi.has_meta("hover"):
				var ph: float = it[1].x * 1.3 + it[1].z * 0.7
				mi.position.y = mi.get_meta("hover") + sin(tm * 1.6 + ph) * 0.05
				mi.rotation.y = fmod(tm * 0.8 + ph, TAU)
		if not it[3] and it[0] == "bird":
			_bird_tick(it, delta)
		if it[3] or it[0] != "icicle_lit":
			continue
		it[5] -= delta
		var lt := (it[2] as Node3D).get_child(1) as OmniLight3D
		if lt:
			lt.light_energy = LootLook.LIGHT_E * clampf(it[5] / GLOW_FADE, 0.0, 1.0)
		if it[5] <= 0.0:
			it[3] = true
			(it[2] as Node3D).queue_free()

func near(pos: Vector3) -> Array:
	var out := []
	for i in items.size():
		var it: Array = items[i]
		var d: Vector3 = it[1] - pos
		if not it[3] and absf(d.y) < 2.2 and Vector2(d.x, d.z).length() < PICK_R:
			out.append(i)
	return out

## Забрать (в сети это будет делать хост). Возвращает вид или "".
func take(i: int, by: Node3D) -> String:
	if items[i][3]:
		return ""
	items[i][3] = true
	(items[i][2] as Node3D).queue_free()
	picked.emit(i, items[i][0], by)
	return items[i][0]

## Локация выключена — вещей там больше нет.
func drop(loc: int) -> void:
	for it in items:
		if it[4] == loc and not it[3]:
			it[3] = true
			(it[2] as Node3D).queue_free()

# ---------- сохранение ----------
func state(loc: int) -> Array:
	var out := []
	for it in items:
		if not it[3] and it[4] >= loc:
			out.append([it[0], it[1], it[2].basis, it[5]])
	return out

func restore(d: Array, done: Array = []) -> void:
	for l in done:
		planned[int(l)] = true
	for it in items:
		if not it[3]:
			it[3] = true
			(it[2] as Node3D).queue_free()
	for q in d:
		if ITEMS.has(q[0]):
			_lay(q[0], q[1], (q[2] as Basis).y, 0.0, q[3] if q.size() > 3 else 0.0)
			items[-1][2].basis = q[2]

# ---------- птица-крикун на земле ----------
## Ходит вокруг своего места, клюёт снег и чирикает. Подойти можно только шагом:
## бегущий герой ближе BIRD_SCARE — вспархивает и улетает на несколько метров. Ничего не делает, пока её не сожмут.
const BIRD_SCARE := 7.0
const BIRD_FLY_S := 1.1
const BIRD_WALK := 0.7
var heroes: Array = []         # кто может спугнуть (задаёт main.gd)
var _birds := {}               # узел → {home, goal, t, fly, from, to, peck, voice}
static var _bird_snd := {}

static func bird_sound(nm: String) -> AudioStream:
	if not _bird_snd.has(nm):
		_bird_snd[nm] = load("res://assets/sounds/bird_%s.ogg" % nm)
	return _bird_snd[nm]

func _bird_tick(it: Array, delta: float) -> void:
	var n: Node3D = it[2]
	if not _birds.has(n):
		var v := AudioStreamPlayer3D.new()
		v.unit_size = 3.0
		v.max_distance = 30.0
		v.volume_db = -6.0
		n.add_child(v)
		_birds[n] = {"home": it[1], "goal": it[1], "t": randf() * 3.0, "fly": 0.0, "from": it[1], "to": it[1], "peck": 0.0, "voice": v}
		n.tree_exiting.connect(func() -> void: _birds.erase(n))
	var b: Dictionary = _birds[n]
	var mi: Node3D = n.get_child(0)
	var s: float = ITEMS.bird.size
	var pos: Vector3 = it[1]
	# далеко от всех — не считаем
	var near_h: Node3D = null
	var nd := INF
	for h: Node3D in heroes:
		var d := Vector2(h.global_position.x - pos.x, h.global_position.z - pos.z).length()
		if d < nd:
			nd = d
			near_h = h
	if nd > 60.0 and b.fly <= 0.0:
		return
	b.t -= delta
	if b.fly > 0.0:
		# летит: дугой, машет крыльями
		b.fly -= delta
		var k := 1.0 - clampf(b.fly / BIRD_FLY_S, 0.0, 1.0)
		pos = (b.from as Vector3).lerp(b.to, k) + Vector3.UP * sin(k * PI) * 2.2
		mi.scale = Vector3(1.0 + 0.25 * absf(sin(k * 40.0)), 1.0, 1.0)
		mi.rotation.x = 0.25
		if b.fly <= 0.0:
			pos = b.to
			b.home = pos
			b.goal = pos
			mi.scale = Vector3.ONE
			mi.rotation.x = 0.0
	else:
		# бегущий герой рядом — вспархивает
		var hs := 0.0
		if near_h is CharacterBody3D:
			hs = Vector2(near_h.velocity.x, near_h.velocity.z).length()
		if near_h and nd < BIRD_SCARE and hs > near_h.WALK * near_h.haste + 0.8:
			_bird_fly(b, pos, near_h.global_position)
			return
		var to := Vector3(b.goal.x - pos.x, 0, b.goal.z - pos.z)
		if to.length() > 0.08:
			# прыг-скок к цели
			pos += to.normalized() * minf(BIRD_WALK * delta, to.length())
			pos.y = terrain.height_at(pos.x, pos.z)
			n.rotation.y = lerp_angle(n.rotation.y, atan2(-to.x, -to.z), minf(1.0, delta * 8.0))
			b.peck = 0.0
			mi.position.y = s * 0.5 + absf(sin(Time.get_ticks_msec() * 0.016)) * 0.05
		else:
			mi.position.y = s * 0.5
			# клюёт снег
			b.peck = maxf(0.0, b.peck - delta)
			mi.rotation.x = -0.55 * sin(clampf(b.peck / 0.35, 0.0, 1.0) * PI)
			if b.peck <= 0.0 and randf() < delta * 0.9:
				b.peck = 0.35
		if b.t <= 0.0:
			b.t = randf_range(2.0, 5.0)
			var a := randf() * TAU
			b.goal = (b.home as Vector3) + Vector3(cos(a), 0, sin(a)) * randf_range(0.3, 1.6)
			if randf() < 0.45 and nd < 30.0:
				var v: AudioStreamPlayer3D = b.voice
				v.stream = bird_sound("chirp")
				v.pitch_scale = randf_range(0.9, 1.2)
				v.play()
	it[1] = pos
	n.global_position = pos

## Вспорхнуть прочь от точки: на 7–11 м, туда, где ровно.
func _bird_fly(b: Dictionary, pos: Vector3, away_from: Vector3) -> void:
	var off := pos - away_from
	off.y = 0.0
	off = off.normalized() if off.length() > 0.1 else Vector3.FORWARD
	var to := pos
	for tr in 8:
		var dir := off.rotated(Vector3.UP, randf_range(-0.7, 0.7))
		var c := pos + dir * randf_range(7.0, 11.0)
		if terrain.normal_at(c.x, c.z).y > 0.8:
			to = Vector3(c.x, terrain.height_at(c.x, c.z), c.z)
			break
	if to == pos:
		return
	b.from = pos
	b.to = to
	b.fly = BIRD_FLY_S
	var v: AudioStreamPlayer3D = b.voice
	v.stream = bird_sound("flap")
	v.pitch_scale = 1.0
	v.play()
	var it_n: Node3D = null
	for n: Node3D in _birds:
		if _birds[n] == b:
			it_n = n
	if it_n:
		var d := to - pos
		it_n.rotation.y = atan2(-d.x, -d.z)
