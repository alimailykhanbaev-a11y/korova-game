extends Node3D
const NO_FRIENDS := 0xFFFFFFFF ^ 256   # лучи без тел друзей по сети (hero.gd FRIEND_LAYER)
## Царство льда: застывшие ледяные волны, шпили, мосты через провалы, озёра с тонким льдом, сосульки
## и вмёрзшие вещи. Где лёд и где снег, озёра, провалы и места вещей — terrain.gd «Царство льда».
## Скольжение героя — hero.gd (_ice_move), огонь на льду — brazier.gd (_melt).
## План (plan) считается в потоке вместе с локацией, в мир ставится мелкими делами (jobs).

signal toast(text: String)
signal noise(at: Vector3, r: float)    # треск и пролом льда: йети слышит (main.gd → yeti.gd hear)
# по сети (scripts/net_world.gd): моё действие во льду видят все; net_* — то же, но от другого игрока
signal ice_broken(at: Vector3, r: float)
signal icicle_shaken(at: Vector3)
signal block_hit(at: Vector3)
var loot_cb: Callable          # если задан — глыба отдаёт выпавшее ему (at: Vector3), а не кладёт деревяшки сама (общий список предметов)
var _net_in := false

const Blob := preload("res://scripts/blob.gd")
const Trees := preload("res://scripts/trees.gd")
const WAVES := 250             # застывших волн
const SPIRES := 850            # кустов шпилей
const CELL := 160.0
const HEX := 1.1               # ячейка льда озера (только для столкновений, её не видно)
const CRACK_R := 1.5           # лёд трескается вокруг ног в этом круге
const STAND_S := 2.5           # сколько секунд треснувший лёд держит, если не сходить с него
const HOLE_R := 1.9
const HOLE_PX := 0.1           # точность карты проломов, м
const BLOCK_HITS := 3
const BLOCK_LOOT := 3          # охапок деревяшек в глыбе (когда появятся полезные вещи — класть их, см. _drop_loot)
const ICICLE_DMG := 30.0
const ICICLE_SHAKE := 0.0      # дрожи нет: срывается сразу (11.12.2026)
const ICICLE_G := 16.0         # ускорение падения
const WATER_COLD := 0.5        # какую долю тепла отнимает падение в воду

const SND_CRACK := [preload("res://assets/sounds/ice_crack1.ogg"), preload("res://assets/sounds/ice_crack2.ogg"), preload("res://assets/sounds/ice_crack3.ogg")]
const SND_ICICLE := [preload("res://assets/sounds/icicle1.ogg"), preload("res://assets/sounds/icicle2.ogg"), preload("res://assets/sounds/icicle3.ogg")]
const SND_SPLASH := preload("res://assets/sounds/ice_splash.ogg")

var terrain: Node3D
var hero: CharacterBody3D
var survival: Node
var brazier: Node3D
var ice_mat: ShaderMaterial
var lake_sh := preload("res://scripts/lake_ice.gdshader")
var crack_sh := preload("res://scripts/lake_crack.gdshader")
var crack_tex: NoiseTexture2D
var fuel: Node3D
var _blocks := []              # глыбы: [узел, тело, середина, ударов, озеро]
var _floes := []               # плавающие льдины: [узел, высота воды, фаза]
var _patch: Array = []         # трещина, на которой сейчас стоит герой
var _off_t := 0.0              # сколько герой не касался льда
var _mercy := 0.0              # только что выбрался из воды — лёд пока не ломается
var shadow_mat := StandardMaterial3D.new()
var water_mat := StandardMaterial3D.new()
var _p := {}
var _lakes := []               # [L, тело, мультимеш, [плитки]]
var _icicles := {}             # клетка 24 м → [[точка, длина, мультимеш, номер, состояние, таймер], ...]
var _falling := []             # [узел, скорость, длина]
var _icicle_mesh: ArrayMesh

# ---------------- план (в потоке) ----------------

## Один раз на локацию: формы и места (по грубой земле — у всех игроков одинаково). Сами волны, шпили и мосты
## ставятся на землю уже по плиткам (plan_tile).
static func plan(tr: Node3D, l: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([9753, tr.world_seed])
	var out := {"wave_mesh": [], "spire_mesh": [], "at": {}}      # at: плитка → {"waves": [...], ...}
	var put := func(kind: String, x: float, z: float, what: Variant) -> void:
		var t: int = tr.tile_at(x, z)
		if not out.at.has(t):
			out.at[t] = {"waves": [], "spires": [], "bridges": [], "lakes": [], "relics": [], "ladders": []}
		out.at[t][kind].append(what)
	for k in 7:
		out.wave_mesh.append(_wave(k))
	for k in 5:
		out.spire_mesh.append(_spire(k))
	var r: Rect2 = tr.loc_rect(l)
	# волны: поперёк склона, гребнем вниз, будто катились с горы и замёрзли
	var tries := 0
	var waves := []
	while waves.size() < WAVES and tries < WAVES * 30:
		tries += 1
		var p: Vector2 = tr._king_spot(rng, r, 48.0)
		if p == Vector2.INF:
			break
		var n: Vector3 = tr.coarse_normal(p.x, p.y)
		if n.y < 0.80 or tr.near_crevasse(p.x, p.y, 34.0) or tr.in_lake(p.x, p.y, 40.0):
			continue
		var ok := true
		for w: Vector2 in waves:
			if w.distance_squared_to(p) < 52.0 * 52.0:
				ok = false
				break
		for q: Vector2 in tr.relics:
			if q.distance_squared_to(p) < 40.0 * 40.0:
				ok = false
		if not ok:
			continue
		waves.append(p)
		put.call("waves", p.x, p.y, [rng.randi() % 7, p, atan2(n.x, n.z) + rng.randf_range(-0.5, 0.5)])
	# шпили — кустами
	tries = 0
	var cnt := 0
	while cnt < SPIRES and tries < SPIRES * 12:
		tries += 1
		var p: Vector2 = tr._king_spot(rng, r, 24.0)
		if p == Vector2.INF:
			break
		if tr.n_col.get_noise_2d(p.x * 0.35, p.y * 0.35) < -0.1 or tr.near_crevasse(p.x, p.y, 5.0) or tr.in_lake(p.x, p.y, 4.0):
			continue
		cnt += 1
		put.call("spires", p.x, p.y, p)
	# мосты через провалы
	for c in tr.crevasses:
		if c[6] != l:
			continue
		var along: Vector3 = c[1]
		var perp := Vector3(-along.z, 0, along.x)
		for t: float in ([-0.28, 0.02, 0.3] if c[2] > 120.0 else [-0.2, 0.22]):
			var tt: float = t * c[2] + rng.randf_range(-5.0, 5.0)
			var mid: Vector3 = c[0] + along * tt + perp * sin(tt * 0.11) * 1.8
			var taper := 1.0 - pow(absf(tt) / (c[2] * 0.5), 4.0)
			var half: float = c[3] * taper + 4.2
			put.call("bridges", mid.x, mid.z, [mid + perp * half, mid - perp * half, 1.0])
	# мосты через ущелья
	for k in tr.gorge_bridges.size():
		for i in tr.gorge_bridges[k]:
			var e: Array = tr.gorge_ends(k, tr.gorge_bridges[k][i])
			var mid: Vector3 = (e[0] + e[1]) * 0.5
			put.call("bridges", mid.x, mid.z, [e[0], e[1], 1.5])      # длинные мосты пошире
	# верёвочные лестницы: только с той стороны, откуда пришли (юг), — упал, вылез обратно и проходи сам
	for k in tr.gorge_bridges.size():
		for i in tr.gorge_bridges[k]:
			var gx: float = tr.gorge_bridges[k][i] + 7.0
			var e: Array = tr.gorge_ends(k, gx)
			var dn: Vector3 = (e[1] - e[0]).normalized()
			put.call("ladders", e[0].x, e[0].z, [e[0] - dn * 1.0, dn])
	for c in tr.crevasses:
		if c[6] != l:
			continue
		var along: Vector3 = c[1]
		var perp := Vector3(-along.z, 0, along.x)
		if perp.z < 0.0:
			perp = -perp
		for t: float in [-0.13, 0.16]:
			var tt: float = t * c[2]
			var mid: Vector3 = c[0] + along * tt + Vector3(-along.z, 0, along.x) * sin(tt * 0.11) * 1.8
			var bank: Vector3 = mid + perp * (c[3] + 4.0)
			put.call("ladders", bank.x, bank.z, [bank, -perp])
	for L in tr.lakes:
		put.call("lakes", L[0].x, L[0].z, L)
	for i in tr.relics.size():
		put.call("relics", tr.relics[i].x, tr.relics[i].y, i)
	return out

## Логово йети: место и поворот. Выбирается в момент входа в Царство льда: по зерну мира и номеру прохода n
## (номер в terrain.tunnels, через который вошли — он же у лагеря), так что у всех игроков и после загрузки сохранения то же.
## От выхода этого прохода строго 4–8 чанков, 1–2 км (чанк 250 м), в пределах Царства льда; не у озёр, трещин, стен, волн
## и шпилей мира (plan — план этого Царства, p из setup). Ровное пятно по сетке точек всего логова, вход вниз по склону.
## Не нашлось нужного — запасной вариант с ближайшим к диапазону расстоянием и запись в лог. Пусто — места нет совсем.
const DEN_MIN_CH := 4.05          # 1–2 км от входа (пользователь 08.12.2026; было 7–15 чанков)
const DEN_MAX_CH := 7.95
const CHUNK_M := 250.0
static var _den_cache := {}
static func pass_exit(tr: Node3D, n: int) -> Vector2:
	var t: Array = tr.tunnels[n]
	return Vector2(t[1].x + t[2].x * (tr.WALL_T + 10.0), t[1].z + t[2].z * (tr.WALL_T + 10.0))

static func den_spot(tr: Node3D, n: int, plan: Dictionary) -> Array:
	var l: int = tr._king
	if l <= 0 or n < 0 or n >= tr.tunnels.size():
		return []
	var key := [tr.world_seed, n]
	if _den_cache.has(key):
		return _den_cache[key]
	var e := pass_exit(tr, n)
	# что нельзя задавить: волны и шпили мира
	var obst := []
	for t in plan.get("at", {}):
		for w in plan.at[t].waves:
			obst.append([w[1], 36.0])
		for c: Vector2 in plan.at[t].spires:
			obst.append([c, 9.0])
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([5521, tr.world_seed, n])
	var rect: Rect2 = tr.loc_rect(l)
	var best := []
	var best_r := INF
	var seen := 0
	var loose := []                # запасной 1: расстояние верное, площадка неровнее
	var loose_r := INF
	var far := []                  # запасной 2: ближайший к диапазону
	var far_miss := INF
	for i in 60000:
		# сразу в нужном кольце: расстояние 4–8 чанков, случайное направление
		var q: Vector2 = e + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(DEN_MIN_CH, DEN_MAX_CH) * CHUNK_M
		if absf(q.x) > 1850.0 or q.y < rect.position.y or q.y > rect.end.y:
			continue
		var dch := q.distance_to(e) / CHUNK_M
		var miss := maxf(DEN_MIN_CH - dch, dch - DEN_MAX_CH)
		if tr.in_lake(q.x, q.y, 50.0) or tr.near_crevasse(q.x, q.y, 50.0) or not tr.in_kingdom(q.x, q.y, 70.0):
			continue
		if miss > 0.0:
			if miss < far_miss:
				far_miss = miss
				far = [q, atan2(e.x - q.x, e.y - q.y)]
			continue
		var skip := false
		for o in obst:
			if (o[0] as Vector2).distance_squared_to(q) < o[1] * o[1]:
				skip = true
				break
		if skip:
			continue
		# вход смотрит вниз по склону (с небольшим разбросом): логово врезано в склон
		var h0: float = tr.coarse_height(q.x, q.y)
		var gx: float = (tr.coarse_height(q.x - 16.0, q.y) - tr.coarse_height(q.x + 16.0, q.y)) / 32.0
		var gz: float = (tr.coarse_height(q.x, q.y - 16.0) - tr.coarse_height(q.x, q.y + 16.0)) / 32.0
		var yaw := (atan2(gx, gz) if Vector2(gx, gz).length() > 0.03 else rng.randf() * TAU) + rng.randf_range(-0.3, 0.3)
		var fw := Vector2(sin(yaw), cos(yaw))
		var rt := Vector2(fw.y, -fw.x)
		var sl: float = (tr.coarse_height(q.x - fw.x * 12.0, q.y - fw.y * 12.0) - tr.coarse_height(q.x + fw.x * 12.0, q.y + fw.y * 12.0)) / 24.0
		if sl < -0.3 or sl > 1.1:
			continue
		var rel := 0.0
		var bad := false
		for lx in [-19.0, -10.0, 0.0, 10.0, 19.0]:
			for lz in [-17.0, -9.0, 0.0, 7.0, 15.0]:
				var w: Vector2 = q + rt * lx + fw * lz
				if tr.in_lake(w.x, w.y, 6.0) or tr.near_crevasse(w.x, w.y, 6.0) or not tr.in_kingdom(w.x, w.y, 20.0):
					bad = true
				rel = maxf(rel, absf(tr.coarse_height(w.x, w.y) - (h0 - sl * lz)))
		if bad:
			continue
		rel += maxf(0.0, sl - 0.45) * 6.0      # крутые склоны хуже
		if rel > 5.0:
			if rel < loose_r:
				loose_r = rel
				loose = [q, yaw]
			continue
		seen += 1
		if rel < best_r:
			best_r = rel
			best = [q, yaw]
		if rel < 1.0 or seen >= 120:
			break
	if best.is_empty() and not loose.is_empty():
		best = loose
		print("ЛОГОВО: ровной площадки в 4–8 чанках нет (зерно ", tr.world_seed, ", проход ", n, "), взял самую ровную, перепад ", snappedf(loose_r, 0.1), " м")
	if best.is_empty():
		best = far
		print("ЛОГОВО: в диапазоне 4–8 чанков места нет (зерно ", tr.world_seed, ", проход ", n, "), запасной вариант, не хватает ", snappedf(far_miss, 0.1), " чанка")
	_den_cache[key] = best
	return best

## Что стоит на плитке t: по подробной земле (она уже посчитана здесь и у соседей). В потоке.
static func plan_tile(tr: Node3D, p: Dictionary, t: int) -> Dictionary:
	var at: Dictionary = p.at.get(t, {})
	if at.is_empty():
		return {}
	var out := {"waves": [], "spires": {}, "bridges": [], "lakes": at.lakes, "lake_pre": at.lakes.map(func(L: Array) -> Array: return _plan_lake(tr, L)), "relics": at.relics, "ladders": []}
	for q in at.ladders:
		var ld := _fit_ladder(tr, q[0], q[1])
		if not ld.is_empty():
			out.ladders.append(ld)
	for w in at.waves:
		var xf := Transform3D(Basis(Vector3.UP, w[2]), Vector3(w[1].x, tr.height_at(w[1].x, w[1].y) - 0.5, w[1].y))
		var fit := _fit_wave(tr, p.wave_mesh[w[0]], xf)
		if not fit.is_empty():
			out.waves.append([w[0], xf, fit])
	for c: Vector2 in at.spires:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([c, tr.world_seed])
		for i in rng.randi_range(1, 4):
			var q := c + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.0, 5.0) * minf(1.0, i)
			var s := rng.randf_range(0.35, 1.0) * (1.0 if i == 0 else 0.55)
			if rng.randf() < 0.07:
				s *= 1.8
			var n: Vector3 = tr.normal_at(q.x, q.y)
			var lean := Vector3(n.x, 0, n.z) * rng.randf_range(0.0, 0.5) + Vector3(rng.randf_range(-0.1, 0.1), 0, rng.randf_range(-0.1, 0.1))
			var up := (Vector3.UP + lean).normalized()
			var b := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, rng.randf() * TAU)
			var key := rng.randi() % 5
			if not out.spires.has(key):
				out.spires[key] = []
			out.spires[key].append(Transform3D(b.scaled(Vector3.ONE * s), Vector3(q.x, tr.height_at(q.x, q.y) - 0.6 - (1.0 - n.y) * 4.0 * s, q.y)))
	for e in at.bridges:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([e[0], tr.world_seed])
		var a: Vector3 = e[0]
		var b: Vector3 = e[1]
		a.y = tr.height_at(a.x, a.z)
		b.y = tr.height_at(b.x, b.z)
		var br := _bridge(a, b, rng, e[2])
		br.append(a)
		br.append(b)
		out.bridges.append(br)
	return out

static func _noise(sd: int, f: float) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = sd
	n.frequency = f
	n.fractal_octaves = 2
	return n

## Застывшая волна: вдоль x, загибается к +z. Возвращает [массивы меша, треугольники, точки под козырьком].
const PROFILE := [
	[-1.75, -0.75], [-1.35, -0.25], [-0.95, 0.12], [-0.6, 0.44], [-0.25, 0.74], [0.1, 0.95], [0.42, 1.02], [0.68, 0.95], [0.84, 0.80], [0.83, 0.70],
	[0.68, 0.72], [0.46, 0.75], [0.24, 0.66], [0.08, 0.48], [0.02, 0.28], [0.06, 0.08], [0.18, -0.15], [0.32, -0.45], [0.42, -0.85],
]
static func _wave(k: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 100 + k
	var L: float = [44.0, 52.0, 60.0, 68.0, 76.0, 56.0, 84.0][k]
	var H: float = [11.0, 14.0, 18.0, 22.0, 26.0, 12.0, 20.0][k]
	var bend := rng.randf_range(-11.0, 11.0)
	var soft := _noise(k * 7 + 3, 0.05)
	var pr := []
	for i in (PROFILE.size() - 1) * 2 + 1:
		var f := i * 0.5
		var j := int(f)
		var P := func(m: int) -> Vector2: return Vector2(PROFILE[clampi(m, 0, PROFILE.size() - 1)][0], PROFILE[clampi(m, 0, PROFILE.size() - 1)][1])
		pr.append((P.call(j) as Vector2).cubic_interpolate(P.call(j + 1), P.call(j - 1), P.call(j + 2), f - j))
	var nu := int(L / 1.6)
	var m: int = pr.size()
	var b := Trees.Builder.new()
	var lip := []
	for i in nu + 1:
		var u := float(i) / nu
		var x := (u - 0.5) * L
		var env := pow(maxf(0.0, sin(PI * u)), 0.55)
		var hh := maxf(0.6, H * env * (0.86 + 0.28 * soft.get_noise_1d(x * 1.4)))
		var curl := 0.72 + 0.28 * env + soft.get_noise_1d(x * 1.1 + 500.0) * 0.25
		for v in m:
			var q: Vector2 = pr[v]
			var z := q.x * hh * (curl if q.x > 0.0 else 1.0)
			var p := Vector3(x, q.y * hh if q.y > 0.0 else q.y * maxf(hh, H * 0.6), z + bend * pow((u - 0.5) * 2.0, 2.0))
			var w := soft.get_noise_3d(p.x * 2.0, p.y * 1.2, p.z * 2.0) * 1.3 + soft.get_noise_3d(p.x * 6.0, p.y * 2.0, p.z * 6.0 + 90.0) * 0.45
			p += Vector3(0, 0.35, 0.9 if v > 12 else -0.5) * w * clampf(hh / 8.0, 0.2, 1.0)
			b._add(p, Color(0.0, smoothstep(0.45, 1.0, q.y) * env, 0.0))
			if v == 18 and env > 0.6:
				lip.append(b.v.size() - 1)
	for i in nu:
		for v in m - 1:
			var a := i * m + v
			b._face(a, a + m, a + 1)
			b._face(a + 1, a + m, a + m + 1)
	return _pack(b) + [lip, m]

const WAVE_BEND := 14.0        # если земля вдоль волны гуляет сильнее — место не годится, м
const WAVE_SINK := 1.2         # на сколько подножие уходит под землю, м

## Уложить волну на склон: каждый её поперечный срез садится на землю под собой, подножие уходит под снег.
## Возвращает [массивы меша, треугольники, точки под козырьком]; пусто — место слишком кривое.
static func _fit_wave(tr: Node3D, src: Array, xf: Transform3D) -> Array:
	var m: int = src[3]
	var v: PackedVector3Array = src[0][Mesh.ARRAY_VERTEX]
	var cols := v.size() / m
	var gnd := func(q: Vector3) -> float:
		var g := xf * q
		return tr.height_at(g.x, g.z) - xf.origin.y
	# земля под передней кромкой (z подножия) — по ней опускаем срез
	var off := PackedFloat32Array()
	var lo := INF
	var hi := -INF
	for i in cols:
		var q := v[i * m + m - 7]
		var y: float = gnd.call(q)
		off.append(y)
		lo = minf(lo, y)
		hi = maxf(hi, y)
	if hi - lo > WAVE_BEND:
		return []
	var sm := PackedFloat32Array()
	for i in cols:
		var sum := 0.0
		var ws := 0.0
		for d in range(-4, 5):
			var k := 5.0 - absf(d)
			sum += off[clampi(i + d, 0, cols - 1)] * k
			ws += k
		sm.append(sum / ws)
	var out := PackedVector3Array()
	out.resize(v.size())
	for i in cols:
		for j in m:
			var q := v[i * m + j]
			q.y += sm[i]
			# подножие спереди и сзади: ниже земли, где бы она ни была
			if j < 4:
				q.y = minf(q.y, gnd.call(q) - WAVE_SINK * (4 - j) * 0.5)
			elif j >= m - 5:
				q.y = minf(q.y, gnd.call(q) - WAVE_SINK * (j - (m - 6)) * 0.5)
			out[i * m + j] = q
	var ids: PackedInt32Array = src[0][Mesh.ARRAY_INDEX]
	var nr := PackedVector3Array()
	nr.resize(v.size())
	var faces := PackedVector3Array()
	faces.resize(ids.size())
	for t in range(0, ids.size(), 3):
		var a := out[ids[t]]
		var b := out[ids[t + 1]]
		var c := out[ids[t + 2]]
		faces[t] = a
		faces[t + 1] = b
		faces[t + 2] = c
		var n := (c - a).cross(b - a)
		for e in 3:
			nr[ids[t + e]] += n
	for i in nr.size():
		nr[i] = nr[i].normalized() if nr[i].length() > 0.00001 else Vector3.UP
	var arr: Array = src[0].duplicate()
	arr[Mesh.ARRAY_VERTEX] = out
	arr[Mesh.ARRAY_NORMAL] = nr
	var lip := []
	for i: int in src[2]:
		lip.append(out[i])
	return [arr, faces, lip]

## [массивы меша, треугольники для столкновений]
static func _pack(b: RefCounted) -> Array:
	for i in b.nr.size():
		b.nr[i] = b.nr[i].normalized() if b.nr[i].length() > 0.00001 else Vector3.UP
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = b.v
	arr[Mesh.ARRAY_NORMAL] = b.nr
	arr[Mesh.ARRAY_COLOR] = b.c
	arr[Mesh.ARRAY_INDEX] = b.ids
	var faces := PackedVector3Array()
	for i in b.ids:
		faces.append(b.v[i])
	return [arr, faces]

## Ледяной шпиль высотой около 14 м. Возвращает [массивы, точки для столкновений].
static func _spire(k: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 300 + k
	var b := Trees.Builder.new()
	var soft := _noise(k + 40, 0.16)
	var H: float = [19.0, 15.0, 23.0, 12.0, 17.0][k]
	var R: float = [2.1, 2.3, 2.3, 2.5, 1.7][k]
	var seg := 16
	var rows := 18
	var rr := []
	var cc := []
	var bx := rng.randf_range(-1.2, 1.2)
	for i in rows + 1:
		var t := 1.0 - float(i) / rows          # сверху вниз
		var row := PackedVector3Array()
		var cr := PackedColorArray()
		for s in seg:
			var an := TAU * s / seg
			var r := R * (pow(1.0 - t, 0.8) * (1.0 + 0.10 * sin(t * 15.0 + k)) + 0.015)
			r *= 1.0 + 0.16 * sin(an * 5.0 + k + t * 1.5) * (1.0 - t) + soft.get_noise_3d(cos(an) * 4.0, t * 20.0, sin(an) * 4.0) * 0.35
			row.append(Vector3(cos(an) * r + bx * t * t, t * H - 1.0 * (1.0 - t), sin(an) * r))
			cr.append(Color(0.0, smoothstep(0.1, 0.9, t), 0.0))
		rr.append(row)
		cc.append(cr)
	b.tube(rr, cc)
	var pts := PackedVector3Array()
	for i in [0, 6, 12, rows]:
		for s in range(0, seg, 2):
			pts.append(rr[i][s])
	return [_pack(b)[0], pts]

## Ледяной мост от a до b: выгнутый, узкий, сверху снег.
static func _bridge(a: Vector3, e: Vector3, rng: RandomNumberGenerator, wide := 1.0) -> Array:
	var b := Trees.Builder.new()
	var soft := _noise(rng.randi() & 0xffff, 0.22)
	var dir := e - a
	var span := Vector2(dir.x, dir.z).length()
	var side := Vector3(-dir.z, 0, dir.x).normalized()
	# концы уходят в землю: мост продлён на EXT с каждой стороны и там утоплен, арка начинается не сразу —
	# ничего не торчит и не висит над краем (11.12.2026)
	const EXT := 3.5
	var dh := Vector3(dir.x, 0, dir.z).normalized()
	var total := span + 2.0 * EXT
	var n := int(total / 0.8)
	var m := 14
	var rise := span * 0.07
	for i in n + 1:
		var u := -EXT + total * float(i) / n
		var t := clampf(u / span, 0.0, 1.0)
		var d_end := minf(u, span - u)
		var sink := 1.9 * (1.0 - smoothstep(-EXT, 2.5, d_end))
		var arch := sin(PI * t) * rise * smoothstep(0.0, 6.0, d_end)
		var c := a + dh * u + Vector3(0, lerpf(a.y, e.y, t) - a.y + arch - 0.35 - sink, 0)
		var w := lerpf(2.3, 1.25, sin(PI * t)) * wide + soft.get_noise_1d(t * span) * 0.35
		var th := lerpf(2.6, 0.95, sin(PI * t))
		for k in m:
			var an := TAU * k / m
			# верх плоский, низ круглый
			var y := sin(an)
			y = minf(y, 0.45) * 0.8 if y > 0.0 else y * th
			var q := c + side * cos(an) * w + Vector3(0, y, 0)
			q += side * soft.get_noise_3d(q.x, q.y, q.z) * 0.4
			b._add(q, Color(0.0, 0.8 - 0.3 * sin(PI * t), 0.0))
	for i in n:
		for k in m:
			var k2 := (k + 1) % m
			var p := i * m + k
			var p2 := i * m + k2
			b._face(p, p2, p + m)
			b._face(p2, p2 + m, p + m)
	return _pack(b)

# ---------------- постановка ----------------

## ЛЕДЯНЫЕ СКЛОНЫ (для пингвинов). Ровные прямые полосы льда 300–400 м, шириной 15–25 м, врезаны в гору (terrain.gd _plan_slides),
## одинаковые у всех игроков по зерну. Отдельных сеток нет: сама земля в полосе — лёд (ice_k = 1, hero.gd «slick»).
## slides[i] = {"top": Vector3, "bottom": Vector3 (точки на льду по центру), "w": ширина, "dir": Vector3 вниз по склону, нормализован}
## (в словаре есть и служебные ключи). slide_height(i, t, side) — высота льда в точке: t от 0 (верх) до 1 (низ) вдоль,
## side от -1 до 1 поперёк (±1 — гребень бортика, он выше центра на 0.5 м; |side| < 0.8 — ровно). XZ точки: slide_point().
var slides := []

## Высота — по видимой ледяной ленте (она на SLIDE_LIFT выше земли, по которой ходит герой).
const SLIDE_LIFT := 0.08
func slide_height(i: int, t: float, side: float) -> float:
	var S: Dictionary = slides[i]
	return terrain.slide_y(i, clampf(t, 0.0, 1.0) * S.len, side * S.hw) + SLIDE_LIFT

## Точка на льду (мировая): t вдоль, side поперёк.
func slide_point(i: int, t: float, side: float) -> Vector3:
	var S: Dictionary = slides[i]
	var s: float = clampf(t, 0.0, 1.0) * S.len
	var p: Vector2 = S.p0 + S.d * s + Vector2(-S.d.y, S.d.x) * side * S.hw
	return Vector3(p.x, terrain.slide_y(i, s, side * S.hw) + SLIDE_LIFT, p.y)

func setup(tr: Node3D, p: Dictionary) -> void:
	terrain = tr
	slides = tr.slides
	_put_slides()
	_p = p
	ice_mat = _ice()
	ice_mat.set_shader_parameter("glow", 0.16)
	ice_mat.set_shader_parameter("solid", 0.6)
	crack_tex = NoiseTexture2D.new()
	var fn := FastNoiseLite.new()
	fn.noise_type = FastNoiseLite.TYPE_CELLULAR
	fn.seed = 12
	fn.frequency = 0.010
	fn.fractal_type = FastNoiseLite.FRACTAL_NONE
	fn.cellular_jitter = 1.0
	fn.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	crack_tex.noise = fn
	crack_tex.width = 1024
	crack_tex.height = 1024
	crack_tex.seamless = true
	crack_tex.generate_mipmaps = true
	shadow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	water_mat.albedo_color = Color(0.02, 0.10, 0.18, 0.72)
	water_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water_mat.roughness = 0.08
	water_mat.render_priority = -22
	_wood_mat.albedo_color = Color(0.50, 0.33, 0.19)
	_wood_mat.roughness = 0.85

func _ice() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/ice.gdshader")
	for k in ["noise_tex", "noise_normal"]:
		m.set_shader_parameter(k, terrain.ground_mat.get_shader_parameter(k))
	m.render_priority = -20
	return m

var _spire_m := []
var _spire_s := []
func _shared() -> void:
	if _icicle_mesh != null:
		return
	_icicle_mesh = _make_icicle()
	for q in _p.spire_mesh:
		_spire_m.append(_amesh(q[0]))
		var c := ConvexPolygonShape3D.new()
		c.points = q[1]
		_spire_s.append(c)

## Дела главного потока для одной плитки (pt — из plan_tile).
func tile_jobs(pt: Dictionary) -> Array:
	var out := [_shared]
	for w in pt.waves:
		out.append(func() -> void: _put_wave(w))
	for k in pt.spires:
		out.append(func() -> void: _put_spires(_spire_m[k], _spire_s[k], pt.spires[k]))
	for q in pt.ladders:
		out.append(func() -> void: _put_ladder(q))
	for b in pt.bridges:
		out.append(func() -> void: _put_bridge(b))
	for i: int in pt.lakes.size():
		var L: Array = pt.lakes[i]
		out.append(func() -> void: _put_lake(L, pt.lake_pre[i]))
		if L.size() == 4:      # у проходов глыб нет — только на обычных озёрах
			out.append(func() -> void: _put_block(_lakes[-1]))      # дела идут по порядку: последнее озеро — наше
	for i: int in pt.relics:
		out.append(func() -> void: _put_relic(i, terrain.relics[i]))
	return out

## Логово йети: цельный тёмный скальный холм со снегом, арка входа и тоннель вглубь (темнеет до черноты),
## ледяные вставки, сосульки разной длины, сугробы, следы, кости (пар из входа пробовал — выглядел грязными точками, убрал). Вход спереди (+z).
const ARCH_W := 3.7
const ARCH_H := 6.2
var _den_noise := FastNoiseLite.new()
var _den_gr := Callable()      # высота земли (от корня логова) в точке (x, z) логова

## Точка арки: phi от π (левый низ) до 0 (правый низ); k — во сколько раз раздута; z — вглубь.
func _arch_p(phi: float, k: float, z: float) -> Vector3:
	var c := cos(phi)
	var sn := absf(sin(phi))
	var x := ARCH_W * signf(c) * pow(absf(c), 0.75) * (1.18 - 0.28 * sn)
	var y := ARCH_H * pow(sn, 0.8) - 0.5
	var p := Vector3(x, y, z)
	var ctr := Vector3(0, 2.0, z)
	p = ctr + (p - ctr) * k
	var n := _den_noise.get_noise_3d(p.x * 0.6, p.y * 0.6, p.z * 0.6)
	p += Vector3(n * 0.5, n * 0.35, 0) * clampf(k, 0.6, 1.5)
	# низ арки сидит в земле в своей точке (а не на плоскости корня)
	if _den_gr.is_valid() and p.y < 3.2:
		var w := clampf(1.0 - (p.y + 0.6) / 3.8, 0.0, 1.0)
		var tgt: float = _den_gr.call(p.x, p.z) - 2.0
		if tgt < p.y:
			p.y = lerpf(p.y, tgt, w)
	return p

## Сетка колец по профилю [[z, k, яркость], ...]; вернуть ArrayMesh с одной поверхностью.
func _arch_surface(prof: Array, outer: bool, floor_too: bool) -> ArrayMesh:
	var M := 22
	var vs := PackedVector3Array()
	var cs := PackedColorArray()
	for q in prof:
		for j in M:
			var phi := PI - PI * j / (M - 1.0)
			vs.append(_arch_p(phi, q[1], q[0]))
			cs.append(Color(1, q[2], 1.0 if outer else 0.0))
	var ids := PackedInt32Array()
	for i in prof.size() - 1:
		for j in M - 1:
			var a := i * M + j
			ids.append_array([a, a + M, a + 1, a + 1, a + M, a + M + 1])
	if floor_too:
		var base := vs.size()
		for q in prof:
			var l: Vector3 = vs[prof.find(q) * M]
			var r: Vector3 = vs[prof.find(q) * M + M - 1]
			var fy := -0.45
			if _den_gr.is_valid():
				fy = -INF
				for fx in [-4.5, -2.5, 0.0, 2.5, 4.5]:
					for fz in [-1.5, 0.0, 1.5]:
						fy = maxf(fy, _den_gr.call(fx, q[0] + fz))
				fy = clampf(fy + 0.4, -1.2, 3.5)
			vs.append(Vector3(l.x, fy, q[0]))
			vs.append(Vector3(r.x, fy, q[0]))
			cs.append(Color(1, q[2], 1.0 if outer else 0.0))
			cs.append(Color(1, q[2], 1.0 if outer else 0.0))
		for i in prof.size() - 1:
			var a := base + i * 2
			ids.append_array([a, a + 1, a + 2, a + 2, a + 1, a + 3])
	var nr := PackedVector3Array()
	nr.resize(vs.size())
	for t in range(0, ids.size(), 3):
		var nv := (vs[ids[t + 2]] - vs[ids[t]]).cross(vs[ids[t + 1]] - vs[ids[t]])
		for e in 3:
			nr[ids[t + e]] += nv
	# нормали наружу у внешней поверхности и внутрь тоннеля у внутренней
	var probe := (vs[M / 2] - Vector3(0, 2.0, vs[M / 2].z)) * (1.0 if outer else -1.0)
	var flip := nr[M / 2].dot(probe) < 0.0
	if flip:
		for t in range(0, ids.size(), 3):
			var tmp := ids[t + 1]
			ids[t + 1] = ids[t + 2]
			ids[t + 2] = tmp
	for i in nr.size():
		nr[i] = nr[i].normalized() * (-1.0 if flip else 1.0)
		if floor_too and i >= prof.size() * M:
			nr[i] = Vector3.UP
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = nr
	arr[Mesh.ARRAY_COLOR] = cs
	arr[Mesh.ARRAY_INDEX] = ids
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

func _put_den(d: Array) -> Node3D:
	var c: Vector2 = d[0]
	var yaw: float = d[1]
	var fw := Vector3(sin(yaw), 0, cos(yaw))
	var rt := Vector3(fw.z, 0, -fw.x)
	# корень логова стоит на земле у входа и наклонён по склону (пол тоннеля и холм лежат вдоль склона)
	var g: float = terrain.height_at(c.x, c.y)
	var sl: float = (terrain.height_at(c.x - fw.x * 12.0, c.y - fw.z * 12.0) - terrain.height_at(c.x + fw.x * 12.0, c.y + fw.z * 12.0)) / 24.0
	var pitch := clampf(atan(sl), 0.0, 0.62)
	var cosp := cos(pitch)
	var root := Node3D.new()
	add_child(root)
	root.global_transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch), Vector3(c.x, g, c.y))
	root.name = "YetiDen"
	var rxf := root.global_transform
	# высота земли над плоскостью логова в точке (x, z) логова
	var gr := func(lx: float, lz: float) -> float:
		var w := rxf * Vector3(lx, 0, lz)
		return (terrain.height_at(w.x, w.z) - w.y) / cosp
	_den_gr = gr
	var body := StaticBody3D.new()
	root.add_child(body)
	_den_noise.seed = hash(c) & 0xffff
	_den_noise.frequency = 1.0
	var rock := ShaderMaterial.new()
	rock.shader = load("res://scripts/den_rock.gdshader")
	for k in ["noise_tex", "noise_normal"]:
		rock.set_shader_parameter(k, terrain.ground_mat.get_shader_parameter(k))
	# внутри тоннеля туман не должен светлить темноту
	var rock_in := rock.duplicate() as ShaderMaterial
	rock_in.shader = Shader.new()
	rock_in.shader.code = rock.shader.code.replace("render_mode cull_disabled;", "render_mode cull_disabled, fog_disabled;")
	# холм: глыбы одного камня, сильно перекрываются — одна масса
	var parts := [
		[31, 0.28, Vector3(22.0, 15.0, 14.0), Vector3(0, 5.0, -16.0), 0.0],
		[32, 0.30, Vector3(12.0, 10.0, 15.0), Vector3(-11.0, 3.4, -4.5), 0.4],
		[33, 0.30, Vector3(12.0, 9.0, 14.0), Vector3(11.3, 3.0, -4.8), -0.6],
		[34, 0.26, Vector3(19.0, 5.6, 14.0), Vector3(0.0, 9.3, -6.5), 0.1],
		[35, 0.32, Vector3(8.0, 6.0, 8.0), Vector3(-17.0, 1.8, -2.0), 0.8],
		[36, 0.32, Vector3(7.5, 5.5, 8.0), Vector3(17.5, 1.6, -2.5), -0.3],
		[42, 0.30, Vector3(7.0, 5.0, 7.0), Vector3(-6.2, 7.5, -0.5), 0.6],
		[43, 0.30, Vector3(6.5, 4.5, 6.0), Vector3(6.8, 7.2, -0.8), -0.4],
	]
	for k in parts.size():
		var q: Array = parts[k]
		var sz: Vector3 = q[2] * 0.5      # Blob — радиусы
		var pos: Vector3 = q[3]
		if k in [0, 1, 2, 4, 5]:
			# основание уходит в землю с запасом под самой низкой точкой пятна глыбы (верх остаётся где был)
			var rr := maxf(sz.x, sz.z) * 0.85
			var lowg := INF
			for a in 9:
				var o := Vector2.ZERO if a == 0 else Vector2.from_angle(a * TAU / 8.0) * rr
				lowg = minf(lowg, gr.call(pos.x + o.x, pos.z + o.y))
			var top := pos.y + sz.y
			var bot := minf(pos.y - sz.y, lowg - 1.0)
			pos.y = (top + bot) * 0.5
			sz.y = (top - bot) * 0.5
		var mi := MeshInstance3D.new()
		mi.mesh = Blob.mesh(q[0], q[1], sz, Color.WHITE)
		mi.material_override = rock
		mi.transform = Transform3D(Basis(Vector3.UP, q[4]), pos)
		root.add_child(mi)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if k < 4 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var cs := CollisionShape3D.new()
		var hull := ConvexPolygonShape3D.new()
		hull.points = Blob.points(q[0], q[1], sz)
		cs.shape = hull
		cs.transform = mi.transform
		body.add_child(cs)
	# арка входа и тоннель
	var outer := [[-5.0, 1.55, 1.0], [-1.5, 1.52, 1.0], [0.6, 1.46, 1.0], [1.25, 1.32, 1.0], [1.6, 1.15, 1.0], [1.5, 1.06, 1.0], [1.15, 1.0, 0.75]]
	var inner := [[1.15, 1.0, 0.75], [0.0, 0.99, 0.62], [-1.5, 0.95, 0.45], [-3.0, 0.9, 0.32], [-4.5, 0.82, 0.2], [-6.0, 0.7, 0.1], [-7.5, 0.5, 0.04], [-8.8, 0.2, 0.0], [-9.4, 0.02, 0.0]]
	var arch := MeshInstance3D.new()
	arch.mesh = _arch_surface(outer, true, false)
	arch.material_override = rock
	arch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(arch)
	var tun := MeshInstance3D.new()
	tun.mesh = _arch_surface(inner, false, true)
	tun.material_override = rock_in
	tun.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(tun)
	var r := RandomNumberGenerator.new()
	r.seed = hash([c, terrain.world_seed])
	# сосульки: разной длины, кучками, не по линейке
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _icicle_mesh
	var xs := []
	for cl in 6:
		var f0 := r.randf_range(0.2, 0.8)
		for i in r.randi_range(2, 5):
			var phi := PI * clampf(f0 + r.randf_range(-0.09, 0.09), 0.08, 0.92)
			var pt := _arch_p(phi, 1.0, 1.1 + r.randf_range(-0.2, 0.3)) if cl < 3 else _arch_p(phi, 1.1, 1.55)
			var ln := r.randf_range(0.25, 1.2) * (r.randf_range(1.2, 2.2) if r.randf() < 0.25 else 1.0)
			var th := r.randf_range(0.5, 1.4)
			xs.append(Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3(th * (0.4 + ln * 0.15), ln, th * (0.4 + ln * 0.15))), pt + Vector3(0, 0.25, 0)))
	mm.instance_count = xs.size()
	for i in xs.size():
		mm.set_instance_transform(i, xs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = ice_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 260.0
	root.add_child(mmi)
	# следы к порогу: тёмные неглубокие вмятины, лежат на снегу по рельефу (в мировых координатах)
	var pm := MultiMesh.new()
	pm.transform_format = MultiMesh.TRANSFORM_3D
	var pl := PlaneMesh.new()
	pl.size = Vector2(1, 1)
	pm.mesh = pl
	pm.instance_count = 10
	for i in 10:
		var lp := Vector3((1.0 if i % 2 == 0 else -1.0) * 0.5 + r.randf_range(-0.1, 0.1), 0, 4.5 + i * 1.5)
		var wp := rxf * Vector3(lp.x, 0, lp.z)
		var gn: Vector3 = terrain.normal_at(wp.x, wp.z)
		var bs := Basis(Quaternion(Vector3.UP, gn)) * Basis(Vector3.UP, yaw + r.randf_range(-0.3, 0.3))
		pm.set_instance_transform(i, Transform3D(bs.scaled(Vector3(0.55, 1.0, 0.85)), Vector3(wp.x, terrain.height_at(wp.x, wp.z) + 0.03, wp.z)))
	var pmat := StandardMaterial3D.new()
	var tex := GradientTexture2D.new()
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.gradient = Gradient.new()
	tex.gradient.offsets = PackedFloat32Array([0.0, 0.62, 0.92])
	tex.gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.85), Color(1, 1, 1, 0)])
	pmat.albedo_texture = tex
	pmat.albedo_color = Color(0.30, 0.40, 0.58)
	pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pmat.roughness = 1.0
	pmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var pmi := MultiMeshInstance3D.new()
	pmi.multimesh = pm
	pmi.material_override = pmat
	pmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pmi.visibility_range_end = 90.0
	add_child(pmi)
	root.set_meta("prints", pmi)
	# пара костей и веток у порога
	var bone := StandardMaterial3D.new()
	bone.albedo_color = Color(0.80, 0.77, 0.68)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.32, 0.22, 0.14)
	for q in [[Vector3(-2.3, 0, 3.4), 0.5, 0.8, 0.09, bone], [Vector3(2.8, 0, 4.6), -0.9, 0.6, 0.07, bone], [Vector3(1.4, 0, 6.6), 1.2, 1.2, 0.04, wood], [Vector3(-3.4, 0, 6.0), 0.2, 0.9, 0.035, wood]]:
		var cy := CylinderMesh.new()
		cy.top_radius = q[3]
		cy.bottom_radius = q[3]
		cy.height = q[2]
		cy.radial_segments = 6
		cy.rings = 1
		var mi := MeshInstance3D.new()
		mi.mesh = cy
		mi.material_override = q[4]
		var lp: Vector3 = q[0]
		lp.y = float(gr.call(lp.x, lp.z)) + q[3] * 0.6
		mi.transform = Transform3D(Basis(Vector3.UP, q[1]) * Basis(Vector3.RIGHT, PI * 0.5) , lp)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 80.0
		root.add_child(mi)
	# ледяные шпили по бокам
	var sx := []
	for k in 4:
		var side := -1.0 if k % 2 == 0 else 1.0
		var pos := Vector3(side * (11.0 + k * 2.5), 0.0, 1.0 + k * 3.5)
		var wp := rxf * pos
		wp.y = terrain.height_at(wp.x, wp.z) - 0.6
		sx.append(Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * r.randf_range(0.45, 0.8)), wp))
	_put_spires(_spire_m[0], _spire_s[0], sx)
	return root

func _amesh(arr: Array) -> ArrayMesh:
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

## Прозрачный лёд теней не бросает — тень даёт невидимый двойник.
func _shadow(mi: GeometryInstance3D) -> void:
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sh := mi.duplicate() as GeometryInstance3D
	sh.material_override = shadow_mat
	sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	sh.transform = Transform3D.IDENTITY
	sh.visibility_range_end = 160.0
	mi.add_child(sh)

func _put_wave(w: Array) -> void:
	var xf: Transform3D = w[1]
	var mi := MeshInstance3D.new()
	mi.mesh = _amesh(w[2][0])
	mi.material_override = ice_mat
	add_child(mi)
	mi.global_transform = xf
	_shadow(mi)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(w[2][1])
	cs.shape = shape
	body.add_child(cs)
	add_child(body)
	body.global_transform = xf
	# сосульки под козырьком
	var r := RandomNumberGenerator.new()
	r.seed = hash(xf.origin)
	var lip: Array = w[2][2]
	var xs := []
	for i in lip.size() - 1:
		for j in 2:
			if r.randf() < 0.75:
				var p: Vector3 = xf * (lip[i] as Vector3).lerp(lip[i + 1], r.randf())
				var big := r.randf() < 0.4
				var ln := r.randf_range(1.6, 3.2) if big else r.randf_range(0.4, 1.2)
				xs.append([p + xf.basis.z * r.randf_range(-1.0, -0.1) + Vector3(0, 0.35, 0), ln, big])
	if xs.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _icicle_mesh
	mm.instance_count = xs.size()
	for i in xs.size():
		var q: Array = xs[i]
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3(0.45 + q[1] * 0.32, q[1], 0.45 + q[1] * 0.32)), q[0]))
		if q[2]:
			var ck := Vector2i(floori(q[0].x / 24.0), floori(q[0].z / 24.0))
			if not _icicles.has(ck):
				_icicles[ck] = []
			_icicles[ck].append([q[0], q[1], mm, i, 0, 0.0])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = ice_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 260.0
	add_child(mmi)

## Сосулька: основание в нуле, остриё внизу (−1).
func _make_icicle() -> ArrayMesh:
	var b := Trees.Builder.new()
	var rows := []
	var cols := []
	for i in 9:
		var t := float(i) / 8.0
		var row := PackedVector3Array()
		var cr := PackedColorArray()
		for k in 10:
			var an := TAU * k / 10.0
			var r := 0.24 * pow(1.0 - t, 0.9) * (1.0 + 0.12 * sin(t * 20.0)) + 0.004
			row.append(Vector3(cos(an) * r, -t, sin(an) * r))
			cr.append(Color(0, 0.9, 0))
		rows.append(row)
		cols.append(cr)
	b.tube(rows, cols)
	return _amesh(_pack(b)[0])

func _put_spires(mesh: Mesh, shape: Shape3D, xfs: Array) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	var body := StaticBody3D.new()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
		var so := body.create_shape_owner(body)
		body.shape_owner_set_transform(so, xfs[i])
		body.shape_owner_add_shape(so, shape)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = ice_mat
	mmi.visibility_range_end = 900.0
	add_child(mmi)
	_shadow(mmi)
	add_child(body)

# ---------------- верёвочные лестницы ----------------
## Лестница в hero.gd: {top, bot — концы, out — от стены в пропасть}. Ставит на кромку и на дно.
var ladders := []

## Где кромка и где дно, если идти от берега (bank) в сторону out. (В потоке.)
static func _fit_ladder(tr: Node3D, bank: Vector3, out: Vector3) -> Dictionary:
	var step := 0.1
	var hs := PackedFloat32Array()
	for i in 121:
		var q := bank + out * (i * step - 2.0)
		hs.append(tr.height_at(q.x, q.z))
	# самый крутой кусок: 2 м вдоль, перепад не меньше 9 м
	var lo := hs.size() - 1
	var hi := 0
	var deep := hs[0]
	for h in hs:
		deep = minf(deep, h)
	if hs[0] - deep < 9.0:
		return {}
	# дно — первое место почти на самой глубине; кромка — последнее до него, где ещё почти не спускались
	for i in hs.size():
		if hs[i] < deep + 1.2:
			lo = i
			break
	for i in range(lo, -1, -1):
		if hs[i] > hs[maxi(0, i - 8)] - 0.9 and hs[i] > deep + 7.0:
			hi = i
			break
	# прямая от кромки ко дну, целиком над землёй
	var off := 0.12
	var top := Vector3.ZERO
	var bot := Vector3.ZERO
	for n in 30:
		var x0 := hi * step - 2.0 + off
		var x1 := maxf(lo * step - 2.0 + off * 0.5, x0 + 0.15)
		var ok := true
		for i in range(hi, lo + 1):
			var x := i * step - 2.0
			if x <= x0:
				continue
			if x >= x1:
				break
			if lerpf(hs[hi], deep, (x - x0) / (x1 - x0)) < hs[i] + 0.5:
				ok = false
				break
		top = bank + out * x0
		bot = bank + out * x1
		if ok:
			break
		off += 0.12
	top.y = hs[hi] + 0.15
	bot.y = tr.height_at(bot.x, bot.z) + 0.1
	if top.y - bot.y < 7.0:
		return {}
	var edge := bank + out * (hi * step - 2.0 - 0.9)
	edge.y = tr.height_at(edge.x, edge.z)
	return {"top": top, "bot": bot, "out": out, "edge": edge}

static var _rope_mat: StandardMaterial3D
func _put_ladder(q: Dictionary) -> void:
	var b := Trees.Builder.new()
	var side: Vector3 = (q.out as Vector3).cross(Vector3.UP).normalized() * 0.34
	var ln: Vector3 = q.bot - q.top
	var n := int(ln.length() / 0.42)
	var rope := Color(0.62, 0.50, 0.34)
	var wood := Color(0.50, 0.36, 0.24)
	for s: float in [-1.0, 1.0]:
		# от колышка на берегу через кромку вниз; чуть виляет
		var peg: Vector3 = q.edge + side * s * 1.3 - (q.out as Vector3) * 0.5
		peg.y = terrain.height_at(peg.x, peg.z)
		var path := [peg + Vector3(0, 0.32, 0), q.top + side * s + Vector3(0, 0.05, 0)]
		for i in range(1, 11):
			var u := i / 10.0
			path.append(q.top + ln * u + side * s * (1.0 + 0.10 * sin(u * 17.0 + s)))
		var rad := []
		var col := []
		for i in path.size():
			rad.append(0.034)
			col.append(rope.darkened(0.08 if i % 2 else 0.0))
		preload("res://scripts/items_look.gd").tube(b, path, rad, col, 8)
		preload("res://scripts/items_look.gd").tube(b, [peg - Vector3(0, 0.4, 0), peg + Vector3(0, 0.4, 0), peg + Vector3(0, 0.46, 0), peg + Vector3(0, 0.461, 0)], [0.08, 0.075, 0.05, 0.0], [wood, wood, wood.lightened(0.25), wood.lightened(0.25)], 12)
	for i in range(1, n):
		var c: Vector3 = q.top + ln * (float(i) / n)
		var w := side * 1.18
		var tilt := Vector3(0, 0.03 * sin(i * 2.3), 0)
		preload("res://scripts/items_look.gd").tube(b, [c - w - tilt, c - w - tilt, c, c + w + tilt, c + w + tilt], [0.0, 0.034, 0.04, 0.034, 0.0], [wood.lightened(0.25), wood, wood, wood, wood.lightened(0.25)], 8)
	if _rope_mat == null:
		_rope_mat = StandardMaterial3D.new()
		_rope_mat.vertex_color_use_as_albedo = true
		_rope_mat.vertex_color_is_srgb = true
		_rope_mat.roughness = 0.95
	var mi := MeshInstance3D.new()
	mi.mesh = b.commit(_rope_mat)
	mi.visibility_range_end = 180.0
	mi.visibility_range_end_margin = 12.0
	add_child(mi)
	ladders.append(q)

var bridge_ends := []          # для проверок: [начало, конец] каждого моста
func _put_bridge(b: Array) -> void:
	bridge_ends.append([b[2], b[3]])
	var mi := MeshInstance3D.new()
	mi.mesh = _amesh(b[0])
	mi.material_override = ice_mat
	add_child(mi)
	_shadow(mi)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := ConcavePolygonShape3D.new()
	sh.backface_collision = true
	sh.set_faces(b[1])
	cs.shape = sh
	body.add_child(cs)
	add_child(body)

# ---------------- озёра ----------------
## Лёд — одна гладкая поверхность (scripts/lake_ice.gdshader). Наступил на тонкое место — трескается
## и так и остаётся; сошёл и наступил снова (или долго стоял) — пролом, тоже навсегда.
## Озеро в _lakes: [L, тело, ячейки, трещины, материал льда, материал трещин, карта проломов, глыба]
## Ячейка: [место, владелец формы, сломана, тонкая?]. Трещина: [точка, узел, сошёл ли с неё, сколько стоял].

## Посчитать озеро (в потоке): ячейки льда, сетка льда, вода.
static func _plan_lake(tr: Node3D, L: Array) -> Array:
	var c: Vector3 = L[0]
	var cells := []
	var sx := HEX * sqrt(3.0)
	var sz := HEX * 1.5
	var n := int(L[1] * 1.4 / sz) + 1
	for j in range(-n, n + 1):
		for i in range(-n, n + 1):
			var p := Vector3((i + (0.5 if j % 2 != 0 else 0.0)) * sx, 0, j * sz)
			var e: float = tr.lake_e(L, c.x + p.x, c.z + p.z)
			if e > 1.2:
				continue
			# у берега лёд толстый; у самой стены толстый только перед проходом
			var thin := e < -3.4
			if L.size() > 4 and tr.wall_s(tr._king, c.x + p.x, c.z + p.z) < 5.0 and p.x * L[3] < -8.0:
				thin = true
			cells.append([p, thin])
	var water := PackedVector3Array()
	var rim := PackedVector3Array()
	for k in 49:
		var an := TAU * k / 48.0
		rim.append(Vector3(cos(an), 0, sin(an)) * _shore(tr, L, an))
	for k in 48:
		water.append_array([Vector3.ZERO, rim[k], rim[k + 1]])
	return [cells, _lake_mesh(tr, L), water]

func _put_lake(L: Array, pre: Array) -> void:
	var c: Vector3 = L[0]
	var block: Vector3 = _block_spot(L) if L.size() == 4 else Vector3.INF
	var cells := []
	var body := StaticBody3D.new()
	body.set_meta("lake", true)
	var hex := PackedVector3Array()
	for k in 6:
		var d := Vector3(cos(TAU * (k + 0.5) / 6.0), 0, sin(TAU * (k + 0.5) / 6.0)) * HEX
		hex.append(d)
		hex.append(d - Vector3(0, 0.35, 0))
	var shape := ConvexPolygonShape3D.new()
	shape.points = hex
	for q: Array in pre[0]:
		var so := body.create_shape_owner(body)
		body.shape_owner_set_transform(so, Transform3D(Basis.IDENTITY, q[0]))
		body.shape_owner_add_shape(so, shape)
		cells.append([q[0], so, false, q[1]])
	# тело — в мир только со всеми ячейками сразу (так быстрее)
	add_child(body)
	body.global_position = c

	var mat := ShaderMaterial.new()
	mat.shader = lake_sh
	for k in ["noise_tex", "noise_normal"]:
		mat.set_shader_parameter(k, terrain.ground_mat.get_shader_parameter(k))
	mat.set_shader_parameter("crack_tex", crack_tex)
	var cmat := ShaderMaterial.new()
	cmat.shader = crack_sh
	cmat.render_priority = -10
	var mi := MeshInstance3D.new()
	mi.mesh = _amesh(pre[1])
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 1400.0
	add_child(mi)
	mi.global_position = c
	var water := MeshInstance3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p: Vector3 in pre[2]:
		st.set_normal(Vector3.UP)
		st.add_vertex(p)
	water.mesh = st.commit()
	water.material_override = water_mat
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water.visibility_range_end = 160.0
	add_child(water)
	water.global_position = c - Vector3(0, 0.42, 0)
	_lakes.append([L, body, cells, [], mat, cmat, null, block])

static func _lake_mesh(tr: Node3D, L: Array) -> Array:
	var c: Vector3 = L[0]
	var st := 1.25
	var n := int(L[1] * 1.45 / st) + 1
	var w := n * 2 + 1
	var es := PackedFloat32Array()
	for j in w:
		for i in w:
			es.append(tr.lake_e(L, c.x + (i - n) * st, c.z + (j - n) * st))
	var vs := PackedVector3Array()
	var nr := PackedVector3Array()
	var uv := PackedVector2Array()
	var ids := PackedInt32Array()
	var at := {}
	for j in w - 1:
		for i in w - 1:
			var q := [j * w + i, j * w + i + 1, (j + 1) * w + i, (j + 1) * w + i + 1]
			if minf(minf(es[q[0]], es[q[1]]), minf(es[q[2]], es[q[3]])) > 1.8:
				continue
			for k: int in [0, 1, 2, 1, 3, 2]:
				var id: int = q[k]
				if not at.has(id):
					at[id] = vs.size()
					vs.append(Vector3((id % w - n) * st, 0, (id / w - n) * st))
					nr.append(Vector3.UP)
					uv.append(Vector2(es[id], 0))
				ids.append(at[id])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = nr
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = ids
	return arr

## Сколько метров от середины озера до берега в эту сторону.
static func _shore(tr: Node3D, L: Array, an: float) -> float:
	var lo := 0.0
	var hi: float = L[1] * 1.5
	for i in 12:
		var m := (lo + hi) * 0.5
		if tr.lake_e(L, L[0].x + cos(an) * m, L[0].z + sin(an) * m) < -0.2:
			lo = m
		else:
			hi = m
	return lo

func _cell_at(lk: Array, p: Vector3) -> Array:
	var best: Array = []
	var bd := INF
	for q in lk[2]:
		var d := Vector2(q[0].x + lk[0][0].x - p.x, q[0].z + lk[0][0].z - p.z).length_squared()
		if d < bd:
			bd = d
			best = q
	return best if bd < HEX * HEX * 1.2 else []

## Свежая трещина: лучи с ветвями от места, где наступили, и обрывки колец между ними.
func _add_crack(lk: Array, at: Vector3) -> Array:
	var c: Vector3 = lk[0][0]
	var r := RandomNumberGenerator.new()
	r.randomize()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rays := []
	var cnt := r.randi_range(9, 13)
	var a0 := r.randf() * TAU
	for k in cnt:
		var an := a0 + TAU * (k + r.randf_range(-0.32, 0.32)) / cnt
		var ln := r.randf_range(0.6, 1.3) * CRACK_R * (1.4 if r.randf() < 0.25 else 1.0)
		var pts := _crack_path(r, Vector2.from_angle(an) * 0.05, an, ln)
		rays.append(pts)
		_ribbon(st, pts, 0.013, 0.0)
		for b in r.randi_range(2, 4):
			var m := r.randi_range(2, pts.size() - 2)
			var bp := _crack_path(r, pts[m], an + r.randf_range(0.45, 1.0) * (1.0 if r.randf() < 0.5 else -1.0), ln * r.randf_range(0.2, 0.45))
			_ribbon(st, bp, 0.007, pts[m].length())
	# кольца: не целые, рвутся
	for q in 3:
		var rad := CRACK_R * (0.25 + 0.27 * q)
		for k in cnt:
			if r.randf() < 0.36:
				continue
			var a := _on_ray(rays[k], rad * r.randf_range(0.85, 1.15))
			var b := _on_ray(rays[(k + 1) % cnt], rad * r.randf_range(0.85, 1.15))
			var pts := [a]
			for s in range(1, 4):
				pts.append(a.lerp(b, s / 4.0) * r.randf_range(0.98, 1.10))
			pts.append(b)
			_ribbon(st, pts, 0.005, rad, false)
	# битая крошка под ногой
	for k in 14:
		var p := Vector2.from_angle(r.randf() * TAU) * r.randf_range(0.02, 0.3)
		_ribbon(st, _crack_path(r, p, r.randf() * TAU, r.randf_range(0.06, 0.2)), 0.009, p.length())
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = lk[5]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 120.0
	add_child(mi)
	mi.global_position = Vector3(at.x, c.y + 0.012, at.z)
	mi.set_instance_shader_parameter("grow", 0.0)
	var tw := mi.create_tween()
	tw.tween_method(func(v: float) -> void: mi.set_instance_shader_parameter("grow", v), 0.15, 3.6, 0.55).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUART)
	var q := [Vector3(at.x, c.y, at.z), mi, false, 0.0]
	lk[3].append(q)
	return q

func _crack_path(r: RandomNumberGenerator, from: Vector2, an: float, ln: float) -> Array:
	var pts := [from]
	var n := maxi(3, int(ln / 0.12))
	var p := from
	var dev := 0.0
	for i in n:
		dev = dev * 0.4 + r.randf_range(-0.42, 0.42)
		p += Vector2.from_angle(an + dev) * ln / n
		pts.append(p)
	return pts

func _on_ray(pts: Array, rad: float) -> Vector2:
	for p: Vector2 in pts:
		if p.length() >= rad:
			return p
	return pts[-1]

func _ortho(pts: Array, i: int) -> Vector2:
	var a: Vector2 = pts[maxi(i - 1, 0)]
	var b: Vector2 = pts[mini(i + 1, pts.size() - 1)]
	return (b - a).normalized().orthogonal()

## Лента вдоль ломаной: белая жилка и полупрозрачный ореол по бокам.
func _ribbon(st: SurfaceTool, pts: Array, w: float, start: float, taper := true) -> void:
	var run := start
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var ka := 1.0 - float(i) / (pts.size() - 1) if taper else 0.8
		var kb := 1.0 - float(i + 1) / (pts.size() - 1) if taper else 0.8
		var da := _ortho(pts, i)
		var db := _ortho(pts, i + 1)
		var ln := a.distance_to(b)
		var sa := w * (0.2 + 0.8 * ka)
		var sb := w * (0.2 + 0.8 * kb)
		var core := Color(0.93, 0.98, 1.0, 0.95)
		# полосы поперёк: [от, до (в долях ширины), прозрачность у краёв, высота]
		for lay: Array in [[-1.0, 1.0, 0.95, 0.95, 0.004], [1.0, 6.0, 0.30, 0.0, 0.0], [-1.0, -6.0, 0.30, 0.0, 0.0]]:
			var v := [[a + da * sa * lay[0], run, lay[2]], [a + da * sa * lay[1], run, lay[3]], [b + db * sb * lay[0], run + ln, lay[2]], [b + db * sb * lay[1], run + ln, lay[3]]]
			for k: int in [0, 1, 2, 2, 1, 3]:
				core.a = v[k][2]
				st.set_color(core)
				st.set_normal(Vector3.UP)
				st.set_uv(Vector2(v[k][1], 0))
				st.add_vertex(Vector3(v[k][0].x, lay[4], v[k][0].y))
		run += ln

## Карта проломов озера (создаётся с первым проломом).
func _hole_map(lk: Array) -> Array:
	if lk[6] == null:
		var L: Array = lk[0]
		var sz := int(L[1] * 2.9 / HOLE_PX)
		var img := Image.create_empty(sz, sz, false, Image.FORMAT_R8)
		var tex := ImageTexture.create_from_image(img)
		var mn := Vector2(L[0].x, L[0].z) - Vector2.ONE * sz * HOLE_PX * 0.5
		lk[6] = [img, tex, mn, sz, _noise(lk[0][0].x, 0.9)]
		for m: ShaderMaterial in [lk[4], lk[5]]:
			m.set_shader_parameter("hole_tex", tex)
			m.set_shader_parameter("hole_min", mn)
			m.set_shader_parameter("hole_size", sz * HOLE_PX)
			m.set_shader_parameter("has_holes", true)
	return lk[6]

func _break_at(lk: Array, at: Vector3, r: float) -> bool:
	var c: Vector3 = lk[0][0]
	var fresh := []
	for q in lk[2]:
		if not q[2] and Vector2(q[0].x + c.x - at.x, q[0].z + c.z - at.z).length() < r:
			q[2] = true
			fresh.append(q)
			(lk[1] as StaticBody3D).shape_owner_set_disabled(q[1], true)
	if fresh.is_empty():
		return false
	# рисуем пролом: контур из сломанных ячеек с рваным краем
	var hm := _hole_map(lk)
	var img: Image = hm[0]
	var nz: FastNoiseLite = hm[4]
	var ext := r + HEX + 0.5
	var x0 := maxi(0, int((at.x - ext - hm[2].x) / HOLE_PX))
	var y0 := maxi(0, int((at.z - ext - hm[2].y) / HOLE_PX))
	var x1 := mini(hm[3] - 1, int((at.x + ext - hm[2].x) / HOLE_PX))
	var y1 := mini(hm[3] - 1, int((at.z + ext - hm[2].y) / HOLE_PX))
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var p := Vector2(hm[2].x + (x + 0.5) * HOLE_PX, hm[2].y + (y + 0.5) * HOLE_PX)
			var w := p + Vector2(nz.get_noise_2d(p.x, p.y), nz.get_noise_2d(p.x + 70.0, p.y - 30.0)) * 0.55
			var sd := -9.0
			for q in fresh:
				var v := (w - Vector2(q[0].x + c.x, q[0].z + c.z)).abs()
				sd = maxf(sd, HEX * 0.866 - maxf(v.x, v.x * 0.5 + v.y * 0.866))
			var val := clampf(0.5 + sd * 0.5, 0.0, 1.0)
			if val > img.get_pixel(x, y).r:
				img.set_pixel(x, y, Color(val, 0, 0))
	(hm[1] as ImageTexture).update(img)
	# сама трещина больше не считается, но её лучи вокруг пролома остаются видны
	for k in range(lk[3].size() - 1, -1, -1):
		var q: Array = lk[3][k]
		if Vector2(q[0].x - at.x, q[0].z - at.z).length() < r * 0.7:
			lk[3].remove_at(k)
			if _patch == q:
				_patch = []
	_spawn_floes(Vector3(at.x, c.y - 0.42, at.z), r)
	_float_loot(lk)
	return true

## Обломки льда, что остались плавать в проломе.
func _spawn_floes(at: Vector3, r: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in rng.randi_range(5, 8):
		var b := Trees.Builder.new()
		var n := rng.randi_range(5, 7)
		var s := rng.randf_range(0.22, 0.52)
		var top := PackedVector3Array()
		var bot := PackedVector3Array()
		var mid := PackedVector3Array()
		var cols := PackedColorArray()
		for k in n:
			var an := TAU * (k + rng.randf_range(-0.3, 0.3)) / n
			var d := Vector3(cos(an), 0, sin(an)) * s * rng.randf_range(0.75, 1.15)
			top.append(d + Vector3(0, 0.06, 0))
			bot.append(d * 0.9 - Vector3(0, 0.14, 0))
			mid.append(Vector3(0, 0.06, 0))
			cols.append(Color(0, 0.55, 0))
		b.tube([mid, top], [cols, cols])
		b.tube([top, bot], [cols, cols])
		var mi := MeshInstance3D.new()
		mi.mesh = _amesh(_pack(b)[0])
		mi.material_override = ice_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 90.0
		add_child(mi)
		var o := Vector2.from_angle(TAU * i / 6.0 + rng.randf()) * r * rng.randf_range(0.15, 0.72)
		mi.global_position = at + Vector3(o.x, 0.2, o.y)
		mi.rotation = Vector3(rng.randf_range(-0.5, 0.5), rng.randf() * TAU, rng.randf_range(-0.5, 0.5))
		_floes.append([mi, at.y, rng.randf() * TAU])

func _update_floes() -> void:
	var tm := Time.get_ticks_msec() * 0.001
	for f in _floes:
		var n: MeshInstance3D = f[0]
		if n.global_position.distance_squared_to(hero.global_position) > 60.0 * 60.0:
			continue
		n.global_position.y = lerpf(n.global_position.y, f[1] + sin(tm * 1.3 + f[2]) * 0.03, 0.08)
		n.rotation.x = lerpf(n.rotation.x, sin(tm * 0.9 + f[2]) * 0.07, 0.05)
		n.rotation.z = lerpf(n.rotation.z, cos(tm * 1.1 + f[2] * 2.0) * 0.07, 0.05)

## Проломить лёд вокруг точки.
func break_ice(at: Vector3, r := HOLE_R) -> bool:
	for lk in _lakes:
		var c: Vector3 = lk[0][0]
		if Vector2(at.x - c.x, at.z - c.z).length() > lk[0][1] * 1.4 + 2.0 or absf(at.y - c.y) > 4.0:
			continue
		if _break_at(lk, at, r) and not _net_in:
			ice_broken.emit(at, r)
		noise.emit(at, 140.0)
		_sound(SND_CRACK.pick_random(), Vector3(at.x, c.y, at.z), 2.0)
		_sound(SND_SPLASH, Vector3(at.x, c.y, at.z), -2.0)
		_puff(Vector3(at.x, c.y, at.z), 70, 1.6)
		return true
	return false

func _update_lakes(delta: float) -> void:
	var p := hero.global_position
	hero.water_y = -INF
	_mercy = maxf(0.0, _mercy - delta)
	var on_lake := false
	if hero.is_on_floor():
		for k in hero.get_slide_collision_count():
			var col := hero.get_slide_collision(k).get_collider()
			if col and col.has_meta("lake"):
				on_lake = true
	_off_t = 0.0 if on_lake else _off_t + delta
	for lk in _lakes:
		var c: Vector3 = lk[0][0]
		var d := Vector2(p.x - c.x, p.z - c.z).length()
		if d > lk[0][1] * 1.4 + 3.0 or absf(p.y - c.y) > 6.0:
			continue
		# вода
		if terrain.lake_at(p.x, p.z) == lk[0] and p.y < c.y - 0.15:
			hero.water_y = c.y - 0.42
			_mercy = 1.5
			if not hero.in_water:
				hero.in_water = true
				survival.warmth *= 1.0 - WATER_COLD
				_sound(SND_SPLASH, p, 0.0)
				_puff(Vector3(p.x, c.y, p.z), 60, 1.4)
				toast.emit("Провалился в ледяную воду! Половина тепла ушла. Пробел — выпрыгнуть на лёд")
			else:
				survival.warmth = maxf(0.0, survival.warmth - 5.0 * delta)
		_step_on(lk, p, on_lake, delta)
	if hero.water_y == -INF:
		hero.in_water = false

## Трескается и ломается под ногами.
func _step_on(lk: Array, p: Vector3, on_lake: bool, delta: float) -> void:
	var here := Vector2(p.x, p.z)
	# сошёл с трещины (или подпрыгнул и приземлился снова)
	for q in lk[3]:
		if not q[2] and (_off_t > 0.25 or here.distance_to(Vector2(q[0].x, q[0].z)) > CRACK_R + 0.35):
			q[2] = true
			if q == _patch:
				_patch = []
	if not on_lake:
		return
	var cell: Array = _cell_at(lk, p)
	if cell.is_empty() or not cell[3]:
		return
	var inside := false
	for q in lk[3]:
		var dd := here.distance_to(Vector2(q[0].x, q[0].z))
		if q[2] and dd < CRACK_R * 0.8 and _mercy <= 0.0:
			toast.emit("Треснувший лёд проломился!")
			break_ice(p)
			return
		if dd < CRACK_R:
			inside = inside or not q[2]
	if not _patch.is_empty() and here.distance_to(Vector2(_patch[0].x, _patch[0].z)) < CRACK_R:
		_patch[3] += delta
		if _patch[3] > STAND_S:
			toast.emit("Лёд не выдержал!")
			break_ice(p)
		return
	if inside:
		return
	if _mercy > 0.0:
		return
	_patch = _add_crack(lk, p)
	noise.emit(p, 110.0)
	_sound(SND_CRACK.pick_random(), p, -3.0)
	_puff(Vector3(p.x, lk[0][0].y, p.z), 12, 0.4)
	if lk[3].size() == 1:
		toast.emit("Лёд треснул! Второй раз на это место не наступай")

# ---------------- глыба с деревяшками ----------------

## Где на озере стоит глыба (от середины): там, где до берега дальше всего.
func _block_spot(L: Array) -> Vector3:
	var c: Vector3 = L[0]
	var best := Vector3.ZERO
	var be := INF
	for j in range(-6, 7):
		for i in range(-9, 10):
			var p: Vector3 = Vector3(i, 0, j) * L[1] * 0.1
			var e: float = terrain.lake_e(L, c.x + p.x, c.z + p.z) + p.length() * 0.05
			if e < be:
				be = e
				best = p
	return best

var _wood_mat := StandardMaterial3D.new()
const BLOCK_SIZE := Vector3(1.25, 1.15, 1.1)

func _put_block(lk: Array) -> void:
	var at: Vector3 = lk[0][0] + lk[7]
	var r := RandomNumberGenerator.new()
	r.seed = hash(at)
	var sd := r.randi() & 0xffff
	var n := Node3D.new()
	n.set_meta("ice_block", true)
	add_child(n)
	var c := at + Vector3(0, 0.68, 0)
	n.global_position = c
	n.rotation.y = r.randf() * TAU
	var ice := MeshInstance3D.new()
	ice.mesh = Blob.mesh(sd, 0.24, BLOCK_SIZE)
	var mt := _ice()
	mt.render_priority = -8
	ice.material_override = mt
	ice.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ice.visibility_range_end = 500.0
	n.add_child(ice)
	ice.set_instance_shader_parameter("window_at", Vector4(c.x, c.y, c.z, 4.5))
	for i in 7:
		var s := _cap(r.randf_range(0.085, 0.125), r.randf_range(1.25, 1.6))
		var mi := MeshInstance3D.new()
		mi.mesh = s
		mi.material_override = _wood_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 200.0
		mi.position = Vector3(0, -0.28 + 0.21 * (i / 3) + r.randf_range(-0.03, 0.03), -0.3 + 0.3 * (i % 3))
		mi.rotation = Vector3(0, r.randf_range(-0.3, 0.3) + (0.0 if i / 3 != 1 else 0.6), PI / 2 + r.randf_range(-0.12, 0.12))
		n.add_child(mi)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var hull := ConvexPolygonShape3D.new()
	hull.points = Blob.points(sd, 0.24, BLOCK_SIZE)
	cs.shape = hull
	body.add_child(cs)
	n.add_child(body)
	_blocks.append([n, ice, c, 0, lk])

## Глыба под прицелом (как у зверей: {node, pos}).
func block_aim(from: Vector3, dir: Vector3, far: float) -> Dictionary:
	for b in _blocks:
		var c: Vector3 = b[2]
		if c.distance_squared_to(from) > 400.0:
			continue
		var k := dir.dot(c - from)
		if k <= 0.0:
			continue
		var off := (from + dir * k).distance_to(c)
		if off > 1.15:
			continue
		var hit := maxf(0.0, k - sqrt(1.3225 - off * off))
		if hit < far + 0.7:
			return {"node": b[0], "pos": from + dir * hit}
	return {}

func net_break_ice(at: Vector3, r: float) -> void:
	_net_in = true
	break_ice(at, r)
	_net_in = false

func net_hit_block(c: Vector3) -> void:
	for b in _blocks:
		if (b[2] as Vector3).distance_to(c) < 0.5:
			hit_block(b[0], true)
			return

func net_icicle(at: Vector3) -> void:
	var ck := Vector2i(floori(at.x / 24.0), floori(at.z / 24.0))
	for q in _icicles.get(ck, []):
		if q[4] == 0 and (q[0] as Vector3).distance_to(at) < 0.3:
			q[4] = 2
			_sound(SND_CRACK.pick_random(), at, -8.0)
			_drop_icicle(q, (q[2] as MultiMesh).get_instance_transform(q[3]))
			return

func hit_block(node: Node3D, from_net := false) -> void:
	for b in _blocks:
		if b[0] != node:
			continue
		b[3] += 1
		var c: Vector3 = b[2]
		if not from_net:
			block_hit.emit(c)
		_sound(SND_ICICLE.pick_random(), c, 0.0)
		_puff(c, 24, 0.8)
		if b[3] < BLOCK_HITS:
			(b[1] as MeshInstance3D).set_instance_shader_parameter("cracked", float(b[3]) / BLOCK_HITS)
			var tw := node.create_tween()
			tw.tween_property(node, "scale", Vector3.ONE * 0.96, 0.05)
			tw.tween_property(node, "scale", Vector3.ONE, 0.12)
			return
		_blocks.erase(b)
		_sound(SND_CRACK.pick_random(), c, 2.0)
		_puff(c, 120, 1.6)
		node.queue_free()
		_drop_loot(Vector3(c.x, b[4][0][0].y, c.z))
		_float_loot(b[4])
		return

## Что выпадает из глыбы. Пока деревяшки.
func _drop_loot(at: Vector3) -> void:
	if loot_cb.is_valid():
		loot_cb.call(at)
		toast.emit("Глыба раскололась! Забери деревяшки")
		return
	for i in BLOCK_LOOT:
		var o := Vector2.from_angle(TAU * i / BLOCK_LOOT) * 0.55
		fuel.add_point(at + Vector3(o.x, 0.0, o.y), terrain._king)
	toast.emit("Глыба раскололась! Забери деревяшки")

## Деревяшки, под которыми больше нет льда, плавают в проломе.
func _float_loot(lk: Array) -> void:
	var c: Vector3 = lk[0][0]
	for it in fuel.items:
		var at: Vector3 = it[1]
		if it[3] or it[4] != terrain._king or absf(at.y - c.y) > 0.1 or terrain.lake_at(at.x, at.z) != lk[0]:
			continue
		var cell := _cell_at(lk, at)
		if cell.is_empty() or not cell[2]:
			continue
		it[1] = Vector3(at.x, c.y - 0.44, at.z)
		var n: Node3D = it[2]
		n.create_tween().tween_property(n, "global_position", it[1], 0.35).set_ease(Tween.EASE_IN)

# ---------------- сосульки ----------------

func _update_icicles(delta: float) -> void:
	var p := hero.global_position
	var hs := Vector2(hero.velocity.x, hero.velocity.z).length()
	# срываются и от шага, и от бега; стоишь — висят
	var moving: bool = hero.is_on_floor() and hero.knock_t <= 0.0 and hs > 1.0
	var here: float = terrain.height_at(p.x, p.z) if moving else 0.0
	var ck := Vector2i(floori(p.x / 24.0), floori(p.z / 24.0))
	for i in range(-1, 2):
		for j in range(-1, 2):
			for q in _icicles.get(ck + Vector2i(i, j), []):
				if q[4] == 2:
					continue
				var at: Vector3 = q[0]
				var mm: MultiMesh = q[2]
				if q[4] == 0:
					# срывается заранее: ровно к тому мигу, когда герой, не меняя шага, окажется под ней
					if moving and at.y > p.y + 1.0 and at.y < p.y + 30.0 and _icicle_aim(at, q[1], p, here) < 0.6 and randf() < delta * 9.0:
						q[4] = 2
						_sound(SND_CRACK.pick_random(), at, -8.0)
						toast.emit("Сосулька срывается! Стой или сворачивай")
						icicle_shaken.emit(at)
						_drop_icicle(q, mm.get_instance_transform(q[3]))
				else:
					q[5] -= delta
					var xf := mm.get_instance_transform(q[3])
					xf.origin = at + Vector3(randf_range(-0.05, 0.05), 0, randf_range(-0.05, 0.05))
					mm.set_instance_transform(q[3], xf)
					if q[5] <= 0.0:
						q[4] = 2
						_drop_icicle(q, xf)
	for f in _falling.duplicate():
		var n: MeshInstance3D = f[0]
		f[1] += ICICLE_G * delta
		n.global_position.y -= f[1] * delta
		var tip := n.global_position - Vector3(0, f[2], 0)
		var rel := p - tip
		if Vector2(rel.x, rel.z).length() < 0.85 and rel.y > -1.5 and rel.y < f[2]:
			if hero.hp <= ICICLE_DMG:
				hero.death_cause = "Тебя пришибло сосулькой…"
			hero.take_hit(ICICLE_DMG, Vector3(rel.x, 0.4, rel.z).normalized() * 4.0)
			toast.emit("Сосулька! −%d" % int(ICICLE_DMG))
			_shatter(f, tip)
			continue
		if f[3] - n.global_position.y < 2.5:
			continue        # ещё не отделилась от козырька
		var sp := get_world_3d().direct_space_state
		var q := PhysicsRayQueryParameters3D.create(tip + Vector3(0, 1.2, 0), tip - Vector3(0, 0.1, 0), NO_FRIENDS)
		q.exclude = [hero.get_rid()]
		if not sp.intersect_ray(q).is_empty() or tip.y < terrain.height_at(tip.x, tip.z) - 1.0:
			_shatter(f, tip)

## На сколько метров герой разминётся с сосулькой, если она начнёт срываться прямо сейчас.
func _icicle_aim(at: Vector3, ln: float, p: Vector3, here: float) -> float:
	var v := Vector2(hero.velocity.x, hero.velocity.z)
	var y := p.y
	var f := Vector2.ZERO
	for k in 2:        # второй раз — уже с высотой земли там, куда он придёт
		var h := at.y - 0.4 - ln - (y + 1.0)
		var t := ICICLE_SHAKE + sqrt(2.0 * maxf(h, 0.0) / ICICLE_G)
		f = Vector2(p.x, p.z) + v * t
		if k == 0:
			if f.distance_to(Vector2(at.x, at.z)) > 4.0:
				return INF
			y = p.y + terrain.height_at(f.x, f.y) - here
	return f.distance_to(Vector2(at.x, at.z))

func _drop_icicle(q: Array, xf: Transform3D) -> void:
	(q[2] as MultiMesh).set_instance_transform(q[3], Transform3D(Basis.from_scale(Vector3.ONE * 0.001), q[0]))
	var mi := MeshInstance3D.new()
	mi.mesh = _icicle_mesh
	mi.material_override = ice_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_transform = Transform3D(xf.basis, q[0] - Vector3(0, 0.4, 0))
	_falling.append([mi, 0.0, q[1], mi.global_position.y])

func _shatter(f: Array, at: Vector3) -> void:
	_sound(SND_ICICLE.pick_random(), at, 0.0)
	_puff(at, 40, 0.7)
	(f[0] as Node).queue_free()
	_falling.erase(f)

# ---------------- мелочи ----------------

func _sound(s: AudioStream, at: Vector3, db: float) -> void:
	var a := AudioStreamPlayer3D.new()
	a.stream = s
	a.volume_db = db
	a.unit_size = 12.0
	a.pitch_scale = randf_range(0.92, 1.08)
	add_child(a)
	a.global_position = at
	a.play()
	a.finished.connect(a.queue_free)

## Брызги льда.
func _puff(at: Vector3, n: int, size: float) -> void:
	var p := GPUParticles3D.new()
	p.amount = n
	p.lifetime = 1.0
	p.one_shot = true
	p.explosiveness = 1.0
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = size * 0.6
	pm.direction = Vector3.UP
	pm.spread = 65.0
	pm.initial_velocity_min = 1.5
	pm.initial_velocity_max = 5.5
	pm.gravity = Vector3(0, -11, 0)
	pm.scale_min = 0.4
	pm.scale_max = 1.3
	p.process_material = pm
	var m := BoxMesh.new()
	m.size = Vector3(0.09, 0.07, 0.11)
	var mt := StandardMaterial3D.new()
	mt.albedo_color = Color(0.80, 0.92, 0.98)
	mt.roughness = 0.2
	m.material = mt
	p.draw_pass_1 = m
	add_child(p)
	p.global_position = at
	p.emitting = true
	get_tree().create_timer(2.5).timeout.connect(p.queue_free)

func _physics_process(delta: float) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	var p := hero.global_position
	if hero.flying or (hero.dead and not hero.downed) or not terrain.in_kingdom(p.x, p.z, -30.0):
		hero.water_y = -INF
		hero.in_water = false
		return
	_update_lakes(delta)
	_update_floes()
	_update_icicles(delta)

# ---------------- вмёрзшие вещи ----------------

func _put_relic(i: int, at: Vector2) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = hash([i, at])
	var g: float = terrain.height_at(at.x, at.y)
	var c := Vector3(at.x, g + 1.05, at.y)
	var size := Vector3(2.5, 1.9, 2.1)
	var ice := MeshInstance3D.new()
	var sd := r.randi() & 0xffff
	ice.mesh = Blob.mesh(sd, 0.22, size)
	var mt := _ice()
	mt.render_priority = -19
	ice.material_override = mt
	ice.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ice)
	var yaw := r.randf() * TAU
	ice.global_transform = Transform3D(Basis(Vector3.UP, yaw), c)
	ice.set_instance_shader_parameter("window_at", Vector4(c.x, c.y, c.z, 5.5))
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var hull := ConvexPolygonShape3D.new()
	hull.points = Blob.points(sd, 0.22, size)
	cs.shape = hull
	body.add_child(cs)
	add_child(body)
	body.global_transform = ice.global_transform
	var n := Node3D.new()
	add_child(n)
	n.global_transform = Transform3D(Basis(Vector3.UP, yaw + 0.4) * Basis(Vector3.BACK, r.randf_range(-0.25, 0.25)), c)
	match i % 4:
		0: _skis(n)
		1: _backpack(n)
		2: _tent(n)
		3: _lantern(n)
	for ch in n.get_children():
		(ch as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(ch as MeshInstance3D).visibility_range_end = 200.0

func _part(n: Node3D, m: Mesh, col: Color, pos: Vector3, rot := Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	var mt := StandardMaterial3D.new()
	mt.albedo_color = col
	mt.roughness = 0.8
	mi.material_override = mt
	mi.position = pos
	mi.rotation = rot
	n.add_child(mi)

func _cap(r: float, h: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = r
	m.height = h
	m.radial_segments = 16
	m.rings = 6
	return m

func _box(s: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = s
	return m

func _skis(n: Node3D) -> void:
	for s in [-1.0, 1.0]:
		_part(n, _box(Vector3(0.13, 2.1, 0.035)), Color(0.80, 0.22, 0.16), Vector3(0.16 * s, 0, 0.06 * s), Vector3(0, 0, 0.35 * s))
		_part(n, _box(Vector3(0.14, 0.22, 0.08)), Color(0.16, 0.15, 0.17), Vector3(0.13 * s, -0.05, 0.1 * s), Vector3(0, 0, 0.35 * s))
		_part(n, _cap(0.02, 1.8), Color(0.60, 0.44, 0.26), Vector3(0.62 * s, -0.05, -0.1), Vector3(0.1, 0, -0.2 * s))

func _backpack(n: Node3D) -> void:
	_part(n, _cap(0.42, 1.25), Color(0.24, 0.40, 0.24), Vector3.ZERO)
	_part(n, _cap(0.30, 0.85), Color(0.29, 0.47, 0.28), Vector3(0, -0.12, 0.28))
	_part(n, _cap(0.17, 1.05), Color(0.72, 0.52, 0.24), Vector3(0, 0.66, 0), Vector3(0, 0, PI / 2))
	for s in [-1.0, 1.0]:
		_part(n, _box(Vector3(0.07, 0.9, 0.03)), Color(0.36, 0.23, 0.13), Vector3(0.2 * s, 0.05, 0.50))

func _tent(n: Node3D) -> void:
	var p := PrismMesh.new()
	p.size = Vector3(2.0, 1.3, 1.5)
	_part(n, p, Color(0.88, 0.58, 0.18), Vector3(0, -0.1, 0), Vector3(0, 0, 0.12))
	_part(n, _box(Vector3(0.5, 0.75, 0.02)), Color(0.22, 0.15, 0.1), Vector3(0.02, -0.34, 0.76), Vector3(0, 0, 0.12))
	_part(n, _cap(0.03, 1.5), Color(0.5, 0.36, 0.22), Vector3(-0.05, 0.0, 0.78), Vector3(0, 0, 0.12))

func _lantern(n: Node3D) -> void:
	var c := CylinderMesh.new()
	c.top_radius = 0.24
	c.bottom_radius = 0.28
	c.height = 0.5
	_part(n, c, Color(0.98, 0.80, 0.36), Vector3.ZERO)
	var d := CylinderMesh.new()
	d.top_radius = 0.12
	d.bottom_radius = 0.34
	d.height = 0.22
	_part(n, d, Color(0.26, 0.24, 0.26), Vector3(0, 0.36, 0))
	_part(n, d, Color(0.26, 0.24, 0.26), Vector3(0, -0.34, 0))
	var t := TorusMesh.new()
	t.inner_radius = 0.19
	t.outer_radius = 0.23
	_part(n, t, Color(0.26, 0.24, 0.26), Vector3(0, 0.58, 0), Vector3(PI / 2, 0, 0))


# ---------------- ледяные склоны: видимая лента ----------------
var _slide_mat: StandardMaterial3D
## Одна сетка на склон: светлая гладкая лента, тёмно-синие полосы у бортиков и пунктир по центру (вниз по склону).
func _put_slides() -> void:
	if _slide_mat == null:
		_slide_mat = StandardMaterial3D.new()
		_slide_mat.vertex_color_use_as_albedo = true
		_slide_mat.roughness = 0.1
		_slide_mat.metallic_specular = 0.8
		_slide_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	const COLS := 20
	for i in slides.size():
		var S: Dictionary = slides[i]
		var rows := int(S.len / 4.0)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for r in rows:
			for c in COLS:
				var q := []
				for dr: int in [0, 1]:
					for dc: int in [0, 1]:
						var t := float(r + dr) / rows
						var u := -1.0 + 2.0 * float(c + dc) / COLS
						var col := Color(0.80, 0.95, 1.0)
						var au := absf(u)
						if au > 0.68 and au < 0.86:
							col = Color(0.36, 0.62, 0.86)
						elif au >= 0.95:
							col = Color(0.95, 0.99, 1.0)
						elif au < 0.1 and fmod(t * S.len, 20.0) < 10.0:
							col = Color(0.42, 0.68, 0.90)
						q.append([slide_point(i, t, u), col])
				for tri: Array in [[0, 2, 1], [1, 2, 3]]:
					for k: int in tri:
						st.set_color(q[k][1])
						st.add_vertex(q[k][0])
		st.generate_normals()
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = _slide_mat
		mi.visibility_range_end = 1500.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
