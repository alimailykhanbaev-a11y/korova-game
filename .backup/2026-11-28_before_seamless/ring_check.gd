extends SceneTree
## Проверка кольца скал: высота стены по всему кругу и проходы (godot --headless -s tools/ring_check.gd)
func _init() -> void:
	var T = load("res://scripts/terrain.gd")
	var t = T.new()
	t.configure(0)
	get_root().add_child(t)
	t.build()
	var worst := 1e9
	var worst_a := 0.0
	var lows := 0
	for k in 1440:
		var a := TAU * k / 1440.0
		var u: Vector2 = Vector2(cos(a), sin(a))
		var p: Vector2 = u * 330.0
		var r0: float = t.RING_R - t.ring_s(p.x, p.y)
		# снаружи: самая высокая точка в 4..30 м от стены; внутри: верх скалы 3..6 м
		var out_h := -1e9
		for d in range(4, 31, 2):
			var q: Vector2 = u * (r0 + d)
			out_h = maxf(out_h, t.height_at(q.x, q.y))
		var in_h := 1e9
		for d in range(3, 7):
			var q: Vector2 = u * (r0 - d)
			in_h = minf(in_h, t.height_at(q.x, q.y))
		var wall: float = in_h - out_h
		if t.in_tunnel(u.x * r0, u.y * r0, 2.0):
			continue
		if wall < worst:
			worst = wall
			worst_a = a
		if wall < 18.0:
			lows += 1
	print("RING min wall=", snappedf(worst, 0.1), " at deg=", snappedf(rad_to_deg(worst_a), 1), " low(<18m) samples=", lows)
	for tn in t.tunnels:
		print("tunnel deg=", snappedf(rad_to_deg(tn[0]), 1), " mouth=", tn[1].round(), " top=", snappedf(tn[3], 1), " floor=", snappedf(tn[1].y, 1))
	quit()
