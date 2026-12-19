extends Node
## Проверка ложного голоса тумана (одиночка): INTRO_SKIP=1 Godot --path . -- --fogvoice --seed=5 --nocold --hour=12 --weather=fog
## Сразу густой туман в Снежном лесу, мычание/тень каждые 3-4 с. Кадры в .shots/fogvoice/ (solo_N.png), логи FOGVOICE.
var main: Node3D
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout

func _ready() -> void:
	while main.hero == null or main.hero.in_scene or get_tree().root.has_node("LoadScreen"):
		await wait(0.5)
	await wait(2.0)
	var dir := ProjectSettings.globalize_path("res://.shots/fogvoice")
	DirAccess.make_dir_recursive_absolute(dir)
	var H: CharacterBody3D = main.hero
	var A: Node3D = main.atmo
	H.controls_enabled = true
	main.locations.load_now(1)
	main.locations.advance(1)
	await wait(1.0)
	var t0 := 0.0
	while (H.in_scene or main.intro_on) and t0 < 60.0:
		await wait(0.5)
		t0 += 0.5
	await wait(1.5)
	var tq = main.traps.traps[0]
	var p := Vector3(tq.x, 0.0, tq.z)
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
	await wait(2.0)
	print("ТЕСТ fog_k=", snappedf(A.fog_k, 0.01))
	main.fog_voice.interval = Vector2(3.0, 4.0)
	main.fog_voice._left = 3.0
	var seen := 0
	var shots := 0
	for i in 300:
		await wait(0.1)
		if main.fog_voice.plays > seen:
			seen = main.fog_voice.plays
			await wait(0.5)
			await RenderingServer.frame_post_draw
			if shots < 3:
				main.get_viewport().get_texture().get_image().save_png(dir + "/solo_%d.png" % shots)
				shots += 1
		if seen >= 4:
			break
	print("ТЕСТ срабатываний ", seen)
	get_tree().quit()
