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
	"hut": [Vector3(-1.05, 0, -0.85), Vector3(0.95, 0, -0.95), Vector3(-1.2, 0, 0.55)],
	"igloo": [Vector3(-0.75, 0, -0.55), Vector3(0.8, 0, -0.45), Vector3(0.0, 0, -1.3)],
	"perch": [Vector3(-1.5, 0, 1.3), Vector3(1.55, 0, 1.2), Vector3(0.1, 0, -1.6)],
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

func _hut() -> void:
	var top := ROWS * PITCH
	for k in ROWS:
		var y := LR + k * PITCH
		var off := (PITCH * 0.5) if k % 2 == 1 else 0.0
		# задняя стена и боковые (правая сзади обвалилась сверху)
		log_(Vector3(-HW - 0.3, y + off * 0.0, -HD), Vector3(HW + 0.3, y, -HD), LR, LOG)
		log_(Vector3(-HW, y + PITCH * 0.5, -HD - 0.3), Vector3(-HW, y + PITCH * 0.5, HD + 0.3), LR, LOG)
		if k < 4:
			log_(Vector3(HW, y + PITCH * 0.5, -HD - 0.3), Vector3(HW, y + PITCH * 0.5, HD + 0.3), LR, LOG)
		else:
			log_(Vector3(HW, y + PITCH * 0.5, -0.1 + (k - 4) * 0.35), Vector3(HW, y + PITCH * 0.5, HD + 0.3), LR, LOG)
		# передняя: проём двери, над ним — перемычка
		if k < ROWS - 1:
			log_(Vector3(-HW - 0.3, y, HD), Vector3(-DOOR, y, HD), LR, LOG)
			log_(Vector3(DOOR, y, HD), Vector3(HW + 0.3, y, HD), LR, LOG)
		else:
			log_(Vector3(-HW - 0.3, y, HD), Vector3(HW + 0.3, y, HD), LR, LOG)
	# обвалившиеся брёвна лежат у правой стены
	for i in 3:
		var z := -1.2 + i * 0.5
		log_(Vector3(HW + 0.4 + i * 0.25, LR, z - 0.9), Vector3(HW + 1.2 + i * 0.1, LR, z + 0.9), LR, OLD)
	# фронтоны (конёк вдоль X): брёвна вдоль Z, всё короче
	var rise := 1.05
	for s: float in [-1.0, 1.0]:
		for k in 4:
			var y := top + LR + k * 0.27
			var hz := (HD + 0.1) * (1.0 - (k + 0.5) / 4.0)
			if s > 0.0 and k >= 2:
				continue      # с обвалившейся стороны фронтон тоже рассыпался
			log_(Vector3(s * HW, y, -hz), Vector3(s * HW, y, hz), LR * 0.9, LOG)
	# крыша: два ската из досок, справа дыра; сверху лежит снег
	var ang := atan2(rise, HD + 0.4)
	var slope_l := (HD + 0.45) / cos(ang)
	for s: float in [-1.0, 1.0]:
		var bs := Basis(Vector3.RIGHT, s * ang)
		var mid := Vector3(0, top + LR * 2.0 + rise * 0.5, s * (HD + 0.45) * 0.5)
		if s > 0.0:
			box(mid + Vector3(-HW * 0.45, 0, 0), Vector3(HW * 1.4, 0.1, slope_l), DARK.lerp(OLD, 0.5), bs)
			box(mid + Vector3(HW * 0.95, -0.05, 0.25), Vector3(0.7, 0.1, slope_l * 0.55), DARK.lerp(OLD, 0.5), bs)      # огрызок ската за дырой
			box(mid + Vector3(-HW * 0.45, 0.1, 0), Vector3(HW * 1.3, 0.12, slope_l * 0.95), SNOW, bs)
		else:
			box(mid, Vector3(HW * 2 + 0.7, 0.1, slope_l), DARK.lerp(OLD, 0.5), bs)
			box(mid + Vector3(0, 0.1, 0), Vector3(HW * 2 + 0.5, 0.14, slope_l * 0.95), SNOW, bs)
	log_(Vector3(-HW - 0.4, top + LR * 2.0 + rise + 0.05, 0), Vector3(HW * 0.2, top + LR * 2.0 + rise + 0.05, 0), LR * 0.8, OLD)
	# дверь нараспашку на одной петле, перекошена
	var hinge := Vector3(-DOOR, 0.05, HD + 0.12)
	var db := Basis(Vector3.UP, 1.9) * Basis(Vector3.FORWARD, 0.12)
	box(hinge + db * Vector3(DOOR, 0.85, 0), Vector3(DOOR * 2.0 - 0.05, 1.7, 0.07), OLD, db)
	# внутри: лежанка, печка-буржуйка с трубой через крышу, сугроб из дыры
	box(Vector3(0.6, 0.25, -HD + 0.45), Vector3(2.0, 0.08, 0.7), OLD)
	for x: float in [-0.35, 1.55]:
		box(Vector3(x, 0.12, -HD + 0.45), Vector3(0.08, 0.24, 0.6), DARK)
	box(Vector3(-HW + 0.5, 0.35, -HD + 0.5), Vector3(0.55, 0.7, 0.5), Color(0.20, 0.19, 0.19))
	Look.tube(b, [Vector3(-HW + 0.5, 0.7, -HD + 0.5), Vector3(-HW + 0.5, top + rise + 0.6, -HD + 0.5)], [0.07, 0.07], [Color(0.22, 0.21, 0.21), Color(0.22, 0.21, 0.21)], 10)
	snow_lump(Vector3(1.2, 0.1, 0.1), Vector3(1.0, 0.28, 0.9))
	# снаружи: сугробы у стен, поленница, сломанные сани
	for i in 6:
		var a := rng.randf() * TAU
		snow_lump(Vector3(cos(a) * (HW + 0.3), 0.05, sin(a) * (HD + 0.3)), Vector3(rng.randf_range(0.7, 1.3), rng.randf_range(0.22, 0.4), rng.randf_range(0.5, 0.9)))
	for k in 3:
		for i in 5 - k:
			var z := -1.3 + i * 0.3 + k * 0.15
			log_(Vector3(-HW - 0.55, 0.12 + k * 0.22, z), Vector3(-HW - 1.45, 0.12 + k * 0.22, z), 0.11, LOG.lightened(0.05))
	snow_lump(Vector3(-HW - 1.0, 0.75, -0.75), Vector3(0.6, 0.12, 0.8))
	var sb := Basis(Vector3.UP, 0.5) * Basis(Vector3.FORWARD, 0.25)
	var sc := Vector3(1.6, 0.18, HD + 1.6)
	for s: float in [-0.32, 0.32]:
		box(sc + sb * Vector3(0, -0.08, s), Vector3(1.5, 0.06, 0.06), DARK, sb)
	for i in 4:
		box(sc + sb * Vector3(-0.5 + i * 0.32, 0.02, 0), Vector3(0.18, 0.04, 0.7 - (0.3 if i == 2 else 0.0)), OLD, sb)
	# фонарь на гвозде у двери
	Look.ball(b, Vector3(DOOR + 0.35, 1.55, HD + 0.2), Vector3(0.1, 0.14, 0.1), Color(0.30, 0.24, 0.18))
	# стены твёрдые, в дверь можно войти
	solid(Vector3(0, top * 0.5, -HD), Vector3(HW * 2 + 0.3, top, 0.32))
	solid(Vector3(-HW, top * 0.5, 0), Vector3(0.32, top, HD * 2 + 0.3))
	solid(Vector3(HW, 0.6, 0), Vector3(0.32, 1.2, HD * 2 + 0.3))
	solid(Vector3(HW, top * 0.75, 0.9), Vector3(0.32, top * 0.5, HD))
	for s: float in [-1.0, 1.0]:
		var w := HW - DOOR + 0.15
		solid(Vector3(s * (DOOR + w * 0.5), top * 0.5, HD), Vector3(w, top, 0.32))

# ---------- иглу ----------
const IR := 2.45       # радиус купола
const IH := 2.35       # высота
const ENT := 0.62      # полуширина входа
const ENT_H := 1.7

func _igloo() -> void:
	var rings := 7
	for i in rings:
		var e0 := float(i) / rings * PI * 0.5
		var e1 := float(i + 1) / rings * PI * 0.5
		var em := (e0 + e1) * 0.5
		var rr := IR * cos(em)
		var y := IH * sin(em)
		var n := maxi(3, int(TAU * rr / 0.78))
		var bh := IH * (sin(e1) - sin(e0)) * 0.94
		for k in n:
			var a := (k + (0.5 if i % 2 == 1 else 0.0)) / float(n) * TAU
			var p := Vector3(sin(a) * rr, y, cos(a) * rr)
			# вход (+Z): блоков нет до высоты тоннеля
			if absf(wrapf(a, -PI, PI)) < 0.33 and y < ENT_H:
				continue
			# верх справа провалился
			if i >= 4 and wrapf(a - 1.3, -PI, PI) > -0.6 and wrapf(a - 1.3, -PI, PI) < 0.7:
				continue
			var out := Vector3(sin(a) * cos(em), sin(em), cos(a) * cos(em))
			var side := Vector3(cos(a), 0, -sin(a))
			var w := TAU * rr / n * 0.92
			box(p, Vector3(w, bh, 0.34), SNOW.lerp(SNOW_SH, rng.randf() * 0.6), Basis(side, out.cross(side).normalized(), out))
	# шапка
	box(Vector3(0, IH, 0), Vector3(0.6, 0.16, 0.6), SNOW)
	# тоннель входа: две стенки и крыша из блоков
	for k in 3:
		var z := IR * 0.85 + k * 0.42
		for s: float in [-1.0, 1.0]:
			box(Vector3(s * (ENT + 0.18), 0.45, z), Vector3(0.34, 0.9, 0.4), SNOW.lerp(SNOW_SH, rng.randf() * 0.5))
			box(Vector3(s * (ENT + 0.18), 1.25, z), Vector3(0.34, 0.7, 0.4), SNOW.lerp(SNOW_SH, rng.randf() * 0.5))
		if k < 2:
			box(Vector3(0, ENT_H + 0.12, z), Vector3(ENT * 2.0 + 0.7, 0.26, 0.4), SNOW.lerp(SNOW_SH, rng.randf() * 0.4))
	# упавшие блоки у провала и вокруг
	for i in 5:
		var a := 1.3 + rng.randf_range(-0.5, 0.5)
		var r := IR + rng.randf_range(0.4, 1.4)
		box(Vector3(sin(a) * r, 0.15, cos(a) * r), Vector3(0.7, 0.3, 0.34), SNOW_SH, Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.3, 0.3)))
	snow_lump(Vector3(0.9, 0.05, -0.3), Vector3(0.9, 0.35, 0.7))      # насыпало через дыру
	# внутри: шкура на полу, лампа
	Look.ball(b, Vector3(-0.2, 0.02, -0.6), Vector3(1.0, 0.04, 0.75), Color(0.45, 0.33, 0.24))
	Look.ball(b, Vector3(0.6, 0.15, 0.6), Vector3(0.12, 0.15, 0.12), Color(0.55, 0.45, 0.25))
	# снаружи: лыжи и палки воткнуты в снег, сугробы
	for s: float in [-1.0, 1.0]:
		var sbs := Basis(Vector3.FORWARD, s * 0.12) * Basis(Vector3.RIGHT, -0.15)
		box(Vector3(-IR - 0.9 + s * 0.14, 0.85, 0.6), Vector3(0.09, 1.8, 0.025), Color(0.70, 0.22, 0.18), sbs)
	for s: float in [-1.0, 1.0]:
		Look.tube(b, [Vector3(-IR - 1.4 + s * 0.2, -0.2, 1.0), Vector3(-IR - 1.4 + s * 0.35, 1.25, 1.05)], [0.02, 0.02], [STEEL, STEEL], 6)
	for i in 6:
		var a := rng.randf() * TAU
		snow_lump(Vector3(sin(a) * (IR + 0.2), 0.0, cos(a) * (IR + 0.2)), Vector3(rng.randf_range(0.8, 1.3), rng.randf_range(0.25, 0.45), rng.randf_range(0.6, 1.0)))
	# стены твёрдые (кольцо брусков), вход свободен
	var n := 12
	for k in n:
		var a := (k + 0.5) / float(n) * TAU
		if absf(wrapf(a, -PI, PI)) < 0.4:
			continue
		solid(Vector3(sin(a) * (IR - 0.1), 0.9, cos(a) * (IR - 0.1)), Vector3(TAU * IR / n + 0.2, 1.8, 0.4), a)
	for s: float in [-1.0, 1.0]:
		solid(Vector3(s * (ENT + 0.18), 0.85, IR * 0.85 + 0.42), Vector3(0.34, 1.7, 1.3))

# ---------- убежище скалолаза ----------
func _perch() -> void:
	# скала сзади: в неё вбиты крючья
	Look.ball(b, Vector3(0, 1.1, -3.4), Vector3(2.4, 1.9, 1.3), ROCK)
	Look.ball(b, Vector3(-1.9, 0.5, -3.0), Vector3(1.0, 0.9, 0.9), ROCK.darkened(0.08))
	snow_lump(Vector3(0.3, 2.85, -3.5), Vector3(1.4, 0.25, 0.8))
	var pitons := [Vector3(-1.1, 2.0, -2.25), Vector3(1.0, 2.1, -2.3)]
	for p: Vector3 in pitons:
		Look.tube(b, [p + Vector3(0, 0, -0.25), p + Vector3(0, 0, 0.08)], [0.03, 0.03], [STEEL, STEEL], 6)
		Look.tube(b, [p + Vector3(0, 0.0, 0.08), p + Vector3(0, -0.08, 0.14), p + Vector3(0, -0.16, 0.08)], [0.015, 0.015, 0.015], [STEEL, STEEL, STEEL], 6)
	# настил из досок на кольях, привязан верёвками
	var deck_y := 0.55
	var dz0 := -1.0
	var dz1 := 2.2
	for i in 9:
		var x := -1.4 + i * 0.35
		box(Vector3(x, deck_y, (dz0 + dz1) * 0.5), Vector3(0.31, 0.06, dz1 - dz0), OLD.lerp(LOG, rng.randf() * 0.5), Basis(Vector3.FORWARD, rng.randf_range(-0.03, 0.03)))
	for z: float in [dz0 + 0.15, dz1 - 0.15]:
		log_(Vector3(-1.65, deck_y - 0.08, z), Vector3(1.65, deck_y - 0.08, z), 0.07, DARK)
	for x: float in [-1.5, 1.5]:
		for z: float in [dz0 + 0.15, dz1 - 0.15]:
			log_(Vector3(x, -0.3, z), Vector3(x, deck_y + 0.05, z), 0.07, DARK)
			rope([Vector3(x - 0.08, deck_y - 0.05, z), Vector3(x + 0.08, deck_y - 0.12, z), Vector3(x, deck_y - 0.2, z + 0.06)], ROPE)
	# тент: конёк — верёвка от крючьев к двум жердям впереди, оранжевое полотно на два ската
	var poles := [Vector3(-1.1, 0.0, dz1 + 0.3), Vector3(1.0, 0.0, dz1 + 0.3)]
	var tops := []
	for p: Vector3 in poles:
		var t := p + Vector3(0, 2.05, 0)
		log_(p + Vector3(0, -0.2, 0), t, 0.05, LOG)
		tops.append(t)
	var ridge_a: Vector3 = pitons[0].lerp(pitons[1], 0.5) + Vector3(0, 0.05, 0.1)
	var ridge_b: Vector3 = (tops[0] + tops[1]) * 0.5
	rope_sag(pitons[0], tops[0], 0.08, ROPE_R)
	rope_sag(pitons[1], tops[1], 0.08, ROPE_R)
	var mid_r := ridge_a.lerp(ridge_b, 0.5)
	var rl := ridge_a.distance_to(ridge_b)
	var dir := (ridge_b - ridge_a).normalized()
	for s: float in [-1.0, 1.0]:
		var acr := Vector3(s * 1.95, deck_y + 0.5 - mid_r.y, 0)      # от конька к краю ската
		var an := acr.normalized()
		var bs := Basis(dir, an.cross(dir).normalized(), an).orthonormalized()
		box(mid_r + acr * 0.5, Vector3(rl + 0.4, 0.03, acr.length()), TARP if s < 0.0 else TARP.darkened(0.18), bs)
		# оттяжки к колышкам
		for t: float in [0.1, 0.9]:
			var a := ridge_a.lerp(ridge_b, t) + acr
			var e := Vector3(s * 2.6, 0.05, a.z + 0.2)
			rope_sag(a, e, 0.03)
			log_(e + Vector3(0, -0.2, 0), e + Vector3(s * 0.05, 0.2, 0), 0.03, DARK)
	snow_lump(Vector3(0, 2.1, 0.4), Vector3(0.6, 0.06, 1.2))
	# на настиле: спальник, моток верёвки, ящик, ледоруб воткнут в снег
	Look.ball(b, Vector3(-0.6, deck_y + 0.14, 0.4), Vector3(0.45, 0.13, 1.0), Color(0.24, 0.36, 0.52))
	for k in 5:
		Look.tube(b, _ring_pts(Vector3(0.75, deck_y + 0.05 + k * 0.035, 1.3), 0.28 - k * 0.012), _arr(13, 0.022), _arr(13, ROPE_R), 6)
	box(Vector3(0.9, deck_y + 0.22, -0.4), Vector3(0.6, 0.4, 0.45), LOG.lightened(0.05))
	box(Vector3(0.9, deck_y + 0.43, -0.4), Vector3(0.64, 0.04, 0.49), DARK)
	var ax := Vector3(-2.3, 0.0, 2.0)
	Look.tube(b, [ax + Vector3(0, -0.1, 0), ax + Vector3(0.05, 0.75, 0.05)], [0.025, 0.025], [Color(0.20, 0.22, 0.26), Color(0.20, 0.22, 0.26)], 8)
	box(ax + Vector3(0.05, 0.78, 0.05), Vector3(0.36, 0.05, 0.04), STEEL)
	for i in 5:
		var a := rng.randf() * TAU
		snow_lump(Vector3(sin(a) * 3.0, 0.0, cos(a) * 3.0), Vector3(rng.randf_range(0.6, 1.1), rng.randf_range(0.2, 0.35), rng.randf_range(0.5, 0.9)))
	# твёрдое: скала и настил (на него можно залезть)
	solid(Vector3(0, 1.1, -3.4), Vector3(4.2, 2.2, 1.8))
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
