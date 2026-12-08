extends Node
## Проверка вида героя: -- --looktest --shot=movie --nocold --hour=10, снимки в ET_OUT=папка
var main: Node3D
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout
func snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [OS.get_environment("ET_OUT"), n])
func _ready() -> void:
	await wait(3.0)
	var H: CharacterBody3D = main.hero
	H.set_first_person(false)
	H.spring.spring_length = 3.2
	H.cam_pitch = -0.15
	main.survival.selected = 3         # пустая ячейка: обе руки с ледорубами
	H.model.rotation.y = 0.0
	H.cam_yaw = PI
	await wait(1.5)
	await snap("stand")
	H.cam_yaw = 0.0
	await wait(0.5)
	await snap("back")
	H.auto_yaw = 0.0
	H.auto_walk = true
	H.cam_yaw = 2.5
	await wait(1.2)
	for i in 3:
		await wait(0.17)
		await snap("walk%d" % i)
	H.auto_run_after = 0.01
	await wait(1.2)
	for i in 2:
		await wait(0.2)
		await snap("run%d" % i)
	H.auto_jump_every = 1.0
	await wait(1.3)
	await snap("jump")
	H.auto_jump_every = 0.0
	H.auto_walk = false
	await wait(1.2)
	H.cam_yaw = 2.5
	H.want_throw = true
	await wait(0.12)
	await snap("throw")
	await wait(2.0)
	H.model.rotation.y = 0.0
	H.cam_yaw = 2.5
	for i in 2:                          # жаровня и ветки в руке
		main.survival.selected = i
		await wait(0.8)
		await snap("hold%d" % i)
	# бросок рук: сбоку — вытянутый рукав целиком
	main.survival.selected = 3
	H.cam_yaw = 0.0
	H.cam_pitch = 0.1
	await wait(1.0)
	H.want_throw = true
	for i in 3:
		await wait(0.07)
		H.rig.rotation.y = 1.4
		await snap("throw_side%d" % i)
	get_tree().quit()
