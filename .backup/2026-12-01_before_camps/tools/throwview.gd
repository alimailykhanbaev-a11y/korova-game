extends Node
## Снимки броска рук: -- --throwview=ПАПКА --shot=movie --nocold --hour=12
var main: Node3D
var dir := ""
func _ready() -> void:
	await get_tree().create_timer(4.0).timeout
	var H: CharacterBody3D = main.hero
	H.set_first_person(false)
	main.survival.selected = 3
	H.auto_yaw = 0.0
	H.auto_walk = true
	await get_tree().create_timer(1.5).timeout
	H.auto_walk = false
	var cam := Camera3D.new()
	cam.fov = 40
	main.add_child(cam)
	var n := 0
	for pitch in [-0.3, 0.5]:
		for a in [0.5, 1.2, 2.2, 3.1, 4.6]:
			H.cam_pitch = pitch
			H.stamina = 100.0
			await get_tree().create_timer(1.3).timeout
			H.want_throw = true
			await get_tree().create_timer(0.17).timeout
			var b := Basis(Vector3.UP, H.model.global_rotation.y + a)
			cam.global_position = H.global_position + Vector3(0, 1.1, 0) + b * Vector3(0, 0.1, 2.4)
			cam.look_at(H.global_position + Vector3(0, 0.7, 0))
			cam.current = true
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/throw_%02d.png" % [dir, n])
			n += 1
	get_tree().quit()
