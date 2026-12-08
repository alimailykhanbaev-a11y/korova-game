extends Node
## Проверка охоты йети (08.12.2026): Godot --path . -- --yetiwalk --seed=5 --pos=0,-300 ; YETILOG=1.
## Ждёт йети, ставит героя в 150 м (охота включена), печатает расстояние раз в 3 с; потом уводит героя на ~700 м (виртуальный ход).
var main: Node3D

func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout

func _put(p: Vector3) -> void:
	main.hero.global_position = Vector3(p.x, main.terrain.height_at(p.x, p.z) + 0.3, p.z)
	main.hero.velocity = Vector3.ZERO

func _ready() -> void:
	await wait(1.0)
	main.hero.controls_enabled = false
	var d: Array = []
	var T: Node3D = main.terrain
	for n in T.tunnels.size():
		if T.tunnels[n][5] != T._king - 1:
			continue
		d = main.place_den(n)
		if d.size() == 2:
			break
		await wait(2.0)
	if d.size() != 2:
		print("yetiwalk: логова нет")
		get_tree().quit()
		return
	var dc: Vector2 = d[0]
	main.locations.load_around(Vector3(dc.x, 0, dc.y), 200.0)
	_put(Vector3(dc.x + 60, 0, dc.y))
	var y: Node3D = null
	for i in 60:
		var ys: Array = main.chunks.alive("yeti")
		if ys.size() > 0:
			y = ys[0]
			break
		await wait(0.5)
	if y == null:
		print("yetiwalk: йети нет")
		get_tree().quit()
		return
	var c: Vector3 = y.skel.global_position
	_put(c + Vector3(150, 0, 0))
	main.hunt_was_in = true
	main.hunt_wait = 0.0
	for i in 6:
		await wait(3.0)
		print("yetiwalk near: ", y.NAMES[y.state], " до героя ", snappedf(y._d2(main.hero.global_position), 1.0), " v ", snappedf(y.vel.length(), 0.1))
	for a in [0.0, 1.57, 3.14, 4.71]:
		var p: Vector3 = y.skel.global_position + Vector3(cos(a), 0, sin(a)) * 800.0
		if main.terrain.in_kingdom(p.x, p.z, 20.0):
			main.locations.load_around(p, 150.0)
			_put(p)
			print("yetiwalk: герой ушёл на ", p.round(), " den_n ", main.den_n)
			break
	for i in 40:
		await wait(3.0)
		var ys: Array = main.chunks.alive("yeti")
		var yp: Vector3 = main.yeti_v
		print("yetiwalk far: жив=", ys.size(), " den_n=", main.den_n, " yeti_v=", yp.round(), " до героя ", snappedf(Vector2(yp.x - main.hero.global_position.x, yp.z - main.hero.global_position.z).length(), 1.0))
	get_tree().quit()
