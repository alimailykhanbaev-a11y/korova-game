extends Node3D
## Трава вокруг игрока: квадраты травы появляются рядом с камерой и убираются вдали.
## Работает по всей карте, а не только у деревни.

const CELL := 24.0
const Cfg := preload("res://scripts/settings.gd")
var RADIUS: float = Cfg.GRASS_R[Cfg.quality]
const PER_CELL := 900
const BUDGET_US := 1200        # сколько микросекунд за кадр можно тратить на новую траву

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
	mat.set_shader_parameter("fade_start", RADIUS - 30.0)
	mat.set_shader_parameter("fade_end", RADIUS - 5.0)
	add_to_group("quality")
	# сразу заполняем всё вокруг старта
	while _work(-1):
		pass

## Графику поменяли в паузе: трава ближе или дальше (лишние квадраты уберёт обычный обход).
func apply_quality() -> void:
	RADIUS = Cfg.GRASS_R[Cfg.quality]
	mat.set_shader_parameter("fade_start", RADIUS - 30.0)
	mat.set_shader_parameter("fade_end", RADIUS - 5.0)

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
		_work(BUDGET_US)

var _todo := []                # квадраты, которых ещё нет (ближние — в конце)
var _at := Vector2(INF, INF)   # откуда искали
var _cell = null               # квадрат, который растёт прямо сейчас
var _i := 0
var _rng: RandomNumberGenerator
var _xf: Array[Transform3D] = []
var _cols: Array[Color] = []

## Вырастить траву, сколько успеем за us микросекунд (меньше нуля — целый квадрат). Есть ли ещё работа.
func _work(us: int) -> bool:
	var p := Vector2(cam.global_position.x, cam.global_position.z)
	if p.distance_to(_at) > 4.0:
		_at = p
		_scan(p)
	var end := Time.get_ticks_usec() + us
	while true:
		if _cell == null:
			if _todo.is_empty():
				return false
			_cell = _todo.pop_back()[1]
			_i = 0
			_rng = RandomNumberGenerator.new()
			_rng.seed = hash(_cell)
			_xf = []
			_cols = []
		while _i < PER_CELL:
			_blade(_cell)
			_i += 1
			if us >= 0 and _i % 16 == 0 and Time.get_ticks_usec() > end:
				return true
		cells[_cell] = _finish(_xf, _cols)
		_cell = null
		if us < 0 or Time.get_ticks_usec() > end:
			return true
	return false

func _scan(p: Vector2) -> void:
	var cx := floori(p.x / CELL)
	var cz := floori(p.y / CELL)
	var rad := ceili(RADIUS / CELL)
	_todo = []
	for dz in range(-rad, rad + 1):
		for dx in range(-rad, rad + 1):
			var k := Vector2i(cx + dx, cz + dz)
			var d := Vector2((k.x + 0.5) * CELL, (k.y + 0.5) * CELL).distance_to(p)
			if d < RADIUS + CELL * 0.7 and not cells.has(k) and k != _cell:
				_todo.append([d, k])
	_todo.sort_custom(func(a, b): return a[0] > b[0])
	# убираем далёкие
	for k in cells.keys():
		if Vector2((k.x + 0.5) * CELL, (k.y + 0.5) * CELL).distance_to(p) > RADIUS + CELL * 2.0:
			var n: Node = cells[k]
			if n:
				n.queue_free()
			cells.erase(k)

func _blade(k: Vector2i) -> void:
	var rng := _rng
	var x := (k.x + rng.randf()) * CELL
	var z := (k.y + rng.randf()) * CELL
	var h: float = terrain.height_at(x, z)
	if h > 320.0:
		return
	if terrain.in_cave(x, z, 5.0):
		return
	if terrain.ring_s(x, z) < 6.0:
		return
	var n: Vector3 = terrain.normal_at(x, z)
	if n.y < 0.82:
		return
	# трава растёт полянами: где-то густо, где-то пусто
	var dens := patch_noise.get_noise_2d(x, z) * 0.5 + 0.5
	if rng.randf() > smoothstep(0.25, 0.6, dens):
		return
	if Vector2(x, z).distance_to(terrain.SPAWN + Vector2(0, 10)) < 13.0 or Vector2(x, z).distance_to(terrain.SPAWN + terrain.PEN) < 6.0:
		return
	var c: Color = terrain._ground_color(x, z, h, n.y)
	if c.g < c.r or c.b > 0.7:  # не на снегу и не на голой земле
		return
	var s := rng.randf_range(0.7, 1.3) * lerpf(0.8, 1.2, dens)
	var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.8, 1.3), s))
	_xf.append(Transform3D(b, Vector3(x, h - 0.03, z)))
	_cols.append(c * rng.randf_range(0.85, 1.12))

func _finish(xforms: Array[Transform3D], cols: Array[Color]) -> Node:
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
