extends Node
## Фотоаппарат (20.12.2026). Создаёт main.gd. ПКМ с фотоаппаратом в руке (survival.photo_cb) — снимок.
## Два режима (hero.selfie, переключает F или колесо мыши — hero.gd): «Камера» — снимает, куда смотришь;
## «Селфи» — герой держит фотоаппарат на вытянутой руке объективом к себе, снимок — из объектива (видно себя и друзей за спиной).
## Снимок — без интерфейса (отдельный SubViewport того же мира), со вспышкой (свет виден друзьям), щелчком затвора
## и карточкой-полароидом в углу на 2 с. Файл PNG — в ~/Pictures/Му-у-гора/ (имя с датой и временем).

const PHOTO := Vector2i(1600, 900)
const PREVIEW := Vector2i(480, 270)
const SELFIE_FOV := 80.0
const COOLDOWN := 0.8
const HIDE_LAYER := 1 << 19          # на время снимка свой герой уходит на этот слой (в обычном режиме его в кадре нет)

var main: Node3D
var hero: CharacterBody3D
var survival: Node
var last_path := ""                  # куда сохранён последний снимок
var _cd := 0.0
var _busy := false
var _layer: CanvasLayer
var _finder: Control                 # рамка видоискателя
var _mode_l: Label
var _pv_box: Control                 # превью селфи
var _pv_vp: SubViewport
var _pv_l: Label
var _pv_cam: Camera3D
var _vp: SubViewport                 # большой кадр (обновляется только в момент снимка)
var _vp_cam: Camera3D
var _flash: ColorRect
var _card: Control
var _card_tex: TextureRect
var _card_l: Label
var _card_tw: Tween
var _tip: Label                      # одна мелкая строка внизу: что нажимать (ячейки и подсказки спрятаны — main.gd)
var _pv_off := 0.0                   # сколько ещё не показывать превью селфи: на его месте полароид

func setup(m: Node3D) -> void:
	main = m
	hero = m.hero
	survival = m.survival
	survival.photo_cb = take
	_layer = CanvasLayer.new()
	_layer.layer = 4
	add_child(_layer)
	# видоискатель: уголки рамки, перекрестье, надпись режима
	_finder = Control.new()
	_finder.set_anchors_preset(Control.PRESET_FULL_RECT)
	_finder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_finder.draw.connect(_draw_finder)
	_layer.add_child(_finder)
	_mode_l = Label.new()
	_mode_l.add_theme_font_size_override("font_size", 26)
	_mode_l.add_theme_color_override("font_color", Color(1.0, 0.62, 0.56))
	_mode_l.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.08))
	_mode_l.add_theme_constant_override("outline_size", 8)
	_finder.add_child(_mode_l)
	# превью селфи: маленький экран в рамке справа
	_pv_vp = SubViewport.new()
	_pv_vp.size = PREVIEW
	_pv_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_pv_vp.msaa_3d = Viewport.MSAA_2X
	_pv_vp.audio_listener_enable_3d = false
	add_child(_pv_vp)
	_pv_cam = Camera3D.new()
	_pv_cam.fov = SELFIE_FOV
	_pv_cam.near = 0.03
	_pv_cam.far = 4000.0
	_pv_vp.add_child(_pv_cam)
	_pv_cam.current = true
	_pv_box = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.13, 0.12, 0.14)
	sb.set_corner_radius_all(14)
	sb.set_content_margin_all(10)
	sb.content_margin_top = 38
	sb.border_color = Color(0.38, 0.70, 0.68)
	sb.set_border_width_all(4)
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 10
	_pv_box.add_theme_stylebox_override("panel", sb)
	_pv_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_pv_box)
	var pv := TextureRect.new()
	pv.texture = _pv_vp.get_texture()
	pv.custom_minimum_size = Vector2(PREVIEW)
	pv.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_pv_box.add_child(pv)
	_pv_l = Label.new()
	_pv_l.text = "● REC"
	_pv_l.add_theme_font_size_override("font_size", 22)
	_pv_l.add_theme_color_override("font_color", Color(1.0, 0.55, 0.5))
	_layer.add_child(_pv_l)
	_pv_box.visible = false
	# большой кадр
	_vp = SubViewport.new()
	_vp.size = PHOTO
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.audio_listener_enable_3d = false
	add_child(_vp)
	_vp_cam = Camera3D.new()
	_vp_cam.near = 0.04
	_vp_cam.far = 9000.0
	_vp.add_child(_vp_cam)
	_vp_cam.current = true
	# вспышка у себя на экране
	_flash = ColorRect.new()
	_flash.color = Color(1, 1, 1, 0)
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_flash)
	# карточка-полароид
	_card = PanelContainer.new()
	var cs := StyleBoxFlat.new()
	cs.bg_color = Color(0.98, 0.97, 0.93)
	cs.set_corner_radius_all(4)
	cs.content_margin_left = 12
	cs.content_margin_right = 12
	cs.content_margin_top = 12
	cs.content_margin_bottom = 8
	cs.shadow_color = Color(0, 0, 0, 0.4)
	cs.shadow_size = 14
	cs.shadow_offset = Vector2(4, 6)
	_card.add_theme_stylebox_override("panel", cs)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	_card.add_child(col)
	_card_tex = TextureRect.new()
	_card_tex.custom_minimum_size = Vector2(320, 180)
	_card_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_card_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	col.add_child(_card_tex)
	_card_l = Label.new()
	_card_l.add_theme_font_size_override("font_size", 20)
	_card_l.add_theme_color_override("font_color", Color(0.25, 0.22, 0.24))
	_card_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_card_l)
	_card.visible = false
	_layer.add_child(_card)
	# пока фотоаппарат в руке, ячейки и подсказки спрятаны — остаётся одна мелкая строка (замечания 20.12.2026)
	_tip = Label.new()
	_tip.text = _tip_text()
	_tip.add_theme_font_override("font", preload("res://scripts/paper_ui.gd").font(600))
	_tip.add_theme_font_size_override("font_size", 20)
	_tip.add_theme_color_override("font_color", Color(1, 1, 1, 0.92))
	_tip.add_theme_color_override("font_outline_color", Color(0.04, 0.05, 0.1, 0.75))
	_tip.add_theme_constant_override("outline_size", 7)
	_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip.modulate.a = 0.0
	_layer.add_child(_tip)

## Фотоаппарат сейчас в руке и им можно пользоваться.
func active() -> bool:
	return hero != null and survival != null and survival.held_id() == "camera" and hero.holding and not hero.limp() \
		and not hero.dead and hero.carrying == null and not main.sleeping

func _process(delta: float) -> void:
	_cd = maxf(0.0, _cd - delta)
	var on := active()
	var sz := _finder.get_viewport_rect().size
	_finder.visible = on and not hero.selfie
	_mode_l.text = "● REC"
	_mode_l.position = Vector2(sz.x * 0.5 - _mode_l.size.x * 0.5, sz.y * 0.13 - 44)
	_finder.queue_redraw()
	var k := sz.y / 900.0
	_tip.text = _tip_text()
	_tip.add_theme_font_size_override("font_size", int(20 * k))
	_tip.size = Vector2(sz.x, 30 * k)
	_tip.position = Vector2(0, sz.y - 46 * k)
	_tip.modulate.a = move_toward(_tip.modulate.a, 1.0 if on else 0.0, delta * 7.0)
	_pv_off = maxf(0.0, _pv_off - delta)
	var sv: bool = on and hero.selfie
	_pv_box.visible = sv and _pv_off <= 0.0
	_pv_l.visible = _pv_box.visible
	_pv_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if sv else SubViewport.UPDATE_DISABLED
	if sv:
		_pv_cam.global_transform = hero.selfie_xf()
		var bs := _pv_box.get_combined_minimum_size()
		_pv_box.position = Vector2(sz.x - bs.x - 36, sz.y * 0.42 - bs.y * 0.5)
		_pv_l.position = _pv_box.position + Vector2(16, 5)

func _draw_finder() -> void:
	var sz := _finder.size
	var r := Rect2(sz * Vector2(0.14, 0.13), sz * Vector2(0.72, 0.47))   # выше подсказок и ячеек
	var c := Color(1, 1, 1, 0.85)
	var L := minf(sz.x, sz.y) * 0.07
	var w := 4.0
	for k in 4:
		var p := r.position + Vector2(r.size.x * float(k % 2), r.size.y * float(k / 2))
		var dx := 1.0 if k % 2 == 0 else -1.0
		var dy := 1.0 if k / 2 == 0 else -1.0
		_finder.draw_line(p, p + Vector2(L * dx, 0), c, w)
		_finder.draw_line(p, p + Vector2(0, L * dy), c, w)
	var m := sz * 0.5                  # перекрестье — там же, где прицел
	_finder.draw_arc(m, 22.0, 0.0, TAU, 32, Color(1, 1, 1, 0.55), 2.0)
	_finder.draw_line(m - Vector2(34, 0), m - Vector2(26, 0), Color(1, 1, 1, 0.55), 2.0)
	_finder.draw_line(m + Vector2(26, 0), m + Vector2(34, 0), Color(1, 1, 1, 0.55), 2.0)

## ПКМ: сфотографировать.
func take() -> void:
	if _busy or _cd > 0.0 or not active():
		return
	_busy = true
	_cd = COOLDOWN
	var selfie: bool = hero.selfie
	if selfie:
		_vp_cam.global_transform = hero.selfie_xf()
		_vp_cam.fov = SELFIE_FOV
		_vp_cam.cull_mask = 0xFFFFF
	else:
		_vp_cam.global_transform = hero.camera.global_transform
		_vp_cam.fov = hero.camera.fov
		_vp_cam.cull_mask = hero.camera.cull_mask & ~HIDE_LAYER
	# в обычном режиме себя (руку с фотоаппаратом) в кадре нет
	# таблички с именами над игроками и куклами («Бот», «Старая версия») в снимок не попадают
	var tags := {}
	for n: Node in get_tree().get_nodes_in_group("nametag"):
		if n is Node3D and n.visible:
			tags[n] = true
			n.visible = false
	for n: Node in main.find_children("*", "Label3D", true, false):
		if n.get_parent() is CharacterBody3D and n.visible:
			tags[n] = true
			n.visible = false
	var saved := {}
	if not selfie:
		for n: Node in hero.find_children("*", "VisualInstance3D", true, false):
			var vi := n as VisualInstance3D
			saved[vi] = vi.layers
			vi.layers = HIDE_LAYER
	var fpos: Vector3 = _vp_cam.global_position + _vp_cam.global_basis * Vector3(0, 0.05, -0.15)
	flash_fx(main, fpos, 2.2 if selfie else 3.5)
	if Net.active and Net.order.size() > 1:
		Net.send_event("it_flash", fpos)
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	for vi: VisualInstance3D in saved:
		if is_instance_valid(vi):
			vi.layers = saved[vi]
	for n: Node3D in tags:
		if is_instance_valid(n):
			n.visible = true
	var img := _vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	# у себя — белый экран вспышки
	var tw := create_tween()
	_flash.color.a = 0.92
	tw.tween_property(_flash, "color:a", 0.0, 0.35).set_ease(Tween.EASE_OUT)
	last_path = _save(img)
	_show_card(img, selfie)
	_busy = false

## Сохранить PNG в ~/Pictures/Му-у-гора/ (в фоне). Возвращает путь.
func _save(img: Image) -> String:
	var dir := OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
	if dir == "":
		dir = OS.get_user_data_dir()
	dir = dir.path_join("Му-у-гора")
	DirAccess.make_dir_recursive_absolute(dir)
	var d := Time.get_datetime_dict_from_system()
	var nm := "Му-у-гора %04d-%02d-%02d %02d-%02d-%02d" % [d.year, d.month, d.day, d.hour, d.minute, d.second]
	var path := dir.path_join(nm + ".png")
	var k := 2
	while FileAccess.file_exists(path):
		path = dir.path_join("%s (%d).png" % [nm, k])
		k += 1
	WorkerThreadPool.add_task(func() -> void:
		var err := img.save_png(path)
		if err != OK:
			push_warning("Фото не сохранилось: %s (%d)" % [path, err]))
	print("ФОТО ", path)
	return path

## Селфи: полароид вылетает на место превью (превью прячется на это время), иначе — слева.
func _show_card(img: Image, selfie := false) -> void:
	var small := img.duplicate() as Image
	small.resize(480, 270, Image.INTERPOLATE_BILINEAR)
	_card_tex.texture = ImageTexture.create_from_image(small)
	var d := Time.get_datetime_dict_from_system()
	_card_l.text = "Му-у-гора · %02d:%02d" % [d.hour, d.minute]
	_card.visible = true
	_card.reset_size()
	var sz := _finder.get_viewport_rect().size
	var cs := _card.get_combined_minimum_size()
	_card.pivot_offset = cs * 0.5
	var to := Vector2(40, sz.y * 0.40 - cs.y * 0.5)
	_card.position = Vector2(-cs.x - 40, to.y + 60)
	_card.rotation = -0.35
	if selfie:
		var bs := _pv_box.get_combined_minimum_size()
		var pc := Vector2(sz.x - bs.x * 0.5 - 36, sz.y * 0.42)     # середина превью
		to = pc - cs * 0.5
		_card.position = Vector2(sz.x + 40, to.y + 60)
		_card.rotation = 0.35
		_pv_off = 0.35 + 2.0 + 0.3
	_card.modulate.a = 1.0
	if _card_tw:
		_card_tw.kill()
	_card_tw = create_tween()
	_card_tw.tween_property(_card, "position", to, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_card_tw.parallel().tween_property(_card, "rotation", 0.05, 0.35)
	_card_tw.tween_interval(2.0)
	_card_tw.tween_property(_card, "modulate:a", 0.0, 0.3)
	_card_tw.tween_callback(func() -> void: _card.visible = false)

# ---------- вспышка и щелчок: у себя и у друзей ----------
## Короткий свет вспышки и звук затвора в точке.
static func flash_fx(parent: Node, at: Vector3, power := 3.5) -> void:
	var lt := OmniLight3D.new()
	lt.light_color = Color(1.0, 0.98, 0.94)
	lt.light_energy = power
	lt.omni_range = 9.0
	lt.omni_attenuation = 0.9
	lt.shadow_enabled = false
	parent.add_child(lt)
	lt.global_position = at
	var snd := AudioStreamPlayer3D.new()
	snd.stream = click()
	snd.bus = &"Sfx"
	snd.unit_size = 3.0
	snd.max_distance = 30.0
	snd.volume_db = -2.0
	lt.add_child(snd)
	snd.play()
	var tw := lt.create_tween()
	tw.tween_interval(0.06)
	tw.tween_property(lt, "light_energy", 0.0, 0.22)
	tw.tween_interval(0.25)
	tw.tween_callback(lt.queue_free)

## Щелчок затвора: «чик-чак» из двух коротких щелчков (собран в коде, без файлов).
static func click() -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * 0.2)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var lp := 0.0
	for i in n:
		var t := float(i) / rate
		var v := 0.0
		for c in [[0.0, 1.0, 2300.0], [0.075, 0.75, 1600.0]]:
			var u: float = t - c[0]
			if u >= 0.0:
				var e := exp(-u * 260.0)
				v += c[1] * (rng.randf_range(-1.0, 1.0) * 0.55 * e + sin(TAU * c[2] * u) * 0.5 * exp(-u * 420.0))
		lp = lerpf(lp, v, 0.55)          # чуть глуше, чтобы не резало уши
		data.encode_s16(i * 2, int(clampf(lp * 0.85, -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	return w

## «ПКМ — фото · F — селфи» — клавиши из настроек.
func _tip_text() -> String:
	var K := preload("res://scripts/keys.gd")
	return K.name("use") + " — фото  ·  " + K.name("selfie") + " — " + ("обычная камера" if hero != null and hero.selfie else "селфи")
