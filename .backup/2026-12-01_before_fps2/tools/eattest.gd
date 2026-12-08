extends Node
## Проверка, как герой ест: -- --eattest --shot=movie --nocold --hour=12, снимки в ET_OUT=папка
var main: Node3D
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout
func _ready() -> void:
	await wait(3.0)
	var H: CharacterBody3D = main.hero
	var S: Node = main.survival
	H.hp = 20.0
	S.add_item("berry", 2)
	for i in 4:
		if S.slots[i] and S.slots[i].id == "berry":
			S.selected = i
	for view in ["tp", "fp"]:
		var fp: bool = view == "fp"
		H.set_first_person(fp)
		H.cam_pitch = -0.12
		H.model.rotation.y = 0.0
		H.cam_yaw = 0.0 if fp else 2.8
		H.spring.spring_length = 0.0 if fp else 2.6
		await wait(1.0)
		H.hp = 20.0
		S.use()
		var n := 0
		for p in [0.05, 0.15, 0.25, 0.33, 0.37, 0.45, 0.55, 0.65, 0.75, 0.88]:
			while H.eat_t > H.EAT_S * (1.0 - p):
				await get_tree().physics_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/%s%02d.png" % [OS.get_environment("ET_OUT"), view, n])
			n += 1
		await wait(1.0)
		print(view, " осталось ", S.count("berry"), " хп ", H.hp, " лицо обычное ", H.head_look.kind == "smile")
	get_tree().quit()
