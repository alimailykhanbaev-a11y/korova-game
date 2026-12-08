extends SceneTree
## Упрощённые копии для дали и теней (LOD) внутри моделей героя: сама модель вблизи не меняется,
## видеокарта берёт проще, только когда разница меньше пикселя. Запуск после сборки тела (build_hero_body.gd):
##   Godot --headless --path . -s tools/bake_lods.gd

func _init() -> void:
	for f in DirAccess.get_files_at("res://characters"):
		if f.begins_with("hero_") and f.ends_with(".res"):
			var m := load("res://characters/" + f) as ArrayMesh
			if m != null:
				bake(m, "res://characters/" + f)
	quit()

static func bake(m: ArrayMesh, path: String) -> void:
	var im := ImporterMesh.new()
	for s in m.get_surface_count():
		# флаги только про вид CUSTOM0..3; остальное Godot поймёт по массивам
		var fl: int = m.surface_get_format(s) & (0xFFF << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		im.add_surface(m.surface_get_primitive_type(s), m.surface_get_arrays(s), [], {}, m.surface_get_material(s), m.surface_get_name(s), fl)
	im.generate_lods(25.0, 60.0, [])
	var out := im.get_mesh()
	for k in m.get_meta_list():
		out.set_meta(k, m.get_meta(k))
	var lods := ""
	for i in im.get_surface_lod_count(0):
		lods += " %d@%.4f" % [im.get_surface_lod_indices(0, i).size() / 3, im.get_surface_lod_size(0, i)]
	print("LOD ", path, " было ", m.surface_get_array_index_len(0) / 3, " стало ", out.surface_get_array_index_len(0) / 3, " →", lods, " ошибка ", ResourceSaver.save(out, path))
