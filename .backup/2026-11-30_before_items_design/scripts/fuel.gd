extends Node3D
## Топливо для жаровни, разложенное по горе: охапки веток.
## У каждой находки свой номер — в мультиплеере хост будет решать, кто её подобрал.

signal picked(id: int, kind: int, by: Node3D)

enum { STICKS }
const VALUE := [1]
const PICK_R := 1.7
const SEE_FAR := 140.0

var terrain: Node3D
var items := []          # [kind, pos, node, taken, локация]
var rng := RandomNumberGenerator.new()
var _mats := {}

func setup(tr: Node3D) -> void:
	terrain = tr
	rng.seed = 4242
	var sp: Vector2 = terrain.SPAWN
	# пара вязанок прямо у деревни, чтобы сразу было чем топить
	for off in [Vector2(5, -6), Vector2(-9, -11), Vector2(12, -17)]:
		_add(STICKS, sp + off)

## Сколько охапок веток в каждой локации: мало, чтобы их приходилось искать.
const PER_LOC := [70, 35, 30, 30]
## В Снежном лесу веток больше, и лежат они у стволов сосен.
const IN_FOREST := 120
const FOREST_GAP := 60.0      # не ближе друг к другу, чтобы не кучами

## Где лежат ветки в локации (считается в потоке вместе с локацией).
## nature — готовый план леса из terrain.plan_nature (нужен только Снежному лесу).
func plan(loc: int, nature := []) -> Array:
	var r := RandomNumberGenerator.new()
	r.seed = hash([4242, loc, terrain.world_seed])
	var rect: Rect2 = terrain.loc_rect(loc)
	var want: int = PER_LOC[mini(loc, PER_LOC.size() - 1)]
	var out := []
	var tries := 0
	if terrain.is_ice_kingdom(loc):
		# веток нет: только по охапке-другой у вмёрзших вещей
		for q: Vector2 in terrain.relics:
			for i in r.randi_range(1, 2):
				out.append(q + Vector2.from_angle(r.randf() * TAU) * r.randf_range(3.4, 5.0))
		return out
	if terrain.is_snow_forest(loc):
		out = _by_trees(r, nature)
		want = IN_FOREST      # если у сосен места не хватило, остальное — где попало
	while out.size() < want and tries < want * 40:
		tries += 1
		var p := Vector2(r.randf_range(-1930, 1930), r.randf_range(maxf(rect.position.y, -3930), minf(rect.end.y, 1800)))
		if terrain.location_at(p.x, p.y) != loc or p.distance_to(terrain.SPAWN) < 25.0 or p.distance_to(terrain.SUMMIT) < 30.0:
			continue
		if terrain.in_tunnel(p.x, p.y, 2.0) or terrain.in_wall(p.x, p.y, 6.0) or terrain.normal_at(p.x, p.y).y < 0.8:
			continue
		if terrain.in_cave(p.x, p.y, 6.0):
			continue
		out.append(p)
	return out

## Места у сосен: рядом с корнями, но не внутри соседнего дерева, камня или куста.
func _by_trees(r: RandomNumberGenerator, nature: Array) -> Array:
	var out := []
	var pines := []
	var grid := {}           # клетка 8 м → [[точка, сколько места занимает], ...]
	for q in nature:
		var wide := 0.95 if q[6] == "snow" else 1.6
		for xf: Transform3D in q[1]:
			var p := Vector2(xf.origin.x, xf.origin.z)
			var rad := xf.basis.x.length() * wide
			var c := Vector2i((p / 8.0).floor())
			if not grid.has(c):
				grid[c] = []
			grid[c].append([p, rad])
			if q[6] == "snow":
				pines.append([p, rad])
	var tries := 0
	while not pines.is_empty() and out.size() < IN_FOREST and tries < IN_FOREST * 40:
		tries += 1
		var t: Array = pines[r.randi() % pines.size()]
		var p: Vector2 = t[0] + Vector2.from_angle(r.randf() * TAU) * (t[1] + r.randf_range(0.8, 1.4))
		if not _forest_spot(p, out, grid):
			continue
		out.append(p)
	return out

func _forest_spot(p: Vector2, taken: Array, grid: Dictionary) -> bool:
	for q: Vector2 in taken:
		if q.distance_to(p) < FOREST_GAP:
			return false
	if absf(p.x) > 1930.0 or terrain.normal_at(p.x, p.y).y < 0.8 or terrain.near_crevasse(p.x, p.y, 2.0):
		return false
	if terrain.in_tunnel(p.x, p.y, 2.0) or terrain.in_wall(p.x, p.y, 6.0) or terrain.in_cave(p.x, p.y, 6.0):
		return false
	var c := Vector2i((p / 8.0).floor())
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			for o: Array in grid.get(c + Vector2i(dx, dy), []):
				if p.distance_to(o[0]) < o[1] + 0.6:
					return false
	return true

func add_at(p: Vector2, loc: int) -> void:
	_add(STICKS, p, loc)

## Положить охапку прямо в эту точку (на лёд озера).
func add_point(at: Vector3, loc: int) -> void:
	var n := Node3D.new()
	add_child(n)
	n.global_position = at
	n.rotation.y = rng.randf() * TAU
	_build_sticks(n)
	items.append([STICKS, at, n, false, loc])

## Локация выключена — веток там больше нет.
func drop(loc: int) -> void:
	for it in items:
		if it[4] == loc and not it[3]:
			it[3] = true
			(it[2] as Node3D).queue_free()

func _mat(key: String, c: Color, rough := 0.85) -> StandardMaterial3D:
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = rough
		m.rim_enabled = true
		m.rim = 0.25
		_mats[key] = m
	return _mats[key]

func _piece(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.visibility_range_end = SEE_FAR
	mi.visibility_range_end_margin = 10.0
	parent.add_child(mi)

func _add(kind: int, p: Vector2, loc := 0) -> void:
	var n := Node3D.new()
	add_child(n)
	var nrm: Vector3 = terrain.normal_at(p.x, p.y)
	var y: float = terrain.height_at(p.x, p.y)
	n.global_position = Vector3(p.x, y, p.y)
	# лежит по склону
	var right := nrm.cross(Vector3.FORWARD).normalized()
	n.basis = Basis(right, nrm, right.cross(nrm)) * Basis(Vector3.UP, rng.randf() * TAU)
	match kind:
		STICKS: _build_sticks(n)
	items.append([kind, n.global_position, n, false, loc])

func _build_sticks(n: Node3D) -> void:
	var bark := _mat("bark", Color(0.42, 0.28, 0.17))
	var bark2 := _mat("bark2", Color(0.55, 0.38, 0.22))
	for i in 7:
		var c := CylinderMesh.new()
		c.top_radius = rng.randf_range(0.022, 0.035)
		c.bottom_radius = c.top_radius * 1.15
		c.height = rng.randf_range(0.8, 1.15)
		c.radial_segments = 6
		c.rings = 1
		var off := Vector3(rng.randf_range(-0.1, 0.1), 0.05 + rng.randf_range(0.0, 0.1), 0)
		_piece(n, c, bark if i % 2 == 0 else bark2, off, Vector3(0, rng.randf_range(-0.15, 0.15), PI / 2 + rng.randf_range(-0.12, 0.12)))

## Есть ли что подобрать рядом с этой точкой. Возвращает номер находки или -1.
func find_near(pos: Vector3) -> int:
	for i in items.size():
		var it: Array = items[i]
		if it[3]:
			continue
		var d: Vector3 = it[1] - pos
		if absf(d.y) < 2.2 and Vector2(d.x, d.z).length() < PICK_R:
			return i
	return -1

## Забрать находку (в сети это будет делать хост и рассылать всем).
func take(id: int, by: Node3D) -> int:
	var it: Array = items[id]
	if it[3]:
		return -1
	it[3] = true
	(it[2] as Node3D).queue_free()
	picked.emit(id, it[0], by)
	return it[0]
