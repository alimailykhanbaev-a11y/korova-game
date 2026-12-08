extends Node
## Снимки рук со всех сторон: -- --armview=ПАПКА --shot=movie --nocold --hour=12
var main: Node3D
var dir := ""
func _ready() -> void:
	await get_tree().create_timer(4.0).timeout
	var H: CharacterBody3D = main.hero
	H.set_first_person(false)
	main.survival.selected = 3
	var cam := Camera3D.new()
	cam.fov = 40
	main.add_child(cam)
	for v in ["front", "side", "back", "walk", "run", "stop", "item", "throw"]:
		H.auto_yaw = H.cam_yaw
		H.auto_walk = v in ["walk", "run"]
		main.survival.selected = 0 if v == "item" else 3
		await get_tree().create_timer(2.0 if v == "item" else 1.2).timeout
		var a: float = {"front": PI, "side": PI / 2, "back": 0.0, "walk": PI * 0.5, "run": PI * 0.8, "stop": PI * 0.85, "item": PI * 0.85, "throw": PI * 0.6}[v]
		if v == "throw":
			H.want_throw = true
			await get_tree().create_timer(0.12).timeout
		var b := Basis(Vector3.UP, H.model.global_rotation.y + a)
		for k in 4:
			cam.global_position = H.global_position + Vector3(0, 0.9, 0) + b * Vector3(0, 0.1, 2.6 if OS.get_environment("CLOSE") == "" else 1.5)
			cam.look_at(H.global_position + Vector3(0, 0.65, 0))
			cam.current = true
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(dir + "/" + v + ".png")
	get_tree().quit()
