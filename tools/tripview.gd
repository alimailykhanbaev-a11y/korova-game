extends SceneTree
## Экран итогов с выдуманными данными и снимки (scripts/trip_screen.gd). Обычным окном:
##   Godot --path . -s res://tools/tripview.gd -- --out=ПАПКА     (по умолчанию .shots/trip)
## Ничего не читает и не пишет из сохранений.

const Screen := preload("res://scripts/trip_screen.gd")
const Outfit := preload("res://scripts/outfit.gd")

var out := ""
var screen: CanvasLayer

func _init() -> void:
	out = ProjectSettings.globalize_path("res://.shots/trip")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()

func _who(id: int, nick: String, jacket: int, skin: int, eyes: int, mouth: int, hat: int, deaths: int) -> Dictionary:
	var j: Array = Outfit.JACKETS[jacket]
	var look := {"skin_color": Outfit.SKINS[skin][1], "jacket_kind": jacket, "jacket": j[2], "jacket_trim": j[3], "eyes_kind": eyes, "mouth_kind": mouth, "hat_kind": hat}
	return {"id": id, "nick": nick, "jacket": j[2], "look": look, "deaths": deaths, "best": 0.0, "dist": 0.0}

func _zones(order: Array, best: float) -> Array:
	var names := {"foot": "Подножие", "forest": "Снежный лес", "ice": "Царство льда", "crags": "Крутые скалы"}
	var edges := [0.0, 300.0, 800.0, 1460.0, 2312.0]
	var res := []
	for i in 4:
		res.append({"id": order[i], "name": names[order[i]], "from": edges[i], "to": edges[i + 1], "passed": best >= edges[i + 1]})
	return res

func _data(players: Array, deaths: Array, best: float, order := ["foot", "forest", "ice", "crags"]) -> Dictionary:
	var list := []
	for i in deaths.size():
		list.append({"pid": deaths[i][0], "alt": deaths[i][1], "zone": "", "cause": deaths[i][2], "n": i + 1})
	return {"top": 2312.0, "best": best, "dist": 4730.0, "nights": 2, "zones": _zones(order, best), "players": players, "deaths": list}

func _snap(name_: String) -> void:
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "/" + name_ + ".png")
	print("снимок ", name_)

func _wait(s: float) -> void:
	await create_timer(s).timeout

func _open(data: Variant, host := true) -> void:
	screen.show_trip(data, host)
	await _wait(0.7)          # головы успевают сняться

func _pages(name_: String, data: Variant, host := true) -> void:
	await _open(data, host)
	screen.jump(1, 8.0)
	await _snap(name_ + "_1")
	screen.jump(2, 8.0)
	await _snap(name_ + "_2")

func _run() -> void:
	root.size = Vector2i(1600, 900)
	var back := ColorRect.new()          # вместо мира
	back.color = Color(0.45, 0.58, 0.72)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(back)
	screen = Screen.new()
	root.add_child(screen)

	var solo := _data([_who(1, "Алим", 0, 0, 0, 0, 1, 1)], [[1, 640.0, "Замёрз в метели"]], 640.0)
	await _pages("a_solo", solo)

	var four := [_who(1, "Алим", 0, 0, 4, 2, 8, 5), _who(2, "Mia", 1, 1, 10, 3, 4, 3), _who(3, "Noah", 0, 3, 7, 8, 5, 3), _who(4, "Lee", 5, 6, 1, 5, 12, 1)]
	var close := [[1, 1190.0, "Сорвался со стены"], [2, 1195.0, "Замёрз"], [3, 1200.0, "Йети"], [4, 1204.0, "Лавина"], [1, 1215.0, "Замёрз"], [2, 1230.0, "Сорвался"],
			[3, 1236.0, "Ледяная трещина"], [1, 1250.0, "Йети"], [1, 1262.0, "Снежный ком"], [2, 1270.0, ""], [3, 1278.0, "Замёрз"], [1, 1284.0, "Сорвался"]]
	await _pages("b_four", _data(four, close, 1284.0))

	var long_ := [_who(1, "Александр Неутомимый Пут", 2, 2, 2, 6, 3, 2), _who(2, "WWWWWWWWWWWWWWWWWWWWWWWW", 2, 4, 3, 9, 9, 7), _who(3, "Путешественница Анастасия", 2, 5, 5, 1, 14, 4), _who(4, "Ян", 2, 7, 12, 14, 10, 4)]
	var many := []
	for i in 17:
		many.append([1 + i % 4, 60.0 + i * 128.0, "Помочь больше некому, остался без сознания за стеной" if i % 3 == 0 else "Замёрз"])
	await _pages("c_long", _data(long_, many, 2108.0, ["foot", "crags", "forest", "ice"]), false)

	# в движении: прилёт листа, перелистывание, отметки падают
	await _open(_data(four, close, 1284.0, ["foot", "ice", "crags", "forest"]))
	screen.jump(1, 1.45)
	await _snap("d_move_cards")
	screen.jump(2, 0.12)
	await _snap("d_move_flip")
	screen.jump(2, 3.2)
	await _snap("d_move_marks")

	# пустые и странные данные не роняют экран
	for bad in [null, {}, {"zones": [5, {}], "players": [null, {"nick": 7, "jacket": "zz"}], "deaths": ["x", {"pid": "a", "alt": NAN}], "top": -5, "best": 1e30}]:
		screen.show_trip(bad, true)
		await _wait(0.2)
		screen.jump(1, 8.0)
		await process_frame
		screen.jump(2, 8.0)
		await process_frame
	await _pages("e_empty", {})

	root.size = Vector2i(1280, 720)
	await _wait(0.3)
	await _pages("f_720_four", _data(four, close, 1284.0))
	await _pages("g_720_solo", solo, false)
	quit()
