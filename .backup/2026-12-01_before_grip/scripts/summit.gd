extends "res://scripts/outskirts.gd"
## Вершина главной горы: избушка со снегом на крыше, на крыльце стол с самоваром,
## а за столом сидит Зорька и пьёт чай. Дым из трубы видно из деревни.

const CABIN_W := 8.0
const CABIN_D := 6.0
const CABIN_H := 3.0
const DECK_Y := 0.22          # высота настила крыльца
const TABLE_Z := 6.2          # стол перед избушкой (от центра избушки к югу)
const TABLE_Y := 1.05         # высота столешницы над настилом

var cow: Node3D
var cow_skel: Skeleton3D
var cup: Node3D
var t := 0.0
var lamp: OmniLight3D
var base: Vector3             # центр избушки на земле
var bones := {}

func setup(tr: Node3D, a: Node3D, _village := true) -> void:
	terrain = tr
	atmo = a
	rng.seed = 777
	window_mat = StandardMaterial3D.new()
	window_mat.albedo_color = Color(0.25, 0.22, 0.2)
	window_mat.emission_enabled = true
	window_mat.emission = Color(1.0, 0.72, 0.35)
	var p: Vector2 = terrain.SUMMIT
	base = Vector3(p.x, terrain.height_at(p.x, p.y), p.y)
	_build_cabin()
	_build_porch()
	_build_tea()
	_build_cow()
	_build_collision()

# ---------- избушка ----------
func _build_cabin() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var win := SurfaceTool.new()
	win.begin(Mesh.PRIMITIVE_TRIANGLES)
	var chimney := _cabin(st, win, Vector2(base.x, base.z), 0.0, CABIN_W, CABIN_D, CABIN_H)
	# снег на крыше
	var xf := Transform3D(Basis.IDENTITY, base)
	var top := 0.2 + int(CABIN_H / 0.34) * 0.34
	var rh := CABIN_D * 0.5
	_prism(st, xf, Vector3(0, top + 0.2, 0), CABIN_W + 1.7, CABIN_D + 1.7, rh + 0.42, Color(0.93, 0.95, 1.0))
	_commit(st, win)
	_smoke(chimney, 3.0)

func _commit(st: SurfaceTool, win: SurfaceTool) -> void:
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.95
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	add_child(mi)
	if win:
		var wm := win.commit()
		wm.surface_set_material(0, window_mat)
		var wi := MeshInstance3D.new()
		wi.mesh = wm
		wi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(wi)

## Широкий настил перед избушкой, стол, лавка для коровы, табурет для гостя, фонарь.
func _build_porch() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var xf := Transform3D(Basis.IDENTITY, base)
	var wood := Color(0.6, 0.44, 0.3)
	var dark := Color(0.42, 0.3, 0.2)
	# настил из досок
	var z0 := CABIN_D * 0.5
	for i in 10:
		var z := z0 + 0.25 + i * 0.5
		_box(st, xf, Vector3(0, DECK_Y * 0.5 - 0.3, z), Vector3(CABIN_W + 1.5, DECK_Y + 0.6, 0.5), wood * rng.randf_range(0.88, 1.08))
	# стол
	var ty := DECK_Y + TABLE_Y
	_box(st, xf, Vector3(0, ty, TABLE_Z), Vector3(2.0, 0.09, 1.1), wood * 1.1)
	for sx in [-0.85, 0.85]:
		for sz in [-0.45, 0.45]:
			_box(st, xf, Vector3(sx, DECK_Y + TABLE_Y * 0.5, TABLE_Z + sz), Vector3(0.1, TABLE_Y, 0.1), dark)
	# скатерть в красную клетку
	for ix in 6:
		for iz in 4:
			var c := Color(0.85, 0.2, 0.18) if (ix + iz) % 2 == 0 else Color(0.95, 0.92, 0.86)
			_box(st, xf, Vector3(-0.75 + ix * 0.3, ty + 0.05, TABLE_Z - 0.39 + iz * 0.26), Vector3(0.3, 0.01, 0.26), c)
	# лавка для Зорьки (у стены) и табурет для гостя
	_box(st, xf, Vector3(0, DECK_Y + 0.55, TABLE_Z - 1.1), Vector3(2.2, 0.1, 0.7), wood)
	for sx in [-0.95, 0.95]:
		_box(st, xf, Vector3(sx, DECK_Y + 0.27, TABLE_Z - 1.1), Vector3(0.12, 0.55, 0.6), dark)
	_box(st, xf, Vector3(0.2, DECK_Y + 0.5, TABLE_Z + 1.15), Vector3(0.5, 0.08, 0.5), wood)
	_box(st, xf, Vector3(0.2, DECK_Y + 0.24, TABLE_Z + 1.15), Vector3(0.12, 0.5, 0.12), dark)
	# столб с фонарём
	_box(st, xf, Vector3(1.6, DECK_Y + 1.2, TABLE_Z + 0.9), Vector3(0.12, 2.4, 0.12), dark)
	_box(st, xf, Vector3(1.35, DECK_Y + 2.35, TABLE_Z + 0.9), Vector3(0.5, 0.08, 0.08), dark)
	_commit(st, null)
	var bulb := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.12
	sm.height = 0.24
	var lm := StandardMaterial3D.new()
	lm.albedo_color = Color(1.0, 0.8, 0.45)
	lm.emission_enabled = true
	lm.emission = Color(1.0, 0.7, 0.35)
	lm.emission_energy_multiplier = 3.0
	sm.material = lm
	bulb.mesh = sm
	bulb.position = base + Vector3(1.12, DECK_Y + 2.15, TABLE_Z + 0.9)
	add_child(bulb)
	lamp = OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.68, 0.38)
	lamp.omni_range = 9.0
	lamp.shadow_enabled = true
	lamp.position = bulb.position
	add_child(lamp)

# ---------- чай ----------
func _mat(c: Color, metal := 0.0, rough := 0.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	return m

func _part(mesh: PrimitiveMesh, mat: Material, pos: Vector3, rot := Vector3.ZERO, sc := Vector3.ONE) -> MeshInstance3D:
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation = rot
	mi.scale = sc
	add_child(mi)
	return mi

func _cyl(r: float, h: float, r_top := -1.0) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.bottom_radius = r
	c.top_radius = r if r_top < 0.0 else r_top
	c.height = h
	c.radial_segments = 20
	return c

func _build_tea() -> void:
	var ty := base.y + DECK_Y + TABLE_Y + 0.06
	var brass := _mat(Color(0.86, 0.6, 0.25), 0.85, 0.3)
	var dark := _mat(Color(0.2, 0.15, 0.12))
	var white := _mat(Color(0.97, 0.96, 0.93), 0.0, 0.3)
	var blue := _mat(Color(0.2, 0.35, 0.75), 0.0, 0.3)
	# самовар
	var s := base + Vector3(0.55, 0, TABLE_Z + 0.1)
	_part(_cyl(0.16, 0.06), brass, Vector3(s.x, ty + 0.03, s.z))
	_part(_cyl(0.06, 0.1), brass, Vector3(s.x, ty + 0.1, s.z))
	var body := SphereMesh.new()
	body.radius = 0.24
	body.height = 0.48
	_part(body, brass, Vector3(s.x, ty + 0.36, s.z), Vector3.ZERO, Vector3(1, 1.15, 1))
	_part(_cyl(0.1, 0.12, 0.06), brass, Vector3(s.x, ty + 0.66, s.z))
	_part(_cyl(0.045, 0.2), dark, Vector3(s.x, ty + 0.8, s.z))
	_part(_cyl(0.02, 0.14), brass, Vector3(s.x + 0.1, ty + 0.24, s.z + 0.22), Vector3(PI / 2.6, 0, 0))
	for sx in [-1.0, 1.0]:
		var tor := TorusMesh.new()
		tor.inner_radius = 0.05
		tor.outer_radius = 0.07
		_part(tor, dark, Vector3(s.x + sx * 0.27, ty + 0.45, s.z), Vector3(0, 0, PI / 2))
	# заварочный чайник на самоваре
	var pot := SphereMesh.new()
	pot.radius = 0.11
	pot.height = 0.17
	_part(pot, white, Vector3(s.x, ty + 0.98, s.z))
	_part(_cyl(0.02, 0.1, 0.012), white, Vector3(s.x + 0.12, ty + 0.98, s.z), Vector3(0, 0, -0.9))
	var band := _cyl(0.112, 0.025)
	_part(band, blue, Vector3(s.x, ty + 0.98, s.z))
	# пар из самовара
	_steam(Vector3(s.x, ty + 0.92, s.z), 0.8)
	# чашка гостя с блюдцем (без пара)
	var g := base + Vector3(0.0, 0, TABLE_Z + 0.35)
	_part(_cyl(0.09, 0.012), white, Vector3(g.x, ty + 0.006, g.z))
	_part(_cyl(0.05, 0.08, 0.06), white, Vector3(g.x, ty + 0.05, g.z))
	_part(_cyl(0.052, 0.005), _mat(Color(0.5, 0.25, 0.1)), Vector3(g.x, ty + 0.085, g.z))
	# тарелка с баранками
	var b := base + Vector3(-0.55, 0, TABLE_Z - 0.05)
	_part(_cyl(0.18, 0.02), white, Vector3(b.x, ty + 0.01, b.z))
	var bread := _mat(Color(0.78, 0.5, 0.22), 0.0, 0.7)
	for i in 5:
		var tor := TorusMesh.new()
		tor.inner_radius = 0.025
		tor.outer_radius = 0.06
		var a := i * TAU / 5.0
		var off := Vector3(cos(a) * 0.08, 0.035 + (0.03 if i == 4 else 0.0), sin(a) * 0.08) if i < 4 else Vector3(0, 0.06, 0)
		_part(tor, bread, Vector3(b.x, ty, b.z) + off, Vector3(0.25 * cos(a), 0, 0.25 * sin(a)))
	# банка варенья
	_part(_cyl(0.06, 0.1), _mat(Color(0.6, 0.08, 0.1), 0.0, 0.2), Vector3(b.x - 0.05, ty + 0.05, b.z + 0.3))
	_part(_cyl(0.065, 0.02), _mat(Color(0.95, 0.92, 0.85)), Vector3(b.x - 0.05, ty + 0.11, b.z + 0.3))

## Лёгкий пар над чашкой.
func _steam(pos: Vector3, size: float) -> void:
	var ps := GPUParticles3D.new()
	ps.amount = 10
	ps.lifetime = 2.2
	ps.preprocess = 2.0
	ps.position = pos
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 10.0
	pm.initial_velocity_min = 0.15
	pm.initial_velocity_max = 0.3
	pm.gravity = Vector3(0.05, 0.08, 0)
	pm.scale_min = 0.6 * size
	pm.scale_max = 1.0 * size
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.3))
	curve.add_point(Vector2(1, 1.6))
	var ct := CurveTexture.new()
	ct.curve = curve
	pm.scale_curve = ct
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 0.35))
	grad.set_color(1, Color(1, 1, 1, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = grad
	pm.color_ramp = gt
	ps.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.4, 0.4)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _puff_tex()
	q.material = m
	ps.draw_pass_1 = q
	ps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ps)

# ---------- Зорька ----------
func _build_cow() -> void:
	if OS.has_environment("COWPOSE"):
		var o = JSON.parse_string(OS.get_environment("COWPOSE"))
		for k in o:
			pose[k] = o[k]
	var ps: PackedScene = load("res://assets/animals/Cow.glb")
	cow = ps.instantiate()
	add_child(cow)
	cow_skel = cow.find_children("*", "Skeleton3D", true, false)[0]
	var ap := cow.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap:
		ap.play("Idle")
		ap.seek(0.0, true)
		ap.pause()
	for n in ["Body", "Back", "Torso", "Neck1", "Neck2", "Head", "FrontShoulder.L", "FrontShoulder.R", "FrontUpperLeg.L", "FrontUpperLeg.R", "FrontLowerLeg.L", "FrontLowerLeg.R", "BackLeg.L", "BackLeg.R", "BackUpperLeg.L", "BackUpperLeg.R", "BackLowerLeg.L", "BackLowerLeg.R", "Tail1"]:
		bones[n] = cow_skel.find_bone(n)
	# размер как у коровы в деревне: 1.55 м в холке
	var parts := []
	terrain._collect(cow, Transform3D.IDENTITY, parts)
	var box := AABB()
	for i in parts.size():
		var bb: AABB = parts[i][1] * (parts[i][0] as Mesh).get_aabb()
		box = bb if i == 0 else box.merge(bb)
	var k := 1.55 / maxf(box.size.y, 0.001)
	cow.scale = Vector3.ONE * k
	print("cow aabb ", box, " k=", k)
	# сидит на лавке как человек: туловище почти вертикально, морда к гостю
	cow.rotation = Vector3(-1.15, 0, 0)
	cow.position = base + Vector3(0, DECK_Y + 0.75, TABLE_Z - 1.45)
	# чашка в копыте
	cup = Node3D.new()
	add_child(cup)
	var white := _mat(Color(0.97, 0.96, 0.93), 0.0, 0.3)
	var c := MeshInstance3D.new()
	c.mesh = _cyl(0.06, 0.1, 0.075)
	c.mesh.material = white
	cup.add_child(c)
	var tea := MeshInstance3D.new()
	tea.mesh = _cyl(0.068, 0.005)
	tea.mesh.material = _mat(Color(0.5, 0.25, 0.1))
	tea.position.y = 0.045
	cup.add_child(tea)
	var h := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.025
	tor.outer_radius = 0.04
	tor.material = white
	h.mesh = tor
	h.position = Vector3(0.08, 0.0, 0)
	h.rotation = Vector3(PI / 2, 0, 0)
	cup.add_child(h)

var pose := {
	"BackUpperLeg": -1.3, "BackLowerLeg": 1.0,
	"Neck1": -0.25, "Neck2": -0.25, "Head": -0.35,
	"FrontUpperLeg.L": -0.3, "FrontLowerLeg.L": -0.3,
	"FrontUpperLeg.R": -0.3, "FrontLowerLeg.R": -0.9,
	"Tilt": -1.15, "SipForce": -1.0, "SipUpper": -0.45, "MouthY": -0.2, "MouthZ": 0.4, "SipLower": -0.35,
}

func _rot(bone: String, x: float, z := 0.0) -> void:
	var i: int = bones[bone]
	if i < 0:
		return
	var rest := cow_skel.get_bone_rest(i).basis.get_rotation_quaternion()
	cow_skel.set_bone_pose_rotation(i, rest * Quaternion(Vector3.RIGHT, x) * Quaternion(Vector3.FORWARD, z))

func _process(delta: float) -> void:
	super._process(delta)
	if lamp:
		lamp.light_energy = lerpf(0.4, 2.2, night_k)
	if cow_skel == null:
		return
	t += delta
	# каждые 6 секунд — глоток чая
	var cyc := fmod(t, 6.0)
	var sip := smoothstep(2.0, 3.0, cyc) * (1.0 - smoothstep(4.2, 5.2, cyc))
	if pose["SipForce"] >= 0.0:
		sip = pose["SipForce"]
	var breathe := sin(t * 1.6) * 0.02
	# задние ноги согнуты вперёд — сидит
	cow.rotation.x = pose["Tilt"]
	_rot("BackUpperLeg.L", pose["BackUpperLeg"])
	_rot("BackUpperLeg.R", pose["BackUpperLeg"])
	_rot("BackLowerLeg.L", pose["BackLowerLeg"])
	_rot("BackLowerLeg.R", pose["BackLowerLeg"])
	# шея наклонена вперёд, к столу; при глотке голова запрокидывается
	_rot("Neck1", pose["Neck1"] + breathe + sip * 0.04)
	_rot("Neck2", pose["Neck2"] + sip * 0.04)
	_rot("Head", pose["Head"] + sip * 0.12)
	# левая нога лежит на столе, правая держит чашку и подносит ко рту
	_rot("FrontUpperLeg.L", pose["FrontUpperLeg.L"])
	_rot("FrontLowerLeg.L", pose["FrontLowerLeg.L"])
	_rot("FrontUpperLeg.R", pose["FrontUpperLeg.R"] + sip * pose["SipUpper"])
	_rot("FrontLowerLeg.R", pose["FrontLowerLeg.R"] + sip * pose["SipLower"])
	# сажаем попой на лавку: двигаем корову так, чтобы основание хвоста было над сиденьем
	var tb := cow_skel.global_transform * cow_skel.get_bone_global_pose(bones["Tail1"])
	var want := base + Vector3(0, DECK_Y + 0.6 + 0.12, TABLE_Z - 1.25)
	cow.global_position += want - tb.origin
	_rot("Tail1", 0.6 + sin(t * 2.3) * 0.25)
	# чашку ставим на кончик правого копыта
	var li: int = bones["FrontLowerLeg.R"]
	var g := cow_skel.global_transform * cow_skel.get_bone_global_pose(li)
	var hoof := g * Vector3(0, 0.0138, 0)
	var hg := cow_skel.global_transform * cow_skel.get_bone_global_pose(bones["Head"])
	var mouth := hg.origin + Vector3(0, pose["MouthY"], pose["MouthZ"])
	cup.global_position = hoof.lerp(mouth, sip * 0.9)
	cup.rotation.x = sip * 0.7

# ---------- столкновения ----------
func _build_collision() -> void:
	var body := StaticBody3D.new()
	add_child(body)
	var top := 0.2 + int(CABIN_H / 0.34) * 0.34
	_coll(body, base + Vector3(0, top * 0.5 + 1.0, 0), Vector3(CABIN_W + 0.8, top + 2.0, CABIN_D + 0.8))
	_coll(body, base + Vector3(0, DECK_Y + 0.6, TABLE_Z), Vector3(2.0, 1.2, 1.1))
	_coll(body, base + Vector3(0, DECK_Y + 1.0, TABLE_Z - 1.2), Vector3(2.2, 2.0, 0.9))

func _coll(body: StaticBody3D, pos: Vector3, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.position = pos
	body.add_child(cs)
