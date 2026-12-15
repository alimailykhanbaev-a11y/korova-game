extends Node
## Рисует картинки для колеса эмоций: герой (внешность по умолчанию) в пиковой позе каждого жеста, прозрачный фон.
## Запуск: INTRO_SKIP=1 Godot --path . -- --emoteicons=assets/ui/emotes --shot=movie --nocold   (после: Godot --headless --import)
var main: Node3D
var dir := ""
const Hero := preload("res://scripts/hero.gd")
const Emote := preload("res://scripts/hero_emote.gd")
## id → [момент жеста, поворот камеры от «спереди-справа»]
const PEAK := {"wave": [1.02, -0.861], "point": [1.1, 0.67], "dance": [2.25, 0.861], "clap": [0.55, 0.861], "shrug": [1.0, 0.861], "hug": [0.3, 0.861]}

func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout

func _ready() -> void:
	while main.hero == null or main.hero.in_scene or get_tree().root.has_node("LoadScreen"):
		await wait(0.5)
	await wait(2.0)
	var out := ProjectSettings.globalize_path("res://" + dir) if not dir.begins_with("/") else dir
	DirAccess.make_dir_recursive_absolute(out)
	for id: String in Emote.IDS:
		var vp := SubViewport.new()
		vp.size = Vector2i(512, 512)
		vp.transparent_bg = true
		vp.own_world_3d = true
		vp.msaa_3d = Viewport.MSAA_4X
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(vp)
		var env := Environment.new()
		env.background_mode = Environment.BG_CLEAR_COLOR
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.85, 0.88, 0.95)
		env.ambient_light_energy = 0.7
		var we := WorldEnvironment.new()
		we.environment = env
		vp.add_child(we)
		var sun := DirectionalLight3D.new()
		sun.rotation = Vector3(deg_to_rad(-40), deg_to_rad(-25), 0)
		sun.light_energy = 1.1
		vp.add_child(sun)
		var h: CharacterBody3D = Hero.new()
		h.remote = true
		h.puppet = true
		h.no_axes = true
		vp.add_child(h)
		h.net_seen = true
		h.net_floor = true
		h.global_position = Vector3.ZERO
		h.net_pos = Vector3.ZERO
		var cam := Camera3D.new()
		cam.fov = 38
		vp.add_child(cam)
		var pk: Array = PEAK[id]
		var b := Basis(Vector3.UP, PI * float(pk[1]))
		cam.position = Vector3(0, 0.68, 0) + b * Vector3(0, 0.6, 3.7 if id == "hug" else 3.8)
		cam.look_at(Vector3(0, 0.68, 0))
		cam.current = true
		h.start_emote(id, true)
		for i in 50:
			h.emote_t = float(pk[0])
			await get_tree().physics_frame
		await RenderingServer.frame_post_draw
		var img: Image = vp.get_texture().get_image()
		var rc := img.get_used_rect()          # фигура ~85% кадра, по центру
		var side := int(maxf(rc.size.x, rc.size.y) / 0.85)
		if id == "hug":
			side = int(rc.size.x * 1.15)      # кадр по ширине рук с запасом
		var sq := Image.create(side, side, false, Image.FORMAT_RGBA8)
		sq.fill(Color(0, 0, 0, 0))
		sq.blit_rect(img, rc, Vector2i((side - rc.size.x) / 2, (side - rc.size.y) / 2))
		sq.resize(384, 384, Image.INTERPOLATE_LANCZOS)
		sq.save_png(out + "/" + id + ".png")
		print("ICON ", id, " -> ", out + "/" + id + ".png")
		vp.queue_free()
	print("ICON готово")
	get_tree().quit()
