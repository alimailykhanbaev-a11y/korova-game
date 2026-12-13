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

## Волосы по форме головы: как shell, но к линии роста волос тоньше — без толстого края-«шлема».
static func hair(p: Vector3, out: float, front: float, back: float) -> float:
	var hd := head_sd(p)
	var b := below(p, front, back)
	var k := clampf(-b / 0.07, 0.18, 1.0)
	return smax(maxf(hd - out * k, -0.01 - hd), b, 0.008)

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

## Прядь-шип от base в сторону dir: круглая у корня, острая на конце; flat < 1 — плоская (сплюснута поперёк).
static func spike(p: Vector3, base: Vector3, dir: Vector3, len: float, r: float) -> float:
	return sd_cap(p, base, base + dir.normalized() * len, r, 0.004)

## Веер шипов за головой: видно спереди как лучи вокруг макушки. angles — градусы от вертикали.
static func fan(p: Vector3, angles: Array, lens: Array, r: float, c: Vector3, spread: Vector2, back: float) -> float:
	var d := 1e9
	for i in angles.size():
		var a := deg_to_rad(float(angles[i]))
		var base := c + Vector3(sin(a) * spread.x, cos(a) * spread.y, 0.0)
		d = smin(d, spike(p, base, Vector3(sin(a), cos(a), back), lens[i], r), 0.03)
	return d

## Цвет волос с прядями: тёмные бороздки расходятся от макушки, у корней темнее.
static func hair_col(p: Vector3, c: Color, n := 30.0, deep := 0.14) -> Color:
	var ang := atan2(p.x, p.z + 0.03)
	var wob := 0.6 * sin(p.y * 37.0 + ang * 3.0) + 0.4 * sin(ang * 7.0 + p.y * 11.0)
	var g := smoothstep(0.62, 1.0, sin(ang * n + wob)) * (0.6 + 0.4 * sin(ang * 5.0 + 1.3))
	var k := clampf(head_sd(p) / 0.12, 0.0, 1.0)
	return c.darkened(0.08 * g + deep * (1.0 - k)).lightened(0.06 * smoothstep(0.08, 0.16, p.y - H + 0.10) * k)

# ---------- головные уборы ----------
## Волосы безумного учёного: светлая голубовато-серая копна на затылке и по бокам, лоб открыт;
## Волосы безумного учёного: копна на затылке, острые голубовато-серые пряди веером — спереди видно, как они
## Волосы безумного учёного: копна на затылке, крупные острые пряди лучами вверх и в стороны (спереди видно
## «солнце» вокруг макушки), лоб открыт. Цвет — светлый голубовато-серый.
func scientist(p: Vector3) -> Array:
	var c := Color(0.70, 0.84, 0.93)
	var d := hair(p, 0.036, 0.97, 0.20)
	d = smin(d, smax(sd_ell(p, Vector3(0, 0.58 * H, 0.15), Vector3(0.27, 0.17, 0.15)), -p.y, 0.02), 0.05)
	d = smin(d, fan(p, [-112, -86, -60, -33, -8, 16, 40, 65, 90, 114], [0.21, 0.24, 0.22, 0.20, 0.19, 0.20, 0.21, 0.23, 0.24, 0.20], 0.072,
			Vector3(0, 0.52 * H, 0.10), Vector2(0.21, 0.14), 0.16), 0.035)
	return [d, hair_col(p, c, 22.0)]

## Вязаная шапка: высокий верх в полоску, отворот в рубчик, пушистый помпон.
func beanie(p: Vector3) -> Array:
	var red := Color(0.84, 0.26, 0.27)
	var cream := Color(0.95, 0.90, 0.80)
	var top := shell(p, -0.01, 0.026, 0.78, 0.58)
	top = smin(top, maxf(sd_ell(p, Vector3(0, H - 0.005, 0.015), Vector3(0.215, 0.115, 0.205)), below(p, 0.78, 0.58)), 0.05)
	var ang := atan2(p.x, p.z)
	var knit := 0.002 * sin(ang * 40.0)
	var band := maxf(shell(p, -0.01, 0.046, 0.71, 0.51), -below(p, 0.80, 0.60))
	var cuff := band + knit
	var pom := sd_ell(p, Vector3(0, H + 0.135, 0.02), Vector3(0.07, 0.064, 0.07)) + 0.006 * noise(p, 60.0)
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
	var cap := shell(p, -0.01, 0.024, 0.89, 0.68)
	cap = smin(cap, maxf(sd_ell(p, Vector3(0, H - 0.01, 0.01), Vector3(0.20, 0.07, 0.185)), below(p, 0.89, 0.68)), 0.04)
	var ang := atan2(p.x, -p.z) + PI
	var seg := int(floor(ang / TAU * 6.0)) % 4
	var seam := absf(fposmod(ang / TAU * 6.0, 1.0) - 0.5) > 0.47
	var r: Array = [cap, (cols[seg] as Color).darkened(0.35) if seam else cols[seg]]
	var front := on_head(0.0, 0.91, 0.02)
	var vq := p - front - Vector3(0, -0.004, -0.06)
	vq.y += 0.010 * pow(vq.x / 0.12, 2.0) + 0.32 * vq.z
	var visor := maxf(sd_ell(vq, Vector3.ZERO, Vector3(0.125, 0.014, 0.10)), vq.z - 0.03)
	r = U(r, [visor, cols[2]], 0.02)
	r = U(r, [(p - Vector3(0, H + 0.045, 0.0)).length() - 0.022, cols[1]], 0.01)
	return r

## Рыжий кок: волосы зачёсаны назад, надо лбом — высокий круглый валик, чуть подкручен вперёд.
func quiff(p: Vector3) -> Array:
	var hc := Color(0.86, 0.53, 0.26)
	var d := hair(p, 0.026, 0.90, 0.34)
	# валик: толще посередине, к вискам сходит на нет; сверху круглый
	var w := clampf(absf(p.x) / 0.15, 0.0, 1.0)
	var roll := sd_ell(p, Vector3(0, H + 0.060, -0.135), Vector3(0.155, 0.085, 0.095)) + 0.03 * w * w
	roll = smin(roll, sd_ell(p, Vector3(0, H + 0.015, -0.06), Vector3(0.18, 0.055, 0.13)), 0.05)
	d = smin(d, roll, 0.045)
	var ang := atan2(p.x, p.z + 0.25)
	var g := smoothstep(0.6, 1.0, sin(p.x * 95.0 + 1.2 * sin(p.y * 30.0 + p.z * 20.0)))
	var k := clampf(head_sd(p) / 0.10, 0.0, 1.0)
	return [d, hc.darkened(0.07 * g + 0.12 * (1.0 - k)).lightened(0.07 * smoothstep(H + 0.06, H + 0.14, p.y))]

## Ушанка: тканевый верх, толстый меховой отворот, козырёк поднят, уши свисают по бокам.
func ushanka(p: Vector3) -> Array:
	var cloth := Color(0.38, 0.27, 0.22)
	var fur := Color(0.62, 0.44, 0.28)
	var top := shell(p, -0.01, 0.03, 0.80, 0.56)
	top = smin(top, maxf(sd_ell(p, Vector3(0, H - 0.005, 0.01), Vector3(0.21, 0.09, 0.20)), below(p, 0.80, 0.56)), 0.04)
	var fz := 0.0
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
	var brim := sd_ell(bq, Vector3.ZERO, Vector3(0.31, 0.024, 0.27)) - 0.003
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

## Пышная причёска-облако: крупные мягкие шары, без ряби.
func afro(p: Vector3) -> Array:
	var hair := Color(0.32, 0.22, 0.16)
	var d := hair(p, 0.075, 0.86, 0.22)
	var pts := [[0.0, 1.0], [0.6, 0.98], [-0.6, 0.98], [1.3, 0.92], [-1.3, 0.92], [2.0, 0.90], [-2.0, 0.90], [2.7, 0.92], [-2.7, 0.92],
			[PI, 0.95], [1.6, 0.62], [-1.6, 0.62], [2.3, 0.58], [-2.3, 0.58], [PI, 0.62], [1.0, 0.75], [-1.0, 0.75]]
	for q in pts:
		d = smin(d, (p - on_head(q[0], q[1], 0.09)).length() - 0.10, 0.028)
	var k := clampf(head_sd(p) / 0.18, 0.0, 1.0)
	return [d, hair.lightened(0.18 * k)]

## Ирокез: высокий гребень из плоских прядей ото лба до затылка, по бокам — коротко.
func mohawk(p: Vector3) -> Array:
	var green := Color(0.40, 0.76, 0.42)
	var q := Vector3(p.x * 2.0, p.y, p.z)
	var d := 1e9
	for i in 7:
		var f := i / 6.0
		var ang := lerpf(-0.6, 1.8, f)
		var base := Vector3(0, 0.5 * H + cos(ang) * 0.48 * H, sin(ang) * 0.24)
		var dir := Vector3(0, cos(ang) + 0.7, sin(ang) + 0.55)
		d = smin(d, spike(q, base, dir, lerpf(0.20, 0.27, sin(f * PI)), 0.09), 0.03)
	d = smin(d, smax(shell(p, -0.01, 0.02, 0.92, 0.42), absf(p.x) - 0.06, 0.01), 0.02)
	return [d, green.darkened(0.12 * smoothstep(0.5, 1.0, sin(p.z * 120.0 + p.y * 60.0)))]

## Кепка с ёлкой: белый перёд с синей ёлочкой, синие бока и козырёк.
func pinecap(p: Vector3) -> Array:
	var white := Color(0.96, 0.96, 0.93)
	var blue := Color(0.20, 0.32, 0.62)
	var cap := shell(p, -0.01, 0.022, 0.88, 0.70)
	cap = smin(cap, maxf(sd_ell(p, Vector3(0, H, 0.01), Vector3(0.20, 0.085, 0.19)), below(p, 0.88, 0.70)), 0.04)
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
	var front := on_head(0.0, 0.90, 0.02)
	var vq := p - front - Vector3(0, -0.004, -0.075)
	vq.y += 0.010 * pow(vq.x / 0.13, 2.0) + 0.32 * vq.z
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
	hood = smax(hood, -maxf(hole, p.z + 0.12), 0.02)
	var r: Array = [hood, white]
	for s: float in [-1.0, 1.0]:
		var c := on_head(0.95 * s, 0.97, 0.03) + Vector3(0, 0.03, 0.02)
		var ear := sd_ell(p, c, Vector3(0.050, 0.050, 0.035))
		r = U(r, [ear, white], 0.02)
	return r

## Светлые торчащие волосы: крупные пряди лучами вокруг макушки и чёлка над повязкой; синяя повязка с пластинкой.
func ninja(p: Vector3) -> Array:
	var blond := Color(0.97, 0.80, 0.34)
	var navy := Color(0.20, 0.24, 0.44)
	var steel := Color(0.80, 0.82, 0.86)
	var d := hair(p, 0.042, 0.88, 0.30)
	d = smin(d, smax(sd_ell(p, Vector3(0, 0.62 * H, 0.10), Vector3(0.27, 0.16, 0.18)), -p.y, 0.02), 0.05)
	d = smin(d, fan(p, [-118, -95, -72, -50, -27, -6, 15, 37, 60, 83, 106], [0.16, 0.19, 0.18, 0.19, 0.17, 0.18, 0.17, 0.19, 0.18, 0.19, 0.16], 0.07,
			Vector3(0, 0.60 * H, 0.06), Vector2(0.21, 0.13), 0.10), 0.035)
	for a in [-0.75, -0.25, 0.25, 0.75]:
		var base := on_head(a, 0.97, 0.03)
		d = smin(d, spike(p, base, Vector3(sin(a) * 0.4, -0.55, -0.85), 0.10, 0.05), 0.03)
	var r: Array = [d, hair_col(p, blond, 26.0)]
	var band := smax(shell(p, -0.01, 0.052, 0.70, 0.60), -below(p, 0.87, 0.77), 0.010)
	r = U(r, [band, navy], 0.004)
	var plate := on_head(0.0, 0.785, 0.066)
	var pl := sd_box(p, plate, Vector3(0.095, 0.036, 0.012), 0.01)
	var pc := Color(steel)
	var o := Vector2(p.x - plate.x, p.y - plate.y)
	var sr := o.length()
	var sa := atan2(o.y, o.x)
	if p.z < plate.z - 0.004:
		# выбитая спираль: от середины наружу, полтора оборота
		var t := (sa + PI) / TAU
		for turn in 2:
			var rr := 0.004 + 0.012 * (t + float(turn))
			if rr < 0.026 and absf(sr - rr) < 0.0032:
				pc = Color(0.40, 0.42, 0.48)
	r = U(r, [pl, pc], 0.004)
	for sgn: float in [-1.0, 1.0]:
		var k := on_head(PI, 0.74, 0.05)
		r = U(r, [sd_cap(p, k, k + Vector3(0.06 * sgn, -0.11, 0.05), 0.018, 0.013), navy], 0.012)
	return r

## Лохматые волосы: копна из отдельных острых прядей — чёлка на лоб, по бокам и сзади вниз, макушка взъерошена.
func shaggy(p: Vector3) -> Array:
	var hair := Color(0.56, 0.39, 0.22)
	var d := hair(p, 0.034, 0.88, 0.22)
	d = smin(d, smax(sd_ell(p, Vector3(0, H - 0.01, 0.03), Vector3(0.235, 0.085, 0.22)), -p.y + 0.6 * H, 0.03), 0.04)
	# чёлка: острые пряди на лоб
	for i in 7:
		var a := lerpf(-1.0, 1.0, i / 6.0)
		var top := on_head(a * 0.8, 1.0, 0.03)
		var tip := on_head(a * 1.05, 0.80 + 0.03 * float(i % 2), 0.03)
		d = smin(d, sd_cap(p, top, tip, 0.048, 0.006), 0.022)
	# по бокам и сзади: длинные пряди вниз, кончики врозь
	for i in 12:
		var sgn := 1.0 if i % 2 == 0 else -1.0
		var a := (1.2 + 1.9 * float(i / 2) / 5.0) * sgn
		var top := on_head(a, 0.92, 0.04)
		var tip := on_head(a + 0.14 * sgn, 0.40 + 0.07 * float(i % 3), 0.06)
		d = smin(d, sd_cap(p, top, tip, 0.05, 0.006), 0.022)
	# взъерошенная макушка
	for a in [0.3, 1.5, 2.6, -0.9, -2.1]:
		var base := on_head(a, 0.97, 0.02)
		d = smin(d, spike(p, base, Vector3(sin(a), 0.9, -cos(a) * D), 0.09, 0.04), 0.02)
	return [d, hair_col(p, hair, 34.0)]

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
	var e := 0.0028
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
