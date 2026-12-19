extends Node
## Снимки мира: -- --worldshot=ПАПКА   (WS=bridge, WI=номер — мосты Царства льда; WS=portal — порталы)
var main: Node3D
var dir := ""
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout
var shot_n := 0
func heal_hero() -> void:
	var h: CharacterBody3D = main.hero
	if h.downed or h.dead or h.hp < h.HP_MAX:
		if h.downed:
			h.get_up(h.HP_MAX)
		h.hp = h.HP_MAX

func shot(name: String, cam: Vector3, look: Vector3, pre := 0.8) -> void:
	heal_hero()
	var fc := Camera3D.new()
	fc.far = 4000.0
	main.add_child(fc)
	fc.global_position = cam
	fc.look_at(look, Vector3.UP)
	fc.current = true
	await wait(pre)
	shot_n += 1
	var im := get_viewport().get_texture().get_image()
	if im.get_width() > 960:
		im.resize(960, int(im.get_height() * 960.0 / im.get_width()), Image.INTERPOLATE_BILINEAR)
	im.save_png(dir + "/%02d_%s.png" % [shot_n + OS.get_environment("WN").to_int(), name])
	fc.queue_free()
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	await wait(1.0)
	main.hero.controls_enabled = false
	var T: Node3D = main.terrain
	if OS.get_environment("WS") == "summit":     # Вершина: горная местность (19.12.2026)
		await summit_shots(T)
		main.get_tree().quit()
		return
	if OS.get_environment("WS") == "ruin":       # брошенные лагеря (19.12.2026): WK=hut/igloo/perch — только этот вид, WI — какой по счёту
		await ruin_shots(T)
		main.get_tree().quit()
		return
	if OS.get_environment("WS") == "entrance":
		await entrance_shots(T)
		main.get_tree().quit()
		return
	if OS.get_environment("WS") == "cave":
		await cave_shots(T)
		main.get_tree().quit()
		return
	if OS.get_environment("WS") == "walk":
		await walk_test(T)
		main.get_tree().quit()
		return
	if OS.get_environment("WS") == "arrive":     # выход прямо на пад портала 1 (13.12.2026)
		var P: Node3D = null
		for ch in main.get_children():
			if ch.get_script() != null and str(ch.get_script().resource_path).ends_with("portals.gd"):
				P = ch
		var p0: Vector3 = T.portals[0][0]
		main.locations.load_around(p0, 60.0)
		main.hero.global_position = p0 + Vector3(0, 3, 0)
		await wait(2.5)
		main.hero.controls_enabled = true
		var g0: Vector3 = P.spot(0)
		main.hero.global_position = g0 + Vector3(0, 1.2, 0)
		for k in 30:
			await wait(0.1)
			if k > 12:
				print("ARRIVE t ", k, " ", main.hero.global_position, " v1 ", (P.views[1] as Node3D).global_position if P.views[1] != null else null, " люди ", main.people().map(func(o: Node3D) -> Vector3: return o.global_position))
		var g1: Vector3 = P.spot(1)
		var h: Vector3 = main.hero.global_position
		print("ARRIVE герой ", h, " пад1 ", g1, " по горизонтали ", Vector2(h.x - g1.x, h.z - g1.z).length(), " stay ", P.stay)
		var f: Vector2 = T.portals[1][1]
		var fv := Vector3(f.x, 0, f.y)
		await shot("arrive_on_pad", g1 + fv * 7.0 + Vector3(-fv.z, 0, fv.x) * 3.0 + Vector3(0, 3.0, 0), h)
		await wait(3.0)
		h = main.hero.global_position
		print("ARRIVE через 3 с стоим: ", Vector2(h.x - g1.x, h.z - g1.z).length(), " заряд ", P.charge)
		main.hero.global_position = g1 + fv * 5.0 + Vector3(0, 1.0, 0)
		await wait(1.0)
		print("ARRIVE сошёл, stay ", P.stay)
		main.hero.global_position = g1 + Vector3(0, 1.2, 0)
		await wait(3.0)
		h = main.hero.global_position
		print("ARRIVE обратно: от центра пада 0 ", Vector2(h.x - g0.x, h.z - g0.z).length(), " ", h)
		var f0: Vector2 = T.portals[0][1]
		var fv0 := Vector3(f0.x, 0, f0.y)
		await shot("arrive_back_pad0", g0 + fv0 * 9.0 + Vector3(-fv0.z, 0, fv0.x) * 3.0 + Vector3(0, 3.5, 0), h)
		await wait(3.0)
		print("ARRIVE через 3 с на паде 0: заряд ", P.charge, " ", main.hero.global_position)
		main.get_tree().quit()
		return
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
			if i == 1:
				var cl: Vector2 = T.cave_list[1][1]
				var cp: Vector3 = T.cave_list[1][0]
				var gs := []
				for aa: float in [-8.0, 0.0, 6.0, 10.0, 14.0, 21.0, 27.0]:
					var qp: Vector3 = T.cave_point(aa, 0.0, 1)
					gs.append([aa, snappedf(T.height_at(qp.x, qp.z), 0.1), snappedf(T.cave_floor(aa, 1), 0.1)])
				print("пещера2 [a, земля, пол]: ", gs)
				await shot("cave2_top", cp + Vector3(0, 70.0, 0.1), cp + Vector3(cl.x * 12.0, 0, cl.y * 12.0))
				await shot("cave2_outside", cp + Vector3(cl.x * -26.0 + cl.y * 10.0, 7.0, cl.y * -26.0 - cl.x * 10.0), cp + Vector3(0, 0.0, 0))
				await shot("cave2_mouth_close", cp + Vector3(cl.x * -7.0, 2.4, cl.y * -7.0), cp + Vector3(cl.x * 4.0, -0.5, cl.y * 4.0))
				await shot("cave2_entrance", cp + Vector3(cl.x * -9.0, 1.8, cl.y * -9.0), cp + Vector3(cl.x * 10.0, 2.0, cl.y * 10.0))
				await shot("cave2_inside", g + fv * 12.0 + Vector3(0, 2.0, 0), g + Vector3(0, 2.0, 0))
			var sd := Vector3(-fv.z, 0, fv.x)
			await shot("p%d_front" % i, g + fv * (9.0 + 4.0 * i) + Vector3(0, 2.6, 0), g + Vector3(0, 1.2, 0))
			await shot("p%d_pad" % i, g + fv * 6.0 + Vector3(0, 3.0, 0), g + Vector3(0, 1.0, 0))
			P.flare[i] = 1.0
			await shot("p%d_active" % i, g + fv * 6.0 + Vector3(0, 3.0, 0), g + Vector3(0, 1.5, 0), 0.05)
			P.flare[i] = 0.0
			await wait(0.3)
			var psz: float = P.PAD_SCALE[i]
			if i == 0:
				await shot("p0_base_close", g + sd * (3.2 * psz + 3.0) + fv * 1.5 + Vector3(0, 0.7, 0), g + sd * 2.6 * psz + Vector3(0, 0.3, 0))
			else:
				await shot("p1_base_close", g + fv * 6.5 + sd * 2.0 + Vector3(0, 0.7, 0), g + fv * 2.4 + Vector3(0, 0.3, 0))
			await shot("p%d_side" % i, g + sd * 9.0 + fv * 4.0 + Vector3(0, 3, 0), g + Vector3(0, 1.8, 0))
			await shot("p%d_wide" % i, g + fv * (8.5 if i == 0 else 14.0) + sd * 3.0 + Vector3(0, 4.5, 0), g + Vector3(0, 2, 0))
			if i == 1:
				await shot("p1_silhouette", g + sd * 11.5 + fv * 8.0 + Vector3(0, 2.5, 0), g + fv * -4.0 + Vector3(0, 2.0, 0))
		# телепорт: встать в портал 0
		main.hero.controls_enabled = true
		var g0: Vector3 = P.spot(0)
		main.hero.global_position = g0 + Vector3(0, 1.2, 0)
		await wait(0.5)
		print("заряд через 0.5 с: ", P.charge)
		main.hero.global_position = g0 + Vector3(7, 1.2, 0)    # сошёл — должно погаснуть без телепорта
		await wait(1.5)
		print("сошёл, заряд: ", P.charge, " герой ", main.hero.global_position)
		main.hero.global_position = g0 + Vector3(0, 1.2, 0)
		await wait(2.2)
		print("после входа в 0: ", main.hero.global_position, " ждали ", terrain_p(T, 1))
		await wait(1.5)
		var g1: Vector3 = P.spot(1)
		main.hero.global_position = g1 + Vector3(0, 1.2, 0)
		await wait(3.5)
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
	return p + Vector3(f.x, 0, f.y) * 5.8

## Пеший проход во вторую пещеру: снаружи по спуску до пада портала 1 и обратно. Логирует падения и «выбросы» наверх.
func walk_test(T: Node3D) -> void:
	var cp: Vector3 = T.cave_list[1][0]
	var ci: Vector2 = T.cave_list[1][1]
	var h: CharacterBody3D = main.hero
	main.locations.load_around(cp, 60.0)
	h.global_position = cp + Vector3(ci.x * -14.0, 6.0, ci.y * -14.0)
	await wait(3.0)
	var st: Vector3 = T.cave_point(-12.0, 0.0, 1)
	st.y = T.height_at(st.x, st.z) + 0.4
	h.global_position = st
	h.velocity = Vector3.ZERO
	h.controls_enabled = true
	for o: CharacterBody3D in main.people():
		if o != h:
			o.process_mode = Node.PROCESS_MODE_DISABLED       # боты-напарники не мешают тесту
			o.global_position = Vector3(0, 5000, 0)
	await wait(0.6)
	var pad: Vector3 = T.portals[1][0]
	heal_hero()
	var hp0: float = h.hp
	var hp_min: float = h.hp
	var fell_log := []
	h.fell.connect(func(ht: float, dmg: float) -> void: fell_log.append([snappedf(ht, 0.1), snappedf(dmg, 0.1)]))
	var falls := 0
	var ejects := 0
	var stuck := 0
	var last_p := Vector3.INF
	for leg in 2:
		var yaw := atan2(-ci.x, -ci.y) if leg == 0 else atan2(ci.x, ci.y)
		h.auto_yaw = yaw
		h.model.rotation.y = yaw
		h.cam_yaw = yaw
		h.auto_stop_at = 1.0e9
		h.auto_walk = true
		var t := 0.0
		var n := 0
		while t < 60.0:
			await get_tree().create_timer(0.1, true, true).timeout
			t += 0.1
			n += 1
			var p := h.global_position
			var q: Vector2 = T.cave_local(p.x, p.z, 1)
			var fl: float = T.cave_floor(maxf(q.x, 0.0), 1) if q.x >= 0.0 else T.height_at(p.x, p.z)
			var g: float = T.height_at(p.x, p.z)
			var bad := ""
			if p.y < fl - 1.5:
				falls += 1
				bad = " ПРОВАЛ"
			elif q.x > 12.0 and p.y > fl + 4.0 and p.y > g - 0.5:
				ejects += 1
				bad = " ВЫБРОС"
			hp_min = minf(hp_min, h.hp)
			if n % 10 == 0 or bad != "":
				print("walk%d t=%.1f a=%.1f s=%.1f y=%.2f пол=%.2f земля=%.2f floor=%s хп=%.1f%s" % [leg, t, q.x, q.y, p.y, fl, g, h.is_on_floor(), h.hp, bad])
			if n % 30 == 0:
				if p.distance_to(last_p) < 0.3 and not (leg == 0 and Vector2(p.x - pad.x, p.z - pad.z).length() < 7.5):
					stuck += 1
					print("ЗАСТРЯЛ a=%.1f y=%.2f" % [q.x, p.y])
					var sp2 := h.get_world_3d().direct_space_state
					var fw := Vector3(ci.x, 0, ci.y) * (1.0 if leg == 0 else -1.0)
					for hh: float in [0.3, 1.0, 1.7]:
						var hit := sp2.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3(0, hh, 0), p + Vector3(0, hh, 0) + fw * 3.0))
						print("  луч h=", hh, " -> ", hit.get("position", "-"), " ", hit.get("collider", "-"))
				last_p = p
			if leg == 0 and Vector2(p.x - pad.x, p.z - pad.z).length() < 7.0 and q.x > 20.0:
				break
			if leg == 1 and q.x < -6.0:
				break
			if n % 10 == 0 and leg == 0:
				pass
		h.auto_walk = false
		await wait(0.4)
		print("WALK leg ", leg, " конец: a=", snappedf(T.cave_local(h.global_position.x, h.global_position.z, 1).x, 0.1), " y=", snappedf(h.global_position.y, 0.1))
	print("WALK итог: провалов ", falls, ", выбросов ", ejects, ", застреваний ", stuck, ", ХП было ", snappedf(hp0, 0.1), " стало ", snappedf(h.hp, 0.1), " минимум ", snappedf(hp_min, 0.1), ", ударов о землю: ", fell_log)

## Снимки второй пещеры: вход снаружи, по пути спуска, зал, стены со льдом.
func cave_shots(T: Node3D) -> void:
	var cp: Vector3 = T.cave_list[1][0]
	var ci: Vector2 = T.cave_list[1][1]
	var h: CharacterBody3D = main.hero
	main.locations.load_around(cp, 60.0)
	h.global_position = cp + Vector3(ci.x * -14.0, 6.0, ci.y * -14.0)
	await wait(3.0)
	h.global_position = T.cave_point(30.0, 0.0, 1) + Vector3(0, T.cave_floor(30.0, 1) + 0.5, 0)
	await wait(2.0)
	var dirv := Vector3(ci.x, 0, ci.y)
	var side := Vector3(-ci.y, 0, ci.x)
	var pt := func(a: float, sd: float, up: float) -> Vector3:
		var q: Vector3 = T.cave_point(a, sd, 1)
		q.y = T.cave_floor(maxf(a, 0.0), 1) + up if a >= 0.0 else T.height_at(q.x, q.z) + up
		return q
	await shot("outside_far", pt.call(-30.0, 12.0, 9.0), pt.call(0.0, 0.0, 0.0))
	await shot("outside_mid", pt.call(-14.0, 5.0, 3.5), pt.call(4.0, 0.0, 0.5))
	await shot("outside_close", pt.call(-6.0, 2.0, 1.8), pt.call(8.0, 0.0, 0.0))
	await shot("descent_1_mouth", pt.call(2.0, 0.0, 1.7), pt.call(14.0, 0.0, 0.5))
	await shot("descent_2_tunnel", pt.call(11.0, 0.0, 1.7), pt.call(24.0, 0.0, 0.5))
	await shot("descent_3_to_hall", pt.call(18.0, 0.0, 1.7), pt.call(30.0, 0.0, 1.0))
	await shot("hall_wide", pt.call(21.0, 0.0, 3.0), pt.call(34.0, 0.0, 2.5))
	await shot("hall_from_back", pt.call(37.0, 6.0, 2.5), pt.call(24.0, -3.0, 2.5))
	await shot("hall_side_ice", pt.call(28.0, -7.0, 2.0), pt.call(28.0, 11.0, 4.0))
	await shot("ice_wall_close", pt.call(26.0, 5.0, 2.2), pt.call(26.0, 11.5, 3.5))
	await shot("ice_ceiling", pt.call(24.0, 0.0, 1.8), pt.call(30.0, 3.0, 9.0))

## Вход во вторую пещеру со всех сторон (WN — смещение номера кадра, чтобы класть несколько зёрен в одну папку).
func entrance_shots(T: Node3D) -> void:
	var cp: Vector3 = T.cave_list[1][0]
	var h: CharacterBody3D = main.hero
	main.locations.load_around(cp, 60.0)
	h.global_position = cp + Vector3(0, 3.0, 0)
	await wait(3.5)
	var pt := func(a: float, sd: float, up: float) -> Vector3:
		var q: Vector3 = T.cave_point(a, sd, 1)
		q.y = T.height_at(q.x, q.z) + up
		return q
	for sd2: float in [-6.0, -3.0, 0.0, 3.0, 6.0]:
		var row := []
		for aa: float in [-10.0, -6.0, -3.0, -1.0, 0.0, 1.0]:
			var qq: Vector3 = T.cave_point(aa, sd2, 1)
			row.append(snappedf(T.height_at(qq.x, qq.z) - cp.y, 0.01))
		print("профиль s=", sd2, " a=[-10,-6,-3,-1,0,1]: ", row)
	var g12: Vector3 = pt.call(12.0, 0.0, 0.0)
	print("склон у входа: подъём за 12 м = ", snappedf(g12.y - cp.y, 0.1), " м, зерно ", T.world_seed)
	await shot("front_mid", pt.call(-16.0, 4.0, 3.5), pt.call(2.0, 0.0, 1.5))
	await shot("front_close", pt.call(-7.0, 1.5, 1.8), pt.call(4.0, 0.0, 1.5))
	await shot("side_left", pt.call(3.0, -15.0, 3.5), pt.call(2.0, 0.0, 1.5))
	await shot("side_right", pt.call(3.0, 15.0, 3.5), pt.call(2.0, 0.0, 1.5))
	await shot("top", cp + Vector3(0, 60.0, 0.1), pt.call(8.0, 0.0, 0.0))
	var inside: Vector3 = T.cave_point(7.0, 0.0, 1)
	inside.y = T.cave_floor(7.0, 1) + 1.8
	await shot("inside_out", inside, pt.call(-10.0, 0.0, 1.0))

## WS=summit: кадры горной местности. WP="x,z,высота над землёй,x2,z2,высота;..." — пары «камера → цель»; без WP — стандартный набор.
## WH — час, WW — погода (0 ясно, 1 снег, 2 метель, 3 туман), WN — сдвиг номера кадра.
func summit_shots(T: Node3D) -> void:
	var sm: Vector2 = T.SUMMIT
	main.atmo.auto_weather = false
	if OS.get_environment("WH") != "":
		main.atmo.hour = OS.get_environment("WH").to_float()
		main.atmo.time_running = false
	if OS.get_environment("WW") != "":
		main.atmo.set_weather(OS.get_environment("WW").to_int(), true)
	main._jump(Vector2(sm.x, sm.y + 700.0))
	await wait(1.0)
	var list := []
	if OS.get_environment("WP") != "":
		for part in OS.get_environment("WP").split(";"):
			var f := part.split(",")
			var o := Vector3(sm.x, 0.0, sm.y) if OS.get_environment("WPR") != "" else Vector3.ZERO      # WPR=1 — x,z считаются от избушки
			list.append([o + Vector3(f[0].to_float(), f[2].to_float(), f[1].to_float()), o + Vector3(f[3].to_float(), f[5].to_float(), f[4].to_float()), "c%d" % list.size()])
	else:
		list = [
			[Vector3(sm.x, 0, -900), Vector3(sm.x, 60, -1500), "approach"],
			[Vector3(sm.x - 150, 0, -1150), Vector3(sm.x, 40, -1500), "foot"],
			[Vector3(sm.x + 60, 0, -1300), Vector3(sm.x, 40, -1700), "mid"],
			[Vector3(sm.x + 120, 0, -1520), Vector3(sm.x, 30, -1800), "ridge"],
			[Vector3(sm.x + 30, 0, -1750), Vector3(sm.x, 30, -2000), "upper"],
			[Vector3(sm.x - 18, 4, sm.y + 35), Vector3(sm.x, 3, sm.y), "cabin"],
			[Vector3(sm.x - 48, 14, sm.y + 70), Vector3(sm.x, 3, sm.y), "cabin_far"],
			[Vector3(sm.x + 40, 5, sm.y + 30), Vector3(sm.x - 30, 12, sm.y + 100), "rim"],
			[Vector3(sm.x + 20, 5, sm.y + 60), Vector3(sm.x, -240, sm.y + 520), "down"],
			[Vector3(sm.x - 30, 6, sm.y - 50), Vector3(sm.x + 300, -120, sm.y - 700), "back"],
		]
	if OS.get_environment("WT") != "":     # вид сверху на горную местность
		for q in [[sm.x, -1300.0, 2300.0], [sm.x + 400.0, -1900.0, 3100.0], [sm.x - 400.0, -2600.0, 2900.0]]:
			main._jump(Vector2(q[0], q[1]))
			main.hero.controls_enabled = false
			await wait(4.0)
			await shot("top%d" % int(-q[1]), Vector3(q[0], q[2], q[1] + 380.0), Vector3(q[0], 1800.0, q[1]), 1.0)
		return
	if OS.get_environment("WSP") != "":      # шпиль: ищем самый заметный на пути (x 300 м от вершины, z -1250..-1750) и снимаем с трёх сторон
		var best := Vector3(0, -1.0, 0)
		var xc: float = sm.x
		var zc: float = OS.get_environment("WSP").to_float()
		for jj in 60:
			for ii in 60:
				var px := xc - 180.0 + ii * 6.0
				var pz := zc - 180.0 + jj * 6.0
				var d: float = T.n_spire.get_noise_2d(px, pz) * 0.5 + 0.5
				var idv: float = T.n_spire_id.get_noise_2d(px, pz) * 0.5 + 0.5
				if idv > 0.46 and d < 0.09 and idv > best.y:
					best = Vector3(px, idv, pz)
		print("шпиль: ", best)
		list = [
			[Vector3(best.x, 0, best.z + 70), Vector3(best.x, 6, best.z), "sp_s"],
			[Vector3(best.x + 60, 0, best.z - 10), Vector3(best.x, 8, best.z), "sp_e"],
			[Vector3(best.x - 25, 0, best.z + 25), Vector3(best.x, 14, best.z), "sp_close"],
		]
	if OS.get_environment("WR") != "":      # камни Вершины вблизи: берём по одному из каждой модели на плитке WR (z)
		var zr: float = OS.get_environment("WR").to_float()
		main._jump(Vector2(sm.x, zr))
		main.hero.controls_enabled = false
		for k in 60:
			if T.ready_at(sm.x, zr) and main.locations.near_ready(Vector3(sm.x, 0, zr), 260.0):
				break
			await wait(0.2)
		await wait(2.5)
		var plan: Array = T.plan_tile(3, T.tile_at(sm.x, zr), true)
		var n := 0
		for q in plan:
			var xs: Array = q[1]
			print("камни ", (q[0] as String).get_file(), " ", xs.size())
			if xs.is_empty() or n >= 7:
				continue
			n += 1
			var o: Vector3 = xs[0].origin
			var sc: float = xs[0].basis.x.length()
			var dir := Vector3(0.6, 0, 0.8)
			var hc: float = T.height_at(o.x + dir.x * 14.0 * sc, o.z + dir.z * 14.0 * sc)
			main.hero.global_position = o + Vector3(0, 2, 0)
			print("камень ", n, " y=", o.y, " земля у камеры ", hc, " масштаб ", sc)
			await shot("r%d_%s" % [n, (q[0] as String).get_file().get_basename().substr(0, 18)], Vector3(o.x + dir.x * 11.0 * sc, maxf(hc, o.y) + 4.0, o.z + dir.z * 11.0 * sc), o + Vector3(0, 2.0 * sc, 0), 0.8)
		return
	var last := Vector2.INF
	for c in list:
		var cp: Vector3 = c[0]
		var tp: Vector3 = c[1]
		if Vector2(cp.x, cp.z).distance_to(last) > 150.0:
			main._jump(Vector2(cp.x, cp.z))
			main.hero.controls_enabled = false
			for k in 60:
				if T.ready_at(cp.x, cp.z) and main.locations.near_ready(Vector3(cp.x, 0, cp.z), 260.0):
					break
				await wait(0.2)
			await wait(2.5)
			last = Vector2(cp.x, cp.z)
		var hc: float = T.height_at(cp.x, cp.z)
		var ht: float = T.height_at(tp.x, tp.z)
		var cam := Vector3(cp.x, hc + (cp.y if cp.y != 0.0 else 3.0), cp.z)
		var tg := Vector3(tp.x, ht + tp.y, tp.z)
		main.hero.global_position = Vector3(cp.x, hc + 0.5, cp.z)
		main.hero.velocity = Vector3.ZERO
		await shot(str(c[2]), cam, tg, 1.2)

## WS=ruin: брошенные лагеря — по одному каждого вида: спереди, сбоку, издалека, внутрь.
func ruin_shots(T: Node3D) -> void:
	var want := OS.get_environment("WK")
	var nth := OS.get_environment("WI").to_int()
	for kind: String in ["hut", "igloo", "perch"]:
		if want != "" and want != kind:
			continue
		var list: Array = T.ruins.filter(func(u: Dictionary) -> bool: return u.kind == kind)
		if list.is_empty():
			print("лагерей ", kind, " нет")
			continue
		var u: Dictionary = list[mini(nth, list.size() - 1)]
		var p: Vector3 = u.p
		var bs := Basis(Vector3.UP, u.yaw)
		main._jump(Vector2(p.x, p.z) + Vector2((bs * Vector3(0, 0, 14)).x, (bs * Vector3(0, 0, 14)).z))
		main.hero.controls_enabled = false
		await wait(6.0)
		var at := func(q: Vector3) -> Vector3: return p + bs * q
		await shot(kind + "_front", at.call(Vector3(1.5, 1.8, 8.5)), at.call(Vector3(0, 1.0, 0)), 1.0)
		await shot(kind + "_side", at.call(Vector3(7.5, 2.4, 3.0)), at.call(Vector3(0, 1.0, 0)), 0.6)
		await shot(kind + "_far", at.call(Vector3(-14.0, 7.0, 26.0)), at.call(Vector3(0, 1.0, 0)), 0.6)
		await shot(kind + "_in", at.call(Vector3(0.2, 1.5, 3.4)), at.call(Vector3(0, 0.3, -1.0)), 0.6)
		print("лагерь ", kind, " в ", Vector2i(int(p.x), int(p.z)), " сумок рядом: ", main.loot.packs.filter(func(pk: Array) -> bool: return pk[0].distance_to(p) < 4.0).size())
