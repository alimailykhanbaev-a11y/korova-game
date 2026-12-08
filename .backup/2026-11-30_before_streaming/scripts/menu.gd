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

const Bells := preload("res://scripts/menu_bells.gd")
const PAPER := preload("res://scripts/menu_paper.gdshader")
const CUT := preload("res://scripts/menu_cut.gdshader")
const FONT := preload("res://assets/fonts/Rubik.ttf")
const PAD := 30.0                               # поля пластины под тень
const INK := Color(0.23, 0.13, 0.08)
const SUN := Color(1.0, 0.72, 0.26)
const PAGE := Color(0.97, 0.92, 0.81)
const NAMES := ["Играть", "Настройки", "Инфо"]

var bells: Node3D
var cut: ShaderMaterial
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

func _label(text: String, size: int, weight := 400, col := INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", _font(weight))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l

## Бумага под элементом; растягивается вместе с ним.
func _paper(under: Control, radius: float, rough: float, col := PAGE) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = PAPER
	m.set_shader_parameter("pad", PAD)
	m.set_shader_parameter("radius", radius)
	m.set_shader_parameter("rough", rough)
	m.set_shader_parameter("col", col)
	m.set_shader_parameter("hover", 0.0)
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

func _clear(b: Button, col: Color) -> void:
	for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(st, col)
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())

func _button(text: String, size: Vector2, font: int, on: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = size
	b.add_theme_font_override("font", _font(700))
	b.add_theme_font_size_override("font_size", font)
	_clear(b, INK)
	var m := _paper(b, 14.0, 5.0, SUN)
	m.set_shader_parameter("hot", Color(1.0, 0.83, 0.48))
	b.rotation = -0.02
	b.pressed.connect(on)
	b.mouse_entered.connect(b.grab_focus)
	var go := func(k: float) -> void:
		var tw := b.create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(m, "shader_parameter/hover", k, 0.18)
		tw.tween_property(b, "scale", Vector2.ONE * (1.0 + 0.05 * k), 0.2)
		tw.tween_property(b, "rotation", -0.02 + 0.035 * k, 0.2)
	b.focus_entered.connect(go.bind(1.0))
	b.focus_exited.connect(go.bind(0.0))
	return b

## Буквы заголовка: каждая чуть повёрнута и своего размера, как вырезанные вручную.
func _title(into: Node, text: String, at: Vector2, size: int, weight: int, col: Color, wild: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 6
	var x := at.x
	for ch in text:
		var s := int(size * (1.0 + rng.randf_range(-0.06, 0.06) * wild))
		var w := _font(weight).get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x
		if ch != " ":
			var l := _label(ch, s, weight, col)
			l.position = Vector2(x, at.y + rng.randf_range(-0.04, 0.04) * wild * size)
			l.pivot_offset = Vector2(w * 0.5, s * 0.6)
			l.rotation = rng.randf_range(-0.05, 0.05) * wild
			into.add_child(l)
		x += w + size * 0.02

func _build_ui() -> void:
	bells = Bells.new()
	world.add_child(bells)
	bells.setup(world.cam, NAMES)
	world.sway = 0.0
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	ui = Control.new()
	layer.add_child(ui)
	main_box = Control.new()
	main_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	main_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(main_box)
	var group := CanvasGroup.new()
	group.fit_margin = 40.0
	group.clear_margin = 40.0
	cut = ShaderMaterial.new()
	cut.shader = CUT
	group.material = cut
	main_box.add_child(group)
	_title(group, "МУ-У-", Vector2(72, 18), 188, 900, Color(1.0, 0.97, 0.9), 1.0)
	_title(group, "ГОРА", Vector2(72, 176), 188, 900, Color(1.0, 0.97, 0.9), 1.0)
	_title(group, "найди корову", Vector2(84, 382), 62, 900, SUN, 0.5)
	# невидимые кнопки поверх колокольчиков — мышь, клавиши, фокус
	for i in NAMES.size():
		var b := Button.new()
		_clear(b, INK)
		b.mouse_entered.connect(b.grab_focus)
		b.focus_entered.connect(bells.ring.bind(i, true))
		b.focus_exited.connect(bells.ring.bind(i, false))
		b.pressed.connect(_play if i == 0 else _show.bind(NAMES[i]))
		buttons[NAMES[i]] = b
		main_box.add_child(b)
	_settings_panel()
	_info_panel()
	fade = ColorRect.new()
	fade.color = Color(0.1, 0.07, 0.06, 0.0)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(fade)
	fade_label = _label("Идём искать Зорьку…", 42, 800, PAGE)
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
	_paper(back, 22.0, 13.0)
	pc.rotation = -0.008
	var mc := MarginContainer.new()
	for k in ["left", "right"]:
		mc.add_theme_constant_override("margin_" + k, 58)
	for k in ["top", "bottom"]:
		mc.add_theme_constant_override("margin_" + k, 46)
	pc.add_child(mc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	mc.add_child(v)
	v.add_child(_label(name, 54, 900))
	var gap := Control.new()
	gap.custom_minimum_size.y = 8
	v.add_child(gap)
	panels[name] = root
	return v

func _close_button(v: VBoxContainer, name: String) -> void:
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sp)
	var b := _button("Назад", Vector2(200, 62), 26, _hide)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.add_child(b)
	buttons["close " + name] = b

func _row(v: VBoxContainer, text: String) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.custom_minimum_size.y = 62
	v.add_child(r)
	var l := _label(text, 27, 600)
	l.custom_minimum_size.x = 350
	r.add_child(l)
	return r

func _dot(d: int) -> ImageTexture:
	var img := Image.create(d, d, false, Image.FORMAT_RGBA8)
	var c := (d - 1) * 0.5
	for y in d:
		for x in d:
			img.set_pixel(x, y, Color(INK, clampf(c - Vector2(x - c, y - c).length(), 0.0, 1.0)))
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
	for k in [["slider", Color(INK, 0.22)], ["grabber_area", Color(0.95, 0.55, 0.14)], ["grabber_area_highlight", Color(0.95, 0.55, 0.14)]]:
		s.add_theme_stylebox_override(k[0], _flat(k[1], 4, 4))
	r.add_child(s)
	var pct := _label("%d%%" % roundi(val * 100), 24, 600, INK)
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
	var st := _flat(Color(INK, 0.13), 26)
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
		b.add_theme_font_override("font", _font(700))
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
	st.border_color = Color(INK, 0.6)
	st.set_border_width_all(2)
	return st

func _mark(list: Array[Button], on: int) -> void:
	for i in list.size():
		var b := list[i]
		for st in ["normal", "hover", "pressed", "hover_pressed"]:
			b.add_theme_stylebox_override(st, _flat(SUN if i == on else Color(INK, 0.0 if st == "normal" else 0.1), 21))
		for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			b.add_theme_color_override(st, INK)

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
	var body := _label(INFO[0][1], 26, 500)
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
	bells.visible = false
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
	bells.visible = true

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
	cut.set_shader_parameter("k", k)
	bells.layout()
	for i in NAMES.size():
		var r: Rect2 = bells.rect(i)
		buttons[NAMES[i]].position = r.position / k
		buttons[NAMES[i]].size = r.size / k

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
