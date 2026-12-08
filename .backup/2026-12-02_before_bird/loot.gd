extends Node3D
## Лут: вещи, которые лежат в мире (решено 02.12.2026, раздел «лут» в документе). Любая просто лежит в инвентаре,
## пока игрок сам её не использует (survival.gd). Дебафов нет. Первый шаг: простые вещи в начальном лагере — для проверки.
## У каждой вещи свой номер — в мультиплеере хост будет решать, кто её подобрал.

signal picked(id: int, kind: String, by: Node3D)

const LootLook := preload("res://scripts/loot_look.gd")
const Magic := preload("res://scripts/magic_look.gd")
const PICK_R := 2.0
const SEE_FAR := 110.0
const STACK := 3               # столько одинаковых в одной ячейке

## tier: 0 — нормальный, 1 — редкий, 2 — суперредкий. size — в мире, hand — в руке.
## buff — сколько секунд действует; -1 — навсегда (до смерти, сон не снимает). use: eat / drink / fuel. verb — подсказка правой кнопки, take — что берёт E.
const ITEMS := {
	"jerky": {"name": "Вяленое мясо", "take": "взять мясо", "verb": "съесть", "use": "eat", "tier": 0, "size": 0.36, "hand": 0.24, "heal": 20.0},
	"thermos": {"name": "Термос с чаем", "take": "взять термос", "verb": "выпить чай", "use": "drink", "tier": 0, "size": 0.42, "hand": 0.30, "warm": 50.0},
	"chocolate": {"name": "Шоколад", "take": "взять шоколад", "verb": "съесть", "use": "eat", "tier": 0, "size": 0.36, "hand": 0.24, "buff": 60.0},
	"pepper": {"name": "Перчик", "take": "взять перчик", "verb": "съесть", "use": "eat", "tier": 1, "size": 0.34, "hand": 0.22, "buff": 300.0},
	"drywood": {"name": "Сухие дрова", "take": "взять сухие дрова", "verb": "подкинуть сухие дрова", "use": "fuel", "tier": 0, "size": 0.95, "hand": 0.54, "portions": 2},
	# редкие (02.12.2026): необычные вещи, каких в жизни не встретишь
	"icicle": {"name": "Светящаяся сосулька", "take": "взять сосульку", "verb": "зажечь сосульку", "use": "light", "tier": 1, "size": 0.62, "hand": 0.40, "glow": 600.0},
	"icicle_lit": {"name": "Сосулька светится", "take": "взять светящуюся сосульку", "verb": "", "use": "none", "tier": 1, "size": 0.62, "hand": 0.40, "hidden": true},
	"dragonpepper": {"name": "Драконий перчик", "take": "взять драконий перчик", "verb": "съесть", "use": "eat", "tier": 2, "size": 0.40, "hand": 0.26, "buff": -1.0},
	"marshmallow": {"name": "Вечно горячий маршмеллоу", "take": "взять маршмеллоу", "verb": "съесть", "use": "eat", "tier": 1, "size": 0.56, "hand": 0.36, "heal": 100.0, "warm_full": true},
	"jelly": {"name": "Прыгучее желе", "take": "взять желе", "verb": "съесть", "use": "eat", "tier": 1, "size": 0.34, "hand": 0.24, "buff": 180.0},
	# суперредкие (02.12.2026): магические, вокруг — северное сияние (scripts/magic_look.gd)
	"ember": {"name": "Негаснущий уголёк", "take": "взять уголёк", "verb": "положить уголёк в жаровню", "use": "ember", "tier": 2, "size": 0.32, "hand": 0.22},
	"mittens": {"name": "Рукавицы горного деда", "take": "взять рукавицы", "verb": "надеть рукавицы", "use": "wear", "tier": 2, "size": 0.52, "hand": 0.34, "buff": -1.0},
	"compass": {"name": "Древесный компас", "take": "взять компас", "verb": "", "use": "hold", "tier": 2, "size": 0.36, "hand": 0.26},
	"cloud": {"name": "Ручное облачко", "take": "взять облачко", "verb": "выпустить облачко", "use": "release", "tier": 2, "size": 0.62, "hand": 0.42, "buff": -1.0},
	"pickaxe": {"name": "Магическая кирка", "take": "взять кирку", "verb": "зачаровать ледорубы", "use": "magic", "tier": 1, "size": 0.66, "hand": 0.44, "buff": 180.0},
}
const GLOW_FADE := 30.0        # сосулька: за столько секунд до конца начинает тускнеть

var terrain: Node3D
var items := []                # [вид, точка, узел, взята ли, локация, сколько ещё светит (сосулька)]
var _mesh := {}

func setup(tr: Node3D) -> void:
	terrain = tr

## [проверка] Пока рюкзаков нет: все вещи лежат рядами перед героем в начальном лагере, по COPIES штук.
const COPIES := 3
func lay_for_test() -> void:
	var sp: Vector2 = terrain.SPAWN
	var col := [0, 0, 0]
	for id: String in ITEMS:
		if ITEMS[id].get("hidden", false):
			continue
		var tier: int = ITEMS[id].tier
		var i: int = col[tier]
		col[tier] += 1
		# обычные — первый ряд, редкие — второй, суперредкие — третий
		for k in COPIES:
			add(id, sp + Vector2(-0.8 + i * 1.25, -4.2 - tier * 4.4 - k * 1.1), 0.5 + i * 0.9 + k * 1.3)

func add(id: String, p: Vector2, yaw := 0.0) -> void:
	_lay(id, Vector3(p.x, terrain.height_at(p.x, p.y), p.y), terrain.normal_at(p.x, p.y), yaw)

func add_thrown(id: String, at: Vector3, nrm: Vector3, yaw: float, glow := 0.0) -> void:
	_lay(id, at, nrm, yaw, glow)

func _lay(id: String, at: Vector3, nrm: Vector3, yaw: float, glow := 0.0) -> void:
	var n := model(id)
	add_child(n)
	n.global_position = at
	var right := nrm.cross(Vector3.FORWARD).normalized()
	n.basis = Basis(right, nrm, right.cross(nrm)) * Basis(Vector3.UP, yaw)
	items.append([id, at, n, false, terrain.location_at(at.x, at.z), glow])

## Вещь, как она лежит на земле (низ в нуле).
func model(id: String) -> Node3D:
	var s: float = ITEMS[id].size
	if not _mesh.has(id):
		_mesh[id] = LootLook.make(id, s, 0.009 if id == "drywood" else 0.007)
	var mi: MeshInstance3D = _mesh[id].duplicate()
	mi.visibility_range_end = SEE_FAR
	mi.visibility_range_end_margin = 10.0
	match id:
		"thermos", "jelly":
			mi.position.y = s * 0.5      # стоит
		"ember":
			mi.position.y = s * 0.33
		"compass":
			mi.position.y = s * 0.16     # лежит циферблатом вверх
		"cloud":
			mi.position.y = s * 0.9      # висит над землёй на верёвочке
		"drywood":
			mi.position.y = 0.12
		_:
			# лежит плашмя, чуть приподнят на камешке снега
			mi.rotation.x = -PI * 0.5 + 0.12
			mi.position.y = s * (0.14 if id != "pepper" else 0.16)
	var n := Node3D.new()
	n.add_child(mi)
	var lt := LootLook.light(id)
	if lt:
		lt.position.y = 0.25
		n.add_child(lt)
	if ITEMS[id].tier == 2:
		n.add_child(Magic.aura())
	return n

## Светящаяся сосулька на земле тоже гаснет через сутки — и тает.
func _physics_process(delta: float) -> void:
	for it in items:
		if it[3] or it[0] != "icicle_lit":
			continue
		it[5] -= delta
		var lt := (it[2] as Node3D).get_child(1) as OmniLight3D
		if lt:
			lt.light_energy = LootLook.LIGHT_E * clampf(it[5] / GLOW_FADE, 0.0, 1.0)
		if it[5] <= 0.0:
			it[3] = true
			(it[2] as Node3D).queue_free()

func near(pos: Vector3) -> Array:
	var out := []
	for i in items.size():
		var it: Array = items[i]
		var d: Vector3 = it[1] - pos
		if not it[3] and absf(d.y) < 2.2 and Vector2(d.x, d.z).length() < PICK_R:
			out.append(i)
	return out

## Забрать (в сети это будет делать хост). Возвращает вид или "".
func take(i: int, by: Node3D) -> String:
	if items[i][3]:
		return ""
	items[i][3] = true
	(items[i][2] as Node3D).queue_free()
	picked.emit(i, items[i][0], by)
	return items[i][0]

## Локация выключена — вещей там больше нет.
func drop(loc: int) -> void:
	for it in items:
		if it[4] == loc and not it[3]:
			it[3] = true
			(it[2] as Node3D).queue_free()

# ---------- сохранение ----------
func state(loc: int) -> Array:
	var out := []
	for it in items:
		if not it[3] and it[4] >= loc:
			out.append([it[0], it[1], it[2].basis, it[5]])
	return out

func restore(d: Array) -> void:
	for it in items:
		if not it[3]:
			it[3] = true
			(it[2] as Node3D).queue_free()
	for q in d:
		if ITEMS.has(q[0]):
			_lay(q[0], q[1], (q[2] as Basis).y, 0.0, q[3] if q.size() > 3 else 0.0)
			items[-1][2].basis = q[2]
