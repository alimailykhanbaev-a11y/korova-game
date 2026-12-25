extends CanvasLayer
## Пауза в игре (Esc): Продолжить / Настройки / Выйти в меню. Вид — как в главном меню (scripts/paper_ui.gd),
## настройки — те же самые (UI.settings_rows), применяются сразу и сохраняются.
## Одному — игра правда стоит (get_tree().paused). По сети мир идёт дальше: меню поверх, герой не слушается (hero.ui_paused).
## Esc сначала закрывает своё (колесо жестов, заставки сами съедают Esc), из настроек — назад в паузу.
## Ставит main.gd; здесь же число кадров в углу (настройка «Показывать FPS»).

const UI := preload("res://scripts/paper_ui.gd")
const Cfg := preload("res://scripts/settings.gd")
const Controls := preload("res://scripts/controls_panel.gd")
const MENU := "res://scenes/menu.tscn"

var main: Node3D
var is_open := false
var page := ""                 # "pause", "settings" или "controls" (клавиши, scripts/controls_panel.gd)
var _real := false             # дерево на паузе (одиночная игра)
var _quit_armed := false       # «Выйти в меню» нажали один раз — ждём подтверждения
var ui: Control
var dim: ColorRect
var pause_v: VBoxContainer
var set_v: VBoxContainer
var quit_b: Button
var quit_note: Label
var back_b: Button
var go_b: Button
var keys_b: Button
var controls: Control
var fps: Label

func _init() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS

func _ready() -> void:
	dim = ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(Color("#1E140C"), 0.45)      # тёплое затемнение всего экрана под панелью
	dim.mouse_filter = Control.MOUSE_FILTER_STOP     # щелчки мимо меню не доходят до игры
	dim.visible = false
	add_child(dim)
	ui = Control.new()
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ui)
	pause_v = UI.panel(ui, "Пауза")
	UI.panel_box(pause_v).custom_minimum_size = Vector2(560, 0)
	(pause_v.get_parent() as MarginContainer).add_theme_constant_override("margin_bottom", 34)   # без пустого низа
	go_b = UI.button("Продолжить", Vector2(440, 72), 30, close)
	pause_v.add_child(go_b)
	pause_v.add_child(UI.button("Настройки", Vector2(440, 72), 30, show_settings))
	quit_b = UI.button("Выйти в меню", Vector2(440, 72), 30, _quit)
	pause_v.add_child(quit_b)
	quit_note = UI.label("", 18)
	quit_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	quit_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	quit_note.custom_minimum_size.x = 440
	quit_note.modulate.a = 0.75
	pause_v.add_child(quit_note)
	set_v = UI.panel(ui, "Настройки")
	UI.settings_rows(set_v, get_window())
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	set_v.add_child(sp)
	# низ настроек: «Назад» слева, «Управление» (клавиши) справа
	var bottom := HBoxContainer.new()
	set_v.add_child(bottom)
	back_b = UI.button("Назад", Vector2(200, 62), 26, show_pause)
	bottom.add_child(back_b)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(gap)
	keys_b = UI.button("Управление", Vector2(250, 62), 26, show_controls)
	bottom.add_child(keys_b)
	controls = Controls.new()
	ui.add_child(controls)
	controls.back.connect(func() -> void: show_settings())
	# число кадров — справа сверху, мелко
	fps = Label.new()
	fps.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	fps.offset_left = -150
	fps.offset_right = -18
	fps.offset_top = 12
	fps.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	fps.add_theme_font_override("font", UI.font(700))
	fps.add_theme_font_size_override("font_size", 22)
	fps.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.08, 0.8))
	fps.add_theme_constant_override("outline_size", 6)
	fps.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fps)
	get_viewport().size_changed.connect(_fit)
	_fit()

## Всё нарисовано под высоту 900 (как главное меню) — на другом экране растягиваем.
func _fit() -> void:
	var vp := get_viewport().get_visible_rect().size
	var k := minf(vp.y / 900.0, vp.x / 1200.0)
	ui.scale = Vector2.ONE * k
	ui.size = vp / k

func _process(_delta: float) -> void:
	fps.visible = Cfg.show_fps
	if fps.visible:
		fps.text = "%d FPS" % roundi(Engine.get_frames_per_second())

func can_open() -> bool:
	if main == null or main.hero == null or main.get("trip_ui") != null:
		return false          # на экране итогов есть своя кнопка «В меню»
	if get_tree().root.has_node("LoadScreen") or main.get("intro_on") == true:
		return false
	return not (main.emote_wheel != null and main.emote_wheel.open)

func open() -> void:
	if is_open or not can_open():
		return
	is_open = true
	main.hero.ui_paused = true
	main.hero.charge = -1.0
	_real = not Net.active
	if _real:
		get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	dim.visible = true
	_hud(false)
	show_pause()

func close() -> void:
	if not is_open:
		return
	Cfg.save_file()
	is_open = false
	page = ""
	UI.panel_root(pause_v).visible = false
	UI.panel_root(set_v).visible = false
	controls.close()
	if "hotbar" in main:
		for c: Control in main.hotbar:
			c.queue_redraw()        # цифры ячеек — клавиши из настроек, могли поменяться
	dim.visible = false
	_hud(true)
	get_viewport().gui_release_focus()
	if _real:
		get_tree().paused = false
	if main.hero != null:
		main.hero.ui_paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

## Название вещи и подсказки E/ПКМ/Q на время паузы прячем (замечания 20.12.2026).
func _hud(on: bool) -> void:
	if main != null and main.prompt != null:
		main.prompt.visible = on

func show_pause() -> void:
	if page == "settings":
		Cfg.save_file()
	_quit_armed = false
	quit_b.text = "Выйти в меню"
	quit_note.text = ""
	quit_note.visible = false
	_page("pause", go_b)

func show_settings() -> void:
	var from_keys := page == "controls"
	_page("settings", keys_b if from_keys else back_b)

func show_controls() -> void:
	_page("controls", null)

func _page(name: String, focus: Button) -> void:
	page = name
	var show: Control = controls.root() if name == "controls" else UI.panel_root(pause_v if name == "pause" else set_v)
	UI.panel_root(pause_v).visible = name == "pause"
	UI.panel_root(set_v).visible = name == "settings"
	if name == "controls":
		controls.open()
	else:
		controls.close()
	show.modulate.a = 0.0
	create_tween().tween_property(show, "modulate:a", 1.0, 0.15)
	if focus != null:
		focus.grab_focus()

## Первое нажатие спрашивает, второе — выходит.
func _quit() -> void:
	if not _quit_armed:
		_quit_armed = true
		quit_b.text = "Точно выйти?"
		quit_note.text = "Игра сохраняется, когда спишь у костра в лагере" if not Net.active or Net.is_host else "Друзья продолжат без тебя"
		quit_note.visible = true
		return
	leave_game()

func leave_game() -> void:
	is_open = false
	get_tree().paused = false
	if main.hero != null:
		main.hero.ui_paused = false
	if main.netgame != null and "_left" in main.netgame:
		main.netgame._left = true          # сами ушли — это не «хост пропал»
	if Net.active:
		Net.leave()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file(MENU)

func _unhandled_input(e: InputEvent) -> void:
	if not (e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE):
		return
	if not is_open:
		if not can_open():
			return
		get_viewport().set_input_as_handled()
		open()
	elif page == "settings":
		get_viewport().set_input_as_handled()
		show_pause()
	else:
		get_viewport().set_input_as_handled()
		close()
