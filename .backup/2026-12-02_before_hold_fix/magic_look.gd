extends RefCounted
## Суперредкие (магические) вещи: всё, что отличает их от остальных.
## — тёмная магия: от вещи поднимается тёмно-фиолетовый дым с ядовито-зелёными струйками, по земле стелется дымка, тусклый зелёный свет «дышит»;
## — светящиеся прожилки на самой вещи: в цвете вершины альфа < 1 — светится (1 - альфа — сила).
## Таких цветов (ядовито-зелёный → тёмно-фиолетовый) больше ни у чего в игре нет.

const TEAL := Color(0.38, 1.0, 0.30)     # ядовито-зелёный (имя осталось старое)
const VIOLET := Color(0.50, 0.18, 0.92)

static var _glow_shader: Shader
static var _spark_mat: StandardMaterial3D
static var _chime: AudioStream

## Цвет сияния сейчас (для рамки ячейки и названия): плавно переливается.
static func shimmer(t: float, ph := 0.0) -> Color:
	return TEAL.lerp(VIOLET, 0.5 + 0.5 * sin(t * 1.7 + ph))

## Материал магической вещи: цвет вершин, светятся места с альфой < 1, свечение чуть дышит.
static func glow_mat(outline: Material) -> ShaderMaterial:
	if _glow_shader == null:
		_glow_shader = Shader.new()
		_glow_shader.code = """
shader_type spatial;
render_mode diffuse_lambert_wrap;
uniform float glow = 2.2;
varying vec4 col;
void vertex() { col = COLOR; }
void fragment() {
	vec3 c = pow(col.rgb, vec3(2.2));
	ALBEDO = c;
	ROUGHNESS = 0.45;
	RIM = 0.35;
	RIM_TINT = 0.6;
	float m = 1.0 - col.a;
	EMISSION = c * m * glow * (0.78 + 0.22 * sin(TIME * 2.3 + VERTEX.x * 6.0));
}
"""
	var m := ShaderMaterial.new()
	m.shader = _glow_shader
	m.next_pass = outline
	return m

## Тёмная магия вокруг вещи. s — размер (1 — вещь на земле), loud — свет, звук и дым по земле (в руке их нет).
## От вещи медленно поднимается густой тёмно-фиолетовый дым, в нём тлеют ядовито-зелёные струйки,
## по земле расползается тёмная дымка, вещь тускло подсвечена зелёным, свет медленно «дышит».
static func aura(s := 1.0, loud := true) -> Node3D:
	var n := Node3D.new()
	n.name = "Aura"
	# тёмный дым — тянется вверх, клубится, расползается и тает
	var dark := _smoke(20 if loud else 9, 4.0, s)
	dark.position.y = 0.22 * s
	dark.emission_sphere_radius = 0.14 * s
	dark.initial_velocity_min = 0.16 * s
	dark.initial_velocity_max = 0.30 * s
	dark.gravity = Vector3(0, 0.04 * s, 0)
	dark.mesh = _smoke_quad(0.75 * s, _smoke_mat(false))
	var g := Gradient.new()
	g.set_color(0, Color(0.10, 0.03, 0.14, 0.0))
	g.add_point(0.12, Color(0.08, 0.02, 0.12, 0.92))
	g.add_point(0.55, Color(0.05, 0.02, 0.08, 0.6))
	g.set_color(g.get_point_count() - 1, Color(0.04, 0.03, 0.05, 0.0))
	dark.color_ramp = g
	n.add_child(dark)
	# зелёные и фиолетовые струйки внутри дыма — тлеют, видно и ночью
	var wisp := _smoke(12 if loud else 6, 3.0, s)
	wisp.position.y = 0.18 * s
	wisp.emission_sphere_radius = 0.10 * s
	wisp.initial_velocity_min = 0.14 * s
	wisp.initial_velocity_max = 0.30 * s
	wisp.gravity = Vector3(0, 0.06 * s, 0)
	wisp.tangential_accel_min = -0.25 * s
	wisp.tangential_accel_max = 0.25 * s
	wisp.mesh = _smoke_quad(0.5 * s, _smoke_mat(true))
	var gw := Gradient.new()
	gw.set_color(0, Color(TEAL, 0.0))
	gw.add_point(0.15, Color(TEAL, 0.8))
	gw.add_point(0.55, Color(VIOLET, 0.4))
	gw.set_color(gw.get_point_count() - 1, Color(VIOLET.darkened(0.4), 0.0))
	wisp.color_ramp = gw
	n.add_child(wisp)
	if loud:
		# дымка стелется по земле и расползается от вещи
		var crawl := _smoke(10, 5.0, s)
		crawl.position.y = 0.06
		crawl.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
		crawl.emission_ring_axis = Vector3.UP
		crawl.emission_ring_radius = 0.25
		crawl.emission_ring_inner_radius = 0.05
		crawl.emission_ring_height = 0.0
		crawl.direction = Vector3(1, 0, 0)
		crawl.spread = 180.0
		crawl.flatness = 1.0
		crawl.initial_velocity_min = 0.05
		crawl.initial_velocity_max = 0.12
		crawl.gravity = Vector3.ZERO
		crawl.mesh = _smoke_quad(0.8, _smoke_mat(false))
		var gc := Gradient.new()
		gc.set_color(0, Color(0.08, 0.04, 0.10, 0.0))
		gc.add_point(0.25, Color(0.07, 0.03, 0.10, 0.6))
		gc.set_color(gc.get_point_count() - 1, Color(0.05, 0.04, 0.06, 0.0))
		crawl.color_ramp = gc
		n.add_child(crawl)
		# тусклый зелёный свет — медленно дышит
		var lt := OmniLight3D.new()
		lt.light_color = VIOLET.lerp(TEAL, 0.35)
		lt.light_energy = 0.25
		lt.omni_range = 1.6
		lt.shadow_enabled = false
		lt.position.y = 0.35
		lt.distance_fade_enabled = true
		lt.distance_fade_begin = 50.0
		lt.distance_fade_length = 15.0
		n.add_child(lt)
		lt.ready.connect(func() -> void:
			var tw := lt.create_tween().set_loops()
			tw.tween_property(lt, "light_energy", 0.4, 1.8 + randf()).set_trans(Tween.TRANS_SINE)
			tw.tween_property(lt, "light_energy", 0.12, 1.8 + randf()).set_trans(Tween.TRANS_SINE))
		var snd := AudioStreamPlayer3D.new()
		snd.stream = chime()
		snd.volume_db = -14.0
		snd.unit_size = 1.5
		snd.max_distance = 14.0
		snd.bus = "Master"
		n.add_child(snd)
		# вперемешку, чтобы несколько вещей рядом не звучали хором
		snd.ready.connect(func() -> void: snd.play(randf() * 6.0))
	return n

## Общая заготовка дыма: клубы растут, медленно вертятся и тают.
static func _smoke(amount: int, life: float, s: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.randomness = 0.4
	p.preprocess = life
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.direction = Vector3.UP
	p.spread = 18.0
	p.damping_min = 0.03 * s
	p.damping_max = 0.08 * s
	p.angle_min = 0.0
	p.angle_max = 360.0
	p.angular_velocity_min = -28.0
	p.angular_velocity_max = 28.0
	var cv := Curve.new()
	cv.add_point(Vector2(0.0, 0.35))
	cv.add_point(Vector2(0.4, 0.8))
	cv.add_point(Vector2(1.0, 1.0))
	p.scale_amount_curve = cv
	p.scale_amount_min = 0.75
	p.scale_amount_max = 1.25
	p.visibility_range_end = 60.0
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p

static func _smoke_quad(size: float, m: Material) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = m
	return q

static var _smoke_tex: ImageTexture
static var _smoke_dark: StandardMaterial3D
static var _smoke_glow: StandardMaterial3D

## Клуб дыма: рваное облачко из шума, мягкие края. glow — светящийся (складывается со светом), иначе тёмный.
static func _smoke_mat(glow: bool) -> StandardMaterial3D:
	if _smoke_tex == null:
		var nz := FastNoiseLite.new()
		nz.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		nz.frequency = 0.06
		nz.fractal_octaves = 4
		nz.seed = 7
		const W := 64
		var img := Image.create(W, W, false, Image.FORMAT_RGBA8)
		for y in W:
			for x in W:
				var p := Vector2(x - W * 0.5 + 0.5, y - W * 0.5 + 0.5) / (W * 0.5)
				var fall := clampf(1.0 - p.length(), 0.0, 1.0)
				fall = fall * fall * (3.0 - 2.0 * fall)
				var v := 0.5 + 0.5 * nz.get_noise_2d(x, y)
				var a := clampf(fall * (v * 1.6 - 0.25), 0.0, 1.0)
				img.set_pixel(x, y, Color(1, 1, 1, a))
		_smoke_tex = ImageTexture.create_from_image(img)
	if glow and _smoke_glow:
		return _smoke_glow
	if not glow and _smoke_dark:
		return _smoke_dark
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if glow else BaseMaterial3D.BLEND_MODE_MIX
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.albedo_texture = _smoke_tex
	m.proximity_fade_enabled = true       # не режется о снег
	m.proximity_fade_distance = 0.25
	m.disable_receive_shadows = true
	if glow:
		_smoke_glow = m
	else:
		_smoke_dark = m
	return m

## Тихий звон (звук лежит по кругу).
static func chime() -> AudioStream:
	if _chime == null and ResourceLoader.exists("res://assets/sounds/magic_chime.ogg"):
		var s: AudioStreamOggVorbis = load("res://assets/sounds/magic_chime.ogg").duplicate()
		s.loop = true
		_chime = s
	return _chime

static func _sparks() -> StandardMaterial3D:
	if _spark_mat == null:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.vertex_color_use_as_albedo = true
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		var tex := GradientTexture2D.new()
		var tg := Gradient.new()
		tg.set_color(0, Color(1, 1, 1, 1))
		tg.set_color(1, Color(1, 1, 1, 0))
		tex.gradient = tg
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		m.albedo_texture = tex
		_spark_mat = m
	return _spark_mat

## Крик птицы: от героя расходится прозрачная волна (пузырь, светятся только края) и кольца по земле.
## call — красноватые: крик вышел наоборот и зовёт, а не пугает.
static var _wave_shader: Shader
static func cry_wave(parent: Node, at: Vector3, ground_y: float, call := false) -> void:
	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = at
	var tw := root.create_tween()
	tw.set_parallel(true)
	var c0 := Color(1.0, 0.3, 0.25) if call else TEAL
	if _wave_shader == null:
		_wave_shader = Shader.new()
		_wave_shader.code = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 col : source_color;
uniform float a = 1.0;
void fragment() {
	float f = pow(1.0 - abs(dot(NORMAL, VIEW)), 4.0);
	ALBEDO = col * f * a;
}
"""
	# пузырь-волна
	var sm := ShaderMaterial.new()
	sm.shader = _wave_shader
	sm.set_shader_parameter("col", c0.lerp(VIOLET, 0.3))
	var sph := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 1.0
	sp.height = 2.0
	sp.radial_segments = 32
	sp.rings = 16
	sph.mesh = sp
	sph.material_override = sm
	sph.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sph.scale = Vector3.ONE * 0.4
	root.add_child(sph)
	tw.tween_property(sph, "scale", Vector3.ONE * 32.0, 1.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_method(func(v: float) -> void: sm.set_shader_parameter("a", v), 1.6, 0.0, 1.5)
	# кольца по земле
	for i in 3:
		var mi := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.93
		tm.outer_radius = 1.0
		tm.rings = 48
		tm.ring_segments = 6
		mi.mesh = tm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var c := c0.lerp(VIOLET, i * 0.4)
		m.albedo_color = Color(c, 0.0)
		mi.material_override = m
		mi.scale = Vector3(0.5, 1.0, 0.5)
		mi.position.y = ground_y - at.y + 0.08
		root.add_child(mi)
		var d := 0.12 + i * 0.2
		tw.tween_property(mi, "scale", Vector3(26.0, 1.0, 26.0), 1.7).set_delay(d).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		tw.tween_method(func(v: float) -> void: m.albedo_color = Color(c, v), 1.0, 0.0, 1.7).set_delay(d)
	root.add_child(_burst(0.4, 26, 3.0))
	tw.chain().tween_callback(root.queue_free).set_delay(0.4)

## Птица лопнула: облачко перьев и искорок.
static func feathers(parent: Node, at: Vector3) -> void:
	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = at
	var f := CPUParticles3D.new()
	f.one_shot = true
	f.explosiveness = 1.0
	f.amount = 36
	f.lifetime = 2.6
	f.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	f.emission_sphere_radius = 0.08
	f.direction = Vector3.UP
	f.spread = 180.0
	f.initial_velocity_min = 1.0
	f.initial_velocity_max = 2.6
	f.gravity = Vector3(0, -0.8, 0)
	f.damping_min = 1.5
	f.damping_max = 2.5
	f.angular_velocity_min = -200.0
	f.angular_velocity_max = 200.0
	f.angle_max = 360.0
	var g := Gradient.new()
	g.set_color(0, Color(0.30, 0.42, 0.80))
	g.add_point(0.5, Color(0.98, 0.92, 0.80))
	g.set_color(g.get_point_count() - 1, Color(VIOLET, 0.0))
	f.color_ramp = g
	f.color_initial_ramp = g
	var q := QuadMesh.new()
	q.size = Vector2(0.035, 0.09)
	var m := StandardMaterial3D.new()
	m.albedo_texture = _sparks().albedo_texture   # мягкий овал — пёрышко
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED   # перья видно и ночью
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	q.material = m
	f.mesh = q
	f.emitting = true
	root.add_child(f)
	root.add_child(_burst(0.2, 30, 2.0))
	root.create_tween().tween_callback(root.queue_free).set_delay(3.0)

## Разовая вспышка искорок сияния.
static func _burst(r: float, n: int, v: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = n
	p.lifetime = 1.4
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = r
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = v * 0.5
	p.initial_velocity_max = v
	p.gravity = Vector3(0, 0.5, 0)
	p.damping_min = 2.0
	p.damping_max = 3.0
	var g := Gradient.new()
	g.set_color(0, Color(TEAL, 1.0))
	g.set_color(1, Color(VIOLET, 0.0))
	p.color_ramp = g
	var q := QuadMesh.new()
	q.size = Vector2(0.08, 0.08)
	q.material = _sparks()
	p.mesh = q
	p.emitting = true
	return p
