extends Node3D
## Олень-оборотень.
## Днём — милый олень (модель Quaternius): бродит, щиплет травку, никого не трогает.
## С 21:00 до 5:00 (если герой не успел лечь спать — сон переносит сразу в утро)
## тот же олень встаёт на задние ноги и ходит как человек: передние ноги висят,
## как руки, вырастают большие рога, глаза горят красным.
## Если видит героя — гонится и бьёт. К горящему огню не подходит.
## Мультиплеер: решения (кого видит, куда идёт, удар) должен считать хост.

signal hit_hero(hero: Node3D, dmg: float)
signal transformed(night: bool)

const DAY_MODEL := "res://assets/animals/Deer.glb"
const NIGHT_FROM := 21.0
const NIGHT_TO := 5.0

# модель Quaternius высотой 4.27 единицы (до кончиков ушей)
const DAY_SCALE := 0.36       # днём ~1.5 м
const NIGHT_SCALE := 0.46     # ночью крупнее; стоя — под 3 м
const UPRIGHT := PI / 2       # встаёт ровно, как человек
const HIP := Vector3(0, 2.44, -0.89)   # тазобедренный сустав модели — вокруг него встаёт

const DAY_WALK := 1.1
const NIGHT_WALK := 1.7
const CHASE := 6.1            # герой: шаг 4.2, бег 6.8 — убежать можно только бегом
const SIGHT := 70.0           # ночью видит так далеко (в метель меньше)
const FORGET := 7.0           # сколько секунд ищет, потеряв из виду
const HIT_RANGE := 2.5        # с какого расстояния начинает бить
const HIT_DMG := 34.0         # серьёзный удар (у героя будет 100 ХП)
const HIT_CD := 0.9
const WINDUP := 0.16           # замах короткий — бьёт почти сразу
const FIRE_KEEP := 9.0        # ближе к горящему огню не подходит

enum { WANDER, GRAZE, TRANSFORM, PROWL, CHASE_S, SEARCH, ATTACK, STARE }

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
var day_anim: AnimationPlayer
var day_anim_now := ""
var anim_speed := 1.0
var skel: Skeleton3D
var sk_xf := Transform3D()     # скелет → модель
var head_rel := Basis()
var b_head := -1
var b_neck := -1
var b_hip := []                # задние ноги (крутим обратно вниз)
var b_arm := []                # передние ноги (висят как руки)
var b_knee := []               # колени задних ног
var touched := []              # все кости, которые доворачиваем
var ik_follow := []            # [IK-кость копыта, кость голени, смещение копыта от голени]
var b_ik := []
var walk_ph := 0.0
var up_k := 0.0                # 0 — на четырёх ногах, 1 — стоит
var horn_k := 0.0              # рога и красные глаза: 0..1
var head_fx: Node3D
var antlers: Node3D
var eyes: Array[MeshInstance3D] = []
var eye_mat: StandardMaterial3D
var eye_light: OmniLight3D
var smoke: GPUParticles3D
var voice: AudioStreamPlayer3D
var steps: AudioStreamPlayer3D
var hooves: AudioStreamPlayer3D
var step_ph := 0.0
var tilt := Basis()            # наклон по склону (днём, на четырёх ногах)
var foot_lift := 0.0           # насколько приподнять, чтобы копыта не уходили в землю
const HOOF_H := 0.315          # низ копыта ниже IK-кости (единицы модели)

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
	position = Vector3(pos.x, terrain.height_at(pos.x, pos.z), pos.z)
	yaw = rng.randf() * TAU
	# звуки готовим заранее: если делать их в момент рыка — игра дёргается
	for nm in ["hit", "crack"]:
		_sound(nm)
	_build_deer()
	_build_fx()
	_set_night(_is_night_hour(), true)
	_new_wander_goal()

# ---------------- внешний вид ----------------

func _chain(a: Node, top: Node) -> Transform3D:
	var tf := Transform3D.IDENTITY
	var c := a
	while c != top:
		tf = (c as Node3D).transform * tf
		c = c.get_parent()
	return tf

func _build_deer() -> void:
	var ps: PackedScene = load(DAY_MODEL)
	day_model = ps.instantiate()
	add_child(day_model)
	day_anim = day_model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	for a in ["Walk", "Gallop", "Eating", "Idle", "Idle_2", "Idle_HitReact_Left"]:
		if day_anim.has_animation(a):
			day_anim.get_animation(a).loop_mode = Animation.LOOP_LINEAR
	# анимацию крутим сами, чтобы после неё доворачивать кости (встать на задние ноги)
	day_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_day_play("Idle")
	skel = day_model.find_child("Skeleton3D", true, false) as Skeleton3D
	sk_xf = _chain(skel, day_model)
	b_head = skel.find_bone("Head")
	b_neck = skel.find_bone("Neck1")
	b_hip = [skel.find_bone("BackShoulder.L"), skel.find_bone("BackShoulder.R")]
	b_arm = [skel.find_bone("FrontShoulder.L"), skel.find_bone("FrontShoulder.R")]
	b_knee = [skel.find_bone("BackLowerLeg.L"), skel.find_bone("BackLowerLeg.R")]
	# копыта у модели висят на отдельных IK-костях (не дети ног) — их надо водить за ногами,
	# иначе при вставании копыто остаётся на месте и нога тянется палкой
	for pair in [["IKBackLeg.L", "BackLowerLeg.L"], ["IKBackLeg.R", "BackLowerLeg.R"], ["IKFrontLeg.L", "FrontLowerLeg.L"], ["IKFrontLeg.R", "FrontLowerLeg.R"]]:
		var ik := skel.find_bone(pair[0])
		var leg := skel.find_bone(pair[1])
		ik_follow.append([ik, leg, skel.get_bone_global_rest(leg).affine_inverse() * skel.get_bone_global_rest(ik)])
		b_ik.append(ik)
	touched = b_hip + b_arm + b_knee + [b_neck] + b_ik
	head_rel = (sk_xf * skel.get_bone_global_rest(b_head)).basis.orthonormalized().inverse()
	_build_horns()

func _day_play(a: String, speed := 1.0) -> void:
	anim_speed = speed
	if day_anim_now != a:
		day_anim_now = a
		day_anim.play(a, 0.3)

func _m(c: Color, rough := 0.9) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m

func _piece(parent: Node3D, mesh: Mesh, mat: Material, pos := Vector3.ZERO, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	parent.add_child(mi)
	return mi

func _pivot(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n

## Ветвистый рог: ствол и отростки, ветки тоньше и короче.
func _antler(parent: Node3D, mat: Material, depth: int, length: float, r: float) -> void:
	var cyl := CylinderMesh.new()
	cyl.top_radius = r * 0.6
	cyl.bottom_radius = r
	cyl.height = length
	cyl.radial_segments = 7
	_piece(parent, cyl, mat, Vector3(0, length * 0.5, 0))
	if depth <= 0:
		var tip := CylinderMesh.new()
		tip.top_radius = 0.0
		tip.bottom_radius = r * 0.6
		tip.height = length * 0.4
		tip.radial_segments = 7
		_piece(parent, tip, mat, Vector3(0, length + length * 0.2, 0))
		return
	var top := _pivot(parent, Vector3(0, length, 0))
	top.rotation = Vector3(rng.randf_range(-0.35, -0.1), 0, rng.randf_range(-0.3, -0.1))
	_antler(top, mat, depth - 1, length * 0.8, r * 0.72)
	var side := _pivot(parent, Vector3(0, length * rng.randf_range(0.45, 0.7), 0))
	side.rotation = Vector3(rng.randf_range(0.3, 0.7), 0, rng.randf_range(0.5, 0.8))
	_antler(side, mat, depth - 1, length * 0.6, r * 0.65)

## Рога и красные глаза — едут вместе с головой (head_fx двигаем по кости каждый кадр).
func _build_horns() -> void:
	head_fx = Node3D.new()
	day_model.add_child(head_fx)
	antlers = Node3D.new()
	head_fx.add_child(antlers)
	var horn := _m(Color(0.3, 0.22, 0.15), 0.8)
	for side in [-1.0, 1.0]:
		var base := _pivot(antlers, Vector3(0.16 * side, 0.22, -0.02))
		base.rotation = Vector3(-0.45, 0, -0.5 * side)
		_antler(base, horn, 3, 0.95, 0.085)
	antlers.scale = Vector3.ZERO
	eye_mat = StandardMaterial3D.new()
	eye_mat.albedo_color = Color(1.0, 0.05, 0.02)
	eye_mat.emission_enabled = true
	eye_mat.emission = Color(1.0, 0.06, 0.02)
	eye_mat.emission_energy_multiplier = 8.0
	eye_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for side in [-1.0, 1.0]:
		var e := _piece(head_fx, SphereMesh.new(), eye_mat, EYE_POS * Vector3(side, 1, 1), Vector3.ZERO, Vector3.ONE * 0.13)
		e.visible = false
		eyes.append(e)
	eye_light = OmniLight3D.new()
	eye_light.light_color = Color(1.0, 0.1, 0.05)
	eye_light.light_energy = 0.0
	eye_light.omni_range = 1.2
	eye_light.position = EYE_POS * Vector3(0, 1, 1) + Vector3(0, 0, 0.3)
	head_fx.add_child(eye_light)

const EYE_POS := Vector3(0.21, 0.05, 0.42)   # где глаз относительно кости головы (единицы модели)

## Ставит модель: на четырёх ногах или стоя (up_k), доворачивает кости, двигает рога за головой.
func _pose(delta: float, spd: float) -> void:
	# кости, которые доворачиваем, сначала возвращаем в исходное положение —
	# иначе поворот «залипает» (так утром оставалась длинная передняя нога)
	for b in touched:
		skel.reset_bone_pose(b)
	day_anim.advance(delta * anim_speed)
	# ночью ноги двигаем сами — шаг как у человека
	var amt := clampf(spd / 2.0, 0.0, 1.0) * up_k
	var run := clampf((spd - 3.0) / 3.0, 0.0, 1.0)
	walk_ph += delta * (spd * 2.2 if spd > 0.2 else 0.0)
	var sw := sin(walk_ph)
	var a := UPRIGHT * up_k - run * 0.25 * up_k     # стоит ровно; на бегу чуть наклоняется вперёд
	var s := lerpf(DAY_SCALE, NIGHT_SCALE, up_k)
	# модель смотрит на +Z — разворачиваем; встаёт вокруг таза
	var rx := Basis(Vector3.RIGHT, -a)
	var ry := Basis(Vector3.UP, PI)
	var hip := HIP * s
	var bob := absf(cos(walk_ph)) * 0.06 * amt
	day_model.transform = Transform3D(ry * rx * Basis.from_scale(Vector3.ONE * s), ry * (hip - rx * hip) + Vector3(0, bob, 0))
	if up_k > 0.001:
		# в пространстве скелета поворот вокруг X тот же, что у модели
		var stride := 0.55 + run * 0.35
		for i in 2:
			var ph := sw if i == 0 else -sw
			_rot_bone(b_hip[i], Basis(Vector3.RIGHT, a + ph * stride * amt))
			# колено сгибается, когда нога идёт вперёд (поднимается)
			_rot_bone(b_knee[i], Basis(Vector3.RIGHT, -maxf(0.0, ph) * (0.7 + run * 0.4) * amt))
		# голова смотрит вперёд; иногда жутко дёргается вбок
		_rot_bone(b_neck, Basis(Vector3.RIGHT, a) * Basis(Vector3.FORWARD, twitch * up_k))
		# передние ноги висят вдоль тела как руки, чуть качаются в такт шагу
		for i in 2:
			var ph := -sw if i == 0 else sw
			var arm := a + ph * 0.18 * amt
			if state == ATTACK and i == 1:
				# один быстрый удар сверху вниз
				var k := state_t / WINDUP
				arm += -2.0 * ease(clampf(k, 0.0, 1.0), 0.6) if k < 1.0 else lerpf(-2.0, 0.6, clampf((k - 1.0) * 5.0, 0.0, 1.0))
			_rot_bone(b_arm[i], Basis(Vector3.RIGHT, arm))
	if up_k > 0.001:
		# копыта — на концы ног
		for f in ik_follow:
			var g: Transform3D = skel.get_bone_global_pose(f[1]) * f[2]
			skel.set_bone_pose(f[0], g)
	_fit_ground(delta, s)
	var hp := sk_xf * skel.get_bone_global_pose(b_head)
	head_fx.transform = Transform3D(hp.basis.orthonormalized() * head_rel, hp.origin)
	antlers.scale = Vector3.ONE * ease(horn_k, 0.6)
	for e in eyes:
		e.visible = horn_k > 0.3
	eye_light.light_energy = horn_k * (1.0 + sin(t * 9.0) * 0.2)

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
	var xf := global_transform * day_model.transform * sk_xf
	for i in b_ik.size():
		if up_k > 0.5 and i >= 2:
			continue          # ночью стоит на задних, передние в воздухе
		var hp := xf * skel.get_bone_global_pose(b_ik[i]).origin
		var bottom := hp.y - HOOF_H * s
		deep = maxf(deep, terrain.height_at(hp.x, hp.z) - bottom)
	var want_lift := maxf(0.0, deep)
	# вверх — сразу, вниз — плавно
	foot_lift = want_lift if want_lift > foot_lift else lerpf(foot_lift, want_lift, minf(1.0, delta * 6.0))
	day_model.position.y += foot_lift

## Повернуть кость на r (в пространстве скелета) вокруг её начала: меняем только поворот, без растяжения.
func _rot_bone(b: int, r_model: Basis) -> void:
	# поворот задан в осях модели — переводим в оси скелета
	var ab := sk_xf.basis.orthonormalized()
	var r := ab.inverse() * r_model * ab
	var pb := Basis()
	var par := skel.get_bone_parent(b)
	if par >= 0:
		pb = skel.get_bone_global_pose(par).basis.orthonormalized()
	var local := Basis(skel.get_bone_pose_rotation(b))
	var nl := (pb.inverse() * r * pb * local).orthonormalized()
	skel.set_bone_pose_rotation(b, nl.get_rotation_quaternion())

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
		if terrain.normal_at(g.x, g.z).y > 0.8:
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

## Видит ли героя: близко и между ними нет горы.
func _can_see(h: Node3D) -> bool:
	var sight: float = SIGHT * lerpf(1.0, 0.5, atmo.level)
	var eye_p := global_position + Vector3(0, 2.6, 0)
	var hp := h.global_position + Vector3(0, 1.0, 0)
	var d := eye_p.distance_to(hp)
	if d > sight or terrain.location_at(hp.x, hp.z) != home_loc:
		return false
	if d < 12.0:
		return true   # совсем рядом — чует
	var steps_n := int(d / 4.0)
	for i in range(1, steps_n):
		var p := eye_p.lerp(hp, float(i) / steps_n)
		if terrain.height_at(p.x, p.z) > p.y + 1.2:
			return false
	return true

func _process(delta: float) -> void:
	if terrain == null:
		return
	t += delta
	state_t += delta
	hit_cd = maxf(0.0, hit_cd - delta)
	var h := _nearest_hero()
	var hd := INF if h == null else h.global_position.distance_to(global_position)
	# далеко от всех — почти ничего не считаем
	if hd > 700.0:
		visible = false
		if night != _is_night_hour():
			_set_night(not night, true)
		return
	visible = true

	# смена дня и ночи
	if state != TRANSFORM and night != _is_night_hour():
		state = TRANSFORM
		state_t = 0.0
		night = not night
		transformed.emit(night)
		smoke.restart()
		smoke.emitting = true
		if night:
			_day_play("Idle_HitReact_Left", 1.6)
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
		CHASE_S:
			speed = CHASE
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
		STARE:
			# герой у огня: стоит у края света и смотрит
			face_to = h.global_position
			goal = h.global_position
			speed = NIGHT_WALK      # медленно подходит к краю света и останавливается
			if state_t > 5.0 and rng.randf() < delta * 0.3:
				_say("growl", 0.85)

	# ночью ищет героя глазами
	if night and state != TRANSFORM and h != null:
		var sees := _can_see(h)
		var safe: bool = is_safe.call(h.global_position)
		see_t = see_t + delta if sees else 0.0
		if sees:
			last_seen = h.global_position
		if state in [WANDER, PROWL, SEARCH] and see_t > 0.35:
			state = STARE if safe else CHASE_S
			state_t = 0.0
			_say("shriek")
		elif state == CHASE_S:
			if safe:
				state = STARE
				state_t = 0.0
				_say("growl")
			elif not sees:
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
	if speed > 0.0 and to.length() > 0.3:
		var step := to.normalized() * minf(speed * delta, to.length())
		var np := position + step
		var ok: bool = terrain.normal_at(np.x, np.z).y > (0.55 if state == CHASE_S or fleeing else 0.75)
		if terrain.in_wall(np.x, np.z, 4.0) or terrain.in_tunnel(np.x, np.z, 2.0) and terrain.location_at(np.x, np.z) != home_loc:
			ok = false     # ледяная стена: оленям дальше хода нет
		# к горящему огню не подходит: в круг не заходит, а внутри — только отходит
		if ok and night and fire_at.is_valid():
			var nf: Vector3 = fire_at.call(np)
			if nf.is_finite() and nf.distance_to(np) < FIRE_KEEP and nf.distance_to(np) <= nf.distance_to(position):
				ok = false
		if ok:
			position = np
			moved = step.length()
		elif state == WANDER:
			_new_wander_goal()
	var fd := face_to - position
	fd.y = 0
	if fd.length() > 0.2 and (moved > 0.0 or state in [ATTACK, STARE, CHASE_S]):
		var want := atan2(-fd.x, -fd.z)
		yaw = lerp_angle(yaw, want, minf(1.0, delta * (9.0 if night else 3.0)))
	rotation.y = yaw
	position.y = lerpf(position.y, terrain.height_at(position.x, position.z), minf(1.0, delta * 14.0))

	var mv_speed := moved / maxf(delta, 0.0001)
	_animate(delta, mv_speed)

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
	if state == TRANSFORM:
		pass
	elif night:
		_day_play("Idle", 0.5)
	elif spd > 3.0:
		_day_play("Gallop", spd / 6.0)
	elif spd > 0.2:
		_day_play("Walk", spd / (1.6 if night else 1.2))
	elif state == GRAZE:
		_day_play("Eating")
	elif state == ATTACK:
		_day_play("Idle", 1.0)
	else:
		_day_play("Idle")
	# голова ночью иногда резко дёргается вбок
	twitch_t -= delta
	if twitch_t <= 0.0:
		twitch_t = rng.randf_range(0.6, 3.0)
		twitch = rng.randf_range(-0.7, 0.7) if (rng.randf() < 0.5 and state != CHASE_S) else 0.0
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
