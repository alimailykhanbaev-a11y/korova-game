extends SceneTree
## assets/squirrel.bin → assets/squirrel.res: Godot --headless --path . -s tools/bake_squirrel.gd
func _init() -> void:
	var f := FileAccess.open("res://assets/squirrel.bin", FileAccess.READ)
	var nv := f.get_32()
	var nt := f.get_32()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	var v := f.get_buffer(nv * 12).to_float32_array()
	var n := f.get_buffer(nv * 12).to_float32_array()
	var c := f.get_buffer(nv * 12).to_float32_array()
	var V := PackedVector3Array()
	var N := PackedVector3Array()
	var C := PackedColorArray()
	for i in nv:
		V.append(Vector3(v[i * 3], v[i * 3 + 1], v[i * 3 + 2]))
		N.append(Vector3(n[i * 3], n[i * 3 + 1], n[i * 3 + 2]))
		C.append(Color(c[i * 3], c[i * 3 + 1], c[i * 3 + 2], 0.0))
	arr[Mesh.ARRAY_VERTEX] = V
	arr[Mesh.ARRAY_NORMAL] = N
	arr[Mesh.ARRAY_COLOR] = C
	arr[Mesh.ARRAY_INDEX] = f.get_buffer(nt * 12).to_int32_array()
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	print("сохранено: ", ResourceSaver.save(m, "res://assets/squirrel.res"), " ", m.get_aabb())
	quit()
