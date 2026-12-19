extends Node
## Лужа от жаровни на льду (brazier.gd _puddle): ровный лёд, лёд с изгибом, лёд озера — крупные кадры без интерфейса.
## Godot --path . -- --puddletest=ПАПКА --shot=movie --seed=5 --pos=0,-300
var main: Node3D
var dir := ""

func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout

## Место на льду: kind "flat" — ровно; "bend" — изгиб (середина выше/ниже краёв на 1 м); "lake" — лёд озера.
func _find(kind: String) -> Vector3:
	var T: Node3D = main.terrain
	seed(23)
	var best := Vector3.INF
	var best_k := -1.0
	for i in 40000:
		var x := randf_range(-1200, 1200)
		var z := randf_range(-850, -200)
		if not T.in_kingdom(x, z, 40.0) or T.near_crevasse(x, z, 8.0):
			continue
		var lake: bool = T.in_lake(x, z)
		if (kind == "lake") != lake:
			continue
		if kind == "lake":
			if T.in_lake(x, z, 3.0):
				return Vector3(x, T.lake_at(x, z)[0].y, z)
			continue
		if T.ice_k(x, z) < 0.6 or T.normal_at(x, z).y < 0.8:
			continue
		var h0: float = T.height_at(x, z)
		var dev := 0.0
		for a in 8:
			var d := Vector2.from_angle(a * TAU / 8.0) * 0.9
			dev = maxf(dev, absf(T.height_at(x + d.x, z + d.y) - h0))
		if kind == "flat":
			if dev < 0.03 and T.normal_at(x, z).y > 0.99:
				return Vector3(x, h0, z)
		elif dev > best_k and dev < 0.5:
			best_k = dev
			best = Vector3(x, h0, z)
	print("лужа: ", kind, " перепад в 0,9 м: ", snappedf(best_k, 0.01))
	return best

func _ready() -> void:
	await wait(2.0)
	var H: CharacterBody3D = main.hero
	var Bz: Node3D = main.brazier
	H.controls_enabled = false
	DirAccess.make_dir_recursive_absolute(dir)
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	var cam := Camera3D.new()
	cam.fov = 50
	main.add_child(cam)
	cam.make_current()
	var atmo = main.get("atmo")
	if atmo: atmo.hour = 12.5
	for kind in ["flat", "bend", "lake"]:
		var p := _find(kind)
		if p == Vector3.INF:
			print("лужа: не нашёл место ", kind)
			continue
		main.locations.load_around(p, 80.0)
		await wait(1.0)
		if kind != "lake":
			p.y = main.terrain.height_at(p.x, p.z)
		H.global_position = p + Vector3(6, 1, 6)
		H.velocity = Vector3.ZERO
		Bz.landed(p)
		for stage in [0.3, 1.0]:
			Bz.sink = Bz.SINK_MAX * stage * (0.95 if kind != "lake" else 0.5)
			Bz.ground_pos.y = Bz.base_y - Bz.sink * (0.3 if kind == "lake" else 0.8)
			for v in [[0.0, 2.4, 1.3], [2.2, 3.6, 0.5], [1.2, 3.0, 0.8]]:
				var fwd := Vector3(sin(v[0]), 0, cos(v[0]))
				cam.global_position = p + fwd * v[1] + Vector3(0, v[2], 0)
				cam.look_at(p + Vector3(0, 0.1, 0))
				await wait(0.6)
				await RenderingServer.frame_post_draw
				var nm := "%s_%d_%d" % [kind, int(stage * 100), int(v[0] * 10)]
				get_viewport().get_texture().get_image().save_png(dir + "/" + nm + ".png")
				print("снято ", nm, " видна лужа ", Bz.puddle != null and Bz.puddle.visible)
	get_tree().quit()
