extends Node
## Проверка Царства льда: -- --ktest --shot=movie --seed=5 --pos=0,-300
var main: Node3D
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout
func key(k: Key, on: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = on
	Input.parse_input_event(e)
func put(p: Vector3) -> void:
	main.locations.load_around(p, 60.0)
	main.hero.global_position = p
	main.hero.velocity = Vector3.ZERO
func _ready() -> void:
	var T: Node3D = main.terrain
	var H: CharacterBody3D = main.hero
	var S: Node = main.survival
	var B: Node3D = main.brazier
	await wait(1.0)
	seed(3)
	var K: Node3D = main.locations.kingdom
	H.controls_enabled = false      # чтобы настоящая клавиатура не мешала
	if OS.get_environment("KT") == "icicle":
		await _icicles(T, H, K)
		get_tree().quit()
		return
	# пологие места: лёд и снег
	var ice := Vector3.INF
	var snow := Vector3.INF
	var best := 0.0
	for i in 40000:
		var x := randf_range(-1500, 1500)
		var z := randf_range(-900, -150)
		if not T.in_kingdom(x, z, 60.0) or T.in_lake(x, z, 12.0) or T.near_crevasse(x, z, 12.0):
			continue
		var n: Vector3 = T.normal_at(x, z)
		if T.ice_k(x, z) > 0.95 and n.y > best and T.lake_at(x, z, 40.0) == null and _clear(x, z):
			best = n.y
			ice = Vector3(x, T.height_at(x, z) + 0.1, z)
		if T.ice_k(x, z) == 0.0 and n.y > 0.985 and _clear(x, z):
			snow = Vector3(x, T.height_at(x, z) + 0.1, z)
	print("лёд ", ice.round(), " n=", snappedf(best, 0.001), " снег ", snow.round())
	for q in [["лёд", ice], ["снег", snow]]:
		put(q[1])
		await wait(0.4)
		print("  стоит на полу=", H.is_on_floor(), " slick=", H.slick)
		H.velocity = Vector3(5, 0, 0)
		await wait(0.8)
		print(q[0], ": через 0,8 с скорость ", snappedf(Vector2(H.velocity.x, H.velocity.z).length(), 0.1), " slick=", H.slick)
	put(ice)
	await wait(0.4)
	H.velocity = Vector3(7, 0, 0)
	H.cam_yaw = -PI / 2
	H.cam_pitch = -0.45
	await wait(0.1)
	H.want_throw = true
	await wait(1.2)
	print("держится за лёд: ", H.grip == H.G_HANG and H.cling_ice)
	print("с ледорубом: скорость ", snappedf(Vector2(H.velocity.x, H.velocity.z).length(), 0.1))
	H.grip = H.G_NONE
	# жаровня на льду
	put(ice)
	H.velocity = Vector3.ZERO
	await wait(0.5)
	S.slots = [{"id": "brazier", "n": 1}, {"id": "fuel", "n": 20}, null, null]
	B.holder = H
	S.selected = 0
	S.use()
	S.selected = 1
	S.use()
	S.use()
	Engine.time_scale = 6.0
	await wait(50.0)
	Engine.time_scale = 1.0
	print("жаровня на льду: горит=", B.lit, " утонула на ", snappedf(B.sink, 0.01), " вмёрзла=", B.stuck)
	H.global_position = B.ground_pos + Vector3(1.0, 0.5, 0)
	await wait(0.3)
	S.selected = 2
	for i in 5:
		S.take()
	print("после 5×E у героя: ", B.holder == H)
	# тонкий лёд
	var L: Array = T.lakes[0]
	S.warmth = 100.0
	S.no_cold = false
	put(L[0] + Vector3(0, 0.3, 0))
	await wait(0.6)
	print("озеро: стоит на ", snappedf(H.global_position.y - L[0].y, 0.01), " slick=", H.slick, " пол=", H.is_on_floor())
	for z in 14:
		await wait(0.18)
		print("   y=", snappedf(H.global_position.y - L[0].y, 0.01), " xz ", Vector2(H.global_position.x - L[0].x, H.global_position.z - L[0].z).snapped(Vector2.ONE * 0.1), " вода ", H.in_water, " пол ", H.is_on_floor(), " knock ", snappedf(H.knock_t, 0.1), " грип ", H.grip)
	print("через 3 с: в воде=", H.in_water, " y=", snappedf(H.global_position.y - L[0].y, 0.01), " тепло=", int(S.warmth))
	H.auto_yaw = 0.0
	H.auto_walk = true
	H.controls_enabled = true
	key(KEY_SPACE, true)
	var out := false
	for i in 40:
		await wait(0.15)
		if not H.in_water and H.global_position.y > L[0].y + 0.1 and T.lake_at(H.global_position.x, H.global_position.z, -0.5) == null:
			out = true
			break
	key(KEY_SPACE, false)
	H.controls_enabled = false
	H.auto_walk = false
	print("выбрался: ", out, " y=", snappedf(H.global_position.y - L[0].y, 0.01))
	# пробежать по озеру не останавливаясь
	var L2: Array = T.lakes[1]
	put(L2[0] + Vector3(0, 0.3, L2[1] * 0.75))
	H.velocity = Vector3(0, 0, -6)
	H.auto_walk = true
	H.auto_run = true
	var fell := false
	for i in 30:
		await wait(0.15)
		if H.in_water:
			fell = true
	print("пробежал озеро: провалился=", fell)
	H.auto_walk = false
	H.auto_run = false
	# жаровня на озере
	var L3: Array = T.lakes[2]
	put(L3[0] + Vector3(L3[1] * 0.4, 0.3, 0))
	await wait(0.3)
	S.slots = [{"id": "brazier", "n": 1}, {"id": "fuel", "n": 5}, null, null]
	B.holder = H
	S.selected = 0
	S.use()
	S.selected = 1
	S.use()
	put(L3[0] + Vector3(L3[1] + 6.0, 1.0, 0))
	Engine.time_scale = 4.0
	await wait(18.0)
	Engine.time_scale = 1.0
	print("жаровня на озере: ушла под лёд=", B._drowned(), " глубина ", snappedf(L3[0].y - B.ground_pos.y, 0.1))
	put(Vector3(B.ground_pos.x, L3[0].y - 0.8, B.ground_pos.z))
	await wait(0.8)
	S.selected = 2
	S.take()
	print("   жаровня ", B.ground_pos, " герой ", H.global_position, " lit ", B.lit, " stuck ", B.stuck, " слоты ", S.slots, " sink ", B.sink)
	print("достал из воды: ", B.holder == H)
	# сосулька
	var hit := false
	for ck in K._icicles:
		for q in K._icicles[ck]:
			put(Vector3(q[0].x, T.height_at(q[0].x, q[0].z) + 0.3, q[0].z))
			await wait(0.4)
			if not H.is_on_floor() or Vector2(H.global_position.x - q[0].x, H.global_position.z - q[0].z).length() > 0.5:
				continue
			var hp: float = H.hp
			q[4] = 1
			q[5] = 0.1
			var hp0 := H.global_position
			for z in 22:
				await wait(0.1)
				H.global_position = hp0
				if K._falling.size() > 0 and z % 3 == 0:
					print("   падает y=", snappedf(K._falling[0][0].global_position.y - hp0.y, 0.1), " вбок ", snappedf(Vector2(K._falling[0][0].global_position.x - hp0.x, K._falling[0][0].global_position.z - hp0.z).length(), 0.1))
			print("сосулька: высота ", snappedf(q[0].y - H.global_position.y, 0.1), " было ", int(hp), " стало ", int(H.hp), " осталось летящих ", K._falling.size())
			hit = true
			break
		if hit:
			break
	# можно ли пройти снегом снизу доверху (без льда круче 12° и без стенок круче 42°)
	_bfs(T)
	get_tree().quit()

func _clear(x: float, z: float) -> bool:
	var y: float = main.terrain.height_at(x, z)
	for d in [Vector3.ZERO, Vector3(3, 0, 0), Vector3(6, 0, 0)]:
		var hit: Dictionary = main.hero._ray(Vector3(x, y + 40, z) + d, Vector3(x, y - 5, z) + d)
		if not hit or absf(hit.position.y - main.terrain.height_at(hit.position.x, hit.position.z)) > 0.4:
			return false
	return true

func _bfs(T: Node3D) -> void:
	var st := 6.0
	var W := int(3800 / st)
	var D := int(1500 / st)
	var seen := {}
	var q := []
	var key0 := func(x: float, z: float) -> Vector2i: return Vector2i(int((x + 1900) / st), int((z + 1400) / st))
	for t in T.tunnels:
		if t[5] == T._king - 1:
			var p: Vector3 = t[1] + t[2] * (T.WALL_T + 20.0)
			var k: Vector2i = key0.call(p.x, p.z)
			q.append(k)
			seen[k] = true
	var goals := {}
	for t in T.tunnels:
		if t[5] == T._king:
			var p: Vector3 = t[1] - t[2] * 14.0
			goals[key0.call(p.x, p.z)] = t
	var got := 0
	var i := 0
	while i < q.size():
		var k: Vector2i = q[i]
		i += 1
		if goals.has(k):
			got += 1
		var x := k.x * st - 1900.0
		var z := k.y * st - 1400.0
		var h: float = T.height_at(x, z)
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
			var k2: Vector2i = k + d
			if seen.has(k2) or k2.x < 0 or k2.y < 0 or k2.x >= W or k2.y >= D:
				continue
			var x2 := k2.x * st - 1900.0
			var z2 := k2.y * st - 1400.0
			if T.wall_s(T._king, x2, z2) < 3.0 or T.wall_s(T._king - 1, x2, z2) > -T.WALL_T - 5.0:
				continue
			var up: float = (T.height_at(x2, z2) - h) / (st * Vector2(d).length())
			if up > 0.85 or (T.ice_k(x2, z2) > 0.5 and up > 0.21):
				continue
			seen[k2] = true
			q.append(k2)
	print("пешком без ледорубов доступно верхних проходов: ", got, " из ", goals.size(), ", клеток ", seen.size())

## Идёт / бежит под сосульку по прямой; «увернулся» — замер, как только что-то задрожало.
func _icicles(T: Node3D, H: CharacterBody3D, K: Node3D) -> void:
	var all := []
	for ck in K._icicles:
		all.append_array(K._icicles[ck])
	seed(1)
	all.shuffle()
	print("сосулек ", all.size())
	for mode in ["стоит", "шаг", "бег", "шаг+стоп"]:
		var n := 0
		var woke := 0
		var hits := 0
		var dmg := 0.0
		for q in all:
			if n >= 25:
				break
			if q[4] != 0:
				continue
			var a := randf() * TAU
			var d := Vector3(sin(a), 0, cos(a))
			var sp: float = 6.8 if mode == "бег" else 4.2
			var from: Vector3 = q[0] - d * (0.0 if mode == "стоит" else sp * 2.1)
			from.y = T.height_at(from.x, from.z) + 0.15
			var ok := true
			for k in 6:
				var w: Vector3 = from.lerp(Vector3(q[0].x, 0, q[0].z), k / 5.0)
				w.y = T.height_at(w.x, w.z)
				if T.lake_at(w.x, w.z, 3.0) != null or T.near_crevasse(w.x, w.z, 4.0) or T.normal_at(w.x, w.z).y < (0.96 if mode != "бег" else 0.93) or H._ray(w + Vector3(0, 1.0, 0), w + d * 2.0 + Vector3(0, 1.2, 0)):
					ok = false
			if not ok:
				continue
			n += 1
			H.heal_full()
			H.knock_t = 0.0
			put(from)
			await wait(0.3)
			H.auto_yaw = atan2(-d.x, -d.z)
			H.auto_walk = mode != "стоит"
			H.auto_run = mode == "бег"
			if H.auto_walk:
				H.velocity = d * sp
			var hp: float = H.hp
			var w0 := false
			for z in 40:
				await wait(0.1)
				for r in all:
					if r[4] != 0:
						if not w0 and mode == "стоит":
							print("   скорость ", Vector2(H.velocity.x, H.velocity.z).length(), " сдвиг ", H.global_position - from, " slick ", H.slick)
						w0 = true
				if w0 and mode == "шаг+стоп":
					H.auto_walk = false
					H.velocity = Vector3.ZERO
				if H.hp < hp:
					break
			H.auto_walk = false
			H.auto_run = false
			woke += int(w0)
			hits += int(H.hp < hp)
			dmg += hp - H.hp
			await wait(1.2)
		print(mode, ": попыток ", n, " сорвалось ", woke, " попало ", hits, " урон ", int(dmg))
