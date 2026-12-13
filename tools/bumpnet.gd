extends Node
## Сетевая проверка (13.12.2026): игроки не проходят друг сквозь друга.
## Хост (--host) встаёт в 5 м от друга и бежит прямо на него; печатает, на сколько подошёл и проскочил ли.
## Запуск: INTRO_SKIP=1 … -- --host --autostart=2 --bumpnet и --join=127.0.0.1:24680 --bumpnet
var main: Node3D
var head := "--bumpnet=head" in OS.get_cmdline_user_args()   # друг встаёт хосту на голову, хост бежит — друг должен съехать

func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout

func _ready() -> void:
	while main.hero == null or main.hero.in_scene or not main.hero.controls_enabled or get_tree().root.has_node("LoadScreen"):
		await wait(0.3)
	await wait(4.0)
	var h: CharacterBody3D = main.hero
	if head:
		await _head(h)
		return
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

func _head(h: CharacterBody3D) -> void:
	var SP := "/private/tmp/claude-501/s/237723692922/scratchpad/"
	if Net.is_host:
		var y0 := h.global_position.y
		await wait(9.0)
		print("HEAD хост под другом: просел на ", snappedf(y0 - h.global_position.y, 0.01), " м, на земле ", h.is_on_floor())
		print("HEAD хост побежал")
		h.auto_yaw = 0.0
		h.auto_walk = true
		h.auto_run = true
		await wait(3.0)
		h.auto_walk = false
		print("HEAD хост пробежал, высота над землёй ", snappedf(h.global_position.y - main.terrain.height_at(h.global_position.x, h.global_position.z), 0.01))
		await wait(15.0)
		get_tree().quit()
		return
	var f: CharacterBody3D = main.netgame.puppets.values()[0]
	var top := -99.0
	for m in f.find_children("*", "GeometryInstance3D", true, false):
		if m is Label3D or not m.is_visible_in_tree():
			continue
		var bb: AABB = m.global_transform * m.get_aabb()
		top = maxf(top, bb.end.y - f.global_position.y)
	print("HEAD макушка модели над ногами: ", snappedf(top, 0.01), " м")
	h.global_position = f.global_position + Vector3(0, 2.3, 0)
	h.velocity = Vector3.ZERO
	await wait(2.0)
	var dy := h.global_position.y - f.global_position.y
	print("HEAD друг стоит на голове: ", dy > 0.9, " (выше на ", snappedf(dy, 0.01), " м)")
	h.set_first_person(false)
	h.spring.spring_length = 5.0
	h.cam_pitch = -0.3
	var shot := false
	var on_t := 0.0
	for i in 100:
		await wait(0.1)
		var run := Vector2(f.velocity.x, f.velocity.z).length() > 1.2
		dy = h.global_position.y - f.global_position.y
		var near := Vector2(h.global_position.x - f.global_position.x, h.global_position.z - f.global_position.z).length() < 0.6
		if run and dy > 0.9 and near:
			on_t += 0.1
		if i == 45 and not shot:
			shot = true
			main.get_viewport().get_texture().get_image().save_png(SP + "head.png")
	print("HEAD пока хост бежал, друг был на голове: ", snappedf(on_t, 0.1), " с; сейчас выше на ", snappedf(h.global_position.y - f.global_position.y, 0.01), " м, вбок ", snappedf(Vector2(h.global_position.x - f.global_position.x, h.global_position.z - f.global_position.z).length(), 0.01), " м")
	get_tree().quit()
