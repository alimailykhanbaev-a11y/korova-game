extends RefCounted
## Сохранение у костра: одна игра, user://save.dat. Пишет и читает main.gd; меню предлагает «Продолжить».
## Погибли все — сохранение стирается. Подключать через preload.

const PATH := "user://save.dat"
const NET_PATH := "user://save_net.dat"   # сетевая игра сохраняется отдельно от одиночной
const VERSION := 1

static var pending := {}       # что продолжить (задаёт меню, забирает main.gd)
static var path := PATH        # проверки пишут в свой файл, чтобы не трогать игру пользователя

static func exists() -> bool:
	return not read().is_empty()

static func read() -> Dictionary:
	if path == "" or not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var d: Variant = f.get_var()
	f.close()
	if d is Dictionary and d.get("version", 0) == VERSION and d.has("seed") and d.has("hero"):
		return d
	return {}

## Сначала в новый файл, потом на место старого: выключат посреди записи — прежнее сохранение цело.
static func write(d: Dictionary) -> void:
	d["version"] = VERSION
	var f := FileAccess.open(path + ".new", FileAccess.WRITE)
	if f == null:
		push_warning("Не могу сохранить игру")
		return
	f.store_var(d)
	f.close()
	DirAccess.rename_absolute(path + ".new", path)

static func erase() -> void:
	if path == "":
		return
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
