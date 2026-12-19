extends Node3D
const NO_FRIENDS := 0xFFFFFFFF ^ 256   # лучи без тел друзей по сети (hero.gd FRIEND_LAYER)
## Йети — охотник. Один на всё Царство льда, появляется в случайном месте (main.gd _yeti_home → chunks.FIXED "yeti").
## Решения пользователя 06.12.2026 (см. «ИГРА — всё по проекту.md», раздел «Йети»):
##  - слышит шум (бег героя, треск и пролом льда) и идёт туда; игрок затих — дойдёт до места, поищет и бросит след;
##  - увидел — бежит на четырёх, как горилла; на голом льду его заносит;
##  - бьёт: двумя руками сверху 50, наотмашь одной рукой 25 (отшвыривает), хватает и бросает 35; после удара не уходит;
##  - издалека слышен только огромный рёв; рядом — тишина (Ambience.hush), шагов нет;
##  - тонкий лёд озёр под ним проламывается; огня не боится; птица-крикун оглушает на 10 с (закрывает уши, злится).
## Ходьба: ноги (и руки в беге) ставятся на землю лучом и сгибаются по расчёту (IK) — сквозь землю не проходят.
## Модель: assets/yeti.res (tools/make_yeti.py → bake_yeti.gd), мех и раскачка — yeti_shell.gdshader (sway/wind).

## SIZE — во сколько раз модель (2,34 м) увеличена: 1.88 → 4,4 м, в 4 раза выше героя (решение пользователя 06.12.2026).
## Все расстояния в осях модели (поза, руки, ноги) — для модели 1:1, в мире умножаются на SIZE.
const SIZE := 1.88
const SPEED := 0.9             # шаг, м/с (при SIZE 1)
const T := 1.4                 # полный цикл шагов (левой + правой), с (при SIZE 1)
const SWING := 0.42            # доля цикла, когда нога в воздухе
const LIFT := 0.17             # как высоко поднимает ступню, м
const ANKLE := 0.14            # высота лодыжки над подошвой, м
const WRIST := 0.17            # запястье над землёй, когда опирается на кулак
const HIP_STAND := 0.84        # таз над лодыжками, когда стоит (ноги чуть согнуты)
const HIP_RUN := 0.64          # на четырёх таз ниже
const RUN_V := 7.4             # бег на четырёх, м/с (герой: шаг 4.2, бег 6.8 — догоняет, но не сразу)
const RUN_T := 0.62            # цикл галопа, с
const RUN_SWING := 0.6        # доля цикла, когда лапа в воздухе
const RUN_ACC := 9.0           # разгон и торможение на снегу, м/с²
const ICE_GRIP := 0.3          # на голом льду разгон и торможение во столько раз слабее — заносит
const TRACK_K := 1.5           # на шум идёт быстрее обычного шага
const HOME_R := 90.0           # бродит в этом радиусе
const TURN := 1.6              # поворот, рад/с
const TURN_RUN := 2.3
const ACTIVE_R := 220.0        # дальше от всех героев — замирает (не считаем)
const SEE_R := 130.0           # дальше — не рисуем
const NEAR_SHELLS := 10        # слоёв ворса вблизи (всего их в модели 16; все 16 — минус ~30 кадров/с вблизи)
const SIGHT := 34.0            # замечает героя перед собой (было 28; 20.12.2026 — быстрее находит)
const SIGHT_CHASE := 60.0      # в погоне не упускает из виду
const FOV := 0.26              # cos половины угла зрения (~150°)
const HEAR_RUN := 85.0         # слышит бегущего героя (было 75)
const HEAR_WALK := 14.0        # и идущего совсем рядом (было 11)
const LOSE_S := 2.5            # в погоне не видит столько — идёт туда, где видел последний раз
const SEARCH_S := 8.0          # ищет на месте шума, потом бросает след
const ROAR_FAR := 60.0         # ревёт, только когда герой дальше (рядом он тихий)
const ROAR_EVERY := Vector2(50.0, 100.0)   # рёв издалека — раз в 50–100 с (было 70–140)
const ROAR_HEAR := 4500.0      # рёв слышно на всё Царство (логово в 1.7–3.7 км от входа; было 700 м — не слышно)
const DEAF_S := 10.0           # птица-крикун оглушает
const ATK_R := 1.85            # (× SIZE) с какого расстояния нападает
const DMG := {"slam": 50.0, "swipe": 25.0, "grab": 35.0}
const CAUSE := "Тебя поймал йети…"
## Проверка: YETILOG=1 — раз в секунду печатает, что делает и насколько ноги ушли в землю / висят над ней.
static var log_on := OS.get_environment("YETILOG") == "1"

enum { WANDER, TRACK, SEARCH, CHASE, ATTACK, STUN, ROAR, HUNT }
const NAMES := ["бродит", "идёт на шум", "ищет", "гонится", "бьёт", "оглушён", "ревёт", "охотится"]

## Охота (решение пользователя 08.12.2026): герой в Царстве льда — йети сам идёт к нему; цель — точка рядом с героем (сдвиг до HUNT_JITTER), новая раз в HUNT_EVERY с.
const HUNT_JITTER := 25.0      # было 40 (20.12.2026: находит игроков быстрее)
const HUNT_EVERY := 10.0       # было 15
const HUNT_K := 1.9            # на охоте идёт быстрее обычного шага (было как на шум, TRACK_K 1.5)

## Позы ударов: [время, таз, поясница, грудь, поворот груди, голова, челюсть, кисть L, кисть R, вес рук].
## Наклоны — добавка к обычной позе (плюс — вперёд); кисти — точки в осях модели (x+ — левая сторона, z+ — вперёд).
const L0 := Vector3(0.75, 0.85, 0.3)
const R0 := Vector3(-0.75, 0.85, 0.3)
const KEYS := {
	# наотмашь правой: замах за плечо, удар поперёк — отшвыривает влево
	"swipe": [[0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, L0, R0, 0.0],
		[0.42, -0.05, -0.05, -0.18, -0.5, -0.1, 0.3, Vector3(0.7, 1.15, 0.5), Vector3(-1.0, 1.85, -0.4), 1.0],
		[0.49, 0.0, 0.02, 0.05, -0.1, 0.0, 0.4, Vector3(0.72, 1.1, 0.45), Vector3(-0.62, 1.5, 0.95), 1.0],
		[0.56, 0.12, 0.08, 0.22, 0.5, 0.05, 0.42, Vector3(0.75, 1.0, 0.25), Vector3(0.45, 1.15, 1.1), 1.0],
		[0.78, 0.08, 0.05, 0.18, 0.4, 0.0, 0.3, Vector3(0.75, 0.95, 0.25), Vector3(0.7, 0.95, 0.75), 1.0],
		[1.2, 0.0, 0.0, 0.0, 0.0, 0.0, 0.05, L0, R0, 0.0]],
	# двумя руками сверху: встаёт, руки над головой, обрушивает в землю перед собой
	"slam": [[0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, L0, R0, 0.0],
		[0.85, -0.12, -0.1, -0.25, 0.0, -0.3, 0.6, Vector3(0.38, 2.85, -0.05), Vector3(-0.38, 2.85, -0.05), 1.0],
		[0.95, -0.12, -0.1, -0.25, 0.0, -0.3, 0.65, Vector3(0.38, 2.9, -0.1), Vector3(-0.38, 2.9, -0.1), 1.0],
		[1.08, 0.45, 0.3, 0.35, 0.0, 0.2, 0.3, Vector3(0.3, 0.4, 1.3), Vector3(-0.3, 0.4, 1.3), 1.0],
		[1.6, 0.4, 0.25, 0.3, 0.0, 0.15, 0.2, Vector3(0.3, 0.42, 1.3), Vector3(-0.3, 0.42, 1.3), 1.0],
		[2.1, 0.0, 0.0, 0.0, 0.0, 0.0, 0.05, L0, R0, 0.0]],
	# схватить: выпад руками вперёд; поймал — поднимает к морде, заносит за плечо и бросает
	"grab": [[0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, L0, R0, 0.0],
		[0.4, 0.3, 0.15, 0.3, 0.2, -0.15, 0.5, Vector3(0.75, 1.1, 0.5), Vector3(-0.25, 1.0, 1.5), 1.0],
		[0.9, 0.0, 0.0, 0.05, 0.1, -0.25, 0.35, Vector3(0.75, 1.05, 0.4), Vector3(-0.15, 1.95, 1.0), 1.0],
		[1.4, 0.0, 0.0, 0.0, 0.05, -0.3, 0.6, Vector3(0.75, 1.05, 0.4), Vector3(-0.12, 2.05, 0.95), 1.0],
		[1.8, -0.05, -0.05, -0.15, -0.65, -0.1, 0.3, Vector3(0.8, 1.3, 0.6), Vector3(-0.85, 2.6, -0.4), 1.0],
		[2.0, 0.2, 0.1, 0.35, 0.5, 0.05, 0.45, Vector3(0.75, 1.0, 0.4), Vector3(0.15, 1.9, 1.5), 1.0],
		[2.6, 0.0, 0.0, 0.0, 0.0, 0.0, 0.05, L0, R0, 0.0]],
	# не поймал: из выпада обратно
	"grab_miss": [[0.0, 0.3, 0.15, 0.3, 0.2, -0.15, 0.5, Vector3(0.75, 1.1, 0.5), Vector3(-0.25, 1.0, 1.5), 1.0],
		[0.7, 0.0, 0.0, 0.0, 0.0, 0.0, 0.05, L0, R0, 0.0]],
	# далёкий рёв: бьёт себя в грудь, потом ревёт, раскинув руки
	"roar": [[0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, L0, R0, 0.0],
		[0.35, 0.0, 0.0, -0.05, 0.0, -0.1, 0.1, Vector3(0.28, 1.6, 0.55), Vector3(-0.28, 1.6, 0.55), 1.0],
		[0.45, 0.0, 0.0, -0.05, 0.0, -0.1, 0.15, Vector3(0.2, 1.6, 0.42), Vector3(-0.3, 1.8, 0.65), 1.0],
		[0.6, 0.0, 0.0, -0.05, 0.0, -0.1, 0.15, Vector3(0.3, 1.8, 0.65), Vector3(-0.2, 1.6, 0.42), 1.0],
		[0.75, 0.0, 0.0, -0.05, 0.0, -0.1, 0.15, Vector3(0.2, 1.6, 0.42), Vector3(-0.3, 1.8, 0.65), 1.0],
		[0.9, 0.0, 0.0, -0.05, 0.0, -0.1, 0.15, Vector3(0.3, 1.8, 0.65), Vector3(-0.2, 1.6, 0.42), 1.0],
		[1.05, 0.0, 0.0, -0.05, 0.0, -0.1, 0.15, Vector3(0.2, 1.6, 0.42), Vector3(-0.3, 1.8, 0.65), 1.0],
		[1.5, -0.1, -0.1, -0.3, 0.0, -0.45, 0.9, Vector3(1.35, 2.3, 0.45), Vector3(-1.35, 2.3, 0.45), 1.0],
		[2.9, -0.1, -0.1, -0.3, 0.0, -0.45, 0.9, Vector3(1.35, 2.3, 0.45), Vector3(-1.35, 2.3, 0.45), 1.0],
		[3.4, 0.0, 0.0, 0.0, 0.0, 0.0, 0.05, L0, R0, 0.0]],
}
const FINGERS := ["Thumb", "Index", "Middle", "Ring", "Pinky"]
## Звуки — рыки тролля: Darsycho, OpenGameArt «Big scary troll sounds», CC0 — УКАЗАТЬ В ТИТРАХ.
## Разметка пользователя (07.12.2026, assets/sounds/troll_src/по_одному/): рыки 01–11 — рёв издалека (far_, эхо)
## и при атаке (near_); 13–15 — ворчание и сопение, когда ходит; бег — 15-й по кругу ускоренный (run_loop) + 12-й.
## Оглушён — самые злые: 02, 07, 11. Собирает tools/make_yeti_sounds.sh (из assets/sounds).
static var S_FAR: Array = []
static var S_NEAR: Array = []
static var S_WALK: Array = []
static var S_RUN12: AudioStream
static var S_RUN_LOOP: AudioStream
const ANGRY := [2, 7, 11]
static func _load_sounds() -> void:
	if not S_FAR.is_empty():
		return
	for i in range(1, 12):
		S_FAR.append(load("res://assets/sounds/yeti/far_%02d.ogg" % i))
		S_NEAR.append(load("res://assets/sounds/yeti/near_%02d.ogg" % i))
	for i in [13, 14, 15]:
		S_WALK.append(load("res://assets/sounds/yeti/walk_%d.ogg" % i))
	S_RUN12 = load("res://assets/sounds/yeti/run_12.ogg")
	var lp: AudioStreamOggVorbis = load("res://assets/sounds/yeti/run_loop.ogg").duplicate()
	lp.loop = true
	S_RUN_LOOP = lp

var terrain: Node3D
var heroes: Array = []
var home := Vector3.ZERO
var rng := RandomNumberGenerator.new()
var skel := Skeleton3D.new()
var body := MeshInstance3D.new()
var solid := AnimatableBody3D.new()
var solid_cs := CollisionShape3D.new()
var B := {}
var rest := {}                 # имя кости → положение в исходной позе (в осях модели)
var shells: Array[ShaderMaterial] = []

var state := WANDER
var st_t := 0.0                # сколько в этом состоянии
var yaw := 0.0
var vel := Vector3.ZERO        # скорость по земле, м/с (на льду отстаёт от того, куда смотрит, — занос)
var target := Vector3.INF      # куда бредёт (когда бродит)
var idle_t := 2.0
var check_t := 0.0
var prey: Node3D = null        # за кем охотится
var watch: Node3D = null       # на кого смотрит
var hunt := false             # включает main.gd: охотится на героя
var hunt_goal := Vector3.INF   # примерная точка героя
var hunt_t := 0.0
var noise_at := Vector3.INF    # где последний раз шумели / видел героя
var seen := false
var see_cd := 0.0
var hear_cd := 0.0
var lost_t := 0.0
var steer := 0.0               # обход препятствия: поправка к направлению, рад
var steer_cd := 0.0
var stuck_t := 0.0
var route: Array[Vector3] = []   # путь по сетке в обход препятствий (21.12.2026), точки на земле
var route_goal := Vector3.INF
var route_cd := 0.0            # не пересчитывать путь чаще
var on_route := false          # идёт по найденному пути, а не напрямик
var blocked_t := 0.0           # сколько упирается в препятствие (каждый кадр шаг не проходит)
var bad := {}                  # клетки сетки, где упёрся (тонкая волна, шпиль между клетками) — поиск их обходит
var hot := 0.0                 # только что упустил из виду в погоне — к месту, где видел, бежит, а не идёт
var roar_cd := 25.0
var roar_then := WANDER        # куда после рёва
var roared := false
var atk := ""
var atk_t := 0.0
var atk_done := false
var atk_cd := 0.0
var last_atk := ""
var held: Node3D = null        # кого держит
var force_atk := ""            # для проверки: только этот удар
var free_t := 0.0              # после броска капсула не толкает героя
var run_k := 0.0               # 0 — на двух ногах, 1 — на четырёх
var slope := 0.0               # наклон корпуса по склону между лапами и ногами (бег на четырёх), рад
var reach := 0.0               # кулаку не хватает до земли (в осях модели): наклоняется и приседает сильнее
var skid := 0.0                # занос 0…1
var crack_cd := 0.0
var growl_t := 0.0
var act: Array = []            # поза удара/рёва/оглушения в этом кадре
var _own_noise := false        # сам проломил лёд — не прислушиваться к себе
var ph := 0.0
var feet := []                 # [сторона, где стоит, откуда шагнула, в воздухе?, земля-нормаль]
var hands := []                # то же для рук (в беге на четырёх)
var hip_y := 0.0
var look := 0.0                # поворот головы
var cp0 := Vector3.ZERO
var cp1 := Vector3.ZERO
var off := Vector3.ZERO
var offv := Vector3.ZERO
var t := 0.0
var voice := AudioStreamPlayer3D.new()
var breath := AudioStreamPlayer3D.new()  # ворчание при ходьбе, сопение в беге
var walk_snd_t := 3.0
var run12_t := 1.0
var roar_p := AudioStreamPlayer3D.new()
var _log_t := 0.0
var _pen := 0.0                # самое глубокое проникновение подошвы в землю за секунду
var _gap := 0.0                # самый большой зазор под стоящей ногой
var _hinfo := ""
var _hgap := 0.0               # насколько запястье не дотянулось до места на земле (бег на четырёх)
var _excl: Array[RID] = []
# --- сеть (scripts/net_mobs.gd): у хоста йети настоящий, у клиентов — кукла (puppet), считает только позу ---
var puppet := false
var me: Node3D = null          # наш собственный герой (для тишины и громкости рёва); без сети — ближайший
var id_of := func(_h: Node) -> int: return 0         # герой → id игрока (задаёт net_mobs)
var hero_of := func(_id: int) -> Node3D: return null
var net_pos := Vector3.ZERO
var net_vel := Vector3.ZERO
var net_yaw := 0.0
var net_ok := false
var net_prey := 0
var net_held := 0
var _hold_sent := 0.0
var S := SIZE
var vmax := SPEED * sqrt(SIZE)   # м/с
var cyc := T * sqrt(SIZE)        # с

func setup(tr: Node3D, hs: Array, pos: Vector3, seed_v: int) -> void:
	terrain = tr
	heroes = hs
	rng.seed = seed_v
	yaw = rng.randf() * TAU
	_build()
	var p := _free_spot(pos)
	home = p
	global_position = Vector3.ZERO
	hip_y = p.y + (ANKLE + HIP_STAND) * S
	_place_root(p)
	for k in [1.0, -1.0]:
		var fp := _foot_home(p, k)
		var g := _ground(fp.x, fp.z, p.y)
		feet.append([k, g[0], g[0], false, g[1]])
		var hp := _hand_home(p, k)
		var gh := _ground(hp.x, hp.z, p.y)
		hands.append([k, gh[0], gh[0], false, gh[1]])
	_follow_node()
	print("йети появился в ", p.round())

## Перенести на место (для проверок): ноги, руки, таз — заново.
func teleport(p: Vector3) -> void:
	p = Vector3(p.x, terrain.height_at(p.x, p.z), p.z)
	home = p
	vel = Vector3.ZERO
	hip_y = p.y + (ANKLE + HIP_STAND) * S
	_place_root(p)
	for f in feet + hands:
		var h := _foot_home(p, f[0]) if f in feet else _hand_home(p, f[0])
		var g := _ground(h.x, h.z, p.y)
		f[1] = g[0]
		f[2] = g[0]
		f[3] = false
		f[4] = g[1]
	_follow_node()

func _build() -> void:
	var r: Array = preload("res://tools/yeti_view.gd").make_mesh()
	var m: ArrayMesh = r[0]
	var fur: Material = m.surface_get_material(0)
	var eye: Material = m.surface_get_material(1)
	var s: Material = fur
	while s.next_pass:
		s = s.next_pass
		shells.append(s)
	var bones: Array = m.get_meta("bones")
	for i in bones.size():
		var b: Array = bones[i]
		skel.add_bone(b[0])
		B[b[0]] = i
		var at := Vector3(b[2], b[3], b[4])
		rest[b[0]] = at
		var par := int(b[1])
		if par >= 0:
			skel.set_bone_parent(i, par)
			at -= Vector3(bones[par][2], bones[par][3], bones[par][4])
		skel.set_bone_rest(i, Transform3D(Basis(), at))
		skel.set_bone_pose_position(i, at)
	add_child(skel)
	body.mesh = m
	body.skin = r[1]
	# у каждого йети свои материалы (раскачка меха своя)
	body.set_surface_override_material(0, fur)
	body.set_surface_override_material(1, eye)
	body.visibility_range_end = SEE_R
	body.extra_cull_margin = 1.0
	skel.add_child(body)
	body.skeleton = NodePath("..")
	# тень — отдельной копией без слоёв ворса (иначе каждый слой рисуется ещё и в тени: очень дорого)
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sh := MeshInstance3D.new()
	sh.mesh = m
	sh.skin = r[1]
	var sm := StandardMaterial3D.new()
	sh.material_override = sm
	sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	sh.visibility_range_end = SEE_R
	skel.add_child(sh)
	sh.skeleton = NodePath("..")
	# твёрдое тело, чтобы герой не проходил насквозь
	var cap := CapsuleShape3D.new()
	cap.radius = 0.48 * S
	cap.height = 2.3 * S
	solid_cs.shape = cap
	solid_cs.position = Vector3(0, 1.15 * S, 0)
	solid.add_child(solid_cs)
	solid.sync_to_physics = false
	add_child(solid)
	_excl = [solid.get_rid()]
	for h in heroes:
		if is_instance_valid(h) and h is CollisionObject3D:
			_excl.append(h.get_rid())
	# голос: рычание и удары слышно только рядом; рёв — далеко (горное эхо уже в звуке)
	voice.unit_size = 10.0
	voice.max_distance = 90.0
	voice.max_db = 6.0             # вблизи громче (пользователь 08.12.2026: «не слышу рыка»)
	add_child(voice)
	_load_sounds()
	roar_p.stream = S_FAR[0]
	breath.unit_size = 6.0
	breath.max_distance = 45.0
	add_child(breath)
	# громкость рёва по расстоянию считаем сами (_roar_sound): иначе за 2–3 км его не слышно
	roar_p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	roar_p.max_db = 6.0
	roar_p.max_distance = ROAR_HEAR + 500.0
	roar_p.panning_strength = 0.7
	add_child(roar_p)

func _exit_tree() -> void:
	Ambience.hush = 0.0
	if held and is_instance_valid(held):
		held.knock_t = 0.0

# ---------------- земля ----------------

## Земля под точкой: [точка, нормаль]. Луч ловит и лёд, и мосты; не нашёл — карта высот.
## На озере в пролом проваливается по колено (вода) — не глубже.
func _ground(x: float, z: float, near_y: float) -> Array:
	var res := [Vector3(x, terrain.height_at(x, z), z), terrain.normal_at(x, z)]
	if is_inside_tree():
		var q := PhysicsRayQueryParameters3D.create(Vector3(x, near_y + 1.6 * S, z), Vector3(x, near_y - 4.0 * S, z), NO_FRIENDS)
		q.exclude = _excl
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			res = [hit.position, hit.normal]
	var L: Variant = terrain.lake_at(x, z)
	if L != null and res[0].y < L[0].y - 0.8:
		res = [Vector3(x, L[0].y - 0.8, z), Vector3.UP]
	return res

## Высота для проверки дороги: на озере — уровень льда.
func _h(x: float, z: float) -> float:
	var L: Variant = terrain.lake_at(x, z)
	if L != null:
		return maxf(terrain.height_at(x, z), L[0].y)
	return terrain.height_at(x, z)

## Можно ли тут стоять: ровно, не провал, не внутри волны/шпиля; на озеро — только когда охотится.
## Когда охотится/гонится (lake_ok) — проходит всюду, куда пускает рост: склоны круче, ближе к трещинам, через камни по колено.
func _ok(x: float, z: float, lake_ok := false) -> bool:
	if not terrain.in_kingdom(x, z, 15.0) or terrain.near_crevasse(x, z, (2.5 if lake_ok else 6.0) * S):
		return false
	var lake: bool = terrain.in_lake(x, z)
	if not lake_ok and terrain.in_lake(x, z, 4.0 * S):
		return false
	if terrain.in_wall(x, z, 6.0 if lake_ok else 12.0) or (not lake and terrain.normal_at(x, z).y < (0.8 if lake_ok else 0.88)):
		return false
	if is_inside_tree() and not lake:
		var h: float = terrain.height_at(x, z)
		var q := PhysicsRayQueryParameters3D.create(Vector3(x, h + 6.0, z), Vector3(x, h - 1.0, z), NO_FRIENDS)
		q.exclude = _excl
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty() and hit.position.y > h + (0.35 * S if lake_ok else 0.45):
			return false
	return true

## Прямая дорога свободна (без ям, волн и крутых ступенек)?
## Лучи по ширине плеч на высоте колен и груди идут кусками по 4,5 м над землёй (бугры не мешают, волны и шпили — да).
func _path_ok(a: Vector3, b: Vector3, lake_ok := false) -> bool:
	var n := maxi(1, int(ceil(a.distance_to(b) / 1.5)))
	var prev: float = _h(a.x, a.z)
	var pts: Array[Vector3] = [Vector3(a.x, prev, a.z)]
	for i in range(1, n + 1):
		var p := a.lerp(b, float(i) / n)
		if not _ok(p.x, p.z, lake_ok):
			return false
		var h: float = _h(p.x, p.z)
		if absf(h - prev) > 0.55 * S:
			return false
		prev = h
		if i % 3 == 0 or i == n:
			pts.append(Vector3(p.x, h, p.z))
	if is_inside_tree():
		var side := Vector3(b.z - a.z, 0, a.x - b.x).normalized() * 0.55 * S
		var space := get_world_3d().direct_space_state
		for j in range(1, pts.size()):
			for y in [0.6 * S, 1.6 * S]:
				for o in [Vector3.ZERO, side, -side]:
					var q := PhysicsRayQueryParameters3D.create(pts[j - 1] + o + Vector3(0, y, 0), pts[j] + o + Vector3(0, y, 0), NO_FRIENDS)
					q.exclude = _excl
					if not space.intersect_ray(q).is_empty():
						return false
	return true

func _free_spot(p: Vector3) -> Vector3:
	for i in 30:
		var r := 0.0 if i == 0 else 3.0 + i * 1.5
		var a := rng.randf() * TAU
		var x := p.x + cos(a) * r
		var z := p.z + sin(a) * r
		if _ok(x, z):
			return Vector3(x, terrain.height_at(x, z), z)
	return Vector3(p.x, terrain.height_at(p.x, p.z), p.z)

## Голый лёд под ногами: 0 — снег, 1 — лёд (озеро — тоже лёд).
func _ice(c: Vector3) -> float:
	if terrain.in_lake(c.x, c.z):
		return 1.0
	return terrain.ice_k(c.x, c.z)

# ---------------- чувства ----------------

func _near_hero() -> Node3D:
	var best: Node3D = null
	var bd := INF
	for h in heroes:
		if not is_instance_valid(h) or h.get("dead"):
			continue
		var d := _d2(h.global_position)
		if d < bd:
			bd = d
			best = h
	return best

func _d2(p: Vector3) -> float:
	return Vector2(skel.global_position.x - p.x, skel.global_position.z - p.z).length()

## Видит героя: перед собой ближе SIGHT (вплотную — в любую сторону), в погоне — до SIGHT_CHASE; волны и горы закрывают.
func _sees(h: Node3D, hd: float) -> bool:
	if hd > (SIGHT_CHASE if state in [CHASE, ATTACK] else SIGHT):
		return false
	var c := skel.global_position
	var d := (h.global_position - c) * Vector3(1, 0, 1)
	if state not in [CHASE, ATTACK] and hd > 8.0 and Vector3(sin(yaw), 0, cos(yaw)).dot(d.normalized()) < FOV:
		return false
	var eye := Vector3(c.x, hip_y + 1.0 * S, c.z)
	var q := PhysicsRayQueryParameters3D.create(eye, h.global_position + Vector3(0, 0.7, 0), NO_FRIENDS)
	q.exclude = [solid.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.is_empty() or hit.collider == h

## Шум (бег, треск льда, крик птицы наоборот): идёт туда. Далеко от героя — сперва ревёт.
func hear(at: Vector3, r: float) -> void:
	if _own_noise or terrain == null or state == STUN:
		return
	if _d2(at) > r or not terrain.in_kingdom(at.x, at.z):
		return
	noise_at = at
	if state in [WANDER, SEARCH, HUNT]:
		var nh := _near_hero()
		if (nh == null or _d2(nh.global_position) > ROAR_FAR) and roar_cd <= 0.0:
			roar_then = TRACK
			_go(ROAR)
		else:
			_go(TRACK)

## Птица-крикун рядом: не убегает — закрывает уши и злится DEAF_S секунд.
func deafen(at: Vector3) -> void:
	_drop()
	noise_at = at
	_go(STUN)
	_say("growl", 0.8)

func _go(s: int) -> void:
	state = s
	st_t = 0.0
	stuck_t = 0.0
	on_route = false
	route.clear()
	blocked_t = 0.0
	_pl = {}
	roared = false
	if s != ATTACK:
		atk = ""

func _senses(dt: float, nh: Node3D, hd: float) -> void:
	see_cd -= dt
	if see_cd <= 0.0:
		see_cd = 0.2
		seen = false
		# видит любого игрока: сперва ту, за кем гонится, потом по расстоянию
		var cand: Array = []
		for h in heroes:
			if is_instance_valid(h) and not h.get("dead"):
				cand.append(h)
		cand.sort_custom(func(a: Node3D, b: Node3D) -> bool: return _d2(a.global_position) < _d2(b.global_position))
		if state in [CHASE, ATTACK] and prey != null and prey in cand:
			cand.erase(prey)
			cand.push_front(prey)
		for h: Node3D in cand:
			var d := _d2(h.global_position)
			if d > SIGHT_CHASE and h != prey:
				break
			if _sees(h, d):
				seen = true
				prey = h
				break
	hear_cd -= dt
	if hear_cd <= 0.0:
		hear_cd = 0.25
		# слышит шаги каждого игрока (у чужих по сети скорость приходит с позой)
		for h in heroes:
			if not is_instance_valid(h) or h.get("dead") or not h is CharacterBody3D:
				continue
			var hb: CharacterBody3D = h
			var hs := Vector2(hb.velocity.x, hb.velocity.z).length()
			var fl: bool = hb._floor() if hb.has_method("_floor") else hb.is_on_floor()
			if fl and hs > 5.4:
				hear(hb.global_position, HEAR_RUN)
			elif fl and hs > 1.0:
				hear(hb.global_position, HEAR_WALK)

# ---------------- поведение ----------------

func _process(dt: float) -> void:
	if terrain == null or dt <= 0.0:
		return
	_lod()
	if puppet:
		_puppet_process(dt)
		return
	var nh := _near_hero()
	var hd := INF if nh == null else _d2(nh.global_position)
	roar_cd -= dt
	_far_roar(nh, hd)
	if hd > ACTIVE_R and held == null:
		Ambience.hush = 0.0
		return
	t += dt
	st_t += dt
	atk_cd -= dt
	crack_cd -= dt
	free_t -= dt
	# рядом — тихо: природа и музыка затихают
	var lh: Node3D = me if me != null and is_instance_valid(me) else nh
	Ambience.hush = smoothstep(75.0, 25.0, _d2(lh.global_position)) if lh else 0.0
	_senses(dt, nh, hd)
	_think(dt, nh, hd)
	_move(dt)
	_pose_body(dt)
	_legs(dt)
	_arms(dt)
	_hold()
	_fur(dt)
	_breath(dt)
	solid.global_transform = Transform3D(Basis(Vector3.UP, yaw), skel.global_position)
	solid_cs.disabled = held != null or free_t > 0.0
	_follow_node()
	if log_on:
		_log(dt)

# ---------------- сеть ----------------

## Хост: что отправить клиентам (20 раз в секунду).
func net_pack() -> Array:
	var pid: int = id_of.call(prey) if prey != null and is_instance_valid(prey) and state in [CHASE, ATTACK] else 0
	var hid: int = id_of.call(held) if held != null and is_instance_valid(held) else 0
	return [skel.global_position, yaw, vel, state, atk, atk_t, st_t, pid, hid, skid]

## Клиент: пришла новая поза от хоста.
func net_apply(a: Array) -> void:
	net_pos = a[0]
	net_yaw = a[1]
	net_vel = a[2]
	var ns := int(a[3])
	var na: String = a[4]
	if ns != state or na != atk:
		state = ns
		atk = na
		st_t = a[6]
		atk_t = a[5]
	else:
		if absf(st_t - float(a[6])) > 0.25:
			st_t = a[6]
		if absf(atk_t - float(a[5])) > 0.25:
			atk_t = a[5]
	net_prey = int(a[7])
	net_held = int(a[8])
	skid = a[9]
	if not net_ok:
		net_ok = true
		yaw = net_yaw

## Клиент: йети-кукла. Сам не думает — идёт к позиции хоста, а ноги и руки ставит расчётом (IK) на своей земле.
func _puppet_process(dt: float) -> void:
	t += dt
	st_t += dt
	if state == ATTACK:
		atk_t += dt
	if not net_ok:
		return
	if state == ATTACK and not KEYS.has(atk):
		atk = "swipe"
	prey = hero_of.call(net_prey) if net_prey != 0 else null
	held = hero_of.call(net_held) if net_held != 0 else null
	watch = prey if state in [CHASE, ATTACK] else null
	atk_done = state == ATTACK and atk_t > (0.55 if atk == "swipe" else 1.05)    # после удара рука не следит за героем
	net_pos += net_vel * dt
	var c := skel.global_position
	var d := Vector2(net_pos.x - c.x, net_pos.z - c.z)
	if d.length() > 12.0:
		teleport(net_pos)
		c = skel.global_position
	else:
		var k := 1.0 - exp(-12.0 * dt)
		c = Vector3(c.x + d.x * k, c.y, c.z + d.y * k)
	yaw = lerp_angle(yaw, net_yaw, 1.0 - exp(-10.0 * dt))
	vel = vel.move_toward(net_vel, 30.0 * dt)
	_place_root(c)
	_pose_body(dt)
	_legs(dt)
	_arms(dt)
	_fur(dt)
	_breath(dt)
	solid.global_transform = Transform3D(Basis(Vector3.UP, yaw), skel.global_position)
	solid_cs.disabled = held != null
	_follow_node()
	var lh: Node3D = me if me != null and is_instance_valid(me) else null
	Ambience.hush = smoothstep(75.0, 25.0, _d2(lh.global_position)) if lh and not lh.get("dead") else 0.0

## Сам узел — там же, где йети (по нему chunks.gd решает, убирать ли его вдали от героев).
func _follow_node() -> void:
	var sx := skel.global_transform
	var so := solid.global_transform
	global_position = sx.origin
	skel.global_transform = sx
	solid.global_transform = so

## Изредка ревёт издалека (герой в Царстве льда, а йети далеко) — чтобы знали, что он есть.
func _far_roar(nh: Node3D, hd: float) -> void:
	if nh == null or roar_cd > 0.0 or hd < ROAR_FAR + 30.0 or hd > ROAR_HEAR or state not in [WANDER, SEARCH, HUNT]:
		return
	if not terrain.in_kingdom(nh.global_position.x, nh.global_position.z):
		return
	roar_cd = rng.randf_range(ROAR_EVERY.x, ROAR_EVERY.y)
	if hd < ACTIVE_R:
		roar_then = state
		_go(ROAR)
	else:
		_roar_sound()

func _roar_sound() -> void:
	roar_p.global_position = Vector3(skel.global_position.x, hip_y + 1.2 * S, skel.global_position.z)
	var ri := rng.randi() % S_FAR.size()
	roar_p.stream = S_FAR[ri]
	roar_p.pitch_scale = rng.randf_range(0.95, 1.03)
	if Net.active and Net.is_host:
		Net.send_event("mob_yroar", [roar_p.global_position, ri, roar_p.pitch_scale])
	# +6 дБ до 150 м, дальше плавно тише: 1 км ≈ −2, 3 км ≈ −8 дБ (файлы far_ сами тихие, ~−19 дБ)
	var nh: Node3D = me if me != null and is_instance_valid(me) else _near_hero()
	var d := _d2(nh.global_position) if nh else 0.0
	roar_p.volume_db = 6.0 - 10.0 * maxf(0.0, log(d / 150.0) / log(10.0))
	roar_p.play()
	roar_cd = maxf(roar_cd, rng.randf_range(ROAR_EVERY.x, ROAR_EVERY.y))

func _think(dt: float, nh: Node3D, hd: float) -> void:
	var c := skel.global_position
	if state not in [STUN, ATTACK, ROAR] and seen and prey:
		if state != CHASE:
			_go(CHASE)
	match state:
		WANDER:
			watch = null
			if hunt:
				hunt_goal = Vector3.INF
				_go(HUNT)
				return
			_wander(dt, nh, hd)
		HUNT:
			watch = null
			_hunt(dt, nh)
		TRACK:
			watch = null
			if noise_at == Vector3.INF or _d2(noise_at) < 1.3 * S or st_t > 45.0 or stuck_t > 4.0:
				_go(SEARCH)
		SEARCH:
			watch = null
			if st_t > SEARCH_S and hunt:
				# охота продолжается (08.12.2026): снова к герою, а не к дому
				noise_at = Vector3.INF
				hunt_goal = Vector3.INF
				_go(HUNT)
			elif st_t > SEARCH_S:
				# затих — потерял след
				home = c
				noise_at = Vector3.INF
				target = Vector3.INF
				idle_t = rng.randf_range(2.0, 5.0)
				_go(WANDER)
		ROAR:
			if not roared and st_t > 1.3:
				roared = true
				if nh == null or hd > ROAR_FAR * 0.8:
					_roar_sound()
				else:
					_say("roar", 1.0)    # рядом тоже ревёт (раньше было беззвучно)
			if st_t > KEYS.roar[-1][0]:
				_go(roar_then if roar_then != ROAR else WANDER)
		CHASE:
			if prey == null or not is_instance_valid(prey) or prey.get("dead"):
				prey = null
				_go(SEARCH)
				return
			watch = prey
			if seen:
				lost_t = 0.0
				noise_at = prey.global_position
			else:
				lost_t += dt
				if lost_t > LOSE_S:
					_go(TRACK)
					hot = 15.0
					return
			var pd := _d2(prey.global_position)
			var lp := skel.global_transform.affine_inverse() * prey.global_position
			if pd < ATK_R * S + vel.length() * 0.3 and atk_cd <= 0.0 and lp.z > 0.0 and absf(atan2(lp.x, lp.z)) < 0.9:
				_start_attack()
		ATTACK:
			_attack(dt)
		STUN:
			growl_t -= dt
			if growl_t <= 0.0 and st_t < DEAF_S - 1.0:
				growl_t = rng.randf_range(1.2, 1.9)
				_say("growl", rng.randf_range(0.85, 1.05))
			if st_t > DEAF_S:
				if prey and is_instance_valid(prey) and not prey.get("dead"):
					noise_at = prey.global_position   # злой: идёт туда, где был герой
				_go(TRACK)

## Охота (08.12.2026): идёт к примерной точке героя, дошёл и никого — коротко ищет (SEARCH), потом новая точка.
func _hunt(dt: float, nh: Node3D) -> void:
	if not hunt:
		hunt_goal = Vector3.INF
		_go(WANDER)
		return
	hunt_t -= dt
	if nh != null and (hunt_goal == Vector3.INF or hunt_t <= 0.0):
		hunt_t = HUNT_EVERY
		var hp := nh.global_position
		hunt_goal = Vector3(hp.x, terrain.height_at(hp.x, hp.z), hp.z)
		for i in 10:
			var a := rng.randf() * TAU
			var r := rng.randf_range(5.0, HUNT_JITTER)
			var x := hp.x + cos(a) * r
			var z := hp.z + sin(a) * r
			if _ok(x, z, true):
				hunt_goal = Vector3(x, terrain.height_at(x, z), z)
				break
	if hunt_goal != Vector3.INF and (_d2(hunt_goal) < 2.0 * S or stuck_t > 4.0):
		hunt_goal = Vector3.INF
		hunt_t = 0.0
		_go(SEARCH)

## Бродит: выбирает ровное место рядом и идёт туда, стоит и озирается.
func _wander(dt: float, nh: Node3D, hd: float) -> void:
	if target == Vector3.INF:
		idle_t -= dt
		if idle_t <= 0.0:
			for i in 12:
				var a := rng.randf() * TAU
				var r := rng.randf_range(8.0, 22.0)
				var c := skel.global_position
				var p := Vector3(c.x + cos(a) * r, 0, c.z + sin(a) * r)
				if Vector2(p.x - home.x, p.z - home.z).length() > HOME_R:
					p = Vector3(lerpf(p.x, home.x, 0.6), 0, lerpf(p.z, home.z, 0.6))
				p.y = terrain.height_at(p.x, p.z)
				if _ok(p.x, p.z) and _path_ok(c, p):
					target = p
					break
			idle_t = rng.randf_range(3.0, 7.0)
		return
	# идёт: каждые полсекунды смотрим, свободно ли впереди
	check_t -= dt
	if check_t <= 0.0:
		check_t = 0.5
		var c := skel.global_position
		var ahead := c + Vector3(sin(yaw), 0, cos(yaw)) * 2.5 * S
		ahead.y = terrain.height_at(ahead.x, ahead.z)
		if not _path_ok(c, ahead) or (nh and hd < 2.5 * S):
			target = Vector3.INF
			idle_t = rng.randf_range(1.0, 3.0)
	if target != Vector3.INF and _d2(target) < 0.8 * S:
		target = Vector3.INF
		idle_t = rng.randf_range(4.0, 9.0)

# ---------------- удары ----------------

func _start_attack() -> void:
	var r := rng.randf()
	var k := "swipe" if r < 0.45 else ("slam" if r < 0.75 else "grab")
	if k == last_atk and rng.randf() < 0.6:
		k = ["swipe", "slam", "grab"][(["swipe", "slam", "grab"].find(k) + 1 + rng.randi() % 2) % 3]
	if force_atk != "":
		k = force_atk
	_go(ATTACK)
	_aim_at = Vector3.INF
	atk = k
	last_atk = k
	atk_t = 0.0
	atk_done = false
	_say("roar", 1.0)

func _hand_w(n: String) -> Vector3:
	return skel.global_transform * (skel.get_bone_global_pose(B["Hand." + n]) * Vector3(0, -0.12, 0))

## Расстояние от точки до руки (плечо → локоть → кисть).
func _arm_d(n: String, p: Vector3) -> float:
	var xf := skel.global_transform
	var a := xf * skel.get_bone_global_pose(B["UpperArm." + n]).origin
	var e := xf * skel.get_bone_global_pose(B["ForeArm." + n]).origin
	var h := _hand_w(n)
	var d := minf(p.distance_to(Geometry3D.get_closest_point_to_segment(p, a, e)), p.distance_to(Geometry3D.get_closest_point_to_segment(p, e, h)))
	# вплотную, «под руками», тоже достаёт
	var lp := skel.global_transform.affine_inverse() * p
	if lp.z > -0.1 and Vector2(lp.x, lp.z).length() < 0.75:
		d = 0.0
	return d

func _attack(dt: float) -> void:
	atk_t += dt
	var h := prey
	var alive: bool = h != null and is_instance_valid(h) and not h.get("dead")
	var hc := h.global_position + Vector3(0, 0.55, 0) if alive else Vector3.INF
	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	var left := Vector3(cos(yaw), 0, -sin(yaw))     # сторона L (x+ модели)
	match atk:
		"swipe":
			if not atk_done and atk_t > 0.44 and atk_t < 0.66 and alive:
				if _hand_w("R").distance_to(hc) < 0.5 * S or _arm_d("R", hc) < 0.4 * S:
					atk_done = true
					_say("hit", 1.0)
					_hit(h, DMG.swipe, (left * 1.0 + fwd * 0.6).normalized() * 15.0 + Vector3.UP * 6.0)
			if atk_t > 0.47 and atk_t < 0.5 and not atk_done:
				_say("whoosh", 1.0)
		"slam":
			if not atk_done and atk_t > 1.05:
				atk_done = true
				var at := (_hand_w("L") + _hand_w("R")) * 0.5
				_say("thump", 1.0)
				_puff(at)
				if terrain.in_lake(at.x, at.z):
					_break(at, 1.4 * S)
				if alive and Vector2(hc.x - at.x, hc.z - at.z).length() < 0.75 * S and hc.y < at.y + 1.6 * S:
					_hit(h, DMG.slam, fwd * 6.0 + Vector3.UP * 3.0)
					if not h.get("dead") and h.has_method("stun"):
						h.stun(fwd)
						if h.get("puppet") == true:
							Net.send_event("mob_vel", fwd * 8.0 + Vector3.UP * 5.0, h.net_id)
						else:
							h.velocity = fwd * 8.0 + Vector3.UP * 5.0     # вбило и отбросило
		"grab":
			if held == null and not atk_done and atk_t > 0.28 and atk_t < 0.52 and alive:
				if _hand_w("R").distance_to(hc) < 0.5 * S or _arm_d("R", hc) < 0.3 * S:
					held = h
					atk_done = true
					_say("growl", 1.1)
			if not atk_done and atk_t >= 0.52:
				atk = "grab_miss"
				atk_t = 0.0
				atk_done = true
			if held and atk_t >= 1.95:
				_throw((fwd * 0.9 + left * 0.35).normalized() * 15.0 + Vector3.UP * 7.0)
	var keys: Array = KEYS[atk]
	if atk_t >= keys[-1][0]:
		_drop()
		atk_cd = 0.4
		_go(CHASE if seen else TRACK)

## Куда бьёт: в героя (центр тела); после удара точка замирает — рука доходит по инерции.
var _aim_at := Vector3.INF
func _aim() -> Vector3:
	if atk_done:
		return _aim_at
	if prey and is_instance_valid(prey) and not prey.get("dead"):
		_aim_at = prey.global_position + Vector3(0, 0.5, 0)
	return _aim_at

func _hit(h: Node3D, dmg: float, push: Vector3) -> void:
	if not h.has_method("take_hit"):
		return
	if h.get("puppet") == true:
		# игрок по сети: удар применяет его компьютер (net_mobs.gd)
		Net.send_event("mob_hit", [dmg, push, CAUSE], h.net_id)
		print("йети: удар ", atk, " −", dmg, " по игроку ", h.nick)
		return
	if h.get("hp") != null and h.hp <= dmg:
		h.death_cause = CAUSE
	h.take_hit(dmg, push)
	print("йети: удар ", atk, " −", dmg, " ХП осталось ", h.get("hp"))

func _throw(v: Vector3) -> void:
	var h := held
	held = null
	free_t = 0.8
	_say("huff", 0.85)
	if h and is_instance_valid(h) and h.get("puppet") == true:
		Net.send_event("mob_free", null, h.net_id)
	if h and is_instance_valid(h):
		_hit(h, DMG.grab, v)

func _drop() -> void:
	if held and is_instance_valid(held):
		held.knock_t = 0.0
		free_t = 0.8
		if held.get("puppet") == true:
			Net.send_event("mob_free", null, held.net_id)
	held = null

## Держит героя в руках: тот висит между кистями и ничего не может.
func _hold() -> void:
	if held == null:
		return
	if not is_instance_valid(held) or held.get("dead"):
		held = null
		return
	# в правом кулаке: герой висит в ладони
	var palm := skel.global_transform * (skel.get_bone_global_pose(B["Hand.R"]) * Vector3(0.03, -0.2, 0.05))
	held.global_position = palm - Vector3(0, 0.5, 0)
	held.velocity = Vector3.ZERO
	held.knock_t = 0.3
	if held.get("puppet") == true and t - _hold_sent > 0.04:
		_hold_sent = t
		Net.send_event("mob_hold", held.global_position, held.net_id)

## Удар о землю — снежная пыль.
func _puff(at: Vector3) -> void:
	var kg: Node = _kingdom()
	if kg and kg.has_method("_puff"):
		kg._puff(at, 50, 1.4)

func _kingdom() -> Node:
	var br: Variant = get_parent().get("brazier")
	if br == null:
		return null
	var kg: Variant = br.kingdom
	return kg if kg != null and is_instance_valid(kg) else null

## Тяжёлый: лёд озера под ним проламывается.
func _break(at: Vector3, r: float) -> void:
	var kg: Node = _kingdom()
	if kg == null:
		return
	_own_noise = true
	kg.break_ice(at, r)
	_own_noise = false

# ---------------- движение ----------------

func _move(dt: float) -> void:
	var c := skel.global_position
	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	var face := yaw
	var want := Vector3.ZERO
	var turn := TURN
	var acc := 1.2 * S
	var lake_ok := state != WANDER
	match state:
		WANDER:
			if target != Vector3.INF:
				face = atan2(target.x - c.x, target.z - c.z)
				want = fwd * vmax * clampf(1.0 - absf(angle_difference(yaw, face)) / 1.2, 0.15, 1.0)
		TRACK:
			var go := _steer_to(noise_at, dt)
			hot -= dt
			if hot > 0.0:
				turn = TURN_RUN
				acc = RUN_ACC
			if go != INF:
				face = go
				want = fwd * (RUN_V if hot > 0.0 else vmax * TRACK_K) * clampf(1.0 - absf(angle_difference(yaw, face)) / 1.2, 0.15, 1.0)
		HUNT:
			var go := _steer_to(hunt_goal, dt)
			if go != INF:
				face = go
				want = fwd * vmax * HUNT_K * clampf(1.0 - absf(angle_difference(yaw, face)) / 1.2, 0.15, 1.0)
			else:
				face = yaw + sin(t * 0.7) * 0.6   # нет цели — озирается
				turn = 0.5
		SEARCH:
			# стоит и оглядывается, медленно поворачиваясь
			face = yaw + sin(st_t * 0.7) * 0.8
			turn = 0.5
		CHASE:
			var aim: Vector3 = prey.global_position + prey.velocity * 0.35 if prey and is_instance_valid(prey) else noise_at
			var go := _steer_to(aim, dt)
			turn = TURN_RUN
			acc = RUN_ACC
			if go != INF:
				face = go
				var close := clampf(_d2(aim) / (1.5 * S), 0.0, 1.0)
				want = fwd * RUN_V * clampf(1.0 - absf(angle_difference(yaw, face)) / 1.4, 0.25, 1.0) * maxf(close, 0.2)
		ATTACK:
			acc = RUN_ACC * 1.6
			turn = 2.0
			if prey and is_instance_valid(prey) and (held == null) and atk_t < 0.9:
				face = atan2(prey.global_position.x - c.x, prey.global_position.z - c.z)
			if atk in ["grab"] and atk_t < 0.42:
				want = fwd * 4.0
			elif atk == "swipe" and atk_t < 0.5:
				want = fwd * 2.0
		STUN, ROAR:
			acc = RUN_ACC * 0.5
	yaw += clampf(angle_difference(yaw, face), -turn * dt, turn * dt)
	# сцепление: на голом льду разгон и торможение слабые — заносит
	var grip := lerpf(1.0, ICE_GRIP, _ice(c))
	vel = vel.move_toward(want, acc * grip * dt)
	var fwd2 := Vector3(sin(yaw), 0, cos(yaw))
	var side := vel - fwd2 * vel.dot(fwd2)
	skid = move_toward(skid, clampf(side.length() / 2.5 + maxf(0.0, vel.length() - want.length() - 1.5) / 3.0, 0.0, 1.0) * _ice(c), dt * 3.0)
	# не въезжать в волну, стену, провал; упёрся — скользит вдоль препятствия, а не замирает (21.12.2026)
	if vel.length() > 0.05:
		var moved := false
		var sp := vel.length()
		for a in [0.0, 0.45, -0.45, 0.9, -0.9, 1.3, -1.3]:
			var v: Vector3 = vel.rotated(Vector3.UP, a) * cos(a)
			if a != 0.0 and v.length() < 0.3:
				continue
			if _step_free(c, v, dt, lake_ok):
				c += v * dt
				if a != 0.0:
					vel = vel.move_toward(v, sp * 4.0 * dt)
				moved = true
				break
		if moved:
			blocked_t = maxf(0.0, blocked_t - dt)
		else:
			vel = Vector3.ZERO
			blocked_t += dt
	elif want.length() > 0.5:
		blocked_t += dt
	_place_root(c)

## Шаг со скоростью v свободен: можно стоять и нет преграды по колено/грудь.
func _step_free(c: Vector3, v: Vector3, dt: float, lake_ok: bool) -> bool:
	var nx := c + v * dt
	if not _ok(nx.x, nx.z, lake_ok) and _ok(c.x, c.z, lake_ok):
		return false                                  # уже стоит в «плохом» месте (край, склон) — выйти можно
	var dir := v.normalized()
	# лучи от земли под ногами, а не от точки скелета (она ниже земли, когда таз опущен — луч упирался в склон)
	var gy: float = _h(c.x, c.z) - c.y
	for y in [0.6 * S + gy, 1.6 * S + gy]:
		var q := PhysicsRayQueryParameters3D.create(c + Vector3(0, y, 0), c + dir * 0.9 * S + Vector3(0, y, 0), NO_FRIENDS)
		q.exclude = _excl
		if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			return false
	return true

## Куда повернуть, чтобы дойти до точки (INF — пути нет).
## Видно дорогу напрямик — идёт прямо; нет — ищет путь по сетке (A*) в обход волн, шпилей, камней и тупиков
## и идёт по нему, срезая углы (21.12.2026: раньше обходил «на глаз» на 6 м и застревал в тупиках).
func _steer_to(p: Vector3, dt: float) -> float:
	var c := skel.global_position
	if p == Vector3.INF:
		return INF
	var base := atan2(p.x - c.x, p.z - c.z)
	var dist := _d2(p)
	route_cd -= dt
	steer_cd -= dt
	if steer_cd <= 0.0:
		steer_cd = 0.25
		# напрямик: на пути по сетке — только если чисто до самой цели (иначе снова уткнётся и будет метаться)
		var ln := clampf(dist - 0.9 * S, 1.0 * S, 6.0 * S)
		if on_route:
			ln = dist - 0.5 * S
		var direct := dist < 1.2 * S or _path_ok(c, c + Vector3(sin(base), 0, cos(base)) * ln, true)
		if direct and blocked_t < 0.4:
			on_route = false
			route.clear()
			steer = 0.0
		else:
			on_route = true
	if not on_route:
		stuck_t = 0.0
		return base + steer
	# цель ушла далеко от конца пути, путь кончился или упёрся — пересчитать (не чаще раза в 0,7 с)
	var stale := route.is_empty() or route_goal.distance_to(p) > maxf(4.0, dist * 0.25) or blocked_t > 0.4
	if blocked_t > 0.4 and route_cd <= 0.0:
		var ah := c + Vector3(sin(yaw), 0, cos(yaw)) * 1.2 * S
		if bad.size() > 400:
			bad.clear()
		bad[Vector2i(roundi(ah.x / GRID), roundi(ah.z / GRID))] = true
		for i in mini(route.size(), 2):               # и ближайшие точки пути, в которые не прошёл
			if Vector2(route[i].x - c.x, route[i].z - c.z).length() > 0.8 * GRID:
				bad[Vector2i(roundi(route[i].x / GRID), roundi(route[i].z / GRID))] = true
				break
	if stale and route_cd <= 0.0 and _pl.is_empty():
		route_cd = 0.7
		_plan_start(c, p)
	if not _pl.is_empty():
		_plan_run()
	# снимаем пройденные точки, целимся в самую дальнюю, до которой видно дорогу
	while route.size() > 1 and Vector2(route[0].x - c.x, route[0].z - c.z).length() < 1.2 * S:
		route.remove_at(0)
	if route.is_empty():
		# пути по сетке нет — хотя бы обходить «на глаз», как раньше, а не стоять
		if steer_cd >= 0.24:
			var ln2 := clampf(dist - 0.9 * S, 1.0 * S, 6.0 * S)
			steer = INF
			for o in [0.0, 0.35, -0.35, 0.7, -0.7, 1.1, -1.1, 1.6, -1.6, 2.2, -2.2]:
				var a2: float = base + o
				if _path_ok(c, c + Vector3(sin(a2), 0, cos(a2)) * ln2, true):
					steer = o
					break
		if steer == INF:
			if _pl.is_empty():
				stuck_t += dt
			return INF
		stuck_t = 0.0
		return base + steer
	steer = 0.0
	var aim: Vector3 = route[0]
	for i in range(mini(route.size(), 5) - 1, 0, -1):
		if _path_ok(c, route[i], true):
			aim = route[i]
			break
	stuck_t = 0.0
	return atan2(aim.x - c.x, aim.z - c.z)

const GRID := 2.0              # шаг сетки поиска пути, м
const PLAN_MAX := 4000         # сколько клеток можно перебрать за один поиск
const PLAN_STEP := 150         # клеток за кадр: поиск растянут на несколько кадров, чтобы не было рывка

var _pl := {}                  # идущий поиск пути (пусто — не ищет)

## Начать поиск пути от a к b (A* по сетке, считается кусками в _plan_run).
## Клетка проходима, если тут можно стоять (_ok); соседи — если ступенька не выше роста и между ними по колено пусто.
func _plan_start(a: Vector3, b: Vector3) -> void:
	var w0 := Vector2i(roundi(a.x / GRID), roundi(a.z / GRID))   # сетка привязана к миру — «плохие» клетки не съезжают
	var o := Vector2(w0) * GRID
	var gl := Vector2i(roundi((b.x - o.x) / GRID), roundi((b.z - o.y) / GRID))
	_pl = {"w0": w0, "o": o, "gl": gl, "b": b, "lim": clampi(int(gl.length()) + 25, 30, 80),
		"okc": {}, "gsc": {Vector2i.ZERO: 0.0}, "came": {}, "heap": [[gl.length(), Vector2i.ZERO]],
		"best": Vector2i.ZERO, "best_h": gl.length(), "n": 0}

func _cell(k: Vector2i) -> Array:
	var okc: Dictionary = _pl.okc
	if okc.has(k):
		return okc[k]
	var o: Vector2 = _pl.o
	var x := o.x + k.x * GRID
	var z := o.y + k.y * GRID
	var r := [k == Vector2i.ZERO or (not bad.has(_pl.w0 + k) and _ok(x, z, true)), _h(x, z)]
	okc[k] = r
	return r

## Перебрать ещё до PLAN_STEP клеток. Готово — путь в route (пусто — некуда идти; цель недостижима — к ближайшему месту).
func _plan_run() -> void:
	var gl: Vector2i = _pl.gl
	var o: Vector2 = _pl.o
	var lim: int = _pl.lim
	var gsc: Dictionary = _pl.gsc
	var came: Dictionary = _pl.came
	var heap: Array = _pl.heap
	var step := 0.55 * S * GRID / 1.5
	var space := get_world_3d().direct_space_state
	var done := false
	var k0 := 0
	while k0 < PLAN_STEP:
		if heap.is_empty() or _pl.n >= PLAN_MAX:
			done = true
			break
		k0 += 1
		var cur: Vector2i = _heap_pop(heap)[1]
		_pl.n += 1
		var hcur := Vector2(gl - cur).length()
		if hcur < _pl.best_h:
			_pl.best_h = hcur
			_pl.best = cur
		if cur == gl:
			done = true
			break
		var ycur: float = _cell(cur)[1]
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
			var nb: Vector2i = cur + d
			if absi(nb.x) > lim or absi(nb.y) > lim:
				continue
			var cn: Array = _cell(nb)
			if not cn[0]:
				continue
			var diag: bool = d.x != 0 and d.y != 0
			if diag and not (_cell(Vector2i(cur.x + d.x, cur.y))[0] and _cell(Vector2i(cur.x, cur.y + d.y))[0]):
				continue                              # не срезать угол препятствия
			var dy: float = absf(cn[1] - ycur)
			if dy > step * (1.41 if diag else 1.0):
				continue
			# между клетками по колено и по грудь нет преграды (тонкая волна, нависший гребень, шпиль, камень) — как в _step_free
			var hit := false
			for hy in [0.6 * S, 1.6 * S]:
				var rq := PhysicsRayQueryParameters3D.create(Vector3(o.x + cur.x * GRID, ycur + hy, o.y + cur.y * GRID),
					Vector3(o.x + nb.x * GRID, cn[1] + hy, o.y + nb.y * GRID), NO_FRIENDS)
				rq.exclude = _excl
				if not space.intersect_ray(rq).is_empty():
					hit = true
					break
			if hit:
				continue
			var g: float = gsc[cur] + (1.414 if diag else 1.0) + dy * 0.5
			if g < gsc.get(nb, INF):
				gsc[nb] = g
				came[nb] = cur
				_heap_push(heap, [g + Vector2(gl - nb).length(), nb])
	if not done:
		return
	var out: Array[Vector3] = []
	var best: Vector2i = _pl.best
	if best != gl and _pl.best_h > Vector2(gl).length() - 1.5:
		best = Vector2i.ZERO                           # ближе к цели не подойти — не уходить в сторону, стоять и смотреть
	var k := best
	while k != Vector2i.ZERO:
		var x := o.x + k.x * GRID
		var z := o.y + k.y * GRID
		out.push_front(Vector3(x, _h(x, z), z))
		k = came[k]
	var b: Vector3 = _pl.b
	if best == gl and not out.is_empty():
		out[-1] = Vector3(b.x, _h(b.x, b.z), b.z)
	if log_on:
		print("yeti путь: %d точек, перебрал %d клеток, %s" % [out.size(), _pl.n, "до цели" if best == gl else "до ближайшего места"])
	route = out
	route_goal = b
	blocked_t = 0.0
	if best != gl:
		route_cd = 3.0                                 # недостижимо — не перебирать всё заново каждые полсекунды
	_pl = {}

static func _heap_push(h: Array, e: Array) -> void:
	h.append(e)
	var i := h.size() - 1
	while i > 0:
		var p := (i - 1) >> 1
		if h[p][0] <= h[i][0]:
			break
		var tmp: Array = h[p]
		h[p] = h[i]
		h[i] = tmp
		i = p

static func _heap_pop(h: Array) -> Array:
	var top: Array = h[0]
	var last: Array = h.pop_back()
	if not h.is_empty():
		h[0] = last
		var i := 0
		while true:
			var l := i * 2 + 1
			var m := i
			if l < h.size() and h[l][0] < h[m][0]:
				m = l
			if l + 1 < h.size() and h[l + 1][0] < h[m][0]:
				m = l + 1
			if m == i:
				break
			var tmp: Array = h[m]
			h[m] = h[i]
			h[i] = tmp
			i = m
	return top

func _place_root(c: Vector3) -> void:
	# точка скелета — на уровне подошв в исходной позе; по высоте ставим так, чтобы бедро было на hip_y
	skel.global_transform = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * S), Vector3(c.x, hip_y - rest["Thigh.L"].y * S, c.z))

## Где стоит нога, если стоять ровно: под бедром.
func _foot_home(c: Vector3, k: float) -> Vector3:
	var b := Basis(Vector3.UP, yaw)
	return c + b * Vector3(rest["Foot.L"].x * k, 0, rest["Foot.L"].z + 0.02) * S

## Куда ставит кулак, когда бежит на четырёх: прямо под плечом (чуть шире и впереди).
func _hand_home(c: Vector3, k: float) -> Vector3:
	var b := Basis(Vector3.UP, yaw)
	if B.is_empty() or not is_inside_tree():
		return Vector3(c.x, 0, c.z) + b * Vector3(0.62 * k, 0, 0.8) * S
	var n := "L" if k > 0 else "R"
	var chest: Transform3D = skel.get_bone_global_pose(B["Chest"])
	var sh: Vector3 = chest * (rest["UpperArm." + n] - rest["Chest"])
	sh = Vector3(sh.x * 1.08, 0, sh.z + 0.08)
	return Vector3(c.x, 0, c.z) + b * sh * S

# ---------------- поза ----------------

func _bone(nm: String, rx: float, ry := 0.0, rz := 0.0) -> void:
	skel.set_bone_pose_rotation(B[nm], Quaternion(Basis(Vector3.UP, ry) * Basis(Vector3.RIGHT, rx) * Basis(Vector3.BACK, rz)))

## Поза по ключам в момент tt: [таз, поясница, грудь, поворот, голова, челюсть, кисть L, кисть R, вес рук].
func _eval(keys: Array, tt: float) -> Array:
	var i := 0
	while i < keys.size() - 2 and tt > keys[i + 1][0]:
		i += 1
	var a: Array = keys[i]
	var b: Array = keys[mini(i + 1, keys.size() - 1)]
	var f := clampf((tt - a[0]) / maxf(0.001, b[0] - a[0]), 0.0, 1.0)
	f = f * f * (3.0 - 2.0 * f)
	var r := []
	for k in range(1, a.size()):
		r.append(lerp(a[k], b[k], f))
	return r

func _act_now() -> Array:
	match state:
		ATTACK:
			return _eval(KEYS[atk], atk_t)
		ROAR:
			return _eval(KEYS.roar, st_t)
		STUN:
			# согнулся, мотает головой, руки на ушах (сами точки — в _arms, от головы)
			var w := clampf(st_t / 0.35, 0.0, 1.0) * clampf((DEAF_S - st_t) / 0.6, 0.0, 1.0)
			return [0.15 * w, 0.1 * w, (0.3 + 0.06 * sin(st_t * 2.1)) * w, 0.25 * sin(st_t * 1.7) * w, 0.1 * w,
				(0.3 + 0.2 * absf(sin(st_t * 2.6))) * w, L0, R0, w]
	return []

func _pose_body(dt: float) -> void:
	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	var q_t := 0.0
	if state == CHASE or (state == TRACK and hot > 0.0):
		q_t = clampf((vel.length() - 0.6) / 1.8, 0.0, 1.0)   # стоит/упёрся — не скачет на месте
	run_k = move_toward(run_k, q_t, dt * (2.5 if q_t > run_k else 3.5))
	var q := run_k
	var a := clampf(vel.dot(fwd) / vmax, 0.0, 1.0) * (1.0 - q)
	var sw := sin(ph * TAU)
	var breath := sin(t * 1.7) * 0.025
	act = _act_now()
	var o: Array = act if not act.is_empty() else [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	# голова: на добычу, на место шума или озирается
	var want := sin(t * 0.37 + rng.seed % 7) * 0.5 * (1.0 - a) * (1.0 - q)
	var lt: Variant = watch.global_position if watch and is_instance_valid(watch) else (noise_at if state == TRACK else null)
	if state == SEARCH:
		want = sin(st_t * 1.3) * 0.9
	elif lt != null:
		var lp: Vector3 = skel.global_transform.affine_inverse() * (lt as Vector3)
		want = clampf(atan2(lp.x, lp.z), -1.0, 1.0)
	look = lerpf(look, want, minf(1.0, dt * 3.0))
	var shake := sin(st_t * 9.0) * 0.35 * float(state == STUN) * float(act.size() > 8 and act[8] > 0.5)
	var gl := sin(ph * TAU)                          # галоп: спина сгибается и разгибается
	skel.set_bone_pose_rotation(B["Hips"], Quaternion(Basis(Vector3.UP, -0.09 * sw * a + o[3] * 0.25)
		* Basis(Vector3.RIGHT, 0.5 * q + (0.35 * reach + slope) * q + 0.05 * q * gl + o[0] - 0.25 * skid) * Basis(Vector3.BACK, 0.04 * sw * a)))
	_bone("Spine", 0.05 * a + breath * 0.5 + 0.22 * q + 0.06 * q * sin((ph + 0.25) * TAU) + o[1], 0.06 * sw * a + look * 0.15 + o[3] * 0.3)
	_bone("Chest", 0.13 * a + 0.06 + breath + 0.18 * q + o[2], 0.08 * sw * a + look * 0.2 + o[3] * 0.45, -0.03 * sw * a)
	_bone("Neck", -0.35 * q, look * 0.3)
	_bone("Head", 0.06 - 0.45 * q + o[4], look * 0.35 + shake)
	_bone("Jaw", 0.04 + absf(breath) * 0.5 + 0.12 * q + o[5])

# ---------------- ноги ----------------

## Шаг одной лапы: в воздухе — дуга к месту, куда тело придёт; на земле — стоит, а если тело уехало (занос) — волочится.
func _limb(f: Array, u: float, swf: float, cy: float, home: Vector3, lift: float, dmax: float, lead_max := INF) -> void:
	if u < swf:
		if not f[3]:
			f[3] = true
			f[2] = f[1]
		var s := u / swf
		var lead := vel * (cy * swf * (1.0 - s) + cy * (1.0 - swf) * 0.5)
		var land := home + lead.limit_length(lead_max)
		var from: Vector3 = f[2]
		var g := _ground(land.x, land.z, from.y)
		var e := s * s * (3.0 - 2.0 * s)
		var p: Vector3 = from.lerp(g[0], e)
		# дуга над землёй: и над самой высокой точкой между началом и концом
		var mid: float = maxf(_ground(p.x, p.z, p.y)[0].y, p.y)
		p.y = mid + lift * sin(PI * s) * clampf(from.distance_to(g[0]) / (0.3 * S), 0.2, 1.0)
		f[1] = p
		f[4] = (f[4] as Vector3).slerp(g[1], e)
	elif f[3]:
		# приземлилась — прижать точно к земле
		f[3] = false
		var g := _ground(f[1].x, f[1].z, f[1].y)
		f[1] = g[0]
		f[4] = g[1]
		_landed(g[0])
	else:
		var p: Vector3 = f[1]
		var d := Vector2(p.x - home.x, p.z - home.z)
		if d.length() > dmax:
			d = d.normalized() * dmax
			var g := _ground(home.x + d.x, home.z + d.y, p.y)
			f[1] = g[0]
			f[4] = g[1]

## Лапа встала на землю: на озере лёд под ним проламывается.
func _landed(p: Vector3) -> void:
	if crack_cd > 0.0 or state == WANDER or not terrain.in_lake(p.x, p.z):
		return
	crack_cd = 0.3
	_break(p, 0.9 * S)

func _legs(dt: float) -> void:
	var c := skel.global_position
	var q := run_k
	var gal := q > 0.5
	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	var spd := vel.length()
	var cy := lerpf(cyc / clampf(spd / vmax, 1.0, 1.6), RUN_T, q)
	var swf := RUN_SWING if gal else SWING
	var swinging := false
	var far := false
	for f in feet:
		var h := _foot_home(Vector3(c.x, 0, c.z), f[0])
		if Vector2(f[1].x - h.x, f[1].z - h.z).length() > 0.12 * S:
			far = true
		if f[3]:
			swinging = true
	if spd > 0.05 or far or swinging:
		ph += dt / cy
	var foff := [0.5, 0.62] if gal else [0.0, 0.5]
	for i in 2:
		var f: Array = feet[i]
		var home_p := _foot_home(Vector3(c.x, 0, c.z), f[0]) - fwd * 0.12 * S * q
		_limb(f, fposmod(ph + foff[i], 1.0), swf, cy, home_p, lerpf(LIFT, 0.28, q) * S, 1.05 * S)
	# руки: в беге опираются о землю кулаками, иначе висят (их место обновляем, чтобы встали сразу)
	for i in 2:
		var hd: Array = hands[i]
		var hh := _hand_home(c, hd[0])
		if q < 0.02:
			var g := _ground(hh.x, hh.z, hip_y - HIP_STAND * S)
			hd[1] = g[0]
			hd[2] = g[0]
			hd[3] = false
			hd[4] = g[1]
		else:
			_limb(hd, fposmod(ph + [0.0, 0.12][i], 1.0), RUN_SWING, cy, hh, 0.38 * S, 0.5 * S, 0.45 * S)
	# таз: над ногами, но так, чтобы обе доставали
	var base: float = (feet[0][1].y + feet[1][1].y) * 0.5
	if q > 0.0:
		# на четырёх: корпус по склону между местом рук и местом ног
		var hh0 := _hand_home(c, 1.0)
		var hh1 := _hand_home(c, -1.0)
		var hy: float = (_ground(hh0.x, hh0.z, hip_y - HIP_STAND * S)[0].y + _ground(hh1.x, hh1.z, hip_y - HIP_STAND * S)[0].y) * 0.5
		var fy: float = _ground(c.x, c.z, hip_y - HIP_STAND * S)[0].y
		var span := maxf(0.5 * S, Vector2(hh0.x + hh1.x - 2.0 * c.x, hh0.z + hh1.z - 2.0 * c.z).length() * 0.5)
		slope = lerpf(slope, clampf(atan2(fy - hy, span), -0.5, 0.6), minf(1.0, dt * 6.0))
		base = lerpf(base, fy, q)
	var a := clampf(vel.dot(fwd) / vmax, 0.0, 1.0) * (1.0 - q)
	var want: float = base + (ANKLE + lerpf(HIP_STAND, HIP_RUN - 0.3 * reach, q)) * S
	want += 0.025 * S * cos(ph * TAU * 2.0) * a - 0.04 * S * a + 0.05 * S * sin((ph + 0.1) * TAU) * q
	hip_y = lerpf(hip_y, want, minf(1.0, dt * 10.0))
	var lmax := (_len("Thigh.L", "Shin.L") + _len("Shin.L", "Foot.L") - 0.015) * S
	var b := Basis(Vector3.UP, yaw)
	for f in feet:
		if gal and f[3]:
			continue
		var hp: Vector3 = Vector3(c.x, 0, c.z) + b * Vector3(rest["Thigh.L"].x * f[0], 0, rest["Thigh.L"].z) * S
		var ank: Vector3 = f[1] + (f[4] as Vector3) * ANKLE * S
		var dh := Vector2(ank.x - hp.x, ank.z - hp.z).length()
		if dh < lmax:
			hip_y = minf(hip_y, ank.y + sqrt(lmax * lmax - dh * dh))
	skel.global_position.y = hip_y - rest["Thigh.L"].y * S
	var inv := skel.global_transform.affine_inverse()
	for f in feet:
		var n: String = "L" if f[0] > 0 else "R"
		var ank: Vector3 = inv * (f[1] + (f[4] as Vector3) * ANKLE * S)
		var nrm: Vector3 = (inv.basis * (f[4] as Vector3)).normalized()
		_ik(n, ank, nrm)

func _len(a: String, b: String) -> float:
	return (rest[b] - rest[a]).length()

## Двухзвенная нога: бедро → колено → лодыжка в точку a (оси скелета), колено вперёд, ступня по земле.
func _ik(n: String, a: Vector3, nrm: Vector3) -> void:
	var hips: Transform3D = skel.get_bone_global_pose(B["Hips"])
	var hip: Vector3 = hips * (rest["Thigh." + n] - rest["Hips"])
	var r1: Vector3 = rest["Shin." + n] - rest["Thigh." + n]
	var r2: Vector3 = rest["Foot." + n] - rest["Shin." + n]
	var qq := _two_bone(hip, a, r1, r2, Vector3(0.12 * (1.0 if n == "L" else -1.0), 0, 1).normalized())
	var qt: Quaternion = qq[0]
	var qs: Quaternion = qq[1]
	var qf := Quaternion(Vector3.UP, nrm)
	skel.set_bone_pose_rotation(B["Thigh." + n], hips.basis.get_rotation_quaternion().inverse() * qt)
	skel.set_bone_pose_rotation(B["Shin." + n], qt.inverse() * qs)
	skel.set_bone_pose_rotation(B["Foot." + n], qs.inverse() * qf)

## Два звена r1, r2 от точки root к точке a, сгиб в сторону pole: [поворот первого, поворот второго] (в осях скелета).
func _two_bone(root: Vector3, a: Vector3, r1: Vector3, r2: Vector3, pole: Vector3) -> Array:
	var l1 := r1.length()
	var l2 := r2.length()
	var d := a - root
	var dist := clampf(d.length(), absf(l1 - l2) + 0.02, l1 + l2 - 0.001)
	var dir := d.normalized()
	var pd := (pole - dir * pole.dot(dir)).normalized()
	var ca := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var mid := root + dir * ca * l1 + pd * sqrt(1.0 - ca * ca) * l1
	var qt := Quaternion(r1.normalized(), (mid - root).normalized())
	var qs := Quaternion((qt * r2).normalized(), (root + dir * dist - mid).normalized()) * qt
	return [qt, qs]

# ---------------- руки ----------------

## Рука: плечо → локоть → запястье в точку a (оси скелета), локоть в сторону pole; w — насколько перекрыть то, что было.
func _arm_ik(n: String, a: Vector3, pole: Vector3, w: float) -> void:
	if w <= 0.001:
		return
	var chest: Transform3D = skel.get_bone_global_pose(B["Chest"])
	var sh: Vector3 = chest * (rest["UpperArm." + n] - rest["Chest"])
	var r1: Vector3 = rest["ForeArm." + n] - rest["UpperArm." + n]
	var r2: Vector3 = rest["Hand." + n] - rest["ForeArm." + n]
	var qq := _two_bone(sh, a, r1, r2, pole)
	var qt: Quaternion = qq[0]
	var qs: Quaternion = qq[1]
	var iu := B["UpperArm." + n] as int
	var i_f := B["ForeArm." + n] as int
	var qu := chest.basis.get_rotation_quaternion().inverse() * qt
	var qf := qt.inverse() * qs
	skel.set_bone_pose_rotation(iu, skel.get_bone_pose_rotation(iu).slerp(qu, w))
	skel.set_bone_pose_rotation(i_f, skel.get_bone_pose_rotation(i_f).slerp(qf, w))

func _arms(_dt: float) -> void:
	var q := run_k
	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	var a := clampf(vel.dot(fwd) / vmax, 0.0, 1.0) * (1.0 - q)
	var sw := sin(ph * TAU)
	for k in [1.0, -1.0]:
		var n: String = "L" if k > 0 else "R"
		_bone("UpperArm." + n, 0.3 * sw * k * a - 0.08, 0, 0.1 * k)
		_bone("ForeArm." + n, -0.28 - 0.16 * sw * k * a)
		_bone("Hand." + n, 0.0)
	# бег на четырёх: кулаки на земле; не дотягивается — в следующем кадре наклонится ниже
	var lack := 0.0
	if q > 0.01:
		var inv := skel.global_transform.affine_inverse()
		var chest: Transform3D = skel.get_bone_global_pose(B["Chest"])
		var arm := _len("UpperArm.L", "ForeArm.L") + _len("ForeArm.L", "Hand.L")
		for hd in hands:
			var n: String = "L" if hd[0] > 0 else "R"
			var tg: Vector3 = inv * (hd[1] + (hd[4] as Vector3) * WRIST * S)
			if not hd[3]:
				# не дотянуться — кулак переставляется ближе к плечу (по земле)
				var sh0: Vector3 = chest * (rest["UpperArm." + n] - rest["Chest"])
				var v := sh0.y - tg.y
				var lim := arm * 0.97
				var d := Vector2(tg.x - sh0.x, tg.z - sh0.z)
				if v < lim and d.length() > sqrt(lim * lim - v * v):
					d = d.normalized() * sqrt(lim * lim - v * v) * 0.95
					var w: Vector3 = skel.global_transform * Vector3(sh0.x + d.x, tg.y, sh0.z + d.y)
					var g := _ground(w.x, w.z, (hd[1] as Vector3).y)
					hd[1] = g[0]
					hd[4] = g[1]
					tg = inv * (hd[1] + (hd[4] as Vector3) * WRIST * S)
			_arm_ik(n, tg, Vector3(0.35 * hd[0], 0, -1), q)
			if not hd[3]:
				var sh: Vector3 = chest * (rest["UpperArm." + n] - rest["Chest"])
				lack = maxf(lack, sh.distance_to(tg) - arm * 0.96)
				if log_on and q > 0.9:
					var err := skel.get_bone_global_pose(B["Hand." + n]).origin.distance_to(tg) * S
					if err > _hgap:
						_hgap = err
						_hinfo = "плечо %s цель %s длина до цели %.2f рука %.2f" % [sh.snapped(Vector3.ONE * 0.01), tg.snapped(Vector3.ONE * 0.01), sh.distance_to(tg), arm]
	reach = clampf(lerpf(reach, reach + lack, 0.35), 0.0, 0.55) if lack > 0.0 else move_toward(reach, 0.0, _dt * 0.4)
	var fist := q
	var fist_r := -1.0
	if not act.is_empty():
		var w: float = act[8]
		var tl: Vector3 = act[6]
		var tr: Vector3 = act[7]
		var pl := Vector3(0.8, -0.5, -0.4)
		if state == STUN:
			# ладони на уши
			var hx: Transform3D = skel.get_bone_global_pose(B["Head"])
			tl = hx * Vector3(0.3, 0.06, -0.14)
			tr = hx * Vector3(-0.3, 0.06, -0.14)
			pl = Vector3(1.0, -0.2, 0.3)
		if state == ATTACK:
			var aim := _aim()
			if aim != Vector3.INF:
				var hl: Vector3 = skel.global_transform.affine_inverse() * aim
				match atk:
					"swipe":
						tr = tr.lerp(hl, smoothstep(0.36, 0.52, atk_t) * (1.0 - smoothstep(0.62, 0.85, atk_t)))
					"slam":
						var k := smoothstep(0.9, 1.06, atk_t) * (1.0 - smoothstep(1.6, 2.0, atk_t))
						var g := Vector3(hl.x, hl.y - 0.3, hl.z)
						tl = tl.lerp(g + Vector3(0.22, 0, 0), k)
						tr = tr.lerp(g - Vector3(0.22, 0, 0), k)
					"grab":
						if held == null:
							tr = tr.lerp(hl, smoothstep(0.12, 0.38, atk_t))
		_arm_ik("L", tl, pl, w)
		_arm_ik("R", tr, Vector3(-pl.x, pl.y, pl.z), w)
		if state == ATTACK and atk == "slam":
			fist = maxf(fist, w)
		elif state == STUN:
			fist = 0.0
		if held:
			fist_r = 1.0
	# пальцы: в беге и в ударе сверху — кулак, держит героя — обхватывает
	for k in [1.0, -1.0]:
		var n: String = "L" if k > 0 else "R"
		for fg in FINGERS:
			var c1: float = (1.3 if fg == "Thumb" else 1.5) * (fist_r if k < 0 and fist_r >= 0.0 else fist)
			skel.set_bone_pose_rotation(B[fg + "1." + n], Quaternion(Vector3.BACK, -k * c1 * 0.8))
			skel.set_bone_pose_rotation(B[fg + "2." + n], Quaternion(Vector3.BACK, -k * c1 * 0.7))

# инерция меха: пружина от ускорения груди
func _fur(dt: float) -> void:
	var p := skel.global_transform * skel.get_bone_global_pose(B["Chest"]).origin
	if t < 0.2:
		cp0 = p
		cp1 = p
	var acc := (p - 2.0 * cp0 + cp1) / (dt * dt)
	cp1 = cp0
	cp0 = p
	acc = acc.limit_length(40.0)
	offv += (-90.0 * off - 9.0 * offv - acc * 0.6) * dt
	off += offv * dt
	off = off.limit_length(0.07 * S)
	var local := skel.global_transform.basis.inverse() * off
	for m in shells:
		m.set_shader_parameter("sway", local)
		m.set_shader_parameter("wind", 1.0)

## Слои ворса по расстоянию до камеры: вблизи все, дальше меньше (разницы не видно, а рисовать в разы дешевле).
var _shown := -1
static var cap := int(OS.get_environment("YETI_SHELLS")) if OS.get_environment("YETI_SHELLS") != "" else 99
func _lod() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var d := cam.global_position.distance_to(skel.global_position + Vector3(0, 1.2 * S, 0)) / S
	var n := mini(shells.size(), NEAR_SHELLS)
	if d > 8.0: n = mini(n, 6)
	if d > 18.0: n = mini(n, 4)
	if d > 40.0: n = mini(n, 2)
	n = mini(n, cap)
	if n == _shown:
		return
	_shown = n
	# цепочка: мех → слой 1 → … → слой n (у оставшихся слоёв толщина та же: layer = доля длины)
	var prev: Material = body.get_surface_override_material(0)
	for i in shells.size():
		var on := i < n
		var k := int(round(float(i + 1) * shells.size() / n)) - 1 if on else -1
		if on:
			prev.next_pass = shells[clampi(k, 0, shells.size() - 1)]
			prev = prev.next_pass
	prev.next_pass = null

# ---------------- звуки ----------------

func _say(kind: String, pitch: float) -> void:
	if Net.active and Net.is_host and not puppet:
		Net.send_event("mob_ysay", [kind, pitch])
	if kind == "growl":
		voice.stream = S_NEAR[ANGRY[rng.randi() % ANGRY.size()] - 1]
	elif kind == "roar":
		voice.stream = S_NEAR[rng.randi() % S_NEAR.size()]
	else:
		voice.stream = sound(kind)
	voice.pitch_scale = pitch * rng.randf_range(0.95, 1.05)
	voice.volume_db = {"growl": 5.0, "roar": 6.0, "huff": -2.0, "hit": 2.0, "thump": 4.0, "whoosh": -4.0}.get(kind, 0.0)
	voice.global_position = Vector3(skel.global_position.x, hip_y + 0.8 * S, skel.global_position.z)
	voice.play()

## Дыхание: бежит на четырёх — тяжёлое сопение по кругу и иногда рык 12; ходит — изредка ворчит (13–15).
func _breath(dt: float) -> void:
	var head := Vector3(skel.global_position.x, hip_y + 0.9 * S, skel.global_position.z)
	breath.global_position = head
	if voice.playing:
		voice.global_position = head
	var running := state == CHASE and run_k > 0.6 and vel.length() > 2.0
	if running:
		if breath.stream != S_RUN_LOOP or not breath.playing:
			breath.stream = S_RUN_LOOP
			breath.volume_db = -1.0
			breath.pitch_scale = 1.0
			breath.play(rng.randf() * 5.0)
		run12_t -= dt
		if run12_t <= 0.0:
			run12_t = rng.randf_range(3.0, 6.0)
			if not voice.playing:
				voice.stream = S_RUN12
				voice.volume_db = 0.0
				voice.pitch_scale = rng.randf_range(0.95, 1.05)
				voice.play()
		return
	if breath.stream == S_RUN_LOOP and breath.playing:
		breath.stop()
	walk_snd_t -= dt
	if walk_snd_t <= 0.0 and state in [WANDER, TRACK, SEARCH] and not breath.playing:
		walk_snd_t = rng.randf_range(5.0, 10.0)
		breath.stream = S_WALK[rng.randi() % S_WALK.size()]
		# крадётся на шум или ищет — ворчит еле слышно (пользователь: «тише»)
		breath.volume_db = -14.0 if state in [TRACK, SEARCH] else -5.0
		breath.pitch_scale = rng.randf_range(0.95, 1.05)
		breath.play()

## Звуки собираются кодом (как у оленя): рёв с горным эхом, рычание, выдох, удар о землю, свист руки.
static var _snds := {}
static func sound(kind: String) -> AudioStreamWAV:
	if _snds.has(kind):
		return _snds[kind]
	var rate := 22050
	var len_s: float = {"roar": 5.8, "growl": 1.6, "huff": 0.5, "hit": 0.4, "thump": 0.8, "whoosh": 0.4}[kind]
	var n := int(rate * len_s)
	var src := PackedFloat32Array()
	src.resize(n)
	var r := RandomNumberGenerator.new()
	r.seed = kind.hash()
	var ph := 0.0
	var lp := 0.0
	var lp2 := 0.0
	for i in n:
		var x := float(i) / rate
		var k := x / len_s
		var nz := r.randf_range(-1.0, 1.0)
		var v := 0.0
		match kind:
			"roar":
				pass
			"growl":
				var f0 := 46.0 + sin(x * 29.0) * 7.0 + sin(x * 6.0) * 5.0
				ph += f0 / rate
				lp = lerpf(lp, nz, 0.1)
				v = ((fmod(ph, 1.0) * 2.0 - 1.0) * 0.6 + lp * 1.8) * (0.6 + 0.4 * sin(x * TAU * 21.0)) * sin(PI * k)
			"huff":
				lp = lerpf(lp, nz, 0.25)
				v = lp * 2.2 * smoothstep(0.0, 0.08, k) * pow(1.0 - k, 2.0)
			"hit":
				ph += lerpf(120.0, 45.0, k) / rate
				lp = lerpf(lp, nz, 0.3)
				v = (sin(ph * TAU) * 0.9 + lp * 0.7) * exp(-k * 7.0)
			"thump":
				ph += lerpf(70.0, 28.0, k) / rate
				lp = lerpf(lp, nz, 0.15)
				v = (sin(ph * TAU) * 1.0 + lp * 1.4) * exp(-k * 5.0)
			"whoosh":
				var cf := lerpf(0.05, 0.35, sin(PI * k))
				lp = lerpf(lp, nz, cf)
				lp2 = lerpf(lp2, lp, 0.5)
				v = (lp - lp2) * 3.0 * sin(PI * k)
		src[i] = v
	var out := src
	if kind == "roar":
		out = _roar_voice(rate, n)
	elif kind == "growl":
		var f1 := _bp(src, rate, 300.0, 2.0)
		var f2 := _bp(src, rate, 700.0, 3.0)
		for i in n:
			out[i] = f1[i] + f2[i] * 0.6 + src[i] * 0.15
	var peak := 0.001
	for i in n:
		peak = maxf(peak, absf(out[i]))
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		data.encode_s16(i * 2, int(clampf(out[i] / peak * 0.92, -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	_snds[kind] = w
	return w

## Рёв между зверем и человеком (просьба пользователя: «как у Халка»): человеческий крик «Р-р-А-А-А-ргх»,
## опущенный вниз, с хрипом; под ним звериный рык октавой ниже; голос рвётся (перегруз); в конце горное эхо.
static func _roar_voice(rate: int, n: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n)
	var r := RandomNumberGenerator.new()
	r.seed = 7331
	var ml := 3.6                    # сам крик, дальше — эхо
	var ph := 0.0
	var ph2 := 0.0
	var rp := 0.0
	var nzl := 0.0
	var bd := 0.0
	var lpo := 0.0
	# форманты: [x1, x2, y1, y2] на каждую
	var st := [[0.0, 0.0, 0.0, 0.0], [0.0, 0.0, 0.0, 0.0], [0.0, 0.0, 0.0, 0.0]]
	var cf := [[0.0, 0.0, 0.0, 0.0], [0.0, 0.0, 0.0, 0.0], [0.0, 0.0, 0.0, 0.0]]   # b0, a1, a2 (b2 = −b0)
	var gains := [1.0, 0.85, 0.5]
	for i in n:
		var x := float(i) / rate
		if x >= ml:
			break
		var k := x / ml
		# «р-р» (0–0.35 с) → «А-А-А» → «ргх» в конце
		var open := smoothstep(0.08, 0.16, k) * (1.0 - 0.7 * smoothstep(0.7, 0.95, k))
		var growl := 1.0 - 0.6 * smoothstep(0.08, 0.2, k) + 0.7 * smoothstep(0.68, 0.9, k)
		var f0 := 72.0 + 70.0 * smoothstep(0.06, 0.25, k) + 12.0 * smoothstep(0.25, 0.6, k) - 85.0 * smoothstep(0.62, 1.0, k)
		f0 *= 1.0 + 0.025 * sin(x * TAU * 5.5) * smoothstep(0.2, 0.4, k) + r.randf_range(-0.02, 0.02)
		ph += f0 / rate
		ph2 += f0 * 0.5 / rate
		var fr := fmod(ph, 1.0)
		var fr2 := fmod(ph2, 1.0)
		# связки: острый импульс (как у человека) + звериный подголосок октавой ниже
		var pulse := pow(1.0 - fr, 3.0) - 0.25
		var sub := pow(1.0 - fr2, 2.0) - 0.33
		nzl = lerpf(nzl, r.randf_range(-1.0, 1.0), 0.5)
		var breath := nzl * (0.35 + 0.3 * (1.0 - fr))
		rp += (28.0 + r.randf_range(-6.0, 6.0)) / rate
		var rattle := 1.0 - 0.55 * growl * (0.5 + 0.5 * sin(rp * TAU))
		var src := (pulse * 1.0 + sub * 0.55 * growl + breath * 0.5) * rattle
		# гласная плывёт: закрытая «о» (большая пасть) ↔ открытая «а»
		if i % 32 == 0:
			var fs := [lerpf(380.0, 650.0, open), lerpf(720.0, 1080.0, open), lerpf(1950.0, 2200.0, open)]
			var qs := [4.0, 5.5, 7.0]
			for j in 3:
				var w0: float = TAU * fs[j] / rate
				var al: float = sin(w0) / (2.0 * qs[j])
				var a0: float = 1.0 + al
				cf[j] = [al / a0, -2.0 * cos(w0) / a0, (1.0 - al) / a0]
		var y := 0.0
		for j in 3:
			var c: Array = cf[j]
			var s4: Array = st[j]
			var yy: float = c[0] * src - c[0] * s4[1] - c[1] * s4[2] - c[2] * s4[3]
			s4[1] = s4[0]
			s4[0] = src
			s4[3] = s4[2]
			s4[2] = yy
			y += yy * gains[j]
		bd = lerpf(bd, src, 0.05)
		var env := smoothstep(0.0, 0.06, k) * (1.0 - smoothstep(0.82, 1.0, k))
		# голос рвётся: перегруз
		var v := tanh((y * 1.6 + bd * 0.6) * 2.2) * env
		lpo = lerpf(lpo, v, 0.55)
		out[i] = lpo
	# горное эхо
	for e in [[0.42, 0.32], [1.05, 0.2], [1.7, 0.1]]:
		var dl := int(e[0] * rate)
		for i in range(n - 1, dl - 1, -1):
			out[i] += out[i - dl] * e[1]
	return out

static func _bp(src: PackedFloat32Array, rate: float, f: float, q: float) -> PackedFloat32Array:
	var w0 := TAU * f / rate
	var al := sin(w0) / (2.0 * q)
	var a0 := 1.0 + al
	var b0 := al / a0
	var b2 := -al / a0
	var a1 := -2.0 * cos(w0) / a0
	var a2 := (1.0 - al) / a0
	var out := PackedFloat32Array()
	out.resize(src.size())
	var x1 := 0.0
	var x2 := 0.0
	var y1 := 0.0
	var y2 := 0.0
	for i in src.size():
		var x := src[i]
		var y := b0 * x + b2 * x2 - a1 * y1 - a2 * y2
		x2 = x1
		x1 = x
		y2 = y1
		y1 = y
		out[i] = y
	return out

# ---------------- проверка ----------------

func _log(dt: float) -> void:
	for f in feet:
		if f[3]:
			continue
		var n: String = "L" if f[0] > 0 else "R"
		var fp: Transform3D = skel.global_transform * skel.get_bone_global_pose(B["Foot." + n])
		# пятка и носок подошвы
		for o in [Vector3(0, -ANKLE, -0.08), Vector3(0, -ANKLE, 0.18)]:
			var s: Vector3 = fp * o
			var g: float = _ground(s.x, s.z, s.y)[0].y
			_pen = maxf(_pen, g - s.y)
			_gap = maxf(_gap, s.y - g)
	_log_t += dt
	if _log_t >= 1.0:
		_log_t = 0.0
		var nh := _near_hero()
		print("yeti %s %s%s скорость %.1f занос %.1f на четырёх %.1f  до героя %.0f м  подошва в земле до %.3f м, зазор до %.3f м" % [
			NAMES[state], atk, " (видит)" if seen else "", vel.length(), skid, run_k, _d2(nh.global_position) if nh else -1.0, _pen, _gap])
		if _hgap > 0.0:
			print("   кулак мимо земли на ", snappedf(_hgap, 0.01), " м: ", _hinfo)
		if false:
			var inv := skel.global_transform.affine_inverse()
			var chest: Transform3D = skel.get_bone_global_pose(B["Chest"])
			var sh: Vector3 = chest * (rest["UpperArm.L"] - rest["Chest"])
			var tg: Vector3 = inv * (hands[0][1] + (hands[0][4] as Vector3) * WRIST * S)
			print("   кулак не достаёт до земли на ", snappedf(_hgap, 0.01), " м; плечо ", sh.snapped(Vector3.ONE * 0.01), " цель ", tg.snapped(Vector3.ONE * 0.01), " в воздухе ", hands[0][3], " таз над землёй ", snappedf((hip_y - _ground(skel.global_position.x, skel.global_position.z, hip_y)[0].y) / S, 0.01))
		_hgap = 0.0
		_pen = 0.0
		_gap = 0.0
