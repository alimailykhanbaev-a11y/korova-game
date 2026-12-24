extends SceneTree
## Можно ли пройти каждую локацию пешком, без ледорубов, при любом порядке (сетка 8 м, не круче LIM°).
## Godot --path . --script tools/orderpath.gd -- ЗЕРНО [LIM]
func _init() -> void:
	var T = load("res://scripts/terrain.gd").new()
	var args := OS.get_cmdline_user_args()
	var sd := int(args[0])
	var lim := float(args[1]) if args.size() > 1 else 42.0
	T.set_seed(sd)
	var st := 8.0
	var x0 := -1400.0
	var nx := 350
	var tl := tan(deg_to_rad(lim)) * st
	print("ПУТЬ зерно ", sd, " порядок ", T.order)
	for l in range(1, 4):
		var z1: float = T.WALLS[l - 1][0] + 40.0
		var z0: float = T.SUMMIT.y - 60.0 if l == 3 else T.WALLS[l][0] - 700.0
		var nz := int((z1 - z0) / st)
		var h := PackedFloat32Array()
		h.resize(nx * nz)
		var ok := PackedByteArray()          # 1 — внутри локации, 2 — у цели
		ok.resize(nx * nz)
		var q := []
		var starts := []
		for i in nx:
			var x := x0 + i * st
			var low := -1
			for j in nz:
				var z := z1 - j * st
				var s0: float = T.wall_s(l - 1, x, z)
				if s0 > -60.0:
					continue
				if low < 0:
					low = j * nx + i
				var goal := false
				if l < 3:
					var s1: float = T.wall_s(l, x, z)
					if s1 < 45.0:
						continue
					goal = s1 < 70.0
				else:
					goal = Vector2(x, z).distance_to(T.SUMMIT) < 20.0
				var k := j * nx + i
				h[k] = T.raw_height(x, z)
				ok[k] = 1
				if goal and (l == 3 or absf(x) < 1100.0):
					q.append(k)
			if absf(x) < 1100.0 and i % 5 == 0 and low >= 0:
				starts.append(low)
		var seen := PackedByteArray()
		seen.resize(nx * nz)
		for k: int in q:
			seen[k] = 1
		var goals := q.size()
		var qi := 0
		while qi < q.size():
			var k: int = q[qi]
			qi += 1
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var a := k % nx + d.x
				var b := k / nx + d.y
				if a < 0 or b < 0 or a >= nx or b >= nz:
					continue
				var kk := b * nx + a
				if ok[kk] == 0 or seen[kk] == 1 or absf(h[kk] - h[k]) > tl:
					continue
				seen[kk] = 1
				q.append(kk)
		var good := 0
		for k: int in starts:
			good += seen[k]
		print("  место ", l, " вид ", T.biome(l), ": от нижней стены до цели доходят ", good, " из ", starts.size(), " точек старта (целей ", goals, ")")
	quit()
