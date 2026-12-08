extends Node
## Проверка звуков шагов: -- --steptest --shot=movie --seed=5 --nocold --hour=13
var main: Node3D
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout
func walk(nm: String, p: Vector3, yaw := 0.0) -> void:
	var H: CharacterBody3D = main.hero
	H.set_flying(false)
	H.global_position = p
	H.velocity = Vector3.ZERO
	await wait(0.8)
	H.auto_yaw = yaw
	H.auto_walk = true
	var seen := {}
	for i in 6:
		await wait(0.15)
		seen[H._surface()] = seen.get(H._surface(), 0) + 1
	print("ШАГ %s: %s  файл %s  склон %.2f  высота %d" % [nm, seen, H.feet.stream.resource_path.get_file() if H.feet else "-", H.get_floor_normal().y, H.global_position.y])
	H.auto_walk = false
	await wait(0.4)
func at(x: float, z: float) -> Vector3:
	return Vector3(x, main.terrain.height_at(x, z) + 0.4, z)
func _ready() -> void:
	await wait(3.0)
	var T: Node3D = main.terrain
	await walk("лагерь", at(T.SPAWN.x, T.SPAWN.y))
	var c: Vector3 = T.cave_point(6.0, 0.0)
	await walk("пещера", at(c.x, c.z))
	# голые камни подножия: встаём сверху
	var done := 0
	var sp: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	for i in 60000:
		var x: float = T.SPAWN.x + randf_range(-250, 250)
		var z: float = T.SPAWN.y + randf_range(-250, 150)
		var h: float = T.height_at(x, z)
		var r := PhysicsRayQueryParameters3D.create(Vector3(x, h + 15, z), Vector3(x, h - 1, z))
		var hit := sp.intersect_ray(r)
		if hit and hit.collider.has_meta("stone") and hit.normal.y > 0.93:
			await walk("камень", hit.position + Vector3(0, 0.2, 0))
			done += 1
			if done >= 2:
				break
	done = 0
	for i in 20000:
		var x: float = T.SPAWN.x + randf_range(-400, 400)
		var z: float = T.SPAWN.y + randf_range(-400, 100)
		var n: Vector3 = T.normal_at(x, z)
		if n.y < 0.775 and n.y > 0.755 and T.snow_at(x, z, T.height_at(x, z)) < 0.1:
			await walk("склон-скала", at(x, z), atan2(n.x, n.z) + PI * 0.5)
			done += 1
			if done >= 2:
				break
	for l in [1, 2]:
		main._jump(T.loc_rect(l).get_center())
		await wait(2.0)
		var w: Rect2 = T.loc_rect(l)
		var cnt := [0, 0]
		for i in 20000:
			var x := w.get_center().x + randf_range(-300, 300)
			var z := w.get_center().y + randf_range(-150, 150)
			if T.location_at(x, z) != l or T.normal_at(x, z).y < 0.95 or T.near_crevasse(x, z, 6.0) or T.in_lake(x, z, 6.0):
				continue
			var k := 1 if T.ice_k(x, z) > 0.95 else 0
			if k == 0 and T.ice_k(x, z) > 0.0:
				continue
			if cnt[k] < 1:
				cnt[k] += 1
				await walk("локация %d, %s" % [l, "лёд" if k else "снег"], at(x, z))
	print("музыка: ", main.find_children("*", "Ambience", true, false).map(func(a): return [a.music_day.playing, a.music_day.volume_db, a.music_day.stream.get_length()]))
	get_tree().quit()
