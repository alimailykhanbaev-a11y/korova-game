extends RefCounted
## Суперредкие (магические) вещи: всё, что отличает их от остальных.
## — лента маленького северного сияния над вещью, искорки, которые летят ВВЕРХ (как снежинки наоборот), мягкий свет и тихий звон;
## — светящиеся прожилки на самой вещи: в цвете вершины альфа < 1 — светится (1 - альфа — сила).
## Таких цветов (бирюзовый → фиолетовый) больше ни у чего в игре нет.

const TEAL := Color(0.25, 1.0, 0.80)
const VIOLET := Color(0.62, 0.32, 1.0)
const SEE_FAR := 70.0          # ночью ленту видно издалека

static var _ribbon_shader: Shader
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

## Сияние вокруг вещи. s — размер (1 — над вещью на земле), loud — свет и звон (в руке их нет).
static func aura(s := 1.0, loud := true) -> Node3D:
	var n := Node3D.new()
	n.name = "Aura"
	var mi := MeshInstance3D.new()
	mi.mesh = _ribbon()
	mi.scale = Vector3.ONE * s
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = SEE_FAR
	n.add_child(mi)
	var p := CPUParticles3D.new()
	p.amount = 14 if loud else 7
	p.lifetime = 2.4
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.42 * s
	p.direction = Vector3.UP
	p.spread = 15.0
	p.initial_velocity_min = 0.12 * s
	p.initial_velocity_max = 0.3 * s
	p.gravity = Vector3(0, 0.25 * s, 0)
	p.scale_amount_min = 0.5 * s
	p.scale_amount_max = 1.0 * s
	var g := Gradient.new()
	g.set_color(0, Color(TEAL, 0.0))
	g.add_point(0.15, Color(TEAL, 1.0))
	g.add_point(0.6, Color(VIOLET, 0.9))
	g.set_color(g.get_point_count() - 1, Color(VIOLET, 0.0))
	p.color_ramp = g
	var q := QuadMesh.new()
	q.size = Vector2(0.05, 0.05)
	q.material = _sparks()
	p.mesh = q
	p.visibility_range_end = 40.0
	n.add_child(p)
	if loud:
		var lt := OmniLight3D.new()
		lt.light_color = TEAL.lerp(VIOLET, 0.45)
		lt.light_energy = 0.35
		lt.omni_range = 2.8
		lt.shadow_enabled = false
		lt.position.y = 0.5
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

static var _ribbon_mesh: ArrayMesh
## Лента-занавеска по дуге вокруг вещи: внизу ярко-бирюзовая, кверху фиолетовая и тает.
static func _ribbon() -> ArrayMesh:
	if _ribbon_mesh:
		return _ribbon_mesh
	if _ribbon_shader == null:
		_ribbon_shader = Shader.new()
		_ribbon_shader.code = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 teal : source_color = vec3(0.25, 1.0, 0.8);
uniform vec3 violet : source_color = vec3(0.62, 0.32, 1.0);
void vertex() {
	float t = TIME;
	float h = UV.y;
	VERTEX.x += sin(UV.x * 11.0 + t * 1.3) * 0.07 * h;
	VERTEX.z += cos(UV.x * 8.0 + t * 1.1) * 0.07 * h;
	VERTEX.y += sin(UV.x * 5.0 + t * 0.7) * 0.05;
}
void fragment() {
	float y = UV.y;
	vec3 c = mix(teal, violet, smoothstep(0.15, 0.85, y));
	// лучи, которые бегут по ленте, как у настоящего сияния
	float rays = 0.5 + 0.5 * sin(UV.x * 46.0 + TIME * 1.8 + sin(UV.x * 7.0 + TIME * 0.9) * 3.0);
	rays = rays * rays;      // тонкие лучи с просветами
	float a = smoothstep(0.0, 0.10, y) * (1.0 - smoothstep(0.35, 1.0, y));
	a *= smoothstep(0.0, 0.12, UV.x) * (1.0 - smoothstep(0.88, 1.0, UV.x));
	ALBEDO = c * a * rays * 0.95;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = _ribbon_shader
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEG := 28
	const R := 0.30
	const H := 0.85
	var pts := []
	for i in SEG + 1:
		var u := float(i) / SEG
		var a := -0.3 + u * TAU * 0.62
		# лента чуть закручена: верх смещён по кругу
		pts.append([u, Vector3(cos(a) * R, 0.05, sin(a) * R), Vector3(cos(a + 0.5) * R * 1.15, H, sin(a + 0.5) * R * 1.15)])
	for i in SEG:
		var p0: Array = pts[i]
		var p1: Array = pts[i + 1]
		for v in [[p0[0], 0.0, p0[1]], [p1[0], 0.0, p1[1]], [p1[0], 1.0, p1[2]], [p0[0], 0.0, p0[1]], [p1[0], 1.0, p1[2]], [p0[0], 1.0, p0[2]]]:
			st.set_uv(Vector2(v[0], v[1]))
			st.add_vertex(v[2])
	_ribbon_mesh = st.commit()
	_ribbon_mesh.surface_set_material(0, mat)
	return _ribbon_mesh
