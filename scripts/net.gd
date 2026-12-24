extends Node
## Сеть (автозагрузка Net). Весь остальной код знает только про Godot multiplayer и этот файл:
## host() / join() / leave(), список игроков, сообщения state/event. Транспорт (сейчас ENet по IP)
## создаётся ТОЛЬКО в _make_host_peer / _make_client_peer — для Steam заменить их (и убрать UPnP/IP).
## До 4 игроков (хост + 3). Решения: «ИГРА — всё по проекту.md», раздел «Мультиплеер».

signal roster_changed                    # кто-то вошёл или вышел (список roster/order)
signal join_ok                           # клиент вошёл в лобби
signal join_failed(msg: String)          # не вышло подключиться / игра заполнена
signal host_lost(msg: String)            # хост пропал (у клиента) — вернуться в меню
signal peer_left(id: int)                # игрок вышел (и в лобби, и в игре)
signal upnp_done(ok: bool, ip: String, msg: String)
signal game_start(seed_v: int)           # хост открыл дверь — все грузят игру
signal state_in(from: int, data: Array)  # позиция и поза чужого героя (часто, ненадёжно)
signal event_in(from: int, kind: String, data: Variant)   # событие (надёжно)
signal voice_in(from: int, data: PackedByteArray)   # голос друга (ненадёжно, отдельный канал)
signal steam_join_requested(lobby_id: int)   # друг позвал («Присоединиться к игре» в Steam)
signal steam_lobbies(list: Array)            # список лобби друзей с меткой korova

const SaveGame := preload("res://scripts/save_game.gd")
const MAX_PLAYERS := 4
const PORT := 24680
const STEAM_APP_ID := 480         # Steam App ID: 480 — тестовая Spacewar; свой впиши сюда И в steam_appid.txt
const STEAM_TAG := "1"            # метка наших лобби (ключ "korova" в данных лобби) — версия сетевого протокола

var active := false            # идёт сетевая игра (хост или клиент)
var is_host := false
var my_name := "Игрок"
var my_look := {}              # внешний вид (outfit.gd → hero.wear)
var roster := {}               # id пира → {"name": String, "look": Dictionary}
var order := []                # id по порядку входа (первый — хост): места в лобби
var world_seed := 0
var continued := false         # игра — продолжение сохранения (заставку не играем)
var in_game := false           # дверь открыта, игра идёт
var address := ""              # адрес для друзей (хост, временный способ)
var notice := ""              # сообщение для меню (хост пропал и т. п.)
var cli_host := false          # ключи командной строки (проверки без кликов)
var cli_join := ""
var max_players := MAX_PLAYERS    # (проверка: --maxplayers=2)
var cli_used := false
var cli_wait := 2.5            # проверка: сколько лобби ждёт после того, как все собрались
var cli_autostart := 0         # хост сам открывает дверь, когда набралось столько игроков
var _shot_dir := ""            # проверка: снимки окна каждые 5 с
var _quit_at := 0.0
var _shot_t := 0.0
var _shot_n := 0
var _upnp_port := 0
var continue_seed := 0                # хост продолжает сохранённую сетевую игру: её зерно (меню или --continue)
var loaded_save := {}                  # хост: сохранение, с которого начали (net_items.gd раздаёт друзьям)
var cli_port := 0                      # --port=N: свой порт хоста (для параллельных проверок)
var _upnp_thread: Thread
# --- Steam (режим mode == "steam"; без Steam всё работает по IP) ---
var mode := "ip"                       # "ip" или "steam" (выбор в меню «По сети»)
var steam_ok := false                  # Steam запущен и инициализирован
var steam_msg := ""                    # почему Steam недоступен / что случилось (по-русски, для меню)
var steam_lobby := 0                   # id лобби Steam (0 — нет)
var pending_lobby := 0                 # зов в игру при запуске (+connect_lobby), меню заберёт
var cli_steamhost := false             # --steamhost: хост Steam без кликов
var cli_steamjoin := 0                 # --steamjoin=ID лобби
var _st: Object                        # синглтон Steam (через Object: без расширения скрипт всё равно грузится)
var _lobby_wait := false
var _join_lobby := 0
signal _lobby_made(ok: bool)

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--host" or a.begins_with("--host="):
			cli_host = true
		elif a.begins_with("--join="):
			cli_join = a.substr(7)
		elif a.begins_with("--name="):
			my_name = a.substr(7)
		elif a.begins_with("--mpshots="):
			_shot_dir = a.substr(10)
		elif a.begins_with("--quitafter="):
			_quit_at = a.substr(12).to_float()
		elif a.begins_with("--maxplayers="):
			max_players = clampi(a.substr(13).to_int(), 1, MAX_PLAYERS)
		elif a.begins_with("--lobbywait="):
			cli_wait = a.substr(12).to_float()
		elif a.begins_with("--autostart="):
			cli_autostart = a.substr(12).to_int()
		elif a.begins_with("--port="):
			cli_port = a.substr(7).to_int()
		elif a == "--steamhost":
			cli_steamhost = true
		elif a.begins_with("--steamjoin="):
			cli_steamjoin = a.substr(12).to_int()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(func() -> void: _fail("Не удалось подключиться"))
	multiplayer.server_disconnected.connect(_on_server_lost)
	_steam_start()

func cli_wanted() -> bool:
	return cli_host or cli_join != "" or cli_steamhost or cli_steamjoin > 0

func my_id() -> int:
	return multiplayer.get_unique_id() if active else 1

## Номер места игрока (0 — хост).
func slot_of(id: int) -> int:
	return maxi(0, order.find(id))

func name_of(id: int) -> String:
	return roster.get(id, {}).get("name", "Игрок")

func others() -> Array:
	return order.filter(func(i: int) -> bool: return i != my_id())

# ---------- транспорт (менять для Steam только здесь) ----------
func _make_host_peer(port: int) -> MultiplayerPeer:
	if mode == "steam":
		var sp: MultiplayerPeer = ClassDB.instantiate("SteamMultiplayerPeer")
		return sp if sp != null and sp.call("create_host", 0) == OK else null
	var p := ENetMultiplayerPeer.new()
	# слотов с запасом: лишним отвечаем вежливо («Игра заполнена»), а не обрывом связи
	return p if p.create_server(port, MAX_PLAYERS + 3) == OK else null

func _make_client_peer(addr: String) -> MultiplayerPeer:
	var ip := addr
	var port := PORT
	if ":" in addr:
		ip = addr.get_slice(":", 0)
		port = addr.get_slice(":", 1).to_int()
	var p := ENetMultiplayerPeer.new()
	return p if p.create_client(ip, port) == OK else null

# ---------- хост / подключение / выход ----------
func host(port := 0) -> bool:
	if port <= 0:
		port = cli_port if cli_port > 0 else PORT
	leave(mode == "steam")      # лобби Steam уже создано — не бросаем его
	var p := _make_host_peer(port)
	if p == null:
		return false
	multiplayer.multiplayer_peer = p
	active = true
	is_host = true
	world_seed = _continue_seed_cli() if _continue_seed_cli() > 0 else (continue_seed if continue_seed > 0 else preload("res://scripts/terrain.gd").new_seed())
	continue_seed = 0
	roster = {1: {"name": my_name, "look": my_look}}
	order = [1]
	in_game = false
	if mode == "ip":
		_open_port(port)
	else:
		address = "Steam: приглашай друзей через Steam"
	roster_changed.emit()
	return true

## Проверка без кликов: --host --continue [--savefile=путь] — зерно берётся из сохранения.
func _continue_seed_cli() -> int:
	var args := OS.get_cmdline_user_args()
	if "--continue" not in args:
		return 0
	for a in args:
		if a.begins_with("--savefile="):
			SaveGame.path = a.substr(11)
	return int(SaveGame.read().get("seed", 0))

func join(addr: String) -> bool:
	leave()
	var p := _make_client_peer(addr.strip_edges())
	if p == null:
		join_failed.emit("Неверный адрес")
		return false
	multiplayer.multiplayer_peer = p
	active = true
	is_host = false
	in_game = false
	return true

func leave(keep_lobby := false) -> void:
	if multiplayer.multiplayer_peer != null and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = null
	active = false
	is_host = false
	in_game = false
	roster = {}
	order = []
	address = ""
	_close_port()
	if not keep_lobby:
		if steam_lobby != 0 and _st != null:
			_st.call("leaveLobby", steam_lobby)
		steam_lobby = 0
		_join_lobby = 0

func _fail(msg: String) -> void:
	_join_lobby = 0
	leave()
	join_failed.emit(msg)

## Загрузка игры надолго замораживает кадры — связь не должна из-за этого рваться (только ENet).
func _tune_peer(id: int) -> void:
	var mp := multiplayer.multiplayer_peer
	if mp is ENetMultiplayerPeer:
		var pp: ENetPacketPeer = (mp as ENetMultiplayerPeer).get_peer(id)
		if pp != null:
			pp.set_timeout(64, 40000, 90000)

func _on_connected() -> void:
	_tune_peer(1)
	_hello.rpc_id(1, my_name, my_look)

func _on_server_lost() -> void:
	print("[сеть] связь с хостом потеряна (в игре: ", in_game, ")")
	var was := in_game
	leave()
	host_lost.emit("Хост вышел из игры. Возвращаемся в меню" if was else "Хост закрыл игру")

func _on_peer_connected(id: int) -> void:
	if not is_host:
		return
	_tune_peer(id)
	if in_game:
		_refuse.rpc_id(id, "Игра уже идёт, зайти можно только до начала")
	elif order.size() >= max_players:
		_refuse.rpc_id(id, "Игра заполнена (максимум %d игрока)" % max_players)
	else:
		return
	get_tree().create_timer(0.5).timeout.connect(func() -> void:
		if active and multiplayer.multiplayer_peer != null and id in multiplayer.get_peers():
			multiplayer.multiplayer_peer.disconnect_peer(id))

func _on_peer_disconnected(id: int) -> void:
	if not roster.has(id):
		return
	roster.erase(id)
	order.erase(id)
	peer_left.emit(id)
	roster_changed.emit()
	if is_host:
		_roster.rpc(roster, order, world_seed)

@rpc("authority", "reliable")
func _refuse(msg: String) -> void:
	_fail(msg)

@rpc("any_peer", "reliable")
func _hello(pname: String, look: Dictionary) -> void:
	if not is_host:
		return
	var id := multiplayer.get_remote_sender_id()
	if order.size() >= max_players or in_game or roster.has(id):
		return
	roster[id] = {"name": _unique(pname.strip_edges().left(16)), "look": look}
	order.append(id)
	_roster.rpc(roster, order, world_seed)
	roster_changed.emit()

## Свой внешний вид поменялся (зеркало в лобби) — сказать всем.
func set_look(look: Dictionary) -> void:
	my_look = look.duplicate()
	if not active:
		return
	if is_host:
		_take_look(1, my_look)
	else:
		_look_up.rpc_id(1, my_look)

@rpc("any_peer", "reliable")
func _look_up(look: Dictionary) -> void:
	if is_host:
		_take_look(multiplayer.get_remote_sender_id(), look)

func _take_look(id: int, look: Dictionary) -> void:
	if not roster.has(id):
		return
	roster[id]["look"] = look
	_roster.rpc(roster, order, world_seed)
	roster_changed.emit()

func _unique(n: String) -> String:
	if n == "":
		n = "Игрок"
	var taken := roster.values().map(func(r: Dictionary) -> String: return r.name)
	var out := n
	var k := 2
	while out in taken:
		out = "%s %d" % [n, k]
		k += 1
	return out

@rpc("authority", "reliable", "call_remote")
func _roster(r: Dictionary, o: Array, sd: int) -> void:
	var first := roster.is_empty()
	roster = r
	order = o
	world_seed = sd
	roster_changed.emit()
	if first:
		join_ok.emit()

## Хост: дверь открыта — все грузят игру.
func start_game() -> void:
	if not is_host or in_game:
		return
	in_game = true
	_start.rpc(world_seed, SaveGame.pending.get("seed", -1) == world_seed)

@rpc("authority", "reliable", "call_local")
func _start(sd: int, cont := false) -> void:
	in_game = true
	continued = cont
	game_start.emit(sd)

# ---------- сообщения игры ----------
## Своя поза для всех остальных (часто, можно терять).
func send_state(data: Array) -> void:
	if active and order.size() > 1:
		_state.rpc(data)

@rpc("any_peer", "unreliable_ordered", "call_remote")
func _state(data: Array) -> void:
	state_in.emit(multiplayer.get_remote_sender_id(), data)

## Событие: to = 0 — всем, иначе одному пиру (1 — хосту).
func send_event(kind: String, data: Variant = null, to := 0) -> void:
	if not active:
		return
	if to == 0:
		_event.rpc(kind, data)
	else:
		_event.rpc_id(to, kind, data)

@rpc("any_peer", "reliable", "call_remote")
func _event(kind: String, data: Variant) -> void:
	event_in.emit(multiplayer.get_remote_sender_id(), kind, data)

## Быстрые мобы и прочее от хоста: можно терять.
func send_fast(kind: String, data: Variant) -> void:
	if active and order.size() > 1:
		_fast.rpc(kind, data)

@rpc("any_peer", "unreliable_ordered", "call_remote")
func _fast(kind: String, data: Variant) -> void:
	event_in.emit(multiplayer.get_remote_sender_id(), kind, data)

## Голос: кусок звука (см. voice.gd). Отдельный канал 1 и «unreliable»: не мешает state и надёжным событиям.
## Клиент клиенту идёт через хоста (ENet relay), так же как state.
func send_voice(data: PackedByteArray) -> void:
	if active and order.size() > 1:
		_voice.rpc(data)

@rpc("any_peer", "call_remote", "unreliable", 1)
func _voice(data: PackedByteArray) -> void:
	voice_in.emit(multiplayer.get_remote_sender_id(), data)

# ---------- Steam: лобби, приглашения, вход друга ----------
func _steam_start() -> void:
	steam_msg = "Steam не найден (нет расширения GodotSteam)"
	if "--nosteam" in OS.get_cmdline_user_args() or not ClassDB.class_exists("SteamMultiplayerPeer") or not Engine.has_singleton("Steam"):
		return
	var st := Engine.get_singleton("Steam")
	OS.set_environment("SteamAppId", str(STEAM_APP_ID))
	OS.set_environment("SteamGameId", str(STEAM_APP_ID))
	var r: Variant = st.call("steamInitEx")
	var status := -1
	if r is Dictionary:
		status = int((r as Dictionary).get("status", -1))
		print("[steam] инициализация: ", (r as Dictionary).get("verbal", r))
	if status != 0:
		steam_msg = "Steam не запущен: открой Steam и перезапусти игру"
		return
	_st = st
	steam_ok = true
	steam_msg = ""
	var me := str(st.call("getPersonaName"))
	print("[steam] вошёл как ", me)
	st.call("initRelayNetworkAccess")
	st.connect("lobby_created", _on_lobby_created)
	st.connect("lobby_joined", _on_lobby_joined)
	st.connect("lobby_match_list", _on_lobby_list)
	for sg in ["join_requested", "lobby_join_requested"]:
		if st.has_signal(sg):
			st.connect(sg, _on_steam_join_req)
	# запуск по «Присоединиться к игре»: Steam добавляет +connect_lobby <id>
	var ca := OS.get_cmdline_args()
	var i := ca.find("+connect_lobby")
	if i >= 0 and i + 1 < ca.size():
		pending_lobby = ca[i + 1].to_int()

func steam_name() -> String:
	return str(_st.call("getPersonaName")).left(16) if _st != null else "Игрок"

## Хост: создать лобби «только друзья» (до 4) и открыть Steam-хост. Вернёт false и steam_msg при неудаче.
func host_steam() -> bool:
	if not steam_ok:
		return false
	leave()
	mode = "steam"
	my_name = steam_name()
	_lobby_wait = true
	_st.call("createLobby", 1, max_players)    # 1 = только друзья
	get_tree().create_timer(12.0).timeout.connect(func() -> void:
		if _lobby_wait:
			_lobby_made.emit(false))
	var ok: bool = await _lobby_made
	_lobby_wait = false
	if not ok:
		steam_msg = steam_msg if steam_msg != "" else "Steam не создал лобби. Проверь, что Steam онлайн"
		leave()
		return false
	if not host():
		steam_msg = "Не получилось открыть Steam-сеть"
		leave()
		return false
	return true

func _on_lobby_created(res: int = 0, lobby_id: int = 0) -> void:
	if not _lobby_wait:
		return
	if res != 1:
		steam_msg = "Steam не создал лобби (код %d)" % res
		_lobby_made.emit(false)
		return
	steam_lobby = lobby_id
	_st.call("setLobbyData", lobby_id, "korova", STEAM_TAG)
	_st.call("setLobbyData", lobby_id, "host", my_name)
	_st.call("setLobbyJoinable", lobby_id, true)
	print("[steam] лобби создано: ", lobby_id)
	_lobby_made.emit(true)

## Друг приглашает: Steam overlay со списком друзей.
func steam_invite() -> void:
	if _st != null and steam_lobby != 0:
		_st.call("activateGameOverlayInviteDialog", steam_lobby)

## Клиент: зайти в лобби по id (приглашение, список, +connect_lobby).
func join_steam(lobby_id: int) -> bool:
	if not steam_ok or lobby_id <= 0:
		join_failed.emit(steam_msg if steam_msg != "" else "Неверное лобби Steam")
		return false
	leave()
	mode = "steam"
	my_name = steam_name()
	_join_lobby = lobby_id
	_st.call("joinLobby", lobby_id)
	return true

func _on_lobby_joined(lobby_id: int = 0, _perm: int = 0, _locked: bool = false, response: int = 0) -> void:
	if lobby_id != _join_lobby or _join_lobby == 0:
		return
	_join_lobby = 0
	if response != 1:
		_st.call("leaveLobby", lobby_id)
		join_failed.emit("Игра заполнена (максимум %d игрока)" % MAX_PLAYERS if response == 2 else "Не удалось зайти в лобби Steam (код %d)" % response)
		return
	if str(_st.call("getLobbyData", lobby_id, "korova")) != STEAM_TAG:
		_st.call("leaveLobby", lobby_id)
		join_failed.emit("Это лобби другой игры или другой версии")
		return
	steam_lobby = lobby_id
	var owner_id: int = int(_st.call("getLobbyOwner", lobby_id))
	var sp: MultiplayerPeer = ClassDB.instantiate("SteamMultiplayerPeer")
	if sp == null or sp.call("create_client", owner_id, 0) != OK:
		_fail("Не получилось подключиться к хосту через Steam")
		return
	multiplayer.multiplayer_peer = sp
	active = true
	is_host = false
	in_game = false

func _on_steam_join_req(lobby_id: int = 0, _friend: Variant = null) -> void:
	if active:
		return
	steam_join_requested.emit(lobby_id)

## Лобби друзей с меткой korova (ответ — сигналом steam_lobbies).
func steam_find_lobbies() -> void:
	if _st == null:
		return
	_st.call("addRequestLobbyListStringFilter", "korova", STEAM_TAG, 0)
	_st.call("addRequestLobbyListDistanceFilter", 3)   # во всём мире (друзья могут быть далеко)
	_st.call("requestLobbyList")

func _on_lobby_list(lobbies: Array = []) -> void:
	var out := []
	for id in lobbies:
		out.append({"id": int(id), "host": str(_st.call("getLobbyData", id, "host")), "n": int(_st.call("getNumLobbyMembers", id))})
	steam_lobbies.emit(out)

# ---------- адрес для друзей (временно: UPnP и IP; в Steam не нужно) ----------
func local_ip() -> String:
	for a in IP.get_local_addresses():
		if a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254."):
			return a
	return "127.0.0.1"

func _open_port(port: int) -> void:
	_upnp_port = port
	address = "%s:%d (в локальной сети)" % [local_ip(), port]
	if "--noupnp" in OS.get_cmdline_user_args():
		upnp_done.emit(false, "", "UPnP выключен")
		return
	_upnp_thread = Thread.new()
	_upnp_thread.start(_upnp_work.bind(port))

func _upnp_work(port: int) -> void:
	var up := UPNP.new()
	var ok := false
	var ip := ""
	var msg := "Роутер не ответил (UPnP). Друзьям из другой сети нужно открыть порт %d вручную" % port
	if up.discover(1500, 2, "") == UPNP.UPNP_RESULT_SUCCESS:
		var gw := up.get_gateway()
		if gw != null and gw.is_valid_gateway():
			if up.add_port_mapping(port, port, "Moo Mountain", "UDP") == UPNP.UPNP_RESULT_SUCCESS:
				ip = up.query_external_address()
				ok = ip != ""
				msg = "Порт открыт"
	_upnp_finished.call_deferred(ok, ip, msg, port)

func _upnp_finished(ok: bool, ip: String, msg: String, port: int) -> void:
	if _upnp_thread != null:
		_upnp_thread.wait_to_finish()
		_upnp_thread = null
	if not is_host:
		return
	address = "%s:%d" % [ip, port] if ok else "%s:%d (в локальной сети)" % [local_ip(), port]
	upnp_done.emit(ok, ip, msg)

func _close_port() -> void:
	if _upnp_port == 0:
		return
	var port := _upnp_port
	_upnp_port = 0
	var t := Thread.new()
	t.start(func() -> void:
		var up := UPNP.new()
		if up.discover(800, 2, "") == UPNP.UPNP_RESULT_SUCCESS:
			up.delete_port_mapping(port, "UDP"))
	_reap.call_deferred(t)

func _reap(t: Thread) -> void:
	while t.is_alive():
		await get_tree().process_frame
	t.wait_to_finish()

## Только для проверок (--mpshots=папка, --quitafter=секунды).
func _process(delta: float) -> void:
	if _st != null:
		_st.call("run_callbacks")
	if _shot_dir == "" and _quit_at <= 0.0:
		return
	_shot_t += delta
	if _shot_dir != "" and _shot_t >= 5.0 * (_shot_n + 1):
		_shot_n += 1
		DirAccess.make_dir_recursive_absolute(_shot_dir)
		get_viewport().get_texture().get_image().save_png("%s/%s_%02d.png" % [_shot_dir, my_name, _shot_n])
	if _quit_at > 0.0 and _shot_t >= _quit_at:
		get_tree().quit()
