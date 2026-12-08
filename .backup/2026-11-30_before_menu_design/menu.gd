extends Node3D
## Главное меню: Играть, Настройки, Инфо. Фон — scripts/menu_world.gd.
## Проверочные запуски (с любыми --ключами) идут сразу в игру; меню при этом — только с --menu.

const Cfg := preload("res://scripts/settings.gd")
const World := preload("res://scripts/menu_world.gd")
const GAME := "res://scenes/main.tscn"
const TEST_ENV := ["BENCH", "PASSTEST", "WALKTEST", "CAVETEST", "COWPOSE", "KT"]

const INFO := [
	["Об игре", "Зорька опять ушла. На этот раз — на самую вершину огромной горы.\n\nТы — парень с ведром на голове. Впереди Снежный лес, Царство льда и много холода. Береги тепло, ищи ветки, ночуй у огня и верни корову домой.\n\nКаждая игра — новая гора."],
	["О нас", "Здесь скоро будет рассказ о нас."],
	["Спасибо", "Игра сделана на движке Godot Engine.\nМодели — Quaternius.\nЗвуки шагов — Kenney."],
]

const CREAM := Color(1.0, 0.96, 0.86)
const BROWN := Color(0.27, 0.16, 0.09)
const WOOD := Color(0.69, 0.46, 0.27)
const GOLD := Color(1.0, 0.78, 0.25)

var world: Node3D
var ui: Control
var main_box: Control
var panels := {}
var open_panel := ""
var buttons := {}
var bold: FontVariation
var letters: Array[Label] = []
var fade: ColorRect
var fade_label: Label
var starting := false
var t := 0.0

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var menu_test := "--menu" in args
	var skip := not args.is_empty() and not menu_test
	for e in TEST_ENV:
		skip = skip or OS.has_environment(e)
	Cfg.ensure_bus()
	if skip:
		get_tree().change_scene_to_file.call_deferred(GAME)
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Cfg.load_file()
	Cfg.apply_sound()
	if not menu_test:
		Cfg.apply_video(get_window())
	world = World.new()
	add_child(world)
	var t0 := Time.get_ticks_msec()
	world.setup()
	if menu_test:
		print("фон собран за ", Time.get_ticks_msec() - t0, " мс")
	_sound()
	_build_ui()
	get_viewport().size_changed.connect(_fit)
	_fit()
	if menu_test:
		_test(args)

func _sound() -> void:
	for q in [["music_day", -18.0, "Music"], ["wind_loop", -26.0, "Master"]]:
		var s: AudioStreamOggVorbis = load("res://assets/sounds/%s.ogg" % q[0]).duplicate()
		s.loop = true
		var p := AudioStreamPlayer.new()
		p.stream = s
		p.volume_db = q[1]
		p.bus = q[2]
		add_child(p)
		p.play()

# ---------- внешний вид ----------
func _style(bg: Color, border: Color, bottom := 8) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_corner_radius_all(20)
	s.set_border_width_all(4)
	s.border_width_bottom = bottom
	s.content_margin_left = 26
	s.content_margin_right = 26
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	s.anti_aliasing = true
	return s

func _button(text: String, size: Vector2, font: int, on: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = size
	b.add_theme_font_override("font", bold)
	b.add_theme_font_size_override("font_size", font)
	for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(st, CREAM if st == "font_color" else BROWN)
	b.add_theme_stylebox_override("normal", _style(WOOD, BROWN))
	b.add_theme_stylebox_override("hover", _style(GOLD, BROWN))
	b.add_theme_stylebox_override("focus", _style(GOLD, BROWN))
	var pr := _style(GOLD.darkened(0.12), BROWN, 4)
	pr.content_margin_top = 12
	b.add_theme_stylebox_override("pressed", pr)
	b.pressed.connect(on)
	b.mouse_entered.connect(b.grab_focus)
	b.resized.connect(func() -> void: b.pivot_offset = b.size * 0.5)
	b.focus_entered.connect(func() -> void: create_tween().tween_property(b, "scale", Vector2.ONE * 1.05, 0.1))
	b.focus_exited.connect(func() -> void: create_tween().tween_property(b, "scale", Vector2.ONE, 0.1))
	return b

func _label(text: String, size: int, col := BROWN, strong := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if strong:
		l.add_theme_font_override("font", bold)
	return l

func _build_ui() -> void:
	bold = FontVariation.new()
	bold.base_font = ThemeDB.fallback_font
	bold.variation_embolden = 0.9
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	ui = Control.new()
	layer.add_child(ui)
	main_box = Control.new()
	main_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	main_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(main_box)
	_title("Му-у-гора", Vector2(96, 84), 108, CREAM)
	_title("найди корову", Vector2(100, 212), 70, GOLD)
	var box := VBoxContainer.new()
	box.position = Vector2(100, 400)
	box.add_theme_constant_override("separation", 22)
	main_box.add_child(box)
	for q in [["Играть", _play], ["Настройки", _show.bind("Настройки")], ["Инфо", _show.bind("Инфо")]]:
		var b := _button(q[0], Vector2(340, 92), 40, q[1])
		buttons[q[0]] = b
		box.add_child(b)
	_settings_panel()
	_info_panel()
	fade = ColorRect.new()
	fade.color = Color(0.06, 0.08, 0.13, 0.0)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(fade)
	fade_label = _label("Идём искать Зорьку…", 44, CREAM, true)
	fade_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fade_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	fade_label.modulate.a = 0.0
	ui.add_child(fade_label)
	buttons["Играть"].grab_focus()

## Буквы отдельно: слегка подпрыгивают, будто идут следом за коровой.
func _title(text: String, at: Vector2, size: int, col: Color) -> void:
	var x := at.x
	for ch in text:
		var w := bold.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		if ch != " ":
			var l := _label(ch, size, col, true)
			l.add_theme_color_override("font_outline_color", BROWN)
			l.add_theme_constant_override("outline_size", int(size * 0.26))
			l.position = Vector2(x, at.y)
			l.pivot_offset = Vector2(w * 0.5, size)
			l.set_meta("y", at.y)
			main_box.add_child(l)
			letters.append(l)
		x += w + size * 0.045

func _panel(name: String) -> VBoxContainer:
	var root := CenterContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.visible = false
	ui.add_child(root)
	var pc := PanelContainer.new()
	var st := _style(CREAM, BROWN, 12)
	st.set_corner_radius_all(32)
	st.set_content_margin_all(40)
	pc.add_theme_stylebox_override("panel", st)
	pc.custom_minimum_size = Vector2(860, 640)
	root.add_child(pc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 24)
	pc.add_child(v)
	var head := _label(name, 50, BROWN, true)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(head)
	panels[name] = root
	return v

func _close_button(v: VBoxContainer, name: String) -> void:
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sp)
	var b := _button("Назад", Vector2(260, 72), 32, _hide)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(b)
	buttons["close " + name] = b

func _row(v: VBoxContainer, text: String) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.custom_minimum_size.y = 62
	v.add_child(r)
	var l := _label(text, 30)
	l.custom_minimum_size.x = 410
	r.add_child(l)
	return r

func _slider(v: VBoxContainer, text: String, lo: float, hi: float, val: float, on: Callable) -> void:
	var r := _row(v, text)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 0.05
	s.value = val
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var img := Image.create(36, 36, false, Image.FORMAT_RGBA8)
	for y in 36:
		for x in 36:
			var d := Vector2(x - 17.5, y - 17.5).length()
			var c := GOLD if d < 12.5 else BROWN
			img.set_pixel(x, y, Color(c, clampf(17.0 - d, 0.0, 1.0)))
	var knob := ImageTexture.create_from_image(img)
	for k in ["grabber", "grabber_highlight"]:
		s.add_theme_icon_override(k, knob)
	for k in [["slider", BROWN.lerp(CREAM, 0.6)], ["grabber_area", WOOD], ["grabber_area_highlight", WOOD]]:
		var st := StyleBoxFlat.new()
		st.bg_color = k[1]
		st.set_corner_radius_all(7)
		st.content_margin_top = 7
		st.content_margin_bottom = 7
		s.add_theme_stylebox_override(k[0], st)
	r.add_child(s)
	var pct := _label("", 28)
	pct.custom_minimum_size.x = 100
	pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pct.text = "%d%%" % roundi(val * 100)
	r.add_child(pct)
	s.value_changed.connect(func(x: float) -> void:
		pct.text = "%d%%" % roundi(x * 100)
		on.call(x))
	s.drag_ended.connect(func(_c: bool) -> void: Cfg.save_file())

func _settings_panel() -> void:
	var v := _panel("Настройки")
	_slider(v, "Громкость", 0, 1, Cfg.master, func(x: float) -> void:
		Cfg.master = x
		Cfg.apply_sound())
	_slider(v, "Музыка", 0, 1, Cfg.music, func(x: float) -> void:
		Cfg.music = x
		Cfg.apply_sound())
	_slider(v, "Чувствительность мыши", 0.3, 2.5, Cfg.mouse, func(x: float) -> void: Cfg.mouse = x)
	var names := ["Быстрая", "Обычная", "Красивая"]
	var r := _row(v, "Графика")
	var q := _button(names[Cfg.quality], Vector2(260, 62), 28, func() -> void: pass)
	q.pressed.connect(func() -> void:
		Cfg.quality = (Cfg.quality + 1) % names.size()
		q.text = names[Cfg.quality]
		Cfg.apply_video(get_window())
		Cfg.save_file())
	r.add_child(q)
	r = _row(v, "Во весь экран")
	var f := _button("Да" if Cfg.fullscreen else "Нет", Vector2(260, 62), 28, func() -> void: pass)
	f.pressed.connect(func() -> void:
		Cfg.fullscreen = not Cfg.fullscreen
		f.text = "Да" if Cfg.fullscreen else "Нет"
		Cfg.apply_video(get_window())
		Cfg.save_file())
	r.add_child(f)
	_close_button(v, "Настройки")

func _info_panel() -> void:
	var v := _panel("Инфо")
	var tabs := HBoxContainer.new()
	tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	tabs.add_theme_constant_override("separation", 18)
	v.add_child(tabs)
	var body := _label(INFO[0][1], 28)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size = Vector2(780, 290)
	var list: Array[Button] = []
	for i in INFO.size():
		var b := _button(INFO[i][0], Vector2(220, 60), 28, func() -> void: pass)
		list.append(b)
		b.pressed.connect(func() -> void:
			body.text = INFO[i][1]
			_mark(list, i))
		tabs.add_child(b)
	_mark(list, 0)
	v.add_child(body)
	_close_button(v, "Инфо")

func _mark(list: Array[Button], on: int) -> void:
	for i in list.size():
		list[i].add_theme_stylebox_override("normal", _style(GOLD if i == on else WOOD, BROWN))
		list[i].add_theme_color_override("font_color", BROWN if i == on else CREAM)

# ---------- действия ----------
func _show(name: String) -> void:
	if starting:
		return
	open_panel = name
	main_box.visible = false
	panels[name].visible = true
	buttons["close " + name].grab_focus()

func _hide() -> void:
	if open_panel == "":
		return
	Cfg.save_file()
	panels[open_panel].visible = false
	main_box.visible = true
	buttons[open_panel].grab_focus()
	open_panel = ""

func _play() -> void:
	if starting:
		return
	starting = true
	var tw := create_tween().set_parallel()
	tw.tween_property(fade, "color:a", 1.0, 0.5)
	tw.tween_property(fade_label, "modulate:a", 1.0, 0.5)
	await tw.finished
	ResourceLoader.load_threaded_request(GAME)
	while ResourceLoader.load_threaded_get_status(GAME) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	get_tree().change_scene_to_packed(ResourceLoader.load_threaded_get(GAME))

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_hide()

## Всё нарисовано под высоту 900 — на большом экране просто растягиваем.
func _fit() -> void:
	var vp := get_viewport().get_visible_rect().size
	var k := minf(vp.y / 900.0, vp.x / 1200.0)
	ui.scale = Vector2.ONE * k
	ui.size = vp / k

func _process(delta: float) -> void:
	t += delta
	for i in letters.size():
		var l := letters[i]
		var w := sin(t * 2.2 - i * 0.55)
		l.position.y = float(l.get_meta("y")) - maxf(w, 0.0) * 7.0
		l.rotation = w * 0.025

# ---------- проверка: --menu [--panel=Инфо] [--cow=0.3] [--menushot=файл] [--press=Играть] ----------
func _test(args: PackedStringArray) -> void:
	var shot := ""
	for a in args:
		if a.begins_with("--panel="):
			_show(a.substr(8))
		if a.begins_with("--cow="):
			world.jump(a.substr(6).to_float())
		if a.begins_with("--menushot="):
			shot = a.substr(11)
		if a.begins_with("--press="):
			get_tree().create_timer(1.0).timeout.connect(buttons[a.substr(8)].pressed.emit)
	if shot != "":
		await get_tree().create_timer(2.5).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(shot)
		print("fps ", Engine.get_frames_per_second())
		get_tree().quit()
