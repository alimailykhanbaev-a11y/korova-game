extends RefCounted
## Геометрия портала: объёмный пад-излучатель (постамент с пазами и опорами) и, если нужно, обломок летающей тарелки.
## Тарелка — тело вращения (гладкий диск: купол, толстый обод с фаской, днище), разломана ровной линией через центр (половина).
## Система координат: +z — сторона, откуда подходят. Пад стоит в нуле (hull-frame: в -cut), середина тарелки сдвинута вперёд на cut.
## build() возвращает меши: hull (сталь), glass (стекло кабины), ice (глыбы) и столкновения.

const SAMP := 4                # точек на участок профиля
const K := 36                  # секторов на полукруге
# профиль тарелки (радиус, высота) для радиуса 5.45; сверху вниз по ободу и днищу
const KEYS: Array[Vector2] = [Vector2(0, 3.5), Vector2(0.9, 3.4), Vector2(1.8, 3.05), Vector2(2.6, 2.5), Vector2(3.4, 1.8),
	Vector2(4.3, 1.2), Vector2(4.9, 0.9), Vector2(5.25, 0.68), Vector2(5.4, 0.4), Vector2(5.45, 0.05), Vector2(5.4, -0.3),
	Vector2(5.2, -0.52), Vector2(4.4, -0.8), Vector2(3.2, -1.05), Vector2(2.0, -1.25), Vector2(1.0, -1.35), Vector2(0, -1.38)]
const STEEL := Color(0.1, 0, 0)
const GLOW := Color(0.0, 1.0, 0.0)       # фиолетовое свечение
const PINK := Color(0.0, 0.3, 0.0)       # розовый акцент
const LAMP := Color(0.0, 0.6, 0.0)       # мигающая лампочка
const DARK := Color(0.5, 0, 0)

var half := 0
var S := 1.0                   # масштаб тарелки (1 — радиус 5.45)
var ps := 1.0                  # масштаб пада
var cut := 0.0                 # на сколько середина тарелки впереди пада
var deck_y := 0.12
var R := 5.45
var TH := 0.18
var tilt := Basis.IDENTITY
var ph := 0.0
var hull := SurfaceTool.new()
var glass := SurfaceTool.new()
var ice := SurfaceTool.new()
var padst := SurfaceTool.new()
var cur: SurfaceTool = hull       # куда сейчас пишут _tube/_lathe
var rng := RandomNumberGenerator.new()
var noise := FastNoiseLite.new()
var outer := []
var inner := []
var nrm := []

## ship — с тарелкой; size — радиус тарелки в метрах; pad_scale — размер пада.
func build(h: int, ship: bool, size: float, pad_scale: float) -> Dictionary:
	half = h
	ps = pad_scale
	S = size / 5.45
	R = size
	TH = 0.18 * S
	rng.seed = 4242 + h * 77
	noise.seed = 11 + h * 5
	noise.frequency = 0.9
	ph = 0.37 + h * 0.5
	for st: SurfaceTool in [hull, glass, ice, padst]:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if ship:
		cut = 3.0 * ps
		deck_y = 0.12
		tilt = Basis(Vector3(0, 0, 1), deg_to_rad(8.0)) * Basis(Vector3(1, 0, 0), deg_to_rad(-5.0))
		_profile()
		_shell()
		_deck()
		_stubs()
		_antennas()
		_plates()
		_canopy(Vector3(-0.22 * R, 0, -0.16 * R), 0.27 * R)
		_ice()
	else:
		cut = 0.0
		deck_y = 0.0
	cur = padst
	_pad()
	padst.generate_normals()
	hull.generate_normals()
	if ship:
		glass.generate_normals()
		ice.generate_normals()
	var mesh := hull.commit() if ship else null
	var pmesh := padst.commit()
	var faces := PackedVector3Array()
	if ship:
		faces.append_array(mesh.get_faces())
	faces.append_array(_pad_collider())
	var shp := ConcavePolygonShape3D.new()
	shp.backface_collision = true
	shp.set_faces(faces)
	return {"hull": mesh, "pad": pmesh, "deck": deck_y, "glass": glass.commit() if ship else null, "ice": ice.commit() if ship else null, "shape": shp, "cut": cut, "ps": ps, "ship": ship}

# ---------- примитивы ----------

func _v(st: SurfaceTool, p: Vector3, col: Color, uv := Vector2.ZERO) -> void:
	st.set_color(col)
	st.set_uv(uv)
	st.add_vertex(p)

func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	if (b - a).cross(c - a).length() < 0.0004:
		return
	_v(st, a, col)
	_v(st, b, col)
	_v(st, c, col)

func _q(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	_tri(st, a, b, c, col)
	_tri(st, a, c, d, col)

func _tube(a: Vector3, b: Vector3, r: float, col: Color, n := 6) -> void:
	var u := (b - a).normalized()
	var s := u.cross(Vector3.UP)
	if s.length() < 0.2:
		s = u.cross(Vector3.RIGHT)
	s = s.normalized()
	var t := u.cross(s).normalized()
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var o0 := (s * cos(a0) + t * sin(a0)) * r
		var o1 := (s * cos(a1) + t * sin(a1)) * r
		_q(cur, a + o0, a + o1, b + o1, b + o0, col)

func _tube_chain(pts: Array, r: float, col: Color) -> void:
	for i in pts.size() - 1:
		_tube(pts[i], pts[i + 1], r, col)

# ---------- тарелка ----------

func _profile() -> void:
	outer = []
	var n := KEYS.size()
	for i in n - 1:
		var a := KEYS[i] * S
		var b := KEYS[i + 1] * S
		var pa: Vector2 = KEYS[i - 1] * S if i > 0 else Vector2(-KEYS[1].x, KEYS[1].y) * S
		var pb: Vector2 = KEYS[i + 2] * S if i + 2 < n else Vector2(-KEYS[n - 2].x, KEYS[n - 2].y) * S
		for s in SAMP:
			var p := a.cubic_interpolate(b, pa, pb, float(s) / SAMP)
			outer.append(Vector2(maxf(p.x, 0.0), p.y))
	outer.append(KEYS[n - 1] * S)
	inner = []
	nrm = []
	for i in outer.size():
		var t: Vector2 = (outer[mini(i + 1, outer.size() - 1)] - outer[maxi(i - 1, 0)]).normalized()
		var nn := Vector2(-t.y, t.x)
		nrm.append(nn)
		inner.append(outer[i] - nn * TH)

func _jag(x: float) -> float:
	var saw := absf(fposmod(x * 0.55 / S + ph, 1.0) * 2.0 - 1.0)
	var amp := 0.55 + 0.45 * sin(x * 1.1 / S + ph * 3.0)
	return pow(saw, 1.3) * amp * 0.75 * S

## Точка профиля v=(r, y) на угле k (дробный номер сектора); у линии разлома край рваный.
func _at(v: Vector2, k: float, til := true) -> Vector3:
	var th := PI * k / K
	var x := v.x * cos(th)
	var z := -v.x * sin(th)
	var y := v.y
	var w := clampf(1.0 - minf(k, K - k) / 2.5, 0.0, 1.0)
	if w > 0.0:
		z += _jag(x) * w
		y += (noise.get_noise_2d(x * 1.5 / S, 5.0) * 0.25 - 0.08) * w * S
	var p := Vector3(x, y, z)
	return (tilt * p + Vector3(0, -0.1, 0)) if til else p

func _dmg(k: float, v: Vector2) -> float:
	var w := clampf(1.0 - minf(k, K - k) / 3.5, 0.0, 1.0)
	return clampf(w * 0.85 + (noise.get_noise_2d(v.x * 2.0 / S, k * 0.6) * 0.5 + 0.5) * 0.18, 0.0, 1.0)

func _grid(prof: Array, st: SurfaceTool) -> void:
	st.set_smooth_group(0)
	var P := []
	var C := []
	var U := []
	for j in prof.size():
		var rp := []
		var rc := []
		var ru := []
		for k in K + 1:
			rp.append(_at(prof[j], k))
			rc.append(Color(_dmg(k, prof[j]), 0.0, 1.0))
			ru.append(Vector2(float(k) / K * 0.5, float(j) / SAMP))
		P.append(rp)
		C.append(rc)
		U.append(ru)
	for j in prof.size() - 1:
		for k in K:
			for t in [[[j, k], [j, k + 1], [j + 1, k]], [[j, k + 1], [j + 1, k + 1], [j + 1, k]]]:
				for e in t:
					_v(st, P[e[0]][e[1]], C[e[0]][e[1]], U[e[0]][e[1]])

func _shell() -> void:
	_grid(outer, hull)
	_grid(inner, hull)
	hull.set_smooth_group(-1)
	for kk: int in [0, K]:
		for j in outer.size() - 1:
			_q(hull, _at(outer[j], kk), _at(outer[j + 1], kk), _at(inner[j + 1], kk), _at(inner[j], kk), Color(0.9, 0, 0))

func _ytop(r: float) -> float:
	for j in range(1, SAMP * 8 + 1):
		if outer[j].x >= r:
			var a: Vector2 = outer[j - 1]
			var b: Vector2 = outer[j]
			return lerpf(a.y, b.y, clampf((r - a.x) / maxf(b.x - a.x, 0.001), 0.0, 1.0))
	return outer[SAMP * 8].y

func _top3(x: float, z: float, lift := 0.0) -> Vector3:
	return tilt * Vector3(x, _ytop(Vector2(x, z).length()) + lift, z) + Vector3(0, -0.1, 0)

# ---------- пол корабля ----------

func _deck() -> void:
	hull.set_smooth_group(-1)
	var rd := R * 0.94
	var M := 10
	var P := []
	for j in M + 1:
		var rp := []
		for k in K + 1:
			rp.append(_at(Vector2(rd * j / M, deck_y), k, false))
		P.append(rp)
	var col := Color(0, 0, 0.5)
	for j in M:
		for k in K:
			_q(hull, P[j][k], P[j][k + 1], P[j + 1][k + 1], P[j + 1][k], col)
	var dk := Vector3(0, -0.8, 0)
	var sc := Color(0.3, 0, 0)
	for k in K:
		_q(hull, P[M][k], P[M][k + 1], P[M][k + 1] + dk, P[M][k] + dk, sc)
	for kk: int in [0, K]:
		for j in M:
			_q(hull, P[j][kk], P[j + 1][kk], P[j + 1][kk] + dk, P[j][kk] + dk, sc)

## Сломанные рёбра каркаса торчат из разлома.
func _stubs() -> void:
	hull.set_smooth_group(-1)
	var col := Color(0.25, 0, 0)
	for kk: int in [0, K]:
		var sd := 1.0 if kk == 0 else -1.0
		for js: int in [SAMP * 3, SAMP * 5, SAMP * 7]:
			var a := _at(inner[js] - nrm[js] * 0.06 * S, kk)
			var m := a + tilt * Vector3(sd * rng.randf_range(-0.1, 0.3), -rng.randf_range(0.0, 0.3), rng.randf_range(0.6, 1.1) * S)
			var e := m + tilt * Vector3(sd * rng.randf_range(-0.4, 0.4), -rng.randf_range(0.1, 0.5), rng.randf_range(0.3, 0.7) * S)
			_tube_chain([a, m, e], 0.06 * S, col)

## Куски обшивки той же кривизны, отвалившиеся и лежащие рядом.
func _plates() -> void:
	var specs := [[0.35, 0.62, 5, 8, 0.45 * R, 0.4 * R + cut, 2.2, 0.35], [0.1, 0.4, 5, 8, -0.78 * R, 0.1 * R + cut, 0.7, -0.3]]
	var sg := 1.0 if half == 0 else -1.0
	for sp in specs:
		var k0: float = sp[0] * K
		var k1: float = sp[1] * K
		var ja: int = sp[2] * SAMP
		var jb: int = sp[3] * SAMP
		var nj := 6
		var nk := 6
		var pts_o := []
		var pts_i := []
		var cen := Vector3.ZERO
		for jj in nj + 1:
			var ro := []
			var ri := []
			for kk in nk + 1:
				var jf := lerpf(ja, jb, float(jj) / nj)
				var j0 := int(jf)
				var j1 := mini(j0 + 1, outer.size() - 1)
				var vo: Vector2 = outer[j0].lerp(outer[j1], jf - j0)
				var vi: Vector2 = inner[j0].lerp(inner[j1], jf - j0)
				var kf := lerpf(k0, k1, float(kk) / nk)
				var edge := jj == 0 or jj == nj or kk == 0 or kk == nk
				var jit := rng.randf_range(-0.25, 0.25) * S if edge else 0.0
				ro.append(_at(vo + Vector2(jit, 0), kf, false))
				ri.append(_at(vi + Vector2(jit, 0), kf, false))
			pts_o.append(ro)
			pts_i.append(ri)
		cen = (pts_o[nj / 2][nk / 2] + pts_i[nj / 2][nk / 2]) * 0.5
		var basis := Basis(Vector3.UP, sp[6]) * Basis(Vector3(1, 0, 0), deg_to_rad(18.0) * sp[7] * 2.0) * Basis(Vector3(0, 0, 1), deg_to_rad(10.0))
		var dest := Vector3(sp[4] * sg, 0.0, sp[5] - cut)
		var lift := 0.0
		var tf := func(p: Vector3) -> Vector3: return basis * (p - cen) + dest
		var lo := 1e9
		for jj in nj + 1:
			for kk in nk + 1:
				lo = minf(lo, (tf.call(pts_i[jj][kk]) as Vector3).y)
		lift = deck_y * 0.0 - lo + 0.04
		hull.set_smooth_group(0)
		for jj in nj:
			for kk in nk:
				for set in [pts_o, pts_i]:
					var q := [set[jj][kk], set[jj][kk + 1], set[jj + 1][kk], set[jj + 1][kk + 1]]
					var uv := func(j: int, k: int) -> Vector2:
						var jf2 := lerpf(ja, jb, float(j) / nj) / SAMP
						return Vector2(lerpf(k0, k1, float(k) / nk) / K * 0.5, jf2)
					for t in [[0, 1, 2], [1, 3, 2]]:
						for e in t:
							var jj2: int = jj + int(e / 2)
							var kk2: int = kk + int(e % 2)
							_v(hull, (tf.call(q[e]) as Vector3) + Vector3(0, lift, 0), Color(0.35, 0, 1.0), uv.call(jj2, kk2))
		hull.set_smooth_group(-1)
		for jj in nj:
			for kk: int in [0, nk]:
				_q(hull, tf.call(pts_o[jj][kk]) + Vector3(0, lift, 0), tf.call(pts_o[jj + 1][kk]) + Vector3(0, lift, 0), tf.call(pts_i[jj + 1][kk]) + Vector3(0, lift, 0), tf.call(pts_i[jj][kk]) + Vector3(0, lift, 0), Color(0.9, 0, 0))
		for kk in nk:
			for jj: int in [0, nj]:
				_q(hull, tf.call(pts_o[jj][kk]) + Vector3(0, lift, 0), tf.call(pts_o[jj][kk + 1]) + Vector3(0, lift, 0), tf.call(pts_i[jj][kk + 1]) + Vector3(0, lift, 0), tf.call(pts_i[jj][kk]) + Vector3(0, lift, 0), Color(0.9, 0, 0))

# ---------- антенны ----------

func _antennas() -> void:
	hull.set_smooth_group(-1)
	var sg := 1.0 if half == 0 else -1.0
	var specs := [[Vector2(0.30 * R * sg, -0.36 * R), 2.6, 0.5, true], [Vector2(-0.1 * R * sg, -0.55 * R), 1.8, -0.4, false]]
	for sp in specs:
		var b := _top3(sp[0].x, sp[0].y, -0.1)
		var up: float = sp[1] * S
		var m: Vector3 = b + Vector3(sp[2] * 0.3 * S, up * 0.6, 0.05)
		var e: Vector3 = m + Vector3(sp[2] * 0.5 * S, up * 0.4, -0.1)
		_tube(b - Vector3(0, 0.05, 0), b + Vector3(0, 0.3 * S, 0), 0.12 * S, STEEL, 8)
		_tube_chain([b + Vector3(0, 0.25 * S, 0), m, e], 0.035 * S, Color(0.2, 0, 0))
		_tube(e, e + Vector3(0, 0.14 * S, 0), 0.07 * S, LAMP, 6)
		if sp[3]:
			var dc: Vector3 = m
			for i in 12:
				var a0 := TAU * i / 12.0
				var a1 := TAU * (i + 1) / 12.0
				_tri(hull, dc + Vector3(0, 0.22 * S, 0.08), dc + Vector3(cos(a0) * 0.5 * S, 0.0, sin(a0) * 0.35 * S), dc + Vector3(cos(a1) * 0.5 * S, 0.0, sin(a1) * 0.35 * S), Color(0.12, 0, 0))

# ---------- кабина ----------

func _canopy(c0: Vector3, rd: float) -> void:
	var sg := 1.0 if half == 0 else -1.0
	var cx := c0.x * sg
	var c := Vector3(cx, _ytop(Vector2(cx, c0.z).length()) - 0.35 * S, c0.z)
	var na := 28
	var nf := 8
	var gap0 := 0.6 if half == 0 else 3.4
	var gap1 := gap0 + 1.5
	var steel := Color(0.2, 0, 0)
	var P := []
	for f in nf + 1:
		var rp := []
		for a in na + 1:
			var az := TAU * a / na
			var fmax := 1.0 + 0.3 * absf(sin(az * 2.5 + ph * 4.0))
			var fi := fmax * f / nf
			rp.append(tilt * (c + Vector3(rd * sin(fi) * cos(az), rd * cos(fi) * 0.7, rd * sin(fi) * sin(az))) + Vector3(0, -0.1, 0))
		P.append(rp)
	glass.set_smooth_group(0)
	for f in nf:
		for a in na:
			var az := TAU * (a + 0.5) / na
			if az > gap0 and az < gap1:
				continue
			_tri(glass, P[f][a], P[f][a + 1], P[f + 1][a], Color.BLACK)
			_tri(glass, P[f][a + 1], P[f + 1][a + 1], P[f + 1][a], Color.BLACK)
	hull.set_smooth_group(-1)
	for a in range(0, na, 4):
		var az := TAU * a / na
		if az > gap0 - 0.2 and az < gap1 + 0.2:
			continue
		for f in nf:
			_tube(P[f][a], P[f + 1][a], 0.045 * S, steel, 4)
	for a in na:
		var az := TAU * (a + 0.5) / na
		if az > gap0 and az < gap1:
			continue
		_tube(P[nf][a], P[nf][a + 1], 0.1 * S, steel, 6)

# ---------- лёд ----------

func _shard(base: Vector3, dir: Vector3, rad: float, ln: float) -> void:
	dir = dir.normalized()
	var u := dir.cross(Vector3.UP)
	if u.length() < 0.2:
		u = Vector3.RIGHT
	u = u.normalized()
	var v := dir.cross(u).normalized()
	var r0 := []
	var r1 := []
	for i in 6:
		var an := TAU * i / 6.0
		var d := u * cos(an) + v * sin(an)
		r0.append(base + d * rad * rng.randf_range(0.85, 1.15))
		r1.append(base + dir * ln * 0.6 + d * rad * rng.randf_range(0.55, 0.8) + u * rad * 0.15)
	var tip := base + dir * ln + u * rng.randf_range(-0.1, 0.1) * rad
	for i in 6:
		var j := (i + 1) % 6
		_q(ice, r0[i], r0[j], r1[j], r1[i], Color.WHITE)
		_tri(ice, r1[i], r1[j], tip, Color.WHITE)

func _ice() -> void:
	ice.set_smooth_group(-1)
	for i in 16:
		var th := rng.randf_range(0.0, PI)
		var rr := R * rng.randf_range(0.9, 1.04)
		var b := Vector3(rr * cos(th), -0.6, -rr * sin(th))
		var outd := Vector3(cos(th), 0.0, -sin(th))
		var big := rng.randf() < 0.3
		var d := (outd * rng.randf_range(0.3, 0.9) + Vector3(0, 1, 0) * rng.randf_range(0.7, 1.3)).normalized()
		_shard(b, d, (rng.randf_range(0.5, 0.9) if big else rng.randf_range(0.25, 0.45)) * S, (rng.randf_range(2.2, 3.4) if big else rng.randf_range(1.0, 1.9)) * S)
	for i in 7:
		var th := rng.randf_range(0.15, PI - 0.15)
		var rr := R * rng.randf_range(0.5, 0.85)
		var p := tilt * Vector3(rr * cos(th), _ytop(rr) - 0.3, -rr * sin(th))
		_shard(p, Vector3(rng.randf_range(-0.5, 0.5), 1.0, rng.randf_range(-0.5, 0.5)), rng.randf_range(0.2, 0.35) * S, rng.randf_range(0.8, 1.4) * S)
	for sx: float in [-1.0, 1.0]:
		_shard(Vector3(sx * R * 0.97, -0.5, 0.3), Vector3(sx * 0.4, 1.0, 0.3), 0.35 * S, 1.7 * S)
		_shard(Vector3(sx * R * 0.86, -0.5, 1.0), Vector3(sx * 0.3, 1.0, 0.3), 0.22 * S, 1.0 * S)

# ---------- пад-излучатель ----------
# Гранёный постамент из отдельных секторов-плит с фасками и зазорами; стоит на тёмном основании с щелью-тенью внизу.

const PAD_STEEL := 0.15        # метка серого металла пада в COLOR.b

func _pcol(wear := 0.0) -> Color:
	return Color(wear, 0, PAD_STEEL)

## Плита-сектор: стенки, фаска и плоский верх; r0..r1 — радиусы, a0..a1 — углы, y0..y1 — высоты (уже с ps).
func _sector(r0: float, r1: float, a0: float, a1: float, y0: float, y1: float, ch: float, col: Color) -> void:
	var c := Vector3(0, deck_y, -cut)
	var rs := [r0, r1, r1, r0]
	var an := [a0, a0, a1, a1]
	var B := []
	var Sd := []
	var T := []
	for e in 4:
		var r: float = rs[e]
		var a: float = an[e]
		B.append(c + Vector3(cos(a) * r, y0, sin(a) * r))
		Sd.append(c + Vector3(cos(a) * r, y1 - ch, sin(a) * r))
		var rt: float = r + (ch if e == 0 or e == 3 else -ch)
		var at: float = a + (ch / r if e < 2 else -ch / r)
		T.append(c + Vector3(cos(at) * rt, y1, sin(at) * rt))
	for e in 4:
		var n := (e + 1) % 4
		_q(cur, B[e], B[n], Sd[n], Sd[e], col)
		_q(cur, Sd[e], Sd[n], T[n], T[e], col)
	_q(cur, T[0], T[1], T[2], T[3], col)

## Кольцо плит: n секторов с зазором gap, поворот rot.
func _ring_plates(r0: float, r1: float, n: int, gap: float, y0: float, y1: float, ch: float, rot: float, seed: int) -> void:
	var rr := RandomNumberGenerator.new()
	rr.seed = seed
	for i in n:
		var a0 := TAU * i / n + rot + gap * 0.5
		var a1 := TAU * (i + 1) / n + rot - gap * 0.5
		_sector(r0 * ps, r1 * ps, a0, a1, y0 * ps, y1 * ps, ch * ps, _pcol(rr.randf() * 0.18))

func _flat_ring(r0: float, r1: float, y: float, col: Color, n := 64) -> void:
	var c := Vector3(0, deck_y, -cut)
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		_q(cur, c + Vector3(cos(a0) * r0 * ps, y * ps, sin(a0) * r0 * ps), c + Vector3(cos(a1) * r0 * ps, y * ps, sin(a1) * r0 * ps), c + Vector3(cos(a1) * r1 * ps, y * ps, sin(a1) * r1 * ps), c + Vector3(cos(a0) * r1 * ps, y * ps, sin(a0) * r1 * ps), col)

func _pad() -> void:
	var c := Vector3(0, deck_y, -cut)
	cur.set_smooth_group(-1)
	var dark := Color(0.95, 0, PAD_STEEL)
	# тёмное основание: узкая юбка (под плитами остаётся щель-тень) и подложка под зазорами
	_flat_ring(0.0, 2.7, 0.27, dark)
	for i in 48:
		var a0 := TAU * i / 48.0
		var a1 := TAU * (i + 1) / 48.0
		_q(cur, c + Vector3(cos(a0) * 2.7 * ps, -0.3, sin(a0) * 2.7 * ps), c + Vector3(cos(a1) * 2.7 * ps, -0.3, sin(a1) * 2.7 * ps), c + Vector3(cos(a1) * 2.7 * ps, 0.27 * ps, sin(a1) * 2.7 * ps), c + Vector3(cos(a0) * 2.7 * ps, 0.27 * ps, sin(a0) * 2.7 * ps), dark)
	# ярус A: широкая нижняя ступень, скошенный край (по нему можно подняться)
	var rr := RandomNumberGenerator.new()
	rr.seed = 77 + half
	for i in 12:
		var a0 := TAU * i / 12.0 + 0.02
		var a1 := TAU * (i + 1) / 12.0 - 0.02
		var col := _pcol(rr.randf() * 0.18)
		var r1 := 2.9 * ps
		var r2 := 2.45 * ps
		var r3 := 1.85 * ps
		var bottom := Vector3(cos(a0) * r1, 0.12 * ps, sin(a0) * r1)
		# скос наружу
		var p0 := c + bottom
		var p1 := c + Vector3(cos(a1) * r1, 0.12 * ps, sin(a1) * r1)
		var p2 := c + Vector3(cos(a1) * r2, 0.34 * ps, sin(a1) * r2)
		var p3 := c + Vector3(cos(a0) * r2, 0.34 * ps, sin(a0) * r2)
		_q(cur, p0, p1, p2, p3, col)
		# нижняя кромка скоса (толщина) и бока
		var dn := Vector3(0, 0.12 * ps, 0)
		_q(cur, p0 - dn, p1 - dn, p1, p0, col)
		_q(cur, p0 - dn + Vector3(0, 0.06 * ps, 0), p0, p3, c + Vector3(cos(a0) * r2, 0.2 * ps, sin(a0) * r2), col)
		_q(cur, p1, p1 - dn + Vector3(0, 0.06 * ps, 0), c + Vector3(cos(a1) * r2, 0.2 * ps, sin(a1) * r2), p2, col)
		# верхняя плита яруса: площадка до внутреннего края
		var q0 := c + Vector3(cos(a0) * r2, 0.34 * ps, sin(a0) * r2)
		var q1 := c + Vector3(cos(a1) * r2, 0.34 * ps, sin(a1) * r2)
		var q2 := c + Vector3(cos(a1) * r3, 0.34 * ps, sin(a1) * r3)
		var q3 := c + Vector3(cos(a0) * r3, 0.34 * ps, sin(a0) * r3)
		_q(cur, q3, q2, q1, q0, col)
	# ярус B: приподнятые плиты со сдвигом на пол-сектора
	_ring_plates(1.45, 1.85, 12, 0.07, 0.34, 0.44, 0.03, TAU / 24.0, 5 + half)
	# внутренний бортик
	_ring_plates(1.22, 1.4, 12, 0.05, 0.3, 0.52, 0.025, 0.0, 9 + half)
	# светящиеся пазы-кольца (горят только при разгоне)
	_flat_ring(2.2, 2.3, 0.345, GLOW)
	_flat_ring(1.42, 1.46, 0.405, GLOW)
	_flat_ring(1.25, 1.3, 0.52, GLOW)
	# тёмное дно под полем
	_flat_ring(0.0, 1.22, 0.3, dark, 32)
	# четыре гранёные стойки-излучателя на ярусе A
	for i in 4:
		var an := TAU * i / 4.0 + PI * 0.25
		var b := c + Vector3(cos(an) * 2.15 * ps, 0.34 * ps, sin(an) * 2.15 * ps)
		var t := b + Vector3(-cos(an) * 0.15 * ps, 1.45 * ps, -sin(an) * 0.15 * ps)
		_tube(b - Vector3(0, 0.02, 0), b + Vector3(0, 0.28 * ps, 0), 0.19 * ps, _pcol(0.1), 4)
		_tube(b + Vector3(0, 0.28 * ps, 0), t, 0.07 * ps, _pcol(0.05), 4)
		_tube(t - Vector3(0, 0.08 * ps, 0), t + Vector3(0, 0.2 * ps, 0), 0.11 * ps, GLOW if i % 2 == 0 else PINK, 4)

## Невидимая опора для ног: пологий въезд, потом ровная площадка.
func _pad_collider() -> PackedVector3Array:
	var pts := [Vector2(3.1, 0.0), Vector2(2.9, 0.12), Vector2(2.45, 0.34), Vector2(0.0, 0.34)]
	var f := PackedVector3Array()
	var c := Vector3(0, deck_y, -cut)
	var n := 32
	for k in pts.size() - 1:
		for i in n:
			var a0 := TAU * i / n
			var a1 := TAU * (i + 1) / n
			var A: Vector2 = pts[k] * ps
			var B: Vector2 = pts[k + 1] * ps
			var q0 := c + Vector3(cos(a0) * A.x, A.y, sin(a0) * A.x)
			var q1 := c + Vector3(cos(a1) * A.x, A.y, sin(a1) * A.x)
			var q2 := c + Vector3(cos(a1) * B.x, B.y, sin(a1) * B.x)
			var q3 := c + Vector3(cos(a0) * B.x, B.y, sin(a0) * B.x)
			f.append_array([q0, q2, q1, q0, q3, q2])
	return f
