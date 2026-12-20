extends Control
## «Настройки → Управление» (решение 20.12.2026): своя клавиша или кнопка мыши на каждое игровое действие.
## Одна и та же в главном меню, в лобби и в паузе (scripts/menu.gd, scripts/pause_menu.gd). Вид — scripts/paper_ui.gd.
## Нажал на клавишу действия → «Нажмите клавишу…» → любая клавиша или кнопка мыши (и колесо); Esc — отмена.
## Клавиша уже у другого действия — меняем местами и пишем об этом, то действие подсвечивается.
## Сохраняется сразу (scripts/keys.gd → settings.cfg, секция [keys]). Esc без ожидания — назад в настройки.

const UI := preload("res://scripts/paper_ui.gd")
const Keys := preload("res://scripts/keys.gd")
const INK := UI.INK
const SUN := UI.SUN
const WARN := Color(0.93, 0.45, 0.28)

signal back

var v: VBoxContainer
var note: Label
var back_b: Button
var reset_b: Button
var scroll: ScrollContainer
var keys := {}                 # id -> кнопка с клавишей
var rows := {}                 # id -> строка
var waiting := ""              # какое действие ждёт нажатия
var _flash := {}               # id -> сколько ещё подсвечено
var _arm := 0                  # кадр, с которого принимаем нажатие (щелчок по самой кнопке не считается)

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _ready() -> void:
	v = UI.panel(self, "Управление")
	v.add_theme_constant_override("separation", 10)
	var hint := UI.label("Нажми на клавишу действия, потом — новую клавишу или кнопку мыши", 21, 600, Color(INK, 0.85))
	v.add_child(hint)
	# два столбика (ходьба и руки — слева, ячейки и прочее — справа): видно всё сразу, без прокрутки;
	# прокрутка остаётся на случай мелкого окна или новых действий
	UI.panel_box(v).custom_minimum_size = Vector2(1120, 0)
	scroll = ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(1004, 10 * 50 + 4)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	var bar := scroll.get_v_scroll_bar()
	bar.add_theme_stylebox_override("scroll", UI.flat(Color(INK, 0.12), 5))
	bar.add_theme_stylebox_override("grabber", UI.flat(Color(0.95, 0.55, 0.14), 5))
	bar.add_theme_stylebox_override("grabber_highlight", UI.flat(Color(1.0, 0.65, 0.25), 5))
	bar.add_theme_stylebox_override("grabber_pressed", UI.flat(Color(1.0, 0.65, 0.25), 5))
	v.add_child(scroll)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 44)
	cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(cols)
	var lists: Array[VBoxContainer] = []
	for c in 2:
		var list := VBoxContainer.new()
		list.add_theme_constant_override("separation", 4)
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cols.add_child(list)
		lists.append(list)
	var half := ceili(Keys.LIST.size() / 2.0)
	for i in Keys.LIST.size():
		var q: Array = Keys.LIST[i]
		var id: String = q[0]
		var r := HBoxContainer.new()
		r.custom_minimum_size.y = 46
		r.add_theme_constant_override("separation", 10)
		lists[0 if i < half else 1].add_child(r)
		var l := UI.label(q[1], 22, 600)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		r.add_child(l)
		var b := Button.new()
		b.custom_minimum_size = Vector2(176, 40)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.add_theme_font_override("font", UI.font(700))
		b.add_theme_font_size_override("font_size", 21)
		b.pressed.connect(_ask.bind(id))
		b.mouse_entered.connect(func() -> void:
			if waiting == "":
				b.grab_focus())
		r.add_child(b)
		keys[id] = b
		rows[id] = r
	note = UI.label("", 21, 700, INK)
	note.custom_minimum_size = Vector2(1004, 30)
	note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.add_child(note)
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 20)
	v.add_child(bottom)
	back_b = UI.button("Назад", Vector2(200, 62), 26, func() -> void: back.emit())
	bottom.add_child(back_b)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(sp)
	reset_b = UI.button("Сбросить всё", Vector2(250, 62), 26, reset_all)
	bottom.add_child(reset_b)
	refresh()

func root() -> CenterContainer:
	return UI.panel_root(v)

func is_open() -> bool:
	return v != null and root().visible

## Показать (родитель сам решает про плавное появление; см. menu.gd / pause_menu.gd).
func open() -> void:
	waiting = ""
	note.text = ""
	_flash.clear()
	refresh()
	scroll.scroll_vertical = 0
	root().visible = true
	back_b.grab_focus()

func close() -> void:
	waiting = ""
	root().visible = false

## Подписи на всех кнопках и подсветка.
func refresh() -> void:
	for q in Keys.LIST:
		var id: String = q[0]
		var b: Button = keys[id]
		var col := Color(1, 0.99, 0.95)
		b.add_theme_font_size_override("font_size", 16 if id == waiting else 21)
		if id == waiting:
			b.text = "Нажмите клавишу…"
			col = SUN
		else:
			b.text = Keys.name(id)
			if _flash.has(id):
				col = WARN.lerp(Color(1, 0.99, 0.95), 1.0 - clampf(_flash[id], 0.0, 1.0))
		_style(b, col, id == waiting)

func _style(b: Button, col: Color, on: bool) -> void:
	for st in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		var sb := UI.flat(col.darkened(0.06) if st in ["hover", "pressed", "hover_pressed"] else col, 12)
		sb.border_color = Color(INK, 0.85 if (st == "focus" or on) else 0.35)
		sb.set_border_width_all(3 if (st == "focus" or on) else 2)
		sb.shadow_color = Color(INK, 0.18)
		sb.shadow_size = 2
		sb.shadow_offset = Vector2(0, 3)
		b.add_theme_stylebox_override(st, sb)
	for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(st, INK)

func _ask(id: String) -> void:
	waiting = id
	_arm = Engine.get_process_frames() + 1
	note.text = "«%s»: нажмите клавишу или кнопку мыши. Esc — отмена" % _short(id)
	note.add_theme_color_override("font_color", INK)
	refresh()

## Назначить (то же, что нажать клавишу в ожидании). Возвращает id действия, с которым поменялись.
func assign(id: String, k: int) -> String:
	var was := Keys.code(id)
	var other := Keys.bind(id, k)
	waiting = ""
	if other != "":
		_flash[other] = 2.5
		note.text = "%s была у «%s» — поменяли местами, там теперь %s" % [Keys.key_name(k), _short(other), Keys.key_name(was)]
		scroll.ensure_control_visible(rows[other])
		note.add_theme_color_override("font_color", Color(0.72, 0.25, 0.1))
	else:
		note.text = "«%s» — %s" % [_short(id), Keys.key_name(k)]
		note.add_theme_color_override("font_color", INK)
	refresh()
	if keys.has(id):
		keys[id].grab_focus()
	return other

## Подпись действия без пояснения в скобках: «Бросить (держи — сильнее)» → «Бросить».
func _short(id: String) -> String:
	return Keys.label(id).split(" (")[0]

func reset_all() -> void:
	Keys.reset_all()
	waiting = ""
	_flash.clear()
	note.text = "Все клавиши — как были с начала"
	note.add_theme_color_override("font_color", INK)
	refresh()

func _process(delta: float) -> void:
	if _flash.is_empty():
		return
	for id in _flash.keys():
		_flash[id] -= delta
		if _flash[id] <= 0.0:
			_flash.erase(id)
	refresh()

func _input(e: InputEvent) -> void:
	if not is_open():
		return
	if waiting != "":
		if e is InputEventMouseMotion:
			return
		var down: bool = (e is InputEventKey and e.pressed and not e.echo) or (e is InputEventMouseButton and e.pressed)
		if down and Engine.get_process_frames() >= _arm:
			if e is InputEventKey and (e.keycode == KEY_ESCAPE or e.physical_keycode == KEY_ESCAPE):
				var id := waiting
				waiting = ""
				note.text = ""
				refresh()
				keys[id].grab_focus()
			else:
				var k := Keys.code_of(e)
				if k != 0:
					assign(waiting, k)
		get_viewport().set_input_as_handled()     # пока ждём — нажатие только нам (и мышь не жмёт кнопки)
		return
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		back.emit()
