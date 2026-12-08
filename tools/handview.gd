extends Node
## Кисть отдельно с осями: -- --handview, снимки в LT_OUT. Красная — X, зелёная — Y, синяя — Z.
var main: Node3D
const Hand := preload("res://scripts/hero_hand.gd")
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout
func snap(nm: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("LT_OUT") + "/" + nm + ".png")
func axis(p: Node3D, d: Vector3, c: Color) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.004
	cm.bottom_radius = 0.004
	cm.height = 0.2
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.no_depth_test = true
	cm.material = m
	mi.mesh = cm
	p.add_child(mi)
	var up := d.normalized()
	var x := up.cross(Vector3(0.3, 0.5, 0.8)).normalized()
	mi.basis = Basis(x, up, x.cross(up))
	mi.position = d.normalized() * 0.1
func _ready() -> void:
	await wait(2.0)
	var sp: Vector2 = main.terrain.SPAWN
	var base := Vector3(sp.x, main.terrain.height_at(sp.x, sp.y + 40.0) + 12.0, sp.y + 40.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.8, 0.15, 0.2)
	var hs := []
	for i in 3:
		var h: Node3D = Hand.new()
		main.add_child(h)
		h.setup(true, mat)
		h.global_position = base + Vector3((i - 1) * 0.35, 0, 0)
		axis(h, Vector3.RIGHT, Color.RED)
		axis(h, Vector3.UP, Color.GREEN)
		axis(h, Vector3.BACK, Color.BLUE)
		hs.append(h)
	hs[0].pose(0.0)
	hs[1].pose(0.5)
	hs[2].pose(1.0)
	var cam := Camera3D.new()
	add_child(cam)
	cam.fov = 45.0
	main.hero.global_position = base + Vector3(30, 0, 0)
	for v in [["front_z", Vector3(0, 0.1, 1.2)], ["side_x", Vector3(1.2, 0.1, 0.0)], ["back", Vector3(0, 0.1, -1.2)]]:
		cam.global_position = base + v[1]
		cam.look_at(base + Vector3(0, 0.08, 0))
		cam.current = true
		await wait(0.3)
		await snap(v[0])
	get_tree().quit()
