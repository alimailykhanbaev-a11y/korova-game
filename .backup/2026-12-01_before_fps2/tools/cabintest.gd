extends Node
## Проверка: в избушку лагеря не войти (--cabintest): герой со всех сторон идёт в неё, прыгая.
var main: Node3D
func _ready() -> void:
	var h: CharacterBody3D = main.hero
	h.controls_enabled = false
	h.auto_walk = true
	h.auto_jump_every = 0.9
	await get_tree().create_timer(2.0).timeout
	var c: Vector3 = main.terrain.spawn_point() + Vector3(main.terrain.CABIN.x, 0, main.terrain.CABIN.y)
	var bad := 0
	for i in 12:
		var a := TAU * i / 12.0
		h.global_position = c + Vector3(sin(a), 0, cos(a)) * 10.5 + Vector3(0, 0.6, 0)
		h.velocity = Vector3.ZERO
		h.auto_yaw = a
		await get_tree().create_timer(3.0).timeout
		var d := h.global_position - c
		var inn := absf(d.x) < 5.7 and absf(d.z) < 4.2 and d.y < 3.8
		bad += int(inn)
		print("сторона ", i, " остановился ", d.snapped(Vector3.ONE * 0.1), " ВНУТРИ!" if inn else "")
	print("cabintest: внутри ", bad, " из 12")
	get_tree().quit()
