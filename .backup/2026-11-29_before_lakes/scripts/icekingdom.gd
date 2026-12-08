extends Node3D
## Царство льда: застывшие ледяные волны, шпили, мосты через провалы, озёра с тонким льдом, сосульки
## и вмёрзшие вещи. Где лёд и где снег, озёра, провалы и места вещей — terrain.gd «Царство льда».
## Скольжение героя — hero.gd (_ice_move), огонь на льду — brazier.gd (_melt).
## План (plan) считается в потоке вместе с локацией, в мир ставится мелкими делами (jobs).

signal toast(text: String)

const Blob := preload("res://scripts/blob.gd")
const Trees := preload("res://scripts/trees.gd")
const WAVES := 250             # застывших волн
const SPIRES := 850            # кустов шпилей
const CELL := 160.0
const HEX := 1.6               # размер ледяной плитки озера
const THIN_S := 1.15           # сколько секунд можно простоять на тонком льду
const REFREEZE := 45.0
const ICICLE_DMG := 30.0
const WATER_COLD := 35.0

const SND_CRACK := [preload("res://assets/sounds/ice_crack1.ogg"), preload("res://assets/sounds/ice_crack2.ogg"), preload("res://assets/sounds/ice_crack3.ogg")]
const SND_ICICLE := [preload("res://assets/sounds/icicle1.ogg"), preload("res://assets/sounds/icicle2.ogg"), preload("res://assets/sounds/icicle3.ogg")]
const SND_SPLASH := preload("res://assets/sounds/ice_splash.ogg")

var terrain: Node3D
var hero: CharacterBody3D
var survival: Node
var brazier: Node3D
var ice_mat: ShaderMaterial
var lake_mat: ShaderMaterial
var shadow_mat := StandardMaterial3D.new()
var water_mat := StandardMaterial3D.new()
var _p := {}
var _lakes := []               # [L, тело, мультимеш, [плитки]]
var _icicles := {}             # клетка 24 м → [[точка, длина, мультимеш, номер, состояние, таймер], ...]
var _falling := []             # [узел, скорость, длина]
var _shapes := []
var _icicle_mesh: ArrayMesh

# ---------------- план (в потоке) ----------------

static func plan(tr: Node3D, l: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([9753, tr.world_seed])
	var out := {"wave_mesh": [], "spire_mesh": [], "waves": [], "spires": {}, "bridges": []}
	for k in 7:
		out.wave_mesh.append(_wave(k))
	for k in 5:
		out.spire_mesh.append(_spire(k))
	var r: Rect2 = tr.loc_rect(l)
	# волны: поперёк склона, гребнем вниз, будто катились с горы и замёрзли
	var tries := 0
	var waves: Array = out.waves
	while waves.size() < WAVES and tries < WAVES * 30:
		tries += 1
		var p: Vector2 = tr._king_spot(rng, r, 48.0)
		if p == Vector2.INF:
			break
		var n: Vector3 = tr.normal_at(p.x, p.y)
		if n.y < 0.80 or tr.near_crevasse(p.x, p.y, 34.0) or tr.in_lake(p.x, p.y, 40.0):
			continue
		var ok := true
		for w in waves:
			if Vector2(w[1].origin.x, w[1].origin.z).distance_squared_to(p) < 52.0 * 52.0:
				ok = false
				break
		for q: Vector2 in tr.relics:
			if q.distance_squared_to(p) < 40.0 * 40.0:
				ok = false
		if not ok:
			continue
		var k := rng.randi() % 7
		var yaw := atan2(n.x, n.z) + rng.randf_range(-0.5, 0.5)
		waves.append([k, Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, tr.height_at(p.x, p.y) - 0.5, p.y))])
	# шпили — кустами
	tries = 0
	var cnt := 0
	while cnt < SPIRES and tries < SPIRES * 12:
		tries += 1
		var p: Vector2 = tr._king_spot(rng, r, 24.0)
		if p == Vector2.INF:
			break
		if tr.n_col.get_noise_2d(p.x * 0.35, p.y * 0.35) < -0.1 or tr.near_crevasse(p.x, p.y, 5.0) or tr.in_lake(p.x, p.y, 4.0):
			continue
		cnt += 1
		for i in rng.randi_range(1, 4):
			var q := p + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.0, 5.0) * minf(1.0, i)
			var s := rng.randf_range(0.35, 1.0) * (1.0 if i == 0 else 0.55)
			if rng.randf() < 0.07:
				s *= 1.8
			var n: Vector3 = tr.normal_at(q.x, q.y)
			var lean := Vector3(n.x, 0, n.z) * rng.randf_range(0.0, 0.5) + Vector3(rng.randf_range(-0.1, 0.1), 0, rng.randf_range(-0.1, 0.1))
			var up := (Vector3.UP + lean).normalized()
			var b := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, rng.randf() * TAU)
			var key := [rng.randi() % 5, Vector2i(floori(q.x / CELL), floori(q.y / CELL))]
			if not out.spires.has(key):
				out.spires[key] = []
			out.spires[key].append(Transform3D(b.scaled(Vector3.ONE * s), Vector3(q.x, tr.height_at(q.x, q.y) - 0.6 - (1.0 - n.y) * 4.0 * s, q.y)))
	# мосты через провалы
	for c in tr.crevasses:
		if c[6] != l:
			continue
		var along: Vector3 = c[1]
		var perp := Vector3(-along.z, 0, along.x)
		for t: float in ([-0.28, 0.02, 0.3] if c[2] > 120.0 else [-0.2, 0.22]):
			var tt: float = t * c[2] + rng.randf_range(-5.0, 5.0)
			var mid: Vector3 = c[0] + along * tt + perp * sin(tt * 0.11) * 1.8
			var taper := 1.0 - pow(absf(tt) / (c[2] * 0.5), 4.0)
			var half: float = c[3] * taper + 4.2
			var a := mid + perp * half
			var b := mid - perp * half
			a.y = tr.height_at(a.x, a.z)
			b.y = tr.height_at(b.x, b.z)
			out.bridges.append(_bridge(a, b, rng))
	# мосты через ущелья
	for k in tr.gorge_bridges.size():
		for i in tr.gorge_bridges[k]:
			var e: Array = tr.gorge_ends(k, tr.gorge_bridges[k][i])
			var a: Vector3 = e[0]
			var b: Vector3 = e[1]
			a.y = tr.height_at(a.x, a.z)
			b.y = tr.height_at(b.x, b.z)
			out.bridges.append(_bridge(a, b, rng, 1.5))      # длинные мосты пошире
	return out

static func _noise(sd: int, f: float) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = sd
	n.frequency = f
	n.fractal_octaves = 2
	return n

## Застывшая волна: вдоль x, загибается к +z. Возвращает [массивы меша, треугольники, точки под козырьком].
const PROFILE := [
	[-1.75, -0.75], [-1.35, -0.25], [-0.95, 0.12], [-0.6, 0.44], [-0.25, 0.74], [0.1, 0.95], [0.42, 1.02], [0.68, 0.95], [0.84, 0.80], [0.83, 0.70],
	[0.68, 0.72], [0.46, 0.75], [0.24, 0.66], [0.08, 0.48], [0.02, 0.28], [0.06, 0.08], [0.18, -0.15], [0.32, -0.45], [0.42, -0.85],
]
static func _wave(k: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 100 + k
	var L: float = [44.0, 52.0, 60.0, 68.0, 76.0, 56.0, 84.0][k]
	var H: float = [11.0, 14.0, 18.0, 22.0, 26.0, 12.0, 20.0][k]
	var bend := rng.randf_range(-11.0, 11.0)
	var soft := _noise(k * 7 + 3, 0.05)
	var pr := []
	for i in (PROFILE.size() - 1) * 2 + 1:
		var f := i * 0.5
		var j := int(f)
		var P := func(m: int) -> Vector2: return Vector2(PROFILE[clampi(m, 0, PROFILE.size() - 1)][0], PROFILE[clampi(m, 0, PROFILE.size() - 1)][1])
		pr.append((P.call(j) as Vector2).cubic_interpolate(P.call(j + 1), P.call(j - 1), P.call(j + 2), f - j))
	var nu := int(L / 1.6)
	var m: int = pr.size()
	var b := Trees.Builder.new()
	var lip := []
	for i in nu + 1:
		var u := float(i) / nu
		var x := (u - 0.5) * L
		var env := pow(maxf(0.0, sin(PI * u)), 0.55)
		var hh := maxf(0.6, H * env * (0.86 + 0.28 * soft.get_noise_1d(x * 1.4)))
		var curl := 0.72 + 0.28 * env + soft.get_noise_1d(x * 1.1 + 500.0) * 0.25
		for v in m:
			var q: Vector2 = pr[v]
			var z := q.x * hh * (curl if q.x > 0.0 else 1.0)
			var p := Vector3(x, q.y * hh if q.y > 0.0 else q.y * maxf(hh, H * 0.6), z + bend * pow((u - 0.5) * 2.0, 2.0))
			var w := soft.get_noise_3d(p.x * 2.0, p.y * 1.2, p.z * 2.0) * 1.3 + soft.get_noise_3d(p.x * 6.0, p.y * 2.0, p.z * 6.0 + 90.0) * 0.45
			p += Vector3(0, 0.35, 0.9 if v > 12 else -0.5) * w * clampf(hh / 8.0, 0.2, 1.0)
			b._add(p, Color(0.0, smoothstep(0.45, 1.0, q.y) * env, 0.0))
			if v == 18 and env > 0.6:
				lip.append(p)
	for i in nu:
		for v in m - 1:
			var a := i * m + v
			b._face(a, a + m, a + 1)
			b._face(a + 1, a + m, a + m + 1)
	return _pack(b) + [lip]

## [массивы меша, треугольники для столкновений]
static func _pack(b: RefCounted) -> Array:
	for i in b.nr.size():
		b.nr[i] = b.nr[i].normalized() if b.nr[i].length() > 0.00001 else Vector3.UP
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = b.v
	arr[Mesh.ARRAY_NORMAL] = b.nr
	arr[Mesh.ARRAY_COLOR] = b.c
	arr[Mesh.ARRAY_INDEX] = b.ids
	var faces := PackedVector3Array()
	for i in b.ids:
		faces.append(b.v[i])
	return [arr, faces]

## Ледяной шпиль высотой около 14 м. Возвращает [массивы, точки для столкновений].
static func _spire(k: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 300 + k
	var b := Trees.Builder.new()
	var soft := _noise(k + 40, 0.16)
	var H: float = [19.0, 15.0, 23.0, 12.0, 17.0][k]
	var R: float = [2.1, 2.3, 2.3, 2.5, 1.7][k]
	var seg := 16
	var rows := 18
	var rr := []
	var cc := []
	var bx := rng.randf_range(-1.2, 1.2)
	for i in rows + 1:
		var t := 1.0 - float(i) / rows          # сверху вниз
		var row := PackedVector3Array()
		var cr := PackedColorArray()
		for s in seg:
			var an := TAU * s / seg
			var r := R * (pow(1.0 - t, 0.8) * (1.0 + 0.10 * sin(t * 15.0 + k)) + 0.015)
			r *= 1.0 + 0.16 * sin(an * 5.0 + k + t * 1.5) * (1.0 - t) + soft.get_noise_3d(cos(an) * 4.0, t * 20.0, sin(an) * 4.0) * 0.35
			row.append(Vector3(cos(an) * r + bx * t * t, t * H - 1.0 * (1.0 - t), sin(an) * r))
			cr.append(Color(0.0, smoothstep(0.1, 0.9, t), 0.0))
		rr.append(row)
		cc.append(cr)
	b.tube(rr, cc)
	var pts := PackedVector3Array()
	for i in [0, 6, 12, rows]:
		for s in range(0, seg, 2):
			pts.append(rr[i][s])
	return [_pack(b)[0], pts]

## Ледяной мост от a до b: выгнутый, узкий, сверху снег.
static func _bridge(a: Vector3, e: Vector3, rng: RandomNumberGenerator, wide := 1.0) -> Array:
	var b := Trees.Builder.new()
	var soft := _noise(rng.randi() & 0xffff, 0.22)
	var dir := e - a
	var span := Vector2(dir.x, dir.z).length()
	var side := Vector3(-dir.z, 0, dir.x).normalized()
	var n := int(span / 0.8)
	var m := 14
	var rise := span * 0.07
	for i in n + 1:
		var t := float(i) / n
		var c := a + dir * t + Vector3(0, sin(PI * t) * rise - 0.35, 0)
		var w := lerpf(2.3, 1.25, sin(PI * t)) * wide + soft.get_noise_1d(t * span) * 0.35
		var th := lerpf(2.6, 0.95, sin(PI * t))
		for k in m:
			var an := TAU * k / m
			# верх плоский, низ круглый
			var y := sin(an)
			y = minf(y, 0.45) * 0.8 if y > 0.0 else y * th
			var q := c + side * cos(an) * w + Vector3(0, y, 0)
			q += side * soft.get_noise_3d(q.x, q.y, q.z) * 0.4
			b._add(q, Color(0.0, 0.8 - 0.3 * sin(PI * t), 0.0))
	for i in n:
		for k in m:
			var k2 := (k + 1) % m
			var p := i * m + k
			var p2 := i * m + k2
			b._face(p, p2, p + m)
			b._face(p2, p2 + m, p + m)
	return _pack(b)

# ---------------- постановка ----------------

func setup(tr: Node3D, p: Dictionary) -> void:
	terrain = tr
	_p = p
	ice_mat = _ice()
	ice_mat.set_shader_parameter("glow", 0.16)
	ice_mat.set_shader_parameter("solid", 0.6)
	lake_mat = _ice()
	lake_mat.set_shader_parameter("lake", 1.0)
	lake_mat.render_priority = -18
	shadow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	water_mat.albedo_color = Color(0.02, 0.10, 0.18, 0.72)
	water_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water_mat.roughness = 0.08
	water_mat.render_priority = -22

func _ice() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/ice.gdshader")
	for k in ["noise_tex", "noise_normal"]:
		m.set_shader_parameter(k, terrain.ground_mat.get_shader_parameter(k))
	m.render_priority = -20
	return m

func jobs() -> Array:
	var out := []
	var wm := []
	if OS.has_environment("KLOG"):
		for i in 6:
			print("волна ", _p.waves[i][0], " ", _p.waves[i][1].origin.round(), " лицом ", _p.waves[i][1].basis.z.snapped(Vector3.ONE * 0.01))
		print("озёра ", terrain.lakes.slice(0, 3), " мосты ", _p.bridges.size(), " вещи ", terrain.relics, " всего волн ", _p.waves.size(), " провалы ", terrain.crevasses.filter(func(c: Array) -> bool: return c.size() > 7).slice(0, 2))
	out.append(func() -> void:
		for w in _p.wave_mesh:
			wm.append(_amesh(w[0]))
		_icicle_mesh = _make_icicle())
	for i in _p.wave_mesh.size():
		out.append(func() -> void:
			var sh := ConcavePolygonShape3D.new()
			sh.backface_collision = true
			sh.set_faces(_p.wave_mesh[i][1])
			_shapes.append(sh))
	for w in _p.waves:
		out.append(func() -> void: _put_wave(w, wm[w[0]]))
	var sm := []
	var sh2 := []
	out.append(func() -> void:
		for q in _p.spire_mesh:
			sm.append(_amesh(q[0]))
			var c := ConvexPolygonShape3D.new()
			c.points = q[1]
			sh2.append(c))
	for key in _p.spires:
		out.append(func() -> void: _put_spires(sm[key[0]], sh2[key[0]], _p.spires[key]))
	for b in _p.bridges:
		out.append(func() -> void: _put_bridge(b))
	for L in terrain.lakes:
		out.append(func() -> void: _put_lake(L))
	for i in terrain.relics.size():
		out.append(func() -> void: _put_relic(i, terrain.relics[i]))
	return out

func _amesh(arr: Array) -> ArrayMesh:
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

## Прозрачный лёд теней не бросает — тень даёт невидимый двойник.
func _shadow(mi: GeometryInstance3D) -> void:
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sh := mi.duplicate() as GeometryInstance3D
	sh.material_override = shadow_mat
	sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	sh.transform = Transform3D.IDENTITY
	sh.visibility_range_end = 160.0
	mi.add_child(sh)

func _put_wave(w: Array, mesh: Mesh) -> void:
	var xf: Transform3D = w[1]
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = ice_mat
	add_child(mi)
	mi.global_transform = xf
	_shadow(mi)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = _shapes[w[0]]
	body.add_child(cs)
	add_child(body)
	body.global_transform = xf
	# сосульки под козырьком
	var r := RandomNumberGenerator.new()
	r.seed = hash(xf.origin)
	var lip: Array = _p.wave_mesh[w[0]][2]
	var xs := []
	for i in lip.size() - 1:
		for j in 2:
			if r.randf() < 0.75:
				var p: Vector3 = xf * (lip[i] as Vector3).lerp(lip[i + 1], r.randf())
				var big := r.randf() < 0.4
				var ln := r.randf_range(1.6, 3.2) if big else r.randf_range(0.4, 1.2)
				xs.append([p + xf.basis.z * r.randf_range(-1.0, -0.1) + Vector3(0, 0.35, 0), ln, big])
	if xs.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _icicle_mesh
	mm.instance_count = xs.size()
	for i in xs.size():
		var q: Array = xs[i]
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3(0.45 + q[1] * 0.32, q[1], 0.45 + q[1] * 0.32)), q[0]))
		if q[2]:
			var ck := Vector2i(floori(q[0].x / 24.0), floori(q[0].z / 24.0))
			if not _icicles.has(ck):
				_icicles[ck] = []
			_icicles[ck].append([q[0], q[1], mm, i, 0, 0.0])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = ice_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 260.0
	add_child(mmi)

## Сосулька: основание в нуле, остриё внизу (−1).
func _make_icicle() -> ArrayMesh:
	var b := Trees.Builder.new()
	var rows := []
	var cols := []
	for i in 9:
		var t := float(i) / 8.0
		var row := PackedVector3Array()
		var cr := PackedColorArray()
		for k in 10:
			var an := TAU * k / 10.0
			var r := 0.24 * pow(1.0 - t, 0.9) * (1.0 + 0.12 * sin(t * 20.0)) + 0.004
			row.append(Vector3(cos(an) * r, -t, sin(an) * r))
			cr.append(Color(0, 0.9, 0))
		rows.append(row)
		cols.append(cr)
	b.tube(rows, cols)
	return _amesh(_pack(b)[0])

func _put_spires(mesh: Mesh, shape: Shape3D, xfs: Array) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	var body := StaticBody3D.new()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
		var so := body.create_shape_owner(body)
		body.shape_owner_set_transform(so, xfs[i])
		body.shape_owner_add_shape(so, shape)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = ice_mat
	mmi.visibility_range_end = 900.0
	add_child(mmi)
	_shadow(mmi)
	add_child(body)

func _put_bridge(b: Array) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _amesh(b[0])
	mi.material_override = ice_mat
	add_child(mi)
	_shadow(mi)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := ConcavePolygonShape3D.new()
	sh.backface_collision = true
	sh.set_faces(b[1])
	cs.shape = sh
	body.add_child(cs)
	add_child(body)

# ---------------- озёра ----------------

func _put_lake(L: Array) -> void:
	var c: Vector3 = L[0]
	var cells := []
	var body := StaticBody3D.new()
	body.set_meta("lake", true)
	var hex := PackedVector3Array()
	var b := Trees.Builder.new()
	var top := PackedVector3Array()
	var bot := PackedVector3Array()
	var rc := PackedColorArray()
	for k in 6:
		var d := Vector3(cos(TAU * (k + 0.5) / 6.0), 0, sin(TAU * (k + 0.5) / 6.0)) * HEX
		top.append(d)
		bot.append(d * 1.0 - Vector3(0, 0.35, 0))
		rc.append(Color(0, 0.3, 0))
		hex.append(d)
		hex.append(d - Vector3(0, 0.35, 0))
	var ctr := PackedVector3Array()
	for k in 6:
		ctr.append(top[k] * 0.001)
	b.tube([ctr, top], [rc, rc])
	b.tube([top, bot], [rc, rc])
	var shape := ConvexPolygonShape3D.new()
	shape.points = hex
	var sx := HEX * sqrt(3.0)
	var sz := HEX * 1.5
	var n := int(L[1] * 1.25 / sz) + 1
	for j in range(-n, n + 1):
		for i in range(-n, n + 1):
			var p := Vector3((i + (0.5 if j % 2 != 0 else 0.0)) * sx, 0, j * sz)
			var e: float = terrain.lake_e(L, c.x + p.x, c.z + p.z)
			if e > 0.8:
				continue
			# у берега лёд толстый; у самой стены толстый только перед проходом
			var thin := e < -3.2
			if L.size() > 4 and terrain.wall_s(terrain._king, c.x + p.x, c.z + p.z) < 5.0 and p.x * L[3] < -8.0:
				thin = true
			var so := body.create_shape_owner(body)
			body.shape_owner_set_transform(so, Transform3D(Basis.IDENTITY, p))
			body.shape_owner_add_shape(so, shape)
			# [место, владелец формы, номер, нагрузка, сломана, таймер, тонкая?]
			cells.append([p, so, cells.size(), 0.0, false, 0.0, thin])
	# тело — в мир только со всеми плитками сразу (так быстрее)
	add_child(body)
	body.global_position = c
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _amesh(_pack(b)[0])
	mm.instance_count = cells.size()
	for q in cells:
		mm.set_instance_transform(q[2], Transform3D(Basis.IDENTITY, q[0]))
		mm.set_instance_custom_data(q[2], Color(0, 0, 0, 0))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = lake_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 900.0
	add_child(mmi)
	mmi.global_position = c
	var water := MeshInstance3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 48:
		for an: float in [-1.0, TAU * k / 48.0, TAU * (k + 1) / 48.0]:
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3.ZERO if an < 0.0 else Vector3(cos(an), 0, sin(an)) * _shore(L, an))
	water.mesh = st.commit()
	water.material_override = water_mat
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)
	water.global_position = c - Vector3(0, 0.42, 0)
	_lakes.append([L, body, mm, cells, {}])

## Сколько метров от середины озера до берега в эту сторону.
func _shore(L: Array, an: float) -> float:
	var lo := 0.0
	var hi: float = L[1] * 1.4
	for i in 12:
		var m := (lo + hi) * 0.5
		if terrain.lake_e(L, L[0].x + cos(an) * m, L[0].z + sin(an) * m) < -0.2:
			lo = m
		else:
			hi = m
	return lo

func _cell_at(lk: Array, p: Vector3) -> Array:
	var best: Array = []
	var bd := INF
	for q in lk[3]:
		var d := Vector2(q[0].x + lk[0][0].x - p.x, q[0].z + lk[0][0].z - p.z).length_squared()
		if d < bd:
			bd = d
			best = q
	return best if bd < HEX * HEX * 1.2 else []

func _break_cell(lk: Array, q: Array) -> void:
	if q[4]:
		return
	q[4] = true
	q[5] = REFREEZE
	lk[4][q[2]] = q
	(lk[1] as StaticBody3D).shape_owner_set_disabled(q[1], true)
	(lk[2] as MultiMesh).set_instance_transform(q[2], Transform3D(Basis.from_scale(Vector3.ONE * 0.001), q[0] - Vector3(0, 3, 0)))

## Проломить лёд вокруг точки.
func break_ice(at: Vector3, r := 2.3) -> bool:
	for lk in _lakes:
		var c: Vector3 = lk[0][0]
		if Vector2(at.x - c.x, at.z - c.z).length() > lk[0][1] * 1.3 + 2.0 or absf(at.y - c.y) > 4.0:
			continue
		for q in lk[3]:
			if Vector2(q[0].x + c.x - at.x, q[0].z + c.z - at.z).length() < r:
				_break_cell(lk, q)
		_sound(SND_SPLASH, Vector3(at.x, c.y, at.z), -2.0)
		_puff(Vector3(at.x, c.y, at.z), 70, 1.6)
		return true
	return false

func _update_lakes(delta: float) -> void:
	var p := hero.global_position
	hero.water_y = -INF
	var on_lake := false
	if hero.is_on_floor():
		for k in hero.get_slide_collision_count():
			var col := hero.get_slide_collision(k).get_collider()
			if col and col.has_meta("lake"):
				on_lake = true
	for lk in _lakes:
		var c: Vector3 = lk[0][0]
		var d := Vector2(p.x - c.x, p.z - c.z).length()
		var near: bool = d < lk[0][1] * 1.3 + 3.0 and absf(p.y - c.y) < 6.0
		var mm: MultiMesh = lk[2]
		# вода
		if near and terrain.lake_at(p.x, p.z) == lk[0] and p.y < c.y - 0.15:
			hero.water_y = c.y - 0.42
			if not hero.in_water:
				hero.in_water = true
				survival.warmth = maxf(0.0, survival.warmth - WATER_COLD)
				_sound(SND_SPLASH, p, 0.0)
				_puff(Vector3(p.x, c.y, p.z), 60, 1.4)
				toast.emit("Провалился в ледяную воду! Пробел — выпрыгнуть на лёд")
			else:
				survival.warmth = maxf(0.0, survival.warmth - 5.0 * delta)
		var under: Array = _cell_at(lk, p) if near and on_lake else []
		# считаем только плитки, с которыми что-то происходит
		var act: Dictionary = lk[4]
		if not under.is_empty():
			for q in lk[3]:
				if q[6] and q[0].distance_to(under[0]) < HEX * 1.1:
					act[q[2]] = q
		for q in act.values():
			if not q[4] and q[3] <= 0.0 and (under.is_empty() or q != under):
				act.erase(q[2])
			if q[4]:
				q[5] -= delta
				if q[5] <= 0.0 and Vector2(q[0].x + c.x - p.x, q[0].z + c.z - p.z).length() > 7.0:
					q[4] = false
					q[3] = 0.0
					(lk[1] as StaticBody3D).shape_owner_set_disabled(q[1], false)
					mm.set_instance_transform(q[2], Transform3D(Basis.IDENTITY, q[0]))
					mm.set_instance_custom_data(q[2], Color(0, 0, 0, 0))
			elif not under.is_empty() and q[6] and (q == under or q[0].distance_to(under[0]) < HEX * 1.1):
				var was: float = q[3]
				q[3] += delta * (1.0 if q == under else 0.5)
				if was < THIN_S * 0.4 and q[3] >= THIN_S * 0.4 and q == under:
					_sound(SND_CRACK.pick_random(), p, -3.0)
					toast.emit("Лёд трещит! Не стой на месте")
				mm.set_instance_custom_data(q[2], Color(clampf(q[3] / THIN_S, 0.0, 1.0), 0, 0, 0))
				if q[3] >= THIN_S and q == under:
					break_ice(p, 2.3)
			elif q[3] > 0.0:
				q[3] = maxf(0.0, q[3] - delta * 0.25)
				mm.set_instance_custom_data(q[2], Color(clampf(q[3] / THIN_S, 0.0, 1.0), 0, 0, 0))
	if hero.water_y == -INF:
		hero.in_water = false

# ---------------- сосульки ----------------

func _update_icicles(delta: float) -> void:
	var p := hero.global_position
	var hs := Vector2(hero.velocity.x, hero.velocity.z).length()
	var loud: bool = hero.is_on_floor() and hs > hero.WALK + 0.5
	var ck := Vector2i(floori(p.x / 24.0), floori(p.z / 24.0))
	for i in range(-1, 2):
		for j in range(-1, 2):
			for q in _icicles.get(ck + Vector2i(i, j), []):
				if q[4] == 2:
					continue
				var at: Vector3 = q[0]
				var mm: MultiMesh = q[2]
				if q[4] == 0:
					# от бега дрожат только те, что почти над головой
					if loud and at.y > p.y + 1.0 and at.y < p.y + 30.0 and Vector2(at.x - p.x, at.z - p.z).length() < 4.0 and randf() < delta * 2.2:
						q[4] = 1
						q[5] = 0.75
						_sound(SND_CRACK.pick_random(), at, -8.0)
						toast.emit("Сосульки дрожат! Иди тише")
				else:
					q[5] -= delta
					var xf := mm.get_instance_transform(q[3])
					xf.origin = at + Vector3(randf_range(-0.05, 0.05), 0, randf_range(-0.05, 0.05))
					mm.set_instance_transform(q[3], xf)
					if q[5] <= 0.0:
						q[4] = 2
						_drop_icicle(q, xf)
	for f in _falling.duplicate():
		var n: MeshInstance3D = f[0]
		f[1] += 16.0 * delta
		n.global_position.y -= f[1] * delta
		var tip := n.global_position - Vector3(0, f[2], 0)
		var rel := p - tip
		if Vector2(rel.x, rel.z).length() < 0.85 and rel.y > -1.5 and rel.y < f[2]:
			hero.death_cause = "Тебя пришибло сосулькой…"
			hero.take_hit(ICICLE_DMG, Vector3(rel.x, 0.4, rel.z).normalized() * 4.0)
			toast.emit("Сосулька! −%d" % int(ICICLE_DMG))
			_shatter(f, tip)
			continue
		if f[3] - n.global_position.y < 2.5:
			continue        # ещё не отделилась от козырька
		var sp := get_world_3d().direct_space_state
		var q := PhysicsRayQueryParameters3D.create(tip + Vector3(0, 1.2, 0), tip - Vector3(0, 0.1, 0))
		q.exclude = [hero.get_rid()]
		if not sp.intersect_ray(q).is_empty() or tip.y < terrain.height_at(tip.x, tip.z) - 1.0:
			_shatter(f, tip)

func _drop_icicle(q: Array, xf: Transform3D) -> void:
	(q[2] as MultiMesh).set_instance_transform(q[3], Transform3D(Basis.from_scale(Vector3.ONE * 0.001), q[0]))
	var mi := MeshInstance3D.new()
	mi.mesh = _icicle_mesh
	mi.material_override = ice_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_transform = Transform3D(xf.basis, q[0] - Vector3(0, 0.4, 0))
	_falling.append([mi, 0.0, q[1], mi.global_position.y])

func _shatter(f: Array, at: Vector3) -> void:
	_sound(SND_ICICLE.pick_random(), at, 0.0)
	_puff(at, 40, 0.7)
	(f[0] as Node).queue_free()
	_falling.erase(f)

# ---------------- мелочи ----------------

func _sound(s: AudioStream, at: Vector3, db: float) -> void:
	var a := AudioStreamPlayer3D.new()
	a.stream = s
	a.volume_db = db
	a.unit_size = 12.0
	a.pitch_scale = randf_range(0.92, 1.08)
	add_child(a)
	a.global_position = at
	a.play()
	a.finished.connect(a.queue_free)

## Брызги льда.
func _puff(at: Vector3, n: int, size: float) -> void:
	var p := GPUParticles3D.new()
	p.amount = n
	p.lifetime = 1.0
	p.one_shot = true
	p.explosiveness = 1.0
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = size * 0.6
	pm.direction = Vector3.UP
	pm.spread = 65.0
	pm.initial_velocity_min = 1.5
	pm.initial_velocity_max = 5.5
	pm.gravity = Vector3(0, -11, 0)
	pm.scale_min = 0.4
	pm.scale_max = 1.3
	p.process_material = pm
	var m := BoxMesh.new()
	m.size = Vector3(0.09, 0.07, 0.11)
	var mt := StandardMaterial3D.new()
	mt.albedo_color = Color(0.80, 0.92, 0.98)
	mt.roughness = 0.2
	m.material = mt
	p.draw_pass_1 = m
	add_child(p)
	p.global_position = at
	p.emitting = true
	get_tree().create_timer(2.5).timeout.connect(p.queue_free)

func _physics_process(delta: float) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	var p := hero.global_position
	if hero.flying or not terrain.in_kingdom(p.x, p.z, -30.0):
		hero.water_y = -INF
		hero.in_water = false
		return
	_update_lakes(delta)
	_update_icicles(delta)

# ---------------- вмёрзшие вещи ----------------

func _put_relic(i: int, at: Vector2) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = hash([i, at])
	var g: float = terrain.height_at(at.x, at.y)
	var c := Vector3(at.x, g + 1.05, at.y)
	var size := Vector3(2.5, 1.9, 2.1)
	var ice := MeshInstance3D.new()
	var sd := r.randi() & 0xffff
	ice.mesh = Blob.mesh(sd, 0.22, size)
	var mt := _ice()
	mt.render_priority = -19
	ice.material_override = mt
	ice.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ice)
	var yaw := r.randf() * TAU
	ice.global_transform = Transform3D(Basis(Vector3.UP, yaw), c)
	ice.set_instance_shader_parameter("window_at", Vector4(c.x, c.y, c.z, 5.5))
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var hull := ConvexPolygonShape3D.new()
	hull.points = Blob.points(sd, 0.22, size)
	cs.shape = hull
	body.add_child(cs)
	add_child(body)
	body.global_transform = ice.global_transform
	var n := Node3D.new()
	add_child(n)
	n.global_transform = Transform3D(Basis(Vector3.UP, yaw + 0.4) * Basis(Vector3.BACK, r.randf_range(-0.25, 0.25)), c)
	match i % 4:
		0: _skis(n)
		1: _backpack(n)
		2: _tent(n)
		3: _lantern(n)
	for ch in n.get_children():
		(ch as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(ch as MeshInstance3D).visibility_range_end = 200.0

func _part(n: Node3D, m: Mesh, col: Color, pos: Vector3, rot := Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	var mt := StandardMaterial3D.new()
	mt.albedo_color = col
	mt.roughness = 0.8
	mi.material_override = mt
	mi.position = pos
	mi.rotation = rot
	n.add_child(mi)

func _cap(r: float, h: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = r
	m.height = h
	m.radial_segments = 16
	m.rings = 6
	return m

func _box(s: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = s
	return m

func _skis(n: Node3D) -> void:
	for s in [-1.0, 1.0]:
		_part(n, _box(Vector3(0.13, 2.1, 0.035)), Color(0.80, 0.22, 0.16), Vector3(0.16 * s, 0, 0.06 * s), Vector3(0, 0, 0.35 * s))
		_part(n, _box(Vector3(0.14, 0.22, 0.08)), Color(0.16, 0.15, 0.17), Vector3(0.13 * s, -0.05, 0.1 * s), Vector3(0, 0, 0.35 * s))
		_part(n, _cap(0.02, 1.8), Color(0.60, 0.44, 0.26), Vector3(0.62 * s, -0.05, -0.1), Vector3(0.1, 0, -0.2 * s))

func _backpack(n: Node3D) -> void:
	_part(n, _cap(0.42, 1.25), Color(0.24, 0.40, 0.24), Vector3.ZERO)
	_part(n, _cap(0.30, 0.85), Color(0.29, 0.47, 0.28), Vector3(0, -0.12, 0.28))
	_part(n, _cap(0.17, 1.05), Color(0.72, 0.52, 0.24), Vector3(0, 0.66, 0), Vector3(0, 0, PI / 2))
	for s in [-1.0, 1.0]:
		_part(n, _box(Vector3(0.07, 0.9, 0.03)), Color(0.36, 0.23, 0.13), Vector3(0.2 * s, 0.05, 0.50))

func _tent(n: Node3D) -> void:
	var p := PrismMesh.new()
	p.size = Vector3(2.0, 1.3, 1.5)
	_part(n, p, Color(0.88, 0.58, 0.18), Vector3(0, -0.1, 0), Vector3(0, 0, 0.12))
	_part(n, _box(Vector3(0.5, 0.75, 0.02)), Color(0.22, 0.15, 0.1), Vector3(0.02, -0.34, 0.76), Vector3(0, 0, 0.12))
	_part(n, _cap(0.03, 1.5), Color(0.5, 0.36, 0.22), Vector3(-0.05, 0.0, 0.78), Vector3(0, 0, 0.12))

func _lantern(n: Node3D) -> void:
	var c := CylinderMesh.new()
	c.top_radius = 0.24
	c.bottom_radius = 0.28
	c.height = 0.5
	_part(n, c, Color(0.98, 0.80, 0.36), Vector3.ZERO)
	var d := CylinderMesh.new()
	d.top_radius = 0.12
	d.bottom_radius = 0.34
	d.height = 0.22
	_part(n, d, Color(0.26, 0.24, 0.26), Vector3(0, 0.36, 0))
	_part(n, d, Color(0.26, 0.24, 0.26), Vector3(0, -0.34, 0))
	var t := TorusMesh.new()
	t.inner_radius = 0.19
	t.outer_radius = 0.23
	_part(n, t, Color(0.26, 0.24, 0.26), Vector3(0, 0.58, 0), Vector3(PI / 2, 0, 0))
