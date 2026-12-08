extends Node3D
## Звёздочки, которые кружатся над головой оглушённого героя.

const N := 5
const R := 0.40
const GOLD := Color(1.0, 0.80, 0.24)
static var _mesh: ArrayMesh
var t := 0.0
var k := 0.0                    # плавно появляются и исчезают
var on := false
var head: Node3D
var stars: Array[MeshInstance3D] = []

func setup(h: Node3D, outline: Material) -> void:
	head = h
	top_level = true
	if _mesh == null:
		_mesh = _star()
	var m := StandardMaterial3D.new()
	m.albedo_color = GOLD
	m.roughness = 0.6
	m.emission_enabled = true
	m.emission = GOLD
	m.emission_energy_multiplier = 0.45
	m.next_pass = outline
	for i in N:
		var s := MeshInstance3D.new()
		s.mesh = _mesh
		s.material_override = m
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(s)
		stars.append(s)
	visible = false

## Пухлая пятиконечная звезда с мягкими лучами.
static func _star() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var S := 60
	var rim := []
	for i in S:
		var a := TAU * i / S
		var r := 0.060 + 0.028 * cos(a * 5.0) + 0.006 * cos(a * 10.0)
		rim.append(Vector3(sin(a) * r, cos(a) * r, 0))
	for side: float in [1.0, -1.0]:
		var top := Vector3(0, 0, 0.034 * side)
		for i in S:
			var a: Vector3 = rim[i]
			var b: Vector3 = rim[(i + 1) % S]
			var am := a * 0.62 + Vector3(0, 0, 0.026 * side)
			var bm := b * 0.62 + Vector3(0, 0, 0.026 * side)
			for tri in [[top, bm, am], [am, bm, a], [bm, b, a]]:
				for q: Vector3 in (tri if side < 0.0 else [tri[0], tri[2], tri[1]]):
					st.set_normal(Vector3(q.x * 7.0, q.y * 7.0, signf(side) * 0.8).normalized())
					st.add_vertex(q)
	return st.commit()

func _process(delta: float) -> void:
	k = move_toward(k, 1.0 if on else 0.0, delta * 4.0)
	visible = k > 0.0 and head.is_visible_in_tree()
	if not visible:
		return
	t += delta
	var c := head.global_transform * Vector3(0, 0.17, 0)
	global_transform = Transform3D(Basis(), c + Vector3(0, 0.46, 0))
	var e := smoothstep(0.0, 1.0, k)
	for i in N:
		var a := t * 3.4 + TAU * i / N
		var s := stars[i]
		s.position = Vector3(cos(a) * R * e, sin(t * 4.0 + i * 1.7) * 0.05, sin(a) * R * e)
		s.rotation = Vector3(0, t * 5.0 + i, sin(t * 3.0 + i) * 0.3)
		s.scale = Vector3.ONE * e * (0.85 + 0.25 * sin(t * 5.0 + i * 2.1) * 0.5 + 0.1)
