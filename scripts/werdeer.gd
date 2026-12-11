extends Node3D
## Олень-оборотень (своя модель: tools/make_deer.py → assets/deer.res, мех и глаза — deer_fur/deer_eye.gdshader,
## ворс — слои deer_shell.gdshader на отдельной копии меша, видны до SHELL_RANGE м).
## Днём — милый пятнистый олень: бродит, щиплет травку, моргает, крутит ушами, никого не трогает.
## С 20:00 до 5:00 (если герой не успел лечь спать — сон переносит сразу в утро)
## тот же олень, только мрачный: встаёт на задние ноги и ходит как человек, передние ноги висят,
## как руки, рога вырастают, шерсть темнеет, глаза хмурятся и тлеют красным, видны зубы.
## Если видит героя — гонится и бьёт. К горящему огню не подходит.
## Днём ударили ледорубом — пугается и убегает, а вечером именно он сразу находит обидчика (grudge).
## Мультиплеер: решения (кого видит, куда идёт, удар) должен считать хост.

signal hit_hero(hero: Node3D, dmg: float)
signal transformed(night: bool)

const MESH_PATH := "res://assets/deer.res"
const NIGHT_FROM := 20.0
const NIGHT_TO := 5.0

const DAY_SCALE := 1.0        # днём ~1.5 м
const NIGHT_SCALE := 1.42     # ночью крупнее; стоя — под 3 м
const UPRIGHT := PI / 2       # встаёт ровно, как человек
const HIP := Vector3(0, 0.74, -0.25)   # тазобедренный сустав — вокруг него встаёт
const SHELL_LAYERS := 8         # слоёв ворса
const SHELL_RANGE := 22.0       # дальше ворс не рисуется (в шейдерах — SHELL_FAR)
const HORN_DAY := 0.27        # днём рожки маленькие, ночью вырастают до 1

const DAY_WALK := 1.1
const NIGHT_WALK := 1.7
const CHASE := 6.1            # герой: шаг 4.2, бег 6.8 — убежать можно только бегом
const SIGHT := 40.0           # ночью видит так далеко (в метель меньше)
const FOV := 120.0            # поле зрения, градусов: ночью замечает только того, кто перед ним
const LOST := 1.5             # в погоне: сколько секунд помнит героя, скрывшегося за деревом или горой
const HUNT_TIME := 25.0       # сколько секунд обыскивает место, где засиделся игрок
const FORGET := 7.0           # сколько секунд ищет, потеряв из виду
const HIT_RANGE := 2.5        # с какого расстояния начинает бить
const HIT_DMG := 34.0         # серьёзный удар (у героя будет 100 ХП)
const HIT_CD := 0.9
const WINDUP := 0.16           # замах короткий — бьёт почти сразу
const FIRE_KEEP := 9.0        # ближе к горящему огню не подходит

enum { WANDER, GRAZE, TRANSFORM, PROWL, CHASE_S, SEARCH, ATTACK, STARE, FLEE, HUNT }

var terrain: Node3D
var atmo: Node3D
var heroes: Array = []
var is_safe: Callable          # is_safe.call(pos) -> bool: рядом горящий огонь
var fire_at: Callable          # fire_at.call(pos) -> Vector3: ближайший огонь (INF — нет)
var home := Vector3.ZERO
var home_loc := 0              # из своей локации не выходит
var night := false
var state := WANDER
var state_t := 0.0
var goal := Vector3.ZERO
var yaw := 0.0
var last_seen := Vector3.ZERO
var hit_cd := 0.0
var hit_done := false
var t := 0.0
var rng := RandomNumberGenerator.new()
var see_t := 0.0               # видит героя без перерыва (чтобы не замечал мгновенно)
var twitch_t := 0.0
var twitch := 0.0

var day_model: Node3D
var body: MeshInstance3D
var fur: MeshInstance3D         # слои ворса поверх body
var skel: Skeleton3D
var B := {}                    # имя кости → номер
var blink := 0.0
var blink_t := 1.0
var ear_t := 1.0
var ear_side := 1.0
var ear_k := 0.0               # взмах уха 1→0
var look_yaw := 0.0            # куда повёрнута голова
var look_pitch := 0.0
var look_t := 0.0
var look_goal := Vector2.ZERO
var head_tilt := 0.0
var graze_k := 0.0             # опустил голову к земле
var jaw_k := 0.0
var h_dist := INF
var grudge: Node3D = null       # кто ударил днём: вечером сразу бежит к нему
var flee_side := 0.0
var flinch := 0.0              # вздрогнул от удара 1→0
const FLEE_SPEED := 8.5               # убегает быстрее, чем бегает герой
const HUNT_FAR := 15.0          # обиженный ночью издалека бежит быстро, вблизи — как обычно
const SCARE_R := 13.0           # обиженный днём героя к себе не подпускает
var h_near: Node3D
var walk_ph := 0.0
var up_k := 0.0                # 0 — на четырёх ногах, 1 — стоит
var horn_k := 0.0              # рога и красные глаза: 0..1
var head_fx: Node3D
var eye_light: OmniLight3D
var smoke: GPUParticles3D
var voice: AudioStreamPlayer3D
var steps: AudioStreamPlayer3D
var hooves: AudioStreamPlayer3D
var step_ph := 0.0
var tilt := Basis()            # наклон по склону (днём, на четырёх ногах)
var foot_lift := 0.0           # насколько приподнять, чтобы копыта не уходили в землю
const HOOF_H := 0.057          # низ копыта ниже кости копыта
const HOOFS := ["BHoof.L", "BHoof.R", "FHoof.L", "FHoof.R"]

static var _snd := {}
# настоящие голоса (из видео, почищены от шума природы): assets/sounds
const SND_TRANSFORM := preload("res://assets/sounds/deer_transform.ogg")
const SND_HOOF := [
	preload("res://assets/sounds/hoof1.ogg"),
	preload("res://assets/sounds/hoof2.ogg"),
	preload("res://assets/sounds/hoof3.ogg"),
	preload("res://assets/sounds/hoof4.ogg"),
]
const SND_ATTACK := [
	preload("res://assets/sounds/deer_attack1.ogg"),
	preload("res://assets/sounds/deer_attack2.ogg"),
	preload("res://assets/sounds/deer_attack3.ogg"),
]
static var force_night := false
   # только для проверки: --deerforce

func setup(tr: Node3D, at: Node3D, hs: Array, safe: Callable, pos: Vector3, seed_v: int) -> void:
	terrain = tr
	atmo = at
	heroes = hs
	is_safe = safe
	rng.seed = seed_v
	home = pos
	home_loc = terrain.location_at(pos.x, pos.z)
	position = _push_out(pos, terrain.solids_near(pos.x, pos.z, 3.0))
	position.y = terrain.height_at(position.x, position.z)
	yaw = rng.randf() * TAU
	# звуки готовим заранее: если делать их в момент рыка — игра дёргается
	for nm in ["hit", "crack"]:
		_sound(nm)
	_build_deer()
	_build_fx()
	_set_night(_is_night_hour(), true)
	_new_wander_goal()

# ---------------- внешний вид ----------------

static var _mesh: ArrayMesh
static var _skin: Skin
static var _shell: ShaderMaterial
static var _hide: ShaderMaterial

static func _get_mesh() -> ArrayMesh:
	if _mesh == null:
		_mesh = load(MESH_PATH)
		var base := ShaderMaterial.new()
		base.shader = load("res://scripts/deer_fur.gdshader")
		var eye := ShaderMaterial.new()
		eye.shader = load("res://scripts/deer_eye.gdshader")
		_mesh.surface_set_material(0, base)
		_mesh.surface_set_material(1, eye)
		# слои ворса: цепочка next_pass, от корней к кончикам
		var sh: Shader = load("res://scripts/deer_shell.gdshader")
		var prev: ShaderMaterial = null
		for i in SHELL_LAYERS:
			var lm := ShaderMaterial.new()
			lm.shader = sh
			lm.set_shader_parameter("layer", float(i + 1) / SHELL_LAYERS)
			if prev == null:
				_shell = lm
			else:
				prev.next_pass = lm
			prev = lm
		_hide = ShaderMaterial.new()
		_hide.shader = Shader.new()
		_hide.shader.code = "shader_type spatial;\nrender_mode unshaded;\nvoid vertex() { POSITION = vec4(2.0, 2.0, 2.0, 1.0); }\nvoid fragment() { discard; }\n"
		_skin = Skin.new()
		for i in (_mesh.get_meta("bones") as Array).size():
			var b: Array = _mesh.get_meta("bones")[i]
			_skin.add_bind(i, Transform3D(Basis(), -Vector3(b[2], b[3], b[4])))
	return _mesh

## Всё тяжёлое, что нужно первому оленю (зовёт main.gd при загрузке).
static func warm() -> void:
	_get_mesh()
	for nm in ["hit", "crack"]:
		_sound(nm)

func _build_deer() -> void:
	var m := _get_mesh()
	day_model = Node3D.new()
	add_child(day_model)
	skel = Skeleton3D.new()
	day_model.add_child(skel)
	var bones: Array = m.get_meta("bones")
	for i in bones.size():
		var b: Array = bones[i]
		skel.add_bone(b[0])
		B[b[0]] = i
		var at := Vector3(b[2], b[3], b[4])
		var par := int(b[1])
		if par >= 0:
			skel.set_bone_parent(i, par)
			at -= Vector3(bones[par][2], bones[par][3], bones[par][4])
		skel.set_bone_rest(i, Transform3D(Basis(), at))
		skel.set_bone_pose_position(i, at)
	body = MeshInstance3D.new()
	body.mesh = m
	body.skin = _skin
	skel.add_child(body)
	body.skeleton = NodePath("..")
	fur = MeshInstance3D.new()
	fur.mesh = m
	fur.skin = _skin
	fur.set_surface_override_material(0, _shell)
	fur.set_surface_override_material(1, _hide)
	fur.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fur.visibility_range_end = SHELL_RANGE
	skel.add_child(fur)
	fur.skeleton = NodePath("..")
	# каждый олень чуть своего размера
	day_model.set_meta("size", rng.randf_range(0.93, 1.07))
	head_fx = Node3D.new()
	day_model.add_child(head_fx)
	eye_light = OmniLight3D.new()
	eye_light.light_color = Color(1.0, 0.12, 0.06)
	eye_light.light_energy = 0.0
	eye_light.light_specular = 0.0
	eye_light.omni_range = 1.1
	eye_light.position = Vector3(0, 0.14, 0.42)
	eye_light.visible = false
	head_fx.add_child(eye_light)

## Повернуть кость (оси модели: +x вправо от морды влево, +z вперёд; поворот вокруг x плюсом — наклон вперёд).
func _bone(nm: String, rx: float, ry := 0.0, rz := 0.0) -> void:
	skel.set_bone_pose_rotation(B[nm], Quaternion(Basis(Vector3.UP, ry) * Basis(Vector3.RIGHT, rx) * Basis(Vector3.BACK, rz)))

## Одна нога: ph — фаза шага, amp — размах, add — постоянный доворот (стоит на двух ногах).
func _leg(front: bool, sd: String, ph: float, amp: float, lift: float, add: float) -> void:
	var sw := sin(ph) * amp
	var up := maxf(0.0, -cos(ph)) * lift        # нога идёт вперёд — поднята
	if front:
		_bone("FUp." + sd, add + sw - up * 0.35)
		_bone("FLo." + sd, up * 1.1)
		_bone("FHoof." + sd, up * 0.5 - sw * 0.5)
	else:
		_bone("BUp." + sd, add + sw - up * 0.55)
		_bone("BLo." + sd, up * 0.95)
		_bone("BHock." + sd, -up * 0.35)
		_bone("BHoof." + sd, -sw * 0.6 + up * 0.35)

## Мелкая жизнь: моргает, дёргает ушами, оглядывается; днём с любопытством смотрит на героя рядом.
func _life(delta: float) -> void:
	blink_t -= delta
	if blink_t < 0.0:
		blink_t = rng.randf_range(1.6, 4.5) if rng.randf() > 0.2 else 0.28
		if night:
			blink_t *= 3.0
	blink = 1.0 - smoothstep(0.0, 0.09, absf(blink_t - 0.12))
	ear_t -= delta
	if ear_t < 0.0:
		ear_t = rng.randf_range(0.8, 3.5)
		ear_side = 1.0 if rng.randf() < 0.5 else -1.0
		ear_k = 1.0
	ear_k = maxf(0.0, ear_k - delta * 3.0)
	look_t -= delta
	var want_tilt := 0.0
	if night:
		# голова ночью иногда резко дёргается вбок
		# высматривает: водит головой из стороны в сторону (вместе с ней — и поле зрения)
		look_goal = Vector2(sin(t * 1.5) * 0.9, 0.0) if state in [PROWL, SEARCH, HUNT] else Vector2.ZERO
		twitch_t -= delta
		if twitch_t <= 0.0:
			twitch_t = rng.randf_range(0.6, 3.0)
			twitch = rng.randf_range(-0.6, 0.6) if (rng.randf() < 0.5 and state != CHASE_S) else 0.0
		want_tilt = twitch
	elif h_near != null and h_dist < 9.0 and state != GRAZE:
		var v := h_near.global_position + Vector3(0, 0.9, 0) - global_position
		var fl := global_transform.basis.orthonormalized().inverse() * v
		look_goal = Vector2(clampf(wrapf(atan2(-fl.x, -fl.z), -PI, PI), -1.1, 1.1), 0.0)
		want_tilt = 0.22 * signf(look_goal.x + 0.001)     # склонил голову набок
	elif look_t < 0.0:
		look_t = rng.randf_range(1.5, 4.0)
		look_goal = Vector2(rng.randf_range(-0.7, 0.7), rng.randf_range(-0.15, 0.15)) if rng.randf() < 0.6 else Vector2.ZERO
	var k := 1.0 - exp(-delta * 4.0)
	look_yaw = lerpf(look_yaw, look_goal.x, k)
	look_pitch = lerpf(look_pitch, look_goal.y, k)
	head_tilt = lerpf(head_tilt, want_tilt, 1.0 - exp(-delta * (16.0 if night else 4.0)))
	graze_k = move_toward(graze_k, 1.0 if state == GRAZE and not night else 0.0, delta * 0.9)
	var bite := state == ATTACK or state == CHASE_S
	jaw_k = move_toward(jaw_k, (0.42 if bite else 0.06) * horn_k, delta * 3.0)

## Ставит модель: на четырёх ногах или стоя (up_k), шагает, двигает головой, ушами, хвостом.
func _pose(delta: float, spd: float) -> void:
	_life(delta)
	var size: float = day_model.get_meta("size")
	var s := lerpf(DAY_SCALE, NIGHT_SCALE, up_k) * size
	var run := clampf((spd - 3.0) / 3.0, 0.0, 1.0)
	# размах ноги и частота шага связаны, чтобы копыта не скользили
	var go := clampf(spd / 0.8, 0.0, 1.0)
	var amp := lerpf(0.36, 0.72, run)
	var omega := spd * PI / (2.0 * 0.70 * s * sin(amp))
	walk_ph = fmod(walk_ph + delta * minf(omega, 15.0), TAU)
	var a := UPRIGHT * up_k - run * 0.25 * up_k     # стоит ровно; на бегу чуть наклоняется вперёд
	var rx := Basis(Vector3.RIGHT, -a)
	var ry := Basis(Vector3.UP, PI)
	var hip := HIP * s
	day_model.transform = Transform3D(ry * rx * Basis.from_scale(Vector3.ONE * s), ry * (hip - rx * hip))
	var breath := sin(t * (2.0 if not night else 3.2))
	var sw := sin(walk_ph)
	var day := 1.0 - up_k
	# туловище
	_bone("Hips", 0.0, sw * 0.05 * go * day, sin(walk_ph * 2.0) * 0.02 * go * day)
	_bone("Chest", breath * 0.012 + graze_k * 0.42 + 0.12 * up_k, -sw * 0.07 * go * day)
	skel.set_bone_pose_scale(B["Chest"], Vector3.ONE * (1.0 + breath * 0.008))
	# ноги
	var lift := lerpf(0.75, 1.15, run) * go
	var am := amp * go
	var gal := run * day            # днём на бегу — скачками: задние и передние ноги парами
	flinch = maxf(0.0, flinch - delta * 2.5)
	_leg(false, "L", walk_ph, am, lift, a)
	_leg(false, "R", walk_ph + lerpf(PI, 0.45, gal), am, lift, a)
	for i in 2:
		var sd: String = "L" if i == 0 else "R"
		var ph := walk_ph + lerpf(PI if i == 0 else 0.0, PI + (0.0 if i == 0 else 0.45), gal)
		if up_k < 0.001:
			_leg(true, sd, ph, am, lift, -graze_k * 0.42)
			continue
		# передние ноги висят вдоль тела, как руки, чуть качаются в такт шагу
		var arm := (a - 0.16) * 1.0 + sin(ph) * 0.14 * go * up_k + breath * 0.02 + sin(ph) * am * day
		var bend := -0.30 * up_k
		if state == ATTACK and i == 1:
			# один быстрый удар сверху вниз
			var k := state_t / WINDUP
			arm += -2.0 * ease(clampf(k, 0.0, 1.0), 0.6) if k < 1.0 else lerpf(-2.0, 0.6, clampf((k - 1.0) * 5.0, 0.0, 1.0))
		_bone("FUp." + sd, arm)
		_bone("FLo." + sd, bend)
		_bone("FHoof." + sd, 0.5 * up_k)
	# шея и голова: ночью выдвинута вперёд, смотрит исподлобья
	var nod := sin(walk_ph * 2.0) * 0.05 * go * day
	var nibble := graze_k * sin(t * 7.0) * 0.05
	_bone("Neck", a * 1.0 - 0.12 * up_k + 0.30 * up_k + graze_k * 1.85 + nod + breath * 0.01, look_yaw * 0.4 * day * (1.0 - graze_k))
	_bone("Head", -0.12 * up_k - 0.95 * graze_k - nod + nibble + look_pitch + run * 0.1, look_yaw * 0.6 * (1.0 - graze_k), head_tilt)
	# тянется к земле
	var st := 1.0 + 0.45 * graze_k
	skel.set_bone_pose_scale(B["Neck"], Vector3(1, st, 1))
	skel.set_bone_pose_scale(B["Head"], Vector3(1, 1.0 / st, 1))
	_bone("Jaw", jaw_k + graze_k * maxf(0.0, sin(t * 7.0)) * 0.12)
	# уши: днём торчат и дёргаются, ночью прижаты назад
	for sd in ["L", "R"]:
		var q := 1.0 if sd == "L" else -1.0
		var fl := sin(ear_k * PI * 3.0) * 0.45 * ear_k if q == ear_side else 0.0
		_bone("Ear." + sd, -0.35 * horn_k, q * (0.55 * horn_k + fl * 0.6), q * (fl - 0.12 * breath * 0.3 - 0.10 * horn_k))
		var g := lerpf(HORN_DAY, 1.0, ease(horn_k, 0.6))
		skel.set_bone_pose_scale(B["Antler." + sd], Vector3.ONE * g)
		_bone("Antler." + sd, 0.0, 0.0, -q * 0.12 * horn_k)
	# хвостик виляет
	var wag := sin(t * 11.0) * smoothstep(0.2, 0.8, sin(t * 0.7 + yaw)) * day
	skel.set_bone_pose_scale(B["Tail"], Vector3.ONE * lerpf(1.0, 0.6, up_k))
	skel.set_bone_pose_position(B["Tail"], Vector3(0, 0.09 + 0.06 * up_k, -0.22 + 0.10 * up_k))      # стоя — сзади, а не между ног
	_bone("Tail", -0.1 + 1.0 * up_k, wag * 0.5, wag * 0.25)
	_fit_ground(delta, s)
	day_model.position.y += absf(sin(walk_ph)) * 0.16 * gal + sin(flinch * PI) * 0.18 * s
	if gal > 0.0:
		day_model.transform.basis = day_model.transform.basis * Basis(Vector3.RIGHT, sin(walk_ph) * 0.14 * gal)
	head_fx.transform = skel.get_bone_global_pose(B["Head"])
	body.set_instance_shader_parameter("night", horn_k)
	fur.set_instance_shader_parameter("night", horn_k)
	body.set_instance_shader_parameter("blink", blink)
	body.set_instance_shader_parameter("look", Vector2(-look_yaw * 0.12, look_pitch * 0.3))
	eye_light.visible = horn_k > 0.05 and h_dist < 60.0
	eye_light.light_energy = horn_k * (0.03 + sin(t * 9.0) * 0.004)

## Наклоняет оленя по склону и приподнимает, если какое-то копыто ушло в землю.
func _fit_ground(delta: float, s: float) -> void:
	var gb := global_transform.basis.orthonormalized()
	var fwd := -gb.z
	var right := gb.x
	var p := global_position
	var k := s / DAY_SCALE
	var hf: float = terrain.height_at(p.x + fwd.x * 0.42 * k, p.z + fwd.z * 0.42 * k)
	var hb: float = terrain.height_at(p.x - fwd.x * 0.42 * k, p.z - fwd.z * 0.42 * k)
	var hr: float = terrain.height_at(p.x + right.x * 0.15 * k, p.z + right.z * 0.15 * k)
	var hl: float = terrain.height_at(p.x - right.x * 0.15 * k, p.z - right.z * 0.15 * k)
	# стоя на задних ногах не наклоняется — только на четырёх
	var day := 1.0 - up_k
	var pitch := atan2(hf - hb, 0.84 * k) * day
	var roll := atan2(hr - hl, 0.3 * k) * day * 0.6
	var want := Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, roll)
	tilt = tilt.slerp(want, minf(1.0, delta * 10.0)).orthonormalized()
	day_model.transform = Transform3D(tilt) * day_model.transform
	# какое копыто глубже всех ушло в землю — на столько и поднимаем
	var deep := -1.0
	var xf := global_transform * day_model.transform
	for i in HOOFS.size():
		if up_k > 0.5 and i >= 2:
			continue          # ночью стоит на задних, передние в воздухе
		var hp := xf * skel.get_bone_global_pose(B[HOOFS[i]]).origin
		var bottom := hp.y - HOOF_H * s
		deep = maxf(deep, terrain.height_at(hp.x, hp.z) - bottom)
	var want_lift := maxf(-0.12 * s, deep)     # ноги согнуты — чуть опускаем, чтобы не парил
	# вверх — сразу, вниз — плавно
	foot_lift = want_lift if want_lift > foot_lift else lerpf(foot_lift, want_lift, minf(1.0, delta * 6.0))
	day_model.position.y += foot_lift

func _build_fx() -> void:
	# чёрный дым при превращении
	smoke = GPUParticles3D.new()
	smoke.amount = 90
	smoke.lifetime = 2.2
	smoke.one_shot = true
	smoke.explosiveness = 0.85
	smoke.emitting = false
	smoke.position = Vector3(0, 1.4, 0)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.8
	pm.direction = Vector3.UP
	pm.spread = 180.0
	pm.initial_velocity_min = 0.6
	pm.initial_velocity_max = 2.2
	pm.gravity = Vector3(0, 0.5, 0)
	pm.damping_min = 0.8
	pm.damping_max = 1.4
	pm.scale_min = 0.6
	pm.scale_max = 1.5
	var curve := CurveTexture.new()
	var c := Curve.new()
	c.add_point(Vector2(0, 0.3))
	c.add_point(Vector2(0.3, 1.0))
	c.add_point(Vector2(1, 0.0))
	curve.curve = c
	pm.scale_curve = curve
	smoke.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.9, 0.9)
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.03, 0.02, 0.03, 0.75)
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	var g := GradientTexture2D.new()
	var gr := Gradient.new()
	gr.set_color(0, Color(1, 1, 1, 1))
	gr.set_color(1, Color(1, 1, 1, 0))
	g.gradient = gr
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.5)
	g.fill_to = Vector2(1.0, 0.5)
	sm.albedo_texture = g
	q.material = sm
	smoke.draw_pass_1 = q
	add_child(smoke)
	voice = AudioStreamPlayer3D.new()
	voice.unit_size = 14.0
	voice.max_distance = 160.0
	voice.position = Vector3(0, 2.8, 0)
	add_child(voice)
	steps = AudioStreamPlayer3D.new()
	steps.unit_size = 6.0
	steps.max_distance = 60.0
	steps.volume_db = -4.0
	add_child(steps)
	hooves = AudioStreamPlayer3D.new()
	hooves.unit_size = 4.0
	hooves.max_distance = 45.0
	hooves.volume_db = -15.0
	hooves.max_polyphony = 2
	add_child(hooves)

# ---------------- звуки (рисуем волну прямо в коде) ----------------

static func _sound(name: String) -> AudioStreamWAV:
	if _snd.has(name):
		return _snd[name]
	var rate := 22050
	var len_s: float = {"growl": 1.8, "shriek": 1.5, "hit": 0.35, "step": 0.18, "crack": 1.2}[name]
	var n := int(rate * len_s)
	var data := PackedByteArray()
	data.resize(n * 2)
	var ph := 0.0
	var ph2 := 0.0
	var lp := 0.0
	var r := RandomNumberGenerator.new()
	r.seed = name.hash()
	for i in n:
		var x := float(i) / rate
		var k := x / len_s
		var v := 0.0
		var nz := r.randf_range(-1.0, 1.0)
		match name:
			"growl":
				# низкое хриплое рычание, дрожит
				var f := 58.0 + sin(x * 31.0) * 9.0 + sin(x * 7.0) * 6.0
				ph += f / rate
				var saw := fmod(ph, 1.0) * 2.0 - 1.0
				lp = lerpf(lp, nz, 0.08)
				v = (saw * 0.6 + lp * 1.6) * (0.6 + 0.4 * sin(x * 23.0)) * sin(PI * k) * 0.8
			"shriek":
				# визг: высокий, срывается вниз, с хрипом
				var f := lerpf(1350.0, 420.0, pow(k, 0.7)) + sin(x * 70.0) * 40.0
				ph += f / rate
				ph2 += f * 1.51 / rate
				var tone := sin(ph * TAU) * 0.5 + sin(ph2 * TAU) * 0.3
				v = (tone + nz * 0.35) * smoothstep(0.0, 0.05, k) * pow(1.0 - k, 1.3) * 0.75
			"hit":
				# глухой тяжёлый удар
				ph += lerpf(110.0, 40.0, k) / rate
				lp = lerpf(lp, nz, 0.3)
				v = (sin(ph * TAU) * 0.9 + lp * 0.6) * exp(-k * 7.0)
			"step":
				lp = lerpf(lp, nz, 0.12)
				v = lp * 2.2 * exp(-k * 9.0)
			"crack":
				# хруст костей при превращении
				var burst := 1.0 if r.randf() < 0.012 + 0.03 * sin(PI * k) else 0.0
				lp = lerpf(lp, nz * burst * 3.0, 0.6)
				v = lp * 0.9
		var s := int(clampf(v, -1.0, 1.0) * 32000.0)
		data.encode_s16(i * 2, s)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	_snd[name] = w
	return w

func _say(name: String, pitch := 1.0) -> void:
	if name in ["growl", "shriek"]:
		# крик оборотня — настоящий, не перебиваем начатый крик
		if voice.playing and (voice.stream == SND_TRANSFORM or name == "growl"):
			return
		voice.stream = SND_ATTACK[rng.randi() % SND_ATTACK.size()]
		voice.pitch_scale = pitch * rng.randf_range(0.94, 1.04)
		voice.play()
		return
	voice.stream = _sound(name)
	voice.pitch_scale = pitch * rng.randf_range(0.92, 1.08)
	voice.play()

# ---------------- удар ледорубом ----------------

## Луч прицела попал в оленя? Расстояние до попадания или -1.
func ray_hit(from: Vector3, dir: Vector3) -> float:
	var best := -1.0
	var xf := skel.global_transform
	var s := xf.basis.get_scale().x
	for q in [["Hips", 0.30], ["Chest", 0.30], ["Neck", 0.22], ["Head", 0.32]]:
		var c: Vector3 = xf * (skel.get_bone_global_pose(B[q[0]]).origin + Vector3(0, 0.08 if q[0] == "Head" else 0.0, 0))
		var r: float = q[1] * s
		var k := (c - from).dot(dir)
		if k > 0.0 and (from + dir * k).distance_to(c) < r:
			var kk := k - r * 0.5
			if best < 0.0 or kk < best:
				best = kk
	return best

func take_strike(h: Node3D, dir: Vector3) -> void:
	grudge = h
	flinch = 1.0
	steps.stream = _sound("hit")
	steps.pitch_scale = 1.25
	steps.play()
	if night:
		# ночью не пугается — только злится
		if state in [WANDER, PROWL, SEARCH, HUNT]:
			state = CHASE_S
			state_t = 0.0
			_say("shriek")
	elif state != TRANSFORM:
		_start_flee(dir)

## Птица-крикун: в страхе бежит прочь от крика (и днём, и ночью), какое-то время никого не трогает.
const SCARE_S := 18.0
var scared_t := 0.0
var scare_from := Vector3.INF
func scare(from: Vector3) -> void:
	scare_from = from
	scared_t = SCARE_S
	if state != TRANSFORM:
		_start_flee()
		_say("shriek", 1.35)

func _start_flee(_dir := Vector3.ZERO) -> void:
	state = FLEE
	state_t = 0.0
	flee_side = rng.randf_range(-0.5, 0.5)

# ---------------- поведение ----------------

func _is_night_hour() -> bool:
	if force_night:
		return true
	var h: float = fmod(atmo.hour, 24.0)
	return h >= NIGHT_FROM or h < NIGHT_TO

func _set_night(on: bool, instant := false) -> void:
	night = on
	if instant:
		up_k = 1.0 if on else 0.0
		horn_k = up_k
		state = PROWL if on else WANDER
	state_t = 0.0

func _new_wander_goal() -> void:
	for i in 8:
		var a := rng.randf() * TAU
		var d := rng.randf_range(6.0, 28.0 if not night else 45.0)
		var g := home + Vector3(cos(a) * d, 0, sin(a) * d)
		if terrain.normal_at(g.x, g.z).y > 0.8 and terrain.solids_near(g.x, g.z, _girth() + 0.5).is_empty():
			goal = g
			return
	goal = home

func _nearest_hero() -> Node3D:
	var best: Node3D = null
	var bd := INF
	for h in heroes:
		if not is_instance_valid(h) or h.get("dead"):
			continue
		var d: float = (h as Node3D).global_position.distance_to(global_position)
		if d < bd:
			bd = d
			best = h
	return best

## Видит ли героя: близко, в поле зрения и между ними нет горы, ствола или большого камня.
## Уже заметил (гонится, бьёт, стоит у огня) — следит, куда бы тот ни зашёл, пока не потеряет за укрытием.
func _can_see(h: Node3D) -> bool:
	var sight: float = SIGHT * lerpf(1.0, 0.5, atmo.level)
	var eye_p := global_position + Vector3(0, 2.6, 0)
	var hp := h.global_position + Vector3(0, 1.0, 0)
	var d := eye_p.distance_to(hp)
	if d > sight or terrain.location_at(hp.x, hp.z) != home_loc:
		return false
	var to := hp - eye_p
	if state not in [CHASE_S, ATTACK, STARE]:
		var face := yaw + look_yaw
		var ahead := Vector2(-sin(face), -cos(face))
		if absf(ahead.angle_to(Vector2(to.x, to.z))) > deg_to_rad(FOV * 0.5):
			return false
	var a := Vector2(eye_p.x, eye_p.z)
	var b := Vector2(hp.x, hp.z)
	for s: Vector3 in terrain.solids_near((a.x + b.x) * 0.5, (a.y + b.y) * 0.5, d * 0.5):
		var c := Vector2(s.x, s.y)
		if c.distance_to(Geometry2D.get_closest_point_to_segment(c, a, b)) < s.z * 0.85:
			return false
	var steps_n := int(d / 4.0)
	for i in range(1, steps_n):
		var p := eye_p.lerp(hp, float(i) / steps_n)
		if terrain.height_at(p.x, p.z) > p.y + 1.2:
			return false
	return true

var see_now := false
var see_next := 0.0            # когда посмотреть снова (не каждый кадр)
var lost_t := 0.0

## Игрок засиделся на одном месте: прибегает туда и обыскивает всё вокруг.
var hunt_at := Vector3.ZERO
var hunt_in := false           # уже прибежал и ищет
func start_hunt(at: Vector3) -> void:
	hunt_at = at
	hunt_in = false
	goal = at
	state = HUNT
	state_t = 0.0
	stuck_t = 0.0
	stuck_best = INF
	_say("shriek", 0.9)

var _acc := 0.0
var _turn := randi() % 8
## Далёких оленей считаем реже: их движения издалека не разглядеть.
## Сеть: на клиенте олень — кукла, думает хост (scripts/net_game.gd).
var puppet := false
var net_pos := Vector3.ZERO
var net_yaw := 0.0
var net_state := 0
var net_night := false
var net_ok := false
func puppet_set(p: Vector3, y: float, st: int, nt: bool) -> void:
	net_pos = p
	net_yaw = y
	net_state = st
	if not net_ok:
		net_ok = true
		position = p
		yaw = y
		_set_night(nt, true)
	net_night = nt

func _puppet_tick(delta: float) -> void:
	t += delta
	state_t += delta
	var old := position
	position = position.lerp(net_pos, 1.0 - exp(-10.0 * delta))
	yaw = lerp_angle(yaw, net_yaw, 1.0 - exp(-10.0 * delta))
	rotation.y = yaw
	if night != net_night:
		night = net_night
		if net_state != TRANSFORM:
			state_t = 0.0
	state = net_state
	var cam := get_viewport().get_camera_3d()
	h_dist = cam.global_position.distance_to(global_position) if cam != null else INF
	visible = h_dist < 700.0
	h_near = null
	_animate(delta, (position - old).length() / maxf(delta, 0.0001))

func _process(delta: float) -> void:
	if puppet:
		_puppet_tick(delta)
		return
	_acc += delta
	_turn += 1
	var every := 1 if h_dist < 70.0 or state in [CHASE_S, HUNT] and h_dist < 120.0 else (2 if h_dist < 140.0 else (4 if h_dist < 300.0 else 8))
	if _turn % every != 0:
		return
	var d := _acc
	_acc = 0.0
	_think(d)

func _think(delta: float) -> void:
	if terrain == null:
		return
	t += delta
	state_t += delta
	hit_cd = maxf(0.0, hit_cd - delta)
	scared_t = maxf(0.0, scared_t - delta)
	if grudge != null and not is_instance_valid(grudge):
		grudge = null
	var h := _nearest_hero()
	# обида: ночью цель одна — тот, кто ударил, где бы он ни был
	var hunting := false
	if night and grudge != null:
		if grudge.get("dead"):
			grudge = null       # отомстил
		elif terrain.location_at(grudge.global_position.x, grudge.global_position.z) == home_loc:
			hunting = true
			h = grudge
	var hd := INF if h == null else h.global_position.distance_to(global_position)
	# далеко от всех — почти ничего не считаем
	if hd > 700.0 and not hunting and state != HUNT and not (grudge != null and night != _is_night_hour()):
		visible = false
		if night != _is_night_hour():
			_set_night(not night, true)
		return
	visible = hd < 700.0
	h_dist = hd
	h_near = h

	# смена дня и ночи
	if state != TRANSFORM and night != _is_night_hour():
		state = TRANSFORM
		state_t = 0.0
		night = not night
		if not night:
			grudge = null       # ночь прошла — обида забыта
		transformed.emit(night)
		smoke.restart()
		smoke.emitting = true
		if night:
			voice.stream = SND_TRANSFORM
			voice.pitch_scale = 1.0
			voice.play()
			steps.stream = _sound("crack")
			steps.pitch_scale = 1.0
			steps.play()

	var speed := 0.0
	var face_to := goal
	match state:
		WANDER:
			speed = NIGHT_WALK if night else DAY_WALK
			if Vector2(goal.x - position.x, goal.z - position.z).length() < 1.2 or state_t > 40.0:
				state = GRAZE if not night else PROWL
				state_t = 0.0
		GRAZE:
			if state_t > rng.randf_range(5.0, 9.0) or state_t > 9.0:
				_new_wander_goal()
				state = WANDER
				state_t = 0.0
		PROWL:
			# ночью стоит, вслушивается, крутит головой — потом бредёт дальше
			if state_t > 4.0:
				_new_wander_goal()
				state = WANDER
				state_t = 0.0
		TRANSFORM:
			if state_t > 2.6:
				state = PROWL if night else GRAZE
				state_t = 0.0
				if scared_t > 0.0:
					_start_flee()
		CHASE_S:
			speed = lerpf(CHASE, HUNT_FAR, clampf((hd - 35.0) / 25.0, 0.0, 1.0)) if hunting else CHASE
			goal = h.global_position
			face_to = goal
			if hd < HIT_RANGE and hit_cd <= 0.0:
				state = ATTACK
				state_t = 0.0
				hit_done = false
		SEARCH:
			speed = NIGHT_WALK * 1.6
			goal = last_seen
			if state_t > FORGET:
				_new_wander_goal()
				state = WANDER
				state_t = 0.0
		HUNT:
			var left := Vector2(goal.x - position.x, goal.z - position.z).length()
			if not hunt_in:
				# бежит туда, где засиделся игрок
				goal = hunt_at
				speed = lerpf(CHASE, HUNT_FAR, clampf((left - 35.0) / 25.0, 0.0, 1.0))
				if left < 5.0 or state_t > 45.0:
					hunt_in = true
					state_t = 0.0
					goal = position
					_say("growl")
			else:
				# рыщет вокруг
				speed = NIGHT_WALK * 1.8
				if left < 1.5 or rng.randf() < delta * 0.25:
					var ha := rng.randf() * TAU
					goal = hunt_at + Vector3(cos(ha), 0, sin(ha)) * rng.randf_range(3.0, 14.0)
				if state_t > HUNT_TIME:
					home = position        # дальше бродит тут
					_new_wander_goal()
					state = WANDER
					state_t = 0.0
			face_to = goal
		ATTACK:
			face_to = h.global_position
			if state_t > WINDUP and not hit_done:
				hit_done = true
				if rng.randf() < 0.5:
					_say("shriek", 1.0)
				if hd < HIT_RANGE + 1.0 and not is_safe.call(h.global_position):
					var push := (h.global_position - global_position)
					push.y = 0
					push = push.normalized() * 9.0 + Vector3(0, 5.0, 0)
					if h.has_method("take_hit"):
						h.take_hit(HIT_DMG, push)
					hit_hero.emit(h, HIT_DMG)
					steps.stream = _sound("hit")
					steps.pitch_scale = 1.0
					steps.play()
			if state_t > WINDUP + 0.3:
				hit_cd = HIT_CD
				state = CHASE_S
				state_t = 0.0
		FLEE:
			# днём ударили — уносится прочь, петляя
			speed = FLEE_SPEED
			var off := Vector3.FORWARD
			if scared_t > 0.0 and scare_from.is_finite():
				off = position - scare_from
			elif h != null:
				off = position - h.global_position
				off.y = 0
			off = off.normalized() if off.length() > 0.1 else Vector3(sin(yaw), 0, cos(yaw))
			goal = position + off.rotated(Vector3.UP, flee_side + sin(state_t * 1.7) * 0.35) * 12.0
			face_to = goal
			if scared_t <= 0.0 and state_t > 4.0 and hd > 55.0 or state_t > 14.0 or scared_t > 0.0 and state_t > 9.0:
				home = position        # дальше живёт тут
				_new_wander_goal()
				state = WANDER
				state_t = 0.0
		STARE:
			# герой у огня: стоит у края света и смотрит
			face_to = h.global_position
			goal = h.global_position
			speed = NIGHT_WALK      # медленно подходит к краю света и останавливается
			if state_t > 5.0 and rng.randf() < delta * 0.3:
				_say("growl", 0.85)

	# днём помнит обидчика: близко не подпускает
	if not night and grudge != null and h == grudge and hd < SCARE_R and state in [WANDER, GRAZE, PROWL]:
		_start_flee()
	# ночью ищет героя глазами
	if night and state != TRANSFORM and h != null and scared_t <= 0.0:
		if t >= see_next:
			see_next = t + 0.15
			see_now = _can_see(h)
		var sees := hunting or see_now
		lost_t = 0.0 if sees else lost_t + delta
		var safe: bool = is_safe.call(h.global_position)
		see_t = see_t + delta if sees else 0.0
		if sees:
			last_seen = h.global_position
		if state in [WANDER, PROWL, SEARCH, HUNT] and see_t > 0.35:
			state = STARE if safe else CHASE_S
			state_t = 0.0
			_say("shriek")
		elif state == CHASE_S:
			if safe:
				state = STARE
				state_t = 0.0
				_say("growl")
			elif not sees and lost_t > LOST:
				state = SEARCH
				state_t = 0.0
			elif hit_cd > 0.0 and hd < HIT_RANGE:
				speed = 0.0
		elif state == STARE and not safe:
			state = CHASE_S if sees else SEARCH
			state_t = 0.0
		elif state == STARE and not sees and state_t > 3.0:
			state = SEARCH
			state_t = 0.0
		if state in [WANDER, PROWL] and rng.randf() < delta * 0.04:
			_say("growl", 0.9)
		if state == CHASE_S and rng.randf() < delta * 0.25:
			_say("growl", 1.1)

	# оказался внутри круга огня (огонь зажгли рядом) — пятится наружу
	var fire := Vector3.INF
	if night and fire_at.is_valid():
		fire = fire_at.call(position)
	var fleeing := false
	if fire.is_finite() and fire.distance_to(position) < FIRE_KEEP and state != TRANSFORM:
		var away := position - fire
		away.y = 0
		if away.length() < 0.1:
			away = Vector3(sin(yaw), 0, cos(yaw))
		goal = fire + away.normalized() * (FIRE_KEEP + 2.0)
		speed = CHASE * 0.6
		fleeing = true
		if state == ATTACK:
			state = STARE
			state_t = 0.0
		if state != STARE:
			face_to = goal

	# шаг по земле
	var to := goal - position
	to.y = 0
	var moved := 0.0
	side_t = maxf(0.0, side_t - delta)
	fire_side_t = maxf(0.0, fire_side_t - delta)
	if speed > 0.0 and to.length() > 0.3:
		var step := to.normalized() * minf(speed * delta, to.length())
		# стволы и камни: видит их заранее и огибает, насквозь не проходит
		var solids: Array = terrain.solids_near(position.x, position.z, 5.0 + step.length())
		if not solids.is_empty():
			var st1 := _steer(step, to.length(), solids)
			if st1 != step:
				step = st1
				face_to = position + step.normalized() * 3.0
		var np := _push_out(position + step, solids)
		var ok := _can_step(np, 0.55 if state in [CHASE_S, FLEE, HUNT] or fleeing else 0.75)
		if not ok and (state in [FLEE, HUNT] or hunting):
			# прямо нельзя — обходит сбоку
			for an in [0.5, -0.5, 1.0, -1.0, 1.6, -1.6, 2.2, -2.2]:
				var st2 := step.rotated(Vector3.UP, an * detour)
				if _can_step(position + st2, 0.35 if hunting or state == HUNT else 0.5):
					np = _push_out(position + st2, solids)
					step = st2
					face_to = position + st2.normalized() * 3.0
					detour = detour if an > 0.0 else -detour
					ok = true
					break
		# к горящему огню не подходит: в круг не заходит, а внутри — только отходит
		if ok and night and fire_at.is_valid():
			var nf: Vector3 = fire_at.call(np)
			if nf.is_finite() and nf.distance_to(np) < FIRE_KEEP and nf.distance_to(np) <= nf.distance_to(position):
				ok = false
				# герой ушёл за огонь — не стоит перед костром, а обходит круг по краю к герою
				if state in [CHASE_S, SEARCH, HUNT, STARE] and not fleeing:
					var rad := Vector3(position.x - nf.x, 0, position.z - nf.z)
					if rad.length() > 0.5:
						var tg := Vector3(-rad.z, 0, rad.x).normalized()
						if fire_side_t <= 0.0:       # сторону выбираем один раз и держим, иначе дёргается туда-сюда
							fire_side = -1.0 if tg.dot(to) < 0.0 else 1.0
							fire_side_t = 6.0
						tg *= fire_side
						var np2 := position + tg * step.length()
						np2.y = position.y
						var need := nf.distance_to(position) - nf.distance_to(np2)     # ближе к огню не подходит
						if need > 0.0:
							np2 += rad.normalized() * (need + 0.02)
						if _can_step(np2, 0.55):
							np = np2
							ok = true
							face_to = position + tg * 3.0
		if ok:
			moved = Vector2(np.x - position.x, np.z - position.z).length()
			position = np
		elif state == WANDER:
			_new_wander_goal()
	var fd := face_to - position
	fd.y = 0
	if fd.length() > 0.2 and (moved > 0.0 or state in [ATTACK, STARE, CHASE_S]):
		var want := atan2(-fd.x, -fd.z)
		yaw = lerp_angle(yaw, want, minf(1.0, delta * (9.0 if night else 3.0)))
	rotation.y = yaw
	position.y = lerpf(position.y, terrain.height_at(position.x, position.z), minf(1.0, delta * 14.0))

	if hunting and state == CHASE_S or state == HUNT and not hunt_in and h != null:
		_hunt_stuck(delta, hd, h)
	var mv_speed := moved / maxf(delta, 0.0001)
	_animate(delta, mv_speed)

var detour := 1.0
var fire_side := 1.0           # в какую сторону обходит круг огня
var fire_side_t := 0.0
var stuck_best := INF
var stuck_t := 0.0

var tree_side := 1.0           # с какой стороны огибает дерево
var side_t := 0.0              # сколько ещё держится этой стороны

## Сколько места занимает: днём стоит вдоль, на четырёх ногах, ночью — столбиком.
func _girth() -> float:
	return lerpf(0.9, 0.7, up_k)

## Куда шагнуть, чтобы не упереться в ствол: ближайшее к цели свободное направление.
func _steer(step: Vector3, far: float, solids: Array) -> Vector3:
	var look := clampf(far - 1.6, step.length(), 4.5)
	var gr := _girth()
	if _clear(step, look, gr, solids):
		return step
	for l: float in [look, minf(look, 1.5)]:
		for k in range(1, 10):
			for sd: float in [tree_side, -tree_side]:
				var s := step.rotated(Vector3.UP, 0.25 * k * sd)
				if not _clear(s, l, gr, solids) or not _can_step(position + s, 0.5):
					continue
				# выбрал сторону — какое-то время не передумывает, чтобы не топтаться
				if sd != tree_side:
					if side_t > 0.0 and k < 7:
						continue
					tree_side = sd
				side_t = 1.5
				return s
	return step

func _clear(dir: Vector3, l: float, gr: float, solids: Array) -> bool:
	var a := Vector2(position.x, position.z)
	var d := Vector2(dir.x, dir.z).normalized()
	for s: Vector3 in solids:
		var c := Vector2(s.x, s.y) - a
		var along := c.dot(d)
		if along <= 0.0:
			continue       # уже позади
		if (c - d * minf(along, l)).length() < s.z + gr - 0.05:
			return false
	return true

## Не даёт оказаться внутри ствола: выталкивает к краю.
func _push_out(p: Vector3, solids: Array) -> Vector3:
	var gr := _girth()
	for i in 4:
		var hit := false
		for s: Vector3 in solids:
			var v := Vector2(p.x - s.x, p.z - s.y)
			var need := s.z + gr
			if v.length() >= need - 0.001:
				continue
			hit = true
			v = v.normalized() if v.length() > 0.01 else Vector2(1, 0)
			p.x = s.x + v.x * need
			p.z = s.y + v.y * need
		if not hit:
			break
	return p

func _can_step(np: Vector3, flat: float) -> bool:
	if terrain.location_at(np.x, np.z) != home_loc or terrain.in_wall(np.x, np.z, 4.0):
		return false     # ледяная стена: оленям дальше хода нет
	return terrain.normal_at(np.x, np.z).y > flat

## Обиженный упёрся в обрыв вдали от героя — находит другую дорогу (появляется ближе, вне глаз).
func _hunt_stuck(delta: float, hd: float, h: Node3D) -> void:
	stuck_t += delta
	if hd < stuck_best - 3.0:
		stuck_best = hd
		stuck_t = 0.0
	if stuck_t < 4.0:
		return
	stuck_t = 0.0
	stuck_best = INF
	detour = -detour
	if hd < 45.0:
		return
	for i in 24:
		var a := rng.randf() * TAU
		var p := h.global_position + Vector3(cos(a), 0, sin(a)) * minf(hd - 8.0, rng.randf_range(45.0, 60.0))
		if _can_step(p, 0.6) and terrain.solids_near(p.x, p.z, _girth()).is_empty() and not is_safe.call(p):
			position = Vector3(p.x, terrain.height_at(p.x, p.z), p.z)
			return

## Превращение: олень дрожит, хрустит, встаёт на задние ноги, растут рога, глаза краснеют.
func _do_transform() -> void:
	var k := clampf(state_t / 2.6, 0.0, 1.0)
	if night:
		up_k = smoothstep(0.15, 0.75, k)
		horn_k = smoothstep(0.35, 0.95, k)
		day_model.position.x += sin(t * 55.0) * 0.03 * (1.0 - k)   # трясётся
		if k > 0.7 and not voice.playing:
			_say("shriek", 0.75)
	else:
		up_k = 1.0 - smoothstep(0.1, 0.8, k)
		horn_k = 1.0 - smoothstep(0.0, 0.6, k)

func _animate(delta: float, spd: float) -> void:
	if state != TRANSFORM:
		var want := 1.0 if night else 0.0
		up_k = move_toward(up_k, want, delta)
		horn_k = move_toward(horn_k, want, delta)
	_pose(delta, spd)
	if state == TRANSFORM:
		_do_transform()
	# топот, когда ходит на двух ногах
	if night and spd > 0.5:
		step_ph += spd * delta
		if step_ph > 1.1:
			step_ph = 0.0
			hooves.stream = SND_HOOF[rng.randi() % SND_HOOF.size()]
			hooves.pitch_scale = rng.randf_range(0.85, 1.05)
			hooves.play()
