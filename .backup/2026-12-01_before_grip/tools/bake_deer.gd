extends SceneTree
## assets/deer.bin → assets/deer.res (ArrayMesh с упрощёнными уровнями для дали): Godot --headless --path . -s tools/bake_deer.gd
## Список костей лежит в мета-данных "bones": [имя, родитель, x, y, z].
func _init() -> void:
	var f := FileAccess.open("res://assets/deer.bin", FileAccess.READ)
	var bones: Array = JSON.parse_string(f.get_buffer(f.get_32()).get_string_from_utf8())
	var im := ImporterMesh.new()
	for si in 2:
		var nv := f.get_32()
		var nt := f.get_32()
		var v := f.get_buffer(nv * 12).to_float32_array()
		var n := f.get_buffer(nv * 12).to_float32_array()
		var c := f.get_buffer(nv * 16).to_float32_array()
		var u := f.get_buffer(nv * 8).to_float32_array()
		var w := f.get_buffer(nv * 16).to_float32_array()
		var b := f.get_buffer(nv * 16).to_int32_array()
		var V := PackedVector3Array()
		var N := PackedVector3Array()
		var C := PackedColorArray()
		var U := PackedVector2Array()
		var R := PackedFloat32Array()      # исходное место + вид (0 мех, 1 нос/копыто, 2 рог, 3 рот, 4 зуб)
		for i in nv:
			V.append(Vector3(v[i * 3], v[i * 3 + 1], v[i * 3 + 2]))
			N.append(Vector3(n[i * 3], n[i * 3 + 1], n[i * 3 + 2]))
			C.append(Color(c[i * 4], c[i * 4 + 1], c[i * 4 + 2], 1.0))
			U.append(Vector2(u[i * 2], u[i * 2 + 1]))
			R.append_array([v[i * 3], v[i * 3 + 1], v[i * 3 + 2], c[i * 4 + 3]])
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = V
		arr[Mesh.ARRAY_NORMAL] = N
		arr[Mesh.ARRAY_COLOR] = C
		arr[Mesh.ARRAY_TEX_UV] = U
		arr[Mesh.ARRAY_CUSTOM0] = R
		arr[Mesh.ARRAY_WEIGHTS] = w
		arr[Mesh.ARRAY_BONES] = b
		arr[Mesh.ARRAY_INDEX] = f.get_buffer(nt * 12).to_int32_array()
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, null, "", Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	var bt := []
	for bn in bones:
		bt.append(Transform3D(Basis(), Vector3(bn[2], bn[3], bn[4])))
	im.generate_lods(25.0, 60.0, bt)
	for si in 2:
		print("уровней: ", im.get_surface_lod_count(si))
		for l in im.get_surface_lod_count(si):
			print("  ", im.get_surface_lod_indices(si, l).size() / 3)
	var m := im.get_mesh()
	m.set_meta("bones", bones)
	print("сохранено: ", ResourceSaver.save(m, "res://assets/deer.res", ResourceSaver.FLAG_COMPRESS), " ", m.get_aabb())
	quit()
