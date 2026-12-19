extends SceneTree
## Карта высот и крутизны горной местности (текст): Godot --path . --script tools/cragprobe.gd -- 5
func _init() -> void:
	var T = load("res://scripts/terrain.gd").new()
	var sd := 5
	for a in OS.get_cmdline_user_args():
		sd = a.to_int()
	T.set_seed(sd)
	T.crag_gain = float(OS.get_environment("GAIN")) if OS.get_environment("GAIN") != "" else 1.0
	print("SUMMIT ", T.SUMMIT, " WALL2 z=", T.WALLS[2][0])
	var d_min := 9.0
	var d_max := -9.0
	var st := {"steep45": 0, "steep60": 0, "n": 0, "flat": 0}
	for j in range(0, 220):
		for i in range(0, 200):
			var x := -1900.0 + i * 19.0
			var z := -1000.0 - j * 10.0
			if T.crag_mask(x, z) < 0.99:
				continue
			var n: Vector3 = T.raw_normal(x, z)
			st.n += 1
			if n.y < 0.707: st.steep45 += 1
			if n.y < 0.5: st.steep60 += 1
			if n.y > 0.9: st.flat += 1
			var dd: float = T.n_spire.get_noise_2d(x, z)
			d_min = minf(d_min, dd)
			d_max = maxf(d_max, dd)
	print("stats ", st, " spire d ", d_min, " ", d_max)
	# профиль по линии x = 0 (стена -> вершина)
	var line := ""
	for k in range(0, 60):
		var z := -950.0 - k * 18.0
		line += "%d " % int(T.raw_height(0.0, z))
	print("x=0 z -950..-2030: ", line)
	# ascii-карта: крутизна
	var rows := []
	for j in range(0, 44):
		var row := ""
		for i in range(0, 100):
			var x := -1000.0 + i * 20.0
			var z := -1000.0 - j * 24.0
			var n: Vector3 = T.raw_normal(x, z)
			row += "#" if n.y < 0.5 else ("+" if n.y < 0.74 else ("." if n.y < 0.9 else " "))
		rows.append(row)
	for r in rows:
		print(r)
	quit()
