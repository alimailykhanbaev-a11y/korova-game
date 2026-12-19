extends SceneTree
## Можно ли дойти до избушки по НАСТОЯЩЕЙ земле (с полками, как в игре) с ледорубами.
## Шагом идём по склону до 42°; круче — лезем ледорубами, на одном запасе сил не выше B метров,
## потом нужна полка (место положе 40°), чтобы отдохнуть.
## Полка для отдыха — ровно (до 40°) в клетке и всех соседних, т.е. не уже ~4 м.
## Godot --headless --path . --script tools/climbpath.gd -- СЕМЯ [B=18] [полуширина по x=700]
func _init() -> void:
	var T = load("res://scripts/terrain.gd").new()
	var args := OS.get_cmdline_user_args()
	var sd := int(args[0]) if args.size() > 0 else 5
	var B := float(args[1]) if args.size() > 1 else 18.0
	var hw := float(args[2]) if args.size() > 2 else 700.0
	T.set_seed(sd)
	var S: Vector2 = T.SUMMIT
	var st: float = T.STEP
	var tm: float = T.TILE_M
	# плитки: от SUMMIT.x-hw до +hw, от z старта до z за избушкой
	var zs: float = T.WALLS[2][0] - 160.0
	var t0x := int(floor((S.x - hw + T.HALF) / tm))
	var t1x := int(floor((S.x + hw + T.HALF) / tm))
	var t0z := int(floor((S.y - 120.0 - T.Z_NORTH) / tm))
	var t1z := int(floor((zs - T.Z_NORTH) / tm))
	var ntx := t1x - t0x + 1
	var ntz := t1z - t0z + 1
	var tn: int = T.TILE
	var nx := ntx * tn
	var nz := ntz * tn
	var ox: float = -T.HALF + t0x * tm
	var oz: float = T.Z_NORTH + t0z * tm
	var h := PackedFloat32Array()
	h.resize(nx * nz)
	for tz in ntz:
		for tx in ntx:
			var t: int = (t0z + tz) * T.NTX + t0x + tx
			var H: PackedFloat32Array = T._gen_tile(t)[0]
			for j in tn:
				for i in tn:
					h[(tz * tn + j) * nx + tx * tn + i] = H[j * (tn + 1) + i]
	var walk := tan(deg_to_rad(42.0)) * st
	var rest := PackedByteArray()
	rest.resize(nx * nz)
	var rl := tan(deg_to_rad(40.0)) * 2.0 * st
	for j in range(1, nz - 1):
		for i in range(1, nx - 1):
			var k := j * nx + i
			var gx := h[k + 1] - h[k - 1]
			var gz := h[k + nx] - h[k - nx]
			rest[k] = 1 if sqrt(gx * gx + gz * gz) <= rl else 0
	# полка для отдыха — не пятачок: ровно и в соседних клетках (ширина ~4–6 м)
	var r2 := rest.duplicate()
	for j in range(1, nz - 1):
		for i in range(1, nx - 1):
			var k := j * nx + i
			if rest[k] == 1 and (rest[k + 1] == 0 or rest[k - 1] == 0 or rest[k + nx] == 0 or rest[k - nx] == 0):
				r2[k] = 0
	rest = r2
	var rc := 0
	for r in rest:
		rc += r
	print("клеток ", nx * nz, " полок ", rc * 100 / (nx * nz), "%  h[середина] ", h[(nz / 2) * nx + nx / 2], " h[старт] ", h[int((zs - oz) / st) * nx + nx / 2])
	var bud := PackedFloat32Array()
	bud.resize(nx * nz)
	bud.fill(-1.0)
	var q := PackedInt32Array()
	var js := int((zs - oz) / st)
	for i in nx:
		var k := js * nx + i
		bud[k] = B
		q.append(k)
	var qi := 0
	var dirs := [1, -1, nx, -nx]
	while qi < q.size():
		var k: int = q[qi]
		qi += 1
		var b: float = bud[k]
		var i := k % nx
		var j := k / nx
		if i == 0 or j == 0 or i == nx - 1 or j == nz - 1:
			continue
		for d in dirs:
			var kk: int = k + d
			var dh: float = h[kk] - h[k]
			var nb := b
			if absf(dh) <= walk:
				pass
			elif dh > 0.0:
				nb = b - dh
				if nb < 0.0:
					continue
			elif dh < -6.0:
				continue      # прыгать вниз больше 6 м не будем
			if rest[kk] == 1:
				nb = B
			if nb > bud[kk] + 0.01:
				bud[kk] = nb
				q.append(kk)
	# итоги: ближайшая достигнутая точка к избушке по сторонам
	var names := ["E", "SE", "S", "SW", "W", "NW", "N", "NE"]
	var best := []
	best.resize(8)
	best.fill(99999.0)
	var hs: float = T.raw_height(S.x, S.y)
	for k in bud.size():
		if bud[k] < 0.0:
			continue
		var v := Vector2(ox + (k % nx) * st, oz + (k / nx) * st) - S
		var sec := int(posmod(round(v.angle() / (PI / 4.0)), 8))
		best[sec] = minf(best[sec], v.length())
	var s := "seed %d B=%d: " % [sd, int(B)]
	for i in 8:
		s += "%s %d " % [names[i], int(best[i])]
	var ci := int((S.x - ox) / st)
	var cj := int((S.y + 20.0 - oz) / st)
	# сколько земли в 150–900 м от избушки недосягаемо (за высокими стенками)
	var tot := 0
	var bad := 0
	for k in bud.size():
		var p := Vector2(ox + (k % nx) * st, oz + (k / nx) * st)
		var dd := p.distance_to(S)
		if dd > 150.0 and dd < 900.0 and p.y < S.y + 900.0:
			tot += 1
			if bud[k] < 0.0:
				bad += 1
	print(s, " | до избушки (20 м): ", bud[cj * nx + ci] >= 0.0, " | недосягаемо в 150–900 м: %.1f%%" % (bad * 100.0 / maxf(tot, 1)))
	# где застряли: самые высокие сплошные стенки на границе достигнутого (ближе всего к избушке)
	if OS.get_environment("WALLS") != "":
		var out := []
		for k in bud.size():
			if bud[k] < 0.0:
				continue
			var i := k % nx
			var j := k / nx
			if i == 0 or j == 0 or i == nx - 1 or j == nz - 1:
				continue
			for d in dirs:
				if bud[k + d] < 0.0 and h[k + d] > h[k] + walk:
					var p := Vector2(ox + i * st, oz + j * st)
					out.append([p.distance_to(S), p, h[k] - hs])
					break
		out.sort_custom(func(a, b): return a[0] < b[0])
		for r in out.slice(0, 12):
			print("  край %d м от избушки, точка %s, %d м ниже избушки" % [int(r[0]), r[1], int(-r[2])])
	quit()
