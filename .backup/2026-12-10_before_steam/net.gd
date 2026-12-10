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

const SaveGame := preload("res://scripts/save_game.gd")
const MAX_PLAYERS := 4
const PORT := 24680

var active := false            # идёт сетевая игра (хост или клиент)
var is_host := false
var my_name := "Игрок"
var my_look := {}              # внешний вид (outfit.gd → hero.wear)
var roster := {}               # id пира → {"name": String, "look": Dictionary}
var order := []                # id по порядку входа (первый — хост): места в лобби
var world_seed := 0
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
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(func() -> void: _fail("Не удалось подключиться"))
	multiplayer.server_disconnected.connect(_on_server_lost)

func cli_wanted() -> bool:
	return cli_host or cli_join != ""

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
	leave()
	var p := _make_host_peer(port)
	if p == null:
		return false
	multiplayer.multiplayer_peer = p
	active = true
	is_host = true
	world_seed = _continue_seed_cli() if _continue_seed_cli() > 0 else (continue_seed if continue_seed > 0 else randi_range(1, 999999))
	continue_seed = 0
	roster = {1: {"name": my_name, "look": my_look}}
	order = [1]
	in_game = false
	_open_port(port)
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

func leave() -> void:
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

func _fail(msg: String) -> void:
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
	_start.rpc(world_seed)

@rpc("authority", "reliable", "call_local")
func _start(sd: int) -> void:
	in_game = true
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
	if _shot_dir == "" and _quit_at <= 0.0:
		return
	_shot_t += delta
	if _shot_dir != "" and _shot_t >= 5.0 * (_shot_n + 1):
		_shot_n += 1
		DirAccess.make_dir_recursive_absolute(_shot_dir)
		get_viewport().get_texture().get_image().save_png("%s/%s_%02d.png" % [_shot_dir, my_name, _shot_n])
	if _quit_at > 0.0 and _shot_t >= _quit_at:
		get_tree().quit()
