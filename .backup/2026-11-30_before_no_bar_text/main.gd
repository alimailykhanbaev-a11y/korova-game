extends Node3D
## Собирает мир: небо, свет, гору, героя, корову и лагерь у деревни.

const Terrain := preload("res://scripts/terrain.gd")
const Hero := preload("res://scripts/hero.gd")
const Atmosphere := preload("res://scripts/atmosphere.gd")
const Grass := preload("res://scripts/grass.gd")
const Outskirts := preload("res://scripts/outskirts.gd")
const Summit := preload("res://scripts/summit.gd")
const Brazier := preload("res://scripts/brazier.gd")
const BrazierArrow := preload("res://scripts/brazier_arrow.gd")
const Fuel := preload("res://scripts/fuel.gd")
const Survival := preload("res://scripts/survival.gd")
const Hazards := preload("res://scripts/hazards.gd")
const WerDeer := preload("res://scripts/werdeer.gd")
const Chunks := preload("res://scripts/chunks.gd")
const Cave := preload("res://scripts/cave.gd")
const Locations := preload("res://scripts/locations.gd")

# ---------- локации ----------
## Гора одна, без экранов загрузки: ледяные стены (terrain.WALLS) делят её на локации.
const LEVEL_NAMES := ["Подножие", "Снежный лес", "Царство льда", "Вершина"]
var locations: Node3D
var cave: Node3D              # пещера в горе 6 (пока открыто Подножие)
var level := 0                # в какой локации герой (назад пути нет)
var pass_label: Label

var terrain: Node3D
var hero: CharacterBody3D
var atmo: Node3D
var clock: Label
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
var arg_lit := false
var arg_warmth := -1.0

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
		if a.begins_with("--weather="):
			arg_weather = ["clear", "snow", "blizzard"].find(a.substr(10))
	atmo = Atmosphere.new()
	add_child(atmo)
	atmo.setup()
	_build_hud()
	# каждая игра — новая гора; --seed=число повторяет прежнюю (в мультиплеере зерно задаёт хост)
	randomize()
	var sd := randi_range(1, 999999)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			sd = a.substr(7).to_int()
	print("зерно мира: ", sd)
	if OS.is_debug_build():
		hint.text += " · гора №%d" % sd
	terrain = Terrain.new()
	terrain.set_seed(sd)
	add_child(terrain)
	terrain.build()
	var sp: Vector3 = terrain.spawn_point()

	hero = Hero.new()
	add_child(hero)
	hero.global_position = sp + Vector3(0, 0.5, 0)
	spawn_pos = hero.global_position
	var outskirts := Outskirts.new()
	add_child(outskirts)
	outskirts.setup(terrain, atmo)
	hero.no_grip = terrain.no_grip
	hero.terrain = terrain

	# Зорька ушла из деревни: на последней карте сидит в избушке на вершине и пьёт чай
	# (избушка ставится, когда загрузится последняя локация)
	var fire_points := [sp + Vector3(-3.5, 0, 1.0)]
	_add_blocker(sp + Vector3(-7.0, 1.0, 3.0), Vector3(2.6, 2.0, 2.6), 0.6)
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
	_place_model("res://assets/survival/Tent.glb", sp + Vector3(-7.0, 0, 3.0), 2.4, 0.6)
	_place_model("res://assets/survival/Bonfire.glb", sp + Vector3(-3.5, 0, 1.0), 0.9, 0.0)
	var fire := OmniLight3D.new()
	fire.light_color = Color(1.0, 0.6, 0.3)
	fire.light_energy = 2.5
	fire.omni_range = 9.0
	fire.shadow_enabled = true
	fire.position = sp + Vector3(-3.5, 1.0, 1.0)
	add_child(fire)

	# жаровня — одна на всю игру, сначала она у нашего героя
	brazier = Brazier.new()
	add_child(brazier)
	brazier.setup(terrain, hero)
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
	survival.setup(hero, atmo, brazier, sp.y, fire_points)
	survival.sleep_requested.connect(_on_sleep)
	survival.froze.connect(func(on: bool) -> void:
		hero.arms_frozen = on
		_toast("Замёрз! Руки не слушаются. Погрейся у жаровни или костра" if on else "Отогрелся, руки снова слушаются"))
	hero.survival = survival
	# трещины с мостиками и лавины
	hazards = Hazards.new()
	add_child(hazards)
	hazards.setup(terrain, hero, atmo, survival)
	hazards.toast.connect(_toast)
	fuel = Fuel.new()
	add_child(fuel)
	fuel.setup(terrain)
	# первая локация грузится сразу, остальные — когда до них дойдёшь
	locations = Locations.new()
	add_child(locations)
	locations.setup(terrain, [hero], fuel, hazards)
	locations.on_place = func(l: int) -> void:
		if l == 0:
			cave = Cave.new()
			locations._roots[0].add_child(cave)
			cave.setup(terrain)
			atmo.cave = cave
		if terrain.is_ice_kingdom(l):
			var kg: Node3D = locations.kingdom
			kg.hero = hero
			kg.survival = survival
			kg.brazier = brazier
			kg.fuel = fuel
			kg.toast.connect(_toast)
			brazier.kingdom = kg
		if l == terrain.loc_count() - 1:
			var summit := Summit.new()
			add_child(summit)
			summit.setup(terrain, atmo)
			survival.fires.append(summit.base + Vector3(0, 0, 4.0))
	locations.sealed.connect(_on_sealed)
	locations.entered.connect(_on_entered)
	_build_pass_hud()
	_spawn_deer(sp)
	locations.load_now(0)
	# [тест] бот-напарник: только в проверочной сборке
	if OS.is_debug_build() and (shot_path == "" or "--bot" in OS.get_cmdline_user_args()) and not (OS.has_environment("WALKTEST") or OS.has_environment("PASSTEST")):
		for old in [false, true]:     # новый герой и старая версия — сравнить
			var bot: Node = load("res://scripts/bot.gd").new()
			add_child(bot)
			bot.setup(hero, terrain, old)
	# фон: музыка и звуки природы
	var amb := Ambience.new()
	add_child(amb)
	amb.setup(atmo, hero.camera)
	if OS.has_environment("PASSTEST") or OS.has_environment("WALKTEST") or "--nocold" in OS.get_cmdline_user_args():
		survival.no_cold = true
	rumble = _rumble()
	if arg_warmth >= 0.0:
		survival.warmth = arg_warmth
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
	if "--laketest" in OS.get_cmdline_user_args() and OS.is_debug_build():
		var lt: Node = load("res://tools/laketest.gd").new()
		lt.main = self
		add_child(lt)
	if "--steptest" in OS.get_cmdline_user_args() and OS.is_debug_build():
		var st: Node = load("res://tools/steptest.gd").new()
		st.main = self
		add_child(st)
	if "--falltest" in OS.get_cmdline_user_args() and OS.is_debug_build():
		var ft: Node = load("res://tools/falltest.gd").new()
		ft.main = self
		add_child(ft)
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
var chunks: Node3D
var hurt_flash: ColorRect
var deer_night_warned := -1
var deer_cam: Camera3D
var deer_cam_d := 0.0
var deer_cam_a := 0.6
const DEER_LOC := 1           # Снежный лес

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

func _spawn_deer(sp: Vector3) -> void:
	WerDeer.force_night = "--deerforce" in OS.get_cmdline_user_args()
	# существа живут по чанкам (scripts/chunks.gd): шансы и количество правятся там
	chunks = Chunks.new()
	add_child(chunks)
	chunks.setup(terrain, [hero], sp)
	chunks.loc_ready = func(l: int) -> bool: return locations.state[l] == locations.READY
	chunks.add_maker("deer", func(pos: Vector3, seed_v: int) -> Node3D:
		var d := WerDeer.new()
		add_child(d)
		d.setup(terrain, atmo, [hero], _deer_safe, pos, seed_v)
		d.fire_at = _deer_fire
		d.hit_hero.connect(_on_deer_hit)
		d.transformed.connect(func(n: bool) -> void:
			if n and d.grudge == hero and not hero.dead and terrain.location_at(hero.global_position.x, hero.global_position.z) == d.home_loc:
				_toast.call_deferred("Олень, которого ты ударил, бежит за тобой!"))
		return d)
	chunks.spawned.connect(func(kind: String, n: Node3D) -> void:
		if kind == "deer":
			deer.append(n))
	chunks.despawned.connect(func(kind: String, n: Node3D) -> void:
		if kind == "deer":
			deer.erase(n))
	print("deer in world: ", chunks.total("deer"))
	hero.beast_at = _deer_aim
	hero.struck.connect(_on_deer_struck)
	hero.died.connect(_on_died)
	hero.hurt.connect(func(_dmg: float) -> void:
		hurt_flash.color.a = 0.6)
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
	var kg: Node3D = brazier.kingdom
	if kg != null and is_instance_valid(kg):
		var b: Dictionary = kg.block_aim(from, dir, far)
		if b:
			return b
	return best

func _on_deer_struck(d: Node3D, dir: Vector3) -> void:
	if d.has_meta("ice_block"):
		if brazier.kingdom != null and is_instance_valid(brazier.kingdom):
			brazier.kingdom.hit_block(d)
		return
	var was_night: bool = d.night
	d.take_strike(hero, dir)
	if not was_night:
		_toast("Олень испугался и убежал. Кажется, он тебя запомнил…")

func _on_deer_hit(h: Node3D, dmg: float) -> void:
	if shot_path != "":
		print("deer hit dmg=", dmg, " hp=", hero.hp, " frame=", frames)
	if h == hero and not hero.dead:
		_toast("Олень-оборотень ударил! −%d" % int(dmg))

## Погиб: экран краснеет и темнеет, просыпаешься утром в деревне.
func _on_died() -> void:
	sleeping = true
	hero.controls_enabled = false
	fade_label.text = hero.death_cause
	hero.death_cause = hero.DEER_CAUSE
	fade.color = Color(0.25, 0.0, 0.02, fade.color.a)
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 1.0, 1.6)
	tw.parallel().tween_property(fade_label, "modulate:a", 1.0, 1.2)
	tw.tween_interval(1.4)
	tw.tween_callback(func() -> void:
		fade.color = Color(0.02, 0.03, 0.06, 1.0)
		# утро следующего дня, в деревне у костра
		var h: float = fmod(atmo.hour, 24.0)
		atmo.hour = 7.0
		if h >= 7.0:
			atmo.day += 1
		atmo._update(0.0)
		hero.global_position = spawn_pos
		hero.velocity = Vector3.ZERO
		hero.knock_t = 0.0
		hero.heal_full()
		survival.warmth = survival.WARMTH_MAX
		fade_label.text = ("Очнулся в деревне. %s" % atmo.clock_text()) if level == 0 else ("Очнулся у прохода: %s. %s" % [LEVEL_NAMES[level], atmo.clock_text()]))
	tw.tween_interval(1.8)
	tw.tween_property(fade, "color:a", 0.0, 1.0)
	tw.parallel().tween_property(fade_label, "modulate:a", 0.0, 1.0)
	tw.tween_callback(func() -> void:
		hero.controls_enabled = true
		sleeping = false)

func _update_deer(delta: float) -> void:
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
	if level != DEER_LOC:
		pass        # оборотни только в Снежном лесу
	elif hr >= 20.5 and hr < 21.0 and deer_night_warned != atmo.day * 10 + 1:
		deer_night_warned = atmo.day * 10 + 1
		_toast("Слышен хруст костей в лесу… Скорее ложись спать у огня!")
	elif hr >= WerDeer.NIGHT_FROM and hr < WerDeer.NIGHT_FROM + 0.4 and deer_night_warned != atmo.day * 10 + 2:
		deer_night_warned = atmo.day * 10 + 2
		_toast("Олени-оборотни вышли на охоту. Держись у огня!")

var stamina_bar: ProgressBar
var crosshair: Control
var t_hint := 0.0
var hint: Label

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
	stamina_bar.offset_top = -132
	stamina_bar.offset_bottom = -118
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
	hint = Label.new()
	hint.text = "1–4 — выбрать предмет, E — использовать.  Правая кнопка мыши — бросить ледорубы.  Висишь: Пробел — толчок вверх, S — отпустить"
	if OS.is_debug_build():
		hint.text += "\n[тест] F — полёт (Пробел вверх, Ctrl вниз, Shift быстро) · T — тепло не уходит · V — вид · N — время · B — погода"
	hint.add_theme_font_size_override("font_size", 16)
	hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
	hint.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.08))
	hint.add_theme_constant_override("outline_size", 5)
	hint.position = Vector2(18, 44)
	layer.add_child(hint)
	_build_survival_hud(layer)
	clock = Label.new()
	clock.position = Vector2(18, 14)
	clock.add_theme_font_size_override("font_size", 22)
	clock.add_theme_color_override("font_color", Color(1, 1, 1))
	clock.add_theme_color_override("font_outline_color", Color(0.08, 0.07, 0.1))
	clock.add_theme_constant_override("outline_size", 6)
	layer.add_child(clock)

# ---------- тепло, топливо, жаровня ----------
const HudIcon := preload("res://scripts/hud_icon.gd")
var warm_icon: HudIcon     # огонёк у полоски тепла
var warm_bar: ProgressBar
var hp_bar: ProgressBar
var fuel_label: Label
var toast_label: Label
var toast_t := 0.0
var frost: ColorRect
var hotbar: Array[Panel] = []
var fade: ColorRect
var fade_label: Label
var sleeping := false
var evening_warned_day := -1
var use_label: Label
const ICON_FONT := 15

func _build_survival_hud(layer: CanvasLayer) -> void:
	var box := VBoxContainer.new()
	box.anchor_top = 1.0
	box.anchor_bottom = 1.0
	box.offset_left = 22
	box.offset_top = -140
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
	box.add_child(row)
	fuel_label = _hud_label("", 18)
	box.add_child(fuel_label)
	layer.add_child(box)
	toast_label = _hud_label("", 24)
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.anchor_left = 0.0
	toast_label.anchor_right = 1.0
	toast_label.offset_top = 120
	toast_label.modulate.a = 0.0
	layer.add_child(toast_label)
	# 4 ячейки инвентаря внизу по центру
	var bar := HBoxContainer.new()
	bar.anchor_left = 0.5
	bar.anchor_right = 0.5
	bar.anchor_top = 1.0
	bar.anchor_bottom = 1.0
	bar.offset_left = -158
	bar.offset_right = 158
	bar.offset_top = -96
	bar.offset_bottom = -22
	bar.add_theme_constant_override("separation", 10)
	layer.add_child(bar)
	for i in 4:
		var cell := Panel.new()
		cell.custom_minimum_size = Vector2(72, 72)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.06, 0.06, 0.1, 0.55)
		sb.set_corner_radius_all(10)
		sb.set_border_width_all(2)
		sb.border_color = Color(1, 1, 1, 0.25)
		cell.add_theme_stylebox_override("panel", sb)
		cell.draw.connect(_draw_cell.bind(cell, i))
		bar.add_child(cell)
		hotbar.append(cell)
	use_label = _hud_label("", 20)
	use_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	use_label.anchor_left = 0.0
	use_label.anchor_right = 1.0
	use_label.anchor_top = 1.0
	use_label.anchor_bottom = 1.0
	use_label.offset_top = -136
	use_label.offset_bottom = -106
	layer.add_child(use_label)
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

## Рисует ячейку: номер, значок предмета и количество.
func _draw_cell(cell: Panel, i: int) -> void:
	var font := ThemeDB.fallback_font
	cell.draw_string(font, Vector2(7, 18), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.6))
	if survival == null:
		return
	var sl = survival.slots[i]
	if sl == null:
		return
	var c := Vector2(36, 40)
	if sl.id == "brazier":
		# корзинка на цепочках
		var iron := Color(0.28, 0.27, 0.3)
		for dx in [-12.0, 0.0, 12.0]:
			cell.draw_line(c + Vector2(0, -22), c + Vector2(dx, -6), Color(0.55, 0.55, 0.6), 1.5)
		var pts := PackedVector2Array([c + Vector2(-16, -6), c + Vector2(16, -6), c + Vector2(10, 14), c + Vector2(-10, 14)])
		cell.draw_colored_polygon(pts, iron)
		for k in 5:
			var x := -12.0 + k * 6.0
			cell.draw_line(c + Vector2(x, -6), c + Vector2(x * 0.65, 14), Color(0.45, 0.42, 0.45), 1.5)
		cell.draw_line(c + Vector2(-17, -6), c + Vector2(17, -6), Color(0.6, 0.35, 0.2), 3.0)
		cell.draw_circle(c + Vector2(0, -23), 3.0, Color(0.6, 0.35, 0.2))
	elif sl.id == "fuel":
		# охапка веток
		var cols := [Color(0.5, 0.33, 0.2), Color(0.62, 0.43, 0.26), Color(0.42, 0.28, 0.17)]
		for k in 5:
			var y := -8.0 + k * 4.0
			cell.draw_line(c + Vector2(-20, y + 3), c + Vector2(20, y - 3), cols[k % 3], 4.0)
		cell.draw_string(font, Vector2(40, 66), "×%d" % sl.n, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 1, 1))

func _hud_label(text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(1, 1, 1))
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.08))
	l.add_theme_constant_override("outline_size", 6)
	return l

func _toast(text: String) -> void:
	toast_label.text = text
	toast_t = 3.2

## Ночёвка: экран темнеет, проходит ночь, утро.
func _on_sleep() -> void:
	if sleeping:
		return
	sleeping = true
	hero.controls_enabled = false
	hero.velocity = Vector3.ZERO
	var by_fire: bool = survival.near_fire
	fade_label.text = "Спишь у костра…" if by_fire else "Спишь у жаровни…"
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 1.0, 1.0)
	tw.parallel().tween_property(fade_label, "modulate:a", 1.0, 1.0)
	tw.tween_interval(0.6)
	tw.tween_callback(func() -> void:
		var r: Dictionary = survival.sleep_until_morning()
		# выспался — раны зажили (огонь погас ночью — только наполовину)
		hero.hp = hero.HP_MAX if r.full else minf(hero.HP_MAX, hero.hp + 50.0)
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
	# подбираем топливо, просто подойдя к нему
	var id: int = fuel.find_near(hero.global_position)
	if id >= 0 and (survival.count("fuel") > 0 or null in survival.slots):
		var kind: int = fuel.take(id, hero)
		if kind >= 0:
			survival.add_item("fuel", fuel.VALUE[kind])
			_toast("Ветки! +1 топливо")
	var w: float = survival.warmth
	warm_bar.value = w
	hp_bar.value = hero.hp
	var low := w < 25.0
	warm_icon.cold = low
	(warm_bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = Color(0.55, 0.8, 1.0) if low else Color(1.0, 0.55, 0.25)
	var state := ""
	if brazier.holder == hero:
		state = "Жаровня у тебя"
	elif brazier.holder == null:
		state = "Жаровня горит ещё %d с" % int(ceil(brazier.time_left())) if brazier.lit else "Жаровня стоит потухшая"
	else:
		state = "Жаровня у другого игрока"
	if survival.near_fire:
		state += " · греешься у костра"
	elif survival.near_brazier:
		state += " · греешься у жаровни"
	fuel_label.text = state
	# ячейки: выбранная светится
	for i in hotbar.size():
		var sb := hotbar[i].get_theme_stylebox("panel") as StyleBoxFlat
		var sel: bool = i == survival.selected
		sb.border_color = Color(1.0, 0.82, 0.3) if sel else Color(1, 1, 1, 0.25)
		sb.set_border_width_all(4 if sel else 2)
		sb.bg_color = Color(0.12, 0.1, 0.06, 0.7) if sel else Color(0.06, 0.06, 0.1, 0.55)
		hotbar[i].queue_redraw()
	use_label.text = survival.use_hint()
	if survival.can_sleep() and not sleeping:
		use_label.text = (use_label.text + "   ·   " if use_label.text != "" else "") + "Z — лечь спать до утра"
	# вечером напоминаем про ночлег
	var hr: float = fmod(atmo.hour, 24.0)
	if hr >= 19.0 and hr < 19.5 and evening_warned_day != atmo.day:
		evening_warned_day = atmo.day
		_toast("Темнеет. Найди место для лагеря: поставь жаровню, разожги и ложись спать (Z)")
	hero.hold_item = survival.held_id()
	# холодно — медленнее; совсем замёрз — еле идёт
	hero.cold_slow = lerpf(0.55, 1.0, clampf(w / 30.0, 0.0, 1.0))
	(frost.material as ShaderMaterial).set_shader_parameter("amount", clampf((45.0 - w) / 45.0, 0.0, 1.0))
	if toast_t > 0.0:
		toast_t -= delta
	toast_label.modulate.a = clampf(toast_t / 0.4, 0.0, 1.0)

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
	hint.visible = false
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
	if OS.has_environment("BENCH"):
		_bench(_delta)
	if OS.has_environment("PASSTEST"):
		_pass_test(_delta)
	if OS.has_environment("CAVETEST"):
		_cave_test()
	if OS.has_environment("WALKTEST"):
		_walk_test(_delta)
	# страховка: если всё же провалился под землю — обратно в деревню
	if hero and hero.global_position.y < terrain.alt0 - 40.0:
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
		crosshair.visible = map_cam == null
	if hero and stamina_bar:
		stamina_bar.value = hero.stamina
		var show: bool = hero.stamina < hero.STAMINA_MAX - 0.5 or hero.grip != hero.G_NONE
		stamina_bar.modulate.a = move_toward(stamina_bar.modulate.a, 1.0 if show else 0.0, 0.05)
		var low: bool = hero.stamina < 30.0
		(stamina_bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = Color(0.95, 0.3, 0.2) if low else Color(1.0, 0.78, 0.25)
		if t_hint < 25.0:
			t_hint += get_process_delta_time()
			hint.modulate.a = clampf(25.0 - t_hint, 0.0, 1.0)
	_update_survival(_delta)
	_update_deer(_delta)
	_update_location()
	if hero and atmo:
		atmo.hero_height = hero.global_position.y
		clock.text = atmo.clock_text()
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
func _build_pass_hud() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	pass_label = _hud_label("", 40)
	pass_label.anchor_right = 1.0
	pass_label.offset_top = 190
	pass_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pass_label.modulate.a = 0.0
	layer.add_child(pass_label)

## Прошёл стену: проходы завалило, всплывает название места.
func _on_entered(l: int) -> void:
	level = l
	hero.on_ice = l > 0
	# после смерти — у того прохода, через который вошёл
	var p := hero.global_position
	var best := INF
	for t in terrain.tunnels:
		if t[5] != l - 1:
			continue
		var q: Vector3 = t[1] + t[2] * (terrain.WALL_T + 14.0)
		var d := Vector2(q.x - p.x, q.z - p.z).length()
		if d < best:
			best = d
			spawn_pos = Vector3(q.x, terrain.height_at(q.x, q.z) + 0.5, q.z)
	# внизу больше никого нет, жаровня (она одна на всю игру) с героем
	chunks.clear_below(l)
	if brazier.holder == null and terrain.location_at(brazier.ground_pos.x, brazier.ground_pos.z) < l:
		if survival.add_item("brazier", 1):
			brazier.rescue(hero)
		else:
			brazier.put_out(hero)
			brazier.ground_pos = spawn_pos - Vector3(0, 0.5, 0)
	if terrain.is_ice_kingdom(l):
		get_tree().create_timer(5.0).timeout.connect(func() -> void: _toast("Голый лёд скользкий. Ctrl — тормозить ледорубом. На снегу не скользко"))
	pass_label.text = LEVEL_NAMES[mini(l, LEVEL_NAMES.size() - 1)]
	var tw := create_tween()
	tw.tween_property(pass_label, "modulate:a", 1.0, 0.8)
	tw.tween_interval(2.0)
	tw.tween_property(pass_label, "modulate:a", 0.0, 1.5)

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
	if hero == null or locations == null or hero.flying or level == 0:
		return
	var p := hero.global_position
	if terrain.wall_s(level - 1, p.x, p.z) > 12.0:
		hero.global_position = spawn_pos
		hero.velocity = Vector3.ZERO
		_toast("Назад пути нет")

## Для проверки: сразу оказаться в любой точке (её локация грузится, нижние выключаются).
func _jump(p: Vector2) -> void:
	var l: int = terrain.location_at(p.x, p.y)
	locations.load_now(l)
	hero.global_position = Vector3(p.x, terrain.height_at(p.x, p.y) + 0.5, p.y)
	if l > locations.current:
		locations.advance(l)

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
	terrain._fixed_n = 0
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
				if sp.intersect_ray(PhysicsRayQueryParameters3D.create(p0, p1)).is_empty():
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
				if sp.intersect_ray(PhysicsRayQueryParameters3D.create(p0, p1)).is_empty():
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
				"; жаровня у героя ", brazier.holder == hero, "; проснётся у ", spawn_pos.round(), "; под ногами ", terrain.ready_at(hero.global_position.x, hero.global_position.z))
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
		hero.global_position = Vector3(q.x, terrain.height_at(q.x, q.z) + 0.5, q.z)
		hero.velocity = Vector3.ZERO
		hero.auto_yaw = 0.0
		hero.model.rotation.y = 0.0
		if wt_i == 0:
			survival.selected = 0
			survival.use()      # жаровня остаётся внизу — после обвала должна вернуться к герою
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
					var hit := sp.intersect_ray(PhysicsRayQueryParameters3D.create(o, o + d * 45.0))
					if hit.is_empty():
						holes += 1
						if holes < 8:
							print("дыра: a=", a, " ", d)
		print("пещера: лучей ", rays, ", дыр ", holes)
		get_tree().quit()
