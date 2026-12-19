extends Node3D
## Время суток и погода: солнце, луна, небо, туман, снег и метель.
## Клавиши для проверки: N — +2 часа, B — сменить погоду.

const Cfg := preload("res://scripts/settings.gd")
const DAY_SECONDS := 600.0   # сутки в игре = 10 минут
enum { CLEAR, SNOW, BLIZZARD, FOG }
const WEATHER_NAMES := ["Ясно", "Снег", "Метель", "Туман"]
const WEATHER_LEVEL := [0.0, 0.45, 1.0, 0.08]
## Туман-обманщик: только в Снежном лесу (хост решает, все видят одинаково).
const FOG_IN := 75.0           # сколько секунд туман приходит
const FOG_OUT := 40.0          # и уходит
const FOG_LENGTHS := [150.0, 210.0, 300.0]   # 2,5 / 3,5 / 5 минут до начала ухода
const FOG_DENSITY := 0.17      # пик: видно ~8 м
const FOG_FAR := 70.0          # в тумане камера дальше не рисует
const FogFx := preload("res://scripts/fog_fx.gd")

## Густой туман (fog_k стал больше/меньше 0,5): для ложного голоса и меток.
signal fog_thick_changed(on: bool)

var hour := 8.0
var day := 1
var time_running := true
var weather := CLEAR
var auto_weather := true
var weather_timer := 90.0
var level := 0.0           # сколько сейчас снега: 0..1
var fog_level := 0.0       # туман — только от погоды, не от высоты
var follow: Node3D         # камера, за которой летит снег
var hero_height := 0.0     # высота героя, выше — всегда снежит
var fog_prog := 0.0        # туман как погода: 0 нет, 1 полный (приходит 75 с, уходит 40 с); у всех одинаково
var forest_k := 0.0        # мой герой в Снежном лесу: 0..1 (вышел — туман за ~6 с рассеивается только у него)
var fog_k := 0.0           # ГОТОВО ДЛЯ ДРУГИХ: насколько густой туман у меня сейчас, 0..1 (>0.5 — густой)
var ground_k := 0.0        # туман у земли и клочья (приходят раньше общего)
var in_forest_cb := Callable()   # () -> bool: мой герой в Снежном лесу (main.gd)
var any_forest_cb := Callable()  # () -> bool: хоть кто-то из игроков в лесу (решает хост)
var fog_fx: Node3D               # клочья, ореолы, виньетка, тени (scripts/fog_fx.gd)
var fog_wait := randf_range(600.0, 1200.0)   # через сколько секунд В ЛЕСУ придёт туман
var _nofog_t := 0.0
var _inside := false
var _in_t := 0.0
var _thick := false
var _detail := 0
var _far0 := -1.0
var _vol_on := false
var _sh_set := -1.0

var env: Environment
var sky_mat: ShaderMaterial
var sun: DirectionalLight3D
var moon: DirectionalLight3D
var snow: GPUParticles3D
var cave: Node3D
var caves := []
var snow_pm: ParticleProcessMaterial
var sky_timer := 0.0

## Насколько упростить на ходу (scripts/autofps.gd): 0 — как в настройках, 1 — без SSAO, 2 — ещё и тени ближе.
func set_detail(k: int) -> void:
	_detail = k
	env.ssao_enabled = Cfg.quality > 0 and k < 1
	_sh_set = -1.0     # дальность теней обновит _update

func setup() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	var sky := Sky.new()
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://scripts/sky.gdshader")
	sky.sky_material = sky_mat
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 6.0
	env.tonemap_exposure = 0.9
	env.ssao_enabled = Cfg.quality > 0
	env.ssao_radius = 1.5
	env.ssao_intensity = 1.6
	env.ssil_enabled = false
	env.glow_enabled = Cfg.quality > 0
	env.glow_intensity = 0.6
	env.glow_bloom = 0.05
	env.fog_enabled = true
	env.fog_aerial_perspective = 0.55
	env.fog_sky_affect = 0.25
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	we.environment = env
	add_child(we)

	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = Cfg.SUN_FAR[Cfg.quality]
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_blend_splits = true
	add_child(sun)
	moon = DirectionalLight3D.new()
	moon.light_color = Color(0.62, 0.72, 1.0)
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 60.0
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(moon)

	_make_snow()
	fog_fx = FogFx.new()
	fog_fx.atmo = self
	add_child(fog_fx)
	_update(0.0)

func _make_snow() -> void:
	snow = GPUParticles3D.new()
	snow.amount = 12000
	snow.lifetime = 7.0
	snow.preprocess = 7.0
	snow.visibility_aabb = AABB(Vector3(-45, -35, -45), Vector3(90, 60, 90))
	snow.local_coords = false
	snow_pm = ParticleProcessMaterial.new()
	snow_pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	snow_pm.emission_box_extents = Vector3(32, 2, 32)
	snow_pm.direction = Vector3(0, -1, 0)
	snow_pm.spread = 12.0
	snow_pm.initial_velocity_min = 1.2
	snow_pm.initial_velocity_max = 2.6
	snow_pm.gravity = Vector3(0, -1.2, 0)
	snow_pm.turbulence_enabled = true
	snow_pm.turbulence_noise_strength = 0.6
	snow_pm.turbulence_noise_scale = 6.0
	snow_pm.scale_min = 0.5
	snow_pm.scale_max = 1.4
	snow.process_material = snow_pm
	# мягкая круглая снежинка
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var dd := Vector2(x - 15.5, y - 15.5).length() / 15.5
			img.set_pixel(x, y, Color(1, 1, 1, clampf(1.0 - dd, 0.0, 1.0) ** 1.5))
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.albedo_color = Color(1, 1, 1, 0.95)
	var q := QuadMesh.new()
	q.size = Vector2(0.09, 0.09)
	q.material = m
	snow.draw_pass_1 = q
	add_child(snow)

func set_weather(w: int, instant := false) -> void:
	weather = w
	weather_timer = [randf_range(70, 130), randf_range(45, 80), randf_range(25, 45), FOG_LENGTHS.pick_random()][w]
	if instant:
		level = WEATHER_LEVEL[w]
		fog_prog = 1.0 if w == FOG else 0.0

func _unhandled_input(event: InputEvent) -> void:
	if OS.is_debug_build() and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_N:
			hour += 2.0
		elif event.keycode == KEY_B and not event.shift_pressed:   # Shift+B — ещё один бот (main.gd)
			set_weather((weather + 1) % 4)

func time_text() -> String:
	var h := int(hour) % 24
	var m := int((hour - floor(hour)) * 60.0) / 10 * 10
	return "%02d:%02d" % [h, m]

func clock_text() -> String:
	return "День %d · %s · %s" % [day, time_text(), WEATHER_NAMES[weather]]

func is_night() -> bool:
	var h := fmod(hour, 24.0)
	return h >= 20.0 or h < 6.0

func _process(delta: float) -> void:
	if time_running:
		hour += delta * 24.0 / DAY_SECONDS
	while hour >= 24.0:
		hour -= 24.0
		day += 1
	var boss := not Net.active or Net.is_host
	if auto_weather and boss:
		# туман: считаем время, пока кто-то в лесу; кончился срок или лес опустел — уходит
		var anyone: bool = any_forest_cb.call() if any_forest_cb.is_valid() else false
		if weather == FOG:
			_nofog_t = 0.0 if anyone else _nofog_t + delta
			if weather_timer - delta <= 0.0 or _nofog_t > 12.0:
				set_weather(CLEAR)
		elif weather != BLIZZARD and anyone:
			fog_wait -= delta
			if fog_wait <= 0.0:
				fog_wait = randf_range(600.0, 1200.0)
				set_weather(FOG)
	if auto_weather and weather != FOG:
		weather_timer -= delta
		if weather_timer <= 0.0:
			var r := randf()
			match weather:
				CLEAR: set_weather(SNOW if r < 0.75 else BLIZZARD)
				SNOW: set_weather(BLIZZARD if r < 0.35 else CLEAR)
				BLIZZARD: set_weather(SNOW)
	elif weather == FOG:
		weather_timer -= delta     # у гостя тоже идёт (конец решает хост)
	_update(delta)

func _update(delta: float) -> void:
	# высоко в горах снег идёт всегда
	var alt_snow := smoothstep(310.0, 580.0, hero_height) * 0.5
	var target: float = maxf(WEATHER_LEVEL[weather], alt_snow)
	level = target if delta == 0.0 else move_toward(level, target, delta * 0.12)
	fog_level = WEATHER_LEVEL[weather] if delta == 0.0 else move_toward(fog_level, WEATHER_LEVEL[weather], delta * 0.12)
	var storm := smoothstep(0.5, 1.0, level)

	# туман-обманщик
	var ft := 1.0 if weather == FOG else 0.0
	fog_prog = ft if delta == 0.0 else move_toward(fog_prog, ft, delta / (FOG_IN if ft > fog_prog else FOG_OUT))
	_in_t -= delta
	if _in_t <= 0.0 or delta == 0.0:
		_in_t = 0.25
		_inside = in_forest_cb.call() if in_forest_cb.is_valid() else false
	var fk := 1.0 if _inside else 0.0
	forest_k = fk if delta == 0.0 else move_toward(forest_k, fk, delta / 6.0)
	# первые ~25 с — только низ, потом общая плотность; уходит наоборот (низ последним)
	var gen := smoothstep(0.33, 1.0, fog_prog) * forest_k
	ground_k = smoothstep(0.0, 0.4, fog_prog) * forest_k
	fog_k = gen
	if (gen > 0.5) != _thick:
		_thick = gen > 0.5
		fog_thick_changed.emit(_thick)

	# солнце идёт с востока на запад
	var a := (fmod(hour, 24.0) - 6.0) / 24.0 * TAU
	var sd := Vector3(cos(a), sin(a) * 0.85 + 0.2, 0.45).normalized()
	# луна ночью стоит высоко на юго-западе
	var md := Vector3(-0.45, 0.62, -0.55).normalized()
	var day_k := smoothstep(-0.08, 0.2, sd.y)
	var dusk_k := clampf(1.0 - absf(sd.y) / 0.28, 0.0, 1.0) * (1.0 if sd.y > -0.18 else 0.0)
	sun.basis = Basis.looking_at(-sd, Vector3.UP if absf(sd.y) < 0.99 else Vector3.FORWARD)
	moon.basis = Basis.looking_at(-md, Vector3.UP)
	sun.light_color = Color(1.0, 0.95, 0.86).lerp(Color(1.0, 0.6, 0.35), dusk_k)
	sun.light_energy = 1.3 * day_k * (1.0 - 0.75 * level) * (1.0 - 0.65 * gen)
	sun.visible = day_k > 0.01
	moon.light_energy = 0.35 * (1.0 - day_k) * (1.0 - 0.6 * level) * (1.0 - 0.4 * gen)
	sun.shadow_opacity = lerpf(1.0, 0.45, gen)
	moon.shadow_opacity = sun.shadow_opacity
	moon.visible = day_k < 0.99

	var top := Color(0.03, 0.04, 0.1).lerp(Color(0.28, 0.52, 0.86), day_k)
	var hor := Color(0.08, 0.1, 0.19).lerp(Color(0.74, 0.84, 0.94), day_k)
	top = top.lerp(Color(0.26, 0.3, 0.55), dusk_k * 0.6)
	hor = hor.lerp(Color(1.0, 0.58, 0.36), dusk_k * 0.75)
	# пасмурно: всё серое
	var grey := Color(0.66, 0.7, 0.76) * lerpf(0.12, 1.0, day_k)
	top = top.lerp(grey * 0.85, level * 0.85)
	hor = hor.lerp(grey, level * 0.9)
	# цвет тумана: день бледно-голубой, сумерки сиреневый, ночь тёмно-синий (не чёрный)
	var fc := Color("3C5068").lerp(Color("9DB8D2"), day_k)
	fc = fc.lerp(Color("8C86A6"), dusk_k * 0.8)
	top = top.lerp(fc * 0.92, gen * 0.85)
	hor = hor.lerp(fc, maxf(gen, ground_k * 0.6) * 0.95)
	# небо меняется медленно — обновляем его пару раз в секунду, а не каждый кадр
	sky_timer -= delta
	if sky_timer <= 0.0:
		sky_timer = 0.5
		_push_sky(top, hor, sd, md, day_k)

	env.fog_light_color = hor
	# карта большая (3 км) — туман реже, чтобы сверху было видно долину; в метель всё равно густо
	var dens := lerpf(0.00036, 0.0022, smoothstep(0.0, 0.5, fog_level)) + smoothstep(0.5, 1.0, fog_level) * 0.028
	env.fog_density = lerpf(dens, FOG_DENSITY, gen)
	env.fog_aerial_perspective = lerpf(0.55, 0.1, gen)
	env.fog_sky_affect = lerpf(0.25, 0.9, gen)
	env.fog_sun_scatter = gen * (0.02 + 0.3 * dusk_k)
	env.adjustment_saturation = lerpf(1.12, 1.1, gen)
	# у земли гуще: слой по пояс герою
	env.fog_height = hero_height + 0.2
	env.fog_height_density = 0.05 * ground_k
	# объёмный туман — только на высоком качестве и пока нет упрощения
	var vol := Cfg.quality == 2 and _detail < 1 and gen > 0.05
	if vol != _vol_on:
		_vol_on = vol
		env.volumetric_fog_enabled = vol
	if vol:
		env.volumetric_fog_density = 0.02 * gen
		env.volumetric_fog_length = 20.0
		env.volumetric_fog_albedo = fc
	# в тумане далеко не видно: тени и дальность рисования короче
	var sfar: float = Cfg.SUN_FAR[Cfg.quality] if _detail < 2 else minf(65.0, Cfg.SUN_FAR[Cfg.quality])
	sfar = lerpf(sfar, 30.0, gen)
	if absf(sfar - _sh_set) > 0.5:
		_sh_set = sfar
		sun.directional_shadow_max_distance = sfar
		moon.directional_shadow_max_distance = minf(60.0, sfar)
	if is_instance_valid(follow) and follow is Camera3D:
		if _far0 < 0.0:
			_far0 = follow.far
		var nf := lerpf(_far0, FOG_FAR, gen)
		if absf(follow.far - nf) > 1.0 or (gen == 0.0 and follow.far != _far0):
			follow.far = nf
	env.ambient_light_energy = lerpf(0.6, 0.8, day_k)

	# снег
	# в глубине пещеры снег не идёт
	var deep := false
	if follow:
		for cv in caves:
			if is_instance_valid(cv) and cv.depth(follow.global_position) > 0.5:
				deep = true
	snow.visible = not deep
	snow.emitting = level > 0.02
	snow.amount_ratio = clampf(level, 0.02, 1.0)
	var wind := lerpf(0.6, 11.0, storm)
	snow_pm.gravity = Vector3(-wind, -1.2 - storm * 2.0, wind * 0.35)
	snow_pm.initial_velocity_max = 2.6 + storm * 6.0
	if follow:
		snow.global_position = follow.global_position + Vector3(wind * 0.8, 9.0, -wind * 0.25)

func _push_sky(top: Color, hor: Color, sd: Vector3, md: Vector3, day_k: float) -> void:
	sky_mat.set_shader_parameter("top_color", top)
	sky_mat.set_shader_parameter("horizon_color", hor)
	sky_mat.set_shader_parameter("ground_color", hor * 0.6)
	sky_mat.set_shader_parameter("sun_dir", sd)
	sky_mat.set_shader_parameter("moon_dir", md)
	sky_mat.set_shader_parameter("sun_color", sun.light_color)
	sky_mat.set_shader_parameter("night", 1.0 - day_k)
	sky_mat.set_shader_parameter("overcast", maxf(level, fog_k))
