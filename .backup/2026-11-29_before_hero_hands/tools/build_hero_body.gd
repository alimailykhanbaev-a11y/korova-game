extends SceneTree
## Собирает цельное гладкое тело героя (одна поверхность) с весами для скелета.
## Запуск: Godot --headless --path . --script res://tools/build_hero_body.gd

const OUT := "res://characters/hero_body.res"
const STEP := 0.017
const BMIN := Vector3(-0.95, -0.03, -0.45)
const BMAX := Vector3(0.95, 1.22, 0.45)

# кости: 0 тело, 1 левая рука, 2 правая рука, 3 левая нога, 4 правая нога
const SHOULDER := Vector3(0.32, 0.74, 0.0)
const HAND := Vector3(0.7, 0.15, -0.02)
const HIP := Vector3(0.17, 0.34, 0.0)
const ARM_SEGS := 4

var idx := PackedInt32Array()
var verts := PackedVector3Array()
var cell_vert := PackedInt32Array()

const C_JACKET := Color(0.93, 0.42, 0.2)
const C_HEM := Color(0.78, 0.31, 0.14)
const C_MITT := Color(0.16, 0.55, 0.55)
const C_PANTS := Color(0.2, 0.27, 0.42)
const C_BOOT := Color(0.33, 0.21, 0.13)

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

# расстояния до частей: [тело, рукаL, рукаR, ногаL, ногаR, варежкаL, варежкаR, ботинокL, ботинокR]
func parts(p: Vector3) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(9)
	var torso := sd_ell(p, Vector3(0, 0.6, 0), Vector3(0.36, 0.45, 0.37))
	var head := sd_ell(p, Vector3(0, 0.98, 0), Vector3(0.25, 0.2, 0.23))
	out[0] = smin(torso, head, 0.08)
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var sh := Vector3(SHOULDER.x * s, SHOULDER.y, SHOULDER.z)
		var hd := Vector3(HAND.x * s, HAND.y, HAND.z)
		out[1 + i] = sd_cap(p, sh, hd, 0.088, 0.078)
		out[5 + i] = sd_ell(p, hd + Vector3(0.01 * s, -0.04, -0.01), Vector3(0.115, 0.13, 0.115))
		var hip := Vector3(HIP.x * s, HIP.y, HIP.z)
		out[3 + i] = sd_cap(p, hip, hip + Vector3(0, -0.22, 0), 0.125, 0.115)
		out[7 + i] = sd_ell(p, Vector3(0.17 * s, 0.075, -0.05), Vector3(0.135, 0.085, 0.185))
	return out

func sdf(p: Vector3) -> float:
	var d := parts(p)
	var arm_l := smin(d[1], d[5], 0.05)
	var arm_r := smin(d[2], d[6], 0.05)
	var leg_l := smin(d[3], d[7], 0.05)
	var leg_r := smin(d[4], d[8], 0.05)
	var f := smin(d[0], arm_l, 0.035)
	f = smin(f, arm_r, 0.035)
	f = smin(f, leg_l, 0.06)
	f = smin(f, leg_r, 0.06)
	return f

func grad(p: Vector3) -> Vector3:
	var e := 0.002
	return Vector3(
		sdf(p + Vector3(e, 0, 0)) - sdf(p - Vector3(e, 0, 0)),
		sdf(p + Vector3(0, e, 0)) - sdf(p - Vector3(0, e, 0)),
		sdf(p + Vector3(0, 0, e)) - sdf(p - Vector3(0, 0, e))).normalized()

func _init() -> void:
	var nx := int(ceil((BMAX.x - BMIN.x) / STEP)) + 1
	var ny := int(ceil((BMAX.y - BMIN.y) / STEP)) + 1
	var nz := int(ceil((BMAX.z - BMIN.z) / STEP)) + 1
	var field := PackedFloat32Array()
	field.resize(nx * ny * nz)
	for z in nz:
		for y in ny:
			for x in nx:
				field[(z * ny + y) * nx + x] = sdf(BMIN + Vector3(x, y, z) * STEP)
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
					p -= g * sdf(p)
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

	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	for p in verts:
		norms.append(grad(p))
		var d := parts(p)
		var arm_l := minf(d[1], d[5])
		var arm_r := minf(d[2], d[6])
		var leg_l := minf(d[3], d[7])
		var leg_r := minf(d[4], d[8])
		var ds := [d[0], arm_l, arm_r, leg_l, leg_r]
		var mn: float = ds.min()
		var w := []
		var tot := 0.0
		for i in 5:
			var wi := exp(-(float(ds[i]) - mn) * 120.0)
			w.append(wi)
			tot += wi
		# кости: 0 тело, 1-2 ноги, 3-6 левая рука (4 звена), 7-10 правая рука
		var bw := {}
		bw[0] = w[0] / tot
		bw[1] = w[3] / tot
		bw[2] = w[4] / tot
		for side in 2:
			var s := -1.0 if side == 0 else 1.0
			var sh := Vector3(SHOULDER.x * s, SHOULDER.y, SHOULDER.z)
			var hd := Vector3(HAND.x * s, HAND.y, HAND.z)
			var h := clampf((p - sh).dot(hd - sh) / (hd - sh).length_squared(), 0.0, 1.0)
			var f := clampf(h * ARM_SEGS - 0.5, 0.0, ARM_SEGS - 1.0)
			var i0 := int(floor(f))
			var i1 := mini(i0 + 1, ARM_SEGS - 1)
			var fr := f - i0
			var wa: float = w[1 + side] / tot
			var b0 := 3 + side * ARM_SEGS + i0
			var b1 := 3 + side * ARM_SEGS + i1
			bw[b0] = bw.get(b0, 0.0) + wa * (1.0 - fr)
			bw[b1] = bw.get(b1, 0.0) + wa * fr
		var keys := bw.keys()
		keys.sort_custom(func(a, b): return bw[a] > bw[b])
		var t4 := 0.0
		for k in 4:
			if k < keys.size():
				t4 += bw[keys[k]]
		for k in 4:
			if k < keys.size():
				bones.append(keys[k])
				weights.append(bw[keys[k]] / t4)
			else:
				bones.append(0)
				weights.append(0.0)
		# цвет: варежки, ботинки, штаны, пуховик с подолом
		var col := C_JACKET
		if p.y < 0.36 and p.y > 0.2 and d[0] > -0.01:
			col = C_HEM
		var sub := [[d[0], col], [d[1], C_JACKET], [d[2], C_JACKET], [d[3], C_PANTS], [d[4], C_PANTS], [d[5], C_MITT], [d[6], C_MITT], [d[7], C_BOOT], [d[8], C_BOOT]]
		var cacc := Color(0, 0, 0, 0)
		var ctot := 0.0
		var smn := 1e9
		for s in sub:
			smn = minf(smn, s[0])
		for s in sub:
			var wi := exp(-(float(s[0]) - smn) * 160.0)
			cacc += Color(s[1]) * wi
			ctot += wi
		cols.append(Color(cacc.r / ctot, cacc.g / ctot, cacc.b / ctot, 1.0))

	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_BONES] = bones
	arr[Mesh.ARRAY_WEIGHTS] = weights
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://characters"))
	var err := ResourceSaver.save(mesh, OUT)
	print("сохранено ", OUT, " треугольников ", idx.size() / 3, " ошибка ", err)
	quit()
