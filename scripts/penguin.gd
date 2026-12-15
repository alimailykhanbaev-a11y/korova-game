extends RefCounted
## Модель пингвина (рост ~0.55 м, смотрит в -Z, ноги на y=0). Собирается из общих мешей/материалов: один пингвин ≈ 14 узлов,
## на всех — 6 материалов и 3 меша. Позы и движение — в scripts/penguins.gd (там же логика склонов, сеть, удары).
## build() → корень с полями в мета: lean (поворот вокруг лап), body, head, fl, fr (ласты), ll, lr (лапы), spray (брызги).

static var _sph: SphereMesh
static var _cone: CylinderMesh
static var _mats := {}

static func _mat(c: Color, rough := 0.8) -> StandardMaterial3D:
	var k := str(c) + str(rough)
	if _mats.has(k):
		return _mats[k]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	_mats[k] = m
	return m

static func _ell(parent: Node3D, at: Vector3, r: Vector3, c: Color, rough := 0.8) -> MeshInstance3D:
	if _sph == null:
		_sph = SphereMesh.new()
		_sph.radius = 1.0
		_sph.height = 2.0
		_sph.radial_segments = 24
		_sph.rings = 12
	var mi := MeshInstance3D.new()
	mi.mesh = _sph
	mi.material_override = _mat(c, rough)
	mi.position = at
	mi.scale = r
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if r.y > 0.14 and r.x > 0.14 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

static func _pivot(parent: Node3D, at: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = at
	parent.add_child(n)
	return n

static func build() -> Node3D:
	var dark := Color(0.12, 0.14, 0.22)
	var cream := Color(0.96, 0.94, 0.88)
	var orange := Color(1.0, 0.6, 0.15)
	var root := Node3D.new()
	var lean := _pivot(root, Vector3.ZERO)
	var body := _pivot(lean, Vector3(0, 0.10, 0))        # пивот таза; всё тело внутри
	_ell(body, Vector3(0, 0.12, 0), Vector3(0.19, 0.22, 0.16), dark)
	_ell(body, Vector3(0, 0.10, -0.045), Vector3(0.15, 0.17, 0.125), cream)
	var head := _pivot(body, Vector3(0, 0.24, 0))        # пивот шеи
	_ell(head, Vector3(0, 0.08, -0.02), Vector3(0.15, 0.15, 0.15), dark)
	_ell(head, Vector3(0, 0.065, -0.10), Vector3(0.115, 0.10, 0.08), cream)
	for sx in [-1.0, 1.0]:
		_ell(head, Vector3(0.075 * sx, 0.115, -0.146), Vector3(0.036, 0.036, 0.03), Color(0.02, 0.02, 0.03), 0.3)
		_ell(head, Vector3(0.082 * sx, 0.125, -0.170), Vector3(0.012, 0.012, 0.01), Color.WHITE, 0.2)
	if _cone == null:
		_cone = CylinderMesh.new()
		_cone.top_radius = 0.0
		_cone.bottom_radius = 0.032
		_cone.height = 0.08
		_cone.radial_segments = 8
		_cone.rings = 1
	var beak := MeshInstance3D.new()
	beak.mesh = _cone
	beak.material_override = _mat(orange, 0.6)
	beak.position = Vector3(0, 0.05, -0.19)
	beak.rotation = Vector3(-PI / 2 + 0.17, 0, 0)
	beak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	head.add_child(beak)
	var fl := _pivot(body, Vector3(-0.185, 0.22, 0.0))
	var fr := _pivot(body, Vector3(0.185, 0.22, 0.0))
	for f in [fl, fr]:
		_ell(f, Vector3(0, -0.11, 0), Vector3(0.022, 0.12, 0.055), dark)
	var ll := _pivot(lean, Vector3(-0.075, 0.095, 0))
	var lr := _pivot(lean, Vector3(0.075, 0.095, 0))
	for l in [ll, lr]:
		_ell(l, Vector3(0, -0.082, -0.035), Vector3(0.05, 0.014, 0.07), orange, 0.6)
	var spray := CPUParticles3D.new()
	spray.amount = 30
	spray.lifetime = 0.4
	spray.emitting = false
	spray.local_coords = false
	spray.direction = Vector3(0, 0.35, 1)
	spray.spread = 40.0
	spray.initial_velocity_min = 1.5
	spray.initial_velocity_max = 3.0
	spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	spray.emission_box_extents = Vector3(0.15, 0.02, 0.02)
	spray.gravity = Vector3(0, -9, 0)
	spray.scale_amount_min = 0.8
	spray.scale_amount_max = 1.8
	var cv := Curve.new()
	cv.add_point(Vector2(0, 1))
	cv.add_point(Vector2(1, 0))
	spray.scale_amount_curve = cv
	var pm := SphereMesh.new()
	pm.radius = 0.035
	pm.height = 0.07
	pm.radial_segments = 8
	pm.rings = 4
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.95, 0.98, 1.0)
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.material = sm
	spray.mesh = pm
	spray.position = Vector3(0, 0.1, 0.25)
	root.add_child(spray)
	root.set_meta("p", {"lean": lean, "body": body, "head": head, "fl": fl, "fr": fr, "ll": ll, "lr": lr, "spray": spray})
	return root
