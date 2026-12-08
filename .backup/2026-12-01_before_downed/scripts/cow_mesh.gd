extends RefCounted
## Та же модель, но без граней: нормали усредняются по совпадающим точкам.
static func smooth(m: Mesh) -> ArrayMesh:
	var sum := {}
	for i in m.get_surface_count():
		var a := m.surface_get_arrays(i)
		var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		for j in vs.size():
			var key := (vs[j] * 10000.0).round()
			sum[key] = sum.get(key, Vector3.ZERO) + ns[j]
	var out := ArrayMesh.new()
	for i in m.get_surface_count():
		var a := m.surface_get_arrays(i)
		var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		for j in vs.size():
			var v: Vector3 = sum[(vs[j] * 10000.0).round()]
			if v.length() > 0.01:
				ns[j] = v.normalized()
		a[Mesh.ARRAY_NORMAL] = ns
		a[Mesh.ARRAY_TANGENT] = null
		var flags := 0
		if a[Mesh.ARRAY_BONES] != null and a[Mesh.ARRAY_BONES].size() == vs.size() * 8:
			flags = Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, flags)
		var mat := m.surface_get_material(i)
		if mat is BaseMaterial3D:
			mat = mat.duplicate()
			mat.roughness = 0.95      # шерсть не блестит
			mat.metallic = 0.0
			mat.metallic_specular = 0.15
		out.surface_set_material(i, mat)
	return out
