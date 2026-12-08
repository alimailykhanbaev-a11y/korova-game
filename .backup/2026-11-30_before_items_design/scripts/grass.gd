extends Node3D
## Трава вокруг игрока: квадраты травы появляются рядом с камерой и убираются вдали.
## Работает по всей карте, а не только у деревни.

const CELL := 24.0
const RADIUS := 95.0
const PER_CELL := 900
const MAX_NEW_PER_FRAME := 3

var terrain: Node3D
var cam: Node3D
var cells := {}
var tuft: ArrayMesh
var mat: ShaderMaterial
var patch_noise := FastNoiseLite.new()

func setup(t: Node3D, c: Node3D) -> void:
	terrain = t
	cam = c
	patch_noise.seed = 21
	patch_noise.frequency = 0.035
	tuft = _make_tuft()
	mat = ShaderMaterial.new()
	mat.shader = load("res://scripts/grass.gdshader")
	tuft.surface_set_material(0, mat)
	# сразу заполняем всё вокруг старта
	for i in 200:
		if _update_cells(64) == 0:
			break

## Пучок из 7 травинок (по треугольнику), высота 0..1 в UV.y.
func _make_tuft() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for b in 7:
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.0, 0.16)
		var base := Vector3(cos(a) * r, 0, sin(a) * r)
		var side := Vector3(cos(a + PI / 2), 0, sin(a + PI / 2)) * rng.randf_range(0.025, 0.04)
		var h := rng.randf_range(0.16, 0.32)
		var lean := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.05, 0.16)
		st.set_uv(Vector2(0, 0)); st.add_vertex(base - side)
		st.set_uv(Vector2(1, 0)); st.add_vertex(base + side)
		st.set_uv(Vector2(0.5, 1)); st.add_vertex(base + lean + Vector3(0, h, 0))
	st.generate_normals()
	return st.commit()

func _process(_delta: float) -> void:
	if cam:
		_update_cells(MAX_NEW_PER_FRAME)

func _update_cells(budget: int) -> int:
	var p := cam.global_position
	var cx := floori(p.x / CELL)
	var cz := floori(p.z / CELL)
	var rad := ceili(RADIUS / CELL)
	var made := 0
	# ближние квадраты в первую очередь
	var wanted := []
	for dz in range(-rad, rad + 1):
		for dx in range(-rad, rad + 1):
			var k := Vector2i(cx + dx, cz + dz)
			var center := Vector2((k.x + 0.5) * CELL, (k.y + 0.5) * CELL)
			var d := center.distance_to(Vector2(p.x, p.z))
			if d < RADIUS + CELL * 0.7 and not cells.has(k):
				wanted.append([d, k])
	wanted.sort_custom(func(a, b): return a[0] < b[0])
	for w in wanted:
		if made >= budget:
			break
		cells[w[1]] = _make_cell(w[1])
		made += 1
	# убираем далёкие
	for k in cells.keys():
		var center := Vector2((k.x + 0.5) * CELL, (k.y + 0.5) * CELL)
		if center.distance_to(Vector2(p.x, p.z)) > RADIUS + CELL * 2.0:
			var n: Node = cells[k]
			if n:
				n.queue_free()
			cells.erase(k)
	return made

func _make_cell(k: Vector2i) -> Node:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(k)
	var xforms: Array[Transform3D] = []
	var cols: Array[Color] = []
	for i in PER_CELL:
		var x := (k.x + rng.randf()) * CELL
		var z := (k.y + rng.randf()) * CELL
		var h: float = terrain.height_at(x, z)
		if h > 320.0:
			continue
		if terrain.in_cave(x, z, 5.0):
			continue
		if terrain.ring_s(x, z) < 6.0:
			continue
		var n: Vector3 = terrain.normal_at(x, z)
		if n.y < 0.82:
			continue
		# трава растёт полянами: где-то густо, где-то пусто
		var dens := patch_noise.get_noise_2d(x, z) * 0.5 + 0.5
		if rng.randf() > smoothstep(0.25, 0.6, dens):
			continue
		if Vector2(x, z).distance_to(terrain.SPAWN + Vector2(0, 10)) < 13.0:
			continue
		var c: Color = terrain._ground_color(x, z, h, n.y)
		if c.g < c.r or c.b > 0.7:  # не на снегу и не на голой земле
			continue
		var s := rng.randf_range(0.7, 1.3) * lerpf(0.8, 1.2, dens)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.8, 1.3), s))
		xforms.append(Transform3D(b, Vector3(x, h - 0.03, z)))
		cols.append(c * rng.randf_range(0.85, 1.12))
	if xforms.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = tuft
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_color(i, cols[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	return mmi
