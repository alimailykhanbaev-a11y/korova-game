extends RefCounted
## Настройки игрока: хранятся в user://settings.cfg. Подключать через preload (не autoload).

const PATH := "user://settings.cfg"
const SCALES := [0.5, 0.67, 1.0]          # чёткость картинки: быстрая, обычная, красивая
const MAX_ROWS := [720.0, 960.0, 4000.0]  # и не больше стольких строк (на больших экранах)
const SUN_MAP := [2048, 3072, 4096]        # подробность теней от солнца
const SUN_FAR := [65.0, 110.0, 110.0]      # как далеко видно тени, м
const GRASS_R := [55.0, 95.0, 95.0]        # как далеко растёт трава, м

static var master := 1.0                   # громкость всего, 0..1
static var music := 1.0                    # громкость музыки, 0..1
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
	if c.load(PATH) != OK:
		return
	master = clampf(c.get_value("sound", "master", 1.0), 0.0, 1.0)
	music = clampf(c.get_value("sound", "music", 1.0), 0.0, 1.0)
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
	var c := ConfigFile.new()
	c.set_value("sound", "master", master)
	c.set_value("sound", "music", music)
	c.set_value("control", "mouse", mouse)
	c.set_value("video", "fullscreen", fullscreen)
	c.set_value("video", "quality", quality)
	c.set_value("look", "skin", skin)
	c.set_value("look", "jacket", jacket)
	c.set_value("look", "eyes", eyes)
	c.set_value("look", "mouth", mouth)
	c.set_value("look", "hat", hat)
	c.save(PATH)

## Отдельная шина, чтобы музыку можно было убавить отдельно от природы.
static func ensure_bus() -> void:
	if AudioServer.get_bus_index("Music") < 0:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, "Music")
		AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")

static func apply_sound() -> void:
	ensure_bus()
	for p in [["Master", master], ["Music", music]]:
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
	var now := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	if now != fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
