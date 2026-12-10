extends Node3D
## Главное меню: Играть, Настройки, Инфо. Фон — scripts/menu_world.gd.
## Проверочные запуски (с любыми --ключами) идут сразу в игру; меню при этом — только с --menu.

const Cfg := preload("res://scripts/settings.gd")
const World := preload("res://scripts/menu_world.gd")
const Prep := preload("res://scripts/world_prep.gd")
const LoadScreen := preload("res://scripts/load_screen.gd")
const Lobby := preload("res://scripts/lobby.gd")
const Outfit := preload("res://scripts/outfit.gd")
const Save := preload("res://scripts/save_game.gd")
const GAME := "res://scenes/main.tscn"
const TEST_ENV := ["BENCH", "PASSTEST", "WALKTEST", "CAVETEST", "COWPOSE", "KT"]

const INFO := [
	["Об игре", "Зорька опять ушла. На этот раз — на самую вершину огромной горы.\n\nТы — маленький толстячок с большой головой. Впереди Снежный лес, Царство льда и много холода. Береги тепло, ищи ветки, ночуй у огня и верни корову домой.\n\nКаждая игра — новая гора."],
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
var starting := false
var lobby: Node3D              # лобби открыто
var dark: ColorRect            # затемнение между меню и лобби
var busy := false
var prep: Node                 # строит гору, пока игрок в меню

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var menu_test := "--menu" in args or Net.cli_wanted()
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
	if menu_test:      # проверки игру пользователя не трогают
		Save.path = ""
		for a in args:
			if a.begins_with("--savefile="):
				Save.path = a.substr(11)
	# есть сохранение — скорее всего, будут продолжать: строится та гора
	var sv: Dictionary = Save.read()
	prep = Prep.start(get_tree(), sv.seed if not sv.is_empty() else -1)
	ResourceLoader.load_threaded_request(GAME)
	get_viewport().size_changed.connect(_fit)
	_fit()
	Net.game_start.connect(_on_game_start)
	Net.host_lost.connect(_on_host_lost)
	Net.join_ok.connect(_on_join_ok)
	Net.join_failed.connect(_on_join_failed)
	Net.steam_join_requested.connect(_on_steam_invite)
	if Net.pending_lobby != 0:
		var pl := Net.pending_lobby
		Net.pending_lobby = 0
		_on_steam_invite.call_deferred(pl)
	if Net.notice != "":
		net_status.text = Net.notice
		Net.notice = ""
		_show("По сети")
	if Net.cli_wanted() and not Net.cli_used:
		Net.cli_used = true
		_cli_net(args)
	elif menu_test:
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
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE   # иначе съедает движения мыши в лобби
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
		b.pressed.connect(_play_pressed if i == 0 else _show.bind(NAMES[i]))
		buttons[NAMES[i]] = b
		main_box.add_child(b)
	_settings_panel()
	_info_panel()
	_net_panel()
	_pause_panel()
	_continue_panel()
	dark = ColorRect.new()
	dark.color = Color(0.05, 0.035, 0.03, 0.0)
	dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dl := CanvasLayer.new()
	dl.layer = 4
	dl.add_child(dark)
	add_child(dl)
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

## Пауза в лобби (Esc).
func _pause_panel() -> void:
	var v := _panel("Пауза")
	(v.get_parent().get_parent() as Control).custom_minimum_size = Vector2(560, 0)
	for q in [["Продолжить", _resume], ["Настройки", func() -> void: _show("Настройки")], ["Выйти в меню", _leave_lobby]]:
		var b := _button(q[0], Vector2(440, 72), 30, q[1])
		v.add_child(b)
		buttons["pause " + q[0]] = b

## Есть сохранение у костра: продолжить или начать заново.
func _continue_panel() -> void:
	var v := _panel("Игра")
	(v.get_parent().get_parent() as Control).custom_minimum_size = Vector2(560, 0)
	for q in [["Продолжить", _continue], ["Новая игра", _new_game], ["Назад", _hide]]:
		var b := _button(q[0], Vector2(440, 72), 30, q[1])
		v.add_child(b)
		buttons["game " + q[0]] = b
	var l := _label("Новая игра заменит сохранение у первого костра", 18)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.modulate.a = 0.7
	v.add_child(l)

func _play_pressed() -> void:
	if Save.exists():
		_show("Игра")
	else:
		_play()

func _new_game() -> void:
	panels[open_panel].visible = false
	open_panel = ""
	prep = Prep.start(get_tree())
	_play()

func _continue() -> void:
	var sv: Dictionary = Save.read()
	if sv.is_empty():
		return
	Save.pending = sv
	prep = Prep.start(get_tree(), sv.seed)
	_start()

# ---------- действия ----------
func _show(name: String) -> void:
	if starting or busy:
		return
	if open_panel != "":
		panels[open_panel].visible = false
	open_panel = name
	bells.visible = false
	main_box.visible = false
	var p: CenterContainer = panels[name]
	p.visible = true
	p.modulate.a = 0.0
	create_tween().tween_property(p, "modulate:a", 1.0, 0.2)
	buttons["pause Продолжить" if name == "Пауза" else ("game Продолжить" if name == "Игра" else "close " + name)].grab_focus()

func _hide() -> void:
	if open_panel == "":
		return
	Cfg.save_file()
	panels[open_panel].visible = false
	if lobby != null:
		var was := open_panel
		open_panel = ""
		if was == "Пауза":
			lobby.set_paused(false)
		else:
			_show("Пауза")
		return
	main_box.visible = true
	buttons[open_panel].grab_focus()
	open_panel = ""
	bells.visible = true

func _fade(k: float, time: float) -> Signal:
	var tw := create_tween()
	tw.tween_property(dark, "color:a", k, time)
	return tw.finished

## «Играть» — сначала в лобби.
func _play() -> void:
	if starting or busy or lobby != null:
		return
	busy = true
	await _fade(1.0, 0.4)
	main_box.visible = false
	bells.visible = false
	get_viewport().gui_release_focus()
	var n := Lobby.new()
	n.transform = world.lobby_xf()
	world.add_child(n)
	n.setup()
	n.go.connect(_lobby_go)
	lobby = n
	world.atmo.follow = n.hero.camera
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	# пока темно, зеркало, карта и портрет успеют нарисоваться
	for i in 6:
		await get_tree().process_frame
	await _fade(0.0, 0.6)
	busy = false

func _pause() -> void:
	if lobby == null or lobby.leaving or busy:
		return
	lobby.set_paused(true)
	_show("Пауза")

func _resume() -> void:
	_hide()

func _leave_lobby() -> void:
	if lobby == null or busy:
		return
	busy = true
	await _fade(1.0, 0.4)
	if open_panel != "":
		panels[open_panel].visible = false
	open_panel = ""
	if Net.active:
		Net.leave()
	lobby.queue_free()
	lobby = null
	world.cam.current = true
	world.atmo.follow = world.cam
	main_box.visible = true
	bells.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	buttons["Играть"].grab_focus()
	await _fade(0.0, 0.5)
	busy = false

## Из лобби — в игру.
func _start() -> void:
	if starting:
		return
	starting = true
	var scr := LoadScreen.new()
	get_tree().root.add_child(scr)
	scr.name = "LoadScreen"
	await scr.fade_in().finished
	while not prep.is_inside_tree():
		await get_tree().process_frame
	prep.terrain.hurry = true
	if lobby != null:
		lobby.queue_free()
		lobby = null
	world.visible = false
	ui.visible = false
	while prep.terrain.built < 1.0 or ResourceLoader.load_threaded_get_status(GAME) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		scr.k = prep.terrain.built * 0.8
		await get_tree().process_frame
	scr.k = 0.85
	for i in 3:
		await get_tree().process_frame
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	get_tree().change_scene_to_packed(ResourceLoader.load_threaded_get(GAME))

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if lobby != null and open_panel == "":
			_pause()
		else:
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
	# лобби: --lobby [--at=x,z] [--yaw=] [--pitch=] [--third] [--door] [--esc]
	if "--lobby" in args:
		await get_tree().create_timer(0.5).timeout
		await _play()
		for a in args:
			if a.begins_with("--at="):
				var q := a.substr(5).split(",")
				lobby.hero.position = Vector3(q[0].to_float(), 0.5, q[1].to_float())
			if a.begins_with("--yaw="):
				lobby.hero.cam_yaw = lobby.global_rotation.y + a.substr(6).to_float()
			if a.begins_with("--pitch="):
				lobby.hero.cam_pitch = a.substr(8).to_float()
		if "--third" in args:
			lobby.hero.set_first_person(false)
			lobby.hero.spring.spring_length = 3.4
		for a in args:
			if a.begins_with("--wait="):
				await get_tree().create_timer(a.substr(7).to_float()).timeout
		if "--walk" in args:     # обойти лобби: стены держат?
			var hero: CharacterBody3D = lobby.hero
			hero.controls_enabled = false
			hero.auto_walk = true
			hero.auto_jump_every = 0.8
			for i in 12:
				hero.position = Vector3(0, 0.6, -1.5)
				hero.auto_yaw = TAU * i / 12.0
				await get_tree().create_timer(2.5).timeout
				print("лобби ", i, " ", hero.position.snapped(Vector3.ONE * 0.1))
			_pause()
			await get_tree().create_timer(0.5).timeout
			await _leave_lobby()
			print("назад в меню: ", lobby == null and main_box.visible and world.cam.current)
			get_tree().quit()
		if "--mouse" in args:    # мышь поворачивает голову? (и после паузы тоже)
			for step in ["сразу", "после паузы"]:
				if step == "после паузы":
					_pause()
					await get_tree().create_timer(0.5).timeout
					_resume()
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				await get_tree().process_frame
				var was: float = lobby.hero.cam_yaw
				var was_p: float = lobby.hero.cam_pitch
				var ev := InputEventMouseMotion.new()
				ev.position = Vector2(get_window().size) * 0.5
				ev.global_position = ev.position
				ev.relative = Vector2(120, 40)
				Input.parse_input_event(ev)
				for i in 3:
					await get_tree().process_frame
				print("мышь ", step, ": режим ", Input.mouse_mode, " поворот ", lobby.hero.cam_yaw - was, " наклон ", lobby.hero.cam_pitch - was_p)
			get_tree().quit()
		if "--dress" in args:
			await lobby.dress_open()
			for a in args:
				if a.begins_with("--skin="):
					lobby.dress.pick(a.substr(7).to_int())
		if "--dressall" in args:     # снимки всех цветов: --menushot=основа.png
			await lobby.dress_open()
			for a in args:
				if a.begins_with("--tab="):
					lobby.dress.set_tab(a.substr(6).to_int())
				if a.begins_with("--turn="):
					lobby.dress_yaw += a.substr(7).to_float()
			for i in lobby.dress.count():
				lobby.dress.pick(i)
				await get_tree().create_timer(0.8).timeout
				RenderingServer.force_draw()
				get_viewport().get_texture().get_image().save_png(shot.replace(".png", "_%d.png" % i))
			get_tree().quit()
			return
		if "--dresstest" in args:    # проверка выбора внешности: клавиши, мышь, закрытие
			var press := func(code: Key) -> void:
				var e := InputEventKey.new()
				e.physical_keycode = code
				e.keycode = code
				e.pressed = true
				Input.parse_input_event(e)
				await get_tree().create_timer(0.3).timeout
			lobby.hero.position = Vector3(-2.6, 0.5, 2.2)
			lobby.hero.cam_yaw = lobby._mirror_yaw() + 0.3
			await get_tree().create_timer(0.6).timeout
			print("рядом ", lobby.dress_near())
			lobby.hero.cam_yaw = lobby._mirror_yaw() + PI
			await get_tree().create_timer(0.1).timeout
			print("спиной ", lobby.dress_near())
			lobby.hero.cam_yaw = lobby._mirror_yaw() + 0.3
			await get_tree().create_timer(0.5).timeout
			await press.call(KEY_E)
			await get_tree().create_timer(0.8).timeout
			print("fps у зеркала ", Engine.get_frames_per_second(), " снимок ", lobby.mirror_vp.size)
			print("открыто ", lobby.dressing, " мышь ", Input.mouse_mode)
			await press.call(KEY_RIGHT)
			await press.call(KEY_RIGHT)
			print("после стрелок ", lobby.dress.on[0])
			var mb := InputEventMouseButton.new()
			mb.button_index = MOUSE_BUTTON_LEFT
			mb.pressed = true
			mb.position = lobby.dress.spot(7) * lobby.dress.k() * get_viewport().get_screen_transform().get_scale()
			mb.global_position = mb.position
			Input.parse_input_event(mb)
			await get_tree().create_timer(0.3).timeout
			await press.call(KEY_TAB)
			await press.call(KEY_RIGHT)
			await press.call(KEY_TAB)
			await press.call(KEY_RIGHT)
			await press.call(KEY_TAB)
			await press.call(KEY_LEFT)
			print("вкладки ", lobby.dress.tab, " выбрано ", lobby.dress.on, " герой ", lobby.hero.skin())
			print("после щелчка ", lobby.dress.on[0], " кожа ", lobby.hero.skin_color)
			await press.call(KEY_ESCAPE)
			await get_tree().create_timer(1.0).timeout
			print("закрыто ", not lobby.dressing, " пауза ", open_panel, " управление ", lobby.hero.controls_enabled, " место ", lobby.hero.position.snapped(Vector3.ONE * 0.1), " камера ", lobby.hero.camera.current)
			get_tree().quit()
		if "--esc" in args:
			_pause()
		if "--door" in args:
			lobby.leave()
			if shot != "":
				await get_tree().create_timer(1.3).timeout
	if shot != "":
		await get_tree().create_timer(2.5 if "--lobby" not in args else (1.5 if "--door" not in args else 0.0)).timeout
		for i in 3:              # окно может быть закрыто другими — тогда само не рисуется
			RenderingServer.force_draw()
		get_viewport().get_texture().get_image().save_png(shot)
		print("fps ", Engine.get_frames_per_second())
		get_tree().quit()


# ---------- по сети ----------
var net_name: LineEdit
var net_addr: LineEdit
var net_status: Label

func _edit(text: String, hint: String, width: float) -> LineEdit:
	var e := LineEdit.new()
	e.text = text
	e.placeholder_text = hint
	e.custom_minimum_size = Vector2(width, 56)
	e.add_theme_font_override("font", _font(600))
	e.add_theme_font_size_override("font_size", 26)
	e.add_theme_color_override("font_color", INK)
	e.add_theme_color_override("caret_color", INK)
	e.add_theme_color_override("font_placeholder_color", Color(INK, 0.45))
	var sb := _flat(Color(1, 1, 1, 0.55), 10)
	sb.content_margin_left = 14
	for st in ["normal", "focus"]:
		e.add_theme_stylebox_override(st, sb)
	return e

var net_ip_box: VBoxContainer
var net_steam_box: VBoxContainer
var net_lobby_list: VBoxContainer
var net_mode_btns := {}

func _net_panel() -> void:
	var v := _panel("По сети")
	(v.get_parent().get_parent() as Control).custom_minimum_size = Vector2(760, 0)
	# выбор способа: Steam или IP-адрес
	var mr := HBoxContainer.new()
	mr.add_theme_constant_override("separation", 16)
	v.add_child(mr)
	for k in ["steam", "ip"]:
		var mb := _button("Steam" if k == "steam" else "По IP-адресу", Vector2(300, 62), 28, _net_mode.bind(k))
		mr.add_child(mb)
		net_mode_btns[k] = mb
	# --- Steam ---
	net_steam_box = VBoxContainer.new()
	net_steam_box.add_theme_constant_override("separation", 10)
	v.add_child(net_steam_box)
	var sl := _label(("Steam: вошёл как " + Net.steam_name()) if Net.steam_ok else Net.steam_msg, 22, 600, INK if Net.steam_ok else Color(0.62, 0.16, 0.10))
	sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	net_steam_box.add_child(sl)
	var sb := _button("Создать игру в Steam", Vector2(440, 70), 30, _net_host_pressed)
	sb.disabled = not Net.steam_ok
	net_steam_box.add_child(sb)
	buttons["net steam host"] = sb
	var sf := _button("Игры друзей", Vector2(440, 70), 30, _net_find_pressed)
	sf.disabled = not Net.steam_ok
	net_steam_box.add_child(sf)
	buttons["net steam find"] = sf
	net_lobby_list = VBoxContainer.new()
	net_steam_box.add_child(net_lobby_list)
	var sh := _label("До 4 игроков. Друзья заходят по приглашению Steam (в лобби: клавиша I) или «Присоединиться к игре» в Steam. Нужна эта же игра и запущенный Steam", 18)
	sh.modulate.a = 0.7
	sh.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	net_steam_box.add_child(sh)
	# --- IP ---
	net_ip_box = VBoxContainer.new()
	net_ip_box.add_theme_constant_override("separation", 10)
	v.add_child(net_ip_box)
	var r := _row(net_ip_box, "Твоё имя")
	net_name = _edit(Net.my_name, "Игрок", 300)
	net_name.max_length = 16
	r.add_child(net_name)
	var b := _button("Создать игру", Vector2(440, 70), 30, _net_host_pressed)
	net_ip_box.add_child(b)
	buttons["net host"] = b
	var l := _label("До 4 игроков. Друзья заходят по адресу, который покажет лобби", 18)
	l.modulate.a = 0.7
	net_ip_box.add_child(l)
	var r2 := _row(net_ip_box, "Адрес друга")
	net_addr = _edit("", "например 127.0.0.1:%d" % Net.PORT, 360)
	r2.add_child(net_addr)
	var b2 := _button("Присоединиться", Vector2(440, 70), 30, _net_join_pressed)
	net_ip_box.add_child(b2)
	buttons["net join"] = b2
	if not _net_save().is_empty():
		var bc := _button("Продолжить сетевую игру", Vector2(440, 70), 30, _net_continue_pressed)
		v.add_child(bc)
		buttons["net continue"] = bc
	net_status = _label("", 22, 600, Color(0.62, 0.16, 0.10))
	net_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(net_status)
	_close_button(v, "По сети")
	_net_mode("steam" if Net.steam_ok else "ip")
	# кнопка в углу главного меню
	var nb := _button("По сети", Vector2(200, 62), 26, _show.bind("По сети"))
	var corner := MarginContainer.new()      # в контейнере пластина кнопки рисуется как в панелях
	for k in ["anchor_left", "anchor_right", "anchor_top", "anchor_bottom"]:
		corner.set(k, 1.0)
	corner.offset_left = -60.0
	corner.offset_top = -60.0
	corner.offset_right = -56.0
	corner.offset_bottom = -56.0
	corner.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	corner.grow_vertical = Control.GROW_DIRECTION_BEGIN
	corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	corner.add_child(nb)
	buttons["По сети"] = nb
	main_box.add_child(corner)

func _net_mode(k: String) -> void:
	Net.mode = k
	net_steam_box.visible = k == "steam"
	net_ip_box.visible = k == "ip"
	for m: String in net_mode_btns:
		(net_mode_btns[m] as Button).modulate = Color.WHITE if m == k else Color(1, 1, 1, 0.6)

func _net_find_pressed() -> void:
	net_status.text = "Ищу игры друзей…"
	Net.steam_lobbies.connect(_on_steam_lobbies, CONNECT_ONE_SHOT)
	Net.steam_find_lobbies()

func _on_steam_lobbies(list: Array) -> void:
	for c in net_lobby_list.get_children():
		c.queue_free()
	net_status.text = "" if not list.is_empty() else "Игр друзей не нашлось. Пусть друг создаст игру и пригласит тебя"
	for it: Dictionary in list:
		var jb := _button("Игра: %s (%d из %d)" % [it.host, it.n, Net.MAX_PLAYERS], Vector2(440, 56), 24, _net_join_steam.bind(int(it.id)))
		net_lobby_list.add_child(jb)

func _net_join_steam(id: int) -> void:
	if busy or Net.active:
		return
	net_status.text = "Подключаюсь через Steam…"
	Net.join_steam(id)

func _on_steam_invite(id: int) -> void:
	if busy or Net.active or lobby != null:
		return
	_show("По сети")
	_net_mode("steam")
	_net_join_steam(id)

func _net_ident() -> void:
	if Net.mode == "steam":
		return      # имя — ник Steam
	Net.my_name = net_name.text.strip_edges() if net_name.text.strip_edges() != "" else "Игрок"
	Net.my_look = Outfit.chosen()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--jacket="):
			var j := clampi(a.substr(9).to_int(), 0, Outfit.JACKETS.size() - 1)
			Net.my_look.merge({"jacket_kind": j, "jacket": Outfit.JACKETS[j][2], "jacket_trim": Outfit.JACKETS[j][3]}, true)

var busy_net := false

func _net_host_pressed() -> void:
	if busy or busy_net:
		return
	_net_ident()
	if Net.mode == "steam":
		net_status.text = "Создаю игру в Steam…"
		busy_net = true
		var ok: bool = await Net.host_steam()
		busy_net = false
		if not ok:
			net_status.text = Net.steam_msg
			print("[steam] ", Net.steam_msg)
			if open_panel != "По сети":
				_show("По сети")
			return
		net_status.text = ""
	elif not Net.host():
		net_status.text = "Не получилось открыть порт %d. Может, игра уже запущена?" % Net.PORT
		return
	prep = Prep.start(get_tree(), Net.world_seed)
	if open_panel != "":
		panels[open_panel].visible = false
		open_panel = ""
	await _play()

## Сохранение сетевой игры (у хоста, отдельно от одиночного).
func _net_save() -> Dictionary:
	var keep: String = Save.path
	Save.path = Save.NET_PATH
	var sv: Dictionary = Save.read()
	Save.path = keep
	return sv

## Хост продолжает сетевую игру: та же гора, друзья заходят как обычно, каждый получает своё состояние по имени.
func _net_continue_pressed() -> void:
	if busy:
		return
	var sv := _net_save()
	if sv.is_empty():
		return
	Net.continue_seed = int(sv.seed)
	Save.pending = sv
	_net_host_pressed()

func _net_join_pressed() -> void:
	if busy or Net.active:
		return
	var addr := net_addr.text.strip_edges()
	if addr == "":
		net_status.text = "Впиши адрес друга"
		return
	_net_ident()
	net_status.text = "Подключаюсь…"
	Net.join(addr)

func _on_join_ok() -> void:
	prep = Prep.start(get_tree(), Net.world_seed)
	if open_panel != "":
		panels[open_panel].visible = false
		open_panel = ""
	_play()

func _on_join_failed(msg: String) -> void:
	net_status.text = msg
	if open_panel == "" and lobby == null and not busy:
		_show("По сети")
	if lobby != null:
		await _leave_lobby()
		_show("По сети")

func _on_host_lost(msg: String) -> void:
	net_status.text = msg
	if lobby != null:
		await _leave_lobby()
		_show("По сети")

## Дверь лобби открыта: по сети решает хост — и все грузятся вместе.
func _lobby_go() -> void:
	if not Net.active:
		_start()
	elif Net.is_host:
		Net.start_game()

func _on_game_start(_seed: int) -> void:
	_start()

## Проверка без кликов: --host / --join=ip:порт [--name=..] [--jacket=N] [--autostart=N]
func _cli_net(args: PackedStringArray) -> void:
	await get_tree().create_timer(1.0).timeout
	net_name.text = Net.my_name
	if Net.cli_steamhost:
		_net_mode("steam")
		_net_host_pressed()
		if Net.cli_autostart > 0:
			while not (lobby != null and Net.order.size() >= Net.cli_autostart):
				await get_tree().create_timer(0.5).timeout
			await get_tree().create_timer(Net.cli_wait).timeout
			lobby.leave()
	elif Net.cli_steamjoin > 0:
		_net_mode("steam")
		_net_join_steam(Net.cli_steamjoin)
	elif Net.cli_host:
		_net_mode("ip")
		_net_host_pressed()
		if Net.cli_autostart > 0:
			while not (lobby != null and Net.order.size() >= Net.cli_autostart):
				await get_tree().create_timer(0.5).timeout
			await get_tree().create_timer(Net.cli_wait).timeout
			lobby.leave()
	else:
		_net_mode("ip")
		net_addr.text = Net.cli_join
		_net_join_pressed()
