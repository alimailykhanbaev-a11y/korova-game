extends CanvasLayer
## Итоги похода, когда погибли все (шаги 2 и 3; шаг 1 «Все погибли» делает down_screen).
## Листы из блокнота путника поверх потемневшего мира: «Докуда дошли» → гора «Кто где остался».
## Только вид. Подключение: add_child(screen); screen.show_trip(summary, is_host); сигналы again / to_menu.
## (Метод называется show_trip, а не show: show() у CanvasLayer уже занят самим Godot.)

signal again          # «Новая гора» (только хост / одиночная)
signal to_menu        # «В меню»

const PaperUI := preload("res://scripts/paper_ui.gd")
const Head := preload("res://scripts/hero_head.gd")
const Hat := preload("res://scripts/hero_hat.gd")
const Outfit := preload("res://scripts/outfit.gd")
const Place := preload("res://scripts/place_title.gd")
const FONT := preload("res://assets/fonts/PlaypenSans.ttf")

const INK := Color("3b2114")
const PAGE := Color("f7ebcf")
const SUN := Color("ffb842")
const RED := Color("c8372d")
const SPARE := [Color("d94f70"), Color("3e6fd1"), Color("8a4fbf")]   # нити и полосы при одинаковых куртках

const AUTO_FLIP := 9.0        # первый лист сам листается
const DEAF := 0.6             # столько от начала листа ввод не принимаем
const FLY := 0.35

const SHEET1 := Rect2(190, 60, 1220, 730)
const SHEET2 := Rect2(50, 26, 1500, 820)
const PICT := Rect2(76, 50, 1448, 746)
const MID := 720.0            # ось горы
const Y0 := 750.0             # 0 м
const Y1 := 180.0             # вершина
# полуширина горы по доле высоты
const SHAPE := [[-0.09, 450.0], [0.0, 400.0], [0.07, 362.0], [0.17, 318.0], [0.27, 262.0], [0.36, 238.0], [0.45, 222.0],
		[0.55, 176.0], [0.65, 136.0], [0.75, 112.0], [0.85, 70.0], [0.93, 46.0], [1.0, 20.0]]
# светлая сторона, теневая сторона
const ZONE_COL := {
	"foot": [Color("6e9b45"), Color("4f7a3a")], "forest": [Color("dce7f0"), Color("afc3d8")],
	"ice": [Color("8fd0e6"), Color("5a9cc4")], "crags": [Color("8a7f86"), Color("5c5468")],
}

## Заглушка вместо героя: то, что нужно hero_head.gd и hero_hat.gd, чтобы собрать одну голову для снимка.
class HeadDoll extends Node3D:
	var skin_color := Color(0.63, 0.50, 0.86)
	var skin_mats := []
	var remote := true
	var eyes_kind := 0
	var mouth_kind := 0
	var head: Node3D
	var _outline := StandardMaterial3D.new()

	func _init() -> void:
		_outline.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_outline.albedo_color = Color(0.1, 0.08, 0.12)
		_outline.cull_mode = BaseMaterial3D.CULL_FRONT
		_outline.grow = true
		_outline.grow_amount = 0.011

	func _mat(c: Color, rough := 0.8, metal := 0.0) -> StandardMaterial3D:
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = rough
		m.metallic = metal
		m.rim_enabled = true
		m.rim = 0.3
		m.rim_tint = 0.6
		m.next_pass = _outline
		return m

	func _bit_mat(c: Color, rough := 0.7) -> StandardMaterial3D:
		var m := _mat(c, rough)
		var thin: StandardMaterial3D = _outline.duplicate()
		thin.grow_amount = 0.005
		m.next_pass = thin
		return m

	func _part(parent: Node3D, mesh: Mesh, mat: Material, pos := Vector3.ZERO) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.position = pos
		parent.add_child(mi)
		return mi

var top := 2312.0
var best := 0.0
var dist := 0.0
var nights := 0
var zones: Array = []         # {kind, name, from, to, passed}
var players: Array = []       # {id, nick, jacket, look, deaths, mark: Color}
var marks: Array = []         # отметки на горе: {p, h, count, cause, place, at: Vector2, tag_y, order, last}
var host := true

var page := 0                 # 0 — не показано, 1 — итоги, 2 — гора
var t := 0.0                  # время листа
var skip := 0.0               # доиграть анимацию
var tag_step := 44.0

var dim: ColorRect
var stage: Control
var sheet1: Control
var sheet2: Control
var art: Control
var next_btn: Button
var again_btn: Button
var menu_btn: Button
var wait_label: Label

var _fonts := {}
var _heads := {}              # id игрока → снимок головы
var _edge_l := PackedVector2Array()
var _edge_r := PackedVector2Array()
var _ridge := PackedVector2Array()
var _deco := []
var _stars := []
var _trail := PackedVector2Array()
var _made := 0                # номер показа: снимки голов от прошлого раза выбрасываем

func _init() -> void:
	layer = 10
	visible = false

func _ready() -> void:
	dim = ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(Color("0d0908"), 0.62)
	dim.gui_input.connect(_click)
	add_child(dim)
	stage = Control.new()
	stage.size = Vector2(1600, 900)
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stage)
	sheet2 = _sheet(SHEET2)
	art = Control.new()
	art.position = PICT.position - SHEET2.position
	art.size = PICT.size
	art.clip_contents = true
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.draw.connect(_draw_mountain)
	sheet2.add_child(art)
	sheet1 = _sheet(SHEET1)
	sheet1.draw.connect(_draw_totals)
	next_btn = PaperUI.button("Дальше", Vector2(240, 52), 28, _press.bind("next"))
	_place(next_btn, Vector2(680, 822))
	again_btn = PaperUI.button("Новая гора", Vector2(260, 52), 28, _press.bind("again"))
	menu_btn = PaperUI.button("В меню", Vector2(220, 52), 28, _press.bind("menu"))
	_place(again_btn, Vector2(530, 820))
	_place(menu_btn, Vector2(850, 820))
	wait_label = PaperUI.label("Ждём, когда хост начнёт новую гору", 24, 600, PAGE)
	wait_label.add_theme_color_override("font_outline_color", INK)
	wait_label.add_theme_constant_override("outline_size", 8)
	wait_label.position = Vector2(370, 856)
	wait_label.size = Vector2(500, 36)
	wait_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stage.add_child(wait_label)

func _sheet(r: Rect2) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.position = r.position
	c.size = r.size
	stage.add_child(c)
	PaperUI.paper(c, 20.0, 13.0, PAGE)
	return c

func _place(b: Button, at: Vector2) -> void:
	b.position = at
	stage.add_child(b)
	b.size = b.custom_minimum_size
	b.resized.emit()      # размер не менялся с тех пор, как кнопка создана: бумагу под ней растягиваем сами

# ---------- что показывать ----------
static func _num(v: Variant, lo: float, hi: float, def := 0.0) -> float:
	if not (v is int or v is float) or not is_finite(float(v)):
		return def
	return clampf(float(v), lo, hi)

static func _str(v: Variant, n: int, def := "") -> String:
	return (v as String).strip_edges().left(n) if v is String and (v as String).strip_edges() != "" else def

static func _col(v: Variant) -> Color:
	if v is Color:
		return v
	if v is String and Color.html_is_valid(v):
		return Color.html(v)
	return Outfit.JACKETS[0][2]

static func _list(v: Variant) -> Array:
	return v if v is Array else []

func show_trip(summary: Variant, is_host: bool) -> void:
	var s: Dictionary = summary if summary is Dictionary else {}
	host = is_host
	_made += 1
	top = _num(s.get("top"), 100.0, 20000.0, 2312.0)
	best = _num(s.get("best"), 0.0, top)
	dist = _num(s.get("dist"), 0.0, 1.0e7)
	nights = int(_num(s.get("nights"), 0.0, 999.0))
	_take_zones(_list(s.get("zones")))
	_take_players(_list(s.get("players")), _list(s.get("deaths")))
	_build_mountain()
	_build_marks(_list(s.get("deaths")))
	_shoot_heads(_made)
	visible = true
	page = 1
	t = 0.0
	skip = 0.0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_tick()

func _take_zones(list: Array) -> void:
	zones.clear()
	for z: Variant in list.slice(0, 8):
		if not (z is Dictionary):
			continue
		var name_ := _str(z.get("name"), 24, "?")
		var key := (str(z.get("id", "")) + " " + name_).to_lower()
		var kind := "foot"
		if "лес" in key or "forest" in key or "snow" in key:
			kind = "forest"
		elif "льд" in key or "ice" in key:
			kind = "ice"
		elif "скал" in key or "crag" in key or "rock" in key:
			kind = "crags"
		var from := _num(z.get("from"), 0.0, top)
		zones.append({"kind": kind, "name": name_, "from": from, "to": _num(z.get("to"), from, top, top), "passed": z.get("passed") == true})
	if zones.is_empty():
		var names := ["Подножие", "Снежный лес", "Царство льда", "Крутые скалы"]
		var kinds := ["foot", "forest", "ice", "crags"]
		for i in 4:
			zones.append({"kind": kinds[i], "name": names[i], "from": top * i / 4.0, "to": top * (i + 1) / 4.0, "passed": best >= top * (i + 1) / 4.0})

func _take_players(list: Array, deaths: Array) -> void:
	players.clear()
	for p: Variant in list.slice(0, 4):
		if not (p is Dictionary):
			continue
		var look: Dictionary = p.get("look") if p.get("look") is Dictionary else {}
		players.append({"id": int(_num(p.get("id"), -1.0e12, 1.0e12, players.size() + 1)), "nick": _str(p.get("nick"), 24, "Путник"),
				"jacket": _col(p.get("jacket", look.get("jacket"))), "look": look, "deaths": int(_num(p.get("deaths"), 0.0, 999.0))})
	# погиб тот, кого нет в списке (вышел из игры) — добавляем, пока есть место
	for d: Variant in deaths:
		if d is Dictionary and players.size() < 4:
			var id := int(_num(d.get("pid"), -1.0e12, 1.0e12, -999.0))
			if _who(id) < 0:
				players.append({"id": id, "nick": "Путник", "jacket": Outfit.JACKETS[players.size()][2], "look": {}, "deaths": 0})
	var used: Array = []
	for i in players.size():
		var c: Color = players[i].jacket
		var same := used.any(func(u: Color) -> bool: return u.is_equal_approx(c))
		players[i].mark = SPARE[clampi(i - 1, 0, 2)] if same else c
		used.append(c)

func _who(id: int) -> int:
	for i in players.size():
		if players[i].id == id:
			return i
	return -1

## Где на листе эта высота.
func _y(h: float) -> float:
	return Y0 - clampf(h / top, 0.0, 1.0) * (Y0 - Y1)

func _half(f: float) -> float:
	for i in range(1, SHAPE.size()):
		if f <= SHAPE[i][0]:
			return lerpf(SHAPE[i - 1][1], SHAPE[i][1], inverse_lerp(SHAPE[i - 1][0], SHAPE[i][0], f))
	return SHAPE[SHAPE.size() - 1][1]

func _half_at(y: float) -> float:
	return _half((Y0 - y) / (Y0 - Y1))

## Край горы, хребет, деревья и звёзды — считаем один раз.
func _build_mountain() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = hash([int(top), zones.size(), str(zones[0].name), str(zones[-1].name)])
	_edge_l.clear()
	_edge_r.clear()
	_ridge.clear()
	var y := 800.0
	while y > Y1 - 1.0:
		var yy := maxf(y, Y1)
		var w := _half_at(yy)
		var n := minf(6.0, w * 0.2)
		_edge_l.append(Vector2(MID - w + r.randf_range(-n, n), yy))
		_edge_r.append(Vector2(MID + w + r.randf_range(-n, n), yy))
		_ridge.append(Vector2(MID + sin(yy * 0.031) * minf(26.0, w * 0.3) + r.randf_range(-n, n), yy))
		y -= 10.0
	_deco.clear()
	for z: Dictionary in zones:
		var lo := _y(z.from) - 24.0
		var hi := _y(z.to) + 26.0
		var count := int(clampf((lo - hi) * _half_at((lo + hi) * 0.5) / 2100.0, 0.0, 26.0))
		var put := []
		for i in count * 5:
			if put.size() >= count or lo <= hi:
				break
			var py := r.randf_range(hi, lo)
			var w := _half_at(py) - 30.0
			if w < 8.0:
				continue
			var q := Vector2(MID + r.randf_range(-w, w), py)
			if put.all(func(o: Vector2) -> bool: return q.distance_to(o) > 40.0):
				put.append(q)
		put.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.y < b.y)
		for q: Vector2 in put:
			_deco.append({"kind": z.kind, "at": q, "s": r.randf_range(0.8, 1.2)})
	_stars.clear()
	for i in 60:
		_stars.append(Vector3(r.randf_range(PICT.position.x, PICT.end.x), r.randf_range(PICT.position.y, 340.0), r.randf_range(0.8, 2.0)))
	# тропа до рекорда: зигзаг по склону
	_trail.clear()
	var end := _y(best)
	var steps := maxi(2, int((Y0 - end) / 4.0))
	for i in steps + 1:
		var py := lerpf(Y0, end, float(i) / steps)
		_trail.append(Vector2(_trail_x(py), py))

func _trail_x(y: float) -> float:
	return MID - 40.0 + sin((Y0 - y) * 0.033) * minf(110.0, _half_at(y) * 0.45)

## Отметки смертей: склеиваем, ставим головы на склон и разводим бирки.
func _build_marks(list: Array) -> void:
	var all := []
	for i in list.size():
		var d: Variant = list[i]
		if not (d is Dictionary):
			continue
		var p := _who(int(_num(d.get("pid"), -1.0e12, 1.0e12, -999.0)))
		if p < 0:
			continue
		all.append({"p": p, "h": _num(d.get("alt"), 0.0, top), "count": 1, "cause": _str(d.get("cause"), 80),
				"zone": str(d.get("zone", "")), "order": int(_num(d.get("n"), 0.0, 1.0e6, i)), "place": ""})
	all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.order < b.order)
	for i in all.size():
		all[i].order = i
	marks = _glue(all, func(a: Dictionary, b: Dictionary) -> bool: return a.p == b.p and absf(a.h - b.h) < 40.0)
	if marks.size() > 16:       # слишком много — по одной на игрока и локацию
		marks = _glue(all, func(a: Dictionary, b: Dictionary) -> bool: return a.p == b.p and _zone_of(a.h) == _zone_of(b.h))
		for m: Dictionary in marks:
			if m.count > 1:
				m.place = zones[_zone_of(m.h)].name
	marks = marks.slice(0, 16)
	marks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.order < b.order)
	var placed := []
	for i in marks.size():
		var m: Dictionary = marks[i]
		m.seq = i
		m.last = i == marks.size() - 1
		var y := _y(m.h)
		var cy := y - (31.0 if m.last else 24.0)
		var base := _trail_x(y)
		var far := maxf(_half_at(y) - 10.0, 230.0)
		var at := Vector2(base, cy)
		var room := -1.0
		for k in 21:
			var x := base + (1.0 if k % 2 == 1 else -1.0) * ceilf(k / 2.0) * 31.0
			if absf(x - MID) > far:
				continue
			var near := 1000.0
			for o: Dictionary in placed:
				if absf(o.at.y - cy) < 56.0:
					near = minf(near, absf(o.at.x - x) - (12.0 if o.last or m.last else 0.0))
			if near > room:
				room = near
				at = Vector2(x, cy)
			if near >= 62.0:
				break
		m.at = at
		placed.append(m)
	tag_step = 38.0 if marks.size() > 12 else 44.0
	var tags := marks.duplicate()
	tags.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.at.y < b.at.y)
	var half := tag_step * 0.5
	var prev := 160.0 + half - tag_step
	for m: Dictionary in tags:
		m.tag_y = maxf(m.at.y, prev + tag_step)
		prev = m.tag_y
	var next := 770.0 - half + tag_step
	for i in range(tags.size() - 1, -1, -1):
		tags[i].tag_y = minf(tags[i].tag_y, next - tag_step)
		next = tags[i].tag_y

func _zone_of(h: float) -> int:
	for i in zones.size():
		if h < zones[i].to:
			return i
	return zones.size() - 1

## Склеивает похожие смерти: высота и причина — от последней из них.
func _glue(all: Array, same: Callable) -> Array:
	var out := []
	for d: Dictionary in all:
		var found := false
		for m: Dictionary in out:
			if same.call(m, d):
				m.count += 1
				m.h = d.h
				m.cause = d.cause
				m.order = d.order
				found = true
				break
		if not found:
			out.append(d.duplicate())
	return out

# ---------- снимки голов ----------
func _shoot_heads(made: int) -> void:
	_heads.clear()
	if DisplayServer.get_name() == "headless":
		return
	var shots := []
	for p: Dictionary in players:
		var vp := SubViewport.new()
		vp.size = Vector2i(384, 384)
		vp.own_world_3d = true
		vp.transparent_bg = true
		vp.msaa_3d = Viewport.MSAA_4X
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(vp)
		var doll := HeadDoll.new()
		var look: Dictionary = p.look
		var c: Variant = look.get("skin_color")
		if c is Color:
			doll.skin_color = c
		doll.eyes_kind = int(_num(look.get("eyes_kind"), 0, Outfit.EYES.size() - 1))
		doll.mouth_kind = int(_num(look.get("mouth_kind"), 0, Outfit.MOUTHS.size() - 1))
		vp.add_child(doll)
		var node := Node3D.new()
		doll.head = node
		doll.add_child(node)
		Head.new().build(doll, node)
		var hat := int(_num(look.get("hat_kind"), 0, Outfit.HATS.size() - 1))
		if hat > 0:
			Hat.build(doll, node, hat)
		var env := WorldEnvironment.new()
		var e := Environment.new()
		e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		e.ambient_light_color = Color(0.95, 0.93, 1.0)
		e.ambient_light_energy = 0.7
		env.environment = e
		vp.add_child(env)
		var sun := DirectionalLight3D.new()
		sun.light_color = Color(1.0, 0.94, 0.84)
		sun.rotation = Vector3(-0.6, PI - 0.55, 0.0)
		vp.add_child(sun)
		var cam := Camera3D.new()
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = 0.78
		cam.position = Vector3(0, 0.22, -3.0)
		cam.rotation.y = PI
		vp.add_child(cam)
		cam.current = true
		shots.append([p.id, vp])
	for i in 4:
		await RenderingServer.frame_post_draw
	for q: Array in shots:
		var vp: SubViewport = q[1]
		if made == _made:
			var img := vp.get_texture().get_image()
			if img != null and not img.is_empty():
				img.generate_mipmaps()
				_heads[q[0]] = ImageTexture.create_from_image(img)
		vp.queue_free()

# ---------- время и ввод ----------
func _process(delta: float) -> void:
	if page == 0:
		return
	t += delta
	if page == 1 and t >= AUTO_FLIP:
		_flip()
	_tick()

## Время анимации с учётом «доиграть».
func _a() -> float:
	return t + skip

func _end() -> float:
	if page == 1:
		return 1.5 + 0.22 * players.size() + 0.4
	return 2.0 + _step() * marks.size() + 0.7

func _step() -> float:
	return minf(0.28, 2.4 / maxi(marks.size(), 1))

func _done() -> bool:
	return _a() >= _end()

## Гора показана целиком.
func finished() -> bool:
	return page == 2 and _done()

func _tick() -> void:
	var screen := dim.get_viewport_rect().size
	var k := minf(screen.x / 1600.0, screen.y / 900.0)
	stage.scale = Vector2.ONE * k
	stage.position = (screen - Vector2(1600, 900) * k) * 0.5
	var a := _a()
	if page == 1:
		sheet1.visible = true
		sheet2.visible = false
		var q := clampf(a / FLY, 0.0, 1.0)
		var back := 1.0 + 2.7 * pow(q - 1.0, 3.0) + 1.7 * pow(q - 1.0, 2.0)       # с перелётом
		sheet1.position = SHEET1.position + Vector2(0, (1.0 - back) * 860.0)
		sheet1.rotation = -0.008
		sheet1.queue_redraw()
	else:
		sheet2.visible = true
		var q := clampf(t / FLY, 0.0, 1.0)
		sheet1.visible = q < 1.0
		sheet1.position = SHEET1.position + Vector2(-1700.0 * q * q, 60.0 * q)
		sheet1.rotation = -0.008 - 0.22 * q
		sheet2.rotation = 0.0
		art.queue_redraw()
	next_btn.visible = page == 1 and t > 0.3
	var ready_ := page == 2 and _done()
	again_btn.visible = ready_ and host
	menu_btn.visible = ready_
	wait_label.visible = ready_ and not host
	wait_label.position = Vector2(330, 828)

func _flip() -> void:
	page = 2
	t = 0.0
	skip = 0.0
	_tick()

## Для снимков: сразу на лист page в момент at.
func jump(p: int, at: float) -> void:
	page = p
	t = at
	skip = 0.0
	_tick()

func _press(what: String) -> void:
	if page == 0 or t < DEAF:
		return
	if not _done():
		skip = _end() - t
		_tick()
		return
	match what:
		"next":
			if page == 1:
				_flip()
		"again":
			if host:
				again.emit()
		"menu":
			to_menu.emit()

func _click(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		_press("next")

func _input(e: InputEvent) -> void:
	if page == 0 or not (e is InputEventKey) or e.keycode == KEY_ESCAPE:
		return
	get_viewport().set_input_as_handled()
	# удержание (echo) нажатием не считается
	if e.pressed and not e.echo and e.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
		_press("next")

# ---------- общее рисование ----------
func _font(w: int) -> FontVariation:
	if not _fonts.has(w):
		var f := FontVariation.new()
		f.base_font = FONT
		f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): w}
		_fonts[w] = f
	return _fonts[w]

func _wide(s: String, px: int, w: int) -> float:
	return _font(w).get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x

## Подогнать под ширину: сначала мельче, потом «…». Вернёт [текст, кегль].
func _fit(s: String, px: int, w: int, room: float, small: int) -> Array:
	while px > small and _wide(s, px, w) > room:
		px -= 1
	if _wide(s, px, w) > room:
		while s.length() > 1 and _wide(s + "…", px, w) > room:
			s = s.left(-1)
		s = s.strip_edges() + "…"
	return [s, px]

## at.y — середина строки; side: −1 — от at.x вправо, 0 — по центру, 1 — прижато правым краем.
func _text(c: CanvasItem, at: Vector2, s: String, px: int, w: int, col: Color, side := -1, edge := 0, edge_col := INK) -> void:
	var f := _font(w)
	var x := at.x - _wide(s, px, w) * (0.0 if side < 0 else (0.5 if side == 0 else 1.0))
	var p := Vector2(x, at.y + (f.get_ascent(px) - f.get_descent(px)) * 0.5)
	if edge > 0:
		c.draw_string_outline(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, edge, edge_col)
	c.draw_string(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)

func _poly(c: CanvasItem, pts: PackedVector2Array, col: Color) -> void:
	if pts.size() >= 3 and not Geometry2D.triangulate_polygon(pts).is_empty():
		c.draw_colored_polygon(pts, col)

func _dashes(c: CanvasItem, pts: PackedVector2Array, col: Color, w: float, dash: float, gap: float, upto := 1.0) -> void:
	var total := 0.0
	for i in range(1, pts.size()):
		total += pts[i - 1].distance_to(pts[i])
	var limit := total * upto
	var done := 0.0
	for i in range(1, pts.size()):
		var a := pts[i - 1]
		var b := pts[i]
		var l := a.distance_to(b)
		var x := 0.0
		while x < l:
			var ph := fposmod(done + x, dash + gap)
			var run := minf(l - x, (dash - ph) if ph < dash else (dash + gap - ph))
			run = maxf(run, 0.05)
			if ph < dash and done + x < limit:
				c.draw_line(a.lerp(b, x / l), a.lerp(b, minf(l, x + run) / l), col, w, true)
			x += run
		done += l

func _round(c: CanvasItem, at: Vector2, r: float, col: Color) -> void:
	c.draw_circle(at, r, col, true, -1.0, true)

## Голова героя: at — середина головы, w — ширина головы.
func _head(c: CanvasItem, p: Dictionary, at: Vector2, w: float) -> void:
	if _heads.has(p.id):
		var s := w / 0.745
		c.draw_texture_rect(_heads[p.id], Rect2(at - Vector2(s * 0.5, s * 0.583), Vector2(s, s)), false)
		return
	# пока снимок не готов — нарисованная попроще
	var skin: Variant = (p.look as Dictionary).get("skin_color")
	var col: Color = skin if skin is Color else Outfit.SKINS[0][1]
	var pts := PackedVector2Array()
	for i in 32:
		var a := TAU * i / 32.0
		pts.append(at + Vector2(signf(cos(a)) * pow(absf(cos(a)), 0.8) * w * 0.5, signf(sin(a)) * pow(absf(sin(a)), 0.8) * w * 0.29))
	_poly(c, pts, col)
	pts.append(pts[0])
	c.draw_polyline(pts, INK, maxf(1.5, w * 0.025), true)
	for s in [-1.0, 1.0]:
		var e := at + Vector2(s * w * 0.2, -w * 0.05)
		_round(c, e, w * 0.09, Color.WHITE)
		_round(c, e, w * 0.045, Color.BLACK)
	c.draw_arc(at + Vector2(0, w * 0.04), w * 0.1, 0.3, PI - 0.3, 10, INK, maxf(1.2, w * 0.025), true)

## Плечи в куртке под головой.
func _collar(c: CanvasItem, p: Dictionary, at: Vector2, w: float) -> void:
	var col: Color = p.jacket
	var y := at.y + w * 0.23
	var pts := PackedVector2Array([at + Vector2(-w * 0.22, w * 0.2), at + Vector2(w * 0.22, w * 0.2), Vector2(at.x + w * 0.36, y + w * 0.09),
			Vector2(at.x + w * 0.41, y + w * 0.27), Vector2(at.x - w * 0.41, y + w * 0.27), Vector2(at.x - w * 0.36, y + w * 0.09)])
	_poly(c, pts, col)
	pts.append(pts[0])
	c.draw_polyline(pts, INK, maxf(1.5, w * 0.028), true)
	c.draw_line(Vector2(at.x, y + w * 0.04), Vector2(at.x, y + w * 0.27), col.darkened(0.35), maxf(1.5, w * 0.03), true)

# ---------- лист 1: итоги ----------
static func _thousands(v: int) -> String:
	var s := str(v)
	var i := s.length() - 3
	while i > 0:
		s = s.insert(i, " ")
		i -= 3
	return s

func _walked() -> String:
	var s := "Прошли %s м" % _thousands(roundi(dist))
	if dist >= 1000.0:
		s = "Прошли %s км" % ("%.1f" % (dist / 1000.0)).replace(".", ",")
	if nights > 0:
		s += " · ночей: %d" % nights
	return s

func _draw_totals() -> void:
	var c := sheet1
	var a := _a()
	c.draw_set_transform(-SHEET1.position)
	_text(c, Vector2(236, 130), "Докуда дошли", 48, 800, INK)
	var k := smoothstep(0.3, 1.5, a)
	_text(c, Vector2(232, 235), _thousands(roundi(best * k)) + " м", 120, 800, INK)
	_text(c, Vector2(238, 315), "высота горы %d м" % roundi(top), 24, 600, Color(INK, 0.7))
	_text(c, Vector2(238, 366), _walked(), 32, 700, INK)
	_draw_path(c, a)
	# черта между верхом и бирками
	_dashes(c, PackedVector2Array([Vector2(236, 436), Vector2(700, 431), Vector2(1100, 438), Vector2(1364, 433)]), Color(INK, 0.28), 2.5, 14.0, 12.0)
	var n := players.size()
	if n == 0:
		_text(c, Vector2(800, 600), "Гора никого не записала", 28, 600, Color(INK, 0.6), 0)
		return
	var w: float = [520.0, 420.0, 340.0, 255.0][n - 1]
	var x := 800.0 - (n * w + (n - 1) * 24.0) * 0.5
	for i in n:
		var q := clampf((a - 1.2 - 0.22 * i) / 0.4, 0.0, 1.0)
		if q > 0.0:
			_card(c, players[i], i, Vector2(x + w * 0.5, 478), w, q)
		x += w + 24.0
	c.draw_set_transform(Vector2.ZERO)

## Тропинка по локациям в порядке похода.
func _draw_path(c: CanvasItem, a: float) -> void:
	var n := zones.size()
	var pts := []
	for i in n:
		var f := float(i) / maxi(n - 1, 1)
		pts.append(Vector2(lerpf(880, 1300, f), lerpf(350, 180, f) + (22.0 if i % 2 == 1 else -8.0)))
	var road := PackedVector2Array([Vector2(822, 394)])
	for i in n:
		var from := road[road.size() - 1]
		var to: Vector2 = pts[i]
		var side := Vector2(-(to - from).y, (to - from).x).normalized() * (18.0 if i % 2 == 0 else -18.0)
		for j in range(1, 11):
			var f := j / 10.0
			road.append(from.lerp(to, f) + side * sin(f * PI))
	_dashes(c, road, Color(INK, 0.5), 3.5, 11.0, 9.0, smoothstep(0.35, 1.3, a))
	var stop := -1
	for i in n:
		if not zones[i].passed:
			stop = i
			break
	for i in n:
		var q := clampf((a - 0.45 - 0.2 * i) / 0.3, 0.0, 1.0)
		if q <= 0.0:
			continue
		var z: Dictionary = zones[i]
		var at: Vector2 = pts[i]
		var r := 36.0 * (1.0 + sin(q * PI) * 0.18)
		if stop >= 0 and i > stop:         # ещё не были: карандашный контур и «?»
			_round(c, at, r, PAGE)
			for j in 14:
				c.draw_arc(at, r, TAU * j / 14.0, TAU * j / 14.0 + 0.3, 6, Color(INK, 0.45), 2.5, true)
			_text(c, at, "?", 34, 700, Color(INK, 0.45), 0)
			_text(c, at + Vector2(0, 56), z.name, 20, 500, Color(INK, 0.45), 0)
			continue
		var col: Color = ZONE_COL[z.kind][1]
		_round(c, at + Vector2(2, 4), r, Color(INK, 0.22))
		_round(c, at, r, col)
		c.draw_arc(at, r - 1.0, 0.0, TAU, 40, PAGE.darkened(0.08), 3.0, true)
		_zone_icon(c, at, str(z.kind), col)
		_text(c, at + Vector2(0, 58), z.name, 20, 700, INK, 0)
		if i == stop:          # здесь остановились — обведено
			var ring := PackedVector2Array()
			for j in 56:
				var f := j / 50.0
				ring.append(at + Vector2(cos(f * TAU - 2.2) * (r + 11.0 + f * 4.0), sin(f * TAU - 2.2) * (r + 9.0 + f * 2.0)))
			c.draw_polyline(ring.slice(0, maxi(2, int(ring.size() * smoothstep(1.2, 1.7, a)))), RED, 4.5, true)
		elif z.passed:
			var m := at + Vector2(27, -25)
			_round(c, m, 14.0, SUN)
			c.draw_arc(m, 14.0, 0.0, TAU, 24, INK, 2.0, true)
			c.draw_polyline(PackedVector2Array([m + Vector2(-7, 0), m + Vector2(-2, 6), m + Vector2(8, -6)]), INK, 3.5, true)

func _zone_icon(c: CanvasItem, at: Vector2, kind: String, back: Color) -> void:
	var names := {"foot": "Подножие", "forest": "Снежный лес", "ice": "Царство льда", "crags": "Крутые скалы"}
	var shape := func(pts: Array) -> void:
		var p := PackedVector2Array()
		for v: Vector2 in pts:
			p.append(at + v)
		_poly(c, p, PAGE)
		p.append(p[0])
		c.draw_polyline(p, PAGE, 2.0, true)
	match Place.ICONS[names[kind]]:
		"pine":
			shape.call([Vector2(0, -23), Vector2(10, -8), Vector2(5, -8), Vector2(14, 4), Vector2(7, 4), Vector2(18, 16), Vector2(-18, 16), Vector2(-7, 4), Vector2(-14, 4), Vector2(-5, -8), Vector2(-10, -8)])
			c.draw_rect(Rect2(at + Vector2(-3, 16), Vector2(6, 8)), PAGE)
		"ice":
			shape.call([Vector2(0, -23), Vector2(8, -9), Vector2(6, 17), Vector2(-6, 17), Vector2(-8, -9)])
			shape.call([Vector2(16, -9), Vector2(21, 0), Vector2(16, 17), Vector2(10, 17), Vector2(11, 0)])
			shape.call([Vector2(-17, -4), Vector2(-11, 3), Vector2(-10, 17), Vector2(-16, 17), Vector2(-21, 5)])
		"peak":
			shape.call([Vector2(-25, 17), Vector2(-4, -20), Vector2(3, -10), Vector2(8, -15), Vector2(26, 17)])
		_:
			for s: float in [-1.0, 1.0]:
				var p := []
				for i in 13:
					var an := PI * i / 12.0
					p.append(Vector2(s * (1.0 - cos(an)) * 11.0, 9.0 - (1.0 - cos(an)) * 8.0 - sin(an) * 11.0))
				for i in range(11, 0, -1):
					var an := PI * i / 12.0
					p.append(Vector2(s * (1.0 - cos(an)) * 11.0, 9.0 - (1.0 - cos(an)) * 8.0 + sin(an) * 6.0))
				shape.call(p)
			c.draw_line(at + Vector2(0, 8), at + Vector2(0, 20), PAGE, 4.0, true)
			c.draw_line(at + Vector2(0, 6), at + Vector2(0, 10), back, 1.0, true)

## Бумажная бирка игрока; top_mid — середина верхнего края.
func _card(c: CanvasItem, p: Dictionary, i: int, top_mid: Vector2, w: float, q: float) -> void:
	var fall := 1.0 - pow(1.0 - q, 3.0)
	var bounce := sin(clampf((q - 0.6) / 0.4, 0.0, 1.0) * PI) * 8.0
	var tilt: float = [-0.022, 0.017, -0.012, 0.024][i % 4] * (1.0 + (1.0 - fall) * 5.0)
	var mid := top_mid + Vector2(0, 135 - (1.0 - fall) * 130.0 - bounce)
	c.draw_set_transform(mid - SHEET1.position, tilt)
	var alpha := smoothstep(0.0, 0.35, q)
	var h := w * 0.5
	var tag := PackedVector2Array([Vector2(-h + 26, -135), Vector2(h - 26, -135), Vector2(h, -108), Vector2(h - 2, 133), Vector2(-h + 3, 136), Vector2(-h, -108)])
	c.draw_set_transform(mid + Vector2(5, 8) - SHEET1.position, tilt)
	_poly(c, tag, Color(INK, 0.2 * alpha))
	c.draw_set_transform(mid - SHEET1.position, tilt)
	_poly(c, tag, Color(Color("fff6e0"), alpha))
	tag.append(tag[0])
	c.draw_polyline(tag, Color(INK, 0.45 * alpha), 2.0, true)
	if alpha < 1.0:
		c.draw_set_transform(-SHEET1.position)
		return
	# дырочка и верёвочка
	_round(c, Vector2(0, -122), 7.0, INK.lightened(0.25))
	_round(c, Vector2(0, -122), 4.0, PAGE.darkened(0.25))
	c.draw_polyline(PackedVector2Array([Vector2(0, -124), Vector2(-9, -143), Vector2(2, -156), Vector2(13, -146)]), p.mark, 3.0, true)
	_collar(c, p, Vector2(0, -52), 104.0)
	_head(c, p, Vector2(0, -52), 104.0)
	var nick := _fit(p.nick, 28, 800, w - 30.0, 20)
	_text(c, Vector2(0, 20), nick[0], nick[1], 800, INK, 0)
	c.draw_line(Vector2(-44, 40), Vector2(44, 40), p.mark, 4.0, true)
	# палочки: пятая перечёркивает четыре
	var deaths: int = p.deaths
	var groups := 2 if w < 300.0 else 3
	var sticks := mini(deaths, groups * 5)
	var num := "×%d" % deaths
	var tw := 0.0 if sticks == 0 else ceilf(sticks / 5.0) * 56.0 - 14.0 - (4 - mini((sticks - 1) % 5, 3)) * 10.0 + 10.0
	var x := -(tw + 14.0 + _wide(num, 44, 800)) * 0.5
	for j in sticks:
		@warning_ignore("integer_division")
		var gx := x + (j / 5) * 56.0
		var wob := sin(j * 7.3 + i) * 2.5
		if j % 5 == 4:
			c.draw_line(Vector2(gx - 8, 86 + wob), Vector2(gx + 38, 62 - wob), INK, 3.5, true)
		else:
			var sx := gx + (j % 5) * 10.0
			c.draw_line(Vector2(sx + wob, 58), Vector2(sx - wob * 0.6, 92 + wob), INK, 3.5, true)
	_text(c, Vector2(x + tw + 14.0, 75), num, 44, 800, INK)
	var say := "Ни разу не упал" if deaths == 0 else ("Держался до последнего" if deaths == 1 else ("Споткнулся пару раз" if deaths < 4 else "Гора знает его по имени"))
	var fit := _fit(say, 20, 600, w - 24.0, 15)
	_text(c, Vector2(0, 114), fit[0], fit[1], 600, Color(INK, 0.75), 0)
	c.draw_set_transform(-SHEET1.position)

# ---------- лист 2: гора ----------
func _band(y_top: float, y_bot: float, col: Color, points: PackedColorArray = PackedColorArray()) -> void:
	var pts := PackedVector2Array([Vector2(PICT.position.x, y_top), Vector2(PICT.end.x, y_top), Vector2(PICT.end.x, y_bot), Vector2(PICT.position.x, y_bot)])
	if points.is_empty():
		art.draw_colored_polygon(pts, col)
	else:
		art.draw_polygon(pts, points)

## Часть края горы между двумя высотами (снизу вверх), концы точно на y0 и y1.
func _cut(edge: PackedVector2Array, y_bot: float, y_top: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(1, edge.size()):
		var a := edge[i - 1]
		var b := edge[i]
		if out.is_empty() and b.y < y_bot:
			out.append(a.lerp(b, clampf(inverse_lerp(a.y, b.y, y_bot), 0.0, 1.0)))
		if b.y <= y_top:
			out.append(a.lerp(b, clampf(inverse_lerp(a.y, b.y, y_top), 0.0, 1.0)))
			break
		if b.y < y_bot:
			out.append(b)
	return out

## Половинка зоны: край, потом хребет обратно, снизу — рваный стык с нижней зоной.
func _half_zone(edge: PackedVector2Array, y_bot: float, y_top: float, col: Color, torn: bool) -> void:
	var side := _cut(edge, y_bot, y_top)
	var back := _cut(_ridge, y_bot, y_top)
	if side.size() < 2 or back.size() < 2:
		return
	var from := back[0]
	back.reverse()
	var pts := side.duplicate()
	pts.append_array(back)
	if torn:
		var to := side[0]
		var n := int(absf(to.x - from.x) / 24.0)
		for i in range(1, n):
			var p := from.lerp(to, float(i) / n)
			p.y += 11.0 if i % 2 == 1 else 1.0
			pts.append(p)
	_poly(art, pts, col)

func _mount_poly(y_bot: float, y_top: float) -> PackedVector2Array:
	var pts := _cut(_edge_l, y_bot, y_top)
	var r := _cut(_edge_r, y_bot, y_top)
	r.reverse()
	pts.append_array(r)
	return pts

func _cloud(at: Vector2, s: float, a: float) -> void:
	var puffs := [Vector3(-34, 4, 16), Vector3(-14, -6, 22), Vector3(12, -10, 25), Vector3(34, 2, 18), Vector3(0, 6, 20)]
	for q: Vector3 in puffs:
		_round(art, at + Vector2(q.x, q.y + 6) * s, q.z * s, Color(Color("b9a9c9"), a))
	for q: Vector3 in puffs:
		_round(art, at + Vector2(q.x, q.y) * s, q.z * s * 0.92, Color(Color("f6eef2"), a))

func _draw_mountain() -> void:
	var a := _a()
	var off := -PICT.position
	art.draw_set_transform(off)
	var sky0 := Color("1b2547")
	var sky1 := Color("5b4e7e")
	var sky2 := Color("e89a6a")
	_band(50, 420, sky0, PackedColorArray([sky0, sky0, sky1, sky1]))
	_band(420, 796, sky1, PackedColorArray([sky1, sky1, sky2, sky2]))
	for s: Vector3 in _stars:
		_round(art, Vector2(s.x, s.y), s.z, Color(1, 0.96, 0.86, 0.75 - s.y / 600.0))
	for hill in [[560.0, Color("3e3a66"), 0.011, 34.0], [650.0, Color("2e2c52"), 0.017, 24.0]]:
		var pts := PackedVector2Array([Vector2(PICT.end.x, 800), Vector2(PICT.position.x, 800)])
		var x := PICT.position.x
		while x <= PICT.end.x + 20.0:
			pts.append(Vector2(x, hill[0] - absf(sin(x * hill[2] * 0.6 + hill[3])) * hill[3] - sin(x * hill[2] * 1.9) * 9.0 + 18.0))
			x += 22.0
		_poly(art, pts, hill[1])

	# гора растёт по зонам
	var grow := smoothstep(0.3, 1.1, a)
	var shown := lerpf(800.0, Y1, grow)
	if grow > 0.0:
		var shadow := _mount_poly(801.0, maxf(shown, Y1))
		art.draw_set_transform(off + Vector2(12, 8))
		_poly(art, shadow, Color(0, 0, 0, 0.25))
		art.draw_set_transform(off)
		for i in zones.size():
			var z: Dictionary = zones[i]
			var yb := 800.0 if i == 0 else _y(z.from)
			var yt := maxf(_y(z.to) if i < zones.size() - 1 else Y1, shown)
			if yb - yt < 2.0:
				continue
			_half_zone(_edge_l, yb, yt, ZONE_COL[z.kind][0], i > 0)
			_half_zone(_edge_r, yb, yt, ZONE_COL[z.kind][1], i > 0)
		for d: Dictionary in _deco:
			if d.at.y > shown + 20.0:
				_tree(d.kind, d.at, d.s)
		# снежная макушка
		var cap := _y(top - 100.0)
		if shown <= cap:
			var yt := maxf(shown, Y1)
			_half_zone(_edge_l, cap, yt, Color("fbfdff"), true)
			_half_zone(_edge_r, cap, yt, Color("cfdcee"), true)
		# выше рекорда — приглушено
		var rec := _y(best)
		if rec - maxf(shown, Y1) > 4.0:
			_poly(art, _mount_poly(rec, maxf(shown, Y1)), Color(Color("262352"), 0.42 * smoothstep(1.0, 1.6, a)))
		for edge: PackedVector2Array in [_edge_l, _edge_r]:
			var line := _cut(edge, 800.0, maxf(shown, Y1))
			if line.size() > 1:
				art.draw_polyline(line, PAGE, 3.0, true)
	if grow >= 1.0:
		_hut(a)

	var yr := _y(best)
	var rk := smoothstep(1.2, 2.0, a)
	# облака по линии рекорда
	if rk > 0.0 and best < top - 1.0:
		var w := _half_at(yr)
		var ak := 0.92 * smoothstep(1.5, 2.1, a)
		_cloud(Vector2(MID - w - 6.0, yr + 4.0), 1.15, ak)
		_cloud(Vector2(MID + w + 10.0, yr - 2.0), 1.0, ak)
		_cloud(Vector2(MID - w - 62.0, yr + 14.0), 0.6, ak)
	_dashes(art, _trail, Color(INK, 0.55), 7.0, 10.0, 9.0, rk)
	_dashes(art, _trail, Color("fff3d6"), 3.5, 10.0, 9.0, rk)
	var rec_at := yr - 18.0
	if rk > 0.0:
		_dashes(art, PackedVector2Array([Vector2(168, yr), Vector2(MID + maxf(_half_at(yr) + 60.0, 120.0), yr)]), SUN, 3.0, 13.0, 9.0, rk)
		_text(art, Vector2(170, rec_at), "рекорд · %s м" % _thousands(roundi(best)), 22, 800, SUN, -1, 7)

	_scale_rope(smoothstep(0.9, 1.3, a))

	# названия зон слева
	var names := smoothstep(0.8, 1.3, a)
	if names > 0.0:
		var last := 900.0
		for z: Dictionary in zones:
			var y := minf((_y(z.from) + _y(z.to)) * 0.5, last - 32.0)
			if best > 0.0 and absf(y - rec_at) < 30.0:
				y = rec_at - 30.0 if y <= rec_at else rec_at + 36.0
			last = y
			_text(art, Vector2(190, y), z.name, 24, 700, Color(PAGE, names), -1, 7, Color(INK, names))

	_text(art, Vector2(104, 100), "Кто где остался", 46, 800, PAGE, -1, 10)
	if grow >= 1.0:
		_text(art, Vector2(MID + 46.0, 150), _thousands(roundi(top)) + " м", 34, 800, PAGE, -1, 8)
	_draw_marks(a)
	art.draw_set_transform(Vector2.ZERO)

func _tree(kind: String, at: Vector2, s: float) -> void:
	match kind:
		"foot":
			art.draw_line(at, at + Vector2(0, 12) * s, Color("5a3a24"), 4.0 * s, true)
			_round(art, at + Vector2(0, -4) * s, 11.0 * s, Color("3f6b31"))
			_round(art, at + Vector2(-3, -7) * s, 7.0 * s, Color("8ab556"))
		"forest":
			var green := Color("2f5e4a")
			for j in 3:
				var y := (-16.0 + j * 9.0) * s
				var w := (7.0 + j * 3.0) * s
				_poly(art, PackedVector2Array([at + Vector2(0, y - 7 * s), at + Vector2(w, y + 8 * s), at + Vector2(-w, y + 8 * s)]), green)
			_poly(art, PackedVector2Array([at + Vector2(0, -23) * s, at + Vector2(4, -15) * s, at + Vector2(-4, -15) * s]), Color.WHITE)
		"ice":
			_poly(art, PackedVector2Array([at + Vector2(-9, 9) * s, at + Vector2(-2, -15) * s, at + Vector2(4, 9) * s]), Color("d8f3fa"))
			_poly(art, PackedVector2Array([at + Vector2(3, 9) * s, at + Vector2(10, -5) * s, at + Vector2(14, 9) * s]), Color(Color("d8f3fa"), 0.7))
		_:
			# снег, застрявший в складках скалы, и тёмная трещина под ним
			_poly(art, PackedVector2Array([at + Vector2(-17, 3) * s, at + Vector2(-6, 0) * s, at + Vector2(4, 1) * s, at + Vector2(18, -4) * s, at + Vector2(9, 4) * s, at + Vector2(1, 6) * s, at + Vector2(-7, 5) * s]), Color("3f394c"))
			_poly(art, PackedVector2Array([at + Vector2(-19, 2) * s, at + Vector2(-9, -4) * s, at + Vector2(1, -2) * s, at + Vector2(10, -8) * s, at + Vector2(20, -6) * s, at + Vector2(9, 0) * s, at + Vector2(2, 3) * s, at + Vector2(-6, 1) * s]), Color("eef2f8"))

## Избушка на вершине с жёлтым окном и дымком.
func _hut(a: float) -> void:
	var at := Vector2(MID, Y1 + 4.0)
	for i in 4:
		var f := fposmod(a * 0.22 + i * 0.25, 1.0)
		_round(art, at + Vector2(12 + sin(f * 6.0) * 5.0 - f * 26.0, -40 - f * 44.0), 4.0 + f * 7.0, Color(0.93, 0.9, 0.95, (1.0 - f) * 0.7))
	art.draw_rect(Rect2(at + Vector2(8, -42), Vector2(8, 16)), Color("4a2a1c"))
	art.draw_rect(Rect2(at + Vector2(-20, -24), Vector2(40, 24)), Color("8a5532"))
	for i in 3:
		art.draw_line(at + Vector2(-20, -18 + i * 7.0), at + Vector2(20, -18 + i * 7.0), Color("5e3620"), 1.5)
	_round(art, at + Vector2(0, -12), 17.0, Color(1.0, 0.8, 0.3, 0.18))
	art.draw_rect(Rect2(at + Vector2(-7, -18), Vector2(14, 12)), Color("ffd75a"))
	art.draw_line(at + Vector2(0, -18), at + Vector2(0, -6), Color("8a5532"), 2.0)
	var roof := PackedVector2Array([at + Vector2(-28, -22), at + Vector2(0, -44), at + Vector2(28, -22)])
	_poly(art, roof, Color("fbfdff"))
	art.draw_polyline(roof, INK, 2.5, true)

func _scale_rope(k: float) -> void:
	if k <= 0.0:
		return
	var rope := Color("c9a46c")
	var end := lerpf(Y0, Y1, k)
	var pts := PackedVector2Array()
	var y := Y0
	while y >= end:
		pts.append(Vector2(150 + sin(y * 0.045) * 2.0, y))
		y -= 6.0
	if pts.size() > 1:
		art.draw_polyline(pts, rope, 4.0, true)
	var m := 0
	while m <= int(top):
		var my := _y(m)
		if my >= end - 1.0:
			var at := Vector2(150 + sin(my * 0.045) * 2.0, my)
			_round(art, at, 6.0, rope)
			art.draw_arc(at, 6.0, 0.0, TAU, 16, INK, 1.5, true)
			_text(art, Vector2(136, my), _thousands(m), 17, 600, PAGE, 1, 5)
		m += 500

func _tag_rect(m: Dictionary) -> Rect2:
	var h := tag_step - 4.0 if tag_step < 40.0 else 40.0
	return Rect2(1200, m.tag_y - h * 0.5, 300, h)

func _draw_marks(a: float) -> void:
	var step := _step()
	# нити под всеми головами
	for m: Dictionary in marks:
		var q := clampf((a - 2.0 - step * m.seq - 0.25) / 0.25, 0.0, 1.0)
		if q > 0.0:
			var from: Vector2 = m.at + Vector2(0, 2)
			var to := Vector2(1200, m.tag_y)
			var path := PackedVector2Array([from])
			for i in range(1, 13):
				var f := i / 12.0 * q
				path.append(Vector2(lerpf(from.x, to.x, f), lerpf(from.y, to.y, smoothstep(0.0, 1.0, f))))
			art.draw_polyline(path, Color(INK, 0.5), 4.0, true)
			art.draw_polyline(path, players[m.p].mark, 2.0, true)
	var order := marks.duplicate()
	order.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return y.last if x.last != y.last else x.at.y < y.at.y)     # нижние и последняя — поверх
	for m: Dictionary in order:
		var age: float = a - 2.0 - step * m.seq
		if age <= 0.0:
			continue
		var p: Dictionary = players[m.p]
		var w := 64.0 if m.last else 49.0
		var f := clampf(age / 0.25, 0.0, 1.0)
		var at: Vector2 = m.at - Vector2(0, (1.0 - f * f) * 130.0)
		var squash := sin(clampf((age - 0.25) / 0.22, 0.0, 1.0) * PI) * 0.22
		var foot: Vector2 = m.at + Vector2(0, w * 0.48)
		art.draw_set_transform(at - PICT.position, sin(m.seq * 4.1) * 0.13, Vector2(1.0 + squash, 1.0 - squash))
		_collar(art, p, Vector2.ZERO, w)
		_head(art, p, Vector2.ZERO, w)
		art.draw_set_transform(-PICT.position)
		if f >= 1.0:
			# сугроб и облачко снега
			for q: Vector3 in [Vector3(-0.42, 0.05, 0.19), Vector3(0.42, 0.06, 0.18), Vector3(-0.15, 0.1, 0.22), Vector3(0.17, 0.09, 0.23)]:
				_round(art, foot + Vector2(q.x, q.y) * w, q.z * w, Color("dfe8f5"))
				_round(art, foot + Vector2(q.x, q.y - 0.05) * w, q.z * w * 0.8, Color.WHITE)
			var puff := clampf((age - 0.25) / 0.45, 0.0, 1.0)
			if puff < 1.0:
				for i in 7:
					var an := PI + PI * i / 6.0
					_round(art, foot + Vector2(cos(an) * 1.3, sin(an) * 0.7) * w * (0.4 + puff * 0.6), w * 0.14 * (1.0 - puff * 0.5), Color(1, 1, 1, 1.0 - puff))
			if m.count > 1:
				_text(art, m.at + Vector2(w * 0.3, -w * 0.45), "×%d" % m.count, 20, 800, PAGE, -1, 7)
	# бирки справа
	for m: Dictionary in marks:
		var q := clampf((a - 2.0 - step * m.seq - 0.3) / 0.25, 0.0, 1.0)
		if q <= 0.0:
			continue
		var p: Dictionary = players[m.p]
		var r := _tag_rect(m)
		r.position.x += (1.0 - q) * 40.0
		var box := func(rr: Rect2, col: Color) -> void:
			art.draw_rect(rr, col)
		box.call(Rect2(r.position + Vector2(3, 3), r.size), Color(0, 0, 0, 0.25 * q))
		box.call(r, Color(PAGE, q))
		box.call(Rect2(r.position, Vector2(9, r.size.y)), Color(p.mark, q))
		var small := tag_step < 40.0
		var high := "%s м" % _thousands(roundi(m.h))
		var hw := _wide(high, 20 if small else 22, 800)
		var tail := "" if m.count < 2 else " ×%d" % m.count
		var npx := 19 if small else 21
		var sub: String = m.place if m.place != "" else m.cause
		var room := 300.0 - 34.0 - hw - 10.0
		var nick := _fit(p.nick, npx, 700, room - _wide(tail, npx, 800), npx - 3)
		var ny := r.position.y + (r.size.y * 0.5 if sub == "" else r.size.y * 0.34)
		var col := Color(INK, q)
		_text(art, Vector2(r.position.x + 18, ny), nick[0], nick[1], 700, col)
		if tail != "":
			_text(art, Vector2(r.position.x + 18 + _wide(nick[0], nick[1], 700), ny), tail, nick[1], 800, col)
		if sub != "":
			var fit := _fit(sub, 11 if small else 13, 500, room, 11)
			_text(art, Vector2(r.position.x + 18, r.position.y + r.size.y * 0.79), fit[0], fit[1], 500, Color(INK, 0.7 * q))
		_text(art, Vector2(r.end.x - 10, r.get_center().y), high, 20 if small else 22, 800, col, 1)
