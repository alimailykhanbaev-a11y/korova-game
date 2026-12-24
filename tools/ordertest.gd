extends Node
## Случайный порядок локаций: -- --seed=1000001 --ordertest=ПАПКА   (OT=old — сверить старую гору точка в точку)
## Печатает, что стоит на каждом месте, проверяет ошибки раскладки и снимает вход, середину и вершину.
var main: Node3D
var dir := ""
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout

func shot(nm: String, cam: Vector3, look: Vector3) -> void:
	var fc := Camera3D.new()
	fc.far = 6000.0
	main.add_child(fc)
	fc.global_position = cam
	fc.look_at(look, Vector3.UP)
	fc.current = true
	for l in main.find_children("*", "CanvasLayer", true, false):
		l.visible = false
	await wait(0.7)
	fc.current = true
	await RenderingServer.frame_post_draw
	var im := get_viewport().get_texture().get_image()
	im.resize(960, int(im.get_height() * 960.0 / im.get_width()), Image.INTERPOLATE_BILINEAR)
	im.save_jpg(dir + "/" + nm + ".jpg", 0.85)
	fc.queue_free()

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	await wait(1.0)
	var T: Node3D = main.terrain
	var H: CharacterBody3D = main.hero
	if OS.get_environment("OT") == "net":       # хост и друг печатают слепок горы — строки должны совпасть
		var hs := []
		for i in 400:
			hs.append(snappedf(T.raw_height(-1500.0 + (i % 20) * 150.0, -2000.0 + int(i / 20.0) * 190.0), 0.01))
		var fu := []
		var lo := []
		for l in T.loc_count():
			fu.append(main.fuel.plan(l))
			lo.append(main.loot.plan_packs(l))
		print("СЛЕПОК зерно ", T.world_seed, " порядок ", T.order, " гора ", hash(hs), " ветки ", hash(fu), " рюкзаки ", hash(lo), " логово ", main.place_den(16))
		print("СЕТЬ: хост ", Net.is_host, " вижу друзей ", main.netgame.puppets.size())
		await wait(6.0)
		print("ПРОВЕРКА ПОРЯДКА ЗАКОНЧЕНА")
		get_tree().quit()
		return
	if OS.get_environment("OT") == "old":
		var o: Node3D = load("res://tools/_old_terrain.gd").new()
		o.set_seed(T.world_seed)
		o._plan_kingdom()
		var worst := 0.0
		for i in 40000:
			var p := Vector2(randf_range(-2000, 2000), randf_range(-3200, 2000))
			worst = maxf(worst, absf(o.raw_height(p.x, p.y) - T.raw_height(p.x, p.y)))
		print("СВЕРКА СТАРОЙ ГОРЫ: наибольшая разница ", worst, " м")
		o.free()
		get_tree().quit()
		return
	H.controls_enabled = false
	main.survival.no_cold = true
	main.atmo.auto_weather = false
	main.atmo.set_weather(0, true)
	main.atmo.hour = 12.0
	main.atmo.time_running = false
	var tag := "".join(T.order.map(func(b: int) -> String: return str(b)))
	print("ПОРЯДОК ", tag, " зерно ", T.world_seed)
	if OS.get_environment("OT").begins_with("shot"):      # shot1 — места 1 и 2, shot2 — место 3 и вершина
		await shots(T, tag)
		return
	var o2: Node3D = load("res://scripts/terrain.gd").new()
	var ex := {}
	var cnt := {}
	for i in 6000:
		o2._set_order(1000001 + i)
		var kk: String = "".join(o2.order.map(func(b: int) -> String: return str(b)))
		cnt[kk] = cnt.get(kk, 0) + 1
		if not ex.has(kk):
			ex[kk] = 1000001 + i
	o2.free()
	print("ПОРЯДКИ: пример зерна ", ex, " сколько раз из 6000 ", cnt)
	for k in T.WALLS.size():
		var hs := []
		var sl := []
		for t in T.tunnels:
			if t[5] == k:
				hs.append(int(t[1].y))
				sl.append(snappedf(t[3], 0.01))
		print("СТЕНА ", k, ": высота проходов ", hs, " уклоны ", sl)
	for l in range(1, T.loc_count()):
		var nm: String = main.LEVEL_NAMES[T.biome(l)]
		var fp: Array = main.fuel.plan(l)
		var bad := 0
		for p: Vector2 in fp:
			if T.location_at(p.x, p.y) != l or T.in_lake(p.x, p.y) or T.ice_k(p.x, p.y) > 0.5:
				bad += 1
		var steep := 0
		var n := 0
		var lo := INF
		var hi := -INF
		for i in 3000:
			var q := Vector2(randf_range(-1100, 1100), randf_range(T.play_rect(l).position.y, T.play_rect(l).end.y))
			if T.location_at(q.x, q.y) != l or T.in_wall(q.x, q.y, 20.0):
				continue
			n += 1
			var h: float = T.raw_height(q.x, q.y)
			lo = minf(lo, h)
			hi = maxf(hi, h)
			steep += 1 if T.raw_normal(q.x, q.y).y < 0.743 else 0
		print("МЕСТО ", l, " ", nm, ": высоты ", int(lo), "–", int(hi), ", круче 42°: ", steep * 100 / maxi(1, n), "%, веток по склонам ", fp.size(), " плохих ", bad,
			", рюкзаков ", main.loot.plan_packs(l).size(), ", лагерей ", T.ruins.filter(func(u: Dictionary) -> bool: return u.loc == l).size(),
			", трещин ", T.crevasses.filter(func(c: Array) -> bool: return c[6] == l).size())
	for d in [30, 50, 70, 90, 120, 150, 180]:
		var row := []
		for a in 8:
			var q: Vector2 = T.SUMMIT + Vector2.from_angle(a * TAU / 8.0) * d
			row.append(int(T.raw_height(q.x, q.y) - T.SUMMIT_H + T.alt0))
		print("ВЕРШИНА ", d, " м от избушки (В, ЮВ, Ю, ЮЗ, З, СЗ, С, СВ): ", row)
	print("ОЗЁР ", T.lakes.size(), " вмёрзших ", T.relics.size(), " горок ", T.slides.size(), " источников ", T.springs.size())
	print("СУЩЕСТВ: олени ", main.chunks.total("deer"), " козлы ", main.chunks.total("goat"), " стражи ", main.chunks.total("guard"))
	if OS.get_environment("OT") == "stat":      # только числа, без снимков
		print("ПРОВЕРКА ПОРЯДКА ЗАКОНЧЕНА")
		get_tree().quit()
		return
	await shots(T, tag)

func shots(T: Node3D, tag: String) -> void:
	var part := OS.get_environment("OT")
	for l: int in ([1, 2] if part == "shot1" else ([3] if part == "shot2" else ([] if part == "shot3" else [1, 2, 3]))):
		var n: int = -1
		for i in T.tunnels.size():
			if T.tunnels[i][5] == l - 1 and (n < 0 or absf(T.tunnels[i][0]) < absf(T.tunnels[n][0])):
				n = i
		var t: Array = T.tunnels[n]
		var a := Vector2(t[0], t[1].z - 60.0)
		main._jump(a)
		await wait(1.0)
		if T.is_ice_kingdom(l):
			print("ЛОГОВО: ", main.place_den(n))
		var y: float = T.height_at(a.x, a.y)
		await shot("%s_%d%s_вход" % [tag, l, ["", "лес", "лёд", "скалы"][T.biome(l)]], Vector3(a.x + 6, y + 7, a.y + 10), Vector3(a.x, y + 25, a.y - 60))
		var z1: float = t[1].z - (480.0 if l < 3 else 420.0)
		main._jump(Vector2(t[0], z1))
		await wait(1.5)
		y = T.height_at(t[0], z1)
		await shot("%s_%d%s_середина" % [tag, l, ["", "лес", "лёд", "скалы"][T.biome(l)]], Vector3(t[0], y + 14, z1 + 22), Vector3(t[0], y + 18, z1 - 60))
		print("ВЕТОК ПОСТАВЛЕНО РЯДОМ (место ", l, "): ", main.fuel.items.filter(func(it: Array) -> bool: return it[4] == l).size(), ", снег ", snappedf(main.atmo.level, 0.01))
	if part == "shot1":
		print("ПРОВЕРКА ПОРЯДКА ЗАКОНЧЕНА")
		get_tree().quit()
		return
	var t0 := Time.get_ticks_msec()
	main._jump(T.SUMMIT + Vector2(0, 22))
	print('ВЕРШИНА загружена за ', Time.get_ticks_msec() - t0, ' мс')
	await wait(1.5)
	var S := Vector3(T.SUMMIT.x, T.height_at(T.SUMMIT.x, T.SUMMIT.y), T.SUMMIT.y)
	await shot(tag + "_вершина_вблизи", S + Vector3(16, 9, 30), S + Vector3(0, 2, 0))
	await shot(tag + "_вершина_издали", S + Vector3(60, 25, 190), S)
	var mn := INF
	var mx := -INF
	for i in 24:
		var q: Vector2 = T.SUMMIT + Vector2.from_angle(i * TAU / 24.0) * 14.0
		mn = minf(mn, T.height_at(q.x, q.y))
		mx = maxf(mx, T.height_at(q.x, q.y))
	print("ПЛОЩАДКА КОРОВЫ: перепад на 14 м от центра ", snappedf(mx - mn, 0.01), " м; южный край по метрам: ",
		range(30, 200, 20).map(func(d: int) -> int: return int(T.height_at(T.SUMMIT.x, T.SUMMIT.y + d) - S.y)))
	print("ПРОВЕРКА ПОРЯДКА ЗАКОНЧЕНА")
	get_tree().quit()
