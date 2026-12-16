extends SceneTree
## Сколько ледяных склонов на зёрнах: Godot --headless --path . -s tools/slidecheck.gd -- 1 5 7
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	for a in args:
		var t: Node3D = load("res://scripts/terrain.gd").new()
		t.set_seed(int(a))
		# плана проходов и озёр нет без build — берём полный build без дерева
		t.build()
		var ar := 0.0
		var xs := []
		for zz in range(int(t._king_z.x), int(t._king_z.y), 50):
			for xx in range(-1950, 1950, 50):
				if t.in_kingdom(xx, zz):
					ar += 2500.0
		print("seed ", a, ": склонов ", t.slides.size(), ", площадь ", snappedf(ar / 1.0e6, 0.01), " км2, чанков ", snappedf(ar / 62500.0, 0.1), ", цель 1 на 3 чанка = ", int(round(ar / 187500.0)))
		for S in t.slides:
			xs.append(int(S.p0.x))
		xs.sort()
		print("   x: ", xs)
		for S in t.slides:
			print("   top ", S.top.round(), " len ", snappedf(S.len, 1), " w ", snappedf(S.w, 0.1), " k ", snappedf(S.k, 0.01))
	quit()
