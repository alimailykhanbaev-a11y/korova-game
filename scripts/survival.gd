extends Node
## Тепло и инвентарь одного игрока. У каждого игрока своё (в мультиплеере — у каждого героя).
## Греют: большой костёр в деревне, костёр у избушки на вершине и зажжённая жаровня рядом.
## От холода не умирают: замёрзший герой медленнее, трясётся и не может бросать руки.

const Thrown := preload("res://scripts/thrown.gd")
const Loot := preload("res://scripts/loot.gd")
const Keys := preload("res://scripts/keys.gd")

signal froze(on: bool)
signal sleep_requested
signal screamed(at: Vector3, call: bool)   # птица-крикун: call — крик вышел наоборот и зовёт оленей
const NO_STACK := ["icicle_lit", "bird", "camera", "boombox", "notebook"]   # у бумбокса "t": 1 — играет
const FROZEN_AT := 3.0         # ниже — замёрз
const THAW_AT := 15.0          # выше — руки снова слушаются
var is_frozen := false

const WARMTH_MAX := 100.0
const WARMTH_TOP := 200.0     # потолок с термосом: сверх 100 — запас, огонь выше 100 не греет
const FIRE_HEAT := 20.0        # у большого костра
const FIRE_R := 7.0
const COLD_K := 0.4            # насколько быстро уходит тепло (1 — как было до 29.11.2026; 0.5 → 0.4 02.12.2026)
const START_FUEL := 3

var hero: CharacterBody3D
var atmo: Node3D
var brazier: Node3D
var berries: Node3D            # кусты с ягодами
var fuel: Node3D               # ветки на земле
var loot: Node3D               # вещи-лут на земле (scripts/loot.gd)
var netitems: Node             # сеть: общие вещи, сон (scripts/net_items.gd), только по сети
var buffs := {}                # что действует: вид вещи → сколько секунд осталось
var home_y := 0.0              # высота деревни: выше — холоднее
var fires := []                # точки костров

var warmth := WARMTH_MAX
# голод (02.12.2026): сытость уходит со временем, еда её восполняет; на нуле понемногу уходит здоровье
const FOOD_MAX := 100.0
const FOOD_RATE := 100.0 / 900.0   # полная сытость уходит за 900 с — полтора игровых дня
const STARVE_HP := 0.4             # пусто в животе — столько здоровья в секунду…
const STARVE_FLOOR := 15.0         # …но не ниже этого: от голода не умирают, только слабеют
## Сколько сытости даёт еда (ягода — "berry").
const FOOD := {"berry": 12.0, "jerky": 45.0, "chocolate": 25.0, "pepper": 8.0, "dragonpepper": 10.0, "marshmallow": 30.0, "jelly": 20.0, "thermos": 5.0}
var food := FOOD_MAX
# инвентарь: 4 ячейки, выбор клавишами 1–4. Ячейка: {"id": "brazier"/"fuel", "n": сколько} или null
const SLOTS := 4
const STACKS := ["fuel", "berry"]   # складываются стопкой
var slots := [null, null, null, null]
var selected := 0
var cold_rate := 0.0
var no_cold := false           # [тест] тепло не уходит (клавиша T, только в проверочной сборке)
var near_fire := false
var near_brazier := false

func setup(h: CharacterBody3D, a: Node3D, b: Node3D, home: float, fire_points: Array, start_fuel := START_FUEL) -> void:
	hero = h
	atmo = a
	brazier = b
	home_y = home
	fires = fire_points
	if brazier and brazier.holder == hero:
		add_item("brazier", 1)
	if start_fuel > 0:
		add_item("fuel", start_fuel)

## Положить в инвентарь. Топливо складывается в одну стопку. false — некуда.
func add_item(id: String, n: int, glow := 0.0) -> bool:
	if id in NO_STACK:
		# горящая сосулька не складывается: у каждой своё время; у птицы — сколько раз уже кричала
		for i in SLOTS:
			if slots[i] == null:
				slots[i] = {"id": id, "n": 1, "t": glow}
				return true
		return false
	if id in STACKS:
		for sl in slots:
			if sl and sl.id == id:
				sl.n += n
				return true
	elif Loot.ITEMS.has(id):
		for sl in slots:
			if sl and sl.id == id and sl.n + n <= Loot.STACK:
				sl.n += n
				return true
	for i in SLOTS:
		if slots[i] == null:
			slots[i] = {"id": id, "n": n}
			return true
	return false

## Упал без сознания с жаровней: она лежит рядом, остальное при нём.
func drop_brazier() -> void:
	brazier.drop_at(hero)
	for i in SLOTS:
		if slots[i] and slots[i].id == "brazier":
			slots[i] = null

var people := Callable()       # все игроки (задаёт main.gd): в них можно попасть броском

## Погиб: всё, что было, пропало (жаровню main.gd оставляет на месте гибели). Ледорубы — часть героя.
func lose_all() -> void:
	slots = [null, null, null, null]
	selected = 0
	clear_buffs()

func count(id: String) -> int:
	var c := 0
	for sl in slots:
		if sl and sl.id == id:
			c += sl.n
	return c

## Убрать одну штуку из ячейки.
func take_one(i: int) -> void:
	var sl = slots[i]
	if sl == null:
		return
	sl.n -= 1
	if sl.n <= 0:
		slots[i] = null

func held_id() -> String:
	var sl = slots[selected]
	return sl.id if sl else ""

## Хватит ли места: есть пустая ячейка или такая же стопка.
func has_room(id: String) -> bool:
	if null in slots or (id in STACKS and count(id) > 0):
		return true
	for sl in slots:
		if sl and sl.id == id and Loot.ITEMS.has(id) and sl.n < Loot.STACK and id not in NO_STACK:
			return true
	return false

# ---------- подсветка того, что возьмёт E (только у себя) ----------
const FOCUS_KEEP := 0.035      # то, что уже подсвечено, держится чуть дольше: на краю прицела не мигает
var focus_q := []              # что сейчас подсвечено ([вид, номер, …] из take_target)
var hint_q := []               # что показали в подсказке в этом кадре (ставит hints, забирает main)
var _focus_geo: Array = []
var _focus_mat: ShaderMaterial

## Подсветить вещь q (или ничего — []). Вызывает main.gd раз в кадр после подсказок.
func show_focus(q: Array) -> void:
	var same: bool = q.size() > 1 and focus_q.size() > 1 and q[0] == focus_q[0] and q[1] == focus_q[1]
	if same and (_focus_geo.is_empty() or is_instance_valid(_focus_geo[0])):
		return
	for g in _focus_geo:
		if is_instance_valid(g):
			(g as GeometryInstance3D).material_overlay = null
	_focus_geo.clear()
	focus_q = q
	var n := _focus_node(q)
	if n == null:
		return
	if _focus_mat == null:
		_focus_mat = ShaderMaterial.new()
		_focus_mat.shader = preload("res://scripts/focus_glow.gdshader")
		_focus_mat.render_priority = 1
		var line := ShaderMaterial.new()
		line.shader = preload("res://scripts/focus_line.gdshader")
		_focus_mat.next_pass = line
	var list: Array = n.find_children("*", "MeshInstance3D", true, false)
	if n is MeshInstance3D:
		list.append(n)
	for g: MeshInstance3D in list:
		if q[0] == "brazier" and g == brazier.fire:
			continue
		g.material_overlay = _focus_mat
		_focus_geo.append(g)

func _focus_node(q: Array) -> Node3D:
	if q.size() < 2:
		return null
	var i: int = q[1]
	var n: Variant = null
	match q[0]:
		"brazier": n = brazier.basket
		"fuel": n = fuel.items[i][2]
		"loot": n = loot.items[i][2]
		"pack": n = loot.packs[i][1]
		"loose": n = berries.loose[i][1]
		"bush": n = berries.picks[i][1]
	return n if n is Node3D and is_instance_valid(n) else null

## Что возьмёт E: из всего, до чего можно дотянуться, — то, что ближе к прицелу. [вид, номер, точка] или [].
func take_target() -> Array:
	if hero.limp() or hero.grip != hero.G_NONE:
		return []
	var p := hero.global_position
	var list := []
	if brazier.in_reach(hero) and not brazier.lit and null in slots:
		list.append(["brazier", 0, brazier.ground_pos + Vector3(0, 0.2, 0), 0.55])
	if fuel and has_room("fuel"):
		for i: int in fuel.near(p):
			list.append(["fuel", i, fuel.items[i][1], 0.35])
	if berries and has_room("berry"):
		for i: int in berries.loose_near(p):
			list.append(["loose", i, berries.loose[i][0], 0.25])
		for i: int in berries.picks_near(p):
			list.append(["bush", i, berries.picks[i][0], 0.13])
	if loot:
		for i: int in loot.packs_near(p):
			list.append(["pack", i, loot.packs[i][0] + Vector3(0, 0.3, 0), 0.4])
		for i: int in loot.near(p):
			if has_room(loot.items[i][0]):
				list.append(["loot", i, loot.items[i][1] + Vector3(0, 0.12, 0), 0.3])
	var cam: Transform3D = hero.camera.global_transform
	var best := []
	var bs := INF
	for q in list:
		var to: Vector3 = q[2] - cam.origin
		var ang: float = (-cam.basis.z).angle_to(to)
		var held: bool = focus_q.size() > 1 and q[0] == focus_q[0] and q[1] == focus_q[1]
		if ang > look_ang(to.length(), q[3]) + (FOCUS_KEEP if held else 0.0):
			continue            # не смотришь на вещь — E её не берёт
		var s: float = ang + p.distance_to(q[2]) * 0.15 - (FOCUS_KEEP if held else 0.0)
		if s < bs:
			bs = s
			best = q
	return best

## Под каким углом от взгляда вещь радиуса r на расстоянии d ещё «под прицелом».
static func look_ang(d: float, r: float) -> float:
	return atan2(r, maxf(d, 0.05)) + 0.12

## Друг ближе к взгляду, чем вещь q (та же оценка, что в take_target): тогда E берёт друга.
func friend_first(f: CharacterBody3D, q: Array) -> bool:
	if f == null:
		return false
	if q.is_empty():
		return true
	var cam: Transform3D = hero.camera.global_transform
	var p := hero.global_position
	var fp := f.global_position + Vector3(0, 0.9, 0)
	var sf: float = (-cam.basis.z).angle_to(fp - cam.origin) + p.distance_to(fp) * 0.15
	var sq: float = (-cam.basis.z).angle_to(q[2] - cam.origin) + p.distance_to(q[2]) * 0.15
	return sf < sq

## E: взять. Рядом друг без сознания — E его поднимает (main.gd), а не берёт вещи.
func take() -> void:
	if hero.help_target != null:
		return
	var q := take_target()
	if q.is_empty():
		return
	if netitems != null and netitems.try_take(q):
		return          # по сети хост решает, кто взял
	apply_take(q)

## Взять вещь (в сети — когда хост разрешил).
func apply_take(q: Array) -> void:
	match q[0]:
		"brazier":
			if brazier.pick_up(hero):
				add_item("brazier", 1)
		"fuel":
			var kind: int = fuel.take(q[1], hero)
			if kind >= 0:
				add_item("fuel", fuel.VALUE[kind])
		"loot":
			var glow: float = loot.items[q[1]][5]
			var what: String = loot.take(q[1], hero)
			if what != "":
				add_item(what, 1, glow)
		"pack":
			loot.open_pack(q[1], hero)
		"loose":
			if berries.take_loose(q[1]):
				add_item("berry", 1)
		"bush":
			if berries.take_one(q[1], hero):
				add_item("berry", 1)

const TOSS_MIN := 1.6          # дотянуться от глаз, если только нажать Q (на земле — около метра)
const DROP_AT := 1.0           # обычное нажатие кладёт не дальше стольких метров перед собой
const TOSS_MAX := {"brazier": 7.0, "fuel": 13.0, "berry": 14.0, "drywood": 13.0, "jerky": 14.0, "thermos": 14.0, "chocolate": 14.0, "pepper": 14.0,
	"icicle": 14.0, "icicle_lit": 14.0, "dragonpepper": 14.0, "marshmallow": 14.0, "jelly": 14.0, "pickaxe": 13.0,
	"ember": 14.0, "mittens": 14.0, "compass": 14.0, "cloud": 12.0, "bird": 10.0, "camera": 12.0, "boombox": 8.0, "notebook": 12.0}   # докуда — в полную силу

func toss_range(k: float) -> float:
	return lerpf(TOSS_MIN, TOSS_MAX.get(held_id(), 20.0), k)

func can_toss() -> bool:
	return held_id() != "" and hero.carrying == null and not hero.limp() and hero.grip == hero.G_NONE and hero.eat_t <= 0.0 and hero.knock_t <= 0.0

## Q: бросить одну штуку того, что в руке, ровно под прицел (если хватает силы k: 0…1).
func toss(k := 1.0) -> void:
	if not can_toss() or hero.toss_t > 0.0:
		return
	var id := held_id()
	var aim: Dictionary = hero.look_at_point(toss_range(k))
	var target: Vector3 = aim.pos
	if k <= 0.0 and not aim.hit:
		# обычное нажатие, а под прицелом рядом ничего нет: кладёт на землю перед собой
		var eye: Vector3 = hero.rig.global_position
		var p := eye + Basis(Vector3.UP, hero.cam_yaw) * Vector3(0, 0, -DROP_AT)
		var under: Dictionary = hero._ray_ground(p, p + Vector3.DOWN * 4.0)
		target = under.position if under else p + Vector3.DOWN * 1.3
	var from: Vector3 = hero.toss_from()
	if id == "brazier" and not brazier.launch(hero):
		return
	var th := Thrown.new()
	hero.get_parent().add_child(th)
	th.launch(id, self, brazier.ground_pos if id == "brazier" else from, target, k)
	th.glow = slots[selected].get("t", 0.0)
	if netitems != null:
		netitems.on_toss(th, id, brazier.ground_pos if id == "brazier" else from, target, k, th.glow)
	hero.toss_swing(id)
	take_one(selected)

## Можно ли сейчас съесть ягоду из руки.
## Еда: сначала утоляет голод, остаток идёт в здоровье. Возвращает [сколько в сытость, сколько в здоровье].
func _nourish(id: String, heal: float) -> Array:
	var v: float = FOOD.get(id, 0.0) + heal
	var to_food := minf(v, maxf(0.0, FOOD_MAX - food))
	return [to_food, v - to_food]

func can_eat() -> bool:
	# ягоды только утоляют голод (решение 02.12.2026) — сытому есть их незачем
	return held_id() == "berry" and food < FOOD_MAX - 0.5 and not hero.limp() and hero.grip == hero.G_NONE

## Можно ли сейчас использовать вещь-лут из руки (полную полоску зря не тратит; дрова — отдельно).
func can_use_loot() -> bool:
	var q: Dictionary = Loot.ITEMS.get(held_id(), {})
	if q.is_empty() or q.use in ["fuel", "none", "hold", "photo", "music", "read"] or hero.limp() or hero.grip != hero.G_NONE or hero.eat_t > 0.0:
		return false
	match q.use:
		"ember":
			return brazier.in_reach(hero) and not brazier.ember
		"wear":
			return not buffs.has("mittens")
		"release":
			return not buffs.has("cloud")
		"squeeze":
			return not hero.squeezing()
	# драконий перчик уже действует навсегда — ни его, ни обычный перчик зря не тратим
	if held_id() in ["pepper", "dragonpepper"] and buffs.get("dragonpepper", 0.0) < 0.0:
		return false
	var hungry: bool = FOOD.has(held_id()) and food < FOOD_MAX - 0.5
	if q.get("warm_full", false):
		return hero.hp < hero.HP_MAX or warmth < WARMTH_MAX - 0.5 or hungry
	if q.has("heal"):
		return hero.hp < hero.HP_MAX or hungry
	if hungry:
		return true
	if q.has("warm"):
		return warmth < WARMTH_TOP - 0.5   # термос пьётся и при полной полоске — до 200
	return true

## Съесть или выпить вещь из руки.
func use_loot() -> void:
	var id := held_id()
	var q: Dictionary = Loot.ITEMS[id]
	if q.use == "light":
		# зажёг: сутки светит в руке или там, куда бросил
		take_one(selected)
		if not add_item("icicle_lit", 1, q.glow):
			add_item(id, 1)    # места нет (стопка из нескольких) — не зажигаем
			brazier.toast.emit("Освободи ячейку, чтобы зажечь сосульку", hero)
		return
	if q.use in ["magic", "wear", "release"]:
		# кирка — на время; рукавицы и облачко — пока сам не заберёшь (ячейка свободна)
		buffs[id] = q.buff
		_apply_buffs()
		take_one(selected)
		return
	if q.use == "squeeze":
		_squeeze()
		return
	if q.use == "ember":
		if brazier.put_ember(hero):
			take_one(selected)
		return
	# сначала утоляется голод, что осталось — в здоровье
	var nr := _nourish(id, q.get("heal", 0.0))
	if not hero.eat(nr[1], id):
		return
	food = minf(FOOD_MAX, food + nr[0])
	if q.get("warm_full", false):
		warmth = maxf(warmth, WARMTH_MAX)
	if q.has("warm"):
		warmth = minf(WARMTH_TOP, warmth + q.warm)
	if q.has("buff"):
		buffs[id] = q.buff      # ещё раз — время заново
		_apply_buffs()
	take_one(selected)

const CHOCO_SPEED := 1.5       # шоколад: во столько быстрее ходит и бегает…
const CHOCO_TIRE := 0.5        # …и столько сил тратит на стене
const JELLY_LEAP := 1.414      # желе: прыжок вдвое выше (скорость ×√2)
const PICK_FADE := 6.0         # кирка: за столько секунд до конца ледорубы мигают
const MITTEN_TIRE := 0.5       # рукавицы горного деда: сил на стене вдвое больше (тратятся вдвое медленнее)

func _apply_buffs() -> void:
	hero.haste = CHOCO_SPEED if buffs.has("chocolate") else 1.0
	# кирка — руки совсем не устают, шоколад — вдвое медленнее
	hero.tire = 0.0 if buffs.has("pickaxe") else (CHOCO_TIRE if buffs.has("chocolate") else 1.0) * (MITTEN_TIRE if buffs.has("mittens") else 1.0)
	hero.set_mittens(buffs.has("mittens"))
	hero.set_cloud(buffs.has("cloud"))
	hero.leap = JELLY_LEAP if buffs.has("jelly") else 1.0
	var pk: float = buffs.get("pickaxe", 0.0)
	hero.set_crystal(pk > PICK_FADE or (pk > 0.0 and fmod(pk, 0.5) < 0.3))
	hero.set_breath(buffs.has("dragonpepper"))

## Птица-крикун: сжал — странно кричит, олени вокруг в страхе убегают. BIRD_SAFE раз — как надо;
## дальше каждый раз одно из трёх: крикнет и улетит / лопнет от напряжения без крика / крикнет наоборот — олени сбегутся, и улетит.
const BIRD_SAFE := 3
var bird_fate := ""            # [тест] чем кончится следующий рискованный крик: away / pop / call
func _squeeze() -> void:
	var sl: Dictionary = slots[selected]
	var n := int(sl.get("t", 0.0)) + 1
	sl.t = float(n)
	var fate := "ok"
	if n > BIRD_SAFE:
		fate = bird_fate if bird_fate != "" else ["away", "pop", "call"][randi() % 3]
	hero.squeeze_bird(fate)
	if netitems != null:
		netitems.on_squeeze(fate)
	match fate:
		"ok":
			screamed.emit(hero.global_position, false)
			if n == BIRD_SAFE:
				brazier.toast.emit("Птица охрипла и дрожит: дальше — как повезёт", hero)
		"away":
			slots[selected] = null
			screamed.emit(hero.global_position, false)
			brazier.toast.emit("Птица крикнула в последний раз и улетела", hero)
		"pop":
			slots[selected] = null
			brazier.toast.emit("Птица не выдержала напряжения и лопнула! Крика не было", hero)
		"call":
			slots[selected] = null
			screamed.emit(hero.global_position, true)
			brazier.toast.emit("Крик вышел наоборот: олени бегут сюда! А птица улетела", hero)

## Сон снимает бафы, кроме вечных (драконий перчик); смерть — все (keep_forever = false).
func clear_buffs(keep_forever := false) -> void:
	for id: String in buffs.keys():
		if not (keep_forever and buffs[id] < 0.0):
			buffs.erase(id)
	if hero:
		_apply_buffs()

## Для экрана: [[вид, осталось, всего], ...]
func buff_list() -> Array:
	var out := []
	for id: String in buffs:
		# вечный — кольцо полное и не мигает
		out.append([id, 999.0, 999.0] if buffs[id] < 0.0 else [id, buffs[id], Loot.ITEMS[id].buff])
	return out

var photo_cb := Callable()     # ПКМ с фотоаппаратом (задаёт main.gd)
var book_cb := Callable()      # ПКМ с записками путника — открыть книжку (scripts/hint_book.gd)

## Бумбокс в руке включён.
func boombox_on() -> bool:
	var sl = slots[selected]
	return sl != null and sl.id == "boombox" and sl.get("t", 0.0) > 0.5

## В инвентаре есть включённый бумбокс (не в руке он висит на спине и играет, 20.12.2026).
func boombox_any_on() -> bool:
	for sl in slots:
		if sl and sl.id == "boombox" and sl.get("t", 0.0) > 0.5:
			return true
	return false

## Правая кнопка: использовать то, что в руке.
func use() -> void:
	if hero.limp() or hero.grip != hero.G_NONE or hero.carrying != null:
		return
	var id := held_id()
	# надетое и выпущенное (рукавицы, облачко) обратно не снимается (решение 02.12.2026)
	if can_eat():
		if hero.eat(0.0):
			food = minf(FOOD_MAX, food + FOOD.berry)
			take_one(selected)
	elif id == "camera":
		if photo_cb.is_valid():
			photo_cb.call()            # снимок делает scripts/photo_camera.gd
	elif id == "notebook":
		if book_cb.is_valid():
			book_cb.call()
	elif id == "boombox":
		var sl: Dictionary = slots[selected]
		sl.t = 0.0 if boombox_on() else 1.0
		brazier.toast.emit("Бумбокс играет" if boombox_on() else "Бумбокс выключен", hero)
	elif id == "brazier":
		var at: Dictionary = hero.look_at_point(4.5)
		if brazier.place(hero, at.pos if at.hit else Vector3.INF, at.normal):
			take_one(selected)
	elif can_use_loot():
		use_loot()
	elif id in ["fuel", "drywood"] and brazier.in_reach(hero):
		if brazier.feed(hero, Loot.ITEMS[id].portions if id == "drywood" else 1):
			take_one(selected)
	elif brazier.in_reach(hero) and brazier.ember:
		if not has_room("ember"):
			brazier.toast.emit("Некуда положить уголёк: освободи ячейку", hero)
		elif brazier.take_ember(hero):
			add_item("ember", 1)
	elif brazier.in_reach(hero) and brazier.lit:
		brazier.put_out(hero)
	elif id in ["fuel", "drywood"]:
		brazier.toast.emit("Подойди к жаровне, чтобы подкинуть топливо", hero)
	elif id == "ember":
		brazier.toast.emit("Подойди к жаровне, чтобы положить уголёк", hero)

# ---------- ночёвка ----------
const WAKE_HOUR := 7.0
const SLEEP_FROM := 23.5   # лечь можно с 23:30 (до этого с 20:00 держимся у огня)

## Время сна: с 23:30 до 5:00 — можно ложиться.
func is_sleep_time() -> bool:
	var h: float = fmod(atmo.hour, 24.0)
	return h >= SLEEP_FROM or h < 5.0

## Где можно переночевать: у костра (без топлива) или у горящей жаровни.
func can_sleep() -> bool:
	return is_sleep_time() and not hero.limp() and hero.grip == hero.G_NONE and (near_fire or near_brazier)

## Z: лечь спать (затемнение и сам сон делает main.gd).
func request_sleep() -> void:
	if not is_sleep_time():
		brazier.toast.emit("Спать рано: ложиться можно ближе к полуночи. Пока грейся у огня", hero)
	elif not (near_fire or near_brazier):
		brazier.toast.emit("Ночевать можно только у огня: поставь жаровню и разожги её", hero)
	elif hero.grip != hero.G_NONE or hero.limp() or hero.trap_id >= 0:
		pass
	else:
		sleep_requested.emit()

## Взять одну порцию топлива из инвентаря (жаровня берёт ночью сама).
## Сначала обычные ветки, потом сухие дрова. Возвращает, сколько порций (0 — нечего).
func take_fuel() -> int:
	for id: String in ["fuel", "drywood"]:
		for i in SLOTS:
			if slots[i] and slots[i].id == id:
				take_one(i)
				return Loot.ITEMS[id].portions if id == "drywood" else 1
	return 0

## Проспать до утра. Возвращает {"hours": сколько проспал, "full": хватило ли огня на всю ночь}.
func sleep_until_morning() -> Dictionary:
	var h: float = fmod(atmo.hour, 24.0)
	var need_h := (24.0 - h + WAKE_HOUR) if h >= WAKE_HOUR else (WAKE_HOUR - h)
	var need_s: float = need_h * atmo.DAY_SECONDS / 24.0
	var slept_s := need_s
	var full := true
	if not near_fire:
		# у жаровни: горит, пока есть топливо; спящий подкидывает своё
		slept_s = brazier.consume(need_s, self)
		full = slept_s >= need_s - 0.01
	if slept_s > 1.0:
		clear_buffs(true)  # за ночь всё прошло, кроме вечного
	var hours: float = slept_s * 24.0 / atmo.DAY_SECONDS
	food = maxf(0.0, food - FOOD_RATE * slept_s * 0.5)   # во сне есть хочется вдвое медленнее
	atmo.hour += hours
	while atmo.hour >= 24.0:
		atmo.hour -= 24.0
		atmo.day += 1
	if full:
		warmth = maxf(warmth, WARMTH_MAX)
	else:
		# огонь погас посреди ночи — проснулся от холода
		warmth = minf(warmth, 25.0)
	return {"hours": hours, "full": full}

## Подсказки над ячейками: что сделают E, правая кнопка и Q.
func hints() -> Array:
	var out := []
	hint_q = []
	if hero.carrying != null:
		return [Keys.name("throw") + " — поставить друга, держи — бросить"]
	if hero.carried_by != 0:
		return [Keys.name("jump") + " — вырваться"]
	if hero.trap_id >= 0 and hero.trap_exit >= 0.0:
		return []
	if hero.trap_id >= 0:
		return [Keys.name("jump") + " — жми много раз, чтобы раскрыть капкан (друг рядом разожмёт быстрее)"]
	if hero.help_target != null and hero.help_target.trap_id >= 0:
		return [Keys.name("take") + " — держи, чтобы разжать капкан"]
	if hero.help_target != null:
		return [Keys.name("take") + " — держи, чтобы поднять друга; коротко — взять на руки"]
	var q := take_target()
	var cf: CharacterBody3D = hero.carry_candidate()
	if cf != null and friend_first(cf, q):
		q = []
	hint_q = q
	if not q.is_empty():
		match q[0]:
			"brazier": out.append(Keys.name("take") + " — вырубить изо льда" if brazier.stuck > 0 else Keys.name("take") + " — поднять жаровню")
			"fuel": out.append(Keys.name("take") + " — взять ветки")
			"loot": out.append(Keys.name("take") + " — " + Loot.ITEMS[loot.items[q[1]][0]].take)
			"pack": out.append(Keys.name("take") + " — открыть рюкзак")
			"loose": out.append(Keys.name("take") + " — взять ягоду")
			"bush": out.append(Keys.name("take") + " — сорвать ягоду")
	if q.is_empty() and cf != null:
		out.append(Keys.name("take") + " — взять друга на руки")
	var u := use_hint()
	if u != "":
		out.append(u)
	if held_id() == "camera" and not hero.limp():
		out.append(Keys.name("selfie") + " или колесо — " + ("обычная камера" if hero.selfie else "селфи"))
	if can_toss():
		out.append(Keys.name("throw") + " — бросить, держи — сильнее")
	return out

func use_hint() -> String:
	var id := held_id()
	if can_eat():
		return Keys.name("use") + " — съесть"
	if can_use_loot():
		return Keys.name("use") + " — " + Loot.ITEMS[id].verb
	if id == "brazier":
		return Keys.name("use") + " — поставить"
	if id == "camera":
		return Keys.name("use") + " — фото" if not hero.selfie else Keys.name("use") + " — селфи"
	if id == "notebook":
		return Keys.name("use") + " — читать записки"
	if id == "boombox":
		return Keys.name("use") + " — выключить музыку" if boombox_on() else Keys.name("use") + " — включить музыку"
	if brazier.in_reach(hero):
		if brazier.ember and id not in ["fuel", "drywood"]:
			return Keys.name("use") + " — достать уголёк"
		if id == "fuel":
			return Keys.name("use") + " — подкинуть ветки" if brazier.lit else Keys.name("use") + " — зажечь жаровню"
		if id == "drywood":
			return Keys.name("use") + " — подкинуть сухие дрова" if brazier.lit else Keys.name("use") + " — зажечь жаровню"
		if brazier.lit:
			return Keys.name("use") + " — погасить жаровню"
	return ""

## Насколько сейчас ночь: 0 днём, 1 глубокой ночью.
func night_k() -> float:
	var h: float = fmod(atmo.hour, 24.0)
	return clampf(1.0 - smoothstep(5.0, 8.0, h) + smoothstep(18.5, 21.5, h), 0.0, 1.0)

func _physics_process(delta: float) -> void:
	if hero == null or hero.dead:
		return
	if not buffs.is_empty():
		for id: String in buffs.keys():
			if buffs[id] < 0.0:
				continue       # навсегда
			buffs[id] -= delta
			if buffs[id] <= 0.0:
				buffs.erase(id)
		_apply_buffs()
	# горящие сосульки в инвентаре гаснут через сутки и тают
	for i in SLOTS:
		var sl = slots[i]
		if sl and sl.id == "icicle_lit":
			sl.t -= delta
			if sl.t <= 0.0:
				slots[i] = null
				brazier.toast.emit("Сосулька погасла и растаяла", hero)
	_compass(delta)
	hero.cloud_tick(delta)
	var p := hero.global_position
	# холод: чем выше, ночью и в метель — тем сильнее
	var alt_k := clampf((p.y - home_y) / 900.0, 0.0, 1.2)
	cold_rate = (0.12 + alt_k * 1.7 + night_k() * 1.0 + atmo.level * 1.1) * COLD_K
	if buffs.has("pepper") or buffs.has("dragonpepper"):
		cold_rate = 0.0        # перчик — 5 минут не мёрзнешь, драконий — навсегда
	var dw := -cold_rate
	near_brazier = brazier != null and brazier.heats(p)
	if near_brazier:
		dw += brazier.HEAT
	near_fire = false
	for f in fires:
		if (f as Vector3).distance_to(p) < FIRE_R:
			near_fire = true
	if near_fire:
		dw += FIRE_HEAT
	if no_cold:
		dw = maxf(dw, 0.0)
		warmth = maxf(warmth, WARMTH_MAX)
	# голод
	if not no_cold:
		food = maxf(0.0, food - FOOD_RATE * delta)
	if food <= 0.0 and hero.hp > STARVE_FLOOR:
		hero.hp = maxf(STARVE_FLOOR, hero.hp - STARVE_HP * delta)
	# запас от термоса уходит от холода, а огонь выше полной полоски не поднимает
	warmth = clampf(warmth + dw * delta, 0.0, maxf(WARMTH_MAX, warmth))
	if not is_frozen and warmth <= FROZEN_AT:
		is_frozen = true
		froze.emit(true)
	elif is_frozen and warmth >= THAW_AT:
		is_frozen = false
		froze.emit(false)

# ---------- древесный компас ----------
const COMPASS_R := 250.0       # видит дрова в стольких метрах
var compass_to := Vector3.INF  # куда показывает веточка (INF — ничего рядом)
var compass_gold := false      # это сухие дрова (лист золотой), а не ветки (зелёный)
var compass_d := 0.0           # сколько до них метров
var _compass_t := 0.0
func _compass(delta: float) -> void:
	if held_id() != "compass":
		return
	_compass_t -= delta
	if _compass_t > 0.0:
		return
	_compass_t = 0.25
	var p := hero.global_position
	var best := Vector3.INF
	var bd := COMPASS_R
	# сухие дрова важнее: если есть в пределах — показывает на них
	if loot:
		for it in loot.items:
			if not it[3] and it[0] == "drywood":
				var d := Vector2(it[1].x - p.x, it[1].z - p.z).length()
				if d < bd:
					bd = d
					best = it[1]
	compass_gold = best != Vector3.INF
	if not compass_gold and fuel:
		for it in fuel.items:
			if not it[3]:
				var d := Vector2(it[1].x - p.x, it[1].z - p.z).length()
				if d < bd:
					bd = d
					best = it[1]
	compass_to = best
	compass_d = bd
