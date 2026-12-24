extends Node3D
## Топливо для жаровни, разложенное по горе: охапки веток.
## У каждой находки свой номер — в мультиплеере хост будет решать, кто её подобрал.

signal picked(id: int, kind: int, by: Node3D)

enum { STICKS }
const VALUE := [1]
const PICK_R := 2.0
const SEE_FAR := 140.0

var terrain: Node3D
var items := []          # [kind, pos, node, taken, локация]
var rng := RandomNumberGenerator.new()
const Look := preload("res://scripts/items_look.gd")
var _bundles: Array[Mesh] = []

func setup(tr: Node3D, camp: Node3D = null) -> void:
	terrain = tr
	rng.seed = 4242
	var sp: Vector2 = terrain.SPAWN
	# три вязанки у костра: в начале игры герой берёт их здесь (в руках у него пусто)
	if camp != null:
		var c: Vector3 = camp.brazier_spot()
		var f: Vector3 = camp.fire_at
		var side := Vector3(c.z - f.z, 0, f.x - c.x).normalized()
		var keep := rng.state           # остальные ветки мира лежат там же, где раньше
		for k in [-1.0, 0.0, 1.0]:
			var p: Vector3 = c + side * (0.75 + 0.55 * (k + 1.0)) + (f - c).normalized() * 0.3 * k
			_add(STICKS, Vector2(p.x, p.z))
		rng.state = keep
	# пара вязанок прямо у деревни, чтобы сразу было чем топить
	for off in [Vector2(5, -6), Vector2(-9, -11), Vector2(12, -17)]:
		_add(STICKS, sp + off)

## Сколько охапок веток в локации — на любом месте одинаково (решение 25.12.2026): 1–2 на чанк 250 × 250 м.
const PER_LOC := 100
## В Снежном лесу веток больше, и лежат они у стволов сосен.
const IN_FOREST := 120
const FOREST_GAP := 60.0      # не ближе друг к другу, чтобы не кучами

## Где лежат ветки в локации (один раз, в потоке, по грубой земле — у всех игроков одинаково).
## В Снежном лесу ветки у сосен — их раскладывает plan_tile.
func plan(loc: int) -> Array:
	var r := RandomNumberGenerator.new()
	r.seed = hash([4242, loc, terrain.world_seed])
	var rect: Rect2 = terrain.loc_rect(loc)
	var want := PER_LOC
	if loc == terrain.WALLS.size():      # за избушкой никто не ходит
		var zn: float = terrain.SUMMIT.y - 60.0
		rect = Rect2(rect.position.x, zn, rect.size.x, rect.end.y - zn)
	var out := []
	var tries := 0
	if terrain.is_ice_kingdom(loc):
		# по охапке-другой у вмёрзших вещей, остальные — на снежных островках (не на льду, не в волне и не в шпиле)
		for q: Vector2 in terrain.relics:
			for i in r.randi_range(1, 2):
				out.append(q + Vector2.from_angle(r.randf() * TAU) * r.randf_range(3.4, 5.0))
		var spots: Array = IceKing.spots(terrain, loc)
		while out.size() < want and tries < want * 80:
			tries += 1
			var p := Vector2(r.randf_range(-1850, 1850), r.randf_range(rect.position.y, rect.end.y))
			if _ice_spot(p, spots):
				out.append(p)
		return out
	if terrain.is_snow_forest(loc):
		return out
	while out.size() < want and tries < want * 500:
		tries += 1
		# в самых крутых скалах ровных мест не хватает — добираем на склонах, где ещё можно стоять
		var flat := 0.8 if tries < want * 200 else 0.755
		var p := Vector2(r.randf_range(-1930, 1930), r.randf_range(maxf(rect.position.y, -3930), minf(rect.end.y, 1800)))
		if terrain.location_at(p.x, p.y) != loc or p.distance_to(terrain.SPAWN) < 25.0 or p.distance_to(terrain.SUMMIT) < 30.0:
			continue
		if terrain.in_tunnel(p.x, p.y, 2.0) or terrain.in_camp(p.x, p.y, 2.0) or terrain.in_ruin(p.x, p.y, 3.0) or terrain.in_wall(p.x, p.y, 6.0) or terrain.coarse_normal(p.x, p.y).y < flat:
			continue
		if terrain.in_cave(p.x, p.y, 6.0):
			continue
		# горная местность: охапки лежат в затишье — в ложбинах между скал, там же где редкие сосенки
		if terrain.is_mountains(loc) and (terrain.crag_ridge(p.x, p.y) > 0.5 or terrain.crag_mask(p.x, p.y) < 0.25):
			continue
		out.append(p)
	return out

const IceKing := preload("res://scripts/icekingdom.gd")
func _ice_spot(p: Vector2, spots: Array) -> bool:
	if not terrain.in_kingdom(p.x, p.y, 12.0) or terrain.in_lake(p.x, p.y, 6.0) or terrain.near_crevasse(p.x, p.y, 6.0) or terrain.coarse_normal(p.x, p.y).y < 0.8:
		return false
	if terrain.in_tunnel(p.x, p.y, 2.0) or terrain.in_camp(p.x, p.y, 2.0) or terrain.in_ruin(p.x, p.y, 3.0):
		return false
	for i in 7:
		var q := p + (Vector2.from_angle(i * TAU / 6.0) * 2.5 if i < 6 else Vector2.ZERO)
		if terrain.ice_k(q.x, q.y) > 0.3:
			return false
	for w: Array in spots[0]:
		if IceKing.in_wave(w, p, 3.0):
			return false
	for c: Vector2 in spots[1]:
		if p.distance_squared_to(c) < 64.0:
			return false
	return true

## Ветки Снежного леса на плитке t: у корней сосен, но не внутри соседнего дерева, камня или куста.
func plan_tile(loc: int, t: int, nature: Array) -> Array:
	if not terrain.is_snow_forest(loc):
		return []
	var r := RandomNumberGenerator.new()
	r.seed = hash([4242, loc, t, terrain.world_seed])
	var share := 0.0
	for q: int in terrain.NTX * terrain.NTZ:
		if terrain.tile_locs[q].has(loc):
			share += 1.0
	var w := IN_FOREST * 1.15 / maxf(1.0, share)
	var want := int(w) + (1 if r.randf() < w - int(w) else 0)
	var org: Vector2 = terrain.tile_org(t)
	# отступ от края плитки: соседняя раскладывает свои сама, не видя этих
	var inner := Rect2(org, Vector2.ONE * terrain.TILE_M).grow(-FOREST_GAP * 0.5)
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
			if q[6] == "snow" and inner.has_point(p):
				pines.append([p, rad])
	var tries := 0
	while not pines.is_empty() and out.size() < want and tries < want * 40:
		tries += 1
		var tr: Array = pines[r.randi() % pines.size()]
		var p: Vector2 = tr[0] + Vector2.from_angle(r.randf() * TAU) * (tr[1] + r.randf_range(0.8, 1.4))
		if _forest_spot(p, out, grid):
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
	if not gone.has(key(p.x, p.y)):
		_add(STICKS, p, loc)

# ---------- сохранение ----------
var gone := {}                 # собранное: таких веток больше не класть
static func key(x: float, z: float) -> Vector2i:
	return Vector2i(roundi(x * 2.0), roundi(z * 2.0))

## Что собрано и что брошено игроком — в локациях не ниже loc.
func state(loc: int) -> Dictionary:
	var taken := gone.keys()
	var laid := []
	for it in items:
		if it[4] < loc:
			continue
		if it[3]:
			taken.append(key(it[1].x, it[1].z))
		elif it.size() > 5:
			laid.append([it[1], it[2].basis.y, 0.0])
	return {"gone": taken, "laid": laid}

func restore(d: Dictionary) -> void:
	for k in d.gone:
		gone[k] = true
	for it in items:
		if not it[3] and gone.has(key(it[1].x, it[1].z)):
			it[3] = true
			(it[2] as Node3D).queue_free()
	for q in d.laid:
		add_thrown(q[0], q[1], q[2])

## Положить охапку прямо в эту точку (на лёд озера).
func add_point(at: Vector3, loc: int) -> void:
	var n := Node3D.new()
	add_child(n)
	n.global_position = at
	n.rotation.y = rng.randf() * TAU
	_build_sticks(n)
	items.append([STICKS, at, n, false, loc])

## Вязанка, которую бросил игрок: лежит по склону там, куда упала.
func add_thrown(at: Vector3, nrm: Vector3, yaw: float) -> void:
	var n := model()
	add_child(n)
	n.global_position = at
	var right := nrm.cross(Vector3.FORWARD).normalized()
	n.basis = Basis(right, nrm, right.cross(nrm)) * Basis(Vector3.UP, yaw)
	items.append([STICKS, at, n, false, terrain.location_at(at.x, at.z), true])

func model() -> Node3D:
	var n := Node3D.new()
	_build_sticks(n)
	return n

## Локация выключена — веток там больше нет.
func drop(loc: int) -> void:
	for it in items:
		if it[4] == loc and not it[3]:
			it[3] = true
			(it[2] as Node3D).queue_free()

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
	# несколько готовых вязанок на всех: одинаковые модели рисуются быстрее
	if _bundles.is_empty():
		for i in 4:
			_bundles.append(Look.bundle(0.95, 0.042, 20 + i, 0.009).mesh)
	var mi := MeshInstance3D.new()
	mi.mesh = _bundles[rng.randi() % _bundles.size()]
	mi.position = Vector3(0, 0.12, 0)
	mi.visibility_range_end = SEE_FAR
	mi.visibility_range_end_margin = 10.0
	n.add_child(mi)

## Всё, до чего можно дотянуться из этой точки: номера находок.
func near(pos: Vector3) -> Array:
	var out := []
	for i in items.size():
		var it: Array = items[i]
		if it[3]:
			continue
		var d: Vector3 = it[1] - pos
		if absf(d.y) < 2.2 and Vector2(d.x, d.z).length() < PICK_R:
			out.append(i)
	return out

## Забрать находку (в сети это будет делать хост и рассылать всем).
func take(id: int, by: Node3D) -> int:
	var it: Array = items[id]
	if it[3]:
		return -1
	it[3] = true
	(it[2] as Node3D).queue_free()
	picked.emit(id, it[0], by)
	return it[0]
