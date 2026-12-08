extends RefCounted
## Суперредкие (магические) вещи: всё, что отличает их от остальных.
## — лента маленького северного сияния над вещью, искорки, которые летят ВВЕРХ (как снежинки наоборот), мягкий свет и тихий звон;
## — светящиеся прожилки на самой вещи: в цвете вершины альфа < 1 — светится (1 - альфа — сила).
## Таких цветов (бирюзовый → фиолетовый) больше ни у чего в игре нет.

const TEAL := Color(0.25, 1.0, 0.80)
const VIOLET := Color(0.62, 0.32, 1.0)
const SEE_FAR := 70.0          # ночью ленту видно издалека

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

## Сияние вокруг вещи. s — размер (1 — вещь на земле), loud — свет, звон и круг на земле (в руке их нет).
## Вокруг вещи по кругу плывут светлячки-кометы с хвостиками, под ней на земле медленно вращается светящийся круг
## с бегущими штрихами, вещь окутана мягким свечением, вверх изредка взлетают мерцающие искорки.
static func aura(s := 1.0, loud := true) -> Node3D:
	var n := Node3D.new()
	n.name = "Aura"
	var motes := MeshInstance3D.new()
	motes.mesh = _motes_mesh()
	motes.scale = Vector3.ONE * s
	motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	motes.visibility_range_end = SEE_FAR
	n.add_child(motes)
	var glow := MeshInstance3D.new()
	glow.mesh = _glow_mesh()
	glow.scale = Vector3.ONE * s
	glow.position.y = 0.38 * s
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.visibility_range_end = SEE_FAR
	n.add_child(glow)
	var p := CPUParticles3D.new()
	p.amount = 9 if loud else 4
	p.lifetime = 2.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.3 * s
	p.position.y = 0.3 * s
	p.direction = Vector3.UP
	p.spread = 20.0
	p.initial_velocity_min = 0.15 * s
	p.initial_velocity_max = 0.35 * s
	p.gravity = Vector3.ZERO
	p.damping_min = 0.05
	p.damping_max = 0.1
	var cv := Curve.new()
	for q in [[0.0, 0.0], [0.15, 1.0], [0.3, 0.35], [0.45, 0.9], [0.65, 0.3], [0.8, 0.7], [1.0, 0.0]]:
		cv.add_point(Vector2(q[0], q[1]))
	p.scale_amount_curve = cv
	p.scale_amount_min = 0.7 * s
	p.scale_amount_max = 1.2 * s
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.add_point(0.4, Color(TEAL.lightened(0.3), 1.0))
	g.set_color(g.get_point_count() - 1, Color(VIOLET, 1.0))
	p.color_ramp = g
	var q := QuadMesh.new()
	q.size = Vector2(0.07, 0.07)
	q.material = _star_mat()
	p.mesh = q
	p.visibility_range_end = 40.0
	n.add_child(p)
	if loud:
		var halo := MeshInstance3D.new()
		halo.mesh = _halo_mesh()
		halo.scale = Vector3.ONE * s
		halo.position.y = 0.03
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		halo.visibility_range_end = SEE_FAR
		n.add_child(halo)
		var lt := OmniLight3D.new()
		lt.light_color = TEAL.lerp(VIOLET, 0.45)
		lt.light_energy = 0.45
		lt.omni_range = 2.6
		lt.shadow_enabled = false
		lt.position.y = 0.45
		lt.distance_fade_enabled = true
		lt.distance_fade_begin = 50.0
		lt.distance_fade_length = 15.0
		n.add_child(lt)
		var snd := AudioStreamPlayer3D.new()
		snd.stream = chime()
		snd.volume_db = -14.0
		snd.unit_size = 1.5
		snd.max_distance = 14.0
		snd.bus = "Master"
		n.add_child(snd)
		# вперемешку, чтобы несколько вещей рядом не звенели хором
		snd.ready.connect(func() -> void: snd.play(randf() * 6.0))
	return n

const _MOTE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
uniform vec3 teal : source_color = vec3(0.25, 1.0, 0.8);
uniform vec3 violet : source_color = vec3(0.62, 0.32, 1.0);
uniform float size = 0.055;
varying vec3 col;
varying float fade;
varying float tw;
// COLOR: r — где на круге, g — радиус и скорость, b — высота и цвет, a — 1 голова кометы … 0 конец хвоста
void vertex() {
	float ph = COLOR.r * 6.2832;
	float dir = COLOR.g > 0.5 ? 1.0 : -1.0;
	float a = ph + dir * (TIME * (0.7 + COLOR.g * 0.5) - (1.0 - COLOR.a) * 0.55);
	float r = 0.30 + COLOR.g * 0.16 + sin(TIME * 0.7 + ph * 3.0) * 0.03;
	float h = 0.12 + COLOR.b * 0.62 + sin(TIME * 1.1 + ph * 2.0) * 0.07;
	vec3 c = vec3(cos(a) * r, h, sin(a) * r);
	vec3 v = (MODELVIEW_MATRIX * vec4(c, 1.0)).xyz;
	float sc = length(MODEL_MATRIX[0].xyz);
	float sz = size * sc * (0.25 + 0.75 * COLOR.a);
	VERTEX = v + vec3((UV - 0.5) * 2.0 * sz, 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
	col = mix(teal, violet, COLOR.b);
	fade = COLOR.a * COLOR.a;
	tw = 0.7 + 0.3 * sin(TIME * 6.0 + ph * 5.0);
}
void fragment() {
	vec2 d = UV - 0.5;
	float q = dot(d, d) * 4.0;
	float g = exp(-q * 4.0) * 0.8 + exp(-q * 30.0) * 1.2;
	ALBEDO = mix(col, vec3(1.0), exp(-q * 30.0) * 0.6) * g * fade * tw * 1.4;
}
"""

const _HALO_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 teal : source_color = vec3(0.25, 1.0, 0.8);
uniform vec3 violet : source_color = vec3(0.62, 0.32, 1.0);
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float ang = atan(p.y, p.x);
	float pulse = 0.82 + 0.18 * sin(TIME * 1.8);
	// внешний круг
	float ring = exp(-pow((r - 0.70) / 0.025, 2.0));
	// внутренний круг из бегущих штрихов, крутится навстречу
	float dash = smoothstep(0.35, 0.8, 0.5 + 0.5 * sin(ang * 16.0 - TIME * 1.4));
	float ring2 = exp(-pow((r - 0.56) / 0.018, 2.0)) * dash;
	// четыре точки на внешнем круге медленно бегут по кругу
	float dots = pow(max(0.0, cos((ang + TIME * 0.5) * 4.0)), 40.0) * exp(-pow((r - 0.70) / 0.06, 2.0));
	// мягкое пятно света в середине
	float inner = exp(-r * r * 5.0) * 0.35;
	vec3 c = mix(teal, violet, 0.5 + 0.5 * sin(ang * 2.0 + TIME * 0.6));
	float edge = 1.0 - smoothstep(0.85, 1.0, r);
	ALBEDO = (c * (ring * 0.8 + ring2 * 0.55 + inner) + vec3(1.0) * dots * 0.9) * pulse * edge;
}
"""

const _GLOW_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 teal : source_color = vec3(0.25, 1.0, 0.8);
uniform vec3 violet : source_color = vec3(0.62, 0.32, 1.0);
void vertex() {
	// всегда лицом к камере
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float g = exp(-r * r * 3.5) * (1.0 - smoothstep(0.8, 1.0, r));
	vec3 c = mix(teal, violet, 0.5 + 0.5 * sin(TIME * 0.9));
	// мягкая дымка
	ALBEDO = c * g * (0.16 + 0.04 * sin(TIME * 2.1));
}
"""

static var _motes: ArrayMesh
static var _halo: ArrayMesh
static var _glow: ArrayMesh
static var _star: StandardMaterial3D

static func _shader_mat(code: String) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = code
	var m := ShaderMaterial.new()
	m.shader = sh
	return m

## Светлячки-кометы: 7 штук, у каждой 6 точек хвоста. Где они — считает шейдер.
static func _motes_mesh() -> ArrayMesh:
	if _motes:
		return _motes
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const N := 7
	const TAIL := 6
	for k in N:
		var ph := float(k) / N + randf_range(-0.04, 0.04)
		var rg := fmod(k * 0.618, 1.0)
		var hb := fmod(k * 0.382 + 0.1, 1.0)
		for j in TAIL:
			var c := Color(ph, rg, hb, 1.0 - float(j) / TAIL)
			for uv in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
				st.set_color(c)
				st.set_uv(uv)
				st.add_vertex(Vector3.ZERO)
	_motes = st.commit()
	_motes.custom_aabb = AABB(Vector3(-0.6, 0.0, -0.6), Vector3(1.2, 1.0, 1.2))
	_motes.surface_set_material(0, _shader_mat(_MOTE_SHADER))
	return _motes

## Круг на земле.
static func _halo_mesh() -> ArrayMesh:
	if _halo:
		return _halo
	var pm := PlaneMesh.new()
	pm.size = Vector2(1.3, 1.3)
	_halo = ArrayMesh.new()
	_halo.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, pm.get_mesh_arrays())
	_halo.surface_set_material(0, _shader_mat(_HALO_SHADER))
	return _halo

## Мягкая дымка вокруг вещи.
static func _glow_mesh() -> ArrayMesh:
	if _glow:
		return _glow
	var qm := QuadMesh.new()
	qm.size = Vector2(1.1, 1.1)
	_glow = ArrayMesh.new()
	_glow.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, qm.get_mesh_arrays())
	_glow.custom_aabb = AABB(Vector3(-0.6, -0.6, -0.6), Vector3(1.2, 1.2, 1.2))
	_glow.surface_set_material(0, _shader_mat(_GLOW_SHADER))
	return _glow

## Искорка-звёздочка с четырьмя лучами.
static func _star_mat() -> StandardMaterial3D:
	if _star:
		return _star
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var p := Vector2(x - 15.5, y - 15.5) / 15.5
			var core := exp(-p.length_squared() * 18.0)
			var rays := exp(-absf(p.x) * 22.0) * maxf(0.0, 1.0 - absf(p.y)) + exp(-absf(p.y) * 22.0) * maxf(0.0, 1.0 - absf(p.x))
			var a := clampf(core + rays * 0.8, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_texture = ImageTexture.create_from_image(img)
	_star = m
	return _star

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
