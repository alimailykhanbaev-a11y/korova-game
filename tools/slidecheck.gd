extends SceneTree
## Сколько ледяных склонов на зёрнах: Godot --headless --path . -s tools/slidecheck.gd -- 1 5 7
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	for a in args:
		var t: Node3D = load("res://scripts/terrain.gd").new()
		t.set_seed(int(a))
		# плана проходов и озёр нет без build — берём полный build без дерева
		t.build()
		print("seed ", a, ": склонов ", t.slides.size())
		for S in t.slides:
			print("   top ", S.top.round(), " len ", snappedf(S.len, 1), " w ", snappedf(S.w, 0.1), " k ", snappedf(S.k, 0.01))
	quit()
