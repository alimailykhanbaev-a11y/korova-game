extends Node
## Знаки у входов: -- --signtest=ПАПКА --shot=movie --seed=5 --nocold --hour=13 --weather=clear
## По каждой локации: что стоит, посадка на землю, ничего ли не мешает; кадры с тропы и крупно.
var main: Node3D
var dir := ""
var fc: Camera3D
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout

func shot(nm: String, cam: Vector3, look: Vector3) -> void:
	fc.global_position = cam
	fc.look_at(look, Vector3.UP)
	fc.current = true
	for l in main.find_children("*", "CanvasLayer", true, false):
		l.visible = false
	await wait(0.35)
	fc.current = true
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(dir + "/" + nm + ".jpg", 0.9)

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	await wait(1.5)
	var T: Node3D = main.terrain
	fc = Camera3D.new()
	fc.far = 6000.0
	main.add_child(fc)
	print("порядок ", T.order)
	for w in T.WALLS.size():
		var n: int = w * T.PASS_COUNT + T.PASS_COUNT / 2
		var t: Array = T.tunnels[n]
		main.set_process(false)
		main.locations.load_around(Vector3(t[0], 0, t[1].z - 65.0), 200.0)
		main.hero.global_position = Vector3(t[0], T.height_at(t[0], t[1].z - 40.0) + 0.4, t[1].z - 40.0)
		main.hero.velocity = Vector3.ZERO
		main._put_camp(n)
		await wait(1.5)
		var S: Node3D = main.camp.get_node("Signs")
		for b: Node3D in S.get_children():
			var p := b.global_position
			var lo := INF
			var hi := -INF
			for a in 8:
				var h: float = T.height_at(p.x + cos(a * TAU / 8) * 0.25, p.z + sin(a * TAU / 8) * 0.25) - p.y
				lo = minf(lo, h)
				hi = maxf(hi, h)
			var q := PhysicsShapeQueryParameters3D.new()
			var sp := SphereShape3D.new()
			sp.radius = 0.6
			q.shape = sp
			q.transform.origin = p + Vector3(0, 1.4, 0)
			q.exclude = [b.get_rid(), main.hero.get_rid()]
			var hits: Array = main.get_world_3d().direct_space_state.intersect_shape(q)
			print("место ", w + 1, " ", b.name, ": земля у столба ", snappedf(lo, 0.01), "..", snappedf(hi, 0.01), "; не висит ", lo > -0.02, "; до костра ", snappedf(p.distance_to(main.camp.fire_at), 0.1), "; мешают ", hits.size())
			await shot("m%d_%s" % [w + 1, b.name], p + b.global_basis.z * 2.6 + Vector3(0, 1.3, 0), p + Vector3(0, 1.15, 0))
		for d: float in [32.0, 50.0]:
			var e := Vector3(t[0], 0, t[1].z - d)
			e.y = T.height_at(e.x, e.z) + 1.3
			var l := e + Vector3(0, 0, -18.0)
			l.y = T.height_at(l.x, l.z) + 1.2
			await shot("m%d_trail%d" % [w + 1, int(d)], e, l)
		# лавины: сходят сами только в Снежном лесу
		var hz: Node3D = main.hazards
		var got := 0
		for d: float in [130.0, 200.0, 280.0]:
			var hp := Vector3(t[0], 0, t[1].z - d)
			main.locations.load_around(hp, 200.0)
			hp.y = T.height_at(hp.x, hp.z) + 0.5
			for k in 4:
				main.hero.global_position = hp
				main.hero.velocity = Vector3.ZERO
				hz.aval_timer = 0.0
				await wait(0.15)
			got = maxi(got, hz.avals.size())
		print("место ", w + 1, " лавин сошло: ", got, " (лес: ", T.is_snow_forest(w + 1), ")")
		for a in hz.avals:
			a[0].queue_free()
		hz.avals.clear()
	print("signtest готов")
	get_tree().quit()
