extends Node
## Проверка: герой пробежал через костёр и дальше — олень обходит огонь и бьёт. --deerfire [--out=папка] [--hour=21]
var main: Node
var step := 0
var t := 0.0
var lg := 0.0
var out := ""
var d: Node3D
var fire := Vector3.ZERO
var loading := false
func _load() -> void:
	var T: Node3D = main.terrain
	main.survival.no_cold = true
	main.locations.load_now(1)
	main.locations.advance(1)
	await get_tree().create_timer(1.0, true, true).timeout
	seed(1)
	var c: Vector2 = T.loc_rect(1).get_center()
	for i in 400:
		var x := c.x + randf_range(-400, 400)
		var z := c.y + randf_range(-150, 150)
		if T.location_at(x, z) == 1 and T.normal_at(x, z).y > 0.95 and not T.near_crevasse(x, z, 40.0):
			fire = Vector3(x, T.height_at(x, z), z)
			break
	_put(main.hero, fire + Vector3(-2, 0, 0))
	main.survival.fires.append(fire)
	main.hero.hp = 100.0
	main.atmo.hour = 21.0
	await get_tree().create_timer(8.0, true, true).timeout
	for q in main.deer:
		if is_instance_valid(q) and (d == null or q.h_dist < d.h_dist):
			d = q
	if d == null:
		print("оленей нет"); get_tree().quit(); return
	d.home = fire
	d.home_loc = 1
	step = 1
	t = 0.0
func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.substr(6)
func _pic(nm: String) -> void:
	if out != "":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(out + "/" + nm + ".png")
func _put(n: Node3D, p: Vector3, up := 0.3) -> void:
	n.global_position = Vector3(p.x, main.terrain.height_at(p.x, p.z) + up, p.z)
func _process(delta: float) -> void:
	t += delta
	var hero = main.hero
	var f := fire
	match step:
		0:
			if t > 3.0 and not loading:
				loading = true
				_load()
		1:
			# олень снаружи справа, герой у огня (в безопасности)
			_put(d, f + Vector3(15, 0, 0), 0.0)
			d.position = d.global_position
			d.yaw = PI / 2
			_put(hero, f + Vector3(-2, 0, 0))
			hero.velocity = Vector3.ZERO
			if t > 6.0:
				print("у огня: состояние=", d.state, " (7 — стоит), до героя=", snappedf(d.global_position.distance_to(hero.global_position), 0.1))
				_pic("stare")
				_put(hero, f + Vector3(-14, 0, 0))   # герой пробежал через огонь и дальше
				hero.velocity = Vector3.ZERO
				step = 2
				t = 0.0
		2:
			hero.velocity = Vector3(0, hero.velocity.y, 0)
			lg -= delta
			if lg < 0.0:
				lg = 1.0
				print("t=", snappedf(t, 0.1), " сост=", d.state, " до героя=", snappedf(d.global_position.distance_to(hero.global_position), 0.1), " до огня=", snappedf(d.global_position.distance_to(f), 0.1), " хп=", hero.hp)
			if hero.hp < 100.0:
				print("УДАРИЛ за t=", snappedf(t, 0.1))
				_pic("hit")
				get_tree().quit()
			elif t > 20.0:
				print("НЕ ДОШЁЛ")
				_pic("fail")
				get_tree().quit()
