extends RefCounted
## Настройки игрока: хранятся в user://settings.cfg. Подключать через preload (не autoload).

const PATH := "user://settings.cfg"

## Где лежат настройки. Проверочный запуск с --cfg=ИМЯ пишет в user://ИМЯ.cfg (не в настоящий файл игрока).
static func path() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--cfg="):
			return "user://%s.cfg" % a.trim_prefix("--cfg=")
	return PATH

## Проверочные запуски (любые --ключи) настройки игрока не трогают — кроме своего файла --cfg=.
static func can_save() -> bool:
	var args := OS.get_cmdline_user_args()
	return args.is_empty() or path() != PATH
const SCALES := [0.5, 0.67, 1.0]          # чёткость картинки: быстрая, обычная, красивая
const MAX_ROWS := [720.0, 960.0, 4000.0]  # и не больше стольких строк (на больших экранах)
const SUN_MAP := [2048, 3072, 4096]        # подробность теней от солнца
const SUN_FAR := [65.0, 110.0, 110.0]      # как далеко видно тени, м
const GRASS_R := [55.0, 95.0, 95.0]        # как далеко растёт трава, м
const SNOW_N := [4000, 12000, 12000]       # снежинок вокруг камеры
const DRIFT_N := [250, 700, 700]           # позёмки
const LOD := [3.0, 1.0, 1.0]               # как рано дальние вещи становятся проще (больше — раньше)

static var master := 1.0                   # громкость всего, 0..1
static var music := 1.0                    # громкость музыки, 0..1
static var sfx := 1.0                      # звуки природы, шаги, эффекты, 0..1
static var voice := 1.0                    # голоса друзей (голосовой чат), 0..1
static var show_fps := false               # число кадров в углу экрана
static var mouse := 1.0                    # чувствительность мыши, 1 — как было всегда
static var fullscreen := false
static var quality := 1
static var skin := 0                       # цвет кожи: номер в outfit.gd
static var jacket := 0                     # куртка, глаза, рот — номера оттуда же
static var eyes := 0
static var mouth := 0
static var hat := 0                       # что на голове: номер в outfit.gd HATS
static var loaded := false

static func load_file() -> void:
	if loaded:
		return
	loaded = true
	var c := ConfigFile.new()
	if c.load(path()) != OK:
		return
	master = clampf(c.get_value("sound", "master", 1.0), 0.0, 1.0)
	music = clampf(c.get_value("sound", "music", 1.0), 0.0, 1.0)
	sfx = clampf(c.get_value("sound", "sfx", 1.0), 0.0, 1.0)
	voice = clampf(c.get_value("sound", "voice", 1.0), 0.0, 1.0)
	show_fps = c.get_value("video", "show_fps", false)
	mouse = clampf(c.get_value("control", "mouse", 1.0), 0.3, 2.5)
	fullscreen = c.get_value("video", "fullscreen", false)
	quality = clampi(c.get_value("video", "quality", 1), 0, SCALES.size() - 1)
	skin = maxi(int(c.get_value("look", "skin", 0)), 0)
	jacket = maxi(int(c.get_value("look", "jacket", 0)), 0)
	eyes = maxi(int(c.get_value("look", "eyes", 0)), 0)
	mouth = maxi(int(c.get_value("look", "mouth", 0)), 0)
	hat = maxi(int(c.get_value("look", "hat", 0)), 0)

## Внешность: 0 — кожа, 1 — куртка, 2 — глаза, 3 — рот, 4 — на голове.
static func set_look(what: int, i: int) -> void:
	match what:
		0: skin = i
		1: jacket = i
		2: eyes = i
		3: mouth = i
		4: hat = i

static func save_file() -> void:
	if not can_save():
		return          # проверочные запуски (любые --ключи) настройки игрока не трогают
	var c := ConfigFile.new()
	c.load(path())  # не теряем секцию [keys] (её пишет scripts/keys.gd)
	c.set_value("sound", "master", master)
	c.set_value("sound", "music", music)
	c.set_value("sound", "sfx", sfx)
	c.set_value("sound", "voice", voice)
	c.set_value("video", "show_fps", show_fps)
	c.set_value("control", "mouse", mouse)
	c.set_value("video", "fullscreen", fullscreen)
	c.set_value("video", "quality", quality)
	c.set_value("look", "skin", skin)
	c.set_value("look", "jacket", jacket)
	c.set_value("look", "eyes", eyes)
	c.set_value("look", "mouth", mouth)
	c.set_value("look", "hat", hat)
	c.save(path())

## Свои шины: музыку, звуки и голоса друзей можно убавить отдельно (все идут в Master).
## Плеер без своей шины (bus = Master) сам переезжает на Sfx — см. hook().
const BUSES := ["Music", "Sfx", "Voice"]

static func ensure_bus() -> void:
	for b in BUSES:
		if AudioServer.get_bus_index(b) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, b)
			AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")

static var _hooked := false

## Один раз на всю игру: каждый новый плеер, оставленный на Master, уходит на шину звуков.
static func hook(tree: SceneTree) -> void:
	ensure_bus()
	if _hooked:
		return
	_hooked = true
	tree.node_added.connect(func(n: Node) -> void:
		if (n is AudioStreamPlayer or n is AudioStreamPlayer3D or n is AudioStreamPlayer2D) and n.bus == &"Master":
			n.bus = &"Sfx")

static func apply_sound() -> void:
	ensure_bus()
	for p in [["Master", master], ["Music", music], ["Sfx", sfx], ["Voice", voice]]:
		var i := AudioServer.get_bus_index(p[0])
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(p[1], 0.0001)))
		AudioServer.set_bus_mute(i, p[1] <= 0.001)

static func scale_for(root: Window) -> float:
	return minf(SCALES[quality], MAX_ROWS[quality] / maxf(1.0, root.size.y))

static func apply_video(root: Window) -> void:
	root.scaling_3d_scale = scale_for(root)
	# края: быстрая — FXAA, обычная — SMAA, красивая — MSAA (дорогая для видеокарты)
	root.msaa_3d = Viewport.MSAA_2X if quality == 2 else Viewport.MSAA_DISABLED
	root.screen_space_aa = [Viewport.SCREEN_SPACE_AA_FXAA, Viewport.SCREEN_SPACE_AA_SMAA, Viewport.SCREEN_SPACE_AA_DISABLED][quality]
	RenderingServer.directional_shadow_atlas_set_size(SUN_MAP[quality], true)
	# быстрая: жёсткие края теней (дешевле), дальние вещи раньше упрощаются
	var sq := RenderingServer.SHADOW_QUALITY_HARD if quality == 0 else RenderingServer.SHADOW_QUALITY_SOFT_LOW
	RenderingServer.directional_soft_shadow_filter_set_quality(sq)
	RenderingServer.positional_soft_shadow_filter_set_quality(sq)
	root.mesh_lod_threshold = LOD[quality]
	var now := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	if now != fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)

## Графика поменялась посреди игры: окно, а ещё небо/снег/трава/автоподстройка (группа «quality»).
static func apply_quality(root: Window) -> void:
	apply_video(root)
	root.get_tree().call_group("quality", "apply_quality")
