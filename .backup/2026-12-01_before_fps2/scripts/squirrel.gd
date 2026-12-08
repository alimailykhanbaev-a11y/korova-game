extends RefCounted
## Замёрзшая белка, которая тянется за орехом. Стоит во льду каждой трещины, ведущей в Снежный лес.
## Своя, без одежды, почти как настоящая. Смотрит вдоль +x, к зрителю повёрнута +z.
## Лепится в tools/make_squirrel.py, складывается в assets/squirrel.res (tools/bake_squirrel.gd).

const Trees := preload("res://scripts/trees.gd")
static var _mesh: ArrayMesh

static func mesh() -> ArrayMesh:
	if _mesh:
		return _mesh
	var mat := ShaderMaterial.new()
	mat.shader = Trees.SHADER
	var b := Trees.Builder.new()
	_acorn(b, Vector3(1.23, 0.14, 0.14))
	_mesh = b.commit(mat)
	var body: ArrayMesh = load("res://assets/squirrel.res")
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, body.surface_get_arrays(0))
	_mesh.surface_set_material(1, mat)
	return _mesh

static func _acorn(b: RefCounted, at: Vector3) -> void:
	var nut := Color(0.80, 0.52, 0.22)
	var cap := Color(0.42, 0.27, 0.15)
	var rows := []
	var cols := []
	var seg := 20
	var axis := Basis(Vector3(0, 0, 1), -0.35)
	# [высота, радиус, цвет] сверху вниз: хвостик, шапочка с валиком, сам орех, носик
	for q in [[0.30, 0.012, cap], [0.29, 0.028, cap], [0.17, 0.026, cap], [0.155, 0.08, cap], [0.12, 0.15, cap], [0.06, 0.195, cap], [0.015, 0.195, cap.darkened(0.15)], [0.0, 0.165, cap.darkened(0.3)],
			[-0.005, 0.163, nut], [-0.08, 0.165, nut], [-0.16, 0.14, nut], [-0.22, 0.10, nut], [-0.26, 0.05, nut.darkened(0.15)], [-0.29, 0.02, nut.darkened(0.3)], [-0.31, 0.004, nut.darkened(0.4)]]:
		var row := PackedVector3Array()
		var cr := PackedColorArray()
		for k in seg:
			var an := TAU * k / seg
			var r: float = q[1]
			if q[0] > 0.0 and r > 0.1:
				r *= 1.0 + 0.04 * cos(an * 10.0 + q[0] * 60.0)      # чешуйки шапочки
			row.append(at + axis * Vector3(cos(an) * r, q[0], sin(an) * r))
			cr.append(Color(q[2].r, q[2].g, q[2].b, 0.0))
		rows.append(row)
		cols.append(cr)
	b.tube(rows, cols)
