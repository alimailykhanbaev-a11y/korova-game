extends Node3D
## Брошенный лагерь на пути (19.12.2026): где стоит — terrain.ruins (_plan_ruins), сумки внутри — loot.gd.
##   hut   — Снежный лес: домик лесника, угол обвалился, дверь нараспашку, в крыше дыра;
##   igloo — Царство льда: иглу из снежных блоков, вход-тоннель, верх провалился;
##   perch — Крутые скалы: убежище скалолаза на уступе — настил на кольях, тент на верёвках, крючья в скале.
## Вход (+Z) смотрит вниз по склону — оттуда приходят. Площадка под ним ровная (terrain._carve_ruins).
## Стиль — гладкие простые формы и приглушённые цвета, как у лагеря (camp.gd) и избушки (cabin.gd).

const Trees := preload("res://scripts/trees.gd")
const Look := preload("res://scripts/items_look.gd")
const Cabin := preload("res://scripts/cabin.gd")
const Camp := preload("res://scripts/camp.gd")

const LOG := Color(0.50, 0.37, 0.27)
const OLD := Color(0.42, 0.36, 0.31)       # посеревшее старое дерево
const DARK := Color(0.27, 0.21, 0.17)
const SNOW := Color(0.92, 0.94, 0.98)
const SNOW_SH := Color(0.80, 0.85, 0.93)
const ICE := Color(0.78, 0.88, 0.96)
const ROPE := Color(0.82, 0.62, 0.30)
const ROPE_R := Color(0.72, 0.24, 0.20)     # красная верёвка скалолаза — видно издалека
const TARP := Color(0.86, 0.50, 0.20)       # оранжевый тент
const STEEL := Color(0.55, 0.57, 0.60)
const ROCK := Color(0.36, 0.34, 0.38)

## Где лежат сумки (в метрах от середины, вход — +Z). Сумок 1–3.
const PACKS := {
	"hut": [Vector3(-1.0, 0, -0.65), Vector3(0.95, 0, -0.55), Vector3(-1.3, 0, 0.65)],
	"igloo": [Vector3(-0.75, 0, -0.55), Vector3(0.8, 0, -0.45), Vector3(0.0, 0, -1.3)],
	"perch": [Vector3(-2.05, 0, 0.9), Vector3(2.05, 0, 0.8), Vector3(0.0, 0, 2.85)],      # на земле у настила, не под ним
}

static func pack_spot(u: Dictionary, i: int) -> Vector2:
	var q: Vector3 = Basis(Vector3.UP, u.yaw) * PACKS[u.kind][i % 3]
	return Vector2(u.p.x + q.x, u.p.z + q.z)

var rng := RandomNumberGenerator.new()
var b                          # Trees.Builder — всё дерево, снег и камень одним мешем

func setup(u: Dictionary) -> void:
	position = u.p
	rotation.y = u.yaw
	rng.seed = hash([u.p.x, u.p.z])
	b = Trees.Builder.new()
	match u.kind:
		"hut": _hut()
		"igloo": _igloo()
		"perch": _perch()
	var mi := MeshInstance3D.new()
	mi.mesh = b.commit(Cabin.flat_mat())
	add_child(mi)

# ---------- простые детали ----------
## Брусок: c — середина, s — размеры, bs — поворот.
func box(c: Vector3, s: Vector3, col: Color, bs := Basis.IDENTITY) -> void:
	var h := s * 0.5
	var ax := [bs.x * h.x, bs.y * h.y, bs.z * h.z]
	for f in 6:
		var a: int = f % 3
		var sg := 1.0 if f < 3 else -1.0
		var n: Vector3 = ax[a] * sg
		var u: Vector3 = ax[(a + 1) % 3]
		var v: Vector3 = ax[(a + 2) % 3]
		if sg < 0.0:
			var t := u
			u = v
			v = t
		var c0 := c + n
		var i0: int = b.v.size()
		var shade := col.darkened(0.06 if f == 1 else (0.0 if n.y >= 0.0 else 0.12))
		for q: Vector3 in [c0 - u - v, c0 + u - v, c0 + u + v, c0 - u + v]:
			b._add(q, shade)
		b._face(i0, i0 + 2, i0 + 1)
		b._face(i0, i0 + 3, i0 + 2)

func log_(a: Vector3, c: Vector3, r: float, col: Color) -> void:
	Camp.log_tube(b, a, c, r, col.lerp(col.darkened(0.15), rng.randf()))

func rope(pts: Array, col := ROPE, r := 0.018) -> void:
	var rad := []
	var cs := []
	for p in pts:
		rad.append(r)
		cs.append(col)
	Look.tube(b, pts, rad, cs, 6)

## Провисшая верёвка от a до c.
func rope_sag(a: Vector3, c: Vector3, sag: float, col := ROPE) -> void:
	var pts := []
	for i in 7:
		var t := i / 6.0
		pts.append(a.lerp(c, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0))
	rope(pts, col)

func snow_lump(at: Vector3, s: Vector3) -> void:
	Look.ball(b, at, s, SNOW.lerp(SNOW_SH, rng.randf() * 0.5))

## Сугроб-холмик (не блин): ширина до 1 м, наполовину в земле.
func drift(at: Vector3) -> void:
	var w := rng.randf_range(0.7, 1.0)
	snow_lump(Vector3(at.x, -0.1, at.z), Vector3(w, rng.randf_range(0.35, 0.55), w * rng.randf_range(0.7, 1.0)))

func solid(c: Vector3, s: Vector3, yaw := 0.0) -> void:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = s
	cs.shape = sh
	sb.add_child(cs)
	sb.position = c
	sb.rotation.y = yaw
	add_child(sb)

# ---------- домик лесника ----------
const HW := 2.1        # полуширина (X)
const HD := 1.8        # полуглубина (Z)
const LR := 0.15       # радиус бревна
const ROWS := 7
const PITCH := 0.29
const DOOR := 0.65     # полуширина двери
const DOOR_C := Color("#8A7058")
const DOOR_PL := Color("#6E5844")
const LAMP_BODY := Color("#3A3430")
const SLED_RUN := Color("#5C4535")
const SLED_SLAT := Color("#8A6A4C")
const LAMP := Color("#D9A441")
const PLAID := Color("#A8352C")
const SPLINTER := Color("#3A2E26")

func _hut() -> void:
	var top := ROWS * PITCH
	for k in ROWS:
		var y := LR + k * PITCH
		# задняя и левая стены целые
		log_(Vector3(-HW - 0.3, y, -HD), Vector3(HW + 0.3, y, -HD), LR, LOG)
		log_(Vector3(-HW, y + PITCH * 0.5, -HD - 0.3), Vector3(-HW, y + PITCH * 0.5, HD + 0.3), LR, LOG)
		# правая стена: сверху выломана и сзади, и у переднего угла
		if k < 3:
			log_(Vector3(HW, y + PITCH * 0.5, -HD - 0.3), Vector3(HW, y + PITCH * 0.5, HD + 0.3), LR, LOG)
		elif k < 6:
			log_(Vector3(HW, y + PITCH * 0.5, -0.4 + (k - 3) * 0.3), Vector3(HW, y + PITCH * 0.5, HD - 0.5 - (k - 3) * 0.35), LR, LOG)
		# передняя: слева от двери целая, справа угол обрушен — брёвна всё короче
		if k < ROWS - 1:
			log_(Vector3(-HW - 0.3, y, HD), Vector3(-DOOR, y, HD), LR, LOG)
		if k < 3:
			log_(Vector3(DOOR, y, HD), Vector3(HW + 0.3, y, HD), LR, LOG)
		elif k < ROWS - 1:
			log_(Vector3(DOOR, y, HD), Vector3(HW - 0.55 - (k - 3) * 0.35, y, HD), LR, LOG)
	# перемычка над дверью — обломана справа
	log_(Vector3(-HW - 0.3, LR + (ROWS - 1) * PITCH, HD), Vector3(DOOR + 0.45, LR + (ROWS - 1) * PITCH, HD), LR, LOG)
	# обвалившиеся брёвна у правого угла: одно наискось прислонено к стене
	for i in 3:
		var z := 0.2 + i * 0.55
		log_(Vector3(HW + 0.35 + i * 0.3, LR, z - 0.8), Vector3(HW + 1.3 + i * 0.15, LR, z + 0.8), LR, OLD)
	log_(Vector3(HW + 0.3, 0.05, -0.2), Vector3(HW + 0.12, 0.95, 1.1), LR, Color("#80604A"))
	drift(Vector3(HW + 0.35, 0, -0.3))
	# крыша лежит на стенах: скат y = верх стен + rise · (1 − |z| / HD), свес 0.45 м
	var rise := 1.15
	var ridge := top + rise      # низ ската ложится на верхнее бревно стены
	var tg := rise / HD
	var ang := atan(tg)
	# фронтоны (конёк вдоль X): брёвна вдоль Z, длина по скату; правый рассыпался
	for k in 4:
		var y := top + LR + k * 0.27
		var hz := (ridge - y - LR) / tg - 0.05
		if hz < 0.15:
			continue
		log_(Vector3(-HW, y, -hz), Vector3(-HW, y, hz), LR * 0.9, LOG)
		if k < 1:
			log_(Vector3(HW, y, -hz), Vector3(HW, y, hz * 0.2), LR * 0.9, LOG)
	var slope_l := (HD + 0.45) / cos(ang)
	var roof := OLD.lerp(LOG, 0.3)
	for s: float in [-1.0, 1.0]:
		var bs := Basis(Vector3.RIGHT, s * ang)
		var zc := s * (HD + 0.45) * 0.5
		var mid := Vector3(0, ridge - absf(zc) * tg + 0.06, zc)
		var up := bs * Vector3(0, 0.12, 0)
		if s > 0.0:
			box(mid + Vector3(-HW * 0.45, 0, 0), Vector3(HW * 1.4, 0.1, slope_l), roof, bs)
			box(mid + Vector3(-HW * 0.45, 0, -0.12) + bs * Vector3(0, 0.15, 0), Vector3(HW * 1.25, 0.2, slope_l - 0.5), SNOW, bs)
			# огрызок ската за провалом — просел и сполз к обвалившемуся углу
			var bs2 := bs * Basis(Vector3.BACK, -0.44)
			box(mid + Vector3(HW * 0.95, -0.57, 0.1), Vector3(0.8, 0.1, slope_l * 0.6), Color("#7A6450"), bs2)
			box(mid + Vector3(HW * 0.95, -0.57, 0.1) + bs2 * Vector3(0, 0.11, 0), Vector3(0.7, 0.12, slope_l * 0.55), SNOW, bs2)
			box(Vector3(0.95, top + rise * 0.7, 0.75), Vector3(0.15, 0.04, 1.2), SPLINTER, Basis(Vector3.RIGHT, -0.9) * Basis(Vector3.UP, 0.3))
		else:
			box(mid, Vector3(HW * 2 + 0.7, 0.1, slope_l), roof, bs)
			box(mid + bs * Vector3(0, 0.15, 0), Vector3(HW * 2 + 0.2, 0.2, slope_l - 0.5), SNOW, bs)
	log_(Vector3(-HW - 0.4, ridge + 0.1, 0), Vector3(HW * 0.25, ridge + 0.1, 0), LR * 0.8, OLD)
	for x: float in [-1.7, -0.9, -0.1]:
		snow_lump(Vector3(x, ridge + 0.18, 0), Vector3(0.4, 0.15, 0.3))
	# дверь распахнута наружу, висит на одной петле и осела
	var hinge := Vector3(-DOOR, -0.05, HD + 0.14)
	var db := Basis(Vector3.UP, -1.7) * Basis(Vector3.BACK, 0.12)
	box(hinge + db * Vector3(DOOR, 0.85, 0), Vector3(DOOR * 2.0 - 0.05, 1.7, 0.07), DOOR_C, db)
	for yy: float in [0.35, 1.35]:
		box(hinge + db * Vector3(DOOR, yy, 0.045), Vector3(DOOR * 1.8, 0.1, 0.03), DOOR_PL, db)
	# внутри: лежанка с красным пледом, печка-буржуйка с трубой, снег из провала
	box(Vector3(0.6, 0.25, -HD + 0.45), Vector3(2.0, 0.08, 0.7), OLD.lightened(0.1))
	for x: float in [-0.35, 1.55]:
		box(Vector3(x, 0.12, -HD + 0.45), Vector3(0.08, 0.24, 0.6), DARK)
	box(Vector3(0.35, 0.32, -HD + 0.5), Vector3(1.2, 0.05, 0.7), PLAID, Basis(Vector3.UP, 0.12))
	box(Vector3(0.35, 0.35, -HD + 0.5), Vector3(1.2, 0.01, 0.08), PLAID.lightened(0.35), Basis(Vector3.UP, 0.12))
	box(Vector3(-HW + 0.55, 0.35, -HD + 0.5), Vector3(0.55, 0.7, 0.5), Color(0.20, 0.19, 0.19))
	Look.tube(b, [Vector3(-HW + 0.55, 0.7, -HD + 0.5), Vector3(-HW + 0.55, top + 1.8, -HD + 0.5)], [0.07, 0.07], [Color(0.22, 0.21, 0.21), Color(0.22, 0.21, 0.21)], 10)
	drift(Vector3(1.45, 0, 0.75))
	# снаружи: сугробы у стен, поленница, сломанные сани
	for i in 9:
		var a := rng.randf() * TAU
		if sin(a) > 0.6 and absf(cos(a)) < 0.5:
			continue      # перед дверью не заметает — проход свободен
		drift(Vector3(cos(a) * (HW + 0.45), 0, sin(a) * (HD + 0.45)))
	for k in 3:
		for i in 5 - k:
			var z := -1.3 + i * 0.3 + k * 0.15
			log_(Vector3(-HW - 0.55, 0.12 + k * 0.22, z), Vector3(-HW - 1.45, 0.12 + k * 0.22, z), 0.11, LOG.lightened(0.08))
	snow_lump(Vector3(-HW - 1.0, 0.72, -0.75), Vector3(0.55, 0.14, 0.7))
	var sb := Basis(Vector3.UP, 0.5) * Basis(Vector3.BACK, 0.2)
	var sc := Vector3(1.7, 0.1, HD + 1.7)
	for s: float in [-0.34, 0.34]:
		box(sc + sb * Vector3(0, 0, s), Vector3(1.6, 0.12, 0.08), SLED_RUN, sb)
		Look.tube(b, [sc + sb * Vector3(0.8, 0.0, s), sc + sb * Vector3(0.98, 0.12, s), sc + sb * Vector3(1.0, 0.3, s)], [0.045, 0.045, 0.045], [SLED_RUN, SLED_RUN, SLED_RUN], 6)
	for i in 4:
		if i == 2:
			continue      # одной доски нет
		box(sc + sb * Vector3(-0.55 + i * 0.36, 0.15, 0), Vector3(0.2, 0.05, 0.82), SLED_SLAT, sb)
	box(sc + sb * Vector3(0.18, 0.02, 0.55), Vector3(0.2, 0.05, 0.6), SLED_SLAT.darkened(0.1), sb * Basis(Vector3.UP, 0.8))
	# фонарь на крюке у двери — тёплое пятно
	var lp := Vector3(DOOR + 0.35, 1.5, HD + LR + 0.12)
	Look.tube(b, [lp + Vector3(0, 0.32, -0.12), lp + Vector3(0, 0.32, 0.0), lp + Vector3(0, 0.18, 0.0)], [0.012, 0.012, 0.012], [STEEL, STEEL, STEEL], 6)
	box(lp, Vector3(0.16, 0.24, 0.16), LAMP_BODY)
	Look.ball(b, lp + Vector3(0, 0, 0.06), Vector3(0.06, 0.08, 0.04), LAMP)
	box(lp + Vector3(0, 0.14, 0), Vector3(0.12, 0.04, 0.12), LAMP_BODY)
	# стены твёрдые, в дверь можно войти
	solid(Vector3(0, top * 0.5, -HD), Vector3(HW * 2 + 0.3, top, 0.32))
	solid(Vector3(-HW, top * 0.5, 0), Vector3(0.32, top, HD * 2 + 0.3))
	solid(Vector3(HW, 0.45, 0), Vector3(0.32, 0.9, HD * 2 + 0.3))
	solid(Vector3(-(HW + DOOR) * 0.5, top * 0.5, HD), Vector3(HW - DOOR + 0.15, top, 0.32))
	solid(Vector3((HW + DOOR) * 0.5, 0.45, HD), Vector3(HW - DOOR + 0.15, 0.9, 0.32))
	solid(Vector3(1.1, 1.4, HD), Vector3(0.9, 1.0, 0.32))      # обломанные брёвна над целой частью
	solid(Vector3(HW, 1.4, 0.45), Vector3(0.32, 1.0, 1.4))

# ---------- иглу ----------
const IR := 2.45       # радиус купола
const IH := 2.35       # высота
const ENT := 0.62      # полуширина входа
const ENT_H := 1.7
const SNOW_A := Color("#F2F5FA")
const SNOW_B := Color("#D6E0EE")
const ICE_EDGE := Color("#A9CBE6")
const FLAG := Color("#E0662A")
const CRATE := Color("#6B4E3A")
const BLUE_TARP := Color("#3F5E86")
const HOLE_A := 1.3            # где провалился верх (угол вокруг)

func _hole(i: int, a: float) -> bool:
	var d := wrapf(a - HOLE_A, -PI, PI)
	return i >= 4 and d > -0.6 and d < 0.7

func _igloo() -> void:
	var rings := 7
	for i in rings:
		var e0 := float(i) / rings * PI * 0.5
		var e1 := float(i + 1) / rings * PI * 0.5
		var em := (e0 + e1) * 0.5
		var rr := IR * cos(em) - 0.04
		var y := IH * sin(em)
		var n := maxi(3, int(TAU * rr / 0.78))
		var bh := IH * (sin(e1) - sin(e0)) * 1.06
		var col := SNOW_A if i % 2 == 0 else SNOW_B
		for k in n:
			var a := (k + (0.5 if i % 2 == 1 else 0.0)) / float(n) * TAU
			var p := Vector3(sin(a) * rr, y, cos(a) * rr)
			if absf(wrapf(a, -PI, PI)) < 0.33 and y < ENT_H:
				continue      # вход
			var out := Vector3(sin(a) * cos(em), sin(em), cos(a) * cos(em))
			var side := Vector3(cos(a), 0, -sin(a))
			var bs := Basis(side, out.cross(side).normalized(), out)
			var w := TAU * rr / n
			if _hole(i, a):
				# у края провала блоки завалились внутрь, по кромке — голубой лёд
				if i == 4 and absf(wrapf(a - HOLE_A, -PI, PI)) < 0.45:
					box(p - out * 0.25 - Vector3(0, 0.15, 0), Vector3(w * 0.9, bh, 0.34), col, bs * Basis(Vector3.RIGHT, 0.6))
				continue
			var edge := _hole(i + 1, a) or _hole(i, a + 0.5) or _hole(i, a - 0.5)
			box(p, Vector3(w * 1.04, bh, 0.45), ICE_EDGE if edge and i >= 3 else col.lerp(SNOW_SH, rng.randf() * 0.25), bs)
	box(Vector3(0, IH, 0), Vector3(0.6, 0.16, 0.6), SNOW_A)
	# тоннель входа: три арки из блоков
	for k in 3:
		var z := IR * 0.82 + k * 0.42
		var m := 7
		for j in m:
			var a := j / float(m - 1) * PI
			var c := Vector3(cos(a) * (ENT + 0.2), 0.12 + sin(a) * 1.85, z)
			var tg := Vector3(-sin(a) * (ENT + 0.2), cos(a) * 1.85, 0).normalized()
			var nr := Vector3(tg.y, -tg.x, 0)
			box(c, Vector3(0.36, 0.48, 0.42), (SNOW_A if (j + k) % 2 == 0 else SNOW_B), Basis(nr, tg, Vector3.BACK))
	# упавшие блоки у провала
	for i in 4:
		var a := HOLE_A + rng.randf_range(-0.5, 0.5)
		var r := IR + rng.randf_range(0.4, 1.3)
		box(Vector3(sin(a) * r, 0.13, cos(a) * r), Vector3(0.7, 0.3, 0.34), SNOW_B, Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.25, 0.25)))
	snow_lump(Vector3(1.25, -0.05, 0.6), Vector3(0.7, 0.32, 0.6))      # насыпало через дыру
	# внутри: шкура, лампа на ящике
	Look.ball(b, Vector3(-0.2, 0.02, -0.6), Vector3(1.0, 0.04, 0.75), Color(0.52, 0.38, 0.27))
	box(Vector3(-0.95, 0.175, 0.6), Vector3(0.35, 0.35, 0.35), CRATE)
	Look.ball(b, Vector3(-0.95, 0.48, 0.6), Vector3(0.11, 0.14, 0.11), LAMP)
	# у входа: синий брезент, лыжи, палка с оранжевым флажком
	var tb := Basis(Vector3.UP, 0.4)
	box(Vector3(1.25, 0.04, IR + 0.9) + tb * Vector3(-0.25, 0, 0), Vector3(0.52, 0.03, 0.8), BLUE_TARP, tb * Basis(Vector3.BACK, 0.14))
	box(Vector3(1.25, 0.06, IR + 0.9) + tb * Vector3(0.25, 0, 0), Vector3(0.52, 0.03, 0.8), BLUE_TARP.darkened(0.1), tb * Basis(Vector3.BACK, -0.14) * Basis(Vector3.RIGHT, 0.12))
	for s: float in [-1.0, 1.0]:
		var sbs := Basis(Vector3.BACK, s * 0.12) * Basis(Vector3.RIGHT, -0.15)
		box(Vector3(-IR - 0.9 + s * 0.14, 0.7, 0.6), Vector3(0.09, 1.8, 0.025), Color(0.78, 0.22, 0.18), sbs)
	var pole := Vector3(-IR - 1.4, 0, 1.0)
	Look.tube(b, [pole + Vector3(0, -0.2, 0), pole + Vector3(0.1, 1.45, 0.02)], [0.022, 0.022], [STEEL, STEEL], 6)
	box(pole + Vector3(0.27, 1.3, 0.02), Vector3(0.35, 0.25, 0.015), FLAG, Basis(Vector3.UP, 0.25))
	Look.tube(b, [pole + Vector3(0.45, -0.2, 0.3), pole + Vector3(0.6, 1.2, 0.35)], [0.02, 0.02], [STEEL, STEEL], 6)
	for i in 6:
		var a := rng.randf() * TAU
		if absf(wrapf(a, -PI, PI)) < 0.5:
			continue
		drift(Vector3(sin(a) * (IR + 0.35), 0, cos(a) * (IR + 0.35)))
	# стены твёрдые (кольцо брусков), вход свободен
	var n := 12
	for k in n:
		var a := (k + 0.5) / float(n) * TAU
		if absf(wrapf(a, -PI, PI)) < 0.4:
			continue
		solid(Vector3(sin(a) * (IR - 0.1), 0.9, cos(a) * (IR - 0.1)), Vector3(TAU * IR / n + 0.2, 1.8, 0.4), a)
	for s: float in [-1.0, 1.0]:
		solid(Vector3(s * (ENT + 0.2), 0.7, IR * 0.82 + 0.42), Vector3(0.34, 1.4, 1.3))

# ---------- убежище скалолаза ----------
const ROCK_C := Color("#6A6570")
const ROCK_L := Color("#7C7884")
const DECK := Color("#B09878")
const BEAM := Color("#6B5440")
const BAG := Color("#2F5E8E")
const RED_ROPE := Color("#C23A2E")
const AXE := Color("#B8BCC2")

func _perch() -> void:
	# скала сзади — гранёная глыба из брусков, в неё вбиты крючья
	Look.ball(b, Vector3(0.2, 0.3, -3.4), Vector3(2.2, 1.0, 1.2), ROCK_C.darkened(0.05))      # основание — сглаживает углы
	box(Vector3(0, 0.9, -3.5), Vector3(3.6, 2.8, 1.4), ROCK_C, Basis(Vector3.UP, 0.1) * Basis(Vector3.RIGHT, -0.3) * Basis(Vector3.BACK, 0.12))
	box(Vector3(-1.7, 0.45, -3.1), Vector3(1.4, 1.5, 1.2), ROCK_L, Basis(Vector3.UP, 0.4) * Basis(Vector3.BACK, 0.35) * Basis(Vector3.RIGHT, 0.3))
	box(Vector3(1.6, 0.6, -3.3), Vector3(1.3, 1.9, 1.3), ROCK_C.lerp(ROCK_L, 0.5), Basis(Vector3.UP, -0.35) * Basis(Vector3.RIGHT, 0.4) * Basis(Vector3.BACK, -0.25))
	box(Vector3(0.4, 2.4, -3.75), Vector3(2.2, 0.8, 1.1), ROCK_L, Basis(Vector3.UP, 0.25) * Basis(Vector3.BACK, -0.3) * Basis(Vector3.RIGHT, -0.35))
	for q: Vector3 in [Vector3(-0.7, 2.75, -3.75), Vector3(0.9, 2.85, -3.85)]:
		snow_lump(q, Vector3(0.55, 0.16, 0.42))
	var pitons := [Vector3(-1.1, 2.0, -2.82), Vector3(1.0, 2.1, -2.82)]
	for p: Vector3 in pitons:
		Look.tube(b, [p + Vector3(0, 0, -0.25), p + Vector3(0, 0, 0.08)], [0.03, 0.03], [STEEL, STEEL], 6)
		Look.tube(b, [p + Vector3(0, 0.0, 0.08), p + Vector3(0, -0.08, 0.14), p + Vector3(0, -0.16, 0.08)], [0.015, 0.015, 0.015], [STEEL, STEEL, STEEL], 6)
	# настил из досок на кольях, привязан верёвками
	var deck_y := 0.55
	var dz0 := -1.0
	var dz1 := 2.2
	for i in 9:
		var x := -1.4 + i * 0.35
		box(Vector3(x, deck_y, (dz0 + dz1) * 0.5), Vector3(0.31, 0.06, dz1 - dz0), DECK.lerp(DECK.darkened(0.15), rng.randf()), Basis(Vector3.BACK, rng.randf_range(-0.03, 0.03)))
	for z: float in [dz0 + 0.15, dz1 - 0.15]:
		log_(Vector3(-1.65, deck_y - 0.1, z), Vector3(1.65, deck_y - 0.1, z), 0.07, BEAM)
	log_(Vector3(-1.65, deck_y - 0.1, 0.6), Vector3(1.65, deck_y - 0.1, 0.6), 0.07, BEAM)
	for x: float in [-1.5, 1.5]:
		for z: float in [dz0 + 0.15, 0.6, dz1 - 0.15]:
			log_(Vector3(x, -0.3, z), Vector3(x, deck_y + 0.05, z), 0.07, OLD)
			rope([Vector3(x - 0.08, deck_y - 0.05, z), Vector3(x + 0.08, deck_y - 0.12, z), Vector3(x, deck_y - 0.2, z + 0.06)], ROPE)
	# тент: спереди двунога из жердей, сзади конёк сведён к крючьям; по коньку — красная верёвка
	var apex := Vector3(0, 2.12, dz1 + 0.3)
	for x: float in [-1.1, 1.1]:
		solid(Vector3(x * 0.5, 1.0, dz1 + 0.3), Vector3(0.1, 2.1, 0.1), 0.0)
		log_(Vector3(x, -0.2, dz1 + 0.3), apex + Vector3(x * 0.04, 0.1, 0), 0.05, LOG)
	rope([apex + Vector3(-0.08, 0.02, 0), apex + Vector3(0, -0.06, 0.06), apex + Vector3(0.08, 0.02, 0)], RED_ROPE)
	var ridge_a: Vector3 = pitons[0].lerp(pitons[1], 0.5) + Vector3(0, -0.05, 0.25)
	var ridge_b: Vector3 = apex
	for p: Vector3 in pitons:
		rope_sag(p + Vector3(0, -0.1, 0.1), ridge_a, 0.03, RED_ROPE)
	rope_sag(ridge_a, ridge_b + Vector3(0, 0.03, 0), 0.05, RED_ROPE)
	var mid_r := ridge_a.lerp(ridge_b, 0.5)
	var rl := ridge_a.distance_to(ridge_b)
	var dir := (ridge_b - ridge_a).normalized()
	for s: float in [-1.0, 1.0]:
		var acr := Vector3(s * 1.95, deck_y + 0.5 - mid_r.y, 0)      # от конька к краю ската
		var an := acr.normalized()
		var bs := Basis(dir, an.cross(dir).normalized(), an).orthonormalized()
		box(mid_r + acr * 0.5, Vector3(rl + 0.4, 0.03, acr.length()), TARP if s < 0.0 else TARP.darkened(0.18), bs)
		for t: float in [0.1, 0.9]:
			var a := ridge_a.lerp(ridge_b, t) + acr
			var e := Vector3(s * 2.9, 0.05, a.z + 0.2)
			rope_sag(a, e, 0.03)
			log_(e + Vector3(0, -0.2, 0), e + Vector3(s * 0.05, 0.2, 0), 0.03, DARK)
	# на настиле: спальник со скаткой, моток красной верёвки, ящик
	Look.tube(b, [Vector3(-0.6, deck_y + 0.2, -0.6), Vector3(-0.6, deck_y + 0.22, 0.3), Vector3(-0.55, deck_y + 0.2, 1.2)], [0.18, 0.22, 0.2], [BAG, BAG, BAG.darkened(0.1)], 12)
	Look.tube(b, [Vector3(-0.95, deck_y + 0.16, -0.75), Vector3(-0.25, deck_y + 0.16, -0.75)], [0.13, 0.13], [Color(0.85, 0.80, 0.66), Color(0.85, 0.80, 0.66)], 10)
	for k in 7:
		Look.tube(b, _ring_pts(Vector3(0.75, deck_y + 0.06 + k * 0.03, 1.35), 0.22), _arr(13, 0.024), _arr(13, RED_ROPE.lerp(RED_ROPE.darkened(0.2), k % 2)), 6)
	box(Vector3(0.9, deck_y + 0.23, -0.4), Vector3(0.6, 0.4, 0.45), LOG.lightened(0.1))
	box(Vector3(0.9, deck_y + 0.44, -0.4), Vector3(0.64, 0.04, 0.49), DARK)
	# ледоруб воткнут в снег у края настила
	var axb := Basis(Vector3.BACK, 0.26)
	var ax := Vector3(-2.0, 0.0, 2.3)
	box(ax + axb * Vector3(0, 0.3, 0), Vector3(0.05, 0.9, 0.05), Color(0.22, 0.24, 0.30), axb)
	box(ax + axb * Vector3(0, 0.76, 0), Vector3(0.45, 0.08, 0.05), AXE, axb)
	Look.ball(b, ax + axb * Vector3(0, 0.6, 0), Vector3(0.05, 0.09, 0.05), RED_ROPE)
	for i in 4:
		var a := rng.randf() * TAU
		snow_lump(Vector3(sin(a) * 3.3, -0.08, cos(a) * 3.3), Vector3(0.9, rng.randf_range(0.28, 0.35), 0.75))
	# твёрдое: скала и настил (на него можно залезть)
	solid(Vector3(0, 1.1, -3.45), Vector3(3.6, 2.2, 1.5))
	solid(Vector3(0, deck_y * 0.5, (dz0 + dz1) * 0.5), Vector3(3.3, deck_y + 0.06, dz1 - dz0))

func _ring_pts(c: Vector3, r: float) -> Array:
	var out := []
	for i in 13:
		var a := i / 12.0 * TAU
		out.append(c + Vector3(cos(a) * r, 0, sin(a) * r))
	return out

func _arr(n: int, v: Variant) -> Array:
	var a := []
	for i in n:
		a.append(v)
	return a
