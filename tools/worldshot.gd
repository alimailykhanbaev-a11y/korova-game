extends Node
## Снимки мира: -- --worldshot=ПАПКА   (WS=bridge, WI=номер — мосты Царства льда; WS=portal — порталы)
var main: Node3D
var dir := ""
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout
func shot(name: String, cam: Vector3, look: Vector3) -> void:
	var fc := Camera3D.new()
	fc.far = 4000.0
	main.add_child(fc)
	fc.global_position = cam
	fc.look_at(look, Vector3.UP)
	fc.current = true
	await wait(0.8)
	get_viewport().get_texture().get_image().save_png(dir + "/" + name + ".png")
	fc.queue_free()
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	await wait(1.0)
	main.hero.controls_enabled = false
	var T: Node3D = main.terrain
	if OS.get_environment("WS") == "portal":
		var P: Node3D = null
		for ch in main.get_children():
			if ch.get_script() != null and str(ch.get_script().resource_path).ends_with("portals.gd"):
				P = ch
		print("порталы: ", T.portals)
		for i in 2:
			var pp: Vector3 = T.portals[i][0]
			var f: Vector2 = T.portals[i][1]
			main.locations.load_around(pp, 60.0)
			main.hero.global_position = pp + Vector3(f.x, 0.5, f.y) * 6.0
			main.hero.velocity = Vector3.ZERO
			await wait(2.0)
			var sp: Variant = P.spot(i)
			print("портал ", i, " на ", sp, " вид ", P.views[i])
			if sp == null:
				continue
			var g: Vector3 = sp
			var fv := Vector3(f.x, 0, f.y)
			await shot("p%d_front" % i, g + fv * 7.0 + Vector3(0, 2.2, 0), g + Vector3(0, 1.8, 0))
			await shot("p%d_side" % i, g + Vector3(-fv.z, 0, fv.x) * 9.0 + fv * 3.0 + Vector3(0, 3, 0), g + Vector3(0, 1.8, 0))
			await shot("p%d_wide" % i, g + fv * 22.0 + Vector3(0, 9, 0), g + Vector3(0, 2, 0))
		# телепорт: встать в портал 0
		main.hero.controls_enabled = true
		var g0: Vector3 = P.spot(0)
		main.hero.global_position = g0 + Vector3(0, 0.3, 0)
		await wait(0.6)
		print("после входа в 0: ", main.hero.global_position, " ждали ", terrain_p(T, 1))
		await wait(1.5)
		var g1: Vector3 = P.spot(1)
		main.hero.global_position = g1 + Vector3(0, 0.3, 0)
		await wait(2.0)
		print("после входа в 1: ", main.hero.global_position, " ждали ", terrain_p(T, 0))
		main.get_tree().quit()
		return
	if OS.get_environment("WS") == "bridge":
		var cs := []
		for c in T.crevasses:
			if T.is_ice_kingdom(c[6]):
				cs.append(c)
		var idx := OS.get_environment("WI").to_int()
		var c: Array = cs[idx]
		var al: Vector3 = c[1]
		var perp := Vector3(-al.z, 0, al.x)
		var m: Vector3 = c[0] + al * 0.02 * c[2]
		main.locations.load_around(m, 60.0)
		main.hero.global_position = m + Vector3(0, 20, 0)
		main.hero.velocity = Vector3.ZERO
		await wait(1.5)
		print("chasm ", c[0], " len ", c[2], " hw ", c[3])
		var K: Node3D = main.locations.kingdom
		var best: Array = []
		for be in K.bridge_ends:
			if best.is_empty() or ((be[0] + be[1]) * 0.5).distance_to(m) < ((best[0] + best[1]) * 0.5).distance_to(m):
				best = be
		var A: Vector3 = best[0]
		var B: Vector3 = best[1]
		print("bridge ", A, B)
		var dd := (B - A).normalized()
		await shot("c_endA", A - dd * 7.0 + Vector3(0, 4, 0) + Vector3(-dd.z, 0, dd.x) * 5.0, A + dd * 2.0)
		await shot("c_endA2", A + dd * 6.0 + Vector3(0, -2, 0) + Vector3(-dd.z, 0, dd.x) * 9.0, A)
		await shot("c_endB", B + dd * 7.0 + Vector3(0, 4, 0) + Vector3(-dd.z, 0, dd.x) * 5.0, B - dd * 2.0)
		await shot("c_under", (A + B) * 0.5 + Vector3(-dd.z, 0, dd.x) * 10.0 + Vector3(0, -5, 0), (A + B) * 0.5 + Vector3(0, -2, 0))
		main.get_tree().quit()
		return
		var g := func(p: Vector3) -> Vector3: return Vector3(p.x, T.height_at(p.x, p.z), p.z)
		var e1: Vector3 = g.call(m + perp * (c[3] + 4.0))
		await shot("b_side", e1 + perp * 14.0 + Vector3(0, 6, 0), e1 - perp * 6.0)
		await shot("b_end", e1 + al * 12.0 + perp * 6.0 + Vector3(0, 3, 0), e1 - perp * 4.0)
		await shot("b_top", g.call(m) + Vector3(0, 45, 0.1), g.call(m))
		await shot("b_low", g.call(m) + al * 18.0 + Vector3(0, 2, 0), g.call(m) - Vector3(0, 6, 0))
	main.get_tree().quit()

func terrain_p(T: Node3D, j: int) -> Vector3:
	var p: Vector3 = T.portals[j][0]
	var f: Vector2 = T.portals[j][1]
	return p + Vector3(f.x, 0, f.y) * 2.6
