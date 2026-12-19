extends Node3D
## Брошенный лагерь на пути (19.12.2026, переделан 20.12.2026): где стоит — terrain.ruins (_plan_ruins), сумки — loot.gd.
##   hut   — Снежный лес: домик лесника — сруб цел, в крыше дыра (нет трёх досок), дверь нараспашку;
##   igloo — Царство льда: иглу из снежных кирпичей с фасками, вход-тоннель, в одном ряду провал;
##   perch — Крутые скалы, на уступе: настил и тент на двух А-рамах с оттяжками;
##   ledge — Крутые скалы, на отвесной стенке: полка скалолаза — ригель на анкерах, брусья, укосины,
##           настил, перила, растяжки, верёвочная лестница вниз, иногда навесной мостик к уступу.
## Правило сборки: каждая деталь на что-то опирается (утоплена в опору на 0.01–0.03 м), без щелей и
## без сквозных пересечений. Разрушение — пропуском деталей, а не обломками, висящими в воздухе.
## Вход (+Z) смотрит вниз по склону. Под hut / igloo / perch площадка ровная (terrain._carve_ruins).

const Trees := preload("res://scripts/trees.gd")
const Look := preload("res://scripts/items_look.gd")
const Cabin := preload("res://scripts/cabin.gd")
const Camp := preload("res://scripts/camp.gd")

const LOG := Color("#7A5A40")
const OLD := Color("#5E5046")       # посеревшее старое дерево
const DARK := Color(0.27, 0.21, 0.17)
const SNOW := Color("#EEF2F8")
const SNOW_SH := Color(0.80, 0.85, 0.93)
const ROPE := Color("#C9A060")
const STEEL := Color("#8A8F96")
const LAMP := Color("#E8B04A")
const PLAID := Color("#A8352C")

## Где лежат сумки (в метрах от середины, вход — +Z). Сумок 1–3.
const PACKS := {
	"hut": [Vector3(-1.0, 0, -0.65), Vector3(0.95, 0, -0.55), Vector3(-1.3, 0, 0.65)],
	"igloo": [Vector3(-0.75, 0, -0.55), Vector3(0.8, 0, -0.45), Vector3(0.0, 0, -1.3)],
	"perch": [Vector3(-2.05, 0, 0.9), Vector3(2.05, 0, 0.8), Vector3(0.0, 0, 2.85)],      # на земле у настила, не под ним
	"ledge": [Vector3(0.8, 0, 0.32), Vector3(0.55, 0, -0.25), Vector3(0.12, 0, 0.42)],      # на настиле полки (сумок не больше двух — loot.gd)
}

static func pack_spot(u: Dictionary, i: int) -> Vector2:
	var q: Vector3 = Basis(Vector3.UP, u.yaw) * PACKS[u.kind][i % 3]
	return Vector2(u.p.x + q.x, u.p.z + q.z)

var rng := RandomNumberGenerator.new()
var b                          # Trees.Builder — всё одним мешем

func setup(u: Dictionary) -> void:
	position = u.p
	rotation.y = u.yaw
	rng.seed = hash([u.p.x, u.p.z])
	b = Trees.Builder.new()
	match u.kind:
		"hut": _hut()
		"igloo": _igloo()
		"perch": _perch()
		"ledge": _ledge(u.lg)
	var mi := MeshInstance3D.new()
	mi.mesh = b.commit(Cabin.flat_mat())
	add_child(mi)

# ---------- простые детали ----------
## Выпуклый многоугольник (точки по кругу); ref — точка внутри тела: грань смотрит от неё.
func poly(pts: Array, col: Color, ref: Vector3) -> void:
	var c := Vector3.ZERO
	for p: Vector3 in pts:
		c += p
	c /= pts.size()
	var n: Vector3 = (pts[1] - pts[0]).cross(pts[2] - pts[0])
	if n.length() < 1e-9 and pts.size() > 3:
		n = (pts[2] - pts[0]).cross(pts[3] - pts[0])
	if n.dot(c - ref) < 0.0:
		pts = pts.duplicate()
		pts.reverse()
		n = -n
	var shade := col.darkened(0.12) if n.normalized().y < -0.3 else col
	var i0: int = b.v.size()
	for p: Vector3 in pts:
		b._add(p, shade)
	for k in range(1, pts.size() - 1):
		b._face(i0, i0 + k + 1, i0 + k)

## Тело из 8 углов (номер угла = x + 2y + 4z по битам): любая «кривая коробка» — клин, трапеция.
func hexa(c: Array, col: Color) -> void:
	var m := Vector3.ZERO
	for p: Vector3 in c:
		m += p
	m /= 8.0
	for a in 3:
		var bb := (a + 1) % 3
		var cc := (a + 2) % 3
		for s in 2:
			var f := []
			for q: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				f.append(c[(s << a) | (q.x << bb) | (q.y << cc)])
			poly(f, col, m)

## То же с фасками bv на всех рёбрах — снежный кирпич, мягкий брусок.
func bev(c: Array, bv: float, col: Color) -> void:
	var m := Vector3.ZERO
	for p: Vector3 in c:
		m += p
	m /= 8.0
	var P := []          # P[угол][ось грани] — угол, сдвинутый внутрь грани
	for i in 8:
		var row := []
		for a in 3:
			var bb := (a + 1) % 3
			var cc := (a + 2) % 3
			var p: Vector3 = c[i]
			p += (c[i ^ (1 << bb)] - c[i]).normalized() * bv
			p += (c[i ^ (1 << cc)] - c[i]).normalized() * bv
			row.append(p)
		P.append(row)
	for a in 3:
		var bb := (a + 1) % 3
		var cc := (a + 2) % 3
		for s in 2:
			var f := []
			for q: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				f.append(P[(s << a) | (q.x << bb) | (q.y << cc)][a])
			poly(f, col, m)
	for e in 3:
		var f1 := (e + 1) % 3
		var f2 := (e + 2) % 3
		for i in 8:
			if i & (1 << e):
				continue
			var j := i | (1 << e)
			poly([P[i][f1], P[j][f1], P[j][f2], P[i][f2]], col, m)
	for i in 8:
		poly([P[i][0], P[i][1], P[i][2]], col, m)

## Брусок: c — середина, s — размеры, bs — поворот.
func box(c: Vector3, s: Vector3, col: Color, bs := Basis.IDENTITY) -> void:
	var h := s * 0.5
	var cs := []
	for i in 8:
		cs.append(c + bs * Vector3(h.x * (1 if i & 1 else -1), h.y * (1 if i & 2 else -1), h.z * (1 if i & 4 else -1)))
	hexa(cs, col)

## Брусок с фасками (снежный блок).
func bev_box(c: Vector3, s: Vector3, col: Color, bs := Basis.IDENTITY, bv := 0.05) -> void:
	var h := s * 0.5
	var cs := []
	for i in 8:
		cs.append(c + bs * Vector3(h.x * (1 if i & 1 else -1), h.y * (1 if i & 2 else -1), h.z * (1 if i & 4 else -1)))
	bev(cs, bv, col)

## Брусок сечением w × h от точки a до точки c (up — куда смотрит сторона h).
func bar(a: Vector3, c: Vector3, w: float, h: float, col: Color, up := Vector3.UP) -> void:
	var z := (c - a).normalized()
	var x := up.cross(z)
	if x.length() < 0.01:
		x = Vector3.RIGHT.cross(z)
	x = x.normalized()
	var y := z.cross(x)
	box((a + c) * 0.5, Vector3(w, h, a.distance_to(c)), col, Basis(x, y, z))

func log_(a: Vector3, c: Vector3, r: float, col: Color) -> void:
	Camp.log_tube(b, a, c, r, col.lerp(col.darkened(0.12), rng.randf()))

func rope(pts: Array, col := ROPE, r := 0.02) -> void:
	var rad := []
	var cs := []
	for p in pts:
		rad.append(r)
		cs.append(col)
	Look.tube(b, pts, rad, cs, 6)

## Провисшая верёвка от a до c.
func rope_sag(a: Vector3, c: Vector3, sag: float, col := ROPE, r := 0.02) -> void:
	var pts := []
	for i in 9:
		var t := i / 8.0
		pts.append(a.lerp(c, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0))
	rope(pts, col, r)

## Виток верёвки вокруг бруска (обвязка): с — середина, ax — вдоль чего обмотано, w/h — сечение.
func lash(c: Vector3, ax: Vector3, w: float, h: float, col := ROPE) -> void:
	var x := (Vector3.UP if absf(ax.y) < 0.9 else Vector3.RIGHT).cross(ax).normalized()
	var y := ax.cross(x).normalized()
	for k in 2:
		var o := ax.normalized() * (k * 0.045 - 0.022)
		var rw := w * 0.5 + 0.012
		var rh := h * 0.5 + 0.012
		rope([c + o + x * rw + y * rh, c + o - x * rw + y * rh, c + o - x * rw - y * rh, c + o + x * rw - y * rh, c + o + x * rw + y * rh], col, 0.012)

## Трубка с закрытыми торцами (точки с радиусом 0 на концах, как в log_tube).
func ctube(pts: Array, rad: Array, cols: Array, seg := 12) -> void:
	Look.tube(b, [pts[0]] + pts + [pts[-1]], [0.0] + rad + [0.0], [cols[0]] + cols + [cols[-1]], seg)

func snow_lump(at: Vector3, s: Vector3) -> void:
	Look.ball(b, at, s, SNOW.lerp(SNOW_SH, rng.randf() * 0.5))

## Сугроб-холмик: наполовину в земле.
func drift(at: Vector3, flat := false) -> void:
	var w := rng.randf_range(0.7, 1.0)
	var hy := w * rng.randf_range(0.32, 0.38) if flat else rng.randf_range(0.35, 0.55)
	snow_lump(Vector3(at.x, at.y - (0.06 if flat else 0.1), at.z), Vector3(w, hy, w * rng.randf_range(0.7, 1.0)))

func solid(c: Vector3, s: Vector3, yaw := 0.0, bs := Basis.IDENTITY) -> void:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = s
	cs.shape = sh
	sb.add_child(cs)
	sb.position = c
	sb.basis = Basis(Vector3.UP, yaw) * bs
	add_child(sb)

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

# ---------- домик лесника ----------
const HW := 2.1        # полуширина сруба (X), оси брёвен
const HD := 1.8        # полуглубина (Z)
const LR := 0.15       # радиус бревна
const ROWS := 7
const PITCH := 0.29    # шаг рядов: брёвна утоплены друг в друга на 0.01
const DOOR := 0.65     # полуширина проёма по торцам брёвен
const RISE := 1.15     # подъём ската от стены до конька
const RX := 2.57       # половина длины крыши вдоль X (свес за стены)
const EAVE := 0.45     # свес ската за переднюю/заднюю стену
const BD_T := 0.06     # толщина досок крыши
const DOOR_C := Color("#8A7058")
const DOOR_PL := Color("#6E5844")
const LAMP_BODY := Color("#3A3430")
const SLED_RUN := Color("#5C4535")
const SLED_SLAT := Color("#8A6A4C")

## Низ ската над точкой z (лежит на верхнем бревне передней/задней стены, утоплен на 0.01).
func _roof_y(z: float) -> float:
	var wall_top := LR + (ROWS - 1) * PITCH + LR
	return wall_top - 0.01 + (HD - absf(z)) * RISE / HD

func _yf(k: int) -> float:
	return LR + k * PITCH                     # передняя и задняя стены

func _ys(k: int) -> float:
	return LR + k * PITCH + PITCH * 0.5       # боковые — в полряда выше

func _hut() -> void:
	# верхний боковой ряд — только там, где его верх ниже ската (дальше к углам его нет)
	var z6 := HD - ((_ys(ROWS - 1) + LR + 0.01) - _roof_y(HD)) / (RISE / HD)
	for k in ROWS:
		var yf := _yf(k)
		var ys := _ys(k)
		# задняя стена
		log_(Vector3(-HW - 0.3, yf, -HD), Vector3(HW + 0.3, yf, -HD), LR, LOG)
		# передняя: проём двери в рядах 0–5, верхнее бревно — перемычка
		if k < ROWS - 1:
			log_(Vector3(-HW - 0.3, yf, HD), Vector3(-DOOR, yf, HD), LR, LOG)
			log_(Vector3(DOOR, yf, HD), Vector3(HW + 0.3, yf, HD), LR, LOG)
		else:
			log_(Vector3(-HW - 0.3, yf, HD), Vector3(HW + 0.3, yf, HD), LR, LOG)
		# боковые: выпуск углов 0.3, у двух верхних рядов короче — чтобы не пробить скат
		var ov := 0.3 if k < ROWS - 2 else 0.15
		var zl := HD + ov if k < ROWS - 1 else z6
		for s: float in [-1.0, 1.0]:
			log_(Vector3(s * HW, ys, -zl), Vector3(s * HW, ys, zl), LR, LOG)
	# под нижним боковым бревном — полубревно, наполовину в земле (щели под стеной нет)
	for s: float in [-1.0, 1.0]:
		log_(Vector3(s * HW, 0.0, -HD - 0.3), Vector3(s * HW, 0.0, HD + 0.3), LR, LOG.darkened(0.06))
	var top_fb := _yf(ROWS - 1) + LR
	var top_sd := _ys(ROWS - 1) + LR
	# фронтоны: вертикальные доски на верхнем боковом бревне, каждая до низа ската −0.02
	var tg := RISE / HD
	for s: float in [-1.0, 1.0]:
		var zb := -HD + LR
		var i := 0
		while zb < HD - LR - 0.01:
			var z1 := minf(zb + 0.2, HD - LR + 0.02)
			# на верхнем боковом бревне; у углов, где его нет, — на бревне ниже
			var base := top_sd - 0.02 if absf(zb) <= z6 and absf(z1) <= z6 else _ys(ROWS - 2) + LR - 0.02
			var t0 := _roof_y(zb) - 0.02
			var t1 := _roof_y(z1) - 0.02
			if minf(t0, t1) - base > 0.03:
				var xo := s * HW
				var col := OLD.lerp(LOG, 0.35 + 0.25 * float(i % 2))
				var cs := []
				for c in 8:
					var x := xo + (0.025 if c & 1 else -0.025)
					var z := z1 if c & 4 else zb
					var y: float = (t1 if c & 4 else t0) if c & 2 else base
					cs.append(Vector3(x, y, z))
				hexa(cs, col)
			zb = z1
			i += 1
		# ветровые доски по скатам снаружи фронтона — закрывают стык досок и крыши
		var ca := cos(atan(tg))
		for sz: float in [-1.0, 1.0]:
			var a := Vector3(s * (HW + 0.045), _roof_y(0.0) - 0.11 * ca + 0.01, 0.0)
			var c := Vector3(s * (HW + 0.045), _roof_y(sz * (HD - LR)) - 0.11 * ca + 0.01, sz * (HD - LR))
			bar(a, c, 0.04, 0.22, OLD.darkened(0.08))
	# конёк-прогон под досками: лежит на фронтонах
	var ridge_y := _roof_y(0.0)
	var pur_y := ridge_y - 0.1 / cos(atan(tg)) + 0.01      # касается обоих скатов снизу
	log_(Vector3(-RX + 0.02, pur_y, 0), Vector3(RX - 0.02, pur_y, 0), 0.1, OLD)
	# крыша: доски вдоль ската, шаг 0.27 (перекрытие 0.01); в правом скате нет трёх досок посередине
	var nb := 19
	var ang := atan(tg)
	var nrm_l := BD_T / cos(ang)          # толщина доски по вертикали
	var hole := [11, 12, 13]
	var hz0 := 0.55                       # дыра — от 0.55 до 1.35 м от конька
	var hz1 := 1.35
	for sz: float in [-1.0, 1.0]:
		for i in nb:
			var x0 := -RX + i * 0.27
			var x1 := x0 + 0.28
			var col := OLD.lerp(LOG, 0.25 + rng.randf() * 0.25)
			var segs := [[0.0, HD + EAVE]]
			if sz > 0.0 and i in hole:
				segs = [[0.0, hz0 - (0.12 if i == 12 else 0.0)], [hz1 + (0.1 if i == 11 else 0.0), HD + EAVE]]
			for sg: Array in segs:
				var za: float = sg[0]
				var zc: float = sg[1]
				var cs := []
				for c in 8:
					var x := x1 if c & 1 else x0
					var z: float = sz * (zc if c & 4 else za)
					var y := _roof_y(z) + (nrm_l if c & 2 else 0.0)
					cs.append(Vector3(x, y, z))
				hexa(cs, col)
		# снег на скате: плита 0.12 на досках (+0.005), короче досок на 0.1 по краям, с той же дырой
		var lift := nrm_l + 0.005
		var parts := [[-RX + 0.1, RX - 0.1, 0.06, HD + EAVE - 0.1]]
		if sz > 0.0:
			var hx0: float = -RX + hole[0] * 0.27 - 0.06
			var hx1: float = -RX + hole[2] * 0.27 + 0.34
			parts = [[-RX + 0.1, hx0, 0.06, HD + EAVE - 0.1], [hx1, RX - 0.1, 0.06, HD + EAVE - 0.1],
				[hx0, hx1, 0.06, hz0 - 0.18], [hx0, hx1, hz1 + 0.16, HD + EAVE - 0.1]]
		for pp: Array in parts:
			var cs := []
			for c in 8:
				var x: float = pp[1] if c & 1 else pp[0]
				var z: float = sz * (pp[3] if c & 4 else pp[2])
				var y := _roof_y(z) + lift + (0.12 / cos(ang) if c & 2 else 0.0)
				cs.append(Vector3(x, y, z))
			bev(cs, 0.035, SNOW.lerp(SNOW_SH, rng.randf() * 0.2))
	# конёк: бревно на верху скатов
	var cap_y := ridge_y + nrm_l + 0.085 / cos(ang) - 0.015
	log_(Vector3(-RX, cap_y, 0), Vector3(RX, cap_y, 0), 0.085, OLD.darkened(0.05))
	# откосы двери (закрывают торцы брёвен) и сама дверь: распахнута, висит на петлях левого откоса
	var door_h := _yf(ROWS - 1) - LR
	for s: float in [-1.0, 1.0]:
		box(Vector3(s * (DOOR - 0.03), door_h * 0.5, HD), Vector3(0.06, door_h, 0.3), OLD)
	var hinge := Vector3(-DOOR + 0.06, 0.0, HD + 0.15)
	var db := Basis(Vector3.UP, -1.75)
	var dw := DOOR * 2.0 - 0.14
	# 4 доски с зазором 0.015 и две поперечины
	var dbw := (dw - 3 * 0.015) / 4.0
	for i in 4:
		var col := DOOR_C.lerp(DOOR_C.darkened(0.12), float(i % 2) * 0.6 + rng.randf() * 0.3)
		box(hinge + db * Vector3(dbw * 0.5 + i * (dbw + 0.015), 0.04 + 0.82, 0.035), Vector3(dbw, 1.64, 0.06), col, db)
	solid(hinge + db * Vector3(dw * 0.5, 0.04 + 0.82, 0.035), Vector3(dw, 1.64, 0.06), -1.75)
	for yy: float in [0.35, 1.4]:
		box(hinge + db * Vector3(dw * 0.5, yy, 0.075), Vector3(dw * 0.92, 0.1, 0.025), DOOR_PL, db)
		box(hinge + db * Vector3(0.12, yy, 0.075) + Vector3(0, 0, 0), Vector3(0.3, 0.05, 0.03), Color(0.18, 0.17, 0.17), db)
		box(Vector3(-DOOR + 0.03, yy, HD + 0.17), Vector3(0.07, 0.07, 0.05), Color(0.18, 0.17, 0.17))
	# внутри: лежанка с красным пледом, печка с трубой сквозь крышу, снег под дырой
	box(Vector3(0.6, 0.29, -HD + 0.55), Vector3(2.0, 0.06, 0.7), OLD.lightened(0.1))
	for x: float in [-0.3, 1.5]:
		box(Vector3(x, 0.13, -HD + 0.55), Vector3(0.08, 0.27, 0.6), DARK)
	box(Vector3(0.35, 0.345, -HD + 0.58), Vector3(1.2, 0.05, 0.64), PLAID, Basis(Vector3.UP, 0.1))
	box(Vector3(0.35, 0.372, -HD + 0.58), Vector3(1.2, 0.006, 0.08), PLAID.lightened(0.35), Basis(Vector3.UP, 0.1))
	var st := Vector3(-HW + 0.6, 0.0, -HD + 0.6)
	box(st + Vector3(0, 0.33, 0), Vector3(0.55, 0.66, 0.5), Color(0.20, 0.19, 0.19))
	var pipe_top := _roof_y(st.z) + nrm_l + 0.12 + 0.55
	Look.tube(b, [st + Vector3(0, 0.64, 0), Vector3(st.x, pipe_top, st.z)], [0.07, 0.07], [Color(0.22, 0.21, 0.21), Color(0.22, 0.21, 0.21)], 10)
	box(Vector3(st.x, pipe_top + 0.03, st.z), Vector3(0.22, 0.04, 0.22), Color(0.2, 0.19, 0.19))
	snow_lump(Vector3(0.95, -0.12, 1.0), Vector3(0.75, 0.42, 0.6))          # намело через дыру
	# снаружи: брёвна от разобранной поленницы — одно прислонено к стене (верх — на брёвнах), два лежат
	log_(Vector3(HW + 1.35, LR, 0.55), Vector3(HW + 0.3, 1.45, 0.25), LR, Color("#80604A"))
	log_(Vector3(HW + 0.75, LR, -1.2), Vector3(HW + 1.1, LR, 0.0), LR, LOG.darkened(0.1))
	log_(Vector3(HW + 1.2, LR, -1.0), Vector3(HW + 1.75, LR, 0.15), LR, LOG.darkened(0.15))
	for i in 9:
		var a := rng.randf() * TAU
		if sin(a) > 0.55 and absf(cos(a)) < 0.6:
			continue      # перед дверью не заметает — проход свободен
		drift(Vector3(cos(a) * (HW + 0.5), 0, sin(a) * (HD + 0.5)))
	# поленница у левой стены: ряды вложены друг в друга (шаг по высоте 0.161)
	for k in 3:
		for i in 5 - k:
			var z := -1.3 + i * 0.3 + k * 0.15
			log_(Vector3(-HW - 0.17, 0.11 + k * 0.161, z), Vector3(-HW - 1.0, 0.11 + k * 0.161, z), 0.11, LOG.lightened(0.08))
	snow_lump(Vector3(-HW - 0.6, 0.11 + 2 * 0.161 + 0.11 + 0.005, -0.7), Vector3(0.42, 0.035, 0.36))
	# колода с топором
	var ck := Vector3(-HW - 1.0, 0.0, 1.0)
	var cut := LOG.lerp(Color(0.86, 0.72, 0.52), 0.55)
	ctube([ck, ck + Vector3(0, 0.44, 0), ck + Vector3(0, 0.45, 0)], [0.25, 0.25, 0.235], [LOG.darkened(0.1), LOG.lightened(0.05), cut], 14)
	box(ck + Vector3(0.02, 0.48, 0), Vector3(0.16, 0.12, 0.03), STEEL, Basis(Vector3.UP, 0.4))
	bar(ck + Vector3(0.05, 0.53, 0), ck + Vector3(0.55, 0.85, 0.15), 0.045, 0.045, Color("#6B4A30"))
	# сани на снегу: полозья на земле, одной планки нет — она лежит рядом
	var sb := Basis(Vector3.UP, 0.5)
	var sc := Vector3(1.8, 0.0, HD + 1.8)
	for s: float in [-0.34, 0.34]:
		box(sc + sb * Vector3(0, 0.05, s), Vector3(1.6, 0.1, 0.06), SLED_RUN, sb)
		Look.tube(b, [sc + sb * Vector3(0.78, 0.05, s), sc + sb * Vector3(0.95, 0.12, s), sc + sb * Vector3(0.98, 0.28, s)], [0.03, 0.03, 0.03], [SLED_RUN, SLED_RUN, SLED_RUN], 6)
	for i in 4:
		if i == 2:
			continue
		box(sc + sb * Vector3(-0.55 + i * 0.36, 0.122, 0), Vector3(0.2, 0.05, 0.82), SLED_SLAT, sb)
	box(sc + sb * Vector3(0.2, 0.025, 0.75), Vector3(0.2, 0.05, 0.82), SLED_SLAT.darkened(0.1), sb * Basis(Vector3.UP, 0.8))
	# фонарь на крюке у двери — тёплое пятно
	var lp := Vector3(DOOR + 0.4, 1.45, HD + LR + 0.14)
	Look.tube(b, [lp + Vector3(0, 0.3, -0.16), lp + Vector3(0, 0.3, 0.0), lp + Vector3(0, 0.14, 0.0)], [0.012, 0.012, 0.012], [STEEL, STEEL, STEEL], 6)
	box(lp, Vector3(0.16, 0.24, 0.16), LAMP_BODY)
	Look.ball(b, lp + Vector3(0, 0, 0.06), Vector3(0.06, 0.08, 0.04), LAMP)
	box(lp + Vector3(0, 0.14, 0), Vector3(0.12, 0.04, 0.12), LAMP_BODY)
	# стены твёрдые, в дверь можно войти
	var top := top_fb
	solid(Vector3(0, top * 0.5, -HD), Vector3(HW * 2 + 0.3, top, 0.32))
	for s: float in [-1.0, 1.0]:
		solid(Vector3(s * HW, top * 0.5, 0), Vector3(0.32, top, HD * 2 + 0.3))
		solid(Vector3(s * (HW + DOOR) * 0.5, top * 0.5, HD), Vector3(HW - DOOR + 0.15, top, 0.32))

# ---------- иглу ----------
const IR := 2.6        # внешний радиус купола
const IT := 0.42       # толщина стенки (кирпича)
const NRING := 7
const ECAP := 1.30     # где кончаются кольца (дальше — замковый блок)
const SNOW_A := Color("#F2F5FA")
const SNOW_B := Color("#E2E9F3")
const SHELL := Color("#C9D4E4")
const ICE_EDGE := Color("#A9CBE6")
const FLAG := Color("#E0662A")
const CRATE := Color("#6B4E3A")
const BLUE_TARP := Color("#3F5E86")
const HOLE_A := 1.3     # где провалился ряд (угол вокруг)
const HOLE_RING := 5
const TA := 0.7         # тоннель: полуширина внутри
const TB := 1.75        # высота внутри (герой проходит не пригибаясь)
const TT := 0.34        # толщина арки

func _sph(r: float, a: float, e: float) -> Vector3:
	return Vector3(sin(a) * cos(e) * r, sin(e) * r, cos(a) * cos(e) * r)

func _ring_n(i: int) -> int:
	var em := (i + 0.5) * ECAP / NRING
	return maxi(6, int(round(TAU * (IR - IT * 0.5) * cos(em) / 0.62)))

func _in_door(p: Vector3, grow: float) -> bool:
	if p.z <= 0.0:
		return false
	var ax := TA + grow
	var by := TB + grow
	return (p.x * p.x) / (ax * ax) + (p.y * p.y) / (by * by) < 1.0

func _is_hole(i: int, am: float) -> bool:
	var da := absf(wrapf(am - HOLE_A, -PI, PI))
	return (i == HOLE_RING and da < 0.45) or (i == HOLE_RING + 1 and da < 0.4)     # ряд выше над провалом тоже обвалился

## Снежный кирпич: 8 углов, фаска, чуть неровный (размер ±4 %, поворот ±2.5°, сдвиг по нормали ±0.03).
## tight — кирпич арки: строго по дуге (поворот ≤1°, без сдвига, не меньше своей ячейки).
func _brick(cs: Array, out: Vector3, col: Color, tight := false) -> void:
	var m := Vector3.ZERO
	for p: Vector3 in cs:
		m += p
	m /= 8.0
	var ax := Vector3(rng.randf() - 0.5, rng.randf() - 0.5, rng.randf() - 0.5).normalized()
	var rot := Basis(ax, deg_to_rad(rng.randf_range(-1.0, 1.0) if tight else rng.randf_range(-2.5, 2.5)))
	var sc := rng.randf_range(1.0, 1.02) if tight else rng.randf_range(0.97, 1.04)
	var off := Vector3.ZERO if tight else out * rng.randf_range(-0.03, 0.03)
	var q := []
	for p: Vector3 in cs:
		q.append(m + off + rot * ((p - m) * sc))
	bev(q, 0.05, col)

func _igloo() -> void:
	var ri := IR - IT
	var gap := 0.008     # шов между кирпичами
	var cells := []      # [кольцо, a0, a1, e0, e1, есть ли кирпич]
	for i in NRING:
		var e0 := i * ECAP / NRING
		var e1 := (i + 1) * ECAP / NRING
		var n := _ring_n(i)
		var off := fposmod(i * 0.37, 1.0)       # перевязка: швы соседних рядов не в одну линию
		for k in n:
			var a0 := (k + off) / float(n) * TAU
			var a1 := (k + 1 + off) / float(n) * TAU
			var am := (a0 + a1) * 0.5
			var em := (e0 + e1) * 0.5
			var mid := _sph(IR - IT * 0.5, am, em)
			var hole := _is_hole(i, am)
			var door := _in_door(mid, 0.15)
			cells.append([i, a0, a1, e0, e1, not hole, door])
			if hole or door:
				continue
			var ga := gap / ((IR - IT * 0.5) * cos(em))
			var ge := gap / IR
			var cs := []
			for c in 8:
				var a := a1 - ga if c & 1 else a0 + ga
				var e := e1 - ge if c & 2 else e0 + ge
				cs.append(_sph(IR if c & 4 else ri, a, e))
			var edge := (i >= HOLE_RING - 1 and i <= HOLE_RING + 1 and absf(wrapf(am - HOLE_A, -PI, PI)) < 0.45 + PI / n + 0.05)
			var col := ICE_EDGE if edge else (SNOW_A if (i + k) % 2 == 0 else SNOW_B).lerp(SNOW_SH, rng.randf() * 0.12)
			_brick(cs, _sph(1.0, am, em), col)
	# замковый блок на макушке
	var o_r := IR * cos(ECAP)
	var o_y := IR * sin(ECAP)
	var i_r := ri * cos(ECAP)
	var i_y := ri * sin(ECAP)
	var ref := Vector3(0, (o_y + i_y) * 0.5 + 0.1, 0)
	var ring_o := []
	var ring_i := []
	var ring_t := []
	for k in 8:
		var a := k / 8.0 * TAU
		ring_o.append(Vector3(sin(a) * (o_r - 0.02), o_y - 0.01, cos(a) * (o_r - 0.02)))
		ring_i.append(Vector3(sin(a) * (i_r - 0.02), i_y, cos(a) * (i_r - 0.02)))
		ring_t.append(Vector3(sin(a) * o_r * 0.55, IR - 0.03, cos(a) * o_r * 0.55))
	poly(ring_t, SNOW_A, ref)
	poly(ring_i, SNOW_A, ref)
	for k in 8:
		var k2 := (k + 1) % 8
		poly([ring_t[k], ring_t[k2], ring_o[k2], ring_o[k]], SNOW_A, ref)
		poly([ring_o[k], ring_o[k2], ring_i[k2], ring_i[k]], SNOW_B, ref)
	# подложка-купол посередине стенки: в швах видно её, а не небо; в дыре и в проёме её нет
	var rs := IR - 0.2
	for c: Array in cells:
		if not c[5]:
			continue
		var na := 4
		var ne := 3
		for u in na:
			for v in ne:
				var a0: float = lerpf(c[1], c[2], u / float(na))
				var a1: float = lerpf(c[1], c[2], (u + 1) / float(na))
				var e0: float = lerpf(c[3], c[4], v / float(ne))
				var e1: float = lerpf(c[3], c[4], (v + 1) / float(ne))
				var mid := _sph(rs, (a0 + a1) * 0.5, (e0 + e1) * 0.5)
				if _in_door(mid, 0.0):
					continue
				var q := [_sph(rs, a0, e0), _sph(rs, a1, e0), _sph(rs, a1, e1), _sph(rs, a0, e1)]
				poly(q, SHELL, Vector3.ZERO)
				poly(q, SHELL.darkened(0.1), mid * 2.0)
	# тоннель: арки из клиньев, шаг 0.42, глубина 0.44 (заходят друг в друга на 0.02);
	# задняя арка доходит сквозь стенку до внутренней поверхности купола — дыры над входом нет
	var arc := PI * sqrt(((TA + TT * 0.5) ** 2 + (TB + TT * 0.5) ** 2) * 0.5)
	var m := int(ceil(arc / 0.45))
	var zf := IR + 0.95
	var nk := 3
	for k in nk:
		var z1 := zf - k * 0.42
		var z0 := z1 - 0.44
		for j in m:
			var t0 := j / float(m) * PI + (0.002 if j > 0 else 0.0)
			var t1 := (j + 1) / float(m) * PI - (0.002 if j < m - 1 else 0.0)
			var cs := []
			for c in 8:
				var t := t1 if c & 1 else t0
				var ra := TA + (TT if c & 2 else 0.0)
				var rb := TB + (TT if c & 2 else 0.0)
				var x := cos(t) * ra
				var y := sin(t) * rb
				var z := z1 if c & 4 else z0
				if k == nk - 1 and not (c & 4):
					# торец — до внутренней поверхности купола (по внутренней кромке арки, один z на всю толщину:
					# наружная кромка остаётся в толще стенки и не торчит внутрь)
					var xi := cos(t) * TA
					var yi := sin(t) * TB
					z = sqrt(maxf(0.35 * 0.35, (ri - 0.02) ** 2 - xi * xi - yi * yi))
				cs.append(Vector3(x, y, z))
			var col := (SNOW_A if (j + k) % 2 == 0 else SNOW_B).lerp(SNOW_SH, rng.randf() * 0.1)
			var tm := (t0 + t1) * 0.5
			_brick(cs, Vector3(cos(tm), sin(tm), 0), col, true)
	# провал: обломки лежат на полу под дырой и снаружи у стены; внутри намело сугроб
	var hc := _sph(ri - 0.9, HOLE_A, 0.0)
	snow_lump(Vector3(hc.x, -0.12, hc.z), Vector3(0.85, 0.5, 0.7))
	for q: Vector2 in [Vector2(0.55, -0.25), Vector2(1.15, 0.25), Vector2(0.45, 0.5)]:
		var p := _sph(ri - q.x, HOLE_A + q.y, 0.0)
		var bs := Basis(Vector3.UP, rng.randf() * TAU)
		bev_box(Vector3(p.x, 0.17, p.z), Vector3(0.55, 0.34, 0.36), SNOW_B, bs)
	for i in 2:
		var p := _sph(IR + 0.55 + i * 0.5, HOLE_A + (i - 0.5) * 0.6, 0.0)
		bev_box(Vector3(p.x, 0.15, p.z), Vector3(0.52, 0.3, 0.34), SNOW_B.darkened(0.03), Basis(Vector3.UP, rng.randf() * TAU))
	# внутри: шкура, лампа на ящике
	Look.ball(b, Vector3(-0.3, 0.0, -0.6), Vector3(1.0, 0.04, 0.75), Color(0.52, 0.38, 0.27))
	box(Vector3(-1.05, 0.175, 0.55), Vector3(0.35, 0.35, 0.35), CRATE)
	# свеча на ящике: цилиндр 0.03 × 0.12, огонёк и слабый свет
	var cn := Vector3(-1.05, 0.35, 0.55)
	ctube([cn, cn + Vector3(0, 0.12, 0)], [0.03, 0.03], [Color("#EDE3C8"), Color("#F3EBD6")], 10)
	rope([cn + Vector3(0, 0.115, 0), cn + Vector3(0, 0.14, 0)], DARK, 0.004)
	Look.ball(b, cn + Vector3(0, 0.165, 0), Vector3(0.014, 0.03, 0.014), Color("#FFB347"))
	var lt := OmniLight3D.new()
	lt.position = cn + Vector3(0, 0.2, 0)
	lt.light_color = Color("#FFB347")
	lt.light_energy = 0.6
	lt.omni_range = 1.5
	add_child(lt)
	# у входа: сложенный синий брезент на снегу, лыжи и палка с флажком воткнуты в снег
	var tb := Basis(Vector3.UP, 0.4)
	box(Vector3(1.55, 0.03, IR + 1.1), Vector3(0.9, 0.06, 0.7), BLUE_TARP, tb)
	box(Vector3(1.55, 0.075, IR + 1.1) + tb * Vector3(0.1, 0, -0.05), Vector3(0.6, 0.03, 0.55), BLUE_TARP.darkened(0.1), tb)
	for s: float in [-1.0, 1.0]:
		var sk := Vector3(-1.45 + s * 0.13, 0.0, IR + 1.25)
		box(sk + Vector3(0, 0.62, 0), Vector3(0.09, 1.65, 0.025), Color(0.78, 0.22, 0.18), Basis(Vector3.UP, 0.3) * Basis(Vector3.BACK, s * 0.05))
	var pole := Vector3(-IR - 1.2, 0, 1.0)
	Look.tube(b, [pole + Vector3(0, -0.25, 0), pole + Vector3(0, 1.5, 0)], [0.022, 0.022], [STEEL, STEEL], 6)
	box(pole + Vector3(0.19, 1.36, 0), Vector3(0.36, 0.24, 0.012), FLAG)
	for i in 7:
		var a := rng.randf() * TAU
		if absf(wrapf(a, -PI, PI)) < 0.6:
			continue
		drift(Vector3(sin(a) * (IR + 0.3), 0, cos(a) * (IR + 0.3)), true)
	# стены твёрдые: кольца брусков ярусами по куполу (камера не уходит в стену), вход свободен
	var n := 14
	for tier: Vector3 in [Vector3(0.0, 0.9, IR - IT * 0.5), Vector3(0.9, 1.6, 1.95), Vector3(1.6, 2.1, 1.3)]:
		var r := tier.z
		for k in n:
			var a := (k + 0.5) / float(n) * TAU
			if absf(wrapf(a, -PI, PI)) < 0.35:
				continue
			solid(Vector3(sin(a) * r, (tier.x + tier.y) * 0.5, cos(a) * r), Vector3(TAU * r / n + 0.1, tier.y - tier.x, IT), a)
	solid(Vector3(0, 2.25, 0), Vector3(1.2, 0.3, 1.2))           # потолок
	for s: float in [-1.0, 1.0]:
		solid(Vector3(s * (TA + TT * 0.5), TB * 0.5, IR + 0.3), Vector3(TT, TB, 1.5))

# ---------- убежище скалолаза на уступе ----------
const DECK := Color("#B09878")
const BEAM := Color("#6B5440")
const BAG := Color("#2F5E8E")
const RED_ROPE := Color("#C23A2E")
const TARP := Color("#D9822F")
const AXE := Color("#B8BCC2")

func _perch() -> void:
	# настил на стойках: стойка сбоку от балки (обвязана), балка лежит на её верху, доски — на балках
	var deck_y := 0.55
	var dz0 := -1.0
	var dz1 := 2.2
	var beam_y := deck_y - 0.03 - 0.07 + 0.01
	var beams := [dz0 + 0.15, 0.6, dz1 - 0.15]
	for i in 9:
		var x := -1.4 + i * 0.35
		box(Vector3(x, deck_y, (dz0 + dz1) * 0.5), Vector3(0.31, 0.06, dz1 - dz0), DECK.lerp(DECK.darkened(0.15), rng.randf()))
	for z: float in beams:
		log_(Vector3(-1.62, beam_y, z), Vector3(1.62, beam_y, z), 0.07, BEAM)
		for x: float in [-1.5, 1.5]:
			var pz: float = z + (0.125 if z < 1.0 else -0.125)
			log_(Vector3(x, -0.3, pz), Vector3(x, beam_y + 0.06, pz), 0.06, OLD)
			lash(Vector3(x, beam_y, (z + pz) * 0.5), Vector3.UP, 0.27, 0.14)
	# тент на двух А-рамах (жерди r 0.05, ноги в землю на 0.15), конёк-жердь лежит в развилках
	var za := -1.3
	var zb := 2.5
	var ah := deck_y + 2.35                 # где жерди перекрещиваются
	var foot := 1.9
	var phi := atan2(foot, ah + 0.15)       # наклон жерди от вертикали
	for z: float in [za, zb]:
		for s: float in [-1.0, 1.0]:
			var f := Vector3(s * foot, -0.15, z)
			var cr := Vector3(0, ah, z)
			log_(f, f + (cr - f) * 1.09, 0.05, LOG)        # жерди заходят за перекрестье
		lash(Vector3(0, ah, z), Vector3.BACK, 0.12, 0.12, RED_ROPE)
	var ridge_y := ah + (0.05 + 0.04) / sin(phi) - 0.01   # конёк лежит в развилке, касаясь обеих жердей
	log_(Vector3(0, ridge_y, za - 0.12), Vector3(0, ridge_y, zb + 0.12), 0.04, LOG.lightened(0.05))
	# полотно: от конька вниз, край на 1.65 м над настилом (стоящий герой не упирается); концы — внутри рам;
	# два куска по скату, посередине провис 0.08
	var edge_y := deck_y + 1.65
	var ex := 1.75
	for s: float in [-1.0, 1.0]:
		var top := Vector3(0.0, ridge_y + 0.04, 0)
		var low := Vector3(ex, edge_y, 0)
		var mid := top.lerp(low, 0.5) - Vector3(0, 0.08, 0)
		for seg: Array in [[top, mid], [mid, low]]:
			var cs := []
			for c in 8:
				var q: Vector3 = seg[1] if c & 1 else seg[0]
				var z := (zb - 0.06) if c & 4 else (za + 0.06)
				cs.append(Vector3(s * q.x, q.y + (0.03 if c & 2 else 0.0), z))
			hexa(cs, TARP if s < 0.0 else TARP.darkened(0.15))
		# оттяжки к колышкам под ~45°
		for z: float in [za + 0.1, (za + zb) * 0.5, zb - 0.1]:
			var a := Vector3(s * ex, edge_y, z)
			var e := Vector3(s * (ex + 2.1), 0.06, z)
			rope_sag(a, e, 0.03, ROPE, 0.012)
			log_(e + Vector3(0, -0.2, 0), e + Vector3(s * 0.04, 0.1, 0), 0.03, DARK)
	for z: float in [za, zb]:
		# передняя — вбок на 0.8 м от оси входа, не поперёк прохода
		var e := Vector3(0.8 if z > 0.0 else 0.0, 0.06, z + (2.4 if z > 0.0 else -2.4))
		rope_sag(Vector3(0, ah + 0.1, z), e, 0.03, RED_ROPE, 0.012)
		log_(e + Vector3(0, -0.2, 0), e + Vector3(0, 0.1, signf(z) * 0.04), 0.03, DARK)
	# на настиле: спальник, моток красной верёвки, ящик
	var top_d := deck_y + 0.03
	ctube([Vector3(-0.6, top_d + 0.17, -0.6), Vector3(-0.6, top_d + 0.19, 0.3), Vector3(-0.55, top_d + 0.17, 1.2)], [0.17, 0.19, 0.17], [BAG, BAG, BAG.darkened(0.1)], 12)
	for k in 6:
		Look.tube(b, _ring_pts(Vector3(0.75, top_d + 0.024 + k * 0.035, 1.35), 0.22), _arr(13, 0.024), _arr(13, RED_ROPE.lerp(RED_ROPE.darkened(0.2), k % 2)), 6)
	box(Vector3(0.9, top_d + 0.2, -0.4), Vector3(0.6, 0.4, 0.45), LOG.lightened(0.1))
	box(Vector3(0.9, top_d + 0.42, -0.4), Vector3(0.64, 0.04, 0.49), DARK)
	# ледоруб воткнут в снег у края настила
	var axb := Basis(Vector3.BACK, 0.2)
	var ax := Vector3(-2.2, -0.2, 2.6)
	box(ax + axb * Vector3(0, 0.45, 0), Vector3(0.05, 0.9, 0.05), Color(0.22, 0.24, 0.30), axb)
	box(ax + axb * Vector3(0, 0.92, 0), Vector3(0.45, 0.08, 0.05), AXE, axb)
	# сугробы — холмики, наполовину в земле (не плоские блины)
	for i in 4:
		var a := rng.randf() * TAU
		snow_lump(Vector3(sin(a) * 3.6, -0.22, cos(a) * 3.6), Vector3(0.8, rng.randf_range(0.46, 0.55), 0.65))
	# ступенька 0.28 м перед настилом: доска на двух чурках
	var stz := dz1 + 0.22
	for x: float in [-0.36, 0.36]:
		log_(Vector3(x, -0.1, stz), Vector3(x, 0.24, stz), 0.09, OLD)
	box(Vector3(0, 0.255, stz), Vector3(1.0, 0.05, 0.32), DECK.darkened(0.08))
	solid(Vector3(0, 0.09, stz), Vector3(1.0, 0.38, 0.32))
	# твёрдое: настил (на него можно залезть)
	solid(Vector3(0, deck_y * 0.5, (dz0 + dz1) * 0.5), Vector3(3.3, deck_y + 0.06, dz1 - dz0))

# ---------- полка скалолаза на скале ----------
const LG_D := 0.875    # как terrain.LG_D (полувылет настила)
const PLATE := Color("#8A8F96")
const CABLE := Color("#9AA0A8")

## Анкер в скале с кольцом: at — точка на скале, n — наружу.
func _eye(at: Vector3, n: Vector3, ring := true) -> void:
	rope([at - n * 0.08, at + n * 0.05], STEEL, 0.015)
	if ring:
		var x := n.cross(Vector3.UP).normalized()
		if x.length() < 0.1:
			x = Vector3.RIGHT
		var pts := []
		for i in 9:
			var a := i / 8.0 * TAU
			pts.append(at + n * 0.1 + (x * cos(a) + Vector3.UP * sin(a)) * 0.045)
		rope(pts, STEEL, 0.01)

func _ledge(lg: Dictionary) -> void:
	var bd: Dictionary = lg.bd
	var side := 0.0 if bd.is_empty() else float(bd.s)
	_deck(lg, side, true)
	if bd.has("lnd"):
		# соседняя полочка: своя система координат (своя стенка), свой меш и свои столкновения
		var n := Node3D.new()
		n.transform = bd.rel
		add_child(n)
		var keep = b
		var keep_h := holder
		b = Trees.Builder.new()
		holder = n
		_deck(bd.lnd, float(bd.lnd.side), false)
		var mi := MeshInstance3D.new()
		mi.mesh = b.commit(Cabin.flat_mat())
		n.add_child(mi)
		b = keep
		holder = keep_h
	if not bd.is_empty():
		_bridge(bd)

## Настил на скале: ригель, брусья, укосины, доски, перила, растяжки. side — бок с мостиком (0 — нет).
func _deck(lg: Dictionary, side: float, main: bool) -> void:
	var w: float = lg.w
	var rb: float = lg.rb
	var eye: Dictionary = lg.eye
	var px := w - 0.175          # стойки перил — вплотную к крайним брусьям
	# 1. ригель вдоль скалы: задняя грань на 0.02 в скале; где скала дальше — подкладки
	box(Vector3(0, -0.24, rb + 0.06), Vector3(w * 2.0, 0.14, 0.12), BEAM)
	for s: Array in lg.sh:
		var g: float = s[1]
		var sx := clampf(float(s[0]), -w + 0.12, w - 0.12)
		box(Vector3(sx, -0.24, rb - g * 0.5 + 0.01), Vector3(0.2, 0.12, g + 0.02), OLD.darkened(0.1))
	var ax := [-w + 0.3, 0.2, w - 0.3] if main else [-w + 0.3, w - 0.3]
	for x: float in ax:
		var p := Vector3(x, -0.24, rb + 0.12)
		rope([p - Vector3(0, 0, 0.3), p + Vector3(0, 0, 0.03)], STEEL, 0.02)
		Look.tube(b, [p + Vector3(0, 0, -0.004), p + Vector3(0, 0, 0.012)], [0.04, 0.04], [STEEL, STEEL], 10)
	# 2. три бруса на ригеле, задним концом в скалу
	for m: Array in lg.bm:
		var x: float = m[0]
		box(Vector3(x, -0.10, (float(m[1]) + LG_D - 0.05) * 0.5), Vector3(0.1, 0.14, LG_D - 0.05 - float(m[1])), BEAM.lightened(0.05))
	# 3. укосины от низа бруса к стальной пластине на скале (по точке касания скалы)
	for r: Array in lg.br:
		var x: float = r[0]
		var B: Vector3 = r[1]
		var n: Vector3 = r[2]
		var T := Vector3(x, -0.17, 0.42)
		var xx := Vector3.RIGHT
		var zz := xx.cross(n).normalized()
		xx = n.cross(zz).normalized()
		var pb := Basis(xx, n, zz)
		box(B + n * 0.005, Vector3(0.16, 0.02, 0.2), PLATE, pb)
		for o: float in [-0.065, 0.065]:
			var bp := B + pb * Vector3(0, 0.0, o)
			rope([bp - n * 0.05, bp + n * 0.03], STEEL.darkened(0.2), 0.012)
		bar(B + n * 0.015, T + Vector3(0, 0.03, 0), 0.08, 0.08, BEAM, Vector3.RIGHT)
	# 4. доски поперёк брусьев, зазор 0.015, низ утоплен в брусья на 0.01
	#    на каждой пятой доске — полоска снега 0.04 (лагерь брошен)
	var z := -LG_D
	var nbd := 0
	while z < LG_D - 0.01:
		var bw := minf(0.18, LG_D - z)
		box(Vector3(rng.randf_range(-0.02, 0.02), -0.02, z + bw * 0.5), Vector3(w * 2.0, 0.04, bw), DECK.lerp(DECK.darkened(0.18), rng.randf()))
		if nbd % 5 == 2:
			var sl := rng.randf_range(0.5, 1.1)
			var sx := rng.randf_range(-w + 0.15 + sl * 0.5, w - 0.15 - sl * 0.5)
			bev_box(Vector3(sx, 0.015, z + bw * 0.5), Vector3(sl, 0.04, bw - 0.02), Color("#E8EEF5"), Basis.IDENTITY, 0.012)
		nbd += 1
		z += bw + 0.015
	# 5. перила: стойки сбоку брусьев (от низа бруса до 1.0 м), верёвки на 1.0 и 0.5;
	#    у большой полки слева на внешнем краю — проём под лестницу; на боку с мостиком — проём
	var posts := [Vector3(-px, 0, LG_D - 0.075), Vector3(px, 0, LG_D - 0.075)]
	if main:
		posts.append(Vector3(0.0, 0, LG_D - 0.025))
	for s: float in [-1.0, 1.0]:
		posts.append(Vector3(s * px, 0, -0.45))
	for p: Vector3 in posts:
		box(Vector3(p.x, (1.0 - 0.17) * 0.5, p.z), Vector3(0.05, 1.17, 0.05), OLD)
	for h: float in [1.0, 0.5]:
		var hh := h - 0.04
		if main:
			rope_sag(Vector3(0.0, hh, LG_D - 0.025), Vector3(px, hh, LG_D - 0.075), 0.03, ROPE)
		else:
			rope_sag(Vector3(-px, hh, LG_D - 0.075), Vector3(px, hh, LG_D - 0.075), 0.03, ROPE)
		for s: float in [-1.0, 1.0]:
			var key := ("l" if s < 0.0 else "r") + ("10" if h > 0.7 else "05")
			var e: Vector3 = eye[key]
			rope_sag(e + Vector3(0, 0, 0.1), Vector3(s * px, hh, -0.45), 0.03, ROPE)
			if s != side:
				rope_sag(Vector3(s * px, hh, -0.45), Vector3(s * px, hh, LG_D - 0.075), 0.03, ROPE)
	for k: String in ["l10", "l05", "r10", "r05"]:
		_eye(eye[k], Vector3.BACK)
	# 6. растяжки: от уголков у основания угловых стоек к кольцам в скале на 2 м выше
	for s: float in [-1.0, 1.0]:
		if s == side:
			continue      # на боку с мостиком растяжка прошла бы сквозь его перила
		var e: Vector3 = eye["gl" if s < 0.0 else "gr"]
		var a := Vector3(s * (w - 0.03), 0.05, LG_D - 0.02)
		box(Vector3(s * (w - 0.11), 0.05, LG_D - 0.02), Vector3(0.14, 0.05, 0.04), PLATE)
		rope([a, e + Vector3(0, 0, 0.1)], CABLE, 0.012)
		_eye(e, Vector3.BACK)
	# твёрдое: настил вровень с досками, перила тонкими стенками; со стороны скалы — ничего
	_solid_b(Vector3(0, -0.075, 0), Vector3(w * 2.0, 0.15, LG_D * 2.0), Basis.IDENTITY)
	if main:
		_solid_b(Vector3(px * 0.5, 0.5, LG_D + 0.02), Vector3(px + 0.05, 1.0, 0.05), Basis.IDENTITY)
	else:
		_solid_b(Vector3(0, 0.5, LG_D + 0.02), Vector3(w * 2.0, 1.0, 0.05), Basis.IDENTITY)
	for s: float in [-1.0, 1.0]:
		if s != side:
			_solid_b(Vector3(s * (px + 0.025), 0.5, 0.0), Vector3(0.05, 1.0, LG_D * 2.0), Basis.IDENTITY)
		else:
			_solid_b(Vector3(s * (px + 0.025), 0.5, -0.66), Vector3(0.05, 1.0, 0.42), Basis.IDENTITY)
	if not main:
		for k in 4:
			Look.tube(b, _ring_pts(Vector3(-0.2, 0.022 + k * 0.036, -0.5), 0.18), _arr(13, 0.022), _arr(13, ROPE.lerp(ROPE.darkened(0.2), k % 2)), 6)
		return
	# верёвочная лестница с внешнего края до земли (за неё цепляются ледорубы)
	var ld: Array = lg.ld
	var xl: float = ld[0]
	var zl := LG_D + 0.06
	#    концы верёвок уходят под настил и обмотаны вокруг центрального бруса
	var cbx: float = lg.bm[1][0] if lg.bm.size() > 1 else 0.0
	var lz := LG_D - 0.3
	for k in 2:
		var x := xl + (k * 2 - 1) * 0.22
		var g: float = ld[1 + k]
		var sd := signf(x - cbx) if absf(x - cbx) > 0.06 else 1.0
		var tie := Vector3(cbx + sd * 0.068, -0.10 + (k - 0.5) * 0.05, lz)
		rope([tie, Vector3(lerpf(tie.x, x, 0.5), -0.075, lerpf(lz, zl, 0.5)), Vector3(x, -0.07, zl - 0.02), Vector3(x, -0.1, zl), Vector3(x, g + 0.02, zl)], RED_ROPE, 0.018)
	lash(Vector3(cbx, -0.10, lz), Vector3.BACK, 0.1, 0.14, RED_ROPE)
	var lowest := maxf(float(ld[1]), float(ld[2]))
	var y := -0.3
	while y > lowest + 0.08:
		box(Vector3(xl, y, zl), Vector3(0.5, 0.035, 0.05), BEAM.lightened(0.15))
		y -= 0.3
	_solid_b(Vector3(xl, lowest * 0.5, zl + 0.02), Vector3(0.5, -lowest, 0.06), Basis.IDENTITY)
	# у скалы: спальник, моток красной верёвки, термос, кружка; карабины на анкере
	ctube([Vector3(-0.95, 0.15, -0.6), Vector3(-0.55, 0.17, -0.62), Vector3(-0.15, 0.15, -0.6)], [0.15, 0.17, 0.15], [BAG, BAG, BAG.darkened(0.1)], 12)
	for k in 5:
		Look.tube(b, _ring_pts(Vector3(0.28, 0.022 + k * 0.036, -0.55), 0.2), _arr(13, 0.022), _arr(13, RED_ROPE.lerp(RED_ROPE.darkened(0.2), k % 2)), 6)
	ctube([Vector3(0.72, 0.0, -0.62), Vector3(0.72, 0.3, -0.62)], [0.05, 0.05], [Color("#4A7A5A"), Color("#4A7A5A")], 10)
	ctube([Vector3(0.72, 0.3, -0.62), Vector3(0.72, 0.34, -0.62)], [0.04, 0.04], [Color(0.2, 0.2, 0.2), Color(0.2, 0.2, 0.2)], 10)
	ctube([Vector3(0.88, 0.0, -0.5), Vector3(0.88, 0.1, -0.5)], [0.045, 0.045], [Color("#D9D2C0"), Color("#D9D2C0")], 10)
	_eye(eye.cb, Vector3.BACK)
	var cb: Vector3 = eye.cb + Vector3(0, 0, 0.1)
	for i in 3:
		var p := cb + Vector3((i - 1) * 0.035, -0.05, 0.0)
		rope([p, p + Vector3(0.0, -0.08, 0.01), p + Vector3(0.02, -0.11, 0.01)], [Color("#D04030"), Color("#E0B030"), STEEL][i], 0.008)

## Куда крепится конец мостика: f — система координат настила, sd — бок, w — полуширина.
## Возвращает [обвязка несущей верёвки у крайнего бруса (по z), стойка проёма у скалы, угловая стойка].
func _bridge_end(f: Transform3D, sd: float, w: float) -> Array:
	return [f * Vector3(sd * (w - 0.25), -0.10, 0.0), f * Vector3(sd * (w - 0.175), 0.95, -0.45), f * Vector3(sd * (w - 0.175), 0.95, LG_D - 0.075)]

## Навесной мостик от бока полки к уступу или к соседней полочке.
func _bridge(bd: Dictionary) -> void:
	var s: float = bd.s
	var d: Vector3 = bd.d
	var L: float = bd.L
	var sag: float = bd.sag
	var E: Vector3 = bd.E
	var lat := Vector3(-d.z, 0, d.x)
	var S := Vector3(s * 1.3, 0, 0.2)
	var cy := func(t: float) -> float: return E.y * t - sag * 4.0 * t * (1.0 - t)
	var at := func(t: float, l: float, h: float) -> Vector3: return S + (E - S) * Vector3(t, 0, t) + lat * l + Vector3(0, cy.call(t) + h, 0)
	var pair := bd.has("lnd")
	var ends := [_bridge_end(Transform3D.IDENTITY, s, 1.3)]
	if pair:
		ends.append(_bridge_end(bd.rel, float(bd.lnd.side), 0.8))
	# две несущие верёвки под досками; на полке обмотаны вокруг крайнего бруса
	for l: float in [-0.45, 0.45]:
		var pts := []
		for i in 17:
			pts.append(at.call(i / 16.0, l, -0.065))
		rope(pts, ROPE, 0.025)
		for k in ends.size():
			var p0: Vector3 = pts[0] if k == 0 else pts[16]
			var f: Transform3D = Transform3D.IDENTITY if k == 0 else bd.rel
			var loc := f.affine_inverse() * p0
			var sd := s if k == 0 else float(bd.lnd.side)
			var w := 1.3 if k == 0 else 0.8
			var wrap := f * Vector3(sd * (w - 0.25), -0.10, loc.z)
			rope([f * Vector3(sd * (w - 0.18), -0.065, loc.z), p0], ROPE, 0.025)
			lash(wrap, f.basis * Vector3.BACK, 0.1, 0.14)
	# доски 1.1 × 0.18 × 0.04 с шагом 0.24, низ доски — на верху верёвок; одной нет
	var n := int((L - 0.2) / 0.24)
	var miss := 3 + rng.randi() % maxi(1, n - 6)
	for i in n:
		if i == miss:
			continue
		var t := (0.14 + i * 0.24) / L
		var t2 := minf(1.0, t + 0.02)
		var p: Vector3 = at.call(t, 0.0, -0.02)
		var q: Vector3 = at.call(t2, 0.0, -0.02)
		var fw := (q - p).normalized()
		var up := lat.cross(fw).normalized()
		if up.y < 0.0:
			up = -up
		box(p, Vector3(1.1, 0.04, 0.18), DECK.lerp(DECK.darkened(0.2), rng.randf()), Basis(lat, up, lat.cross(up).normalized()))
	# перила-верёвки: от конца до конца на 0.95, свой провис 0.25 (8 отрезков), подвесы через три доски
	var rail := func(t: float, l: float) -> Vector3:
		var a: Vector3 = at.call(0.0, l, 0.95)
		var c: Vector3 = at.call(1.0, l, 0.95)
		var q: Vector3 = at.call(t, l, 0.95)
		return Vector3(q.x, lerpf(a.y, c.y, t) - 0.25 * 4.0 * t * (1.0 - t), q.z)
	for l: float in [-0.55, 0.55]:
		var pts := []
		for i in 9:
			pts.append(rail.call(i / 8.0, l))
		rope(pts, ROPE, 0.025)
		var i := 2
		while i < n - 1:
			var t := (0.14 + i * 0.24) / L
			var tq := t * 8.0
			var i0 := clampi(int(tq), 0, 7)
			var on: Vector3 = (pts[i0] as Vector3).lerp(pts[i0 + 1], tq - i0)       # точка на самой верёвке (по отрезку)
			rope([on, at.call(t, l * 0.82, -0.065)], ROPE, 0.012)
			i += 3
	# концы перил — к стойкам проёма
	for k in ends.size():
		var e: Array = ends[k]
		for l: float in [-0.55, 0.55]:
			var p0: Vector3 = at.call(0.0 if k == 0 else 1.0, l, 0.95)
			var post: Vector3 = e[1] if p0.distance_to(e[1]) < p0.distance_to(e[2]) else e[2]
			rope([post, p0], ROPE, 0.02)
	if not pair:
		# на уступе — два столба 0.12 × 0.12 × 1.1 (вкопаны на 0.35)
		var pl: Array = bd.pl
		for k in 2:
			var l: float = 0.55 if k == 0 else -0.55
			var g: float = pl[k]
			var base := E + d * 0.15 + lat * l
			var c := Vector3(base.x, g + (1.1 - 0.35) * 0.5, base.z)
			box(c, Vector3(0.12, 1.45, 0.12), OLD, Basis(Vector3.UP, atan2(d.x, d.z)))
			rope([Vector3(base.x, g + 0.95, base.z), at.call(1.0, l, 0.95)], ROPE, 0.02)
			rope([Vector3(base.x, g + 0.1, base.z), at.call(1.0, l * 0.82, -0.065)], ROPE, 0.025)
	# твёрдое: короба по 1 м по провису (перекрытие 0.05) и боковые стенки
	var segs := int(ceil(L))
	for i in segs:
		var t0 := i / float(segs)
		var t1 := (i + 1) / float(segs)
		var p0: Vector3 = at.call(t0, 0.0, 0.0)
		var p1: Vector3 = at.call(t1, 0.0, 0.0)
		var fw := (p1 - p0)
		var ln := fw.length() + 0.05
		fw = fw.normalized()
		var up := lat.cross(fw).normalized()
		if up.y < 0.0:
			up = -up
		var bs := Basis(lat, up, lat.cross(up).normalized())
		var mid := (p0 + p1) * 0.5 - up * 0.05
		_solid_b(mid, Vector3(1.1, 0.1, ln), bs)
		for l: float in [-0.6, 0.6]:
			_solid_b(mid + lat * l + up * 0.55, Vector3(0.05, 1.0, ln), bs)

var holder: Node3D = null       # куда класть столкновения (по умолчанию — сам лагерь)

func _solid_b(c: Vector3, s: Vector3, bs: Basis) -> void:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = s
	cs.shape = sh
	sb.add_child(cs)
	sb.transform = Transform3D(bs, c)
	(holder if holder != null else self).add_child(sb)
