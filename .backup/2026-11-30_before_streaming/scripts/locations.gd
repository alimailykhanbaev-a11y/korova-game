extends Node3D
## Локации: какая загружена, какая выключена. Экранов загрузки нет.
##   • лагерь, поле с деревней охотников и вид всей горы есть всегда;
##   • в начале грузится только локация 0;
##   • герой вошёл в проход стены — следующая локация готовится в фоне (считается в потоках,
##     ставится в мир маленькими кусочками, чтобы игра не дёргалась);
##   • все герои прошли стену — проходы заваливает льдом, нижняя локация выключается:
##     остаётся только её вид издалека, ни столкновений, ни камней, ни веток, ни оленей.
## В мультиплеере: решает хост (heroes — все игроки), зерно мира у всех одно, поэтому мир одинаковый.

signal entered(loc: int)
signal sealed(wall: int, at: Vector3)
signal loaded(loc: int)

enum { OFF, TILES, PLAN, PLACE, READY, GONE }
const IceWall := preload("res://scripts/icewall.gd")
const Kingdom := preload("res://scripts/icekingdom.gd")
const BUDGET_US := 2500        # сколько микросекунд за кадр можно тратить на расстановку
const PREP_S := 130.0          # с какого расстояния до стены начинать готовить следующую локацию
                               # (лес считается секунд 15 — к выходу из прохода он и олени должны быть готовы)

var terrain: Node3D
var heroes: Array = []
var fuel: Node3D
var hazards: Node3D
var berries: Node3D             # ягоды на кустах (ставит main.gd)
var on_place: Callable         # что ещё поставить в локации (main.gd): (loc) -> void
var state := []
var walls := {}                # номер стены → узел
var current := 0               # локация, где сейчас все
var _roots := {}
var _want: Array[int] = []     # очередь на загрузку
var _cur := -1                 # что грузится прямо сейчас
var _tiles := PackedInt32Array()
var _res := []
var _task := -1
var _plan := []
var _fuel_pts := []
var _berry_pts := []
var _king := {}                # план Царства льда
var kingdom: Node3D
var _wall: Node3D
var _jobs := []
var _jobs_i := 0
var _trash := []
var _t0 := 0

func setup(tr: Node3D, hs: Array, fu: Node3D, hz: Node3D) -> void:
	terrain = tr
	heroes = hs
	fuel = fu
	hazards = hz
	state.resize(terrain.loc_count())
	state.fill(OFF)

## Загрузить сразу, не глядя на плавность (только в самом начале и для проверок).
func load_now(l: int) -> void:
	want(l)
	while not _want.is_empty() or _cur >= 0:
		_step(true)

func want(l: int) -> void:
	if l >= 0 and l < state.size() and state[l] == OFF and not _want.has(l) and l != _cur:
		_want.append(l)

func _process(_dt: float) -> void:
	if terrain == null:
		return
	if not _want.is_empty() or _cur >= 0:
		_step(false)
	elif not _trash.is_empty():
		# выключенное убираем понемногу
		var end := Time.get_ticks_usec() + 1500
		while not _trash.is_empty() and Time.get_ticks_usec() < end:
			var n = _trash.pop_back()
			if n is int:
				terrain.drop_tile(n)
			elif is_instance_valid(n):
				n.free()
	_watch()

# ---------------- загрузка ----------------

func _step(now: bool) -> void:
	if _cur < 0:
		_cur = _want.pop_front()
		_t0 = Time.get_ticks_msec()
		state[_cur] = TILES
		_tiles = PackedInt32Array()
		for t in terrain.loc_tiles(_cur):
			if not terrain.bodies.has(t):
				_tiles.append(t)
		_res = []
		_res.resize(_tiles.size())
		# в игре занимаем не все ядра, чтобы не дёргалось
		_task = WorkerThreadPool.add_group_task(_tile_task, _tiles.size(), -1 if now else 3, now)
		return
	match state[_cur]:
		TILES:
			if not now and not WorkerThreadPool.is_group_task_completed(_task):
				return
			WorkerThreadPool.wait_for_group_task_completion(_task)
			for i in _tiles.size():
				terrain.tiles[_tiles[i]] = _res[i][0]
			state[_cur] = PLAN
			_wall = null
			if _cur < terrain.WALLS.size() and not walls.has(_cur):
				_wall = IceWall.new()
				add_child(_wall)
				_wall.setup(terrain, _cur)
				walls[_cur] = _wall
			_task = WorkerThreadPool.add_task(_plan_task, now)
		PLAN:
			if not now and not WorkerThreadPool.is_task_completed(_task):
				return
			WorkerThreadPool.wait_for_task_completion(_task)
			_make_jobs()
			state[_cur] = PLACE
		PLACE:
			var end := Time.get_ticks_usec() + (1000000 if now else BUDGET_US)
			while _jobs_i < _jobs.size() and Time.get_ticks_usec() < end:
				_jobs[_jobs_i].call()
				_jobs_i += 1
			if _jobs_i >= _jobs.size():
				_jobs = []
				_res = []
				_plan = []
				state[_cur] = READY
				print("локация ", _cur + 1, " загружена за ", Time.get_ticks_msec() - _t0, " мс")
				var l := _cur
				_cur = -1
				loaded.emit(l)

func _tile_task(i: int) -> void:
	_res[i] = terrain._gen_tile(_tiles[i])

func _plan_task() -> void:
	_plan = terrain.plan_nature(_cur)
	_fuel_pts = fuel.plan(_cur, _plan)
	_berry_pts = berries.plan(_plan) if berries else []
	_king = Kingdom.plan(terrain, _cur) if terrain.is_ice_kingdom(_cur) else {}
	if _wall:
		_wall.compute()

func _make_jobs() -> void:
	_jobs = []
	_jobs_i = 0
	var l := _cur
	var root := Node3D.new()
	root.name = "Локация%d" % (l + 1)
	add_child(root)
	_roots[l] = root
	# сначала ближние к героям плитки: земля под ногами важнее
	var order := range(_tiles.size())
	var hp: Vector3 = heroes[0].global_position if not heroes.is_empty() else Vector3.ZERO
	order.sort_custom(func(a: int, b: int) -> bool: return _tile_d(a, hp) < _tile_d(b, hp))
	for i: int in order:
		_jobs.append(func() -> void: terrain.set_tile(_tiles[i], _res[i]))
	if _wall:
		_jobs.append_array(_wall.jobs())
	_jobs.append_array(terrain.nature_jobs(l, _plan, root))
	if not _king.is_empty():
		kingdom = Kingdom.new()
		root.add_child(kingdom)
		kingdom.setup(terrain, _king)
		_jobs.append_array(kingdom.jobs())
	for p in _fuel_pts:
		_jobs.append(func() -> void: fuel.add_at(p, l))
	for xf in _berry_pts:
		_jobs.append(func() -> void: berries.add(xf, l))
	for c in terrain.crevasses:
		if c[6] == l and c[4]:
			_jobs.append(func() -> void: hazards.add_bridge(c))
	_jobs.append(func() -> void: on_place.call(l))

func _tile_d(i: int, p: Vector3) -> float:
	var o: Vector2 = terrain.tile_org(_tiles[i])
	return Vector2(o.x + 100.0 - p.x, o.y + 100.0 - p.z).length_squared()

# ---------------- слежение за героями ----------------

func _watch() -> void:
	var lowest: int = terrain.loc_count()
	var any := false
	for h in heroes:
		if not is_instance_valid(h):
			continue
		any = true
		var p: Vector3 = h.global_position
		var l: int = terrain.location_at(p.x, p.z)
		lowest = mini(lowest, _passed(p))
		if l < terrain.loc_count():
			want(l) if l >= current else null
		if l < terrain.WALLS.size() and terrain.wall_s(l, p.x, p.z) < PREP_S:
			want(l + 1)
	if any and lowest > current:
		advance(lowest)

## Сколько стен герой прошёл целиком (вышел из прохода с той стороны).
func _passed(p: Vector3) -> int:
	var n := 0
	for k in terrain.WALLS.size():
		if terrain.wall_s(k, p.x, p.z) < -(terrain.WALL_T + 14.0):
			n = k + 1
	return n

## Все герои теперь в локации l: завалить проходы позади и выключить всё ниже.
func advance(l: int) -> void:
	var was := current
	current = l
	want(l)
	for k in range(was, l):
		if walls.has(k) and not walls[k].sealed:
			var at: Vector3 = walls[k].seal(heroes[0].global_position)
			if k == l - 1:
				sealed.emit(k, at)
		if k > 0 and walls.has(k - 1):
			walls[k - 1].visual_only()
		_unload(k)
	entered.emit(l)

func _unload(l: int) -> void:
	# ещё не начинала грузиться — и не надо
	_want.erase(l)
	if state[l] == OFF:
		state[l] = GONE
		return
	if _cur == l:
		# пролетел насквозь, не дождавшись: догружаем и сразу выключаем
		loaded.connect(func(x: int) -> void:
			if x == l:
				_unload(l), CONNECT_ONE_SHOT)
		return
	state[l] = GONE
	var keep := {}
	for k in range(current, state.size()):
		for t in terrain.loc_tiles(k):
			keep[t] = true
	for t in terrain.loc_tiles(l):
		if not keep.has(t):
			_trash.append(t)
	if _roots.has(l):
		_trash.append_array(_roots[l].get_children())
	# деревья издалека — силуэтами с любого расстояния
	for n in terrain.far_trees.get(l, []):
		n.visibility_range_begin = 0.0
	fuel.drop(l)
	if berries:
		berries.drop(l)
	hazards.drop_bridges(l)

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
		if p.y < g - 5.0 or (p.y < g and not ground_ready(p)):
			h.global_position.y = g + 0.3
			h.velocity.y = maxf(0.0, h.velocity.y)
