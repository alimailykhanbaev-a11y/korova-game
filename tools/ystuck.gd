extends Node
var main: Node3D
func _ready() -> void:
	await get_tree().create_timer(3.0).timeout
	var T: Node3D = main.terrain
	var ps := []
	for i in T.tunnels.size():
		if T.tunnels[i][5] == T._king - 1:
			ps.append(i)
	main.hero.controls_enabled = false
	main.place_den(ps[0])
	var c: Vector2 = main.den_info[0]
	var hp := Vector3(c.x, T.height_at(c.x, c.y), c.y) + Vector3(40, 0, 0)
	main.hero.global_position = Vector3(hp.x, T.height_at(hp.x, hp.z) + 1.0, hp.z)
	main.locations.load_around(hp, 150.0)
	var y: Node3D
	for i in 40:
		var ys: Array = main.chunks.alive("yeti")
		if ys.size() > 0:
			y = ys[0]; break
		await get_tree().create_timer(0.5).timeout
	print("YST yeti ", y)
	await get_tree().create_timer(3.0).timeout
	var c0: Vector3 = y.skel.global_position
	var tp := c0 + Vector3(-35, 0, -10)
	main.hero.global_position = Vector3(tp.x, T.height_at(tp.x, tp.z) + 1.0, tp.z)
	y.hear(tp, 150.0)
	print("YST noise at ", tp)
	print("YST den ", main.den_info)
	for i in 40:
		if not is_instance_valid(y):
			print("YST yeti freed"); break
		print("YST ", i, " pos ", y.skel.global_position.round(), " st ", y.state, " tgt ", y.target, " stuck ", y.stuck_t)
		await get_tree().create_timer(1.0).timeout
	get_tree().quit()
