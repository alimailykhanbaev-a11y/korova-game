extends "res://scripts/outskirts.gd"
## Вершина главной горы: избушка со снегом на крыше, на крыльце стол с самоваром,
## а за столом сидит корова и пьёт чай. Дым из трубы видно из деревни.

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
var flag: Node3D

func setup(tr: Node3D, a: Node3D, _village := true) -> void:
	terrain = tr
	atmo = a
	rng.seed = 777
	window_mat = StandardMaterial3D.new()
	window_mat.albedo_color = Color(0.25, 0.22, 0.2)
	window_mat.emission_enabled = true
	window_mat.emission = Color("FFB45A")
	var p: Vector2 = terrain.SUMMIT
	base = Vector3(p.x, terrain.height_at(p.x, p.y), p.y)
	_build_cabin()
	_build_porch()
	_build_tea()
	_build_cow()
	_build_collision()
	_build_extras()
	_build_garland()
	_build_scarf()

# ---------- избушка ----------
func _build_cabin() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var win := SurfaceTool.new()
	win.begin(Mesh.PRIMITIVE_TRIANGLES)
	var chimney := _cabin(st, win, Vector2(base.x, base.z), 0.0, CABIN_W, CABIN_D, CABIN_H, false)
	# снег на крыше: тот же уклон, что у крыши (низ крыши — top − 0.02, высота rh + 0.4, полуширина ската d/2 + 0.8),
	# слой ~6 см прямо по доскам, снизу закрыт; на коньке — снежный валик поверх бруска (20.12.2026)
	var xf := Transform3D(Basis.IDENTITY, base)
	var top := 0.2 + int(CABIN_H / 0.34) * 0.34
	var rh := CABIN_D * 0.5
	var snow := Color(0.93, 0.95, 1.0)
	var hs := (rh + 0.4) * (CABIN_D * 0.5 + 0.85) / (CABIN_D * 0.5 + 0.8)
	_prism(st, xf, Vector3(0, top, 0), CABIN_W + 1.7, CABIN_D + 1.7, hs, snow)
	_box(st, xf, Vector3(0, top - 0.02 + rh + 0.4 + 0.11 + 0.05, 0), Vector3(CABIN_W + 1.75, 0.1, 0.5), snow)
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
	# лавка для коровы (у стены) и табурет для гостя
	_box(st, xf, Vector3(0, DECK_Y + 0.55, TABLE_Z - 1.1), Vector3(2.2, 0.1, 0.7), wood)
	for sx in [-0.95, 0.95]:
		_box(st, xf, Vector3(sx, DECK_Y + 0.27, TABLE_Z - 1.1), Vector3(0.12, 0.55, 0.6), dark)
	_box(st, xf, Vector3(0.2, DECK_Y + 0.5, TABLE_Z + 1.15), Vector3(0.5, 0.08, 0.5), wood)
	_box(st, xf, Vector3(0.2, DECK_Y + 0.24, TABLE_Z + 1.15), Vector3(0.12, 0.5, 0.12), dark)
	# столб с фонарём
	_box(st, xf, Vector3(1.6, DECK_Y + 1.2, TABLE_Z + 0.9), Vector3(0.12, 2.4, 0.12), dark)
	_box(st, xf, Vector3(1.35, DECK_Y + 2.35, TABLE_Z + 0.9), Vector3(0.5, 0.08, 0.08), dark)
	_box(st, xf, Vector3(1.12, DECK_Y + 2.3, TABLE_Z + 0.9), Vector3(0.03, 0.04, 0.03), dark)      # крюк лампы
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
	bulb.position = base + Vector3(1.12, DECK_Y + 2.19, TABLE_Z + 0.9)   # верх лампы под крюком на перекладине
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
		_part(tor, dark, Vector3(s.x + sx * 0.24, ty + 0.45, s.z), Vector3(0, 0, PI / 2))   # кольца у самого корпуса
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

# ---------- Корова ----------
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
	for n in ["Body", "Back", "Torso", "Neck1", "Neck2", "Head", "FrontShoulder.L", "FrontShoulder.R", "FrontUpperLeg.L", "FrontUpperLeg.R", "FrontLowerLeg.L", "FrontLowerLeg.R", "BackLeg.L", "BackLeg.R", "BackUpperLeg.L", "BackUpperLeg.R", "BackLowerLeg.L", "BackLowerLeg.R", "Tail1",
			"IKFrontLeg.L", "IKFrontLeg.R", "IKBackLeg.L", "IKBackLeg.R", "FF.L", "FF.R", "FFB.L", "FFB.R"]:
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
	window_mat.emission_energy_multiplier = 2.2 + night_k * 3.0      # окна тёплые всегда, ночью ярче
	if flag:
		flag.rotation.y = sin(Time.get_ticks_msec() * 0.003) * 0.12
		flag.scale.x = 1.0 + sin(Time.get_ticks_msec() * 0.006) * 0.05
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
	# задние ноги: бедро вперёд по лавке, голень свисает вниз под столом (углы подобраны _solve_legs)
	cow.rotation.x = pose["Tilt"]
	if legs.is_empty():
		_rot("BackUpperLeg.L", pose["BackUpperLeg"])
		_rot("BackUpperLeg.R", pose["BackUpperLeg"])
		_rot("BackLowerLeg.L", pose["BackLowerLeg"])
		_rot("BackLowerLeg.R", pose["BackLowerLeg"])
	else:
		_leg("BackUpperLeg.L", "BackLowerLeg.L", legs.BL)
		_leg("BackUpperLeg.R", "BackLowerLeg.R", legs.BR)
	# шея наклонена вперёд, к столу; при глотке голова запрокидывается
	_rot("Neck1", pose["Neck1"] + breathe + sip * 0.04)
	_rot("Neck2", pose["Neck2"] + sip * 0.04)
	_rot("Head", pose["Head"] + sip * 0.12)
	# левое копыто стоит на столе, правое держит чашку и подносит ко рту
	if legs.is_empty():
		_rot("FrontUpperLeg.L", pose["FrontUpperLeg.L"])
		_rot("FrontLowerLeg.L", pose["FrontLowerLeg.L"])
		_rot("FrontUpperLeg.R", pose["FrontUpperLeg.R"])
		_rot("FrontLowerLeg.R", pose["FrontLowerLeg.R"])
	else:
		_leg("FrontUpperLeg.L", "FrontLowerLeg.L", legs.L)
		var e := sip * sip * (3.0 - 2.0 * sip)
		_leg("FrontUpperLeg.R", "FrontLowerLeg.R", (legs.R0 as Vector3).lerp(legs.R1, e))
	# сажаем попой на лавку: двигаем корову так, чтобы основание хвоста было над сиденьем
	var tb := cow_skel.global_transform * cow_skel.get_bone_global_pose(bones["Tail1"])
	var want := base + Vector3(0, DECK_Y + 0.6 + 0.12, TABLE_Z - 1.25)
	cow.global_position += want - tb.origin
	_rot("Tail1", 0.6 + sin(t * 2.3) * 0.25)
	if legs.is_empty():
		_solve_legs()
		return
	_feet_follow()
	# чашка всегда при правом копыте (ручкой к копыту) и ходит вместе с ним; у рта наклоняется к корове
	cup.global_position = _hoof("FrontLowerLeg.R", "FF.R") + CUP_OFF
	cup.rotation = Vector3(sip * 0.7, PI, 0)

const CUP_OFF := Vector3(0.1, 0.05, 0.0)     # центр чашки от низа правого копыта (ручка смотрит на копыто)
var legs := {}

func _leg(up: String, low: String, a: Vector3) -> void:
	_rot(up, a.x, a.z)
	_rot(low, a.y)

## Один раз: подбирает углы ног под стол, лавку и рот (корова стоит на месте, поэтому цели постоянные).
func _solve_legs() -> void:
	var b := base
	var tz := TABLE_Z
	var top := DECK_Y + TABLE_Y + 0.055                                   # верх скатерти
	# рот при глотке: голова в позе sip = 1
	_rot("Neck1", pose["Neck1"] + 0.04)
	_rot("Neck2", pose["Neck2"] + 0.04)
	_rot("Head", pose["Head"] + 0.12)
	var hg := cow_skel.global_transform * cow_skel.get_bone_global_pose(bones["Head"])
	var mouth := hg.origin + Vector3(0, pose["MouthY"], pose["MouthZ"])
	var cup_at_mouth := Vector3(b.x - 0.02, mouth.y - 0.04, mouth.z + 0.07)
	var r0 := Vector3(pose["FrontUpperLeg.R"], pose["FrontLowerLeg.R"], 0.0)
	legs.R0 = _solve("FrontUpperLeg.R", "FrontLowerLeg.R", "FF.R", b + Vector3(-0.08, top + 0.1, tz - 0.25) - CUP_OFF, r0)
	legs.R1 = _solve("FrontUpperLeg.R", "FrontLowerLeg.R", "FF.R", cup_at_mouth - CUP_OFF, legs.R0)
	legs.L = _solve("FrontUpperLeg.L", "FrontLowerLeg.L", "FF.L", b + Vector3(0.24, top + 0.01, tz - 0.1), Vector3(pose["FrontUpperLeg.L"], pose["FrontLowerLeg.L"], 0.0))
	# задние: бедро вперёд-вниз с лавки (колено ~0.3 м впереди и ниже таза), голень почти отвесно, копыта на полу
	for sd: String in ["L", "R"]:
		var up := "BackUpperLeg." + sd
		var low := "BackLowerLeg." + sd
		var a := Vector3(pose["BackUpperLeg"], pose["BackLowerLeg"], 0.0)
		_leg(up, low, a)
		var hip: Vector3 = cow_skel.global_transform * cow_skel.get_bone_global_pose(bones[up]).origin
		var knee: Vector3 = cow_skel.global_transform * cow_skel.get_bone_global_pose(bones[low]).origin
		var th := hip.distance_to(knee)
		a = _solve(up, low, "", hip + Vector3(0, -0.55, 0.83).normalized() * th, a, Vector3(1, 0, 0))
		knee = cow_skel.global_transform * cow_skel.get_bone_global_pose(bones[low]).origin
		a = _solve(up, low, "FFB." + sd, Vector3(knee.x, DECK_Y + 0.03, knee.z + 0.06), a, Vector3(0, 1, 0))
		legs["B" + sd] = a
	print("корова: ноги ", legs, " копыто R1 ", _hoof("FrontLowerLeg.R", "FF.R") - b, " рот ", mouth - b)

## Копыта в модели привязаны к костям-IK (IKFrontLeg/IKBackLeg → FF/FFB), которые сами за ногой не идут: без этого
## нижние части ног тянулись к полу и перекручивались. Ставим IK-кость туда, где она была бы относительно голени в покое.
func _feet_follow() -> void:
	for p in [["FrontLowerLeg.L", "IKFrontLeg.L"], ["FrontLowerLeg.R", "IKFrontLeg.R"], ["BackLowerLeg.L", "IKBackLeg.L"], ["BackLowerLeg.R", "IKBackLeg.R"]]:
		var li: int = bones[p[0]]
		var ki: int = bones[p[1]]
		if li < 0 or ki < 0:
			continue
		var rel := cow_skel.get_bone_global_rest(li).affine_inverse() * cow_skel.get_bone_global_rest(ki)
		cow_skel.set_bone_global_pose(ki, cow_skel.get_bone_global_pose(li) * rel)

## Низ копыта (кость FF/FFB) в мире при текущих углах голени.
func _hoof(lower: String, foot: String) -> Vector3:
	var li: int = bones[lower]
	var rel := cow_skel.get_bone_global_rest(li).affine_inverse() * cow_skel.get_bone_global_rest(bones[foot])
	return cow_skel.global_transform * (cow_skel.get_bone_global_pose(li) * rel).origin

## Подбор углов ноги (плечо: x и z, голень: x), чтобы низ копыта пришёл в точку target (покоординатный спуск, один раз).
## mask — какие углы подбирать; foot == "" — цель для колена (начала голени).
func _solve(up: String, low: String, foot: String, target: Vector3, a: Vector3, mask := Vector3.ONE) -> Vector3:
	var err := func(v: Vector3) -> float:
		_rot(up, v.x, v.z)
		_rot(low, v.y)
		if foot == "":
			return (cow_skel.global_transform * cow_skel.get_bone_global_pose(bones[low]).origin).distance_to(target)
		return _hoof(low, foot).distance_to(target)
	var best: float = err.call(a)
	var step := 0.4
	while step > 0.002:
		var moved := false
		for k in 3:
			if mask[k] == 0.0:
				continue
			for sg in [-1.0, 1.0]:
				var b := a
				b[k] += sg * step
				if k == 2 and absf(b.z) > 0.5:          # вбок плечо — немного
					continue
				var e: float = err.call(b)
				if e < best:
					best = e
					a = b
					moved = true
		if not moved:
			step *= 0.5
	err.call(a)
	return a

# ---------- столкновения ----------
func _build_collision() -> void:
	var body := StaticBody3D.new()
	add_child(body)
	var top := 0.2 + int(CABIN_H / 0.34) * 0.34
	_coll(body, base + Vector3(0, top * 0.5 + 1.0, 0), Vector3(CABIN_W + 0.8, top + 2.0, CABIN_D + 0.8))
	_coll(body, base + Vector3(0, DECK_Y + 0.6, TABLE_Z), Vector3(2.0, 1.2, 1.1))
	_coll(body, base + Vector3(0, DECK_Y + 0.6, TABLE_Z - 1.2), Vector3(2.2, 1.2, 0.9))     # лавка с коровой — до ~1.2 м, не выше
	# настил: герой ходит по доскам, а не по снегу внутри них. Верх — DECK_Y; по открытым краям скос 0.5 м
	# (~33°, меньше floor_max_angle 42°), чтобы на 0.22 м заходить шагом, а не упираться (20.12.2026)
	var hx := (CABIN_W + 1.5) * 0.5
	var z0 := CABIN_D * 0.5
	var pts := PackedVector3Array()
	for q in [[hx, z0, DECK_Y], [hx, z0 + 5.0, DECK_Y], [hx + 0.5, z0, -0.15], [hx + 0.5, z0 + 5.5, -0.15]]:
		pts.append(Vector3(q[0], q[2], q[1]))
		pts.append(Vector3(-q[0], q[2], q[1]))
	var deck := CollisionShape3D.new()
	var cv := ConvexPolygonShape3D.new()
	cv.points = pts
	deck.shape = cv
	deck.position = base
	body.add_child(deck)
	# столб с лампой и флагшток
	_coll(body, base + Vector3(1.6, DECK_Y + 1.2, TABLE_Z + 0.9), Vector3(0.16, 2.4, 0.16))
	var px := -CABIN_W * 0.5 - 0.3
	var pz := CABIN_D * 0.5 + 4.2
	_coll(body, Vector3(base.x + px, _gy(px, pz) + 2.9, base.z + pz), Vector3(0.28, 6.0, 0.28))

func _coll(body: StaticBody3D, pos: Vector3, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.position = pos
	body.add_child(cs)

# ---------- вокруг избушки: сугробы, тропа, поленница, флажок, фонарь у двери ----------
func _gy(x: float, z: float) -> float:
	return terrain.height_at(base.x + x, base.z + z)

func _build_extras() -> void:
	var snow_m := _mat(Color(0.93, 0.95, 1.0), 0.0, 0.9)
	# сугробы у стен: низкие мягкие холмики, наполовину в земле
	var drifts := [[-3.6, -2.1, 1.7, 0.7, 1.1], [-4.2, 2.6, 1.8, 0.7, 1.5], [-1.5, -3.4, 2.8, 0.9, 1.5], [2.2, -3.5, 2.4, 0.8, 1.3], [4.3, -0.5, 1.9, 0.7, 2.4], [4.2, 2.2, 1.6, 0.6, 1.4], [-4.6, -2.6, 2.0, 0.8, 1.7], [7.0, 5.5, 1.5, 0.5, 1.2]]
	for d in drifts:
		var sp := SphereMesh.new()
		sp.radius = 1.0
		sp.height = 2.0
		sp.radial_segments = 14
		sp.rings = 7
		_part(sp, snow_m, Vector3(base.x + d[0], _gy(d[0], d[1]) - d[3] * 0.25, base.z + d[1]), Vector3.ZERO, Vector3(d[2], d[3], d[4]))
	# тропа от края площадки к двери: полоса утоптанного снега
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c0 := Color(0.82, 0.83, 0.9)
	var c1 := Color(0.86, 0.86, 0.92)
	var z := -1.0
	var prev_l := Vector3.ZERO
	var prev_r := Vector3.ZERO
	var first := true
	while z >= 3.4:
		var cx := sin(z * 0.11) * 1.8 * clampf((z - 8.0) / 12.0, 0.0, 1.0) + 0.2
		var w := 0.95 + 0.2 * sin(z * 0.7)
		var l := Vector3(base.x + cx - w, _gy(cx - w, z) + 0.06, base.z + z)
		var r := Vector3(base.x + cx + w, _gy(cx + w, z) + 0.06, base.z + z)
		if not first:
			var col := c0 if int(z) % 2 == 0 else c1
			for v in [prev_l, prev_r, l, prev_r, r, l]:
				st.set_color(col)
				st.set_normal(Vector3.UP)
				st.add_vertex(v)
		prev_l = l
		prev_r = r
		first = false
		z -= 1.0
	if not first:      # тропа убрана (тёмная полоса от крыльца), код оставлен на случай возврата
		var tm := st.commit()
		var tmat := StandardMaterial3D.new()
		tmat.vertex_color_use_as_albedo = true
		tmat.vertex_color_is_srgb = true
		tmat.roughness = 0.95
		tmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		tm.surface_set_material(0, tmat)
		var tmi := MeshInstance3D.new()
		tmi.mesh = tm
		tmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(tmi)
	# поленница у левой стены
	var wood := _mat(Color(0.55, 0.38, 0.24), 0.0, 0.9)
	var wood2 := _mat(Color(0.46, 0.31, 0.2), 0.0, 0.9)
	# поленья лежат поперёк стены (торцами наружу), ряды вдоль стены с шагом 0.36 при Ø 0.34 — не сливаются;
	# каждый ряд выше в ложбинах нижнего; снежная шапка лежит прямо на верхнем ряду (20.12.2026)
	var wx := -CABIN_W * 0.5 - 0.17 - 0.05 - 0.45
	var gy := _gy(wx, 0.0)
	for row in 4:
		for i in 5 - row:
			var lg := _cyl(0.17, 0.9)
			_part(lg, wood if (i + row) % 2 == 0 else wood2, Vector3(base.x + wx, gy + 0.15 + row * 0.3, base.z - 0.72 + (i + row * 0.5) * 0.36), Vector3(0, 0, PI / 2))
	var cap := BoxMesh.new()
	cap.size = Vector3(1.0, 0.14, 0.86)
	_part(cap, snow_m, Vector3(base.x + wx, gy + 0.15 + 0.9 + 0.17 + 0.05, base.z), Vector3.ZERO)
	# столб с красным флажком и колокольчиком (виден издалека)
	var px := -CABIN_W * 0.5 - 0.3
	var pz := CABIN_D * 0.5 + 4.2
	var pg := _gy(px, pz)
	_part(_cyl(0.15, 6.0, 0.1), _mat(Color(0.35, 0.24, 0.17), 0.0, 0.8), Vector3(base.x + px, pg + 2.9, base.z + pz))
	flag = Node3D.new()
	flag.position = Vector3(base.x + px, pg + 5.2, base.z + pz)
	add_child(flag)
	var fm := _mat(Color("C8352E"), 0.0, 0.7)
	fm.emission_enabled = true
	fm.emission = Color("C8352E")
	fm.emission_energy_multiplier = 0.45
	fm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var fb := BoxMesh.new()
	fb.size = Vector3(0.04, 1.1, 1.9)
	fb.material = fm
	var fmi := MeshInstance3D.new()
	fmi.mesh = fb
	fmi.position = Vector3(0, 0, 1.0)
	flag.add_child(fmi)
	var bell := _cyl(0.17, 0.22, 0.04)          # раструбом вниз
	_part(bell, _mat(Color(0.9, 0.68, 0.25), 0.8, 0.3), Vector3(base.x + px, pg + 4.28, base.z + pz + 0.45))   # верх колокола у перекладины
	_part(_cyl(0.015, 0.6), _mat(Color(0.3, 0.22, 0.16)), Vector3(base.x + px, pg + 4.4, base.z + pz + 0.22), Vector3(PI / 2, 0, 0))
	# второй фонарь у двери (без света: сам горит тёплым)
	var lb := SphereMesh.new()
	lb.radius = 0.15
	lb.height = 0.3
	var lm := StandardMaterial3D.new()
	lm.albedo_color = Color(1.0, 0.8, 0.45)
	lm.emission_enabled = true
	lm.emission = Color("FFB45A")
	lm.emission_energy_multiplier = 4.0
	lb.material = lm
	var lbi := MeshInstance3D.new()
	lbi.mesh = lb
	lbi.position = base + Vector3(-1.3, DECK_Y + 2.1, CABIN_D * 0.5 + 0.38)
	add_child(lbi)
	# кронштейн: планка из стены над фонарём и короткий подвес к его верху
	var bm := _mat(Color(0.2, 0.15, 0.12), 0.0, 0.8)
	var arm := BoxMesh.new()
	arm.size = Vector3(0.05, 0.05, 0.3)
	_part(arm, bm, base + Vector3(-1.3, DECK_Y + 2.33, CABIN_D * 0.5 + 0.24))
	var hang := BoxMesh.new()
	hang.size = Vector3(0.03, 0.1, 0.03)
	_part(hang, bm, base + Vector3(-1.3, DECK_Y + 2.27, CABIN_D * 0.5 + 0.38))


## Гирлянда: шнур с провисанием от угла избушки к столбу с фонарём, 6 тёплых лампочек (сами горят, без света).
func _build_garland() -> void:
	var a := base + Vector3(-CABIN_W * 0.5 + 0.2, CABIN_H - 0.15, CABIN_D * 0.5 + 0.1)
	var b := base + Vector3(1.6, DECK_Y + 2.4, TABLE_Z + 0.9)
	var cord := _mat(Color(0.2, 0.15, 0.12), 0.0, 0.9)
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color(1.0, 0.8, 0.45)
	bm.emission_enabled = true
	bm.emission = Color("FFB45A")
	bm.emission_energy_multiplier = 3.5
	var prev := a
	for i in range(1, 13):
		var u := i / 12.0
		var pt := a.lerp(b, u) - Vector3(0, 0.9 * sin(u * PI), 0)
		var seg := _cyl(0.015, prev.distance_to(pt))
		var mi := _part(seg, cord, (prev + pt) * 0.5)
		mi.look_at_from_position((prev + pt) * 0.5, pt, Vector3.UP)
		mi.rotate_object_local(Vector3.RIGHT, PI / 2)
		prev = pt
		if i % 2 == 0 and i < 12:
			var sp := SphereMesh.new()
			sp.radius = 0.11
			sp.height = 0.22
			sp.radial_segments = 10
			sp.rings = 5
			sp.material = bm
			var bi := MeshInstance3D.new()
			bi.mesh = sp
			bi.position = pt - Vector3(0, 0.12, 0)
			bi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(bi)

## Красный шарф на шее коровы: яркий акцент издалека.
func _build_scarf() -> void:
	if cow_skel == null:
		return
	var ba := BoneAttachment3D.new()
	ba.bone_name = "Neck2"
	cow_skel.add_child(ba)
	var tor := TorusMesh.new()
	tor.inner_radius = 0.007
	tor.outer_radius = 0.0135
	tor.rings = 16
	tor.ring_segments = 8
	var m := _mat(Color("C8352E"), 0.0, 0.7)
	m.emission_enabled = true
	m.emission = Color("C8352E")
	m.emission_energy_multiplier = 0.3
	tor.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = tor
	ba.add_child(mi)
