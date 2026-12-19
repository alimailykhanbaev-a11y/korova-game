extends SceneTree
## Высоты вокруг избушки (м над полом избушки): Godot --path . --script tools/hutprobe.gd -- 5
func _init() -> void:
	var T = load("res://scripts/terrain.gd").new()
	var sd := 5
	for a in OS.get_cmdline_user_args():
		sd = a.to_int()
	T.set_seed(sd)
	var s: Vector2 = T.SUMMIT
	var h0: float = T.raw_height(s.x, s.y)
	print("SUMMIT ", s, " h0 ", h0, " height_at ", T.height_at(s.x, s.y))
	for ang in [0, 45, 90, 135, 180, 225, 270, 315]:
		var line := "ang %3d: " % ang
		for d in [10, 20, 30, 40, 50, 60, 80, 100, 140, 180]:
			var v: Vector2 = Vector2(cos(deg_to_rad(ang)), sin(deg_to_rad(ang))) * d
			line += "%5d" % int(T.raw_height(s.x + v.x, s.y + v.y) - h0)
		print(line)
	quit()
