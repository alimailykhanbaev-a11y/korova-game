extends Node
## Сеть: погибший оживает, когда друг один ушёл в следующую локацию и подошёл там к костру (25.12.2026).
## Хост: INTRO_SKIP=1 Godot --path . -- --host --autostart=2 --seed=5 --nocold --hour=12 --revivenet=ПАПКА
## Гость: INTRO_SKIP=1 Godot --path . -- --join=127.0.0.1:24680 --nocold --revivenet=ПАПКА
## С --cow у обоих (хосту ещё --continue --savefile=сохранение из camptest --case=cowprep): последняя локация, гость погиб далеко от вершины, хост доходит до стола с коровой.
## Гость погибает в локации 1, хост переходит в локацию 2. Итог печатает гость: «ОЖИЛ: true».
var main: Node3D
var dir := ""

func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout

func say(s: String) -> void:
	print("[оживание ", "хост" if Net.is_host else "гость", " ", Time.get_ticks_msec() / 1000, " с] ", s)

func until(f: Callable, s: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < s * 1000.0:
		if f.call():
			return true
		await wait(0.2)
	return false

func ground(x: float, z: float) -> Vector3:
	return Vector3(x, main.terrain.height_at(x, z) + 0.4, z)

func cross(w: int, k: int) -> void:
	var H: CharacterBody3D = main.hero
	var t: Array = main.terrain.tunnels[w * main.terrain.PASS_COUNT + k]
	var q: Vector3 = t[1] - t[2] * 12.0
	main.locations.load_around(q, 200.0)
	H.global_position = ground(q.x, q.z)
	H.velocity = Vector3.ZERO
	H.auto_yaw = atan2(-t[2].x, -t[2].z)
	H.auto_walk = true
	H.auto_run = true
	for i in 12:
		if await until(func() -> bool: return main.level > w, 5.0):
			break
		say("иду: до черты %.1f м, вбок %.1f, земля готова %s, лежу %s, оглушён %.1f, хп %d, переход %s, лок. %s" % [main.terrain.wall_s(w, H.global_position.x, H.global_position.z) + main.terrain.WALL_T - main.locations.LINE, H.global_position.x - t[0], main.terrain.ready_at(H.global_position.x, H.global_position.z - 20.0), H.dead, H.stun_t, H.hp, main.crossing, main.locations.state])
		if i % 2 == 1:      # сбили, занесло — снова на тропу, туда же
			var z: float = H.global_position.z
			H.global_position = ground(t[0], z)
	H.auto_walk = false
	H.auto_run = false

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	while main.hero == null or main.hero.in_scene or not main.hero.controls_enabled or get_tree().root.has_node("LoadScreen"):
		await wait(0.5)
	await wait(2.0)
	var H: CharacterBody3D = main.hero
	var free := func() -> bool: return not main.crossing and not H.in_scene
	if "--cow" in OS.get_cmdline_user_args():
		await cow()
		get_tree().quit()
		return
	if Net.is_host:
		await cross(0, 5)
		say("локация " + str(main.level))
		await until(free, 60.0)
		var other := func() -> CharacterBody3D:
			for h: CharacterBody3D in main.people():
				if h != H:
					return h
			return null
		var f: CharacterBody3D = other.call()
		say("гость погиб у меня на экране: " + str(await until(func() -> bool: return f.dead and not f.downed, 60.0)))
		var o: Vector3 = main.camp.spot(0)
		H.global_position = ground(o.x, o.z)
		H.velocity = Vector3.ZERO
		await wait(12.0)
		say("12 с у костра той же локации, гость всё ещё мёртв (так и надо): " + str(f.dead))
		await cross(1, 4)
		say("ушёл один, локация " + str(main.level))
		await until(free, 90.0)
		var p: Vector3 = main.camp.spot(0)
		H.global_position = ground(p.x, p.z)
		H.velocity = Vector3.ZERO
		say("у костра")
		var ok: bool = await until(func() -> bool: return not f.dead, 15.0)
		say("вижу гостя живым: %s, до костра %.1f м, видно %s" % [ok, f.global_position.distance_to(main.camp.fire_at), f.visible])
		await wait(3.0)
	else:
		await until(func() -> bool: return main.level == 1, 90.0)
		await until(free, 60.0)
		await wait(1.0)
		H.take_hit(500.0, Vector3.ZERO)
		H.down_left = 0.05
		await wait(3.5)
		RenderingServer.force_draw()
		get_viewport().get_texture().get_image().save_jpg(dir + "/death.jpg", 0.9)
		await until(func() -> bool: return main.level == 2, 90.0)
		say("друг ушёл в локацию %d; я мёртв %s" % [main.level, H.dead])
		await until(free, 90.0)
		say("сценки кончились; мёртв %s, смотрю за другом %s, лагерь %d" % [H.dead, main.spectator != null, main.camp_n])
		var ok: bool = await until(func() -> bool: return not H.dead, 30.0)
		await wait(1.0)
		say("ОЖИЛ: %s хп %d, до костра %.1f м, управление %s, камера %s, видно %s" % [ok, H.hp, H.global_position.distance_to(main.camp.fire_at), H.controls_enabled, H.camera.current, H.visible])
		RenderingServer.force_draw()
		get_viewport().get_texture().get_image().save_jpg(dir + "/guest.jpg", 0.9)
	get_tree().quit()

func cow() -> void:
	var H: CharacterBody3D = main.hero
	var sm: Vector2 = main.terrain.SUMMIT
	say("локация %d, у коровы %s" % [main.level, main.at_top])
	if Net.is_host:
		var f: CharacterBody3D = main.people().filter(func(h: CharacterBody3D) -> bool: return h != H)[0]
		await until(func() -> bool: return f.dead and not f.downed, 80.0)
		await wait(9.0)
		say("гость мёртв %s, у коровы %s" % [f.dead, main.at_top])
		main.locations.load_around(Vector3(sm.x, 0, sm.y + 14.0), 200.0)
		H.global_position = ground(sm.x, sm.y + 30.0)
		await wait(6.0)
		say("в 30 м от избушки: гость мёртв %s (так и надо)" % f.dead)
		H.global_position = ground(sm.x - 1.0, sm.y + 9.5)
		H.velocity = Vector3.ZERO
		var ok: bool = await until(func() -> bool: return not f.dead, 15.0)
		say("у стола: гость жив %s, до костра %.1f м" % [ok, f.global_position.distance_to(main.camp.fire_at)])
		await wait(4.0)
		var d: Dictionary = main.Save.read()
		say("сохранено: у коровы %s" % d.get("top"))
	else:
		await wait(3.0)
		H.take_hit(500.0, Vector3.ZERO)
		H.down_left = 0.05
		await wait(2.0)
		var ok: bool = await until(func() -> bool: return not H.dead, 60.0)
		await wait(1.5)
		say("ОЖИЛ: %s хп %d, у коровы %s, до костра %.1f м, управление %s, видно %s, на полу %s" % [ok, H.hp, main.at_top, H.global_position.distance_to(main.camp.fire_at), H.controls_enabled, H.visible, H.is_on_floor()])
		RenderingServer.force_draw()
		get_viewport().get_texture().get_image().save_jpg(dir + "/guest_cow.jpg", 0.9)
