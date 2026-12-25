extends Node3D
## Собирает мир: небо, свет, гору, героя, корову и лагерь у деревни.

const Terrain := preload("res://scripts/terrain.gd")
const Hero := preload("res://scripts/hero.gd")
const Traps := preload("res://scripts/traps.gd")
const Atmosphere := preload("res://scripts/atmosphere.gd")
const Grass := preload("res://scripts/grass.gd")
const Outskirts := preload("res://scripts/outskirts.gd")
const Summit := preload("res://scripts/summit.gd")
const Brazier := preload("res://scripts/brazier.gd")
const BrazierArrow := preload("res://scripts/brazier_arrow.gd")
const Fuel := preload("res://scripts/fuel.gd")
const Berries := preload("res://scripts/berries.gd")
const Bunnies := preload("res://scripts/bunnies.gd")
const Loot := preload("res://scripts/loot.gd")
const HudBuffs := preload("res://scripts/hud_buffs.gd")
const Survival := preload("res://scripts/survival.gd")
const Hazards := preload("res://scripts/hazards.gd")
const WerDeer := preload("res://scripts/werdeer.gd")
const Squirrel := preload("res://scripts/squirrel.gd")
const Chunks := preload("res://scripts/chunks.gd")
const Yeti := preload("res://scripts/yeti.gd")
const Goat := preload("res://scripts/goat.gd")
const Guard := preload("res://scripts/guard.gd")
const Cave := preload("res://scripts/cave.gd")
const EntryScene := preload("res://scripts/entry_scene.gd")
const IceScene := preload("res://scripts/ice_scene.gd")
const Locations := preload("res://scripts/locations.gd")
const Camp := preload("res://scripts/camp.gd")
const Signs := preload("res://scripts/signs.gd")   # знаки-картинки у входа в локацию
const Ruin := preload("res://scripts/ruin.gd")
const HotSpring := preload("res://scripts/hot_spring.gd")
const WindGust := preload("res://scripts/wind_gust.gd")
const Save := preload("res://scripts/save_game.gd")
const Spectator := preload("res://scripts/spectator.gd")
const DownScreen := preload("res://scripts/down_screen.gd")
const Prep := preload("res://scripts/world_prep.gd")
const LoadScreen := preload("res://scripts/load_screen.gd")
const Cabin := preload("res://scripts/cabin.gd")
const Pen := preload("res://scripts/pen.gd")
const NetGame := preload("res://scripts/net_game.gd")
const NetItems := preload("res://scripts/net_items.gd")
const PauseMenu := preload("res://scripts/pause_menu.gd")
const TripLog := preload("res://scripts/trip_log.gd")
const TripScreen := preload("res://scripts/trip_screen.gd")
const Keys := preload("res://scripts/keys.gd")
var pause: PauseMenu            # меню паузы на Esc
var netitems: Node              # общие вещи, сон, сохранение по сети (net_items.gd)
var penguins: Node3D            # пингвины на ледяных склонах (penguins.gd)
var fog_voice: Node             # ложный голос тумана (scripts/fog_voice.gd)
var netgame: Node               # сеть в игре (только по сети)

# ---------- локации ----------
## Гора одна, без экранов загрузки: ледяные стены (terrain.WALLS) делят её на локации.
const LEVEL_NAMES := ["Подножие", "Снежный лес", "Царство льда", "Крутые скалы"]
var locations: Node3D
var cave: Node3D              # пещера в горе 6 (пока открыто Подножие)
var caves := []               # все пещеры (0 — в горе, 1 — ледяная у стены)
var level := 0                # в какой локации герой (назад пути нет)
const PlaceTitle := preload("res://scripts/place_title.gd")
var place_title: PlaceTitle     # название места при входе

var terrain: Node3D
var hero: CharacterBody3D
var atmo: Node3D
var gust: Node3D               # порывы ветра на Крутых скалах (scripts/wind_gust.gd)
const HudClock := preload("res://scripts/hud_clock.gd")
var clock: HudClock
var arg_hour := -1.0
var arg_weather := -1
var shot_path := ""
var shot_view := "back"
var frames := 0
var arg_pos := Vector2.INF
var arg_yaw := INF
var arg_pitch := INF
var arg_climb := 0.0
var shot_frames := 150
var spawn_pos := Vector3.ZERO
var brazier: Node3D
var survival: Node
var hazards: Node3D
var aval_cam: Camera3D
var fuel: Node3D
var berries: Node3D
var bunnies: Node3D            # зайчики Снежного леса (scripts/bunnies.gd)
var snow: Node3D              # снежки: лепить, бросать, снег на экране (scripts/snowballs.gd)
var traps: Node3D             # капканы охотников в Снежном лесу (scripts/traps.gd)
var loot: Node3D
var photo: Node                   # фотоаппарат: снимки, видоискатель, селфи (scripts/photo_camera.gd)
var book: CanvasLayer             # записки путника — книжка с подсказками (scripts/hint_book.gd)
var hud_buffs: Control
var arg_lit := false
var arg_warmth := -1.0
var arg_food := -1.0

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			shot_path = a.substr(7)
		if a.begins_with("--view="):
			shot_view = a.substr(7)
		if a.begins_with("--hour="):
			arg_hour = a.substr(7).to_float()
		if a.begins_with("--pos="):
			var xz := a.substr(6).split(",")
			arg_pos = Vector2(xz[0].to_float(), xz[1].to_float())
		if a.begins_with("--pitch="):
			arg_pitch = a.substr(8).to_float()
		if a.begins_with("--climb="):
			arg_climb = a.substr(8).to_float()
		if a.begins_with("--frames="):
			shot_frames = a.substr(9).to_int()
		if a.begins_with("--yaw="):
			arg_yaw = a.substr(6).to_float()
		if a == "--lit":
			arg_lit = true
		if a.begins_with("--warmth="):
			arg_warmth = a.substr(9).to_float()
		if a.begins_with("--food="):
			arg_food = a.substr(7).to_float()
		if a.begins_with("--weather="):
			arg_weather = ["clear", "snow", "blizzard", "fog"].find(a.substr(10))
	atmo = Atmosphere.new()
	add_child(atmo)
	atmo.setup()
	_build_hud()
	pause = PauseMenu.new()          # Esc — пауза и настройки (scripts/pause_menu.gd)
	pause.main = self
	add_child(pause)
	trip = TripLog.new()
	trip.setup(self)
	add_child(trip)
	# каждая игра — новая гора; --seed=число повторяет прежнюю (в мультиплеере зерно задаёт хост)
	randomize()
	var sd: int = Terrain.new_seed()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			sd = a.substr(7).to_int()
		if a.begins_with("--savefile="):
			Save.path = a.substr(11)
		if a == "--continue":
			Save.pending = Save.read()
	# проверки игру пользователя не трогают
	if not OS.get_cmdline_user_args().is_empty() and Save.path == Save.PATH:
		Save.path = ""
	# вместе по сети: зерно задал хост; сохраняет и продолжает тоже хост (друзьям раздаёт net_items.gd)
	if Net.active:
		sd = Net.world_seed
		if not Net.is_host:
			Save.path = ""
		elif Save.path == Save.PATH:
			Save.path = Save.NET_PATH
		if not Net.is_host or Save.pending.get("seed", -1) != Net.world_seed:
			Save.pending = {}
	# продолжаем сохранённую игру — гора та же
	var saved: Dictionary = Save.pending
	Save.pending = {}
	if Net.active and Net.is_host:
		Net.loaded_save = saved
	if not saved.is_empty():
		sd = saved.seed
	# мир уже построен, пока игрок был в меню (scripts/world_prep.gd)
	var prep := get_tree().root.get_node_or_null("WorldPrep")
	if prep != null and prep.terrain.built >= 1.0 and (saved.is_empty() or prep.terrain.world_seed == sd):
		terrain = prep.take()
		sd = terrain.world_seed
		add_child(terrain)
	else:
		terrain = Terrain.new()
		terrain.set_seed(sd)
		add_child(terrain)
		terrain.build()
	print("зерно мира: ", sd, ", порядок: ", terrain.order.map(func(b: int) -> String: return LEVEL_NAMES[b]))
	var sp: Vector3 = terrain.spawn_point()

	hero = Hero.new()
	emote_wheel.hero = hero
	add_child(hero)
	hero.global_position = sp + Vector3(0, 0.5, 0)
	if Net.active:       # каждый на своём месте у крыльца
		var sl := Net.slot_of(Net.my_id())
		var q := hero.global_position + Vector3([0.0, 1.8, -1.8, 3.4][sl], 0, 0)
		hero.global_position = Vector3(q.x, terrain.height_at(q.x, q.z) + 0.5, q.z)
	spawn_pos = hero.global_position
	var outskirts := Outskirts.new()
	add_child(outskirts)
	outskirts.setup(terrain, atmo)
	hero.no_grip = terrain.no_grip
	hero.terrain = terrain

	# Корова ушла из деревни: на последней карте сидит в избушке на вершине и пьёт чай
	# (избушка ставится, когда загрузится последняя локация)
	var camp_fire := sp + Vector3(-4.6, 0, -2.2)
	var fire_points := [camp_fire]
	atmo.follow = hero.camera
	var grass := Grass.new()
	add_child(grass)
	grass.setup(terrain, hero.camera)
	# светлячки в Снежном лесу: ночью там иначе совсем темно
	var flies := Fireflies.new()
	add_child(flies)
	flies.setup(terrain, atmo, hero.camera)
	if arg_hour >= 0.0:
		atmo.hour = arg_hour
	if arg_weather >= 0:
		atmo.auto_weather = false
		atmo.set_weather(arg_weather, true)
	# избушка, из которой все вышли (внутри неё — лобби, scripts/lobby.gd); обратно не зайти
	var cabin := Cabin.new()
	add_child(cabin)
	cabin.setup(false)
	cabin.atmo = atmo
	cabin.position = sp + Vector3(terrain.CABIN.x, 0, terrain.CABIN.y)
	outskirts._smoke(cabin.position + cabin.chimney_top())
	# загон сбоку от избушки (калитка открыта — корова ушла)
	pen = Pen.new()
	add_child(pen)
	pen.position = sp + Vector3(terrain.PEN.x, 0, terrain.PEN.y)
	pen.setup(terrain, true)
	cabin_node = cabin
	camp_fire.y = terrain.height_at(camp_fire.x, camp_fire.z)
	camp = Camp.new()
	add_child(camp)
	camp.setup(camp_fire, 1.0, false)

	# жаровня — одна на всю игру, сначала она у нашего героя
	brazier = Brazier.new()
	add_child(brazier)
	atmo.fog_fx.setup(terrain, brazier)
	fog_voice = preload("res://scripts/fog_voice.gd").new()
	add_child(fog_voice)
	fog_voice.setup(self)
	atmo.in_forest_cb = func() -> bool:
		return is_instance_valid(hero) and terrain.location_at(hero.global_position.x, hero.global_position.z) > 0
	atmo.any_forest_cb = func() -> bool:
		if chunks == null:
			return false
		for h in chunks.heroes:
			if is_instance_valid(h) and terrain.location_at(h.global_position.x, h.global_position.z) > 0:
				return true
		return false
	var _args := OS.get_cmdline_user_args()
	# новая игра: герой выходит с пустыми руками, жаровня и дрова ждут у костра
	var empty_start: bool = saved.is_empty() and not (Net.active and Net.continued) and (_args.is_empty() or "--intro" in _args or "--empty" in _args)
	brazier.setup(terrain, null if empty_start else hero)
	if empty_start:
		var bsp: Vector3 = camp.brazier_spot()
		bsp.y = terrain.height_at(bsp.x, bsp.z)
		brazier.landed(bsp)
	brazier.toast.connect(func(text: String, who: Node3D) -> void:
		if who == hero or who == null:
			_toast(text))
	hero.brazier = brazier
	# стрелочка к оставленной жаровне (под затемнением сна)
	var arrow := BrazierArrow.new()
	fade.get_parent().add_child(arrow)
	arrow.get_parent().move_child(arrow, 0)
	arrow.setup(hero, brazier)
	# тепло и инвентарь нашего героя
	survival = Survival.new()
	hero.add_child(survival)
	survival.setup(hero, atmo, brazier, sp.y, fire_points, 0 if empty_start else Survival.START_FUEL)
	survival.sleep_requested.connect(_on_sleep)
	survival.froze.connect(func(on: bool) -> void:
		hero.arms_frozen = on
		_toast("Замёрз! Руки не слушаются. Погрейся у жаровни или костра" if on else "Отогрелся, руки снова слушаются"))
	hero.survival = survival
	power.hero = hero
	# трещины с мостиками и лавины
	hazards = Hazards.new()
	add_child(hazards)
	hazards.setup(terrain, hero, atmo, survival)
	hazards.toast.connect(_toast)
	fuel = Fuel.new()
	add_child(fuel)
	fuel.setup(terrain, camp)
	survival.fuel = fuel
	# еда: ягоды на кустах
	berries = Berries.new()
	add_child(berries)
	survival.berries = berries
	# первая локация грузится сразу, остальные — когда до них дойдёшь
	locations = Locations.new()
	add_child(locations)
	locations.setup(terrain, [hero], fuel, hazards)
	locations.berries = berries
	# вещи-лут: пока — только для проверки, в начальном лагере
	loot = Loot.new()
	add_child(loot)
	loot.setup(terrain)
	loot.heroes = [hero]
	survival.screamed.connect(_on_bird_scream)
	survival.loot = loot
	_camp_gear(sp)
	photo = preload("res://scripts/photo_camera.gd").new()
	add_child(photo)
	photo.setup(self)
	book = preload("res://scripts/hint_book.gd").new()
	add_child(book)
	book.setup(self)
	locations.loot = loot
	traps = Traps.new()
	add_child(traps)
	traps.setup(self, terrain)
	locations.traps = traps
	bunnies = Bunnies.new()
	add_child(bunnies)
	bunnies.setup(self, terrain, fuel)
	locations.bunnies = bunnies
	snow = preload("res://scripts/snowballs.gd").new()      # снежки (20.12.2026)
	add_child(snow)
	snow.setup(self)
	# вещи раскиданы по всей карте: в каждой локации — когда она загрузится
	locations.loaded.connect(loot.scatter)
	for l in locations.state.size():
		if locations.state[l] == locations.READY:
			loot.scatter.call_deferred(l)
	# ряды всех вещей в лагере — только для проверочных запусков
	var testing := false
	for a: String in OS.get_cmdline_user_args():
		if a.ends_with("test"):
			testing = true
	if testing and OS.is_debug_build() and (saved.is_empty() or (saved.level == 0 and not saved.has("loot"))):
		loot.lay_for_test()
	locations.on_tile = func(t: int) -> void:
		if locations.current == 0:
			for ci in terrain.cave_list.size():
				var cpp: Vector3 = terrain.cave_list[ci][0]
				if t == terrain.tile_at(cpp.x, cpp.z):
					var cv := Cave.new()
					locations._root(0).add_child(cv)
					cv.setup(terrain, ci)
					caves.resize(maxi(caves.size(), ci + 1))
					caves[ci] = cv
					if ci == 0:
						cave = cv
					atmo.caves = caves
		# брошенные лагеря на пути (terrain.ruins, scripts/ruin.gd); сумки в них раскладывает loot.gd
		for u: Dictionary in terrain.ruins:
			if u.loc >= locations.current and t == terrain.tile_at(u.p.x, u.p.z):
				var rn := Ruin.new()
				locations._root(u.loc).add_child(rn)
				rn.setup(u)
		# горячие источники на Крутых скалах (terrain.springs, scripts/hot_spring.gd): рядом греют как костёр, в воде сильнее
		for sg: Dictionary in terrain.springs:
			if t == terrain.tile_at(sg.p.x, sg.p.z):
				var hs := HotSpring.new()
				locations._root(terrain.location_at(sg.p.x, sg.p.z)).add_child(hs)
				hs.setup(sg, terrain.SPRING_LIP)
				hs.hero = hero
				hs.survival = survival
				if not survival.fires.has(sg.p):
					survival.fires.append(sg.p)
		if t == terrain.tile_at(terrain.SUMMIT.x, terrain.SUMMIT.y):
			var summit := Summit.new()
			add_child(summit)
			summit.setup(terrain, atmo)
			atmo.make_cloud_sea(summit.base.y)
			survival.fires.append(summit.base + Vector3(0, 0, 4.0))
			_make_top()
	locations.on_kingdom = func() -> void:
		var kg: Node3D = locations.kingdom
		kg.hero = hero
		kg.survival = survival
		kg.brazier = brazier
		kg.fuel = fuel
		kg.toast.connect(_toast)
		kg.noise.connect(func(at: Vector3, r: float) -> void:
			for y in chunks.alive("yeti"):
				y.hear(at, r)
			if netgame != null and not Net.is_host:
				netgame.mobs.send_noise(at, r))      # йети у хоста
		brazier.kingdom = kg
		var pgm := Node3D.new()
		pgm.set_script(preload("res://scripts/penguins.gd"))
		add_child(pgm)
		pgm.setup(self, kg)
		penguins = pgm
		if netitems != null:
			kg.loot_cb = netitems.block_loot       # деревяшки глыбы — общие, кладёт хост
		hero.ladders = kg.ladders
	locations.sealed.connect(_on_sealed)
	locations.entered.connect(_on_entered)
	var portals := Node3D.new()
	portals.set_script(preload("res://scripts/portals.gd"))
	add_child(portals)
	portals.setup(self)
	locations.hold_seal = _scenes_on()
	_build_pass_hud()
	_spawn_deer(sp)
	gust = WindGust.new()       # порывы ветра на Крутых скалах (scripts/wind_gust.gd)
	add_child(gust)
	gust.setup(self)
	if Net.active:
		netgame = NetGame.new()
		add_child(netgame)
		netgame.setup(self)
		var nw := Node.new()
		nw.set_script(preload("res://scripts/net_world.gd"))
		add_child(nw)
		nw.setup(self)
		netitems = NetItems.new()
		add_child(netitems)
		netitems.setup(self)
	# олень и белка во льду тяжёлые: готовим сейчас, а не посреди ходьбы
	WerDeer.warm()
	Squirrel.mesh()
	# сначала только то, что рядом с лагерем; остальное — пока играешь
	if saved.is_empty():
		locations.load_around(sp, 130.0)
	else:
		_restore(saved)
	# [тест] бот-напарник: только в проверочной сборке
	if OS.is_debug_build() and not Net.active and (shot_path == "" or "--bot" in OS.get_cmdline_user_args()) and not (OS.has_environment("WALKTEST") or OS.has_environment("PASSTEST")):
		for old in [false, true]:     # новый герой и старая версия — сравнить
			var bot: Node = load("res://scripts/bot.gd").new()
			add_child(bot)
			bot.setup(hero, terrain, old)
			bot.main = self
	# фон: музыка и звуки природы
	var amb := Ambience.new()
	add_child(amb)
	amb.setup(atmo, hero.camera)
	if OS.has_environment("PASSTEST") or OS.has_environment("WALKTEST") or "--nocold" in OS.get_cmdline_user_args():
		survival.no_cold = true
	if shot_path == "" and OS.get_cmdline_user_args().is_empty() or OS.has_environment("AUTOFPS"):
		var af: Node = load("res://scripts/autofps.gd").new()
		af.atmo = atmo
		add_child(af)
	# заставка новой игры: легли спать, корова ушла (только своя игра без загрузки; проверки — флагом --intro)
	# по сети — только новая игра (зайти в идущую нельзя: все стартуют вместе); проверки — флагом --intro
	var intro_args := OS.get_cmdline_user_args()
	if saved.is_empty() and not (Net.active and Net.continued) and (intro_args.is_empty() or "--intro" in intro_args):
		var intro: Node = load("res://scripts/intro.gd").new()
		add_child(intro)
		intro.start(self)
	_leave_load_screen()
	rumble = _rumble()
	if arg_warmth >= 0.0:
		survival.warmth = arg_warmth
	if arg_food >= 0.0:
		survival.food = arg_food
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--slot="):
			survival.selected = a.substr(7).to_int() - 1

	if shot_path != "":
		hero.controls_enabled = false
		hero.set_first_person(shot_view == "fp" or shot_view == "fpwalk")
		if shot_view == "fp":
			hero.cam_yaw = -0.45
			hero.cam_pitch = -0.55
		elif shot_view == "fpwalk":
			hero.auto_walk = true
			hero.cam_yaw = 0.2
			hero.cam_pitch = -0.75
		elif shot_view == "front":
			hero.model.rotation.y = -0.35
			hero.cam_yaw = PI - 0.25
			hero.cam_pitch = -0.12
			hero.spring.spring_length = 3.2
		elif shot_view == "run":
			hero.auto_walk = true
			hero.auto_run_after = 3.5
			hero.auto_yaw = -0.5
			hero.auto_stop_at = 8.5
			hero.cam_yaw = PI / 2 - 0.2
			hero.cam_pitch = -0.12
			hero.spring.spring_length = 4.0
		elif shot_view == "wide":
			hero.cam_yaw = 0.5
			hero.cam_pitch = 0.05
			hero.spring.spring_length = 8.0
		elif shot_view == "walk":
			hero.auto_walk = true
			hero.cam_yaw = PI / 2 + 0.3
			hero.cam_pitch = -0.1
			hero.spring.spring_length = 4.0
		else:
			hero.cam_yaw = 0.0
			hero.cam_pitch = -0.2
			hero.spring.spring_length = 7.0
		if shot_view == "map":
			_setup_map_shot()
		if arg_pos != Vector2.INF:
			_jump(arg_pos)
		if arg_yaw != INF:
			hero.cam_yaw = arg_yaw
			hero.model.rotation.y = arg_yaw
		if arg_pitch != INF:
			hero.cam_pitch = arg_pitch
		hero.auto_climb = arg_climb
	# для проверки: встать у трещины номер N (--crev=N), запустить лавину (--aval)
	for a in OS.get_cmdline_user_args():
		if a == "--crevlist":
			for i in terrain.crevasses.size():
				if terrain.crevasses[i][4]:
					print("bridged ", i)
		if a.begins_with("--crev="):
			var c: Array = terrain.crevasses[a.substr(7).to_int()]
			_jump(Vector2(c[0].x, c[0].z))
			var side: Vector3 = Vector3(-c[1].z, 0, c[1].x)
			var p: Vector3 = c[0] + side * (c[3] + 12.0)
			if "--crevon" in OS.get_cmdline_user_args():
				p = c[0] + Vector3(0, 0.6, 0)   # прямо на мостик
			hero.global_position = Vector3(p.x, maxf(terrain.height_at(p.x, p.z), p.y) + 0.5, p.z)
			print("crev ", c[0], " bridged=", c[4], " side=", side, " h_now=", terrain.height_at(c[0].x, c[0].z), " len=", c[2], " hw=", c[3])
	_demo_setup()
	if "--ktest" in OS.get_cmdline_user_args() and OS.is_debug_build():
		var kt: Node = load("res://tools/ktest.gd").new()
		kt.main = self
		add_child(kt)
	for ca in OS.get_cmdline_user_args():
		if ca == "--yetitest" and OS.is_debug_build():
			var yt: Node = load("res://tools/yetitest.gd").new()
			yt.main = self
			add_child(yt)
		if ca == "--yetiwalk" and OS.is_debug_build():
			var yw: Node = load("res://tools/yetiwalk.gd").new()
			yw.set("main", self)
			add_child(yw)
		if ca == "--yetitime" and OS.is_debug_build():
			var ytm: Node = load("res://tools/yetitime.gd").new()
			ytm.set("main", self)
			add_child(ytm)
		if ca == "--ystuck" and OS.is_debug_build():
			var ysk: Node = load("res://tools/ystuck.gd").new()
			ysk.main = self
			add_child(ysk)
		if ca == "--ypath" and OS.is_debug_build():
			var ypa: Node = load("res://tools/ypath.gd").new()
			ypa.set("main", self)
			add_child(ypa)
		if ca == "--yetihunt" and OS.is_debug_build():
			var yh: Node = load("res://tools/yetihunt.gd").new()
			yh.set("main", self)
			add_child(yh)
		if ca.begins_with("--emotetest=") and OS.is_debug_build():
			var emt: Node = load("res://tools/emotetest.gd").new()
			emt.set("main", self)
			emt.set("dir", ca.substr(12))
			add_child(emt)
		if ca.begins_with("--emoteicons=") and OS.is_debug_build():
			var emi: Node = load("res://tools/emoteicons.gd").new()
			emi.set("main", self)
			emi.set("dir", ca.substr(13))
			add_child(emi)
		if ca.begins_with("--ordertest=") and OS.is_debug_build():
			var ort: Node = load("res://tools/ordertest.gd").new()
			ort.set("main", self)
			ort.set("dir", ca.substr(12))
			add_child(ort)
		if ca.begins_with("--bunnynet=") and OS.is_debug_build():
			var bnn: Node = load("res://tools/bunnynet.gd").new()
			bnn.set("main", self)
			bnn.set("dir", ca.substr(11))
			add_child(bnn)
		if ca.begins_with("--trapnet=") and OS.is_debug_build():
			var trn: Node = load("res://tools/trapnet.gd").new()
			trn.set("main", self)
			trn.set("dir", ca.substr(10))
			add_child(trn)
		if ca.begins_with("--fogtest=") and OS.is_debug_build():
			var fgt: Node = load("res://tools/fogtest.gd").new()
			fgt.set("main", self)
			fgt.set("dir", ca.substr(10))
			add_child(fgt)
		if ca.begins_with("--snowtest=") and OS.is_debug_build():
			var snt: Node = load("res://tools/snowtest.gd").new()
			snt.set("main", self)
			snt.set("dir", ca.substr(11))
			add_child(snt)
		if ca.begins_with("--traptest=") and OS.is_debug_build():
			var trt: Node = load("res://tools/traptest.gd").new()
			trt.set("main", self)
			trt.set("dir", ca.substr(11))
			add_child(trt)
		if ca == "--trapstat" and OS.is_debug_build():
			var trs: Node = load("res://tools/traptest.gd").new()
			trs.set("main", self)
			add_child(trs)
		if ca.begins_with("--emotenet=") and OS.is_debug_build():
			var emn: Node = load("res://tools/emotenet.gd").new()
			emn.set("main", self)
			emn.set("dir", ca.substr(11))
			add_child(emn)
		if ca.begins_with("--bumpnet") and OS.is_debug_build():
			var bn: Node = load("res://tools/bumpnet.gd").new()
			bn.set("main", self)
			add_child(bn)
		if ca == "--penguinnet" and OS.is_debug_build():
			var pnn: Node = load("res://tools/penguinnet.gd").new()
			pnn.set("main", self)
			add_child(pnn)
		if ca == "--fogvoice" and OS.is_debug_build():
			var fvt: Node = load("res://tools/fogvoice.gd").new()
			fvt.set("main", self)
			add_child(fvt)
		if ca == "--fogvoicenet" and OS.is_debug_build():
			var fvn: Node = load("res://tools/fogvoicenet.gd").new()
			fvn.set("main", self)
			add_child(fvn)
		if ca.begins_with("--voicetest") and OS.is_debug_build():
			var vn: Node = load("res://tools/voicenet.gd").new()
			vn.set("main", self)
			add_child(vn)
		if ca.begins_with("--portalnet=") and OS.is_debug_build():
			var pn: Node = load("res://tools/portalnet.gd").new()
			pn.set("main", self)
			pn.set("dir", ca.substr(12))
			add_child(pn)
		if ca.begins_with("--worldshot=") and OS.is_debug_build():
			var wsh: Node = load("res://tools/worldshot.gd").new()
			wsh.main = self
			wsh.dir = ca.substr(12)
			add_child(wsh)
		if ca.begins_with("--puddletest=") and OS.is_debug_build():
			var pt: Node = load("res://tools/puddletest.gd").new()
			pt.main = self
			pt.dir = ca.substr(13)
			add_child(pt)
		if ca.begins_with("--yetishot=") and OS.is_debug_build():
			var ys: Node = load("res://tools/yetishot.gd").new()
			ys.main = self
			ys.dir = ca.substr(11)
			add_child(ys)
	for ca in OS.get_cmdline_user_args():
		if ca.begins_with("--guardtest=") and OS.is_debug_build():
			var gdt: Node = load("res://tools/guardtest.gd").new()
			gdt.main = self
			gdt.dir = ca.substr(12)
			add_child(gdt)
		if ca.begins_with("--springtest=") and OS.is_debug_build():
			var spt: Node = load("res://tools/springtest.gd").new()
			spt.set("main", self)
			spt.set("dir", ca.substr(13))
			add_child(spt)
		if ca.begins_with("--goattest=") and OS.is_debug_build():
			var gt: Node = load("res://tools/goattest.gd").new()
			gt.main = self
			gt.dir = ca.substr(11)
			add_child(gt)
		if ca.begins_with("--limptest=") and OS.is_debug_build():
			var lt: Node = load("res://tools/limptest.gd").new()
			lt.main = self
			add_child(lt)
		if ca.begins_with("--downtest=") and OS.is_debug_build():
			var dt: Node = load("res://tools/downtest.gd").new()
			dt.main = self
			dt.dir = ca.substr(11)
			add_child(dt)
		if ca.begins_with("--penguintest=") and OS.is_debug_build():
			var pgt: Node = load("res://tools/penguintest.gd").new()
			pgt.main = self
			pgt.dir = ca.substr(14)
			add_child(pgt)
		if ca.begins_with("--penguin4test=") and OS.is_debug_build():
			var pg4: Node = load("res://tools/penguin4test.gd").new()
			pg4.main = self
			pg4.dir = ca.substr(15)
			add_child(pg4)
		if ca.begins_with("--cowtea=") and OS.is_debug_build():
			var cwt: Node = load("res://tools/cowtea.gd").new()
			cwt.main = self
			cwt.dir = ca.substr(9)
			add_child(cwt)
		if ca.begins_with("--penguinloop=") and OS.is_debug_build():
			var pgl: Node = load("res://tools/penguinloop.gd").new()
			pgl.main = self
			pgl.dir = ca.substr(14)
			add_child(pgl)
		if ca.begins_with("--slidetest=") and OS.is_debug_build():
			var slt: Node = load("res://tools/slidetest.gd").new()
			slt.main = self
			slt.dir = ca.substr(12)
			add_child(slt)
		if ca.begins_with("--icescenetest=") and OS.is_debug_build():
			var ict: Node = load("res://tools/icescenetest.gd").new()
			ict.main = self
			ict.dir = ca.substr(15)
			add_child(ict)
		if ca.begins_with("--revivenet=") and OS.is_debug_build():
			var rvn: Node = load("res://tools/revivenet.gd").new()
			rvn.main = self
			rvn.dir = ca.substr(12)
			add_child(rvn)
		if ca.begins_with("--signtest=") and OS.is_debug_build():
			var sgt: Node = load("res://tools/signtest.gd").new()
			sgt.main = self
			sgt.dir = ca.substr(11)
			add_child(sgt)
		if ca.begins_with("--triptest=") and OS.is_debug_build():
			var trt: Node = load("res://tools/triptest.gd").new()
			trt.main = self
			trt.dir = ca.substr(11)
			add_child(trt)
		if ca.begins_with("--camptest=") and OS.is_debug_build():
			var cpt: Node = load("res://tools/camptest.gd").new()
			cpt.main = self
			cpt.dir = ca.substr(11)
			add_child(cpt)
		if ca.begins_with("--iceclingtest=") and OS.is_debug_build():
			var icl: Node = load("res://tools/iceclingtest.gd").new()
			icl.main = self
			icl.dir = ca.substr(15)
			add_child(icl)
	if "--griptest" in OS.get_cmdline_user_args() and OS.is_debug_build():
		var gt: Node = load("res://tools/griptest.gd").new()
		gt.main = self
		add_child(gt)
	if "--cabintest" in OS.get_cmdline_user_args() and OS.is_debug_build():
		var ct: Node = load("res://tools/cabintest.gd").new()
		ct.main = self
		add_child(ct)
	if "--laketest" in OS.get_cmdline_user_args() and OS.is_debug_build():
		var lt: Node = load("res://tools/laketest.gd").new()
		lt.main = self
		add_child(lt)
	if "--steptest" in OS.get_cmdline_user_args() and OS.is_debug_build():
		var st: Node = load("res://tools/steptest.gd").new()
		st.main = self
		add_child(st)
	if "--tosstest" in OS.get_cmdline_user_args() and OS.is_debug_build():
		var et: Node = load("res://tools/tosstest.gd").new()
		et.main = self
		add_child(et)
	if "--looktest" in OS.get_cmdline_user_args() and OS.is_debug_build():
		var lt: Node = load("res://tools/looktest.gd").new()
		lt.main = self
		add_child(lt)
	if "--armtest" in OS.get_cmdline_user_args() and OS.is_debug_build():
		var at: Node = load("res://tools/armtest.gd").new()
		at.main = self
		add_child(at)
	for tv in OS.get_cmdline_user_args():
		if tv.begins_with("--throwview=") and OS.is_debug_build():
			var tvn: Node = load("res://tools/throwview.gd").new()
			tvn.main = self
			tvn.dir = tv.substr(12)
			add_child(tvn)
	for av in OS.get_cmdline_user_args():
		if av.begins_with("--armview=") and OS.is_debug_build():
			var avn: Node = load("res://tools/armview.gd").new()
			avn.main = self
			avn.dir = av.substr(10)
			add_child(avn)
	if "--eattest" in OS.get_cmdline_user_args() and OS.is_debug_build():
		var et: Node = load("res://tools/eattest.gd").new()
		et.main = self
		add_child(et)
	if "--loottest" in OS.get_cmdline_user_args() and OS.is_debug_build():
		var lt: Node = load("res://tools/loottest.gd").new()
		lt.main = self
		add_child(lt)
	if "--looktaketest" in OS.get_cmdline_user_args() and OS.is_debug_build():
		var ltt: Node = load("res://tools/looktaketest.gd").new()
		ltt.main = self
		add_child(ltt)
	if "--supertest" in OS.get_cmdline_user_args() and OS.is_debug_build():
		var sut: Node = load("res://tools/supertest.gd").new()
		sut.main = self
		add_child(sut)
	for ua in OS.get_cmdline_user_args():
		if ua.begins_with("--uitest=") and OS.is_debug_build():
			var uit: Node = load("res://tools/uitest.gd").new()
			uit.main = self
			uit.arg = ua.substr(9)
			add_child(uit)
	if "--perftest" in OS.get_cmdline_user_args() and OS.is_debug_build():
		var pf: Node = load("res://tools/perftest.gd").new()
		pf.main = self
		add_child(pf)
	if "--peppertest" in OS.get_cmdline_user_args() and OS.is_debug_build():
		var pt: Node = load("res://tools/peppertest.gd").new()
		pt.main = self
		add_child(pt)
	if "--raretest" in OS.get_cmdline_user_args() and OS.is_debug_build():
		var rt: Node = load("res://tools/raretest.gd").new()
		rt.main = self
		add_child(rt)
	if "--thermostest" in OS.get_cmdline_user_args() and OS.is_debug_build():
		var tt: Node = load("res://tools/thermostest.gd").new()
		tt.main = self
		add_child(tt)
	if "--berrytest" in OS.get_cmdline_user_args() and OS.is_debug_build():
		var bt: Node = load("res://tools/berrytest.gd").new()
		bt.main = self
		add_child(bt)
	if "--bunnytest" in OS.get_cmdline_user_args() and OS.is_debug_build():
		var bnt: Node = load("res://tools/bunnytest.gd").new()
		bnt.main = self
		add_child(bnt)
	if "--falltest" in OS.get_cmdline_user_args() and OS.is_debug_build():
		var ft: Node = load("res://tools/falltest.gd").new()
		ft.main = self
		add_child(ft)
	if "--scattertest" in OS.get_cmdline_user_args() and OS.is_debug_build():
		var sct: Node = load("res://tools/scattertest.gd").new()
		sct.main = self
		add_child(sct)
	if "--foodtest" in OS.get_cmdline_user_args() and OS.is_debug_build():
		var fdt: Node = load("res://tools/foodtest.gd").new()
		fdt.main = self
		add_child(fdt)
	if "--handview" in OS.get_cmdline_user_args() and OS.is_debug_build():
		var hv: Node = load("res://tools/handview.gd").new()
		hv.main = self
		add_child(hv)
	if "--itemshow" in OS.get_cmdline_user_args() and OS.is_debug_build():
		var ish: Node = load("res://tools/itemshow.gd").new()
		ish.main = self
		add_child(ish)
	if "--auratest" in OS.get_cmdline_user_args() and OS.is_debug_build():
		var aut: Node = load("res://tools/auratest.gd").new()
		aut.main = self
		add_child(aut)
	if "--holdtest" in OS.get_cmdline_user_args() and OS.is_debug_build():
		var hlt: Node = load("res://tools/holdtest.gd").new()
		hlt.main = self
		add_child(hlt)
	if "--birdtest" in OS.get_cmdline_user_args() and OS.is_debug_build():
		var bt: Node = load("res://tools/birdtest.gd").new()
		bt.main = self
		add_child(bt)
	if "--deertest" in OS.get_cmdline_user_args() and OS.is_debug_build():
		var dt: Node = load("res://tools/deertest.gd").new()
		dt.main = self
		add_child(dt)
	# для проверки: облёт камерой для видео (--tour=имя)
	for tr in OS.get_cmdline_user_args():
		if tr.begins_with("--tour=") and OS.is_debug_build():
			var tour: Node = load("res://tools/tour.gd").new()
			tour.main = self
			tour.name_t = tr.substr(7)
			add_child(tour)
	if "--deerfire" in OS.get_cmdline_user_args() and OS.is_debug_build():
		var dfi: Node = load("res://tools/deerfire.gd").new()
		dfi.main = self
		add_child(dfi)
	if "--deersight" in OS.get_cmdline_user_args() and OS.is_debug_build():
		var ds: Node = load("res://tools/deersight.gd").new()
		ds.main = self
		add_child(ds)
	if "--deertrees" in OS.get_cmdline_user_args() and OS.is_debug_build():
		var dw: Node = load("res://tools/deertrees.gd").new()
		dw.main = self
		add_child(dw)
	# для проверки: камера смотрит на оленя (--deercam=расстояние, --deerside=угол)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--deercam="):
			deer_cam_d = a.substr(10).to_float()
		if a.begins_with("--deerside="):
			deer_cam_a = a.substr(11).to_float()
	if deer_cam_d > 0.0:
		deer_cam = Camera3D.new()
		deer_cam.far = 3000.0
		add_child(deer_cam)
		deer_cam.current = true
	# для проверки: свободная камера (--cam=x,y,z --look=x,y,z; y можно не точно — берётся над землёй)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--cam="):
			var c := a.substr(6).split(",")
			var lk := Vector3.ZERO
			for a2 in OS.get_cmdline_user_args():
				if a2.begins_with("--look="):
					var l := a2.substr(7).split(",")
					lk = Vector3(l[0].to_float(), l[1].to_float(), l[2].to_float())
			var fc := Camera3D.new()
			fc.far = 9000.0
			add_child(fc)
			var cp := Vector3(c[0].to_float(), c[1].to_float(), c[2].to_float())
			cp.y = maxf(cp.y, terrain.height_at(cp.x, cp.z) + 2.0)
			fc.global_position = cp
			fc.look_at(lk, Vector3.UP)
			fc.current = true
	# для проверки: камера сверху над героем (--view=top, высота --toph=)
	if shot_view == "top":
		var tc := Camera3D.new()
		add_child(tc)
		var hgt := 40.0
		for a2 in OS.get_cmdline_user_args():
			if a2.begins_with("--toph="):
				hgt = a2.substr(7).to_float()
		tc.global_position = hero.global_position + Vector3(0, hgt, hgt * 0.5)
		tc.look_at(hero.global_position - Vector3(0, 0, hgt * 0.1), Vector3.UP)
		tc.current = true
	# для проверки: поставить и разжечь жаровню там, где стоит герой
	if arg_lit or "--drop" in OS.get_cmdline_user_args():
		hero.model.rotation.y = hero.cam_yaw
		survival.selected = 0
		survival.use()          # поставить на землю
	if arg_lit:
		survival.selected = 1
		survival.use()          # подкинуть топливо — загорается
	# для проверки стрелочки: жаровня оставлена в стороне от героя (--jar=dx,dz)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--jar="):
			var o := a.substr(6).split(",")
			var jx: float = hero.global_position.x + o[0].to_float()
			var jz: float = hero.global_position.z + o[1].to_float()
			brazier.ground_pos = Vector3(jx, terrain.height_at(jx, jz), jz)
			brazier.base_y = brazier.ground_pos.y

## Снимок карты сверху с подписями (только для проверки: --view=map).
var map_cam: Camera3D
var map_labels := []
func _setup_map_shot() -> void:
	map_cam = Camera3D.new()
	map_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	map_cam.size = 6500.0
	map_cam.far = 9000.0
	add_child(map_cam)
	map_cam.global_position = Vector3(0, 5500, -900)
	map_cam.rotation = Vector3(-PI / 2, 0, 0)
	map_cam.current = true
	clock.visible = false
	var marks := [
		["Старт: наша деревня", Vector3(terrain.SPAWN.x, 0, terrain.SPAWN.y)],
		["Дальняя деревня охотников", Vector3(terrain.VILLAGE.x, 0, terrain.VILLAGE.y)],
		["Главная гора", Vector3(terrain.SUMMIT.x, 0, terrain.SUMMIT.y)],
		["Невидимая стенка", Vector3(-600, 0, terrain.WALL_SOUTH)],
	]
	for i in terrain.tunnels.size():
		marks.append(["·", terrain.tunnels[i][1]])
	for i in terrain.peaks.size():
		if i == 0:
			continue
		var pk: Vector4 = terrain.peaks[i]
		marks.append(["Вершина " + str(i + 1), Vector3(pk.x, 0, pk.y)])
	var layer := CanvasLayer.new()
	add_child(layer)
	for m in marks:
		var l := Label.new()
		l.text = m[0]
		l.add_theme_font_size_override("font_size", 20)
		l.add_theme_color_override("font_color", Color(1, 1, 1))
		l.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.08))
		l.add_theme_constant_override("outline_size", 7)
		layer.add_child(l)
		map_labels.append([l, m[1]])
	# линия стенок
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_LINES)
	var S: float = terrain.WALL_SIDE
	var SS: float = terrain.WALL_SOUTH
	var pts := [Vector3(-S, 600, terrain.WALL_NORTH), Vector3(S, 600, terrain.WALL_NORTH), Vector3(S, 600, SS), Vector3(-S, 600, SS)]
	for i in 4:
		st.add_vertex(pts[i]); st.add_vertex(pts[(i + 1) % 4])
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.albedo_color = Color(1, 0.25, 0.2)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = lm
	add_child(mi)

# ---------- олени-оборотни ----------
var deer := []
var goats := []                # горные козлы рядом (живут в «Крутых скалах», scripts/goat.gd)
var guards := []               # каменные стражи рядом («Крутые скалы», scripts/guard.gd)
var chunks: Node3D
var hurt_flash: ColorRect
var deer_night_warned := -1
var deer_cam: Camera3D
var deer_cam_d := 0.0
var deer_cam_a := 0.6

## Огонь рядом — оборотень туда не подходит (костёр в деревне, у вершины, горящая жаровня).
func _deer_safe(p: Vector3) -> bool:
	for f in survival.fires:
		if (f as Vector3).distance_to(p) < WerDeer.FIRE_KEEP:
			return true
	return brazier.lit and brazier.holder == null and brazier.fire_pos().distance_to(p) < WerDeer.FIRE_KEEP

## Ближайший горящий огонь (костёр или поставленная жаровня); Vector3.INF — огня нет.
func _deer_fire(p: Vector3) -> Vector3:
	var best := Vector3.INF
	var bd := INF
	for f in survival.fires:
		var d: float = (f as Vector3).distance_to(p)
		if d < bd:
			bd = d
			best = f
	if brazier.lit and brazier.holder == null:
		var fp: Vector3 = brazier.fire_pos()
		if fp.distance_to(p) < bd:
			best = fp
	return best

## Птица-крикун: олени вокруг разбегаются в страхе; крик наоборот — сбегаются издалека к герою.
const SCREAM_R := 60.0
const CALL_R := 160.0
func _on_bird_scream(at: Vector3, call: bool) -> void:
	if netgame != null and not Net.is_host:
		netgame.mobs.send_scream(at, call)      # олени и йети у хоста: он и решает
		return
	var n := 0
	for d: Node3D in deer:
		var dist := d.global_position.distance_to(at)
		if call and dist < CALL_R:
			d.start_hunt(at)
			n += 1
		elif not call and dist < SCREAM_R:
			d.scare(at)
			n += 1
	print("птица: ", "зовёт" if call else "пугает", " оленей ", n)
	# йети не убегает: крик рядом его оглушает (~10 с закрывает уши и злится), крик наоборот — зовёт
	for y in chunks.alive("yeti"):
		var yd: float = y.skel.global_position.distance_to(at)
		if not call and yd < SCREAM_R:
			y.deafen(at)
		elif call and yd < CALL_R * 1.5:
			y.hear(at, INF)

## Логово йети и единственный йети (решение пользователя 06.12.2026; логово — 07.12.2026): место выбирается при ВХОДЕ в Царство льда,
## по зерну и номеру прохода n (номер в terrain.tunnels, он же у лагеря), строго 7–15 чанков от выхода этого прохода
## (icekingdom.gd den_spot). Для сохранения хватает номера лагеря (camp) — по нему логово и йети ставятся заново на то же место.
var den_n := -1
var den_node: Node3D
var den_info := []
var den_roar_p: AudioStreamPlayer3D
var den_roar_cd := 25.0
## Охота йети (пользователь 08.12.2026): пока он не загружен, у него «виртуальная» позиция yeti_v, идёт к герою 4 м/с.
const HUNT_V := 5.5   # было 4.0 (20.12.2026: находит быстрее)
var yeti_den := Vector3.INF     # где йети стоит дома
var yeti_v := Vector3.INF       # где он сейчас (когда не загружен)
var hunt_wait := 0.0
var hunt_was_in := false
var hunt_goal := Vector2.ZERO
var hunt_goal_t := 0.0
var hunt_tick := 0.0
var hunt_stuck := 0.0

func _yeti_ok(x: float, z: float) -> bool:
	return terrain.in_kingdom(x, z, 15.0) and not terrain.near_crevasse(x, z, 6.0 * Yeti.SIZE) \
		and not terrain.in_lake(x, z, 4.0 * Yeti.SIZE) and not terrain.in_wall(x, z, 12.0) and terrain.normal_at(x, z).y >= 0.88

## Шаг len м к точке goal, обходя непроходимое (жадно: прямо, потом в стороны); не прошёл — стоит.
func _yeti_step(p: Vector3, goal: Vector2, len: float) -> Vector3:
	var d := goal - Vector2(p.x, p.z)
	if d.length() < len:
		return p
	var base := atan2(d.x, d.y)
	for o in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6]:
		var q := Vector2(p.x, p.z) + Vector2(sin(base + o), cos(base + o)) * len
		if _yeti_ok(q.x, q.y):
			return Vector3(q.x, terrain.height_at(q.x, q.y), q.y)
	# в тупике: любое место без стены и озера, лишь бы двигаться (на склоне йети при появлении сам найдёт ровное)
	# (из пригодных — самое пологое, вперёд к цели в приоритете)
	var best := p
	var best_k := -INF
	for o in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, 2.2, -2.2, 3.14]:
		var q := Vector2(p.x, p.z) + Vector2(sin(base + o), cos(base + o)) * len
		if terrain.in_kingdom(q.x, q.y, 15.0) and not terrain.in_wall(q.x, q.y, 12.0) and not terrain.in_lake(q.x, q.y, 4.0 * Yeti.SIZE):
			var k: float = terrain.normal_at(q.x, q.y).y - absf(o) * 0.5   # назад — только если иначе никак (иначе топчется туда-сюда)
			if k > best_k:
				best_k = k
				best = Vector3(q.x, terrain.height_at(q.x, q.y), q.y)
	return best

## Кого ищет йети: без сети — наш герой; по сети — ближайший к нему живой игрок в Царстве льда (хост считает за всех).
func _yeti_person() -> Node3D:
	if netgame == null:
		return hero
	var from: Vector3 = yeti_v if yeti_v != Vector3.INF else yeti_den
	var best: Node3D = null
	var bd := INF
	for h: Node3D in people():
		if h.dead or not terrain.in_kingdom(h.global_position.x, h.global_position.z):
			continue
		var d := Vector2(h.global_position.x - from.x, h.global_position.z - from.z).length()
		if d < bd:
			bd = d
			best = h
	return best if best != null else hero

## Охота: через 40–80 с после входа в Царство льда йети идёт к герою (загружен — сам, yeti.gd HUNT; далеко — виртуально).
func _yeti_hunt(dt: float) -> void:
	if den_info.size() != 2 or hero == null or chunks == null or (netgame != null and not Net.is_host):
		return
	var hp := _yeti_person().global_position
	var in_k: bool = terrain.in_kingdom(hp.x, hp.z)
	if in_k and not hunt_was_in:
		hunt_wait = randf_range(40.0, 80.0)   # было 60–120 (20.12.2026)
	hunt_was_in = in_k
	if in_k and hunt_wait > 0.0:
		hunt_wait -= dt
	var hunting: bool = in_k and hunt_wait <= 0.0
	hunt_goal_t -= dt
	if hunt_goal_t <= 0.0:
		hunt_goal_t = 10.0
		var a := randf() * TAU
		var r := randf_range(0.0, 25.0)
		hunt_goal = Vector2(hp.x + cos(a) * r, hp.z + sin(a) * r)
	var goal := hunt_goal if hunting else Vector2(yeti_den.x, yeti_den.z)
	var ys: Array = chunks.alive("yeti")
	if not ys.is_empty():
		var y: Node3D = ys[0]
		y.hunt = hunting
		if not hunting:
			y.home = yeti_den
		yeti_v = y.global_position
		var yd := Vector2(yeti_v.x - hp.x, yeti_v.z - hp.z).length()
		# застрял на крутом склоне (у выходов проходов круто, сам не пройдёт) — карабкается к герою мелкими шагами (08.12.2026)
		if hunting and y.state in [Yeti.HUNT, Yeti.SEARCH, Yeti.TRACK, Yeti.CHASE] and y.steer == INF:
			hunt_stuck += dt
		else:
			hunt_stuck = 0.0
		# только вне поля зрения: рядом «скачки» телепортом видно (21.12.2026), рядом он сам ищет путь (yeti.gd _plan)
		var climb := hunt_stuck > 3.0 and yd > 70.0
		if yd < Yeti.ACTIVE_R - 20.0 and not climb:
			return
		# загружен, но далеко (замер бы) — двигаем по шагу раз в секунду; карабкается — по метру
		hunt_tick += dt
		if hunt_tick >= (0.25 if climb else 1.0):
			if climb:
				goal = Vector2(hp.x, hp.z)
			var step := HUNT_V * hunt_tick
			hunt_tick = 0.0
			var np := _yeti_step(yeti_v, goal, step)
			if np != yeti_v:
				y.teleport(np)
				yeti_v = np
		return
	if yeti_v == Vector3.INF:
		yeti_v = yeti_den
	hunt_tick += dt
	if hunt_tick < 1.0:
		return
	var st := HUNT_V * hunt_tick
	hunt_tick = 0.0
	var np := _yeti_step(yeti_v, goal, st)
	if np == yeti_v:
		return
	# запись переносится между чанками; вошёл в оживлённый — появится там (chunks.move_fixed)
	if chunks.move_fixed("yeti", np):
		yeti_v = np

## Йети далеко (дальше ~500 м его нет в мире, chunks.gd ACTIVE_R) — рёв всё равно слышно из логова,
## пока герой в Царстве льда (пользователь 08.12.2026: «не слышу рыка издалека»). Близко ревёт сам йети (yeti.gd _far_roar).
func _den_roar(dt: float) -> void:
	if den_info.size() != 2 or hero == null or chunks == null or not chunks.alive("yeti").is_empty() or (netgame != null and not Net.is_host):
		return
	var hp := hero.global_position
	var pp := _yeti_person().global_position      # в сети рёв нужен, если в Царстве льда кто-то из игроков
	if not terrain.in_kingdom(pp.x, pp.z):
		return
	den_roar_cd -= dt
	if den_roar_cd > 0.0:
		return
	den_roar_cd = randf_range(Yeti.ROAR_EVERY.x, Yeti.ROAR_EVERY.y)
	Yeti._load_sounds()
	if den_roar_p == null:
		den_roar_p = AudioStreamPlayer3D.new()
		den_roar_p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		den_roar_p.max_db = 6.0
		den_roar_p.max_distance = 10000.0
		den_roar_p.panning_strength = 0.7
		add_child(den_roar_p)
	var c: Vector2 = den_info[0] if yeti_v == Vector3.INF else Vector2(yeti_v.x, yeti_v.z)   # рёв из того места, где йети сейчас (08.12.2026)
	var d := c.distance_to(Vector2(hp.x, hp.z))
	den_roar_p.global_position = Vector3(c.x, terrain.height_at(c.x, c.y) + 3.0, c.y)
	var ri := randi() % Yeti.S_FAR.size()
	den_roar_p.stream = Yeti.S_FAR[ri]
	den_roar_p.pitch_scale = randf_range(0.95, 1.03)
	den_roar_p.volume_db = 6.0 - 10.0 * maxf(0.0, log(d / 150.0) / log(10.0))
	if terrain.in_kingdom(hp.x, hp.z):
		den_roar_p.play()
	if netgame != null:
		Net.send_event("mob_yroar", [den_roar_p.global_position, ri, den_roar_p.pitch_scale])
const IceKingdom := preload("res://scripts/icekingdom.gd")

## Проход, через который входят: ближайший по x к точке p среди проходов в Царство льда.
func entry_pass(p: Vector3) -> int:
	var n := -1
	var best := INF
	for i in terrain.tunnels.size():
		if terrain.tunnels[i][5] == terrain._king - 1:
			var d := absf(terrain.tunnels[i][0] - p.x)
			if d < best:
				best = d
				n = i
	return n

## Поставить логово и йети для прохода n (повторный вызов с тем же n ничего не делает). Возвращает [точка, поворот].
func place_den(n: int) -> Array:
	if n < 0:
		return []
	if den_n == n and den_node != null and is_instance_valid(den_node):
		return den_info
	if den_node != null and is_instance_valid(den_node):
		den_node.queue_free()
		if den_node.has_meta("prints"):
			den_node.get_meta("prints").queue_free()
		for y in chunks.alive("yeti"):
			y.queue_free()
		chunks.FIXED.clear()
	den_n = n
	var e := IceKingdom.pass_exit(terrain, n)
	locations.load_around(Vector3(e.x, terrain.height_at(e.x, e.y), e.y), 130.0)      # план Царства льда (волны, шпили) уже есть
	if locations.kingdom == null:
		return []
	var d := IceKingdom.den_spot(terrain, n, locations.kingdom._p)
	if d.size() != 2:
		return []
	var c: Vector2 = d[0]
	locations.load_around(Vector3(c.x, terrain.height_at(c.x, c.y), c.y), 150.0)
	locations.kingdom._shared()
	den_node = locations.kingdom._put_den(d)
	den_info = d
	var hp: Vector2 = c + Vector2(sin(d[1]), cos(d[1])) * 17.0
	yeti_den = Vector3(hp.x, terrain.height_at(hp.x, hp.y), hp.y)
	yeti_v = yeti_den
	hunt_was_in = false
	chunks.add_fixed("yeti", yeti_den)
	if netgame != null and not Net.is_host:
		Net.send_event("mob_den", n, 1)      # хост поставит йети и без своего входа в Царство льда
	print("логово: проход ", n, " (х ", int(terrain.tunnels[n][0]), "), место ", c.round(), ", расстояние от выхода прохода ", snappedf(c.distance_to(e) / IceKingdom.CHUNK_M, 0.1), " чанков")
	return d

func _spawn_deer(sp: Vector3) -> void:
	WerDeer.force_night = "--deerforce" in OS.get_cmdline_user_args()
	# существа живут по чанкам (scripts/chunks.gd): шансы и количество правятся там
	chunks = Chunks.new()
	add_child(chunks)
	chunks.setup(terrain, [hero], sp)
	# не ждём, пока расставятся все деревья локации: хватит земли под копытами
	# не ждём, пока расставятся все деревья: хватит земли под копытами
	chunks.loc_ready = func(_l: int, p: Vector3) -> bool: return terrain.ready_at(p.x, p.z)
	chunks.add_maker("deer", func(pos: Vector3, seed_v: int) -> Node3D:
		var d := WerDeer.new()
		add_child(d)
		d.setup(terrain, atmo, chunks.heroes, _deer_safe, pos, seed_v)
		d.fire_at = _deer_fire
		d.hit_hero.connect(_on_deer_hit)
		d.transformed.connect(func(n: bool) -> void:
			if n and d.grudge == hero and not hero.dead and terrain.location_at(hero.global_position.x, hero.global_position.z) == d.home_loc:
				_toast.call_deferred("Олень, которого ты ударил, бежит за тобой!"))
		return d)
	# йети — ОДИН на всё Царство льда (решение пользователя 06.12.2026), место своё в каждом мире (scripts/yeti.gd)
	# (йети ставится вместе с логовом при входе в Царство льда: place_den)
	chunks.add_maker("yeti", func(pos: Vector3, seed_v: int) -> Node3D:
		var y := Yeti.new()
		add_child(y)
		y.setup(terrain, chunks.heroes, pos, seed_v)      # chunks.heroes: в сети тут и герои-куклы
		y.me = hero
		return y)
	# горные козлы — «Крутые скалы»: таранят, герой отлетает ~10 м и лежит без сознания
	chunks.add_maker("goat", func(pos: Vector3, seed_v: int) -> Node3D:
		var g := Goat.new()
		add_child(g)
		g.setup(terrain, chunks.heroes, pos, seed_v)
		g.hit_hero.connect(_on_goat_hit)
		return g)
	# каменные стражи — «Крутые скалы»: идут, пока на них не смотрят; дошли — бросают со скалы (scripts/guard.gd)
	chunks.add_maker("guard", func(pos: Vector3, seed_v: int) -> Node3D:
		var gd := Guard.new()
		add_child(gd)
		gd.setup(terrain, chunks.heroes, pos, seed_v)
		gd.me = hero
		gd.threw.connect(_on_guard_threw)
		return gd)
	chunks.spawned.connect(func(kind: String, n: Node3D) -> void:
		if kind == "deer":
			deer.append(n)
		elif kind == "goat":
			goats.append(n)
		elif kind == "guard":
			guards.append(n))
	chunks.despawned.connect(func(kind: String, n: Node3D) -> void:
		if kind == "deer":
			deer.erase(n)
		elif kind == "goat":
			goats.erase(n)
		elif kind == "guard":
			guards.erase(n))
	print("deer in world: ", chunks.total("deer"))
	print("goats in world: ", chunks.total("goat"))
	print("stone guards in world: ", chunks.total("guard"))
	hero.beast_at = _deer_aim
	hero.struck.connect(_on_deer_struck)
	hero.died.connect(_on_died)
	hero.hurt.connect(func(_dmg: float) -> void:
		hurt_flash.color.a = 0.6 if _dmg > 6.0 else 0.28)       # капкан (5 ХП) — вдвое слабее
	hero.fell.connect(func(h: float, dmg: float) -> void:
		_toast("Упал с %d м! −%d" % [roundi(h), roundi(dmg)]))

## Какой олень под прицелом (у оленей нет физического тела — считаем по костям).
func _deer_aim(from: Vector3, dir: Vector3, far: float) -> Dictionary:
	var best := {}
	for d in deer:
		if not is_instance_valid(d) or not d.visible or d.h_dist > 12.0:
			continue
		var k: float = d.ray_hit(from, dir)
		if k >= 0.0 and k < far:
			far = k
			best = {"node": d, "pos": from + dir * k}
	# глыба льда на озере: ледорубы её колют
	var kg: Variant = brazier.kingdom      # после Царства льда узла уже нет
	if kg != null and is_instance_valid(kg):
		var b: Dictionary = kg.block_aim(from, dir, far)
		if b:
			return b
	# другой игрок: удар его оглушает
	for h: CharacterBody3D in people():
		if h == hero or h.dead or h.stun_t > 0.0 or h.in_scene:
			continue
		var base := h.global_position
		var q := Geometry3D.get_closest_points_between_segments(from, from + dir * minf(far, 30.0), base + Vector3(0, 0.35, 0), base + Vector3(0, 1.05, 0))
		var k := (q[0] - from).length() - 0.4
		if q[0].distance_to(q[1]) < 0.45 and k < far and k > 0.0:
			far = k
			best = {"node": h, "pos": q[1]}
	return best

func _on_deer_struck(d: Node3D, dir: Vector3) -> void:
	if d is CharacterBody3D:
		d.stun(dir)
		return
	if d.get("puppet") == true:
		netgame.strike_mob(d, dir)      # олень настоящий у хоста: он решает
		return
	if d.has_meta("ice_block"):
		if brazier.kingdom != null and is_instance_valid(brazier.kingdom):
			brazier.kingdom.hit_block(d)
		return
	var was_night: bool = d.night
	d.take_strike(hero, dir)
	if not was_night:
		_toast("Олень испугался и убежал. Кажется, он тебя запомнил…")

func _on_guard_threw(h: Node3D) -> void:
	if h == hero and not hero.dead:
		_toast("Каменный страж сбросил тебя со скалы!")
	elif h.get("puppet") == true:
		Net.send_event("toast", "Каменный страж сбросил тебя со скалы!", h.net_id)

func _on_goat_hit(h: Node3D, dmg: float) -> void:
	if h == hero and not hero.dead:
		_toast("Горный козёл сбил с ног! −%d" % int(dmg))
	elif h.get("puppet") == true:
		Net.send_event("toast", "Горный козёл сбил с ног! −%d" % int(dmg), h.net_id)

func _on_deer_hit(h: Node3D, dmg: float) -> void:
	if shot_path != "":
		print("deer hit dmg=", dmg, " hp=", hero.hp, " frame=", frames)
	if h == hero and not hero.dead:
		_toast("Олень-оборотень ударил! −%d" % int(dmg))

# ---------- лагерь, смерть, сохранение ----------
var camp: Camp                 # костёр текущей локации
var camp_n := -1               # у какого прохода лагерь (номер в terrain.tunnels); −1 — начальный
var spectator: Spectator       # погиб и смотрит за живыми
var down_screen: DownScreen    # экран «без сознания», смерти и наблюдения
var dead_t := 0.0
var wiped := false             # погибли все
var trip: TripLog              # журнал похода: смерти, путь, высоты (trip_log.gd)
signal trip_summary(sum: Dictionary)      # все погибли, итог готов
const WIPE_HOLD := 3.0         # сколько держится надпись, когда погибли все
const REVIVE_WAIT := 7.5       # раньше не оживает, даже если друг уже сидит у костра

## Все игроки: наш герой первым (в мультиплеере — и остальные; сейчас ещё бот).
func people() -> Array:
	var out := [hero]
	for b in get_tree().get_nodes_in_group("bot"):
		if is_instance_valid(b.body):
			out.append(b.body)
	if netgame != null:
		out.append_array(netgame.puppets.values())
	return out

## [тест] G — убрать или вернуть бота (без него играешь один), L — бот бьёт тебя, Shift+B — ещё один бот. Только в проверочной сборке.
func _unhandled_input(e: InputEvent) -> void:
	if not OS.is_debug_build() or not (e is InputEventKey and e.pressed and not e.echo):
		return
	if hero.dead or crossing or not e.keycode in [KEY_G, KEY_L, KEY_B] or Keys.used(e):
		return
	var had := get_tree().get_nodes_in_group("bot")
	if e.keycode == KEY_B:
		if e.shift_pressed and had.size() < BOTS_MAX:
			add_bot(-1.0 if had.size() % 2 else 1.0)
		return
	if e.keycode == KEY_L:
		for b in had:
			if not b.body.dead:
				b.punch()
				return
		return
	for b in had:
		b.remove_from_group("bot")
		b.queue_free()
	if had.is_empty():
		add_bot(1.0)

const BOTS_MAX := 3
func add_bot(side: float) -> void:
	var bot: Node = load("res://scripts/bot.gd").new()
	bot.side = side
	add_child(bot)
	bot.setup(hero, terrain, false)
	bot.main = self

func alive() -> Array:
	return people().filter(func(h: CharacterBody3D) -> bool: return not h.dead)

## Поставить лагерь у прохода n (номер в terrain.tunnels).
func _put_camp(n: int) -> void:
	if camp != null:
		survival.fires.erase(camp.fire_at)
		camp.queue_free()
	camp_n = n
	camp = Camp.new()
	add_child(camp)
	camp.setup(terrain.camps[n][0], terrain.camps[n][1], true)
	_put_signs(camp, n)
	survival.fires.append(camp.fire_at)
	var d: Vector3 = camp.spot(0)
	spawn_pos = Vector3(d.x, terrain.camps[n][0].y + 0.4, d.z)
	locations.anchor = spawn_pos

## Чекпоинт у коровы (решение Алимхана 25.12.2026): костёр на площадке у стола. Живой дошёл до стола или костра —
## игра сохраняется, погибшие встают здесь, хоть и погибли в этой же, последней локации. Дальше это и есть лагерь.
const TOP_FIRE := Vector2(3.6, 11.5)      # от центра избушки
const TOP_TABLE := Vector2(0.0, 6.2)      # стол с коровой (summit.gd TABLE_Z)
const TOP_NEAR := 5.0
var camp_top: Camp
var at_top := false

func _make_top() -> void:
	if camp_top != null:
		return
	var x: float = terrain.SUMMIT.x + TOP_FIRE.x
	var z: float = terrain.SUMMIT.y + TOP_FIRE.y
	camp_top = Camp.new()
	add_child(camp_top)
	camp_top.setup(Vector3(x, terrain.height_at(x, z), z), 1.0, false)
	survival.fires.append(camp_top.fire_at)

func _near_top(p: Vector3) -> bool:
	return camp_top.near(p) or (Vector2(p.x, p.z).distance_to(terrain.SUMMIT + TOP_TABLE) < TOP_NEAR and absf(p.y - camp_top.fire_at.y) < 3.0)

func _take_top() -> void:
	at_top = true
	camp = camp_top                # прежний костёр остаётся гореть внизу, но сохраняет уже этот
	camp.armed = true
	var d: Vector3 = camp.spot(0)
	spawn_pos = Vector3(d.x, terrain.height_at(d.x, d.z) + 0.4, d.z)
	locations.anchor = spawn_pos

## Подходят к проходу — лагерь за ним уже стоит, его видно сквозь стену.
var camp_next: Camp
var camp_next_n := -1
func _update_next_camp() -> void:
	if level >= terrain.WALLS.size():
		return
	var best := -1
	var bd := 140.0
	for h in alive():
		var p: Vector3 = h.global_position
		if terrain.wall_s(level, p.x, p.z) > 150.0:
			continue
		for n in terrain.tunnels.size():
			var t: Array = terrain.tunnels[n]
			if t[5] == level:
				var d := Vector2(t[0] - p.x, t[1].z - p.z).length()
				if d < bd:
					bd = d
					best = n
	if best < 0 or best == camp_next_n:
		return
	if camp_next != null:
		camp_next.queue_free()
	camp_next_n = best
	camp_next = Camp.new()
	add_child(camp_next)
	camp_next.setup(terrain.camps[best][0], terrain.camps[best][1], true)
	_put_signs(camp_next, best)

func _put_signs(c: Camp, n: int) -> void:
	var s := Signs.new()
	s.name = "Signs"
	c.add_child(s)
	s.setup(terrain, n)

## Живой подошёл к костру: погибшие оживают, игра сохраняется.
func _update_camp() -> void:
	if camp == null or crossing or wiped or hero.downed:
		return
	var by := false
	var gone := true
	for h in alive():
		if h.in_scene:
			return
		if not at_top and camp_top != null and level >= terrain.WALLS.size() and _near_top(h.global_position):
			_take_top()
		by = by or camp.near(h.global_position) or (at_top and _near_top(h.global_position))
		gone = gone and camp.away(h.global_position)
	if gone:
		camp.armed = true
	if not by:
		return
	var woke := false
	# оживают только в новой локации, не у костра той, где погибли, — или у коровы (решение Алимхана 25.12.2026)
	if hero.dead and dead_t > REVIVE_WAIT and (level > hero.died_at or at_top):
		_revive()
		woke = true
	var spot := 2
	for h: CharacterBody3D in people():
		if h != hero and not h.puppet and h.dead and not h.downed and h.gone_t > REVIVE_WAIT and (level > h.died_at or at_top):
			_revive_friend(h, spot)
			spot += 1
			woke = true
	if camp.armed or woke:
		camp.armed = false
		camp.flare()
		_save()

func _revive_friend(h: CharacterBody3D, n: int) -> void:
	var p: Vector3 = camp.spot(n)
	p.y = terrain.height_at(p.x, p.z) + 0.3
	h.global_position = p
	h.heal_full()
	_calm(h)
	h.set_physics_process(true)
	h.arm_ready = false

func _revive() -> void:
	if death_tw != null:
		death_tw.kill()
	down_screen.clear()
	if spectator != null:
		spectator.queue_free()
		spectator = null
	var p: Vector3 = camp.spot(1 + (Net.slot_of(Net.my_id()) if Net.active else 0))
	p.y = terrain.height_at(p.x, p.z) + 0.3
	hero.global_position = p
	hero.velocity = Vector3.ZERO
	hero.heal_full()
	_calm(hero)
	hero.set_physics_process(true)
	hero.collision_layer = hero.get_meta("solid")[0]
	hero.collision_mask = hero.get_meta("solid")[1]
	hero.visible = true
	hero.arm_ready = false
	hero.cam_yaw = atan2(p.x - camp.fire_at.x, p.z - camp.fire_at.z)
	hero.cam_pitch = -0.15
	hero.model.rotation.y = hero.cam_yaw
	hero.camera.current = true
	survival.warmth = survival.WARMTH_MAX
	survival.food = survival.FOOD_MAX
	sleeping = false
	fade.color = Color(0.02, 0.03, 0.06, 1.0)
	fade_label.modulate.a = 0.0
	create_tween().tween_property(fade, "color:a", 0.0, 1.0)
	hero.controls_enabled = not get_tree().root.has_node("LoadScreen")

## Прервать всё, чем занят герой: полёт, падение, удар, еду, лестницу.
func _calm(h: CharacterBody3D) -> void:
	if not h.dead and h.lie_k > 0.0:
		h.stun_t = 0.0
		h._stand()
	if h == hero and spectator != null and spectator.own and not h.dead:
		_end_view()
	h.velocity = Vector3.ZERO
	h.grip = h.G_NONE
	h.grip_t = 0.0
	h.knock_t = 0.0
	h.fall_h = 0.0
	h._fall_last = Vector3.INF
	h.in_water = false
	h.water_y = -INF
	h.charge = -1.0
	h.ladder = {}

func _save() -> void:
	if hero.dead:
		return
	if netitems != null and not Net.is_host:
		netitems.save_hook({})          # друг шлёт хосту своё состояние, файл пишет хост
		return
	if Save.path == "":
		return
	var sv := {
		"seed": terrain.world_seed, "level": level, "camp": camp_n, "top": at_top, "day": atmo.day, "hour": atmo.hour, "weather": atmo.weather,
		"hero": {"hp": hero.hp, "warmth": survival.warmth, "food": survival.food, "slots": survival.slots.duplicate(true), "selected": survival.selected},
		"brazier": {"mine": brazier.holder == hero, "pos": brazier.ground_pos, "base_y": brazier.base_y, "lit": brazier.lit, "burn": brazier.burn, "fuel": brazier.fuel_in, "sink": brazier.sink, "stuck": brazier.stuck, "ember": brazier.ember},
		"fuel": fuel.state(level), "berries": berries.state(level), "loot": loot.state(level), "loot_done": loot.planned.keys(), "packs": loot.pack_state(level), "buffs": survival.buffs.duplicate(), "traps": traps.state(), "bunnies": bunnies.state(),
		"trip": trip.state(),
	}
	if netitems != null and not netitems.save_hook(sv):
		return
	Save.write(sv)

func _restore(d: Dictionary) -> void:
	trip.restore(d.get("trip", {}))
	fuel.restore(d.fuel)
	traps.restore(d.get("traps", []))
	bunnies.restore(d.get("bunnies", []))
	berries.restore(d.berries)
	if d.has("loot"):
		loot.restore(d.loot, d.get("loot_done", []))
		loot.pack_restore(d.get("packs", []))
	survival.buffs = d.get("buffs", {})
	level = d.level
	if level > 0:
		_put_camp(d.camp)
		var top: bool = d.get("top", false)
		if top:
			spawn_pos = Vector3(terrain.SUMMIT.x + TOP_FIRE.x, 0.0, terrain.SUMMIT.y + TOP_FIRE.y)
		locations.start_at(level, spawn_pos)
		if top:
			_make_top()
			_take_top()
		if terrain.is_ice_kingdom(level):
			place_den(d.camp)
		hero.on_ice = true
		chunks.clear_below(level)
	else:
		locations.load_around(spawn_pos, 130.0)
	var p: Vector3 = camp.spot(0)
	p.y = terrain.height_at(p.x, p.z) + 0.4
	hero.global_position = p
	spawn_pos = p
	hero.cam_yaw = 0.0
	hero.model.rotation.y = 0.0
	hero.hp = d.hero.hp
	survival.warmth = d.hero.warmth
	survival.food = d.hero.get("food", survival.FOOD_MAX)
	survival.slots = d.hero.slots
	survival.selected = d.hero.selected
	var b: Dictionary = d.brazier
	if b.mine:
		brazier.give(hero)
	else:
		brazier.landed(b.pos)
		brazier.base_y = b.base_y
		brazier.sink = b.sink
		brazier.stuck = b.stuck
	brazier.burn = b.burn
	brazier.fuel_in = b.fuel
	if b.lit and not b.mine:
		brazier._set_lit(true)
	if b.get("ember", false):
		brazier._show_ember(true)
	atmo.day = d.day
	atmo.hour = d.hour
	atmo.set_weather(d.weather, true)
	atmo._update(0.0)
	camp.armed = false

## Здоровье кончилось: ещё не смерть. Лежит без сознания и ждёт, пока друг поднимет (hero.faint).
## Помочь некому — теряет сознание и через пару секунд погибает.
func _on_died() -> void:
	if sleep_tw != null:
		sleep_tw.kill()
		fade_label.modulate.a = 0.0
		create_tween().tween_property(fade, "color:a", 0.0, 0.3)
	sleeping = true
	hero.controls_enabled = false
	down_screen.give_up = 0.0
	survival.drop_brazier()
	_own_view()
	down_screen.hopeless = alive().is_empty()
	if down_screen.hopeless:
		hero.down_left = ALONE_S

## Камера отъезжает от глаз и показывает своё тело со стороны.
func _own_view() -> void:
	if spectator != null:
		if spectator.own:
			return
		spectator.queue_free()
	spectator = Spectator.new()
	add_child(spectator)
	spectator.setup(watchable, hero.cam_yaw)
	spectator.watch_own(hero)

func _end_view() -> void:
	if spectator != null:
		spectator.queue_free()
		spectator = null
	hero.camera.current = true

## За кем можно наблюдать: все, кроме погибших и себя.
func watchable() -> Array:
	return people().filter(func(h: CharacterBody3D) -> bool: return h != hero and (not h.dead or h.downed))

## Оглушён: всё видно со стороны, а двигаться нельзя.
func _on_stunned() -> void:
	if not sleeping and not crossing:
		_own_view()

## Ближайший друг без сознания, до которого h дотянется.
func downed_near(h: CharacterBody3D, r: float) -> CharacterBody3D:
	var best: CharacterBody3D = null
	for f: CharacterBody3D in people():
		if f != h and f.downed:
			var d := f.global_position.distance_to(h.global_position)
			if d < r:
				r = d
				best = f
	return best

## Кого можно поднять или разжать: сперва лежачий друг, потом зажатый в капкане.
func _help_near(h: CharacterBody3D) -> CharacterBody3D:
	var f := downed_near(h, h.HELP_R)
	if f != null:
		return f
	var best: CharacterBody3D = null
	var r: float = h.TRAP_HELP_R
	for q: CharacterBody3D in people():
		if q != h and q.trap_id >= 0 and q.trap_exit < 0.0 and not q.limp():
			var d := q.global_position.distance_to(h.global_position)
			if d < r:
				r = d
				best = q
	return best

## Зажатый в капкане (свой герой): друг рядом держит E — быстро, один — только нажатиями; не жмёт — откат 4%/с.
func _trap_step(delta: float) -> void:
	for h: CharacterBody3D in people():
		if h.puppet or h.trap_id < 0 or h.trap_exit >= 0.0:
			continue
		var helped := false
		for f: CharacterBody3D in people():
			if f != h and not f.dead and f.helping == h and f.global_position.distance_to(h.global_position) < h.TRAP_HELP_R + 0.5:
				helped = true
				break
		if helped:
			h.help_k = minf(1.0, h.help_k + delta / traps.FRIEND_S)
		elif h.trap_solo <= 0.0:
			h.help_k = maxf(0.0, h.help_k - delta * traps.DECAY)

## Помощь, время без сознания, смерть — у всех игроков.
func _update_dead(delta: float) -> void:
	if wiped:
		return
	# E держит — поднимает друга
	hero.help_target = null if hero.limp() or sleeping or crossing or hero.carrying != null or hero.grip != hero.G_NONE or hero.trap_id >= 0 else _help_near(hero)
	_trap_step(delta)
	hero.helping = hero.help_target if hero.controls_enabled and (Keys.held("take") or help_key) else null
	var up := alive()
	for h: CharacterBody3D in people():
		if h.puppet:
			# чужой: хозяин сам решает, поднят он, погиб или ожил (мы получаем его состояние)
			if h.dead and not h.downed:
				h.gone_t += delta
			continue
		if not h.downed:
			if h.dead:
				h.gone_t += delta
			continue
		var helped := false
		for f: CharacterBody3D in up:
			helped = helped or (f.helping == h and f.global_position.distance_to(h.global_position) < h.HELP_R + 0.4)
		if helped:
			h.help_k += delta / h.HELP_S
			if h.help_k >= 1.0:
				_rescue(h)
			continue
		h.help_k = maxf(0.0, h.help_k - delta * 0.6)
		if up.is_empty():
			h.down_left = minf(h.down_left, ALONE_S)
			down_screen.hopeless = true
		h.down_left -= delta
		if h == hero and not down_screen.hopeless:
			# не ждать помощи
			var hold: bool = (Keys.held("jump") and not hero.ui_paused) or give_key
			down_screen.give_up = move_toward(down_screen.give_up, 1.0 if hold else 0.0, delta / (1.5 if hold else 0.5))
			if down_screen.give_up >= 1.0:
				h.down_left = 0.0
		if h.down_left <= 0.0 or h.global_position.y < terrain.alt0 - 40.0:
			_finish(h)
	if hero.dead and not hero.downed:
		dead_t += delta
		# последний живой погиб, пока этот наблюдал за ним, — всё заново
		if not wiped and alive().is_empty() and spectator != null and not spectator.own:
			_all_gone(0.0)
			return
		if spectator != null and not spectator.own and is_instance_valid(spectator.who):
			# мир грузится и звучит там, куда смотрим
			hero.global_position = spectator.who.global_position
	elif spectator != null and spectator.own and not hero.dead and hero.stun_t <= 0.0 and hero.lie_k < 0.12:
		_end_view()          # встал — снова своими глазами

const ALONE_S := 2.6           # помочь некому — столько лежит
var help_key := false          # проверки: «держит E» и «держит Пробел»
var give_key := false

## Друг поднял.
func _rescue(h: CharacterBody3D) -> void:
	h.get_up(h.HELP_HP)
	if h == hero:
		survival.warmth = maxf(survival.warmth, 30.0)
		hero.death_cause = hero.DEER_CAUSE
		sleeping = false
		down_screen.give_up = 0.0
		hero.controls_enabled = not get_tree().root.has_node("LoadScreen")

## Не дождался помощи: погиб. Вещи пропали; кто-то жив — наблюдаем за ним и ждём костра,
## не осталось никого — всё заново, с начального лагеря на новой горе.
func _finish(h: CharacterBody3D) -> void:
	h.downed = false
	h.gone_t = 0.0
	h.died_at = level
	trip.death(h)
	if h != hero:
		return
	survival.lose_all()
	dead_t = 0.0
	hero.set_meta("solid", [hero.collision_layer, hero.collision_mask])
	if alive().is_empty():
		_all_gone(4.6)
		return
	if spectator != null:
		spectator.drift = true
	var last: bool = level >= terrain.WALLS.size()      # дальше локаций нет — только корова
	down_screen.play_death(hero.death_cause, "Друг оживит тебя у костра" if at_top else "Друг оживит тебя, когда дойдёт до коровы" if last else "Друг оживит тебя у костра в следующей локации")
	hero.death_cause = hero.DEER_CAUSE
	death_tw = create_tween()
	death_tw.tween_interval(4.6)
	death_tw.tween_property(down_screen, "black", 1.0, 0.9)
	death_tw.tween_callback(func() -> void:
		down_screen.death_t = -1.0
		down_screen.dead_k = 0.0
		_watch_others())
	death_tw.tween_interval(0.25)
	death_tw.tween_property(down_screen, "black", 0.0, 0.8)

var death_tw: Tween
var seed_was := 0
## Живых не осталось: сохранение стирается, новая гора строится, пока идёт надпись.
func _all_gone(_s: float) -> void:
	wiped = true
	trip.wipe()
	Save.erase()
	seed_was = Net.world_seed
	if spectator != null:
		spectator.drift = true
	if death_tw != null:
		death_tw.kill()
		down_screen.black = 0.0
	down_screen.play_death(hero.death_cause if not hero.downed and dead_t < 0.1 else "Помочь больше некому", "", 2.2, "Все погибли" if people().size() > 1 else "Ты погиб")
	death_tw = create_tween()
	death_tw.tween_interval(WIPE_HOLD)
	death_tw.tween_property(down_screen, "black", 1.0, 0.35)
	death_tw.tween_callback(_end_trip)

## Экран уже чёрный: ждём итог (по сети — от хоста), показываем и начинаем новую гору.
func _end_trip() -> void:
	if trip.result.is_empty():
		await trip.done
	if netgame != null and netgame._left:      # хост пропал: уже уходим в меню (итог — в TripLog.last)
		return
	await _show_summary(trip.result)
	if not is_inside_tree():       # ушли в меню с экрана итогов
		return
	if netgame != null and netgame._left:
		return
	_start_over()

## Экран итогов (trip_screen.gd): ждём «Новая гора». По сети её начинает хост — у гостей по событию trip_go.
## Новая гора строится, только когда анимация итогов доиграла: иначе кадры тормозят.
var trip_ui: TripScreen
var trip_go := false
func _show_summary(sum: Dictionary) -> void:
	pause.close()
	var lead: bool = not Net.active or Net.is_host
	trip_ui = TripScreen.new()
	add_child(trip_ui)
	trip_ui.again.connect(func() -> void: trip_go = true)
	trip_ui.to_menu.connect(func() -> void: pause.leave_game())
	trip_ui.show_trip(sum, lead)
	down_screen.hush = true
	create_tween().tween_property(down_screen, "black", 0.0, 0.4)
	trip_summary.emit(sum)
	var tree := get_tree()
	var begun := false
	while not trip_go:
		if lead and not begun and trip_ui.finished():
			begun = true
			_new_mountain()
		await tree.process_frame
		if not is_inside_tree():
			return
	if lead and not begun:
		_new_mountain()
	if Net.active and Net.is_host:
		Net.send_event("trip_go", Net.world_seed)

func _new_mountain() -> void:
	if Net.active:
		Net.world_seed = Terrain.new_seed()
		Net.send_event("newseed", Net.world_seed)
		Prep.start(get_tree(), Net.world_seed)
	else:
		Prep.start(get_tree())

func _watch_others() -> void:
	if not hero.dead or hero.downed or (spectator != null and not spectator.own):
		return
	hero.visible = false
	hero.set_physics_process(false)
	hero.collision_layer = 0
	hero.collision_mask = 0
	hero.grip = hero.G_NONE
	if crossing:
		return          # идёт сценка — камеру даст её конец
	if spectator != null:
		spectator.queue_free()
	spectator = Spectator.new()
	add_child(spectator)
	spectator.setup(watchable, hero.cam_yaw)
	spectator.ready_at = func(x: float, z: float) -> bool: return terrain.ready_at(x, z)

## Группа ушла за стену, а он лежал без сознания: погиб, оживёт у костра нового лагеря.
func _left_behind(h: CharacterBody3D) -> void:
	h.downed = false
	h.gone_t = 0.0
	h.died_at = level - 1      # level уже новый, а погиб он в прошлой
	trip.death(h, TripLog.LEFT_CAUSE)
	if h != hero:
		return
	survival.lose_all()
	hero.death_cause = hero.DEER_CAUSE
	dead_t = 0.0
	hero.set_meta("solid", [hero.collision_layer, hero.collision_mask])
	_end_view()

## Новая игра: новая гора строится под экраном загрузки.
func _start_over() -> void:
	var tree := get_tree()
	var scr := LoadScreen.new()
	scr.name = "LoadScreen"
	tree.root.add_child(scr)
	await scr.fade_in().finished
	if Net.active and not Net.is_host:
		# новое зерно придёт от хоста
		var waited := 0.0
		while Net.world_seed == seed_was and waited < 12.0:
			await tree.process_frame
			waited += get_process_delta_time()
	var prep: Node = Prep.start(tree, Net.world_seed if Net.active else -1)
	while not prep.is_inside_tree():
		await tree.process_frame
	prep.terrain.hurry = true
	while prep.terrain.built < 1.0:
		scr.k = prep.terrain.built * 0.8
		await tree.process_frame
	scr.k = 0.85
	tree.reload_current_scene()

const HIDE_HOURS := 1.0       # столько игровых часов ночью на одном месте — и олень приходит искать (час = 25 с)
const HIDE_R := 10.0           # «на одном месте» — не дальше стольких метров
var hide_pos := Vector3.INF
var hide_h := 0.0
var hide_last := 0.0

## Засиделся ночью на одном месте — ближайший олень бежит туда искать.
func _update_hiding() -> void:
	var dh: float = fposmod(atmo.hour - hide_last, 24.0)
	hide_last = atmo.hour
	var hr: float = fmod(atmo.hour, 24.0)
	var night: bool = hr >= WerDeer.NIGHT_FROM or hr < WerDeer.NIGHT_TO
	if not terrain.is_snow_forest(level) or not night or hero.dead or hero.downed or sleeping or dh > 0.3 \
			or hide_pos == Vector3.INF or hero.global_position.distance_to(hide_pos) > HIDE_R:
		hide_pos = hero.global_position
		hide_h = 0.0
		return
	hide_h += dh
	var best: Node3D = null
	for d in deer:
		if not is_instance_valid(d) or not d.night:
			continue
		if d.state in [WerDeer.CHASE_S, WerDeer.ATTACK, WerDeer.STARE, WerDeer.HUNT]:
			if d.state != WerDeer.HUNT and d.h_dist < 80.0 or d.state == WerDeer.HUNT:
				hide_h = 0.0       # его и так уже нашли или ищут
				return
		elif d.state != WerDeer.TRANSFORM and terrain.is_snow_forest(d.home_loc) and (best == null or d.h_dist < best.h_dist):
			best = d
	if hide_h >= HIDE_HOURS and best != null:
		hide_h = 0.0
		if netgame != null and not Net.is_host:
			netgame.mobs.hide_request(hero.global_position)      # олени у хоста
		else:
			best.start_hunt(hero.global_position)

func _update_deer(delta: float) -> void:
	_update_hiding()
	if deer_cam and deer.size() > 0:
		var d0: Node3D = deer[0]
		var a: float = d0.rotation.y + deer_cam_a
		var cp: Vector3 = d0.global_position + Vector3(-sin(a), 0, -cos(a)) * deer_cam_d
		cp.y = maxf(terrain.height_at(cp.x, cp.z), d0.global_position.y) + 1.6
		deer_cam.global_position = cp
		deer_cam.look_at(d0.global_position + Vector3(0, 1.0 if not d0.night else 2.0, 0), Vector3.UP)
	if OS.has_environment("DEERLOG") and Engine.get_process_frames() % 30 == 0 and deer.size() > 0:
		var d0: Node3D = deer[0]
		print("f=", Engine.get_process_frames(), " deer st=", d0.state, " night=", d0.night, " pos=", d0.global_position.round(), " dist=", snappedf(d0.global_position.distance_to(hero.global_position), 0.1), " see=", d0._can_see(hero))
	if hurt_flash:
		hurt_flash.color.a = maxf(0.0, hurt_flash.color.a - delta * 0.9)
	var hr: float = fmod(atmo.hour, 24.0)
	if not terrain.is_snow_forest(level):
		pass        # оборотни только в Снежном лесу
	elif hr >= WerDeer.NIGHT_FROM - 0.5 and hr < WerDeer.NIGHT_FROM and deer_night_warned != atmo.day * 10 + 1:
		deer_night_warned = atmo.day * 10 + 1
		_toast("Слышен хруст костей в лесу… Скорее к огню!")
	elif hr >= WerDeer.NIGHT_FROM and hr < WerDeer.NIGHT_FROM + 0.4 and deer_night_warned != atmo.day * 10 + 2:
		deer_night_warned = atmo.day * 10 + 2
		_toast("Олени-оборотни вышли на охоту. Держись у огня!")

var stamina_bar: ProgressBar
var crosshair: Control
var power: Control           # сила броска вокруг прицела

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	# полоска сил: видна, когда силы тратятся
	stamina_bar = ProgressBar.new()
	stamina_bar.show_percentage = false
	stamina_bar.max_value = 100.0
	stamina_bar.size = Vector2(260, 14)
	stamina_bar.anchor_left = 0.5
	stamina_bar.anchor_right = 0.5
	stamina_bar.anchor_top = 1.0
	stamina_bar.anchor_bottom = 1.0
	stamina_bar.offset_left = -130
	stamina_bar.offset_right = 130
	stamina_bar.offset_top = -216
	stamina_bar.offset_bottom = -202
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.05, 0.05, 0.08, 0.55)
	bg.set_corner_radius_all(7)
	var fg := StyleBoxFlat.new()
	fg.bg_color = Color(1.0, 0.78, 0.25)
	fg.set_corner_radius_all(7)
	stamina_bar.add_theme_stylebox_override("background", bg)
	stamina_bar.add_theme_stylebox_override("fill", fg)
	layer.add_child(stamina_bar)
	# прицел: точка и кольцо по центру экрана
	crosshair = Control.new()
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(crosshair)
	power = preload("res://scripts/hud_power.gd").new()
	layer.add_child(power)
	for r in [[5.0, true], [15.0, false]]:
		var p := Panel.new()
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(int(r[0]))
		sb.draw_center = r[1]
		sb.bg_color = Color(1, 1, 1)
		sb.border_color = Color(1, 1, 1)
		sb.set_border_width_all(0 if r[1] else 2)
		sb.shadow_color = Color(0, 0, 0, 0.5)
		sb.shadow_size = 2
		p.add_theme_stylebox_override("panel", sb)
		p.size = Vector2(r[0] * 2, r[0] * 2)
		p.position = -p.size * 0.5
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		crosshair.add_child(p)
	clock = HudClock.new()
	layer.add_child(clock)
	_build_survival_hud(layer)
	get_viewport().size_changed.connect(_hud_fit)
	_hud_fit()

## Ячейки, название вещи и подсказки E/ПКМ/Q — крупнее в 1,8 раза (решение 20.12.2026).
## На маленьком окне чуть меньше (1280×720 — ×1,44), на большом — до ×2,16, чтобы не налезать на полоски слева.
const HUD_K := 1.8
func hud_scale() -> float:
	var vp := get_viewport().get_visible_rect().size
	return HUD_K * clampf(minf(vp.y / 900.0, vp.x / 1600.0), 0.8, 1.2)

func _hud_fit() -> void:
	if hotbar_row == null:
		return
	var s := hud_scale()
	var half := (HudSlot.SIDE * 4.0 + 12.0 * 3.0) * 0.5 * s
	hotbar_row.offset_left = -half
	hotbar_row.offset_right = half
	hotbar_row.offset_top = -(22.0 + HudSlot.SIDE) * s
	hotbar_row.offset_bottom = -22.0 * s
	hotbar_row.add_theme_constant_override("separation", int(12.0 * s))
	for c in hotbar:
		c.s = s
	prompt.s = s
	# полоска сил — под ячейками (над ними теперь название и подсказки, 20.12.2026)
	var sw := 150.0 * s
	stamina_bar.offset_left = -sw * 0.5
	stamina_bar.offset_right = sw * 0.5
	stamina_bar.offset_bottom = -7.0 * s
	stamina_bar.offset_top = -13.0 * s
	# полоски здоровья/тепла/еды и часы — крупнее вместе с ячейками (замечания арт-директора 20.12.2026):
	# при 900 строк полоска 26 px, рисунок 42 px, часы ×1,4; длина — сколько влезает до ячеек (≈400)
	var b := s / HUD_K
	var icon := HudIcon.SIDE * 42.0 / 38.0 * b
	var gap := 10.0 * b
	var room := (get_viewport().get_visible_rect().size.x * 0.5 - half) - 22.0 - icon - gap - 18.0
	var bw := minf(400.0 * b, room)
	for q in bar_rows:
		q[0].s = icon / HudIcon.SIDE
		q[1].custom_minimum_size = Vector2(bw, 26.0 * b)
		q[2].add_theme_constant_override("separation", int(gap))
		for st in ["background", "fill"]:
			(q[1].get_theme_stylebox(st) as StyleBoxFlat).set_corner_radius_all(int(13.0 * b))
	(warm_extra.get_theme_stylebox("fill") as StyleBoxFlat).set_corner_radius_all(int(13.0 * b))
	warm_extra_label.add_theme_font_size_override("font_size", int(18.0 * b))
	warm_extra_label.offset_left = -80.0 * b
	warm_extra_label.offset_right = -8.0 * b
	var bh := icon * 3.0 + 8.0 * b * 2.0
	bars_box.add_theme_constant_override("separation", int(8.0 * b))
	bars_box.offset_right = 22.0 + icon + gap + bw
	bars_box.offset_bottom = -20.0
	bars_box.offset_top = -20.0 - bh
	hud_buffs.set("s", b * 1.2)
	hud_buffs.offset_bottom = bars_box.offset_top - 6.0
	hud_buffs.offset_top = hud_buffs.offset_bottom - 64.0 * b * 1.2
	hud_buffs.offset_right = 22.0 + 400.0 * b
	clock.s = 1.4 * b

# ---------- тепло, топливо, жаровня ----------
const HudIcon := preload("res://scripts/hud_icon.gd")
var warm_icon: HudIcon     # огонёк у полоски тепла
var warm_bar: ProgressBar
var warm_extra: ProgressBar      # запас тепла от термоса — золотом поверх полоски
var warm_extra_label: Label      # сколько запаса сверх 100, если больше нуля
var hp_bar: ProgressBar
var food_bar: ProgressBar      # сытость (голод, 02.12.2026)
var food_icon: HudIcon
var frost: ColorRect
const HudSlot := preload("res://scripts/hud_slot.gd")
const ItemIcons := preload("res://scripts/item_icons.gd")
var hotbar: Array[HudSlot] = []
var hotbar_row: HBoxContainer   # ряд ячеек (размер — _hud_fit)
var hud_own := []
var bars_box: VBoxContainer     # полоски здоровья/тепла/еды (размер — _hud_fit)
var bar_rows := []              # [[рисунок, полоска, ряд], ...]
var pen: Node3D                # загон у избушки (scripts/pen.gd)
var intro_pose: Array = []    # поза героя до заставки: её шлём друзьям, пока идёт заставка (стоит на месте)
var intro_on := false          # идёт заставка (scripts/intro.gd): куклы друзей скрыты, время суток по сети не трогаем
var cabin_node: Node3D         # избушка лагеря
var fade: ColorRect
var fade_label: Label
var sleeping := false
var evening_warned_day := -1
const HudPrompt := preload("res://scripts/hud_prompt.gd")
const EmoteWheel := preload("res://scripts/emote_wheel.gd")
var emote_wheel: Control
var prompt: HudPrompt         # название предмета и подсказка над ячейками

func _build_survival_hud(layer: CanvasLayer) -> void:
	var box := VBoxContainer.new()
	bars_box = box
	box.anchor_top = 1.0
	box.anchor_bottom = 1.0
	box.offset_left = 22
	box.offset_top = -136
	box.offset_right = 400
	box.offset_bottom = -20
	box.add_theme_constant_override("separation", 6)
	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 10)
	var hcap := HudIcon.new()
	hcap.setup("heart")
	hrow.add_child(hcap)
	hp_bar = ProgressBar.new()
	hp_bar.show_percentage = false
	hp_bar.max_value = 100.0
	hp_bar.custom_minimum_size = Vector2(250, 19)
	hp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var hbg := StyleBoxFlat.new()
	hbg.bg_color = Color(0.05, 0.05, 0.08, 0.55)
	hbg.set_corner_radius_all(10)
	var hfg := StyleBoxFlat.new()
	hfg.bg_color = Color(0.85, 0.15, 0.15)
	hfg.set_corner_radius_all(10)
	hp_bar.add_theme_stylebox_override("background", hbg)
	hp_bar.add_theme_stylebox_override("fill", hfg)
	hrow.add_child(hp_bar)
	box.add_child(hrow)
	bar_rows.append([hcap, hp_bar, hrow])
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	warm_icon = HudIcon.new()
	warm_icon.setup("flame")
	row.add_child(warm_icon)
	warm_bar = ProgressBar.new()
	warm_bar.show_percentage = false
	warm_bar.max_value = 100.0
	warm_bar.custom_minimum_size = Vector2(250, 19)
	warm_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.05, 0.05, 0.08, 0.55)
	bg.set_corner_radius_all(10)
	var fg := StyleBoxFlat.new()
	fg.bg_color = Color(1.0, 0.55, 0.25)
	fg.set_corner_radius_all(10)
	warm_bar.add_theme_stylebox_override("background", bg)
	warm_bar.add_theme_stylebox_override("fill", fg)
	row.add_child(warm_bar)
	warm_extra = ProgressBar.new()
	warm_extra.show_percentage = false
	warm_extra.max_value = 100.0   # запас до +100 (потолок 200)
	warm_extra.mouse_filter = Control.MOUSE_FILTER_IGNORE
	warm_extra.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var ebg := StyleBoxEmpty.new()
	var efg := StyleBoxFlat.new()
	efg.bg_color = Color(1.0, 0.86, 0.3)
	efg.set_corner_radius_all(10)
	warm_extra.add_theme_stylebox_override("background", ebg)
	warm_extra.add_theme_stylebox_override("fill", efg)
	warm_bar.add_child(warm_extra)
	# «+N» запаса — внутри полоски у правого края (не вылезает к ячейкам)
	warm_extra_label = Label.new()
	warm_extra_label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.7))
	warm_extra_label.add_theme_color_override("font_outline_color", Color(0.25, 0.12, 0.0, 0.9))
	warm_extra_label.add_theme_constant_override("outline_size", 5)
	warm_extra_label.anchor_left = 1.0
	warm_extra_label.anchor_right = 1.0
	warm_extra_label.anchor_bottom = 1.0
	warm_extra_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	warm_extra_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	warm_extra_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	warm_bar.add_child(warm_extra_label)
	box.add_child(row)
	bar_rows.append([warm_icon, warm_bar, row])
	# сытость
	var frow := HBoxContainer.new()
	frow.add_theme_constant_override("separation", 10)
	food_icon = HudIcon.new()
	food_icon.setup("food")
	frow.add_child(food_icon)
	food_bar = ProgressBar.new()
	food_bar.show_percentage = false
	food_bar.max_value = 100.0
	food_bar.custom_minimum_size = Vector2(250, 19)
	food_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var fbg := StyleBoxFlat.new()
	fbg.bg_color = Color(0.05, 0.05, 0.08, 0.55)
	fbg.set_corner_radius_all(10)
	var ffg := StyleBoxFlat.new()
	ffg.bg_color = Color(0.86, 0.62, 0.30)
	ffg.set_corner_radius_all(10)
	food_bar.add_theme_stylebox_override("background", fbg)
	food_bar.add_theme_stylebox_override("fill", ffg)
	frow.add_child(food_bar)
	box.add_child(frow)
	bar_rows.append([food_icon, food_bar, frow])
	layer.add_child(box)
	# 4 ячейки инвентаря внизу по центру
	var bar := HBoxContainer.new()
	hotbar_row = bar
	bar.anchor_left = 0.5
	bar.anchor_right = 0.5
	bar.anchor_top = 1.0
	bar.anchor_bottom = 1.0
	bar.offset_left = -186
	bar.offset_right = 186
	bar.offset_top = -106
	bar.offset_bottom = -22
	bar.add_theme_constant_override("separation", 12)
	layer.add_child(bar)
	var icons := ItemIcons.new()
	add_child(icons)
	for i in 4:
		var cell := HudSlot.new()
		cell.num = i + 1
		cell.icons = icons
		bar.add_child(cell)
		hotbar.append(cell)
	# что сейчас действует (съел шоколад, перчик) — над полосками
	hud_buffs = HudBuffs.new()
	hud_buffs.icons = icons
	hud_buffs.anchor_top = 1.0
	hud_buffs.anchor_bottom = 1.0
	hud_buffs.offset_left = 22
	hud_buffs.offset_right = 400
	hud_buffs.offset_top = -180
	hud_buffs.offset_bottom = -116
	layer.add_child(hud_buffs)
	hud_own = [box, bar, hud_buffs]
	prompt = HudPrompt.new()
	layer.add_child(prompt)
	emote_wheel = EmoteWheel.new()      # колесо жестов (R)
	emote_wheel.chosen.connect(func(id: String) -> void: hero.start_emote(id))
	layer.add_child(emote_wheel)
	# затемнение для сна
	fade = ColorRect.new()
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.color = Color(0.02, 0.03, 0.06, 0.0)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(fade)
	fade_label = _hud_label("", 30)
	fade_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fade_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	fade_label.modulate.a = 0.0
	layer.add_child(fade_label)
	# иней по краям экрана, когда холодно
	frost = ColorRect.new()
	frost.set_anchors_preset(Control.PRESET_FULL_RECT)
	frost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
uniform float amount = 0.0;
float h(vec2 p){ return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p){
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y);
}
void fragment(){
	vec2 uv = UV - 0.5;
	uv.x *= 1.6;
	float r = length(uv) * 1.3;
	float n = vn(UV * 9.0) * 0.5 + vn(UV * 23.0) * 0.25;
	float edge = smoothstep(1.0 - amount * 0.35, 1.25, r + n * 0.25);
	COLOR = vec4(0.86, 0.94, 1.0, edge * amount * 0.6);
}"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	frost.material = sm
	layer.add_child(frost)
	layer.move_child(frost, 0)   # иней под надписями
	# красная вспышка по краям экрана при ударе
	hurt_flash = ColorRect.new()
	hurt_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	hurt_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hurt_flash.color = Color(1, 1, 1, 0.0)
	var hs := Shader.new()
	hs.code = """shader_type canvas_item;
void fragment(){
	vec2 uv = UV - 0.5;
	uv.x *= 1.6;
	float e = smoothstep(0.25, 0.95, length(uv));
	COLOR = vec4(0.75, 0.0, 0.02, (0.25 + e * 0.75) * COLOR.a);
}"""
	var hsm := ShaderMaterial.new()
	hsm.shader = hs
	hurt_flash.material = hsm
	layer.add_child(hurt_flash)

func _hud_label(text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(1, 1, 1))
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.08))
	l.add_theme_constant_override("outline_size", 6)
	return l

## Всплывающие надписи посреди экрана убраны (решение 30.11.2026): события приходят, но не показываются.
func _toast(_msg: String) -> void:
	pass

## Ночёвка: экран темнеет, проходит ночь, утро.
var sleep_tw: Tween
func _on_sleep() -> void:
	if netitems != null:
		netitems.sleep_request()        # по сети: утро наступает, когда легли все живые
		return
	if sleeping:
		return
	sleeping = true
	hero.controls_enabled = false
	hero.velocity = Vector3.ZERO
	var by_fire: bool = survival.near_fire
	fade_label.text = "Спишь у костра…" if by_fire else "Спишь у жаровни…"
	var tw := create_tween()
	sleep_tw = tw
	tw.tween_property(fade, "color:a", 1.0, 1.0)
	tw.parallel().tween_property(fade_label, "modulate:a", 1.0, 1.0)
	tw.tween_interval(0.6)
	tw.tween_callback(func() -> void:
		var r: Dictionary = survival.sleep_until_morning()
		if by_fire and camp != null and camp.fire_at.distance_to(hero.global_position) < survival.FIRE_R + 1.0:
			camp.flare()
			_save()
		# сон здоровье не лечит — только еда (решение 30.11.2026)
		atmo._update(0.0)
		if r.full:
			fade_label.text = "Утро. %s" % atmo.clock_text()
		else:
			fade_label.text = "Жаровня догорела ночью — проснулся от холода. %s" % atmo.clock_text())
	tw.tween_interval(1.6)
	tw.tween_property(fade, "color:a", 0.0, 1.0)
	tw.parallel().tween_property(fade_label, "modulate:a", 0.0, 1.0)
	tw.tween_callback(func() -> void:
		hero.controls_enabled = true
		sleeping = false)

func _update_survival(delta: float) -> void:
	if survival == null:
		return
	var w: float = survival.warmth
	warm_bar.value = w
	var extra: float = w - survival.WARMTH_MAX
	warm_extra.value = extra       # золотая полоска полная при +100
	warm_extra_label.text = "+%d" % roundi(extra) if extra >= 0.5 else ""
	hp_bar.value = hero.hp
	food_bar.value = survival.food
	food_icon.cold = survival.food < 20.0      # проголодался — ножка тускнеет
	var low := w < 25.0
	warm_icon.cold = low
	(warm_bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = Color(0.55, 0.8, 1.0) if low else Color(1.0, 0.55, 0.25)
	# ячейки: выбранная светится
	for i in hotbar.size():
		hotbar[i].put(survival.slots[i], i == survival.selected)
	hud_buffs.put(survival.buff_list())
	var tips := []
	if hero.carried_by != 0 and not hero.dead:
		tips.append(Keys.name("jump") + " — вырваться")
	if not sleeping and not hero.limp():
		tips.append_array(survival.hints())
		if snow != null and snow.has_ball:
			tips.append(Keys.name("throw") + " — бросить снежок")
		elif snow != null and snow.make_t >= 0.0:
			tips.append("Лепишь снежок…")
		elif snow != null and snow.can_here and survival.hint_q.is_empty() and hero.cam_pitch < -0.5:
			tips.append(Keys.name("snow") + " (держи) — слепить снежок")
		if survival.can_sleep():
			tips.append(Keys.name("sleep") + " — лечь спать до утра")
	survival.show_focus(survival.hint_q if not sleeping and not hero.limp() else [])   # слабая подсветка того, что возьмёт E
	# лежит или наблюдает — своих полосок и ячеек не видно; фотоаппарат в руке или открыт блокнот —
	# тоже прячем (за ~0,15 с), а с фотоаппаратом ещё и название с подсказками (замечания 20.12.2026)
	var cam_on: bool = photo != null and photo.active()
	var book_on: bool = book != null and book.is_open
	var own_a := move_toward(hud_own[0].modulate.a, 0.0 if hero.dead or cam_on or book_on else 1.0, delta * (7.0 if cam_on or book_on else 3.0))
	for n: Control in hud_own:
		n.modulate.a = own_a
	prompt.modulate.a = move_toward(prompt.modulate.a, 0.0 if cam_on or book_on else 1.0, delta * 7.0)
	clock.modulate.a = move_toward(clock.modulate.a, 0.0 if cam_on else 1.0, delta * 7.0)   # не лезет в рамку видоискателя
	prompt.put("" if hero.limp() else survival.held_id(), tips)
	# вечером напоминаем про ночлег
	var hr: float = fmod(atmo.hour, 24.0)
	if hr >= 19.0 and hr < 19.5 and evening_warned_day != atmo.day:
		evening_warned_day = atmo.day
		_toast("Темнеет. Найди место для лагеря: поставь жаровню и разожги её. Спать можно ближе к полуночи")
	hero.hold_item = "" if hero.limp() or hero.carrying != null else ("snowball" if snow != null and snow.busy() else survival.held_id())
	hero.boombox_on = survival.boombox_on()
	hero.boombox_worn = survival.boombox_any_on()
	# холодно — медленнее; совсем замёрз — еле идёт
	hero.cold_slow = lerpf(0.55, 1.0, clampf(w / 30.0, 0.0, 1.0))
	(frost.material as ShaderMaterial).set_shader_parameter("amount", clampf((45.0 - w) / 45.0, 0.0, 1.0) * own_a)

## Первый лагерь (20.12.2026): у жаровни — фотоаппарат, бумбокс (играет) и записки путника. С другой стороны от вязанок веток,
## лицом к крыльцу, откуда выходят игроки. У всех игроков в одних и тех же точках (номер вещи в сети — по точке).
func _camp_gear(sp: Vector3) -> void:
	if camp == null:
		return
	var c: Vector3 = camp.brazier_spot()
	var f: Vector3 = camp.fire_at
	var side := Vector3(c.z - f.z, 0, f.x - c.x).normalized()
	var tf := (f - c).normalized()
	for q in [["camera", c - side * 0.95 + tf * 0.15, 0.0], ["boombox", c - side * 1.9 - tf * 0.35, 1.0], ["notebook", c - side * 1.05 - tf * 0.75, 0.0]]:
		var p: Vector3 = q[1]
		p.y = terrain.height_at(p.x, p.z)
		var to := sp - p
		var yaw := atan2(-to.x, -to.z) if q[0] == "camera" else atan2(to.x, to.z)   # у фотоаппарата перед −Z, у бумбокса +Z
		if q[0] == "notebook":
			yaw += PI + 0.35             # лежит чуть наискосок, надписью к крыльцу
		loot.add_at(q[0], p, yaw, q[2])

func _add_blocker(pos: Vector3, size: Vector3, yaw: float) -> void:
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	b.add_child(cs)
	add_child(b)
	b.global_position = pos
	b.rotation.y = yaw

func _place_model(path: String, pos: Vector3, height: float, yaw: float, anim := "") -> Node3D:
	var ps: PackedScene = load(path)
	if ps == null:
		push_warning("Нет модели: " + path)
		return null
	var n: Node3D = ps.instantiate()
	add_child(n)
	# подгоняем размер под нужную высоту
	var aabb := _aabb(n, Transform3D.IDENTITY)
	var s := height / maxf(aabb.size.y, 0.001)
	n.scale = Vector3(s, s, s)
	n.rotation.y = yaw
	n.global_position = Vector3(pos.x, terrain.height_at(pos.x, pos.z) - aabb.position.y * s, pos.z)
	if anim != "":
		var ap := n.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if ap:
			var name := anim
			if not ap.has_animation(name):
				for a in ap.get_animation_list():
					if a.ends_with(anim):
						name = a
						break
			if ap.has_animation(name):
				ap.get_animation(name).loop_mode = Animation.LOOP_LINEAR
				ap.play(name)
	return n

func _aabb(n: Node, xf: Transform3D) -> AABB:
	var t := xf
	if n is Node3D:
		t = xf * (n as Node3D).transform
	var box := AABB()
	var has := false
	if n is MeshInstance3D and (n as MeshInstance3D).mesh:
		box = t * (n as MeshInstance3D).get_aabb()
		has = true
	for c in n.get_children():
		var cb := _aabb(c, t)
		if cb.size != Vector3.ZERO:
			box = cb if not has else box.merge(cb)
			has = true
	return box

# ---------- видео-демо для показа (--demo=crevview / --demo=crevfall, --quitat=кадр) ----------
var demo := ""
var demo_cam: Camera3D
var demo_f := 0
var demo_quit := 0
var demo_c: Array
func _demo_setup() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--demo="):
			demo = a.substr(7)
		if a.begins_with("--quitat="):
			demo_quit = a.substr(9).to_int()
	if demo == "":
		return
	demo_cam = Camera3D.new()
	demo_cam.far = 9000.0
	demo_cam.fov = 60.0
	add_child(demo_cam)
	demo_cam.current = true
	hero.set_first_person(false)
	if demo == "crevview":
		demo_c = terrain.crevasses[1]
		_jump(Vector2(demo_c[0].x, demo_c[0].z))
		hero.global_position = demo_c[0] + Vector3(-demo_c[1].z, 0, demo_c[1].x) * 40.0 + Vector3(0, 30, 0)
	elif demo == "crevfall":
		demo_c = terrain.crevasses[2]
		_jump(Vector2(demo_c[0].x, demo_c[0].z))
		var side: Vector3 = Vector3(-demo_c[1].z, 0, demo_c[1].x)
		var p: Vector3 = demo_c[0] + side * 11.0
		hero.global_position = Vector3(p.x, terrain.height_at(p.x, p.z) + 0.3, p.z)
		hero.auto_yaw = atan2(side.x, side.z)
		hero.model.rotation.y = hero.auto_yaw
		hero.auto_stop_at = 99.0

func _demo_step() -> void:
	if demo == "":
		return
	demo_f += 1
	var c: Vector3 = demo_c[0]
	var along: Vector3 = demo_c[1]
	var side := Vector3(-along.z, 0, along.x)
	if demo == "crevview":
		# облёт открытой трещины
		var a := demo_f * 0.006
		var r := 18.0
		var off := (along * cos(a) + side * sin(a)) * r
		var cp := c + off
		cp.y = maxf(terrain.height_at(cp.x, cp.z), c.y) + 7.0
		demo_cam.global_position = cp
		demo_cam.look_at(c + Vector3(0, -3.0, 0), Vector3.UP)
	elif demo == "crevfall":
		if demo_f == 25:
			hero.auto_walk = true
		var hp := hero.global_position
		# камера сбоку, чуть сверху; когда упал — заглядывает в трещину
		var fell := hp.y < c.y - 2.0
		var want := c + along * 15.0 + side * 6.0 + Vector3(0, 7.0, 0)
		if fell:
			want = c + along * 5.0 + side * 1.0 + Vector3(0, 5.0, 0)
		# не залезать в склон
		want.y = maxf(want.y, terrain.height_at(want.x, want.z) + 3.0)
		if demo_f == 1:
			demo_cam.global_position = want
		demo_cam.global_position = demo_cam.global_position.lerp(want, 0.04)
		demo_cam.look_at(hp + Vector3(0, 0.8, 0), Vector3.UP)
		# в трещине больше не идёт
		if fell and hero.auto_walk:
			hero.auto_walk = false
	if demo_quit > 0 and demo_f >= demo_quit:
		get_tree().quit()

# BENCH=1: замер плавности — герой сам бежит 40 с, в конце пишет время кадров (только для проверки)
var bench_t := 0.0
var bench_ms := []
func _bench(delta: float) -> void:
	bench_t += delta
	hero.auto_walk = true
	hero.auto_run_after = 0.1
	if Engine.get_process_frames() > 60:
		bench_ms.append(delta * 1000.0)
	if bench_t > 40.0:
		bench_ms.sort()
		var n := bench_ms.size()
		print("BENCH frames=", n, " median=", snappedf(bench_ms[n / 2], 0.1), " p95=", snappedf(bench_ms[int(n * 0.95)], 0.1), " max=", snappedf(bench_ms[n - 1], 0.1),
			" рывков>30мс=", bench_ms.filter(func(m): return m > 30.0).size())
		get_tree().quit()

func _process(_delta: float) -> void:
	_yeti_hunt(_delta)
	_den_roar(_delta)
	if OS.has_environment("BENCH"):
		_bench(_delta)
	if OS.has_environment("PASSTEST"):
		_pass_test(_delta)
	if OS.has_environment("CAVETEST"):
		_cave_test()
	if OS.has_environment("WALKTEST"):
		_walk_test(_delta)
	if hero and locations:
		_update_dead(_delta)
		_update_camp()
		_update_next_camp()
	# страховка: если всё же провалился под землю — обратно в лагерь
	if hero and not hero.dead and hero.global_position.y < terrain.alt0 - 40.0:
		hero.global_position = spawn_pos
		hero.velocity = Vector3.ZERO
	if hero and crosshair:
		# белый с кольцом — руки долетят; серая точка — далеко или нет сил
		var ok: bool = hero.aim_ok and hero.stamina >= hero.THROW_COST * 0.5 and not hero.arms_frozen
		var beast: bool = is_instance_valid(hero.aim_beast) and not hero.arms_frozen
		ok = ok or beast
		crosshair.get_child(0).modulate = Color(1, 1, 1, 0.95) if ok else Color(1, 1, 1, 0.45)
		crosshair.get_child(1).visible = ok
		crosshair.get_child(1).modulate = Color(1.0, 0.7, 0.35) if beast else (Color(0.6, 1.0, 0.6) if ok else Color.WHITE)
		crosshair.visible = map_cam == null and not hero.limp() and hero.controls_enabled
	if hero and stamina_bar:
		stamina_bar.value = hero.stamina
		var show: bool = hero.stamina < hero.STAMINA_MAX - 0.5 or hero.grip != hero.G_NONE
		stamina_bar.modulate.a = move_toward(stamina_bar.modulate.a, 1.0 if show else 0.0, 0.05)
		var low: bool = hero.stamina < 30.0
		(stamina_bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = Color(0.95, 0.3, 0.2) if low else Color(1.0, 0.78, 0.25)
	_update_survival(_delta)
	_update_deer(_delta)
	_update_location()
	if hero and atmo:
		atmo.hero_height = hero.global_position.y
		atmo.snow_land = smoothstep(0.0, -60.0, terrain.ring_s(hero.global_position.x, hero.global_position.z))      # за первой стеной всегда снежит
		atmo.wind_k = terrain.crag_mask(hero.global_position.x, hero.global_position.z)      # Вершина: горный ветер и позёмка
		if atmo.cloud_layers.is_empty():
			atmo.make_cloud_sea(terrain.height_at(terrain.SUMMIT.x, terrain.SUMMIT.y))
		atmo.summit_k = smoothstep(-40.0, -260.0, terrain.wall_s(terrain.WALLS.size() - 1, hero.global_position.x, hero.global_position.z))
		clock.put(atmo.time_text(), "День %d · %s" % [atmo.day, atmo.WEATHER_NAMES[atmo.weather]])
	if OS.has_environment("PERF") and Engine.get_process_frames() % 60 == 0 and Engine.get_process_frames() > 0:
		print("fps=", Engine.get_frames_per_second(),
			" tris=", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
			" draws=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			" objs=", Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
			" phys_ms=", snappedf(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, 0.01),
			" proc_ms=", snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.01),
			" vram_mb=", int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576))
	if map_cam:
		atmo.env.fog_enabled = false
		for ml in map_labels:
			var pos: Vector2 = map_cam.unproject_position(ml[1])
			ml[0].position = pos - Vector2(ml[0].size.x * 0.5, 12)
	_demo_step()
	if shot_path == "" or shot_path == "movie":
		return
	frames += 1
	if frames == 40 and "--sleep" in OS.get_cmdline_user_args():
		_on_sleep()
	if frames == 20 and "--aval" in OS.get_cmdline_user_args():
		print("aval started: ", hazards.start_avalanche())
	if shot_view == "avalcam" and hazards.avals.size() > 0:
		if aval_cam == null:
			aval_cam = Camera3D.new()
			aval_cam.far = 9000.0
			add_child(aval_cam)
			aval_cam.current = true
		var ap: Vector3 = hazards.avals[0][0].global_position
		var dn: Vector3 = hazards.avals[0][5]
		var sd := Vector3(-dn.z, 0, dn.x)
		aval_cam.global_position = ap + sd * 45.0 + dn * 25.0 + Vector3(0, 14, 0)
		aval_cam.look_at(ap + Vector3(0, 3, 0), Vector3.UP)
	if "--aval" in OS.get_cmdline_user_args() and frames % 20 == 0:
		for av in hazards.avals:
			print("f=", frames, " aval ", av[0].global_position, " v=", snappedf(av[1], 0.1), " hero ", hero.global_position)
	if arg_climb > 0.0 and frames % 30 == 0:
		print("t=", frames, " pos=", hero.global_position, " grip=", hero.grip, " st=", snappedf(hero.stamina, 0.1))
	if frames == shot_frames:
		var img := get_viewport().get_texture().get_image()
		img.save_png(shot_path)
		print("hero_pos=", hero.global_position, " grip=", hero.grip, " gt=", snappedf(hero.grip_t, 0.01))
		if hero.grip != hero.G_NONE:
			print("anchor_scr=", hero.camera.unproject_position(hero.anchor), " tipL=", hero.camera.unproject_position(hero.axe_tip[0]), " tipR=", hero.camera.unproject_position(hero.axe_tip[1]))
		get_tree().quit()

# ---------- переход между локациями ----------
## Экран загрузки остался с меню: убрать, когда земля и лес вокруг лагеря готовы.
func _leave_load_screen() -> void:
	var scr := get_tree().root.get_node_or_null("LoadScreen")
	if scr == null:
		return
	hero.controls_enabled = false
	locations.busy_budget = 9000
	var t0 := Time.get_ticks_msec()
	while not locations.near_ready(hero.global_position, 320.0) and Time.get_ticks_msec() - t0 < 20000:
		scr.k = 0.85 + 0.15 * locations.progress(hero.global_position, 320.0)
		await get_tree().process_frame
		if not is_inside_tree():      # хост вышел, пока мы грузились: мир уже убирают
			return
	locations.busy_budget = 0
	hero.controls_enabled = true
	scr.leave()

func _build_pass_hud() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	place_title = PlaceTitle.new()
	layer.add_child(place_title)
	down_screen = DownScreen.new()
	down_screen.hero = hero
	down_screen.people = people
	down_screen.spectator = func() -> Node3D: return spectator
	add_child(down_screen)
	survival.people = people
	hero.stunned.connect(_on_stunned)

var crossing := false          # все переходят в новую локацию
## Первый дошёл до черты: все живые сразу здесь (он впереди, остальные сзади него), проходы завалило,
## за проходом лагерь, всплывает название места.
func _on_entered(l: int) -> void:
	if Net.active:
		print("[сеть] вход в локацию ", l, " первый: ", locations.first, " ", [locations.first.global_position if locations.first else null], " я: ", hero.global_position)
	level = l
	crossing = true
	var lead: CharacterBody3D = locations.first if locations.first != null else hero
	var group: Array = alive()
	group.erase(lead)
	group.push_front(lead)
	for h in people():
		if h.downed:
			_left_behind(h)
	for h in group:
		h.on_ice = l > 0
	hero.on_ice = l > 0
	var p := lead.global_position
	var n := -1
	var best := INF
	for i in terrain.tunnels.size():
		if terrain.tunnels[i][5] == l - 1:
			var d := absf(terrain.tunnels[i][0] - p.x)
			if d < best:
				best = d
				n = i
	if camp_next != null:
		camp_next.queue_free()
		camp_next = null
	camp_next_n = -1
	_put_camp(n)
	# внизу больше никого нет; жаровня (она одна на всю игру), если её не несут, ждёт в новом лагере
	chunks.clear_below(l)
	var bp: Vector3 = brazier.ground_pos
	if brazier.holder == null and terrain.wall_s(l - 1, bp.x, bp.z) > -(terrain.WALL_T + 6.0):
		var bs: Vector3 = camp.brazier_spot()
		bs.y = terrain.height_at(bs.x, bs.z)
		brazier.to_camp(bs)
	# спал, летел, падал — всё прервано
	if sleep_tw != null and not hero.dead:
		sleep_tw.kill()
		sleeping = false
		fade_label.modulate.a = 0.0
		fade.color.a = 0.0
	for h in group:
		_calm(h)
	if hero.dead:
		hero.global_position = p       # мир грузится здесь
	if terrain.is_ice_kingdom(l):
		get_tree().create_timer(5.0).timeout.connect(func() -> void: _toast("Голый лёд скользкий. Воткни в лёд ледорубы — остановишься. На снегу не скользко"))
	var title := func() -> void: place_title.play(LEVEL_NAMES[terrain.biome(l)])
	var at: Array = terrain.tunnels[n]
	if _scenes_on() and not hero.flying:
		# на миг темно — и все уже вместе
		for h in group:
			h.controls_enabled = false
			h.in_scene = true
		if spectator != null:
			spectator.queue_free()
			spectator = null
		var tw := create_tween()
		tw.tween_property(fade, "color", Color(0, 0, 0, 1), 0.25)
		await tw.finished
		for h in group:
			h.controls_enabled = not h.remote
		var sc := EntryScene.new()
		add_child(sc)
		var after := func() -> void:
			crossing = false
			if hero.dead:
				_watch_others()
		sc.done.connect(func() -> void:
			# Царство льда: вторая сценка — радость, пещера йети (scripts/ice_scene.gd)
			if terrain.is_ice_kingdom(l):
				var sc2 := IceScene.new()
				add_child(sc2)
				sc2.done.connect(after)
				sc2.play(self, group, at[2])
			else:
				after.call())
		sc.play(self, group, at, title)
		fade.color.a = 0.0
	else:
		var side := Vector3(-at[2].z, 0, at[2].x)
		for i in group.size():
			var h: CharacterBody3D = group[i]
			if h.flying:
				continue
			# за завалом, первый впереди
			var q: Vector3 = h.global_position if i == 0 else lead.global_position + side * (1.3 if i % 2 else -1.3) * ((i + 1) / 2)
			var short: float = terrain.WALL_T + 10.0 - (q - at[1]).dot(at[2])
			if short > 0.0:
				q += at[2] * short
				q.y = terrain.height_at(q.x, q.z) + 0.3
			if i > 0:
				q.y = maxf(q.y, terrain.height_at(q.x, q.z) + 0.3)
			h.global_position = q
		locations.seal_now(l - 1)
		title.call()
		crossing = false

func _scenes_on() -> bool:
	return "--scene" in OS.get_cmdline_user_args() or (shot_path == "" and not (OS.has_environment("WALKTEST") or OS.has_environment("PASSTEST")))

func _on_sealed(_wall: int, at: Vector3) -> void:
	hazards.collapse(at)
	_toast("Проход завалило льдом! Назад пути нет")
	var snd := AudioStreamPlayer3D.new()
	snd.stream = rumble
	snd.unit_size = 30.0
	add_child(snd)
	snd.global_position = at
	snd.play()
	snd.finished.connect(snd.queue_free)

var rumble: AudioStreamWAV
## Грохот обвала: глухой шум, который стихает, и несколько ударов глыб.
func _rumble() -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * 2.2)
	var data := PackedByteArray()
	data.resize(n * 2)
	var r := RandomNumberGenerator.new()
	r.seed = 5
	var lp := 0.0
	var lp2 := 0.0
	for i in n:
		var t := float(i) / rate
		var env := exp(-t * 1.6) * minf(1.0, t * 40.0)
		for hit: float in [0.28, 0.5, 0.68, 0.95]:
			if t > hit:
				env += exp(-(t - hit) * 14.0) * 0.8
		lp += (r.randf_range(-1.0, 1.0) - lp) * 0.09
		lp2 += (lp - lp2) * 0.2
		data.encode_s16(i * 2, int(clampf((lp2 * 3.2 + lp * 0.6) * env, -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	return w

## Назад нельзя: если герой всё же оказался внизу (упал, перелетел) — обратно к проходу.
func _update_location() -> void:
	if hero == null or locations == null or hero.flying or level == 0 or hero.dead or crossing:
		return
	var p := hero.global_position
	if terrain.wall_s(level - 1, p.x, p.z) > 12.0:
		hero.global_position = spawn_pos
		hero.velocity = Vector3.ZERO
		_toast("Назад пути нет")

## Для проверки: сразу оказаться в любой точке (её локация грузится, нижние выключаются).
func _jump(p: Vector2) -> void:
	var l: int = terrain.location_at(p.x, p.y)
	locations.load_around(Vector3(p.x, 0, p.y), 320.0)
	hero.global_position = Vector3(p.x, terrain.height_at(p.x, p.y) + 0.5, p.y)
	if l > locations.current:
		locations.first = hero
		locations.advance(l)
		locations.first = null

# PASSTEST=1: герой сам проходит все проходы, потом лучи ищут дыры в стенах (только для проверки).
# WALKTEST=1: герой пешком идёт через стены и проверяет обвал, загрузку и выключение.
var pt_i := -1
var pt_t := 0.0
func _pass_test(delta: float) -> void:
	if Engine.get_process_frames() < 20:
		return
	locations.set_process(false)
	if pt_i < 0:
		# быстрее реального времени, точность шага прежняя
		Engine.time_scale = 4.0
		Engine.physics_ticks_per_second = 240
		Engine.max_physics_steps_per_frame = 32
		if OS.has_environment("CONSTLOG"):
			_const_log()
		for l in terrain.loc_count():
			locations.load_now(l)
	pt_t += delta
	var p := hero.global_position
	var done := false
	if pt_i >= 0:
		done = terrain.wall_s(terrain.tunnels[pt_i][5], p.x, p.z) < -terrain.WALL_T - 12.0
	if pt_i < 0 or done or pt_t > 45.0:
		if pt_i >= 0:
			var w: int = terrain.tunnels[pt_i][5]
			print("стена ", w + 1, " проход ", pt_i % terrain.PASS_COUNT + 1, (": пройден за %.0f с" % pt_t) if done else ": ЗАСТРЯЛ у s=%.1f" % terrain.wall_s(w, p.x, p.z), " ", p.round(), " уклон ", snappedf(terrain.tunnels[pt_i][3], 0.01))
		pt_i += 1
		pt_t = 0.0
		if pt_i >= terrain.tunnels.size() or OS.get_environment("PASSTEST") == "2":   # 2 — только стены и завалы
			set_process(false)
			_wall_test()
			locations.walls[0].seal(Vector3.ZERO)
			while not locations.walls[0].later.is_empty():      # завалы ставятся по одному за кадр
				await get_tree().process_frame
			for i in 60:
				await get_tree().physics_frame
			_seal_test()
			get_tree().quit()
			return
		var t: Array = terrain.tunnels[pt_i]
		var q: Vector3 = t[1] - t[2] * 35.0
		hero.global_position = Vector3(q.x, terrain.height_at(q.x, q.z) + 0.5, q.z)
		hero.velocity = Vector3.ZERO
		hero.auto_yaw = atan2(-t[2].x, -t[2].z)
		hero.model.rotation.y = hero.auto_yaw
		hero.cam_yaw = hero.auto_yaw
		hero.auto_stop_at = 1.0e9
		hero.auto_walk = true
		hero.auto_run_after = 0.1

## Отпечаток постоянных мест: у любых зёрен должен совпадать.
func _const_log() -> void:
	var hs := []
	for x in range(-900, 400, 10):
		for z in range(1100, 1990, 10):
			if terrain.const_k(x, z) >= 1.0:
				hs.append(snappedf(terrain.raw_height(x, z), 0.01))
	var tr := []
	for q in terrain.plan_nature(0):
		for xf in q[1]:
			var o: Vector3 = xf.origin
			# с запасом от кромки, где постоянное переходит в новое
			if minf(minf(terrain.const_k(o.x - 8, o.z), terrain.const_k(o.x + 8, o.z)), minf(terrain.const_k(o.x, o.z - 8), terrain.const_k(o.x, o.z + 8))) >= 1.0:
				tr.append(xf.origin.snapped(Vector3(0.1, 1.0, 0.1)))
	print("постоянное: точек ", hs.size(), " земля ", hash(hs), " деревьев и камней ", tr.size(), " ", hash(tr), "; вершины ", terrain.peaks.size() - 2, " боковых, главная x=", int(terrain.SUMMIT.x))

func _wall_test() -> void:
	var sp := get_world_3d().direct_space_state
	for w in terrain.WALLS.size():
		var holes := 0
		var rays := 0
		for k in 5640:
			var x := -1974.0 + k * 0.7
			var zw: float = terrain.wall_z(w, x)
			if terrain.in_tunnel(x, zw - 13.0, 1.5):
				continue
			for h in [0.5, 3.0, 7.0]:
				var p0 := Vector3(x, 0, zw + 11.0)
				var p1 := Vector3(x, 0, zw - 38.0)
				var g := maxf(terrain.height_at(p0.x, p0.z), terrain.height_at(p1.x, p1.z))
				p0.y = g + h
				p1.y = g + h
				rays += 1
				if sp.intersect_ray(PhysicsRayQueryParameters3D.create(p0, p1, Hero.NO_FRIENDS)).is_empty():
					holes += 1
					if holes < 8:
						print("дыра: ", p0.round(), " высота +", h)
		print("стена ", w + 1, ": лучей ", rays, ", дыр ", holes)

## Завалы: сквозь проходы первой стены теперь не пройти.
func _seal_test() -> void:
	var sp := get_world_3d().direct_space_state
	var holes := 0
	for t in terrain.tunnels:
		if t[5] != 0:
			continue
		for dx in range(-60, 61, 5):
			for h in [1.0, 4.0, 8.0, 14.0]:
				var p0: Vector3 = t[1] + t[2] * 45.0 + Vector3(dx * 0.1, t[3] * 40.0 + h, 0)
				var p1: Vector3 = t[1] - t[2] * 12.0 + Vector3(dx * 0.1, h, 0)
				if sp.intersect_ray(PhysicsRayQueryParameters3D.create(p0, p1, Hero.NO_FRIENDS)).is_empty():
					holes += 1
	print("завалы: дыр ", holes)

var wt_i := -1
var wt_t := 0.0
var wt_max := 0.0
var wt_slow := 0
func _walk_test(delta: float) -> void:
	if Engine.get_process_frames() < 60:
		return
	wt_t += delta
	if wt_i < 0 or (locations.current > wt_i and locations.state[locations.current] == locations.READY and locations._trash.is_empty() and wt_t > 12.0):
		if wt_i >= 0:
			print("перешёл в локацию ", locations.current + 1, ": худший кадр ", snappedf(wt_max, 0.1), " мс, кадров >33 мс: ", wt_slow,
				"; состояния ", locations.state, "; плиток со столкновениями ", terrain.bodies.size(), "; оленей ", deer.size(), "; герой ", hero.global_position.round(),
				"; жаровня у героя ", brazier.holder == hero, " в лагере ", camp.brazier_spot().distance_to(brazier.ground_pos) < 2.0, "; проснётся у ", spawn_pos.round(), "; под ногами ", terrain.ready_at(hero.global_position.x, hero.global_position.z))
		wt_i += 1
		wt_t = 0.0
		if wt_i >= terrain.WALLS.size():
			get_tree().quit()
			set_process(false)
			return
		wt_max = 0.0
		wt_slow = 0
		var t: Array = terrain.tunnels[wt_i * terrain.PASS_COUNT + terrain.PASS_COUNT / 2]
		var q: Vector3 = t[1] - t[2] * 40.0
		locations.load_around(q, 200.0)      # сразу на место: иначе озеро появилось бы над головой
		hero.global_position = Vector3(q.x, terrain.height_at(q.x, q.z) + 0.5, q.z)
		hero.velocity = Vector3.ZERO
		hero.auto_yaw = 0.0
		hero.model.rotation.y = 0.0
		if wt_i == 0:
			survival.selected = 0
			survival.use()      # жаровня остаётся внизу — после обвала должна ждать в новом лагере
		hero.cam_yaw = 0.0
		hero.auto_stop_at = 1.0e9
		hero.auto_walk = true
	elif wt_t > 1.0:
		wt_max = maxf(wt_max, delta * 1000.0)
		if delta > 0.033:
			wt_slow += 1
	if wt_t > 90.0:
		print("НЕ ПРОШЁЛ: ", hero.global_position, " состояния ", locations.state)
		get_tree().quit()

# CAVETEST=1: герой заходит в пещеру горы 6, лучи ищут дыры в её стенах (только для проверки).
var ct_f := 0
func _cave_test() -> void:
	ct_f += 1
	if ct_f == 30:
		hero.global_position = cave.point(-5.0, 0.0) + Vector3(0, 0.5, 0)
		hero.velocity = Vector3.ZERO
		hero.auto_yaw = atan2(-terrain.cave_in.x, -terrain.cave_in.y)
		hero.model.rotation.y = hero.auto_yaw
		hero.cam_yaw = hero.auto_yaw
		hero.auto_stop_at = 1.0e9
		hero.auto_walk = true
	if ct_f == 2200:
		var q: Vector2 = terrain.cave_local(hero.global_position.x, hero.global_position.z)
		print("пещера: герой дошёл до ", snappedf(q.x, 0.1), " м, вбок ", snappedf(q.y, 0.1), ", над полом ", snappedf(hero.global_position.y - terrain.cave_pos.y, 0.1))
		var sp := get_world_3d().direct_space_state
		var holes := 0
		var rays := 0
		for a: float in [4.0, 10.0, 18.0, 25.0, 31.0]:
			var o: Vector3 = terrain.cave_point(a, 0.0) + Vector3(0, terrain.cave_pos.y + 2.0, 0)
			for yaw in 72:
				for pitch in range(-8, 18):
					var d := Basis.from_euler(Vector3(pitch * 0.087, yaw * TAU / 72.0, 0)) * Vector3.FORWARD
					# наружу через вход можно
					if Vector2(d.x, d.z).dot(terrain.cave_in) < -0.35 and a < 12.0 or Vector2(d.x, d.z).dot(terrain.cave_in) < -0.9:
						continue
					rays += 1
					var hit := sp.intersect_ray(PhysicsRayQueryParameters3D.create(o, o + d * 45.0, Hero.NO_FRIENDS))
					if hit.is_empty():
						holes += 1
						if holes < 8:
							print("дыра: a=", a, " ", d)
		print("пещера: лучей ", rays, ", дыр ", holes)
		get_tree().quit()
