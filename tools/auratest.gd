extends Node
## Сияние суперредких: -- --auratest, снимки в LT_OUT
var main: Node3D
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout
func snap(nm: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("LT_OUT") + "/" + nm + ".png")
func _ready() -> void:
	await wait(3.0)
	var H: CharacterBody3D = main.hero
	var S: Node = main.survival
	S.no_cold = true
	S.slots = [null, null, null, null]
	var sp: Vector2 = main.terrain.SPAWN
	H.set_first_person(true)
	# ряд суперредких: x от -0.8, шаг 1.25, z = sp.y - 13
	var z := sp.y - 13.0
	H.global_position = Vector3(sp.x + 2.4, main.terrain.height_at(sp.x + 2.4, z + 3.2) + 0.3, z + 3.2)
	H.cam_yaw = 0.0
	H.cam_pitch = -0.35
	await wait(1.5)
	await snap("day_row")
	H.global_position = Vector3(sp.x + 0.45, main.terrain.height_at(sp.x + 0.45, z + 1.6) + 0.3, z + 1.6)
	H.cam_pitch = -0.55
	await wait(0.7)
	await snap("day_close")
	await wait(0.4)
	await snap("day_close2")
	main.atmo.hour = 22.5
	await wait(1.2)
	await snap("night_close")
	H.global_position = Vector3(sp.x + 2.4, main.terrain.height_at(sp.x + 2.4, z + 3.2) + 0.3, z + 3.2)
	H.cam_pitch = -0.35
	await wait(0.8)
	await snap("night_row")
	S.slots = [{"id": "compass", "n": 1}, null, null, null]
	S.selected = 0
	H.cam_pitch = -0.12
	H.global_position.z += 12.0
	await wait(1.0)
	await snap("night_hand")
	main.atmo.hour = 12.0
	await wait(0.8)
	await snap("day_hand")
	get_tree().quit()
