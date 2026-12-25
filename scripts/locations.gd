extends Node3D
## Загрузка мира кусками. Вся гора грубо есть всегда (terrain.build) и силуэты лесов тоже; подробная земля,
## деревья, лёд, ветки и ягоды ставятся плитками 200 × 200 м вокруг героев (PLACE_R) и убираются, когда все ушли (DROP_R).
##   • плитка готовится в потоках: земля её и восьми соседей (GEN) → что на ней стоит (PLAN) → в мир мелкими делами (PLACE);
##   • что стоит на плитке, зависит только от зерна и номера плитки — у всех игроков одинаково, в каком бы порядке ни ходили;
##   • ветки, ягоды, озёра, волны ставятся один раз и остаются, пока открыта локация (собранное и сломанное не вернётся);
##   • первый живой герой дошёл до черты у конца прохода — все вместе в новой локации (main.gd их переносит),
##     проходы заваливает льдом, нижняя локация выключается.
## В мультиплеере: герои — все игроки, плитки грузятся вокруг каждого; решает хост, зерно мира у всех одно.

signal entered(loc: int)
signal sealed(wall: int, at: Vector3)
signal loaded(loc: int)

enum { OFF, TILES, PLAN, PLACE, READY, GONE }
enum { IDLE, S_PREP, S_GEN, S_PLAN, S_PLACE, S_WALL, S_FAR }
const IceWall := preload("res://scripts/icewall.gd")
const Kingdom := preload("res://scripts/icekingdom.gd")
const BUDGET_US := 2500        # сколько микросекунд за кадр можно тратить на расстановку
const PLACE_R := 520.0         # на таком расстоянии от героя плитки становятся подробными
const DROP_R := 760.0          # а на таком — снова грубыми
const BATCH := 3               # сколько плиток готовить за раз
const WALL_PREP := 650.0       # за сколько до стены готовить следующую стену

var terrain: Node3D
var heroes: Array = []
var fuel: Node3D
var hazards: Node3D
var berries: Node3D             # ягоды на кустах (ставит main.gd)
var on_tile: Callable          # что ещё поставить на плитке (main.gd): (плитка)
var on_kingdom: Callable       # появилось Царство льда
var anchor := Vector3.INF      # ещё одно место, где земля нужна всегда (точка возрождения)
var busy_budget := 0           # > 0 — столько микросекунд за кадр (экран загрузки, сценка)
var state := []                # локация: OFF — ещё не нужна, READY — стоит (хотя бы плитки рядом), GONE — выключена
var walls := {}                # номер стены → узел
var current := 0               # локация, где сейчас все
var kingdom: Node3D
var placed := {}               # плитка → [узел с деревьями] — подробная и стоит в мире
var _once := {}                # плитки, на которых ветки, озёра и прочее уже поставлены
var _far := {}                 # [локация, плитка] → 1 — силуэты по грубой земле, 2 — по подробной
var _far_todo := -1            # до какой локации силуэты уже все
var _roots := {}
var _prep := {}                # локация → подготовленное (ветки, план Царства льда)
var _gen := {}                 # плитка → посчитанная земля, которая ждёт своей очереди
var _stage := IDLE
var _task := -1
var _group_task := false
var _p := PackedInt32Array()   # плитки, которые ставим
var _g := PackedInt32Array()   # плитки, которым считаем землю
var _out := []
var _prep_l := -1
var _wall: Node3D
var _wall_i := -1
var _jobs := []
var _jobs_i := 0
var _trash := []
var _rest_until := 0
var _force := -1               # проверки: грузить всю эту локацию
var far_from := 99             # продолжили игру: силуэты леса нужны и ниже, с этой локации
var _far_left := {}            # локация → плитки без силуэтов

var loot: Node3D               # вещи-лут
var bunnies: Node3D            # зайчики Снежного леса (scripts/bunnies.gd)
var traps: Node3D              # капканы Снежного леса (scripts/traps.gd)

func setup(tr: Node3D, hs: Array, fu: Node3D, hz: Node3D) -> void:
	terrain = tr
	heroes = hs
	fuel = fu
	hazards = hz
	state.resize(terrain.loc_count())
	state.fill(OFF)
	# земля, посчитанная заранее, пока игрок был в меню
	for t: int in terrain.pre_tiles:
		_gen[t] = terrain.pre_tiles[t]
		_keep(t, _gen[t])
	terrain.pre_tiles = {}

func _process(_dt: float) -> void:
	if terrain == null:
		return
	if not _unload_q.is_empty() and _stage == IDLE:
		_unload(_unload_q.pop_front())
	if not _step(false) and not _trash.is_empty():
		# выключенное убираем понемногу
		var end := Time.get_ticks_usec() + 1500
		while not _trash.is_empty() and Time.get_ticks_usec() < end:
			var n = _trash.pop_back()
			if is_instance_valid(n):
				n.free()
	_watch()

## Выход из игры: дождаться потоков, иначе они читают уже удалённое.
func _exit_tree() -> void:
	_wait()

# ---------------- что грузить ----------------

func _points() -> Array:
	var out := []
	for h in heroes:
		if is_instance_valid(h):
			out.append(h.global_position)
	if anchor != Vector3.INF and not out.is_empty():
		out.append(anchor)
	return out

func _dist(t: int, p: Vector3) -> float:
	var o: Vector2 = terrain.tile_org(t)
	return Vector2(maxf(0.0, absf(p.x - o.x - 100.0) - 100.0), maxf(0.0, absf(p.z - o.y - 100.0) - 100.0)).length()

## Как далеко плитка от ближайшего героя (у точки возрождения нужна только земля под ногами).
func _near(t: int) -> float:
	var best := INF
	var ps := _points()
	for i in ps.size():
		var d := _dist(t, ps[i])
		if i == heroes.size() and d > 60.0:
			continue
		best = minf(best, d)
	return best

func _open(t: int) -> bool:
	var ls: PackedInt32Array = terrain.tile_locs[t]
	return ls[ls.size() - 1] >= current

## Ближайшие плитки, которых ещё нет: [[расстояние, плитка], ...]
func _missing(r: float) -> Array:
	var out := []
	for t: int in terrain.NTX * terrain.NTZ:
		if placed.has(t) or not _open(t):
			continue
		if _force >= 0:
			if terrain.loc_tiles(_force).has(t):
				out.append([0.0, t])
			continue
		var d := _near(t)
		if d < r:
			out.append([d, t])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	return out

func _around(t: int) -> Array:
	var out := []
	var cx: int = t % terrain.NTX
	var cz: int = t / terrain.NTX
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			if cx + dx >= 0 and cx + dx < terrain.NTX and cz + dz >= 0 and cz + dz < terrain.NTZ:
				out.append((cz + dz) * terrain.NTX + cx + dx)
	return out

func _wall_wanted() -> int:
	for k in range(current, terrain.WALLS.size()):
		if walls.has(k):
			continue
		if k <= maxi(current, _force):
			return k
		for p in _points():
			if terrain.wall_s(k - 1, p.x, p.z) < WALL_PREP and k - 1 <= current:
				return k
	return -1

## Земля и деревья вокруг точки уже стоят?
func near_ready(p: Vector3, r := 220.0) -> bool:
	for t: int in terrain.NTX * terrain.NTZ:
		if not placed.has(t) and _open(t) and _dist(t, p) < r:
			return false
	return true

## Какая часть плиток вокруг готова (для экрана загрузки).
func progress(p: Vector3, r: float) -> float:
	var all := 0.0
	var ok := 0.0
	for t: int in terrain.NTX * terrain.NTZ:
		if _open(t) and _dist(t, p) < r:
			all += 1.0
			ok += 1.0 if placed.has(t) else 0.0
	return ok / maxf(1.0, all)

# ---------------- шаги загрузки ----------------

func _busy() -> bool:
	if _task < 0:
		return false
	return not (WorkerThreadPool.is_group_task_completed(_task) if _group_task else WorkerThreadPool.is_task_completed(_task))

func _wait() -> void:
	if _task < 0:
		return
	if _group_task:
		WorkerThreadPool.wait_for_group_task_completion(_task)
	else:
		WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1

func _go(f: Callable, n := -1, high := false) -> void:
	_group_task = n >= 0
	# в игре занимаем не все ядра, чтобы не дёргалось
	_task = WorkerThreadPool.add_group_task(terrain.gated(f), n, terrain.THREADS, high) if n >= 0 else WorkerThreadPool.add_task(f, high)

func _choose(now: bool) -> bool:
	var miss := _missing(PLACE_R)
	var wl := _wall_wanted()
	if wl >= 0 and (miss.is_empty() or miss[0][0] > 200.0):
		_stage = S_WALL
		_wall_i = wl
		_wall = IceWall.new()
		add_child(_wall)
		_wall.setup(terrain, wl)
		walls[wl] = _wall
		_go(_wall.compute, -1, now)
		return true
	if not miss.is_empty():
		_p = PackedInt32Array()
		for q in miss:
			if _p.size() < (BATCH * 3 if now else BATCH):
				_p.append(q[1])
		for t in _p:
			for l in terrain.tile_locs[t]:
				if l >= current and not _prep.has(l):
					_prep_l = l
					_stage = S_PREP
					_out = [null]
					_go(_prep_task, -1, now)
					return true
		_start_gen(now)
		return true
	return _start_far(now)

func _prep_task() -> void:
	terrain.prep_nature(_prep_l)
	_out[0] = {"fuel": _by_tile(fuel.plan(_prep_l)), "king": Kingdom.plan(terrain, _prep_l) if terrain.is_ice_kingdom(_prep_l) else {}}

func _by_tile(pts: Array) -> Dictionary:
	var out := {}
	for p: Vector2 in pts:
		var t: int = terrain.tile_at(p.x, p.y)
		if not out.has(t):
			out[t] = []
		out[t].append(p)
	return out

func _start_gen(now: bool) -> void:
	var need := {}
	for t in _p:
		if not _gen.has(t):
			need[t] = true
		for q: int in _around(t):
			if terrain.tiles[q] == null and not _gen.has(q):
				need[q] = true
	_g = PackedInt32Array(need.keys())
	_out = []
	_out.resize(_g.size())
	_stage = S_GEN
	if _g.size() > 0:
		_go(func(i: int) -> void: _out[i] = terrain._gen_tile(_g[i]), _g.size(), now)

func _keep(t: int, d: Array) -> void:
	terrain.tiles[t] = d[0]
	if d[1] != null:
		terrain.tiles_pre[t] = d[1]

func _plan_task(i: int) -> void:
	var t := _p[i]
	var by := {}
	for l in terrain.tile_locs[t]:
		if l < current or not _prep.has(l):
			continue
		var nat: Array = terrain.plan_tile(l, t, true)
		var q := {"nature": nat}
		if not _once.has(t):
			var f: Array = fuel.plan_tile(l, t, nat)
			f.append_array(_prep[l].fuel.get(t, []))
			q["fuel"] = f
			q["berries"] = berries.plan(nat, Rect2(terrain.tile_org(t), Vector2.ONE * terrain.TILE_M).grow(-berries.GAP * 0.1), terrain.is_snow_forest(l)) if berries else []
			q["traps"] = traps.plan_tile(l, t, nat, f, q["berries"], loot.plan_packs(l)) if traps != null and loot != null and terrain.is_snow_forest(l) else []
			q["bunnies"] = bunnies.plan_tile(l, t, nat) if bunnies != null else []
			q["king"] = Kingdom.plan_tile(terrain, _prep[l].king, t) if not _prep[l].king.is_empty() else {}
		by[l] = q
	_out[i] = by

## Один шаг. Возвращает, было ли чем заняться.
func _step(now: bool) -> bool:
	match _stage:
		IDLE:
			# всё стоит — ищем новое 5 раз в секунду, а не каждый кадр
			if not now and Time.get_ticks_msec() < _rest_until:
				return false
			if _choose(now):
				return true
			_rest_until = Time.get_ticks_msec() + 200
			return false
		S_PREP:
			if not now and _busy():
				return true
			_wait()
			_prep[_prep_l] = _out[0]
			_stage = IDLE
		S_GEN:
			if not now and _busy():
				return true
			_wait()
			for i in _g.size():
				_gen[_g[i]] = _out[i]
				_keep(_g[i], _out[i])
			_out = []
			_out.resize(_p.size())
			_stage = S_PLAN
			_go(_plan_task, _p.size(), now)
		S_PLAN:
			if not now and _busy():
				return true
			_wait()
			_make_jobs()
			_stage = S_PLACE
		S_WALL:
			if not now and _busy():
				return true
			_wait()
			_jobs = _wall.jobs()
			_jobs_i = 0
			_stage = S_PLACE
		S_FAR:
			if not now and _busy():
				return true
			_wait()
			_jobs = []
			_jobs_i = 0
			for i in _p.size():
				var t := _p[i]
				var plan: Array = _out[i]
				_jobs.append(func() -> void:
					if not _far.has([_prep_l, t]):
						_far[[_prep_l, t]] = 1
						terrain.far_job(_prep_l, t, plan)
						if _prep_l < current:
							terrain.far_alone(t))
			_stage = S_PLACE
		S_PLACE:
			var end := Time.get_ticks_usec() + (1000000 if now else maxi(BUDGET_US, busy_budget))
			while _jobs_i < _jobs.size() and Time.get_ticks_usec() < end:
				_jobs[_jobs_i].call()
				_jobs_i += 1
			if _jobs_i >= _jobs.size():
				_jobs = []
				_out = []
				_stage = IDLE
	return true

func _root(l: int) -> Node3D:
	if not _roots.has(l):
		var root := Node3D.new()
		root.name = "Локация%d" % (l + 1)
		add_child(root)
		_roots[l] = root
	return _roots[l]

func _make_jobs() -> void:
	_jobs = []
	_jobs_i = 0
	for i in _p.size():
		var t := _p[i]
		var d: Array = _gen[t]
		_gen.erase(t)
		_jobs.append(func() -> void: terrain.set_tile(t, d))
		var nodes := []
		for l: int in _out[i]:
			var q: Dictionary = _out[i][l]
			var tr := Node3D.new()
			_root(l).add_child(tr)
			nodes.append(tr)
			_jobs.append_array(terrain.nature_jobs(q.nature, tr))
			_jobs.append(func() -> void:
				if _far.get([l, t], 0) < 2:
					_far[[l, t]] = 2
					terrain.far_job(l, t, q.nature))
			if not q.has("fuel"):
				continue
			if not q.king.is_empty():
				if kingdom == null:
					kingdom = Kingdom.new()
					_root(l).add_child(kingdom)
					kingdom.setup(terrain, _prep[l].king)
					on_kingdom.call()
				_jobs.append_array(kingdom.tile_jobs(q.king))
			for p in q.fuel:
				_jobs.append(func() -> void: fuel.add_at(p, l))
			for xf in q.berries:
				_jobs.append(func() -> void: berries.add(xf, l))
			for bd in q.get("bunnies", []):
				_jobs.append(func() -> void: bunnies.add_at(bd, l))
			for sp in q.get("traps", []):
				_jobs.append(func() -> void: traps.add_at(sp, l))
			for c in terrain.crevasses:
				if c[6] == l and c[4] and terrain.tile_at(c[0].x, c[0].z) == t:
					_jobs.append(func() -> void: hazards.add_bridge(c))
		var first := not _once.has(t)
		_once[t] = true
		_jobs.append(func() -> void:
			if first:
				on_tile.call(t)
			placed[t] = nodes
			for l in terrain.far_trees:
				for n in terrain.far_trees[l].get(t, []):
					if l >= current:
						n.visibility_range_begin = n.get_meta("begin")
			for l in terrain.tile_locs[t]:
				if l >= current and state[l] == OFF:
					state[l] = READY
					loaded.emit(l))

# ---------------- силуэты лесов издалека ----------------

func _start_far(now: bool) -> bool:
	for l in range(mini(current, far_from), terrain.loc_count()):
		if not _far_left.has(l):
			var left := []
			var any := false
			for sp in terrain._specs(l):
				any = any or (sp[6] != "" and sp[1][0][1] > 0)
			for t: int in terrain.NTX * terrain.NTZ:
				if any and terrain.tile_locs[t].has(l):
					left.append(t)
			_far_left[l] = left
		var todo: Array = _far_left[l]
		while not todo.is_empty() and _far.has([l, todo[-1]]):
			todo.pop_back()
		if todo.is_empty():
			continue
		_prep_l = l
		if not _prep.has(l):
			_stage = S_PREP
			_out = [null]
			_go(_prep_task, -1, now)
			return true
		_p = PackedInt32Array()
		while _p.size() < 8 and not todo.is_empty():
			_p.append(todo.pop_back())
		_out = []
		_out.resize(_p.size())
		_stage = S_FAR
		_go(func(i: int) -> void: _out[i] = terrain.plan_tile(_prep_l, _p[i], false), _p.size(), now)
		return true
	return false

# ---------------- сразу, не глядя на плавность (проверки) ----------------

func load_now(l: int) -> void:
	_force = l
	while not _missing(0.0).is_empty() or not walls.has(l) and l < terrain.WALLS.size() or _stage != IDLE:
		_step(true)
	_force = -1

## Всё вокруг точки p — сразу.
func load_around(p: Vector3, r := PLACE_R) -> void:
	var was := heroes
	var mark := Node3D.new()
	add_child(mark)
	mark.global_position = p
	heroes = [mark]
	var loc: int = terrain.location_at(p.x, p.z)
	while not _missing(r).is_empty() or _stage != IDLE or (loc < terrain.WALLS.size() and not walls.has(loc) and loc == current):
		_step(true)
	heroes = was
	mark.free()

# ---------------- слежение за героями ----------------

var _unload_q := []           # выключить, когда закончится то, что грузится прямо сейчас
var _drop_t := 0.0
func _watch() -> void:
	var top := 0
	var any := false
	for h in heroes:
		if not is_instance_valid(h):
			continue
		any = true
		if not h.get("dead"):
			top = maxi(top, _passed(h.global_position))
			if top > current and first == null:
				first = h
	if any and top > current:
		advance(top)
	first = null
	while _stage == IDLE and not _unload_q.is_empty():
		_unload(_unload_q.pop_front())
	# ушли далеко — плитка снова грубая
	_drop_t -= get_process_delta_time()
	if any and _drop_t <= 0.0 and _stage == IDLE and _force < 0:
		_drop_t = 1.0
		for t: int in placed.keys():
			if not _open(t) or _near(t) > DROP_R:
				_drop(t)
				break

func _drop(t: int) -> void:
	_trash.append_array(placed[t])
	placed.erase(t)
	terrain.drop_tile(t)
	terrain.far_alone(t)

## Черта: за столько метров до выхода из прохода локация пройдена — чтобы не видеть, как впереди догружается.
## Белка на 0.42 толщины стены: черта на 9 м дальше неё, можно пробежать мимо и вернуться посмотреть.
const LINE := 6.0
var first: Node3D             # кто дошёл до черты первым (пока идёт advance)
func _passed(p: Vector3) -> int:
	var n := 0
	for k in terrain.WALLS.size():
		if terrain.wall_s(k, p.x, p.z) < -(terrain.WALL_T - LINE):
			n = k + 1
	return n

var hold_seal := false
func seal_now(k: int, loud := true) -> void:
	if walls.has(k) and not walls[k].sealed:
		var at: Vector3 = walls[k].seal(heroes[0].global_position)
		if loud:
			sealed.emit(k, at)

## Продолжаем сохранённую игру в локации l, у точки p: стены позади уже завалены, внизу только вид.
func start_at(l: int, p: Vector3) -> void:
	for k in l:
		var w := IceWall.new()
		add_child(w)
		w.setup(terrain, k)
		walls[k] = w
		w.compute()
		for j: Callable in w.jobs():
			j.call()
		w.seal(p)
		if k < l - 1:
			w.visual_only()
		state[k] = GONE
	current = l
	far_from = 0
	load_around(p, 130.0)

## Все герои теперь в локации l: завалить проходы позади и выключить всё ниже.
func advance(l: int) -> void:
	var was := current
	current = l
	for k in range(was, l):
		# в сценке входа обвал идёт в кадре — тогда она сама вызовет seal_now
		if not (hold_seal and k == l - 1):
			seal_now(k, k == l - 1)
		if k > 0 and walls.has(k - 1):
			walls[k - 1].visual_only()
		_unload_q.append(k)
	entered.emit(l)

func _unload(l: int) -> void:
	state[l] = GONE
	if _roots.has(l):
		_trash.append_array(_roots[l].get_children())
	if terrain.is_ice_kingdom(l):
		kingdom = null
	# деревья издалека — силуэтами с любого расстояния
	for t in terrain.far_trees.get(l, {}):
		for n in terrain.far_trees[l][t]:
			n.visibility_range_begin = 0.0
	fuel.drop(l)
	if berries:
		berries.drop(l)
	if bunnies:
		bunnies.drop(l)
	if loot:
		loot.drop(l)
	hazards.drop_bridges(l)
	for t in placed:
		placed[t] = placed[t].filter(func(n: Variant) -> bool: return is_instance_valid(n) and n.get_parent() != _roots.get(l))

## Есть ли под этой точкой настоящая земля со столкновениями.
func ground_ready(p: Vector3) -> bool:
	return terrain.ready_at(p.x, p.z)

func _physics_process(_dt: float) -> void:
	if terrain == null:
		return
	# земля ещё не готова (очень быстро пробежал) — держим героя на поверхности, чтобы не провалился
	for h in heroes:
		if not is_instance_valid(h) or h.flying:
			continue
		var p: Vector3 = h.global_position
		var g: float = terrain.height_at(p.x, p.z)
		if (p.y < g - 5.0 or (p.y < g and not ground_ready(p))) and not (ground_ready(p) and terrain.in_pit(p)):
			h.global_position.y = g + 0.3
			h.velocity.y = maxf(0.0, h.velocity.y)
