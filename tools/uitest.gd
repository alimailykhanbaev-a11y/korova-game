extends Node
## Проверка интерфейса: -- --uitest=ФАЙЛ.png,режим --seed=5 --hour=12 --weather=clear --nocold
## режим: hud — ячейки с предметом в руке и подсказки E/ПКМ/Q; pause — меню паузы (Esc); settings — настройки из паузы.
## berries — куст с ягодами, прицел на одной (кадр ФАЙЛ), E — сорвана одна (кадр ФАЙЛ2): --uitest=ФАЙЛ.png,berries,ФАЙЛ2.png
## focus — подсветка вязанки веток под прицелом (ФАЙЛ) и без неё, прицел мимо (ФАЙЛ2): --uitest=ФАЙЛ.png,focus,ФАЙЛ2.png
## esc — настоящие нажатия Esc: колесо жестов, пауза, настройки, смена графики на ходу; quit — «Выйти в меню» (дважды).
## gear — фотоаппарат и бумбокс из первого лагеря (20.12.2026): --uitest=ПАПКА,gear — кадры 10…17 в ПАПКУ.
## hold — держит вещь (по сети: хост), бумбокс включён: --uitest=ФАЙЛ.png,hold,boombox[,сек] (селфи: camera_selfie).
## book — записки путника в первом лагере (20.12.2026): --uitest=ПАПКА,book — кадры 18…21 в ПАПКУ.
## watch — гость: смотрит со стороны на друга с вещью в руке: --uitest=ФАЙЛ.png,watch[,сек].
## worn — что висит на теле (20.12.2026): --uitest=ПАПКА,worn,day (кадры 22, 23, 26, 27) или ПАПКА,worn,night (24).
## hold с вещью worn — хост: включённый бумбокс в инвентаре, выбрана сосулька, тянется руками (для кадра 25 гостем).
## keys — клавиши в настройках (20.12.2026): --uitest=ПАПКА,keys --cfg=keystest — кадры 28…31, «взять» → G, «использовать» → СКМ;
##   потом --uitest=ПАПКА,keys2 --cfg=keystest — после перезапуска клавиши те же, «Сбросить всё». Настоящий settings.cfg не трогается.
## netpause — пауза по сети двумя окнами (20.12.2026): хост --uitest=ПАПКА,netpause,host,СИНХР, гость ...,netpause,guest,СИНХР
##   (СИНХР — пустая папка для файлов-отметок между окнами); кадры 32…34 в ПАПКУ. netquit,host / netquit,guest — хост выходит через паузу.
## solopause — пауза одному: --uitest=ФАЙЛ.png,solopause (без --nocold) — время, олени, жаровня, голод и холод стоят.
## Печатает, что видно (подсказки, размеры ячеек), снимает кадр и закрывает игру.
const Cfg := preload("res://scripts/settings.gd")
const Keys := preload("res://scripts/keys.gd")
var main: Node3D
var arg := ""

func wait(s: float) -> void:
	await get_tree().create_timer(s, true).timeout

func snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	main.get_viewport().get_texture().get_image().save_png(path)
	print("UITEST снимок ", path)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var q := arg.split(",")
	var path := q[0]
	var mode := q[1] if q.size() > 1 else "hud"
	while main.hero == null or main.hero.in_scene or get_tree().root.has_node("LoadScreen"):
		await wait(0.5)
	await wait(2.0)
	var H: CharacterBody3D = main.hero
	var S: Node = main.survival
	H.controls_enabled = true
	S.food = 60.0
	S.slots = [{"id": "berry", "n": 3}, {"id": "fuel", "n": 2}, {"id": "compass", "n": 1}, null]
	S.selected = 0
	if mode == "berries":
		await _berries(path, q[2] if q.size() > 2 else path.get_basename() + "_2.png")
		get_tree().quit()
		return
	if mode == "gear":
		await _gear(path)
		get_tree().quit()
		return
	if mode == "book":
		await _book(path)
		get_tree().quit()
		return
	if mode == "hold":
		await _hold(path, q[2] if q.size() > 2 else "boombox", float(q[3]) if q.size() > 3 else 40.0)
		get_tree().quit()
		return
	if mode == "worn":
		await _worn(path, q[2] if q.size() > 2 else "day")
		get_tree().quit()
		return
	if mode == "keys2":
		await _keys_after()
		get_tree().quit()
		return
	if mode == "netpause":
		await _netpause(path, q[2], q[3])
		if is_inside_tree():
			get_tree().quit()
		return
	if mode == "netquit":
		await _netquit(q[2])
		return
	if mode == "solopause":
		await _solopause(path)
		get_tree().quit()
		return
	if mode == "watch":
		await _watch(path, float(q[2]) if q.size() > 2 else 30.0)
		get_tree().quit()
		return
	# к ближайшей охапке веток и смотрим на неё — появится «E — взять ветки»
	var best := -1
	var bd := INF
	for i in main.fuel.items.size():
		var it: Array = main.fuel.items[i]
		if not it[3]:
			var d: float = it[1].distance_to(H.global_position)
			if d < bd:
				bd = d
				best = i
	H.set_first_person(true)
	if best >= 0:
		var at: Vector3 = main.fuel.items[best][1]
		var p := at + Vector3(1.3, 0, 0.6)
		p.y = main.terrain.height_at(p.x, p.z) + 0.4
		H.global_position = p
		H.velocity = Vector3.ZERO
		await wait(0.6)
		var d: Vector3 = at - H.camera.global_position
		H.cam_yaw = atan2(-d.x, -d.z)
		H.cam_pitch = atan2(d.y, Vector2(d.x, d.z).length())
	await wait(1.2)
	if mode == "keys":
		await _keys_check(path)
		get_tree().quit()
		return
	if mode == "focus":
		S.selected = 3          # руки пустые: рука не загораживает вещь
		await wait(0.5)
		print("UITEST под прицелом ", S.take_target().slice(0, 2), " подсвечено ", S.focus_q.slice(0, 2), " мешей ", S._focus_geo.size())
		await snap(path)
		H.cam_yaw += 0.5
		await wait(0.8)
		print("UITEST прицел мимо: под прицелом ", S.take_target().slice(0, 2), " подсвечено ", S.focus_q.slice(0, 2), " мешей ", S._focus_geo.size())
		await snap(q[2] if q.size() > 2 else path.get_basename() + "_2.png")
		get_tree().quit()
		return
	print("UITEST подсказки ", S.hints(), " в руке ", S.held_id(), " окно ", get_viewport().get_visible_rect().size)
	if main.hotbar.size() > 0:
		print("UITEST ячейка ", main.hotbar[0].get_global_rect(), " ряд ", main.hotbar[0].get_parent().get_global_rect())
	if mode == "pause" or mode == "settings":
		main.pause.open()
		await wait(0.8)
		if mode == "settings":
			main.pause.show_settings()
			await wait(0.8)
		print("UITEST пауза: открыта ", main.pause.is_open, " дерево на паузе ", get_tree().paused, " мышь ", Input.mouse_mode)
	if mode == "esc":
		await _esc_check()
	await snap(path)
	if mode == "quit":
		main.pause.open()
		main.pause._quit()
		print("UITEST выход: кнопка ", main.pause.quit_b.text)
		main.pause._quit()
		return
	if mode != "hud":
		main.pause.close()
		await wait(0.3)
		print("UITEST после закрытия: пауза ", main.pause.is_open, " дерево ", get_tree().paused, " управление ", H.controls_enabled)
	get_tree().quit()

func _key(code: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = true
	Input.parse_input_event(e)
	await wait(0.15)
	var u := e.duplicate()
	u.pressed = false
	Input.parse_input_event(u)
	await wait(0.25)

func _esc_check() -> void:
	var P: Node = main.pause
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await wait(0.2)
	# колесо жестов открыто — Esc закрывает только его
	main.emote_wheel._open()
	await _key(KEY_ESCAPE)
	print("UITEST Esc при колесе: колесо ", main.emote_wheel.open, " пауза ", P.is_open)
	await _key(KEY_ESCAPE)
	print("UITEST Esc: пауза ", P.is_open, " страница ", P.page, " дерево ", get_tree().paused, " герой слушается ", main.hero.controls_enabled)
	P.show_settings()
	await wait(0.3)
	var t0 := Time.get_ticks_msec()
	for q in [0, 2, 1]:
		Cfg.quality = q
		Cfg.apply_quality(get_window())
		await wait(0.3)
		print("UITEST графика ", q, ": масштаб ", snappedf(get_window().scaling_3d_scale, 0.01), " снег ", main.atmo.snow.amount, " ssao ", main.atmo.env.ssao_enabled, " lod ", get_window().mesh_lod_threshold)
	Cfg.load_file()
	print("UITEST шины ", AudioServer.get_bus_index("Sfx"), " ", AudioServer.get_bus_index("Voice"), " ветер на ", main.atmo.get_parent().find_children("*", "AudioStreamPlayer", true, false).map(func(p: Node) -> String: return p.bus).slice(0, 6), " за ", Time.get_ticks_msec() - t0)
	await _key(KEY_ESCAPE)
	print("UITEST Esc в настройках: пауза ", P.is_open, " страница ", P.page)
	await _key(KEY_ESCAPE)
	print("UITEST Esc ещё раз: пауза ", P.is_open, " дерево ", get_tree().paused, " мышь ", Input.mouse_mode, " герой слушается ", main.hero.controls_enabled)
	Cfg.show_fps = true
	P.open()
	await wait(0.5)

## Куст с ягодами: подходим, целимся в одну ягоду, снимок, E, снимок.
func _berries(path: String, path2: String) -> void:
	var H: CharacterBody3D = main.hero
	var S: Node = main.survival
	var B: Node3D = main.berries
	S.slots = [{"id": "berry", "n": 2}, {"id": "fuel", "n": 2}, {"id": "compass", "n": 1}, null]
	S.selected = 3          # руки пустые: рука с ягодами не загораживает куст
	var id := -1
	var bd := INF
	for i in B.bushes.size():
		var d: float = (B.bushes[i][0] as Vector3).distance_to(H.global_position)
		if not B.bushes[i][2] and d < bd:
			bd = d
			id = i
	if id < 0:
		print("UITEST кустов с ягодами нет")
		return
	var b: Array = B.bushes[id]
	# встаём с той стороны, куда смотрит больше ягод, целимся в ближайшую к нам
	var mean := Vector3.ZERO
	for k: int in b[5]:
		mean += (B.picks[k][0] - b[0]) * Vector3(1, 0, 1)
	var out := mean.normalized() if mean.length() > 0.05 else Vector3.BACK
	var p: Vector3 = b[0] + out * (b[4] + 1.25)
	var pid: int = b[5][0]
	for k: int in b[5]:
		if (B.picks[k][0] as Vector3).distance_to(p) < (B.picks[pid][0] as Vector3).distance_to(p):
			pid = k
	var at: Vector3 = B.picks[pid][0]
	p.y = main.terrain.height_at(p.x, p.z) + 0.4
	print("UITEST куст ", id, " в ", snappedf(bd, 1.0), " м, размер ", snappedf(b[4], 0.01), ", ягод ", b[5].size())
	H.set_first_person(true)
	H.global_position = p
	H.velocity = Vector3.ZERO
	await wait(0.8)
	for n in 3:
		var d: Vector3 = at - H.camera.global_position
		H.cam_yaw = atan2(-d.x, -d.z)
		H.cam_pitch = atan2(d.y, Vector2(d.x, d.z).length())
		await wait(0.4)
	await wait(0.8)
	print("UITEST цель ", S.take_target().slice(0, 2), " (ягода ", pid, ") подсвечено ", S.focus_q.slice(0, 2), " подсказки ", S.hints())
	await snap(path)
	var before: int = S.count("berry")
	S.take()
	await wait(1.0)
	var left := 0
	for k: int in b[5]:
		left += 0 if B.picks[k][2] else 1
	print("UITEST после E: ягод в инвентаре ", before, " → ", S.count("berry"), ", на кусте осталось ", left, ", подсвечено ", S.focus_q.slice(0, 2))
	await snap(path2)

# ---------- фотоаппарат и бумбокс (20.12.2026) ----------
func _gear_item(id: String) -> int:
	var L: Node3D = main.loot
	var best := -1
	var bd := INF
	for i in L.items.size():
		var it: Array = L.items[i]
		if not it[3] and it[0] == id:
			var d: float = (it[1] as Vector3).distance_to(main.hero.global_position)
			if d < bd:
				bd = d
				best = i
	return best

## Встать в d метрах от точки at (со стороны from) и посмотреть на неё.
func _look_from(at: Vector3, from: Vector3, d: float) -> void:
	var H: CharacterBody3D = main.hero
	var dir := (from - at) * Vector3(1, 0, 1)
	dir = dir.normalized() if dir.length() > 0.1 else Vector3.BACK
	var p := at + dir * d
	p.y = main.terrain.height_at(p.x, p.z) + 0.4
	H.global_position = p
	H.velocity = Vector3.ZERO
	await wait(0.5)
	for n in 3:
		var v: Vector3 = at - H.camera.global_position
		H.cam_yaw = atan2(-v.x, -v.z)
		H.cam_pitch = atan2(v.y, Vector2(v.x, v.z).length())
		await wait(0.3)

## Камера «друга»: смотрит на героя спереди-сбоку.
func _side_cam(off: Vector3, look_y := 0.75) -> Camera3D:
	var H: CharacterBody3D = main.hero
	var c := Camera3D.new()
	c.fov = 50.0
	main.add_child(c)
	var yb := Basis(Vector3.UP, H.model.rotation.y)
	var tgt := H.global_position + Vector3(0, look_y, 0)
	c.global_position = tgt + yb * off
	c.look_at(tgt, Vector3.UP)
	c.current = true
	return c

## Весь интерфейс спрятать/показать (кадры «с камеры друга»).
func _hud(on: bool) -> void:
	for n: Node in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if n != self:
			(n as CanvasLayer).visible = on

## Отойти на чистое место (подальше от кукол у крыльца).
func _clear_spot() -> void:
	var H: CharacterBody3D = main.hero
	var p: Vector3 = main.spawn_pos + Vector3(9.0, 0, 7.0)
	var ss := H.get_world_3d().direct_space_state
	var sh := SphereShape3D.new()
	sh.radius = 3.0
	var qp := PhysicsShapeQueryParameters3D.new()
	qp.shape = sh
	qp.exclude = [H.get_rid()]
	for k in 24:
		var c: Vector3 = main.spawn_pos + Vector3.FORWARD.rotated(Vector3.UP, k * 0.9) * (12.0 + k * 1.5)
		c.y = main.terrain.height_at(c.x, c.z)
		qp.transform = Transform3D(Basis(), c + Vector3(0, 3.6, 0))
		if ss.intersect_shape(qp, 4).is_empty() and main.terrain.normal_at(c.x, c.z).y > 0.9:
			p = c
			break
	p.y = main.terrain.height_at(p.x, p.z) + 0.4
	H.global_position = p
	H.velocity = Vector3.ZERO
	await wait(0.8)

func _gear(dir: String) -> void:
	var H: CharacterBody3D = main.hero
	var S: Node = main.survival
	var P: Node = main.photo
	S.slots = [{"id": "berry", "n": 3}, {"id": "fuel", "n": 2}, null, null]
	S.selected = 3
	H.set_first_person(true)
	var ci := _gear_item("camera")
	var bi := _gear_item("boombox")
	print("UITEST лагерь: фотоаппарат ", ci, " бумбокс ", bi)
	if ci < 0 or bi < 0:
		return
	var cat: Vector3 = main.loot.items[ci][1]
	var bat: Vector3 = main.loot.items[bi][1]
	# 10: фотоаппарат в лагере под прицелом
	await _look_from(cat + Vector3(0, 0.08, 0), main.spawn_pos, 1.5)
	await wait(0.8)
	print("UITEST под прицелом ", S.take_target().slice(0, 2), " подсказки ", S.hints())
	await snap(dir.path_join("10_camera_in_camp.png"))
	# 16: бумбокс на земле крупно (камера друга)
	var keep: Vector3 = H.global_position
	H.global_position = bat + Vector3(0, 0.4, 6.0)
	_hud(false)
	var gc := Camera3D.new()
	gc.fov = 45.0
	main.add_child(gc)
	var yb := Basis(Vector3.UP, (main.loot.items[bi][2] as Node3D).global_rotation.y)
	gc.global_position = bat + yb * Vector3(0.55, 0.55, 1.35)
	gc.look_at(bat + Vector3(0, 0.2, 0), Vector3.UP)
	gc.current = true
	await wait(0.8)
	print("UITEST бумбокс на земле играет: ", (main.loot.items[bi][2] as Node3D).get_node("Music").playing, " песня ", preload("res://scripts/boombox.gd").song().resource_path)
	await snap(dir.path_join("16_boombox_ground.png"))
	gc.queue_free()
	_hud(true)
	H.global_position = keep
	H.camera.current = true
	# 11: взял фотоаппарат — видоискатель
	await _look_from(cat + Vector3(0, 0.08, 0), main.spawn_pos, 1.5)
	S.take()
	await wait(0.4)
	for i in 4:
		if S.slots[i] != null and S.slots[i].id == "camera":
			S.selected = i
	H.cam_yaw += PI * 0.85
	H.cam_pitch = -0.05
	await wait(1.2)
	print("UITEST в руке ", S.held_id(), " подсказки ", S.hints(), " видоискатель ", P._finder.visible)
	await snap(dir.path_join("11_camera_view.png"))
	P.take()
	await wait(1.2)
	print("UITEST фото ", P.last_path)
	# 12: селфи с превью
	H.set_selfie(true)
	H.cam_yaw += 0.6
	await wait(1.2)
	print("UITEST селфи: превью ", P._pv_box.visible, " подсказки ", S.hints())
	await snap(dir.path_join("12_selfie_view.png"))
	# 13: сам снимок (13b — полароид на месте превью селфи)
	P.take()
	await wait(0.7)
	await snap(dir.path_join("13b_selfie_card.png"))
	await wait(0.8)
	var shot: String = P.last_path
	print("UITEST селфи-фото ", shot, " есть ", FileAccess.file_exists(shot))
	if FileAccess.file_exists(shot):
		DirAccess.copy_absolute(shot, dir.path_join("13_photo_result.png"))
	# 14: селфи-поза со стороны
	await _clear_spot()
	H.set_first_person(false)
	await wait(0.8)
	_hud(false)
	var sc := _side_cam(Vector3(-0.6, 0.3, -2.1), 0.85)
	await wait(1.0)
	await snap(dir.path_join("14_selfie_3rd_person.png"))
	# 14c: селфи строго сбоку — видно, вытянута ли рука и далеко ли фотоаппарат от лица
	var cn: Node3D = H.held_loot.get("camera")
	if cn != null:
		print("UITEST селфи: от фотоаппарата до лица ", snappedf(cn.global_position.distance_to(H.selfie_face()), 0.01), " м, до макушки ", snappedf(cn.global_position.distance_to(H.head.global_position), 0.01), " м")
	var sc2 := _side_cam(Vector3(2.3, 0.2, -0.3), 0.85)
	await wait(0.4)
	await snap(dir.path_join("14c_selfie_side.png"))
	sc2.queue_free()
	sc.current = true
	await wait(0.2)
	P.take()                   # и как выглядит вспышка у друга (снимок с той же камеры)
	await wait(1.4)
	print("UITEST селфи-фото со стороны ", P.last_path)
	sc.queue_free()
	_hud(true)
	H.set_first_person(true)
	H.camera.current = true
	H.set_selfie(false)
	# 15: бумбокс в руке
	await _look_from(bat + Vector3(0, 0.2, 0), main.spawn_pos, 1.4)
	S.selected = 3
	await wait(0.3)
	S.take()
	await wait(0.4)
	for i in 4:
		if S.slots[i] != null and S.slots[i].id == "boombox":
			S.selected = i
	print("UITEST бумбокс в руке: ", S.held_id(), " играет ", S.boombox_on(), " подсказки ", S.hints())
	H.cam_yaw += PI * 0.7
	H.cam_pitch = -0.25
	await wait(1.5)
	await snap(dir.path_join("15_boombox_hand.png"))
	# 17: бумбокс в руке героя со стороны
	await _clear_spot()
	H.set_first_person(false)
	await wait(0.8)
	_hud(false)
	var bc := _side_cam(Vector3(2.0, 0.3, -1.3), 0.55)
	await wait(1.0)
	var hn: Node3D = H.held_loot.get("boombox")
	print("UITEST бумбокс у героя: виден ", hn != null and hn.visible, " музыка ", hn != null and (hn.get_node("Music") as AudioStreamPlayer3D).playing)
	await snap(dir.path_join("17_boombox_side.png"))
	bc.queue_free()
	_hud(true)

## Хост: держит вещь (бумбокс включён), стоит на месте.
func _hold(path: String, id: String, secs: float) -> void:
	var H: CharacterBody3D = main.hero
	var S: Node = main.survival
	var real := "camera" if id == "camera_selfie" else id
	S.slots = [{"id": real, "n": 1, "t": 1.0}, null, null, null]
	if id == "worn":
		S.slots = [{"id": "icicle_lit", "n": 1, "t": 9000.0}, {"id": "boombox", "n": 1, "t": 1.0}, null, null]
		H.auto_climb = 1.1         # «ЛКМ» сам: тянется руками — сосулька на груди, бумбокс на спине
		real = "icicle_lit"
	S.selected = 0
	H.set_selfie(id == "camera_selfie")
	print("UITEST держу ", S.held_id(), " бумбокс играет ", S.boombox_on())
	var t := 0.0
	while t < secs:
		await wait(1.0)
		t += 1.0
		if real == "camera" and int(t) % 5 == 0:
			main.photo.take()          # друг видит вспышку
		if int(t) % 10 == 0:
			print("UITEST хост: в руке ", H.hold_item, " музыка ", H.held_loot.has("boombox") and (H.held_loot["boombox"].get_node("Music") as AudioStreamPlayer3D).playing)
	await snap(path)

## Гость: ждёт друга, встаёт рядом и смотрит на него со стороны.
func _watch(path: String, secs: float) -> void:
	var H: CharacterBody3D = main.hero
	var NG: Node = main.netgame
	var t := 0.0
	var f: CharacterBody3D = null
	while t < secs:
		await wait(1.0)
		t += 1.0
		for id: int in NG.puppets:
			var p: CharacterBody3D = NG.puppets[id]
			if p.net_seen and p.hold_item != "":
				f = p
		if f != null and t > 6.0:
			break
	if f == null:
		print("UITEST друг с вещью не найден")
		await snap(path)
		return
	var yb := Basis(Vector3.UP, f.model.rotation.y)
	var p := f.global_position + yb * (Vector3(-2.2, 0, 2.6) if f.get("_back_bb") != null else Vector3(2.0, 0, -2.2))   # бумбокс на спине — смотрим сзади-сбоку
	p.y = main.terrain.height_at(p.x, p.z) + 0.4
	H.global_position = p
	H.velocity = Vector3.ZERO
	await wait(0.6)
	for n in 3:
		var v: Vector3 = f.global_position + Vector3(0, 0.6, 0) - H.camera.global_position
		H.cam_yaw = atan2(-v.x, -v.z)
		H.cam_pitch = atan2(v.y, Vector2(v.x, v.z).length())
		await wait(0.4)
	await wait(1.5)
	var hn: Node3D = f.held_loot.get(f.hold_item)
	var mus := false
	if hn != null and hn.get_node_or_null("Music") != null:
		mus = (hn.get_node("Music") as AudioStreamPlayer3D).playing
	var bb: Node3D = f.get("_back_bb")
	var ic: Node3D = f.get("_body_ice")
	print("UITEST гость видит на друге: бумбокс на спине ", bb != null and bb.visible, " музыка ",
		bb != null and (bb.get_node("Music") as AudioStreamPlayer3D).playing, " сосулька на груди ", ic != null and ic.visible, " хват ", f.grip)
	print("UITEST гость видит у друга: ", f.hold_item, " виден ", hn != null and hn.visible, " музыка ", mus, " селфи ", f.selfie, " бумбокс вкл ", f.boombox_on)
	var v2: Vector3 = f.global_position + Vector3(0, 0.6, 0) - H.camera.global_position
	H.cam_yaw = atan2(-v2.x, -v2.z)
	H.cam_pitch = atan2(v2.y, Vector2(v2.x, v2.z).length())
	await get_tree().process_frame
	await snap(path)

## Нажать клавишу или кнопку мыши «по-настоящему» (через весь путь ввода).
func _press(key: Key = KEY_NONE, mb: MouseButton = MOUSE_BUTTON_NONE) -> void:
	for down in [true, false]:
		if key != KEY_NONE:
			var e := InputEventKey.new()
			e.keycode = key
			e.physical_keycode = key
			e.pressed = down
			Input.parse_input_event(e)
		else:
			var m := InputEventMouseButton.new()
			m.button_index = mb
			m.pressed = down
			Input.parse_input_event(m)
		await wait(0.12)

func _book(dir: String) -> void:
	var H: CharacterBody3D = main.hero
	var S: Node = main.survival
	var B: CanvasLayer = main.book
	S.slots = [{"id": "berry", "n": 3}, {"id": "fuel", "n": 2}, null, null]
	S.selected = 3
	H.set_first_person(true)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var bi := _gear_item("notebook")
	print("UITEST лагерь: записки ", bi)
	if bi < 0:
		return
	for i in B.PAGES.size():
		print("UITEST страница ", i + 1, " «", B.PAGES[i].title, "» строк ", B.page_lines(i), " из ", B.MAX_LINES, " — ВЫЛЕЗАЕТ" if B.page_lines(i) > B.MAX_LINES else "")
	var at: Vector3 = main.loot.items[bi][1]
	# 18: записки в лагере под прицелом
	var away: Vector3 = at * 2.0 - main.camp.brazier_spot()      # со стороны от жаровни: видно и её, и соседей
	await _look_from(at + Vector3(0, 0.04, 0), away, 1.9)
	await wait(0.8)
	print("UITEST под прицелом ", S.take_target().slice(0, 2), " подсказки ", S.hints())
	await snap(dir.path_join("18_book_in_camp.png"))
	S.take()
	await wait(0.4)
	for i in 4:
		if S.slots[i] != null and S.slots[i].id == "notebook":
			S.selected = i
	await wait(0.6)
	print("UITEST в руке ", S.held_id(), " подсказки ", S.hints())
	await snap(dir.path_join("18b_book_in_hand.png"))
	# 19: ПКМ — раскрыть (настоящее нажатие)
	await _press(KEY_NONE, MOUSE_BUTTON_RIGHT)
	await wait(0.5)
	print("UITEST книжка открыта ", B.is_open, " герой слушается ", H.controls_enabled)
	await snap(dir.path_join("19_book_page1.png"))
	# 20: D — следующий разворот
	await _press(KEY_D)
	await wait(0.5)
	print("UITEST разворот ", B.spread)
	await snap(dir.path_join("20_book_page2.png"))
	# 21: дальние места ещё не проявились (дошли только до Подножия)
	B.reach = 0
	await _press(KEY_D)
	await _press(KEY_RIGHT)
	await wait(0.5)
	print("UITEST разворот ", B.spread, " дошли до ", B.reach)
	await snap(dir.path_join("21_book_later.png"))
	# 21b: дошли до Крутых скал — проявились
	B.reach = 3
	B._redraw()
	await wait(0.3)
	await snap(dir.path_join("21b_book_later_open.png"))
	await _press(KEY_D)
	await wait(0.5)
	await snap(dir.path_join("21c_book_last.png"))
	# Esc закрывает книжку, а паузу не открывает
	await _press(KEY_ESCAPE)
	await wait(0.3)
	print("UITEST после Esc: книжка ", B.is_open, " пауза ", main.pause.is_open, " герой слушается ", H.controls_enabled)
	# ПКМ ещё раз — открыть, ПКМ — закрыть
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await _press(KEY_NONE, MOUSE_BUTTON_RIGHT)
	await wait(0.3)
	var o1: bool = B.is_open
	await _press(KEY_NONE, MOUSE_BUTTON_RIGHT)
	await wait(0.3)
	print("UITEST ПКМ открыл ", o1, " ПКМ закрыл ", not B.is_open)

## Что висит на теле (20.12.2026): бумбокс на спине, сосулька на груди, подсветка без тени.
func _worn(dir: String, part: String) -> void:
	var H: CharacterBody3D = main.hero
	var S: Node = main.survival
	await _clear_spot()
	_hud(false)
	if part == "night":
		S.slots = [{"id": "icicle_lit", "n": 1, "t": 9000.0}, {"id": "berry", "n": 3}, null, null]
		S.selected = 0
		H.set_first_person(false)
		H.auto_climb = 1.0
		await wait(2.5)
		var c := _side_cam(Vector3(-1.5, 0.35, -2.0), 0.6)
		for i in 12:
			await wait(0.1)
			if H._body_ice != null and H._body_ice.visible:
				break
		print("UITEST ночь: в руке ", S.held_id(), " хват ", H.grip, " держит ", H.holding, " сосулька на груди ", H._body_ice != null and H._body_ice.visible)
		await snap(dir.path_join("24_icicle_on_body.png"))
		c.queue_free()
		return
	# 22: включённый бумбокс в инвентаре, в руке ягоды — бумбокс на спине играет
	S.slots = [{"id": "boombox", "n": 1, "t": 1.0}, {"id": "berry", "n": 3}, null, null]
	S.selected = 1
	H.set_first_person(false)
	await wait(3.0)
	var bb: Node3D = H._back_bb
	var mus := func() -> bool: return bb != null and (bb.get_node("Music") as AudioStreamPlayer3D).playing
	print("UITEST в руке ", S.held_id(), " бумбокс на спине ", bb != null and bb.visible, " музыка ", mus.call())
	var c := _side_cam(Vector3(1.5, 0.45, 2.0), 0.6)
	await wait(0.3)
	await snap(dir.path_join("22_boombox_back_3rd.png"))
	var c2 := _side_cam(Vector3(2.2, 0.25, 0.4), 0.6)
	await wait(0.2)
	await snap(dir.path_join("22b_boombox_back_side.png"))
	c.queue_free()
	c2.queue_free()
	H.camera.current = true
	# 23: от первого лица тянется руками (выбран сам бумбокс — рука занята хватом)
	S.selected = 0
	H.set_first_person(true)
	H.cam_pitch = -0.25
	H.auto_climb = 0.9
	_hud(true)
	var seen := false
	for i in 40:
		await wait(0.1)
		if H.grip != H.G_NONE:
			seen = true
			break
	await wait(0.15)
	print("UITEST от первого лица: хват ", H.grip, " (был ", seen, ") держит ", H.holding, " бумбокс на спине ", bb.visible, " музыка ", mus.call())
	await snap(dir.path_join("23_boombox_back_fp.png"))
	H.cam_pitch = -1.1
	await wait(0.3)
	await snap(dir.path_join("23b_boombox_back_fp_down.png"))
	H.auto_climb = 0.0
	# 26: подсветка без тени — вязанка веток и ягода
	S.slots = [{"id": "berry", "n": 1}, null, null, null]
	S.selected = 3
	var best := -1
	var bd := INF
	for i in main.fuel.items.size():
		var it: Array = main.fuel.items[i]
		if not it[3] and it[1].distance_to(H.global_position) < bd:
			bd = it[1].distance_to(H.global_position)
			best = i
	if best >= 0:
		var at: Vector3 = main.fuel.items[best][1]
		await _look_from(at, at + Vector3(1.3, 0, 0.6), 1.4)
		await wait(0.8)
		print("UITEST ветки: подсвечено ", S.focus_q.slice(0, 2), " мешей ", S._focus_geo.size())
		await snap(dir.path_join("26_focus_no_shadow.png"))
	# 27: рюкзак
	var pi := -1
	bd = INF
	for i in main.loot.packs.size():
		var d: float = (main.loot.packs[i][0] as Vector3).distance_to(H.global_position)
		if not main.loot.packs[i][3] and d < bd:
			bd = d
			pi = i
	if pi >= 0:
		var at: Vector3 = main.loot.packs[pi][0]
		await _look_from(at + Vector3(0, 0.25, 0), at + Vector3(1, 0, 1), 1.5)
		await wait(4.0)
		await _look_from(at + Vector3(0, 0.25, 0), at + Vector3(1, 0, 1), 1.5)
		await wait(0.8)
		print("UITEST рюкзак ", pi, " в ", bd, " м: подсвечено ", S.focus_q.slice(0, 2), " мешей ", S._focus_geo.size())
		await snap(dir.path_join("27_focus_no_shadow_backpack.png"))
	# 27b, 27c: бумбокс и фотоаппарат в первом лагере
	for q in [["boombox", "27b_focus_boombox.png"], ["camera", "27c_focus_camera.png"]]:
		var gi := _gear_item(q[0])
		if gi >= 0:
			var at: Vector3 = main.loot.items[gi][1]
			await _look_from(at + Vector3(0, 0.1, 0), main.camp.brazier_spot(), 1.3)
			await wait(0.8)
			print("UITEST ", q[0], ": подсвечено ", S.focus_q.slice(0, 2), " мешей ", S._focus_geo.size())
			await snap(dir.path_join(q[1]))

## Клавиши в настройках: список, ожидание, конфликт, новая клавиша в деле и в подсказке.
func _keys_check(dir: String) -> void:
	var H: CharacterBody3D = main.hero
	var S: Node = main.survival
	var P: Node = main.pause
	var real := FileAccess.get_modified_time("user://settings.cfg")
	print("UITEST файл настроек ", Cfg.path(), " можно писать ", Cfg.can_save())
	Keys.reset_all()
	await wait(0.2)
	P.open()
	await wait(0.4)
	P.show_settings()
	await wait(0.4)
	P.show_controls()
	await wait(0.6)
	await snap(dir.path_join("28_controls_list.png"))
	var C: Control = P.controls
	# «взять»: щелчок по кнопке клавиши — ждёт нажатия
	C.keys["take"].pressed.emit()
	await wait(0.4)
	await snap(dir.path_join("29_controls_wait.png"))
	await _press(KEY_G)
	print("UITEST взять → ", Keys.name("take"), " (ждёт: '", C.waiting, "')")
	# конфликт: «использовать» на Q (Q у «бросить») — меняются местами
	C._ask("use")
	await wait(0.2)
	await _press(KEY_Q)
	print("UITEST конфликт: использовать ", Keys.name("use"), ", бросить ", Keys.name("throw"), " — ", C.note.text)
	await wait(0.3)
	await snap(dir.path_join("30_controls_conflict.png"))
	C.assign("throw", KEY_Q)            # вернуть Q броску (ПКМ уходит к «использовать»)
	C._ask("use")
	await wait(0.2)
	await _press(KEY_NONE, MOUSE_BUTTON_MIDDLE)
	print("UITEST использовать → ", Keys.name("use"), ", бросить ", Keys.name("throw"))
	# Esc в ожидании — отмена, клавиша прежняя, пауза открыта
	C._ask("jump")
	await wait(0.2)
	await _press(KEY_ESCAPE)
	print("UITEST Esc в ожидании: прыжок ", Keys.name("jump"), ", ждёт '", C.waiting, "', страница ", P.page)
	await _press(KEY_ESCAPE)
	print("UITEST Esc из управления: страница ", P.page)
	P.close()
	await wait(0.5)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	# подсказка с новыми клавишами: ветки под прицелом и ягоды в руке
	S.selected = 0
	await wait(1.2)
	print("UITEST подсказки ", S.hints(), " на экране ", main.prompt.prompts)
	await snap(dir.path_join("31_hint_rebound.png"))
	# в деле: E больше не берёт, G — берёт ветки
	S.selected = 3
	await wait(0.5)
	var fuel0: int = S.count("fuel")
	await _press(KEY_E)
	await wait(0.3)
	print("UITEST E: веток ", S.count("fuel"), " (было ", fuel0, ")")
	await _press(KEY_G)
	await wait(0.5)
	print("UITEST G: веток ", S.count("fuel"), " (было ", fuel0, ")")
	# СКМ — съесть ягоду; ПКМ больше не ест
	S.selected = 0
	S.food = 40.0
	await wait(0.4)
	var b0: int = S.count("berry")
	await _press(KEY_NONE, MOUSE_BUTTON_RIGHT)
	await wait(0.6)
	print("UITEST ПКМ: ягод ", S.count("berry"), " (было ", b0, ")")
	await _press(KEY_NONE, MOUSE_BUTTON_MIDDLE)
	await wait(0.8)
	print("UITEST СКМ: ягод ", S.count("berry"), " (было ", b0, "), еда ", snappedf(S.food, 0.1))
	# записки путника: СКМ открывает, D листает, СКМ закрывает
	S.slots[3] = {"id": "notebook", "n": 1}
	S.selected = 3
	await wait(0.8)
	await _press(KEY_NONE, MOUSE_BUTTON_MIDDLE)
	await wait(0.5)
	var o1: bool = main.book.is_open
	await _press(KEY_D)
	await wait(0.4)
	var sp: int = main.book.spread
	print("UITEST книжка: подсказка «", main.book.help.text, "»")
	await _press(KEY_NONE, MOUSE_BUTTON_MIDDLE)
	await wait(0.4)
	print("UITEST книжка: СКМ открыл ", o1, ", D разворот ", sp, ", СКМ закрыл ", not main.book.is_open)
	S.slots[3] = null
	# колесо в бою не назначено — по-прежнему приближает камеру; Q по-прежнему бросок
	print("UITEST пробел держится? ", Keys.held("jump"), "; действие k_take событий: ", InputMap.action_get_events("k_take").size())
	print("UITEST настоящий settings.cfg не тронут: ", FileAccess.get_modified_time("user://settings.cfg") == real)

## После перезапуска: клавиши остались; «Сбросить всё».
func _keys_after() -> void:
	var real := FileAccess.get_modified_time("user://settings.cfg")
	print("UITEST после перезапуска: взять ", Keys.name("take"), ", использовать ", Keys.name("use"), ", бросить ", Keys.name("throw"))
	main.pause.open()
	await wait(0.3)
	main.pause.show_controls()
	await wait(0.3)
	main.pause.controls.reset_b.pressed.emit()
	await wait(0.2)
	print("UITEST сброс: взять ", Keys.name("take"), ", использовать ", Keys.name("use"), ", заметка ", main.pause.controls.note.text)
	var c := ConfigFile.new()
	c.load(Cfg.path())
	print("UITEST в файле [keys]: ", c.has_section("keys"), " настоящий не тронут: ", FileAccess.get_modified_time("user://settings.cfg") == real)
	main.pause.close()

# ---------- пауза по сети (20.12.2026) ----------
var _sync := ""

func _mark(s: String) -> void:
	FileAccess.open(_sync.path_join(s), FileAccess.WRITE).store_string("1")
	print("UITEST отметка ", s, " t=", Time.get_ticks_msec())

func _await_mark(s: String, limit := 90.0) -> bool:
	var t := 0.0
	while not FileAccess.file_exists(_sync.path_join(s)):
		await wait(0.2)
		t += 0.2
		if t > limit:
			print("UITEST не дождался ", s)
			return false
	return true

## Подержать клавишу (через весь путь ввода).
func _hold_key(key: Key, s: float) -> void:
	var e := InputEventKey.new()
	e.keycode = key
	e.physical_keycode = key
	e.pressed = true
	Input.parse_input_event(e)
	await wait(s)
	var u := e.duplicate()
	u.pressed = false
	Input.parse_input_event(u)
	await wait(0.1)

func _mouse_move(dx: float) -> void:
	for n in 5:
		var m := InputEventMouseMotion.new()
		m.relative = Vector2(dx, 0)
		Input.parse_input_event(m)
		await get_tree().process_frame

func _aim(at: Vector3) -> void:
	var H: CharacterBody3D = main.hero
	var v: Vector3 = at - H.camera.global_position
	H.cam_yaw = atan2(-v.x, -v.z)
	H.cam_pitch = atan2(v.y, Vector2(v.x, v.z).length())

func _friend() -> CharacterBody3D:
	for id: int in main.netgame.puppets:
		var p: CharacterBody3D = main.netgame.puppets[id]
		if is_instance_valid(p) and p.net_seen:
			return p
	return null

func _v(p: Vector3) -> String:
	return "(%.2f, %.2f, %.2f)" % [p.x, p.y, p.z]

func _world() -> String:
	var A: Node = main.atmo
	var d := "нет"
	var dl: Array = main.deer
	if Net.active and not Net.is_host:
		dl = main.netgame.mobs._deer.values()      # у гостя олени — куклы по сообщениям хоста
	if not dl.is_empty() and is_instance_valid(dl[0]):
		d = _v(dl[0].global_position)
	var B: Node = main.brazier
	var S: Node = main.survival
	var bb: Node3D = main.hero.get("_back_bb")
	var mus := bb != null and (bb.get_node("Music") as AudioStreamPlayer3D).playing
	var fr := ""
	if Net.active:
		var f := _friend()
		var fb: Node3D = f.get("_back_bb") if f != null else null
		fr = " | у друга бумбокс на спине играет=%s" % (fb != null and fb.visible and (fb.get_node("Music") as AudioStreamPlayer3D).playing)
	return "день %d час %.3f | дерево paused=%s | олень[0] %s (оленей %d) | жаровня горит=%s осталось %.2f | еда %.3f тепло %.3f | бумбокс на спине играет=%s" % [
		A.day, A.hour, get_tree().paused, d, dl.size(), B.lit, B.time_left(), S.food, S.warmth, mus] + fr

## Проверка, что герой не слушается: WASD, ЛКМ, ПКМ, мышь.
func _try_controls(who: String) -> void:
	var H: CharacterBody3D = main.hero
	var p0 := H.global_position
	var y0: float = H.cam_yaw
	var held: String = main.survival.held_id()
	await _hold_key(KEY_W, 1.0)
	await _hold_key(KEY_A, 0.5)
	await _press(KEY_NONE, MOUSE_BUTTON_LEFT)
	await _press(KEY_NONE, MOUSE_BUTTON_RIGHT)
	await _mouse_move(80.0)
	await wait(0.2)
	print("UITEST %s в паузе жмёт W/A/ЛКМ/ПКМ/мышь: сдвиг %.3f м, поворот %.4f, want_throw %s, хват %s, в руке %s→%s, мышь %d, управление %s" % [
		who, (H.global_position - p0).length(), absf(H.cam_yaw - y0), H.want_throw, H.grip, held, main.survival.held_id(), Input.mouse_mode, H.controls_enabled])

func _netpause(dir: String, role: String, sync: String) -> void:
	_sync = sync
	var H: CharacterBody3D = main.hero
	var S: Node = main.survival
	var P: Node = main.pause
	var f: CharacterBody3D = null
	while f == null:
		await wait(0.5)
		f = _friend()
	await wait(1.5)
	print("UITEST ", role, " друг на связи: ", f.nick, " ", _v(f.global_position))
	if role == "host":
		S.slots = [{"id": "berry", "n": 3}, {"id": "boombox", "n": 1, "t": 1.0}, null, null]   # бумбокс на спине играет
		S.selected = 0
		main.chunks.add_fixed("deer", H.global_position + Vector3(-14, 0, -10))   # олень рядом — видно, что мобы живут
		if not main.brazier.lit:
			main.brazier.burn = 45.0
			main.brazier._set_lit(true)
		_mark("h_ready")
		await _await_mark("g_near")
		await wait(1.0)
		_aim(f.global_position + Vector3(0, 0.8, 0))
		await wait(0.3)
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		await _key(KEY_ESCAPE)
		print("UITEST хост Esc: пауза ", P.is_open, " | ", _world(), " | мышь ", Input.mouse_mode)
		_mark("h_paused")
		await _try_controls("хост")
		for i in 7:
			_aim(f.global_position + Vector3(0, 0.8, 0))
			main.hero.cam_yaw += 0.42          # гость правее меню, а не за ним
			print("UITEST хост в паузе t=%d: гость (кукла) %s | %s" % [i, _v(f.global_position), _world()])
			if i == 3:
				await wait(0.15)
				await snap(dir.path_join("32_net_pause_host.png"))
			await wait(1.0)
		await _await_mark("g_done1")
		await _key(KEY_ESCAPE)
		await wait(0.2)
		var p0 := H.global_position
		await _hold_key(KEY_W, 1.0)
		print("UITEST хост Esc ещё раз: пауза ", P.is_open, " мышь ", Input.mouse_mode, " управление ", H.controls_enabled, " W 1 с: сдвиг %.2f м" % (H.global_position - p0).length())
		_mark("h_resumed")
		# гость в паузе: стоит; подходим и берём на руки
		await _await_mark("g_paused")
		for i in 3:
			print("UITEST хост видит гостя в паузе: ", _v(f.global_position))
			await wait(0.7)
		var gp := f.global_position
		var side := (H.global_position - gp) * Vector3(1, 0, 1)
		side = side.normalized() if side.length() > 0.1 else Vector3.BACK
		var np := gp + side * 1.2
		np.y = main.terrain.height_at(np.x, np.z) + 0.3
		H.global_position = np
		H.velocity = Vector3.ZERO
		await wait(0.6)
		var ok := false
		for k in 6:
			_aim(f.global_position + Vector3(0, 0.9, 0))
			await get_tree().process_frame
			await _press(KEY_E)
			await wait(1.0)
			if H.carrying != null:
				ok = true
				break
			print("UITEST хост: E — ещё не несу (кандидат ", H.carry_candidate() != null, ")")
		print("UITEST хост несёт гостя: ", ok, " кукла carried_by ", f.carried_by)
		_mark("h_carry")
		var c0 := H.global_position
		var e := InputEventKey.new()
		e.keycode = KEY_W
		e.physical_keycode = KEY_W
		e.pressed = true
		Input.parse_input_event(e)
		for i in 4:
			await wait(0.5)
			print("UITEST хост идёт с гостем: я ", _v(H.global_position), " гость ", _v(f.global_position))
		_mark("h_walking")
		await _await_mark("g_snap", 20.0)
		var u := e.duplicate()
		u.pressed = false
		Input.parse_input_event(u)
		print("UITEST хост прошёл с гостем %.2f м" % (H.global_position - c0).length())
		await _hold_key(KEY_Q, 1.2)
		await wait(0.1)
		print("UITEST хост бросил гостя: несу ", H.carrying != null)
		_mark("h_thrown")
		await _await_mark("g_quit", 60.0)
		for i in 8:
			await wait(1.0)
			print("UITEST хост после выхода гостя t=%d: кукол %d, дерево paused=%s, час %.3f" % [i, main.netgame.puppets.size(), get_tree().paused, main.atmo.hour])
		return
	# ---- гость ----
	await _await_mark("h_ready")
	S.slots = [{"id": "berry", "n": 3}, null, null, null]
	S.selected = 0
	var hp := f.global_position
	var away := Vector3(1, 0, 0.3).normalized()
	var gp2 := hp + away * 5.0
	gp2.y = main.terrain.height_at(gp2.x, gp2.z) + 0.4
	H.global_position = gp2
	H.velocity = Vector3.ZERO
	await wait(1.0)
	_mark("g_near")
	await _await_mark("h_paused")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	# ходим поперёк взгляда хоста: туда и обратно
	var perp := away.cross(Vector3.UP)
	var h0: float = main.atmo.hour
	for leg in 2:
		H.cam_yaw = atan2(perp.x, perp.z) if leg == 0 else atan2(-perp.x, -perp.z)
		H.cam_pitch = 0.0
		var e2 := InputEventKey.new()
		e2.keycode = KEY_W
		e2.physical_keycode = KEY_W
		e2.pressed = true
		Input.parse_input_event(e2)
		for i in 3:
			await wait(1.0)
			print("UITEST гость идёт (хост в паузе): я ", _v(H.global_position), " хост (кукла) ", _v(f.global_position), " | ", _world())
		var u2 := e2.duplicate()
		u2.pressed = false
		Input.parse_input_event(u2)
	await wait(0.4)
	_aim(f.global_position + Vector3(0, 0.9, 0))
	await wait(0.3)
	_aim(f.global_position + Vector3(0, 0.9, 0))
	await snap(dir.path_join("33_net_pause_guest_view.png"))
	print("UITEST гость: часы шли за паузу хоста: %.3f → %.3f" % [h0, main.atmo.hour])
	_mark("g_done1")
	await _await_mark("h_resumed")
	await wait(0.5)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await _key(KEY_ESCAPE)
	print("UITEST гость Esc: пауза ", P.is_open, " | ", _world())
	await _try_controls("гость")
	_mark("g_paused")
	await _await_mark("h_carry", 30.0)
	for i in 6:
		print("UITEST гость в паузе: несут carried_by=", H.carried_by, " я ", _v(H.global_position), " пауза ", P.is_open)
		await wait(0.5)
	await _await_mark("h_walking", 10.0)
	await snap(dir.path_join("34_net_guest_carried_paused.png"))
	_mark("g_snap")
	await _await_mark("h_thrown", 20.0)
	for i in 30:
		print("UITEST гость брошен (пауза %s): carried_by=%d я %s скорость %s на земле %s обмяк %s soft %.1f" % [P.is_open, H.carried_by, _v(H.global_position), _v(H.velocity), H.is_on_floor(), H.limp(), H.soft_t])
		await wait(0.1 if i < 20 else 0.5)
	while H.limp():
		await wait(0.3)
	await wait(0.5)
	await _key(KEY_ESCAPE)
	var p1 := H.global_position
	await _hold_key(KEY_W, 1.0)
	print("UITEST гость Esc ещё раз: пауза ", P.is_open, " мышь ", Input.mouse_mode, " управление ", H.controls_enabled, " W 1 с: сдвиг %.2f м" % (H.global_position - p1).length())
	await _key(KEY_ESCAPE)
	_mark("g_quit")
	print("UITEST гость: «Выйти в меню» дважды")
	P.quit_b.pressed.emit()
	await wait(0.3)
	P.quit_b.pressed.emit()

## Хост выходит в меню через паузу; гость ждёт (лог сети покажет «хост пропал»).
func _netquit(role: String) -> void:
	var f: CharacterBody3D = null
	while f == null:
		await wait(0.5)
		f = _friend()
	await wait(3.0)
	if role == "host":
		main.pause.open()
		print("UITEST хост: «Выйти в меню» дважды")
		main.pause._quit()
		main.pause._quit()
		return
	print("UITEST гость ждёт, хост выйдет")

func _solopause(path: String) -> void:
	var H: CharacterBody3D = main.hero
	var S: Node = main.survival
	var P: Node = main.pause
	S.slots = [{"id": "berry", "n": 3}, {"id": "fuel", "n": 2}, null, null]
	S.warmth = 60.0
	S.food = 60.0
	if not main.brazier.lit and not main.brazier.feed(H, 1):
		main.brazier.burn = 45.0
		main.brazier._set_lit(true)
	main.chunks.add_fixed("deer", H.global_position + Vector3(-14, 0, -10))   # олень рядом
	var away: Vector3 = H.global_position + Vector3(12, 0, 6)              # от огня подальше — тепло убывает
	away.y = main.terrain.height_at(away.x, away.z) + 0.4
	H.global_position = away
	await wait(3.0)
	print("UITEST соло до паузы: ", _world())
	await wait(2.0)
	print("UITEST соло до паузы +2 с: ", _world())
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await _key(KEY_ESCAPE)
	print("UITEST соло Esc: пауза ", P.is_open, " | ", _world())
	await _try_controls("соло")
	for i in 5:
		await wait(1.0)
		print("UITEST соло в паузе t=%d: %s" % [i, _world()])
	await snap(path)
	await _key(KEY_ESCAPE)
	print("UITEST соло Esc ещё раз: пауза ", P.is_open, " мышь ", Input.mouse_mode, " управление ", H.controls_enabled)
	for i in 3:
		await wait(1.0)
		print("UITEST соло после паузы t=%d: %s" % [i, _world()])
