extends RefCounted
## Жесты героя (колесо эмоций, клавиша R). Только математика поз, музыка танца и звук хлопка: сам герой — hero.gd, колесо — emote_wheel.gd.
## Координаты кисти — от плеча «зеркально»: x — наружу, y — вверх, z — вперёд (для левой руки x отражается).
## fp — свой герой от первого лица: кисти ближе к центру кадра (камера у правого плеча: −0.315, +0.225, +0.30), z ≥ 0.65.

const IDS := ["wave", "point", "dance", "clap", "shrug", "hug"]
const NAMES := {"wave": "Помахать", "point": "Показать", "dance": "Танец", "clap": "Хлопать", "shrug": "Не знаю", "hug": "Обнять"}
const DUR := {"wave": 2.4, "point": 3.0, "dance": 600.0, "clap": 2.6, "shrug": 2.2, "hug": 3.4}
const BPM := 120.0             # танец и мелодия: доля = 0.5 с, фраза 8 долей = 4 с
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
static func pose(id: String, t: float, side: float, look: Vector3, fp := false) -> Dictionary:
	match id:
		"wave":
			if side > 0.0:
				# замах вниз, подъём с перелётом, ладонь к зрителю, машет кистью (запястьем), в конце опускает
				var top := Vector3(-0.05, 0.30, 0.85) if fp else Vector3(0.30, 0.50, 0.30)
				var h := _kf(t, [[0.0, Vector3(0.25, 0.0, 0.25)], [0.2, Vector3(0.25, -0.05, 0.28)], [0.45, top], [1.9, top], [2.4, Vector3(0.2, -0.2, 0.2)]])
				var wag := sin(TAU * 2.2 * t)
				h.x += 0.04 * sin(TAU * 2.2 * (t - 0.05)) * smoothstep(0.45, 0.6, t)
				return _mk(h, Vector3(0.25, -0.25, 0.0), Vector3(0, 0, 1), Vector3(wag * 0.6 * smoothstep(0.4, 0.6, t), 1.0, 0.0), 0.0, [], 150.0, 13.0)
		"point":
			var chest := Vector3(0.05, 0.05, 0.25)
			if side > 0.0:
				# кисть к груди, выброс вперёд с перелётом, удержание и два тычка
				var l := 1.0 + 0.08 * smoothstep(0.15, 0.27, t) * (1.0 - smoothstep(0.27, 0.45, t))
				l += 0.06 * exp(-pow((t - 0.9) / 0.07, 2.0)) + 0.06 * exp(-pow((t - 1.3) / 0.07, 2.0))
				var h := chest.lerp(look.normalized() * l, smoothstep(0.15, 0.27, t))
				if fp:
					h.y += 0.12      # от первого лица палец иначе смотрит в траву
				return _mk(h, Vector3(0.08, -0.14, 0), Vector3(-0.7, -0.7, 0), look, 1.0, [1.0, 1.0, 0.0, 0.35], 260.0, 20.0)
			return _mk(Vector3(0.05, -0.30, 0.10), Vector3(0.25, -0.10, -0.10), Vector3(-1, 0, 0.3), Vector3(0, 1, 0.3), 0.5)
		"dance":
			var b := t * BPM / 60.0
			var c := fposmod(b, 8.0)
			var waist := Vector3(0.28, -0.18, 0.05)
			var disco := Vector3(0.45, 0.50, 0.40)
			var up := Vector3(0.14, 0.22, 0.85) if fp else Vector3(0.20, 0.50, 0.45)
			var clap := Vector3(-0.30, 0.08, 0.85) if fp else Vector3(-0.40, 0.0, 0.55)
			var tada := Vector3(0.12, 0.12, 0.85) if fp else Vector3(0.55, 0.25, 0.40)
			var ks: Array
			if side > 0.0:
				ks = [[0.0, disco], [0.6, disco], [1.0, waist], [3.9, waist], [4.0, up], [5.9, up], [6.0, clap], [6.8, clap], [7.05, tada], [7.9, tada], [8.0, disco]]
			else:
				ks = [[0.0, waist], [1.9, waist], [2.0, disco], [2.6, disco], [3.0, waist], [3.9, waist], [4.0, up], [5.9, up], [6.0, clap], [6.8, clap], [7.05, tada], [7.9, tada], [8.0, waist]]
			var h := _kf(c, ks)
			h.x += 0.10 * sin(TAU * (c - 4.0)) * smoothstep(4.0, 4.3, c) * (1.0 - smoothstep(5.7, 6.0, c))     # руки вверху машут
			var cw := smoothstep(5.8, 6.1, c) * (1.0 - smoothstep(6.8, 7.05, c))
			var palm := Vector3(0, 0.3, 1).lerp(Vector3(-1, 0, 0), cw)
			var fing := Vector3(0.3, 1, 0).lerp(Vector3(0, 0.8, 1), cw)
			var wk := clampf(-h.y / 0.2, 0.0, 1.0)         # рука у пояса: ладонь к телу, пальцы вниз-вперёд
			palm = palm.lerp(Vector3(-1, 0, 0), wk)
			fing = fing.lerp(Vector3(0, -0.3, 1), wk)
			return _mk(h, Vector3(lerpf(0.30, 0.50, wk), -0.15, 0), palm, fing, lerpf(0.2, 0.8, wk), [], 420.0, 30.0)
		"clap":
			var k := clap_k(t)
			var x := lerpf(0.05, -0.30, k) if fp else lerpf(-0.16, -0.40, k)      # (кисть на деле шире цели на ~7 см: запястье за костью)
			var y := (-0.05 if fp else -0.05) + (0.03 if side > 0.0 else 0.0)
			return _mk(Vector3(x, y, 0.70 if fp else 0.55), Vector3(0.30, -0.10, 0.05), Vector3(-0.8, 0, -0.6) if fp else Vector3(-1, 0, 0), Vector3(0, 1, 0.3) if fp else Vector3(0, 0.8, 1), lerpf(0.05, 0.15, k), [], 700.0, 40.0)
		"shrug":
			var k := smoothstep(0.0, 0.25, t) * (1.0 - smoothstep(1.6, 2.1, t))
			var hold := Vector3(0.15, 0.10, 0.85) if fp else Vector3(0.30, -0.10, 0.35)
			hold.y += 0.04 * exp(-pow((t - 0.9) / 0.1, 2.0))        # одно подпрыгивание кистей
			var h := _kf(t, [[0.0, Vector3(0.10, -0.40, 0.10)], [0.25, hold], [1.6, hold], [2.1, Vector3(0.15, -0.45, 0.05)]])
			return _mk(h, Vector3(0.10, -0.20, -0.05), Vector3(0, 0.6, -0.8) if fp else Vector3(0, 1, 0.2), Vector3(0.2, 0.2, 1) if fp else Vector3(0.7, 0, 0.7), 0.0, [], 200.0, 14.0)
		"hug":
			var closed := Vector3(-0.22, 0.0, 0.85) if fp else Vector3(-0.33, -0.58, 0.62)
			var open := Vector3(0.55, 0.15, 0.62) if fp else Vector3(0.70, 0.20, 0.25)
			var arc := Vector3(0.55, 0.10, 0.60)
			var h := _kf(t, [[0.0, open], [0.4, open], [0.6, arc], [0.8, closed], [3.0, closed], [3.4, Vector3(0.60, 0.15, 0.30)]])
			h.x += 0.04 * sin(TAU * 0.8 * (t - 1.0)) * smoothstep(1.0, 1.3, t) * (1.0 - smoothstep(2.6, 2.8, t))
			var cl := smoothstep(0.4, 0.8, t)
			var palm := Vector3(0, 0, 1).lerp(Vector3(-0.6, 0, -0.8), cl)
			return _mk(h, Vector3(0.40, 0.05, 0.15), palm, Vector3(0.3, 0.3, 1).lerp(Vector3(0, 0.0, 1), cl), lerpf(0.0, 0.3, cl), [], 220.0, 15.0)
	return {"on": false}

## Тело: [нога Л, нога П, наклон вбок, наклон (минус — вперёд), подскок (м), голова вбок, поворот корпуса, присед 0…1, кивок головы (плюс — вниз)]
static func body(id: String, t: float, look := Vector3.FORWARD) -> Array:
	match id:
		"dance":
			var b := t * BPM / 60.0
			var c := fposmod(b, 8.0)
			var cr := _crouch(b)
			var nod := _crouch(b - 0.12) / 0.6
			var tap_l := 0.35 * sin(PI * (c - 2.0)) if (c >= 2.0 and c < 3.0) else 0.0       # ножка-тап на долях 3 и 7
			var tap_r := 0.35 * sin(PI * (c - 6.0)) if (c >= 6.0 and c < 7.0) else 0.0
			var twist := 0.3 * sin(PI * (c - 4.0)) if (c >= 4.0 and c < 6.0) else 0.0
			var hop := 0.06 * (1.0 - cr / 0.6) + (0.06 * sin(PI * (c - 7.0)) if c >= 7.0 else 0.0)
			return [tap_l, tap_r, 0.15 * sin(PI * b), 0.0, hop, 0.12 * sin(PI * b + 0.5), twist, cr, 0.12 * nod]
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
		"hug":
			var open_k := smoothstep(0.0, 0.2, t) * (1.0 - smoothstep(0.4, 0.8, t))
			var sq := smoothstep(0.8, 0.9, t) * (1.0 - smoothstep(1.0, 1.3, t))
			var sw := smoothstep(1.0, 1.3, t) * (1.0 - smoothstep(2.6, 2.8, t))
			var rel := 1.0 - smoothstep(2.8, 3.3, t)
			var side := 0.12 * sin(TAU * 0.8 * (t - 1.0)) * sw
			var roll := 0.2 * sq * rel - 0.15 * sin(TAU * 0.8 * (t - 1.1)) * sw
			return [0.0, 0.0, side, 0.08 * open_k * 1.0 - 0.05 * smoothstep(0.6, 1.0, t) * rel, 0.0, roll, 0.0, 0.3 * sq, -0.05 * open_k]
	return [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]

## Тихий мягкий шум (для хлопка и тарелки).
static func _noise(buf: PackedFloat32Array, n: int, start: float, rate: int, len: float, amp: float, decay: float, hp := true, seed := 1) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var prev := 0.0
	var s0 := int(start * rate)
	for j in int(len * rate):
		var u := float(j) / (len * rate)
		var w := rng.randf_range(-1.0, 1.0)
		buf[(s0 + j) % n] += ((w - prev) if hp else w) * exp(-u * decay) * amp
		prev = w

## Весёлая мелодия танца: 8 долей по 0.5 с = 4 с по кругу. Акцент на 1, хлопок на 7, «бряк» на 8 (звук синтезируем, как остальные).
static var _mus: AudioStreamWAV
static func music() -> AudioStreamWAV:
	if _mus != null:
		return _mus
	var rate := 22050
	var beat := 60.0 / BPM
	var n := int(rate * beat * 8.0)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in 8:     # бочка на каждой доле, на первой сильнее
		var s0 := int(i * beat * rate)
		var ph := 0.0
		for j in int(0.2 * rate):
			var u := float(j) / (0.2 * rate)
			ph += TAU * lerpf(120.0, 45.0, minf(u * 3.0, 1.0)) / rate
			buf[(s0 + j) % n] += sin(ph) * exp(-u * 5.0) * (0.8 if i == 0 else 0.5)
	for i in 8:     # тарелка между долями
		_noise(buf, n, (i + 0.5) * beat, rate, 0.05, 0.12, 6.0, true, 4 + i)
	_noise(buf, n, 6.0 * beat, rate, 0.09, 0.55, 28.0, false, 99)      # хлопок на 7-й доле
	_noise(buf, n, 7.0 * beat, rate, 0.45, 0.32, 5.0, true, 77)        # «бряк» на 8-й
	var bass := [130.8, 130.8, 130.8, 130.8, 174.6, 174.6, 196.0, 196.0]
	for i in 8:
		var s0 := int(i * beat * rate)
		for j in int(0.42 * rate):
			var u := float(j) / (0.42 * rate)
			var x := float(j) / rate
			buf[(s0 + j) % n] += (sin(TAU * bass[i] * x) + 0.3 * sin(TAU * bass[i] * 2.0 * x)) * exp(-u * 4.5) * 0.28
	for f: float in [523.25, 659.25, 783.99]:     # «бряк»: до-мажорный аккорд
		var s0 := int(7.0 * beat * rate)
		for j in int(0.45 * rate):
			var u := float(j) / (0.45 * rate)
			buf[(s0 + j) % n] += sin(TAU * f * float(j) / rate) * exp(-u * 4.0) * 0.14
	var lead := [659.25, 783.99, 880.0, 783.99, 659.25, 783.99, 1046.5, 783.99, 880.0, 783.99, 659.25, 587.33, 659.25, 783.99, 587.33, 523.25]
	for i in 14:     # последняя доля занята аккордом
		var s0 := int(i * beat * 0.5 * rate)
		for j in int(0.3 * rate):
			var u := float(j) / (0.3 * rate)
			var x := float(j) / rate
			var e := exp(-u * 6.0) * smoothstep(0.0, 0.02, u)
			buf[(s0 + j) % n] += (sin(TAU * lead[i] * x) + 0.35 * sin(TAU * lead[i] * 2.0 * x) + 0.1 * sin(TAU * lead[i] * 3.0 * x)) * e * 0.20
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		data.encode_s16(i * 2, int(clampf(buf[i], -0.9, 0.9) * 30000.0))
	_mus = AudioStreamWAV.new()
	_mus.format = AudioStreamWAV.FORMAT_16_BITS
	_mus.mix_rate = rate
	_mus.data = data
	_mus.loop_mode = AudioStreamWAV.LOOP_FORWARD
	_mus.loop_begin = 0
	_mus.loop_end = n
	return _mus

## Короткий хлопок ладоней.
static var _clap: AudioStreamWAV
static func clap_sound() -> AudioStreamWAV:
	if _clap != null:
		return _clap
	var rate := 22050
	var n := int(rate * 0.12)
	var buf := PackedFloat32Array()
	buf.resize(n)
	_noise(buf, n, 0.0, rate, 0.11, 0.9, 30.0, false, 5)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		data.encode_s16(i * 2, int(clampf(buf[i], -0.9, 0.9) * 28000.0))
	_clap = AudioStreamWAV.new()
	_clap.format = AudioStreamWAV.FORMAT_16_BITS
	_clap.mix_rate = rate
	_clap.data = data
	return _clap
