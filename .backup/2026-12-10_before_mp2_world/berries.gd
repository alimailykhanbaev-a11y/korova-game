extends Node3D
## Ягоды на некоторых кустах: собрал куст (E) — ягоды в инвентаре, съел (правая кнопка, ягоды в руке) — прибавилось здоровья.
## Своё здоровье не восстанавливается (решение 30.11.2026). Собранный куст пустой до конца игры.
## У каждого куста свой номер — в мультиплеере хост будет решать, кто его собрал.

signal picked(id: int, by: Node3D)

const Look := preload("res://scripts/items_look.gd")
const SHARE := 0.25            # какая часть кустов с ягодами…
const GAP := 45.0              # …и не ближе друг к другу, чтобы не кучами
const PER_BUSH := 3            # сколько ягод (порций) с куста
const HEAL := 10.0             # сколько здоровья даёт одна
const PICK_R := 1.5            # от края куста
const SEE_FAR := 130.0         # как у самих кустов

var bushes := []               # [точка, узел, собран ли, локация, размер]
var _meshes: Array[Mesh] = []

## Какие кусты на плитке с ягодами (считается в потоке). У края плитки ягод нет: соседняя выбирает свои сама.
## Зависит только от места куста — сам лес от этого не меняется.
func plan(nature: Array, inner: Rect2) -> Array:
	var out := []
	for q in nature:
		if (q[0] as String).get_file() != "Bush.glb":
			continue
		for xf: Transform3D in q[1]:
			var o := xf.origin
			if not inner.has_point(Vector2(o.x, o.z)):
				continue
			if (hash(Vector2i(roundi(o.x * 10.0), roundi(o.z * 10.0))) % 1000) / 1000.0 >= SHARE:
				continue
			var ok := true
			for w: Transform3D in out:
				if Vector2(w.origin.x - o.x, w.origin.z - o.z).length() < GAP:
					ok = false
					break
			if ok:
				out.append(xf)
	return out

func add(xf: Transform3D, loc: int) -> void:
	if gone.has(key(xf.origin.x, xf.origin.z)):
		return
	if _meshes.is_empty():
		for i in 3:
			_meshes.append(Look.bush_berries(51 + i))
	var mi := MeshInstance3D.new()
	mi.mesh = _meshes[bushes.size() % _meshes.size()]
	mi.visibility_range_end = SEE_FAR
	mi.visibility_range_end_margin = 10.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_transform = xf
	bushes.append([xf.origin, mi, false, loc, xf.basis.x.length()])

## Куст с ягодами рядом с этой точкой. Возвращает номер или -1.
func find_near(pos: Vector3) -> int:
	var best := -1
	var bd := INF
	for i in bushes.size():
		var b: Array = bushes[i]
		if b[2]:
			continue
		var d: Vector3 = b[0] - pos
		var flat := Vector2(d.x, d.z).length()
		if absf(d.y) < 2.5 and flat < bd and flat < PICK_R + b[4]:
			bd = flat
			best = i
	return best

## Собрать куст (в сети это будет делать хост). Возвращает, сколько ягод.
func take(id: int, by: Node3D) -> int:
	var b: Array = bushes[id]
	if b[2]:
		return 0
	b[2] = true
	(b[1] as Node3D).queue_free()
	gone[key(b[0].x, b[0].z)] = true
	picked.emit(id, by)
	return PER_BUSH

# ---------- сохранение ----------
var gone := {}                 # собранные кусты
static func key(x: float, z: float) -> Vector2i:
	return Vector2i(roundi(x * 4.0), roundi(z * 4.0))

func state(loc: int) -> Dictionary:
	var laid := []
	for it in loose:
		if it[3] >= loc and not it[2]:
			laid.append([it[0], it[1].basis.y])
	return {"gone": gone.keys(), "laid": laid}

func restore(d: Dictionary) -> void:
	for k in d.gone:
		gone[k] = true
	for q in d.laid:
		add_thrown(q[0], q[1], 0.0)

var loose := []                # брошенные ягоды: [точка, узел, взяты ли, локация]
const LOOSE_R := 2.0

func model() -> Node3D:
	var mi := Look.berries(0.075, 0.006)
	mi.position.y = 0.11
	var n := Node3D.new()
	n.add_child(mi)
	return n

## Игрок бросил одну ягоду: лежит там, куда упала.
func add_thrown(at: Vector3, nrm: Vector3, yaw: float) -> void:
	var n := model()
	add_child(n)
	n.global_position = at
	var right := nrm.cross(Vector3.FORWARD).normalized()
	n.basis = Basis(right, nrm, right.cross(nrm)) * Basis(Vector3.UP, yaw)
	var tr: Node3D = get_parent().terrain
	loose.append([at, n, false, tr.location_at(at.x, at.z)])

func loose_near(pos: Vector3) -> Array:
	var out := []
	for i in loose.size():
		var it: Array = loose[i]
		var d: Vector3 = it[0] - pos
		if not it[2] and absf(d.y) < 2.2 and Vector2(d.x, d.z).length() < LOOSE_R:
			out.append(i)
	return out

func take_loose(id: int) -> bool:
	if loose[id][2]:
		return false
	loose[id][2] = true
	(loose[id][1] as Node3D).queue_free()
	return true

## Локация выключена — ягод там больше нет.
func drop(loc: int) -> void:
	for it in loose:
		if it[3] == loc and not it[2]:
			it[2] = true
			(it[1] as Node3D).queue_free()
	for b in bushes:
		if b[3] == loc and not b[2]:
			b[2] = true
			(b[1] as Node3D).queue_free()
