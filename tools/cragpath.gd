extends SceneTree
## Проходима ли гора до избушки: поиск пути по сетке 6 м, крутизна не больше LIM градусов.
## GAIN=0 — без скал (для сравнения). Godot --path . --script tools/cragpath.gd -- СЕМЯ [LIM]
func _init() -> void:
	var T = load("res://scripts/terrain.gd").new()
	var args := OS.get_cmdline_user_args()
	var sd := int(args[0]) if args.size() > 0 else 5
	var lim := float(args[1]) if args.size() > 1 else 42.0
	T.set_seed(sd)
	T.crag_gain = float(OS.get_environment("GAIN")) if OS.get_environment("GAIN") != "" else 1.0
	var st := 6.0
	var x0 := -1900.0
	var z0 := -2100.0
	var z1: float = T.WALLS[2][0] - 140.0
	var nx := int(3800.0 / st)
	var nz := int((z1 - z0) / st)
	var h := PackedFloat32Array()
	h.resize(nx * nz)
	for j in nz:
		for i in nx:
			h[j * nx + i] = T.raw_height(x0 + i * st, z1 - j * st)      # j растёт к вершине
	var tl := tan(deg_to_rad(lim)) * st
	var seen := PackedByteArray()
	seen.resize(nx * nz)
	var q := []
	# старт: вся нижняя строка
	for i in nx:
		q.append(i)
		seen[i] = 1
	var qi := 0
	var goal_j := nz - 1
	var best_j := 0
	while qi < q.size():
		var k: int = q[qi]
		qi += 1
		var i := k % nx
		var j := k / nx
		best_j = maxi(best_j, j)
		for d in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
			var a: int = i + d[0]
			var b: int = j + d[1]
			if a < 0 or b < 0 or a >= nx or b >= nz:
				continue
			var kk: int = b * nx + a
			if seen[kk] == 1 or absf(h[kk] - h[k]) > tl:
				continue
			seen[kk] = 1
			q.append(kk)
	var reach := 0
	for k in seen.size():
		reach += seen[k]
	var sx: int = int((T.SUMMIT.x - x0) / st)
	var sj: int = int((z1 - (T.SUMMIT.y + 60.0)) / st)
	print("seed ", sd, " lim ", lim, " достигнуто ", reach * 100 / (nx * nz), "% клеток, самый дальний ряд ", best_j, " из ", nz - 1, ", у избушки (60 м): ", seen[sj * nx + sx] == 1)
	quit()
