extends Node
## Проверка лагерей, перехода вдвоём, смерти и сохранения:
## -- --camptest=папка_для_снимков --shot=movie --bot --scene --seed=5 --nocold --savefile=путь [--continue] [--case=alone|king]
var main: Node3D
var dir := ""
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout
func snap(n: String) -> void:
	RenderingServer.force_draw()
	get_viewport().get_texture().get_image().save_png(dir + "/" + n + ".png")
func put(p: Vector3) -> void:
	main.hero.global_position = p
	main.hero.velocity = Vector3.ZERO
func bot() -> Node:
	for b in get_tree().get_nodes_in_group("bot"):
		return b
	return null
func ground(x: float, z: float) -> Vector3:
	return Vector3(x, main.terrain.height_at(x, z) + 0.4, z)

func cross(w: int, k: int, leader: CharacterBody3D) -> void:
	var t: Array = main.terrain.tunnels[w * main.terrain.PASS_COUNT + k]
	var q: Vector3 = t[1] - t[2] * 12.0
	main.locations.load_around(q, 200.0)
	leader.global_position = ground(q.x, q.z)
	leader.velocity = Vector3.ZERO
	leader.auto_yaw = atan2(-t[2].x, -t[2].z)
	leader.auto_walk = true
	leader.auto_run = true
	var left := 40.0
	while main.level == w and left > 0.0:
		await wait(0.1)
		left -= 0.1
	leader.auto_walk = false
	leader.auto_run = false

func _ready() -> void:
	var case := "main"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--case="):
			case = a.substr(7)
	if get_tree().root.has_meta("old_seed"):
		return
	await wait(1.5)
	await call("_" + case)
	get_tree().quit()

func _main() -> void:
	var H: CharacterBody3D = main.hero
	var B: CharacterBody3D = bot().body
	var T: Node3D = main.terrain
	bot().set_physics_process(false)       # бот стоит далеко
	main.survival.selected = 0
	main.survival.use()
	print("жаровня на земле: ", main.brazier.holder == null)
	var far := B.global_position
	var seen := [false]
	_film(seen)
	await cross(0, 5, H)
	print("перешли: уровень ", main.level, "; бот был в ", roundi(far.distance_to(H.global_position)), " м")
	await wait(1.2)
	snap("scene1")
	await wait(3.0)
	snap("scene2")
	await wait(8.5)
	snap("scene3")
	await wait(5.0)
	print("после сценки: бот в ", snappedf(B.global_position.distance_to(H.global_position), 0.1), " м; жаровня в лагере ", main.brazier.ground_pos.distance_to(main.camp.brazier_spot()) < 1.5, "; управление ", H.controls_enabled, "; до костра ", roundi(H.global_position.distance_to(main.camp.fire_at)))
	H.cam_yaw = atan2(H.global_position.x - main.camp.fire_at.x, H.global_position.z - main.camp.fire_at.z)
	snap("camp_fp")
	var slope := 0.0
	for a in 12:
		var c: Vector3 = main.camp.global_position
		slope = maxf(slope, absf(T.height_at(c.x + cos(a * TAU / 12) * 5.5, c.z + sin(a * TAU / 12) * 5.5) - c.y))
	print("площадка: перепад ", snappedf(slope, 0.01))
	# костёр: сохранение
	H.hp = 63.0
	main.survival.add_item("berry", 4)
	var s0: Vector3 = main.camp.spot(0)
	put(ground(s0.x, s0.z))
	await wait(0.4)
	snap("flare")
	var d: Dictionary = main.Save.read()
	print("сохранено: ", not d.is_empty(), " уровень ", d.get("level"), " лагерь ", d.get("camp"), " хп ", d.get("hero", {}).get("hp"), " вещи ", d.get("hero", {}).get("slots"))
	var mt := FileAccess.get_modified_time(main.Save.path)
	await wait(2.2)
	print("второй раз не пишет, пока не отошёл: ", mt == FileAccess.get_modified_time(main.Save.path), " ", not main.camp.armed)
	# смерть с жаровней, друг жив
	main.brazier.give(H)
	main.survival.slots[0] = {"id": "brazier", "n": 1}
	var at: Vector3 = ground(main.camp.fire_at.x + 24.0, main.camp.fire_at.z - 12.0)
	main.locations.load_around(at, 120.0)
	put(at)
	await wait(0.6)
	at = H.global_position
	H.take_hit(500.0, Vector3.ZERO)
	H.down_left = 0.05      # не ждёт помощи — сразу смерть
	await wait(6.8)
	snap("dead")
	print("погиб: смотрит ", main.spectator != null, "; жаровня у места гибели ", snappedf(main.brazier.ground_pos.distance_to(at), 0.1), " м; вещи ", main.survival.slots, "; сохранение цело ", main.Save.exists())
	await wait(1.5)
	print("пока не ожил: ", H.dead)
	var o: Vector3 = main.camp.spot(0)
	B.global_position = ground(o.x, o.z)
	B.velocity = Vector3.ZERO
	await wait(10.0)
	print("друг у костра той же локации: не ожил ", H.dead, " (так и надо)")
	main.locations.heroes.append(B)
	await cross(1, 4, B)
	print("друг перешёл один: уровень ", main.level)
	for i in 90:      # в Царстве льда сценок две (~40 с): пока идут, костёр никого не оживляет
		await wait(1.0)
		if not main.crossing and not B.in_scene:
			break
	print("погибший всё ещё мёртв ", H.dead, ", смотрит ", main.spectator != null, ", жаровня в новом лагере ", main.brazier.ground_pos.distance_to(main.camp.brazier_spot()) < 1.5)
	snap("dead2")
	var f: Vector3 = main.camp.spot(0)
	B.global_position = ground(f.x, f.z)
	B.velocity = Vector3.ZERO
	await wait(1.5)
	print("ожил в новом лагере: ", not H.dead, " ", snappedf(H.global_position.distance_to(main.camp.fire_at), 0.1), " м, сохранён уровень ", main.Save.read().get("level"))
	snap("revived2")
	main.locations.heroes.erase(B)
	# живой второй тянет первого: тот в полёте
	print("готово")

func _film(_s: Array) -> void:
	pass

## Продолжить сохранённое, потом погибнуть одному.
func _cont() -> void:
	var H: CharacterBody3D = main.hero
	print("продолжили: зерно ", main.terrain.world_seed, " уровень ", main.level, " хп ", H.hp, " тепло ", main.survival.warmth, " вещи ", main.survival.slots, " до костра ", snappedf(H.global_position.distance_to(main.camp.fire_at), 0.1), " жаровня в лагере ", main.brazier.ground_pos.distance_to(main.camp.brazier_spot()) < 1.5, " на полу ", H.is_on_floor(), " состояния ", main.locations.state)
	await wait(3.0)
	snap("cont")
	H.cam_yaw = PI
	await wait(0.3)
	snap("cont_back")
	H.cam_yaw = 0.0
	# назад не пройти: стена позади завалена
	print("стена позади завалена ", main.locations.walls[main.level - 1].sealed)

func _alone() -> void:
	var H: CharacterBody3D = main.hero
	print("игроков ", main.people().size())
	main._save()
	print("есть сохранение ", main.Save.exists(), " зерно ", main.terrain.world_seed)
	get_tree().root.set_meta("old_seed", main.terrain.world_seed)
	var root := get_tree().root
	var tree := get_tree()
	H.take_hit(500.0, Vector3.ZERO)
	get_parent().remove_child(self)
	root.add_child(self)
	var t0 := Time.get_ticks_msec()
	while tree.current_scene == null or tree.current_scene == main or not is_instance_valid(tree.current_scene) or tree.current_scene.get("hero") == null:
		await tree.process_frame
		if Time.get_ticks_msec() - t0 > 120000:
			print("НЕ НАЧАЛОСЬ")
			return
	await tree.create_timer(4.0).timeout
	var m: Node3D = tree.current_scene
	print("заново за ", (Time.get_ticks_msec() - t0) / 1000.0, " с: зерно ", m.terrain.world_seed, " уровень ", m.level, " хп ", m.hero.hp, " вещи ", m.survival.slots, " сохранение ", m.Save.exists(), " до начала ", roundi(m.hero.global_position.distance_to(m.terrain.spawn_point())), " управление ", m.hero.controls_enabled)
	RenderingServer.force_draw()
	tree.root.get_viewport().get_texture().get_image().save_png(dir + "/over.png")

## Вход в Царство льда: обычная сценка, потом сценка с йети (scripts/ice_scene.gd).
func _ice() -> void:
	var H: CharacterBody3D = main.hero
	bot().set_physics_process(false)
	await cross(0, 5, H)
	await wait(16.0)
	await cross(1, 4, H)
	print("Царство льда: уровень ", main.level)
	var sc: Node = null
	for i in 300:
		for c in main.get_children():
			if c.get_script() != null and str(c.get_script().resource_path).ends_with("ice_scene.gd"):
				sc = c
		if sc != null:
			break
		await wait(0.1)
	print("вторая сценка пошла: ", sc != null)
	if sc == null:
		return
	snap("full_ice_start")
	while is_instance_valid(sc) and sc.t < 6.5:
		await wait(0.1)
	snap("full_ice_den")
	while is_instance_valid(sc):
		await wait(0.2)
	await wait(1.0)
	print("после: управление ", H.controls_enabled, " видно ", H.visible, " камера ", H.camera.current, " в сценке ", H.in_scene, " переход идёт ", main.crossing)
	snap("full_ice_after")

## Лестницы Царства льда.
func _king() -> void:
	var H: CharacterBody3D = main.hero
	var T: Node3D = main.terrain
	var K: Node3D = main.locations.kingdom
	H.controls_enabled = false
	var plan: Dictionary = main.locations._prep[2].king
	var n := 0
	for t in plan.at:
		n += plan.at[t].ladders.size()
	print("лестниц задумано ", n, ", поставлено рядом ", K.ladders.size())
	var ok := 0
	var tested := 0
	var bad_side := 0
	var lens := []
	for q in K.ladders.duplicate():
		if tested >= 11:
			break
		tested += 1
		lens.append(snappedf(q.top.distance_to(q.bot), 0.1))
		if q.out.z > 0.0:
			bad_side += 1
		main.locations.load_around(q.bot, 60.0)
		put(q.bot + q.out * 2.2 + Vector3(0, 1.0, 0))
		H.auto_yaw = atan2(q.out.x, q.out.z)
		H.cam_yaw = H.auto_yaw
		await wait(0.5)
		H.auto_walk = true
		var shot := tested != 2
		for i in 220:
			await wait(0.1)
			if not shot and H.ladder_k > 0.5:
				shot = true
				H.set_first_person(false)
				H.spring.spring_length = 6.0
				await wait(0.3)
				snap("ladder")
				H.set_first_person(true)
			if H.ladder.is_empty() and H.global_position.y > q.bot.y + 6.0:
				break
		H.auto_walk = false
		await wait(0.6)
		var up: bool = H.global_position.y > q.bot.y + 6.0
		ok += 1 if up else 0
		if not up:
			print("НЕ ВЫБРАЛСЯ ", q, " герой ", H.global_position, " ", H.ladder.is_empty())
		elif tested == 2:
			var c := Camera3D.new()
			main.add_child(c)
			c.global_position = q.top + q.out * 13.0 + Vector3(5, 1, 0)
			c.look_at(q.top.lerp(q.bot, 0.5), Vector3.UP)
			c.current = true
			await wait(0.4)
			snap("ladder_view")
			c.queue_free()
			H.camera.current = true
	print("выбрался ", ok, " из ", tested, "; длины ", lens, "; не с той стороны ", bad_side)

## Группа переходит, а один лежит без сознания.
func _behind() -> void:
	var H: CharacterBody3D = main.hero
	var B: CharacterBody3D = bot().body
	bot().set_physics_process(false)
	H.faint()
	await wait(1.0)
	main.locations.heroes.append(B)
	await cross(0, 5, B)
	print("я лежал, друг перешёл: уровень ", main.level, " без сознания ", H.downed, " мёртв ", H.dead)
	await wait(20.0)
	print("наблюдаю ", main.spectator != null and not main.spectator.own, " камера ", main.spectator != null and main.spectator.cam.current)
	snap("behind1")
	var f: Vector3 = main.camp.spot(0)
	B.global_position = ground(f.x, f.z)
	await wait(1.5)
	print("ожил ", not H.dead, " камера ", H.camera.current, " управление ", H.controls_enabled)
	main.locations.heroes.erase(B)
	B.faint()
	await wait(1.0)
	await cross(1, 4, H)
	print("друг лежал, я перешёл: уровень ", main.level, " без сознания ", B.downed, " мёртв ", B.dead)
	await wait(20.0)
	f = main.camp.spot(0)
	put(ground(f.x, f.z))
	await wait(9.0)
	print("друг ожил ", not B.dead, " до костра ", snappedf(B.global_position.distance_to(main.camp.fire_at), 0.1), " лежит ", B.lie_k)
	# оглушён в момент перехода
	H.stun_cd = 0.0
	H.stun(Vector3.RIGHT)
	await wait(0.4)
	main._calm(H)
	await wait(0.2)
	print("прервано: камера своя ", H.camera.current, " лежит ", H.lie_k, " оглушён ", H.stun_t, " вид ", main.spectator)

## Где срабатывает черта: --case=line. Добежать за белку, вернуться, потом пройти; остальные стены — обычные туннели.
func _line() -> void:
	var H: CharacterBody3D = main.hero
	if bot() != null:
		bot().set_physics_process(false)      # бот стоит в лагере и не мешает
	var T: Node3D = main.terrain
	for w in T.WALLS.size():
		var k: int = T.PASS_COUNT / 2
		var t: Array = T.tunnels[w * T.PASS_COUNT + k]
		main.locations.load_around(t[1], 200.0)
		for a: float in ([11.0, 16.0, 18.0, 11.0] if w == 0 else [11.0]):
			var q: Vector3 = t[1] + t[2] * a
			put(ground(q.x, q.z))
			H.cam_yaw = atan2(-t[2].x, -t[2].z)
			await wait(0.7)
			print("стена ", w, " метр ", a, ": уровень ", main.level)
			if w == 0:
				snap("line_%d" % a)
		var last := [0.0]
		main.locations.entered.connect(func(_l: int) -> void: last[0] = (H.global_position - t[1]).dot(t[2]), CONNECT_ONE_SHOT)
		await cross(w, k, H)
		print("стена ", w, " сработала на метре ", snappedf(last[0], 0.1), " уровень ", main.level)
		await wait(1.3)
		snap("line_scene%d" % w)
		await wait(22.0)
		print("после сценки: метр ", snappedf((H.global_position - t[1]).dot(t[2]), 0.1), " завал ", main.locations.walls[w].sealed, " управление ", H.controls_enabled, " на полу ", H.is_on_floor())

## Сохранение в Царстве льда: --case=icesave (войти, дождаться обеих сценок, сохранить) и потом
## --continue --case=icecheck (загрузка: логово и йети там же, одно, второй сценки нет). Оба с одним --savefile.
func _den_report(tag: String) -> void:
	var K: Node3D = main.locations.kingdom
	var dens := 0
	if K != null:
		for c in K.get_children():
			if c.name.begins_with("YetiDen"):
				dens += 1
	var scenes := 0
	for c in main.get_children():
		if c.get_script() != null and str(c.get_script().resource_path).ends_with("ice_scene.gd"):
			scenes += 1
	var ys: Array = main.chunks.alive("yeti")
	print(tag, ": уровень ", main.level, " лагерь ", main.camp_n, " логово ", main.den_info, " логовищ в мире ", dens, " йети в плане ", main.chunks.FIXED.size(), " (", main.chunks.FIXED, ") живых йети ", ys.size(), " сценок идёт ", scenes)

func _icesave() -> void:
	var H: CharacterBody3D = main.hero
	bot().set_physics_process(false)
	await cross(0, 5, H)
	await wait(16.0)
	await cross(1, 4, H)
	var sc: Node = null
	for i in 300:
		for c in main.get_children():
			if c.get_script() != null and str(c.get_script().resource_path).ends_with("ice_scene.gd"):
				sc = c
		if sc != null:
			break
		await wait(0.1)
	while is_instance_valid(sc):
		await wait(0.2)
	await wait(1.0)
	main._save()
	_den_report("ДО сохранения")
	print("сохранение есть: ", main.Save.exists())

func _icecheck() -> void:
	await wait(4.0)
	_den_report("ПОСЛЕ загрузки")

## Только хвост: игрок погиб, друг один уходит в следующую локацию и подходит к костру (--case=friend).
## Каждую секунду — чем заняты; потом проверяем, что погибший ожил у нового костра.
func _friend() -> void:
	var H: CharacterBody3D = main.hero
	var B: CharacterBody3D = bot().body
	bot().set_physics_process(false)
	main.survival.selected = 0
	main.survival.use()
	await cross(0, 5, H)
	for i in 60:
		await wait(1.0)
		if not main.crossing and not H.in_scene:
			break
	var at: Vector3 = ground(main.camp.fire_at.x + 24.0, main.camp.fire_at.z - 12.0)
	main.locations.load_around(at, 120.0)
	H.controls_enabled = false
	B.global_position = at + Vector3(2, 1, 0)
	put(at)
	await wait(0.5)
	H.take_hit(500.0, Vector3.ZERO)
	H.down_left = 0.05
	await wait(6.8)
	var o: Vector3 = main.camp.spot(0)
	B.global_position = ground(o.x, o.z)
	B.velocity = Vector3.ZERO
	await wait(10.0)
	print("друг у костра той же локации: не ожил ", H.dead, " (так и надо)")
	main.locations.heroes.append(B)
	await cross(1, 4, B)
	print("друг перешёл один: уровень ", main.level, " (", main.terrain.order[main.level], ")")
	var t0 := Time.get_ticks_msec()
	var free_at := -1.0
	for i in 70:
		await wait(1.0)
		if i % 5 == 0 or (free_at < 0.0 and not main.crossing and not B.in_scene):
			print("  +", i + 1, " с: переход ", main.crossing, ", друг в сценке ", B.in_scene, ", я мёртв ", H.dead, ", лежу ", H.downed, ", в сценке ", H.in_scene, ", смотрю ", main.spectator != null, ", все погибли ", main.wiped)
		if not main.crossing and not B.in_scene:
			free_at = (Time.get_ticks_msec() - t0) / 1000.0
			break
	print("сценки кончились через ", free_at, " с; погибший мёртв ", H.dead, ", смотрит ", main.spectator != null)
	var f: Vector3 = main.camp.spot(0)
	B.global_position = ground(f.x, f.z)
	B.velocity = Vector3.ZERO
	await wait(1.5)
	print("ожил в новом лагере: ", not H.dead, " хп ", H.hp, " до костра ", snappedf(H.global_position.distance_to(main.camp.fire_at), 0.1), " м, видно ", H.visible, ", управление ", H.controls_enabled, ", камера ", H.camera.current, ", столкновения ", H.collision_layer, ", сохранён уровень ", main.Save.read().get("level"))
	snap("friend_revived")
	main.locations.heroes.erase(B)
	print("готово")

## Чекпоинт у коровы. Три запуска с одним --savefile: --case=cowprep, потом --continue --case=cow, потом --continue --case=cowcont
func _cowprep() -> void:
	main.level = main.terrain.WALLS.size()
	main.camp_n = (main.level - 1) * main.terrain.PASS_COUNT + 5
	main._save()
	print("сохранение в последней локации: ", main.Save.read().get("level"), " у коровы ", main.Save.read().get("top"))

func _cow() -> void:
	var H: CharacterBody3D = main.hero
	main.add_bot(1.0)
	var B: CharacterBody3D = bot().body
	bot().set_physics_process(false)
	B.collision_layer = H.FRIEND_LAYER      # как настоящий друг по сети: иначе после переноса бота движок уносит героя за ним
	var sm: Vector2 = main.terrain.SUMMIT
	print("локация ", main.level, ", до вершины ", roundi(Vector2(H.global_position.x, H.global_position.z).distance_to(sm)), " м, у коровы ", main.at_top)
	var o: Vector3 = main.camp.spot(0)
	B.global_position = ground(o.x, o.z)
	H.controls_enabled = false
	H.take_hit(500.0, Vector3.ZERO)
	H.down_left = 0.05
	await wait(3.5)
	snap("cow_death")
	await wait(9.0)
	print("друг у костра последней локации: не ожил ", H.dead, " (так и надо)")
	main.locations.load_around(Vector3(sm.x, 0, sm.y + 14.0), 200.0)
	B.global_position = ground(sm.x, sm.y + 30.0)
	B.velocity = Vector3.ZERO
	await wait(3.0)
	print("друг в 30 м от избушки: не ожил ", H.dead, ", у коровы ", main.at_top)
	B.global_position = ground(sm.x - 1.0, sm.y + 9.5)      # к столу, а не к самому костру
	B.velocity = Vector3.ZERO
	await wait(1.5)
	var d: Dictionary = main.Save.read()
	print("ожил у коровы: ", not H.dead, " хп ", H.hp, " до костра ", snappedf(H.global_position.distance_to(main.camp.fire_at), 0.1), " м, управление ", H.controls_enabled, ", сохранено: уровень ", d.get("level"), " у коровы ", d.get("top"))
	# погиб уже после чекпоинта — тоже встаёт здесь
	H.controls_enabled = false
	H.take_hit(500.0, Vector3.ZERO)
	H.down_left = 0.05
	await wait(10.5)
	print("второй раз у коровы ожил: ", not H.dead, ", до костра ", snappedf(H.global_position.distance_to(main.camp.fire_at), 0.1), " м")
	await _cow_shots()
	print("готово")

func _cow_shots() -> void:
	var sm: Vector2 = main.terrain.SUMMIT
	for l in main.find_children("*", "CanvasLayer", true, false):
		l.visible = false
	var fc := Camera3D.new()
	fc.far = 6000.0
	main.add_child(fc)
	for v in [["cow_front", Vector3(-4.0, 3.2, 22.0), Vector3(1.0, 1.2, 7.0)], ["cow_side", Vector3(10.5, 2.6, 15.0), Vector3(1.0, 0.8, 8.5)]]:
		fc.global_position = ground(sm.x + v[1].x, sm.y + v[1].z) + Vector3(0, v[1].y - 0.4, 0)
		fc.look_at(ground(sm.x + v[2].x, sm.y + v[2].z) + Vector3(0, v[2].y - 0.4, 0), Vector3.UP)
		fc.current = true
		await wait(0.8)
		fc.current = true
		snap(v[0])

func _cowcont() -> void:
	var H: CharacterBody3D = main.hero
	await wait(1.0)
	print("продолжили у коровы: ", main.at_top, ", уровень ", main.level, ", до костра ", snappedf(H.global_position.distance_to(main.camp.fire_at), 0.1), " м, до вершины ", snappedf(Vector2(H.global_position.x, H.global_position.z).distance_to(main.terrain.SUMMIT), 0.1), " м, на полу ", H.is_on_floor(), ", хп ", H.hp)
	snap("cow_cont")
