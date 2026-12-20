extends Node3D
## Порывы ветра на Крутых скалах (20.12.2026, решение пользователя).
## Раз в 45–80 с (в снег 30–55, в метель 14–28): ~2,6 с нарастает свист и по земле ползёт позёмка
## в сторону ветра, потом удар порыва ~1,7 с.
##   на открытом месте / у края — сносит по ветру (может сбросить с полки);
##   прижат к стене с наветренной стороны — почти не толкает; лежит — не толкает;
##   держится ледорубами (или на лестнице) — не срывает, только потряхивает.
## Сила — по горной местности под героем (terrain.crag_mask, его же ставит main.gd в atmo.wind_k).
## По сети: время и направление решает хост (событие "gust" [угол]), толкает каждого на его клиенте.
## Создаёт main.gd. Для проверок: --gust=сек — порыв каждые столько секунд (у хоста / одного).

const WARN := 2.6              # свист и позёмка до удара, с
const BLOW := 1.7              # удар, с
const PUSH := 6.5              # скорость сноса на открытом месте на пике, м/с (ходьба 4,2)
const GAPS := [Vector2(45, 80), Vector2(30, 55), Vector2(14, 28), Vector2(45, 80)]   # ясно, снег, метель, туман
const BASE_ANG := 2.81         # откуда обычно дует: как общий ветер atmosphere.gd (−1, 0, 0,35)

var main: Node3D
var hero: CharacterBody3D
var atmo: Node3D
var terrain: Node3D
var phase := 0                 # 0 тихо, 1 нарастает, 2 удар
var ph_t := 0.0
var wait := 25.0               # до следующего порыва (только хост / один)
var test_every := 0.0
var dir := Vector3(-1, 0, 0.35).normalized()
var k_here := 0.0              # насколько здесь горы (0..1)
var shelter := 0.0             # 0 открыто, 1 за стеной (для проверок)
var push := Vector3.ZERO       # чем толкает сейчас (для проверок)
var gusts := 0
var whistle: AudioStreamPlayer
var whoosh: AudioStreamPlayer
var streaks: GPUParticles3D
var spm: ParticleProcessMaterial

func setup(m: Node3D) -> void:
	main = m
	hero = m.hero
	atmo = m.atmo
	terrain = m.terrain
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--gust="):
			test_every = maxf(4.5, a.substr(7).to_float())
			wait = 3.0
	whistle = AudioStreamPlayer.new()
	whistle.stream = load("res://assets/sounds/wind_loop.ogg")
	whistle.volume_db = -60.0
	whistle.bus = "Master"
	add_child(whistle)
	whoosh = AudioStreamPlayer.new()
	whoosh.stream = load("res://assets/sounds/wind_loop.ogg")
	whoosh.volume_db = -60.0
	add_child(whoosh)
	_make_streaks()
	if Net.active:
		Net.event_in.connect(_on_event)

func _on_event(from: int, kind: String, d: Variant) -> void:
	if kind == "gust" and from == 1 and not Net.is_host:
		start(float(d))

## Начать порыв: дует в сторону угла ang (по XZ).
func start(ang: float) -> void:
	dir = Vector3(cos(ang), 0, sin(ang))
	phase = 1
	ph_t = 0.0
	gusts += 1

func _host_tick(delta: float) -> void:
	if Net.active and not Net.is_host:
		return
	if phase != 0:
		return
	wait -= delta
	if wait > 0.0:
		return
	var g: Vector2 = GAPS[clampi(atmo.weather, 0, 3)]
	wait = test_every if test_every > 0.0 else randf_range(g.x, g.y)
	var ang := BASE_ANG + randf_range(-0.7, 0.7)
	start(ang)
	if Net.active and Net.is_host and Net.order.size() > 1:
		Net.send_event("gust", ang)

## Насколько сейчас дует: 0..1 (нарастание и сам удар).
func warn_k() -> float:
	return clampf(ph_t / WARN, 0.0, 1.0) if phase == 1 else (1.0 if phase == 2 else 0.0)

func blow_k() -> float:
	if phase != 2:
		return 0.0
	return smoothstep(0.0, 0.22, ph_t) * smoothstep(BLOW, BLOW - 0.7, ph_t)

func _process(delta: float) -> void:
	if hero == null or atmo == null:
		return
	_host_tick(delta)
	k_here = clampf(atmo.wind_k, 0.0, 1.0)
	if phase == 1:
		ph_t += delta
		if ph_t >= WARN:
			phase = 2
			ph_t = 0.0
			if k_here > 0.1:
				whoosh.pitch_scale = 0.75
				whoosh.volume_db = linear_to_db(0.9 * k_here) - 2.0
				if not whoosh.playing:
					whoosh.play(randf() * 3.0)
	elif phase == 2:
		ph_t += delta
		if ph_t >= BLOW:
			phase = 0
			ph_t = 0.0
	_sound(delta)
	_drift()

func _sound(delta: float) -> void:
	var w := warn_k()
	var b := blow_k()
	# свист: громче и выше к удару, на ударе — вой, потом стихает
	var loud := (w * w * 0.75 if phase == 1 else 0.0) + b
	loud *= k_here
	if loud > 0.01:
		if not whistle.playing:
			whistle.play(randf() * 3.0)
		whistle.volume_db = linear_to_db(clampf(loud, 0.001, 1.0)) - 3.0
		whistle.pitch_scale = lerpf(1.1, 1.9, w * 0.7 + b * 0.3)
	elif whistle.playing:
		whistle.volume_db = move_toward(whistle.volume_db, -60.0, delta * 40.0)
		if whistle.volume_db <= -59.0:
			whistle.stop()
	if whoosh.playing:
		if phase == 0:
			whoosh.volume_db = move_toward(whoosh.volume_db, -60.0, delta * 25.0)
			if whoosh.volume_db <= -59.0:
				whoosh.stop()

func _physics_process(_delta: float) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	push = Vector3.ZERO
	var b := blow_k() * k_here
	if b > 0.01 and not hero.dead and not hero.in_scene and hero.carried_by == 0 and hero.trap_id < 0:
		if hero.grip != hero.G_NONE or not hero.ladder.is_empty():
			hero.hit_shake = maxf(hero.hit_shake, 0.3 * b)      # держится ледорубами: только потряхивает
		elif not hero.limp():
			shelter = _shelter()
			push = dir * PUSH * b * (1.0 - 0.9 * shelter)
	hero.wind_push = push

## За стеной ли герой: скала (или постройка) с наветренной стороны вплотную — 1, открыто — 0.
func _shelter() -> float:
	var p := hero.global_position
	var best := 0.0
	var space := get_world_3d().direct_space_state
	for hgt: float in [0.45, 1.0]:
		var from := p + Vector3(0, hgt, 0)
		var q := PhysicsRayQueryParameters3D.create(from, from - dir * 1.8)
		q.exclude = [hero.get_rid()]
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			var d: float = from.distance_to(hit.position)
			best = maxf(best, smoothstep(1.8, 0.8, d) * (0.6 if hgt < 0.5 else 1.0))
	# земля выше головы с наветренной стороны (подробная земля может быть ещё не загружена)
	for s: float in [0.9, 1.6]:
		var g: float = terrain.height_at(p.x - dir.x * s, p.z - dir.z * s)
		if g > p.y + 1.1:
			best = maxf(best, smoothstep(1.8, 0.8, s))
	return best

# ---------- позёмка порыва: снег стелется по земле в сторону ветра ----------
func _make_streaks() -> void:
	streaks = GPUParticles3D.new()
	streaks.amount = 260
	streaks.lifetime = 1.4
	streaks.local_coords = false
	streaks.emitting = false
	streaks.visibility_aabb = AABB(Vector3(-30, -6, -30), Vector3(60, 12, 60))
	streaks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spm = ParticleProcessMaterial.new()
	spm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	spm.emission_box_extents = Vector3(14, 0.35, 14)
	spm.spread = 6.0
	spm.flatness = 0.9
	spm.initial_velocity_min = 7.0
	spm.initial_velocity_max = 12.0
	spm.gravity = Vector3(0, -0.4, 0)
	spm.turbulence_enabled = true
	spm.turbulence_noise_strength = 0.6
	spm.turbulence_noise_scale = 2.5
	spm.particle_flag_align_y = true
	spm.scale_min = 0.6
	spm.scale_max = 1.4
	var gr := Gradient.new()
	gr.set_color(0, Color(1, 1, 1, 0))
	gr.set_color(1, Color(1, 1, 1, 0))
	gr.add_point(0.2, Color(1, 1, 1, 0.8))
	gr.add_point(0.7, Color(1, 1, 1, 0.6))
	var gt := GradientTexture1D.new()
	gt.gradient = gr
	spm.color_ramp = gt
	streaks.process_material = spm
	var img := Image.create(16, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 16:
			var dx := absf(x - 7.5) / 7.5
			var dy := absf(y - 31.5) / 31.5
			img.set_pixel(x, y, Color(1, 1, 1, clampf((1.0 - dx * dx) * (1.0 - dy * dy * dy), 0.0, 1.0)))
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.albedo_color = Color(0.93, 0.96, 1.0, 0.75)
	m.disable_receive_shadows = true
	var q := QuadMesh.new()
	q.size = Vector2(0.15, 1.0)
	q.material = m
	streaks.draw_pass_1 = q
	add_child(streaks)

func _drift() -> void:
	var w := warn_k()
	var b := blow_k()
	var k := k_here * ((w * w * 0.8) if phase == 1 else 0.0) + k_here * b
	if phase == 2 and b < 0.05 and ph_t > 0.5:
		k = 0.0
	streaks.emitting = k > 0.03
	if not streaks.emitting:
		return
	streaks.amount_ratio = clampf(k, 0.05, 1.0)
	spm.direction = dir + Vector3(0, 0.04, 0)
	spm.initial_velocity_min = 5.0 + 9.0 * b + 3.0 * w
	spm.initial_velocity_max = 9.0 + 12.0 * b + 3.0 * w
	# стелется у самой земли героя, рождается с наветренной стороны
	var p := hero.global_position - dir * 7.0
	streaks.global_position = Vector3(p.x, hero.global_position.y + 0.3, p.z)
