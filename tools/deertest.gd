extends Node
## Проверка удара по оленю: --deertest. Подходит к оленю, бьёт, ждёт испуга, включает вечер, ждёт атаки.
var main: Node
var d: Node3D
var step := 0
var t := 0.0
var lg := 0.0
var out := ""
func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.substr(6)
func _pic(nm: String) -> void:
	if out != "":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(out + "/" + nm + ".png")
func _process(delta: float) -> void:
	t += delta
	var hero = main.hero
	match step:
		0:
			if main.deer.size() > 0 and t > 4.0:
				hero.set_first_person(true)
				main.survival.no_cold = true
				d = main.deer[0]
				step = 1
				t = 0.0
		1:
			var g: Vector3 = d.global_position
			if hero.global_position.distance_to(g) > 4.5:
				var p: Vector3 = g + Vector3(2.6, 0, 1.6)
				hero.global_position = Vector3(p.x, main.terrain.height_at(p.x, p.z) + 0.3, p.z)
				hero.velocity = Vector3.ZERO
			var v: Vector3 = g + Vector3(0, 0.85, 0) - hero.rig.global_position
			hero.cam_yaw = atan2(-v.x, -v.z)
			hero.cam_pitch = atan2(v.y, Vector2(v.x, v.z).length())
			if t > 1.5 and hero.aim_beast == d:
				print("ПРИЦЕЛ на олене, расстояние ", snappedf(v.length(), 0.1))
				hero.want_throw = true
				step = 2
				t = 0.0
			elif t > 12.0:
				print("не навёлся"); get_tree().quit()
		2:
			if t > 0.12 and lg < 1.0:
				lg = 1.0
				_pic("strike")
			if t > 1.2 and lg < 2.0:
				lg = 2.0
				_pic("flee")
			if t > 8.0:
				print("после удара: состояние=", d.state, " (8 — бежит) обида=", d.grudge == hero, " расстояние=", snappedf(d.global_position.distance_to(hero.global_position), 0.1))
				# обидчик уходит далеко — олень должен найти
				if OS.has_environment("FARTEST"):
					var p: Vector3 = hero.global_position + Vector3(700, 0, 0)
					hero.global_position = Vector3(p.x, main.terrain.height_at(p.x, p.z) + 1.0, p.z)
				main.atmo.hour = WerDeer.NIGHT_FROM - 0.005   # за миг до превращения
				step = 3
				t = 0.0
				lg = 0.0
		3:
			if hero.velocity.y < -20.0: hero.velocity.y = 0.0
			lg -= delta
			if lg < 0.0 and is_instance_valid(d):
				lg = 3.0
				print("t=", snappedf(t, 0.1), " ночь=", d.night, " сост=", d.state, " до героя=", snappedf(d.global_position.distance_to(hero.global_position), 0.1), " обида=", d.grudge != null, " хп=", hero.hp)
			if hero.hp < 100.0:
				print("УДАРИЛ ГЕРОЯ, его олень рядом: ", snappedf(d.global_position.distance_to(hero.global_position), 0.1), " сост=", d.state, " t=", snappedf(t, 0.1))
				_pic("revenge")
				step = 4
				t = 0.0
			elif t > 120.0:
				print("не дошёл"); get_tree().quit()
		4:
			if t > 0.5: get_tree().quit()
