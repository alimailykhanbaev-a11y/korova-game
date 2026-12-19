extends Node
## Зацеп ледорубами на скользком льду Царства льда:
## Godot --path . -- --iceclingtest=.shots/icecling --seed=5 --pos=0,-700 --shot=movie
## Ищет голый лёд (ровный и склон), ставит героя, бросает руки в разные стороны (стоя и на ходу)
## и по кадрам пишет: расстояние героя до точки хвата и длину рук (глаза → ледоруб).
## Итог по каждому броску: макс. длина рук, где закончил, сорвался ли.
var main: Node3D
var dir := ""
var H: CharacterBody3D
var T: Node3D
var rec := false
var log_t := 0.0
var max_arm := 0.0
var max_far := 0.0
var verbose := false
var hold_s := 3.0
var pitch := -0.55
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout
func snap(n: String) -> void:
	main.place_title.visible = false
	await wait(0.05)
	RenderingServer.force_draw()
	get_viewport().get_texture().get_image().save_png(dir + "/" + n + ".png")
func put(p: Vector3) -> void:
	main.locations.load_around(p, 80.0)
	for i in 100:
		if T.ready_at(p.x, p.z):
			break
		await wait(0.1)
	H.grip = H.G_NONE
	H.global_position = p
	H.velocity = Vector3.ZERO

func _physics_process(d: float) -> void:
	if not rec:
		return
	log_t += d
	var to: Vector3 = H.anchor - H.global_position
	var far := Vector2(to.x, to.z).length()
	var arm: float = H.rig.global_position.distance_to(H.anchor)
	if H.grip == H.G_PULL or H.grip == H.G_HANG:
		max_arm = maxf(max_arm, arm)
		max_far = maxf(max_far, far)
	if verbose:
		print("   t=%.2f grip=%d до хвата %.2f руки %.2f v=%.1f пол=%s slick=%.1f" % [log_t, H.grip, far, arm, Vector2(H.velocity.x, H.velocity.z).length(), H.is_on_floor(), H.slick])

## Склон по высотам рельефа (градусы).
func slope_at(x: float, z: float) -> float:
	var e := 2.0
	var gx: float = (T.height_at(x + e, z) - T.height_at(x - e, z)) / (2.0 * e)
	var gz: float = (T.height_at(x, z + e) - T.height_at(x, z - e)) / (2.0 * e)
	return rad_to_deg(atan(Vector2(gx, gz).length()))

func icy(x: float, z: float) -> bool:
	for o in [Vector2.ZERO, Vector2(5, 0), Vector2(-5, 0), Vector2(0, 5), Vector2(0, -5)]:
		if T.ice_k(x + o.x, z + o.y) < 0.6:
			return false
	return true

## Один бросок: yaw — куда смотрит, push — с какой скоростью едет по льду перед броском.
func throw_once(site: Vector3, yaw: float, push: Vector3, name: String, shot := "") -> Dictionary:
	await put(site + Vector3(0, 1.0, 0))
	H.stamina = H.STAMINA_MAX
	await wait(0.8)
	H.cam_yaw = yaw
	H.cam_pitch = pitch
	if push != Vector3.ZERO:
		H.velocity = push
		await wait(0.25)
	H.throw_cd = 0.0
	max_arm = 0.0
	max_far = 0.0
	log_t = 0.0
	rec = true
	H.want_throw = true
	await wait(0.05)
	var cling: bool = H.cling_ice and H.grip != H.G_NONE and H.grip != H.G_MISS
	var dshot := 0.0
	var t := 0.0
	while t < hold_s:
		await wait(0.1)
		t += 0.1
		if shot != "" and dshot == 0.0 and t > 2.0:
			dshot = 1.0
			if shot.ends_with("3p"):
				H.set_first_person(false)
				H.cam_pitch = -0.35
				await wait(0.4)
			await snap(shot)
			if shot.ends_with("3p"):
				H.set_first_person(true)
	rec = false
	var to: Vector3 = H.anchor - H.global_position
	var r := {"name": name, "cling": cling, "grip": H.grip, "end_far": Vector2(to.x, to.z).length(), "max_far": max_far, "max_arm": max_arm, "slick": H.slick}
	print("%s: лёд-хват=%s конец grip=%d до хвата %.2f м (макс %.2f), руки макс %.2f м" % [name, cling, H.grip, r.end_far, max_far, max_arm])
	H.grip = H.G_NONE
	return r

func _ready() -> void:
	await wait(3.0)
	H = main.hero
	T = main.terrain
	H.controls_enabled = true
	H.set_first_person(true)
	DirAccess.make_dir_recursive_absolute(dir)
	verbose = OS.get_environment("ICE_V") != ""
	var only := OS.get_environment("ICE_SITE")
	# голый лёд: самый ровный и склоны (по физике, а не по грубым высотам)
	var flat := Vector3.INF
	var fs := 99.0
	var cands := []
	var kz: Vector2 = T._king_z
	var z := kz.x + 20.0
	while z < kz.y - 20.0:
		var x := -400.0
		while x < 400.0:
			if T.in_kingdom(x, z, 30.0) and T.slide_k(x, z) < 0.05 and icy(x, z):
				var s := slope_at(x, z)
				if s < fs:
					fs = s
					flat = Vector3(x, 0, z)
				if s > 12.0 and s < 30.0:
					cands.append([s, Vector3(x, 0, z)])
			x += 8.0
		z += 8.0
	cands.sort_custom(func(a, b): return a[0] > b[0])
	var steep := Vector3.INF
	var ss := 0.0
	for c in cands.slice(0, 25):
		var q: Vector3 = c[1]
		await put(Vector3(q.x, T.height_at(q.x, q.z) + 3.0, q.z))
		var ny := 0.0
		var ok := true
		for o in [Vector2.ZERO, Vector2(2, 0), Vector2(-2, 0), Vector2(0, 2), Vector2(0, -2)]:
			var hh: Dictionary = H._ray_ground(Vector3(q.x + o.x, 1500.0, q.z + o.y), Vector3(q.x + o.x, -400.0, q.z + o.y))
			if not hh or not hh.collider.has_meta("ground"):
				ok = false
				break
			ny += hh.normal.y / 5.0
		var deg := rad_to_deg(acos(clampf(ny, -1.0, 1.0)))
		if ok and deg > ss and deg < 38.0:
			ss = deg
			steep = q
			if deg > 18.0:
				break
	print("лёд ровный ", flat, " (", snappedf(fs, 0.1), "°), склон ", steep, " (", snappedf(ss, 0.1), "° по физике)")
	var all := []
	for site_name in ["ровный", "склон"]:
		var p: Vector3 = flat if site_name == "ровный" else steep
		if p == Vector3.INF or (only != "" and only != site_name):
			continue
		await put(Vector3(p.x, T.height_at(p.x, p.z) + 3.0, p.z))
		await wait(1.5)
		var hit: Dictionary = H._ray_ground(Vector3(p.x, 1500.0, p.z), Vector3(p.x, -400.0, p.z))
		var site: Vector3 = hit.position if hit else H.global_position
		var n: Vector3 = hit.normal if hit else Vector3.UP
		var dn := Vector2(n.x, n.z).normalized() if Vector2(n.x, n.z).length() > 0.02 else Vector2(1, 0)   # куда вниз
		print("== ", site_name, ": ", site.round(), " нормаль y ", snappedf(n.y, 0.01), " ice_k ", snappedf(T.ice_k(site.x, site.z), 0.01))
		var down_yaw: float = atan2(-dn.x, -dn.y)
		for i in 8:
			var yaw: float = down_yaw + PI + i * PI / 4.0      # 0 — смотрит вверх по склону
			all.append(await throw_once(site, yaw, Vector3.ZERO, "%s стоя %d°" % [site_name, i * 45], ("%s_hang" % site_name) if i == 0 else ""))
		# едет вниз по склону и втыкает вверх / вбок
		for i in [0, 2, 4]:
			var yaw: float = down_yaw + PI + i * PI / 4.0
			all.append(await throw_once(site, yaw, Vector3(dn.x, 0, dn.y) * 6.0, "%s едет вниз 6 м/с, бросок %d°" % [site_name, i * 45]))
		# третье лицо: кадр висения со стороны
		if site_name == "склон":
			all.append(await throw_once(site, down_yaw + PI + PI / 4.0, Vector3.ZERO, "%s 3-е лицо" % site_name, "slope_3p"))
			H.set_first_person(true)
	# долгое висение на склоне: не сползает ли
	if steep != Vector3.INF and (only == "" or only == "склон"):
		var hit2: Dictionary = H._ray_ground(Vector3(steep.x, 1500.0, steep.z), Vector3(steep.x, -400.0, steep.z))
		var n2: Vector3 = hit2.normal
		var dn2 := Vector2(n2.x, n2.z).normalized()
		hold_s = 6.0
		all.append(await throw_once(hit2.position, atan2(-dn2.x, -dn2.y) + PI, Vector3.ZERO, "склон висит 6 с", "slope_hang_3p"))
		print("   силы в конце ", roundi(H.stamina))
	var bad := 0
	for r in all:
		if r.max_arm > 7.5 or (r.grip == H.G_HANG and r.end_far > 1.6):
			bad += 1
	print("ИТОГ: бросков ", all.size(), ", плохих (руки > 7.5 м или висит дальше 1.6 м от хвата) ", bad)
	get_tree().quit()
