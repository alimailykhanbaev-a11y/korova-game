extends RefCounted
## Бумажный интерфейс меню: пластины, кнопки, ползунки, переключатели — общий для главного меню (menu.gd)
## и паузы в игре (pause_menu.gd). Всё нарисовано под высоту 900 — родитель сам растягивает под экран.
## Здесь же один на всех список настроек (settings_rows): одинаковый в меню, в лобби и в игре.

const Cfg := preload("res://scripts/settings.gd")
const PAPER := preload("res://scripts/menu_paper.gdshader")
const FONT := preload("res://assets/fonts/Rubik.ttf")
const PAD := 30.0                               # поля пластины под тень
const INK := Color(0.23, 0.13, 0.08)
const SUN := Color(1.0, 0.72, 0.26)
const PAGE := Color(0.97, 0.92, 0.81)

static var fonts := {}

static func font(weight: int) -> FontVariation:
	if not fonts.has(weight):
		var f := FontVariation.new()
		f.base_font = FONT
		f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
		fonts[weight] = f
	return fonts[weight]

static func label(text: String, size: int, weight := 400, col := INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(weight))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l

## Бумага под элементом; растягивается вместе с ним.
static func paper(under: Control, radius: float, rough: float, col := PAGE) -> ShaderMaterial:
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

static func clear(b: Button, col: Color) -> void:
	for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(st, col)
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())

static func button(text: String, size: Vector2, font_px: int, on: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = size
	b.add_theme_font_override("font", font(700))
	b.add_theme_font_size_override("font_size", font_px)
	clear(b, INK)
	var m := paper(b, 14.0, 5.0, SUN)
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

## Бумажная пластина с заголовком посреди экрана. Возвращает столбик для содержимого;
## сама пластина (CenterContainer на весь экран) — panel_root(v), её ширина — panel_box(v).
static func panel(parent: Control, title: String) -> VBoxContainer:
	var root := CenterContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.visible = false
	parent.add_child(root)
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	pc.custom_minimum_size = Vector2(900, 660)
	root.add_child(pc)
	var back := Control.new()      # пластина живёт тут: внутри контейнера её бы обрезало полями
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.add_child(back)
	paper(back, 22.0, 13.0)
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
	v.add_child(label(title, 54, 900))
	var gap := Control.new()
	gap.custom_minimum_size.y = 8
	v.add_child(gap)
	return v

static func panel_box(v: VBoxContainer) -> PanelContainer:
	return v.get_parent().get_parent() as PanelContainer

static func panel_root(v: VBoxContainer) -> CenterContainer:
	return v.get_parent().get_parent().get_parent() as CenterContainer

static func row(v: VBoxContainer, text: String, h := 62.0) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.custom_minimum_size.y = h
	r.add_theme_constant_override("separation", 16)
	v.add_child(r)
	var l := label(text, 27, 600)
	l.custom_minimum_size.x = 350
	r.add_child(l)
	return r

static func dot(d: int) -> ImageTexture:
	var img := Image.create(d, d, false, Image.FORMAT_RGBA8)
	var c := (d - 1) * 0.5
	for y in d:
		for x in d:
			img.set_pixel(x, y, Color(INK, clampf(c - Vector2(x - c, y - c).length(), 0.0, 1.0)))
	return ImageTexture.create_from_image(img)

static func flat(col: Color, radius: int, h := 0.0) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = col
	st.set_corner_radius_all(radius)
	st.corner_detail = 12
	st.content_margin_top = h
	st.content_margin_bottom = h
	return st

## fmt — как подписать значение (по умолчанию проценты): например, чувствительность мыши — «1.0×».
static func slider(v: VBoxContainer, text: String, lo: float, hi: float, val: float, on: Callable, h := 62.0, fmt := Callable()) -> HSlider:
	var r := row(v, text, h)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 0.05
	s.value = val
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for k in ["grabber", "grabber_highlight"]:
		s.add_theme_icon_override(k, dot(26 if k == "grabber" else 30))
	for k in [["slider", Color(INK, 0.22)], ["grabber_area", Color(0.95, 0.55, 0.14)], ["grabber_area_highlight", Color(0.95, 0.55, 0.14)]]:
		s.add_theme_stylebox_override(k[0], flat(k[1], 4, 4))
	r.add_child(s)
	var say: Callable = fmt
	if not say.is_valid():
		say = func(x: float) -> String: return "%d%%" % roundi(x * 100)
	var pct := label(say.call(val), 24, 600, INK)
	pct.custom_minimum_size.x = 92
	pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	r.add_child(pct)
	s.value_changed.connect(func(x: float) -> void:
		pct.text = say.call(x)
		on.call(x))
	s.drag_ended.connect(func(_c: bool) -> void: Cfg.save_file())
	return s

## Переключатель из нескольких вариантов в одной полоске.
static func segments(names: Array, cur: int, w: float, on: Callable) -> PanelContainer:
	var pc := PanelContainer.new()
	var st := flat(Color(INK, 0.13), 26)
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
		b.add_theme_font_override("font", font(700))
		b.add_theme_font_size_override("font_size", 22)
		b.add_theme_stylebox_override("focus", ring())
		list.append(b)
		h.add_child(b)
		b.pressed.connect(func() -> void:
			mark(list, i)
			on.call(i))
	mark(list, cur)
	return pc

static func ring() -> StyleBoxFlat:
	var st := flat(Color(1, 1, 1, 0), 21)
	st.draw_center = false
	st.border_color = Color(INK, 0.6)
	st.set_border_width_all(2)
	return st

static func mark(list: Array[Button], on: int) -> void:
	for i in list.size():
		var b := list[i]
		for st in ["normal", "hover", "pressed", "hover_pressed"]:
			b.add_theme_stylebox_override(st, flat(SUN if i == on else Color(INK, 0.0 if st == "normal" else 0.1), 21))
		for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			b.add_theme_color_override(st, INK)

## Все настройки игрока — одни и те же в главном меню, в лобби и в паузе. Применяются сразу.
static func settings_rows(v: VBoxContainer, win: Window) -> void:
	const H := 50.0
	v.add_theme_constant_override("separation", 6)
	slider(v, "Громкость", 0, 1, Cfg.master, func(x: float) -> void:
		Cfg.master = x
		Cfg.apply_sound(), H)
	slider(v, "Музыка", 0, 1, Cfg.music, func(x: float) -> void:
		Cfg.music = x
		Cfg.apply_sound(), H)
	slider(v, "Звуки", 0, 1, Cfg.sfx, func(x: float) -> void:
		Cfg.sfx = x
		Cfg.apply_sound(), H)
	slider(v, "Голоса друзей", 0, 1, Cfg.voice, func(x: float) -> void:
		Cfg.voice = x
		Cfg.apply_sound(), H)
	# не проценты, а во сколько раз (1.0× — как было всегда): «100%» на трети шкалы путало (замечания 20.12.2026)
	slider(v, "Чувствительность мыши", 0.3, 2.5, Cfg.mouse, func(x: float) -> void: Cfg.mouse = x, H,
		func(x: float) -> String: return "%.1f×" % x)
	const HINTS := ["Для слабых компьютеров: картинка мягче, меньше теней, снега и травы",
		"Как задумано: хватает большинству компьютеров",
		"Всё самое красивое: нужна сильная видеокарта"]
	# подпись под «Графикой» — крупнее и темнее (замечания 20.12.2026)
	var hint := label(HINTS[Cfg.quality], 21, 600, Color(INK, 0.9))
	var hint_m := MarginContainer.new()
	hint_m.add_theme_constant_override("margin_top", -2)
	hint_m.add_theme_constant_override("margin_bottom", 4)
	hint_m.add_child(hint)
	row(v, "Графика", H).add_child(segments(["Быстрая", "Обычная", "Красивая"], Cfg.quality, 128, func(i: int) -> void:
		Cfg.quality = i
		hint.text = HINTS[i]
		Cfg.apply_quality(win)
		Cfg.save_file()))
	v.add_child(hint_m)
	row(v, "Во весь экран", H).add_child(segments(["Нет", "Да"], int(Cfg.fullscreen), 90, func(i: int) -> void:
		Cfg.fullscreen = i == 1
		Cfg.apply_video(win)
		Cfg.save_file()))
	row(v, "Показывать FPS", H).add_child(segments(["Нет", "Да"], int(Cfg.show_fps), 90, func(i: int) -> void:
		Cfg.show_fps = i == 1
		Cfg.save_file()))
