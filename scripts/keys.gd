extends RefCounted
## Клавиши игровых действий (решение 20.12.2026): игрок сам выбирает клавишу или кнопку мыши
## на каждое действие в «Настройки → Управление» (scripts/controls_panel.gd).
## Действия живут в InputMap как «k_<id>»; создаются при первом обращении из user://settings.cfg, секция [keys].
## Код клавиши: > 0 — физическая клавиша (KEY_*), < 0 — кнопка мыши (-MOUSE_BUTTON_*).
## Везде в игре проверяем действие (held / hit / let), а не букву; подсказки берут name(id).
## Тестовые клавиши (полёт 0, T, V, отладочные G/L/B/N) сюда НЕ входят — они зашиты и только в тестовой сборке.
## Подключать через preload (не autoload).

const Cfg := preload("res://scripts/settings.gd")

const M_LEFT := -MOUSE_BUTTON_LEFT
const M_RIGHT := -MOUSE_BUTTON_RIGHT

## [id, подпись в настройках, клавиша по умолчанию, запасные (работают, пока их не заняли другим)]
const LIST := [
	["forward", "Вперёд", KEY_W, [KEY_UP]],
	["back", "Назад", KEY_S, [KEY_DOWN]],
	["left", "Влево", KEY_A, [KEY_LEFT]],
	["right", "Вправо", KEY_D, [KEY_RIGHT]],
	["jump", "Прыжок, вырваться", KEY_SPACE, []],
	["run", "Бег", KEY_SHIFT, []],
	["grab", "Руки, ледорубы", M_LEFT, []],
	["use", "Использовать вещь", M_RIGHT, []],
	["take", "Взять, поднять друга", KEY_E, []],
	["throw", "Бросить (держи — сильнее)", KEY_Q, []],
	["snow", "Слепить снежок (держи, глядя на снег)", KEY_C, []],
	["slot1", "Ячейка 1", KEY_1, []],
	["slot2", "Ячейка 2", KEY_2, []],
	["slot3", "Ячейка 3", KEY_3, []],
	["slot4", "Ячейка 4", KEY_4, []],
	["emote", "Жесты (держи)", KEY_R, []],
	["selfie", "Фотоаппарат: селфи", KEY_F, []],
	["sleep", "Лечь спать у огня", KEY_Z, []],
	["mic", "Микрофон вкл / выкл", KEY_M, []],
	["invite", "Пригласить друзей (Steam)", KEY_I, []],
]

static var codes := {}          # id -> код
static var _inited := false

static func ensure() -> void:
	if _inited:
		return
	_inited = true
	for q in LIST:
		codes[q[0]] = q[2]
	var c := ConfigFile.new()
	if c.load(Cfg.path()) == OK and c.has_section("keys"):
		for q in LIST:
			var v = c.get_value("keys", q[0], q[2])
			if typeof(v) == TYPE_INT and v != 0 and v != KEY_ESCAPE:
				codes[q[0]] = v
	_fix_doubles()
	apply()

## После ручной правки файла одна клавиша могла попасть на два действия — второму вернём своё.
static func _fix_doubles() -> void:
	var seen := {}
	for q in LIST:
		var k: int = codes[q[0]]
		if k != 0 and seen.has(k):
			k = q[2] if not codes.values().has(q[2]) else 0
			codes[q[0]] = k
		seen[k] = true

static func action(id: String) -> StringName:
	return StringName("k_" + id)

static func event_for(k: int) -> InputEvent:
	if k < 0:
		var m := InputEventMouseButton.new()
		m.button_index = -k as MouseButton
		return m
	var e := InputEventKey.new()
	e.physical_keycode = k as Key
	return e

## Заново собирает InputMap из codes.
static func apply() -> void:
	var used := codes.values()
	for q in LIST:
		var a := action(q[0])
		if InputMap.has_action(a):
			InputMap.erase_action(a)
		InputMap.add_action(a, 0.2)
		if codes[q[0]] != 0:
			InputMap.action_add_event(a, event_for(codes[q[0]]))
		for alt: int in q[3]:
			if not used.has(alt):
				InputMap.action_add_event(a, event_for(alt))

static func save() -> void:
	ensure()
	if not Cfg.can_save():
		return
	var c := ConfigFile.new()
	c.load(Cfg.path())
	if c.has_section("keys"):
		c.erase_section("keys")
	for q in LIST:
		if codes[q[0]] != q[2]:
			c.set_value("keys", q[0], codes[q[0]])
	c.save(Cfg.path())

static func code(id: String) -> int:
	ensure()
	return codes.get(id, 0)

static func default_code(id: String) -> int:
	for q in LIST:
		if q[0] == id:
			return q[2]
	return 0

static func label(id: String) -> String:
	for q in LIST:
		if q[0] == id:
			return q[1]
	return id

## Какое действие уже на этой клавише ("" — свободна).
static func owner_of(k: int, except := "") -> String:
	ensure()
	for q in LIST:
		if q[0] != except and codes[q[0]] == k:
			return q[0]
	return ""

## Назначить клавишу. Занята другим действием — меняем местами; возвращает id того действия ("" — не было).
static func bind(id: String, k: int) -> String:
	ensure()
	var other := owner_of(k, id)
	if other != "":
		codes[other] = codes[id]
	codes[id] = k
	apply()
	save()
	return other

static func reset_all() -> void:
	ensure()
	for q in LIST:
		codes[q[0]] = q[2]
	apply()
	save()

## Код из события: клавиша (физическая) или кнопка мыши; 0 — не подходит.
static func code_of(e: InputEvent) -> int:
	if e is InputEventKey:
		var k: int = e.physical_keycode if e.physical_keycode != 0 else e.keycode
		return k
	if e is InputEventMouseButton:
		return -e.button_index
	return 0

# ---------- проверки в игре ----------

## Действие зажато (клавиша или кнопка мыши держится).
static func held(id: String) -> bool:
	ensure()
	return Input.is_action_pressed(action(id))

## Событие — нажатие действия (без автоповтора).
static func hit(e: InputEvent, id: String) -> bool:
	ensure()
	return e.is_action_pressed(action(id))

## Событие — отпускание действия.
static func let(e: InputEvent, id: String) -> bool:
	ensure()
	return e.is_action_released(action(id))

## Событие относится к действию (нажатие или отпускание, без автоповтора).
static func is_of(e: InputEvent, id: String) -> bool:
	ensure()
	return e.is_action(action(id)) and not e.is_echo()

## Это событие — клавиша какого-то игрового действия (отладочные клавиши тогда молчат).
static func used(e: InputEvent) -> bool:
	ensure()
	for q in LIST:
		if e.is_action(action(q[0])):
			return true
	return false

# ---------- названия ----------

const RU := {
	KEY_SPACE: "Пробел", KEY_SHIFT: "Shift", KEY_CTRL: "Ctrl", KEY_ALT: "Alt", KEY_META: "Cmd",
	KEY_TAB: "Tab", KEY_ENTER: "Enter", KEY_KP_ENTER: "Enter", KEY_BACKSPACE: "Backspace",
	KEY_CAPSLOCK: "Caps Lock", KEY_UP: "↑", KEY_DOWN: "↓", KEY_LEFT: "←", KEY_RIGHT: "→",
	KEY_DELETE: "Delete", KEY_INSERT: "Insert", KEY_HOME: "Home", KEY_END: "End",
	KEY_PAGEUP: "PgUp", KEY_PAGEDOWN: "PgDn", KEY_QUOTELEFT: "`",
}
const MOUSE := {
	MOUSE_BUTTON_LEFT: "ЛКМ", MOUSE_BUTTON_RIGHT: "ПКМ", MOUSE_BUTTON_MIDDLE: "СКМ",
	MOUSE_BUTTON_WHEEL_UP: "Колесо ↑", MOUSE_BUTTON_WHEEL_DOWN: "Колесо ↓",
	MOUSE_BUTTON_WHEEL_LEFT: "Колесо ←", MOUSE_BUTTON_WHEEL_RIGHT: "Колесо →",
	MOUSE_BUTTON_XBUTTON1: "Мышь 4", MOUSE_BUTTON_XBUTTON2: "Мышь 5",
}

## Название клавиши по коду: «E», «Пробел», «ЛКМ», «Колесо ↑».
static func key_name(k: int) -> String:
	if k == 0:
		return "—"
	if k < 0:
		return MOUSE.get(-k, "Мышь %d" % -k)
	if RU.has(k):
		return RU[k]
	if k >= KEY_KP_0 and k <= KEY_KP_9:
		return "Num %d" % (k - KEY_KP_0)
	var s := OS.get_keycode_string(k as Key)
	return s if s != "" else "?"

## Название клавиши действия сейчас (для подсказок): name("take") → «E».
static func name(id: String) -> String:
	return key_name(code(id))

## Подставить клавиши в текст: «{take} — взять» → «E — взять».
static func fill(s: String) -> String:
	if not s.contains("{"):
		return s
	for q in LIST:
		s = s.replace("{" + q[0] + "}", name(q[0]))
	return s
