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
## flat — насколько ровное место (1 — идеально ровно); max_above — не выше деревни на столько м;
## away — не ближе к деревне, м; z_min/z_max — полоса карты с севера на юг (вершина z = 0);
## spread — как далеко друг от друга стоят звери одного стада, м.
var SPAWNS := {
	"deer": {"chance": 1.0, "count": Vector2i(1, 2), "flat": 0.9, "max_above": 260.0,
		"away": 120.0, "z_min": -200.0, "z_max": 1720.0, "spread": 30.0},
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
	if terrain.ring_s(p.x, p.z) < 25.0:
		return false     # за ледяной стеной оленей нет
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
			list.append([kind, p, rng.randi(), true])
			got += 1
	for f in FIXED:
		if chunk_of(f[1]) == c:
			list.append([f[0], f[1], hash([WORLD_SEED, "fixed", f[1]]), true])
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
		if _active.has(c) and e[3] and makers.has(e[0]):
			var node: Node3D = makers[e[0]].call(e[1], e[2])
			_active[c].append([e, node])
			# если существо убрали не мы (убили) — больше не появится
			node.tree_exiting.connect(func() -> void:
				if not node.has_meta("despawn"):
					e[3] = false)
			spawned.emit(e[0], node)

## Проходы завалило: внизу никого не держим, даже если кто-то гнался за героем.
func clear_all() -> void:
	_queue.clear()
	for c in _active.keys():
		for pair in _active[c]:
			if is_instance_valid(pair[1]):
				pair[1].set_meta("despawn", true)
				despawned.emit(pair[0][0], pair[1])
				pair[1].queue_free()
	_active.clear()

func _near_heroes(c: Vector2i, r: int) -> bool:
	for h in heroes:
		if not is_instance_valid(h) or _beyond(h, c):
			continue
		var hc := chunk_of(h.global_position)
		if absi(hc.x - c.x) <= r and absi(hc.y - c.y) <= r:
			return true
	return false

## Герой за ледяной стеной, а чанк снаружи: там никого не держим, сверху это просто вид.
func _beyond(h: Node3D, c: Vector2i) -> bool:
	if terrain.ring_s(h.global_position.x, h.global_position.z) > -terrain.WALL_T - 13.0:
		return false
	var m := chunk_rect(c).get_center()
	return terrain.ring_s(m.x, m.y) > 0.0

func _node_near_hero(n: Node3D) -> bool:
	for h in heroes:
		if is_instance_valid(h) and terrain.ring_s(h.global_position.x, h.global_position.z) > -60.0 and h.global_position.distance_to(n.global_position) < SIZE * KEEP_R:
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
				if c.x < 0 or c.y < 0 or c.x >= N or c.y >= N or _active.has(c) or _beyond(h, c):
					continue
				_active[c] = []
				# ближние к герою рождаем первыми
				for e in _plan(c):
					if dx == 0 and dz == 0:
						_queue.push_front([c, e])
					else:
						_queue.push_back([c, e])
	# старые чанки, от которых все ушли
	for c in _active.keys():
		if _near_heroes(c, KEEP_R):
			continue
		# кто-то из чанка погнался за героем далеко от дома — весь чанк пока не трогаем
		var busy := false
		for pair in _active[c]:
			if is_instance_valid(pair[1]) and _node_near_hero(pair[1]):
				busy = true
				break
		if busy:
			continue
		for pair in _active[c]:
			var n: Node3D = pair[1]
			if not is_instance_valid(n):
				continue
			n.set_meta("despawn", true)
			despawned.emit(pair[0][0], n)
			n.queue_free()
		_active.erase(c)
	if OS.has_environment("CHUNKLOG"):
		print("chunks active=", _active.size(), " deer alive=", alive("deer").size(), " deer total=", total("deer"), " hero chunk=", chunk_of(heroes[0].global_position))
