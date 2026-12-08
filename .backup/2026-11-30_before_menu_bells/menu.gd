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
	["Спасибо", "Игра сделана на движке Godot Engine.\nМодели — Quaternius.\nЗвуки шагов — Kenney.\nШрифт — Rubik."],
]

const GLASS := preload("res://scripts/menu_glass.gdshader")
const FONT := preload("res://assets/fonts/Rubik.ttf")
const PAD := 30.0                               # поля пластины под тень
const WHITE := Color(1, 1, 1)
const SOFT := Color(1, 1, 1, 0.72)
const INK := Color(0.16, 0.09, 0.04)
const SUN := Color(1.0, 0.72, 0.26)
const SUN2 := Color(1.0, 0.56, 0.2)

var world: Node3D
var ui: Control
var main_box: Control
var panels := {}
var open_panel := ""
var buttons := {}
var fonts := {}
var fade: ColorRect
var fade_label: Label
var starting := false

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
func _font(weight: int) -> FontVariation:
	if not fonts.has(weight):
		var f := FontVariation.new()
		f.base_font = FONT
		f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
		fonts[weight] = f
	return fonts[weight]

func _label(text: String, size: int, weight := 400, col := WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", _font(weight))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l

## Пластина под элементом (стекло или цвет); растягивается вместе с ним.
func _plate(under: Control, radius: float, top: Color, bottom: Color, hot: Color, shadow := 0.28, rim := 0.3) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = GLASS
	m.set_shader_parameter("pad", PAD)
	m.set_shader_parameter("radius", radius)
	m.set_shader_parameter("top", top)
	m.set_shader_parameter("bottom", bottom)
	m.set_shader_parameter("hot", hot)
	m.set_shader_parameter("shadow", shadow)
	m.set_shader_parameter("rim", rim)
	var r := ColorRect.new()
	r.material = m
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.show_behind_parent = true
	under.add_child(r, false, Node.INTERNAL_MODE_FRONT)
	var fit := func() -> void:
		r.position = -Vector2.ONE * PAD
		r.size = under.size + Vector2.ONE * PAD * 2.0
		m.set_shader_parameter("size", r.size)
		under.pivot_offset = under.size * 0.5
	under.resized.connect(fit)
	fit.call()
	return m

## main — главная (тёплая), иначе стеклянная. icon: play, sliders, info или "".
func _button(text: String, size: Vector2, font: int, on: Callable, main := false, icon := "") -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = size
	b.add_theme_font_override("font", _font(600 if main else 500))
	b.add_theme_font_size_override("font_size", font)
	var col := INK if main else WHITE
	for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(st, col)
	var empty := StyleBoxEmpty.new()
	if icon != "":
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		empty.content_margin_left = 78
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(st, empty)
	var m: ShaderMaterial
	if main:
		m = _plate(b, size.y * 0.5, SUN, SUN2, Color(1.0, 0.8, 0.42), 0.4, 0.22)
	else:
		m = _plate(b, size.y * 0.5, Color(0.1, 0.17, 0.2, 0.42), Color(0.06, 0.12, 0.15, 0.5), Color(1, 1, 1, 0.34), 0.22, 0.22)
	if icon != "":
		b.draw.connect(_icon.bind(b, icon, col))
	b.pressed.connect(on)
	b.mouse_entered.connect(b.grab_focus)
	var go := func(k: float) -> void:
		var tw := b.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(m, "shader_parameter/hover", k, 0.18)
		tw.tween_property(b, "scale", Vector2.ONE * (1.0 + 0.03 * k), 0.18)
	m.set_shader_parameter("hover", 0.0)
	b.focus_entered.connect(go.bind(1.0))
	b.focus_exited.connect(go.bind(0.0))
	return b

func _icon(b: Button, icon: String, col: Color) -> void:
	var c := Vector2(48, b.size.y * 0.5)
	match icon:
		"play":
			var pts := PackedVector2Array([c + Vector2(-7, -11), c + Vector2(12, 0), c + Vector2(-7, 11)])
			b.draw_colored_polygon(pts, col)
			pts.append(pts[0])
			b.draw_polyline(pts, col, 4.0, true)
			for q in 3:
				b.draw_circle(pts[q], 2.0, col, true, -1.0, true)
		"sliders":
			for q in [[-8, 5], [0, -5], [8, 2]]:
				b.draw_line(c + Vector2(-12, q[0]), c + Vector2(12, q[0]), Color(col, 0.75), 2.2, true)
				b.draw_circle(c + Vector2(q[1], q[0]), 4.0, col, true, -1.0, true)
		"info":
			b.draw_arc(c, 11.5, 0, TAU, 48, col, 2.2, true)
			b.draw_circle(c + Vector2(0, -5), 1.8, col, true, -1.0, true)
			b.draw_line(c + Vector2(0, -0.5), c + Vector2(0, 6), col, 2.6, true)

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	ui = Control.new()
	layer.add_child(ui)
	# мягкая тень слева, чтобы буквы читались на любом фоне
	var gr := Gradient.new()
	gr.set_color(0, Color(0.03, 0.09, 0.13, 0.42))
	gr.set_color(1, Color(0.03, 0.09, 0.13, 0.0))
	gr.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
	var gt := GradientTexture2D.new()
	gt.gradient = gr
	var shade := TextureRect.new()
	shade.texture = gt
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.anchor_right = 0.62
	shade.anchor_bottom = 1.0
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(shade)
	main_box = Control.new()
	main_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	main_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(main_box)
	var title := _label("Му-у-гора", 124, 800)
	title.add_theme_color_override("font_shadow_color", Color(0.02, 0.06, 0.1, 0.1))
	title.add_theme_constant_override("shadow_offset_y", 3)
	title.add_theme_constant_override("shadow_offset_x", 0)
	title.add_theme_constant_override("shadow_outline_size", 22)
	title.position = Vector2(92, 150)
	main_box.add_child(title)
	var sub := _label("найди корову", 42, 500, SUN)
	sub.add_theme_color_override("font_shadow_color", Color(0.02, 0.06, 0.1, 0.18))
	sub.add_theme_constant_override("shadow_offset_y", 2)
	sub.add_theme_constant_override("shadow_offset_x", 0)
	sub.add_theme_constant_override("shadow_outline_size", 10)
	sub.position = Vector2(100, 290)
	main_box.add_child(sub)
	var box := VBoxContainer.new()
	box.position = Vector2(98, 420)
	box.add_theme_constant_override("separation", 18)
	main_box.add_child(box)
	var i := 0
	for q in [["Играть", _play, "play"], ["Настройки", _show.bind("Настройки"), "sliders"], ["Инфо", _show.bind("Инфо"), "info"]]:
		var b := _button(q[0], Vector2(320, 82 if i == 0 else 70), 32 if i == 0 else 27, q[1], i == 0, q[2])
		buttons[q[0]] = b
		box.add_child(b)
		i += 1
	# появление
	for q in [[title, 0.1], [sub, 0.25], [box, 0.4]]:
		var y: float = q[0].position.y
		q[0].modulate.a = 0.0
		q[0].position.y = y + 24
		var tw := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(q[0], "modulate:a", 1.0, 0.7).set_delay(q[1])
		tw.tween_property(q[0], "position:y", y, 0.7).set_delay(q[1])
	_settings_panel()
	_info_panel()
	fade = ColorRect.new()
	fade.color = Color(0.05, 0.09, 0.13, 0.0)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(fade)
	fade_label = _label("Идём искать Зорьку…", 38, 500)
	fade_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fade_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	fade_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_label.modulate.a = 0.0
	ui.add_child(fade_label)
	buttons["Играть"].grab_focus()

func _panel(name: String) -> VBoxContainer:
	var root := CenterContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.visible = false
	ui.add_child(root)
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	pc.custom_minimum_size = Vector2(900, 660)
	root.add_child(pc)
	var back := Control.new()      # пластина живёт тут: внутри контейнера её бы обрезало полями
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.add_child(back)
	_plate(back, 40.0, Color(0.09, 0.15, 0.19, 0.78), Color(0.05, 0.1, 0.13, 0.84), WHITE, 0.4, 0.2)
	var mc := MarginContainer.new()
	for k in ["left", "right"]:
		mc.add_theme_constant_override("margin_" + k, 58)
	for k in ["top", "bottom"]:
		mc.add_theme_constant_override("margin_" + k, 46)
	pc.add_child(mc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	mc.add_child(v)
	v.add_child(_label(name, 46, 700))
	var gap := Control.new()
	gap.custom_minimum_size.y = 8
	v.add_child(gap)
	panels[name] = root
	return v

func _close_button(v: VBoxContainer, name: String) -> void:
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sp)
	var b := _button("Назад", Vector2(200, 62), 26, _hide, true)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.add_child(b)
	buttons["close " + name] = b

func _row(v: VBoxContainer, text: String) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.custom_minimum_size.y = 62
	v.add_child(r)
	var l := _label(text, 27)
	l.custom_minimum_size.x = 350
	r.add_child(l)
	return r

func _dot(d: int) -> ImageTexture:
	var img := Image.create(d, d, false, Image.FORMAT_RGBA8)
	var c := (d - 1) * 0.5
	for y in d:
		for x in d:
			img.set_pixel(x, y, Color(1, 1, 1, clampf(c - Vector2(x - c, y - c).length(), 0.0, 1.0)))
	return ImageTexture.create_from_image(img)

func _flat(col: Color, radius: int, h := 0.0) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = col
	st.set_corner_radius_all(radius)
	st.corner_detail = 12
	st.content_margin_top = h
	st.content_margin_bottom = h
	return st

func _slider(v: VBoxContainer, text: String, lo: float, hi: float, val: float, on: Callable) -> void:
	var r := _row(v, text)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 0.05
	s.value = val
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for k in ["grabber", "grabber_highlight"]:
		s.add_theme_icon_override(k, _dot(26 if k == "grabber" else 30))
	for k in [["slider", Color(1, 1, 1, 0.18)], ["grabber_area", SUN], ["grabber_area_highlight", SUN]]:
		s.add_theme_stylebox_override(k[0], _flat(k[1], 4, 4))
	r.add_child(s)
	var pct := _label("%d%%" % roundi(val * 100), 24, 400, SOFT)
	pct.custom_minimum_size.x = 92
	pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	r.add_child(pct)
	s.value_changed.connect(func(x: float) -> void:
		pct.text = "%d%%" % roundi(x * 100)
		on.call(x))
	s.drag_ended.connect(func(_c: bool) -> void: Cfg.save_file())

## Переключатель из нескольких вариантов в одной полоске.
func _segments(names: Array, cur: int, w: float, on: Callable) -> PanelContainer:
	var pc := PanelContainer.new()
	var st := _flat(Color(1, 1, 1, 0.1), 26)
	st.set_content_margin_all(5)
	pc.add_theme_stylebox_override("panel", st)
	pc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pc.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	pc.add_child(h)
	var list: Array[Button] = []
	for i in names.size():
		var b := Button.new()
		b.text = names[i]
		b.custom_minimum_size = Vector2(w, 42)
		b.add_theme_font_override("font", _font(500))
		b.add_theme_font_size_override("font_size", 22)
		b.add_theme_stylebox_override("focus", _ring())
		list.append(b)
		h.add_child(b)
		b.pressed.connect(func() -> void:
			_mark(list, i)
			on.call(i))
	_mark(list, cur)
	return pc

func _ring() -> StyleBoxFlat:
	var st := _flat(Color(1, 1, 1, 0), 21)
	st.draw_center = false
	st.border_color = Color(1, 1, 1, 0.5)
	st.set_border_width_all(2)
	return st

func _mark(list: Array[Button], on: int) -> void:
	for i in list.size():
		var b := list[i]
		for st in ["normal", "hover", "pressed", "hover_pressed"]:
			b.add_theme_stylebox_override(st, _flat(SUN if i == on else Color(1, 1, 1, 0.0 if st == "normal" else 0.12), 21))
		for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			b.add_theme_color_override(st, INK if i == on else WHITE)

func _settings_panel() -> void:
	var v := _panel("Настройки")
	_slider(v, "Громкость", 0, 1, Cfg.master, func(x: float) -> void:
		Cfg.master = x
		Cfg.apply_sound())
	_slider(v, "Музыка", 0, 1, Cfg.music, func(x: float) -> void:
		Cfg.music = x
		Cfg.apply_sound())
	_slider(v, "Чувствительность мыши", 0.3, 2.5, Cfg.mouse, func(x: float) -> void: Cfg.mouse = x)
	_row(v, "Графика").add_child(_segments(["Быстрая", "Обычная", "Красивая"], Cfg.quality, 128, func(i: int) -> void:
		Cfg.quality = i
		Cfg.apply_video(get_window())
		Cfg.save_file()))
	_row(v, "Во весь экран").add_child(_segments(["Нет", "Да"], int(Cfg.fullscreen), 90, func(i: int) -> void:
		Cfg.fullscreen = i == 1
		Cfg.apply_video(get_window())
		Cfg.save_file()))
	_close_button(v, "Настройки")

func _info_panel() -> void:
	var v := _panel("Инфо")
	var body := _label(INFO[0][1], 26, 400, Color(1, 1, 1, 0.88))
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size = Vector2(760, 280)
	body.add_theme_constant_override("line_spacing", 8)
	var names := []
	for q in INFO:
		names.append(q[0])
	v.add_child(_segments(names, 0, 150, func(i: int) -> void: body.text = INFO[i][1]))
	var gap := Control.new()
	gap.custom_minimum_size.y = 12
	v.add_child(gap)
	v.add_child(body)
	_close_button(v, "Инфо")

# ---------- действия ----------
func _show(name: String) -> void:
	if starting:
		return
	open_panel = name
	main_box.visible = false
	var p: CenterContainer = panels[name]
	p.visible = true
	p.modulate.a = 0.0
	create_tween().tween_property(p, "modulate:a", 1.0, 0.2)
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
