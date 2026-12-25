extends Node3D
## Ягоды на некоторых кустах: на кусте 3 ягоды, каждую срываешь отдельно (наводишь прицел, E) — +1 в инвентаре
## (решение 20.12.2026). Съел (правая кнопка, ягоды в руке) — прибавилось здоровья.
## Своё здоровье не восстанавливается (решение 30.11.2026). Сорванная ягода не отрастает до конца игры.
## У каждой ягоды свой номер (picks) — в мультиплеере хост решает, кто её сорвал.

signal picked(id: int, by: Node3D)

const Look := preload("res://scripts/items_look.gd")
const SHARE := 0.25            # какая часть кустов с ягодами…
const FOREST_SHARE := 0.5      # в Снежном лесу ягод вдвое больше (решение 23.12.2026): кустов с ягодами больше и стоят чаще
const FOREST_GAP := 30.0
const GAP := 45.0              # …и не ближе друг к другу, чтобы не кучами
const PER_BUSH := 3            # сколько ягод на кусте (каждая — одна порция)
const ALL := (1 << PER_BUSH) - 1
const HEAL := 10.0             # сколько здоровья даёт одна
const PICK_R := 1.5            # от края куста
const SEE_FAR := 130.0         # как у самих кустов
const BERRY_R := 0.06          # ягода на кусте (в единицах модели куста); 0.105 читалась как помидор

var bushes := []               # [точка, узел, все ли сорваны, локация, размер, номера ягод в picks]
var picks := []                # ягоды на кустах: [точка, узел, сорвана ли, куст, номер на кусте 0..2]
var _mesh: Mesh

## Какие кусты на плитке с ягодами (считается в потоке). У края плитки ягод нет: соседняя выбирает свои сама.
## Зависит только от места куста — сам лес от этого не меняется.
func plan(nature: Array, inner: Rect2, forest := false) -> Array:
	var out := []
	var share := FOREST_SHARE if forest else SHARE
	var gap := FOREST_GAP if forest else GAP
	for q in nature:
		if (q[0] as String).get_file() != "Bush.glb":
			continue
		for xf: Transform3D in q[1]:
			var o := xf.origin
			if not inner.has_point(Vector2(o.x, o.z)):
				continue
			if (hash(Vector2i(roundi(o.x * 10.0), roundi(o.z * 10.0))) % 1000) / 1000.0 >= share:
				continue
			var ok := true
			for w: Transform3D in out:
				if Vector2(w.origin.x - o.x, w.origin.z - o.z).length() < gap:
					ok = false
					break
			if ok:
				out.append(xf)
	return out

func add(xf: Transform3D, loc: int) -> void:
	var k := key(xf.origin.x, xf.origin.z)
	var mask: int = _mask(gone.get(k, 0))
	if mask == ALL:
		return
	if _mesh == null:
		_mesh = Look.one_berry(BERRY_R, 0.007).mesh
	var root := Node3D.new()
	add_child(root)
	root.global_transform = xf
	var bid := bushes.size()
	var ids := []
	var spots: Array = Look.bush_spots(hash(k), PER_BUSH)
	for j in spots.size():
		var at: Vector3 = spots[j]
		var pid := picks.size()
		ids.append(pid)
		var taken := mask & (1 << j) != 0
		var mi: MeshInstance3D = null
		if not taken:
			mi = MeshInstance3D.new()
			mi.mesh = _mesh
			mi.visibility_range_end = SEE_FAR
			mi.visibility_range_end_margin = 10.0
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(mi)
			mi.position = at
			mi.rotation.y = float(hash(k) % 628) * 0.01 + j * 2.1
		picks.append([xf * at, mi, taken, bid, j])
	bushes.append([xf.origin, root, false, loc, xf.basis.x.length(), ids])

static func _mask(v: Variant) -> int:
	return ALL if v is bool else int(v)

## Ягоды на кустах, до которых можно дотянуться из этой точки: номера в picks.
func picks_near(pos: Vector3) -> Array:
	var out := []
	for b: Array in bushes:
		if b[2]:
			continue
		var d: Vector3 = b[0] - pos
		if absf(d.y) < 2.5 and Vector2(d.x, d.z).length() < PICK_R + b[4]:
			for pid: int in b[5]:
				if not picks[pid][2]:
					out.append(pid)
	return out

## Сорвать одну ягоду (в сети решает хост). true — сорвана.
func take_one(pid: int, by: Node3D) -> bool:
	var q: Array = picks[pid]
	if q[2]:
		return false
	q[2] = true
	if q[1] != null:
		(q[1] as Node3D).queue_free()
		q[1] = null
	var b: Array = bushes[q[3]]
	var k := key(b[0].x, b[0].z)
	gone[k] = _mask(gone.get(k, 0)) | (1 << int(q[4]))
	var left := false
	for i: int in b[5]:
		left = left or not picks[i][2]
	if not left:
		b[2] = true
		(b[1] as Node3D).queue_free()
	picked.emit(pid, by)
	return true

# ---------- сохранение ----------
var gone := {}                 # куст → какие ягоды сорваны (биты; старые сохранения: true — все)
static func key(x: float, z: float) -> Vector2i:
	return Vector2i(roundi(x * 4.0), roundi(z * 4.0))

func state(loc: int) -> Dictionary:
	var laid := []
	for it in loose:
		if it[3] >= loc and not it[2]:
			laid.append([it[0], it[1].basis.y])
	var g := {}
	for k: Vector2i in gone:
		g[k] = _mask(gone[k])
	return {"gone": [], "part": g, "laid": laid}

func restore(d: Dictionary) -> void:
	for k in d.gone:
		gone[k] = ALL
	for k in d.get("part", {}):
		gone[k] = _mask(gone.get(k, 0)) | _mask(d.part[k])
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
			for pid: int in b[5]:
				picks[pid][2] = true
				picks[pid][1] = null
