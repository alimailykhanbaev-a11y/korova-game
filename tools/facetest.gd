extends Node
## Фото внешности героя крупно: Godot --path . res://tools/facetest.tscn -- --what=eyes|mouths|jackets|hats|refs
## Снимки в ET_OUT (папка). Без мира: только герой, свет и небо.
const Hero := preload("res://scripts/hero.gd")
const Outfit := preload("res://scripts/outfit.gd")
var hero: CharacterBody3D
var cam: Camera3D

func snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [OS.get_environment("ET_OUT"), n])

func _ready() -> void:
	get_window().size = Vector2i(900, 900)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.55, 0.68, 0.80)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.75, 0.78, 0.85)
	e.ambient_light_energy = 0.6
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 0.5, 0)
	sun.light_energy = 1.2
	add_child(sun)
	var floor_ := CSGBox3D.new()
	floor_.size = Vector3(10, 0.2, 10)
	floor_.position.y = -0.1
	floor_.use_collision = true
	add_child(floor_)
	hero = Hero.new()
	hero.no_axes = true
	hero.dev_tools = false
	hero.controls_enabled = false
	add_child(hero)
	hero.model.rotation.y = 0.0
	cam = Camera3D.new()
	add_child(cam)
	cam.current = true
	await get_tree().create_timer(1.0).timeout
	var what := "eyes"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--what="):
			what = a.substr(7)
	var d: Dictionary = hero.skin()
	d.skin_color = Outfit.SKINS[0][1]
	d.eyes_kind = 0
	d.jacket_kind = 0
	d.jacket = Outfit.JACKETS[0][2]
	d.jacket_trim = Outfit.JACKETS[0][3]
	var face := what in ["eyes", "mouths", "hats"]
	var n: int = {"eyes": Outfit.EYES.size(), "mouths": Outfit.MOUTHS.size(), "jackets": Outfit.JACKETS.size(), "hats": Outfit.HATS.size()}.get(what, 0)
	for i in n:
		match what:
			"eyes": d.eyes_kind = i
			"mouths": d.mouth_kind = i
			"jackets":
				d.jacket_kind = i
				d.jacket = Outfit.JACKETS[i][2]
				d.jacket_trim = Outfit.JACKETS[i][3]
			"hats": d.hat_kind = i
		hero.restyle(d)
		for view in ([0.0, 0.9, 2.7] if what == "hats" else ([0.0, 0.6] if face else [0.0, 2.6])):
			var hp: Vector3 = hero.head.global_position + Vector3(0, 0.12, 0)
			var dist := (0.9 if face else 2.4) * (0.45 if "--close" in OS.get_cmdline_user_args() else 1.0)
			var at := hp if face else hero.global_position + Vector3(0, 0.75, 0)
			if what == "hats":
				dist = 1.0
				at += Vector3(0, 0.10, 0)
			cam.global_position = at + Vector3(sin(view) * dist, 0.1, -cos(view) * dist)
			cam.look_at(at)
			await get_tree().create_timer(0.3).timeout
			await snap("%s_%d_%d" % [what, i, int(view * 10)])
	get_tree().quit()
