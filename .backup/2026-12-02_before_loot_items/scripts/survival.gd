extends Node
## Тепло и инвентарь одного игрока. У каждого игрока своё (в мультиплеере — у каждого героя).
## Греют: большой костёр в деревне, костёр у избушки на вершине и зажжённая жаровня рядом.
## От холода не умирают: замёрзший герой медленнее, трясётся и не может бросать руки.

const Thrown := preload("res://scripts/thrown.gd")

signal froze(on: bool)
signal sleep_requested
const FROZEN_AT := 3.0         # ниже — замёрз
const THAW_AT := 15.0          # выше — руки снова слушаются
var is_frozen := false

const WARMTH_MAX := 100.0
const FIRE_HEAT := 20.0        # у большого костра
const FIRE_R := 7.0
const COLD_K := 0.5            # насколько быстро уходит тепло (1 — как было до 29.11.2026)
const START_FUEL := 3

var hero: CharacterBody3D
var atmo: Node3D
var brazier: Node3D
var berries: Node3D            # кусты с ягодами
var fuel: Node3D               # ветки на земле
var home_y := 0.0              # высота деревни: выше — холоднее
var fires := []                # точки костров

var warmth := WARMTH_MAX
# инвентарь: 4 ячейки, выбор клавишами 1–4. Ячейка: {"id": "brazier"/"fuel", "n": сколько} или null
const SLOTS := 4
const STACKS := ["fuel", "berry"]   # складываются стопкой
var slots := [null, null, null, null]
var selected := 0
var cold_rate := 0.0
var no_cold := false           # [тест] тепло не уходит (клавиша T, только в проверочной сборке)
var near_fire := false
var near_brazier := false

func setup(h: CharacterBody3D, a: Node3D, b: Node3D, home: float, fire_points: Array) -> void:
	hero = h
	atmo = a
	brazier = b
	home_y = home
	fires = fire_points
	if brazier and brazier.holder == hero:
		add_item("brazier", 1)
	add_item("fuel", START_FUEL)

## Положить в инвентарь. Топливо складывается в одну стопку. false — некуда.
func add_item(id: String, n: int) -> bool:
	if id in STACKS:
		for sl in slots:
			if sl and sl.id == id:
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
	return null in slots or (id in STACKS and count(id) > 0)

## Что возьмёт E: из всего, до чего можно дотянуться, — то, что ближе к прицелу. [вид, номер, точка] или [].
func take_target() -> Array:
	if hero.limp() or hero.grip != hero.G_NONE:
		return []
	var p := hero.global_position
	var list := []
	if brazier.in_reach(hero) and not brazier.lit and null in slots:
		list.append(["brazier", 0, brazier.ground_pos + Vector3(0, 0.2, 0)])
	if fuel and has_room("fuel"):
		for i: int in fuel.near(p):
			list.append(["fuel", i, fuel.items[i][1]])
	if berries and has_room("berry"):
		for i: int in berries.loose_near(p):
			list.append(["loose", i, berries.loose[i][0]])
		var b: int = berries.find_near(p)
		if b >= 0:
			list.append(["bush", b, berries.bushes[b][0] + Vector3(0, 0.5, 0)])
	var cam: Transform3D = hero.camera.global_transform
	var best := []
	var bs := INF
	for q in list:
		var to: Vector3 = q[2] - cam.origin
		var s: float = (-cam.basis.z).angle_to(to) + p.distance_to(q[2]) * 0.15
		if s < bs:
			bs = s
			best = q
	return best

## E: взять. Рядом друг без сознания — E его поднимает (main.gd), а не берёт вещи.
func take() -> void:
	if hero.help_target != null:
		return
	var q := take_target()
	if q.is_empty():
		return
	match q[0]:
		"brazier":
			if brazier.pick_up(hero):
				add_item("brazier", 1)
		"fuel":
			var kind: int = fuel.take(q[1], hero)
			if kind >= 0:
				add_item("fuel", fuel.VALUE[kind])
		"loose":
			if berries.take_loose(q[1]):
				add_item("berry", 1)
		"bush":
			var n: int = berries.take(q[1], hero)
			if n > 0:
				add_item("berry", n)

const TOSS_MIN := 1.6          # дотянуться от глаз, если только нажать Q (на земле — около метра)
const DROP_AT := 1.0           # обычное нажатие кладёт не дальше стольких метров перед собой
const TOSS_MAX := {"brazier": 7.0, "fuel": 13.0, "berry": 14.0}   # докуда — в полную силу

func toss_range(k: float) -> float:
	return lerpf(TOSS_MIN, TOSS_MAX.get(held_id(), 20.0), k)

func can_toss() -> bool:
	return held_id() != "" and not hero.limp() and hero.grip == hero.G_NONE and hero.eat_t <= 0.0 and hero.knock_t <= 0.0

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
	hero.toss_swing(id)
	take_one(selected)

## Можно ли сейчас съесть ягоду из руки.
func can_eat() -> bool:
	return held_id() == "berry" and hero.hp < hero.HP_MAX and not hero.limp() and hero.grip == hero.G_NONE

## Правая кнопка: использовать то, что в руке.
func use() -> void:
	if hero.limp() or hero.grip != hero.G_NONE:
		return
	var id := held_id()
	if can_eat():
		if hero.eat(berries.HEAL):
			take_one(selected)
	elif id == "brazier":
		var at: Dictionary = hero.look_at_point(4.5)
		if brazier.place(hero, at.pos if at.hit else Vector3.INF, at.normal):
			take_one(selected)
	elif id == "fuel" and brazier.in_reach(hero):
		if brazier.feed(hero):
			take_one(selected)
	elif brazier.in_reach(hero) and brazier.lit:
		brazier.put_out(hero)
	elif id == "fuel":
		brazier.toast.emit("Подойди к жаровне, чтобы подкинуть топливо", hero)

# ---------- ночёвка ----------
const WAKE_HOUR := 7.0

## Сейчас вечер или ночь (с 19:00 до 5:00) — можно ложиться.
func is_sleep_time() -> bool:
	var h: float = fmod(atmo.hour, 24.0)
	return h >= 19.0 or h < 5.0

## Где можно переночевать: у костра (без топлива) или у горящей жаровни.
func can_sleep() -> bool:
	return is_sleep_time() and not hero.limp() and hero.grip == hero.G_NONE and (near_fire or near_brazier)

## Z: лечь спать (затемнение и сам сон делает main.gd).
func request_sleep() -> void:
	if not is_sleep_time():
		brazier.toast.emit("Спать рано: ложиться можно с 19:00", hero)
	elif not (near_fire or near_brazier):
		brazier.toast.emit("Ночевать можно только у огня: поставь жаровню и разожги её", hero)
	elif hero.grip != hero.G_NONE or hero.limp():
		pass
	else:
		sleep_requested.emit()

## Взять одну порцию топлива из инвентаря (жаровня берёт ночью сама).
func take_fuel() -> bool:
	for i in SLOTS:
		if slots[i] and slots[i].id == "fuel":
			take_one(i)
			return true
	return false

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
	var hours: float = slept_s * 24.0 / atmo.DAY_SECONDS
	atmo.hour += hours
	while atmo.hour >= 24.0:
		atmo.hour -= 24.0
		atmo.day += 1
	if full:
		warmth = WARMTH_MAX
	else:
		# огонь погас посреди ночи — проснулся от холода
		warmth = minf(warmth, 25.0)
	return {"hours": hours, "full": full}

## Подсказки над ячейками: что сделают E, правая кнопка и Q.
func hints() -> Array:
	var out := []
	if hero.help_target != null:
		return ["E — держи, чтобы поднять друга"]
	var q := take_target()
	if not q.is_empty():
		match q[0]:
			"brazier": out.append("E — вырубить изо льда" if brazier.stuck > 0 else "E — поднять жаровню")
			"fuel": out.append("E — взять ветки")
			"loose": out.append("E — взять ягоду")
			"bush": out.append("E — собрать ягоды")
	var u := use_hint()
	if u != "":
		out.append(u)
	if can_toss():
		out.append("Q — бросить, держи — сильнее")
	return out

func use_hint() -> String:
	var id := held_id()
	if can_eat():
		return "ПКМ — съесть"
	if id == "brazier":
		return "ПКМ — поставить"
	if brazier.in_reach(hero):
		if id == "fuel":
			return "ПКМ — подкинуть ветки" if brazier.lit else "ПКМ — зажечь жаровню"
		if brazier.lit:
			return "ПКМ — погасить жаровню"
	return ""

## Насколько сейчас ночь: 0 днём, 1 глубокой ночью.
func night_k() -> float:
	var h: float = fmod(atmo.hour, 24.0)
	return clampf(1.0 - smoothstep(5.0, 8.0, h) + smoothstep(18.5, 21.5, h), 0.0, 1.0)

func _physics_process(delta: float) -> void:
	if hero == null or hero.dead:
		return
	var p := hero.global_position
	# холод: чем выше, ночью и в метель — тем сильнее
	var alt_k := clampf((p.y - home_y) / 900.0, 0.0, 1.2)
	cold_rate = (0.12 + alt_k * 1.7 + night_k() * 1.0 + atmo.level * 1.1) * COLD_K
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
		warmth = WARMTH_MAX
	warmth = clampf(warmth + dw * delta, 0.0, WARMTH_MAX)
	if not is_frozen and warmth <= FROZEN_AT:
		is_frozen = true
		froze.emit(true)
	elif is_frozen and warmth >= THAW_AT:
		is_frozen = false
		froze.emit(false)
