extends Node
## Фото йети в Царстве льда: Godot --path . -- --yetishot=ПАПКА --shot=movie --seed=5 --pos=0,-300
var main: Node3D
var dir := ""
var skel := Skeleton3D.new()
var B := {}

func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout

func _yeti() -> void:
	var r: Array = preload("res://tools/yeti_view.gd").make_mesh()
	var bones: Array = (r[0] as ArrayMesh).get_meta("bones")
	for i in bones.size():
		var b: Array = bones[i]
		skel.add_bone(b[0])
		B[b[0]] = i
		var at := Vector3(b[2], b[3], b[4])
		var par := int(b[1])
		if par >= 0:
			skel.set_bone_parent(i, par)
			at -= Vector3(bones[par][2], bones[par][3], bones[par][4])
		skel.set_bone_rest(i, Transform3D(Basis(), at))
		skel.set_bone_pose_position(i, at)
	var body := MeshInstance3D.new()
	body.mesh = r[0]
	body.skin = r[1]
	skel.add_child(body)
	main.add_child(skel)
	body.skeleton = NodePath("..")

func _bone(nm: String, rx: float, ry := 0.0, rz := 0.0) -> void:
	skel.set_bone_pose_rotation(B[nm], Quaternion(Basis(Vector3.UP, ry) * Basis(Vector3.RIGHT, rx) * Basis(Vector3.BACK, rz)))

func _ready() -> void:
	var T: Node3D = main.terrain
	var H: CharacterBody3D = main.hero
	await wait(1.0)
	H.controls_enabled = false
	# ровное место на льду в Царстве льда, рядом с высокими волнами (по перепаду высот вокруг)
	seed(11)
	var spot := Vector3.INF
	var best := -1.0
	for i in 30000:
		var x := randf_range(-1200, 1200)
		var z := randf_range(-850, -200)
		if not T.in_kingdom(x, z, 60.0) or T.in_lake(x, z, 15.0) or T.near_crevasse(x, z, 20.0):
			continue
		if T.normal_at(x, z).y < 0.985 or T.ice_k(x, z) < 0.5:
			continue
		var h0: float = T.height_at(x, z)
		var relief := 0.0
		for a in 8:
			var d := Vector2.from_angle(a * TAU / 8.0) * 25.0
			relief = maxf(relief, T.height_at(x + d.x, z + d.y) - h0)
		var flat := true
		for a in 6:
			var d := Vector2.from_angle(a * TAU / 6.0) * 6.0
			if absf(T.height_at(x + d.x, z + d.y) - h0) > 0.6: flat = false
		if flat and relief > best and relief < 30.0:
			best = relief
			spot = Vector3(x, h0, z)
	print("йети: место ", spot.round(), " перепад вокруг ", snappedf(best, 0.1))
	main.locations.load_around(spot, 120.0)
	_yeti()
	skel.global_position = spot
	skel.rotation.y = 0.6
	H.global_position = spot + skel.global_transform.basis * Vector3(1.6, 0.6, 1.6)
	H.velocity = Vector3.ZERO
	# грозная поза
	_bone("Chest", 0.12)
	_bone("Head", 0.12)
	_bone("UpperArm.L", -0.3, 0, 0.22)
	_bone("UpperArm.R", -0.3, 0, -0.22)
	_bone("ForeArm.L", -0.4)
	_bone("ForeArm.R", -0.4)
	_bone("Jaw", 0.2)
	for n in main.get_children():   # без интерфейса
		if n is CanvasLayer: n.visible = false
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	var cam := Camera3D.new()
	cam.fov = 45
	main.add_child(cam)
	cam.make_current()
	var atmo = main.get("atmo")
	if OS.get_environment("YETI_SIZES") != "":
		await _sizes(spot, cam, atmo, H)
		get_tree().quit()
		return
	var shots := [["k1_day", 12.0, 0.35, 6.5, 1.4, 1.3], ["k2_wide", 12.0, -0.5, 16.0, 4.0, 2.0],
		["k3_low", 15.5, 0.0, 4.2, 0.6, 1.7], ["k4_night", 22.5, 0.4, 6.0, 1.5, 1.4]]
	for s in shots:
		if atmo: atmo.hour = s[1]
		var b := skel.global_transform.basis
		var fwd := b * Vector3(sin(s[2]), 0, cos(s[2]))
		cam.global_position = spot + fwd * s[3] + Vector3(0, s[4] + maxf(0.0, T.height_at(spot.x + fwd.x * s[3], spot.z + fwd.z * s[3]) - spot.y), 0)
		cam.look_at(spot + Vector3(0, s[5], 0))
		H.global_position = spot + b * Vector3(1.6, 0.6, 1.6)
		H.velocity = Vector3.ZERO
		await wait(1.5)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(dir + "/" + s[0] + ".png")
		print("снято ", s[0])
	get_tree().quit()

## Сравнение роста: йети в k раз выше героя (YETI_SIZES=2,3,4) — общий план и вид из-за плеча героя.
func _sizes(spot: Vector3, cam: Camera3D, atmo, H: CharacterBody3D) -> void:
	if atmo: atmo.hour = 12.0
	var hb := AABB()
	var first := true
	for mi in H.find_children("*", "MeshInstance3D", true, false):
		if not (mi as MeshInstance3D).visible: continue
		var bb: AABB = mi.global_transform * (mi as MeshInstance3D).get_aabb()
		if bb.size.y > 3.0 or bb.size.x > 3.0 or bb.get_center().distance_to(H.global_position) > 2.5: continue   # не тело (подсветка, тень и т. п.)
		hb = bb if first else hb.merge(bb)
		first = false
	var hh := hb.size.y
	print("рост героя ", snappedf(hh, 0.01), " м, йети сейчас 2.34 м (", snappedf(2.34 / hh, 0.1), " раза)")
	var b := skel.global_transform.basis
	var fwd := b * Vector3(0, 0, 1)
	var right := b * Vector3(1, 0, 0)
	for ks in OS.get_environment("YETI_SIZES").split(","):
		var k := float(ks)
		var sc := k * hh / 2.34
		skel.scale = Vector3.ONE * sc
		var tall := 2.34 * sc
		# герой стоит перед йети, лицом к нему
		var hp := spot + fwd * (1.2 + 0.9 * sc) + right * 0.6
		H.global_position = Vector3(hp.x, T_h(hp) + 0.05, hp.z)
		H.velocity = Vector3.ZERO
		# 1) общий план сбоку
		var side := (fwd * 0.55 + right).normalized()
		var mid := (spot + hp) * 0.5
		var dist := tall * 2.0 + 4.0
		cam.global_position = mid + side * dist + Vector3(0, tall * 0.45, 0)
		cam.look_at(mid + Vector3(0, tall * 0.45, 0))
		await wait(1.5)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(dir + "/size%dx_side.png" % int(k))
		# 2) из-за спины героя, снизу вверх — как увидит игрок
		cam.global_position = hp + fwd * 2.6 + right * 0.9 + Vector3(0, 1.3, 0)
		cam.look_at(spot + Vector3(0, tall * 0.55, 0))
		await wait(1.0)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(dir + "/size%dx_hero.png" % int(k))
		print("снято ", k, "x: йети ", snappedf(tall, 0.1), " м")

func T_h(p: Vector3) -> float:
	return main.terrain.height_at(p.x, p.z)
