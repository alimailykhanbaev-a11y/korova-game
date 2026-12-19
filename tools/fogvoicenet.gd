extends Node
## Сеть: ложный голос тумана. Хост: --host --autostart=2 --seed=5 --nocold --hour=12 --weather=fog --fogvoicenet
## Гость: --join=127.0.0.1:24680 --fogvoicenet (говорит синтезом 1 с / молчит 1 с). Оба стоят в Снежном лесу на 20+ м.
## Кадры хоста в .shots/fogvoice/net_N.png.
var main: Node3D
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout

func _ready() -> void:
	while main.hero == null or main.hero.in_scene or not main.hero.controls_enabled or get_tree().root.has_node("LoadScreen"):
		await wait(0.3)
	await wait(3.0)
	var H: CharacterBody3D = main.hero
	var A: Node3D = main.atmo
	main.locations.load_now(1)
	main.locations.advance(1)
	await wait(2.0)
	# хост у первой ловушки; гость — в 22-24 м от куклы хоста (в лесу)
	var traps: Array = main.traps.traps
	var p := Vector3(traps[0].x, 0.0, traps[0].z)
	if not Net.is_host:
		await wait(12.0)
		var hpup: CharacterBody3D = main.netgame.puppets.values()[0]
		var base := hpup.global_position
		for off in [Vector3(23, 0, 5), Vector3(-23, 0, 5), Vector3(5, 0, 23), Vector3(5, 0, -23)]:
			p = base + off
			if main.terrain.is_snow_forest(main.terrain.location_at(p.x, p.z)):
				break
	main.locations.load_around(p, 70.0)
	for i in 100:
		if main.terrain.ready_at(p.x, p.z):
			break
		await wait(0.1)
	H.global_position = Vector3(p.x, main.terrain.height_at(p.x, p.z) + 0.3, p.z)
	H.velocity = Vector3.ZERO
	A.auto_weather = false
	A.time_running = false
	A.set_weather(A.FOG, true)
	A.fog_prog = 1.0
	A.forest_k = 1.0
	var v: Node = main.netgame.voice
	main.fog_voice.interval = Vector2(8.0, 10.0)
	main.fog_voice._left = 8.0
	if not Net.is_host:
		for i in 1200:
			v.synth_amp = 1.2 if (i / 10) % 2 == 0 else 0.0
			H.global_position = Vector3(p.x, main.terrain.height_at(p.x, p.z) + 0.3, p.z)
			H.velocity = Vector3.ZERO
			await wait(0.1)
			if i % 100 == 99:
				print("VOICE гость: fog_k ", snappedf(A.fog_k, 0.01), " отправлено ", v.sent)
		get_tree().quit()
		return
	var dir := ProjectSettings.globalize_path("res://.shots/fogvoice")
	DirAccess.make_dir_recursive_absolute(dir)
	var seen := 0
	var shots := 0
	for i in 800:
		H.global_position = Vector3(p.x, main.terrain.height_at(p.x, p.z) + 0.3, p.z)
		H.velocity = Vector3.ZERO
		await wait(0.1)
		if i % 100 == 99:
			var n := 0
			for id: int in v.phrases:
				n += (v.phrases[id] as Array).size()
			var dd := -1.0
			for id: int in main.netgame.puppets:
				dd = main.netgame.puppets[id].global_position.distance_to(H.global_position)
			print("ТЕСТ хост: fog_k ", snappedf(A.fog_k, 0.01), ", фраз запомнено ", n, ", до друга ", snappedf(dd, 0.1), " м")
		if main.fog_voice.plays > seen:
			seen = main.fog_voice.plays
			await wait(0.5)
			await RenderingServer.frame_post_draw
			if shots < 4:
				main.get_viewport().get_texture().get_image().save_png(dir + "/net_%d.png" % shots)
				shots += 1
		if seen >= 3:
			break
	print("ТЕСТ срабатываний ", seen)
	get_tree().quit()
