extends SceneTree
## Собирает гладкое тело героя и кисти с пальцами (с весами для скелета).
## Запуск: Godot --headless --path . --script res://tools/build_hero_body.gd

const OUT := "res://characters/hero_body.res"
const OUT_HAND := "res://characters/hero_hand_%s.res"
const Hand := preload("res://scripts/hero_hand.gd")

const SHOULDER := Vector3(0.17, 0.765, 0.0)
const HAND := Vector3(0.62, 0.104, 0.0)
const HIP := Vector3(0.17, 0.34, 0.0)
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

# [тело, рукаL, рукаR, ногаL, ногаR]
func parts(p: Vector3) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(5)
	var torso := sd_ell(p, Vector3(0, 0.56, 0), Vector3(0.385, 0.40, 0.345))
	torso = smin(torso, sd_ell(p, Vector3(0, 0.50, -0.05), Vector3(0.34, 0.28, 0.315)), 0.09)   # животик
	torso = smin(torso, sd_torus(p, 0.838, 0.245, 0.030), 0.035)     # воротник: в него утоплена голова
	# резинка куртки идёт по форме тела
	out[0] = smin(torso, -smin(0.024 - torso, 0.034 - absf(p.y - 0.333), 0.035), 0.012)
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var sh := Vector3(SHOULDER.x * s, SHOULDER.y, SHOULDER.z)
		var hd := Vector3(HAND.x * s, HAND.y, HAND.z)
		var dir := (hd - sh).normalized()
		# начало рукава узкое и спрятано глубоко в теле
		var arm := smin(sd_cap(p, sh, sh + dir * 0.11, 0.025, 0.066), sd_cap(p, sh + dir * 0.11, hd - dir * 0.02, 0.067, 0.062), 0.02)
		out[1 + i] = smin(arm, sd_cap(p, hd - dir * 0.045, hd - dir * 0.01, 0.071, 0.070), 0.012)   # манжета
		var hip := Vector3(HIP.x * s, HIP.y, HIP.z)
		var leg := sd_cap(p, hip, hip + Vector3(0, -0.22, 0), 0.125, 0.112)
		var boot := sd_ell(p, Vector3(0.17 * s, 0.075, -0.05), Vector3(0.135, 0.085, 0.185))
		boot = smin(boot, sd_cap(p, Vector3(0.17 * s, 0.135, -0.01), Vector3(0.17 * s, 0.145, -0.01), 0.128, 0.128), 0.03)
		out[3 + i] = smin(leg, boot, 0.02)
	return out

func torso_sdf(p: Vector3) -> float:
	var d := parts(p)
	return smin(smin(d[0], d[3], 0.04), d[4], 0.04)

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
	print(path, " треугольников ", idx.size() / 3, " ошибка ", ResourceSaver.save(mesh, path))

## Туловище с ногами и два рукава — отдельные поверхности: рука гнётся и не тянет за собой живот.
func build_body() -> void:
	var lo := Vector3(-0.55, -0.04, -0.52)
	var hi := Vector3(0.55, 1.14, 0.50)
	var all_v := PackedVector3Array()
	var all_i := PackedInt32Array()
	var bw := []
	var norms := PackedVector3Array()
	var arm_from := 0
	for part in 3:
		if part == 0:
			sdf = torso_sdf
			net(0.0125, lo, hi)
		else:
			sdf = func(p: Vector3) -> float: return parts(p)[part]
			net(0.0095, Vector3(0.10, -0.03, -0.15) if part == 2 else Vector3(-0.83, -0.03, -0.15), Vector3(0.83, 0.90, 0.15) if part == 2 else Vector3(-0.10, 0.90, 0.15))
		var W := []
		if part == 0:
			for k in 2:
				var a := PackedFloat32Array()
				for v in verts:
					var d := parts(v)
					a.append(smoothstep(-0.02, 0.04, d[0] - d[3 + k]))
				W.append(smooth(a, 10))
		for i in verts.size():
			var p := verts[i]
			var w := {}
			if part == 0:
				w[0] = maxf(0.0, 1.0 - W[0][i] - W[1][i])
				w[1] = W[0][i]
				w[2] = W[1][i]
			else:
				var s := -1.0 if part == 1 else 1.0
				var sh := Vector3(SHOULDER.x * s, SHOULDER.y, SHOULDER.z)
				var hd := Vector3(HAND.x * s, HAND.y, HAND.z)
				var h := clampf((p - sh).dot(hd - sh) / (hd - sh).length_squared(), 0.0, 1.0)
				# мягкие веса на три соседние кости: рукав гнётся без складок, как резинка
				var f := h * ARM_BONES - 0.5
				var c := roundi(f)
				var u := f - c
				var b := 3 + (part - 1) * ARM_BONES
				for q in 3:
					var bi := b + clampi(c + q - 1, 0, ARM_BONES - 1)
					var wq: float = [0.5 * (0.5 - u) * (0.5 - u), 0.75 - u * u, 0.5 * (0.5 + u) * (0.5 + u)][q]
					w[bi] = w.get(bi, 0.0) + wq
			bw.append(w)
		for v in verts:
			norms.append(grad(v))
		var o := all_v.size()
		if part == 1:
			arm_from = o
		all_v.append_array(verts)
		for k in idx:
			all_i.append(k + o)
	verts = all_v
	idx = all_i
	pack(bw, true, OUT, norms, arm_from)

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

func _init() -> void:
	build_body()
	sdf = hand_sdf
	net(0.0058, Vector3(-0.15, -0.1, -0.1), Vector3(0.19, 0.31, 0.14))
	build_hand()
	quit()
