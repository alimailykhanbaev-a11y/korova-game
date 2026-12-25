extends Node3D
## Зайчики Снежного леса (23.12.2026). Сидят поодиночке, нервничают, но не убегают далеко.
## Бросишь ягоду (Q) прямо к нему, не дальше 1 м, — зайчик съест и НЕ ходит за тобой, а коротко ведёт к месту (до ~50 м),
## где за сосной появляются 1–3 охапки веток (чаще 2 или 1), и возвращается к себе. Кормят один раз.
## Раскладка — по плиткам от зерна мира (одинаково у всех). Кормление решает хост и шлёт «bny_fed».
## Положение веток известно заранее (из плана), у каждой свой номер находки — по точке, как у остальных веток.

const Look := preload("res://scripts/items_look.gd")
const PER_TILE := 2            # зайчиков на плитку (чанк 200 × 200 м) Снежного леса (решение 23.12.2026)
const GAP := 30.0              # не ближе друг к другу
const GUIDE_MIN := 14.0        # ветки не ближе и не дальше от зайчика (м)
const GUIDE_MAX := 50.0
const SEE_FAR := 140.0
const ACT_R := 100.0           # дальше — не считаем
const SCARE_R := 8.0           # ближе не подпускает
const TOO_NEAR := 1.6          # игрок совсем вплотную — бросает ягоду и отпрыгивает
const BERRY_SEE := 1.0         # берёт ягоду, только если она упала к нему не дальше (м) — решение 25.12.2026
const LEASH := 14.0             # от своего места пугливый зайчик не уходит дальше
const TILE_MARGIN := 30.0
const PIV := 0.18              # высота центра корпуса над землёй (м)

const BONE_R := 50.0           # дальше кости не считаем: застывшая поза «сидит»

# ---------- скелет и позы (градусы, поворот вокруг X; см. notes.md рядом с моделью) ----------
const BONES := ["spine", "chest", "head", "tail",
	"front_upper_L", "front_lower_L", "front_paw_L", "hind_thigh_L", "hind_shin_L", "hind_foot_L",
	"front_upper_R", "front_lower_R", "front_paw_R", "hind_thigh_R", "hind_shin_R", "hind_foot_R"]
# поза: spine, chest, head, tail | ПЕРЕДНЯЯ лапа — направления в мире (плечо, предплечье, кисть: 0 — вниз, + вперёд) | бедро, голень, стопа
# Передняя лапа гнётся по-заячьи: локоть назад (плечо всегда «позади» предплечья), кисть вверх не задирается.
const P_SIT := [0, 0, 0, 0,   26, 12, 63, 0, 0, 0]              # это и есть покой модели
const P_CROUCH := [8, 4, -6, -6,   0, 30, 75, -14, 17, -5]
const P_PUSH := [-10, -6, 10, 10,   -15, 40, -5, 45, -35, 70]
const P_AIR := [-6, -4, 6, 12,   -14, 40, -14, 80, -75, 130]   # лапы подобраны под грудь, кисти свисают
const P_REACH := [6, 6, -8, 8,   30, 40, 45, 55, -50, 75]       # почти прямая, тянется вперёд-вниз
const P_TOUCH := [8, 7, -9, 2,   12, 22, 72, 30, -20, 50]       # прямая под грудью, кисть на снегу
const P_LAND := [10, 8, -10, -4,   -12, 32, 74, -18, 23, -8]   # локоть пружинит назад
const P_COL := [-30, -10, 30, 0,   -25, 40, -15, 30, 0, 0]      # столбик: локти назад, кисти свисают
const P_WASH := [-14, -4, 54, 0,   45, 140, 148, 14, 0, 0]      # умывание: лапки у мордочки
const P_EAT := [10, 20, 52, -4,   5, 25, 72, -8, 0, 0]           # ест: передние на земле
const FLIGHT := [[0.0, P_CROUCH], [0.14, P_PUSH], [0.45, P_AIR], [0.82, P_REACH], [1.0, P_TOUCH]]
const LR_LAG := 0.12           # правые лапы отстают (доля фазы) — видно перебирание

enum { SIT, HOP, GUIDE, WAIT, BACK, COME, EAT, JOY }

var terrain: Node3D
var fuel: Node3D
var main: Node3D
var list := []                 # Dictionary: key, home, sticks, node, skel, body, loc, state, ...
var fed := {}                  # Vector2i → true (сохранение)
static var _mesh := {}
static var _rig := {}          # кости, уши и точки лап для посадки на землю

func setup(m: Node3D, tr: Node3D, fu: Node3D) -> void:
	main = m
	terrain = tr
	fuel = fu
	Net.event_in.connect(_on_event)

# ---------- раскладка (в потоке) ----------
func plan_tile(loc: int, t: int, nat: Array) -> Array:
	if not terrain.is_snow_forest(loc):
		return []
	var r := RandomNumberGenerator.new()
	r.seed = hash([7071, loc, t, terrain.world_seed])
	var want := PER_TILE
	var org: Vector2 = terrain.tile_org(t)
	var inner := Rect2(org, Vector2.ONE * terrain.TILE_M).grow(-TILE_MARGIN)
	var grid := {}
	var pines := []
	for q in nat:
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
	var out := []
	var tries := 0
	while out.size() < want and tries < want * 30:
		tries += 1
		var p := org + Vector2(r.randf_range(inner.position.x - org.x, inner.end.x - org.x), r.randf_range(inner.position.y - org.y, inner.end.y - org.y))
		if not fuel._forest_spot(p, [], grid):
			continue
		var near_b := false
		for o: Dictionary in out:
			if (o.p as Vector2).distance_to(p) < GAP:
				near_b = true
		if near_b or terrain.normal_at(p.x, p.y).y < 0.9:
			continue
		var sticks := _plan_sticks(r, p, pines, grid)
		if sticks.is_empty():
			continue
		out.append({"p": p, "sticks": sticks, "obs": _obs_near(p, grid)})
	return out

## Стволы/камни/кусты вокруг зайчика (до 80 м): [точка, радиус] — чтобы обходить при прыжках.
func _obs_near(p: Vector2, grid: Dictionary) -> Array:
	var out := []
	var c := Vector2i((p / 8.0).floor())
	for dx in range(-10, 11):
		for dy in range(-10, 11):
			for o: Array in grid.get(c + Vector2i(dx, dy), []):
				out.append([o[0], o[1]])
	return out

## Охапки за сосной: 1 — 40 %, 2 — 45 %, 3 — 15 %. Сосна на 14–50 м от зайчика, ветки с её дальней от него стороны.
func _plan_sticks(r: RandomNumberGenerator, from: Vector2, pines: Array, grid: Dictionary) -> Array:
	var cand := []
	for tr: Array in pines:
		var d: float = (tr[0] as Vector2).distance_to(from)
		if d >= GUIDE_MIN and d <= GUIDE_MAX:
			cand.append(tr)
	if cand.is_empty():
		return []
	var roll := r.randf()
	var n := 1 if roll < 0.4 else (2 if roll < 0.85 else 3)
	for k in 12:
		var tr: Array = cand[r.randi() % cand.size()]
		var away: Vector2 = ((tr[0] as Vector2) - from).normalized()
		var c: Vector2 = tr[0] + away * (tr[1] + 1.3)
		var side := Vector2(-away.y, away.x)
		var out := []
		for i in n:
			var p: Vector2 = c + side * (i - (n - 1) * 0.5) * 1.5
			if fuel._forest_spot(p, [], grid):
				out.append(p)
		if out.size() == n:
			return out
	return []

# ---------- появление ----------
func add_at(d: Dictionary, loc: int) -> void:
	var p: Vector2 = d.p
	var e := {"key": Vector2i(roundi(p.x * 2.0), roundi(p.y * 2.0)), "home": p, "pos": p, "sticks": d.sticks, "loc": loc,
		"state": SIT, "t": randf() * 3.0, "yaw": randf() * TAU, "ear_t": randf() * 2.0, "ear_k": 0.0, "hops": [], "fed": false,
		"stage": 0, "wait": 0.0, "cool": 0.0, "dest": p, "gave": false, "obs": d.get("obs", []), "stuck": 0, "side": 1.0, "hp": Vector2(1e6, 1e6), "joy": 0.0,
		"sy": 1.0, "sx": 1.0, "sz": 1.0, "pit": 0.0, "lk": 0.0, "rl": 0.0, "lift": 0.0, "boost": false, "ef": 0.0, "age": randf() * 10.0,
		"pause": 0.0, "pause_max": 0.0, "ser": 0, "chain": false, "prev_chain": false, "hph": 0, "hph_t": 0.0, "hn": 0,
		"idle_k": -1, "idle_n": randf_range(2.0, 6.0), "idle_c": 0.0, "idle_d": 1.0, "idle_s": 1.0, "last_d": 1e6, "flinch": 0.0, "flinch_cd": 0.0,
		"ate": false, "ate_t": 0.0, "ate_at": Vector3.ZERO,
		"col": 0.0, "col_t": 0.0, "wash": 0.0, "wash_t": 0.0, "eatw": 0.0, "eat_t": 0.0, "plant": 1.0, "off": 0.0,
		"walk": false, "wp": 0.0, "bpose": _full(P_SIT), "pose": PackedFloat32Array(), "pts_pose": PackedFloat32Array(), "pts": PackedVector3Array(),
		"dirty": true, "at_p": Vector2.ZERO, "at_yaw": 0.0}
	_build(e)
	list.append(e)
	if fed.has(e.key):
		_mark_fed(e)
		_give_sticks(e)
		e.state = SIT

func _build(e: Dictionary) -> void:
	# модель из Blender (hare.glb): скелет 19 костей, body / ear_mesh_L,R / eyes; нос смотрит в +Z, ноги на земле
	var root := Node3D.new()
	var body := Node3D.new()       # центр корпуса (PIV над землёй): наклоны и сжатие вокруг него, хвост не уходит в снег
	body.position.y = PIV
	root.add_child(body)
	var src := (load("res://assets/hare.glb") as PackedScene).instantiate() as Node3D
	var mats := _mats()
	for c in src.find_children("*", "AnimationPlayer", true, false):
		c.free()
	var skel := src.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	for c in skel.get_children():
		var mi := c as MeshInstance3D
		if mi == null:
			continue
		mi.material_override = mats[1] if mi.name == "eyes" else mats[0]
		mi.visibility_range_end = SEE_FAR if mi.name != "eyes" else 60.0
		mi.visibility_range_end_margin = 10.0
	src.position.y = -PIV
	body.add_child(src)
	add_child(root)
	e.node = root
	e.body = body
	e.skel = skel
	if _rig.is_empty():
		_make_rig(skel)
	_apply_pose(e, _full(P_SIT))
	_ears(e, 0.9, 0.3, 0.0, 0.0, 0.0)
	_place(e)

## Один раз: номера костей и крайние точки лап и живота (кандидаты «самая нижняя точка» в любой позе).
static func _make_rig(skel: Skeleton3D) -> void:
	var bones := PackedInt32Array()
	var rest: Array[Quaternion] = []
	for nm: String in BONES:
		var i := skel.find_bone(nm)
		bones.append(i)
		rest.append(skel.get_bone_rest(i).basis.get_rotation_quaternion())
	var ears := []
	for nm: String in ["ear_R", "ear_L"]:
		var i := skel.find_bone(nm)
		ears.append([i, skel.get_bone_rest(i).basis.get_rotation_quaternion(), skel.get_bone_global_rest(i).basis.get_rotation_quaternion()])
	var mi := skel.get_node("body") as MeshInstance3D
	var arr := mi.mesh.surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bi: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var bw: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var per := bi.size() / vs.size()
	var bind_bone := PackedInt32Array()
	var bind_pose: Array[Transform3D] = []
	for k in mi.skin.get_bind_count():
		var nm := mi.skin.get_bind_name(k)
		bind_bone.append(skel.find_bone(nm) if nm != &"" else mi.skin.get_bind_bone(k))
		bind_pose.append(mi.skin.get_bind_pose(k))
	var best := {}                          # [кость, направление] → [счёт, вершина]
	for v in vs.size():
		var top := 0
		for j in range(1, per):
			if bw[v * per + j] > bw[v * per + top]:
				top = j
		var nm := skel.get_bone_name(bind_bone[bi[v * per + top]])
		var leg := nm.begins_with("hind_") or nm.begins_with("front_")
		for d in 10:
			# у корпуса — только нижние стороны, у лап — все (кость поворачивается)
			var ang := TAU * d / 10.0 if leg else -PI * 0.5 + (d - 4.5) * 0.3
			var score := vs[v].y * sin(ang) + vs[v].z * cos(ang)
			var key := [nm, d]
			if not best.has(key) or score > best[key][0]:
				best[key] = [score, v]
	var seen := {}
	var groups := PackedInt32Array()        # 0 задняя L, 1 задняя R, 2 передняя L, 3 передняя R, 4 корпус
	var pts := []                           # на точку: [[кость, точка в кости, вес], ...]
	for key: Array in best:
		var v: int = best[key][1]
		if seen.has(v):
			continue
		seen[v] = true
		var nm: String = key[0]
		var g := 4
		if nm.begins_with("hind_"):
			g = 0 if nm.ends_with("L") else 1
		elif nm.begins_with("front_"):
			g = 2 if nm.ends_with("L") else 3
		var inf := []
		var sum := 0.0
		for j in per:
			var w := bw[v * per + j]
			if w > 0.08:
				var k := bi[v * per + j]
				inf.append([bind_bone[k], bind_pose[k] * vs[v], w])
				sum += w
		for f: Array in inf:
			f[2] /= sum
		groups.append(g)
		pts.append(inf)
	_rig = {"bones": bones, "rest": rest, "ears": ears, "groups": groups, "pts": pts}

## Поза из 10 чисел (обе стороны одинаково) → 16 углов.
static func _full(p: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(16)
	for i in 10:
		out[i] = p[i]
	# передняя лапа: из направлений в мире в повороты костей (в покое 26 / 12 / 63)
	out[4] = 26.0 - p[4] - p[0] - p[1]
	out[5] = p[4] - p[5] - 14.0
	out[6] = 51.0 + p[5] - p[6]
	for i in 6:
		out[10 + i] = out[4 + i]        # правая — те же уже пересчитанные углы, иначе локоть гнётся вперёд
	return out

static func _mix(a: PackedFloat32Array, b: PackedFloat32Array, k: float) -> PackedFloat32Array:
	for i in 16:
		a[i] = lerpf(a[i], b[i], k)
	return a

## Поза в полёте: k 0..1 (толчок → апекс → передние тянутся к земле); правые лапы чуть позже левых.
func _flight(k: float) -> PackedFloat32Array:
	var out := _key(k)
	var r := _key(k - LR_LAG * sin(clampf(k, 0.0, 1.0) * PI))
	var l := _key(k + LR_LAG * 0.5 * sin(clampf(k, 0.0, 1.0) * PI))
	for i in 6:
		out[4 + i] = l[4 + i]
		out[10 + i] = r[10 + i]
	return out

func _key(k: float) -> PackedFloat32Array:
	for i in range(1, FLIGHT.size()):
		if k <= FLIGHT[i][0]:
			var a: float = FLIGHT[i - 1][0]
			return _mix(_full(FLIGHT[i - 1][1]), _full(FLIGHT[i][1]), smoothstep(0.0, 1.0, clampf((k - a) / (FLIGHT[i][0] - a), 0.0, 1.0)))
	return _full(P_TOUCH)

## Ставит углы на кости и пересчитывает точки лап (только если поза изменилась).
func _apply_pose(e: Dictionary, p: PackedFloat32Array) -> void:
	var old: PackedFloat32Array = e.pose
	if old.size() == 16:
		var same := true
		for i in 16:
			if absf(old[i] - p[i]) > 0.05:
				same = false
				break
		if same:
			return
	e.pose = p.duplicate()
	var sk := e.skel as Skeleton3D
	var bones: PackedInt32Array = _rig.bones
	var rest: Array[Quaternion] = _rig.rest
	for i in 16:
		sk.set_bone_pose_rotation(bones[i], rest[i] * Quaternion(Vector3.RIGHT, deg_to_rad(p[i])))
	# точки лап (FK в скрипте) — только при заметной смене позы: дыхание их не двигает
	var had: PackedFloat32Array = e.pts_pose
	if had.size() == 16:
		var moved := false
		for i in 16:
			if absf(had[i] - p[i]) > 1.8:
				moved = true
				break
		if not moved:
			return
	e.pts_pose = e.pose
	e.dirty = true
	var glob := {}
	var out := PackedVector3Array()
	for inf: Array in _rig.pts:
		var v := Vector3.ZERO
		for f: Array in inf:
			var b: int = f[0]
			if not glob.has(b):
				glob[b] = sk.get_bone_global_pose(b)
			v += (glob[b] as Transform3D) * (f[1] as Vector3) * f[2]
		out.append(v)
	e.pts = out

## Уши: back — назад, spread — в стороны, yaw — поворот левого к игроку (повороты в осях модели).
func _ears(e: Dictionary, back: float, spread: float, yaw: float, sw0: float, sw1: float) -> void:
	var sk := e.skel as Skeleton3D
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var info: Array = _rig.ears[i]
		var g: Quaternion = info[2]
		var q := Basis.from_euler(Vector3(-back + (sw0 if i == 0 else sw1), yaw if i == 0 else 0.0, -s * spread)).get_rotation_quaternion()
		sk.set_bone_pose_rotation(info[0], (info[1] as Quaternion) * (g.inverse() * q * g))

## Целевая поза кадра: прыжок / шажки / сидит, поверх — столбик, умывание, еда.
func _animate(e: Dictionary, dt: float, target: PackedFloat32Array) -> void:
	var base: PackedFloat32Array = _mix(e.bpose, target, 1.0 - exp(-dt * 30.0))
	e.bpose = base
	e.col = move_toward(e.col, e.col_t, dt * 6.0)
	e.wash = move_toward(e.wash, e.wash_t, dt * 6.0)
	e.eatw = move_toward(e.eatw, e.eat_t, dt * 5.0)
	var p := base.duplicate()
	var age: float = e.age
	if e.col > 0.0:
		p = _mix(p, _full(P_COL), smoothstep(0.0, 1.0, e.col))
	if e.wash > 0.0:
		var w := _full(P_WASH)
		var rub := sin(age * 17.0)
		for i in 2:
			var o := 4 + i * 6
			var sg := 1.0 if i == 0 else -1.0
			w[o] += 11.0 * rub * sg
			w[o + 1] -= 9.0 * rub * sg
		w[2] += 6.0 * sin(age * 8.5)
		p = _mix(p, w, smoothstep(0.0, 1.0, e.wash))
	if e.eatw > 0.0:
		var t := _full(P_EAT)
		t[2] += 4.0 * sin(age * TAU * 5.5)
		p = _mix(p, t, smoothstep(0.0, 1.0, e.eatw))
	# дыхание (плечи двигаются навстречу груди — кисти не ездят)
	var br := 0.5 - 0.5 * cos(age * TAU / 2.0)
	p[1] -= 1.6 * br
	p[2] += 1.0 * br
	p[4] += 1.6 * br
	p[10] += 1.6 * br
	_apply_pose(e, p)

static func _mats() -> Array:
	if not _mesh.is_empty():
		return _mesh.m
	var src := (load("res://assets/hare.glb") as PackedScene).instantiate()
	var out := [null, null]
	for mi: MeshInstance3D in src.find_children("*", "MeshInstance3D", true, false):
		var m := mi.mesh.surface_get_material(0).duplicate() as StandardMaterial3D
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.albedo_color = Color.WHITE
		if mi.name == "eyes":
			out[1] = m
		else:
			m.roughness = 0.95
			m.metallic = 0.0
			m.metallic_specular = 0.2
			out[0] = m
	src.free()
	_mesh = {"m": out}
	return out

func _ground(p: Vector2) -> float:
	return terrain.height_at(p.x, p.y)

## Ставит зайчика так, что самая нижняя лапа ровно на земле (с наклоном по склону), плюс высота прыжка e.lift.
## Когда опорны и передние, и задние (e.plant), корпус доклоняется, чтобы никто не висел.
func _place(e: Dictionary) -> void:
	var p: Vector2 = e.pos
	var n := e.node as Node3D
	var fw := Vector2(sin(e.yaw), cos(e.yaw))
	var rt := Vector2(cos(e.yaw), -sin(e.yaw))
	var hf := _ground(p + fw * 0.2)
	var hb := _ground(p - fw * 0.2)
	var hl := _ground(p - rt * 0.15)
	var hr := _ground(p + rt * 0.15)
	var h0 := _ground(p)
	var rot := Vector3(clampf(-atan2(hf - hb, 0.4), -0.6, 0.6), e.yaw, clampf(atan2(hr - hl, 0.3), -0.45, 0.45) + e.rl)
	var body := e.body as Node3D
	var bx := body.transform
	var pts: PackedVector3Array = e.pts
	var loc := PackedVector3Array()
	loc.resize(pts.size())
	for i in pts.size():
		loc[i] = bx * (pts[i] - Vector3(0, PIV, 0))
	var groups: PackedInt32Array = _rig.groups
	var gx := (hr - hl) / 0.3
	var gf := (hf - hb) / 0.4
	var req := [0.0, 0.0, 0.0, 0.0, 0.0]
	var z := [0.0, 0.0, 0.0, 0.0, 0.0]
	var pitch0 := rot.x
	for pass_n in 5:
		var basis := Basis.from_euler(rot)
		var low := [INF, INF, INF, INF, INF]
		var at := [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
		for i in loc.size():
			var w := basis * loc[i]
			var g := groups[i]
			var v := w.y - gx * (w.x * rt.x + w.z * rt.y) - gf * (w.x * fw.x + w.z * fw.y)
			if v < low[g]:
				low[g] = v
				at[g] = w
				z[g] = loc[i].z
		for g in 5:
			var w: Vector3 = at[g]
			req[g] = _ground(p + Vector2(w.x, w.z)) - w.y
		if pass_n == 4 or e.plant <= 0.0:
			break
		var rf := maxf(req[2], req[3])
		var rh := maxf(req[0], req[1])
		var dz := maxf(0.08, (z[2] if req[2] > req[3] else z[3]) - (z[0] if req[0] > req[1] else z[1]))
		var was := rot.x
		rot.x = clampf(rot.x + atan2(rh - rf + e.off, dz) * e.plant, pitch0 - 0.5, pitch0 + 0.5)
		if absf(rot.x - was) < 0.008:
			break
	req[4] -= 0.025            # брюшко и пушистый бок могут чуть утонуть в снегу, чтобы лапы не висели
	var y := -INF
	for g in 5:
		y = maxf(y, req[g])
	if y < h0 - 0.3:
		y = h0
	e.dirty = false
	e.at_p = p
	e.at_yaw = e.yaw
	n.rotation = rot
	n.position = Vector3(p.x, y - 0.004 + e.lift, p.y)

# ---------- кормление: ягоду надо бросить (Q) рядом с зайчиком ----------
func _is_host() -> bool:
	return not Net.active or Net.is_host

## Зайчик съел брошенную ягоду (решает хост); остальные узнают из события.
func _host_fed(key: Vector2i, at: Vector3) -> void:
	if fed.has(key):
		return
	fed[key] = true
	for e: Dictionary in list:
		if e.key == key and not e.fed:
			_start_guide(e)
	if Net.active:
		Net.send_event("bny_fed", [key.x, key.y, at.x, at.z], 0)

func _on_event(_from: int, kind: String, d: Variant) -> void:
	if kind == "bny_fed":
		var key := Vector2i(int(d[0]), int(d[1]))
		fed[key] = true
		_eat_near(Vector3(d[2], 0, d[3]))
		for e: Dictionary in list:
			if e.key == key and not e.fed:
				_start_guide(e)

func _eat_near(at: Vector3) -> void:
	var bs: Node3D = main.berries
	for id in bs.loose.size():
		var it: Array = bs.loose[id]
		if not it[2] and Vector2(it[0].x - at.x, it[0].z - at.z).length() < 0.6:
			bs.take_loose(id)

func _mark_fed(e: Dictionary) -> void:
	e.fed = true

func _start_guide(e: Dictionary) -> void:
	_mark_fed(e)
	var c := Vector2.ZERO
	for s: Vector2 in e.sticks:
		c += s
	c /= e.sticks.size()
	var home: Vector2 = e.home
	var dest: Vector2 = c + (home - c).normalized() * 2.6        # встаёт перед охапкой, со стороны, откуда пришёл
	for k in 24:
		if not _blocked(e, dest, 0.7):
			break
		dest = c + (home - c).normalized().rotated(k * 0.45 * (1.0 if k % 2 == 0 else -1.0)) * (2.6 + k * 0.12)
	e.dest = dest
	e.state = JOY                    # радостные прыжки, потом ведёт
	e.joy = 0.0
	e.wait = 0.0
	e.hops = []
	e.stuck = 0

func _give_sticks(e: Dictionary) -> void:
	if e.gave:
		return
	e.gave = true
	var loc: int = e.loc
	for s: Vector2 in e.sticks:
		fuel.add_at(s, loc)

# ---------- жизнь ----------
func _nearest(p: Vector2) -> Array:
	var best: Node3D = null
	var bd := INF
	for h: Node3D in main.people():
		if not is_instance_valid(h):
			continue
		var d := Vector2(h.global_position.x, h.global_position.z).distance_to(p)
		if d < bd:
			bd = d
			best = h
	return [best, bd]

func _process(dt: float) -> void:
	if list.is_empty() or main == null or main.hero == null:
		return
	for e: Dictionary in list:
		if not is_instance_valid(e.node):
			continue
		var near := _nearest(e.pos)
		var node := e.node as Node3D
		node.visible = near[1] < SEE_FAR
		if near[1] > ACT_R and e.state == SIT:
			continue
		_tick(e, dt, near[0], near[1])

func _tick(e: Dictionary, dt: float, hero: Node3D, dist: float) -> void:
	var pos: Vector2 = e.pos
	var hp := Vector2(hero.global_position.x, hero.global_position.z) if hero else pos
	e.hp = hp
	e.cool = maxf(0.0, e.cool - dt)
	e.age += dt
	var age: float = e.age
	# поза по умолчанию (состояния меняют её); дыхание — костями в _animate
	e.sy = 1.0
	e.sx = 1.0
	e.sz = 1.0
	e.pit = 0.0              # + нос вверх, − нос вниз
	e.lk = 0.0               # поворот головы/корпуса без поворота корня
	e.rl = 0.0
	e.lift = 0.0
	e.eft = 0.0              # уши назад (полёт)
	e.boost = false          # уши торчком
	e.col_t = 0.0
	e.wash_t = 0.0
	e.eat_t = 0.0
	e.plant = 1.0            # опора и на передние, и на задние
	e.off = 0.0              # насколько задние выше земли, когда передние уже коснулись
	e.target = _full(P_SIT)
	# вздрагивание, если игрок быстро приблизился
	e.flinch_cd = maxf(0.0, e.flinch_cd - dt)
	var spd: float = (e.last_d - dist) / maxf(dt, 0.001)
	e.last_d = dist
	if spd > 4.0 and spd < 60.0 and dist < 16.0 and e.flinch_cd <= 0.0 and (e.state == SIT or e.state == WAIT):
		e.flinch = 0.1
		e.flinch_cd = 1.5
	e.flinch = maxf(0.0, e.flinch - dt)
	if e.state != SIT:
		e.idle_k = -1
	match e.state:
		SIT:
			_sit(e, dt, hero, hp, dist)
		HOP:
			_hop(e, dt)
		GUIDE:
			_guide(e, dt, hp, dist)
		WAIT:
			_wait(e, dt, hp, dist)
		BACK:
			_back(e, dt)
		COME:
			_come(e, dt, hero, dist)
		EAT:
			_eat(e, dt)
		JOY:
			_joy(e, dt)
	if e.flinch > 0.0:
		e.sy -= 0.08 * sin(e.flinch / 0.1 * PI)
		e.boost = true
	# носик: у модели нет отдельного узла — лёгкое подёргивание корпуса, когда рядом кто-то
	if e.state != HOP and e.state != JOY and e.ear_k > 0.3:
		e.pit += sin(age * 45.0) * 0.015
	# уши: расслаблены (назад ~50°), пока никого нет; торчком и крутятся, когда рядом кто-то (реакция быстрая)
	e.ear_t -= dt
	var alert: float = clampf(1.0 - (dist - 4.0) / 14.0, 0.0, 1.0)
	e.ear_k = lerpf(e.ear_k, alert, minf(1.0, dt * 12.0))
	if e.boost:
		e.ear_k = 1.0
	if e.ear_t < 0.0:
		e.ear_t = randf_range(0.8, 3.0) * lerpf(1.0, 0.3, alert)
		e.twitch = 0.35
	e.twitch = maxf(0.0, e.get("twitch", 0.0) - dt)
	e.ef = move_toward(e.ef, e.eft, dt * 2.1)       # возврат вперёд за ~0.12 с после приземления
	var b := e.body as Node3D
	b.scale = Vector3(e.sx, e.sy, e.sz)
	b.position.y = PIV * e.sy
	b.rotation = Vector3(-e.pit, e.lk, 0.0)
	if dist > BONE_R:
		# далеко: кости не считаем, застывшая поза «сидит»
		e.bpose = _full(P_SIT)
		e.col = 0.0
		e.wash = 0.0
		e.eatw = 0.0
		if not e.get("far", false):
			e.far = true
			_apply_pose(e, _full(P_SIT))
			b.scale = Vector3.ONE
			b.position.y = PIV
			b.rotation = Vector3.ZERO
			e.pts_pose = PackedFloat32Array()
			e.pose = PackedFloat32Array()
			_apply_pose(e, _full(P_SIT))
			_place(e)
		elif e.state != SIT:
			_place(e)
		return
	e.far = false
	_animate(e, minf(dt, 0.05), e.target)
	var twitch: float = sin(e.twitch * 40.0) * 0.22 * (e.twitch / 0.35)
	if e.state == JOY:
		_ears(e, 0.1 + e.ef - sin(age * 30.0) * 0.3, -0.32, 0.0, 0.0, sin(age * 30.0 + 1.0) * 0.3 - sin(age * 30.0) * 0.3)
	else:
		var back: float = lerpf(0.9, 0.0, e.ear_k) + e.ef
		var diff := wrapf(atan2(hp.x - pos.x, hp.y - pos.y) - e.yaw, -PI, PI)
		# ухо 0 следит за игроком, ухо 1 живёт само (разные частоты)
		_ears(e, back, lerpf(0.3, 0.18, e.ear_k), clampf(diff, -0.5, 0.5) * 0.5 * e.ear_k,
			twitch + sin(age * 4.2) * 0.10 * e.ear_k, -twitch * 0.5 + sin(age * 5.9 + 2.0) * 0.14 * e.ear_k)
	# сидит на месте и лапы не двигались — заново на землю не сажаем
	if e.state != SIT or e.dirty or e.pos != e.at_p or absf(wrapf(e.yaw - e.at_yaw, -PI, PI)) > 0.02:
		_place(e)

func _face(e: Dictionary, to: Vector2, dt: float, rate := 6.0) -> void:
	var p: Vector2 = e.pos
	var d := to - p
	if d.length() < 0.05:
		return
	var want := atan2(d.x, d.y)
	e.yaw = lerp_angle(e.yaw, want, minf(1.0, dt * rate))

## Покой раз в 4–9 с: столбик, умывание (3 кивка), оглядывание головой.
func _idle(e: Dictionary, dt: float) -> void:
	if e.idle_k < 0:
		e.idle_n -= dt
		if e.idle_n <= 0.0:
			e.idle_k = randi() % 3
			e.idle_c = 0.0
			e.idle_d = [randf_range(1.2, 2.0), 1.7, 1.2][e.idle_k]
			e.idle_s = 1.0 if randf() < 0.5 else -1.0
		return
	e.idle_c += dt
	var c: float = e.idle_c
	var d: float = e.idle_d
	match e.idle_k:
		0:
			var w := clampf(minf(c / 0.2, (d - c) / 0.25), 0.0, 1.0)
			e.col_t = w
			e.plant = 1.0 - w
			e.boost = true
		1:
			if c < d - 0.2:
				e.wash_t = 1.0
				e.plant = 0.0
		2:
			var w2 := 0.0
			if c < 0.25:
				w2 = c / 0.25
			elif c < 0.65:
				w2 = 1.0
			else:
				w2 = clampf(1.0 - (c - 0.65) / 0.3, 0.0, 1.0)
			e.lk = 0.6 * e.idle_s * w2
			e.boost = true
	if c >= d:
		e.idle_k = -1
		e.idle_n = randf_range(4.0, 9.0)

## Пауза между сериями хопов: столбик, оглядывается (COME — принюхивается к ягоде).
func _pause(e: Dictionary, dt: float, face: Vector2, sniff: bool) -> void:
	e.pause -= dt
	e.prev_chain = false
	var el: float = e.pause_max - e.pause
	var w := clampf(minf(el / 0.15, e.pause / 0.15), 0.0, 1.0)
	e.boost = true
	if sniff:
		e.pit = 0.2 * w + sin(e.age * 40.0) * 0.04 * w
		_face(e, face, dt, 8.0)
	else:
		e.col_t = w
		e.plant = 1.0 - w
		_face(e, face, dt, 8.0)

func _sit(e: Dictionary, dt: float, hero: Node3D, hp: Vector2, dist: float) -> void:
	var pos: Vector2 = e.pos
	_idle(e, dt)
	if hero != null and dist < 18.0:
		_face(e, hp, dt, 3.0)
	if e.fed or hero == null or e.cool > 0.0:
		return
	var bi := _berry_near(e)
	if bi >= 0 and dist >= TOO_NEAR:
		e.berry = bi
		e.ate = false
		e.state = COME
		return
	if dist < SCARE_R:
		# нервно отпрыгивает недалеко от своего места
		var away := (pos - hp).normalized()
		for k in 6:
			var ang := (randf() - 0.5) * 1.6 + (k * 0.5 if k > 2 else 0.0)
			var to: Vector2 = pos + away.rotated(ang) * randf_range(2.0, 3.5)
			if to.distance_to(e.home) < LEASH and terrain.normal_at(to.x, to.y).y > 0.85 and _path_free(e, pos, to):
				e.ser = 0
				_go(e, to)
				e.state = HOP
				e.after = SIT
				e.cool = 1.2
				e.idle_k = -1
				return

func _berry_near(e: Dictionary) -> int:
	var bs: Node3D = main.berries
	var best := -1
	var bd := BERRY_SEE
	var pos: Vector2 = e.pos
	for i in bs.loose.size():
		var it: Array = bs.loose[i]
		if it[2]:
			continue
		var d := Vector2(it[0].x, it[0].z).distance_to(pos)
		if d < bd:
			bd = d
			best = i
	return best

func _come(e: Dictionary, dt: float, hero: Node3D, dist: float) -> void:
	var bs: Node3D = main.berries
	var id: int = e.berry
	if id >= bs.loose.size() or bs.loose[id][2] or dist < TOO_NEAR:
		e.state = SIT
		e.cool = 1.0
		return
	var at := Vector2(bs.loose[id][0].x, bs.loose[id][0].z)
	e.after = COME
	var pos: Vector2 = e.pos
	var d := pos.distance_to(at)
	if e.pause > 0.0:
		_pause(e, dt, at, true)
		return
	if d < 0.36:
		e.state = EAT
		e.wait = 0.0
		e.ate = false
		e.prev_chain = false
		return
	# осторожно: прыжок, пауза с принюхиванием, последние шаги — перебирая лапками, вплотную (0.4 м) к ягоде
	e.cool = 0.0
	var tgt := at + (pos - at).normalized() * 0.32
	if d <= 1.5:
		if _blocked(e, tgt, 0.0):
			e.state = SIT       # вплотную не подойти: оставляет ягоду
			e.cool = 4.0
		else:
			_walk(e, dt, at, tgt)
		return
	if _step_to(e, at + (pos - at).normalized() * 0.95, -1.0, 0.15, true) and d > 1.6:
		e.state = SIT           # не добраться (ствол/камень): оставляет ягоду
		e.cool = 4.0

## Мелкие шажки: передние переступают по очереди, задние подтягиваются вместе.
func _walk(e: Dictionary, dt: float, at: Vector2, tgt: Vector2) -> void:
	dt = minf(dt, 0.05)
	_face(e, at, dt, 8.0)
	e.wp = fposmod(e.wp + dt * 2.6, 1.0)
	var ph: float = e.wp
	var pos: Vector2 = e.pos
	var pull := maxf(0.0, sin((ph - 0.5) * TAU))
	e.pos = pos.move_toward(tgt, dt * 0.62 * (0.6 + 1.2 * pull))
	var p := _full(P_SIT)
	for i in 2:
		var o := 4 + i * 6
		var u := fposmod(ph - i * 0.3, 1.0)
		var up := maxf(0.0, sin(u * TAU * 1.0)) if u < 0.5 else 0.0
		var down := sin((u - 0.5) * TAU) if u >= 0.5 else 0.0
		p[o] = 21.0 * up - 8.0 * down       # локоть назад, кисть свисает вниз-назад
		p[o + 1] = -59.0 * up
		p[o + 2] = 91.0 * up
		var h := maxf(0.0, sin((ph - 0.5 - i * 0.1) * TAU))
		p[o + 3] = -20.0 * h
		p[o + 4] = 24.0 * h
		p[o + 5] = -4.0 * h + 18.0 * maxf(0.0, sin((ph - 0.35 - i * 0.1) * TAU)) * (1.0 - h)
	p[0] = 5.0 * pull
	p[2] = 6.0 - 4.0 * pull
	e.target = p
	e.lift = 0.012 * pull
	if (e.pos as Vector2).distance_to(tgt) < 0.03:
		e.state = EAT
		e.wait = 0.0
		e.ate = false
		e.prev_chain = false

func _eat(e: Dictionary, dt: float) -> void:
	dt = minf(dt, 0.05)
	e.wait += dt
	var w: float = e.wait
	var bs: Node3D = main.berries
	var id: int = e.berry
	var at := Vector2(e.pos.x, e.pos.y)
	if id < bs.loose.size():
		at = Vector2(bs.loose[id][0].x, bs.loose[id][0].z)
	_face(e, at, dt, 14.0)
	if not e.ate:
		e.eat_t = 1.0                              # передние на земле, голова вниз, жуёт мелко и часто
		if id < bs.loose.size() and not bs.loose[id][2] and w > 1.0 and _is_host():
			e.ate_at = bs.loose[id][0]
			bs.take_loose(id)                         # ягода исчезает в пике наклона
			e.ate = true
			e.ate_t = w
		elif w > 6.0 or (id < bs.loose.size() and bs.loose[id][2] and w > 1.4 and not e.fed):
			e.state = SIT
			e.cool = 2.0
	else:
		var u: float = w - e.ate_t
		e.col_t = 0.4 if u > 0.05 else 0.0                          # голова вверх, замер, радость
		e.plant = 0.3
		if u > 0.35:
			e.ate = false
			_host_fed(e.key, e.ate_at)
			if e.state == EAT:
				e.state = SIT

func _go(e: Dictionary, to: Vector2) -> void:
	var from: Vector2 = e.pos
	e.hop_from = from
	e.hop_to = to
	e.hop_len = from.distance_to(to)
	e.hop_yaw = atan2(to.x - from.x, to.y - from.y)
	e.hph_t = 0.0
	# угол больше 30° — сперва поворот на месте
	e.hph = 0 if absf(wrapf(e.hop_yaw - e.yaw, -PI, PI)) > 0.52 else 1
	e.chain = e.ser > 0
	e.pre_dur = 0.06 if e.prev_chain else 0.12

## Радость после угощения: замер, 3 прыжка с касанием земли, бинк в апексе, поворот к цели.
func _joy(e: Dictionary, dt: float) -> void:
	dt = minf(dt, 0.05)
	if e.joy == 0.0:
		var pp: Vector2 = e.pos
		var to: Vector2 = e.dest
		e.joy_y0 = e.yaw
		e.joy_tot = wrapf(atan2(to.x - pp.x, to.y - pp.y) - e.yaw, PI * 0.5, TAU + PI * 0.5)
	e.joy += dt
	var t: float = e.joy
	e.boost = true
	e.yaw = e.joy_y0 + e.joy_tot * smoothstep(0.0, 1.0, clampf((t - 0.15) / 1.65, 0.0, 1.0))
	if t >= 0.15:
		var tj := t - 0.15
		var idx := mini(2, int(tj / 0.55))
		var u := tj - idx * 0.55
		var hh: float = 0.42 * [1.0, 0.78, 0.55][idx]
		var sg := 1.0 if idx % 2 == 0 else -1.0
		var bink := sin(clampf((u - 0.2) / 0.16, 0.0, 1.0) * PI)
		if u < 0.08:
			var c := u / 0.08
			e.sy = 1.0 - 0.04 * c
			e.target = _full(P_CROUCH)
		elif u < 0.43:
			var k := (u - 0.08) / 0.35
			if u < 0.28:
				var r := (u - 0.08) / 0.2
				e.lift = hh * (1.0 - (1.0 - r) * (1.0 - r))
			else:
				var f := (u - 0.28) / 0.15
				e.lift = hh * (1.0 - f * f)
				e.eft = 0.25
			e.target = _flight(k)
			e.pit = 0.2 * sg * bink
			e.rl = 0.25 * sg * bink
			e.plant = clampf((k - 0.75) / 0.2, 0.0, 1.0)
			e.off = 0.03 * e.plant
		else:
			var lu := minf(1.0, (u - 0.43) / 0.12)
			var d := 1.0 - lu
			var sp := d * cos(lu * PI * 1.1)
			e.sy = 1.0 - 0.05 * sp
			e.sz = 1.0 + 0.03 * sp
			e.target = _full(P_LAND)
			e.off = 0.03 * d
	if t >= 1.8:
		e.yaw = e.joy_y0 + e.joy_tot
		e.joy = 0.0
		e.prev_chain = false
		e.state = GUIDE
		e.after = GUIDE

## Прыжок по фазам: поворот на месте → присед → полёт (парабола, вытяжка) → приземление (пружина).
func _hop(e: Dictionary, dt: float) -> void:
	dt = minf(dt, 0.05)
	var L: float = e.hop_len
	var T := 0.26 + 0.05 * L
	var hh := minf(0.4, 0.10 + 0.10 * L)
	e.hph_t += dt
	var t: float = e.hph_t
	match e.hph:
		0:
			e.yaw = lerp_angle(e.yaw, e.hop_yaw, minf(1.0, dt * 14.0))
			if absf(wrapf(e.hop_yaw - e.yaw, -PI, PI)) < 0.1 or t > 0.2:
				e.hph = 1
				e.hph_t = 0.0
		1:
			e.yaw = lerp_angle(e.yaw, e.hop_yaw, minf(1.0, dt * 14.0))
			var u := minf(1.0, t / e.pre_dur)
			e.sy = 1.0 - 0.04 * u
			e.target = _full(P_CROUCH)
			if t >= e.pre_dur:
				e.hph = 2
				e.hph_t = 0.0
				e.hn += 1
				e.yaw = e.hop_yaw
		2:
			var k := minf(1.0, t / T)
			var a: Vector2 = e.hop_from
			var b: Vector2 = e.hop_to
			e.yaw = e.hop_yaw
			e.pos = a.lerp(b, k)
			var kk := pow(k, 0.868)                    # апекс при k ≈ 0.45
			e.lift = 4.0 * kk * (1.0 - kk) * hh
			var sn := sin(k * PI)
			e.sz = 1.0 + 0.03 * sn
			e.target = _flight(k)
			e.plant = clampf((k - 0.75) / 0.2, 0.0, 1.0) if k > 0.5 else 0.0
			e.off = 0.035 * e.plant
			e.eft = 0.25 * minf(1.0, sn * 3.0)
			if k >= 1.0:
				e.pos = b
				e.hph = 3
				e.hph_t = 0.0
		3:
			var ld := 0.08 if e.chain else 0.14
			var u := minf(1.0, t / ld)
			var d := 1.0 - u
			var sp := d * cos(u * PI * 1.1)           # пружина с лёгким перебросом
			e.sy = 1.0 - 0.05 * sp
			e.sz = 1.0 + 0.03 * sp
			e.target = _full(P_LAND)
			e.off = 0.035 * maxf(0.0, 1.0 - u * 1.8)      # задние догоняют
			if t >= ld:
				e.state = e.get("after", SIT)
				e.prev_chain = e.chain
				if not e.chain and e.state != SIT:
					var far := 2.5 if (e.hp as Vector2).distance_to(e.pos) > 9.0 else 1.0
					e.pause = randf_range(0.4, 0.8) if e.state == COME else (randf_range(0.4, 0.8) if e.state == GUIDE else randf_range(0.5, 1.2)) * far
					e.pause_max = e.pause

## Занято ли место (ствол, камень, куст, трещина, стена) с запасом m.
func _blocked(e: Dictionary, p: Vector2, m: float) -> bool:
	for o: Array in e.obs:
		if p.distance_to(o[0]) < o[1] + m:
			return true
	return terrain.near_crevasse(p.x, p.y, 1.0) or terrain.in_wall(p.x, p.y, 1.5) or terrain.in_tunnel(p.x, p.y, 1.0) or terrain.normal_at(p.x, p.y).y < 0.7

func _path_free(e: Dictionary, a: Vector2, b: Vector2) -> bool:
	for t in [0.34, 0.67, 1.0]:
		if _blocked(e, a.lerp(b, t), 0.55):
			return false
	return (e.hp as Vector2).distance_to(b) > 1.0

## Один прыжок к точке ходьбы с обходом препятствий; true — дошёл (или упёрся и сдался).
## Серии по 2–4 хопа 1.3–2.0 м (single — один хоп), после серии — пауза.
func _step_to(e: Dictionary, to: Vector2, max_hop := -1.0, reach := 0.8, single := false, lo := 1.3, hi := 2.0) -> bool:
	var pos: Vector2 = e.pos
	var d := to.distance_to(pos)
	if d < reach:
		e.stuck = 0
		return true
	var dir := (to - pos) / d
	var sd: float = e.side
	var hl: float = max_hop if max_hop > 0.0 else randf_range(lo, hi)
	for hop in [minf(d, hl), minf(d, hl) * 0.55]:
		for ang in [0.0, 0.45 * sd, -0.45 * sd, 0.9 * sd, -0.9 * sd, 1.5 * sd, -1.5 * sd]:
			var nxt: Vector2 = pos + dir.rotated(ang) * hop
			if _path_free(e, pos, nxt):
				if ang != 0.0:
					e.side = signf(ang)
				e.stuck = 0
				var s: int = 1 if single else (e.ser if e.ser > 0 else randi_range(2, 4))
				e.ser = s - 1
				_go(e, nxt)
				e.state = HOP
				return false
	e.stuck += 1
	if e.stuck > 4:
		e.stuck = 0
		return true
	return false

func _guide(e: Dictionary, dt: float, hp: Vector2, dist: float) -> void:
	e.after = GUIDE
	if e.pause > 0.0:
		_pause(e, dt, hp, false)
		return
	if dist > 13.0:
		# игрок отстал: встаёт столбиком, голова на игроке
		e.col_t = 1.0
		e.plant = 0.0
		e.boost = true
		_face(e, hp, dt, 8.0)
		return
	if not e.gave and (e.pos as Vector2).distance_to(e.dest) < 6.0:
		_give_sticks(e)          # охапки уже лежат за сосной, когда зайчик подходит
	if _step_to(e, e.dest, -1.0, 0.8, false, 2.0, 3.0):
		e.state = WAIT
		e.wait = 0.0

func _wait(e: Dictionary, dt: float, hp: Vector2, dist: float) -> void:
	e.wait += dt
	e.col_t = 0.7
	e.plant = 0.0
	e.boost = true
	_face(e, hp, dt, 5.0)
	if not e.gave and (dist < 9.0 or e.wait > 30.0) and e.wait > 1.0:
		_give_sticks(e)
		e.wait = 1.0
	if e.gave and e.wait > 3.5:
		e.state = BACK

func _back(e: Dictionary, dt: float) -> void:
	e.after = BACK
	if e.pause > 0.0:
		_pause(e, dt, e.hp, false)
		return
	if _step_to(e, e.home, -1.0, 0.8, false, 2.0, 3.0):
		e.state = SIT
		e.cool = 99.0

# ---------- сохранение ----------
func state() -> Array:
	var out := []
	for k: Vector2i in fed:
		out.append([k.x, k.y])
	return out

func restore(d: Array) -> void:
	for k in d:
		fed[Vector2i(int(k[0]), int(k[1]))] = true
	for e: Dictionary in list:
		if fed.has(e.key) and not e.fed:
			_mark_fed(e)
			_give_sticks(e)
			e.state = SIT

func drop(loc: int) -> void:
	for e: Dictionary in list:
		if e.loc == loc and is_instance_valid(e.node):
			(e.node as Node3D).queue_free()
