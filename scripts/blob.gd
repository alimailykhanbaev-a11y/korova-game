extends RefCounted
## Гладкая глыба: шар из мелких треугольников, помятый мягким шумом (лёд, камни, сталактиты).

## Вершины и треугольники шара (n — сколько раз дробить).
static func sphere(n: int) -> Array:
	var t := (1.0 + sqrt(5.0)) / 2.0
	var vs := PackedVector3Array()
	for p: Vector3 in [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0), Vector3(0, -1, t), Vector3(0, 1, t),
			Vector3(0, -1, -t), Vector3(0, 1, -t), Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]:
		vs.append(p.normalized())
	var ids := PackedInt32Array([0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8,
		3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1])
	for step in n:
		var mids := {}
		var out := PackedInt32Array()
		for i in range(0, ids.size(), 3):
			var m := [0, 0, 0]
			for e in 3:
				var a := ids[i + e]
				var b := ids[i + (e + 1) % 3]
				var key := Vector2i(mini(a, b), maxi(a, b))
				if not mids.has(key):
					mids[key] = vs.size()
					vs.append(((vs[a] + vs[b]) * 0.5).normalized())
				m[e] = mids[key]
			out.append_array([ids[i], m[0], m[2], ids[i + 1], m[1], m[0], ids[i + 2], m[2], m[1], m[0], m[1], m[2]])
		ids = out
	return [vs, ids]

static func _noise(sd: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = sd
	n.frequency = 0.55
	n.fractal_octaves = 2
	return n

static func mesh(sd: int, rough := 0.45, size := Vector3(1.0, 0.78, 0.88), col := Color(0.0, 0.5, 0.0)) -> ArrayMesh:
	var s := sphere(3)
	var n := _noise(sd)
	var vs := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	for p: Vector3 in s[0]:
		vs.append(p * (1.0 + n.get_noise_3dv(p * 1.2) * rough) * size)
		norms.append(Vector3.ZERO)
		cols.append(col)
	var ids: PackedInt32Array = s[1]
	# у Godot лицевая сторона — по часовой стрелке
	for i in range(0, ids.size(), 3):
		var c := ids[i + 1]
		ids[i + 1] = ids[i + 2]
		ids[i + 2] = c
		var nv := (vs[ids[i + 2]] - vs[ids[i]]).cross(vs[ids[i + 1]] - vs[ids[i]])
		for e in 3:
			norms[ids[i + e]] += nv
	for i in norms.size():
		norms[i] = norms[i].normalized()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = ids
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

## Точки той же глыбы для столкновений.
static func points(sd: int, rough := 0.45, size := Vector3(1.0, 0.78, 0.88), fine := 1) -> PackedVector3Array:
	var n := _noise(sd)
	var out := PackedVector3Array()
	for p: Vector3 in sphere(fine)[0]:
		out.append(p * (1.0 + n.get_noise_3dv(p * 1.2) * rough) * size)
	return out
