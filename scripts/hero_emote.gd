extends RefCounted
## Жесты героя (колесо эмоций, клавиша R). Только математика поз, музыка танца и звук хлопка: сам герой — hero.gd, колесо — emote_wheel.gd.
## Координаты кисти — от плеча «зеркально»: x — наружу, y — вверх, z — вперёд (для левой руки x отражается).
## fp — свой герой от первого лица: кисти там, где их видно из глаз (камера у правого плеча: −0.315, +0.225, +0.30). Любая кисть не дальше 0.58 от плеча (рука в покое 0.585).

const IDS := ["wave", "point", "dance", "clap", "shrug", "come", "thumb", "facepalm"]
const NAMES := {"wave": "Помахать", "point": "Показать", "dance": "Танец", "clap": "Хлопать", "shrug": "Не знаю", "come": "Иди сюда", "thumb": "Класс", "facepalm": "Фейспалм"}
const DUR := {"wave": 2.4, "point": 3.0, "dance": 5.2, "clap": 2.6, "shrug": 2.2, "come": 2.4, "thumb": 2.0, "facepalm": 2.6}
const BPM := 120.0             # танец: доля = 0.5 с, фраза 8 долей = 4 с
const CLAP_T := [0.5, 0.96, 1.42, 1.88, 2.34]     # когда ладони соприкасаются (хлопок), с

static func valid(id: Variant) -> bool:
	return id is String and id in IDS

static func dur(id: String) -> float:
	return DUR.get(id, 2.0)

static func _mk(h: Vector3, bow: Vector3, palm: Vector3, fing: Vector3, curl: float, shape := [], k := 180.0, c := 14.0) -> Dictionary:
	return {"on": true, "h": h, "bow": bow, "palm": palm, "fing": fing, "curl": curl, "shape": shape, "k": k, "c": c}

## Плавная ломаная по ключам [[время, Vector3], ...] (между ключами smoothstep).
static func _kf(t: float, ks: Array) -> Vector3:
	if t <= ks[0][0]:
		return ks[0][1]
	for i in ks.size() - 1:
		if t < ks[i + 1][0]:
			return (ks[i][1] as Vector3).lerp(ks[i + 1][1], smoothstep(ks[i][0], ks[i + 1][0], t))
	return ks[ks.size() - 1][1]

## Насколько сомкнуты ладони при хлопке: 0 — раскрыты, 1 — соприкоснулись (сжатие 0.08 с с ускорением, касание 0.04 с, раскрытие 0.25 с).
static func clap_k(t: float) -> float:
	var v := 0.0
	for tc: float in CLAP_T:
		var dt := t - tc
		if dt > -0.08 and dt < 0.0:
			var u := (dt + 0.08) / 0.08
			v = maxf(v, u * u)
		elif dt >= 0.0 and dt < 0.07:
			v = 1.0
		elif dt >= 0.07 and dt < 0.32:
			var u := (dt - 0.07) / 0.25
			v = maxf(v, 1.0 - sin(u * PI * 0.5))
	return v

## Приседание танца: резко вниз на доле (0.1 с), потом медленно вверх. 0…0.6
static func _crouch(b: float) -> float:
	var g := fposmod(b + 0.2, 1.0)
	return 0.6 * (smoothstep(0.0, 0.2, g) if g < 0.2 else 1.0 - smoothstep(0.2, 1.0, g))

## Поза одной руки: side +1 правая, -1 левая; look — куда смотрит игрок (в системе тела, z вперёд).
## Все точки h — не дальше 0.58 от плеча; bow — только куда смотрит «локоть» (длину руки держит hero.gd::_emote_arm).
static func pose(id: String, t: float, side: float, look: Vector3, fp := false) -> Dictionary:
	match id:
		"wave":
			if side > 0.0:
				# замах вниз, подъём с перелётом, ладонь к зрителю, машет кистью (запястьем), в конце опускает
				var top := Vector3(-0.05, 0.10, 0.70) if fp else Vector3(0.28, 0.42, 0.22)
				var h := _kf(t, [[0.0, Vector3(0.2, 0.0, 0.2)], [0.2, Vector3(0.2, -0.05, 0.22)], [0.45, top], [1.9, top], [2.4, Vector3(0.15, -0.2, 0.15)]])
				var wag := sin(TAU * 2.2 * t)
				h.x += 0.03 * sin(TAU * 2.2 * (t - 0.05)) * smoothstep(0.45, 0.6, t)
				return _mk(h, Vector3(0.6, -0.8, 0.0), Vector3(0, 0, 1), Vector3(wag * 0.6 * smoothstep(0.4, 0.6, t), 1.0, 0.0), 0.0, [], 150.0, 13.0)
		"point":
			var chest := Vector3(0.05, 0.05, 0.25)
			if side > 0.0:
				# кисть к груди, выброс вперёд с перелётом, удержание и два тычка
				var l := 0.54 + 0.04 * smoothstep(0.15, 0.27, t) * (1.0 - smoothstep(0.27, 0.45, t))
				l += 0.03 * exp(-pow((t - 0.9) / 0.07, 2.0)) + 0.03 * exp(-pow((t - 1.3) / 0.07, 2.0))
				var h := chest.lerp(look.normalized() * l, smoothstep(0.15, 0.27, t))
				if fp:
					h.y += 0.12      # от первого лица палец иначе смотрит в траву
				return _mk(h, Vector3(0.6, -0.8, 0), Vector3(-0.7, -0.7, 0), look, 1.0, [1.0, 1.0, 0.0, 0.35], 260.0, 20.0)
			return _mk(Vector3(0.05, -0.30, 0.10), Vector3(1.0, -0.2, -0.2), Vector3(-1, 0, 0.3), Vector3(0, 1, 0.3), 0.5)
		"dance":
			return _motor(t, side, fp)
		"clap":
			var k := clap_k(t)
			var x := lerpf(-0.12, -0.29, k) if fp else lerpf(-0.12, -0.30, k)
			var y := (0.0 if fp else -0.24) + (0.03 if side > 0.0 else 0.0)
			return _mk(Vector3(x, y, 0.70 if fp else 0.45), Vector3(0.8, -0.5, 0.1), Vector3(-0.8, 0, -0.6) if fp else Vector3(-1, 0, 0), Vector3(0, 1, 0.3) if fp else Vector3(0, 0.4, 1), lerpf(0.05, 0.15, k), [], 700.0, 40.0)
		"shrug":
			var hold := Vector3(-0.05, 0.0, 0.65) if fp else Vector3(0.30, -0.10, 0.35)
			hold.y += 0.04 * exp(-pow((t - 0.9) / 0.1, 2.0))        # одно подпрыгивание кистей
			var h := _kf(t, [[0.0, Vector3(0.10, -0.40, 0.10)], [0.25, hold], [1.6, hold], [2.1, Vector3(0.15, -0.45, 0.05)]])
			return _mk(h, Vector3(0.5, -0.8, -0.1), Vector3(0, 0.6, -0.8) if fp else Vector3(0, 1, 0.2), Vector3(0.2, 0.2, 1) if fp else Vector3(0.7, 0, 0.7), 0.0, [], 200.0, 14.0)
		"come":
			if side > 0.0:
				# «иди сюда»: рука вперёд, три рывка к себе (быстро), назад медленно; пальцы сгибаются чуть раньше кисти
				var fw := Vector3(-0.10, 0.0, 0.72) if fp else Vector3(0.12, 0.05, 0.48)
				var nr := Vector3(-0.10, 0.05, 0.55) if fp else Vector3(0.10, 0.12, 0.25)
				var rest := Vector3(0.2, -0.2, 0.2)
				var h: Vector3
				if t < 0.3:
					h = _kf(t, [[0.0, rest], [0.1, rest + Vector3(0, -0.03, 0)], [0.3, fw]])
				elif t < 1.8:
					h = fw.lerp(nr, _come_a(t))
				elif t < 2.0:
					h = fw
				else:
					h = fw.lerp(rest, smoothstep(2.0, 2.4, t))
				var cu := lerpf(0.05, 0.85, _come_a(t + 0.05)) if (t >= 0.3 and t < 1.8) else 0.05
				return _mk(h, Vector3(0.6, -0.8, 0.0), Vector3(0, 1, 0.15), Vector3(0, 0.25, 1), cu, [], 300.0, 24.0)
		"thumb":
			var wp := Vector3(-0.12, 0.05, 0.70) if fp else Vector3(0.30, -0.08, 0.40)
			if side > 0.0:
				var fistp := Vector3(0.10, 0.0, 0.20)
				var h := _kf(t, [[0.0, fistp], [0.15, fistp], [0.35, wp], [1.6, wp], [2.0, Vector3(0.2, -0.2, 0.2)]])
				h.y += 0.04 * exp(-pow((t - 0.9) / 0.1, 2.0))
				var th := 1.0 - smoothstep(0.30, 0.38, t)         # большой выскакивает из кулака
				return _mk(h, Vector3(0.6, -0.8, 0.0), Vector3(-1, 0, 0), Vector3(0, 0.75, 0.66), 1.0, [1.0, 1.0, 1.0, th], 260.0, 15.0)
			return _mk(Vector3(0.28, -0.18, 0.05), Vector3(0.5, -0.15, 0.0), Vector3(-1, 0, 0), Vector3(0, -0.3, 1), 0.8)
		"facepalm":
			if side > 0.0:
				var wr := Vector3(-0.18, 0.16, 0.66) if fp else Vector3(-0.30, 0.08, 0.24)
				var h := _kf(t, [[0.0, Vector3(0.2, -0.2, 0.2)], [0.25, Vector3(0.05, 0.0, 0.30)], [0.55, wr], [1.9, wr], [2.2, wr + Vector3(0, -0.10, 0)], [2.6, Vector3(0.15, -0.45, 0.05)]])
				if fp:
					h.z += 0.04 * exp(-pow((t - 0.6) / 0.05, 2.0))      # «шлёп»: ладонь на миг ближе к камере
					return _mk(h, Vector3(1.0, -0.6, -0.2), Vector3(0, 0, -1), Vector3(-0.3, 1.0, 0.0), 0.1, [], 300.0, 22.0)
				return _mk(h, Vector3(0.6, -0.8, 0.2), Vector3(0, 0, -1), Vector3(-0.1, 1.0, -0.25), 0.1, [], 300.0, 22.0)
	return {"on": false}

## «Иди сюда»: 0 — рука «вперёд», 1 — «к себе». Три цикла по 0.5 с с 0.3 с: рывок к себе 0.18 с с ускорением, пауза 0.05, назад 0.27 с с замедлением.
static func _come_a(t: float) -> float:
	var u := fposmod(t - 0.3, 0.5)
	if u < 0.18:
		return pow(u / 0.18, 2.0)
	if u < 0.23:
		return 1.0
	var v := (u - 0.23) / 0.27
	return pow(1.0 - v, 2.0)

## Танец «Моторчик» 5.2 с: кулачки, «моторчик», ладошки-пружинки, замах, прыжок «та-дам».
static func _motor(t: float, side: float, fp: bool) -> Dictionary:
	var i := 1 if fp else 0
	var pre: Vector3 = [Vector3(0.0, -0.05, 0.30), Vector3(-0.05, 0.02, 0.40)][i]
	var cen: Vector3 = [Vector3(-0.12, -0.02 + 0.04 * side, 0.40), Vector3(-0.20, 0.0, 0.68)][i]
	var up: Vector3 = [Vector3(0.18, 0.38, 0.30), Vector3(-0.05, 0.15, 0.68)][i]
	var low: Vector3 = [Vector3(0.25, -0.10, 0.35), Vector3(0.0, -0.05, 0.68)][i]
	var cross: Vector3 = [Vector3(-0.20, -0.30, 0.30), Vector3(-0.15, -0.02, 0.45)][i]
	var vee: Vector3 = [Vector3(0.30, 0.45, 0.15), Vector3(-0.11, 0.02, 0.68)][i]
	var ph := PI if side < 0.0 else 0.0
	var h: Vector3
	var motor := func(tt: float) -> Vector3:
		var phi := TAU * (tt - 0.5) / 0.5 + ph
		var sh := 1.0 - 2.0 * smoothstep(1.4, 1.6, tt)
		return cen + Vector3(0.06 * sh * side, 0.06 * sin(phi), 0.06 * cos(phi))
	# ладошки-пружинки: правая вверх/левая вниз, наоборот, снова правая вверх (по доле на 2.5–4.0)
	var spring := func(tt: float) -> Vector3:
		var n := clampi(int(floor((tt - 2.5) / 0.5)), 0, 2)
		var is_up := (n % 2 == 0) == (side > 0.0)
		var cur: Vector3 = up if is_up else low
		var prv: Vector3
		if n == 0:
			prv = motor.call(2.5)
		else:
			prv = low if is_up else up
		return prv.lerp(cur, smoothstep(0.0, 0.15, tt - 2.5 - 0.5 * n))
	if t < 0.4:
		h = pre
	elif t < 0.5:
		h = pre.lerp(motor.call(0.5), smoothstep(0.4, 0.5, t))
	elif t < 2.5:
		h = motor.call(t)
	elif t < 4.0:
		h = spring.call(t)
	elif t < 4.45:
		h = (spring.call(3.999) as Vector3).lerp(cross, smoothstep(4.0, 4.15, t))
	elif t < 4.75:
		h = cross.lerp(vee, smoothstep(4.45, 4.55, t))
	else:
		h = vee
	# параметры кисти по фазам (границы 0.45, 2.55, 4.05, 4.5), на стыке плавно
	var ps := [
		[Vector3(0, 0, -1), Vector3(0, 1, 0.3), 0.9, Vector3(1, -0.5, 0)],
		[Vector3(0, -1, 0), Vector3(-1, 0, 0.3), 0.9, Vector3(1, -0.6, 0)],
		[Vector3(0, 0.1, 1), Vector3(0.2 + 0.35 * sin(TAU * 6.0 * t), 1, 0), 0.0, Vector3(0.7, -0.7, 0)],
		[Vector3(0, 0, -1), Vector3(-0.6, -0.8, 0), 0.7, Vector3(1, -0.5, 0)],
		[Vector3(0, 0.2, 1), Vector3(0.4, 1, 0), 0.0, Vector3(1, -0.2, 0)]]
	var bnd := [0.45, 2.55, 4.05, 4.5]
	var cur: Array = ps[0]
	for j in 4:
		var u := smoothstep(bnd[j] - 0.05, bnd[j] + 0.05, t)
		if u > 0.0:
			var a: Array = ps[j]
			var b: Array = ps[j + 1]
			cur = [(a[0] as Vector3).lerp(b[0], u), (a[1] as Vector3).lerp(b[1], u), lerpf(a[2], b[2], u), (a[3] as Vector3).lerp(b[3], u)]
	var kk := 220.0 if t >= 4.45 else 300.0
	var cc := 16.0 if t >= 4.45 else 24.0
	return _mk(h, cur[3], cur[0], cur[1], cur[2], [], kk, cc)

## Тело: [нога Л, нога П, наклон вбок, наклон (минус — вперёд), подскок (м), голова вбок, поворот корпуса, присед 0…1, кивок головы (плюс — вниз)]
static func body(id: String, t: float, look := Vector3.FORWARD) -> Array:
	match id:
		"dance":
			return _motor_body(t)
		"wave":
			var k := smoothstep(0.2, 0.45, t) * (1.0 - smoothstep(1.9, 2.4, t))
			return [0.0, 0.0, -0.04 * exp(-pow((t - 0.1) / 0.1, 2.0)), 0.0, 0.01 * absf(sin(TAU * 2.2 * t)) * k, 0.1 * k, 0.0, 0.0, 0.0]
		"point":
			var k := smoothstep(0.15, 0.27, t) * (1.0 - smoothstep(2.6, 3.0, t))
			var nod := 0.15 * exp(-pow((t - 0.25) / 0.08, 2.0))
			return [0.0, 0.0, 0.0, 0.08 * k, 0.0, 0.0, -0.5 * atan2(look.x, look.z) * k, 0.0, nod]
		"clap":
			var cl := clap_k(t)
			return [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.03 * cl, 0.08 * cl]
		"shrug":
			var k := smoothstep(0.0, 0.25, t) * (1.0 - smoothstep(1.6, 2.1, t))
			return [0.0, 0.0, 0.0, 0.05 * k, 0.03 * k, 0.12 * k, 0.0, 0.3 * k, 0.12 * k]
		"come":
			var k := smoothstep(0.0, 0.3, t) * (1.0 - smoothstep(2.0, 2.4, t))
			var back := 0.0
			if t >= 0.3 and t < 1.8:
				back = smoothstep(0.0, 0.05, fposmod(t - 0.3, 0.5) - 0.23) * (1.0 - smoothstep(0.42, 0.5, fposmod(t - 0.3, 0.5)))
			return [0.0, 0.0, 0.0, 0.04 * back, 0.0, 0.10 * k, 0.0, 0.0, -0.08 * back]
		"thumb":
			var nod := 0.12 * exp(-pow((t - 0.38) / 0.08, 2.0))
			var k := smoothstep(0.15, 0.4, t) * (1.0 - smoothstep(1.6, 2.0, t))
			return [0.0, 0.0, 0.0, 0.04 * k, 0.0, 0.08 * k, 0.0, 0.0, nod]
		"facepalm":
			var n1 := -0.08 * smoothstep(0.0, 0.1, t) * (1.0 - smoothstep(0.15, 0.3, t))
			var n2 := 0.18 * smoothstep(0.55, 0.75, t) * (1.0 - smoothstep(2.0, 2.5, t))
			var cr := 0.25 * smoothstep(0.5, 0.7, t) * (1.0 - smoothstep(2.0, 2.5, t))
			cr += 0.15 * sin(clampf((t - 0.7) / 1.2, 0.0, 1.0) * PI) * smoothstep(0.7, 0.9, t)     # вздох
			return [0.0, 0.0, 0.0, -0.06 * smoothstep(0.5, 0.7, t) * (1.0 - smoothstep(2.0, 2.5, t)), 0.0, 0.0, 0.0, cr, n1 + n2]
	return [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]

static func _motor_body(t: float) -> Array:
	var cr := 0.0
	var side := 0.0
	var roll := 0.0
	var nod := 0.0
	var twist := 0.0
	var lean := 0.0
	var hop := 0.0
	var tl := 0.0
	var tr := 0.0
	var crb := func(tt: float) -> float:        # присед на доле: вниз 0.1 с, вверх 0.4 с (0…0.5)
		return _crouch((tt - 0.5) / 0.5) * 0.5 / 0.6
	if t < 0.45:
		cr = 0.8 * pow(clampf(t / 0.4, 0.0, 1.0), 2.0)
		lean = -0.06
		nod = 0.15
	elif t < 2.55:
		var u := smoothstep(0.4, 0.55, t)
		cr = lerpf(0.8, crb.call(t), u)
		var sh := func(tt: float) -> float: return 1.0 - 2.0 * smoothstep(1.4, 1.6, tt)
		side = 0.12 * sh.call(t) * u
		roll = -0.08 * sh.call(t - 0.1)
		nod = 0.10 * crb.call(t - 0.06) / 0.5
		tl = 0.3 * exp(-pow((t - 1.55) / 0.08, 2.0))
		lean = -0.06 * (1.0 - u)
	elif t < 4.05:
		var n := clampi(int(floor((t - 2.5) / 0.5)), 0, 2)
		var dirn := -1.0 if n % 2 == 0 else 1.0      # к поднятой руке: правая (чётные доли) — вправо
		var g := fposmod(t - 2.5, 0.5) / 0.5
		twist = 0.25 * dirn * smoothstep(0.0, 0.3, g)
		roll = 0.12 * dirn * smoothstep(0.0, 0.5, g)
		hop = 0.03 * absf(sin(PI * g))
		var tap: float = 0.3 * exp(-pow(g / 0.15, 2.0))
		if n % 2 == 0:
			tr = tap
		else:
			tl = tap
		nod = 0.05
	elif t < 4.45:
		var u := smoothstep(4.0, 4.3, t)
		cr = u
		lean = -0.10 * u
		nod = 0.2 * u
	elif t < 4.85:
		if t < 4.75:
			hop = 0.12 * sin(PI * (t - 4.45) / 0.3)
			cr = 0.0
		else:
			cr = 0.4 * sin(PI * (t - 4.75) / 0.1)
		nod = -0.12
		lean = 0.05
	else:
		var u := smoothstep(4.85, 5.2, t)
		nod = -0.12 * (1.0 - u)
		lean = 0.05 * (1.0 - u)
	return [tl, tr, side, lean, hop, roll, twist, cr, nod]
