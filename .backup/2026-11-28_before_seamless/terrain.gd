extends Node3D
## Большая гора: меш с цветами по высоте/крутизне, коллизия и расстановка природы.

const SIZE := 4000.0          # метров по стороне
const RES := 2001             # вершин по стороне (шаг 2 м, чтобы были видны уступы)
const STEP := SIZE / (RES - 1)
const HALF := SIZE * 0.5
var SPAWN := Vector2(0.0, 1680.0)
# край карты: за стенкой поле и дальняя деревня
var WALL_SOUTH := 1820.0      # невидимая стенка за деревней (140 м от старта)
const WALL_SIDE := 1975.0     # стенки по остальным краям
var FIELD_START := 1770.0     # отсюда земля плавно переходит в поле
var VILLAGE := Vector2(30.0, 2000.0)  # дальняя деревня в поле
var SUMMIT := Vector2(0.0, 0.0)       # вершина главной горы (на последней карте — избушка с Зорькой)
var SUMMIT_H := 1000.0

# ---------- локации ----------
## 0 — «Подножие»: деревня, лес, наверху кольцо скал с проходами;
## 1 — «Ледник»: всё в снегу, на вершине избушка с Зорькой.
var level := 0
var alt0 := 0.0               # на сколько метров вся карта выше деревни первой локации
## Кольцо отвесных скал вокруг верхушки горы на первой карте: насквозь не пройти,
## не перелезть (ледорубы не цепляются), дальше ведут только проходы под каменными сводами.
var ring_on := false
const RING_R := 330.0
const RING_UP := 24.0         # насколько скала поднимается над склоном (в среднем)
const RING_MOAT := 12.0       # насколько перед скалой проседает земля (ложбина у подножия)
const TUNNEL_HW := 3.6        # полуширина прохода
const TUNNEL_IN := 36.0       # глубина прохода от входа
const TUNNEL_H := 8.5         # высота свода над полом
var tunnels := []             # [угол, вход (Vector3, на полу), направление внутрь (Vector3), высота скалы над входом, выход?]
var n_ring := FastNoiseLite.new()
# на второй карте: скала за лагерем, в ней проход, через который пришли
var exit_on := false
const EXIT_Z := 1752.0
const OUTER := 7000.0         # насколько далеко тянется земля за картой
const OUTER_STEP := 20.0
const OUTER_RES := int(OUTER * 2.0 / OUTER_STEP) + 1
var outer_heights := PackedFloat32Array()

var heights := PackedFloat32Array()
var n_base := FastNoiseLite.new()
var n_ridge := FastNoiseLite.new()
var n_col := FastNoiseLite.new()
# вершины: x, z, высота, ширина
var peaks := [
	Vector4(0, 0, 880, 684),
	Vector4(-920, -440, 450, 450),
	Vector4(780, -720, 520, 414),
	Vector4(1040, 600, 310, 396),
	Vector4(-660, 760, 250, 342),
	Vector4(-560, 1600, 165, 280),     # вершина 6: сразу слева от деревни, главную не закрывает
	Vector4(1400, -1400, 290, 468),
]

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

## Выбрать локацию до build(): своя форма гор, высота, старт и края.
func configure(lv: int) -> void:
	level = lv
	if lv == 0:
		ring_on = true
		# проходы: один прямо над деревней (юг), остальные примерно через каждые 90°
		for k in 4:
			tunnels.append([PI * 0.5 + k * PI * 0.5 + (0.12 if k % 2 == 1 else 0.0)])
	elif lv == 1:
		alt0 = 690.0
		exit_on = true
		n_base.seed = 21
		n_ridge.seed = 33
		n_col.seed = 8
		WALL_SOUTH = EXIT_Z + 4.0
		FIELD_START = 1.0e9
		VILLAGE = Vector2(0, 1.0e9)
		SUMMIT_H = alt0 + 900.0
		tunnels.append([-PI * 0.5])
		peaks = [
			Vector4(0, 0, 820, 760),
			Vector4(-980, -520, 420, 470),
			Vector4(860, -760, 500, 430),
			Vector4(1120, 640, 300, 400),
			Vector4(-860, 640, 280, 380),
			Vector4(1380, -1420, 320, 470),
			Vector4(-1450, -1350, 360, 420),
		]

## Расстояние от точки до края кольца скал: < 0 — внутри (на скале), > 0 — снаружи.
func ring_s(x: float, z: float) -> float:
	var a := atan2(z, x)
	var r := RING_R + n_ring.get_noise_2d(cos(a) * 2.2, sin(a) * 2.2) * 38.0 \
		+ n_ring.get_noise_2d(cos(a) * 9.0 + 20.0, sin(a) * 9.0) * 12.0 \
		+ n_ring.get_noise_2d(cos(a) * 30.0 + 50.0, sin(a) * 30.0) * 4.0
	return Vector2(x, z).length() - r

## Ледорубы сюда не втыкаются: гладкие отвесные скалы кольца и скала за лагерем.
func no_grip(p: Vector3) -> bool:
	if ring_on:
		var s := ring_s(p.x, p.z)
		return s > -80.0 and s < 9.0
	if exit_on:
		return p.z > EXIT_Z - 9.0
	return false

## Точка в проходе или у самого входа (margin — запас вокруг).
func in_tunnel(x: float, z: float, margin := 0.0) -> bool:
	for t in tunnels:
		if t.size() < 3:
			continue
		var d: Vector3 = Vector3(x - t[1].x, 0, z - t[1].z)
		var along: float = d.dot(t[2])
		var side: float = absf(d.dot(Vector3(-t[2].z, 0, t[2].x)))
		if along > -16.0 - margin and along < TUNNEL_IN + 4.0 + margin and side < TUNNEL_HW + 3.0 + margin:
			return true
	return false

## Насколько глубоко точка в проходе: 0 — у входа и снаружи, 1 — в самом конце. -1 — не в проходе.
func tunnel_depth(p: Vector3) -> Array:
	for i in tunnels.size():
		var t: Array = tunnels[i]
		if t.size() < 3:
			continue
		var d: Vector3 = Vector3(p.x - t[1].x, 0, p.z - t[1].z)
		var along: float = d.dot(t[2])
		var side: float = absf(d.dot(Vector3(-t[2].z, 0, t[2].x)))
		if along > 0.0 and along < TUNNEL_IN + 2.0 and side < TUNNEL_HW + 1.0 and p.y < t[1].y + TUNNEL_H:
			return [i, clampf(along / (TUNNEL_IN - 6.0), 0.0, 1.0)]
	return [-1, 0.0]

## Прорезает проходы в скале: ровный пол, отвесные стенки, тупик в конце.
func _carve_tunnels() -> void:
	for t in tunnels:
		var a: float = t[0]
		var u := Vector3(cos(a), 0, sin(a))          # наружу
		var m: Vector3
		if ring_on:
			var p := u * RING_R
			var r0 := RING_R - ring_s(p.x, p.z)
			m = u * (r0 + 12.0)   # у самого подножия, ниже края скалы
		else:
			m = Vector3(0, 0, EXIT_Z - 7.0)
		var inward := -u
		var floor_h := height_at(m.x, m.z)
		var probe := m + inward * 22.0
		var top := height_at(probe.x, probe.z)
		var side_v := Vector3(-inward.z, 0, inward.x)
		var r := TUNNEL_IN + 70.0
		var i0 := clampi(int((m.x - r + HALF) / STEP), 1, RES - 2)
		var i1 := clampi(int((m.x + r + HALF) / STEP), 1, RES - 2)
		var j0 := clampi(int((m.z - r + HALF) / STEP), 1, RES - 2)
		var j1 := clampi(int((m.z + r + HALF) / STEP), 1, RES - 2)
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				var q := Vector3(-HALF + i * STEP - m.x, 0, -HALF + j * STEP - m.z)
				var along := q.dot(inward)
				var side := absf(q.dot(side_v))
				var idx := j * RES + i
				var h := heights[idx]
				if along < 0.0 and along > -64.0:
					# тропа к входу: ровный подъём не круче 29°, края плавно сливаются со склоном
					var ramp := floor_h + minf(0.0, along + 4.0) * 0.55
					var k := smoothstep(-64.0, -44.0, along) * smoothstep(TUNNEL_HW + 8.0, TUNNEL_HW + 2.5, side)
					if absf(h - ramp) > 0.01:
						heights[idx] = lerpf(h, ramp, k)
				elif along >= 0.0 and along < TUNNEL_IN + 2.0:
					# сам проход: стенки почти отвесные, в конце тупик
					var hw := TUNNEL_HW + sin(along * 0.37) * 0.5
					var k := smoothstep(hw + 1.4, hw - 0.3, side) * smoothstep(TUNNEL_IN + 2.0, TUNNEL_IN - 1.0, along)
					var target := floor_h + along * 0.05
					if target < h:
						heights[idx] = lerpf(h, target, k)
		t.resize(1)
		t.append_array([Vector3(m.x, floor_h, m.z), inward, top, not ring_on])

func raw_height(x: float, z: float) -> float:
	var h := 0.0
	var mount := 0.0
	for p in peaks:
		var d := Vector2(x - p.x, z - p.y).length()
		var k: float = exp(-pow(d / p.w, 1.7))
		h += p.z * k
		mount = max(mount, k)
	h += n_base.get_noise_2d(x, z) * 34.0
	h += (n_ridge.get_noise_2d(x, z) * 0.5 + 0.5) * 120.0 * mount
	# ровная площадка на вершине под избушку
	var dsum := Vector2(x, z).distance_to(SUMMIT)
	if dsum < 48.0:
		h = lerpf(h, SUMMIT_H - alt0, smoothstep(48.0, 24.0, dsum))
	# кольцо скал: внутри земля поднята, у подножия ложбина — между ними отвесная стена
	if ring_on:
		var s := ring_s(x, z)
		if s > -260.0 and s < 170.0:
			# высота и крутизна меняются по кругу: где пониже и положе, где выше и отвеснее,
			# поверху — зубцы. Но всегда круче, чем герой может зайти (42°), и ледорубы не держатся
			var a := atan2(z, x)
			var n1 := n_ring.get_noise_2d(cos(a) * 4.0 + 90.0, sin(a) * 4.0) * 0.5 + 0.5
			var n2 := n_ring.get_noise_2d(cos(a) * 16.0 - 70.0, sin(a) * 16.0) * 0.5 + 0.5
			var w := 3.0 + n1 * 5.0
			var inside := smoothstep(w, -w, s)
			var up := RING_UP * (0.75 + n1 * 0.6) + n2 * 9.0
			h += up * inside * smoothstep(-250.0, -40.0, s)
			h -= RING_MOAT * (1.0 - inside) * (1.0 - smoothstep(14.0, 120.0, s))
	# ровная долина с деревней
	var ds := Vector2(x, z).distance_to(SPAWN)
	if ds < 90.0:
		var t := smoothstep(90.0, 30.0, ds)
		h = lerp(h, 8.0, t)
	# за деревней гора переходит в широкое поле
	var f := smoothstep(FIELD_START, FIELD_START + 110.0, z)
	if f > 0.0:
		var field := 6.0 + n_base.get_noise_2d(x * 0.6, z * 0.6) * 7.0
		h = lerpf(h, field, f)
	# вторая карта: за лагерем высокая скала, в ней проход, через который пришли
	if exit_on and z > EXIT_Z - 4.0:
		# крутая скала метров 35–50 с зубцами, а за ней склон плавно уходит вверх
		var w := 3.0 + (n_ring.get_noise_2d(x * 0.02, 7.0) * 0.5 + 0.5) * 4.0
		var c := smoothstep(EXIT_Z - w, EXIT_Z + w, z)
		h += c * (38.0 + n_ring.get_noise_2d(x * 0.05, 3.0) * 8.0 + n_ring.get_noise_2d(x * 0.3, 9.0) * 4.0)
		h += smoothstep(EXIT_Z + 10.0, EXIT_Z + 320.0, z) * 160.0
	# далеко за краем карты — горы на горизонте
	var dist := Vector2(x, z).length()
	if dist > 4000.0:
		var far := (n_ridge.get_noise_2d(x * 0.25, z * 0.25) * 0.5 + 0.5) * 0.7 + (n_base.get_noise_2d(x * 0.4, z * 0.4) * 0.5 + 0.5) * 0.5
		h += smoothstep(4200.0, 6200.0, dist) * far * 900.0
	return max(h, 0.0) + alt0

## Высота земли в любой точке, в том числе за краем карты.
func ground_at(x: float, z: float) -> float:
	if absf(x) <= HALF and absf(z) <= HALF:
		return height_at(x, z)
	var fx := clampf((x + OUTER) / OUTER_STEP, 0.0, OUTER_RES - 1.001)
	var fz := clampf((z + OUTER) / OUTER_STEP, 0.0, OUTER_RES - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var u := fx - ix
	var v := fz - iz
	var a := outer_heights[iz * OUTER_RES + ix]
	var b := outer_heights[iz * OUTER_RES + ix + 1]
	var c := outer_heights[(iz + 1) * OUTER_RES + ix]
	var d := outer_heights[(iz + 1) * OUTER_RES + ix + 1]
	return lerpf(lerpf(a, b, u), lerpf(c, d, u), v)

func height_at(x: float, z: float) -> float:
	var fx := clampf((x + HALF) / STEP, 0.0, RES - 1.001)
	var fz := clampf((z + HALF) / STEP, 0.0, RES - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var u := fx - ix
	var v := fz - iz
	var a := heights[iz * RES + ix]
	var b := heights[iz * RES + ix + 1]
	var c := heights[(iz + 1) * RES + ix]
	var d := heights[(iz + 1) * RES + ix + 1]
	return lerpf(lerpf(a, b, u), lerpf(c, d, u), v)

func normal_at(x: float, z: float) -> Vector3:
	var e := STEP
	return Vector3(height_at(x - e, z) - height_at(x + e, z), 2.0 * e, height_at(x, z - e) - height_at(x, z + e)).normalized()

func build() -> void:
	heights.resize(RES * RES)
	for iz in RES:
		for ix in RES:
			heights[iz * RES + ix] = raw_height(-HALF + ix * STEP, -HALF + iz * STEP)
	_terraces()
	_crevasses()
	_carve_tunnels()
	_build_mesh()
	_build_outer_mesh()
	_build_collision()
	_scatter_all()

# ---------- уступы на крутых склонах ----------
const TERRACE_H := 8.0        # высота одной ступени (подъём между полками)
const TERRACE_FLAT := 0.66    # какая часть ступени — ровная полка
var n_terr := FastNoiseLite.new()

## Там, где склон слишком крутой, режет гору на полки: ровные места, где можно стоять
## и отдохнуть, а между ними короткие крутые стенки (их проходят ледорубами).
## Полки идут вдоль склона, как тропинки, и плавно виляют.
func _terraces() -> void:
	n_terr.seed = 91
	n_terr.frequency = 0.012
	var src := heights.duplicate()
	var lo := tan(deg_to_rad(31.0))
	var hi := tan(deg_to_rad(44.0))
	for iz in range(1, RES - 1):
		for ix in range(1, RES - 1):
			var i := iz * RES + ix
			var h: float = src[i]
			if h < 25.0:
				continue
			var gx: float = (src[i + 1] - src[i - 1]) / (2.0 * STEP)
			var gz: float = (src[i + RES] - src[i - RES]) / (2.0 * STEP)
			var g := sqrt(gx * gx + gz * gz)
			var m := smoothstep(lo, hi, g)
			if m <= 0.0:
				continue
			var x := -HALF + ix * STEP
			var z := -HALF + iz * STEP
			# отвесные скалы кольца и выхода — без полок, иначе по ним можно залезть
			if ring_on and absf(ring_s(x, z)) < 20.0:
				continue
			if exit_on and z > EXIT_Z - 16.0:
				continue
			var nn := n_terr.get_noise_2d(x, z)
			# сдвиг фазы — полки не идут ровными кольцами
			var ph := nn * TERRACE_H * 1.2
			var tt := (h + ph) / TERRACE_H
			var fl := floorf(tt)
			var fr := tt - fl
			var shaped := (fl + smoothstep(TERRACE_FLAT, 1.0, fr)) * TERRACE_H - ph
			heights[i] = lerpf(h, shaped, m * (0.8 + 0.2 * nn))
	# сглаживаем ступени, чтобы края полок не были зубчатыми
	var delta := PackedFloat32Array()
	delta.resize(RES * RES)
	for i in RES * RES:
		delta[i] = heights[i] - src[i]
	for pass_i in 1:
		var d2 := delta.duplicate()
		for iz in range(1, RES - 1):
			for ix in range(1, RES - 1):
				var i := iz * RES + ix
				if delta[i] == 0.0 and delta[i + 1] == 0.0 and delta[i - 1] == 0.0 and delta[i + RES] == 0.0 and delta[i - RES] == 0.0:
					continue
				d2[i] = (delta[i] * 4.0 + delta[i + 1] + delta[i - 1] + delta[i + RES] + delta[i - RES]) / 8.0
		delta = d2
	for i in RES * RES:
		heights[i] = src[i] + delta[i]

# ---------- трещины во льду ----------
## Высоко в снегах склон прорезан узкими глубокими трещинами поперёк склона.
## Стенки отвесные — выбраться можно только ледорубами. Часть трещин прикрыта
## снежными мостиками (их строит hazards.gd по списку crevasses).
const CREV_COUNT := 34
const CREV_DEPTH := 8.0
var crevasses := []            # [центр, направление вдоль, длина, полуширина, мостик?, наклон склона до трещины]
var crev_mask := PackedByteArray()
var heights_pre := PackedFloat32Array()   # земля до трещин — по ней лепятся снежные мостики
var ground_mat: ShaderMaterial

## Высота земли до того, как прорезали трещины.
func pre_height_at(x: float, z: float) -> float:
	var fx := clampf((x + HALF) / STEP, 0.0, RES - 1.001)
	var fz := clampf((z + HALF) / STEP, 0.0, RES - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var u := fx - ix
	var v := fz - iz
	var a := heights_pre[iz * RES + ix]
	var b := heights_pre[iz * RES + ix + 1]
	var c := heights_pre[(iz + 1) * RES + ix]
	var d := heights_pre[(iz + 1) * RES + ix + 1]
	return lerpf(lerpf(a, b, u), lerpf(c, d, u), v)

func _crevasses() -> void:
	crev_mask.resize(RES * RES)
	heights_pre = heights.duplicate()
	var rng := RandomNumberGenerator.new()
	rng.seed = 2468
	var tries := 0
	while crevasses.size() < CREV_COUNT and tries < 4000:
		tries += 1
		var p := Vector2(rng.randf_range(-1300, 1300), rng.randf_range(-1300, 1300))
		var h := height_at(p.x, p.y)
		var n := normal_at(p.x, p.y)
		# снежная зона, склон не слишком крутой (на отвесных скалах трещин нет), не у избушки
		if h < 430.0 or h > SUMMIT_H - 40.0 or n.y < 0.8 or n.y > 0.97 or p.distance_to(SUMMIT) < 90.0:
			continue
		# не у скал с проходами и не у лагеря
		if ring_on and ring_s(p.x, p.y) > -90.0 and ring_s(p.x, p.y) < 60.0:
			continue
		if exit_on and (p.y > EXIT_Z - 120.0 or p.distance_to(SPAWN) < 150.0):
			continue
		var far_enough := true
		for c in crevasses:
			if Vector2(c[0].x, c[0].z).distance_to(p) < 60.0:
				far_enough = false
		if not far_enough:
			continue
		# вдоль склона по горизонтали — поперёк направления вниз
		var down := Vector2(n.x, n.z).normalized()
		var along := Vector2(-down.y, down.x)
		var length := rng.randf_range(18.0, 42.0)
		var half_w := rng.randf_range(1.3, 2.0)
		var bridged := rng.randf() < 0.45
		_carve(p, along, length, half_w)
		crevasses.append([Vector3(p.x, h, p.y), Vector3(along.x, 0, along.y), length, half_w, bridged, n])

func _carve(c: Vector2, along: Vector2, length: float, hw: float) -> void:
	var perp := Vector2(-along.y, along.x)
	var r := length * 0.5 + hw + 4.0
	var i0 := clampi(int((c.x - r + HALF) / STEP), 1, RES - 2)
	var i1 := clampi(int((c.x + r + HALF) / STEP), 1, RES - 2)
	var j0 := clampi(int((c.y - r + HALF) / STEP), 1, RES - 2)
	var j1 := clampi(int((c.y + r + HALF) / STEP), 1, RES - 2)
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var p := Vector2(-HALF + i * STEP, -HALF + j * STEP) - c
			var t := p.dot(along)
			if absf(t) > length * 0.5:
				continue
			var taper := 1.0 - pow(absf(t) / (length * 0.5), 4.0)
			# трещина чуть виляет
			var s := p.dot(perp) - sin(t * 0.11) * 1.8
			var w := hw * taper + 0.4
			var k := smoothstep(w + 1.2, w - 0.6, absf(s)) * taper
			if k <= 0.0:
				continue
			var idx := j * RES + i
			heights[idx] -= CREV_DEPTH * k
			crev_mask[idx] = maxi(crev_mask[idx], int(k * 255.0))

func _ground_color(x: float, z: float, h: float, ny: float) -> Color:
	var nv := n_col.get_noise_2d(x, z) * 0.5 + 0.5
	var grass := Color(0.33, 0.58, 0.24).lerp(Color(0.47, 0.66, 0.28), nv)
	var alpine := Color(0.56, 0.58, 0.36).lerp(Color(0.62, 0.6, 0.42), nv)
	var rock := Color(0.44, 0.41, 0.39).lerp(Color(0.52, 0.49, 0.45), nv)
	var snow := Color(0.92, 0.95, 1.0)
	var c := grass.lerp(alpine, smoothstep(130.0, 290.0, h))
	c = c.lerp(rock, smoothstep(0.86, 0.66, ny))
	var snow_line := 390.0 + (nv - 0.5) * 110.0
	var st := smoothstep(snow_line - 25.0, snow_line + 25.0, h) * (1.0 - smoothstep(0.75, 0.5, ny) * 0.7)
	# на отвесных скалах снег не держится — голый камень
	st *= smoothstep(0.22, 0.42, ny)
	c = c.lerp(snow, st)
	if Vector2(x, z).distance_to(SPAWN + Vector2(0, 10)) < 14.0:
		c = c.lerp(Color(0.62, 0.5, 0.34), 0.7 if level == 0 else 0.3)   # на «Леднике» — притоптанный снег
	# поле: лоскутное одеяло из пшеницы, луга и пашни
	var farm := smoothstep(FIELD_START + 60.0, FIELD_START + 140.0, z) * (1.0 - smoothstep(3300.0, 4000.0, Vector2(x, z).length()))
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
	return c

## Земля за краем карты до самого горизонта (крупная сетка, без столкновений).
func _build_outer_mesh() -> void:
	var R := OUTER_RES
	outer_heights.resize(R * R)
	for iz in R:
		for ix in R:
			var x := -OUTER + ix * OUTER_STEP
			var z := -OUTER + iz * OUTER_STEP
			# на краю и внутри карты берём точную высоту, чтобы не было щели
			if absf(x) <= HALF and absf(z) <= HALF:
				outer_heights[iz * R + ix] = height_at(x, z)
			else:
				outer_heights[iz * R + ix] = raw_height(x, z)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	verts.resize(R * R)
	norms.resize(R * R)
	cols.resize(R * R)
	for iz in R:
		for ix in R:
			var i := iz * R + ix
			var x := -OUTER + ix * OUTER_STEP
			var z := -OUTER + iz * OUTER_STEP
			var h := outer_heights[i]
			var hl := outer_heights[iz * R + maxi(ix - 1, 0)]
			var hr := outer_heights[iz * R + mini(ix + 1, R - 1)]
			var hd := outer_heights[maxi(iz - 1, 0) * R + ix]
			var hu := outer_heights[mini(iz + 1, R - 1) * R + ix]
			var n := Vector3(hl - hr, 2.0 * OUTER_STEP, hd - hu).normalized()
			verts[i] = Vector3(x, h, z)
			norms[i] = n
			cols[i] = _ground_color(x, z, h, n.y)
	var idx := PackedInt32Array()
	for iz in R - 1:
		for ix in R - 1:
			var x0 := -OUTER + ix * OUTER_STEP
			var z0 := -OUTER + iz * OUTER_STEP
			# внутри карты рисует основная земля
			if x0 >= -HALF and x0 + OUTER_STEP <= HALF and z0 >= -HALF and z0 + OUTER_STEP <= HALF:
				continue
			var a := iz * R + ix
			var b := a + 1
			var c := a + R
			var d := c + 1
			idx.append_array([a, b, c, b, d, c])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://scripts/terrain.gdshader")
	mat.set_shader_parameter("noise_tex", _noise_tex(0.012, 33, false))
	mat.set_shader_parameter("noise_normal", _noise_tex(0.035, 77, true))
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

## Земля режется на квадраты по 200 м. Вблизи (до ~700 м) — подробная сетка с шагом 2 м,
## дальше — упрощённая с шагом 8 м и «юбкой» по краю, чтобы не было щелей.
const CHUNK := 100            # клеток в квадрате
const LOD_DIST := 700.0
const LOD_STEP := 4           # дальний квадрат: каждая 4-я вершина

func _build_mesh() -> void:
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	norms.resize(RES * RES)
	cols.resize(RES * RES)
	for iz in RES:
		for ix in RES:
			var i := iz * RES + ix
			var x := -HALF + ix * STEP
			var z := -HALF + iz * STEP
			var hl := heights[iz * RES + maxi(ix - 1, 0)]
			var hr := heights[iz * RES + mini(ix + 1, RES - 1)]
			var hd := heights[maxi(iz - 1, 0) * RES + ix]
			var hu := heights[mini(iz + 1, RES - 1) * RES + ix]
			var n := Vector3(hl - hr, 2.0 * STEP, hd - hu).normalized()
			norms[i] = n
			cols[i] = _ground_color(x, z, heights[i], n.y)
			if crev_mask.size() > 0 and crev_mask[i] > 0:
				# стенки трещины — голубой лёд, в глубине темнее
				var k := crev_mask[i] / 255.0
				cols[i] = cols[i].lerp(Color(0.66, 0.82, 0.92).lerp(Color(0.24, 0.38, 0.52), k), minf(1.0, k * 1.4))
	var mat := ShaderMaterial.new()
	mat.shader = load("res://scripts/terrain.gdshader")
	mat.set_shader_parameter("noise_tex", _noise_tex(0.012, 33, false))
	mat.set_shader_parameter("noise_normal", _noise_tex(0.035, 77, true))
	ground_mat = mat
	var nch := (RES - 1) / CHUNK
	for cz in nch:
		for cx in nch:
			for lod in [1, LOD_STEP]:
				# квадрат стоит в своём центре: дальность видимости считается от него
				var center := Vector3(-HALF + (cx + 0.5) * CHUNK * STEP, 0, -HALF + (cz + 0.5) * CHUNK * STEP)
				var mesh := _chunk_mesh(cx * CHUNK, cz * CHUNK, lod, norms, cols, center)
				mesh.surface_set_material(0, mat)
				var mi := MeshInstance3D.new()
				mi.mesh = mesh
				mi.position = center
				if lod == 1:
					mi.visibility_range_end = LOD_DIST
					mi.visibility_range_end_margin = 20.0
				else:
					mi.visibility_range_begin = LOD_DIST
					mi.visibility_range_begin_margin = 20.0
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(mi)

func _chunk_mesh(x0: int, z0: int, lod: int, norms: PackedVector3Array, cols: PackedColorArray, center: Vector3) -> ArrayMesh:
	var n := CHUNK / lod + 1
	var verts := PackedVector3Array()
	var nn := PackedVector3Array()
	var cc := PackedColorArray()
	var idx := PackedInt32Array()
	for j in n:
		for i in n:
			var gi := (z0 + j * lod) * RES + x0 + i * lod
			verts.append(Vector3(-HALF + (x0 + i * lod) * STEP, heights[gi], -HALF + (z0 + j * lod) * STEP) - center)
			nn.append(norms[gi])
			cc.append(cols[gi])
	for j in n - 1:
		for i in n - 1:
			var a := j * n + i
			var b := a + 1
			var c := a + n
			var d := c + 1
			idx.append_array([a, b, c, b, d, c])
	if lod > 1:
		# юбка: край квадрата опущен вниз, закрывает щели со стыком подробных квадратов
		var ring := []
		for i in n: ring.append(i)
		for j in range(1, n): ring.append(j * n + n - 1)
		for i in range(n - 2, -1, -1): ring.append((n - 1) * n + i)
		for j in range(n - 2, 0, -1): ring.append(j * n)
		ring.append(0)
		var base := verts.size()
		for k in ring.size():
			var v := verts[ring[k]]
			verts.append(v - Vector3(0, 12.0, 0))
			nn.append(nn[ring[k]])
			cc.append(cc[ring[k]])
		for k in ring.size() - 1:
			var a: int = ring[k]
			var b: int = ring[k + 1]
			var a2 := base + k
			var b2 := base + k + 1
			idx.append_array([a, a2, b, b, a2, b2, a, b, a2, b, b2, a2])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = nn
	arr[Mesh.ARRAY_COLOR] = cc
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh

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

func _build_collision() -> void:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := HeightMapShape3D.new()
	shape.map_width = RES
	shape.map_depth = RES
	shape.map_data = heights
	cs.shape = shape
	cs.scale = Vector3(STEP, 1.0, STEP)
	body.add_child(cs)
	add_child(body)

# ---------- природа ----------
func _collect(n: Node, xf: Transform3D, out: Array) -> void:
	var t := xf
	if n is Node3D:
		t = xf * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh:
		out.append([(n as MeshInstance3D).mesh, t])
	for c in n.get_children():
		_collect(c, t, out)

func scatter(path: String, count: int, rng: RandomNumberGenerator, ok: Callable, smin: float, smax: float, vis_end := 0.0, area := 950.0, center := Vector2.ZERO, collide := Vector2.ZERO, shadows := true, cell := CELL, hull := false) -> Array[Transform3D]:
	var ps: PackedScene = load(path)
	if ps == null:
		push_warning("Нет модели: " + path)
		return []
	var inst := ps.instantiate()
	var parts := []
	_collect(inst, Transform3D.IDENTITY, parts)
	inst.free()
	var xforms: Array[Transform3D] = []
	var tries := 0
	while xforms.size() < count and tries < count * 12:
		tries += 1
		var x := center.x + rng.randf_range(-area, area)
		var z := center.y + rng.randf_range(-area, area)
		if absf(x) > HALF - 5 or absf(z) > HALF - 5:
			continue
		if in_tunnel(x, z, 3.0):
			continue
		var h := height_at(x, z)
		var n := normal_at(x, z)
		# условия пишутся от высоты над низом карты — на «Леднике» лес растёт в его нижней части
		if not ok.call(x, z, h - alt0, n):
			continue
		var s := rng.randf_range(smin, smax)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s))
		# на склоне утапливаем глубже, чтобы нижний край не висел в воздухе
		xforms.append(Transform3D(b, Vector3(x, h - 0.15 * s - (1.0 - n.y) * s * 2.2, z)))
	# камни: столкновение по настоящей форме модели (выпуклая оболочка),
	# иначе несимметричный камень с одной стороны «проходится» насквозь
	if hull and xforms.size() > 0:
		var pts := PackedVector3Array()
		for prt in parts:
			var m: Mesh = prt[0]
			var pxf: Transform3D = prt[1]
			for v in m.get_faces():
				pts.append(pxf * v)
		var shape := ConvexPolygonShape3D.new()
		shape.points = pts
		var body := StaticBody3D.new()
		for xf in xforms:
			var cs := CollisionShape3D.new()
			cs.shape = shape
			cs.transform = xf
			body.add_child(cs)
		add_child(body)
	# столкновения: цилиндр на каждое дерево/камень
	elif collide.x > 0.0 and xforms.size() > 0:
		var body := StaticBody3D.new()
		for xf in xforms:
			var sc := xf.basis.get_scale().x
			var cs := CollisionShape3D.new()
			var cyl := CylinderShape3D.new()
			cyl.radius = collide.x * sc
			cyl.height = collide.y * sc
			cs.shape = cyl
			cs.position = xf.origin + Vector3(0, cyl.height * 0.5, 0)
			body.add_child(cs)
		add_child(body)
	# одинаковые модели из разных вызовов копим вместе и строим разом — меньше отрисовок
	var key := "%s|%s|%s|%s" % [path, vis_end, shadows, cell]
	if not _mm_queue.has(key):
		_mm_queue[key] = [parts, [] as Array[Transform3D], vis_end, shadows, cell]
	(_mm_queue[key][1] as Array[Transform3D]).append_array(xforms)
	if not _batching:
		_flush_mm()
	return xforms

const TREE_NEAR := 350.0
const CELL := 64.0
const TREE_CELL := 128.0      # квадрат для деревьев: крупнее — меньше отрисовок
const ROCK_CELL := 192.0
const FAR_CELL := 320.0       # дальние силуэты деревьев

var _mm_queue := {}
var _batching := false

## Построить накопленные модели: по квадратам, чтобы дальние квадраты не рисовались.
func _flush_mm() -> void:
	for key in _mm_queue:
		var q: Array = _mm_queue[key]
		var parts: Array = q[0]
		var xforms: Array[Transform3D] = q[1]
		var vis_end: float = q[2]
		var shadows: bool = q[3]
		var cells := _by_cell(xforms, q[4])
		for ck in cells:
			var cx: Array = cells[ck]
			for p in parts:
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.mesh = p[0]
				mm.instance_count = cx.size()
				for i in cx.size():
					mm.set_instance_transform(i, cx[i] * p[1])
				var mmi := MultiMeshInstance3D.new()
				mmi.multimesh = mm
				if vis_end > 0.0:
					mmi.visibility_range_end = vis_end
					mmi.visibility_range_end_margin = 10.0
				if not shadows:
					mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(mmi)
	_mm_queue.clear()

func _by_cell(xforms: Array[Transform3D], cell := CELL) -> Dictionary:
	var cells := {}
	for xf in xforms:
		var key := Vector2i(floori(xf.origin.x / cell), floori(xf.origin.z / cell))
		if not cells.has(key):
			cells[key] = []
		cells[key].append(xf)
	return cells

func _scatter_all() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	var N := "res://assets/nature/"
	# в поле за деревней лес не растёт, чтобы было видно даль
	var far_from_village := func(x: float, z: float) -> bool: return Vector2(x, z).distance_to(SPAWN) > 28.0 and z < FIELD_START + 10.0 and Vector2(x, z).distance_to(SUMMIT) > 40.0
	var forest := func(x: float, z: float, h: float, n: Vector3) -> bool:
		return h < 270.0 and n.y > 0.86 and far_from_village.call(x, z) and (n_col.get_noise_2d(x * 0.15, z * 0.15) > -0.15)
	var high_forest := func(x: float, z: float, h: float, n: Vector3) -> bool:
		return h > 165.0 and h < 420.0 and n.y > 0.84 and far_from_village.call(x, z)
	var rocks := func(x: float, z: float, h: float, n: Vector3) -> bool:
		return n.y > 0.55 and far_from_village.call(x, z)
	var meadow := func(x: float, z: float, h: float, n: Vector3) -> bool:
		return h < 140.0 and n.y > 0.85 and Vector2(x, z).distance_to(SPAWN) > 6.0
	var pines: Array[Transform3D] = []
	var leafy: Array[Transform3D] = []
	var T := TREE_NEAR
	var TC := TREE_CELL
	_batching = true
	for p in ["Pine", "Pine-699sFuLCN2", "Pine-79gmlLnweB", "Pine-Zt62gceKXZ", "Pine-rfnxJv0Rqa"]:
		pines.append_array(scatter(N + p + ".glb", 1640, rng, forest, 0.8, 1.5, T, 1950.0, Vector2.ZERO, Vector2(0.4, 6.0), true, TC))
		pines.append_array(scatter(N + p + ".glb", 550, rng, high_forest, 0.6, 1.1, T, 1950.0, Vector2.ZERO, Vector2(0.4, 6.0), true, TC))
	for p in ([] if level > 0 else ["Tree", "Tree-QVOop92WmG", "Tree-aVOxaHRPWe", "Twisted Tree", "Twisted Tree-8oraKn9m0x"]):
		leafy.append_array(scatter(N + p + ".glb", 620, rng, forest, 0.8, 1.3, T, 1950.0, Vector2.ZERO, Vector2(0.45, 6.0), true, TC))
	for p in ["Dead Tree", "Dead Tree-CD4edbPSGm"]:
		scatter(N + p + ".glb", 270, rng, high_forest, 0.8, 1.2, T, 1950.0, Vector2.ZERO, Vector2(0.35, 5.0), true, TC)
	for p in ["Rock Medium", "Rock Medium-JQxF95498B", "Rock Medium-s1OJ3bBzqc"]:
		scatter(N + p + ".glb", 1760, rng, rocks, 1.0, 4.5, 900.0, 1950.0, Vector2.ZERO, Vector2(1.05, 1.6), true, ROCK_CELL, true)
	# мелочь только вокруг деревни и по пути — без теней и с дальностью видимости
	for p in ([] if level > 0 else ["Flower Group", "Flower Single", "Bush", "Bush with Flowers", "Fern", "Plant", "Mushroom", "Pebble Round", "Pebble Square"]):
		scatter(N + p + ".glb", 260, rng, meadow, 0.8, 1.4, 130.0, 260.0, SPAWN + Vector2(0, -120), Vector2.ZERO, false, 32.0)
	_batching = false
	_flush_mm()
	_far_trees(pines, _cone_tree_mesh(Color(0.16, 0.36, 0.24), 0.32, 1.0))
	_far_trees(leafy, _cone_tree_mesh(Color(0.3, 0.45, 0.22), 0.45, 0.75))

## Лёгкий силуэт дерева для дальних планов (несколько десятков треугольников).
func _cone_tree_mesh(col: Color, width: float, tall: float) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 7
	var add_cone := func(y0: float, y1: float, r: float, c: Color) -> void:
		for i in seg:
			var a0 := TAU * i / seg
			var a1 := TAU * (i + 1) / seg
			var p0 := Vector3(cos(a0) * r, y0, sin(a0) * r)
			var p1 := Vector3(cos(a1) * r, y0, sin(a1) * r)
			var top := Vector3(0, y1, 0)
			var n := (p1 - p0).cross(top - p0).normalized()
			st.set_color(c)
			st.set_normal(-n)
			st.add_vertex(p0)
			st.add_vertex(top)
			st.add_vertex(p1)
	add_cone.call(0.0, 2.2 * tall, 0.35, Color(0.35, 0.24, 0.16))
	add_cone.call(1.6 * tall, 6.2 * tall, 6.0 * width, col)
	add_cone.call(4.0 * tall, 8.6 * tall, 4.2 * width, col.lightened(0.08))
	var m := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 1.0
	m.surface_set_material(0, mat)
	return m

func _far_trees(xforms: Array[Transform3D], mesh: Mesh) -> void:
	if xforms.is_empty():
		return
	var cells := _by_cell(xforms, FAR_CELL)
	for key in cells:
		var cx: Array = cells[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = cx.size()
		for i in cx.size():
			mm.set_instance_transform(i, cx[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.visibility_range_begin = TREE_NEAR - 10.0
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)

func spawn_point() -> Vector3:
	return Vector3(SPAWN.x, height_at(SPAWN.x, SPAWN.y), SPAWN.y)
