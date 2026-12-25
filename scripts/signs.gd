extends Node3D
## Деревянные знаки-картинки у входа в локацию (25.12.2026). Модель: репо blender, проекты/korova/signs
## (signs.blend → export_game.py → assets/signs.glb: все знаки одним файлом, текстура общая).
## Стоят вдоль ровной тропы за проходом, лицом к идущим; живут вместе с лагерем (main._put_camp, _update_next_camp).
## Знаки — от самой локации, а не от её номера: порядок локаций случайный. У всех игроков одинаково.
const MODEL := preload("res://assets/signs.glb")
const Hazards := preload("res://scripts/hazards.gd")
const ALONG := [46.0, 60.0, 73.0, 86.0]    # м от начала тропы (сам лагерь — на 54)
const OFF := 1.4                           # от края тропы вбок
const TURN := 0.22                         # чуть повёрнуты к середине тропы

var terrain: Node3D
var _wait := []                # знаки, под которыми ещё нет подробной земли

static func kinds(terrain_: Node3D, l: int) -> Array:
	var k := []
	if terrain_.is_snow_forest(l):
		k = ["deer", "hare", "trap"]
	elif terrain_.is_ice_kingdom(l):
		k = ["yeti", "thin_ice", "icicles", "penguin"]
	elif terrain_.is_mountains(l):
		k = ["goat"]
	# лавины выключены (решение 25.12.2026) — и знака нет; включат AVAL_ON — встанет сам
	if Hazards.AVAL_ON and not k.is_empty() and not terrain_.is_ice_kingdom(l):
		k.append("avalanche")
	return k

## n — номер прохода в terrain.tunnels.
func setup(terrain_: Node3D, n: int) -> void:
	terrain = terrain_
	top_level = true
	global_transform = Transform3D.IDENTITY
	var t: Array = terrain.tunnels[n]
	var side: float = terrain.camps[n][1]
	var src := MODEL.instantiate()
	var list := kinds(terrain, t[5] + 1)
	for i in list.size():
		var m := src.find_child("sign_" + list[i], true, false) as MeshInstance3D
		if m == null:
			push_error("нет знака " + list[i])
			continue
		var s := side if i % 2 == 0 else -side        # первый — со стороны лагеря, дальше через один
		var body := StaticBody3D.new()
		body.name = list[i]
		var mi := MeshInstance3D.new()
		mi.mesh = m.mesh
		body.add_child(mi)
		var cs := CollisionShape3D.new()
		var c := CylinderShape3D.new()
		c.radius = 0.12
		c.height = 2.0
		cs.shape = c
		cs.position.y = 1.0
		body.add_child(cs)
		add_child(body)
		body.rotation.y = -s * TURN                   # лицо в +Z — навстречу идущим из прохода
		body.position = Vector3(t[0] + s * (terrain.PASS_HW + OFF), 0, t[1].z - ALONG[i])
		_seat(body)
		_wait.append(body)
	src.free()

## На склоне — по нижнему краю сугробика, чтобы он не висел (столб уходит в землю ещё на 0,4 м).
func _seat(b: Node3D) -> void:
	var y: float = terrain.height_at(b.position.x, b.position.z)
	for i in 8:
		var a := TAU * i / 8.0
		y = minf(y, terrain.height_at(b.position.x + cos(a) * 0.27, b.position.z + sin(a) * 0.27))
	b.position.y = y

## Подробная земля подгружается позже лагеря — тогда сажаем точно.
func _process(_d: float) -> void:
	for b: Node3D in _wait.duplicate():
		if terrain.ready_at(b.position.x, b.position.z):
			_seat(b)
			_wait.erase(b)
	if _wait.is_empty():
		set_process(false)
