extends CanvasLayer
## Записки путника (20.12.2026, просьба пользователя): книжка с лёгкими подсказками. Создаёт main.gd.
## Блокнот лежит в первом лагере у жаровни (main._camp_gear), берётся на E, носится в ячейке, Q — бросить.
## ПКМ с ним в руке (survival.book_cb) — раскрыть: бумажный разворот, рукописные заметки прошлого путника,
## каракули карандашом. Листать — A/D, стрелки, колесо, ЛКМ; закрыть — ПКМ или Esc (Esc паузу при этом не открывает).
## Пока открыта — герой стоит, мышь не крутит камеру (hero.ui_book). Мир при этом идёт: читать в опасном месте — на свой страх.
## Страницы про дальние места «проявляются», когда игрок там побывал (main.level — номер локации, назад пути нет).
## По сети: читает каждый у себя; что открыто — своё у каждого (по своему main.level).

const UI := preload("res://scripts/paper_ui.gd")
const Keys := preload("res://scripts/keys.gd")
const HAND := preload("res://assets/fonts/PlaypenSans.ttf")
const BOOK := Vector2(1180, 760)          # разворот вместе с обложкой (рисуем под высоту 900)
const PAGE_SZ := Vector2(552, 716)
const TOP := 152.0                        # первая линейка
const LINE := 38.0                        # шаг линеек
const TEXT_X := 82.0                      # отступ текста (за красной чертой)
const BODY_PX := 25
const MAX_LINES := 10                     # строк текста на странице (ниже — рисунок)
const DOODLE_K := 1.3                     # рисунок на странице крупнее
const DOODLE_Y := {"cow": [82.0, 72.0], "brazier": [60.0, 40.0], "fire": [100.0, 64.0], "berries": [62.0, 52.0],
	"moon": [70.0, 50.0], "friends": [86.0, 60.0], "forest": [114.0, 60.0], "ice": [45.0, 84.0],
	"cliff": [96.0, 72.0], "peak": [60.0, 72.0]}     # сколько рисунок занимает вверх и вниз от середины (до ×1,3)
const INK := Color(0.15, 0.22, 0.45)      # синие чернила
const TITLE_INK := Color(0.33, 0.17, 0.10)
const PENCIL := Color(0.26, 0.26, 0.31, 0.85)
const LEATHER := Color(0.42, 0.21, 0.13)

## Страницы. loc — вид локации, после которой страница проявляется (0 — сразу). doodle — каракуля внизу страницы.
const PAGES := [
	{"title": "Записки путника", "loc": 0, "doodle": "cow", "lines": [
		"Если ты это нашёл — значит, и твоя корова ушла в гору.",
		"Моя тоже. Записал, что понял по дороге.",
		"Держи. Мне уже не надо, а тебе пригодится.",
		"— путник"]},
	{"title": "Подножие", "loc": 0, "doodle": "brazier", "lines": [
		"Внизу тихо, зверей нет. Самое время собраться.",
		"Жаровню носи с собой: {take} — поднять, {use} — поставить.",
		"Ветки ищи у стволов сосен. Без них огня не будет.",
		"В горе есть пещера, а в ней — странная железная штука. На круг я так и не встал..."]},
	{"title": "Огонь и тепло", "loc": 0, "doodle": "fire", "lines": [
		"Чем выше, тем холоднее. Замёрзнешь — руки не слушаются.",
		"Поставь жаровню, подкинь ветки ({use}) — и грейся.",
		"Сухие дрова горят вдвое дольше веток.",
		"Чай из термоса греет даже лучше огня. Проверено."]},
	{"title": "Еда", "loc": 0, "doodle": "berries", "lines": [
		"Само ничего не заживает. Лечит только еда.",
		"На кустах ягоды, по три. Срывай по одной — {take}.",
		"Ягоды не отрастают. Оставь и другу.",
		"В брошенных рюкзаках бывает всякое. Странное — тоже."]},
	{"title": "Ночь", "loc": 0, "doodle": "moon", "lines": [
		"К восьми вечера будь у огня. После восьми олени... другие.",
		"Близко к свету они не подходят. Только смотрят.",
		"Ближе к полуночи у огня можно лечь спать — {sleep}.",
		"Хватит ли веток на всю ночь? Лучше, чтобы хватило."]},
	{"title": "Друзья", "loc": 0, "doodle": "friends", "lines": [
		"Вдвоём теплее. Упал друг — подойди и держи {take}.",
		"Коротко {take} — взять на руки. {throw} — поставить. Держи {throw} — бросить (не сильно!).",
		"{emote} — жесты, если слов не хватает.",
		"У жаровни лежал фотоаппарат. {selfie} — селфи. Улыбнись!"]},
	{"title": "Снежный лес", "loc": 1, "doodle": "forest", "lines": [
		"Под снегом бывает железо. Щёлк! Жми {jump} много раз.",
		"Охотники ставили их у ягод и рюкзаков. Не дураки.",
		"Днём олени милые. Днём.",
		"Если в тумане зовут — не спеши отвечать."]},
	{"title": "Царство льда", "loc": 2, "doodle": "ice", "lines": [
		"Лёд скользкий. Тормози ледорубами.",
		"Жаровня на голом льду протает и вмёрзнет. Ищи снег.",
		"Сосульки срываются от шагов. Голову береги.",
		"Тут кто-то большой. Он слышит бег. Иди тихо."]},
	{"title": "Крутые скалы", "loc": 3, "doodle": "cliff", "lines": [
		"Скалы крутые, но есть полки. Отдыхай на каждой.",
		"Козлы тут бодаются. Далеко. Очень далеко.",
		"Не стой у края, когда козёл на тебя смотрит.",
		"Ветер злой — грейся чаще."]},
	{"title": "Вершина?", "loc": 0, "doodle": "peak", "lines": [
		"С подножия видно дымок на самой макушке.",
		"Кто там топит печку? И почему пахнет чаем... и сеном?",
		"Я так и не дошёл.",
		"Дойдёшь — передай привет."]},
]
const LOCKED := ["Страница слиплась от снега.", "Сначала дойди туда сам —", "тогда проявится."]

var main: Node3D
var is_open := false
var spread := 0                 # номер разворота (по 2 страницы)
var reach := 0                  # до какого места дошли
var seen := [0]                 # виды локаций, где побывали (terrain.biome): их страницы видны
var _started := false
var dim: ColorRect
var ui: Control
var book: Control
var pages: Array[Control] = []
var help: Label
var _tw: Tween
var _hf := {}                   # шрифты от руки по толщине

func setup(m: Node3D) -> void:
	main = m
	main.survival.book_cb = toggle

func _init() -> void:
	layer = 25

func _ready() -> void:
	dim = ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.05, 0.035, 0.03, 0.62)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	ui = Control.new()
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ui)
	book = Control.new()
	book.size = BOOK
	book.pivot_offset = BOOK * 0.5
	book.mouse_filter = Control.MOUSE_FILTER_IGNORE
	book.draw.connect(_draw_cover)
	ui.add_child(book)
	for i in 2:
		var p := Control.new()
		p.size = PAGE_SZ
		p.position = Vector2(26.0 + i * (PAGE_SZ.x + 24.0), 22.0)
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		book.add_child(p)
		UI.paper(p, 8.0, 3.0, Color(0.98, 0.94, 0.84))
		p.draw.connect(_draw_page.bind(p, i))
		pages.append(p)
	help = UI.label(_help_text(), 22, 700, Color(1, 0.97, 0.9))
	help.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.03, 0.85))
	help.add_theme_constant_override("outline_size", 8)
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ui.add_child(help)
	get_viewport().size_changed.connect(_fit)
	_fit()
	_show(false)

## Всё нарисовано под высоту 900 (как меню паузы) — на другом экране растягиваем.
func _fit() -> void:
	var vp := get_viewport().get_visible_rect().size
	var k := minf(vp.y / 900.0, vp.x / 1240.0)
	ui.scale = Vector2.ONE * k
	ui.size = vp / k
	book.position = (ui.size - BOOK) * 0.5 + Vector2(0, 14)
	help.size = Vector2(ui.size.x, 30)
	help.position = Vector2(0, maxf(4.0, book.position.y - 36.0))     # над книжкой: внизу ячейки

func _show(on: bool) -> void:
	dim.visible = on
	ui.visible = on

func hand(weight: int) -> FontVariation:
	if not _hf.has(weight):
		var f := FontVariation.new()
		f.base_font = HAND
		f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
		_hf[weight] = f
	return _hf[weight]

func spreads() -> int:
	return ceili(PAGES.size() / 2.0)

func unlocked(i: int) -> bool:
	return i < PAGES.size() and int(PAGES[i].loc) in seen

# ---------- открыть / закрыть ----------
func toggle() -> void:
	if is_open:
		close()
	else:
		open()

func can_open() -> bool:
	var h: CharacterBody3D = main.hero
	if h == null or h.limp() or h.dead or h.carried_by != 0 or main.survival.held_id() != "notebook":
		return false
	if main.pause != null and main.pause.is_open:
		return false
	return not (main.emote_wheel != null and main.emote_wheel.open)

func open() -> void:
	if is_open or not can_open():
		return
	is_open = true
	help.text = _help_text()
	main.hero.ui_book = true
	main.hero.charge = -1.0
	_show(true)
	_redraw()
	if _tw:
		_tw.kill()
	book.scale = Vector2.ONE * 0.92
	book.rotation = -0.03
	ui.modulate.a = 0.0
	dim.modulate.a = 0.0
	_tw = create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tw.tween_property(book, "scale", Vector2.ONE, 0.22)
	_tw.tween_property(book, "rotation", -0.006, 0.22)
	_tw.tween_property(ui, "modulate:a", 1.0, 0.14)
	_tw.tween_property(dim, "modulate:a", 1.0, 0.14)

func close() -> void:
	if not is_open:
		return
	is_open = false
	if main.hero != null:
		main.hero.ui_book = false
	if _tw:
		_tw.kill()
	_show(false)

func flip(d: int) -> void:
	var n := clampi(spread + d, 0, spreads() - 1)
	if n == spread:
		return
	spread = n
	_redraw()
	# лёгкий «перелист»: страница чуть съезжает и проявляется
	for i in 2:
		var p := pages[i]
		p.modulate.a = 0.0
		var x0 := 26.0 + i * (PAGE_SZ.x + 24.0)
		p.position.x = x0 + 14.0 * d
		var tw := p.create_tween().set_parallel()
		tw.tween_property(p, "modulate:a", 1.0, 0.16).set_delay(0.05 * i if d > 0 else 0.05 * (1 - i))
		tw.tween_property(p, "position:x", x0, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _redraw() -> void:
	book.queue_redraw()
	for p in pages:
		p.queue_redraw()

func _process(_dt: float) -> void:
	if main == null:
		return
	# новые места — новые страницы проявляются
	var lv: int = main.level
	if lv > reach:
		var had := false
		var fresh := []
		for l in range(reach + 1, lv + 1):
			fresh.append(main.terrain.biome(l))
		seen.append_array(fresh)
		for i in PAGES.size():
			if int(PAGES[i].loc) in fresh:
				had = true
		reach = lv
		if _started and had and main.survival.count("notebook") > 0 and main.survival.brazier != null:
			main.survival.brazier.toast.emit("В записках путника проявилась новая страница", main.hero)
		if is_open:
			_redraw()
	_started = true
	if is_open and not can_open():
		close()

func _input(e: InputEvent) -> void:
	if not is_open:
		return
	if e is InputEventKey:
		if e.pressed and not e.echo:
			if e.keycode == KEY_ESCAPE:
				close()
			elif Keys.hit(e, "left") or e.keycode == KEY_LEFT:
				flip(-1)
			elif Keys.hit(e, "right") or e.keycode == KEY_RIGHT:
				flip(1)
			elif Keys.hit(e, "use"):
				close()
		get_viewport().set_input_as_handled()     # пока читаешь — клавиши у книжки (Esc паузу не откроет)
	elif e is InputEventMouseButton:
		if e.pressed and Keys.hit(e, "left"):
			flip(-1)
		elif e.pressed and Keys.hit(e, "right"):
			flip(1)
		elif e.pressed and Keys.hit(e, "use"):
			close()
		elif e.pressed:
			match e.button_index:
				MOUSE_BUTTON_RIGHT:
					close()
				MOUSE_BUTTON_LEFT, MOUSE_BUTTON_WHEEL_DOWN:
					flip(1)
				MOUSE_BUTTON_WHEEL_UP:
					flip(-1)
		get_viewport().set_input_as_handled()
	elif e is InputEventMouseMotion:
		get_viewport().set_input_as_handled()

## Подсказка над книжкой — клавиши из настроек.
func _help_text() -> String:
	var lr := Keys.name("left") + " / " + Keys.name("right")
	var u := Keys.name("use")
	return lr + " — листать      " + (u + " или " if u != "Esc" else "") + "Esc — закрыть"

# ---------- рисование ----------
func _draw_cover() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = LEATHER
	sb.set_corner_radius_all(26)
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 26
	sb.shadow_offset = Vector2(6, 14)
	sb.border_color = LEATHER.darkened(0.3)
	sb.set_border_width_all(4)
	book.draw_style_box(sb, Rect2(Vector2.ZERO, BOOK))
	# потёртости кожи и строчка по краю
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for k in 40:
		var p := Vector2(rng.randf_range(10, BOOK.x - 10), rng.randf_range(10, BOOK.y - 10))
		book.draw_circle(p, rng.randf_range(3, 14), Color(1, 0.85, 0.6, 0.04))
	var st := Color(0.86, 0.72, 0.5, 0.55)
	var x := 16.0
	while x < BOOK.x - 16:
		book.draw_line(Vector2(x, 9), Vector2(x + 9, 9), st, 2.0)
		book.draw_line(Vector2(x, BOOK.y - 9), Vector2(x + 9, BOOK.y - 9), st, 2.0)
		x += 17.0
	# корешок посередине
	var cx := BOOK.x * 0.5
	book.draw_rect(Rect2(cx - 14, 14, 28, BOOK.y - 28), LEATHER.darkened(0.35))
	# ленточка-закладка свисает снизу
	book.draw_colored_polygon(PackedVector2Array([Vector2(cx + 30, BOOK.y - 30), Vector2(cx + 48, BOOK.y - 30), Vector2(cx + 50, BOOK.y + 34), Vector2(cx + 40, BOOK.y + 24), Vector2(cx + 31, BOOK.y + 36)]), Color(0.80, 0.18, 0.17))

func _wob(p: Vector2, k: float) -> Vector2:
	return p + Vector2(sin(p.y * 0.13 + k * 3.1), cos(p.x * 0.11 + k * 1.7)) * 1.3

func _line(c: Control, pts: Array, col: Color, w := 3.0, closed := false, k := 0.0) -> void:
	var out := PackedVector2Array()
	for p: Vector2 in pts:
		out.append(_wob(p, k))
	if closed and out.size() > 0:
		out.append(out[0])
	c.draw_polyline(out, col, w, true)

func _ell(o: Vector2, r: Vector2, a0 := 0.0, a1 := TAU, n := 28) -> Array:
	var out := []
	for i in n + 1:
		var a := lerpf(a0, a1, float(i) / n)
		out.append(o + Vector2(cos(a) * r.x, sin(a) * r.y))
	return out

func _fill(c: Control, pts: Array, col: Color) -> void:
	var out := PackedVector2Array()
	for p: Vector2 in pts:
		out.append(p)
	if out.size() > 2 and out[0].is_equal_approx(out[out.size() - 1]):
		out.remove_at(out.size() - 1)
	c.draw_colored_polygon(out, col)

## Перенос слов по ширине.
func wrap_text(text: String, f: Font, px: int, w: float) -> PackedStringArray:
	var out := PackedStringArray()
	var cur := ""
	for word in text.split(" "):
		var t := word if cur == "" else cur + " " + word
		if cur != "" and f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > w:
			out.append(cur)
			cur = word
		else:
			cur = t
	if cur != "":
		out.append(cur)
	return out

## Сколько строк займёт текст страницы (для проверки, что всё влезло).
func page_lines(i: int) -> int:
	var n := 0
	var w := PAGE_SZ.x - TEXT_X - 34.0
	for s: String in PAGES[i].lines:
		n += wrap_text(Keys.fill(s), hand(500), BODY_PX, w - 18.0).size()
	return n

func _draw_page(c: Control, side: int) -> void:
	var i := spread * 2 + side
	var W := PAGE_SZ.x
	var H := PAGE_SZ.y
	# тень у корешка
	for k in 8:
		var a := 0.10 * (1.0 - k / 8.0)
		var x := W - (k + 1) * 4.0 if side == 0 else k * 4.0
		c.draw_rect(Rect2(x, 0, 4.0, H), Color(0.35, 0.22, 0.1, a))
	# линейки и поля
	var y := TOP
	while y < H - 30:
		c.draw_line(Vector2(18, y), Vector2(W - 18, y), Color(0.42, 0.58, 0.85, 0.22), 1.5)
		y += LINE
	c.draw_line(Vector2(TEXT_X - 16, 26), Vector2(TEXT_X - 16, H - 20), Color(0.86, 0.36, 0.32, 0.30), 1.5)
	if i >= PAGES.size():
		return
	var pg: Dictionary = PAGES[i]
	var rng := RandomNumberGenerator.new()
	rng.seed = 1000 + i * 17
	# пятнышки: кружок от кружки чая, капли
	if i % 3 == 1:
		var cc := Vector2(rng.randf_range(W * 0.55, W - 90), rng.randf_range(60, 130))
		c.draw_arc(cc, 46, 0.4, TAU - 0.3, 40, Color(0.55, 0.36, 0.18, 0.14), 6.0, true)
		c.draw_arc(cc, 41, 1.2, 4.5, 30, Color(0.55, 0.36, 0.18, 0.08), 3.0, true)
	for k in 3:
		c.draw_circle(Vector2(rng.randf_range(40, W - 40), rng.randf_range(40, H - 40)), rng.randf_range(2, 6), Color(0.45, 0.32, 0.2, 0.10))
	# загнутый уголок снаружи внизу
	var fx := W if side == 1 else 0.0
	var sx := -1.0 if side == 1 else 1.0
	var f := 44.0
	c.draw_colored_polygon(PackedVector2Array([Vector2(fx, H - f), Vector2(fx + sx * f, H), Vector2(fx, H)]), LEATHER)
	c.draw_colored_polygon(PackedVector2Array([Vector2(fx, H - f), Vector2(fx + sx * f, H), Vector2(fx + sx * f, H - f)]), Color(0.90, 0.84, 0.70))
	c.draw_line(Vector2(fx, H - f), Vector2(fx + sx * f, H), Color(0.5, 0.4, 0.3, 0.5), 1.5)
	var vis := unlocked(i)
	var ink := INK if vis else Color(0.45, 0.45, 0.5, 0.55)
	# заголовок, чуть вкось, с подчёркиванием-каракулей
	var tf := hand(800)
	var title: String = pg.title if vis else "? ? ?"
	var tpx := 40 if i > 0 else 46
	c.draw_set_transform(Vector2(TEXT_X - 6, 96), -0.025 + rng.randf_range(-0.01, 0.01))
	c.draw_string(tf, Vector2.ZERO, title, HORIZONTAL_ALIGNMENT_LEFT, -1, tpx, TITLE_INK if vis else ink)
	var tw := tf.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, tpx).x
	_line(c, [Vector2(-4, 12), Vector2(tw * 0.5, 9), Vector2(tw + 6, 13)], Color(0.86, 0.36, 0.3, 0.6 if vis else 0.25), 3.0, false, i)
	c.draw_set_transform(Vector2.ZERO)
	# текст по линейкам
	var bf := hand(500)
	var row := 0
	var lines: Array = pg.lines if vis else LOCKED
	var w := W - TEXT_X - 34.0
	for s0: String in lines:
		var s := Keys.fill(s0)        # {take} → клавиша из настроек
		var signed := s.begins_with("— ")
		var parts := wrap_text(s, bf, BODY_PX, w - 18.0)
		for j in parts.size():
			if row >= MAX_LINES:
				break
			var by := TOP + row * LINE - 8.0
			var lean := rng.randf_range(-0.008, 0.008)
			var x0 := TEXT_X + (18.0 if j > 0 or not vis or signed else 0.0)
			if signed:
				x0 = W - 60.0 - bf.get_string_size(parts[j], HORIZONTAL_ALIGNMENT_LEFT, -1, BODY_PX).x
			c.draw_set_transform(Vector2(x0, by), lean)
			if j == 0 and vis and not signed:
				c.draw_string(bf, Vector2.ZERO, "•", HORIZONTAL_ALIGNMENT_LEFT, -1, BODY_PX, Color(0.86, 0.36, 0.3, 0.8))
				c.draw_set_transform(Vector2(x0 + 18.0, by), lean)
			c.draw_string(bf, Vector2.ZERO, parts[j], HORIZONTAL_ALIGNMENT_LEFT, -1, BODY_PX, ink)
			row += 1
		c.draw_set_transform(Vector2.ZERO)
	# каракуля под текстом: крупнее (×1,3) и выше, без пустой середины (замечания 20.12.2026);
	# на длинной странице — сразу под последней строкой
	var ext: Array = DOODLE_Y.get(pg.doodle, [80.0, 70.0])
	var dc := Vector2(W * 0.5 + (60.0 if side == 0 else -40.0), maxf(H - 238.0, TOP + (row - 1) * LINE + 22.0 + ext[0] * DOODLE_K))
	dc.y = minf(dc.y, H - 34.0 - ext[1] * DOODLE_K)
	c.draw_set_transform(dc, 0.0, Vector2.ONE * DOODLE_K)
	if vis:
		_doodle(c, pg.doodle, Vector2.ZERO, 1.0)
	else:
		_doodle(c, pg.doodle, Vector2.ZERO, 0.16)
	c.draw_set_transform(Vector2.ZERO)
	if not vis:
		# снег поверх: размытые пятна
		for k in 9:
			var sp := dc + Vector2(rng.randf_range(-110, 110), rng.randf_range(-70, 60))
			var sr := rng.randf_range(16, 38)
			for r in 4:
				c.draw_circle(sp, sr * (1.0 - r * 0.2), Color(1, 1, 1, 0.09))
	# номер страницы
	var num := "— %d —" % (i + 1)
	var nf := hand(500)
	var nw := nf.get_string_size(num, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	c.draw_string(nf, Vector2(W * 0.5 - nw * 0.5, H - 16), num, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.4, 0.35, 0.3, 0.7))

## Каракули цветными карандашами. a — насколько видно (непроявленная страница — еле-еле).
func _doodle(c: Control, id: String, o: Vector2, a: float) -> void:
	var pen := Color(PENCIL.r, PENCIL.g, PENCIL.b, PENCIL.a * a)
	var red := Color(0.86, 0.26, 0.22, 0.8 * a)
	var org := Color(0.98, 0.58, 0.18, 0.75 * a)
	var yel := Color(1.0, 0.82, 0.28, 0.65 * a)
	var blu := Color(0.45, 0.70, 0.95, 0.55 * a)
	var grn := Color(0.35, 0.62, 0.36, 0.7 * a)
	match id:
		"cow":
			_fill(c, _ell(o + Vector2(0, -6), Vector2(62, 50)), Color(1, 1, 1, 0.7 * a))
			_line(c, _ell(o + Vector2(0, -6), Vector2(62, 50)), pen, 3.0, false, 1)
			_fill(c, _ell(o + Vector2(-30, -28), Vector2(18, 13)), pen)
			_fill(c, _ell(o + Vector2(32, -6), Vector2(12, 16)), pen)
			_fill(c, _ell(o + Vector2(0, 26), Vector2(44, 24)), Color(0.98, 0.7, 0.72, 0.75 * a))
			_line(c, _ell(o + Vector2(0, 26), Vector2(44, 24)), pen, 2.5, false, 2)
			c.draw_circle(o + Vector2(-14, 26), 5, pen)
			c.draw_circle(o + Vector2(14, 26), 5, pen)
			c.draw_circle(o + Vector2(-22, -14), 5, pen)
			c.draw_circle(o + Vector2(22, -14), 5, pen)
			_line(c, [o + Vector2(-40, -48), o + Vector2(-50, -70), o + Vector2(-38, -76)], pen, 3.0)
			_line(c, [o + Vector2(40, -48), o + Vector2(50, -70), o + Vector2(38, -76)], pen, 3.0)
			_line(c, _ell(o + Vector2(-74, -20), Vector2(16, 8)), pen, 2.5)
			_line(c, _ell(o + Vector2(74, -20), Vector2(16, 8)), pen, 2.5)
			# колокольчик
			_fill(c, [o + Vector2(-9, 52), o + Vector2(9, 52), o + Vector2(14, 70), o + Vector2(-14, 70)], yel)
			_line(c, [o + Vector2(-9, 52), o + Vector2(9, 52), o + Vector2(14, 70), o + Vector2(-14, 70)], pen, 2.0, true)
		"brazier":
			_fill(c, _ell(o + Vector2(0, -10), Vector2(64, 30), 0.0, PI), Color(0.4, 0.4, 0.45, 0.35 * a))
			_line(c, _ell(o + Vector2(0, -10), Vector2(64, 30), 0.0, PI), pen, 3.0)
			_line(c, [o + Vector2(-64, -10), o + Vector2(64, -10)], pen, 3.0)
			for x in [-40.0, 0.0, 40.0]:
				_line(c, [o + Vector2(x * 0.8, 18), o + Vector2(x * 1.15, 60)], pen, 3.0)
			for q in [[-28.0, 38.0, org], [4.0, 56.0, red], [32.0, 34.0, org], [6.0, 30.0, yel]]:
				var x: float = q[0]
				var h: float = q[1]
				_fill(c, [o + Vector2(x - 16, -12), o + Vector2(x - 8, -12 - h * 0.6), o + Vector2(x + 2, -12 - h), o + Vector2(x + 6, -12 - h * 0.55), o + Vector2(x + 16, -12)], q[2])
		"fire":
			_line(c, [o + Vector2(-70, 50), o + Vector2(60, 20)], Color(0.55, 0.33, 0.18, 0.9 * a), 12.0)
			_line(c, [o + Vector2(-60, 20), o + Vector2(70, 50)], Color(0.48, 0.28, 0.15, 0.9 * a), 12.0)
			_fill(c, [o + Vector2(-38, 30), o + Vector2(-26, -20), o + Vector2(-6, -70), o + Vector2(6, -30), o + Vector2(22, -56), o + Vector2(38, 30)], org)
			_fill(c, [o + Vector2(-18, 30), o + Vector2(-6, -16), o + Vector2(4, -38), o + Vector2(18, 30)], yel)
			_line(c, [o + Vector2(-38, 30), o + Vector2(-26, -20), o + Vector2(-6, -70), o + Vector2(6, -30), o + Vector2(22, -56), o + Vector2(38, 30)], pen, 2.5)
			for s in [-1.0, 1.0]:
				_line(c, [o + Vector2(s * 70, -40), o + Vector2(s * 78, -55), o + Vector2(s * 70, -70), o + Vector2(s * 78, -85)], red, 2.5)
		"berries":
			_fill(c, _ell(o + Vector2(0, 0), Vector2(84, 50)), Color(0.35, 0.62, 0.36, 0.35 * a))
			for k in 7:
				_line(c, _ell(o + Vector2(-60 + k * 20, -20 + (k % 2) * 14), Vector2(22, 20), PI, TAU), grn, 2.5)
			_line(c, _ell(o, Vector2(84, 50), 0.0, PI), grn, 2.5)
			for q in [Vector2(-30, -6), Vector2(8, 10), Vector2(40, -14)]:
				c.draw_circle(o + q, 14, red)
				c.draw_circle(o + q + Vector2(-4, -5), 4, Color(1, 1, 1, 0.7 * a))
				_line(c, _ell(o + q, Vector2(14, 14)), pen, 2.0)
			c.draw_string(hand(700), o + Vector2(64, -40), "×3", HORIZONTAL_ALIGNMENT_LEFT, -1, 30, red)
		"moon":
			c.draw_circle(o + Vector2(-50, -30), 40, yel)
			c.draw_circle(o + Vector2(-34, -40), 36, Color(0.98, 0.94, 0.84, a))
			_line(c, _ell(o + Vector2(-50, -30), Vector2(40, 40), 0.9, 5.3), pen, 2.5)
			for s: Vector2 in [Vector2(30, -60), Vector2(80, -20), Vector2(-90, 40)]:
				_line(c, [o + s + Vector2(-8, 0), o + s + Vector2(8, 0)], pen, 2.0)
				_line(c, [o + s + Vector2(0, -8), o + s + Vector2(0, 8)], pen, 2.0)
			# из тёмных кустов светятся глаза с рогами
			_fill(c, _ell(o + Vector2(40, 46), Vector2(70, 30)), Color(0.2, 0.2, 0.26, 0.6 * a))
			c.draw_circle(o + Vector2(26, 42), 5, Color(1.0, 0.9, 0.3, a))
			c.draw_circle(o + Vector2(48, 42), 5, Color(1.0, 0.9, 0.3, a))
			_line(c, [o + Vector2(24, 30), o + Vector2(14, 8), o + Vector2(6, 0)], pen, 2.5)
			_line(c, [o + Vector2(14, 8), o + Vector2(22, -2)], pen, 2.5)
			_line(c, [o + Vector2(50, 30), o + Vector2(60, 8), o + Vector2(68, 0)], pen, 2.5)
			_line(c, [o + Vector2(60, 8), o + Vector2(52, -2)], pen, 2.5)
		"friends":
			for s in [-1.0, 1.0]:
				var p := o + Vector2(s * 40, 0)
				_line(c, _ell(p + Vector2(0, -40), Vector2(16, 16)), pen, 3.0)
				_line(c, [p + Vector2(0, -24), p + Vector2(0, 24)], pen, 3.0)
				_line(c, [p + Vector2(0, 24), p + Vector2(-14, 58)], pen, 3.0)
				_line(c, [p + Vector2(0, 24), p + Vector2(14, 58)], pen, 3.0)
				_line(c, [p + Vector2(0, -10), p + Vector2(-s * 40, 6)], pen, 3.0)
				_line(c, [p + Vector2(0, -10), p + Vector2(s * 24, -32)], pen, 3.0)
				c.draw_arc(p + Vector2(0, -38), 7, 0.4, 2.7, 10, pen, 2.0)
			# сердечко
			var hc := o + Vector2(0, -78)
			_fill(c, [hc + Vector2(0, 18), hc + Vector2(-18, 0), hc + Vector2(-16, -10), hc + Vector2(-8, -14), hc + Vector2(0, -6), hc + Vector2(8, -14), hc + Vector2(16, -10), hc + Vector2(18, 0)], red)
		"forest":
			for q in [[-70.0, 1.0], [-20.0, 1.3], [80.0, 0.9]]:
				var p: Vector2 = o + Vector2(q[0], 40)
				var s: float = q[1]
				_fill(c, [p + Vector2(-34, 0) * s, p + Vector2(0, -110) * s, p + Vector2(34, 0) * s], Color(0.35, 0.55, 0.42, 0.45 * a))
				_line(c, [p + Vector2(-34, 0) * s, p + Vector2(0, -110) * s, p + Vector2(34, 0) * s], pen, 2.5, true)
				_line(c, [p, p + Vector2(0, 14) * s], pen, 4.0)
			# капкан: дуга с зубьями
			var t := o + Vector2(38, 58)
			_line(c, _ell(t, Vector2(30, 14), PI, TAU), pen, 3.0)
			var teeth := []
			for k in 9:
				teeth.append(t + Vector2(-28 + k * 7, -10 - (k % 2) * 8))
			_line(c, teeth, pen, 2.0)
			c.draw_string(hand(800), t + Vector2(36, -6), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, red)
		"ice":
			var wave := []
			for k in 13:
				wave.append(o + Vector2(-110 + k * 18, -40 + sin(k * 0.8) * 12))
			_line(c, wave, blu, 4.0)
			for k in 6:
				var p := o + Vector2(-90 + k * 34, -34 + sin(k * 1.4) * 10)
				var h := 26.0 + (k % 3) * 14
				_fill(c, [p + Vector2(-7, 0), p + Vector2(0, h), p + Vector2(7, 0)], blu)
				_line(c, [p + Vector2(-7, 0), p + Vector2(0, h), p + Vector2(7, 0)], pen, 1.5)
			# человечек скользит
			var m := o + Vector2(-10, 60)
			_line(c, _ell(m + Vector2(0, -26), Vector2(10, 10)), pen, 2.5)
			_line(c, [m + Vector2(0, -16), m + Vector2(-6, 6), m + Vector2(-20, 20)], pen, 2.5)
			_line(c, [m + Vector2(-6, 6), m + Vector2(10, 20)], pen, 2.5)
			_line(c, [m + Vector2(-2, -8), m + Vector2(-22, -18)], pen, 2.5)
			_line(c, [m + Vector2(-2, -8), m + Vector2(18, -20)], pen, 2.5)
			for k in 3:
				_line(c, [m + Vector2(30 + k * 6, -14 + k * 12), m + Vector2(60 + k * 6, -14 + k * 12)], pen, 2.0)
			_line(c, [o + Vector2(-110, 82), o + Vector2(110, 82)], blu, 3.0)
		"cliff":
			var ridge := [o + Vector2(-110, 70), o + Vector2(-70, 20), o + Vector2(-40, 20), o + Vector2(-10, -40), o + Vector2(20, -40), o + Vector2(50, -90), o + Vector2(80, -60), o + Vector2(110, 70)]
			_fill(c, ridge, Color(0.45, 0.42, 0.45, 0.3 * a))
			_line(c, ridge, pen, 3.0)
			# козлиная голова с рогами
			var g := o + Vector2(-60, -40)
			_line(c, _ell(g, Vector2(14, 20)), pen, 2.5)
			_line(c, _ell(g + Vector2(-14, -18), Vector2(14, 14), 0.5, 5.2), pen, 3.0)
			_line(c, _ell(g + Vector2(14, -18), Vector2(14, 14), -2.0, 2.6), pen, 3.0)
			_line(c, [g + Vector2(-4, 20), g + Vector2(0, 32), g + Vector2(4, 20)], pen, 2.0)
			# дуга полёта
			_line(c, _ell(g + Vector2(70, 10), Vector2(60, 40), PI, TAU), Color(red.r, red.g, red.b, 0.5 * a), 2.0)
			c.draw_string(hand(700), g + Vector2(46, -38), "у-ух", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, red)
		"peak":
			var m := [o + Vector2(-110, 70), o + Vector2(0, -50), o + Vector2(110, 70)]
			_fill(c, m, Color(0.75, 0.82, 0.92, 0.45 * a))
			_line(c, m, pen, 3.0)
			# избушка с трубой и дымом
			var hs := o + Vector2(0, -50)
			_fill(c, [hs + Vector2(-16, 0), hs + Vector2(-16, -18), hs + Vector2(0, -30), hs + Vector2(16, -18), hs + Vector2(16, 0)], Color(0.6, 0.38, 0.2, 0.8 * a))
			_line(c, [hs + Vector2(8, -24), hs + Vector2(8, -34)], pen, 3.0)
			var sm := []
			for k in 14:
				sm.append(hs + Vector2(8 + sin(k * 0.9) * 8 + k * 2.5, -36 - k * 4))
			_line(c, sm, pen, 2.0)
			c.draw_string(hand(800), o + Vector2(54, -40), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 64, red)
