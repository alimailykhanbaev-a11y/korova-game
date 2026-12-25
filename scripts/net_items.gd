extends Node
## Сеть, этап 2: общие предметы, виденное другими, сон, сохранение (создаёт main.gd, только если Net.active).
## Все события с префиксом "it_". Хост решает, кто взял вещь; у всех один список вещей по номерам (nid):
##  - вещь мира: nid = тип + точка (одна гора у всех — одинаково), тип: f ветки, l лут, b ягода на кусте (точка куста + номер ягоды), s ягода на земле, p рюкзак;
##  - брошенная: nid = "t<игрок>_<n>" (даёт тот, кто бросил); выпавшая из рюкзака: "d<рюкзак>_<k>".
## Одиночная игра сюда не заходит (Net.active = false).

const Thrown := preload("res://scripts/thrown.gd")
const TYPE_OF := {"fuel": "f", "loot": "l", "bush": "b", "loose": "s", "pack": "p"}
const ASK_WAIT := 3.0

var main: Node3D
var netgame: Node
var survival: Node
var _reg := {}               # nid → [тип, номер в списке]
var _nid := {"f": {}, "l": {}, "b": {}, "s": {}, "p": {}}      # тип → {номер: nid}
var _wm := {"f": 0, "l": 0, "b": 0, "s": 0, "p": 0}           # до какого номера списки уже просмотрены
var _gone := {}              # nid → true: взято/открыто кем-то (решает хост)
var _open_a := {}            # рюкзак nid → угол, под которым выпали вещи
var _pending := {}           # nid → [q, время]: клиент ждёт ответ хоста
var _vis := {}               # nid → чужой бросок в полёте
var _seq := 0
# сон
var _asleep := false
var _sleepers := {}          # хост: id → true
var _others_asleep := []     # имена спящих (показ)
var _sleep_by_fire := false
var _sleep_t := 0.0
var _zlabel: Label
# что видно другим
var _look_sig := ""
var _look_t := 0.0
var _look_again := 0
# сохранение и загрузка
var _pstates := {}           # хост: имя → состояние игрока (из последних сохранений)
var _save_wait := false
var _saving_now := false
var _loaded := false
var _hello_t := 0.0
var _hello_n := 0
var _dbg := "--mpdebug" in OS.get_cmdline_user_args()

func setup(m: Node3D) -> void:
	main = m
	netgame = m.netgame
	survival = m.survival
	survival.netitems = self
	Net.event_in.connect(_on_event)
	Net.peer_left.connect(_on_left)
	var cl := CanvasLayer.new()
	cl.layer = 40
	add_child(cl)
	_zlabel = Label.new()
	_zlabel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_zlabel.position = Vector2(-250, 70)
	_zlabel.custom_minimum_size = Vector2(500, 0)
	_zlabel.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_zlabel.add_theme_font_size_override("font_size", 22)
	_zlabel.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.08))
	_zlabel.add_theme_constant_override("outline_size", 8)
	_zlabel.visible = false
	cl.add_child(_zlabel)
	if Net.is_host:
		_loaded = true
	_test_hooks()

## Только для проверок: --itgo=сек (герой телепортируется к ближайшей охапке веток и берёт её), --itsleep=сек (ложится спать)
func _test_hooks() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ittake="):         # через N секунд берёт E то, что рядом
			get_tree().create_timer(a.substr(9).to_float()).timeout.connect(func() -> void:
				var q: Array = survival.take_target()
				print("[предметы-тест] ", Net.my_name, " берёт ", q.size() if q.is_empty() else q.slice(0, 2))
				survival.take())
		elif a.begins_with("--itfuel="):       # --itfuel=сек[,k]: к k-й по близости охапке веток (с нуля)
			var pr := a.substr(9).split(",")
			get_tree().create_timer(pr[0].to_float()).timeout.connect(func() -> void:
				var list := []
				for i in main.fuel.items.size():
					var it: Array = main.fuel.items[i]
					if not it[3]:
						list.append([it[1].distance_to(main.hero.global_position), i])
				list.sort()
				var k: int = pr[1].to_int() if pr.size() > 1 else 0
				if list.size() > k:
					var at: Vector3 = main.fuel.items[list[k][1]][1]
					print("[предметы-тест] ", Net.my_name, " идёт к веткам ", at)
					main.hero.global_position = at + Vector3(0.8, 0.4, 0)
					main.hero.velocity = Vector3.ZERO)
		elif a.begins_with("--itrace="):       # гонка: оба в один и тот же миг (кратный 15 с по часам) идут к ближайшей охапке и жмут E
			get_tree().create_timer(a.substr(9).to_float()).timeout.connect(_test_race)
		elif a.begins_with("--itberry="):      # гонка за ягодой: оба к одному кусту, в один миг (кратный 15 с) целятся в одну ягоду и жмут E
			get_tree().create_timer(a.substr(10).to_float()).timeout.connect(_test_berry)
		elif a.begins_with("--itpack="):       # --itpack=сек: хост (или гость при "g") идёт к ближайшему рюкзаку и открывает; оба печатают, сколько вещей рядом
			get_tree().create_timer(a.substr(9).to_float()).timeout.connect(_test_pack)
		elif a.begins_with("--itcount="):      # сколько нетронутых охапок у старта (в 30 м от деревни)
			get_tree().create_timer(a.substr(10).to_float()).timeout.connect(func() -> void:
				var n := 0
				var thrown := 0
				for it: Array in main.fuel.items:
					if not it[3] and it[1].distance_to(Vector3(5, 0, 1674)) < 40.0:
						n += 1
						if it.size() > 5:
							thrown += 1
				print("[предметы-тест] ", Net.my_name, " веток у деревни: ", n, " (брошенных ", thrown, ")"))
		elif a.begins_with("--ittoss="):       # через N секунд бросает то, что в руке
			get_tree().create_timer(a.substr(9).to_float()).timeout.connect(func() -> void:
				for i in survival.slots.size():
					if survival.slots[i] and survival.slots[i].id == "fuel":
						survival.selected = i
				print("[предметы-тест] ", Net.my_name, " бросает ", survival.held_id())
				survival.toss(0.8))
		elif a.begins_with("--itsleep="):
			get_tree().create_timer(a.substr(10).to_float()).timeout.connect(func() -> void:
				main.atmo.hour = maxf(main.atmo.hour, 23.5) if Net.is_host else main.atmo.hour
				if main.camp != null:             # к костру лагеря (иначе без огня проснёшься от холода)
					var fa: Vector3 = main.camp.fire_at
					main.hero.global_position = fa + Vector3(1.6 if Net.is_host else -1.6, 0.6, 0.0)
					main.hero.velocity = Vector3.ZERO
					await get_tree().create_timer(1.0).timeout
				print("[предметы-тест] ", Net.my_name, " ложится спать (час ", snappedf(main.atmo.hour, 0.1), ")")
				survival.sleep_requested.emit())
		elif a.begins_with("--itgive="):       # --itgive=сек,вещь: кладёт вещь в руку и сразу использует (рукавицы, облачко, птица)
			var p := a.substr(9).split(",")
			get_tree().create_timer(p[0].to_float()).timeout.connect(func() -> void:
				survival.slots[0] = {"id": p[1], "n": 1, "t": 0.0}
				survival.selected = 0
				print("[предметы-тест] ", Net.my_name, " использует ", p[1])
				survival.use())

func _test_race() -> void:
	while int(Time.get_unix_time_from_system()) % 15 != 0:
		await get_tree().create_timer(0.05).timeout
	var list := []
	for i in main.fuel.items.size():
		var it: Array = main.fuel.items[i]
		if not it[3]:
			list.append([it[1].distance_to(Vector3(5, 0, 1674)), i])
	list.sort()
	var at: Vector3 = main.fuel.items[list[0][1]][1]
	main.hero.global_position = at + Vector3(0.8, 0.4, 0)
	main.hero.velocity = Vector3.ZERO
	await get_tree().create_timer(2.5).timeout
	while int(Time.get_unix_time_from_system()) % 15 != 5:
		await get_tree().create_timer(0.05).timeout
	var q: Array = survival.take_target()
	print("[предметы-тест] ", Net.my_name, " ГОНКА жмёт E: ", q.slice(0, 2))
	survival.take()
	await get_tree().create_timer(3.0).timeout
	var n := 0
	for sl in survival.slots:
		if sl and sl.id == "fuel":
			n += int(sl.n)
	print("[предметы-тест] ", Net.my_name, " ГОНКА итог: веток в рюкзаке ", n)

func _test_berry() -> void:
	var B: Node3D = main.berries
	var bid := -1
	for i in B.bushes.size():         # куст ближе всех к деревне — у обоих один и тот же
		if not B.bushes[i][2] and (bid < 0 or B.bushes[i][0].distance_to(Vector3(5, 0, 1674)) < B.bushes[bid][0].distance_to(Vector3(5, 0, 1674))):
			bid = i
	if bid < 0:
		print("[предметы-тест] ", Net.my_name, " кустов нет")
		return
	var b: Array = B.bushes[bid]
	var pid: int = b[5][0]
	var at: Vector3 = B.picks[pid][0]
	var out: Vector3 = ((at - b[0]) * Vector3(1, 0, 1)).normalized().rotated(Vector3.UP, 0.5 if Net.is_host else -0.5)
	var p: Vector3 = b[0] + out * (b[4] + 1.1)
	main.hero.global_position = Vector3(p.x, main.terrain.height_at(p.x, p.z) + 0.4, p.z)
	main.hero.velocity = Vector3.ZERO
	main.hero.set_first_person(true)
	while int(Time.get_unix_time_from_system()) % 15 != 0:
		await get_tree().create_timer(0.05).timeout
	for k in 3:
		var d: Vector3 = at - main.hero.camera.global_position
		main.hero.cam_yaw = atan2(-d.x, -d.z)
		main.hero.cam_pitch = atan2(d.y, Vector2(d.x, d.z).length())
		await get_tree().create_timer(0.3).timeout
	while int(Time.get_unix_time_from_system()) % 15 != 5:
		await get_tree().create_timer(0.05).timeout
	var before: int = survival.count("berry")
	var q: Array = survival.take_target()
	print("[предметы-тест] ", Net.my_name, " ЯГОДА жмёт E: ", q.slice(0, 2), " (ягода ", pid, ", ", _nid["b"].get(pid, "?"), ")")
	survival.take()
	await get_tree().create_timer(3.0).timeout
	var left := 0
	for k: int in b[5]:
		left += 0 if B.picks[k][2] else 1
	print("[предметы-тест] ", Net.my_name, " ЯГОДА итог: взял ", survival.count("berry") - before, ", на кусте осталось ", left, ", эта ягода сорвана ", B.picks[pid][2])

func _test_pack() -> void:
	var best := -1
	for i in main.loot.packs.size():
		var pk: Array = main.loot.packs[i]
		if not pk[3] and pk[1] != null and (best < 0 or (pk[0] as Vector3).distance_to(main.hero.global_position) < (main.loot.packs[best][0] as Vector3).distance_to(main.hero.global_position)):
			best = i
	if best < 0:
		print("[предметы-тест] ", Net.my_name, " рюкзаков нет")
		return
	var at: Vector3 = main.loot.packs[best][0]
	print("[предметы-тест] ", Net.my_name, " рюкзак в ", at.round(), " внутри ", (main.loot.packs[best][2] as Array).size())
	main.hero.global_position = at + Vector3(1.0 if Net.is_host else -1.0, 0.6, 0.0)
	main.hero.velocity = Vector3.ZERO
	await get_tree().create_timer(3.0).timeout
	if Net.is_host:
		var q: Array = survival.take_target()
		print("[предметы-тест] Host открывает рюкзак: ", q.slice(0, 2))
		survival.take()
	await get_tree().create_timer(6.0).timeout
	var n := 0
	for it: Array in main.loot.items:
		if not it[3] and (it[1] as Vector3).distance_to(at) < 3.0:
			n += 1
	print("[предметы-тест] ", Net.my_name, " ВЕЩЕЙ у рюкзака: ", n, ", рюкзак открыт: ", main.loot.packs[best][3])

func _hero() -> CharacterBody3D:
	return main.hero

# ---------- общий список вещей ----------
func _arr(t: String) -> Array:
	match t:
		"f": return main.fuel.items
		"l": return main.loot.items
		"b": return main.berries.picks
		"s": return main.berries.loose
	return main.loot.packs

func _pos(t: String, e: Array) -> Vector3:
	return e[1] if t == "f" or t == "l" else e[0]

## Просмотреть новые записи в списках и дать им номера (до upto — не включая; -1 — все).
func _scan(t: String, upto := -1) -> void:
	var arr := _arr(t)
	if arr.size() < _wm[t]:                 # список пересобран (загрузка сохранения)
		_wm[t] = 0
		for k: String in _reg.keys():
			if _reg[k][0] == t:
				_reg.erase(k)
		_nid[t].clear()
	var end := arr.size() if upto < 0 else mini(upto, arr.size())
	while _wm[t] < end:
		var i: int = _wm[t]
		_wm[t] = i + 1
		if _nid[t].has(i):
			continue
		var p := _pos(t, arr[i])
		var nid := "%s%d_%d" % [t, roundi(p.x * 4.0), roundi(p.z * 4.0)]
		if t == "b":                        # ягода на кусте: точка куста + номер ягоды на нём
			var bp: Vector3 = main.berries.bushes[arr[i][3]][0]
			nid = "b%d_%d_%d" % [roundi(bp.x * 4.0), roundi(bp.z * 4.0), arr[i][4]]
		while _reg.has(nid):
			nid += "'"
		_set_nid(t, i, nid)

func _sync() -> void:
	for t: String in _wm:
		_scan(t)

func _set_nid(t: String, i: int, nid: String) -> void:
	_reg[nid] = [t, i]
	_nid[t][i] = nid
	if _gone.has(nid):
		_apply_gone(t, i, nid)

func _apply_gone(t: String, i: int, nid: String) -> void:
	if t == "p":
		if _open_a.has(nid) and not _arr("p")[i][3] and _arr("p")[i][1] != null:
			_do_open(i, _open_a[nid], main.hero, nid)
		return
	_remove(t, i)

## Убрать вещь у себя молча (её взял другой).
func _remove(t: String, i: int) -> void:
	match t:
		"f":
			if not main.fuel.items[i][3]:
				main.fuel.take(i, null)
		"l":
			if not main.loot.items[i][3]:
				main.loot.take(i, null)
		"b":
			main.berries.take_one(i, null)
		"s":
			main.berries.take_loose(i)

func _do_open(i: int, a: float, by: Node3D, nid: String) -> void:
	var n: int = main.loot.open_pack(i, by, a)
	var base: int = main.loot.items.size() - n
	for k in n:
		_set_nid("l", base + k, "d%s_%d" % [nid, k])
	_wm["l"] = main.loot.items.size()

func _find(nid: String) -> Array:
	return _reg.get(nid, [])

## Игрок нажал E на вещь. true — сеть взяла дело на себя (survival.apply_take вызовется позже).
func try_take(q: Array) -> bool:
	var t: String = TYPE_OF.get(q[0], "")
	if t == "":
		return false
	_sync()
	var nid: String = _nid[t].get(int(q[1]), "")
	if nid == "":
		return false
	if _pending.has(nid):
		return true
	if _gone.has(nid):
		return true
	if _dbg:
		print("[предметы] ", Net.my_name, " берёт ", nid)
	if Net.is_host:
		_gone[nid] = true
		_do_take(q, nid)
		for id: int in Net.others():
			if t != "p":
				Net.send_event("it_gone", nid, id)
	else:
		_pending[nid] = [q, Time.get_ticks_msec() * 0.001]
		Net.send_event("it_ask", nid, 1)
	return true

## Решение принято: вещь моя.
func _do_take(q: Array, nid: String) -> void:
	if q[0] == "pack":
		_do_open(int(q[1]), -999.0, main.hero, nid)
		var a: float = main.loot.last_open_a
		_open_a[nid] = a
		Net.send_event("it_open", [nid, a])
	else:
		survival.apply_take(q)

# ---------- броски (Q) ----------
func _type_of_id(id: String) -> String:
	return "f" if id == "fuel" else ("s" if id == "berry" else "l")

func on_toss(th: Node3D, id: String, from: Vector3, target: Vector3, k: float, glow: float) -> void:
	if id == "brazier" or Net.order.size() < 2:
		return
	_seq += 1
	th.nid = "t%d_%d" % [Net.my_id(), _seq]
	Net.send_event("it_toss", [th.nid, id, from, target, k, glow])

func on_land(nid: String, id: String, at: Vector3, n: Vector3, yaw: float, glow: float) -> void:
	var t := _type_of_id(id)
	var arr := _arr(t)
	_scan(t, arr.size() - 1)
	_set_nid(t, arr.size() - 1, nid)
	_wm[t] = arr.size()
	Net.send_event("it_land", [nid, id, at, n, yaw, glow])

func on_lost(nid: String) -> void:
	Net.send_event("it_lost", nid)

func _remote_toss(from: int, d: Array) -> void:
	var th := Thrown.new()
	main.add_child(th)
	th.vis_only = true
	th.nid = d[0]
	th.launch(d[1], survival, d[2], d[3], d[4])
	th.start_y = (d[2] as Vector3).y
	th.glow = d[5]
	_vis[d[0]] = th
	var p: CharacterBody3D = netgame.puppets.get(from)
	if p != null:
		p.toss_swing(d[1])

func _remote_land(d: Array) -> void:
	var nid: String = d[0]
	_free_vis(nid)
	if _reg.has(nid):
		return
	_sync()
	var id: String = d[1]
	var t := _type_of_id(id)
	match id:
		"fuel": main.fuel.add_thrown(d[2], d[3], d[4])
		"berry": main.berries.add_thrown(d[2], d[3], d[4])
		_: main.loot.add_thrown(id, d[2], d[3], d[4], d[5])
	var arr := _arr(t)
	_set_nid(t, arr.size() - 1, nid)
	_wm[t] = arr.size()

func _free_vis(nid: String) -> void:
	var th: Variant = _vis.get(nid)      # узел мог уже сам удалиться
	_vis.erase(nid)
	if th != null and is_instance_valid(th):
		th.queue_free()

# ---------- события ----------
func _on_event(from: int, kind: String, d: Variant) -> void:
	if not kind.begins_with("it_"):
		return
	if _dbg and kind not in ["it_look", "it_sleepers", "it_hello"]:
		print("[предметы] ", Net.my_name, " <- ", Net.name_of(from), " ", kind, " ", str(d).left(90))
	match kind:
		"it_ask":                       # хост: клиент просит вещь
			if not Net.is_host:
				return
			var nid: String = d
			if _gone.has(nid):
				Net.send_event("it_no", nid, from)
				return
			_gone[nid] = true
			Net.send_event("it_ok", nid, from)
			var e := _find(nid)
			if not e.is_empty() and e[0] != "p":
				_remove(e[0], e[1])
			for id: int in Net.others():
				if id != from and nid[0] != "p":
					Net.send_event("it_gone", nid, id)
		"it_ok":
			var p: Array = _pending.get(d, [])
			_pending.erase(d)
			if not p.is_empty():
				_do_take(p[0], d)
		"it_no":
			_pending.erase(d)
		"it_gone":
			if from != 1:
				return
			_gone[d] = true
			var e := _find(d)
			if not e.is_empty():
				_remove(e[0], e[1])
		"it_open":
			var nid: String = d[0]
			_gone[nid] = true
			_open_a[nid] = float(d[1])
			var e := _find(nid)
			if not e.is_empty() and not _arr("p")[e[1]][3] and _arr("p")[e[1]][1] != null:
				var by: Node3D = netgame.hero_of(from)
				_do_open(e[1], float(d[1]), by if by != null else main.hero, nid)
		"it_toss":
			_remote_toss(from, d)
		"it_land":
			_remote_land(d)
		"it_lost":
			_free_vis(d)
		"it_look":
			_apply_look(from, d)
		"it_flash":                     # друг сфотографировал: вспышка и щелчок у него
			preload("res://scripts/photo_camera.gd").flash_fx(main, d)
		"it_squeeze":
			var p: CharacterBody3D = netgame.puppets.get(from)
			if p != null:
				p.squeeze_bird(str(d))
		"it_sleep":
			if Net.is_host:
				if d:
					_sleepers[from] = true
				else:
					_sleepers.erase(from)
				_sleep_check()
		"it_sleepers":
			_others_asleep = d
			_show_sleepers()
		"it_wake":
			_wake(d)
		"it_pstate":
			if Net.is_host:
				_pstates[Net.name_of(from)] = d
		"it_savereq":
			if from == 1 and not Net.is_host:
				Net.send_event("it_pstate", _my_pstate(), 1)
		"it_hello":
			if Net.is_host:
				Net.send_event("it_load", {"save": _save_for(from)}, from)
				netgame._braz_sig = ""
		"it_blockloot":                 # хост: глыба раскололась у клиента
			if Net.is_host:
				block_loot(d)
		"it_spawn":                     # деревяшки от глыбы: кладём в тех же точках
			if from == 1 and not Net.is_host:
				_spawn_sticks(d)
		"it_load":
			if from == 1 and not _loaded:
				_on_load(d)

## Глыба льда раскололась (хук kingdom.loot_cb). Деревяшки кладёт только хост и раздаёт всем.
var _block_seen := {}
func block_loot(at: Vector3) -> void:
	if not Net.is_host:
		Net.send_event("it_blockloot", at, 1)
		return
	var key := "%d_%d" % [roundi(at.x * 2.0), roundi(at.z * 2.0)]
	if _block_seen.has(key):               # то же раскалывание, о котором доложили несколько игроков
		return
	_block_seen[key] = true
	_spawn_sticks(at)
	for id: int in Net.others():
		Net.send_event("it_spawn", at, id)

func _spawn_sticks(at: Vector3) -> Array:
	var out := []
	_sync()
	var n: int = main.IceKingdom.BLOCK_LOOT
	for i in n:
		var o := Vector2.from_angle(TAU * i / n) * 0.55
		var pt := at + Vector3(o.x, 0.0, o.y)
		main.fuel.add_point(pt, main.terrain._king)
		out.append(pt)
	_sync()
	return out

func _on_left(id: int) -> void:
	_sleepers.erase(id)
	if Net.is_host:
		_sleep_check()

# ---------- что видно другим: рукавицы, облачко, кристальные ледорубы, дым дракона ----------
func _look_now() -> Array:
	var h: CharacterBody3D = main.hero
	return [survival.buffs.has("mittens"), survival.buffs.has("cloud"), h.crystal_on, survival.buffs.has("dragonpepper"),
		h.selfie, survival.boombox_on(), survival.boombox_any_on()]     # 20.12.2026: поза селфи, бумбокс в руке играет, включённый бумбокс есть (висит на спине)

func _apply_look(from: int, a: Array) -> void:
	var p: CharacterBody3D = netgame.puppets.get(from)
	if p == null:
		return
	p.set_mittens(a[0])
	p.set_cloud(a[1])
	p.set_crystal(a[2])
	p.set_breath(a[3])
	if a.size() > 5:
		p.set_selfie(bool(a[4]))
		p.boombox_on = bool(a[5])
	if a.size() > 6:
		p.boombox_worn = bool(a[6])

func on_squeeze(fate: String) -> void:
	if Net.order.size() > 1:
		Net.send_event("it_squeeze", fate)

# ---------- сон ----------
func _alive_ids() -> Array:
	var out := []
	for id: int in Net.order:
		var h: CharacterBody3D = netgame.hero_of(id)
		if h != null and not h.dead and not h.downed:
			out.append(id)
	return out

## Хост: все ли живые легли? Тогда утро.
func _sleep_check() -> void:
	var alive := _alive_ids()
	var names := []
	for id: int in _sleepers:
		names.append(Net.name_of(id))
	var all := not alive.is_empty()
	for id: int in alive:
		if not _sleepers.has(id):
			all = false
	if all:
		var r: Dictionary = survival.sleep_until_morning()
		_sleepers.clear()
		Net.send_event("it_sleepers", [])
		Net.send_event("it_wake", [main.atmo.day, main.atmo.hour, r.full])
		_wake([main.atmo.day, main.atmo.hour, r.full], true)
	else:
		_others_asleep = names.filter(func(n: String) -> bool: return not (_asleep and n == Net.my_name))
		Net.send_event("it_sleepers", names)
		_show_sleepers()

func _show_sleepers() -> void:
	var names := _others_asleep.filter(func(n: String) -> bool: return n != Net.my_name)
	_zlabel.visible = not names.is_empty() and not _asleep
	if _zlabel.visible:
		_zlabel.text = "%s — спит. Ложись тоже (Z), и наступит утро" % ", ".join(names)

func sleep_request() -> void:
	if _asleep:
		_stop_sleep(true)
		return
	_asleep = true
	_sleep_by_fire = survival.near_fire
	main.sleeping = true
	main.hero.controls_enabled = false
	main.hero.velocity = Vector3.ZERO
	main.fade_label.text = ("Спишь у костра…" if _sleep_by_fire else "Спишь у жаровни…") + "\nЖдём остальных. " + preload("res://scripts/keys.gd").name("sleep") + " — встать"
	var tw := create_tween()
	main.sleep_tw = tw
	tw.tween_property(main.fade, "color:a", 1.0, 1.0)
	tw.parallel().tween_property(main.fade_label, "modulate:a", 1.0, 1.0)
	_zlabel.visible = false
	_send_sleep(true)

func _send_sleep(on: bool) -> void:
	if Net.is_host:
		if on:
			_sleepers[1] = true
		else:
			_sleepers.erase(1)
		_sleep_check()
	else:
		Net.send_event("it_sleep", on, 1)

## Встал сам (Z), ударили, упал в обморок или перешёл дальше.
func _stop_sleep(fade_out: bool) -> void:
	if not _asleep:
		return
	_asleep = false
	_send_sleep(false)
	if main.sleep_tw != null:
		main.sleep_tw.kill()
	if not main.hero.dead:
		main.sleeping = false
		main.hero.controls_enabled = true
	if fade_out:
		var tw := create_tween()
		tw.tween_property(main.fade, "color:a", 0.0, 0.6)
		tw.parallel().tween_property(main.fade_label, "modulate:a", 0.0, 0.6)
		main.sleep_tw = tw
	_show_sleepers()

## Утро: время с хоста, остальное (еда, тепло) каждый считает за себя.
func _wake(a: Array, is_host_call := false) -> void:
	var was_asleep := _asleep
	if was_asleep:
		var r := {"full": bool(a[2])}
		if not is_host_call:
			r = survival.sleep_until_morning()
		main.atmo.day = a[0]
		main.atmo.hour = a[1]
		main.atmo._update(0.0)
		if _sleep_by_fire and main.camp != null and main.camp.fire_at.distance_to(main.hero.global_position) < survival.FIRE_R + 1.0:
			main.camp.flare()
			main._save()
		main.fade_label.text = "Утро. %s" % main.atmo.clock_text() if r.full else "Жаровня догорела ночью — проснулся от холода. %s" % main.atmo.clock_text()
		_asleep = false
		var tw := create_tween()
		main.sleep_tw = tw
		tw.tween_interval(1.6)
		tw.tween_property(main.fade, "color:a", 0.0, 1.0)
		tw.parallel().tween_property(main.fade_label, "modulate:a", 0.0, 1.0)
		tw.tween_callback(func() -> void:
			if not main.hero.dead:
				main.hero.controls_enabled = true
				main.sleeping = false)
	else:
		main.atmo.day = a[0]
		main.atmo.hour = a[1]
	_others_asleep = []
	_show_sleepers()

# ---------- сохранение и продолжение в сети ----------
func _my_pstate() -> Dictionary:
	var h: CharacterBody3D = main.hero
	return {"hp": h.hp, "warmth": survival.warmth, "food": survival.food, "slots": survival.slots.duplicate(true),
		"selected": survival.selected, "buffs": survival.buffs.duplicate()}

## main._save() спрашивает: можно ли писать файл сейчас. Клиент шлёт хосту своё состояние; хост ждёт их 0,7 с и пишет сам.
func save_hook(d: Dictionary) -> bool:
	if not Net.is_host:
		Net.send_event("it_pstate", _my_pstate(), 1)
		return false
	if _saving_now:
		d["net"] = {"players": _pstates.duplicate(true)}
		return true
	if not _save_wait:
		_save_wait = true
		Net.send_event("it_savereq")
		get_tree().create_timer(0.7).timeout.connect(func() -> void:
			_saving_now = true
			main._save()
			_saving_now = false
			_save_wait = false)
	return false

## Хост: сохранённая игра для этого игрока (его ХП, еда, тепло, вещи по имени).
func _save_for(id: int) -> Dictionary:
	if Net.loaded_save.is_empty():
		return {}
	var sv: Dictionary = Net.loaded_save.duplicate(true)
	var st: Dictionary = sv.get("net", {}).get("players", {}).get(Net.name_of(id), {})
	if st.is_empty():
		st = {"hp": main.hero.HP_MAX, "warmth": survival.WARMTH_MAX, "food": survival.FOOD_MAX,
			"slots": [{"id": "fuel", "n": survival.START_FUEL}, null, null, null], "selected": 0, "buffs": {}}
	sv["hero"] = {"hp": st.hp, "warmth": st.warmth, "food": st.food, "slots": st.slots, "selected": st.selected}
	sv["buffs"] = st.get("buffs", {})
	sv["brazier"]["mine"] = false
	return sv

func _on_load(d: Dictionary) -> void:
	_loaded = true
	var sv: Dictionary = d.get("save", {})
	if sv.is_empty():
		return
	main._restore(sv)
	reset()
	var p: Vector3 = main.camp.spot(Net.slot_of(Net.my_id()))
	p.y = main.terrain.height_at(p.x, p.z) + 0.4
	main.hero.global_position = p
	main.hero.velocity = Vector3.ZERO
	main.spawn_pos = p
	print("[предметы] загружено сохранение хоста: уровень ", sv.level, " ХП ", sv.hero.hp)

## После загрузки сохранения списки вещей пересобраны.
func reset() -> void:
	_reg.clear()
	for t: String in _nid:
		_nid[t].clear()
		_wm[t] = 0

# ---------- кадр ----------
func _physics_process(delta: float) -> void:
	_sync()
	var now := Time.get_ticks_msec() * 0.001
	for nid: String in _pending.keys():
		if now - _pending[nid][1] > ASK_WAIT:
			_pending.erase(nid)
	for id: int in netgame.puppets:
		(netgame.puppets[id] as CharacterBody3D).cloud_tick(delta)
	_look_t += delta
	if _look_t >= 0.3:
		_look_t = 0.0
		var l := _look_now()
		var sig := str(l)
		_look_again += 1
		if sig != _look_sig or _look_again >= 10:
			# раз в 3 с повторяем и без перемен: друг, который ещё грузился, иначе не узнает (селфи, бумбокс)
			_look_sig = sig
			_look_again = 0
			Net.send_event("it_look", l)
	if _asleep and (main.hero.dead or main.hero.downed or not main.sleeping):
		main.sleeping = main.sleeping or main.hero.dead     # сон прервали (смерть, переход) — просто встаём
		_asleep = false
		_send_sleep(false)
	if Net.is_host:
		_sleep_t += delta
		if _sleep_t >= 0.5:
			_sleep_t = 0.0
			if not _sleepers.is_empty():
				_sleep_check()
	elif not _loaded:
		_hello_t -= delta
		if _hello_t <= 0.0 and _hello_n < 90:
			_hello_t = 1.0
			_hello_n += 1
			Net.send_event("it_hello", null, 1)
