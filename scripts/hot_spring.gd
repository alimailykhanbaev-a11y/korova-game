extends Node3D
## Горячий источник на Крутых скалах (20.12.2026, вместо «тёплых расщелин»): маленькое тёплое озерцо.
## Где стоит — terrain.springs (_plan_springs), чашу в земле вырезает terrain._carve_springs.
## Вода бирюзовая (hot_spring.gdshader) стоит чуть выше берега, край прячут камни по кругу;
## вокруг подтаявший снег — мокрый камень и мох; пар клубами. Греет: рядом — как костёр
## (центр добавлен в survival.fires, main.gd), в воде — ещё сильнее (IN_HEAT).

const Trees := preload("res://scripts/trees.gd")
const Cabin := preload("res://scripts/cabin.gd")
const IN_HEAT := 18.0          # в воде: сверх костра, тепла в секунду
const STONE_D := Color(0.30, 0.29, 0.30)
const STONE_L := Color(0.55, 0.53, 0.52)
const WET := Color(0.56, 0.56, 0.58)      # подтаявший мокрый снег и камень
const MOSS := Color(0.50, 0.60, 0.42)

var c := Vector3.ZERO          # середина на уровне берега
var r := 2.0                   # радиус воды
var water_y := 0.0
var hero: Node3D
var survival: Node
var rng := RandomNumberGenerator.new()

func setup(s: Dictionary, lip: float) -> void:
	c = s.p
	r = s.r
	position = c
	water_y = c.y + lip
	rng.seed = hash([c.x, c.z, "источник"])
	_water(lip)
	_melt()
	_stones()
	_steam()

## Стоит ли точка в воде (по пояс).
func in_water(p: Vector3) -> bool:
	return Vector2(p.x - c.x, p.z - c.z).length() < r + 0.15 and p.y < water_y + 0.3

func _process(delta: float) -> void:
	if hero == null or survival == null or not is_instance_valid(hero):
		return
	if in_water(hero.global_position) and survival.warmth < survival.WARMTH_MAX:
		survival.warmth = minf(survival.WARMTH_MAX, survival.warmth + IN_HEAT * delta)

# ---------- вода ----------
func _water(lip: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 48
	var rings := 6
	for k in rings:
		var a0 := r * k / rings
		var a1 := r * (k + 1) / rings
		for i in seg:
			var t0 := TAU * i / seg
			var t1 := TAU * (i + 1) / seg
			var p := [Vector3(cos(t0) * a0, 0, sin(t0) * a0), Vector3(cos(t0) * a1, 0, sin(t0) * a1),
				Vector3(cos(t1) * a1, 0, sin(t1) * a1), Vector3(cos(t1) * a0, 0, sin(t1) * a0)]
			for q: Vector3 in [p[0], p[2], p[1], p[0], p[3], p[2]]:
				st.set_normal(Vector3.UP)
				st.set_uv(Vector2(q.x, q.z))
				st.add_vertex(q)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := ShaderMaterial.new()
	m.shader = preload("res://scripts/hot_spring.gdshader")
	m.set_shader_parameter("radius", r)
	mi.material_override = m
	mi.position.y = lip
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

# ---------- подтаявший снег: мокрый камень и мох пятнами ----------
func _melt() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 40
	var ns := FastNoiseLite.new()
	ns.seed = rng.randi()
	ns.frequency = 0.6
	var outer := []
	for i in seg + 1:
		var o := r + 1.3 + 0.9 * (0.5 + 0.5 * ns.get_noise_1d(i * 3.0))
		outer.append(o)
	for i in seg:
		var t0 := TAU * i / seg
		var t1 := TAU * (i + 1) / seg
		var o0: float = outer[i]
		var o1: float = outer[i + 1]
		# три кольца: у камней мокро, к краю пятнами, край прозрачный — сливается со снегом
		var rr := [r - 0.05, r + 0.6, lerpf(r + 0.6, o0, 0.6), o0]
		var rr1 := [r - 0.05, r + 0.6, lerpf(r + 0.6, o1, 0.6), o1]
		var al := [1.0, 0.95, 0.6, 0.0]
		for k in 3:
			var p := [Vector3(cos(t0) * rr[k], 0, sin(t0) * rr[k]), Vector3(cos(t0) * rr[k + 1], 0, sin(t0) * rr[k + 1]),
				Vector3(cos(t1) * rr1[k + 1], 0, sin(t1) * rr1[k + 1]), Vector3(cos(t1) * rr1[k], 0, sin(t1) * rr1[k])]
			var aa := [al[k], al[k + 1], al[k + 1], al[k]]
			for j: int in [0, 2, 1, 0, 3, 2]:
				var q: Vector3 = p[j]
				var mk := clampf(ns.get_noise_2d((c.x + q.x) * 1.7, (c.z + q.z) * 1.7) * 1.6 + 0.2, 0.0, 1.0)
				var col := WET.lerp(MOSS, mk * 0.7).lerp(Color(0.86, 0.89, 0.94), 0.0 if aa[j] > 0.9 else 0.35)
				col.a = aa[j]
				st.set_color(col)
				st.set_normal(Vector3.UP)
				st.add_vertex(q)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.45
	m.roughness = 0.6
	m.metallic_specular = 0.4
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	mi.position.y = 0.06
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

# ---------- камни по краю ----------
func _stones() -> void:
	var b = Trees.Builder.new()
	var n := int(ceil(TAU * r / 0.5))
	for i in n:
		var a := TAU * (i + rng.randf_range(-0.2, 0.2)) / n
		var s := rng.randf_range(0.26, 0.4)
		var d := r + s * 0.35
		var at := Vector3(cos(a) * d, s * 0.18, sin(a) * d)
		b.stone(at, Vector3(s * 1.15, s * 0.62, s), rng.randi() & 0xffff, 2, STONE_D, STONE_L.lerp(WET, rng.randf() * 0.5), 0.3)
	# пара валунов побольше с одной стороны — чтобы было не идеально кругло
	var a0 := rng.randf() * TAU
	for k in 2:
		var a := a0 + k * 0.5
		var s := r * rng.randf_range(0.2, 0.27)
		var at := Vector3(cos(a) * (r + s * 0.7), s * 0.3, sin(a) * (r + s * 0.7))
		b.stone(at, Vector3(s * 1.2, s * 0.85, s), rng.randi() & 0xffff, 3, STONE_D, STONE_L, 0.6)
	var mi := MeshInstance3D.new()
	mi.mesh = b.commit(Cabin.flat_mat())
	add_child(mi)

# ---------- пар клубами ----------
func _steam() -> void:
	var p := GPUParticles3D.new()
	p.amount = int(16 + r * 8)
	p.lifetime = 5.0
	p.preprocess = 5.0
	p.visibility_aabb = AABB(Vector3(-r - 4, -1, -r - 4), Vector3(2 * r + 8, 12, 2 * r + 8))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = r * 0.8
	pm.emission_shape_scale = Vector3(1, 0.05, 1)
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 15.0
	pm.initial_velocity_min = 0.35
	pm.initial_velocity_max = 0.75
	pm.gravity = Vector3(0.12, 0.08, 0.05)
	pm.damping_min = 0.02
	pm.damping_max = 0.06
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.angular_velocity_min = -12.0
	pm.angular_velocity_max = 12.0
	pm.scale_min = 0.8
	pm.scale_max = 1.3
	var sc := Curve.new()
	sc.add_point(Vector2(0.0, 0.5))
	sc.add_point(Vector2(0.5, 1.4))
	sc.add_point(Vector2(1.0, 2.3))
	var sct := CurveTexture.new()
	sct.curve = sc
	pm.scale_curve = sct
	var gr := Gradient.new()
	gr.set_offset(0, 0.0)
	gr.set_color(0, Color(1, 1, 1, 0.0))
	gr.set_offset(1, 1.0)
	gr.set_color(1, Color(1, 1, 1, 0.0))
	gr.add_point(0.18, Color(1.0, 1.0, 1.0, 0.42))
	gr.add_point(0.6, Color(0.96, 0.98, 1.0, 0.3))
	var gt := GradientTexture1D.new()
	gt.gradient = gr
	pm.color_ramp = gt
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(1.3, 1.3)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _puff_tex()
	m.disable_receive_shadows = true
	q.material = m
	p.draw_pass_1 = q
	p.position.y = 0.25
	add_child(p)

static var _puff: Texture2D
static func _puff_tex() -> Texture2D:
	if _puff != null:
		return _puff
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.45, Color(1, 1, 1, 0.7))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	_puff = t
	return t
