extends Node3D
## Костёр и маленький лагерь за проходом (костёр, палатка, брёвна). В начальном лагере — только костёр.
## Подошёл живой игрок — костёр вспыхивает: игра сохранилась, погибшие ожили (решает main.gd).
## Стиль построек — гладкие простые формы, приглушённые природные цвета (как cabin.gd).

const Trees := preload("res://scripts/trees.gd")
const Look := preload("res://scripts/items_look.gd")
const Cabin := preload("res://scripts/cabin.gd")
const NEAR := 3.4              # подошёл к костру
const AWAY := 9.0              # ушёл: в следующий раз сохранит снова
const FLARE_S := 1.8
const CANVAS := Color(0.60, 0.55, 0.40)
const CANVAS_IN := Color(0.30, 0.25, 0.18)
const WOOD := Color(0.46, 0.33, 0.23)
const STONE := Color(0.46, 0.46, 0.47)
const BED := Color(0.50, 0.30, 0.24)
const TL := 2.9                # палатка: длина, полуширина, высота
const TW := 1.35
const TH := 1.8

var fire_at := Vector3.ZERO    # середина костра на земле
var tent := false
var armed := true              # этот костёр ещё не сработал с тех пор, как все отошли
var flare_t := 0.0
var flames := []
var light: OmniLight3D
var burst: GPUParticles3D
var whoosh: AudioStreamPlayer3D
var t := 0.0

## at — середина лагеря, side — в какую сторону от тропы он стоит (тропа с другой стороны). with_tent = false — один костёр.
func setup(at: Vector3, side: float, with_tent: bool) -> void:
	tent = with_tent
	global_position = at
	if tent:
		rotation.y = 0.0 if side > 0.0 else PI      # палатка — от тропы дальше, входом к ней
	fire_at = to_global(Vector3(-1.3, 0, 0)) if tent else at
	_fire(to_local(fire_at))
	if tent:
		_tent(Vector3(2.9, 0, 0))
		_seats(to_local(fire_at))

func _solid(center: Vector3, size: Vector3, yaw := 0.0) -> void:
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	b.add_child(cs)
	b.position = center
	b.rotation.y = yaw
	add_child(b)

func _mesh(b, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = b.commit(mat)
	add_child(mi)
	return mi

static func log_tube(b, a: Vector3, c: Vector3, r: float, col: Color) -> void:
	var d := (c - a).normalized()
	var cut := col.lerp(Color(0.86, 0.72, 0.52), 0.6)
	Look.tube(b, [a, a, a + d * 0.004, a + d * r * 0.35, a.lerp(c, 0.5), c - d * r * 0.35, c - d * 0.004, c, c],
		[0.0, r * 0.8, r * 0.86, r, r * 1.03, r, r * 0.86, r * 0.8, 0.0], [cut, cut, col, col, col, col, col, cut, cut], 14)

# ---------- костёр ----------
func _fire(at: Vector3) -> void:
	var b = Trees.Builder.new()
	for i in 9:
		var a := TAU * i / 9.0 + 0.2
		var s := 0.15 + 0.035 * sin(i * 2.7)
		b.stone(at + Vector3(cos(a) * 0.62, 0.05, sin(a) * 0.62), Vector3(s * 1.2, s * 0.85, s), 40 + i, 2, STONE.darkened(0.3), STONE, at.y + 0.2)
	for i in 4:
		var a := TAU * i / 4.0 + 0.4
		var d := Vector3(cos(a), 0, sin(a))
		log_tube(b, at + d * 0.52 + Vector3(0, 0.06, 0), at + d * 0.03 + Vector3(0, 0.42, 0), 0.075, WOOD.darkened(0.15 + 0.05 * i))
	_mesh(b, Cabin.flat_mat())
	b = Trees.Builder.new()
	Look.ball(b, at + Vector3(0, 0.02, 0), Vector3(0.42, 0.07, 0.42), Color(0.9, 0.3, 0.08))
	var em := StandardMaterial3D.new()
	em.albedo_color = Color(0.12, 0.06, 0.05)
	em.emission_enabled = true
	em.emission = Color(1.0, 0.32, 0.06)
	em.emission_energy_multiplier = 1.1
	_mesh(b, em)
	for q in [[Vector3(0, 0.1, 0), 3.0], [Vector3(-0.17, 0.06, 0.08), 2.0], [Vector3(0.18, 0.06, -0.05), 2.1]]:
		var fl := Look.flame()
		(fl.mesh as QuadMesh).size *= q[1]
		(fl.mesh as QuadMesh).center_offset *= q[1]
		fl.position = at + q[0]
		add_child(fl)
		flames.append(fl)
	light = OmniLight3D.new()
	light.light_color = Color(1.0, 0.62, 0.32)
	light.light_energy = 2.5
	light.omni_range = 11.0
	light.shadow_enabled = true
	light.shadow_bias = 0.06
	light.position = at + Vector3(0, 1.0, 0)
	add_child(light)
	burst = _sparks(at, 46, 1.5, 2.2, 4.2)
	burst.one_shot = true
	burst.explosiveness = 0.75
	burst.emitting = false
	_sparks(at, 10, 1.3, 0.8, 1.6).emitting = true
	var snd := AudioStreamPlayer3D.new()
	var os: AudioStreamOggVorbis = load("res://assets/sounds/fire_loop.ogg").duplicate()
	os.loop = true
	snd.stream = os
	snd.unit_size = 3.0
	snd.max_distance = 28.0
	snd.volume_db = -16.0
	snd.position = at
	add_child(snd)
	snd.play.call_deferred()
	whoosh = AudioStreamPlayer3D.new()
	whoosh.stream = _whoosh()
	whoosh.unit_size = 5.0
	whoosh.volume_db = -9.0
	whoosh.position = at
	add_child(whoosh)
	_solid(at + Vector3(0, 0.2, 0), Vector3(0.9, 0.5, 0.9))

func _sparks(at: Vector3, n: int, life: float, v0: float, v1: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = n
	p.lifetime = life
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-3, -1, -3), Vector3(6, 8, 6))
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = 0.2
	m.direction = Vector3.UP
	m.spread = 20.0
	m.initial_velocity_min = v0
	m.initial_velocity_max = v1
	m.gravity = Vector3(0.1, 0.6, 0)
	m.damping_min = 0.8
	m.damping_max = 1.8
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.85, 0.4, 1.0))
	g.set_color(1, Color(1.0, 0.25, 0.05, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	m.color_ramp = gt
	p.process_material = m
	var q := QuadMesh.new()
	q.size = Vector2(0.045, 0.045)
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	fm.vertex_color_use_as_albedo = true
	var dg := Gradient.new()
	dg.set_color(0, Color(1, 1, 1, 1))
	dg.set_color(1, Color(1, 1, 1, 0))
	var dt := GradientTexture2D.new()
	dt.gradient = dg
	dt.fill = GradientTexture2D.FILL_RADIAL
	dt.fill_from = Vector2(0.5, 0.5)
	dt.fill_to = Vector2(0.5, 0.0)
	dt.width = 32
	dt.height = 32
	fm.albedo_texture = dt
	q.material = fm
	p.draw_pass_1 = q
	p.position = at + Vector3(0, 0.35, 0)
	add_child(p)
	return p

## Тихий мягкий «фух» разгоревшегося огня.
static var _wav: AudioStreamWAV
static func _whoosh() -> AudioStreamWAV:
	if _wav != null:
		return _wav
	var rate := 22050
	var n := int(rate * 1.3)
	var data := PackedByteArray()
	data.resize(n * 2)
	var r := RandomNumberGenerator.new()
	r.seed = 9
	var lp := 0.0
	for i in n:
		var u := float(i) / n
		var env := smoothstep(0.0, 0.16, u) * pow(1.0 - u, 2.2)
		lp += (r.randf_range(-1.0, 1.0) - lp) * lerpf(0.10, 0.03, u)
		data.encode_s16(i * 2, int(clampf(lp * env * 3.4, -1.0, 1.0) * 22000.0))
	_wav = AudioStreamWAV.new()
	_wav.format = AudioStreamWAV.FORMAT_16_BITS
	_wav.mix_rate = rate
	_wav.data = data
	return _wav

func flare() -> void:
	flare_t = FLARE_S
	burst.restart()
	burst.emitting = true
	whoosh.play()

func near(p: Vector3) -> bool:
	return Vector2(p.x - fire_at.x, p.z - fire_at.z).length() < NEAR and absf(p.y - fire_at.y) < 2.5

func away(p: Vector3) -> bool:
	return p.distance_to(fire_at) > AWAY

## Место у костра: i-й по кругу.
func spot(i: int) -> Vector3:
	var a := PI * 0.75 + i * 0.75
	return to_global(to_local(fire_at) + Vector3(cos(a), 0, sin(a)) * 1.9)

## Где лежит жаровня, которую забыли внизу.
func brazier_spot() -> Vector3:
	return to_global(to_local(fire_at) + Vector3(0.9, 0, -1.5))

func _process(delta: float) -> void:
	t += delta
	flare_t = maxf(0.0, flare_t - delta)
	var u := 1.0 - flare_t / FLARE_S
	var k := smoothstep(0.0, 0.14, u) * smoothstep(1.0, 0.3, u) if flare_t > 0.0 else 0.0
	light.light_energy = 2.3 + sin(t * 9.0) * 0.25 + sin(t * 23.0) * 0.18 + sin(t * 5.3) * 0.2 + k * 4.5
	light.omni_range = 11.0 + k * 6.0
	for fl in flames:
		# размер огня в шейдере не от масштаба узла — растим сам лист
		var q: QuadMesh = fl.mesh
		if not fl.has_meta("s"):
			fl.set_meta("s", [q.size, q.center_offset])
		var was: Array = fl.get_meta("s")
		if k > 0.0 or q.size != was[0]:
			q.size = was[0] * Vector2(1.0 + k * 0.35, 1.0 + k * 0.95)
			q.center_offset = was[1] * Vector3(1, 1.0 + k * 0.95, 1)

# ---------- палатка ----------
## Вход смотрит на −X (к костру).
func _tent(at: Vector3) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var nu := 14
	var nv := 10
	# бок: u — вдоль конька от входа, v — от конька к земле; ткань чуть провисает
	var pt := func(s: float, u: float, v: float) -> Vector3:
		var sag := sin(u * PI) * 0.09
		var y := TH * (1.0 - v) - sag * (1.0 - v)
		var z := s * (TW * v - 0.10 * sin(v * PI) * (0.6 + 0.4 * sin(u * PI)) + 0.12 * smoothstep(0.85, 1.0, v))
		return at + Vector3((u - 0.5) * TL, maxf(y, -0.04), z)
	for s: float in [-1.0, 1.0]:
		for i in nu:
			for j in nv:
				var q := [pt.call(s, float(i) / nu, float(j) / nv), pt.call(s, float(i + 1) / nu, float(j) / nv), pt.call(s, float(i + 1) / nu, float(j + 1) / nv), pt.call(s, float(i) / nu, float(j + 1) / nv)]
				var c := CANVAS.lerp(CANVAS.darkened(0.22), float(j) / nv)
				for k: int in ([0, 1, 2, 0, 2, 3] if s > 0.0 else [0, 2, 1, 0, 3, 2]):
					st.set_color(c)
					st.add_vertex(q[k])
	# задняя стенка и полотнища входа (откинуты в стороны)
	for s: float in [-1.0, 1.0]:
		var top := at + Vector3(TL * 0.5, TH - 0.02, 0)
		for v: Vector3 in ([top, at + Vector3(TL * 0.5, 0, 0), at + Vector3(TL * 0.5 - 0.02, 0, s * TW)] if s > 0.0 else [top, at + Vector3(TL * 0.5 - 0.02, 0, s * TW), at + Vector3(TL * 0.5, 0, 0)]):
			st.set_color(CANVAS.darkened(0.12))
			st.add_vertex(v)
		var fa := at + Vector3(-TL * 0.5, TH - 0.02, 0)
		var fb := at + Vector3(-TL * 0.5 + 0.02, 0, s * (TW + 0.06))
		var fc := at + Vector3(-TL * 0.5 - 0.30, 0.0, s * TW * 0.62)
		for v: Vector3 in ([fa, fb, fc] if s > 0.0 else [fa, fc, fb]):
			st.set_color(CANVAS.lightened(0.06))
			st.add_vertex(v)
	st.index()
	st.generate_normals()
	var m := Cabin.flat_mat()
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	add_child(mi)
	var b = Trees.Builder.new()
	for x: float in [-TL * 0.5 - 0.05, TL * 0.5 + 0.02]:
		log_tube(b, at + Vector3(x, -0.15, 0), at + Vector3(x, TH + 0.14, 0), 0.05, WOOD)
	log_tube(b, at + Vector3(-TL * 0.5 - 0.22, TH + 0.02, 0), at + Vector3(TL * 0.5 + 0.2, TH + 0.02, 0), 0.045, WOOD.lightened(0.06))
	# оттяжки с колышками
	for x: float in [-TL * 0.5, TL * 0.5]:
		for s: float in [-1.0, 1.0]:
			var a := at + Vector3(x, TH * 0.98, 0)
			var e := at + Vector3(x + signf(x) * 0.55, 0.06, s * (TW + 0.75))
			Look.tube(b, [a, a.lerp(e, 0.5) - Vector3(0, 0.04, 0), e], [0.012, 0.012, 0.012], [Color(0.74, 0.66, 0.50), Color(0.74, 0.66, 0.50), Color(0.74, 0.66, 0.50)], 6)
			log_tube(b, e + Vector3(0, -0.2, 0), e + Vector3(signf(x) * 0.04, 0.12, s * 0.06), 0.035, WOOD.darkened(0.1))
	# внутри: тёмный пол и скатанная постель
	Look.ball(b, at + Vector3(0.1, 0.02, 0), Vector3(TL * 0.46, 0.03, TW * 0.85), CANVAS_IN)
	Look.ball(b, at + Vector3(0.25, 0.14, -0.45), Vector3(0.95, 0.15, 0.36), BED)
	Look.ball(b, at + Vector3(0.25, 0.14, 0.45), Vector3(0.95, 0.15, 0.36), BED.lerp(Color(0.34, 0.40, 0.34), 0.75))
	Look.ball(b, at + Vector3(1.0, 0.22, -0.45), Vector3(0.2, 0.12, 0.3), Color(0.80, 0.74, 0.62))
	Look.ball(b, at + Vector3(1.0, 0.22, 0.45), Vector3(0.2, 0.12, 0.3), Color(0.80, 0.74, 0.62))
	_mesh(b, Cabin.flat_mat())
	# бока твёрдые, внутрь можно заглянуть и зайти
	for s: float in [-1.0, 1.0]:
		_solid(at + Vector3(0, TH * 0.45, s * TW * 0.68), Vector3(TL, TH * 0.95, 0.5))
	_solid(at + Vector3(TL * 0.5, TH * 0.5, 0), Vector3(0.15, TH, TW * 1.6))

func _seats(fire: Vector3) -> void:
	var b = Trees.Builder.new()
	for q in [[2.35, 0.25], [-2.35, -0.2]]:
		var c := fire + Vector3(0.1, 0.2, q[0])
		var d := Vector3(cos(q[1]), 0, sin(q[1])) * 0.85
		log_tube(b, c - d, c + d, 0.24, WOOD.darkened(0.05))
		_solid(c, Vector3(1.6, 0.44, 0.44), -q[1])
	_mesh(b, Cabin.flat_mat())
