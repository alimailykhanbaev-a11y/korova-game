extends SceneTree
## Профиль подхода к избушке с юга (каждые 5 м): высота над полом и уклон. Godot --path . --script tools/hutline.gd -- СЕМЯ
func _init() -> void:
	var T = load("res://scripts/terrain.gd").new()
	var args := OS.get_cmdline_user_args()
	T.set_seed(int(args[0]) if args.size() > 0 else 5)
	var s: Vector2 = T.SUMMIT
	var h0: float = T.raw_height(s.x, s.y)
	var prev: float = h0
	var worst := 0.0
	var line := ""
	for k in range(1, 41):
		var hh: float = T.raw_height(s.x, s.y + k * 5.0)
		var a := rad_to_deg(atan(absf(hh - prev) / 5.0))
		worst = maxf(worst, a)
		line += "%d:%d/%d° " % [k * 5, int(hh - h0), int(a)]
		prev = hh
	print(line)
	print("самый крутой шаг на подходе (0–200 м): %d°" % int(worst))
	quit()
