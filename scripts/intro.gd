extends Node
## Заставка новой игры (~13 с): вечер у костра, герой лёг спать, корова рядом → ночью тихо встаёт и уходит
## в сторону горы → утро, герой просыпается, коровы нет. Любая клавиша / клик / Esc — пропустить.
## Не показывается при загрузке сохранения, в сетевой игре и в проверочных запусках (кроме --intro).
## Корова — та же модель, что в меню (Cow.glb + гладкие нормали). Время суток на время заставки подменяется
## и возвращается как было; механику сна не трогает.
const CowMesh := preload("res://scripts/cow_mesh.gd")
const COW_H := 2.0
const EVENING := 21.0
const NIGHT := 2.5
const T_DARK1 := 3.6        # первый чёрный экран (вечер → ночь)
const T_WALK := 6.2         # корова пошла
const T_DARK2 := 10.0       # второй чёрный экран (ночь → утро)
const T_WAKE := 11.4        # герой просыпается
const T_END := 13.4         # управление возвращается

var main: Node3D
var hero: CharacterBody3D
var t := 0.0
var done := false
var hour0 := 8.0
var layer: CanvasLayer
var black: ColorRect
var label: Label
var cam: Camera3D
var cow: Node3D
var anim: AnimationPlayer
var cow_k := 1.0
var fire := Vector3.ZERO
var dir := Vector3(0, 0, -1)       # в сторону горы
var cow_a := Vector3.ZERO
var cow_yaw := 0.0
var cam_a := Vector3.ZERO
var cam_look := Vector3.ZERO
var woke := false
var phase := 0
var follow_was: Node3D

func start(m: Node3D) -> void:
	main = m
	hero = m.hero
	hour0 = m.atmo.hour
	layer = CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	black = ColorRect.new()
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	black.color = Color(0.02, 0.03, 0.06, 1.0)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(black)
	label = m._hud_label("", 38)
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.modulate.a = 0.0
	layer.add_child(label)
	hero.controls_enabled = false
	# сцена: герой у костра, корова рядом ближе к горе
	fire = m.camp.fire_at
	var sp: Vector3 = m.terrain.spawn_point()
	var to_m: Vector3 = Vector3(m.terrain.SUMMIT.x - sp.x, 0, m.terrain.SUMMIT.y - sp.z)
	dir = to_m.normalized() if to_m.length() > 1.0 else Vector3(0, 0, -1)
	var hp: Vector3 = m.camp.spot(1)
	hp.y = m.terrain.height_at(hp.x, hp.z)
	var perp := Vector3(-dir.z, 0, dir.x)
	if perp.dot(hp - fire) < 0.0:
		perp = -perp
	cow_a = hp + dir * 3.4 + perp * 0.8
	cow_a.y = m.terrain.height_at(cow_a.x, cow_a.z)
	var mid := (hp + cow_a) * 0.5
	cam_a = mid + perp * 6.2 + Vector3(0, 2.1, 0) - dir * 0.8
	cam_a.y = maxf(cam_a.y, m.terrain.height_at(cam_a.x, cam_a.z) + 1.7)
	cam_look = mid + dir * 1.6 + Vector3(0, 0.7, 0)
	hero.global_position = hp + Vector3(0, 0.3, 0)
	hero.velocity = Vector3.ZERO
	hero.asleep = true
	hero.lie_yaw = atan2(-perp.x, -perp.z)
	hero.model.rotation.y = hero.lie_yaw
	hero._go_limp()
	_cow()
	cow_yaw = atan2(-perp.x, -perp.z)          # смотрит на огонь
	_place_cow(cow_a)
	cam = Camera3D.new()
	cam.fov = 52.0
	cam.far = 1500.0
	add_child(cam)
	cam.global_position = cam_a
	cam.look_at(cam_look)
	cam.current = true
	follow_was = m.atmo.follow
	m.atmo.follow = cam
	for n: Control in m.hud_own:
		n.visible = false
	m.prompt.visible = false
	m.atmo.hour = EVENING
	m.atmo._update(0.0)

func _cow() -> void:
	cow = (load("res://assets/animals/Cow.glb") as PackedScene).instantiate()
	add_child(cow)
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in cow.find_children("*", "MeshInstance3D", true, false):
		var bb := (cow.global_transform.affine_inverse() * mi.global_transform) * mi.get_aabb()
		box = bb if first else box.merge(bb)
		first = false
	cow_k = COW_H / maxf(box.size.y, 0.001)
	for mi: MeshInstance3D in cow.find_children("*", "MeshInstance3D", true, false):
		mi.mesh = CowMesh.smooth(mi.mesh)
	anim = cow.find_child("AnimationPlayer", true, false)
	if anim != null:
		for a in ["Walk", "Eating", "Idle"]:
			if anim.has_animation(a):
				anim.get_animation(a).loop_mode = Animation.LOOP_LINEAR
		anim.play("Idle")

func _place_cow(p: Vector3) -> void:
	cow.position = p
	cow.rotation.y = cow_yaw
	cow.scale = Vector3.ONE * cow_k

func _input(e: InputEvent) -> void:
	if done:
		return
	if e is InputEventKey and e.pressed and not e.echo or e is InputEventMouseButton and e.pressed:
		get_viewport().set_input_as_handled()
		_finish()

func _process(delta: float) -> void:
	if done:
		return
	# дождаться, пока уйдёт экран загрузки: заставка идёт только когда мир показан
	if get_tree().root.has_node("LoadScreen"):
		return
	t += delta
	main.hero.controls_enabled = false
	var a := 1.0                                 # чернота экрана
	var hr := EVENING
	if t < T_DARK1:
		a = 1.0 - smoothstep(0.0, 1.2, t) + smoothstep(T_DARK1 - 0.9, T_DARK1, t)
		hr = EVENING
		if t > 0.6:
			label.text = "Вечер у костра…"
			label.modulate.a = clampf(minf(t - 0.6, 2.6 - t), 0.0, 1.0)
	elif t < T_DARK2:
		hr = NIGHT
		if phase == 0:
			phase = 1
			label.modulate.a = 0.0
			cow_yaw = atan2(-(cow_a - fire).x, -(cow_a - fire).z)
			_place_cow(cow_a)
		a = 1.0 - smoothstep(T_DARK1, T_DARK1 + 1.0, t) + smoothstep(T_DARK2 - 0.9, T_DARK2, t)
		var w := t - T_WALK
		if w > -1.0:
			# поворачивается к горе, потом идёт
			cow_yaw = lerp_angle(cow_yaw, atan2(dir.x, dir.z), minf(1.0, delta * 3.0))
			if w > 0.0:
				if anim != null and anim.current_animation != "Walk":
					anim.play("Walk")
				var p := cow_a + dir * (w * 1.9)
				p.y = main.terrain.height_at(p.x, p.z)
				_place_cow(p)
			else:
				_place_cow(cow.position)
	else:
		hr = hour0
		if phase == 1:
			phase = 2
			cow.visible = false
		a = 1.0 - smoothstep(T_DARK2 + 0.2, T_DARK2 + 1.4, t)
		if t > T_WAKE and not woke:
			woke = true
			hero.asleep = false
			label.text = "Корова опять ушла!"
		if woke:
			label.modulate.a = clampf(minf((t - T_WAKE) * 1.5, T_END + 0.8 - t), 0.0, 1.0)
		if t > T_END - 1.0:
			cam.global_position = cam.global_position.lerp(hero.camera.global_position, minf(1.0, delta * 3.0))
		if t > T_END:
			_finish()
			return
	black.color.a = clampf(a, 0.0, 1.0)
	main.atmo.hour = hr
	main.atmo._update(0.0)
	# камера чуть дышит и медленно подъезжает
	var k := t * 0.05
	cam.global_position = cam_a + (cam_look - cam_a) * k * 0.3 + Vector3(sin(t * 0.4) * 0.05, sin(t * 0.3) * 0.04, 0) if t < T_END - 1.0 else cam.global_position
	if t < T_END - 1.0:
		cam.look_at(cam_look)
	if OS.has_environment("INTRO_OUT"):
		_snap()

## Для проверки: INTRO_OUT=папка — снимки в 2.5, 5.5, 8.5, 12.3 с
var shots := [2.5, 5.5, 8.5, 12.3]
func _snap() -> void:
	if shots.is_empty() or t < shots[0]:
		return
	var nm := "intro_%.1f" % shots.pop_front()
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("INTRO_OUT") + "/" + nm + ".png")
	if shots.is_empty():
		await get_tree().create_timer(1.6).timeout
		get_tree().quit()

func _finish() -> void:
	if done:
		return
	done = true
	main.atmo.hour = hour0
	main.atmo._update(0.0)
	main.atmo.follow = follow_was if follow_was != null else hero.camera
	hero.asleep = false
	hero.lie_k = 0.0
	hero.stun_t = 0.0
	hero.camera.current = true
	for n: Control in main.hud_own:
		n.visible = true
	main.prompt.visible = true
	hero.controls_enabled = true
	if cow != null:
		cow.queue_free()
	cam.queue_free()
	var tw := create_tween()
	tw.tween_property(black, "color:a", 0.0, 0.25)
	tw.parallel().tween_property(label, "modulate:a", 0.0, 0.25)
	tw.tween_callback(queue_free)
