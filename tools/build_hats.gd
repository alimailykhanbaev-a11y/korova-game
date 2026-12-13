extends SceneTree
## Собирает гладкие модели того, что носят на голове (scripts/hero_hat.gd), в characters/hats/<имя>.res.
## Как тело героя (tools/build_hero_body.gd): форма — функция расстояния (SDF), сетка — surface nets, цвет — в вершинах.
## Запуск: Godot --headless --path . --script res://tools/build_hats.gd [-- имя имя ...]  (без имён — все)
## Координаты — как у узла head: низ головы в нуле, макушка на H, лицо смотрит в −Z.

const Head := preload("res://scripts/hero_head.gd")
const H := Head.H
const D := Head.DEEP
const OUT := "res://characters/hats/%s.res"
const ALL := ["scientist", "beanie", "tophat", "wizard", "crown", "propcap", "quiff", "ushanka", "cowboy", "afro", "mohawk",
		"pinecap", "bear", "ninja", "shaggy", "spiky"]

var f: Callable                # точка -> [расстояние, цвет]
var verts := PackedVector3Array()
var idx := PackedInt32Array()

# ---------- кирпичики ----------
static func smin(a: float, b: float, k: float) -> float:
	if k <= 0.0:
		return minf(a, b)
	var h := clampf(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
	return lerpf(b, a, h) - k * h * (1.0 - h)

static func sd_ell(p: Vector3, c: Vector3, r: Vector3) -> float:
	var q := (p - c) / r
	var k0 := q.length()
	var k1 := (q / r).length()
	if k1 < 1e-6:
		return -minf(r.x, minf(r.y, r.z))
	return k0 * (k0 - 1.0) / k1

## Круглый конус/капсула от a (радиус ra) до b (радиус rb).
static func sd_cap(p: Vector3, a: Vector3, b: Vector3, ra: float, rb: float) -> float:
	var pa := p - a
	var ba := b - a
	var hh := clampf(pa.dot(ba) / ba.dot(ba), 0.0, 1.0)
	return (pa - ba * hh).length() - lerpf(ra, rb, hh)

## Цилиндр вокруг оси Y со скруглёнными краями: радиус r, от y0 до y1, скругление e.
static func sd_rcyl(p: Vector3, r: float, y0: float, y1: float, e: float) -> float:
	var dx := Vector2(p.x, p.z).length() - r + e
	var dy := absf(p.y - (y0 + y1) * 0.5) - (y1 - y0) * 0.5 + e
	return minf(maxf(dx, dy), 0.0) + Vector2(maxf(dx, 0.0), maxf(dy, 0.0)).length() - e

static func sd_torus(p: Vector3, y: float, R: float, r: float) -> float:
	return Vector2(Vector2(p.x, p.z).length() - R, p.y - y).length() - r

static func sd_box(p: Vector3, c: Vector3, b: Vector3, e: float) -> float:
	var q := (p - c).abs() - b + Vector3.ONE * e
	return Vector3(maxf(q.x, 0.0), maxf(q.y, 0.0), maxf(q.z, 0.0)).length() + minf(maxf(q.x, maxf(q.y, q.z)), 0.0) - e

## Расстояние до головы (примерно, по её формуле из hero_head.gd).
static func head_sd(p: Vector3) -> float:
	var R := Head.R
	var SQ := Head.SQ
	var u := maxf(Vector2(p.x, p.z / D).length() / (R * H), 1e-5)
	var v := maxf(absf(2.0 * p.y / H - 1.0), 1e-5)
	var s := pow(u, SQ) + pow(v, SQ)
	var g := pow(s, 1.0 / SQ)
	var c := pow(s, 1.0 / SQ - 1.0)
	var gr := c * Vector2(pow(u, SQ - 1.0) / (R * H), pow(v, SQ - 1.0) * 2.0 / H).length()
	return (g - 1.0) / maxf(gr, 1e-4)

## Ниже линии: спереди на высоте front, сзади back (доли высоты головы). Больше нуля — ниже линии.
static func below(p: Vector3, front: float, back: float) -> float:
	var span := 0.5
	var slope := (back - front) * H / span
	var y0 := (front + back) * 0.5 * H
	return (y0 + slope * p.z - p.y) / sqrt(1.0 + slope * slope)

## Оболочка по форме головы от in_ до out (метры над кожей), выше линии front/back.
static func shell(p: Vector3, in_: float, out: float, front: float, back: float) -> float:
	var hd := head_sd(p)
	return smax(maxf(hd - out, in_ - hd), below(p, front, back), 0.012)

## Плавное пересечение: край скруглён на k.
static func smax(a: float, b: float, k: float) -> float:
	return -smin(-a, -b, k)

## Точка на голове: a — угол от лица (0 — перед, PI — затылок), h — высота 0..1.
static func on_head(a: float, h: float, out := 0.0) -> Vector3:
	var w := Head.half_w(h) * H + out
	return Vector3(sin(a) * w, h * H + out * 0.3, -cos(a) * w * D)

## Объединение: [d, цвет] ближайшей части; k — плавность стыка.
static func U(a: Array, b: Array, k := 0.0) -> Array:
	var d := smin(a[0], b[0], k)
	return [d, a[1] if a[0] < b[0] else b[1]]

static func cut(a: Array, d: float) -> Array:
	return [maxf(a[0], -d), a[1]]

static func noise(p: Vector3, fq: float) -> float:
	return sin(p.x * fq + 1.3) * sin(p.y * fq * 1.17 + 0.4) * sin(p.z * fq * 0.93 + 2.1)

static func lin(c: Color) -> Color:
	return c

# ---------- головные уборы ----------
## Волосы безумного учёного: светлая голубовато-серая копна на затылке и по бокам, лоб открыт;
## большие острые пряди торчат в стороны и назад, несколько — вверх.
func scientist(p: Vector3) -> Array:
	var c := Color(0.74, 0.86, 0.94)
	var d := shell(p, -0.01, 0.032, 0.95, 0.22)
	# [угол от лица, высота, направление x, y, z, длина]
	var tufts := [[1.55, 0.72, 1.0, 0.30, 0.25, 0.21], [-1.55, 0.72, -1.0, 0.30, 0.25, 0.21],
			[1.95, 0.50, 0.95, -0.10, 0.55, 0.19], [-1.95, 0.50, -0.95, -0.10, 0.55, 0.19],
			[2.35, 0.82, 0.65, 0.55, 0.75, 0.19], [-2.35, 0.82, -0.65, 0.55, 0.75, 0.19],
			[2.75, 0.45, 0.35, -0.25, 1.0, 0.16], [-2.75, 0.45, -0.35, -0.25, 1.0, 0.16],
			[PI, 0.68, 0.0, 0.15, 1.0, 0.19],
			[1.05, 0.95, 0.55, 0.85, 0.35, 0.15], [-1.05, 0.95, -0.55, 0.85, 0.35, 0.15],
			[PI, 0.93, 0.0, 0.75, 0.70, 0.17], [0.45, 0.99, 0.20, 0.95, 0.35, 0.12], [-0.45, 0.99, -0.20, 0.95, 0.35, 0.12]]
	for t in tufts:
		var base := on_head(t[0], t[1], 0.012)
		var dir := Vector3(t[2], t[3], t[4]).normalized()
		var len: float = t[5]
		d = smin(d, sd_cap(p, base, base + dir * len, 0.052, 0.003), 0.04)
	var k := clampf(head_sd(p) / 0.12, 0.0, 1.0)
	return [d, c.darkened(0.16 * (1.0 - k))]

## Вязаная шапка: высокий верх в полоску, отворот в рубчик, пушистый помпон.
func beanie(p: Vector3) -> Array:
	var red := Color(0.84, 0.26, 0.27)
	var cream := Color(0.95, 0.90, 0.80)
	var top := shell(p, -0.01, 0.026, 0.78, 0.58)
	top = smin(top, maxf(sd_ell(p, Vector3(0, H - 0.005, 0.015), Vector3(0.215, 0.115, 0.205)), below(p, 0.78, 0.58)), 0.05)
	var ang := atan2(p.x, p.z)
	var knit := 0.0025 * sin(ang * 46.0)
	var band := maxf(shell(p, -0.01, 0.046, 0.71, 0.51), -below(p, 0.80, 0.60))
	var cuff := band + knit
	var pom := sd_ell(p, Vector3(0, H + 0.135, 0.02), Vector3(0.068, 0.062, 0.068)) + 0.007 * noise(p, 140.0)
	var stripe := sin((p.y - H) * 60.0) > 0.55
	var r: Array = [top + knit * 0.6, cream if stripe else red]
	r = U(r, [cuff, cream], 0.006)
	r = U(r, [pom, cream], 0.02)
	return r

## Цилиндр: чуть расширен кверху, поля загнуты по бокам, красная лента.
func tophat(p: Vector3) -> Array:
	var q := p - Vector3(0, H - 0.035, 0.01)
	q = Basis(Vector3(0, 0, 1), 0.08) * q
	q.z /= D
	var dark := Color(0.18, 0.16, 0.22)
	var rr := lerpf(0.135, 0.150, clampf(q.y / 0.26, 0.0, 1.0))
	var crown := sd_rcyl(Vector3(q.x * 0.142 / rr, q.y, q.z * 0.142 / rr), 0.142, 0.0, 0.26, 0.014)
	var bq := q - Vector3(0, 0.055 * pow(absf(q.x) / 0.24, 2.0) - 0.008, 0)
	var brim := sd_rcyl(bq, 0.235, -0.004, 0.012, 0.007)
	var band := sd_rcyl(q, rr + 0.004, 0.018, 0.068, 0.004)
	var r: Array = [smin(crown, brim, 0.015), dark]
	r = U(r, [band, Color(0.76, 0.18, 0.22)], 0.0)
	return r

## Колпак волшебника: широкие волнистые поля, конус с загнутым назад кончиком, золотая лента.
func wizard(p: Vector3) -> Array:
	var q := p - Vector3(0, H - 0.022, 0.02)
	q.z /= D
	var blue := Color(0.22, 0.27, 0.64)
	var ang := atan2(q.x, q.z)
	var rad := Vector2(q.x, q.z).length()
	var bq := q - Vector3(0, -0.035 * pow(clampf(rad / 0.29, 0.0, 1.0), 3.0), 0)
	var brim := sd_rcyl(bq, 0.30 + 0.012 * sin(ang * 5.0), -0.006, 0.012, 0.008)
	# конус: кончик загнут назад и вниз
	var bend := 0.12 * pow(smoothstep(0.12, 0.40, q.y), 2.0)
	var cq := q - Vector3(0, 0, bend)
	var cone := sd_cap(cq, Vector3(0, 0.0, 0), Vector3(0, 0.40, 0), 0.165, 0.012)
	var band := maxf(sd_cap(q, Vector3(0, 0.0, 0), Vector3(0, 0.40, 0), 0.172, 0.019), absf(q.y - 0.045) - 0.022)
	var r: Array = [smin(brim, cone, 0.03), blue]
	r = U(r, [band, Color(0.96, 0.78, 0.28)], 0.004)
	# звёздочки нарисованы на конусе
	for s in [[0.6, 0.15, 0.024], [-0.9, 0.22, 0.020], [2.2, 0.12, 0.022], [-2.4, 0.18, 0.018], [0.0, 0.28, 0.016]]:
		var a: float = s[0]
		var sp := Vector3(sin(a), 0, -cos(a))
		var rc: float = lerpf(0.165, 0.012, s[1] / 0.40)
		var c3 := Vector3(sp.x * rc, s[1], sp.z * rc + 0.12 * pow(smoothstep(0.12, 0.40, s[1]), 2.0))
		var off := q - c3
		var u2 := Vector2(off.dot(Vector3(cos(a), 0, sin(a))), off.y)
		var sa := atan2(u2.y, u2.x)
		var star: float = u2.length() - s[2] * (0.62 + 0.38 * cos(sa * 5.0))
		if star < 0.0 and absf(off.dot(sp)) < 0.03 and r[0] < 0.004:
			r[1] = Color(0.98, 0.84, 0.36)
	return r

## Корона: золотой обруч с зубцами, на зубцах шарики, по ободу камни.
func crown(p: Vector3) -> Array:
	var q := p - Vector3(0, H - 0.035, 0.01)
	q = Basis(Vector3(0, 0, 1), 0.07) * q
	q.z /= D
	var gold := Color(0.97, 0.76, 0.26)
	var ang := atan2(q.x, q.z)
	var tri := absf(fposmod(ang * 6.0 / TAU, 1.0) - 0.5) * 2.0
	var top := 0.075 + 0.07 * (1.0 - tri)
	var ring := maxf(absf(Vector2(q.x, q.z).length() - 0.128) - 0.011, maxf(-q.y, q.y - top)) - 0.002
	var base := sd_torus(q, 0.012, 0.130, 0.016)
	var r: Array = [smin(ring, base, 0.01), gold]
	for i in 6:
		var a := TAU * (float(i) + 0.5) / 6.0
		r = U(r, [(q - Vector3(sin(a) * 0.128, 0.152, cos(a) * 0.128)).length() - 0.019, gold], 0.012)
		var ga := TAU * float(i) / 6.0
		var gem := (q - Vector3(sin(ga) * 0.142, 0.045, cos(ga) * 0.142)).length() - 0.017
		r = U(r, [gem, Color(0.86, 0.14, 0.26) if i % 2 == 0 else Color(0.22, 0.52, 0.90)], 0.004)
	return r

## Кепка с пропеллером: дольки разных цветов, козырёк, пуговка (пропеллер — отдельно, крутится).
func propcap(p: Vector3) -> Array:
	var cols := [Color(0.90, 0.30, 0.27), Color(0.98, 0.80, 0.30), Color(0.27, 0.53, 0.84), Color(0.38, 0.68, 0.36)]
	var cap := shell(p, -0.01, 0.024, 0.84, 0.66)
	cap = smin(cap, maxf(sd_ell(p, Vector3(0, H - 0.01, 0.01), Vector3(0.20, 0.07, 0.185)), below(p, 0.84, 0.66)), 0.04)
	var ang := atan2(p.x, -p.z) + PI
	var seg := int(floor(ang / TAU * 6.0)) % 4
	var seam := absf(fposmod(ang / TAU * 6.0, 1.0) - 0.5) > 0.47
	var r: Array = [cap, (cols[seg] as Color).darkened(0.35) if seam else cols[seg]]
	var front := on_head(0.0, 0.86, 0.02)
	var vq := p - front - Vector3(0, -0.004, -0.06)
	vq.y += 0.010 * pow(vq.x / 0.12, 2.0) + 0.20 * vq.z
	var visor := maxf(sd_ell(vq, Vector3.ZERO, Vector3(0.125, 0.014, 0.10)), vq.z - 0.03)
	r = U(r, [visor, cols[2]], 0.02)
	r = U(r, [(p - Vector3(0, H + 0.045, 0.0)).length() - 0.022, cols[1]], 0.01)
	return r

## Короткая рыжая стрижка и большой чуб-завиток надо лбом.
func quiff(p: Vector3) -> Array:
	var hair := Color(0.86, 0.52, 0.22)
	var d := shell(p, -0.01, 0.016, 0.88, 0.40)
	var pts := [Vector3(0, H - 0.02, -0.02), Vector3(0, H + 0.04, -0.07), Vector3(0, H + 0.09, -0.13),
			Vector3(0, H + 0.13, -0.18), Vector3(0, H + 0.17, -0.19), Vector3(0, H + 0.20, -0.16)]
	var rad := [0.075, 0.066, 0.055, 0.042, 0.028, 0.012]
	var q := Vector3(p.x / 1.45, p.y, p.z)
	for i in pts.size() - 1:
		d = smin(d, sd_cap(q, pts[i], pts[i + 1], rad[i], rad[i + 1]) * 1.2, 0.02)
	var k := clampf(head_sd(p) / 0.12, 0.0, 1.0)
	return [d + 0.002 * sin(p.x * 160.0 + p.z * 40.0), hair.lightened(0.10 * k)]

## Ушанка: тканевый верх, толстый меховой отворот, козырёк поднят, уши свисают по бокам.
func ushanka(p: Vector3) -> Array:
	var cloth := Color(0.38, 0.27, 0.22)
	var fur := Color(0.62, 0.44, 0.28)
	var top := shell(p, -0.01, 0.03, 0.80, 0.56)
	top = smin(top, maxf(sd_ell(p, Vector3(0, H - 0.005, 0.01), Vector3(0.21, 0.09, 0.20)), below(p, 0.80, 0.56)), 0.04)
	var fz := 0.006 * noise(p, 120.0)
	var band := maxf(shell(p, -0.01, 0.055, 0.70, 0.46), -below(p, 0.84, 0.60)) + fz
	var r: Array = [top, cloth]
	r = U(r, [band, fur], 0.008)
	# козырёк: поднятый спереди
	# поднятый козырёк: меховая полоса по лбу шапки
	var hd := head_sd(p)
	var flap := smax(smax(hd - 0.085, 0.025 - hd, 0.015), smax(p.z + 0.07, maxf(0.80 * H - p.y, p.y - 1.02 * H), 0.03), 0.02)
	r = U(r, [flap + fz, fur], 0.02)
	for s: float in [-1.0, 1.0]:
		var e := on_head(1.65 * s, 0.55, 0.04)
		var eq := p - e - Vector3(0, -0.04, 0.0)
		eq = Basis(Vector3(0, 0, 1), -0.25 * s) * eq
		r = U(r, [sd_box(eq, Vector3.ZERO, Vector3(0.022, 0.085, 0.07), 0.022) + fz, fur], 0.03)
	return r

## Ковбойская шляпа: вмятина на тулье, поля сильно загнуты по бокам, тёмная лента.
func cowboy(p: Vector3) -> Array:
	var q := p - Vector3(0, H - 0.03, 0.02)
	q = Basis(Vector3(1, 0, 0), -0.08) * q
	var brown := Color(0.66, 0.44, 0.24)
	var ex := absf(q.x) / 0.31
	var bq := q - Vector3(0, 0.10 * pow(ex, 2.2) - 0.015 * pow(absf(q.z) / 0.26, 2.0), 0)
	var brim := sd_ell(bq, Vector3.ZERO, Vector3(0.31, 0.02, 0.27))
	var cq := q
	var crown := sd_ell(cq, Vector3(0, 0.07, 0), Vector3(0.135, 0.11, 0.155))
	crown = maxf(crown, -q.y)
	# вмятина сверху вдоль и щипки спереди
	crown += 0.035 * exp(-pow(q.x / 0.035, 2.0)) * smoothstep(0.10, 0.17, q.y)
	crown += 0.02 * exp(-pow((absf(q.x) - 0.06) / 0.03, 2.0)) * smoothstep(0.0, -0.12, q.z) * smoothstep(0.08, 0.15, q.y)
	var band := maxf(sd_ell(cq, Vector3(0, 0.07, 0), Vector3(0.140, 0.115, 0.160)), absf(q.y - 0.03) - 0.018)
	var r: Array = [smin(brim, crown, 0.02), brown]
	r = U(r, [band, Color(0.30, 0.20, 0.14)], 0.003)
	return r

## Пышная причёска-облако.
func afro(p: Vector3) -> Array:
	var hair := Color(0.24, 0.16, 0.12)
	var d := shell(p, -0.01, 0.06, 0.86, 0.22)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 40:
		var a := rng.randf_range(-PI, PI)
		var h := rng.randf_range(0.5, 1.0)
		if absf(a) < 0.95 and h < 0.9:
			h = rng.randf_range(0.92, 1.0)
		d = smin(d, (p - on_head(a, h, 0.055)).length() - rng.randf_range(0.065, 0.085), 0.04)
	d += 0.003 * noise(p, 95.0)
	return [d, hair.lightened(0.10 * clampf(head_sd(p) / 0.15, 0.0, 1.0))]

## Ирокез: гребень из прядей ото лба до затылка, по бокам бритые виски.
func mohawk(p: Vector3) -> Array:
	var green := Color(0.38, 0.80, 0.40)
	var d := 1e9
	for i in 9:
		var f := i / 8.0
		var a := 0.0 if f < 0.3 else PI
		var h := lerpf(0.86, 1.0, f / 0.3) if f < 0.3 else lerpf(1.0, 0.55, (f - 0.3) / 0.7)
		var base := on_head(a, h)
		var n := (base - Vector3(0, H * 0.45, 0)).normalized()
		var dir := (n + Vector3(0, 0.55, 0.65)).normalized()
		var len := lerpf(0.10, 0.19, sin(minf(f * 1.6, 1.0) * PI * 0.5)) * (1.0 - 0.3 * f)
		d = smin(d, sd_cap(Vector3(p.x * 1.7, p.y, p.z), base, base + dir * len, 0.05, 0.006), 0.035)
	d = smin(d, maxf(shell(p, -0.01, 0.012, 0.9, 0.45), absf(p.x) - 0.045), 0.02)
	return [d, green]

## Кепка с ёлкой: белый перёд с синей ёлочкой, синие бока и козырёк.
func pinecap(p: Vector3) -> Array:
	var white := Color(0.96, 0.96, 0.93)
	var blue := Color(0.20, 0.32, 0.62)
	var cap := shell(p, -0.01, 0.022, 0.80, 0.68)
	cap = smin(cap, maxf(sd_ell(p, Vector3(0, H, 0.01), Vector3(0.20, 0.085, 0.19)), below(p, 0.80, 0.68)), 0.04)
	var col := white if p.z < -0.04 else blue
	# ёлочка на переднем клине
	if p.z < -0.04:
		var tx := absf(p.x)
		var ty := p.y - (H - 0.03)
		var tree := false
		for t in [[0.0, 0.050], [0.03, 0.040], [0.058, 0.030]]:
			var y0: float = t[0]
			var w: float = t[1]
			if ty > y0 - 0.002 and ty < y0 + 0.042 and tx < w * (1.0 - (ty - y0) / 0.045):
				tree = true
		if ty > -0.025 and ty < 0.0 and tx < 0.008:
			tree = true
		if tree:
			col = blue
	var r: Array = [cap, col]
	var front := on_head(0.0, 0.84, 0.02)
	var vq := p - front - Vector3(0, -0.004, -0.075)
	vq.y += 0.010 * pow(vq.x / 0.13, 2.0) + 0.20 * vq.z
	var visor := maxf(sd_ell(vq, Vector3.ZERO, Vector3(0.135, 0.014, 0.115)), vq.z - 0.05)
	r = U(r, [visor, blue], 0.02)
	r = U(r, [(p - Vector3(0, H + 0.075, 0.01)).length() - 0.018, blue], 0.01)
	return r

## Белая шапка-медведь: закрывает всю голову, спереди круглый вырез для лица, сверху ушки.
func bear(p: Vector3) -> Array:
	var white := Color(0.97, 0.97, 0.95)
	var hood := shell(p, -0.005, 0.03, 0.0, 0.0)
	hood = maxf(hood, 0.02 - p.y)
	# вырез для лица
	var fq := Vector3(p.x / 0.255, (p.y - 0.155) / 0.125, 0)
	var hole := (Vector2(fq.x, fq.y).length() - 1.0) * 0.12
	hood = maxf(hood, -maxf(hole, p.z + 0.12))
	var r: Array = [hood, white]
	for s: float in [-1.0, 1.0]:
		var c := on_head(0.95 * s, 0.97, 0.03) + Vector3(0, 0.03, 0.02)
		var ear := sd_ell(p, c, Vector3(0.050, 0.050, 0.035))
		r = U(r, [ear, white], 0.02)
	return r

## Светлые торчащие волосы и синяя повязка с металлической пластинкой.
func ninja(p: Vector3) -> Array:
	var blond := Color(0.98, 0.82, 0.30)
	var navy := Color(0.18, 0.22, 0.42)
	var steel := Color(0.78, 0.80, 0.84)
	var d := shell(p, -0.01, 0.03, 0.88, 0.40)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 15:
		var a := -PI + TAU * float(i) / 15.0 + rng.randf_range(-0.1, 0.1)
		var h := rng.randf_range(0.80, 0.98) if absf(a) < 1.2 else rng.randf_range(0.58, 0.95)
		var base := on_head(a, h)
		var n := (base - Vector3(0, H * 0.3, 0)).normalized()
		var dir := (n + Vector3(0, 0.55, 0)).normalized()
		d = smin(d, sd_cap(p, base, base + dir * rng.randf_range(0.11, 0.16), 0.05, 0.005), 0.03)
	var r: Array = [d, blond]
	var band := maxf(shell(p, -0.01, 0.022, 0.70, 0.62), -below(p, 0.86, 0.78))
	r = U(r, [band, navy], 0.004)
	var plate := on_head(0.0, 0.78, 0.026)
	var pl := sd_box(p, plate, Vector3(0.085, 0.032, 0.012), 0.008)
	# завиток на пластинке
	var pc := Color(steel)
	var o := Vector2(p.x - plate.x, p.y - plate.y)
	var sr := o.length()
	var sa := atan2(o.y, o.x)
	if sr < 0.024 and absf(fposmod(sr * 120.0 - sa * 0.9, TAU) - PI) < 0.7 and p.z < plate.z:
		pc = Color(0.35, 0.36, 0.40)
	r = U(r, [pl, pc], 0.004)
	# хвосты узла сзади
	for s: float in [-1.0, 1.0]:
		var k := on_head(PI, 0.74, 0.02)
		r = U(r, [sd_cap(p, k, k + Vector3(0.05 * s, -0.10, 0.04), 0.014, 0.010), navy], 0.01)
	return r

## Лохматые волосы: пышная каштановая копна, чёлка прядями на лоб, по бокам и сзади пряди вниз.
func shaggy(p: Vector3) -> Array:
	var hair := Color(0.48, 0.33, 0.19)
	var d := shell(p, -0.01, 0.045, 0.86, 0.22)
	d = smin(d, smax(sd_ell(p, Vector3(0, H - 0.01, 0.02), Vector3(0.235, 0.11, 0.225)), below(p, 0.86, 0.30), 0.02), 0.05)
	# чёлка
	for i in 7:
		var a := lerpf(-0.95, 0.95, i / 6.0)
		var top := on_head(a, 0.97, 0.045)
		var tip := on_head(a + 0.06 * sin(i * 2.1), 0.80 - 0.03 * float(i % 2), 0.03)
		d = smin(d, sd_cap(p, top, tip, 0.036, 0.010), 0.03)
	# пряди по бокам и сзади
	for i in 12:
		var a := (1.15 + 2.0 * float(i / 2) / 5.0) * (1.0 if i % 2 == 0 else -1.0)
		var top := on_head(a, 0.85, 0.045)
		var tip := on_head(a + 0.12 * signf(a), 0.40 + 0.08 * float(i % 3), 0.05)
		d = smin(d, sd_cap(p, top, tip, 0.045, 0.012), 0.035)
	d += 0.0025 * noise(p, 90.0)
	return [d, hair.lightened(0.12 * clampf(head_sd(p) / 0.1, 0.0, 1.0))]

## Колючие волосы цвета кожи: венец острых зубцов по макушке (цвет даёт материал кожи).
func spiky(p: Vector3) -> Array:
	var q := p - Vector3(0, H - 0.06, 0.0)
	q.z /= D
	var ang := atan2(q.x, q.z)
	var tri := absf(fposmod(ang * 9.0 / TAU, 1.0) - 0.5) * 2.0
	var top := 0.05 + 0.10 * (1.0 - tri)
	var ring := maxf(absf(Vector2(q.x, q.z).length() - 0.155) - 0.035 * (1.0 - clampf(q.y / top, 0.0, 1.0)) - 0.004, maxf(-q.y, q.y - top))
	var fill := maxf(sd_ell(q, Vector3(0, 0.02, 0), Vector3(0.17, 0.06, 0.17)), -q.y)
	return [smin(ring, fill, 0.02), Color.WHITE]

# ---------- сетка ----------
func dist(p: Vector3) -> float:
	return f.call(p)[0]

func grad(p: Vector3) -> Vector3:
	var e := 0.0012
	return Vector3(dist(p + Vector3(e, 0, 0)) - dist(p - Vector3(e, 0, 0)),
		dist(p + Vector3(0, e, 0)) - dist(p - Vector3(0, e, 0)),
		dist(p + Vector3(0, 0, e)) - dist(p - Vector3(0, 0, e))).normalized()

func net(STEP: float, BMIN: Vector3, BMAX: Vector3) -> void:
	idx = PackedInt32Array()
	verts = PackedVector3Array()
	var nx := int(ceil((BMAX.x - BMIN.x) / STEP)) + 1
	var ny := int(ceil((BMAX.y - BMIN.y) / STEP)) + 1
	var nz := int(ceil((BMAX.z - BMIN.z) / STEP)) + 1
	# сначала грубо (шаг ×4), точно — только возле поверхности
	var K := 4
	var cx := nx / K + 2
	var cy := ny / K + 2
	var cz := nz / K + 2
	var coarse := PackedFloat32Array()
	coarse.resize(cx * cy * cz)
	for z in cz:
		for y in cy:
			for x in cx:
				coarse[(z * cy + y) * cx + x] = dist(BMIN + Vector3(x, y, z) * STEP * K)
	var band := STEP * K * 1.9
	var field := PackedFloat32Array()
	field.resize(nx * ny * nz)
	var evals := 0
	for z in nz:
		for y in ny:
			for x in nx:
				var c: float = coarse[(roundi(float(z) / K) * cy + roundi(float(y) / K)) * cx + roundi(float(x) / K)]
				if absf(c) > band:
					field[(z * ny + y) * nx + x] = c
				else:
					field[(z * ny + y) * nx + x] = dist(BMIN + Vector3(x, y, z) * STEP)
					evals += 1
	var cell := PackedInt32Array()
	cell.resize((nx - 1) * (ny - 1) * (nz - 1))
	cell.fill(-1)
	var corners := [Vector3i(0,0,0), Vector3i(1,0,0), Vector3i(0,1,0), Vector3i(1,1,0), Vector3i(0,0,1), Vector3i(1,0,1), Vector3i(0,1,1), Vector3i(1,1,1)]
	var edges := [[0,1],[2,3],[4,5],[6,7],[0,2],[1,3],[4,6],[5,7],[0,4],[1,5],[2,6],[3,7]]
	for z in nz - 1:
		for y in ny - 1:
			for x in nx - 1:
				var vals := []
				var neg := 0
				for c in corners:
					var v: float = field[((z + c.z) * ny + (y + c.y)) * nx + (x + c.x)]
					vals.append(v)
					if v < 0.0:
						neg += 1
				if neg == 0 or neg == 8:
					continue
				var acc := Vector3.ZERO
				var cnt := 0
				for e in edges:
					var va: float = vals[e[0]]
					var vb: float = vals[e[1]]
					if (va < 0.0) != (vb < 0.0):
						acc += Vector3(corners[e[0]]).lerp(Vector3(corners[e[1]]), va / (va - vb))
						cnt += 1
				var p := BMIN + (Vector3(x, y, z) + acc / cnt) * STEP
				var g := grad(p)
				p -= g * dist(p)
				cell[(z * (ny - 1) + y) * (nx - 1) + x] = verts.size()
				verts.append(p)
	var cv := func(x: int, y: int, z: int) -> int:
		if x < 0 or y < 0 or z < 0 or x >= nx - 1 or y >= ny - 1 or z >= nz - 1:
			return -1
		return cell[(z * (ny - 1) + y) * (nx - 1) + x]
	var quad := func(a: int, b: int, c: int, d: int) -> void:
		if a < 0 or b < 0 or c < 0 or d < 0:
			return
		idx.append_array([a, b, c, a, c, d])
	for z in nz:
		for y in ny:
			for x in nx:
				var v0: float = field[(z * ny + y) * nx + x]
				if x + 1 < nx and (v0 < 0.0) != (field[(z * ny + y) * nx + x + 1] < 0.0):
					quad.call(cv.call(x, y - 1, z - 1), cv.call(x, y, z - 1), cv.call(x, y, z), cv.call(x, y - 1, z))
				if y + 1 < ny and (v0 < 0.0) != (field[(z * ny + y + 1) * nx + x] < 0.0):
					quad.call(cv.call(x - 1, y, z - 1), cv.call(x, y, z - 1), cv.call(x, y, z), cv.call(x - 1, y, z))
				if z + 1 < nz and (v0 < 0.0) != (field[((z + 1) * ny + y) * nx + x] < 0.0):
					quad.call(cv.call(x - 1, y - 1, z), cv.call(x, y - 1, z), cv.call(x, y, z), cv.call(x - 1, y, z))
	# лицевая сторона — по часовой стрелке (как в build_hero_body.gd)
	for i in range(0, idx.size(), 3):
		var a := verts[idx[i]]
		var b := verts[idx[i + 1]]
		var c := verts[idx[i + 2]]
		if (b - a).cross(c - a).dot(grad((a + b + c) / 3.0)) > 0.0:
			var t := idx[i + 1]
			idx[i + 1] = idx[i + 2]
			idx[i + 2] = t

func build(name: String) -> void:
	f = Callable(self, name)
	var t0 := Time.get_ticks_msec()
	net(0.0058, Vector3(-0.50, 0.0, -0.48), Vector3(0.50, 0.80, 0.56))
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	for v in verts:
		norms.append(grad(v))
		cols.append(f.call(v)[1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://characters/hats"))
	preload("res://tools/bake_lods.gd").bake(mesh, OUT % name)     # с упрощёнными копиями для дали
	print(name, ": треугольников ", idx.size() / 3, ", ", (Time.get_ticks_msec() - t0) / 1000.0, " с")

func _init() -> void:
	var only := OS.get_cmdline_user_args()
	for n: String in ALL:
		if only.is_empty() or n in only:
			build(n)
	quit()
