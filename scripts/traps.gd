extends Node3D
## Капканы охотников в Снежном лесу (решено 18.12.2026). Раскладка — по зерну и плитке (как ветки, fuel.gd): у всех игроков одинаково.
## Больше половины стоят у приманок (рюкзаки, ветки, кусты с ягодами, узкие места между соснами), остальные — на проходимой земле.
## До щелчка видна только кромка дуги, пара зубьев и редкий блик; цепь, колышек и петля скрыты под снегом и выскакивают при щелчке.
## Сеть: срабатывание решает хост (событие tr_snap), освобождение шлёт хозяин зажатого через хоста (tr_open), «tr_sync» — для вошедших позже.
## Позже вокруг брошенных лагерей: camp_traps(центр, число, радиус) → список мест (хук для лагерей), кладётся через add_at.

const Look := preload("res://scripts/trap_look.gd")

# ---------- настройка (подгонялась расчётом tools/traptest.gd --trapstat) ----------
const TRAP_DMG := 5.0              # один раз при щелчке; пока зажат — урона нет, только холод
const PER_LOC := 250               # сколько всего капканов на Снежный лес (примерно)
const BAIT_PACK := 1.0             # шанс капкана у рюкзака
const BAIT_FUEL := 0.8            # у охапки веток
const BAIT_BERRY := 0.85           # у куста с ягодами
const GAP_PER_LOC := 60            # в узких местах между соснами
const RAND_PER_LOC := 65           # просто на проходимой земле
const MIN_GAP := 4.0               # не ближе друг к другу
const TILE_MARGIN := 2.0           # от края плитки (соседняя плитка раскладывает свои сама)
const TUNNEL_CLEAR := 16.0         # не у выхода из прохода в стене
const TRIG_R := 0.5                # наступил: ступня ближе этого к центру тарелочки
const FOOT_X := 0.17               # ступни героя от оси тела
const FRIEND_S := 2.5              # друг держит E столько секунд
const PRESS_GAIN := 0.06           # один: каждое нажатие Пробела (hero.gd TRAP_PRESS)
const DECAY := 0.04                # откат в секунду, если не жмёт
const SEE_FAR := 32.0              # дальше — не строим узел
const HEAR_R := 25.0               # щелчок слышно друзьям
const GLINT_R := 14.0
const TRUNK_K := 0.25              # радиус ствола ≈ масштаб × это
const CHAIN_LEN := 0.6

const SND_SNAP := preload("res://assets/sounds/trap_snap1.ogg")      # единственный звук капкана: щелчок (CC0)

class Tr:
	var id := 0
	var x := 0.0
	var z := 0.0
	var y := 0.0
	var yaw := 0.0
	var mound := 0
	var tree := false
	var tx := 0.0                   # ствол: центр и радиус
	var tz := 0.0
	var tr_ := 0.0
	var bait := Vector2.INF         # у какой приманки (для расчёта частоты)
	var ang := 0.0                  # куда колышек
	var why := ""
	var loc := 0
	var sprung := false
	var open := false
	var victim: CharacterBody3D
	var node: Node3D
	var mound_mi: MeshInstance3D
	var chain: MultiMeshInstance3D
	var anchor_nodes: Array = []
	var jaw := 0.0                  # 0 — раскрыт, 1 — на ноге
	var jaw_to := 0.0
	var age := 0.0                  # с щелчка
	var lift := 0.0
	var anchor := Vector3.INF
	var tight := 0.0
	var nrm := Vector3.UP
	var last_k := 0.0
	var ctr := Vector3.ZERO         # где стоит сейчас (после щелчка — под ступнёй)

var terrain: Node3D
var main: Node3D
var traps: Array[Tr] = []
var by_id := {}
var grid := {}
var gone := {}                      # id → true: сработавшие (сохранение)
var built: Array[Tr] = []
var active: Array[Tr] = []          # анимируются: свежие и с жертвой
var is_host := true
var stats := {}
var _t := 0.0
var _scan := 0.0
var _glint_t := 0.0
var _vig: ColorRect
var _vig_k := 0.0
var _dust_mat: StandardMaterial3D
var _spark_mat: StandardMaterial3D
var _dust_mesh: Mesh
var _trod_mesh: Mesh
var _trod_mat: ShaderMaterial

func setup(m: Node3D, tr: Node3D) -> void:
	main = m
	terrain = tr
	process_priority = 100         # после героя: узел капкана ставится по свежей ступне
	is_host = (not Net.active) or Net.is_host
	if Net.active:
		Net.event_in.connect(_on_event)
		Net.roster_changed.connect(_sync_all)
	_dust_mat = StandardMaterial3D.new()
	_dust_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_dust_mat.vertex_color_use_as_albedo = true
	_dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_dust_mat.albedo_color = Color(0.93, 0.96, 1.0, 0.9)
	_spark_mat = StandardMaterial3D.new()
	_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_spark_mat.albedo_color = Color(1.0, 0.86, 0.5)
	var sm := SphereMesh.new()
	sm.radius = 0.04
	sm.height = 0.08
	sm.radial_segments = 6
	sm.rings = 3
	_dust_mesh = sm
	var pm := PlaneMesh.new()
	pm.size = Vector2(1.0, 1.0)
	_trod_mesh = pm
	var tsh := Shader.new()
	tsh.code = "shader_type spatial;\nrender_mode blend_mix, depth_draw_never, cull_disabled;\nvoid fragment() {\n\tvec2 u = UV - 0.5;\n\tfloat r = length(u) * 2.0;\n\tfloat n = sin(atan(u.y, u.x) * 5.0) * 0.05 + sin(atan(u.y, u.x) * 11.0 + 1.0) * 0.03;\n\tfloat a = smoothstep(0.98 + n, 0.55 + n, r);\n\tALBEDO = mix(vec3(0.66, 0.73, 0.85), vec3(0.78, 0.84, 0.93), smoothstep(0.2, 0.9, r));\n\tROUGHNESS = 1.0;\n\tALPHA = a * 0.35;\n}\n"
	var icl := CanvasLayer.new()
	icl.layer = 27
	add_child(icl)
	var ico := preload("res://scripts/hud_trap.gd").new()
	ico.main = main
	icl.add_child(ico)
	_trod_mat = ShaderMaterial.new()
	_trod_mat.shader = tsh

static func make_id(x: float, z: float) -> int:
	return (roundi(x * 4.0) + 20000) * 100000 + (roundi(z * 4.0) + 40000)

# ---------- раскладка (в потоке) ----------
## Капканы на плитке t Снежного леса. nature — деревья плитки; fuel_spots — охапки веток; berry_xfs — кусты с ягодами; packs — места рюкзаков локации.
func plan_tile(loc: int, t: int, nature: Array, fuel_spots: Array, berry_xfs: Array, packs: Array) -> Array:
	var out := []
	if not terrain.is_snow_forest(loc):
		return out
	var r := RandomNumberGenerator.new()
	r.seed = hash([7771, loc, t, terrain.world_seed])
	var share := 0.0
	for q: int in terrain.NTX * terrain.NTZ:
		if terrain.tile_locs[q].has(loc):
			share += 1.0
	share = maxf(1.0, share)
	var org: Vector2 = terrain.tile_org(t)
	var rect := Rect2(org, Vector2.ONE * terrain.TILE_M)
	var inner := rect.grow(-TILE_MARGIN)
	var grid_t := {}                # клетка 8 м → [[точка, радиус, ствол ли, масштаб], ...]
	var pines := []
	for q in nature:
		var path: String = q[0]
		if "Bush" in path:
			continue
		var is_rock := "Rock" in path
		for xf: Transform3D in q[1]:
			var s := xf.basis.x.length()
			var p := Vector2(xf.origin.x, xf.origin.z)
			var rad := s * (1.2 if is_rock else TRUNK_K)
			var c := Vector2i((p / 8.0).floor())
			if not grid_t.has(c):
				grid_t[c] = []
			grid_t[c].append([p, rad, not is_rock])
			if not is_rock and q[6] == "snow":
				pines.append([p, rad])
	var taken := []
	# приманки
	var cand := []
	for pk: Array in packs:
		var p: Vector2 = pk[0]
		if inner.has_point(p) and r.randf() < BAIT_PACK:
			cand.append([p + Vector2.from_angle(r.randf() * TAU) * r.randf_range(2.2, 4.2), "рюкзак", p])
	for p: Vector2 in fuel_spots:
		if inner.has_point(p) and r.randf() < BAIT_FUEL:
			cand.append([p + Vector2.from_angle(r.randf() * TAU) * r.randf_range(1.8, 3.6), "ветки", p])
	for xf: Transform3D in berry_xfs:
		var p := Vector2(xf.origin.x, xf.origin.z)
		if inner.has_point(p) and r.randf() < BAIT_BERRY:
			cand.append([p + Vector2.from_angle(r.randf() * TAU) * (xf.basis.x.length() * 1.2 + r.randf_range(1.2, 2.6)), "ягоды", p])
	# узкие места между соснами: середина между двумя стволами с просветом 1,3–3,2 м
	var want_gap := GAP_PER_LOC / share
	var gaps := int(want_gap) + (1 if r.randf() < want_gap - int(want_gap) else 0)
	var tries := 0
	var got := 0
	while got < gaps and tries < gaps * 60 and pines.size() > 1:
		tries += 1
		var a: Array = pines[r.randi() % pines.size()]
		var c0 := Vector2i((a[0] / 8.0).floor())
		var nb := []
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				for o: Array in grid_t.get(c0 + Vector2i(dx, dy), []):
					if o[2] and o[0] != a[0]:
						var gap: float = (o[0] as Vector2).distance_to(a[0]) - o[1] - a[1]
						if gap > 1.3 and gap < 3.2:
							nb.append(o)
		if nb.is_empty():
			continue
		var b: Array = nb[r.randi() % nb.size()]
		var mid: Vector2 = ((a[0] as Vector2) + (b[0] as Vector2)) * 0.5
		if inner.has_point(mid):
			cand.append([mid, "между соснами", mid])
			got += 1
	var want_rand := RAND_PER_LOC / share
	var rn := int(want_rand) + (1 if r.randf() < want_rand - int(want_rand) else 0)
	for i in rn * 3:
		cand.append([Vector2(r.randf_range(inner.position.x, inner.end.x), r.randf_range(inner.position.y, inner.end.y)), "земля", Vector2.INF])
	var rand_left := rn
	for c: Array in cand:
		var why: String = c[1]
		if why == "земля":
			if rand_left <= 0:
				continue
		var p: Vector2 = c[0]
		if not _free(p, taken, grid_t, inner, loc):
			continue
		var spec := {"x": p.x, "z": p.y, "why": why, "yaw": r.randf() * TAU, "ang": r.randf() * TAU, "bait": c[2]}
		var rk := r.randf()
		spec["mound"] = 0 if rk < 0.6 else (1 if rk < 0.9 else 2)
		# цепь к стволу, если рядом есть дерево: капкан ставится у ствола с натяжением цепи
		if r.randf() < 0.4:
			var best: Array = []
			var bd := 4.0
			var c1 := Vector2i((p / 8.0).floor())
			for dx in range(-1, 2):
				for dy in range(-1, 2):
					for o: Array in grid_t.get(c1 + Vector2i(dx, dy), []):
						var d: float = (o[0] as Vector2).distance_to(p) - o[1]
						if o[2] and o[1] > 0.3 and d < bd:
							bd = d
							best = o
			if not best.is_empty():
				var dir: Vector2 = (p - (best[0] as Vector2)).normalized()
				var p2: Vector2 = (best[0] as Vector2) + dir * (best[1] + CHAIN_LEN * 0.92)
				if _free(p2, taken, grid_t, inner, loc):
					p = p2
					spec["x"] = p.x
					spec["z"] = p.y
					spec["tree"] = true
					spec["tx"] = (best[0] as Vector2).x
					spec["tz"] = (best[0] as Vector2).y
					spec["tr"] = best[1]
		taken.append(p)
		if why == "земля":
			rand_left -= 1
		spec["loc"] = loc
		out.append(spec)
	return out

func _free(p: Vector2, taken: Array, grid_t: Dictionary, inner: Rect2, loc: int) -> bool:
	if not inner.has_point(p) or terrain.location_at(p.x, p.y) != loc:      # плитка может лежать на стыке локаций (там Царство льда)
		return false
	for q: Vector2 in taken:
		if q.distance_to(p) < MIN_GAP:
			return false
	var c := Vector2i((p / 8.0).floor())
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			for o: Array in grid_t.get(c + Vector2i(dx, dy), []):
				if p.distance_to(o[0]) < o[1] + 0.7:
					return false
	if terrain.normal_at(p.x, p.y).y < 0.86 or terrain.near_crevasse(p.x, p.y, 2.5):
		return false
	if terrain.in_tunnel(p.x, p.y, TUNNEL_CLEAR) or terrain.in_wall(p.x, p.y, 8.0) or terrain.in_cave(p.x, p.y, 6.0) or terrain.in_camp(p.x, p.y, 6.0) or terrain.in_ruin(p.x, p.y, 8.0):
		return false
	if terrain.in_lake(p.x, p.y, 3.0):
		return false
	return true

## Хук для брошенных лагерей: 3–4 капкана вокруг точки (по зерну лагеря). Возвращает точки; класть через add_at({"x","z","why":"лагерь",…}).
func camp_traps(center: Vector2, seed_v: int, n := 3, radius := 7.0) -> Array:
	var r := RandomNumberGenerator.new()
	r.seed = hash([7772, seed_v, terrain.world_seed])
	var out := []
	var a0 := r.randf() * TAU
	for i in n:
		var p := center + Vector2.from_angle(a0 + TAU * i / n + r.randf_range(-0.4, 0.4)) * r.randf_range(radius * 0.6, radius)
		out.append({"x": p.x, "z": p.y, "why": "лагерь", "yaw": r.randf() * TAU, "ang": r.randf() * TAU, "mound": 2 if r.randf() < 0.5 else 0, "loc": 1})
	return out

# ---------- в мире ----------
func add_at(s: Dictionary, loc: int) -> void:
	var id := make_id(s.x, s.z)
	if by_id.has(id):
		return
	var tr := Tr.new()
	tr.id = id
	tr.x = s.x
	tr.z = s.z
	tr.y = terrain.height_at(tr.x, tr.z)
	tr.nrm = terrain.normal_at(tr.x, tr.z)
	tr.yaw = s.yaw
	tr.mound = s.mound
	tr.ang = s.ang
	tr.why = s.why
	tr.bait = s.get("bait", Vector2.INF)
	tr.loc = loc
	tr.tree = s.get("tree", false)
	if tr.tree:
		tr.tx = s.tx
		tr.tz = s.tz
		tr.tr_ = s.tr
	tr.ctr = Vector3(tr.x, tr.y, tr.z)
	if gone.has(id):
		tr.sprung = true
		tr.open = true
	traps.append(tr)
	by_id[id] = tr
	var c := Vector2i(floori(tr.x / 8.0), floori(tr.z / 8.0))
	if not grid.has(c):
		grid[c] = []
	grid[c].append(tr)
	stats[tr.why] = int(stats.get(tr.why, 0)) + 1

## [проверка] поставить капкан руками.
func add_test(x: float, z: float, mound := 0, tree_at := Vector3.INF) -> Tr:
	var s := {"x": x, "z": z, "why": "тест", "yaw": 0.0, "ang": 2.2, "mound": mound}
	if tree_at != Vector3.INF:
		s["tree"] = true
		s["tx"] = tree_at.x
		s["tz"] = tree_at.y
		s["tr"] = tree_at.z
	add_at(s, 1)
	return by_id[make_id(x, z)]

func near_list(p: Vector3, reach: float) -> Array:
	var out := []
	var r := ceili(reach / 8.0)
	var c0 := Vector2i(floori(p.x / 8.0), floori(p.z / 8.0))
	for dx in range(-r, r + 1):
		for dy in range(-r, r + 1):
			for tr: Tr in grid.get(c0 + Vector2i(dx, dy), []):
				if Vector2(tr.x - p.x, tr.z - p.z).length() <= reach:
					out.append(tr)
	return out

# ---------- узлы ----------
func _build(tr: Tr) -> void:
	var n := Look.build({"seed": tr.id % 97})
	add_child(n)
	tr.node = n
	_place(tr, tr.ctr)
	if tr.sprung:
		_mk_trod(tr)
		if tr.open:
			Look.set_jaw(n, 0.0)
			_reveal(tr, false)
		else:
			Look.set_jaw(n, tr.jaw)
	else:
		var mi := MeshInstance3D.new()
		mi.mesh = Look.mound_mesh(tr.mound)
		mi.material_override = terrain.ground_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(mi)
		tr.mound_mi = mi
	n.visibility_parent = NodePath()
	built.append(tr)
	if tr.victim != null or not tr.open and tr.sprung:
		if not active.has(tr):
			active.append(tr)

func _place(tr: Tr, at: Vector3) -> void:
	var up := tr.nrm
	var right := up.cross(Vector3.FORWARD).normalized()
	var b := Basis(right, up, right.cross(up)) * Basis(Vector3.UP, tr.yaw)
	tr.node.global_transform = Transform3D(b, at - up * 0.012)

func _mk_trod(tr: Tr) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _trod_mesh
	mi.material_override = _trod_mat
	mi.position.y = 0.028
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.name = "Trod"
	tr.node.add_child(mi)

func _free_node(tr: Tr) -> void:
	if tr.node != null:
		tr.node.queue_free()
	tr.node = null
	tr.mound_mi = null
	tr.chain = null
	for a in tr.anchor_nodes:
		if is_instance_valid(a):
			a.queue_free()
	tr.anchor_nodes = []
	built.erase(tr)

## Цепь, колышек или петля выходят из-под снега (при щелчке; у открытого, ранее сработавшего — просто лежат).
func _reveal(tr: Tr, fx := true) -> void:
	if tr.chain != null:
		return
	var a := _anchor(tr)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = Look.link_mesh()
	mm.instance_count = Look.MAX_LINKS
	mm.visible_instance_count = Look.MAX_LINKS
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = Look.iron_mat()
	mi.top_level = true
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	tr.chain = mi
	tr.anchor_nodes.append(mi)
	if tr.tree:
		var lp := MeshInstance3D.new()
		lp.mesh = Look.loop_mesh()
		lp.material_override = Look.iron_mat()
		lp.top_level = true
		lp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(lp)
		lp.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * (tr.tr_ + 0.015)), Vector3(tr.tx, terrain.height_at(tr.tx, tr.tz) + 0.4, tr.tz))
		tr.anchor_nodes.append(lp)
	else:
		var st := MeshInstance3D.new()
		st.mesh = Look.stake_mesh()
		st.material_override = Look.wood_mat()
		st.top_level = true
		st.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(st)
		var tilt := Basis(Vector3.RIGHT, 0.26).rotated(Vector3.UP, tr.ang)
		st.global_transform = Transform3D(tilt, a)
		tr.anchor_nodes.append(st)
		var rg := MeshInstance3D.new()
		rg.mesh = Look.ring_mesh()
		rg.material_override = Look.iron_mat()
		rg.top_level = true
		add_child(rg)
		rg.global_transform = Transform3D(Basis(Vector3.UP, tr.ang), a + Vector3(0, 0.004, 0))
		tr.anchor_nodes.append(rg)
	_update_chain(tr)
	if fx:
		_dust_line(tr.ctr, a)

## Где конец цепи: вбитый колышек (торчит ~4 см) в 0,8 длины цепи от капкана или кольцо у ствола.
func _calc_anchor(tr: Tr, c: Vector3) -> Vector3:
	if tr.tree:
		var d := Vector2(c.x - tr.tx, c.z - tr.tz).normalized()
		var p := Vector2(tr.tx, tr.tz) + d * (tr.tr_ + 0.02)
		return Vector3(p.x, terrain.height_at(p.x, p.y) + 0.4, p.y)
	var p := Vector2(c.x, c.z) + Vector2.from_angle(tr.ang) * CHAIN_LEN * 0.8
	return Vector3(p.x, terrain.height_at(p.x, p.y) + 0.04, p.y)

func _anchor(tr: Tr) -> Vector3:
	if tr.anchor == Vector3.INF:
		tr.anchor = _calc_anchor(tr, tr.ctr)
	return tr.anchor

func _update_chain(tr: Tr) -> void:
	if tr.chain == null or not is_instance_valid(tr.chain):
		return
	var a := tr.ctr + Vector3(0, 0.03 + tr.lift, 0)
	var b := _anchor(tr)
	var flat := Vector2(b.x - a.x, b.z - a.z)
	var d := flat.length()
	var n := clampi(ceili(a.distance_to(b) / Look.LINK_PITCH) + 1, 7, Look.MAX_LINKS)
	var L := maxf(d * 1.05, CHAIN_LEN * 0.78)
	var slack := sqrt(maxf(0.0, L * L - d * d)) * (1.0 - tr.tight)
	var side := Vector3(-flat.y, 0, flat.x).normalized() if d > 0.01 else Vector3.RIGHT
	var mm := tr.chain.multimesh
	mm.visible_instance_count = n
	var prev := a
	for i in n:
		var s := float(i) / maxf(1.0, n - 1.0)
		var p := a.lerp(b, s) + side * sin(s * PI * 2.0) * slack * 0.45
		var gy: float = terrain.height_at(p.x, p.z) + 0.016
		# на снегу лежит; поднимается только при рывке: у капкана до 8 см, у колышка 0
		var lifted: float = gy + tr.lift * (1.0 - s) + (b.y - gy) * s * 0.0
		p.y = maxf(lerpf(gy, lerpf(a.y, b.y, s), tr.tight), lifted)
		var s2 := minf(1.0, s + 0.04)
		var p2 := a.lerp(b, s2) + side * sin(s2 * PI * 2.0) * slack * 0.45
		p2.y = p.y
		var tan := (p2 - p).normalized()
		if tan.length() < 0.5 or i == n - 1:
			tan = (p - prev).normalized() if p.distance_to(prev) > 0.001 else (b - a).normalized()
		prev = p
		var xb := tan
		var zb := xb.cross(Vector3.UP).normalized()
		var yb := zb.cross(xb)
		var bs := Basis(xb, yb, zb)
		if i % 2 == 1:
			bs = bs * Basis(Vector3.RIGHT, PI * 0.5)
		mm.set_instance_transform(i, Transform3D(bs, p))

# ---------- кадр ----------
func _process(delta: float) -> void:
	_t += delta
	_scan -= delta
	if _scan <= 0.0:
		_scan = 0.25
		_stream()
	_glint(delta)
	for tr in active.duplicate():
		_animate(tr, delta)
	if _vig != null:
		_vig_k = maxf(0.0, _vig_k - delta * 2.0)
		(_vig.material as ShaderMaterial).set_shader_parameter("k", _vig_k)
		_vig.visible = _vig_k > 0.0

func _stream() -> void:
	var p: Vector3 = main.hero.global_position
	for tr in near_list(p, SEE_FAR):
		if tr.node == null and tr.loc >= 0:
			_build(tr)
	for tr in built.duplicate():
		if Vector2(tr.x - p.x, tr.z - p.z).length() > SEE_FAR + 8.0 and tr.victim == null and not active.has(tr):
			_free_node(tr)

func _glint(delta: float) -> void:
	_glint_t += delta
	var day := 1.0
	if main.atmo != null:
		var h: float = main.atmo.hour
		day = clampf(1.0 - absf(h - 12.0) / 7.0, 0.0, 1.0)
	for i in 3:
		var ph := fposmod(_glint_t * 0.28 + i * 0.37, 1.0)       # вспышка раз в 3–4 с
		var f := pow(maxf(0.0, 1.0 - absf(ph - 0.04) / 0.035), 2.0)
		Look.glint_mat(i).emission_energy_multiplier = f * 3.0 * day

func _animate(tr: Tr, delta: float) -> void:
	if tr.node == null:
		active.erase(tr)
		return
	tr.age += delta
	var v := tr.victim
	if v != null and not is_instance_valid(v):
		tr.victim = null
		v = null
		tr.open = true
	var target := tr.jaw_to
	var p := 0.0
	if v != null:
		p = v.help_k
		if tr.age < 0.12:
			var u := clampf(tr.age / 0.06, 0.0, 1.0)
			tr.jaw = (u * u) * 1.0 + (0.08 * sin(clampf((tr.age - 0.06) / 0.06, 0.0, 1.0) * PI) if tr.age > 0.06 else 0.0)
		else:
			# пружина сдаётся: до 70% приоткрыты на 30% и дрожат, дальше рывком раскрываются
			var open_k := clampf(p / 0.7, 0.0, 1.0)
			target = 1.0 - 0.3 * open_k
			if p >= 0.7:
				target = 0.0
			tr.jaw = move_toward(tr.jaw, target, delta * (8.3 if p >= 0.7 else 1.5))
			if p < 0.7:
				tr.jaw += sin(_t * 44.0) * 0.012 * open_k
		tr.lift = v.trap_lift
		tr.tight = v.trap_tension
		tr.ctr = v.trap_ctr
		_place(tr, tr.ctr + Vector3(0, tr.lift, 0))
		tr.last_k = p
	else:
		if tr.open:
			tr.jaw = move_toward(tr.jaw, 0.0, delta * 8.0)
			tr.lift = move_toward(tr.lift, 0.0, delta * 0.4)
			tr.tight = move_toward(tr.tight, 0.0, delta * 2.0)
			_place(tr, tr.ctr + Vector3(0, tr.lift, 0))
			if tr.jaw <= 0.0 and tr.age > 1.5:
				active.erase(tr)
	Look.set_jaw(tr.node, tr.jaw)
	_update_chain(tr)

# ---------- срабатывание (хост) ----------
func _physics_process(_delta: float) -> void:
	if not is_host or main == null or terrain == null:
		return
	for h: CharacterBody3D in main.people():
		if not _can_catch(h):
			continue
		var hp := h.global_position
		for tr in near_list(hp, 1.2):
			if tr.sprung:
				continue
			var yaw: float = h.model.rotation.y
			for sd in [-1.0, 1.0]:
				var foot := hp + Basis(Vector3.UP, yaw) * Vector3(sd * FOOT_X, 0, 0)
				if Vector2(foot.x - tr.x, foot.z - tr.z).length() < TRIG_R and absf(foot.y - tr.y) < 0.6:
					_snap_host(tr, h, sd)
					break
			if tr.sprung:
				break

func _can_catch(h: CharacterBody3D) -> bool:
	if h.trap_id >= 0 or h.dead or h.downed or h.in_scene or h.asleep or h.flying or h.limp() or h.carried_by != 0:
		return false
	if h.grip != h.G_NONE or not h.ladder.is_empty() or h.carrying != null:
		return false
	return h.is_on_floor() or h.puppet

func _snap_host(tr: Tr, h: CharacterBody3D, side: float) -> void:
	var vid := 0
	if Net.active:
		vid = main.netgame.id_of(h)
		Net.send_event("tr_snap", [tr.id, vid, side])
	apply_snap(tr, h, side)
	h.take_hit(TRAP_DMG, Vector3.ZERO)      # хост считает урон; чужому герою уйдёт хозяину по сети

## Событие у всех (и у хоста): капкан сработал на герое h; side — какая нога (−1 слева, +1 справа).
func apply_snap(tr: Tr, h: CharacterBody3D, side: float) -> void:
	if tr.sprung and tr.victim != null:
		return
	tr.sprung = true
	tr.open = false
	tr.victim = h
	tr.age = 0.0
	tr.jaw = 0.0
	gone[tr.id] = true
	tr.last_k = 0.0
	h.trap_begin(tr.id, Vector3(tr.x, tr.y, tr.z), side, Vector3.ZERO, Vector3.ZERO, self)
	tr.ctr = h.trap_ctr
	tr.nrm = terrain.normal_at(h.trap_ctr.x, h.trap_ctr.z)
	tr.anchor = _calc_anchor(tr, h.trap_ctr)
	var cd: Vector3 = tr.anchor - h.trap_ctr
	cd.y = 0.0
	h.trap_chain_dir = cd.normalized()
	tr.yaw = h.trap_yaw                 # дуги лежат по героя: кольцо видно спереди
	if tr.node == null:
		_build(tr)
	if tr.mound_mi != null:
		tr.mound_mi.queue_free()
		tr.mound_mi = null
	if tr.node.get_node_or_null("Trod") == null:
		_mk_trod(tr)
	_reveal(tr, true)
	if not active.has(tr):
		active.append(tr)
	_snap_fx(tr, h)

func _snap_fx(tr: Tr, h: CharacterBody3D) -> void:
	var at := tr.ctr + Vector3(0, 0.1, 0)
	var s := _play(SND_SNAP, at, 3.0, randf_range(0.96, 1.04))
	s.max_distance = HEAR_R
	# кольцо снежной пыли и пара искр
	var dust := CPUParticles3D.new()
	dust.one_shot = true
	dust.explosiveness = 1.0
	dust.amount = 30
	dust.lifetime = 0.9
	dust.mesh = _dust_mesh
	dust.material_override = _dust_mat
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	dust.emission_ring_axis = Vector3.UP
	dust.emission_ring_radius = 0.35
	dust.emission_ring_inner_radius = 0.15
	dust.emission_ring_height = 0.05
	dust.direction = Vector3(0, 0.35, 0)
	dust.spread = 80.0
	dust.initial_velocity_min = 0.8
	dust.initial_velocity_max = 1.9
	dust.gravity = Vector3(0, -2.2, 0)
	dust.scale_amount_min = 0.5
	dust.scale_amount_max = 1.3
	dust.damping_min = 1.2
	dust.damping_max = 2.0
	var cg := Gradient.new()
	cg.set_color(0, Color(1, 1, 1, 0.9))
	cg.set_color(1, Color(0.93, 0.96, 1.0, 0.0))
	dust.color_ramp = cg
	add_child(dust)
	dust.global_position = tr.ctr + Vector3(0, 0.05, 0)
	dust.emitting = true
	var sp := CPUParticles3D.new()
	sp.one_shot = true
	sp.explosiveness = 1.0
	sp.amount = 6
	sp.lifetime = 0.35
	sp.mesh = _dust_mesh
	sp.material_override = _spark_mat
	sp.direction = Vector3(0, 1, 0)
	sp.spread = 60.0
	sp.initial_velocity_min = 1.5
	sp.initial_velocity_max = 3.0
	sp.gravity = Vector3(0, -9, 0)
	sp.scale_amount_min = 0.12
	sp.scale_amount_max = 0.25
	add_child(sp)
	sp.global_position = tr.ctr + Vector3(0, 0.12, 0)
	sp.emitting = true
	get_tree().create_timer(1.4).timeout.connect(func() -> void:
		if is_instance_valid(dust): dust.queue_free()
		if is_instance_valid(sp): sp.queue_free())
	if h == main.hero:
		_local_fx()

func _dust_line(a: Vector3, b: Vector3) -> void:
	var d := b - a
	var len := d.length()
	if len < 0.05:
		return
	var pr := CPUParticles3D.new()
	pr.one_shot = true
	pr.explosiveness = 1.0
	pr.amount = 16
	pr.lifetime = 0.7
	pr.mesh = _dust_mesh
	pr.material_override = _dust_mat
	pr.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	pr.emission_box_extents = Vector3(len * 0.5, 0.02, 0.04)
	pr.direction = Vector3(0, 1, 0)
	pr.spread = 50.0
	pr.initial_velocity_min = 0.4
	pr.initial_velocity_max = 1.2
	pr.gravity = Vector3(0, -2.5, 0)
	pr.scale_amount_min = 0.4
	pr.scale_amount_max = 0.9
	var cg := Gradient.new()
	cg.set_color(0, Color(1, 1, 1, 0.9))
	cg.set_color(1, Color(0.93, 0.96, 1.0, 0.0))
	pr.color_ramp = cg
	add_child(pr)
	var mid := (a + b) * 0.5
	var yaw := atan2(-d.z, d.x)
	pr.global_transform = Transform3D(Basis(Vector3.UP, yaw), mid + Vector3(0, 0.05, 0))
	pr.emitting = true
	get_tree().create_timer(1.2).timeout.connect(func() -> void:
		if is_instance_valid(pr): pr.queue_free())

func _play(st: AudioStream, at: Vector3, db: float, pitch: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = st
	p.volume_db = db
	p.pitch_scale = pitch
	p.max_distance = HEAR_R
	p.unit_size = 7.0
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	add_child(p)
	p.global_position = at
	p.play()
	p.finished.connect(p.queue_free)
	return p

## Звука цепи нет (решение пользователя: у капкана один звук — щелчок); герой зовёт по-прежнему.
func chain_clank(_tr_id: int, _loud := 1.0) -> void:
	pass

func _local_fx() -> void:
	_vig_k = 1.0
	if _vig == null:
		var cl := CanvasLayer.new()
		cl.layer = 30
		add_child(cl)
		_vig = ColorRect.new()
		_vig.set_anchors_preset(Control.PRESET_FULL_RECT)
		_vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sh := Shader.new()
		sh.code = "shader_type canvas_item;\nuniform float k = 0.0;\nvoid fragment() {\n\tvec2 u = UV - 0.5;\n\tfloat v = smoothstep(0.25, 0.75, length(u) * 1.25);\n\tCOLOR = vec4(0.45, 0.7, 1.0, v * 0.30 * k);\n}\n"
		var mat := ShaderMaterial.new()
		mat.shader = sh
		_vig.material = mat
		cl.add_child(_vig)
	var cam: Camera3D = main.hero.camera
	if cam != null:
		var f0 := cam.fov
		var tw := create_tween()
		tw.tween_property(cam, "fov", f0 - 4.0, 0.05)
		tw.tween_property(cam, "fov", f0, 0.3)

# ---------- освобождение ----------
## Зажатый (его хозяин) освободился: сказать всем.
func request_open(id: int, reason := "free") -> void:
	if Net.active:
		if is_host:
			Net.send_event("tr_open", [id, reason])
		else:
			Net.send_event("tr_open", [id, reason], 1)
	apply_open(id, reason)

func apply_open(id: int, reason := "free") -> void:
	var tr: Tr = by_id.get(id)
	if tr == null or tr.open:
		return
	tr.open = true
	var v := tr.victim
	tr.victim = null
	tr.age = 0.0
	if v != null and is_instance_valid(v):
		v.trap_end(reason == "free")
	if tr.node != null:
		Look.set_jaw(tr.node, tr.jaw)
		if not active.has(tr):
			active.append(tr)

# ---------- сеть ----------
func _on_event(from: int, kind: String, d: Variant) -> void:
	match kind:
		"tr_snap":
			if from != 1:
				return
			var a: Array = d
			var tr: Tr = by_id.get(int(a[0]))
			var h: CharacterBody3D = main.netgame.hero_of(int(a[1]))
			if h == null:
				return
			if tr == null:
				gone[int(a[0])] = true
				return
			apply_snap(tr, h, float(a[2]))
		"tr_open":
			var a: Array = d
			if is_host and from != 1:
				Net.send_event("tr_open", a)
			apply_open(int(a[0]), str(a[1]))
		"tr_sync":
			if from != 1:
				return
			var a: Array = d
			for id in a[0]:
				gone[int(id)] = true
				var tr: Tr = by_id.get(int(id))
				if tr != null and not tr.sprung:
					tr.sprung = true
					tr.open = true
					if tr.node != null:
						_free_node(tr)
			for q: Array in a[1]:
				var tr2: Tr = by_id.get(int(q[0]))
				var h: CharacterBody3D = main.netgame.hero_of(int(q[1]))
				if tr2 != null and h != null and tr2.victim == null:
					apply_snap(tr2, h, float(q[2]))

## Хост: отдать новому игроку, какие капканы сработали и кто сейчас зажат.
func _sync_all() -> void:
	if not is_host or not Net.active:
		return
	var vic := []
	for tr in traps:
		if tr.victim != null and is_instance_valid(tr.victim):
			vic.append([tr.id, main.netgame.id_of(tr.victim), tr.victim.trap_side])
	Net.send_event("tr_sync", [gone.keys(), vic])

# ---------- сохранение ----------
func state() -> Array:
	return gone.keys()

func restore(a: Array) -> void:
	for id in a:
		gone[int(id)] = true
		var tr: Tr = by_id.get(int(id))
		if tr != null:
			tr.sprung = true
			tr.open = true
