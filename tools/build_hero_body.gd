extends SceneTree
## Собирает гладкое тело героя и кисти с пальцами (с весами для скелета).
## Запуск: Godot --headless --path . --script res://tools/build_hero_body.gd

const OUT := "res://characters/hero_body.res"
const OUT_HAND := "res://characters/hero_hand_%s.res"
const Hand := preload("res://scripts/hero_hand.gd")

const SHOULDER := Vector3(0.315, 0.745, 0.0)
const HAND := Vector3(0.737, 0.340, 0.0)
const HIP := Vector3(0.17, 0.34, 0.0)
const JOINT := 0.085     # насколько плавно рукав переходит в тело
const ARM_BONES := 12   # как в hero.gd

var idx := PackedInt32Array()
var verts := PackedVector3Array()
var cell_vert := PackedInt32Array()
var sdf: Callable
var cache_nb := []

func sd_ell(p: Vector3, c: Vector3, r: Vector3) -> float:
	var q := (p - c) / r
	var k0 := q.length()
	var k1 := (q / r).length()
	if k1 < 1e-6:
		return -minf(r.x, minf(r.y, r.z))
	return k0 * (k0 - 1.0) / k1

func sd_cap(p: Vector3, a: Vector3, b: Vector3, ra: float, rb: float) -> float:
	var pa := p - a
	var ba := b - a
	var h := clampf(pa.dot(ba) / ba.dot(ba), 0.0, 1.0)
	return (pa - ba * h).length() - lerpf(ra, rb, h)

func smin(a: float, b: float, k: float) -> float:
	var h := clampf(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
	return lerpf(b, a, h) - k * h * (1.0 - h)

func sd_torus(p: Vector3, y: float, R: float, r: float) -> float:
	return Vector2(Vector2(p.x, p.z).length() - R, p.y - y).length() - r

func base_sd(p: Vector3) -> float:
	var t := sd_ell(p, Vector3(0, 0.56, 0), Vector3(0.385, 0.40, 0.345))
	return smin(t, sd_ell(p, Vector3(0, 0.50, -0.05), Vector3(0.34, 0.28, 0.315)), 0.09)   # животик

func arm_sd(p: Vector3, s: float) -> float:
	var sh := Vector3(SHOULDER.x * s, SHOULDER.y, SHOULDER.z)
	var hd := Vector3(HAND.x * s, HAND.y, HAND.z)
	var dir := (hd - sh).normalized()
	var arm := sd_cap(p, sh, hd - dir * 0.02, 0.066, 0.062)
	return smin(arm, sd_cap(p, hd - dir * 0.045, hd - dir * 0.01, 0.071, 0.070), 0.012)   # манжета

func leg_sd(p: Vector3, s: float) -> float:
	var hip := Vector3(HIP.x * s, HIP.y, HIP.z)
	var leg := sd_cap(p, hip, hip + Vector3(0, -0.22, 0), 0.125, 0.112)
	var boot := sd_ell(p, Vector3(0.17 * s, 0.075, -0.05), Vector3(0.135, 0.085, 0.185))
	boot = smin(boot, sd_cap(p, Vector3(0.17 * s, 0.135, -0.01), Vector3(0.17 * s, 0.145, -0.01), 0.128, 0.128), 0.03)
	return smin(leg, boot, 0.02)

## Дутая куртка: три пухлых валика на теле, на рукавах такие же, у плеча гладко. Мягко и просто
## (реалистичная, с зубчиками и складками, отклонена). Спереди молния, у подбородка чуть расстёгнута — видно лицо, но не свитер.
## Те же числа — в hero_body.gdshader.
const ROLL := 0.1467         # высота валика на теле (от 0.372 до 0.812 — три штуки)
const ROLL_ARM := 0.135      # на рукаве, считая от манжеты
const ZIP_Y := 0.815         # докуда застёгнуто
func roll(u: float) -> float:
	return sqrt(pow(sin(PI * u), 2.0) + 0.03) - 0.173     # ложбинка круглая, без острой складки
func puff(p: Vector3) -> float:
	var s := signf(p.x) if p.x != 0.0 else 1.0
	var sh := Vector3(SHOULDER.x * s, SHOULDER.y, SHOULDER.z)
	var hd := Vector3(HAND.x * s, HAND.y, HAND.z)
	var len := (hd - sh).length()
	var at := (p - sh).dot((hd - sh) / len)
	var near := arm_sd(p, s)
	var b := roll((p.y - 0.372) / ROLL) * smoothstep(0.355, 0.40, p.y) * (1.0 - smoothstep(0.79, 0.825, p.y)) * 0.038
	b = lerpf(0.018, b, smoothstep(0.01, 0.10, near))
	var a := lerpf(0.018, roll((at - len * 0.89) / ROLL_ARM) * 0.026, smoothstep(0.11, 0.21, at)) * (1.0 - smoothstep(len * 0.84, len * 0.89, at))
	var w := smoothstep(0.02, 0.10, base_sd(p)) if near < 0.14 else 0.0
	return lerpf(b, a, w)

## Насколько точка внутри расстёгнутого ворота (метры; меньше нуля — снаружи).
func opening(p: Vector3) -> float:
	if p.z > -0.02:
		return -0.3
	return 0.125 * pow(clampf((p.y - ZIP_Y) / 0.075, 0.0, 1.3), 0.8) - absf(p.x) - (0.02 if p.y < ZIP_Y else 0.0)

## Какую куртку строим (порядок — как в scripts/outfit.gd).
const COATS := ["puffer", "rain", "sheep", "knit", "cow", "anorak", "lab", "dipper", "finn", "ninja", "shaggy", "bart"]
var coat := "puffer"

## Завитки овчины.
func wool(p: Vector3) -> float:
	return 0.008 * sin(p.x * 64.0) * sin(p.y * 64.0 + 0.7) * sin(p.z * 64.0 + 1.4)

## Пальто учёного: половина ширины выреза спереди на высоте y (то же — в hero_body.gdshader).
func lab_v(y: float) -> float:
	return 0.07 + 0.05 * smoothstep(0.52, 0.84, y)

## Ширина отворота халата на высоте y.
func lab_lapel(y: float) -> float:
	return 0.06 * smoothstep(0.54, 0.80, y)

## Футболки и костюмы персонажей: общая основа и свои детали формой.
func shirt_sd(p: Vector3, t: float, raw: float, arm: float, h: float, cp: Vector3, ang: float, on_arm: float) -> float:
	var sl := smoothstep(0.03, 0.06, raw) * (1.0 - smoothstep(0.07, 0.13, arm))
	var short_sl := coat in ["dipper", "finn", "bart"]
	match coat:
		"ninja":
			# куртка-олимпийка: плотнее, высокий стоячий ворот, планка молнии, манжеты, шов по кокетке
			t -= 0.013
			t = smin(t, smin(sd_torus(cp, 0.83, 0.268, 0.030), sd_torus(cp, 0.865, 0.258, 0.026), 0.02), 0.025)
			t -= 0.010 * smoothstep(0.80, 0.84, h) * on_arm
			if p.z < 0.0:
				t -= 0.006 * (1.0 - smoothstep(0.012, 0.022, absf(p.x))) * smoothstep(0.33, 0.36, p.y) * (1.0 - smoothstep(0.80, 0.83, p.y))
			t -= 0.004 * exp(-pow((p.y + 0.04 * smoothstep(0.0, 0.2, p.z) - 0.70) / 0.008, 2.0)) * (1.0 - on_arm)
			t = lerpf(smin(t, -smin(0.022 - t, 0.030 - absf(p.y - 0.333), 0.035), 0.012), t, on_arm)    # резинка внизу
		"shaggy":
			# мешковатая кофта: напуск над поясом, мягкий вырез, длинные рукава с подвёрнутыми манжетами
			t -= 0.012
			var sag := smoothstep(0.30, 0.46, p.y) * (1.0 - smoothstep(0.46, 0.60, p.y))
			t -= 0.012 * sag * (1.0 - on_arm)
			t = lerpf(smin(t, -smin(0.020 - t, 0.022 - absf(p.y - 0.318), 0.03), 0.012), t, on_arm)
			t -= 0.010 * smoothstep(0.78, 0.82, h) * on_arm
			if p.z < 0.0:
				var vw := 0.075 * smoothstep(0.68, 0.84, p.y)
				var vd := absf(p.x) - vw
				t += 0.010 * (1.0 - smoothstep(-0.01, 0.0, vd)) * smoothstep(0.68, 0.70, p.y)
				t -= 0.006 * exp(-pow((vd - 0.008) / 0.008, 2.0)) * smoothstep(0.66, 0.70, p.y)
			t = smin(t, sd_torus(cp, 0.83, 0.262, 0.018), 0.02)
		_:
			# футболка: ворот в рубчик, подгиб рукава и низа
			t -= 0.007
			t = smin(t, sd_torus(cp, 0.828, 0.262, 0.022), 0.02)
			t = lerpf(smin(t, -smin(0.016 - t, 0.016 - absf(p.y - 0.312), 0.02), 0.01), t, on_arm)
			if coat == "dipper":
				# жилетка: отдельный слой сверху — бока и спина, с подвёрнутым краем
				var front := p.z < 0.0
				var open := absf(p.x) - 0.15
				var vest := smoothstep(0.34, 0.36, p.y) * (1.0 - smoothstep(0.78, 0.80, p.y)) * (1.0 - on_arm)
				if front:
					vest *= smoothstep(-0.004, 0.004, open)
				t -= 0.012 * vest
				if front:
					t -= 0.006 * exp(-pow((open - 0.008) / 0.008, 2.0)) * smoothstep(0.34, 0.37, p.y) * (1.0 - smoothstep(0.77, 0.80, p.y))
			if coat == "finn":
				# рюкзак на спине и лямки через плечи
				var pack := sd_ell(p, Vector3(0, 0.54, 0.36), Vector3(0.21, 0.20, 0.10))
				pack = smin(pack, sd_ell(p, Vector3(0, 0.45, 0.44), Vector3(0.13, 0.08, 0.05)), 0.02)    # карман
				t = smin(t, pack, 0.03)
				t = smin(t, finn_strap(p) - 0.020, 0.01)
	if short_sl:
		t -= 0.008 * sl * (1.0 - smoothstep(0.47, 0.50, h)) * smoothstep(0.38, 0.44, h)     # короткий рукав с подгибом
		t -= 0.004 * sl * exp(-pow((h - 0.47) / 0.012, 2.0))
	return t

## Лямка рюкзака: дуга вокруг плеча по поверхности тела, спереди от живота до спины (то же — в hero_body.gdshader).
func finn_strap(p: Vector3) -> float:
	var q := Vector2((p.y - 0.56) / 0.382, p.z / 0.338)
	var ring := (q.length() - 1.0) * 0.33
	var d := Vector2(ring, absf(absf(p.x) - 0.17)).length()
	return maxf(d, 0.42 - p.y)

## Капюшон, лежащий на спине.
func hood(p: Vector3) -> float:
	var k := smoothstep(-0.08, 0.18, p.z)
	var ring := Vector2(Vector2(p.x, p.z).length() - 0.265, p.y - 0.842).length() - (0.034 + 0.030 * k)
	return smin(ring, sd_ell(p, Vector3(0, 0.765, 0.285), Vector3(0.215, 0.115, 0.115)), 0.05)

## Туловище с рукавами: рукав вырастает из тела плавно, без стыка.
func torso_sd(p: Vector3) -> float:
	var raw := base_sd(p)
	var s := signf(p.x) if p.x != 0.0 else 1.0
	var arm := arm_sd(p, s)
	var t := smin(raw, arm, JOINT)
	var sh := Vector3(SHOULDER.x * s, SHOULDER.y, SHOULDER.z)
	var ax := Vector3(HAND.x * s, HAND.y, HAND.z) - sh
	var h := (p - sh).dot(ax) / ax.length_squared()
	var on_arm := smoothstep(0.03, 0.06, raw) * (1.0 - smoothstep(0.07, 0.13, arm))
	# спереди воротник опущен, чтобы рот был виден
	var cp := p + Vector3(0, (0.090 if coat == "sheep" else 0.062) * smoothstep(0.02, 0.25, -p.z), 0)
	var cuff := smoothstep(0.80, 0.84, h) * on_arm
	var ang := atan2(p.x, p.z)
	match coat:
		"rain":
			t -= 0.012 + 0.006 * cuff
			# длинный подол колоколом
			var rr := lerpf(0.412, 0.365, smoothstep(0.22, 0.46, p.y))
			var bell := -smin(-(Vector2(p.x / 0.94, p.z).length() - rr) * 0.9, -maxf(0.232 - p.y, p.y - 0.46), 0.03)
			t = smin(t, bell - 0.012, 0.06)
			t = smin(t, hood(cp), 0.04)
			if p.z < 0.0:
				t -= 0.007 * (1.0 - smoothstep(0.040, 0.054, absf(p.x))) * smoothstep(0.20, 0.24, p.y) * (1.0 - smoothstep(0.80, 0.83, p.y))
		"sheep":
			t -= 0.016
			var wl := wool(p)
			t -= (0.026 + wl) * cuff
			t -= (0.022 + wl) * smoothstep(0.275, 0.305, p.y) * (1.0 - smoothstep(0.375, 0.420, p.y)) * (1.0 - on_arm)
			if p.z < 0.0:
				t -= (0.014 + wl) * (1.0 - smoothstep(0.040, 0.058, absf(p.x))) * smoothstep(0.30, 0.34, p.y) * (1.0 - smoothstep(0.80, 0.83, p.y))
			t = smin(t, sd_torus(cp, 0.838, 0.262, 0.056) - wl, 0.03)
		"knit":
			t -= 0.010
			var rib := sin(ang * 34.0) * 0.004
			t = smin(t, smin(sd_torus(cp, 0.815, 0.270, 0.036), sd_torus(cp, 0.856, 0.256, 0.032), 0.014) - rib, 0.026)
			t -= (0.012 + rib) * smoothstep(0.280, 0.310, p.y) * (1.0 - smoothstep(0.355, 0.400, p.y)) * (1.0 - on_arm)
			t -= 0.012 * cuff
		"cow":
			t -= 0.020
			t = smin(t, sd_torus(cp, 0.842, 0.256, 0.048), 0.04)
			t -= 0.014 * cuff
			t = lerpf(smin(t, -smin(0.028 - t, 0.040 - absf(p.y - 0.345), 0.04), 0.012), t, on_arm)
		"lab":
			# халат безумного учёного: длинный, белый, распахнут сверху донизу; внутри кофта; отвороты, воротник
			t -= 0.010 + 0.006 * cuff
			t -= 0.008 * smoothstep(0.76, 0.80, h) * (1.0 - smoothstep(0.86, 0.88, h)) * on_arm     # подвёрнутый манжет
			var rl := lerpf(0.428, 0.368, smoothstep(0.20, 0.46, p.y))
			var hem := -smin(-(Vector2(p.x / 0.94, p.z).length() - rl) * 0.9, -maxf(0.200 - p.y, p.y - 0.46), 0.03)
			t = smin(t, hem - 0.010, 0.06)
			# ворот кофты в рубчик
			t = smin(t, sd_torus(cp, 0.826, 0.262, 0.024) - 0.003 * sin(ang * 40.0), 0.02)
			var col_d := sd_torus(cp, 0.808, 0.292, 0.032) + 0.08 * smoothstep(-0.10, -0.22, p.z)
			t = smin(t, col_d, 0.03)
			if p.z < 0.0:
				var v := lab_v(p.y)
				var px := absf(p.x)
				var deep := smoothstep(0.0, 0.06, -p.z)
				t += 0.018 * (1.0 - smoothstep(v - 0.010, v + 0.004, px)) * smoothstep(0.19, 0.23, p.y) * deep
				# толстый край полы по всей длине
				t -= 0.006 * exp(-pow((px - v - 0.012) / 0.010, 2.0)) * smoothstep(0.20, 0.24, p.y) * (1.0 - smoothstep(0.80, 0.84, p.y)) * deep
				var lw := lab_lapel(p.y)
				t -= 0.010 * smoothstep(v - 0.002, v + 0.006, px) * (1.0 - smoothstep(v + lw - 0.008, v + lw + 0.004, px)) * smoothstep(0.50, 0.58, p.y) * (1.0 - smoothstep(0.80, 0.84, p.y)) * deep
				# нашитые карманы: нагрудный и два нижних
				var pk := maxf(absf(p.x - 0.20) - 0.045, absf(p.y - 0.64) - 0.040)
				var lp := maxf(absf(px - 0.235) - 0.065, absf(p.y - 0.33) - 0.050)
				t -= 0.006 * (1.0 - smoothstep(-0.006, 0.0, minf(pk, lp))) * deep
		"dipper", "finn", "ninja", "shaggy", "bart":
			t = shirt_sd(p, t, raw, arm, h, cp, ang, on_arm)
		"anorak":
			t -= 0.013
			t = smin(t, hood(cp), 0.04)
			t = lerpf(smin(t, -smin(0.022 - t, 0.030 - absf(p.y - 0.333), 0.035), 0.012), t, on_arm)
			t -= 0.008 * cuff
			if p.z < 0.0:
				# большой карман-кенгуру с клапаном
				var d := Vector2(maxf(absf(p.x) - 0.150, 0.0), maxf(absf(p.y - 0.475) - 0.050, 0.0)).length() - 0.035
				t -= 0.032 * (1.0 - smoothstep(-0.020, 0.018, d)) * smoothstep(0.0, 0.10, -p.z)
				var fl := Vector2(maxf(absf(p.x) - 0.165, 0.0), maxf(absf(p.y - 0.545) - 0.010, 0.0)).length() - 0.030
				t -= 0.014 * (1.0 - smoothstep(-0.020, 0.016, fl)) * smoothstep(0.0, 0.10, -p.z)
		_:
			t -= puff(p) + 0.010 * cuff
			# пухлый стоячий воротник
			t = smin(t, sd_torus(p, 0.846, 0.252, 0.043), 0.045)
			# резинка куртки идёт по форме тела
			t = lerpf(smin(t, -smin(0.024 - t, 0.034 - absf(p.y - 0.333), 0.035), 0.012), t, on_arm)
			if p.z < 0.0 and p.y > 0.3:
				var o := opening(p)
				# планка молнии чуть выступает, край ворота — пухлый кант
				t -= 0.005 * (1.0 - smoothstep(0.008, 0.026, absf(p.x))) * (1.0 - smoothstep(ZIP_Y - 0.01, ZIP_Y + 0.02, p.y))
				t -= 0.006 * exp(-pow((o + 0.014) / 0.014, 2.0)) * smoothstep(ZIP_Y - 0.02, ZIP_Y + 0.02, p.y)
				t = lerpf(t, maxf(raw - 0.004, t), smoothstep(-0.012, 0.026, o))
	return t

func whole_sd(p: Vector3) -> float:
	var t := torso_sd(p)
	if p.y < 0.6:
		var lg := minf(leg_sd(p, 1.0), leg_sd(p, -1.0))
		if coat in ["dipper", "finn", "bart"]:
			# шорты пошире, внизу отворот; ниже — голая нога
			lg -= 0.008 * smoothstep(0.20, 0.21, p.y) + 0.007 * exp(-pow((p.y - 0.212) / 0.010, 2.0))
		t = smin(t, lg, 0.04)
	return t

func finger_sd(p: Vector3, f: int) -> float:
	var ch: Array = Hand.chain(f)
	var d := 1e9
	var n := ch.size() - 1
	for j in n:
		d = minf(d, sd_cap(p, ch[j], ch[j + 1], lerpf(Hand.R0[f], Hand.R1[f], float(j) / n), lerpf(Hand.R0[f], Hand.R1[f], float(j + 1) / n)))
	return d

func palm_sd(p: Vector3) -> float:
	var d := sd_ell(p, Vector3(0, 0.075, -0.002), Vector3(0.079, 0.066, 0.044))
	d = smin(d, sd_cap(p, Vector3(-0.045, 0.10, 0), Vector3(0.045, 0.10, 0), 0.034, 0.034), 0.03)
	return smin(d, sd_cap(p, Vector3(0, -0.03, 0), Vector3(0, 0.04, 0), 0.054, 0.046), 0.04)

func hand_sdf(p: Vector3) -> float:
	var d := palm_sd(p)
	for f in 4:
		d = smin(d, finger_sd(p, f), 0.016 if f < 3 else 0.028)
	return d

func grad(p: Vector3) -> Vector3:
	var e := 0.0015
	return Vector3(
		sdf.call(p + Vector3(e, 0, 0)) - sdf.call(p - Vector3(e, 0, 0)),
		sdf.call(p + Vector3(0, e, 0)) - sdf.call(p - Vector3(0, e, 0)),
		sdf.call(p + Vector3(0, 0, e)) - sdf.call(p - Vector3(0, 0, e))).normalized()

func net(STEP: float, BMIN: Vector3, BMAX: Vector3) -> void:
	idx = PackedInt32Array()
	verts = PackedVector3Array()
	var nx := int(ceil((BMAX.x - BMIN.x) / STEP)) + 1
	var ny := int(ceil((BMAX.y - BMIN.y) / STEP)) + 1
	var nz := int(ceil((BMAX.z - BMIN.z) / STEP)) + 1
	var field := PackedFloat32Array()
	field.resize(nx * ny * nz)
	for z in nz:
		for y in ny:
			for x in nx:
				field[(z * ny + y) * nx + x] = sdf.call(BMIN + Vector3(x, y, z) * STEP)
	print("поле готово ", nx, "x", ny, "x", nz)

	# surface nets: по вершине в каждой ячейке, где меняется знак
	cell_vert.resize((nx - 1) * (ny - 1) * (nz - 1))
	cell_vert.fill(-1)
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
						var tt := va / (va - vb)
						var ca: Vector3i = corners[e[0]]
						var cb: Vector3i = corners[e[1]]
						acc += Vector3(ca).lerp(Vector3(cb), tt)
						cnt += 1
				var p := BMIN + (Vector3(x, y, z) + acc / cnt) * STEP
				# притягиваем точку к поверхности
				for it in 2:
					var g := grad(p)
					p -= g * sdf.call(p)
				cell_vert[(z * (ny - 1) + y) * (nx - 1) + x] = verts.size()
				verts.append(p)
	print("вершин ", verts.size())

	var cv := func(x: int, y: int, z: int) -> int:
		if x < 0 or y < 0 or z < 0 or x >= nx - 1 or y >= ny - 1 or z >= nz - 1:
			return -1
		return cell_vert[(z * (ny - 1) + y) * (nx - 1) + x]
	var add_quad := func(a: int, b: int, c: int, d: int, outward: Vector3) -> void:
		if a < 0 or b < 0 or c < 0 or d < 0:
			return
		var n := (verts[b] - verts[a]).cross(verts[c] - verts[a])
		if n.dot(outward) > 0.0:
			idx.append_array([a, c, b, a, d, c])
		else:
			idx.append_array([a, b, c, a, c, d])
	for z in nz:
		for y in ny:
			for x in nx:
				var v0: float = field[(z * ny + y) * nx + x]
				if x + 1 < nx:
					var v1: float = field[(z * ny + y) * nx + x + 1]
					if (v0 < 0.0) != (v1 < 0.0):
						add_quad.call(cv.call(x, y - 1, z - 1), cv.call(x, y, z - 1), cv.call(x, y, z), cv.call(x, y - 1, z), Vector3(1 if v0 < 0.0 else -1, 0, 0))
				if y + 1 < ny:
					var v2: float = field[(z * ny + y + 1) * nx + x]
					if (v0 < 0.0) != (v2 < 0.0):
						add_quad.call(cv.call(x - 1, y, z - 1), cv.call(x, y, z - 1), cv.call(x, y, z), cv.call(x - 1, y, z), Vector3(0, 1 if v0 < 0.0 else -1, 0))
				if z + 1 < nz:
					var v3: float = field[((z + 1) * ny + y) * nx + x]
					if (v0 < 0.0) != (v3 < 0.0):
						add_quad.call(cv.call(x - 1, y - 1, z), cv.call(x, y - 1, z), cv.call(x, y, z), cv.call(x - 1, y, z), Vector3(0, 0, 1 if v0 < 0.0 else -1))
	# порядок треугольников проверяем по нормали поля
	for i in range(0, idx.size(), 3):
		var a := verts[idx[i]]
		var b := verts[idx[i + 1]]
		var c := verts[idx[i + 2]]
		var g := grad((a + b + c) / 3.0)
		var n := (b - a).cross(c - a)
		# в Godot лицевая сторона — по часовой стрелке
		if n.dot(g) > 0.0:
			var tmp := idx[i + 1]
			idx[i + 1] = idx[i + 2]
			idx[i + 2] = tmp


## Размыть веса по соседям, чтобы ткань гнулась плавно, а не складкой.
func smooth(w: PackedFloat32Array, n: int) -> PackedFloat32Array:
	for it in n:
		var sum := w.duplicate()
		var cnt := PackedFloat32Array()
		cnt.resize(w.size())
		cnt.fill(1.0)
		for i in range(0, idx.size(), 3):
			for e in 3:
				var a := idx[i + e]
				var b := idx[i + (e + 1) % 3]
				sum[a] += w[b]
				cnt[a] += 1.0
		for i in w.size():
			w[i] = sum[i] / cnt[i]
	return w

func pack(bw: Array, rest: bool, path: String, norms := PackedVector3Array(), arm_from := 1 << 30) -> void:
	var ready := not norms.is_empty()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var cust := PackedFloat32Array()
	for i in verts.size():
		if not ready:
			norms.append(grad(verts[i]))
		# рукава помечены сдвигом на 10 — чтобы шейдер не путал их с курткой
		cust.append_array([verts[i].x + (10.0 * signf(verts[i].x) if i >= arm_from else 0.0), verts[i].y, verts[i].z])
		var w: Dictionary = bw[i]
		var keys := w.keys()
		keys.sort_custom(func(a, b): return w[a] > w[b])
		var tot := 0.0
		for k in mini(4, keys.size()):
			tot += w[keys[k]]
		for k in 4:
			bones.append(keys[k] if k < keys.size() else 0)
			weights.append(w[keys[k]] / tot if k < keys.size() else 0.0)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_BONES] = bones
	arr[Mesh.ARRAY_WEIGHTS] = weights
	arr[Mesh.ARRAY_INDEX] = idx
	var flags := 0
	if rest:
		arr[Mesh.ARRAY_CUSTOM0] = cust
		flags = Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, flags)
	print(path, " треугольников ", idx.size() / 3)
	preload("res://tools/bake_lods.gd").bake(mesh, path)     # сохраняет вместе с упрощёнными копиями

## Тело, ноги и рукава — одна цельная поверхность.
func build_body() -> void:
	sdf = whole_sd
	net(0.0092 if coat == "puffer" else (0.0085 if coat in ["anorak", "lab", "dipper", "finn", "ninja", "shaggy", "bart"] else 0.0105), Vector3(-0.94, -0.04, -0.48), Vector3(0.94, 1.02, 0.44))
	var W := []
	for k in 2:
		var s := -1.0 if k == 0 else 1.0
		var a := PackedFloat32Array()
		for v in verts:
			a.append(smoothstep(-0.02, 0.04, torso_sd(v) - leg_sd(v, s)) if v.y < 0.45 else 0.0)
		W.append(smooth(a, 10))
	for k in 2:
		var s := -1.0 if k == 0 else 1.0
		var sh := Vector3(SHOULDER.x * s, SHOULDER.y, SHOULDER.z)
		var a := PackedFloat32Array()
		for v in verts:
			a.append(smoothstep(0.034, 0.105, base_sd(v)) if v.x * s > 0.24 and v.y > 0.15 and arm_sd(v, s) < 0.11 else 0.0)
		W.append(smooth(a, 8))
	var bw := []
	for i in verts.size():
		var p := verts[i]
		var w := {1: W[0][i], 2: W[1][i]}
		var arms := 0.0
		for k in 2:
			var wa: float = W[2 + k][i]
			if wa < 0.001:
				continue
			arms += wa
			var s := -1.0 if k == 0 else 1.0
			var sh := Vector3(SHOULDER.x * s, SHOULDER.y, SHOULDER.z)
			var hd := Vector3(HAND.x * s, HAND.y, HAND.z)
			var h := clampf((p - sh).dot(hd - sh) / (hd - sh).length_squared(), 0.0, 1.0)
			# мягкие веса на три соседние кости: рукав гнётся без складок, как резинка
			var f := h * ARM_BONES - 0.5
			var c := roundi(f)
			var u := f - c
			for q in 3:
				var bi := 3 + k * ARM_BONES + clampi(c + q - 1, 0, ARM_BONES - 1)
				var wq: float = [0.5 * (0.5 - u) * (0.5 - u), 0.75 - u * u, 0.5 * (0.5 + u) * (0.5 + u)][q]
				w[bi] = w.get(bi, 0.0) + wq * wa
		w[0] = maxf(0.0, 1.0 - W[0][i] - W[1][i] - arms)
		bw.append(w)
	pack(bw, true, OUT if coat == "puffer" else "res://characters/hero_body_%s.res" % coat)

func build_hand() -> void:
	var bw := []
	for p in verts:
		var dp := palm_sd(p)
		var best := 0
		var bd := 1e9
		for f in 4:
			var q := finger_sd(p, f)
			if q < bd:
				bd = q
				best = f
		var ch: Array = Hand.chain(best)
		# расстояние вдоль пальца
		var at := 0.0
		var near := 1e9
		var acc := 0.0
		for j in ch.size() - 1:
			var ab: Vector3 = ch[j + 1] - ch[j]
			var hh: float = (p - ch[j]).dot(ab) / ab.length_squared()
			if j > 0:
				hh = maxf(hh, 0.0)
			if j < ch.size() - 2:
				hh = minf(hh, 1.0)
			var dd: float = (p - ch[j] - ab * hh).length()
			if dd < near:
				near = dd
				at = acc + hh * ab.length()
			acc += ab.length()
		var w := {}
		var prev := 0
		var rem := smoothstep(-0.02, 0.012, dp - bd)      # принадлежность пальцу
		w[0] = 1.0 - rem
		acc = 0.0
		for j in ch.size() - 1:
			var ln: float = (ch[j + 1] - ch[j]).length()
			var up := smoothstep(acc - 0.016, acc + 0.016, at)
			var bone: int = Hand.bone(best, j)
			w[prev] = w.get(prev, 0.0) + rem * (1.0 - up)
			rem *= up
			prev = bone
			acc += ln
		w[prev] = w.get(prev, 0.0) + rem
		bw.append(w)
	pack(bw, false, OUT_HAND % "r")
	# левая — зеркальная
	for i in verts.size():
		verts[i].z = -verts[i].z
	for i in range(0, idx.size(), 3):
		var t := idx[i + 1]
		idx[i + 1] = idx[i + 2]
		idx[i + 2] = t
	var base := sdf
	sdf = func(p: Vector3) -> float: return base.call(Vector3(p.x, p.y, -p.z))
	pack(bw, false, OUT_HAND % "l")

## После -- можно назвать, что строить: rain knit ... (без имён — всё).
func _init() -> void:
	var only := OS.get_cmdline_user_args()
	for c: String in COATS:
		if only.is_empty() or c in only:
			coat = c
			build_body()
	if not only.is_empty():
		quit()
		return
	sdf = hand_sdf
	net(0.0058, Vector3(-0.15, -0.1, -0.1), Vector3(0.19, 0.31, 0.14))
	build_hand()
	quit()
