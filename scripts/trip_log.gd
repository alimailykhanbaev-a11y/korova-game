extends Node
## Журнал похода для итогов, когда погибли все: кто где умер, кто сколько прошёл и как высоко залез.
## Считает каждое окно у себя; главный журнал — у хоста: гость шлёт только свою смерть, при гибели всех хост
## рассылает итог. Подключает main.gd (preload); запись смертей — из _finish и _left_behind.

signal done(sum: Dictionary)          # итог готов (после wipe)

const MAX_DEATHS := 200
const MAX_PLAYERS := 8
const HOST_WAIT := 3.2                # хост ждёт последние смерти гостей
const GUEST_WAIT := 3.6               # гость ждёт итог хоста (экран темнеет на 3,9 с), потом берёт свой
const JUMP := 6.0                     # скачок за кадр больше — телепорт, не ходьба
const LEFT_CAUSE := "отстал"
const CAUSES := ["олень", "йети", "козёл", "сосулька", "сорвался", "капкан", "отстал", ""]
const ZONE_IDS := ["foot", "forest", "ice", "crags"]      # по виду локации (terrain.FOOT…CRAGS_LOC)
const LOOK_INTS := ["jacket_kind", "eyes_kind", "mouth_kind", "hat_kind"]     # как в outfit.gd chosen()
const LOOK_COLORS := ["skin_color", "jacket", "jacket_trim"]

static var last := {}                 # последний итог: переживает смену сцены (если хост пропал)

var main: Node3D
var time := 0.0                       # секунды похода
var players := {}                     # ник → {id, look, dist, best}
var deaths := []                      # {pid, nick, alt, zone, cause, n}
var _trapped := {}                    # ник → лёг в капкане
var result := {}                      # готовый итог после wipe()
var _anchor := {}                     # ник → откуда меряем следующий шаг
var _good := {}                       # ник → последнее место живым (на случай пропасти)
var _gone := {}                       # id → когда записана смерть (пока не ожил — второй раз не пишем)
var _wait := -1.0                     # сколько ещё ждём по сети, секунды игры (−1 — не ждём)
var _from_host := {}

func setup(m: Node3D) -> void:
	main = m

func _now() -> float:
	return Time.get_ticks_msec() * 0.001

# ---------- кто есть кто ----------
func id_of(h: CharacterBody3D) -> int:
	if h == main.hero:
		return Net.my_id() if Net.active else 1
	if h.puppet:
		return h.net_id
	var n := 0
	for b in get_tree().get_nodes_in_group("bot"):
		n += 1
		if b.body == h:
			return -n
	return 0

func nick_of(h: CharacterBody3D) -> String:
	return (Net.my_name if h == main.hero and Net.active else str(h.nick)).left(24)

func _player(h: CharacterBody3D) -> Dictionary:
	var n := nick_of(h)
	if not players.has(n):
		if players.size() >= MAX_PLAYERS:
			return {"id": id_of(h), "look": {}, "dist": 0.0, "best": 0.0}
		players[n] = {"id": 0, "look": {}, "dist": 0.0, "best": 0.0}
	var p: Dictionary = players[n]
	p.id = id_of(h)
	for k: String in LOOK_INTS + LOOK_COLORS:
		p.look[k] = h.get(k)
	return p

## Высота, как в итогах: метры над начальным лагерем.
func height(y: float) -> float:
	return maxf(0.0, snappedf(y - main.terrain.spawn_point().y, 0.1))

## Причина одним словом (по надписи смерти, которую показывает игра).
func cause_of(h: CharacterBody3D) -> String:
	var t: String = h.death_cause
	if h.global_position.y < main.terrain.alt0 - 20.0 or t == h.FALL_CAUSE:
		return "сорвался"
	if t.contains("йети"):
		return "йети"
	if t.contains("козёл"):
		return "козёл"
	if t.contains("сосулькой"):
		return "сосулька"
	if h.trap_id >= 0 or _trapped.has(nick_of(h)):
		return "капкан"
	return "олень" if t == h.DEER_CAUSE else ""

# ---------- путь и высота ----------
func _physics_process(delta: float) -> void:
	if _wait >= 0.0:
		_wait = maxf(0.0, _wait - delta)     # игровое время: подвисание кадра не съедает ожидание
		_wait_step()
	if main.wiped or main.intro_on or get_tree().root.has_node("LoadScreen"):
		_anchor.clear()
		return
	time += delta
	for h: CharacterBody3D in main.people():
		if not h.dead and _gone.has(id_of(h)) and _now() - float(_gone[id_of(h)]) > 1.0:
			_gone.erase(id_of(h))            # ожил: следующая смерть — новая
		var n := nick_of(h)
		if h.downed and h.trap_id >= 0:
			_trapped[n] = true
		elif not h.dead:
			_trapped.erase(n)
		if h.dead or h.in_scene or main.crossing or h.flying or h.carried_by != 0 or (h.puppet and not h.net_seen):
			_anchor.erase(n)
			continue
		var at: Vector3 = h.global_position
		if at.y < main.terrain.alt0 - 20.0:
			continue
		var p := _player(h)
		_good[n] = at
		p.best = maxf(p.best, height(at.y))
		if not _anchor.has(n):
			_anchor[n] = at
			continue
		var from: Vector3 = _anchor[n]
		var d := Vector2(at.x - from.x, at.z - from.z).length()
		if d > JUMP:
			_anchor[n] = at
		elif d > 0.25:              # мелкое дрожание на месте не в счёт
			p.dist += d
			_anchor[n] = at

# ---------- смерти ----------
## Настоящая смерть своего героя или бота. Чужие куклы сообщают о себе сами (net_death).
## cause — одно слово из CAUSES; не задано — по надписи героя.
func death(h: CharacterBody3D, cause := "?") -> void:
	var id := id_of(h)
	if h.puppet or _gone.has(id):
		return
	var rec := _record(h, cause_of(h) if cause == "?" else cause)
	_add(rec)
	if Net.active:
		if Net.is_host:
			Net.send_event("trip_death", [main.terrain.world_seed, rec])
		elif h == main.hero:
			Net.send_event("trip_death", [main.terrain.world_seed, rec], 1)

func _record(h: CharacterBody3D, cause: String) -> Dictionary:
	var p := _player(h)
	var at: Vector3 = h.global_position
	if at.y < main.terrain.alt0 - 20.0:
		at = _good.get(nick_of(h), main.terrain.spawn_point())
	return {"pid": p.id, "nick": nick_of(h), "alt": height(at.y), "zone": main.terrain.location_at(at.x, at.z), "cause": cause, "n": 0}

func _add(rec: Dictionary) -> void:
	_gone[rec.pid] = _now()
	if deaths.size() < MAX_DEATHS:
		rec.n = deaths.size() + 1
		deaths.append(rec)

## Сообщение о смерти: хосту — от гостя (только его собственная), гостю — от хоста.
func net_death(from: int, d: Variant) -> void:
	if not (d is Array) or d.size() != 2 or not (d[0] is int) or d[0] != main.terrain.world_seed or not (d[1] is Dictionary):
		return
	var rec := _clean_death(d[1])
	if rec.is_empty():
		return
	if not Net.is_host:
		if from == 1 and rec.pid != Net.my_id():
			_add(rec)
		return
	var h: CharacterBody3D = main.netgame.puppets.get(from)
	if h == null or _gone.has(from):
		return
	_player(h)                  # кто это — решаем сами, гостю не верим
	rec.pid = from
	rec.nick = nick_of(h)
	_add(rec)
	for o: int in Net.others():
		if o != from:
			Net.send_event("trip_death", [main.terrain.world_seed, rec], o)

# ---------- итог ----------
## Погибли все. Ответ — сигналом done (в одиночной игре сразу, по сети — чуть позже).
func wipe() -> void:
	for h: CharacterBody3D in main.people():
		_player(h)                  # в итоге есть все, даже кто не успел пройти ни шагу
	# кто ещё лежит без сознания, уже не встанет
	for h: CharacterBody3D in main.people():
		if h.downed and not h.puppet:
			death(h)
	if not Net.active:
		_finish(summary())
	elif not Net.is_host and not _from_host.is_empty():
		_finish(_from_host)
	else:
		_wait = HOST_WAIT if Net.is_host else GUEST_WAIT
		_wait_step()

func _wait_step() -> void:
	var late := _wait <= 0.0
	if not Net.is_host:
		if late:
			_finish(summary())
		return
	var all := true
	for id: int in Net.others():
		all = all and (not main.netgame.puppets.has(id) or _gone.has(id))
	if not all and not late:
		return
	for id: int in Net.others():          # сообщение так и не пришло — пишем по тому, что видим
		var h: CharacterBody3D = main.netgame.puppets.get(id)
		if h != null and h.dead and not _gone.has(id):
			_add(_record(h, ""))
	var s := summary()
	Net.send_event("trip_sum", [main.terrain.world_seed, s])
	_finish(s)

func net_sum(from: int, d: Variant) -> void:
	if Net.is_host or from != 1 or not (d is Array) or d.size() != 2 or not (d[0] is int) or d[0] != main.terrain.world_seed:
		return
	_from_host = _clean_summary(d[1])
	if _wait >= 0.0 and not _from_host.is_empty():
		_finish(_from_host)

## Хост пропал посреди подведения итогов: остаётся свой журнал (TripLog.last).
func host_lost() -> void:
	if main.wiped and result.is_empty():
		_finish(summary())

func _finish(s: Dictionary) -> void:
	_wait = -1.0
	result = s
	last = s
	done.emit(s)

## Всё для экрана итогов (формат общий с trip_screen.gd).
func summary() -> Dictionary:
	var tr: Node3D = main.terrain
	var top := height(tr.height_at(tr.SUMMIT.x, tr.SUMMIT.y))
	var zones := []
	var low := 0.0
	for l in tr.loc_count():
		var high := top
		if l < tr.WALLS.size():
			var t: Array = tr.tunnels[l * tr.PASS_COUNT + tr.PASS_COUNT / 2]      # средний проход стены
			high = height(tr.height_at(t[1].x, t[1].z))
		var b: int = tr.biome(l)
		zones.append({"id": ZONE_IDS[b], "name": main.LEVEL_NAMES[b], "from": low, "to": high, "passed": l < main.level or main.at_top})
		low = high
	var who := []
	var ids := {}
	var best := 0.0
	var far := 0.0
	for n: String in players:
		var p: Dictionary = players[n]
		ids[n] = p.id
		best = maxf(best, p.best)
		far = maxf(far, p.dist)
		who.append({"id": p.id, "nick": n, "jacket": p.look.get("jacket", Color.WHITE), "look": p.look.duplicate(),
			"deaths": deaths.filter(func(d: Dictionary) -> bool: return d.nick == n).size(), "best": p.best, "dist": snappedf(p.dist, 0.1)})
	var out := []
	for d: Dictionary in deaths:       # после «Продолжить» номера игроков по сети новые — берём нынешние по нику
		out.append({"pid": ids.get(d.nick, d.pid), "alt": d.alt, "zone": d.zone, "cause": d.cause, "n": d.n})
	return {"top": top, "best": best, "dist": snappedf(far, 0.1), "nights": maxi(0, main.atmo.day - 1), "zones": zones, "players": who, "deaths": out}

# ---------- сохранение ----------
func state() -> Dictionary:
	return {"time": time, "players": players.duplicate(true), "deaths": deaths.duplicate(true)}

## Старое сохранение без журнала — пустой словарь, журнал начинается заново.
func restore(d: Variant) -> void:
	time = 0.0
	players = {}
	deaths = []
	if not (d is Dictionary):
		return
	time = _num(d.get("time"), 0.0, 1.0e7)
	var ps: Variant = d.get("players")
	if ps is Dictionary:
		for n: Variant in ps:
			var p: Variant = ps[n]
			if n is String and p is Dictionary and players.size() < MAX_PLAYERS:
				players[n.left(24)] = {"id": _int(p.get("id")), "look": _clean_look(p.get("look")), "dist": _num(p.get("dist"), 0.0, 1.0e7), "best": _num(p.get("best"), 0.0, 1.0e4)}
	var ds: Variant = d.get("deaths")
	if ds is Array:
		for e: Variant in ds.slice(0, MAX_DEATHS):
			var rec := _clean_death(e)
			if not rec.is_empty():
				deaths.append(rec)

# ---------- проверка чужих данных ----------
static func _num(v: Variant, a: float, b: float) -> float:
	if not (v is int or v is float) or not is_finite(v):
		return clampf(0.0, a, b)
	return clampf(v, a, b)

static func _int(v: Variant) -> int:
	return int(_num(v, -1.0e10, 1.0e10))

static func _str(v: Variant, n: int) -> String:
	return v.left(n) if v is String else ""

static func _clean_look(v: Variant) -> Dictionary:
	var out := {}
	if v is Dictionary:
		for k: String in LOOK_INTS:
			out[k] = int(_num(v.get(k), 0.0, 63.0))
		for k: String in LOOK_COLORS:
			if v.get(k) is Color:
				out[k] = v[k]
	return out

static func _clean_death(d: Variant) -> Dictionary:
	if not (d is Dictionary) or not (d.get("nick") is String):
		return {}
	var c := _str(d.get("cause"), 12)
	return {"pid": _int(d.get("pid")), "nick": _str(d.get("nick"), 24), "alt": _num(d.get("alt"), 0.0, 1.0e4),
		"zone": int(_num(d.get("zone"), 0.0, 3.0)), "cause": c if c in CAUSES else "", "n": int(_num(d.get("n"), 0.0, MAX_DEATHS))}

static func _clean_summary(s: Variant) -> Dictionary:
	if not (s is Dictionary) or not (s.get("zones") is Array) or not (s.get("players") is Array) or not (s.get("deaths") is Array):
		return {}
	var out := {"top": _num(s.get("top"), 0.0, 1.0e4), "best": _num(s.get("best"), 0.0, 1.0e4), "dist": _num(s.get("dist"), 0.0, 1.0e7),
		"nights": int(_num(s.get("nights"), 0.0, 1.0e5)), "zones": [], "players": [], "deaths": []}
	for z: Variant in s.zones.slice(0, 4):
		if z is Dictionary:
			out.zones.append({"id": _str(z.get("id"), 12), "name": _str(z.get("name"), 40), "from": _num(z.get("from"), 0.0, 1.0e4),
				"to": _num(z.get("to"), 0.0, 1.0e4), "passed": z.get("passed") is bool and z.passed})
	for p: Variant in s.players.slice(0, MAX_PLAYERS):
		if p is Dictionary:
			var look := _clean_look(p.get("look"))
			out.players.append({"id": _int(p.get("id")), "nick": _str(p.get("nick"), 24), "jacket": look.get("jacket", Color.WHITE), "look": look,
				"deaths": int(_num(p.get("deaths"), 0.0, MAX_DEATHS)), "best": _num(p.get("best"), 0.0, 1.0e4), "dist": _num(p.get("dist"), 0.0, 1.0e7)})
	for e: Variant in s.deaths.slice(0, MAX_DEATHS):
		if e is Dictionary:
			out.deaths.append({"pid": _int(e.get("pid")), "alt": _num(e.get("alt"), 0.0, 1.0e4), "zone": int(_num(e.get("zone"), 0.0, 3.0)),
				"cause": _str(e.get("cause"), 12), "n": int(_num(e.get("n"), 0.0, MAX_DEATHS))})
	return out
