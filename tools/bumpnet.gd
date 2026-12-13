extends Node
## Сетевая проверка (13.12.2026): игроки не проходят друг сквозь друга.
## Хост (--host) встаёт в 5 м от друга и бежит прямо на него; печатает, на сколько подошёл и проскочил ли.
## Запуск: INTRO_SKIP=1 … -- --host --autostart=2 --bumpnet и --join=127.0.0.1:24680 --bumpnet
var main: Node3D

func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout

func _ready() -> void:
	while main.hero == null or main.hero.in_scene or not main.hero.controls_enabled or get_tree().root.has_node("LoadScreen"):
		await wait(0.3)
	await wait(4.0)
	var h: CharacterBody3D = main.hero
	if not Net.is_host:
		print("BUMP друг стоит, мой слой ", h.collision_layer, " маска ", h.collision_mask)
		await wait(14.0)
		get_tree().quit()
		return
	var ng: Node = main.netgame
	var f: CharacterBody3D = ng.puppets.values()[0]
	var fp := f.global_position
	var start := fp + Vector3(5, 0, 0)
	start.y = main.terrain.height_at(start.x, start.z) + 1.0
	h.global_position = start
	h.velocity = Vector3.ZERO
	await wait(1.0)
	print("BUMP кукла друга: слой ", f.collision_layer, "; моя маска ", h.collision_mask)
	var to := f.global_position - h.global_position
	h.auto_yaw = atan2(-to.x, -to.z)
	h.auto_walk = true
	h.auto_run = true
	var best := 99.0
	var side0 := signf((h.global_position - f.global_position).x)
	var passed := false
	for i in 40:
		await wait(0.1)
		var d := Vector2(h.global_position.x - f.global_position.x, h.global_position.z - f.global_position.z)
		best = minf(best, d.length())
		if signf(d.x) != side0 and absf(d.x) > 0.3:
			passed = true
	h.auto_walk = false
	print("BUMP ближе всего: ", snappedf(best, 0.01), " м; проскочил сквозь: ", passed)
	main.get_viewport().get_texture().get_image().save_png("/private/tmp/claude-501/s/237723692922/scratchpad/bump.png")
	await wait(1.0)
	get_tree().quit()
