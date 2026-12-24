extends Node3D
## Мир поделён на квадраты-чанки (как в Майнкрафте), 250 × 250 м: карта 4 км → 16 × 16 чанков.
## У каждого чанка свой список существ. Он всегда одинаковый (зависит от номера чанка),
## поэтому, вернувшись, встретишь тех же оленей на тех же местах.
## Существа живут только в чанках рядом с героями (любым игроком) и убираются, когда все ушли,
## поэтому их можно сделать сколько угодно — тормозить будут только ближние.
##
## Что править:
##   SPAWNS — кто появляется, с каким шансом, сколько и где можно;
##   ZONES  — особые чанки (логово, пусто и т. п.);
##   FIXED  — существа, которые стоят всегда в одном месте.

signal spawned(kind: String, node: Node3D)
signal despawned(kind: String, node: Node3D)

const SIZE := 250.0            # сторона чанка, м
const ACTIVE_R := 2            # вокруг героя оживают чанки ±2 (5 × 5 ≈ 1,25 км)
const KEEP_R := 3              # дальше ±3 — убираем (запас, чтобы не мигали на границе)
var WORLD_SEED := 4242
const TICK := 0.5              # как часто проверять, куда ушли герои, с

## chance — шанс, что в чанке есть стадо; count — сколько голов (от, до);
## loc — вид локации, где бы она ни стояла (terrain.biome: 0 — Подножие, 1 — Снежный лес, 2 — Царство льда, 3 — Крутые скалы), без него — везде;
## flat — насколько ровное место (1 — идеально ровно); max_above — не выше деревни на столько м;
## away — не ближе к деревне, м; z_min/z_max — полоса карты с севера на юг (вершина z = 0);
## spread — как далеко друг от друга стоят звери одного стада, м.
var SPAWNS := {
	"deer": {"chance": 1.0, "count": Vector2i(2, 3), "flat": 0.84, "loc": 1, "spread": 30.0},
	# горные козлы — в «Крутых скалах» (локация 3), сколько и оленей: 2–3 в каждом чанке (решение 19.12.2026)
	"goat": {"chance": 1.0, "count": Vector2i(2, 3), "flat": 0.6, "loc": 3, "spread": 14.0},
	# каменные стражи — тоже «Крутые скалы», чуть реже козлов: 1–2 на чанк, на ровных полках (решение 20.12.2026)
	"guard": {"chance": 1.0, "count": Vector2i(1, 2), "flat": 0.82, "loc": 3, "spread": 70.0},
}

## Особые чанки: Vector2i(cx, cz) → {"deer": {что поменять}}.
## Например: ZONES[Vector2i(5, 12)] = {"deer": {"chance": 1.0, "count": Vector2i(3, 5)}} — логово;
## {"deer": {"chance": 0.0}} — оленей тут нет. Номер чанка под героем: chunk_of(pos).
var ZONES := {}

## Всегда на месте, без шанса: [вид, позиция]. Заполняется из main.gd.
var FIXED := []

var makers := {}               # вид → Callable(pos: Vector3, seed: int) -> Node3D
var terrain: Node3D
var heroes: Array = []
var loc_now := 0               # нижняя из открытых локаций: ниже никто не появляется
var loc_ready: Callable        # loc_ready.call(l, pos) -> bool: земля локации в этом месте уже стоит
var base_y := 0.0              # высота деревни (от неё считается max_above)
var village := Vector3.ZERO

var _plans := {}               # Vector2i → [[вид, позиция, seed, жив?], ...]
var _active := {}              # Vector2i → [[запись плана, узел], ...]
var _queue := []               # [чанк, запись] — рождаем по одному за кадр, чтобы не дёргалось
var _tick := 0.0
var N := 16

func setup(tr: Node3D, hs: Array, village_pos: Vector3) -> void:
	terrain = tr
	WORLD_SEED = 4242 + tr.world_seed
	heroes = hs
	village = village_pos
	base_y = village_pos.y
	N = int(ceil(terrain.SIZE / SIZE))

func add_maker(kind: String, maker: Callable) -> void:
	makers[kind] = maker

## Добавить существо, что стоит на месте (после старта); план чанка пересчитается.
func add_fixed(kind: String, pos: Vector3) -> void:
	FIXED.append([kind, pos])
	_plans.erase(chunk_of(pos))

## Передвинуть стоящее существо (йети идёт на охоту, пока он не загружен) — 08.12.2026.
## Переставить FIXED-существо (йети на охоте). Планы чанков не пересчитываем — переносим саму запись:
## если новый чанк уже оживлён, существо в нём появится на следующем _refresh (08.12.2026: раньше йети застревал
## у границы оживлённых чанков, ~600 м от героя). false — уже появилось или в очереди, двигать нельзя.
func move_fixed(kind: String, pos: Vector3) -> bool:
	for f in FIXED:
		if f[0] != kind:
			continue
		var oc := chunk_of(f[1])
		var nc := chunk_of(pos)
		var e: Array = []
		if _plans.has(oc):
			for x in _plans[oc]:
				if x[0] == kind and x[1] == f[1]:
					e = x
					break
		if not e.is_empty() and e[4]:
			return false
		if not e.is_empty() and oc != nc:
			_plans[oc].erase(e)
		f[1] = pos
		if e.is_empty():
			e = [kind, pos, hash([WORLD_SEED, "fixed", pos]), true, false]
		else:
			e[1] = pos
		if oc != nc and _plans.has(nc) and not _plans[nc].has(e):
			_plans[nc].append(e)
		return true
	return false

func chunk_of(p: Vector3) -> Vector2i:
	var h: float = terrain.HALF
	return Vector2i(clampi(int(floor((p.x + h) / SIZE)), 0, N - 1), clampi(int(floor((p.z + h) / SIZE)), 0, N - 1))

func chunk_rect(c: Vector2i) -> Rect2:
	var h: float = terrain.HALF
	return Rect2(c.x * SIZE - h, c.y * SIZE - h, SIZE, SIZE)

## Сколько существ вида kind заложено во всём мире (а не только рядом).
func total(kind: String) -> int:
	var n := 0
	for cz in N:
		for cx in N:
			for e in _plan(Vector2i(cx, cz)):
				if e[0] == kind and e[3]:
					n += 1
	return n

func alive(kind: String) -> Array:
	var out := []
	for c in _active:
		for pair in _active[c]:
			if pair[0][0] == kind and is_instance_valid(pair[1]):
				out.append(pair[1])
	return out

# ---------------- план чанка ----------------

func _rule(kind: String, c: Vector2i) -> Dictionary:
	var r: Dictionary = SPAWNS[kind].duplicate()
	if ZONES.has(c) and ZONES[c].has(kind):
		r.merge(ZONES[c][kind], true)
	return r

func _place_ok(p: Vector3, r: Dictionary) -> bool:
	if absf(p.x) > terrain.WALL_SIDE - 20.0 or p.z < -terrain.WALL_SIDE + 20.0 or p.z > terrain.WALL_SOUTH - 20.0:
		return false
	if p.z < r.get("z_min", -INF) or p.z > r.get("z_max", INF):
		return false
	if r.has("loc") and terrain.biome(terrain.location_at(p.x, p.z)) != r["loc"]:
		return false     # каждый вид живёт только в своей локации
	if terrain.in_wall(p.x, p.z, 20.0) or terrain.near_crevasse(p.x, p.z, 4.0):
		return false
	if terrain.normal_at(p.x, p.z).y < r.get("flat", 0.0):
		return false
	if terrain.height_at(p.x, p.z) > base_y + r.get("max_above", INF):
		return false
	if Vector2(p.x, p.z).distance_to(Vector2(village.x, village.z)) < r.get("away", 0.0):
		return false
	return true

func _plan(c: Vector2i) -> Array:
	if _plans.has(c):
		return _plans[c]
	var list := []
	var rect := chunk_rect(c)
	for kind in SPAWNS:
		var r := _rule(kind, c)
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([WORLD_SEED, c.x, c.y, kind])
		if rng.randf() >= r.get("chance", 0.0):
			continue
		# центр стада — первое подходящее место в чанке
		var center := Vector3.INF
		for i in 16:
			var p := Vector3(rng.randf_range(rect.position.x, rect.end.x), 0, rng.randf_range(rect.position.y, rect.end.y))
			if _place_ok(p, r):
				center = p
				break
		if center == Vector3.INF:
			continue
		var cnt: Vector2i = r.get("count", Vector2i(1, 1))
		var want := rng.randi_range(cnt.x, cnt.y)
		var sp: float = r.get("spread", 20.0)
		var tries := 0
		var got := 0
		while got < want and tries < want * 8:
			tries += 1
			var p := center if got == 0 else center + Vector3(rng.randf_range(-sp, sp), 0, rng.randf_range(-sp, sp))
			if got > 0 and not _place_ok(p, r):
				continue
			list.append([kind, p, rng.randi(), true, false])
			got += 1
	for f in FIXED:
		if chunk_of(f[1]) == c:
			list.append([f[0], f[1], hash([WORLD_SEED, "fixed", f[1]]), true, false])
	_plans[c] = list
	return list

# ---------------- оживление ----------------

func _process(delta: float) -> void:
	if terrain == null:
		return
	_tick -= delta
	if _tick <= 0.0:
		_tick = TICK
		_refresh()
	if _queue.size() > 0:
		var q: Array = _queue.pop_front()
		var c: Vector2i = q[0]
		var e: Array = q[1]
		if not _active.has(c):
			e[4] = false
		elif e[3] and makers.has(e[0]):
			var node: Node3D = makers[e[0]].call(e[1], e[2])
			_active[c].append([e, node])
			# если существо убрали не мы (убили) — больше не появится
			node.tree_exiting.connect(func() -> void:
				e[4] = false
				if not node.has_meta("despawn"):
					e[3] = false)
			spawned.emit(e[0], node)

## Проходы завалило: внизу никого не держим, даже если кто-то гнался за героем.
func clear_below(l: int) -> void:
	loc_now = l
	for c in _active:
		for pair in _active[c].duplicate():
			var n: Node3D = pair[1] if is_instance_valid(pair[1]) else null
			if n and terrain.location_at(n.global_position.x, n.global_position.z) < l:
				_remove(pair[0][0], n)
				_active[c].erase(pair)

func _remove(kind: String, n: Node3D) -> void:
	n.set_meta("despawn", true)
	despawned.emit(kind, n)
	n.queue_free()

func _near_heroes(c: Vector2i, r: int) -> bool:
	for h in heroes:
		if not is_instance_valid(h):
			continue
		var hc := chunk_of(h.global_position)
		if absi(hc.x - c.x) <= r and absi(hc.y - c.y) <= r:
			return true
	return false

func _node_near_hero(n: Node3D) -> bool:
	for h in heroes:
		if is_instance_valid(h) and h.global_position.distance_to(n.global_position) < SIZE * KEEP_R:
			return true
	return false

func _refresh() -> void:
	# новые чанки рядом с героями
	for h in heroes:
		if not is_instance_valid(h):
			continue
		var hc := chunk_of(h.global_position)
		for dz in range(-ACTIVE_R, ACTIVE_R + 1):
			for dx in range(-ACTIVE_R, ACTIVE_R + 1):
				var c := Vector2i(hc.x + dx, hc.y + dz)
				if c.x < 0 or c.y < 0 or c.x >= N or c.y >= N or _active.has(c):
					continue
				_active[c] = []
	# кого ещё нет: появляются, только когда их локация загружена и не закрыта
	for c in _active:
		for e in _plan(c):
			if e[4] or not e[3]:
				continue
			var l: int = terrain.location_at(e[1].x, e[1].z)
			if l < loc_now or (loc_ready.is_valid() and not loc_ready.call(l, e[1])):
				continue
			e[4] = true
			_queue.append([c, e])
	# ближних к герою рождаем первыми
	if _queue.size() > 1 and is_instance_valid(heroes[0]):
		var hp: Vector3 = heroes[0].global_position
		_queue.sort_custom(func(a: Array, b: Array) -> bool:
			return Vector2(a[1][1].x - hp.x, a[1][1].z - hp.z).length_squared() < Vector2(b[1][1].x - hp.x, b[1][1].z - hp.z).length_squared())
	# старые чанки, от которых все ушли
	for c in _active.keys():
		if _near_heroes(c, KEEP_R):
			continue
		# кто-то из чанка погнался за героем далеко от дома — весь чанк пока не трогаем
		var busy := false
		for pair in _active[c]:
			# обиженный олень (его ударили) ждёт вечера — тоже не убираем
			if is_instance_valid(pair[1]) and (_node_near_hero(pair[1]) or pair[1].get("grudge") != null):
				busy = true
				break
		if busy:
			continue
		for pair in _active[c]:
			var n: Node3D = pair[1]
			if not is_instance_valid(n):
				continue
			_remove(pair[0][0], n)
		_active.erase(c)
	if OS.has_environment("CHUNKLOG"):
		print("chunks active=", _active.size(), " deer alive=", alive("deer").size(), " deer total=", total("deer"), " hero chunk=", chunk_of(heroes[0].global_position))
