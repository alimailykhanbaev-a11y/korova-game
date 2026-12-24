extends Node3D
## Большая гора. Земля нарезана на плитки 200 × 200 м. Вся гора сразу видна издалека
## (грубая сетка), а подробная земля, столкновения, лес и камни есть только в той локации,
## где сейчас герои. Когда что включать и выключать — решает scripts/locations.gd.

const SIZE := 4000.0          # ширина карты (запад — восток)
const HALF := SIZE * 0.5      # западный, восточный и южный край
const STEP := 2.0             # шаг подробной сетки
const Z_NORTH := -3200.0      # северный край (карту продлевать сюда)
const TILE := 100             # клеток в плитке
const TN := TILE + 1
const TILE_M := TILE * STEP
const NTX := int(SIZE / TILE_M)
const NTZ := int((HALF - Z_NORTH) / TILE_M)
const LOD_STEP := 4           # дальний вид: каждая 4-я вершина (8 м)
const LOD_DIST := 700.0

# ---------- то, что не меняется никогда: лагерь, поле с деревней охотников и гора 6 ----------
var SPAWN := Vector2(0.0, 1680.0)
const PEN := Vector2(12.5, 7.25)     # загон: центр, насколько от SPAWN (сбоку от избушки)
const CABIN := Vector2(0.0, 9.6)     # избушка лагеря: насколько от SPAWN (вход смотрит на гору)
var WALL_SOUTH := 1820.0      # невидимая стенка за деревней (140 м от старта)
const WALL_SIDE := 1975.0     # стенки с запада и востока
const WALL_NORTH := Z_NORTH + 25.0
var FIELD_START := 1770.0     # отсюда земля плавно переходит в поле
var VILLAGE := Vector2(30.0, 2000.0)  # дальняя деревня в поле

var SUMMIT := Vector2(0.0, -2000.0)   # вершина главной горы: избушка с коровой
var SUMMIT_H := 2312.0
var alt0 := 0.0

# ---------- локации ----------
## Гора одна и сплошная, поперёк неё от края до края стоят ледяные стены (scripts/icewall.gd).
## Стена k отделяет локацию k (ниже, к деревне) от локации k + 1 (выше).
## Новая локация = ещё одна строчка здесь (и имя в LEVEL_NAMES в main.gd).
## [z посередине карты, насколько прогнута к северу по краям]
var WALLS := [
	[880.0, 0.00010],
	[-60.0, 0.00010],
	[-1000.0, 0.00008],
]
# ---------- порядок локаций (25.12.2026) ----------
## Место — номер по высоте (0 внизу, 3 у вершины), вид — что там за локация (номер строки в NATURE и LEVEL_NAMES).
## Подножие всегда внизу, остальные три перемешаны по зерну. Зёрна меньше ORDER_FROM — старый порядок:
## прежние сохранения и проверки с --seed=число дают ту же гору, что и раньше.
enum { FOOT, FOREST, ICE, CRAGS_LOC }
const ORDER_FROM := 1000000
var order := [FOOT, FOREST, ICE, CRAGS_LOC]      # место → вид
var wide := 0.95                                 # гора шире — меньше: в новом порядке уклон локации держится и по бокам
var _mtn := 3                                    # место Крутых скал

static func new_seed() -> int:
	return randi_range(ORDER_FROM + 1, ORDER_FROM + 999999)

## Вид локации на месте l.
func biome(l: int) -> int:
	return order[l] if l >= 0 and l < order.size() else -1

## На каком месте стоит локация такого вида.
func place_of(b: int) -> int:
	return order.find(b)

func _set_order(sd: int) -> void:
	order = [FOOT, FOREST, ICE, CRAGS_LOC]
	if sd >= ORDER_FROM:
		var r := RandomNumberGenerator.new()
		r.seed = hash([sd, "порядок локаций"])
		for i in range(3, 1, -1):
			var j := r.randi_range(1, i)
			var q: int = order[i]
			order[i] = order[j]
			order[j] = q
	_mtn = place_of(CRAGS_LOC)
	wide = 0.95 if order == [FOOT, FOREST, ICE, CRAGS_LOC] else 0.7

## Склон горы для этого порядка: у каждой локации свой уклон, она несёт его с собой (лес пологий, скалы ~46°).
func _profile_pts() -> Array:
	if order == [FOOT, FOREST, ICE, CRAGS_LOC]:
		return PROFILE
	var shape := {
		FOREST: [[0.0, 0.0], [0.245, 0.244], [0.617, 0.537], [0.872, 0.829], [1.0, 1.0]],
		ICE: [[0.0, 0.0], [0.255, 0.217], [0.574, 0.517], [0.894, 0.883], [1.0, 1.0]],
		CRAGS_LOC: [[0.0, 0.0], [0.07, 0.05], [0.9, 0.93], [1.0, 1.0]],
	}
	var last: bool = _mtn == 3
	var rise := {FOREST: 410.0 if last else 500.0, ICE: 600.0 if last else 660.0, CRAGS_LOC: 760.0}
	var edge := [2880.0, 1940.0, 1000.0, 0.0]
	var out := [[4000, 0], [3480, 0], [3250, 100], [2880, 300]]
	var y := 300.0
	for l in range(1, 4):
		if l == 3 and last:
			out.append_array([[800, 1515], [500, 1830], [250, 2095], [0, 2360]])
			break
		var b: int = order[l]
		if l == 3:
			rise[b] = 2296.0 - y      # последние 100 м — пологая макушка вровень с площадкой избушки
		for q: Array in shape[b].slice(1):
			out.append([lerpf(edge[l - 1], edge[l] if l < 3 else 100.0, q[0]), y + rise[b] * q[1]])
		if l == 3:
			out.append([0, 2306])
		y += rise[b]
	out.reverse()
	return out

const WALL_T := 26.0          # толщина стены
const PASS_COUNT := 11        # проходов в каждой стене — через 330 м
const PASS_STEP := 330.0
const PASS_HW := 5.0          # полуширина прохода
const PASS_RAMP := 75.0       # насколько ровная тропа тянется в обе стороны от стены
var pass_shift := []           # сдвиг проходов каждой стены
var tunnels := []             # [x, точка на тропе у наружного края, направление внутрь, уклон, вид: 0 — арка, 1 — расщелина, номер стены, начало тропы, конец тропы]

const OUT_X := 7000.0         # насколько далеко тянется земля за картой
const OUT_Z0 := -9000.0
const OUT_Z1 := 7000.0
const OUTER_STEP := 20.0
const OUT_NX := int(OUT_X * 2.0 / OUTER_STEP) + 1
const OUT_NZ := int((OUT_Z1 - OUT_Z0) / OUTER_STEP) + 1
var outer_heights := PackedFloat32Array()

var n_base := FastNoiseLite.new()
var n_ridge := FastNoiseLite.new()
var n_col := FastNoiseLite.new()
var n_ring := FastNoiseLite.new()
var n_terr := FastNoiseLite.new()
# Вершина — горная местность (19.12.2026): гряды, шпили, ложбины со снегом
var n_crag := FastNoiseLite.new()       # рваные гряды
var n_crag2 := FastNoiseLite.new()      # средние скалы и неровность
var n_massif := FastNoiseLite.new()     # где горы выше, где ниже
var n_spire := FastNoiseLite.new()      # шпили: расстояние до ближайшей точки (ячейки)
var n_spire_id := FastNoiseLite.new()   # шпили: есть ли шпиль в этой ячейке, и какой высоты
var n_wind := FastNoiseLite.new()       # где ветер сдул снег
var crag_gain := 1.0                    # сила скал (для проверок: 0 — гладкая гора)
# боковые вершины: x, z, высота, ширина (нулевая — главная, только для подписи на карте).
# Гора 6 (PEAK6) не меняется, остальные в каждой игре новые — их ставит set_seed.
const PEAK6 := Vector4(-560, 1600, 165, 280)     # сразу слева от лагеря
var peaks := [Vector4(0, -2000, 0, 820), PEAK6]

# ---------- зерно мира ----------
## Одинаковое зерно — одинаковая гора (в мультиплеере хост рассылает своё зерно всем).
var world_seed := 0
var n_base0 := FastNoiseLite.new()      # постоянная земля: лагерь, поле, гора 6, дальний горизонт
var n_ridge0 := FastNoiseLite.new()
var prof0 := PackedFloat32Array()

func set_seed(sd: int) -> void:
	world_seed = sd
	_set_order(sd)
	var r := RandomNumberGenerator.new()
	r.seed = hash([sd, "гора"])
	n_base.seed = r.randi() & 0xffffff
	n_ridge.seed = r.randi() & 0xffffff
	n_ring.seed = r.randi() & 0xffffff
	# вершина чуть левее или правее, склон положе или круче
	SUMMIT = Vector2(r.randf_range(-320.0, 320.0), -2000.0)
	var pts := []
	for p in _profile_pts():
		var k := smoothstep(3300.0, 2600.0, p[0]) * smoothstep(0.0, 500.0, p[0])
		pts.append([p[0], p[1] * (1.0 + k * r.randf_range(-0.07, 0.07))])
	prof = _smooth_profile(pts)
	SUMMIT_H = 2312.0      # площадка ниже пика (2360): макушка срезана, склон подходит к краю вровень
	for w in WALLS.size():
		WALLS[w][0] += r.randf_range(-35.0, 35.0)
		pass_shift.append(r.randf_range(-70.0, 70.0))
		r.randi()      # бросок остался от прежних расщелин: без него горы с теми же номерами стали бы другими
	_init_crags(sd)
	# боковые вершины: с каждой стороны в каждой локации может быть, а может и не быть
	peaks = [Vector4(SUMMIT.x, SUMMIT.y, 0, 820), PEAK6]
	for band in [[1150, 1330, 200, 310, 300, 370], [200, 300, 220, 340, 290, 330], [-680, -560, 300, 470, 350, 400], [-2000, -1650, 280, 430, 390, 450]]:
		for side in [-1.0, 1.0]:
			if r.randf() < 0.45:
				continue
			var x: float = side * r.randf_range(1000.0, 1550.0)
			if band[0] == 1150 and side < 0.0:
				x = -r.randf_range(1250.0, 1600.0)      # не налезает на гору 6
			peaks.append(Vector4(x, r.randf_range(band[0], band[1]), r.randf_range(band[2], band[3]), r.randf_range(band[4], band[5])))

## Шум горной местности. Свой поток случайных чисел: остальные горы от зерна не меняются.
func _init_crags(sd: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = hash([sd, "скалы"])
	n_crag.seed = r.randi() & 0xffffff
	n_crag.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	n_crag.frequency = 0.0034
	n_crag.fractal_octaves = 2
	n_crag.fractal_gain = 0.3
	n_crag2.seed = r.randi() & 0xffffff
	n_crag2.fractal_type = FastNoiseLite.FRACTAL_FBM
	n_crag2.frequency = 0.0085
	n_crag2.fractal_octaves = 2
	n_massif.seed = r.randi() & 0xffffff
	n_massif.frequency = 0.0014
	n_massif.fractal_octaves = 2
	var ss := r.randi() & 0xffffff
	n_spire.seed = ss
	n_spire.noise_type = FastNoiseLite.TYPE_CELLULAR
	n_spire.frequency = 0.0085
	n_spire.cellular_distance_function = FastNoiseLite.DISTANCE_EUCLIDEAN
	n_spire.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	n_spire.cellular_jitter = 0.85
	n_spire_id.seed = ss
	n_spire_id.noise_type = FastNoiseLite.TYPE_CELLULAR
	n_spire_id.frequency = 0.0085
	n_spire_id.cellular_distance_function = FastNoiseLite.DISTANCE_EUCLIDEAN
	n_spire_id.cellular_return_type = FastNoiseLite.RETURN_CELL_VALUE
	n_spire_id.cellular_jitter = 0.85
	n_wind.seed = r.randi() & 0xffffff
	n_wind.frequency = 0.011
	n_wind.fractal_octaves = 3

## Прямая граница Крутых скал без мелких изгибов: a..b — на сколько метров внутрь нарастает (от нижней стены и от верхней).
func crag_band(x: float, z: float, a: float, b: float) -> float:
	var k := smoothstep(WALLS[_mtn - 1][0] - a, WALLS[_mtn - 1][0] - b, z)
	if _mtn < WALLS.size() and k > 0.0:
		var cx := clampf(x, -2300.0, 2300.0)
		k *= smoothstep(WALLS[_mtn][0] + 60.0, WALLS[_mtn][0] + 220.0, z + WALLS[_mtn][1] * cx * cx)
	return k

## Где горная местность (Крутые скалы, на любом месте): 0 — как раньше, 1 — полностью. Не у стены, не у самой избушки.
func crag_mask(x: float, z: float) -> float:
	if z > WALLS[_mtn - 1][0] + 80.0:
		return 0.0
	var m := smoothstep(-90.0, -400.0 if _mtn == WALLS.size() else -260.0, wall_s(_mtn - 1, x, z))
	if m <= 0.0:
		return 0.0
	if _mtn < WALLS.size():
		m *= smoothstep(70.0, 230.0, wall_s(_mtn, x, z))
		if m <= 0.0:
			return 0.0
	m *= smoothstep(60.0, 210.0, Vector2(x, z).distance_to(SUMMIT))
	m *= smoothstep(1990.0, 1850.0, absf(x)) * smoothstep(Z_NORTH + 10.0, Z_NORTH + 160.0, z)
	return m

## Насколько здесь голый хребет: 0 — ложбина, 1 — гребень (для цвета и для того, где лежит снег).
func crag_ridge(x: float, z: float) -> float:
	var k := _crag_freq(x, z)
	return clampf(n_crag.get_noise_2d(x * k, z * k) * 0.5 + 0.5, 0.0, 1.0)

## Масштаб частоты шума гряд: вблизи вершины вдвое реже (широкие покатые гребни), дальше как было.
func _crag_freq(x: float, z: float) -> float:
	if _mtn < WALLS.size():
		return 0.5
	return lerpf(0.5, 1.0, smoothstep(1100.0, 1700.0, Vector2(x, z).distance_to(SUMMIT)))

## Добавка к высоте горной местности: гряды + шпили + средние скалы. m — crag_mask.
func crag_add(x: float, z: float, m: float) -> float:
	var massif := n_massif.get_noise_2d(x, z) * 0.5 + 0.5          # 0..1
	var rr := crag_ridge(x, z)
	var fk := _crag_freq(x, z)
	var ak := 0.62 if _mtn < WALLS.size() else lerpf(0.62, 1.0, smoothstep(1100.0, 1700.0, Vector2(x, z).distance_to(SUMMIT)))      # амплитуда гряд вблизи вершины меньше
	# гребень закруглён: вместо острого излома — плавный холм (гипербола), основание широкое
	var t := 1.0 - rr
	var rd := clampf((1.0198 - sqrt(t * t + 0.04)) / 0.82, 0.0, 1.0)
	var ridge := pow(rd, 1.25) * (16.0 + 28.0 * massif) * ak
	var mv := clampf(n_crag2.get_noise_2d(x * fk, z * fk) * 0.5 + 0.5, 0.0, 1.0)
	var mid := smoothstep(0.3, 0.9, mv) * (6.0 + 12.0 * rr)
	# шпили — крупные округлые башни: вершина с нулевым наклоном, основание шире
	var d := n_spire.get_noise_2d(x * fk, z * fk) * 0.5 + 0.5
	var id := n_spire_id.get_noise_2d(x * fk, z * fk) * 0.5 + 0.5
	var sp := 0.0
	if id > 0.46:
		var tip := 1.0 - smoothstep(0.0, 0.34 + 0.1 * id, d)
		sp = tip * tip * (10.0 + 20.0 * id) * (0.5 + 0.5 * rr) * ak
	var lumps := n_crag2.get_noise_2d(x * 3.3 + 53.0, z * 3.3) * 3.2 + n_crag2.get_noise_2d(x * 7.0, z * 7.0 + 17.0) * 0.9      # мелкие округлые бугры
	# ступени-террасы и широкие бугры на пустых склонах
	var ter := n_crag2.get_noise_2d(x * 0.8 + 311.0, z * 0.8) * 0.5 + 0.5
	var st := ter * 9.0
	var steps := (floorf(st) + smoothstep(0.55, 0.95, st - floorf(st))) * 1.5
	var humps := smoothstep(0.55, 0.85, n_wind.get_noise_2d(x * 1.6, z * 1.6) * 0.5 + 0.5) * 5.0
	return (ridge + mid + sp + lumps + steps + humps) * m * crag_gain

## Сколько снега на горной местности: 0 — голый камень, 1 — белое. Снег лежит в ложбинах и пятнами.
func crag_snow(x: float, z: float, ny: float, h: float = 0.0) -> float:
	var rr := crag_ridge(x, z)
	var wd := n_wind.get_noise_2d(x, z) * 0.5 + 0.5
	var big := n_wind.get_noise_2d(x * 0.35 + 91.0, z * 0.35) * 0.5 + 0.5
	var k := smoothstep(0.88, 0.36, rr + (wd - 0.5) * 0.55 + (big - 0.5) * 0.4)
	k = maxf(k, smoothstep(0.6, 0.9, n_wind.get_noise_2d(x * 0.5, z * 3.0) * 0.5 + 0.5) * 0.5)      # снежные полосы вдоль склона
	if h != 0.0:      # снежные полосы на уступах: слои камня
		k = maxf(k, smoothstep(0.55, 0.85, sin(h * 0.45 + wd * 6.0)) * smoothstep(0.9, 0.55, ny) * 0.8)
	k *= smoothstep(0.3, 0.85, ny)
	return k

## Насколько место постоянное: 1 — лагерь, поле, гора 6; 0 — каждый раз новое.
func const_k(x: float, z: float) -> float:
	if z < 1000.0:
		return 0.0
	var a := smoothstep(420.0, 240.0, Vector2(x, z).distance_to(SPAWN))
	var b := smoothstep(520.0, 380.0, Vector2(x - PEAK6.x, z - PEAK6.y).length())
	return maxf(maxf(a, b), smoothstep(1700.0, 1790.0, z))

func _smooth_profile(pts: Array) -> PackedFloat32Array:
	var n := 400
	var line := PackedFloat32Array()
	var seg := 0
	for i in n:
		var d := i * PROF_STEP
		while seg < pts.size() - 2 and d > pts[seg + 1][0]:
			seg += 1
		line.append(lerpf(pts[seg][1], pts[seg + 1][1], (d - pts[seg][0]) / float(pts[seg + 1][0] - pts[seg][0])))
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var sum := 0.0
		var ws := 0.0
		for k in range(-10, 11):
			var w := 1.0 - absf(k) / 11.0
			sum += line[clampi(absi(i + k), 0, n - 1)] * w
			ws += w
		out[i] = sum / ws
	return out

# склон главной горы: расстояние от вершины → высота (после каждой стены — место поположе)
# верхние 1000 м («Крутые скалы») — ровно ~46°, без крутого верха: полкам есть где лечь (19.12.2026)
const PROFILE := [
	[0, 2360], [250, 2095], [500, 1830], [800, 1515], [1000, 1310], [1100, 1240], [1400, 1020],
	[1700, 840], [1940, 710], [2060, 640], [2300, 520], [2650, 400], [2880, 300], [3250, 100], [3480, 0], [4000, 0],
]
const PROF_STEP := 10.0
var prof := PackedFloat32Array()

func _init() -> void:
	n_base.seed = 7
	n_base.frequency = 0.0022
	n_base.fractal_octaves = 5
	n_ridge.seed = 11
	n_ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	n_ridge.frequency = 0.004
	n_ridge.fractal_octaves = 4
	n_col.seed = 3
	n_col.frequency = 0.02
	n_ring.seed = 57
	n_ring.frequency = 0.5
	n_terr.seed = 91
	n_terr.frequency = 0.012
	_init_crags(0)
	for pr in [[n_base0, n_base], [n_ridge0, n_ridge]]:
		pr[0].seed = pr[1].seed
		pr[0].frequency = pr[1].frequency
		pr[0].fractal_octaves = pr[1].fractal_octaves
		pr[0].fractal_type = pr[1].fractal_type
	prof0 = _smooth_profile(PROFILE)
	prof = prof0

## Где на этом x стоит стена k (её наружный, южный край).
func wall_z(k: int, x: float) -> float:
	var cx := clampf(x, -2300.0, 2300.0)
	return WALLS[k][0] - WALLS[k][1] * cx * cx + n_ring.get_noise_2d(x / 400.0, k * 50.0) * 80.0 \
		+ n_ring.get_noise_2d(x / 98.0 + 20.0, k * 50.0) * 26.0 \
		+ n_ring.get_noise_2d(x / 26.0 + 50.0, k * 50.0) * 8.0

## Расстояние от наружного края стены k: < 0 — уже за ней (выше), > 0 — перед ней.
func wall_s(k: int, x: float, z: float) -> float:
	return z - wall_z(k, x)

## Расстояние до первой стены (граница «Подножия»).
func ring_s(x: float, z: float) -> float:
	return wall_s(0, x, z)

## Номер локации в этой точке (граница — середина стены).
func location_at(x: float, z: float) -> int:
	var l := 0
	for k in WALLS.size():
		if wall_s(k, x, z) < -WALL_T * 0.5:
			l = k + 1
	return l

func loc_count() -> int:
	return WALLS.size() + 1

## Локация l — Снежный лес? (смотрим на саму локацию, а не на номер: порядок потом станет случайным)
func is_snow_forest(l: int) -> bool:
	return l >= 0 and l < order.size() and NATURE[order[l]].has("snow")

## Локация l — горная местность (Вершина)? Смотрим на саму локацию (флаг в NATURE).
func is_mountains(l: int) -> bool:
	return l >= 0 and l < order.size() and NATURE[order[l]].has("alpine")

## ПРАВИЛО: расщелина одна на всю игру — главный вход (средний проход, прямо над лагерем) в Снежный лес,
## в ней белка. Все остальные проходы — туннели (арки).
func is_crevice(w: int, k: int) -> bool:
	return k == PASS_COUNT / 2 and is_snow_forest(w + 1)

## Царство льда — так же, по самой локации.
func is_ice_kingdom(l: int) -> bool:
	return l >= 0 and l < order.size() and NATURE[order[l]].has("ice")

## Точка за первой стеной?
func is_inside(p: Vector3) -> bool:
	return ring_s(p.x, p.z) < -WALL_T * 0.5

## Здесь стоит одна из стен (в проходе — нет).
func in_wall(x: float, z: float, margin := 0.0) -> bool:
	for k in WALLS.size():
		var d: float = z - WALLS[k][0]
		if d > 200.0 or d < -800.0:
			continue
		var s := wall_s(k, x, z)
		if s < 5.0 + margin and s > -WALL_T - 6.0 - margin:
			return true
	return false

## Ледорубы сюда не втыкаются: гладкий лёд стены.
func no_grip(p: Vector3) -> bool:
	return in_wall(p.x, p.z, 1.0)

## Точка на тропе, ведущей сквозь стену (margin — запас вокруг).
func in_tunnel(x: float, z: float, margin := 0.0) -> bool:
	for t in tunnels:
		if absf(x - t[0]) < PASS_HW + 1.0 + margin:
			var along: float = t[1].z - z
			if along > -PASS_RAMP and along < PASS_RAMP + WALL_T:
				return true
	return false

## Где пробить проходы: в пределах ±60 м ищем место, где подъём сквозь стену самый ровный.
func _plan_passes(w: int) -> Array:
	var out := []
	for k in PASS_COUNT:
		var x0: float = (k - (PASS_COUNT - 1) * 0.5) * PASS_STEP + (pass_shift[w] if pass_shift.size() > w else 0.0)
		var bx := x0
		var a0 := -PASS_RAMP
		var a1 := PASS_RAMP + WALL_T
		var best := INF
		for di in range(-8, 9):
			var x := x0 + di * 8.0
			var zw := wall_z(w, x)
			var lo := []
			var hi := []
			for e0: float in [-45.0, -60.0, -75.0, -95.0]:
				lo.append([e0, raw_height(x, zw - e0), maxf(0.0, 0.84 - raw_normal(x, zw - e0).y)])
			for e1: float in [55.0, 70.0, 85.0, 101.0, 120.0]:
				hi.append([e1, raw_height(x, zw - e1), maxf(0.0, 0.84 - raw_normal(x, zw - e1).y)])
			for p in lo:
				for q in hi:
					var sl: float = (q[1] - p[1]) / (q[0] - p[0])
					var sc: float = maxf(absf(sl), 0.4) + (p[2] + q[2]) * 4.0 + absf(di) * 0.003
					if sc < best:
						best = sc
						bx = x
						a0 = p[0]
						a1 = q[0]
		var m := Vector3(bx, 0, wall_z(w, bx))
		var h0 := raw_height(bx, m.z - a0)
		var slope := clampf((raw_height(bx, m.z - a1) - h0) / (a1 - a0), -0.6, 0.64)
		m.y = h0 - a0 * slope
		out.append([bx, m, Vector3(0, 0, -1), slope, 1 if is_crevice(w, k) else 0, w, a0, a1])
	return out

func raw_normal(x: float, z: float) -> Vector3:
	var e := STEP
	return Vector3(raw_height(x - e, z) - raw_height(x + e, z), 2.0 * e, raw_height(x, z - e) - raw_height(x, z + e)).normalized()

func raw_height(x: float, z: float) -> float:
	var c := const_k(x, z)
	var h := 0.0
	if c < 1.0:
		h = _land(x, z, SUMMIT.x, prof, n_base, n_ridge, true)
	if c > 0.0:
		h = lerpf(h, _land(x, z, 0.0, prof0, n_base0, n_ridge0, false), c)
	# ровная площадка на вершине под избушку
	var dsum := Vector2(x, z).distance_to(SUMMIT)
	if dsum < 190.0:
		# с юга (откуда идёт игрок) — пологий подход, с остальных сторон круче: обрыв и вид на море облаков
		# площадка «срезает» макушку горы (SUMMIT_H ниже пика), а не стоит над ней: с юга склон
		# идёт ровно ~46° до самого края, полками, без стены 55–63° под избушкой (19.12.2026)
		var south := smoothstep(-0.3, 0.6, (z - SUMMIT.y) / maxf(dsum, 1.0))
		var outer := lerpf(0.5, 0.08, south) * smoothstep(lerpf(120.0, 100.0, south), 40.0, dsum)
		var flat := smoothstep(lerpf(50.0, 56.0, south), lerpf(24.0, 38.0, south), dsum)      # к югу площадка чуть шире
		h = lerpf(h, SUMMIT_H - alt0, maxf(flat, outer))
	# избушка на лёгком бугре: видна издалека, снег сгребён к бугру
	if dsum < 30.0:
		h += 1.3 * smoothstep(26.0, 11.0, dsum)
	# скальный амфитеатр вокруг площадки: стенка сзади и по бокам, бугры со всех сторон (ровно только под избушкой)
	if dsum < 200.0 and dsum > 20.0:
		var ang := Vector2(x - SUMMIT.x, z - SUMMIT.y)
		var back := smoothstep(-0.25, 0.75, -ang.y / maxf(dsum, 1.0))      # 1 — позади избушки (на север)
		var lump := n_crag2.get_noise_2d(x * 2.2 + 91.0, z * 2.2) * 0.5 + 0.5
		var ring := smoothstep(34.0, 58.0, dsum) * (1.0 - smoothstep(85.0, 160.0, dsum))
		var side := smoothstep(0.1, 0.9, absf(ang.x) / maxf(dsum, 1.0))
		h += ring * (1.0 if _mtn == WALLS.size() else 0.4) * (back * (10.0 + 22.0 * lump) + side * 3.0 * lump + (4.0 - 2.6 * smoothstep(0.2, 0.9, ang.y / maxf(dsum, 1.0))) * lump * lump)
	# у стен склон положе (терраса, на которой они стоят)
	for w in WALLS.size():
		var d: float = z - WALLS[w][0]
		if d < 560.0 and d > -1100.0:
			var s := wall_s(w, x, z)
			if absf(s) < 420.0:
				h += 0.46 * s * exp(-pow(s / 135.0, 2.0)) * (1.0 - c)
	# Вершина: горная местность — гряды, обрывы, шпили
	if z < WALLS[_mtn - 1][0] + 80.0:
		var cm := crag_mask(x, z)
		if cm > 0.0:
			h += crag_add(x, z, cm)
	# у ущелий Царства льда склон тоже положе — чтобы мосты были пологими
	if _king > 0 and z < _king_z.y and z > _king_z.x:
		for k in GORGES.size():
			var s := z - gorge_z(k, x)
			if absf(s) < 180.0:
				h += 0.46 * s * exp(-pow(s / 60.0, 2.0))
	# ровная долина с деревней
	var ds := Vector2(x, z).distance_to(SPAWN)
	if ds < 90.0:
		h = lerpf(h, 8.0, smoothstep(90.0, 30.0, ds))
	# за деревней гора переходит в широкое поле
	var f := smoothstep(FIELD_START, FIELD_START + 110.0, z)
	if f > 0.0:
		h = lerpf(h, 6.0 + n_base0.get_noise_2d(x * 0.6, z * 0.6) * 7.0, f)
	# далеко за краем карты — горы на горизонте
	var dist := _far_dist(x, z)
	if dist > 4000.0:
		var far := (n_ridge0.get_noise_2d(x * 0.25, z * 0.25) * 0.5 + 0.5) * 0.7 + (n_base0.get_noise_2d(x * 0.4, z * 0.4) * 0.5 + 0.5) * 0.5
		h += smoothstep(4200.0, 6200.0, dist) * far * 900.0
	return maxf(h, 0.0) + alt0

## Насколько сильны гребни горы: это тоже едет с локацией (в лесу пологие холмы, во льду выше), а не растёт с высотой.
const RIDGE_CAP := [0.9, 0.42, 0.75, 0.9]
func _ridge_cap(x: float, z: float) -> float:
	var cx := clampf(x, -2300.0, 2300.0)
	var k: float = RIDGE_CAP[0]
	for w in WALLS.size():
		var s: float = z - WALLS[w][0] + WALLS[w][1] * cx * cx
		k = lerpf(k, RIDGE_CAP[order[w + 1]], smoothstep(120.0, -120.0, s))
	return k

## Гора с боковыми вершинами. all — все вершины, иначе только постоянная гора 6.
func _land(x: float, z: float, sx: float, pf: PackedFloat32Array, nb: FastNoiseLite, nr: FastNoiseLite, all: bool) -> float:
	var h := 0.0
	# главная гора: снизу положе, к вершине круче — её видно из лагеря над всем остальным
	var dm := Vector2((x - sx) * (wide if all else 0.95), z - SUMMIT.y).length()
	var fi := dm / PROF_STEP
	if fi < pf.size() - 2:
		var i := int(fi)
		h = lerpf(pf[i], pf[i + 1], fi - i)
	var mount := clampf(h / 1300.0, 0.0, 0.9)
	for p: Vector4 in peaks:
		if p.z == 0.0 or (not all and p != PEAK6):
			continue
		var d2: float = (x - p.x) * (x - p.x) + (z - p.y) * (z - p.y)
		if d2 > p.w * p.w * 12.0:
			continue
		var k: float = exp(-pow(sqrt(d2) / p.w, 1.7)) - 0.0002
		h += p.z * k
		mount = maxf(mount, k)
	if all and wide < 0.95:
		mount = minf(mount, _ridge_cap(x, z))
	var calm := lerpf(0.15, 1.0, smoothstep(60.0, 300.0, Vector2(x, z).distance_to(SUMMIT)))     # у самой вершины гребней нет, избушка выше всех
	# Царство льда глаже остальной горы: гребни низкие, как застывшее море
	var sea := _king_calm(x, z)
	# «Крутые скалы»: гребни горы ниже — иначе склон местами круче 60° и полкам негде лечь (19.12.2026)
	calm *= 1.0 - CRAG_CALM * crag_band(x, z, 100.0, 400.0)
	h += nb.get_noise_2d(x, z) * 34.0 * calm * (1.0 - 0.35 * sea)
	return h + ((nr.get_noise_2d(x, z) * 0.5) * (1.0 - 0.80 * sea) + 0.5) * 120.0 * mount * calm

## Насколько далеко от середины карты (карта вытянута на север).
func _far_dist(x: float, z: float) -> float:
	return Vector2(x, z - clampf(z, SUMMIT.y, 0.0)).length()

# ---------- пещера в горе 6 ----------
## Всегда на одном месте: ~110 м над лагерем, вход смотрит на лагерь. Сама пещера — scripts/cave.gd.
const CAVE_UP := 110.0        # пол пещеры над лагерем
const CAVE_HW := 4.0          # полуширина входа
const CAVE_MID := 25.0        # середина зала — столько метров от входа
const CAVE_R := 10.0          # радиус зала
var cave_pos := Vector3.ZERO  # середина входа, на полу
var cave_in := Vector2.ZERO   # направление внутрь горы (x, z)

## Самое крутое место на нужной высоте со стороны лагеря.
func _plan_cave() -> void:
	var base := Vector2(PEAK6.x, PEAK6.y)
	var fl := raw_height(SPAWN.x, SPAWN.y) + CAVE_UP
	var best := -INF
	var toward := (SPAWN - base).angle()
	for k in range(-20, 21):
		var d := Vector2.from_angle(toward + k * 0.035)
		# снаружи к вершине: первое место выше пола на 2 м
		var r := 370.0
		while r > 60.0:
			var p := base + d * r
			if raw_height(p.x, p.y) > fl + 2.0:
				break
			r -= 1.0
		var m := base + d * r
		var inn := (m - SPAWN).normalized()
		var over := INF
		for a: float in [12.0, 20.0, 30.0, 38.0]:
			var q := m + inn * a
			over = minf(over, (raw_height(q.x, q.y) - fl) / a)
		# из лагеря видно: земля не загораживает
		var free := INF
		for t in range(1, 60):
			var q := SPAWN.lerp(m, t / 60.0)
			free = minf(free, lerpf(fl - CAVE_UP + 1.6, fl + 2.5, t / 60.0) - raw_height(q.x, q.y))
		var sc := over * 5.0 + minf(free, 1.0) * 6.0 - absf(k) * 0.02
		if r > 61.0 and const_k(m.x, m.y) >= 1.0 and sc > best:
			best = sc
			cave_pos = Vector3(m.x, fl, m.y)
			cave_in = inn
	print("пещера: ", cave_pos.round(), " внутрь ", cave_in, " оценка ", snappedf(best, 0.01))

## Вторая пещера (ледяная) — подземная: наклонный спуск в склоне у первой стены и небольшой зал под землёй.
## Место случайное по зерну: от 2 до 5 плиток (по 200 м) от главного прохода вдоль стены, на стороне лагеря.
## Каждая пещера: [середина входа (y — пол), внутрь (x, z), полуширина входа, середина зала, радиус зала, потолок зала, ледяная?, подземная?, уклон спуска]
var cave_list := []
const CAVE2_UP := 58.0        # вход второй пещеры — столько метров от края стены в сторону лагеря
const CAVE2_SLOPE := 0.32     # уклон спуска (метров вниз на метр вперёд)
const CAVE2_COVER := 4.6      # глубже этого под землёй трассу уже не вскрываем

## Высота пола пещеры k на расстоянии a от входа (у подземной — спуск, потом ровный зал).
func cave_floor(a: float, k := 0) -> float:
	var c: Array = cave_list[k]
	if not c[7]:
		return c[0].y
	return c[0].y - c[8] * clampf(a, -14.0, c[3] - c[4])

func _plan_cave2() -> void:
	var rg := RandomNumberGenerator.new()
	rg.seed = hash([6161, world_seed])
	var list := []
	for t in tunnels:
		if t[5] == 0:
			list.append(t)
	var px := 0.0
	if not list.is_empty():
		px = list[mini(PASS_COUNT / 2, list.size() - 1)][0]
	var side := 1.0 if rg.randf() < 0.5 else -1.0
	var best := -INF
	var bp := Vector2.ZERO
	for n in 16:
		var x := px + side * rg.randf_range(2.0, 5.0) * TILE_M
		if absf(x) > HALF - 260.0 or in_tunnel(x, wall_z(0, x) + 20.0, 40.0):
			continue
		var z := wall_z(0, x) + CAVE2_UP
		var fl := raw_height(x, z)
		var over := INF
		for a: float in [8.0, 16.0, 26.0, 36.0]:
			over = minf(over, (raw_height(x, z - a) - fl) / a)
		var rough := 0.0
		for an in 8:
			var q := Vector2(x, z) + Vector2.from_angle(an * TAU / 8.0) * 6.0
			rough = maxf(rough, absf(raw_height(q.x, q.y) - fl))
		var sc := over * 6.0 - rough * 0.5 + rg.randf() * 0.4
		if sc > best:
			best = sc
			bp = Vector2(x, z)
	if best == -INF:
		bp = Vector2(px + side * 3.0 * TILE_M, wall_z(0, px + side * 3.0 * TILE_M) + CAVE2_UP)
	cave_list.append([Vector3(bp.x, raw_height(bp.x, bp.y), bp.y), Vector2(0, -1), 2.6, 28.0, 12.5, 11.0, true, true, CAVE2_SLOPE])
	print("ледяная пещера: ", cave_list[1][0].round(), " оценка ", snappedf(best, 0.01), " от прохода ", snappedf(absf(bp.x - px) / TILE_M, 0.1), " плиток")

## Пара порталов (scripts/portals.gd): [0] — в зале первой пещеры, [1] — в зале ледяной пещеры у первой стены.
## Каждый: [место (y — грубая высота), куда смотрит (x, z)]. Считается только по зерну — у всех игроков одинаково.
const PORTAL_R := 3.4          # место вокруг портала свободно от деревьев и камней
var portals := []

func _plan_portals() -> void:
	portals = []
	var hall := cave_point(CAVE_MID + 5.0, 0.0)
	portals.append([Vector3(hall.x, cave_pos.y, hall.z), -cave_in])
	var c: Array = cave_list[1]
	var h2 := cave_point(c[3] + 6.0, 0.0, 1)
	portals.append([Vector3(h2.x, cave_floor(c[3] + 6.0, 1), h2.z), -c[1]])

## Рядом с одним из порталов (места под деревья и камни).
func in_portal(x: float, z: float, margin := 0.0) -> bool:
	for p in portals:
		if Vector2(x - p[0].x, z - p[0].z).length() < PORTAL_R + margin:
			return true
	return false

func cave_point(a: float, s: float, k := 0) -> Vector3:
	var c: Array = cave_list[k]
	var ci: Vector2 = c[1]
	return Vector3(c[0].x + ci.x * a - ci.y * s, 0.0, c[0].z + ci.y * a + ci.x * s)

func cave_local(x: float, z: float, k := 0) -> Vector2:
	var c: Array = cave_list[k]
	var ci: Vector2 = c[1]
	var d := Vector2(x - c[0].x, z - c[0].z)
	return Vector2(d.dot(ci), d.x * -ci.y + d.y * ci.x)

## Расстояние до стенки пещеры в плане: < 0 — внутри (площадка перед входом — тоже).
func cave_sdf(a: float, s: float, k := 0) -> float:
	var c: Array = cave_list[k]
	var hw: float = c[2]
	var mid: float = c[3]
	var c2 := Vector2(maxf(maxf(-8.0 - a, a - mid), 0.0), maxf(absf(s) - hw, 0.0)).length()
	if c2 == 0.0:
		c2 = maxf(absf(s) - hw, -8.0 - a)
	return minf(c2, Vector2(a - mid, s).length() - c[4])

## Точка в подземной пещере (под землёй, в закрытой части).
func in_pit(p: Vector3) -> bool:
	for k in cave_list.size():
		var c: Array = cave_list[k]
		if not c[7] or absf(p.x - c[0].x) > 60.0 or absf(p.z - c[0].z) > 60.0:
			continue
		var q := cave_local(p.x, p.z, k)
		if q.x > 2.0 and cave_sdf(q.x, q.y, k) < 1.0 and p.y < height_at(p.x, p.z) - 0.6 and p.y > cave_floor(q.x, k) - 4.0:
			return true
	return false

func in_cave(x: float, z: float, margin := 0.0) -> bool:
	for k in cave_list.size():
		var cp: Vector3 = cave_list[k][0]
		if absf(x - cp.x) > 60.0 or absf(z - cp.z) > 60.0:
			continue
		var q := cave_local(x, z, k)
		if cave_sdf(q.x, q.y, k) < margin:
			return true
	return false

## Вырезать в земле пол пещер и площадки перед входом. mask — где цвет скальный.
func _carve_cave(h: PackedFloat32Array, mask: PackedByteArray, o: Vector2, M: int) -> void:
	for k in cave_list.size():
		var c: Array = cave_list[k]
		var cy: float = c[0].y
		var pit: bool = c[7]
		if absf(c[0].x - o.x - TILE_M * 0.5) > TILE_M * 0.5 + 60.0 or absf(c[0].z - o.y - TILE_M * 0.5) > TILE_M * 0.5 + 60.0:
			continue
		for j in M:
			for i in M:
				var q := cave_local(o.x + (i - 3) * STEP, o.y + (j - 3) * STEP, k)
				var idx := j * M + i
				if pit:
					# подземная: вся площадь (спуск и зал) вырезана до пола; крышу над ней строит cave.gd (_skin_pit)
					var wp := smoothstep(3.0, 1.0, cave_sdf(q.x, q.y, k))
					var ff := cave_floor(q.x, k)
					if wp > 0.0 and q.x >= 0.0 and h[idx] > ff:
						h[idx] = lerpf(h[idx], ff, wp)
					# ровный подход: перед входом земля плавно спускается наружу, горба нет
					elif q.x < 0.0 and q.x > -16.0:
						# площадка перед входом: земля ровно и плавно спускается наружу (подсыпаем и срезаем)
						var apron: float = cy + q.x * 0.2
						var wa := smoothstep(c[2] + 5.0, c[2] + 1.2, absf(q.y)) * smoothstep(-16.0, -9.0, q.x)
						if wa > 0.0:
							h[idx] = lerpf(h[idx], apron, wa)
					continue
				var d := cave_sdf(q.x, q.y, k)
				var w := smoothstep(5.0, 1.2, d)
				if w <= 0.0:
					continue
				h[idx] = lerpf(h[idx], cy + minf(q.x, 0.0) * 0.25, w)
				mask[idx] = maxi(mask[idx], int(w * smoothstep(-9.0, -1.0, q.x) * 255.0))

# ---------- высота в точке ----------
## tiles — подробные высоты загруженных плиток, coarse — грубые, есть всегда.
var tiles := []
var tiles_pre := {}           # земля до трещин — по ней лепятся снежные мостики
var coarse := []
const CN := TILE / LOD_STEP + 1

func tile_at(x: float, z: float) -> int:
	return clampi(int((z - Z_NORTH) / TILE_M), 0, NTZ - 1) * NTX + clampi(int((x + HALF) / TILE_M), 0, NTX - 1)

func tile_org(t: int) -> Vector2:
	return Vector2(-HALF + (t % NTX) * TILE_M, Z_NORTH + (t / NTX) * TILE_M)

## Загружена ли подробная земля со столкновениями.
func ready_at(x: float, z: float) -> bool:
	return bodies.has(tile_at(x, z))

func height_at(x: float, z: float) -> float:
	var t := tile_at(x, z)
	if tiles[t] != null:
		return _sample(tiles[t], t, x, z, STEP, TN)
	return _sample(coarse[t], t, x, z, STEP * LOD_STEP, CN)

## Грубая высота: есть всегда и везде одинаковая, что бы ни было загружено.
func coarse_height(x: float, z: float) -> float:
	var t := tile_at(x, z)
	return _sample(coarse[t], t, x, z, STEP * LOD_STEP, CN)

func coarse_normal(x: float, z: float) -> Vector3:
	var e := STEP * LOD_STEP
	return Vector3(coarse_height(x - e, z) - coarse_height(x + e, z), 2.0 * e, coarse_height(x, z - e) - coarse_height(x, z + e)).normalized()

## Точная земля у стен (полок тут нет): склон и тропы проходов. Не зависит от того, что загружено.
func wall_ground(x: float, z: float) -> float:
	if absf(x) > HALF:
		return ground_at(x, z)
	var h := raw_height(x, z)
	for t in tunnels:
		var side: float = absf(x - t[0])
		if side > PASS_HW + 16.0:
			continue
		var along: float = t[1].z - z
		if along < t[6] or along > t[7]:
			continue
		var w: float = smoothstep(PASS_HW + 16.0, PASS_HW + 2.0, side) * smoothstep(t[6], t[6] + 8.0, along) * smoothstep(t[7], t[7] - 8.0, along)
		h = lerpf(h, t[1].y + along * t[3], w)
	# озёра у выходов выравнивают землю под самой стеной (то же, что _carve_lake)
	for L in gates:
		if Vector2(x - L[0].x, z - L[0].z).length() > L[1] * 1.4 + 46.0:
			continue
		var s := wall_s(_king, x, z)
		var off := absf(x - L[0].x)
		if s < 1.5 and off < PASS_HW + 3.0:
			continue
		var e := lake_e(L, x, z)
		var w := smoothstep(44.0, 2.0, e) * smoothstep(-WALL_T + 2.0, -WALL_T * 0.5, s)
		if s < 1.5:
			w *= smoothstep(PASS_HW + 3.0, PASS_HW + 9.0, off)
		h = lerpf(h, L[0].y + clampf(e, -1.6, 2.8) * 0.13 - LAKE_DEPTH * smoothstep(-2.5, -9.0, e), w)
	return h

## Высота земли до того, как прорезали трещины.
func pre_height_at(x: float, z: float) -> float:
	var t := tile_at(x, z)
	if tiles_pre.has(t):
		return _sample(tiles_pre[t], t, x, z, STEP, TN)
	return height_at(x, z)

func _sample(a: PackedFloat32Array, t: int, x: float, z: float, step: float, n: int) -> float:
	var fx := clampf((x + HALF - (t % NTX) * TILE_M) / step, 0.0, n - 1.001)
	var fz := clampf((z - Z_NORTH - (t / NTX) * TILE_M) / step, 0.0, n - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var u := fx - ix
	var i := iz * n + ix
	return lerpf(lerpf(a[i], a[i + 1], u), lerpf(a[i + n], a[i + n + 1], u), fz - iz)

func normal_at(x: float, z: float) -> Vector3:
	var e := STEP
	return Vector3(height_at(x - e, z) - height_at(x + e, z), 2.0 * e, height_at(x, z - e) - height_at(x, z + e)).normalized()

## Высота земли в любой точке, в том числе за краем карты.
func ground_at(x: float, z: float) -> float:
	if absf(x) <= HALF and z <= HALF and z >= Z_NORTH:
		return height_at(x, z)
	var fx := clampf((x + OUT_X) / OUTER_STEP, 0.0, OUT_NX - 1.001)
	var fz := clampf((z - OUT_Z0) / OUTER_STEP, 0.0, OUT_NZ - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var u := fx - ix
	var i := iz * OUT_NX + ix
	var o := outer_heights
	return lerpf(lerpf(o[i], o[i + 1], u), lerpf(o[i + OUT_NX], o[i + OUT_NX + 1], u), fz - iz)

# ---------- основа: вся гора издалека ----------
var ground_mat: ShaderMaterial
var _buf := []
var _idx_near := PackedInt32Array()
var _idx_far := PackedInt32Array()
var far_nodes := {}           # плитка → дальний вид (есть всегда)
var near_nodes := {}          # плитка → подробный вид
var bodies := {}              # плитка → столкновения

## Больше трёх потоков только мешают друг другу: на всех ядрах земля считается вдвое дольше.
const THREADS := 3

## Работа для нескольких потоков: первый кусок считает один, остальные ждут, пока он закончит.
## Иначе, впервые выполняя один и тот же код разом, Godot изредка сбивается (пустые значения, вылет).
static func gated(f: Callable) -> Callable:
	var gate := Semaphore.new()
	return func(i: int) -> void:
		if i > 0:
			gate.wait()
		else:
			f.call(i)
		gate.post()
		if i > 0:
			f.call(i)

func _group(f: Callable, n: int) -> Array:
	_buf = []
	_buf.resize(n)
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(gated(f), n, THREADS, true))
	return _buf

## Грубая земля целиком + планы проходов и трещин. Подробное потом включает locations.gd.
## tree — можно строить не спеша, по кадрам (меню); без него — сразу.
var pre_tiles := {}           # плитка → земля, посчитанная заранее (у лагеря)
var built := 0.0              # сколько построено, 0..1
var _gid := -1
var hurry := false            # игрок уже нажал «Играть»
func _wait_group(f: Callable, n: int, tree: SceneTree) -> Array:
	if tree == null:
		return _group(f, n)
	var buf := []
	buf.resize(n)
	_buf = buf
	var id := WorkerThreadPool.add_group_task(gated(f), n, THREADS if hurry else 2, false)
	_gid = id
	while not WorkerThreadPool.is_group_task_completed(id):
		await tree.process_frame
	WorkerThreadPool.wait_for_group_task_completion(id)
	_gid = -1
	return buf

func build(tree: SceneTree = null) -> void:
	ground_mat = ShaderMaterial.new()
	ground_mat.shader = load("res://scripts/terrain.gdshader")
	ground_mat.set_shader_parameter("crag_z", WALLS[_mtn - 1][0] + 80.0)
	if _mtn < WALLS.size():
		ground_mat.set_shader_parameter("crag_n", Vector2(WALLS[_mtn][0], WALLS[_mtn][1]))
	ground_mat.set_shader_parameter("noise_tex", _noise_tex(0.012, 33, false))
	ground_mat.set_shader_parameter("noise_normal", _noise_tex(0.035, 77, true))
	_idx_near = _grid_idx(TN, true)
	_idx_far = _grid_idx(CN, true)
	_plan_kingdom()
	for p in await _wait_group(func(w: int) -> void: _buf[w] = _plan_passes(w), WALLS.size(), tree):
		tunnels.append_array(p)
	_plan_camps()
	_loc_tiles = await _wait_group(func(l: int) -> void: _buf[l] = _find_tiles(l), loc_count(), tree)
	tile_locs = await _wait_group(func(t: int) -> void: _buf[t] = _find_locs(t), NTX * NTZ, tree)
	built = 0.15
	_plan_gorges()
	for c in await _wait_group(func(l: int) -> void: _buf[l] = _plan_crevasses(l), loc_count(), tree):
		crevasses.append_array(c)
	_plan_lakes()
	_plan_slides()
	_plan_cave()
	cave_list = [[cave_pos, cave_in, CAVE_HW, CAVE_MID, CAVE_R, 8.5, false, false, 0.0]]
	_plan_cave2()
	_plan_portals()
	_plan_ruins()
	_plan_springs()
	tiles.resize(NTX * NTZ)
	coarse.resize(NTX * NTZ)
	var bd: Array = await _wait_group(func(t: int) -> void: _buf[t] = _gen_coarse(t), NTX * NTZ, tree)
	built = 0.5
	for t in bd.size():
		coarse[t] = bd[t][0]
		far_nodes[t] = _tile_node(t, bd[t][1])
		if tree != null and t % 6 == 5:
			await tree.process_frame
	await _build_outer(tree)
	built = 0.75
	if tree != null:
		# земля у лагеря — чтобы после «Играть» не ждать
		var near := []
		var ct := tile_at(SPAWN.x, SPAWN.y)
		for dz in range(-2, 2):
			for dx in range(-3, 3):
				near.append(ct + dz * NTX + dx)
		for i in range(0, near.size(), 4):
			var part: Array = near.slice(i, i + 4)
			var res: Array = await _wait_group(func(k: int) -> void: _buf[k] = _gen_tile(part[k]), part.size(), tree)
			for k in part.size():
				pre_tiles[part[k]] = res[k]
			built = 0.75 + 0.25 * float(i + part.size()) / near.size()
	built = 1.0

## Треугольники сетки n × n (и «юбка» по краю: закрывает щели между соседями разной подробности).
func _grid_idx(n: int, skirt: bool) -> PackedInt32Array:
	var idx := PackedInt32Array()
	for j in n - 1:
		for i in n - 1:
			var a := j * n + i
			idx.append_array([a, a + 1, a + n, a + 1, a + n + 1, a + n])
	if skirt:
		var ring := _ring(n)
		var base := n * n
		for k in ring.size() - 1:
			var a: int = ring[k]
			var b: int = ring[k + 1]
			var a2 := base + k
			var b2 := base + k + 1
			idx.append_array([a, a2, b, b, a2, b2, a, b, a2, b, b2, a2])
	return idx

func _ring(n: int) -> Array:
	var ring := []
	for i in n: ring.append(i)
	for j in range(1, n): ring.append(j * n + n - 1)
	for i in range(n - 2, -1, -1): ring.append((n - 1) * n + i)
	for j in range(n - 2, 0, -1): ring.append(j * n)
	ring.append(0)
	return ring

## Данные сетки плитки (n × n вершин, координаты от центра плитки).
func _arrays(n: int, step: float, h: PackedFloat32Array, norms: PackedVector3Array, cols: PackedColorArray, idx: PackedInt32Array) -> Array:
	var v := PackedVector3Array()
	for j in n:
		for i in n:
			v.append(Vector3(i * step - TILE_M * 0.5, h[j * n + i], j * step - TILE_M * 0.5))
	var nn := norms.duplicate()
	var cc := cols.duplicate()
	for k: int in _ring(n):
		v.append(v[k] - Vector3(0, 12.0, 0))
		nn.append(nn[k])
		cc.append(cc[k])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nn
	arr[Mesh.ARRAY_COLOR] = cc
	arr[Mesh.ARRAY_INDEX] = idx
	return arr

func _tile_node(t: int, arr: Array) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(0, ground_mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	# плитка стоит в своём центре: дальность видимости считается от него
	var o := tile_org(t)
	mi.position = Vector3(o.x + TILE_M * 0.5, 0, o.y + TILE_M * 0.5)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi

## Дальний вид плитки, пока её локация не загружена. (Работает в потоке.)
func _gen_coarse(t: int) -> Array:
	var st := STEP * LOD_STEP
	var o := tile_org(t)
	var M := CN + 2
	var g := PackedFloat32Array()
	for j in M:
		for i in M:
			g.append(raw_height(o.x + (i - 1) * st, o.y + (j - 1) * st))
	var h := PackedFloat32Array()
	var nn := PackedVector3Array()
	var cc := PackedColorArray()
	for j in CN:
		for i in CN:
			var k := (j + 1) * M + i + 1
			var n := Vector3(g[k - 1] - g[k + 1], 2.0 * st, g[k - M] - g[k + M]).normalized()
			h.append(g[k])
			nn.append(n)
			cc.append(_ground_color(o.x + i * st, o.y + j * st, g[k], n.y))
	return [h, _arrays(CN, st, h, nn, cc, _idx_far)]

# ---------- подробная плитка ----------
const TERRACE_H := 8.0        # высота одной ступени (подъём между полками)
const TERRACE_FLAT := 0.66    # какая часть ступени — ровная полка
const CRAG_TERRACE_H := 6.0   # на «Крутых скалах»: стенка не выше одного броска ледорубов
const CRAG_TERRACE_FLAT := 0.85
var CRAG_CALM := 0.85           # насколько ниже гребни горы на «Крутых скалах»

## Подробная земля плитки: склон → уступы → тропы к проходам → трещины.
## Зависит только от номера плитки, поэтому считается в потоках. Ничего в сцене не трогает.
func _gen_tile(t: int) -> Array:
	var o := tile_org(t)
	var M := TN + 6
	var src := PackedFloat32Array()
	src.resize(M * M)
	for j in M:
		for i in M:
			src[j * M + i] = raw_height(o.x + (i - 3) * STEP, o.y + (j - 3) * STEP)
	var h := src.duplicate()
	# уступы: там, где склон слишком крутой, гора режется на полки — ровные места, где можно
	# стоять и отдохнуть, а между ними короткие крутые стенки (их проходят ледорубами)
	var lo := tan(deg_to_rad(31.0))
	var hi := tan(deg_to_rad(44.0))
	var delta := PackedFloat32Array()
	delta.resize(M * M)
	for j in range(1, M - 1):
		for i in range(1, M - 1):
			var k := j * M + i
			var y := src[k]
			if y < 25.0:
				continue
			var gx := (src[k + 1] - src[k - 1]) / (2.0 * STEP)
			var gz := (src[k + M] - src[k - M]) / (2.0 * STEP)
			var m := smoothstep(lo, hi, sqrt(gx * gx + gz * gz))
			if m <= 0.0:
				continue
			var x := o.x + (i - 3) * STEP
			var z := o.y + (j - 3) * STEP
			# у самого края карты полок нет — чтобы не было щели с дальней землёй
			m *= smoothstep(1992.0, 1950.0, absf(x)) * smoothstep(Z_NORTH + 8.0, Z_NORTH + 50.0, z)
			m *= _no_terrace(x, z)
			if m <= 0.0:
				continue
			var nn := n_terr.get_noise_2d(x, z)
			# «Крутые скалы» (за последней стеной): ступени ниже и полки шире — каждая стенка
			# берётся одним броском ледорубов, и на каждой полке можно встать и отдохнуть (19.12.2026)
			var c4 := crag_band(x, z, 60.0, 220.0)
			var th := lerpf(TERRACE_H, CRAG_TERRACE_H, c4)
			var tf := lerpf(TERRACE_FLAT, CRAG_TERRACE_FLAT, c4)
			# сдвиг фазы — полки не идут ровными кольцами
			var ph := nn * th * 1.2
			var tt := (y + ph) / th
			var fl := floorf(tt)
			var shaped := (fl + smoothstep(tf, 1.0, tt - fl)) * th - ph
			delta[k] = (shaped - y) * m * (0.8 + 0.2 * nn)
	# сглаживаем ступени, чтобы края полок не были зубчатыми
	for j in range(2, M - 2):
		for i in range(2, M - 2):
			var k := j * M + i
			h[k] = src[k] + (delta[k] * 4.0 + delta[k + 1] + delta[k - 1] + delta[k + M] + delta[k - M]) / 8.0
	_carve_passes(h, o, M)
	_carve_camps(h, o, M)
	_carve_ruins(h, o, M)
	_carve_springs(h, o, M)
	_carve_slides(h, o, M)
	var pre = null
	var mask := PackedByteArray()
	mask.resize(M * M)
	for L in lakes:
		if absf(L[0].x - o.x - TILE_M * 0.5) < TILE_M * 0.5 + L[1] * 1.4 + 60.0 and absf(L[0].z - o.y - TILE_M * 0.5) < TILE_M * 0.5 + L[1] * 1.4 + 60.0:
			_carve_lake(L, h, mask, o, M)
	for c in crevasses:
		var reach: float = c[2] * 0.5 + 16.0
		if absf(c[0].x - o.x - TILE_M * 0.5) < TILE_M * 0.5 + reach and absf(c[0].z - o.y - TILE_M * 0.5) < TILE_M * 0.5 + reach:
			if pre == null:
				pre = _inner(h, M)
			_carve_crev(c, h, mask, o, M)
	if _king > 0 and o.y < _king_z.y and o.y + TILE_M > _king_z.x:
		_carve_gorges(h, mask, o, M)
	var cmask := PackedByteArray()
	var whole := h                # земля без пещеры — для вида издалека
	var near_cave := false
	for c in cave_list:
		if absf(c[0].x - o.x - TILE_M * 0.5) < TILE_M * 0.5 + 60.0 and absf(c[0].z - o.y - TILE_M * 0.5) < TILE_M * 0.5 + 60.0:
			near_cave = true
	if near_cave:
		pre = _inner(h, M)
		whole = h.duplicate()
		cmask.resize(M * M)
		_carve_cave(h, cmask, o, M)
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var fn := PackedVector3Array()
	var fc := PackedColorArray()
	var fh := PackedFloat32Array()
	for j in TN:
		for i in TN:
			var k := (j + 3) * M + i + 3
			var n := Vector3(h[k - 1] - h[k + 1], 2.0 * STEP, h[k - M] - h[k + M]).normalized()
			var c := _ground_color(o.x + i * STEP, o.y + j * STEP, h[k], n.y)
			if mask[k] > 0:
				# стенки трещины — голубой лёд, в глубине темнее
				var q := mask[k] / 255.0
				var al := c.a
				c = c.lerp(Color(0.66, 0.82, 0.92).lerp(Color(0.24, 0.38, 0.52), q), minf(1.0, q * 1.4))
				if in_lake(o.x + i * STEP, o.y + j * STEP, 2.0):
					c = Color(0.36, 0.60, 0.74).lerp(Color(0.015, 0.09, 0.17), smoothstep(0.1, 0.95, q))      # тёмная глубина озера
				elif in_kingdom(o.x + i * STEP, o.y + j * STEP, 20.0):
					c.a = minf(al, 1.0 - minf(1.0, q * 1.6))      # в Царстве льда стенки и дно — тоже лёд
			if not cmask.is_empty() and cmask[k] > 0:
				c = c.lerp(Color(0.40, 0.36, 0.32), cmask[k] / 255.0)
			norms.append(n)
			cols.append(c)
			if i % LOD_STEP == 0 and j % LOD_STEP == 0:
				if not cmask.is_empty():
					n = Vector3(whole[k - 1] - whole[k + 1], 2.0 * STEP, whole[k - M] - whole[k + M]).normalized()
					c = _ground_color(o.x + i * STEP, o.y + j * STEP, whole[k], n.y)
				fn.append(n)
				fc.append(c)
				fh.append(whole[k])
	var H := _inner(h, M)
	return [H, pre, _arrays(TN, STEP, H, norms, cols, _idx_near), _arrays(CN, STEP * LOD_STEP, fh, fn, fc, _idx_far)]

func _inner(h: PackedFloat32Array, M: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for j in TN:
		out.append_array(h.slice((j + 3) * M + 3, (j + 3) * M + 3 + TN))
	return out

## 0 — полок тут нет: у стен и на тропах к проходам.
func _no_terrace(x: float, z: float) -> float:
	if near_gorge(x, z, 16.0):
		return 0.0
	for w in WALLS.size():
		var d: float = z - WALLS[w][0]
		if d > 300.0 or d < -900.0:
			continue
		var s := wall_s(w, x, z)
		if s < 30.0 and s > -70.0:
			return 0.0
		if absf(s) < 200.0:
			for t in tunnels:
				if t[5] == w and absf(x - t[0]) < 30.0:
					var along: float = t[1].z - z
					if along > t[6] - 22.0 and along < t[7] + 22.0:
						return 0.0
	return 1.0

## Тропы к проходам: ровный пологий подъём сквозь стену, по краям сливается со склоном.
func _carve_passes(h: PackedFloat32Array, o: Vector2, M: int) -> void:
	for t in tunnels:
		if t[0] < o.x - 40.0 or t[0] > o.x + TILE_M + 40.0 or t[1].z - t[7] > o.y + TILE_M + 10.0 or t[1].z - t[6] < o.y - 10.0:
			continue
		for j in M:
			var along: float = t[1].z - (o.y + (j - 3) * STEP)
			if along < t[6] or along > t[7]:
				continue
			for i in M:
				var side := absf(o.x + (i - 3) * STEP - t[0])
				var w: float = smoothstep(PASS_HW + 16.0, PASS_HW + 2.0, side) \
					* smoothstep(t[6], t[6] + 8.0, along) * smoothstep(t[7], t[7] - 8.0, along)
				if w > 0.0:
					h[j * M + i] = lerpf(h[j * M + i], t[1].y + along * t[3], w)

# ---------- лагеря за проходами ----------
## За каждым проходом сбоку от тропы ровная площадка; сам лагерь (scripts/camp.gd) ставится у того прохода, через который идут.
const CAMP_AHEAD := 54.0      # от наружного края стены вглубь локации
const CAMP_SIDE := 15.0       # от середины тропы вбок
const CAMP_R := 6.5           # радиус ровного места
const CAMP_EDGE := 8.0        # и на сколько дальше оно сливается со склоном
var camps := []               # по номеру прохода: [середина площадки, в какую сторону от тропы: -1 или 1]

func _plan_camps() -> void:
	for t in tunnels:
		var best := INF
		var got := []
		for s: float in [-1.0, 1.0]:
			var c := Vector3(t[0] + s * CAMP_SIDE, 0, t[1].z - CAMP_AHEAD)
			c.y = lerpf(raw_height(t[0], c.z), t[1].y + CAMP_AHEAD * t[3], smoothstep(t[7], t[7] - 8.0, CAMP_AHEAD))
			var sc := 0.0
			for q: Vector2 in [Vector2.ZERO, Vector2(s * 12.0, 0), Vector2(0, 12.0), Vector2(0, -12.0)]:
				sc += absf(raw_height(c.x + q.x, c.z + q.y) - c.y)
			if sc < best:
				best = sc
				got = [c, s]
		camps.append(got)

func in_camp(x: float, z: float, margin := 0.0) -> bool:
	for c in camps:
		if absf(x - c[0].x) < CAMP_R + margin and Vector2(x - c[0].x, z - c[0].z).length() < CAMP_R + margin:
			return true
	return false

func _carve_camps(h: PackedFloat32Array, o: Vector2, M: int) -> void:
	var reach := CAMP_R + CAMP_EDGE
	for n in camps.size():
		var c: Vector3 = camps[n][0]
		if absf(c.x - o.x - TILE_M * 0.5) > TILE_M * 0.5 + reach + 8.0 or absf(c.z - o.y - TILE_M * 0.5) > TILE_M * 0.5 + reach + 8.0:
			continue
		for j in M:
			for i in M:
				var x := o.x + (i - 3) * STEP
				var z := o.y + (j - 3) * STEP
				var w := smoothstep(reach, CAMP_R + 0.5, Vector2(x - c.x, z - c.z).length())
				if w <= 0.0:
					continue
				# саму тропу не трогаем
				w *= smoothstep(PASS_HW + 0.5, PASS_HW + 4.0, absf(x - tunnels[n][0]))
				h[j * M + i] = lerpf(h[j * M + i], c.y, w)

# ---------- брошенные лагеря на пути (19.12.2026) ----------
## В каждой локации, кроме Подножия: в каждом чанке (250 × 250 м, как в chunks.gd) брошенный лагерь стоит
## с шансом RUIN_CHANCE — ~9 на локацию, игрок натыкается на 1–2 за игру (решение пользователя 19.12.2026).
## Снежный лес — домик лесника, Царство льда — иглу, Крутые скалы — убежище скалолаза (scripts/ruin.gd).
## Внутри 1–3 сумки (loot.gd). Всё от зерна — у всех игроков одинаково.
const RUIN_CHANCE := 0.15
const RUIN_CHUNK := 250.0
const RUIN_R := 6.0           # ровная площадка
const RUIN_EDGE := 7.0        # и на сколько дальше она сливается со склоном
var ruins := []               # {p: середина площадки (Vector3), yaw: куда смотрит вход, kind: hut / igloo / perch, loc}

func ruin_kind(l: int) -> String:
	if is_snow_forest(l):
		return "hut"
	if is_ice_kingdom(l):
		return "igloo"
	if is_mountains(l):
		return "perch"
	return ""

func _plan_ruins() -> void:
	ruins.clear()
	var r := RandomNumberGenerator.new()
	r.seed = hash([world_seed, "брошенные лагеря"])
	var nx := int(SIZE / RUIN_CHUNK)
	var nz := int(ceil((HALF - Z_NORTH) / RUIN_CHUNK))
	for cz in nz:
		for cx in nx:
			var o := Vector2(-HALF + cx * RUIN_CHUNK, Z_NORTH + cz * RUIN_CHUNK)
			var l := location_at(o.x + RUIN_CHUNK * 0.5, o.y + RUIN_CHUNK * 0.5)
			var kind := ruin_kind(l)
			if r.randf() >= RUIN_CHANCE or kind == "":
				continue
			if kind == "perch" and o.y + RUIN_CHUNK < SUMMIT.y + 60.0:
				continue      # за избушкой (к северу) никто не ходит
			var got := {}
			for k in (60 if kind == "igloo" else 24):
				var p := o + Vector2(r.randf_range(20.0, RUIN_CHUNK - 20.0), r.randf_range(20.0, RUIN_CHUNK - 20.0))
				if _ruin_ok(p, l, kind):
					var dn := _descent(p.x, p.y)
					var yaw := atan2(dn.x, dn.y) if dn.length() > 0.01 else 0.0      # вход смотрит вниз по склону — оттуда приходят
					got = {"p": Vector3(p.x, raw_height(p.x, p.y), p.y), "yaw": yaw, "kind": kind, "loc": l}
					break
			# Крутые скалы: примерно половина убежищ — полка на отвесной стенке (20.12.2026).
			# Своё зерно — чтобы поиск полки не сдвигал остальные лагеря.
			if kind == "perch":
				var lr := RandomNumberGenerator.new()
				lr.seed = hash([world_seed, "полка скалолаза", cx, cz])
				if lr.randf() < LEDGE_SHARE:
					var lg := _find_ledge(o, l, lr)
					if not lg.is_empty():
						got = lg
			if not got.is_empty():
				ruins.append(got)

func _ruin_ok(p: Vector2, l: int, kind: String) -> bool:
	if absf(p.x) > 1880.0 or location_at(p.x, p.y) != l or location_at(p.x, p.y + 40.0) != l or location_at(p.x, p.y - 40.0) != l:
		return false
	if in_wall(p.x, p.y, 40.0) or in_tunnel(p.x, p.y, 30.0) or in_camp(p.x, p.y, 25.0) or in_portal(p.x, p.y, 20.0) or in_cave(p.x, p.y, 20.0):
		return false
	if in_lake(p.x, p.y, 20.0) or near_crevasse(p.x, p.y, 18.0) or near_gorge(p.x, p.y, 18.0) or near_slide(p.x, p.y, 16.0):
		return false
	if p.distance_to(SUMMIT) < 160.0 or ((kind == "perch" or kind == "ledge") and p.y < SUMMIT.y + 60.0):
		return false
	for q in relics:
		if q.distance_to(p) < 30.0:
			return false
	for u in ruins:
		if Vector2(u.p.x, u.p.z).distance_to(p) < 120.0:
			return false
	# в лесу и во льду — место поположе; скалолаз ставит убежище на уступе крутого склона
	if kind != "perch" and kind != "ledge" and raw_normal(p.x, p.y).y < 0.86:
		return false
	return true

func in_ruin(x: float, z: float, margin := 0.0) -> bool:
	for u in ruins:
		var c: Vector3 = u.p
		if absf(x - c.x) < RUIN_R + margin and Vector2(x - c.x, z - c.z).length() < RUIN_R + margin:
			return true
	return in_spring(x, z, margin)      # горячий источник: там тоже не растут камни и не лежат вещи

## Высота ровного пола брошенного лагеря в этой точке (NAN — не в лагере).
func ruin_floor(x: float, z: float) -> float:
	for u in ruins:
		var c: Vector3 = u.p
		if u.kind == "ledge":
			# полка на скале: пол — верх настила, только над самим настилом
			var q: Vector3 = Basis(Vector3.UP, u.yaw).inverse() * Vector3(x - c.x, 0, z - c.z)
			if absf(q.x) < LG_W and absf(q.z) < LG_D:
				return c.y
			continue
		if Vector2(x - c.x, z - c.z).length() < RUIN_R:
			return c.y
	return NAN

func _carve_ruins(h: PackedFloat32Array, o: Vector2, M: int) -> void:
	var reach := RUIN_R + RUIN_EDGE
	for u in ruins:
		if u.kind == "ledge":
			continue      # полка висит на скале — площадку не вырезаем
		var c: Vector3 = u.p
		if absf(c.x - o.x - TILE_M * 0.5) > TILE_M * 0.5 + reach + 8.0 or absf(c.z - o.y - TILE_M * 0.5) > TILE_M * 0.5 + reach + 8.0:
			continue
		for j in M:
			for i in M:
				var x := o.x + (i - 3) * STEP
				var z := o.y + (j - 3) * STEP
				var w := smoothstep(reach, RUIN_R + 0.5, Vector2(x - c.x, z - c.z).length())
				if w > 0.0:
					h[j * M + i] = lerpf(h[j * M + i], c.y, w)

# ---------- горячие источники на Крутых скалах (20.12.2026, вместо «тёплых расщелин») ----------
## Маленькое тёплое озерцо (вода 3–6 м в поперечнике) на ровной полке: пар, камни по краю, снег подтаял
## (вид — scripts/hot_spring.gd). Греет сильнее костра, в воду можно зайти по пояс.
## Редко: в квадрате 250 × 250 м (как чанк) с шансом SPRING_CHANCE — примерно 1 на 3 чанка.
## Место — где точная земля с полками (fine_height) уже почти ровная: подрезаем меньше метра,
## поэтому озерцо не висит на подсыпке и не утоплено в склоне. Всё от зерна — у всех игроков одинаково.
const SPRING_CHANCE := 0.34
const SPRING_DEPTH := 0.48     # по пояс герою (капсула 1.4 м)
const SPRING_LIP := 0.07       # вода стоит над берегом на столько — край прячут камни
const SPRING_FLAT := 2.6       # ровный берег вокруг воды, м
const SPRING_EDGE := 3.0       # и на сколько дальше он сливается со склоном
var springs := []              # {p: центр на уровне берега (Vector3), r: радиус воды}

func _plan_springs() -> void:
	springs.clear()
	var r := RandomNumberGenerator.new()
	r.seed = hash([world_seed, "горячие источники"])
	var nx := int(SIZE / RUIN_CHUNK)
	var nz := int(ceil((HALF - Z_NORTH) / RUIN_CHUNK))
	for cz in nz:
		for cx in nx:
			var o := Vector2(-HALF + cx * RUIN_CHUNK, Z_NORTH + cz * RUIN_CHUNK)
			var l := location_at(o.x + RUIN_CHUNK * 0.5, o.y + RUIN_CHUNK * 0.5)
			if r.randf() >= SPRING_CHANCE or not is_mountains(l):
				continue
			if o.y + RUIN_CHUNK < SUMMIT.y + 60.0:
				continue      # за избушкой (к северу) никто не ходит
			var rw := r.randf_range(1.5, 3.0)
			var best := {}
			for k in 240:
				var p := o + Vector2(r.randf_range(20.0, RUIN_CHUNK - 20.0), r.randf_range(20.0, RUIN_CHUNK - 20.0))
				var got := _spring_ok(p, l, rw)
				if not got.is_empty() and (best.is_empty() or got.spread < best.spread):
					best = {"p": Vector3(p.x, got.y, p.y), "r": rw, "spread": got.spread}
					if got.spread < 0.9:
						break
				if _fh_src.size() > 60000:
					_fh_clear()
			if not best.is_empty():
				springs.append(best)
	_fh_clear()

## Можно ли здесь положить озерцо радиуса rw: {y: высота берега, spread: перепад точной земли}; {} — нельзя.
## Полки на скалах узкие, совсем ровных мест почти нет — берём самое ровное в чанке
## (перепад до 2,8 м) и подрезаем: берег ближе к нижней точке, то есть больше врезаемся в склон, чем подсыпаем.
func _spring_ok(p: Vector2, l: int, rw: float) -> Dictionary:
	if absf(p.x) > 1880.0 or location_at(p.x, p.y) != l or crag_mask(p.x, p.y) < 0.5:
		return {}
	if in_wall(p.x, p.y, 40.0) or in_tunnel(p.x, p.y, 30.0) or in_camp(p.x, p.y, 25.0) or in_portal(p.x, p.y, 20.0) or in_cave(p.x, p.y, 20.0):
		return {}
	if in_lake(p.x, p.y, 20.0) or near_crevasse(p.x, p.y, 18.0) or near_gorge(p.x, p.y, 18.0) or near_slide(p.x, p.y, 16.0):
		return {}
	if p.distance_to(SUMMIT) < 160.0 or p.y < SUMMIT.y + 60.0:
		return {}
	for q in relics:
		if q.distance_to(p) < 30.0:
			return {}
	for u in ruins:
		if Vector2(u.p.x, u.p.z).distance_to(p) < 60.0:
			return {}
	for s in springs:
		if Vector2(s.p.x, s.p.z).distance_to(p) < 120.0:
			return {}
	if raw_normal(p.x, p.y).y < 0.55:
		return {}      # совсем отвесно — полок нет
	# точная земля (с полками) почти ровная: середина и два кольца
	var y0 := fine_height(p.x, p.y)
	var lo := y0
	var hi := y0
	for ring: float in [rw, rw + SPRING_FLAT]:
		for i in 10:
			var a := TAU * i / 10.0
			var h := fine_height(p.x + cos(a) * ring, p.y + sin(a) * ring)
			lo = minf(lo, h)
			hi = maxf(hi, h)
			if hi - lo > 2.8:
				return {}
	return {"y": lo + (hi - lo) * 0.4, "spread": hi - lo}

func in_spring(x: float, z: float, margin := 0.0) -> bool:
	for s in springs:
		var c: Vector3 = s.p
		var rr: float = s.r + SPRING_FLAT + margin
		if absf(x - c.x) < rr and Vector2(x - c.x, z - c.z).length() < rr:
			return true
	return false

## Источник, в воде которого стоит точка (x, z) — {} если ни в каком.
func spring_at(x: float, z: float, margin := 0.0) -> Dictionary:
	for s in springs:
		var c: Vector3 = s.p
		if absf(x - c.x) < s.r + margin + 0.5 and Vector2(x - c.x, z - c.z).length() < s.r + margin:
			return s
	return {}

func _carve_springs(h: PackedFloat32Array, o: Vector2, M: int) -> void:
	for s in springs:
		var c: Vector3 = s.p
		var rw: float = s.r
		var reach: float = rw + SPRING_FLAT + SPRING_EDGE
		if absf(c.x - o.x - TILE_M * 0.5) > TILE_M * 0.5 + reach + 8.0 or absf(c.z - o.y - TILE_M * 0.5) > TILE_M * 0.5 + reach + 8.0:
			continue
		for j in M:
			for i in M:
				var x := o.x + (i - 3) * STEP
				var z := o.y + (j - 3) * STEP
				var d := Vector2(x - c.x, z - c.z).length()
				if d > reach:
					continue
				var w := smoothstep(reach, rw + SPRING_FLAT, d)
				var y := lerpf(h[j * M + i], c.y, w)
				# чаша: у края вода по колено, в середине по пояс (сетка 2 м — край прячут камни)
				y -= SPRING_DEPTH * smoothstep(rw + 0.9, rw - 1.2, d)
				h[j * M + i] = y

# ---------- полка скалолаза на отвесной скале (20.12.2026) ----------
## Как домик на дереве без домика: ригель на анкерах, три бруса, укосины в скалу, настил, перила,
## растяжки. Стоит на стенке между полками-уступами (Крутые скалы). Доступ — верёвочная лестница
## вниз (за неё и за скалу цепляются ледорубы) и, где нашёлся уступ вровень, навесной мостик.
## Всё считается по точной земле (fine_height — та же сетка, что у плиток, с уступами), чтобы
## ни одна деталь не висела в воздухе и не уходила в скалу. Числа — в местной системе полки:
## начало — середина верха настила, +Z — от скалы наружу, X — вдоль скалы.
const LEDGE_SHARE := 0.5
const LG_W := 1.3              # полуширина настила вдоль скалы
const LG_D := 0.875            # полувылет настила (1.75 м)
var _fh_src := {}
var _fh_del := {}
var _fh_v := {}

func _fsrc(gx: int, gz: int) -> float:
	var k := Vector2i(gx, gz)
	if _fh_src.has(k):
		return _fh_src[k]
	var v := raw_height(-HALF + gx * STEP, Z_NORTH + gz * STEP)
	_fh_src[k] = v
	return v

## Сдвиг уступа в вершине — ровно как в _gen_tile.
func _fdel(gx: int, gz: int) -> float:
	var k := Vector2i(gx, gz)
	if _fh_del.has(k):
		return _fh_del[k]
	var d := 0.0
	var y := _fsrc(gx, gz)
	if y >= 25.0:
		var gxx := (_fsrc(gx + 1, gz) - _fsrc(gx - 1, gz)) / (2.0 * STEP)
		var gzz := (_fsrc(gx, gz + 1) - _fsrc(gx, gz - 1)) / (2.0 * STEP)
		var m := smoothstep(tan(deg_to_rad(31.0)), tan(deg_to_rad(44.0)), sqrt(gxx * gxx + gzz * gzz))
		if m > 0.0:
			var x := -HALF + gx * STEP
			var z := Z_NORTH + gz * STEP
			m *= smoothstep(1992.0, 1950.0, absf(x)) * smoothstep(Z_NORTH + 8.0, Z_NORTH + 50.0, z)
			m *= _no_terrace(x, z)
			if m > 0.0:
				var nn := n_terr.get_noise_2d(x, z)
				var c4 := crag_band(x, z, 60.0, 220.0)
				var th := lerpf(TERRACE_H, CRAG_TERRACE_H, c4)
				var tf := lerpf(TERRACE_FLAT, CRAG_TERRACE_FLAT, c4)
				var ph := nn * th * 1.2
				var tt := (y + ph) / th
				var fl := floorf(tt)
				var shaped := (fl + smoothstep(tf, 1.0, tt - fl)) * th - ph
				d = (shaped - y) * m * (0.8 + 0.2 * nn)
	_fh_del[k] = d
	return d

func _fvert(gx: int, gz: int) -> float:
	var k := Vector2i(gx, gz)
	if _fh_v.has(k):
		return _fh_v[k]
	var v := _fsrc(gx, gz) + (_fdel(gx, gz) * 4.0 + _fdel(gx + 1, gz) + _fdel(gx - 1, gz) + _fdel(gx, gz + 1) + _fdel(gx, gz - 1)) / 8.0
	_fh_v[k] = v
	return v

## Точная высота подробной земли (как сетка плитки: те же треугольники), не дожидаясь загрузки.
## Без вырезов (тропы, лагеря, трещины) — полки стоят вдали от них.
func fine_height(x: float, z: float) -> float:
	var fx := (x + HALF) / STEP
	var fz := (z - Z_NORTH) / STEP
	var ix := floori(fx)
	var iz := floori(fz)
	var u := fx - ix
	var v := fz - iz
	if u + v <= 1.0:
		var h00 := _fvert(ix, iz)
		return h00 + u * (_fvert(ix + 1, iz) - h00) + v * (_fvert(ix, iz + 1) - h00)
	var h11 := _fvert(ix + 1, iz + 1)
	return h11 + (1.0 - u) * (_fvert(ix, iz + 1) - h11) + (1.0 - v) * (_fvert(ix + 1, iz) - h11)

func _fh_clear() -> void:
	_fh_src.clear()
	_fh_del.clear()
	_fh_v.clear()

var _lgP := Vector3.ZERO
var _lgR := Basis.IDENTITY

## Высота земли в местной системе полки (относительно верха настила).
func _lgh(lx: float, lz: float) -> float:
	var q := _lgP + _lgR * Vector3(lx, 0, lz)
	return fine_height(q.x, q.z) - _lgP.y

## Где скала на высоте y (по Z, идя от скалы наружу); ±INF — не нашли.
func _lgx(lx: float, y: float, z0 := -3.5, z1 := 3.0) -> float:
	if _lgh(lx, z0) < y:
		return -INF
	var z := z0
	while z < z1:
		var z2 := z + 0.1
		if _lgh(lx, z2) < y:
			var a := z
			var b := z2
			for i in 7:
				var m := (a + b) * 0.5
				if _lgh(lx, m) < y:
					b = m
				else:
					a = m
			return (a + b) * 0.5
		z = z2
	return INF

func _lgn(lx: float, lz: float) -> Vector3:
	var e := 0.15
	return Vector3(_lgh(lx - e, lz) - _lgh(lx + e, lz), 2.0 * e, _lgh(lx, lz - e) - _lgh(lx, lz + e)).normalized()

## Поставить полку на стенку: W — точка на скале, Yd — высота верха настила, yaw — от скалы наружу.
## Пусто — место не годится (щели больше 0.3 м, скала режет настил, укосине некуда упереться…).
func _ledge_fit(W: Vector2, Yd: float, yaw: float, w := LG_W, main := true) -> Dictionary:
	_lgR = Basis(Vector3.UP, yaw)
	_lgP = Vector3(W.x, Yd, W.y)
	var xs := [-w, -w * 0.5, 0.0, w * 0.5, w]
	# край настила у скалы: по самой выступающей скале на уровне досок
	var zs := -INF
	var zmin := INF
	for x: float in xs:
		var c := _lgx(x, -0.02, -1.6, 1.6)
		if not is_finite(c):
			return {}
		zs = maxf(zs, c)
		zmin = minf(zmin, c)
	if zs - zmin > 0.06:
		return {}      # скала неровная — у задней доски щель больше 6 см
	_lgP += _lgR * Vector3(0, 0, zs + LG_D)
	# ригель: задней гранью на 0.02 в скале, где скала ближе — подкладки
	var zr := []
	var rb := -INF
	for x: float in xs:
		var c := _lgx(x, -0.24, -1.6 - LG_D, 0.0)
		if not is_finite(c):
			return {}
		zr.append(c)
		rb = maxf(rb, c)
	rb -= 0.02
	if rb > -LG_D + 0.35:
		return {}
	var sh := []
	for i in xs.size():
		var gap: float = rb - zr[i]
		if gap > 0.3:
			return {}
		if gap > 0.03:
			sh.append([xs[i], gap])
	# брусья: задним концом в скалу на 0.05
	var bm := []
	var bx := [-w + 0.25, 0.0, w - 0.25]
	for x: float in bx:
		var c := _lgx(x, -0.10, -1.6 - LG_D, 0.0)
		if not is_finite(c) or c < -LG_D - 0.3:
			return {}
		bm.append([x, minf(c - 0.05, rb)])
	# под настилом пусто
	for x: float in xs:
		for k in 7:
			var z := rb + 0.16 + k * (LG_D - rb - 0.16) / 6.0
			if _lgh(x, z) > -0.3:
				return {}
	# выше настила — стенка (а не край уступа)
	var up := _lgx(0.0, 1.4, -4.0, 0.0)
	if not is_finite(up) or up < -LG_D - 2.2:
		return {}
	# укосины: от низа бруса на вылете 1.3 м от скалы к скале на 0.8–1.5 м ниже
	var br := []
	for x: float in bx:
		var T := Vector3(x, -0.17, 0.42)
		var ok := false
		for ty: float in [-1.15, -0.95, -1.35, -0.8, -1.55]:
			var c := _lgx(x, ty, -2.0, T.z)
			if not is_finite(c) or c > T.z - 0.3:
				continue
			var B := Vector3(x, ty, c)
			var L := T.distance_to(B)
			if L < 0.6 or L > 1.8:
				continue
			var clear := true
			for t: float in [0.12, 0.25, 0.4, 0.55, 0.7, 0.85]:
				var q := T.lerp(B, t)
				if _lgh(x, q.z) > q.y - 0.06:
					clear = false
			if clear:
				br.append([x, B, _lgn(x, c)])
				ok = true
				break
		if not ok:
			return {}
	# кольца в скале: перила, растяжки, карабины
	var eye := {}
	var el := [["l10", -w + 0.03, 1.0], ["l05", -w + 0.03, 0.5], ["r10", w - 0.03, 1.0], ["r05", w - 0.03, 0.5], ["gl", -w - 0.04, 2.0], ["gr", w + 0.04, 2.0]]
	if main:
		el.append(["cb", 0.35, 1.15])
	for e: Array in el:
		var c := _lgx(e[1], e[2], -4.0, 0.0)
		if not is_finite(c) or c < -LG_D - 2.6:
			return {}
		eye[e[0]] = Vector3(e[1], e[2], c)
	for g: String in ["gl", "gr"]:
		var a := Vector3(signf(eye[g].x) * (w - 0.03), 0.05, LG_D - 0.02)
		for t: float in [0.2, 0.4, 0.6, 0.8, 0.9]:
			var q: Vector3 = a.lerp(eye[g], t)
			if _lgh(q.x, q.z) > q.y - 0.05:
				return {}
	if not main:
		return {"rb": rb, "sh": sh, "bm": bm, "br": br, "eye": eye, "w": w}
	# верёвочная лестница с внешнего края вниз до земли
	var xl := -0.56
	var g0 := _lgh(xl - 0.22, LG_D + 0.05)
	var g1 := _lgh(xl + 0.22, LG_D + 0.05)
	if minf(g0, g1) < -5.0 or maxf(g0, g1) > -1.2:
		return {}
	var out := {"rb": rb, "sh": sh, "bm": bm, "br": br, "eye": eye, "w": w, "ld": [xl, g0, g1], "bd": _ledge_bridge()}
	if out.bd.is_empty():
		out.bd = _ledge_pair(yaw)
	return out

## Соседняя полочка на той же стенке (3–8 м вбок, вровень ±0.3 м) и навесной мостик к ней.
func _ledge_pair(yaw: float) -> Dictionary:
	var P := _lgP
	var R := _lgR
	var res := {}
	for s: float in [1.0, -1.0]:
		for gap: float in [3.5, 4.5, 5.5, 6.5, 7.5]:
			_lgP = P
			_lgR = R
			var x2 := s * (LG_W + gap + 0.8)
			var zw := _lgx(x2, -0.02, -3.0, 2.0)
			if not is_finite(zw) or absf(zw + LG_D) > 1.6:
				continue
			var Wl := P + R * Vector3(x2, 0, zw)
			var gg := Vector2(fine_height(Wl.x - 1.0, Wl.z) - fine_height(Wl.x + 1.0, Wl.z), fine_height(Wl.x, Wl.z - 1.0) - fine_height(Wl.x, Wl.z + 1.0))
			if gg.length() < 1.2:
				continue
			var yaw2 := atan2(gg.x, gg.y)
			if absf(wrapf(yaw2 - yaw, -PI, PI)) > 0.6:
				continue
			for dy: float in [0.0, -0.25, 0.25]:
				var fit := _ledge_fit(Vector2(Wl.x, Wl.z), P.y + dy, yaw2, 0.8, false)
				if fit.is_empty():
					continue
				var P2 := _lgP
				var R2 := _lgR
				_lgP = P
				_lgR = R
				var rel := Transform3D(R.inverse() * R2, R.inverse() * (P2 - P))
				var side2 := 0.0
				var S := Vector3(s * LG_W, 0, 0.2)
				var E := Vector3.ZERO
				# ближний к полке бок полочки
				for sd: float in [-1.0, 1.0]:
					var q := rel * Vector3(sd * 0.8, 0, 0.2)
					if side2 == 0.0 or q.distance_to(S) < E.distance_to(S):
						E = q
						side2 = sd
				var L := Vector2(E.x - S.x, E.z - S.z).length()
				if L < 3.0 or L > 8.0 or absf(E.y) > 0.08 * L:
					continue
				var d := Vector3(E.x - S.x, 0, E.z - S.z).normalized()
				if d.dot(Vector3(s, 0, 0)) < 0.7:
					continue
				var lat := Vector3(-d.z, 0, d.x)
				var sag := L / 22.0
				var ok := true
				var t := 0.04
				while t < 0.97 and ok:
					var y := E.y * t - sag * 4.0 * t * (1.0 - t)
					for l: float in [-0.65, 0.0, 0.65]:
						var q := S + d * (L * t) + lat * l
						if _lgh(q.x, q.z) > y - 0.15:
							ok = false
					t += 0.04
				if ok:
					fit["side"] = side2
					res = {"s": s, "d": d, "L": L, "sag": sag, "E": E, "lnd": fit, "rel": rel}
					break
			if not res.is_empty():
				break
		if not res.is_empty():
			break
	_lgP = P
	_lgR = R
	return res

## Навесной мостик с бока настила к уступу вровень (3–8 м). Пусто — уступа рядом нет.
func _ledge_bridge() -> Dictionary:
	for s: float in [1.0, -1.0]:
		for ang: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
			var d := Vector3(s * cos(ang), 0, sin(ang))
			var lat := Vector3(-d.z, 0, d.x)
			var S := Vector3(s * LG_W, 0, 0.2)
			for li in 11:
				var L := 3.0 + li * 0.5
				var E := S + d * L
				var hE := _lgh(E.x, E.z)
				if absf(hE) > 0.08 * L:
					continue
				var flat := true
				for q: Vector3 in [E + d * 0.7, E + d * 1.4, E + lat * 0.6, E - lat * 0.6]:
					if absf(_lgh(q.x, q.z) - hE) > 0.35:
						flat = false
				if not flat:
					continue
				var sag := L / 22.0
				var ok := true
				var t := 0.03
				while t < 1.0 and ok:
					var y := hE * t - sag * 4.0 * t * (1.0 - t)
					var near_end := t * L > L - 0.7
					for l: float in [-0.65, 0.0, 0.65]:
						var q := S + d * (L * t) + lat * l
						var g := _lgh(q.x, q.z)
						if (not near_end and g > y - 0.15) or (near_end and g > y + 0.02):
							ok = false
					t += 0.03
				if ok:
					return {"s": s, "d": d, "L": L, "sag": sag, "E": Vector3(E.x, hE, E.z),
						"pl": [_lgh(E.x + d.x * 0.15 + lat.x * 0.55, E.z + d.z * 0.15 + lat.z * 0.55), _lgh(E.x + d.x * 0.15 - lat.x * 0.55, E.z + d.z * 0.15 - lat.z * 0.55)]}
	return {}

## Ищет в чанке стенку под полку. Сначала — место, где есть и мостик; иначе первое годное.
func _find_ledge(o: Vector2, l: int, lr: RandomNumberGenerator) -> Dictionary:
	var best := {}
	var fits := 0
	for k in 60:
		var p := o + Vector2(lr.randf_range(20.0, RUIN_CHUNK - 20.0), lr.randf_range(20.0, RUIN_CHUNK - 20.0))
		var n := raw_normal(p.x, p.y)
		if n.y > 0.8 or not _ruin_ok(p, l, "ledge"):
			continue
		var f := Vector2(n.x, n.z).normalized()
		var prev := fine_height(p.x - f.x * 8.0, p.y - f.y * 8.0)
		var last_s := -100.0
		var tried := 0
		for i in 32:
			var s := -8.0 + (i + 1) * 0.5
			var q := p + f * s
			var h := fine_height(q.x, q.y)
			var slope := (prev - h) / 0.5
			prev = h
			if slope < 1.0 or s - last_s < 1.5:
				continue
			var ff := Vector2(fine_height(q.x - 1.0, q.y) - fine_height(q.x + 1.0, q.y), fine_height(q.x, q.y - 1.0) - fine_height(q.x, q.y + 1.0))
			if ff.length() < 1.2:
				continue
			ff = ff.normalized()
			last_s = s
			tried += 1
			fits += 1
			var yaw := atan2(ff.x, ff.y)
			var fit := _ledge_fit(q, h, yaw)
			if fit.is_empty():
				if tried >= 5:
					break
				continue
			var u := {"p": _lgP, "yaw": yaw, "kind": "ledge", "loc": l, "lg": fit}
			# лучше на голом камне, а не на заснеженном склоне; и с мостиком
			var wq := _lgP + _lgR * Vector3(0, 0.6, -LG_D - 0.4)
			var ny := Vector3(fine_height(wq.x - 1.0, wq.z) - fine_height(wq.x + 1.0, wq.z), 2.0, fine_height(wq.x, wq.z - 1.0) - fine_height(wq.x, wq.z + 1.0)).normalized().y
			var rock := crag_snow(wq.x, wq.z, ny, fine_height(wq.x, wq.z)) * crag_mask(wq.x, wq.z) < 0.4
			var score := (2 if not fit.bd.is_empty() else 0) + (1 if rock else 0)
			u["score"] = score
			if score == 3:
				_fh_clear()
				return u
			if best.is_empty() or score > best.score:
				best = u
			if tried >= 5:
				break
		if fits > 220 or (not best.is_empty() and k > 30):
			break
		if _fh_src.size() > 60000:
			_fh_clear()
	_fh_clear()
	return best

# ---------- трещины во льду ----------
## В снегах склон прорезан узкими глубокими трещинами поперёк склона.
## Стенки отвесные — выбраться можно только ледорубами. Часть трещин прикрыта
## снежными мостиками (их строит hazards.gd по списку crevasses).
const CREV_COUNT := 34        # в каждой локации, кроме «Подножия»
const CREV_DEPTH := 8.0
var crevasses := []            # [центр, направление вдоль, длина, полуширина, мостик?, наклон склона, локация]

func _plan_crevasses(loc: int) -> Array:
	var out := []
	if loc == 0:
		return out
	if is_ice_kingdom(loc):
		return _plan_chasms(loc)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([2468, loc, world_seed])
	var r := play_rect(loc)
	var tries := 0
	while out.size() < CREV_COUNT and tries < 5000:
		tries += 1
		var p := Vector2(rng.randf_range(-1900, 1900), rng.randf_range(r.position.y, r.end.y))
		# не у стен
		if wall_s(loc - 1, p.x, p.y) > -120.0 or (loc < WALLS.size() and wall_s(loc, p.x, p.y) < 70.0):
			continue
		var h := raw_height(p.x, p.y)
		if h < 320.0 or p.distance_to(SUMMIT) < 130.0:
			continue
		var n := raw_normal(p.x, p.y)
		# склон не слишком крутой (на отвесных скалах трещин нет)
		if n.y < 0.8 or n.y > 0.97:
			continue
		var far_enough := true
		for c in out:
			if Vector2(c[0].x, c[0].z).distance_to(p) < 60.0:
				far_enough = false
		if not far_enough:
			continue
		# вдоль склона по горизонтали — поперёк направления вниз
		var down := Vector2(n.x, n.z).normalized()
		var length := rng.randf_range(18.0, 42.0)
		var half_w := rng.randf_range(1.3, 2.0)
		out.append([Vector3(p.x, h, p.y), Vector3(-down.y, 0, down.x), length, half_w, rng.randf() < 0.45, n, loc])
	return out

# ---------- Царство льда ----------
## Где лёд, а где снежные островки, замёрзшие озёра, провалы с мостами и места вмёрзших вещей.
const CHASMS := 14
const LAKES := 30
const RELICS := 9
const LAKE_DEPTH := 2.4
const PL_A := 40.0              # озеро перед выходом: полуширина вдоль стены,
const PL_B := 27.0              # поперёк
const PL_PATH := 11.0           # до какого места от стены идёт тропка в обход
const PL_OFF := 12.0            # и насколько середина отстоит от стены
var n_ice := FastNoiseLite.new()
var lakes := []                # [середина (y — уровень льда), радиус, две фазы очертаний, проход (только у озёр перед выходами)]
var relics := PackedVector2Array()
var gates := []                # из них те, что перед выходами
var _king := -1
var _king_z := Vector2(1.0, -1.0)

func _plan_kingdom() -> void:
	for l in loc_count():
		if is_ice_kingdom(l):
			_king = l
	if _king < 0:
		return
	var r := loc_rect(_king)
	_king_z = Vector2(r.position.y - 200.0, r.end.y + 60.0)
	n_ice.seed = world_seed + 17
	n_ice.frequency = 0.0105
	n_ice.fractal_octaves = 3
	if _king > 0:
		for k in GORGES.size():
			var line := PackedFloat32Array()
			for i in 1201:
				line.append(_gorge_z0(k, -2400.0 + i * 4.0))
			_gz[k] = line

func _king_calm(x: float, z: float) -> float:
	if _king < 0 or z < _king_z.x or z > _king_z.y:
		return 0.0
	var k := 1.0
	if _king > 0:
		k = smoothstep(-25.0, -150.0, wall_s(_king - 1, x, z))
	if k > 0.0 and _king < WALLS.size():
		k *= smoothstep(15.0, 140.0, wall_s(_king, x, z))
	return k

# ---- ущелья от края до края карты: по мостам, ледорубами или в обход — по редким снежным перемычкам ----
const GORGES := [0.30, 0.68]   # на какой доле пути от нижней стены к верхней
const GORGE_DEPTH := 19.0
const GB_STEP := 150.0         # мосты через столько метров
const GAP_HW := 13.0           # полуширина перемычки
const GAPS := [Vector2(-1700, -1000), Vector2(-500, 500), Vector2(1000, 1700)]     # где они бывают: тяжело обойти, но можно
var gorge_gaps := [[], []]     # [ущелье → x перемычек]
var gorge_bridges := []        # [ущелье → {номер: x моста}]

## Стена без мелких изгибов.
func _wall_soft(k: int, x: float) -> float:
	var cx := clampf(x, -2300.0, 2300.0)
	return WALLS[k][0] - WALLS[k][1] * cx * cx + n_ring.get_noise_2d(x / 400.0, k * 50.0) * 80.0

var _gz := [PackedFloat32Array(), PackedFloat32Array()]      # середина ущелья через каждые 4 м (так быстрее)
func gorge_z(k: int, x: float) -> float:
	var f := clampf((x + 2400.0) * 0.25, 0.0, 1199.0)
	var i := int(f)
	return lerpf(_gz[k][i], _gz[k][i + 1], f - i)

func _gorge_z0(k: int, x: float) -> float:
	return lerpf(_wall_soft(_king - 1, x) - WALL_T, _wall_soft(_king, x) if _king < WALLS.size() else SUMMIT.y + 260.0, GORGES[k]) + n_ring.get_noise_2d(x / 120.0 + 70.0, k * 50.0 + 400.0) * 26.0

func gorge_hw(k: int, x: float) -> float:
	return 9.5 + n_ring.get_noise_2d(x / 60.0, k * 50.0 + 600.0) * 4.0

## 0 — перемычка, 1 — ущелье во всю глубину.
func gorge_k(k: int, x: float) -> float:
	var g := 1.0
	for gx: float in gorge_gaps[k]:
		g = minf(g, smoothstep(GAP_HW, GAP_HW + 24.0, absf(x - gx)))
	return g

## Вдоль ущелья (единичный вектор, смотрит на восток).
func gorge_along(k: int, x: float) -> Vector3:
	return Vector3(8.0, 0, gorge_z(k, x + 4.0) - gorge_z(k, x - 4.0)).normalized()

## Расстояние до середины ущелья поперёк него.
func gorge_s(k: int, x: float, z: float) -> float:
	return (z - gorge_z(k, x)) * gorge_along(k, x).x

func near_gorge(x: float, z: float, margin: float) -> bool:
	if _king <= 0 or z < _king_z.x or z > _king_z.y:
		return false
	for k in GORGES.size():
		if absf(gorge_s(k, x, z)) < gorge_hw(k, x) + 3.0 + margin:
			return true
	return false

## Мосты — там, где берега примерно на одной высоте.
func _plan_gorges() -> void:
	gorge_bridges = []
	if _king <= 0:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([7531, world_seed])
	gorge_gaps = [[], []]
	for k in GORGES.size():
		for zone: Vector2 in GAPS:
			var bg := INF
			var gap := 0.0
			for t in 30:
				var x := rng.randf_range(zone.x, zone.y)
				var sc := 0.0
				for s: float in [-30.0, -15.0, 0.0, 15.0, 30.0]:
					for dx: float in [-8.0, 8.0]:
						sc += maxf(0.0, 0.93 - raw_normal(x + dx, gorge_z(k, x) + s).y)
				if sc < bg:
					bg = sc
					gap = x
			gorge_gaps[k].append(gap)
		var d := {}
		for i in range(-11, 12):       # у самого края карты слишком круто
			var best := INF
			for t in 24:
				var x := i * GB_STEP + rng.randf_range(-62.0, 62.0)
				var e := gorge_ends(k, x)
				var q: Vector3 = e[0]
				var w: Vector3 = e[1]
				var out := (w - q).normalized()
				var sc := absf(raw_height(q.x, q.z) - raw_height(w.x, w.z)) + 6.0 * maxf(0.0, 0.86 - raw_normal(w.x + out.x * 5.0, w.z + out.z * 5.0).y) * 10.0 \
					+ 6.0 * maxf(0.0, 0.86 - raw_normal(q.x - out.x * 5.0, q.z - out.z * 5.0).y) * 10.0
				if sc < best:
					best = sc
					d[i] = x
			if gorge_k(k, d[i]) < 1.0 or gorge_k(k, d[i] - 20.0) < 1.0 or gorge_k(k, d[i] + 20.0) < 1.0:
				d.erase(i)
				continue
			# слишком крутой мост не нужен — рядом есть другие
			var e2 := gorge_ends(k, d[i])
			if absf(raw_height(e2[0].x, e2[0].z) - raw_height(e2[1].x, e2[1].z)) > 0.5 * Vector2(e2[0].x - e2[1].x, e2[0].z - e2[1].z).length():
				d.erase(i)
		gorge_bridges.append(d)

## Берега ущелья в этом месте: [южный, северный].
func gorge_ends(k: int, x: float) -> Array:
	var al := gorge_along(k, x)
	var perp := Vector3(-al.z, 0, al.x)
	var c := Vector3(x, 0, gorge_z(k, x))
	var w := gorge_hw(k, x) + 4.6
	return [c + perp * w, c - perp * w]

func _carve_gorges(h: PackedFloat32Array, mask: PackedByteArray, o: Vector2, M: int) -> void:
	for k in GORGES.size():
		for i in M:
			var x := o.x + (i - 3) * STEP
			var gz := gorge_z(k, x)
			if gz < o.y - 30.0 or gz > o.y + TILE_M + 30.0:
				continue
			var sx := gorge_along(k, x).x
			var hw := gorge_hw(k, x)
			var gk := gorge_k(k, x)
			if gk <= 0.0:
				continue
			# дно всегда намного ниже нижнего берега
			var e := gorge_ends(k, x)
			var floor_y := minf(raw_height(e[0].x, e[0].z), raw_height(e[1].x, e[1].z)) - GORGE_DEPTH + 3.0
			for j in M:
				var s := absf(o.y + (j - 3) * STEP - gz) * sx
				if s > hw + 1.3:
					continue
				var w := smoothstep(hw + 1.2, hw - 0.8, s) * gk
				if w > 0.0:
					var q := j * M + i
					h[q] = lerpf(h[q], minf(h[q] - 10.0, floor_y), w)
					mask[q] = maxi(mask[q], int(w * 255.0))

func in_kingdom(x: float, z: float, margin := 0.0) -> bool:
	if _king < 0 or z < _king_z.x or z > _king_z.y:
		return false
	if _king == WALLS.size() and Vector2(x, z).distance_to(SUMMIT) < COW_R + margin:
		return false      # у избушки с коровой — обычный снег
	return (_king == 0 or wall_s(_king - 1, x, z) < -WALL_T - margin) and (_king >= WALLS.size() or wall_s(_king, x, z) > margin)

## Насколько здесь голый скользкий лёд: 1 — лёд, 0 — снег.
func ice_k(x: float, z: float) -> float:
	# на склоне пешком идти можно: для героя он не «скользкий» (ice_k < 0.5), хотя выглядит как лёд (см. _ground_color)
	if slide_k(x, z) >= 0.3:
		return SLIDE_ICE_K
	return _ice_k0(x, z)

func _ice_k0(x: float, z: float) -> float:
	if _king < 0 or z < _king_z.x or z > _king_z.y:
		return 0.0
	var n := n_ice.get_noise_2d(x, z)
	if n < -0.06:
		return 0.0
	var k := smoothstep(-0.05, 0.03, n)
	if _king > 0:
		k *= smoothstep(-WALL_T - 22.0, -WALL_T - 45.0, wall_s(_king - 1, x, z))
	if _king < WALLS.size():
		k *= smoothstep(18.0, 40.0, wall_s(_king, x, z))
	else:
		k *= smoothstep(COW_R - 30.0, COW_R + 20.0, Vector2(x, z).distance_to(SUMMIT))
	if k > 0.0:
		# у мостов через ущелья — снег, чтобы было с чего зайти
		for g in gorge_bridges.size():
			var gx = gorge_bridges[g].get(roundi(x / GB_STEP))
			if gx != null and absf(x - gx) < 24.0:
				k *= smoothstep(11.0, 24.0, maxf(absf(x - gx), absf(z - gorge_z(g, gx)) - 24.0))
		# берега озёр — снежные
		for L in lakes:
			if L.size() == 4 and absf(x - L[0].x) < L[1] * 1.4 + 7.0 and absf(z - L[0].z) < L[1] * 1.4 + 7.0:
				k *= smoothstep(2.0, 7.0, lake_e(L, x, z) + n * 4.0)
		for L in gates:
			if absf(x - L[0].x) < 75.0 and absf(z - L[0].z) < 75.0:
				k *= smoothstep(12.0, 22.0, lake_e(L, x, z))
		for g in gorge_gaps.size():
			for gx: float in gorge_gaps[g]:
				if absf(x - gx) < 32.0:
					k *= smoothstep(GAP_HW, 32.0, maxf(absf(x - gx), absf(z - gorge_z(g, gx)) - 30.0))
		for c in camps:
			if absf(x - c[0].x) < 22.0 and absf(z - c[0].z) < 22.0:
				k *= smoothstep(CAMP_R + 3.0, CAMP_R + 11.0, Vector2(x - c[0].x, z - c[0].z).length())
		for u in ruins:
			if absf(x - u.p.x) < 22.0 and absf(z - u.p.z) < 22.0:
				k *= smoothstep(RUIN_R + 2.0, RUIN_R + 9.0, Vector2(x - u.p.x, z - u.p.z).length())      # у брошенного лагеря — снег, не лёд
		for t in tunnels:
			var dx := absf(x - t[0])
			if dx < 30.0 and (t[5] == _king or t[5] == _king - 1):
				var al: float = t[1].z - z
				if al > t[6] - 25.0 and al < t[7] + 25.0:
					k *= smoothstep(14.0, 28.0, dx)
	return k

func _lake_r(L: Array, dx: float, dz: float) -> float:
	var a := atan2(dz, dx)
	# вытянутое, с заливами и мысами — не кружок
	return L[1] * (1.0 + 0.22 * sin(a * 2.0 + L[2]) + 0.05 * sin(a * 3.0 + L[3]) + 0.07 * sin(a * 5.0 + L[2] * 2.3 + L[3]) + 0.035 * sin(a * 9.0 - L[3] * 1.7))

## Расстояние до берега: < 0 — на озере.
func lake_e(L: Array, x: float, z: float) -> float:
	var dx: float = x - L[0].x
	var dz: float = z - L[0].z
	if L.size() > 4:
		# озеро перед выходом: овал, прижатый к ледяной стене; с одной стороны вдоль стены узкая снежная тропка
		var q := Vector2(dx / PL_A, dz / PL_B)
		return maxf((q.length() - 1.0 - 0.05 * sin(atan2(q.y, q.x) * 3.0 + L[2]) - 0.045 * sin(atan2(q.y, q.x) * 6.0 + L[2] * 3.1)) * PL_B, lerpf(1.5, PL_PATH, smoothstep(-6.0, 9.0, dx * L[3])) + 0.7 * sin(x * 0.23 + L[2]) - wall_s(_king, x, z))
	return Vector2(dx, dz).length() - _lake_r(L, dx, dz)

## Озеро в этой точке (или null).
func lake_at(x: float, z: float, margin := 0.0) -> Variant:
	for L in lakes:
		var m: float = L[1] * 1.4 + margin
		if absf(x - L[0].x) < m and absf(z - L[0].z) < m and lake_e(L, x, z) < margin:
			return L
	return null

func in_lake(x: float, z: float, margin := 0.0) -> bool:
	return lake_at(x, z, margin) != null

func _king_spot(rng: RandomNumberGenerator, r: Rect2, margin: float) -> Vector2:
	for i in 400:
		var p := Vector2(rng.randf_range(-1850, 1850), rng.randf_range(r.position.y, r.end.y))
		if not in_kingdom(p.x, p.y, margin):
			continue
		var bad := false
		for t in tunnels:
			if absf(p.x - t[0]) < margin and t[1].z - p.y > t[6] - margin and t[1].z - p.y < t[7] + margin:
				bad = true
				break
		if not bad:
			return p
	return Vector2.INF

func _plan_chasms(loc: int) -> Array:
	var out := []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([1357, loc, world_seed])
	var r := play_rect(loc)
	var tries := 0
	while out.size() < CHASMS and tries < 6000:
		tries += 1
		var p := _king_spot(rng, r, 110.0)
		if p == Vector2.INF:
			break
		var n := raw_normal(p.x, p.y)
		if n.y < 0.86 or n.y > 0.99 or near_gorge(p.x, p.y, 70.0):
			continue
		var ok := true
		for c in out:
			if Vector2(c[0].x, c[0].z).distance_to(p) < 190.0:
				ok = false
		if not ok:
			continue
		var down := Vector2(n.x, n.z).normalized()
		# не должен врезаться в ущелье: по его концу можно было бы выйти наверх
		var len := rng.randf_range(130.0, 200.0)
		for t in 9:
			var q := p + Vector2(-down.y, down.x) * len * (t / 8.0 - 0.5)
			if near_gorge(q.x, q.y, 30.0):
				ok = false
		if not ok:
			continue
		out.append([Vector3(p.x, raw_height(p.x, p.y), p.y), Vector3(-down.y, 0, down.x), len, rng.randf_range(6.0, 9.0), false, n, loc, 19.0])
	return out

## Озёра и вещи — после провалов, чтобы не попасть друг на друга.
func _plan_lakes() -> void:
	if _king < 0:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([8642, world_seed])
	var r := play_rect(_king)
	var tries := 0
	while lakes.size() < LAKES and tries < 7000:
		tries += 1
		var p := _king_spot(rng, r, 80.0)
		if p == Vector2.INF:
			break
		# самые пологие места
		if raw_normal(p.x, p.y).y < lerpf(0.97, 0.89, minf(1.0, tries / 2500.0)) or near_crevasse(p.x, p.y, 45.0) or in_lake(p.x, p.y, 110.0):
			continue
		lakes.append([Vector3(p.x, raw_height(p.x, p.y), p.y), rng.randf_range(22.0, 36.0), rng.randf() * TAU, rng.randf() * TAU])
	# перед каждым выходом из Царства — озеро: прямо по льду или в обход по узкой тропке у стены
	if _king < WALLS.size():
		for t in tunnels:
			if t[5] == _king:
				var c := Vector3(t[0], t[1].y - 1.5 * t[3] - 0.1 + maxf(t[3], 0.0) * 0.6, t[1].z + PL_OFF)
				# тропка с той стороны, где берег ровнее
				var dl := absf(raw_height(c.x - 60.0, c.z) - c.y)
				var dr := absf(raw_height(c.x + 60.0, c.z) - c.y)
				lakes.append([c, PL_A * 1.1, rng.randf() * TAU, -1.0 if dl < dr else 1.0, t])
				gates.append(lakes[-1])
	tries = 0
	while relics.size() < RELICS and tries < 4000:
		tries += 1
		var p := _king_spot(rng, r, 60.0)
		if p == Vector2.INF:
			break
		var far := true
		for q in relics:
			if q.distance_to(p) < 260.0:
				far = false
		if far and raw_normal(p.x, p.y).y > 0.88 and ice_k(p.x, p.y) < 0.05 and not near_crevasse(p.x, p.y, 14.0) and not in_lake(p.x, p.y, 22.0):
			relics.append(p)

## Выровнять берег и вырыть чашу озера.
func _carve_lake(L: Array, h: PackedFloat32Array, mask: PackedByteArray, o: Vector2, M: int) -> void:
	var gate: bool = L.size() > 4
	var bank := 46.0 if gate else 24.0
	for j in M:
		for i in M:
			var x := o.x + (i - 3) * STEP
			var z := o.y + (j - 3) * STEP
			if Vector2(x - L[0].x, z - L[0].z).length() > L[1] * 1.4 + bank:
				continue
			if gate and wall_s(_king, x, z) < 1.5:
				# под стеной: проход не трогаем, остальное сводим к берегу; за стеной земля прежняя
				if absf(x - L[0].x) < PASS_HW + 3.0:
					continue
			var e := lake_e(L, x, z)
			var k := j * M + i
			var w := smoothstep(bank - 2.0, 2.0, e)
			if gate:
				w *= smoothstep(-WALL_T + 2.0, -WALL_T * 0.5, wall_s(_king, x, z))
				# в самом проходе — плавно к тропе
				if wall_s(_king, x, z) < 1.5:
					w *= smoothstep(PASS_HW + 3.0, PASS_HW + 9.0, absf(x - L[0].x))
			# у кромки — ровный пологий скат: лёд уходит под снег по плавной линии
			var deep := LAKE_DEPTH * smoothstep(-0.8, -6.0, e)
			if gate:
				# у берега мелко — иначе перед проходом вышла бы ступенька, на которую не взойти
				deep = LAKE_DEPTH * smoothstep(-2.5, -9.0, e)
			h[k] = lerpf(h[k], L[0].y + clampf(e, -1.6, 2.8) * 0.13 - deep, w)
			mask[k] = maxi(mask[k], int(255.0 * smoothstep(-1.2, -6.0, e)))

func _carve_crev(c: Array, h: PackedFloat32Array, mask: PackedByteArray, o: Vector2, M: int) -> void:
	var ctr := Vector2(c[0].x, c[0].z)
	var along := Vector2(c[1].x, c[1].z)
	var perp := Vector2(-along.y, along.x)
	var length: float = c[2]
	var hw: float = c[3]
	var depth: float = c[7] if c.size() > 7 else CREV_DEPTH
	for j in M:
		for i in M:
			var p := Vector2(o.x + (i - 3) * STEP, o.y + (j - 3) * STEP) - ctr
			var t := p.dot(along)
			if absf(t) > length * 0.5 or absf(p.dot(perp)) > hw + 8.0:
				continue
			var taper := 1.0 - pow(absf(t) / (length * 0.5), 4.0)
			# трещина чуть виляет
			var s := p.dot(perp) - sin(t * 0.11) * 1.8
			var w := hw * taper + 0.4
			var k := smoothstep(w + 1.2, w - 0.6, absf(s)) * taper
			if k > 0.0:
				var q := j * M + i
				h[q] -= depth * k
				mask[q] = maxi(mask[q], int(k * 255.0))

# ---------- плитки локаций ----------
const COW_R := 110.0          # вокруг избушки с коровой нет льда, озёр и зверей Царства
## Где в локации есть смысл что-то ставить: наверху — не дальше избушки (за ней никто не ходит).
func play_rect(l: int) -> Rect2:
	var r := loc_rect(l)
	if l == WALLS.size() and not is_mountains(l):
		var z0 := SUMMIT.y - 150.0
		return Rect2(r.position.x, z0, r.size.x, r.end.y - z0)
	return r

## Прямоугольник, в котором целиком лежит локация.
func loc_rect(l: int) -> Rect2:
	var z1: float = HALF if l == 0 else WALLS[l - 1][0] + 120.0
	var z0: float = Z_NORTH if l == WALLS.size() else WALLS[l][0] - 560.0
	return Rect2(-HALF, z0, SIZE, z1 - z0)

## Плитки, нужные, чтобы играть в локации l: она сама, нижняя стена и 240 м за верхней
## (чтобы, пройдя стену, было где идти, пока грузится следующая).
var _loc_tiles := []
func loc_tiles(l: int) -> PackedInt32Array:
	return _loc_tiles[l]

func _find_tiles(l: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for t in NTX * NTZ:
		var o := tile_org(t)
		var ok := false
		for j in 6:
			for i in 6:
				var x := o.x + i * 40.0
				var z := o.y + j * 40.0
				if (l == 0 or wall_s(l - 1, x, z) < 45.0) and (l == WALLS.size() or wall_s(l, x, z) > -240.0):
					ok = true
		if ok:
			out.append(t)
	return out

## Какие локации есть на каждой плитке (по возрастанию).
var tile_locs := []
func _find_locs(t: int) -> PackedInt32Array:
	var o := tile_org(t)
	var has := {}
	for j in 9:
		for i in 9:
			has[location_at(o.x + i * 25.0, o.y + j * 25.0)] = true
	var ks := has.keys()
	ks.sort()
	return PackedInt32Array(ks)

## Поставить посчитанную плитку в мир (главный поток).
func set_tile(t: int, d: Array) -> void:
	if far_nodes.has(t):
		far_nodes[t].queue_free()
	var f := _tile_node(t, d[3])
	f.visibility_range_begin = LOD_DIST
	f.visibility_range_begin_margin = 20.0
	far_nodes[t] = f
	var nd := _tile_node(t, d[2])
	nd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	nd.visibility_range_end = LOD_DIST
	nd.visibility_range_end_margin = 20.0
	near_nodes[t] = nd
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := HeightMapShape3D.new()
	shape.map_width = TN
	shape.map_depth = TN
	shape.map_data = d[0]
	cs.shape = shape
	cs.scale = Vector3(STEP, 1.0, STEP)
	body.add_child(cs)
	body.position = nd.position
	body.set_meta("ground", true)
	add_child(body)
	bodies[t] = body

## Выключить плитку: остаётся только дальний вид.
func drop_tile(t: int) -> void:
	if not bodies.has(t):
		return
	bodies[t].queue_free()
	bodies.erase(t)
	near_nodes[t].queue_free()
	near_nodes.erase(t)
	far_nodes[t].visibility_range_begin = 0.0

## Сколько снега на этой высоте (0..1), без учёта крутизны.
func snow_at(x: float, z: float, h: float) -> float:
	var nv := n_col.get_noise_2d(x, z) * 0.5 + 0.5
	var snow_line := 390.0 + (nv - 0.5) * 110.0
	# за стеной всё в снегу; перед стеной снег языками сходит на траву
	if z < 1200.0:
		snow_line = lerpf(snow_line, 120.0, smoothstep(45.0, -5.0, ring_s(x, z) + (nv - 0.5) * 50.0))
	return smoothstep(snow_line - 25.0, snow_line + 25.0, h)

func _ground_color(x: float, z: float, h: float, ny: float) -> Color:
	var nv := n_col.get_noise_2d(x, z) * 0.5 + 0.5
	var grass := Color(0.33, 0.58, 0.24).lerp(Color(0.47, 0.66, 0.28), nv)
	var alpine := Color(0.56, 0.58, 0.36).lerp(Color(0.62, 0.6, 0.42), nv)
	var rock := Color(0.44, 0.41, 0.39).lerp(Color(0.52, 0.49, 0.45), nv)
	var snow := Color(0.92, 0.95, 1.0)
	var c := grass.lerp(alpine, smoothstep(130.0, 290.0, h))
	c = c.lerp(rock, smoothstep(0.86, 0.66, ny))
	var st := snow_at(x, z, h) * (1.0 - smoothstep(0.75, 0.5, ny) * 0.7)
	# на отвесных скалах снег не держится — голый камень
	st *= smoothstep(0.22, 0.42, ny)
	c = c.lerp(snow, st)
	if Vector2(x, z).distance_to(SPAWN + Vector2(0, 10)) < 14.0:
		c = c.lerp(Color(0.62, 0.5, 0.34), 0.7)
	# поле: лоскутное одеяло из пшеницы, луга и пашни
	var farm := smoothstep(FIELD_START + 60.0, FIELD_START + 140.0, z) * (1.0 - smoothstep(3300.0, 4000.0, _far_dist(x, z)))
	if farm > 0.0:
		var cell := Vector2i(floori((x + z * 0.18) / 90.0), floori(z / 70.0))
		var r := absi(hash(cell)) % 6
		var patch: Color = [
			Color(0.80, 0.70, 0.34),  # пшеница
			Color(0.86, 0.76, 0.40),  # спелая пшеница
			Color(0.40, 0.62, 0.26),  # луг
			Color(0.50, 0.68, 0.30),  # светлый луг
			Color(0.52, 0.40, 0.28),  # пашня
			Color(0.62, 0.70, 0.30),  # молодые всходы
		][r]
		patch = patch.lerp(patch * 0.85, nv)
		c = c.lerp(patch, farm * 0.9)
	# Вершина: тёмный голый камень на гребнях, снег пятнами и в ложбинах
	var cm := crag_mask(x, z)
	if cm > 0.0:
		var nv2 := n_crag2.get_noise_2d(x * 1.7, z * 1.7) * 0.5 + 0.5
		var stone := Color("3A3640").lerp(Color("6B6670"), clampf(nv * 0.5 + nv2 * 0.7 - 0.1, 0.0, 1.0))
		var mot := n_crag2.get_noise_2d(x * 5.0, z * 5.0) * 0.5 + 0.5
		stone = stone.lerp(Color("55505A"), smoothstep(0.8, 0.5, ny) * 0.5) * (0.82 + 0.3 * mot)
		var sk := crag_snow(x, z, ny, h)
		c = c.lerp(stone.lerp(snow, sk), cm)
	# вокруг площадки избушки — пятна голого камня
	var dsm := Vector2(x, z).distance_to(SUMMIT)
	if dsm > 20.0 and dsm < 230.0 and _mtn == WALLS.size():
		var pk := smoothstep(34.0, 52.0, dsm) * smoothstep(230.0, 150.0, dsm) * smoothstep(0.46, 0.62, n_crag2.get_noise_2d(x * 2.3, z * 2.3) * 0.5 + 0.5 + (1.0 - ny) * 0.8)
		c = c.lerp(Color(0.52, 0.46, 0.39).lerp(Color(0.62, 0.55, 0.47), nv), pk * 0.9)
	# Царство льда: вместо скал и части снега — голый лёд (прозрачность цвета = «это лёд» для шейдера земли)
	if z < _king_z.y and z > _king_z.x:
		var ik := ice_k(x, z)
		if in_kingdom(x, z, 6.0):
			ik = maxf(ik, smoothstep(0.78, 0.66, ny))
		var sk := slide_vis(x, z)
		if sk > 0.0:
			ik = maxf(ik, smoothstep(0.0, 0.7, sk))
		if ik > 0.0:
			c = c.lerp(Color(0.42, 0.66, 0.82).lerp(Color(0.58, 0.80, 0.90), nv), ik)
			c.a = 1.0 - ik
	return c

# ---------- земля за краем карты до самого горизонта (крупная сетка, без столкновений) ----------
const OB := 100               # клеток в куске

func _build_outer(tree: SceneTree = null) -> void:
	var rows: Array = await _wait_group(func(j: int) -> void:
		var row := PackedFloat32Array()
		for i in OUT_NX:
			row.append(raw_height(-OUT_X + i * OUTER_STEP, OUT_Z0 + j * OUTER_STEP))
		_buf[j] = row, OUT_NZ, tree)
	outer_heights = PackedFloat32Array()
	for r in rows:
		outer_heights.append_array(r)
	var bx := (OUT_NX - 1) / OB
	var bz := (OUT_NZ - 1) / OB
	for arr in await _wait_group(func(b: int) -> void: _buf[b] = _outer_block((b % bx) * OB, (b / bx) * OB), bx * bz, tree):
		if arr == null:
			continue
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh.surface_set_material(0, ground_mat)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)

func _outer_block(i0: int, j0: int):
	var o := outer_heights
	var v := PackedVector3Array()
	var nn := PackedVector3Array()
	var cc := PackedColorArray()
	var idx := PackedInt32Array()
	var n := OB + 1
	for j in n:
		for i in n:
			var ix := i0 + i
			var iz := j0 + j
			var x := -OUT_X + ix * OUTER_STEP
			var z := OUT_Z0 + iz * OUTER_STEP
			var h := o[iz * OUT_NX + ix]
			var nr := Vector3(o[iz * OUT_NX + maxi(ix - 1, 0)] - o[iz * OUT_NX + mini(ix + 1, OUT_NX - 1)], 2.0 * OUTER_STEP,
				o[maxi(iz - 1, 0) * OUT_NX + ix] - o[mini(iz + 1, OUT_NZ - 1) * OUT_NX + ix]).normalized()
			v.append(Vector3(x, h, z))
			nn.append(nr)
			cc.append(_ground_color(x, z, h, nr.y))
			# внутри карты рисует основная земля
			if i < OB and j < OB and not (x >= -HALF and x + OUTER_STEP <= HALF and z >= Z_NORTH and z + OUTER_STEP <= HALF):
				var a := j * n + i
				idx.append_array([a, a + 1, a + n, a + 1, a + n + 1, a + n])
	if idx.is_empty():
		return null
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nn
	arr[Mesh.ARRAY_COLOR] = cc
	arr[Mesh.ARRAY_INDEX] = idx
	return arr

func _noise_tex(freq: float, seed_v: int, normal: bool) -> NoiseTexture2D:
	var fn := FastNoiseLite.new()
	fn.seed = seed_v
	fn.frequency = freq
	fn.fractal_octaves = 4
	var nt := NoiseTexture2D.new()
	nt.width = 512
	nt.height = 512
	nt.seamless = true
	nt.generate_mipmaps = true
	nt.noise = fn
	if normal:
		nt.as_normal_map = true
		nt.bump_strength = 5.0
	return nt

# ---------- природа ----------
func _collect(n: Node, xf: Transform3D, out: Array) -> void:
	var t := xf
	if n is Node3D:
		t = xf * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh:
		out.append([(n as MeshInstance3D).mesh, t])
	for c in n.get_children():
		_collect(c, t, out)

const Trees := preload("res://scripts/trees.gd")
const TREE_NEAR := 350.0
const SNOW_NEAR := 170.0      # в Снежном лесу деревьев очень много: подробные только рядом
const SNOW_CELL := 96.0
const CELL := 64.0
const TREE_CELL := 128.0      # квадрат для деревьев: крупнее — меньше отрисовок
const ROCK_CELL := 192.0
const FAR_CELL := 320.0       # дальние силуэты деревьев
const N := "res://assets/nature/"
const PINES := ["Pine", "Pine-699sFuLCN2", "Pine-79gmlLnweB", "Pine-Zt62gceKXZ", "Pine-rfnxJv0Rqa"]
const LEAFY := ["Tree", "Tree-QVOop92WmG", "Tree-aVOxaHRPWe", "Twisted Tree", "Twisted Tree-8oraKn9m0x"]
const DEAD := ["Dead Tree", "Dead Tree-CD4edbPSGm"]
const ROCKS := ["Rock Medium", "Rock Medium-JQxF95498B", "Rock Medium-s1OJ3bBzqc"]
const CRAGS := ["Rock Crag", "Rock Crag-gT4oQ1", "Rock Slab", "Rock Slab-hK8nB5", "Rock Spire", "Rock Spire-yR2wD7"]      # скальные формы Вершины (scripts/trees.gd)
const ALPINE_PINES := ["Pine-Zt62gceKXZ", "Pine-rfnxJv0Rqa"]
const SMALL := ["Flower Group", "Flower Single", "Bush", "Bush with Flowers", "Fern", "Plant", "Mushroom", "Pebble Round", "Pebble Square"]

## Сколько чего в каждой локации (на каждую модель): сосны внизу, сосны повыше, лиственные, сухие, камни.
const NATURE := [
	{"pine": 600, "high": 200, "leafy": 230, "dead": 90, "rock": 600, "small": 260},
	{"snow": 6000, "snow_dead": 260, "snow_rock": 260, "snow_bush": 700},      # Снежный лес
	{"ice": 1, "snow_rock": 90},      # Царство льда: всё остальное ставит scripts/icekingdom.gd
	{"alpine": 1, "rock": 900, "crag": 900, "slab": 780, "spire": 520, "pines": 60, "dead": 70},      # Вершина: горная местность
]
const BARE := "голый:"        # камень без мха: холодно, но снега ещё нет
const SNOW := "снег:"          # приставка к пути модели — та же модель, но засыпанная снегом
# на сколько поднять крону (в единицах модели): хвоя начинается с 3,5 и выше — над головой героя
const SNOW_LIFT := {"Pine": 2.15, "Pine-699sFuLCN2": 1.9, "Pine-79gmlLnweB": 1.9, "Pine-Zt62gceKXZ": 2.5, "Pine-rfnxJv0Rqa": 1.9}
const SNOW_SHARE := [1.5, 0.5, 1.3, 0.9, 0.8]     # лёгких моделей сосен больше, тяжёлых меньше

## Рядом ли трещина (чтобы не сажать в неё деревья и оленей).
func near_crevasse(x: float, z: float, margin: float) -> bool:
	if near_gorge(x, z, margin) or near_slide(x, z, margin):
		return true
	for c in crevasses:
		var dx: float = x - c[0].x
		var dz: float = z - c[0].z
		var box: float = c[2] * 0.5 + 20.0 + margin
		if absf(dx) > box or absf(dz) > box:
			continue
		if absf(dx * c[1].x + dz * c[1].z) < c[2] * 0.5 + margin and absf(dz * c[1].x - dx * c[1].z) < c[3] + 3.0 + margin:
			return true
	return false

## Тот же меш, но со снегом сверху.
## lift — на сколько вытянуть ствол у основания (крона и ветки поднимаются целиком).
func _snowed(mesh: Mesh, lift := 0.0) -> Mesh:
	var m := ArrayMesh.new()
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		if lift > 0.0:
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			for i in v.size():
				v[i].y += lift * clampf((v[i].y) / 0.4, 0.0, 1.0)
			arr[Mesh.ARRAY_VERTEX] = v
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		m.surface_set_material(s, mesh.surface_get_material(s))
	for s in m.get_surface_count():
		var src := m.surface_get_material(s) as BaseMaterial3D
		if src == null:
			continue
		var sm := ShaderMaterial.new()
		sm.shader = SNOW_SHADER
		var leaf: bool = src.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED
		if src.albedo_texture:
			sm.set_shader_parameter("tex", src.albedo_texture)
		sm.set_shader_parameter("tint", src.albedo_color)
		sm.set_shader_parameter("cut", 0.4 if leaf else 0.0)
		sm.set_shader_parameter("vcol", 1.0 if src.vertex_color_use_as_albedo else 0.0)
		sm.set_shader_parameter("amount", 0.42 if leaf else 0.5)
		m.surface_set_material(s, sm)
	return m

const SNOW_SHADER := preload("res://scripts/snow_tree.gdshader")
var _models := {}             # путь → [части модели, выпуклая оболочка]

func model(path: String) -> Array:
	var nm := path.get_file().get_basename()
	if not _models.has(path) and Trees.has(nm):
		# деревья, кусты и камни лепим сами — мультяшные (scripts/trees.gd)
		var snowy := path.begins_with(SNOW)
		var made: Array = Trees.make(nm, snowy, SNOW_LIFT.get(nm, 0.0) if snowy else 0.0, not path.begins_with(BARE))
		var shapes := []          # [оболочка, листва ли]
		for q in made[1]:
			var sh := ConvexPolygonShape3D.new()
			sh.points = q[0]
			shapes.append([sh, q[1]])
		_models[path] = [[[made[0], Transform3D.IDENTITY]], shapes]
	if not _models.has(path):
		var inst: Node = (load(path.trim_prefix(SNOW)) as PackedScene).instantiate()
		var parts := []
		_collect(inst, Transform3D.IDENTITY, parts)
		inst.free()
		if path.begins_with(SNOW):
			for prt in parts:
				prt[0] = _snowed(prt[0], SNOW_LIFT.get(path.get_file().get_basename(), 0.0))
		var pts := PackedVector3Array()
		if "Rock" in path:
			for prt in parts:
				for v in (prt[0] as Mesh).get_faces():
					pts.append(prt[1] * v)
		var shapes := []
		if pts.size() > 0:
			var shape := ConvexPolygonShape3D.new()
			shape.points = pts
			shapes.append([shape, false])
		_models[path] = [parts, shapes]
	return _models[path]

## Что и где растёт в локации. Считается в потоке, в сцене ничего не трогает.
## Возвращает [[путь, положения, дальность, столкновение, тени, клетка, вид: "" / "pine" / "leafy"], ...]
## Что растёт в локации: [модель, [[где, сколько, правило, размер от, до, попыток], ...], дальность, ствол, тень, клетка, силуэт]
func _specs(l: int) -> Array:
	var b := biome(l)
	var cfg: Dictionary = NATURE[b]
	var r := loc_rect(l)
	if b != l:
		# место другого размера — столько же на квадратный метр (на своём прежнем месте всё как было)
		var k := r.get_area() / loc_rect(b).get_area()
		cfg = cfg.duplicate()
		for q: String in cfg:
			if q not in ["ice", "alpine"]:
				cfg[q] = roundi(cfg[q] * k)
	var T := TREE_NEAR
	var out := []
	if cfg.has("ice"):
		for p in ROCKS:
			out.append([SNOW + N + p + ".glb", [[r, cfg["snow_rock"], "firm", 1.0, 3.2, 2.0]], 900.0, Vector2(1.05, 1.6), true, TILE_M, ""])
		return out
	if cfg.has("alpine"):
		for p in CRAGS.slice(0, 2):      # те же глыбы, что и остальные камни: один тёплый гранит, без серых и голубых
			out.append([N + p + ".glb", [[r, int(cfg["rock"] * 0.7), "crag", 1.4, 5.0, 2.0]], 900.0, Vector2(1.05, 1.6), true, TILE_M, ""])
		for i in CRAGS.size():
			var kind: String = ["crag", "crag", "slab", "slab", "spire", "spire"][i]
			var sz: Vector2 = [Vector2(2.2, 6.0), Vector2(2.0, 5.2), Vector2(2.2, 6.2), Vector2(2.0, 5.4), Vector2(2.0, 5.2), Vector2(1.6, 4.2)][i]
			out.append([N + CRAGS[i] + ".glb", [[r, int(cfg[kind] / 2), ("slab" if kind == "slab" else "crag") if kind != "spire" else "spire", sz.x, sz.y, 2.0]], 1100.0, Vector2(1.05, 1.6), true, TILE_M, ""])
		# валуны и шпили вокруг площадки с избушкой (там земля ровная, скал без этого не было бы)
		var rim := Rect2(SUMMIT - Vector2(210, 210), Vector2(420, 420))
		for i in (CRAGS.size() if l == WALLS.size() else 0):
			out.append([N + CRAGS[i] + ".glb", [[rim, 80 if i < 4 else 36, "rim", 1.4, 3.6 if i < 4 else 3.4, 2.0]], 900.0, Vector2(1.05, 1.6), true, TILE_M, ""])
		# редкие кривые сосенки у подножия и сухие стволы — выше деревьев нет
		for p in ALPINE_PINES:
			out.append([SNOW + N + p + ".glb", [[r, int(cfg["pines"] / 2), "foothill", 0.65, 1.15, 4.0]], TREE_NEAR, Vector2(0.3, 8.0), true, 100.0, ""])
		for p in DEAD:
			out.append([SNOW + N + p + ".glb", [[r, int(cfg["dead"] / 2), "foothill", 0.9, 1.6, 4.0]], TREE_NEAR, Vector2(0.35, 5.0), true, 100.0, ""])
		return out
	if cfg.has("snow"):
		for i in PINES.size():
			out.append([SNOW + N + PINES[i] + ".glb", [[r, int(cfg["snow"] * SNOW_SHARE[i]), "snowwood", 1.8, 3.3, 4.0]], SNOW_NEAR, Vector2(0.3, 8.0), true, 50.0, "snow"])
		for p in DEAD:
			out.append([SNOW + N + p + ".glb", [[r, cfg["snow_dead"], "snowwood", 0.8, 1.5, 4.0]], SNOW_NEAR, Vector2(0.35, 5.0), true, 100.0, ""])
		for p in ROCKS:
			out.append([SNOW + N + p + ".glb", [[r, cfg["snow_rock"], "snowrock", 1.0, 4.0, 2.0]], 900.0, Vector2(1.05, 1.6), true, TILE_M, ""])
		out.append([SNOW + N + "Bush.glb", [[r, cfg["snow_bush"], "snowwood", 0.7, 1.3, 4.0]], 130.0, Vector2.ZERO, false, 100.0, ""])
		return out
	for p in PINES:
		out.append([N + p + ".glb", [[r, cfg.get("pine", 0), "forest", 0.8, 1.5, 4.0], [r, cfg.get("high", 0), "high", 0.6, 1.1, 8.0]], T, Vector2(0.4, 6.0), true, 100.0, "pine"])
	for p in LEAFY:
		out.append([N + p + ".glb", [[r, cfg.get("leafy", 0), "forest", 0.8, 1.3, 4.0]], T, Vector2(0.45, 6.0), true, 100.0, "autumn" if p.begins_with("Twisted") else "leafy"])
	for p in DEAD:
		out.append([N + p + ".glb", [[r, cfg.get("dead", 0), "high", 0.8, 1.2, 8.0]], T, Vector2(0.35, 5.0), true, 100.0, ""])
	for p in ROCKS:
		out.append([N + p + ".glb", [[r, cfg.get("rock", 0), "rocks", 1.0, 4.5, 2.0]], 900.0, Vector2(1.05, 1.6), true, TILE_M, ""])
	# мелочь только вокруг деревни и по пути — без теней и с дальностью видимости
	var near := Rect2(SPAWN.x - 260.0, SPAWN.y - 380.0, 520.0, 520.0)
	for p in SMALL:
		out.append([N + p + ".glb", [[near, cfg.get("small", 0), "meadow", 0.8, 1.4, 1.3]], 130.0, Vector2.ZERO, false, 50.0, ""])
	return out

## 3–4 кучки камней у площадки избушки (центры от зерна нельзя — только от места: кучки одни и те же в каждом мире).
const RIM_GROUPS := [[-44.0, -30.0, 11.0], [38.0, -38.0, 12.0], [-52.0, 18.0, 10.0], [47.0, 22.0, 9.0]]
func rim_group(x: float, z: float) -> bool:
	for g in RIM_GROUPS:
		if Vector2(x - SUMMIT.x - g[0], z - SUMMIT.y - g[1]).length() < g[2] * (0.75 + 0.4 * (n_crag2.get_noise_2d(x * 0.3, z * 0.3) * 0.5 + 0.5)):
			return true
	return false

func _grows(rule: String, l: int, x: float, z: float, h: float, n: Vector3) -> bool:
	match rule:
		# Снежный лес: густо, с полянами; не в трещинах и не под самой стеной
		"snowwood":
			if Vector2(x, z).distance_to(SUMMIT) < 46.0:
				return false      # поляна вокруг избушки с коровой: её видно и к ней легко подойти
			return n.y > 0.8 and n_col.get_noise_2d(x * 0.15, z * 0.15) > -0.5 and not near_crevasse(x, z, 3.0)
		"snowrock":
			return n.y > 0.55 and not near_crevasse(x, z, 3.0)
		# Вершина: скалы везде, где не отвесно; шпили — на склонах; деревца — только внизу, в затишье между скал
		"crag", "slab":
			var ds := Vector2(x, z).distance_to(SUMMIT)
			return n.y > 0.42 and (crag_mask(x, z) > 0.04 or ds < 150.0) and ds > 34.0 and not near_crevasse(x, z, 3.0)
		"rim":
			var dr := Vector2(x, z).distance_to(SUMMIT)
			# группами, с просветами: шум решает, где стоит группа, а где пусто
			return n.y > 0.5 and dr > 25.0 and dr < 62.0 and rim_group(x, z) and not near_crevasse(x, z, 3.0)
		"spire":
			var ds := Vector2(x, z).distance_to(SUMMIT)
			return n.y > 0.6 and (crag_mask(x, z) > 0.5 or ds < 140.0) and ds > 55.0 and not near_crevasse(x, z, 4.0)
		"foothill":
			return n.y > 0.86 and crag_ridge(x, z) < 0.55 and wall_s(_mtn - 1, x, z) > -760.0 and Vector2(x, z).distance_to(SUMMIT) > 60.0 and not near_crevasse(x, z, 3.0)
		"firm":
			return n.y > 0.6 and not near_crevasse(x, z, 4.0) and not in_lake(x, z, 8.0)
		"meadow":
			return h < 140.0 and n.y > 0.85 and Vector2(x, z).distance_to(SPAWN) > 6.0 and Vector2(x, z).distance_to(SPAWN + CABIN) > 9.6 and Vector2(x, z).distance_to(SPAWN + PEN) > 6.5
	# в поле за деревней лес не растёт, чтобы было видно даль
	if Vector2(x, z).distance_to(SPAWN) <= 28.0 or z >= FIELD_START + 10.0 or Vector2(x, z).distance_to(SUMMIT) <= 40.0:
		return false
	match rule:
		"forest":
			return h < 270.0 and ring_s(x, z) > 10.0 and n.y > 0.86 and n_col.get_noise_2d(x * 0.15, z * 0.15) > -0.15
		"high":
			return h > 165.0 and h < (420.0 if l == 0 else 620.0) and n.y > 0.84
		"rocks":
			return n.y > 0.55
	return false

## Подготовка локации (в потоке, один раз): насколько часто случайное место подходит
## и постоянные деревья Подножия. Считается по грубой земле — одинаково у всех игроков.
var _tries := {}              # локация → [попыток на плитку площадью в квадратный метр, ...] по порядку правил
var _fixed := {}              # локация → {[номер правила, плитка]: [[x, z, размер, поворот], ...]}
func prep_nature(l: int) -> void:
	var dens := []
	var fixed := {}
	var rate := {}
	var fn := 0
	for sp in _specs(l):
		for q in sp[1]:
			var r: Rect2 = q[0]
			var count: int = q[1]
			if count <= 0:
				dens.append(0.0)
				continue
			var x0 := maxf(r.position.x, -1950.0)
			var x1 := minf(r.end.x, 1950.0)
			var key := [q[2], r]
			if not rate.has(key):
				var rng := RandomNumberGenerator.new()
				rng.seed = hash([97, l, q[2], world_seed])
				var hit := 0
				for i in 2500:
					var x := rng.randf_range(x0, x1)
					var z := rng.randf_range(r.position.y, r.end.y)
					if location_at(x, z) != l or in_wall(x, z, 8.0) or in_tunnel(x, z, 3.0):
						continue
					if _grows(q[2], l, x, z, coarse_height(x, z) - alt0, coarse_normal(x, z)):
						hit += 1
				rate[key] = maxf(1.0 / 14.0, hit / 2500.0)
			dens.append(count / rate[key] / ((x1 - x0) * r.size.y))
			if l == 0:
				# постоянные: каждая попытка берёт из случайного ряда поровну, поэтому места не зависят от зерна
				fn += 1
				var f := RandomNumberGenerator.new()
				f.seed = 1234 + fn * 31
				for i in int(count * q[5]):
					var x := f.randf_range(x0, x1)
					var z := f.randf_range(r.position.y if r.position.y > 1000.0 else 320.0, r.end.y)     # не зависит от сдвига стены
					var s := f.randf_range(q[3], q[4])
					var yaw := f.randf() * TAU
					if const_k(x, z) > 0.97:
						var k := [dens.size() - 1, tile_at(x, z)]
						if not fixed.has(k):
							fixed[k] = []
						fixed[k].append([x, z, s, yaw])
	_tries[l] = dens
	_fixed[l] = fixed
	# модели лепим здесь же, в потоке, а не посреди ходьбы
	for sp in _specs(l):
		if Trees.has((sp[0] as String).get_file().get_basename()):
			model(sp[0])
			if l == 0 and (sp[0] as String).get_file().begins_with("Rock"):
				model(BARE + sp[0])
				model(SNOW + sp[0])

## Что растёт на плитке t из локации l. fine — по подробной земле; иначе по грубой и только деревья (для силуэтов).
## Зависит только от зерна и номера плитки. (Работает в потоке.)
func plan_tile(l: int, t: int, fine: bool) -> Array:
	var o := tile_org(t)
	var out := []
	var qi := -1
	for sp in _specs(l):
		var xs: Array[Transform3D] = []
		# типы указаны нарочно: сравнение без типов в нескольких потоках сразу изредка даёт пустоту (Godot)
		var far_kind: String = sp[6]
		var deep: bool = far_kind == "snow"
		for q in sp[1]:
			qi += 1
			if _tries[l][qi] <= 0.0 or (not fine and far_kind == ""):
				continue
			var r: Rect2 = (q[0] as Rect2).intersection(Rect2(o, Vector2(TILE_M, TILE_M))).intersection(Rect2(-1950.0, -9000.0, 3900.0, 18000.0))
			if l == 0:
				for f in _fixed[0].get([qi, t], []):
					var xf: Variant = _plant(q[2], l, f[0], f[1], f[2], f[3], fine, deep)
					if xf != null and not in_cave(f[0], f[1], 9.0) and not in_portal(f[0], f[1], 1.5):
						xs.append(xf)
			if not r.has_area():
				continue
			var rng := RandomNumberGenerator.new()
			rng.seed = hash([1234, l, t, qi, world_seed])
			var want: float = _tries[l][qi] * r.get_area()
			for i in int(want) + (1 if rng.randf() < want - int(want) else 0):
				var x := rng.randf_range(r.position.x, r.end.x)
				var z := rng.randf_range(r.position.y, r.end.y)
				var s := rng.randf_range(q[3], q[4])
				var yaw := rng.randf() * TAU
				if l == 0 and const_k(x, z) > 0.97:
					continue
				if location_at(x, z) != l or in_wall(x, z, 8.0) or in_tunnel(x, z, 3.0) or in_camp(x, z, 2.5) or in_ruin(x, z, 12.0) or in_portal(x, z, 1.5) or (l == 0 and in_cave(x, z, 9.0)):
					continue
				var xf: Variant = _plant(q[2], l, x, z, s, yaw, fine, deep)
				if xf != null:
					xs.append(xf)
		if not is_mountains(l) and sp[0].get_file().begins_with("Rock") and not sp[0].begins_with(SNOW) or is_mountains(l) and sp[0].get_file().begins_with("Rock"):
			# мох — только где тепло; выше голый камень, а где лежит снег — камень под снегом
			var by := {"": [] as Array[Transform3D], BARE: [] as Array[Transform3D], SNOW: [] as Array[Transform3D]}
			for xf in xs:
				by[_rock_kind(l, xf.origin)].append(xf)
			for pre: String in by:
				out.append([pre + sp[0], by[pre], sp[2], sp[3], sp[4], sp[5], sp[6]])
		else:
			out.append([sp[0], xs, sp[2], sp[3], sp[4], sp[5], sp[6]])
	return out

func _plant(rule: String, l: int, x: float, z: float, s: float, yaw: float, fine: bool, deep: bool) -> Variant:
	var h := height_at(x, z) if fine else coarse_height(x, z)
	var n := normal_at(x, z) if fine else coarse_normal(x, z)
	if not _grows(rule, l, x, z, h - alt0, n):
		return null
	if rule == "rim":      # кольцо у избушки: три размера и сидят в снегу глубже
		var t := clampf((s - 1.4) / 2.2, 0.0, 1.0)
		s = 1.0 + 5.0 * t * t      # 1–6 м: больше мелких, редко большие
		h -= 0.22 * s
	if rule == "slab":      # плиты не висят: утопить на 0,3–0,5 м
		h -= 0.3 + 0.2 * fposmod(x * 7.31 + z * 3.17, 1.0)
	# на склоне утапливаем глубже, чтобы нижний край не висел в воздухе; большие деревья глубже сидят в снегу
	return Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s, s, s)), Vector3(x, h - 0.15 * s - (1.0 - n.y) * s * 2.2 - (0.3 * s if deep else 0.0), z))

## Всё сразу — только для проверок (вся земля локации должна быть посчитана).
func plan_nature(l: int) -> Array:
	if not _tries.has(l):
		prep_nature(l)
	var out := []
	for t in NTX * NTZ:
		if tile_locs[t].has(l):
			out.append_array(plan_tile(l, t, true))
	return out

func _rock_kind(l: int, o: Vector3) -> String:
	if is_mountains(l):
		# Крутые скалы: на гребнях камень голый и тёмный, в ложбинах — под снегом
		return SNOW if crag_snow(o.x, o.z, 1.0) > 0.45 else BARE
	if l > 0:
		return SNOW
	var h := o.y - alt0
	if snow_at(o.x, o.z, h) > 0.4:
		return SNOW
	return "" if h < 200.0 and snow_at(o.x, o.z, h + 60.0) < 0.05 else BARE

var _cone_pine: Mesh
var _cone_leafy: Mesh
var _cone_snow: Mesh
var _cone_autumn: Mesh

## Разложить план плитки на мелкие дела для главного потока (по одному квадрату за раз).
## root — всё, что уберётся вместе с плиткой.
func nature_jobs(plan: Array, root: Node3D) -> Array:
	var jobs := []
	for q in plan:
		if q[1].is_empty():
			continue
		jobs.append(func() -> void: model(q[0]))
		var cells := _by_cell(q[1], q[5])
		for ck in cells:
			jobs.append(func() -> void: _nature_cell(q, cells[ck], root))
	return jobs

## Силуэты деревьев плитки: видны издалека, остаются навсегда (far_trees: локация → {плитка: [узлы]}).
var far_trees := {}
func far_job(l: int, t: int, plan: Array) -> void:
	if _cone_pine == null:
		_cone_pine = Trees.far("pine")
		_cone_leafy = Trees.far("leafy")
		_cone_autumn = Trees.far("autumn")
		_cone_snow = Trees.far("snow")
	if not far_trees.has(l):
		far_trees[l] = {}
	for n in far_trees[l].get(t, []):
		n.queue_free()
	var nodes := []
	var far := {}
	for q in plan:
		if q[6] != "" and not q[1].is_empty():
			if not far.has(q[6]):
				far[q[6]] = []
			far[q[6]].append_array(q[1])
	for kind in far:
		var cells := _by_cell(far[kind], 100.0 if kind == "snow" else TILE_M)
		for ck in cells:
			var mmi := _mm({"pine": _cone_pine, "leafy": _cone_leafy, "autumn": _cone_autumn, "snow": _cone_snow}[kind], Transform3D.IDENTITY, cells[ck])
			mmi.visibility_range_begin = (SNOW_NEAR if kind == "snow" else TREE_NEAR) - 10.0 if bodies.has(t) else 0.0
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mmi)
			mmi.set_meta("begin", (SNOW_NEAR if kind == "snow" else TREE_NEAR) - 10.0)
			nodes.append(mmi)
	far_trees[l][t] = nodes

## Настоящие деревья на плитке убрали — силуэты видно с любого расстояния.
func far_alone(t: int) -> void:
	for l in far_trees:
		for n in far_trees[l].get(t, []):
			n.visibility_range_begin = 0.0

func _mm(mesh: Mesh, local: Transform3D, xfs: Array) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i] * local)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	return mmi

func _nature_cell(q: Array, xfs: Array, root: Node3D) -> void:
	var md := model(q[0])
	for p in md[0]:
		var mmi := _mm(p[0], p[1], xfs)
		mmi.visibility_range_end = q[2]
		mmi.visibility_range_end_margin = 10.0
		if not q[4]:
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mmi)
	var shapes: Array = md[1]
	if shapes.is_empty():
		return
	_add_solids(q[0], shapes, xfs)
	# столкновения по настоящей форме: ствол, крона и камни — выпуклые оболочки.
	# Листва — отдельное тело с пометкой: держит героя, но ледорубы в неё не втыкаются
	for leaf in [false, true]:
		var body: StaticBody3D = null
		for sh in shapes:
			if sh[1] != leaf:
				continue
			if body == null:
				body = StaticBody3D.new()
				# голые камни звучат под ногами как камень (под снегом — как снег)
				if "Rock" in q[0] and not q[0].begins_with(SNOW):
					body.set_meta("stone", true)
				if leaf:
					body.set_meta("leaf", true)
			for xf: Transform3D in xfs:
				var so := body.create_shape_owner(body)
				body.shape_owner_set_transform(so, xf)
				body.shape_owner_add_shape(so, sh[0])
		if body:
			root.add_child(body)

# ---------------- стволы и камни для зверей (олени их обходят) ----------------
const SOLID_CELL := 8.0
var _solids := {}             # клетка → [Vector3(x, z, радиус), ...]
var _solid_seen := {}         # что уже записано (плитка может загрузиться снова)
var _solid_base := {}         # модель → Vector3(x, z, радиус) у земли, в единицах модели

func _add_solids(path: String, shapes: Array, xfs: Array) -> void:
	var key := [path, xfs[0].origin]
	if _solid_seen.has(key):
		return
	_solid_seen[key] = true
	if not _solid_base.has(path):
		_solid_base[path] = _solid_of(shapes, "Rock" in path)
	var b: Vector3 = _solid_base[path]
	if b.z <= 0.0:
		return
	for xf: Transform3D in xfs:
		var c := xf * Vector3(b.x, 0, b.y)
		var d := Vector3(c.x, c.z, b.z * xf.basis.get_scale().x)
		var k := Vector2i(floori(d.x / SOLID_CELL), floori(d.y / SOLID_CELL))
		if not _solids.has(k):
			_solids[k] = []
		_solids[k].append(d)

## Круг у земли по телу модели. Листва и кусты не мешают.
func _solid_of(shapes: Array, rock: bool) -> Vector3:
	var pts := PackedVector2Array()
	for sh in shapes:
		if sh[1]:
			continue
		for p: Vector3 in (sh[0] as ConvexPolygonShape3D).points:
			if rock or p.y > 0.4 and p.y < 2.0:     # ниже — корни, они под снегом
				pts.append(Vector2(p.x, p.z))
	if pts.is_empty():
		return Vector3.ZERO
	var box := Rect2(pts[0], Vector2.ZERO)
	for p in pts:
		box = box.expand(p)
	var mid := box.get_center()
	var r := 0.0
	for p in pts:
		r = maxf(r, p.distance_to(mid))
	return Vector3(mid.x, mid.y, r)

## Стволы и камни не дальше reach от точки: [Vector3(x, z, радиус), ...]
func solids_near(x: float, z: float, reach: float) -> Array:
	var out := []
	var far := reach + 7.0     # самый большой камень
	for cz in range(floori((z - far) / SOLID_CELL), floori((z + far) / SOLID_CELL) + 1):
		for cx in range(floori((x - far) / SOLID_CELL), floori((x + far) / SOLID_CELL) + 1):
			for d: Vector3 in _solids.get(Vector2i(cx, cz), []):
				if Vector2(d.x - x, d.y - z).length() < d.z + reach:
					out.append(d)
	return out

func _by_cell(xforms: Array, cell := CELL) -> Dictionary:
	var cells := {}
	for xf in xforms:
		var key := Vector2i(floori(xf.origin.x / cell), floori(xf.origin.z / cell))
		if not cells.has(key):
			cells[key] = []
		cells[key].append(xf)
	return cells

func spawn_point() -> Vector3:
	return Vector3(SPAWN.x, height_at(SPAWN.x, SPAWN.y), SPAWN.y)


# ---- ледяные склоны (для пингвинов): прямые длинные ровные полосы льда по уклону горы ----
## Ровная полоса врезана в гору (или подсыпана): уклон постоянный, поперёк ровно, по краям невысокие бортики.
## Один и тот же расчёт от зерна у всех игроков. Земля в полосе — сама поверхность склона (отдельных сеток нет).
## slides: {top, bottom (точки на льду по центру), w (ширина), dir (вниз по склону, 3D, нормализован),
##          hw, p0 (Vector2 начала), d (Vector2 вниз по склону), len, y0 (высота льда в начале), k (уклон, м на м)}
## Высота льда: slide_y(i, s, lat). Для пингвинов — icekingdom.slide_height(i, t, side).
const SLIDE_CHUNKS := 3.0       # одна горка на каждые 3 чанка (250×250 м) площади Царства льда (решение 16.12.2026; ~19–20 штук)
const SLIDE_RIM := 0.5          # высота бортика по краям
const SLIDE_ICE_K := 0.45       # что ice_k отвечает на склоне: ниже 0.5 — герой идёт как по обычной земле (не скользит и не уносит)
const SLIDE_RUN := 26.0         # продолжение полосы за концами (плавный вход и выход)
var slides := []

static func slide_rim(u: float) -> float:
	return SLIDE_RIM * smoothstep(0.80, 1.0, minf(u, 1.0))

func slide_y(i: int, s: float, lat: float) -> float:
	var S: Dictionary = slides[i]
	return S.y0 - S.k * s + slide_rim(absf(lat) / S.hw)

func _descent(x: float, z: float) -> Vector2:
	var e := 24.0
	return Vector2(raw_height(x - e, z) - raw_height(x + e, z), raw_height(x, z - e) - raw_height(x, z + e))

func _plan_slides() -> void:
	slides.clear()
	if _king < 0:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([6173, world_seed])
	var r := play_rect(_king)
	var cands := []
	var rej := {}
	for tr in 12000:
		var p := _king_spot(rng, r, 45.0)
		if p == Vector2.INF:
			break
		var ln := rng.randf_range(90.0, 115.0)
		var w := rng.randf_range(15.0, 25.0)
		var hw := w * 0.5
		var g := _descent(p.x, p.y)
		if g.length() < 1.0:
			rej["flat"] = rej.get("flat", 0) + 1
			continue
		var d := g.normalized()
		var g2 := Vector2.ZERO
		for f in [0.15, 0.4, 0.65, 0.9]:
			g2 += _descent(p.x + d.x * ln * f, p.y + d.y * ln * f)
		if g2.length() < 1.0:
			continue
		d = (g.normalized() + g2.normalized() * 2.0).normalized().rotated(rng.randf_range(-0.8, 0.8))      # можно наискосок: между ущельями и озёрами по прямой не везде есть место
		var n := int(ln / 10.0) + 1
		var ys := PackedFloat32Array()
		var ok := true
		for i in n + 1:
			var q := p + d * (i * 10.0)
			if absf(q.x) > 1860.0 or not in_kingdom(q.x, q.y, 45.0):
				ok = false
				rej["king"] = rej.get("king", 0) + 1
				break
			if in_lake(q.x, q.y, hw + 14.0) or near_crevasse(q.x, q.y, hw + 10.0) or in_camp(q.x, q.y, hw + 20.0):
				ok = false
				rej["obj"] = rej.get("obj", 0) + 1
				break
			for t in tunnels:
				if absf(q.x - t[0]) < hw + 45.0 and t[1].z - q.y > t[6] - 45.0 and t[1].z - q.y < t[7] + 45.0:
					ok = false
			for rq in relics:
				if rq.distance_squared_to(q) < 55.0 * 55.0:
					ok = false
			if not ok:
				break
			ys.append(raw_height(q.x, q.y))
		if not ok:
			rej["place"] = rej.get("place", 0) + 1
			continue
		# прямая по методу наименьших квадратов и отклонение от неё
		var sm := PackedFloat32Array()
		for i in ys.size():
			var a := 0.0
			var c := 0
			for j in range(maxi(0, i - 2), mini(ys.size(), i + 3)):
				a += ys[j]
				c += 1
			sm.append(a / c)
		var mx := 0.0
		var my := 0.0
		for i in sm.size():
			mx += i * 10.0
			my += sm[i]
		mx /= sm.size()
		my /= sm.size()
		var sxy := 0.0
		var sxx := 0.0
		for i in sm.size():
			sxy += (i * 10.0 - mx) * (sm[i] - my)
			sxx += (i * 10.0 - mx) * (i * 10.0 - mx)
		var k := -sxy / sxx
		if k < 0.40 or k > 0.78:
			rej["k"] = rej.get("k", 0) + 1
			rej["kmean"] = rej.get("kmean", 0.0) + k
			continue
		var y0 := my + k * mx
		var dev := 0.0
		var perp := Vector2(-d.y, d.x)
		for i in sm.size():
			dev = maxf(dev, absf(sm[i] - (y0 - k * i * 10.0)))
			var q := p + d * (i * 10.0)
			for sd in [-1.0, 1.0]:
				var qq: Vector2 = q + perp * sd * (hw + 8.0)
				dev = maxf(dev, absf(raw_height(qq.x, qq.y) - (y0 - k * i * 10.0)) * 0.7)
		if dev > 18.0:
			rej["dev"] = rej.get("dev", 0) + 1
			continue
		cands.append([dev, p, d, ln, w, y0, k])
	cands.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	# сколько горок: площадь Царства / (3 чанка)
	var area := 0.0
	for zz in range(int(r.position.y), int(r.end.y), 50):
		for xx in range(-1900, 1900, 50):
			if in_kingdom(xx, zz):
				area += 2500.0
	var want := maxi(1, ceili(area / (62500.0 * SLIDE_CHUNKS) - 0.02))
	# горки по всей ширине: сначала с большим расстоянием между серединами, потом меньшим
	var spacing := 0.6 * sqrt(area / want)
	while slides.size() < want and spacing > 8.0:
		for c in cands:
			if slides.size() >= want:
				break
			var p: Vector2 = c[1]
			var d: Vector2 = c[2]
			var mid: Vector2 = p + d * (c[3] * 0.5)
			var close := false
			for S in slides:
				if mid.distance_to(S.p0 + S.d * (S.len * 0.5)) < spacing:
					close = true
					break
				for f in 11:
					var q: Vector2 = p + d * (c[3] * f / 10.0)
					for g in 11:
						if q.distance_squared_to(S.p0 + S.d * (S.len * g / 10.0)) < 48.0 * 48.0:
							close = true
			if close:
				continue
			var ln: float = c[3]
			var k: float = c[6]
			var y0: float = c[5]
			slides.append({
				"top": Vector3(p.x, y0, p.y), "bottom": Vector3(p.x + d.x * ln, y0 - k * ln, p.y + d.y * ln),
				"w": c[4], "dir": Vector3(d.x, -k, d.y).normalized(),
				"hw": c[4] * 0.5, "p0": p, "d": d, "len": ln, "y0": y0, "k": k,
				"box": Rect2(p, Vector2.ZERO).expand(p + d * ln).grow(c[4] * 0.5 + 64.0 + SLIDE_RUN)})
		spacing *= 0.8
	print("ЛЕДЯНЫЕ СКЛОНЫ: ", slides.size(), " из ", cands.size(), " подходящих (зерно ", world_seed, ") ", rej)

func _slide_sl(S: Dictionary, x: float, z: float) -> Vector2:
	var q: Vector2 = Vector2(x, z) - S.p0
	return Vector2(q.dot(S.d), q.dot(Vector2(-S.d.y, S.d.x)))

## Лёд ли здесь (0..1): полоса и чуть шире.
func slide_k(x: float, z: float) -> float:
	for S in slides:
		if not S.box.has_point(Vector2(x, z)):
			continue
		var q: Vector2 = _slide_sl(S, x, z)
		var a := absf(q.y)
		if a > S.hw + 6.0:
			continue
		var k := (1.0 - smoothstep(S.hw + 2.0, S.hw + 6.0, a)) * smoothstep(-8.0, 0.0, q.x) * smoothstep(S.len + 8.0, S.len, q.x)
		if k > 0.0:
			return k
	return 0.0

## Только для вида: широкая размытая маска льда горки (без чёткого края; шейдер земли дальше рвёт её шумом).
func slide_vis(x: float, z: float) -> float:
	for S in slides:
		if not S.box.has_point(Vector2(x, z)):
			continue
		var q: Vector2 = _slide_sl(S, x, z)
		var a := absf(q.y)
		if a > S.hw + 28.0:
			continue
		var k := (1.0 - smoothstep(S.hw - 2.0, S.hw + 28.0, a)) * smoothstep(-SLIDE_RUN, 6.0, q.x) * smoothstep(S.len + SLIDE_RUN, S.len - 6.0, q.x)
		if k > 0.0:
			return k
	return 0.0

func near_slide(x: float, z: float, margin: float) -> bool:
	for S in slides:
		if not S.box.has_point(Vector2(x, z)):
			continue
		var q: Vector2 = _slide_sl(S, x, z)
		if q.x > -margin and q.x < S.len + margin and absf(q.y) < S.hw + margin + 6.0:
			return true
	return false

func _carve_slides(h: PackedFloat32Array, o: Vector2, M: int) -> void:
	for S in slides:
		var tb := Rect2(o - Vector2(8, 8), Vector2(TILE_M + 16.0, TILE_M + 16.0))
		if not S.box.intersects(tb):
			continue
		for j in M:
			for i in M:
				var q: Vector2 = _slide_sl(S, o.x + (i - 3) * STEP, o.y + (j - 3) * STEP)
				if q.x < -SLIDE_RUN or q.x > S.len + SLIDE_RUN:
					continue
				var a := absf(q.y)
				if a > S.hw + 64.0:
					continue
				var ty: float = S.y0 - S.k * q.x + slide_rim(a / S.hw)
				var kk := j * M + i
				var b := 28.0      # постоянная ширина плавного перехода: без ступеньки-угла на обочине
				if a > S.hw + b:
					continue
				var w := (1.0 - smoothstep(S.hw, S.hw + b, a)) * smoothstep(-SLIDE_RUN, 0.0, q.x) * smoothstep(S.len + SLIDE_RUN, S.len, q.x)
				h[kk] = lerpf(h[kk], ty, w)
