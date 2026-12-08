extends Node
## Кадры в лагере с вещами: -- --perftest --seed=5 --hour=12 --weather=clear
var main: Node3D
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout
func measure(nm: String) -> void:
	var n := 0
	var worst := 0.0
	var t0 := Time.get_ticks_usec()
	var last := t0
	while Time.get_ticks_usec() - t0 < 4000000:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		worst = maxf(worst, (now - last) / 1000.0)
		last = now
		n += 1
	print("КАДРЫ ", nm, ": ", snappedf(n / 4.0, 0.1), " в секунду, худший кадр ", snappedf(worst, 0.1), " мс")
func _ready() -> void:
	await wait(4.0)
	var H: CharacterBody3D = main.hero
	var S: Node = main.survival
	var sp: Vector2 = main.terrain.SPAWN
	S.slots = [null, null, null, null]
	H.set_first_person(true)
	H.global_position = Vector3(sp.x + 2.0, main.terrain.height_at(sp.x + 2.0, sp.y - 2.0) + 0.3, sp.y - 2.0)
	H.cam_yaw = 0.0
	H.cam_pitch = -0.3
	await wait(1.0)
	await measure("днём у вещей")
	main.atmo.hour = 22.5
	S.slots = [{"id": "icicle_lit", "n": 1, "t": 600.0}, {"id": "icicle_lit", "n": 1, "t": 600.0}, null, null]
	S.selected = 0
	for k in 3:
		main.loot.add_thrown("icicle_lit", H.global_position + Vector3(k * 2.0 - 2.0, -0.3, -3.0), Vector3.UP, 0.0, 600.0)
	S.buffs = {"jelly": 100.0, "pickaxe": 100.0, "dragonpepper": -1.0}
	await wait(1.0)
	await measure("ночью, 4 сосульки, бафы")
	get_tree().quit()
