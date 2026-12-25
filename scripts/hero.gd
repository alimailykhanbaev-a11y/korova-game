extends CharacterBody3D
## Герой: маленький, кругленький, цельное мягкое тело, длинные руки почти до земли,
## короткие ножки, большая мягкая голова с глазами-пуговицами (scripts/hero_head.gd).
## Прежнее ведро лежит в scripts/bucket_hat.gd — потом будет головным убором.

const Cfg := preload("res://scripts/settings.gd")
const Keys := preload("res://scripts/keys.gd")      # клавиши действий из настроек (решение 20.12.2026)
const Outfit := preload("res://scripts/outfit.gd")
const WALK := 4.2
const RUN := 6.8
const JUMP := 6.0
const GRAVITY := 17.0

# точки скелета — те же, что в tools/build_hero_body.gd
const BODY_ROOT := Vector3(0, 0.6, 0)
const SHOULDER := Vector3(0.315, 0.745, 0.0)
const HIP := Vector3(0.17, 0.34, 0.0)
const HAND := Vector3(0.737, 0.340, 0.0)    # запястье; дальше — кисть (hero_hand.gd)
const Hand := preload("res://scripts/hero_hand.gd")
const Head := preload("res://scripts/hero_head.gd")
const HeroHat := preload("res://scripts/hero_hat.gd")
const HEAD_Y := 0.77           # низ головы: утоплена в тело, шеи нет
const ARM_SEGS := 7             # точки физики
const ROOT_BONES := 3           # кости у плеча: при броске не растягиваются
const ARM_OUT := Vector2(0.43, 0.70)   # где рука при броске выходит из бока — мимо лица
const ARM_BONES := 12           # кости рукава: идут по плавной кривой, фаланг не видно
const HANG := [Vector2(0.66, -0.75), Vector2(0.50, -0.87), Vector2(0.28, -0.96), Vector2(0.10, -1), Vector2(0, -1), Vector2(0, -1), Vector2(0, -1)]   # лапша: из тела по скату бока, дальше свисает вниз
const TORSO_R := Vector3(0.415, 0.41, 0.39)   # бока для рук: рукав ложится на тело, а не тонет в нём
const EYE_Y := 1.3
const EYE_FP_DROP := 0.33      # от первого лица камера на уровне глаз головы (HEAD_Y + 0.635 * 0.31 ≈ 0.97), а не выше
enum { B_BODY, B_LEG_L, B_LEG_R }
const B_ARM0 := [3, 3 + ARM_BONES]   # первое звено левой и правой руки

var cam_yaw := 0.0
var cam_pitch := -0.32
var rig: Node3D
var spring: SpringArm3D
var camera: Camera3D

var model: Node3D
var skel: Skeleton3D
var head: Node3D
var head_look: Head

var walk_t := 0.0
var step_n := 0                # номер шага — когда меняется, топаем
var feet: AudioStreamPlayer
# шаги по земле и камню — записи Kenney «Impact Sounds», CC0
const SND_EARTH := [
	preload("res://assets/sounds/step_earth1.ogg"),
	preload("res://assets/sounds/step_earth2.ogg"),
	preload("res://assets/sounds/step_earth3.ogg"),
]
const SND_STONE := [
	preload("res://assets/sounds/step_rock1.ogg"),
	preload("res://assets/sounds/step_rock2.ogg"),
	preload("res://assets/sounds/step_rock3.ogg"),
	preload("res://assets/sounds/step_rock4.ogg"),
	preload("res://assets/sounds/step_rock5.ogg"),
]
const SND_SNOW := [
	preload("res://assets/sounds/step_snow1.ogg"), preload("res://assets/sounds/step_snow2.ogg"),
	preload("res://assets/sounds/step_snow3.ogg"), preload("res://assets/sounds/step_snow4.ogg"),
]
const SND_ICE := [
	preload("res://assets/sounds/step_ice1.ogg"), preload("res://assets/sounds/step_ice2.ogg"),
	preload("res://assets/sounds/step_ice3.ogg"), preload("res://assets/sounds/step_ice4.ogg"),
]
const SND_WOOD := [
	preload("res://assets/sounds/step_wood1.ogg"), preload("res://assets/sounds/step_wood2.ogg"),
	preload("res://assets/sounds/step_wood3.ogg"), preload("res://assets/sounds/step_wood4.ogg"),
]
const SND_SCRAPE := preload("res://assets/sounds/ice_scrape.ogg")
const SNOW_FROM := 385.0       # выше этой высоты под ногами снег
var t := 0.0
var squash := 0.0
var was_on_floor := true
## Управление героем. Пока открыта пауза (ui_paused, scripts/pause_menu.gd), выключено, что бы ни ставили другие.
var controls_enabled := true:
	get:
		return _controls and not ui_paused and not ui_book
	set(v):
		_controls = v
var _controls := true
var ui_paused := false
var ui_book := false           # открыты записки путника (scripts/hint_book.gd): мышь и клавиши у книжки
var first_person := true
# ---------- тестовые штуки (только для разработчика) ----------
# OS.is_debug_build(): true при запуске из Godot, false в выпускной сборке.
var dev_tools := OS.is_debug_build()
# не наш герой (бот, позже — другой игрок): без камеры и клавиш, голова видна всегда
var remote := false
var puppet := false            # чужой игрок по сети: двигается по сообщениям, а не по клавишам (scripts/net_game.gd)
signal remote_hit(kind: String, v: Vector3, a: float)   # puppet: по нему ударили — сообщить хозяину
## Слой 9 — тела друзей по сети: в них упирается только свой герой, лучи (стены, земля, ледорубы) их не видят.
const FRIEND_LAYER := 256
const NO_FRIENDS := 0xFFFFFFFF ^ FRIEND_LAYER
var net_id := 0                # чей это герой (id пира)
var net_pos := Vector3.ZERO
var net_vel := Vector3.ZERO
var net_my := 0.0
var net_floor := true
var net_n := Vector3.UP
var net_seen := false
var net_help := 0              # кого поднимает (id пира)
var _net_limp := false
var _net_grip := 0
var jacket := Color(0.93, 0.42, 0.20)
var jacket_trim := Color(0.78, 0.31, 0.14)
var skin_color := Color(0.73, 0.64, 0.90)   # кожа: голова и кисти
var jacket_kind := 0           # куртка, глаза, рот — номера из outfit.gd
var eyes_kind := 0
var mouth_kind := 0
var hat_kind := 0              # что на голове (outfit.gd HATS, scripts/hero_hat.gd)
var hat: Node3D
var body_mi: MeshInstance3D
var body_shade: MeshInstance3D
var body_att: Node3D
var jacket_bits: Node3D        # молния, пуговицы, колокольчик
var skin_mats := []            # материалы кожи: голова и кисти
var steps_k := 1.0             # громкость шагов
var in_scene := false          # идёт сценка: героя никто не трогает
var pace := 1.0                # множитель скорости (сценки: плавно трогается и останавливается)
var face_yaw := INF            # сценки: куда повёрнуто тело, даже если идёт в другую сторону
var face_speed := 6.0
var act := {}                  # сценки: какую позу принять {канал: цель}; лицо не меняется — его выбирает игрок
var act_w := 9.0               # резкость движений
var _act_x := {}               # где канал сейчас и его скорость
var _act_v := {}
## Каналы: lean — наклон (> 0 назад), side — вбок, crouch — присел, hy/hp/hr — голова: вбок, вверх, набок,
## arms — руки вверх и в стороны, fwd — руки перед собой, stance — одна нога назад.
const ACTS := ["lean", "side", "crouch", "hy", "hp", "hr", "arms", "fwd", "stance"]

## Внешний вид игрока. Будущие скины добавлять сюда: сценки одевают своих актёров через skin() → wear().
func skin() -> Dictionary:
	return {"jacket": jacket, "jacket_trim": jacket_trim, "skin_color": skin_color, "jacket_kind": jacket_kind, "eyes_kind": eyes_kind, "mouth_kind": mouth_kind, "hat_kind": hat_kind}

## Сменить цвет кожи сразу (лобби).
func set_skin(c: Color) -> void:
	skin_color = c
	for m: StandardMaterial3D in skin_mats:
		m.albedo_color = c
	if body_mi and body_mi.material_override:
		(body_mi.material_override as ShaderMaterial).set_shader_parameter("skin_c", c)
	head_look.tone(c)

## Надеть (до появления в мире).
func wear(d: Dictionary) -> void:
	for k in d:
		set(k, d[k])
var jump_once := false
var flying := false
const FLY_SPEED := 22.0        # обычный полёт
const FLY_FAST := 90.0         # с Shift
var auto_walk := false          # для скриншотов/видео: идёт вперёд сам
var auto_run := false
var auto_yaw := INF
var auto_jump_every := 0.0
# руки-шланги: точки цепочки в мире
var arm_pts := [PackedVector3Array(), PackedVector3Array()]
var arm_prev := [PackedVector3Array(), PackedVector3Array()]
var arm_ready := false
var shoulder_prev := [Vector3.ZERO, Vector3.ZERO]
var seg_len := 0.0
var bone_len := 0.0
var hv_smooth := Vector3.ZERO   # сглаженная скорость, чтобы руки не дёргались при остановке
var auto_stop_at := 0.0
var auto_run_after := 0.0
# сглаженные углы для анимации
var a_leg := Vector2.ZERO
var a_body := Vector3.ZERO

var _outline := StandardMaterial3D.new()
var brazier: Node3D            # жаровня (scripts/brazier.gd) — одна на всех, может быть у другого игрока
var survival: Node             # тепло и инвентарь этого игрока (scripts/survival.gd)
var snow_make := -1.0          # лепит снежок: 0…1 (−1 — нет; scripts/snowballs.gd)
var hold_item := ""            # что держит в руках (выбрано в инвентаре): "", "brazier", "fuel"
var selfie := false            # фотоаппарат в режиме селфи: рука вытянута, объектив к лицу (друзьям — через net_items.gd)
var boombox_on := false        # бумбокс в руке играет (свой — из инвентаря, у куклы — через net_items.gd)
var boombox_worn := false      # в инвентаре есть включённый бумбокс: не в руке — висит на спине и играет (20.12.2026)
var hold_xf := Transform3D()   # где предмет в руках (между ладонями)
var holding := false           # сейчас держит предмет (ледорубы спрятаны)
var held_sticks: Node3D        # вязанка топлива в руках
var held_berry: Node3D
const HOLD_FUEL := Vector3(0.47, -0.02, -0.38)  # ветки — сбоку у пояса
const HOLD_AT := Vector3(0.41, 0.08, -0.45)  # где правая рука держит предмет (относительно тела)
# от первого лица — относительно глаз: рука с предметом чуть видна снизу справа и не скачет на бегу
const HOLD_FP := {"brazier": Vector3(0.33, -0.31, -0.66), "fuel": Vector3(0.36, -0.40, -0.62), "berry": Vector3(0.34, -0.34, -0.62),
	"jerky": Vector3(0.34, -0.36, -0.62), "thermos": Vector3(0.34, -0.38, -0.64), "chocolate": Vector3(0.34, -0.36, -0.62), "pepper": Vector3(0.34, -0.34, -0.62),
	"icicle": Vector3(0.34, -0.36, -0.64), "icicle_lit": Vector3(0.34, -0.36, -0.64), "dragonpepper": Vector3(0.34, -0.34, -0.62), "marshmallow": Vector3(0.34, -0.38, -0.64),
	"jelly": Vector3(0.34, -0.36, -0.62), "pickaxe": Vector3(0.36, -0.38, -0.66),
	"ember": Vector3(0.34, -0.35, -0.62), "mittens": Vector3(0.34, -0.36, -0.62), "compass": Vector3(0.30, -0.36, -0.58), "cloud": Vector3(0.34, -0.40, -0.66),
	"bird": Vector3(0.30, -0.37, -0.60)}
var haste := 1.0               # шоколад: быстрее ходит и бегает
var tire := 1.0                # и медленнее устаёт на стене (множитель трат сил)
var leap := 1.0                # желе: прыгает выше (множитель скорости прыжка)
var cold_slow := 1.0           # холодно — идёт медленнее (1 — нормально)
var no_axes := false           # лобби: ледорубы убраны, руки не бросаются
var arms_frozen := false       # замёрз — руки не бросаются
var knock_vis := 0.0            # сбит пингвином/лавиной: показываем отброс (корпус назад, руки вверх, звёздочки); ставят и у кукол по сети
var _knock_ret := 0.0
var knock_t := 0.0             # сбит лавиной: несёт, управление не слушается
var wind_push := Vector3.ZERO   # порыв ветра на Крутых скалах сносит с такой скоростью (ставит wind_gust.gd)
var shake := 0.0               # тряска камеры (лавина рядом)

# ---------- здоровье ----------
signal hurt(dmg: float)
signal died
const HP_MAX := 100.0
# само здоровье не восстанавливается — только едой (решение 30.11.2026)
const EAT_S := 1.7             # сколько длится одна ягода
const EAT_BITE := 0.36         # когда ягода попадает в рот (доля от EAT_S)
var eat_t := 0.0               # > 0 — ест
var eat_id := "berry"          # что именно
var hold_k := 0.0               # 0 — правая рука висит, 1 — держит предмет (плавно)
var hold_last := ""             # что держала последним — чтобы плавно опустить
var hold_fp := false
const HOLD_S := 0.22            # за сколько рука поднимает предмет
var hold_off := Vector3.ZERO   # место предмета: плавно при смене предмета
var eat_hand := 0.0            # 0 — рука внизу, 1 — у рта
var eat_lean := 0.0            # наклон тела (меньше нуля — вперёд)
var carry_tilt := 0.0          # бумбокс в правой руке — корпус чуть клонится влево, как с тяжёлым ведром
var eat_head := 0.0            # наклон головы
var eat_chew := 0.0            # жуёт: −1…1
var eat_bitten := true         # ягода уже во рту
var eat_berry: Node3D          # ягодка в пальцах
var eat_drops: CPUParticles3D  # капли сока
var hp := HP_MAX
var dead := false
var since_hit := 99.0
var hit_shake := 0.0

## Удар монстра: урон, отброс, тряска камеры. ХП кончились — died.
func take_hit(dmg: float, push: Vector3) -> void:
	if puppet:
		remote_hit.emit("hit", push, dmg)     # удар по чужому герою: решает его хозяин (net_game.gd)
		return
	if dead or in_scene or safe_t > 0.0:
		return
	stop_emote()
	hp = maxf(0.0, hp - dmg)
	since_hit = 0.0
	if trap_id < 0:
		knock(push, 0.55)
	hit_shake = 1.0
	hurt.emit(dmg)
	if hp <= 0.0:
		faint()

# ---------- без сознания и оглушение ----------
## Здоровье кончилось — не смерть сразу: лежит без сознания, друг может поднять (считает main.gd).
## downed — лежит, dead при этом тоже true (ничего не может, звери не трогают); умер — downed снова false.
const DOWN_S := 90.0           # сколько ждёт помощи
const HELP_R := 2.0            # с какого расстояния поднимают
const HELP_S := 4.0            # сколько держать E
const HELP_HP := 30.0          # с каким здоровьем встаёт
var nick := "Игрок"
var downed := false
var down_left := 0.0
var help_k := 0.0              # насколько подняли: 0…1
var helping: CharacterBody3D   # кого поднимает сам
var help_target: CharacterBody3D   # кого можно поднять (подсказка; задаёт main.gd)
var safe_t := 0.0              # только встал — его не бьют
var gone_t := 0.0              # сколько прошло после смерти
var died_at := 0               # в какой локации погиб: оживёт только у костра следующей

func faint() -> void:
	if dead:
		return
	hp = 0.0
	dead = true
	downed = true
	down_left = DOWN_S
	help_k = 0.0
	stun_t = 0.0
	_go_limp()
	died.emit()

func get_up(new_hp: float) -> void:
	hp = new_hp
	dead = false
	downed = false
	safe_t = 3.0
	since_hit = 99.0
	stun_cd = STUN_CD

## Удар друга или брошенная вещь: обмяк и лежит, всё видит, но не двигается.
const STUN_S := 3.5
const STUN_CD := 2.0           # встал — столько не оглушить снова
signal stunned
var stun_t := 0.0
var stun_cd := 0.0
func stun(dir: Vector3) -> void:
	if puppet:
		remote_hit.emit("stun", dir, 0.0)
		return
	if dead or in_scene or stun_t > 0.0 or stun_cd > 0.0 or flying:
		return
	var off := anchor_n * 2.2 if grip == G_HANG or grip == G_PULL else Vector3.ZERO
	if not ladder.is_empty():
		off = ladder.out * 2.2
	stun_t = STUN_S
	hit_shake = 1.0
	_go_limp()
	var d := Vector3(dir.x, 0, dir.z)
	velocity = (d.normalized() * 3.4 if d.length() > 0.05 else Vector3.ZERO) + off + Vector3(0, 2.6, 0)
	_limp_kick = true
	stunned.emit()

## Тело не слушается: лежит без сознания, оглушён или ещё встаёт.
func limp() -> bool:
	return dead or stun_t > 0.0 or lie_k > 0.0 or carried_by != 0 or asleep

var asleep := false            # спит в заставке (scripts/intro.gd): лежит, пока флаг стоит
var lie_k := 0.0               # 0 — стоит, 1 — лежит
var lie_t := 0.0
var lie_yaw := 0.0
var lie_n := Vector3.UP
var roll := Basis()            # как перевернулся, пока катился
var rolling := 0.0             # катится ли: 0…1
var stars: Node3D

func _go_limp() -> void:
	stop_emote(puppet)
	if lie_k <= 0.0:
		lie_yaw = model.rotation.y
		lie_n = Vector3.UP
		roll = Basis()
	lie_t = 0.0
	grip = G_NONE
	strike_at = null
	want_throw = false
	throw_buffer = 0.0
	ladder = {}
	ladder_cd = 0.6
	charge = -1.0
	toss_t = 0.0
	eat_t = 0.0
	helping = null
	floor_snap_length = 0.12
	_limp_on = false
	_limp_rest = 0.0
	_limp_slow = 0.0

## Тело без сил: падает, скользит и катится со склона.
## Как в жизни: шлёпнулся — удар гасит часть хода; снег держит вялое тело, оно тормозит и встаёт;
## вверх по склону не взлетает — тяжесть и трение сразу гасят ход, дальше катится только вниз.
const LIMP_MAX := 9.0
const LIMP_MU := 0.45          # трение вялого тела о снег: круче ~24° катится вниз
const LIMP_MU_REST := 0.9      # лёг или долго ползёт медленно — увяз в снегу: держится до ~42°
const LIMP_MU_ICE := 0.1       # лёд и ледяные горки: скользит, но на ровном останавливается
const LIMP_PLOW := 0.06        # чем быстрее катится, тем сильнее загребает снег
const LIMP_LAND_KEEP := 0.55   # шлёпнулся с высоты — столько хода вдоль земли остаётся
const LIMP_AIR_DRAG := 0.15
var _limp_tv := Vector3.ZERO   # ход вдоль земли, заданный в прошлый кадр
var _limp_on := false          # прошлый кадр лежал на земле
var _limp_fall := 0.0          # с какой скоростью падал (для шлепка)
var _limp_air := Vector3.ZERO  # скорость в воздухе перед шлепком
var _limp_kick := false        # только что толкнули (knock, stun, бросок): этот кадр — уже полёт
var _limp_rest := 0.0          # сколько уже почти не движется
var _limp_slow := 0.0          # сколько уже катится медленно
var _stun_hold := 0.0          # сколько оглушение уже держится сверх срока, пока катится (на всякий случай не дольше 10 с)

func _limp_move(delta: float) -> void:
	floor_stop_on_slope = false
	if in_water and global_position.y < water_y - 0.1:
		velocity.y = lerpf(velocity.y, clampf((water_y - 0.75 - global_position.y) * 4.0, -2.0, 3.0), minf(1.0, 8.0 * delta))
		velocity.x *= exp(-1.5 * delta)
		velocity.z *= exp(-1.5 * delta)
		_limp_on = false
		_limp_fall = 0.0
	else:
		var n := get_floor_normal()
		var pre := velocity
		if not is_on_floor() or _limp_kick:
			# в воздухе (или только что толкнули — удар, оглушение, бросок): летит по дуге, воздух чуть тормозит
			_limp_kick = false
			velocity.y -= GRAVITY * delta
			var k := exp(-LIMP_AIR_DRAG * delta)
			velocity.x *= k
			velocity.z *= k
			_limp_fall = maxf(_limp_fall, -velocity.y)
			_limp_air = velocity
			_limp_on = false
			_limp_rest = 0.0
		else:
			var base := Vector3.ZERO
			if _limp_on and not is_on_wall():
				# катится дальше: свой ход вдоль земли, повёрнутый по новому склону (move_and_slide на кочках его недодаёт)
				base = _limp_tv.slide(n)
				if base.length() > 0.001:
					base = base.normalized() * _limp_tv.length()
			elif _limp_on:
				# упёрся в стенку или камень: берём, что осталось после столкновения, но не больше, чем было
				var ph := pre + n * 0.4            # без прижима к земле: он тянет вбок в гору и на малой скорости разворачивает тело
				var tg := Vector3(ph.x, -(n.x * ph.x + n.z * ph.z) / n.y, ph.z)
				if tg.length() > 0.001:
					base = tg.normalized() * minf(_limp_tv.length(), tg.length())
			else:
				# шлёпнулся: удар о землю съедает ход поперёк склона и часть хода вдоль
				base = (_limp_air if _limp_fall > 0.0 else pre).slide(n) * (LIMP_LAND_KEEP if _limp_fall > 3.0 else 1.0)
			_limp_on = true
			_limp_fall = 0.0
			var icy: bool = _floor_slick() > 0.5 or (terrain != null and terrain.slide_k(global_position.x, global_position.z) >= 0.3)
			var v := base + Vector3(0, -GRAVITY, 0).slide(n) * delta
			_limp_rest = _limp_rest + delta if v.length() < 0.3 else 0.0      # увязает, только когда уже лежит на месте (в верхней точке отлёта не застревает)
			_limp_slow = _limp_slow + delta if v.length() < 2.5 else 0.0      # долго ползёт медленно — цепляется за снег и встаёт
			var dig := maxf(clampf((_limp_rest - 0.2) / 0.8, 0.0, 1.0), clampf((_limp_slow - 1.5) / 1.5, 0.0, 1.0))
			var mu := LIMP_MU_ICE if icy else lerpf(LIMP_MU, LIMP_MU_REST, dig)
			v = v.move_toward(Vector3.ZERO, (mu * GRAVITY * n.y + (0.0 if icy else LIMP_PLOW * v.length_squared())) * delta)
			v = v.limit_length(LIMP_MAX)
			_limp_tv = v
			velocity = v - n * 0.4
	var y0 := global_position.y
	move_and_slide()
	_track_fall(y0, delta)

func _limp_pose(d: float) -> void:
	var down := dead or stun_t > 0.0 or carried_by != 0 or asleep
	lie_t += d
	var floor_on := _floor()
	lie_k = move_toward(lie_k, 1.0 if down else 0.0, d / (0.55 if down else 0.8))
	var e := lie_k * lie_k if down else smoothstep(0.0, 1.0, lie_k)
	lie_n = lie_n.lerp(_fnormal() if floor_on else Vector3.UP, 1.0 - exp(-8.0 * d)).normalized()
	# катится: переворачивается через себя по ходу движения
	var v := velocity
	var sp := v.length()
	var fast := down and sp > 2.2 and lie_k > 0.5 and not in_water
	rolling = move_toward(rolling, 1.0 if fast else 0.0, d * 4.0)
	if fast:
		var axis := Vector3.UP.cross(Vector3(v.x, 0, v.z))
		if axis.length() > 0.4:
			roll = Basis(axis.normalized(), minf(sp / 0.55, 9.0) * d) * roll
	else:
		roll = Basis(roll.get_rotation_quaternion().slerp(Quaternion.IDENTITY, 1.0 - exp(-5.0 * d)))
	roll = roll.orthonormalized()
	# лёгкий отскок, когда шлёпнулся
	var bump := exp(-lie_t * 5.0) * sin(lie_t * 17.0) * 0.12 * e if down else 0.0
	var slope := Basis(Quaternion(Vector3.UP, lie_n))
	var b := Basis(Quaternion.IDENTITY.slerp(slope.get_rotation_quaternion(), e)) * Basis(Vector3.UP, lie_yaw) * Basis(Vector3.RIGHT, e * (-0.12 if carried_by != 0 else PI * 0.5) - bump)
	b = roll * b
	# вырывается из чужих рук: извивается, подпрыгивает и брыкается, пока жмут пробел
	struggle_t = maxf(0.0, struggle_t - d)
	struggle_k = move_toward(struggle_k, 1.0 if struggle_t > 0.0 and carried_by != 0 else 0.0, d * 8.0)
	struggle_hit = maxf(0.0, struggle_hit - d)
	var hit := sin(PI * struggle_hit / STRUGGLE_HIT_S) if struggle_hit > 0.0 else 0.0
	# резкие перекладки с задержкой в крайних точках; с каждым нажатием сильнее
	var wig := clampf(sin(t * 20.0) * 1.8, -1.0, 1.0) * struggle_k
	var power := 1.25 if struggle_n >= 2 else 1.0
	struggle_wig = wig
	b = b * Basis(Vector3.UP, 0.3 * sin(t * 11.0) * struggle_k) * Basis(Vector3.BACK, (0.35 + 0.15 * hit) * power * wig) * Basis(Vector3.RIGHT, -0.25 * struggle_k)
	var c := Vector3(0, lerpf(0.6, lerpf(TORSO_R.z - 0.02, 0.55, rolling), e) + absf(bump) * 0.4 + (0.14 * absf(wig) + 0.06 * hit) * power, 0)
	c += Basis(Vector3.UP, lie_yaw) * Vector3(0, 0, -0.12 * struggle_k)   # чуть от несущего, чтобы ноги не входили в него
	var breathe := 1.0 + sin(t * 1.5) * 0.022 * e
	model.transform = Transform3D(b.scaled_local(Vector3(1.0, 1.0, breathe)), c - b * Vector3(0, 0.6, 0))
	# ножки и голова обмякли; катится — болтаются
	var sw := sin(t * 13.0) * rolling * 0.5
	a_leg.x = lerpf(a_leg.x, sw - 0.05 * e, minf(1.0, d * 9.0))
	a_leg.y = lerpf(a_leg.y, -sw + 0.10 * e, minf(1.0, d * 9.0))
	a_body = a_body.lerp(Vector3.ZERO, minf(1.0, d * 9.0))
	eat_lean = 0.0
	eat_head = 0.0
	eat_chew = 0.0
	eat_hand = 0.0
	skel.set_bone_pose_rotation(B_LEG_L, _rot(a_leg.x + 0.7 * wig, -0.20 * e))
	skel.set_bone_pose_rotation(B_LEG_R, _rot(a_leg.y - 0.7 * wig, 0.20 * e))
	skel.set_bone_pose_rotation(B_BODY, _rot(a_body.x, a_body.z))
	skel.set_bone_pose_position(B_BODY, BODY_ROOT)
	head.rotation = head.rotation.lerp(Vector3(0.16 + sw * 0.3, 0.0, 0.20 + sw * 0.4) * e if carried_by == 0 else Vector3(0.45, 0.0, 0.12) * e, minf(1.0, d * 8.0))
	if struggle_k > 0.0:
		head.rotation = head.rotation.lerp(Vector3(0.1, 0.35 * sin(t * 11.0), -0.25 * wig), struggle_k)
	head.scale = Vector3.ONE
	head_look.face("sleep" if dead or asleep else ("dizzy" if stun_t > 0.0 else ("focus" if struggle_k > 0.3 else "smile")))   # focus — натужное лицо
	head_look.set_spell("sleep" if dead or asleep else ("dizzy" if stun_t > 0.0 else ""))
	head_look.spin(d)
	if stun_t > 0.0 and stars == null:
		stars = preload("res://scripts/stun_stars.gd").new()
		add_child(stars)
		stars.setup(head, _outline)
	if stars:
		stars.on = stun_t > 0.0
	hit_shake = maxf(0.0, hit_shake - d * 2.2)
	rig.position = Vector3(0, EYE_Y, 0)
	if first_person:
		rig.position += Basis(Vector3.UP, cam_yaw) * Vector3(0, 0, -0.3) + Vector3(0, -EYE_FP_DROP, 0)
	camera.rotation = Vector3(0, 0, 0.05 * wig)      # несомого трясёт вместе с телом
	rig.position.y += 0.03 * absf(wig)
	if not down and lie_k <= 0.0:
		_stand()
	_simulate_arms(d, 0.0, 0.0)
	if carried_by != 0:
		for a in axes:
			a.visible = false          # пока несут — ледорубов нет

## Снова на ногах.
func _stand() -> void:
	lie_k = 0.0
	rolling = 0.0
	roll = Basis()
	model.transform = Transform3D(Basis(Vector3.UP, lie_yaw), Vector3.ZERO)
	head.rotation = Vector3.ZERO
	head_look.set_spell("")
	head_look.face("smile")
	if stars:
		stars.on = false
	floor_snap_length = 0.6
	if lie_t > 0.0 and not remote and first_person:
		cam_yaw = lie_yaw

## Съесть: прибавить здоровья. false — ещё жуёт прошлое.
func eat(heal: float, id := "berry") -> bool:
	if dead or eat_t > 0.0:
		return false
	eat_t = EAT_S
	eat_id = id
	eat_bitten = false
	hp = minf(HP_MAX, hp + heal)
	return true

## Ожить с полным здоровьем (после смерти или сна).
func heal_full() -> void:
	hp = HP_MAX
	dead = false
	downed = false
	stun_t = 0.0
	since_hit = 99.0
	if lie_k > 0.0:
		_stand()

# ---------- урон от падения ----------
signal fell(height: float, dmg: float)
const FALL_SAFE := 10.0        # с такой высоты (м) падение не ощущается
const FALL_DEADLY := 35.0      # с такой — насмерть даже с полным здоровьем
const FALL_CAUSE := "Ты разбился, упав с высоты…"
var fall_h := 0.0              # сколько метров уже пролетел вниз
var _fall_last := Vector3.INF  # где был в конце прошлого кадра (телепорт — не падение)

static func fall_damage(h: float) -> float:
	return maxf(0.0, (h - FALL_SAFE) / (FALL_DEADLY - FALL_SAFE) * HP_MAX)

## После каждого move_and_slide: считает пролёт вниз, на земле — удар.
## Скользит по крутому склону — метры идут слабее, чем в воздухе.
func _track_fall(y0: float, delta: float) -> void:
	soft_t = maxf(0.0, soft_t - delta)
	var dy := global_position.y - y0
	if in_water and global_position.y < water_y - 0.1:
		fall_h = 0.0           # вода смягчает
	elif is_on_floor() or (fall_h > FALL_SAFE and dy > -0.5 * delta):
		_land_fall()           # встал (или застрял между скал)
	elif dy >= 0.0:
		fall_h = 0.0
	else:
		var k := 1.0
		if is_on_wall():
			k = 1.0 - clampf(get_wall_normal().y, 0.0, 1.0)
		fall_h -= dy * k
	_fall_last = global_position

func _land_fall() -> void:
	var h := fall_h
	fall_h = 0.0
	var dmg := fall_damage(h)
	if soft_t > 0.0 and h < FALL_DEADLY * 0.5:
		dmg = minf(dmg, maxf(hp - 1.0, 0.0))     # брошенный другом не разбивается насмерть с малой высоты
	soft_t = 0.0
	if dmg < 1.0 or dead or remote:
		return
	if cloud_safe:
		_cloud_catch()         # облачко нырнуло под ноги — мягко
		return
	if dmg >= hp:
		death_cause = FALL_CAUSE
	_footstep(3.0)
	take_hit(dmg, Vector3.ZERO)
	fell.emit(h, dmg)

## Удар: отбросить и ненадолго лишить управления (лавина).
func knock(v: Vector3, time: float, stun_s := 0.0) -> void:
	if puppet:
		knock_vis = 1.0
		remote_hit.emit("knock", v, time + stun_s * 100.0)    # оглушение едет в том же числе (net_game.gd разбирает)
		return
	fall_h = 0.0
	grip = G_NONE
	velocity = v
	_limp_kick = true
	knock_t = time
	knock_vis = 1.0
	squash = 1.0
	if stun_s > 0.0 and not dead and not in_scene:         # как оглушение от брошенного: обмяк, лежит, потом встаёт
		stun_t = maxf(stun_t, stun_s)
		_go_limp()
		hit_shake = 1.0
		ice_slip = 8.0                                     # на горке скользит вниз, пока не остановится
		stunned.emit()

# ---------- друг на руках (E — взять, Q — бросить, пробел — вырваться) ----------
## Кто несёт — свой герой (carrying — кукла друга на руках). Кого несут — его хозяин решает сам:
## свой герой (carried_by — id несущего, carried_node — кукла несущего) идёт за руками несущего,
## остальным он виден по полю состояния (у куклы carried_by приходит из сети, net_game.gd).
const CARRY_ITEM := "@friend"
const CARRY_R := 1.8           # с какого расстояния берут на руки
const CARRY_SLOW := 0.6        # с другом на руках идёшь медленнее
const CARRY_RISE_MAX := 0.5                  # на склоне друга поднимает не выше этого над ногами несущего
const CARRY_CLEAR := 0.25                     # минимум просвета между ступнями друга и землёй
const CARRY_OFF := Vector3(0, 0.28, -0.85)   # где корни тела друга относительно несущего (поперёк рук)
const CARRY_TAP_S := 0.3       # E короче — взять на руки, длиннее — поднимать (оживлять)
const CARRY_THROW_V := Vector2(4.0, 15.0)    # скорость броска: от лёгкого до полного заряда
signal carry_ask(target: CharacterBody3D)                       # хочу взять друга (net_game.gd шлёт запрос)
signal carry_let(target: CharacterBody3D, pos: Vector3, vel: Vector3)   # отпустил/бросил друга
signal carry_free(carrier_id: int)                              # меня несли, я вырвался
var carrying: CharacterBody3D       # кого несу (кукла)
var dbg_cam_off := 0.0               # только для проверок (--mpside): смещение камеры несомого
var net_carry := false              # у куклы: этот игрок несёт друга (приходит по сети)
var carry_pool := {}                # куклы друзей (net_game.gd: puppets)
var thrown_air := false             # брошен и ещё летит (после приземления — THROWN_LIE_S без сознания)
var thrown_t := 0.0
const THROWN_LIE_S := 2.5
var carried_by := 0                 # кто меня несёт (id пира); 0 — никто
var carried_node: CharacterBody3D   # кукла несущего
const STRUGGLE_N := 3                # сколько раз нажать пробел, чтобы вырваться из рук
const STRUGGLE_S := 0.8              # сколько ещё брыкается после нажатия
var struggle_n := 0                  # сколько раз уже нажал
var struggle_t := 0.0                # сколько ещё брыкаться (по сети: видят друзья)
var struggle_k := 0.0                # сила брыкания 0…1 (плавно)
const STRUGGLE_HIT_S := 0.15         # резкий толчок сразу после нажатия
var struggle_hit := 0.0              # остаток толчка
var struggle_wig := 0.0              # куда сейчас дёрнулся: −1…1 (тело, руки несущего, камеры)
var carry_node: CharacterBody3D     # у куклы несущего: кукла его друга на руках (net_game.gd связывает)
var carry_wait := 0.0               # ждём ответа на запрос / только взяли
var _e_t := -1.0                    # сколько держат E над лежащим другом (-1 — не следим)
var soft_t := 0.0                   # после броска: удар о землю с малой высоты не убивает

## Ближайший друг, которого можно взять на руки: перед тобой, ближе CARRY_R.
func carry_candidate() -> CharacterBody3D:
	if puppet or survival == null or camera == null or carrying != null or carried_by != 0 or limp() or in_scene or flying or grip != G_NONE or not ladder.is_empty():
		return null
	var cam: Transform3D = camera.global_transform
	var look := -cam.basis.z
	var best: CharacterBody3D = null
	var bd := CARRY_R
	for id: int in carry_pool:
		var f: CharacterBody3D = carry_pool[id]
		if not is_instance_valid(f) or f.carried_by != 0 or f.trap_id >= 0 or (f.dead and not f.downed) or f.in_scene or (f.stun_t > 0.0 and not f.net_floor):
			continue
		var d := (f.global_position - global_position).length()
		if d >= bd:
			continue
		# смотришь на друга: ближайшая к взгляду точка тела (от ног до головы, и лежащего тоже)
		var a := f.global_position + Vector3(0, 0.1, 0)
		var b := f.global_position + Vector3(0, 1.6, 0)
		if f.downed or f.dead:
			a = f.global_position + Vector3(0, 0.15, 0)
			b = a + Basis(Vector3.UP, f.rotation.y) * Vector3(0, 0, -1.5)
		var t := clampf((cam.origin + look * (cam.origin.distance_to((a + b) * 0.5)) - a).dot(b - a) / (b - a).length_squared(), 0.0, 1.0)
		var to := a.lerp(b, t) - cam.origin
		if look.angle_to(to) <= survival.look_ang(to.length(), 0.5 if f.downed else 0.35):
			bd = d
			best = f
	return best

## E нажата (survival.take() — предметы; иначе друг).
func press_e() -> void:
	if trap_id >= 0:
		return                     # зажат: сам выбирается Пробелом (много нажатий), E — только у друга
	if carrying != null:
		return
	if help_target != null:
		_e_t = 0.0                  # лежит друг: держишь E — поднимаешь, коротко — берёшь на руки
		return
	var f := carry_candidate()
	if survival.friend_first(f, survival.take_target()):
		_ask_carry(f)             # смотришь на друга — берёшь его, а не вещь рядом
		return
	survival.take()

func _ask_carry(f: CharacterBody3D) -> void:
	if carry_wait > 0.0:
		return
	carry_wait = 1.0
	carry_ask.emit(f)

var _ghosted: CharacterBody3D      # чья кукла сейчас полупрозрачная (только у несущего от первого лица)
const CARRY_GHOST := 0.72          # прозрачность друга на руках от первого лица (0.6 = виден на 40%)

## Прозрачность всей куклы (0 — обычная).
func set_ghost(t: float) -> void:
	_ghost_walk(self, t)
	# голова тоже полупрозрачная, как тело (решено 12.12.2026: голову не скрывать)

func _layer_walk(n: Node, l: int) -> void:
	if n is VisualInstance3D:
		(n as VisualInstance3D).layers = l
	for c in n.get_children():
		_layer_walk(c, l)

func _ghost_walk(n: Node, t: float) -> void:
	if n is GeometryInstance3D:
		(n as GeometryInstance3D).transparency = t
	for c in n.get_children():
		_ghost_walk(c, t)

## Одна формула для всех: где тело несомого (позиция и поворот несущего → позиция друга).
func carry_pos(carrier_pos: Vector3, yaw: float) -> Vector3:
	var p := carrier_pos + Basis(Vector3.UP, yaw) * CARRY_OFF
	# стена/избушка/дерево/скала между несущим и другом — подтягиваем друга ближе (тело не внутри)
	var chest := carrier_pos + Vector3(0, 0.9, 0)
	var ahead := Vector3(p.x, chest.y, p.z)
	var wall := _wall_hit(chest, ahead)
	if not wall.is_empty():
		var dir := (ahead - chest).normalized()
		var dd := maxf(0.0, chest.distance_to(wall.position) - 0.3)
		p.x = chest.x + dir.x * dd
		p.z = chest.z + dir.z * dd
	# страховка: земля под друзьями (склон вверх) выше его ступней — поднимаем, чтобы ноги не уходили в землю
	if terrain != null and not terrain.in_cave(p.x, p.z):
		var gy: float = terrain.height_at(p.x, p.z) + CARRY_CLEAR
		if gy > p.y:
			p.y = minf(gy, carrier_pos.y + CARRY_RISE_MAX)
	return p

## Луч «стена»: первая твёрдая преграда (без героев, зверей и листвы) или {}.
func _wall_hit(a: Vector3, b: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b, NO_FRIENDS)
	var ex: Array[RID] = [get_rid()]
	for i in 8:
		q.exclude = ex
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if hit.is_empty():
			return hit
		var col: Object = hit.collider
		if col is CharacterBody3D or (col is Node and (col as Node).has_meta("leaf")):
			ex.append(hit.rid)
			continue
		return hit
	return {}

## Цель не дальше стены: от груди к точке, обрезать по попаданию на 0.3 м.
func _clip_to_wall(chest: Vector3, to: Vector3) -> Vector3:
	var hit := _wall_hit(chest, to)
	if hit.is_empty():
		return to
	var dir := (to - chest).normalized()
	return chest + dir * maxf(0.0, chest.distance_to(hit.position) - 0.3)

## Куда повёрнут несущий (кукла — по сети net_my, свой — по телу).
func carry_yaw() -> float:
	return net_my if puppet else model.rotation.y

## Друг согласился (событие carry_ok): теперь он у меня на руках.
func carry_accepted(f: CharacterBody3D) -> void:
	carry_wait = 0.0
	if f == null or carrying != null or limp() or grip != G_NONE:
		carry_let.emit(f, global_position, Vector3.ZERO)
		return
	carrying = f
	helping = null
	charge = -1.0

func _carry_tick(delta: float) -> void:
	carry_wait = maxf(0.0, carry_wait - delta)
	if carrying != null and first_person and not puppet:
		model.rotation.y = cam_yaw         # друг висит точно там, куда смотришь
	# от первого лица друг полупрозрачный (видно дорогу), со стороны и у других — обычный
	var want_ghost: CharacterBody3D = carrying if (carrying != null and is_instance_valid(carrying) and first_person and not puppet) else null
	if _ghosted != want_ghost:
		if _ghosted != null and is_instance_valid(_ghosted):
			_ghosted.set_ghost(0.0)
		_ghosted = want_ghost
		if _ghosted != null:
			_ghosted.set_ghost(CARRY_GHOST)
	if carrying != null and is_instance_valid(carrying):
		# кукла друга у несущего ставится по той же формуле, что и у самого друга (не ждёт сеть)
		carrying.net_pos = carry_pos(global_position, carry_yaw())
		carrying.net_my = carry_yaw()
	if _e_t >= 0.0:
		if Keys.held("take"):
			_e_t += delta
			if _e_t >= CARRY_TAP_S:
				_e_t = -1.0         # держит — это «поднять», main.gd уже поднимает
		else:
			_e_t = -1.0
			var f := help_target
			if f != null and f.carried_by == 0 and is_instance_valid(f) and f.trap_id < 0 and carry_pool.values().has(f):
				_ask_carry(f)
	if carrying == null:
		return
	if not is_instance_valid(carrying) or limp() or grip != G_NONE or knock_t > 0.0 or flying or in_scene or not ladder.is_empty():
		drop_friend(false, 0.0)    # самому не до того (или друг вышел) — роняет
		return

## Q: положить (коротко) или бросить (заряд k, 0…1) друга.
func throw_friend(k: float) -> void:
	drop_friend(true, k)

func drop_friend(aim: bool, k: float) -> void:
	var f := carrying
	carrying = null
	charge = -1.0
	if f == null or not is_instance_valid(f):
		return
	var yaw := model.rotation.y
	var from := global_position + Basis(Vector3.UP, yaw) * CARRY_OFF + Vector3(0, 0.3, 0)
	var vel := Vector3.ZERO           # просто опустили (упал, уснул, лестница) — не бросок
	var at := from
	var chest := global_position + Vector3(0, 1.0, 0)
	if aim and k > 0.0:
		# по взгляду с наклоном: вниз — падает у ног, вверх — летит вверх-вперёд
		var dir := -rig.global_transform.basis.z
		dir.y = clampf(dir.y, -1.0, 0.8)
		vel = dir.normalized() * lerpf(CARRY_THROW_V.x, CARRY_THROW_V.y, k) + Vector3(0, 1.5 * clampf(dir.y + 0.3, 0.0, 1.0), 0)
		at = _clip_to_wall(chest, from + Vector3(0, 0.3, 0))
		toss_swing("friend")
	elif aim:
		# коротко: поставил перед собой
		var p := _clip_to_wall(global_position + Vector3(0, 1.0, 0), global_position + Basis(Vector3.UP, yaw) * Vector3(0, 1.0, -1.1))
		p.y = global_position.y
		var under := _ray_ground(p + Vector3(0, 1.5, 0), p + Vector3.DOWN * 3.0)
		at = under.position + Vector3(0, 0.15, 0) if under else p
		vel = Vector3.ZERO
	else:
		at = _clip_to_wall(chest, from)
	carry_let.emit(f, at, vel)

## Меня взяли на руки (событие от друга; решает мой клиент).
func begin_carried(id: int, who: CharacterBody3D) -> void:
	struggle_n = 0
	struggle_t = 0.0
	struggle_k = 0.0
	struggle_hit = 0.0
	carried_by = id
	carried_node = who
	helping = null
	_e_t = -1.0
	_go_limp()
	velocity = Vector3.ZERO

## Меня опустили/бросили/вырвался (pos, vel — где и с какой скоростью).
func end_carried(pos: Vector3, vel: Vector3, thrown: bool) -> void:
	carried_by = 0
	carried_node = null
	global_position = pos
	velocity = vel
	_limp_kick = true
	fall_h = 0.0
	_fall_last = pos
	if thrown:
		soft_t = 6.0
		stun_t = 1.0                # летит обмякшим, после приземления ещё лежит (thrown_air)
		thrown_air = true
		thrown_t = 0.0
		hit_shake = 0.6
	else:
		soft_t = 3.0

func _carried_step(delta: float) -> void:
	var c := carried_node
	if c == null or not is_instance_valid(c):
		end_carried(global_position, Vector3.ZERO, false)
		carry_free.emit(0)
		return
	if dead and not downed:
		var id0 := carried_by
		end_carried(global_position, Vector3.ZERO, false)
		carry_free.emit(id0)
		return
	var yaw: float = c.carry_yaw()   # куда повёрнут несущий (по сети)
	var at := carry_pos(c.global_position, yaw)
	global_position = global_position.lerp(at, 1.0 - exp(-20.0 * delta))
	velocity = c.velocity
	fall_h = 0.0
	_fall_last = global_position
	lie_yaw = yaw               # висит вертикально спиной к несущему, смотрит туда же
	cam_yaw = yaw + dbg_cam_off  # камера смотрит туда же, куда несущий
	cam_pitch = lerpf(cam_pitch, 0.0, 1.0 - exp(-8.0 * delta))
	rig.rotation = Vector3(cam_pitch, cam_yaw, 0)
	if struggle_n > 0 and controls_enabled and Keys.held("jump"):
		struggle_t = maxf(struggle_t, 0.2)    # держит пробел — брыкается дальше
	_limp_pose(delta)
	was_on_floor = true

## Несут меня, нажал пробел: дёрнулся. На STRUGGLE_N-й раз вырываюсь.
func struggle() -> void:
	var c := carried_node
	if carried_by == 0 or dead or puppet or c == null or not is_instance_valid(c):
		return
	struggle_n += 1
	if struggle_n < STRUGGLE_N:
		struggle_t = STRUGGLE_S
		struggle_hit = STRUGGLE_HIT_S
		return
	var yaw: float = c.carry_yaw()
	# к земле перед несущим, не сквозь стену (как короткое Q)
	var cc := c.global_position + Vector3(0, 1.0, 0)
	var out := _clip_to_wall(cc, c.global_position + Basis(Vector3.UP, yaw) * Vector3(0, 1.0, -0.9))
	var under := _ray_ground(out + Vector3(0, 0.5, 0), out + Vector3.DOWN * 3.0)
	out = under.position + Vector3(0, 0.1, 0) if under else Vector3(out.x, c.global_position.y, out.z)
	var id := carried_by
	end_carried(out, Basis(Vector3.UP, yaw) * Vector3(0, 1.5, -1.0) * (0.4 if _wall_hit(cc, cc + Basis(Vector3.UP, yaw) * Vector3(0, 0, -1.6)).size() > 0 else 1.0), false)
	space_wait = true
	carry_free.emit(id)

# ---------- ледорубы: бросок рук и рывок ----------
const REACH := 6.5            # насколько далеко долетают руки
const PULL_SPEED := 10.0      # скорость, с которой тянет к ледорубам
const STAMINA_MAX := 100.0
const THROW_COST := 26.0      # бросок рук
const MISS_COST := 10.0       # промах
const HANG_DRAIN := 11.0      # в секунду, пока висишь на ледорубах
const HOP_COST := 14.0        # прыжок с ледорубов
const REGEN := 32.0           # отдых на ровном месте
const AXE_LEN := 0.5
enum { G_NONE, G_FLY, G_PULL, G_HANG, G_MISS, G_STRIKE }
var grip := G_NONE
var grip_t := 0.0
var anchor := Vector3.ZERO
var anchor_n := Vector3.UP
var miss_dir := Vector3.FORWARD
var stamina := STAMINA_MAX
var throw_cd := 0.0
var want_throw := false
var auto_climb := 0.0          # для проверки: бросать ледорубы сам каждые N секунд
var axes: Array[Node3D] = []
var hands: Array[Node3D] = []      # кисти: левая, правая
const AXE_GRIP := 0.15             # за какое место рукояти держит
var axe_tip := [Vector3.ZERO, Vector3.ZERO]   # где сейчас головки ледорубов

func _mat(c: Color, rough := 0.8, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	m.rim_enabled = true
	m.rim = 0.3
	m.rim_tint = 0.6
	m.next_pass = _outline
	return m

func _part(parent: Node3D, mesh: Mesh, mat: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	if parent == head or (head and head.is_ancestor_of(parent)):
		mi.layers = 1 if remote else 2
	return mi

func _build_model() -> void:
	_outline.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_outline.albedo_color = Color(0.1, 0.08, 0.12)
	_outline.cull_mode = BaseMaterial3D.CULL_FRONT
	_outline.grow = true
	_outline.grow_amount = 0.011

	model = Node3D.new()
	add_child(model)

	# скелет
	skel = Skeleton3D.new()
	model.add_child(skel)
	skel.add_bone("body")
	skel.set_bone_rest(B_BODY, Transform3D(Basis(), BODY_ROOT))
	for side in [-1.0, 1.0]:
		var i := skel.add_bone("leg_l" if side < 0 else "leg_r")
		skel.set_bone_parent(i, B_BODY)
		skel.set_bone_rest(i, Transform3D(Basis(), Vector3(HIP.x * side, HIP.y, HIP.z) - BODY_ROOT))
	seg_len = (HAND - SHOULDER).length() / ARM_SEGS
	bone_len = (HAND - SHOULDER).length() / ARM_BONES
	for si in 2:
		var side := -1.0 if si == 0 else 1.0
		var sh := Vector3(SHOULDER.x * side, SHOULDER.y, SHOULDER.z)
		var dirv := (Vector3(HAND.x * side, HAND.y, HAND.z) - sh).normalized()
		var parent := B_BODY
		for j in ARM_BONES:
			var i := skel.add_bone("arm_%s_%d" % ["l" if si == 0 else "r", j])
			skel.set_bone_parent(i, parent)
			var off := (sh - BODY_ROOT) if j == 0 else dirv * bone_len
			skel.set_bone_rest(i, Transform3D(Basis(), off))
			parent = i
	skel.reset_bone_poses()
	var skin := Skin.new()
	for i in skel.get_bone_count():
		skin.add_bind(i, skel.get_bone_global_rest(i).affine_inverse())

	# цельное тело
	body_mi = MeshInstance3D.new()
	body_mi.skin = skin
	var bm := ShaderMaterial.new()
	bm.shader = load("res://scripts/hero_body.gdshader")
	bm.set_shader_parameter("shoulder", SHOULDER)
	bm.set_shader_parameter("hand", HAND)
	var bo := ShaderMaterial.new()
	bo.shader = load("res://scripts/hero_body_outline.gdshader")
	bm.next_pass = bo
	body_mi.material_override = bm
	skel.add_child(body_mi)
	body_mi.skeleton = body_mi.get_path_to(skel)
	body_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body_shade = MeshInstance3D.new()
	body_shade.skin = skin
	var shm := ShaderMaterial.new()
	shm.shader = load("res://scripts/hero_shadow.gdshader")
	body_shade.material_override = shm
	body_shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	skel.add_child(body_shade)
	body_shade.skeleton = body_shade.get_path_to(skel)

	# голова — едет вместе с телом
	var att := BoneAttachment3D.new()
	att.bone_name = "body"
	skel.add_child(att)
	head = Node3D.new()
	head.position = Vector3(0, HEAD_Y, 0) - BODY_ROOT
	att.add_child(head)
	head_look = Head.new()
	head_look.build(self, head)
	body_att = att
	_put_jacket()
	_put_hat()
	_build_axes()

## Надеть куртку jacket_kind: модель, рисунок и мелочи на ней.
func _put_jacket() -> void:
	var j: Array = Outfit.JACKETS[jacket_kind]
	body_mi.mesh = load("res://characters/hero_body%s.res" % j[1])
	body_shade.mesh = body_mi.mesh
	var bm: ShaderMaterial = body_mi.material_override
	bm.set_shader_parameter("kind", jacket_kind)
	bm.set_shader_parameter("jacket_c", jacket)
	bm.set_shader_parameter("trim_c", jacket_trim)
	bm.set_shader_parameter("extra_c", j[4])
	bm.set_shader_parameter("skin_c", skin_color)
	(bm.next_pass as ShaderMaterial).set_shader_parameter("kind", jacket_kind)
	if jacket_bits:
		jacket_bits.queue_free()
	jacket_bits = Node3D.new()
	body_att.add_child(jacket_bits)
	match jacket_kind:
		0: _zip(0.806, -0.312, 0.42, 1.0, Color(0.25, 0.23, 0.25))
		1:
			for y in [0.69, 0.56, 0.43]:
				_button_bit(Vector3(0.0, y, _front(y) - 0.031), 0.027, j[4])
		2:
			for y in [0.70, 0.565, 0.43]:
				_toggle(Vector3(0.0, y, _front(y) - 0.048), Color(0.66, 0.46, 0.27))
		4: _cow_bell()
		5:
			_zip(0.665, -0.362, 0.1, 1.15, j[4])
			for sx in [-1.0, 1.0]:
				_cord(Vector3(sx * 0.085, 0.775, -0.325), j[4])
		7: _zip(0.80, -0.318, 0.25, 0.9, Color(0.75, 0.75, 0.78))

## Надеть на голову hat_kind (шапка, причёска...).
func _put_hat() -> void:
	if hat:
		hat.queue_free()
	hat = HeroHat.build(self, head, hat_kind)
	hat.set_meta("kind", hat_kind)

## Где перед куртки на высоте y (как тело в tools/build_hero_body.gd).
func _front(y: float) -> float:
	var a := 0.345 * sqrt(maxf(0.0, 1.0 - pow((y - 0.56) / 0.40, 2.0)))
	var b := 0.05 + 0.315 * sqrt(maxf(0.0, 1.0 - pow((y - 0.50) / 0.28, 2.0)))
	var c := 0.0
	if jacket_kind == 1 and y < 0.46:
		c = lerpf(0.412, 0.365, smoothstep(0.22, 0.46, y))
	return -maxf(maxf(a, b) + 0.012, c)

func _bit_mat(c: Color, rough := 0.7) -> StandardMaterial3D:
	var m := _mat(c, rough)
	var thin: StandardMaterial3D = _outline.duplicate()
	thin.grow_amount = 0.005
	m.next_pass = thin
	return m

## Бегунок молнии.
func _zip(y: float, at_z: float, tilt: float, k: float, c: Color) -> void:
	var m := _bit_mat(c, 0.6)
	(m.next_pass as StandardMaterial3D).grow_amount = 0.0035
	var z := Node3D.new()
	z.position = Vector3(0, y, at_z) - BODY_ROOT
	z.rotation.x = tilt
	z.scale = Vector3.ONE * k
	jacket_bits.add_child(z)
	var top := SphereMesh.new()
	top.radius = 0.014
	top.height = 0.028
	_part(z, top, m)
	var tag := CapsuleMesh.new()
	tag.radius = 0.0105
	tag.height = 0.052
	_part(z, tag, m, Vector3(0, -0.035, -0.010)).scale = Vector3(1.15, 1.0, 0.7)

## Круглая пуговица.
func _button_bit(at: Vector3, r: float, c: Color) -> void:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	_part(jacket_bits, s, _bit_mat(c), at - BODY_ROOT).scale = Vector3(1, 1, 0.5)

## Деревянная пуговица-палочка с петлёй.
func _toggle(at: Vector3, c: Color) -> void:
	var w := CapsuleMesh.new()
	w.radius = 0.017
	w.height = 0.105
	var mi := _part(jacket_bits, w, _bit_mat(c), at - BODY_ROOT)
	mi.rotation.z = PI * 0.5
	var t := TorusMesh.new()
	t.inner_radius = 0.015
	t.outer_radius = 0.024
	_part(jacket_bits, t, _bit_mat(Color(0.30, 0.19, 0.12)), at - BODY_ROOT).rotation.z = PI * 0.5

## Колокольчик, как у коровы.
func _cow_bell() -> void:
	var m := _bit_mat(Color(0.80, 0.60, 0.24), 0.6)
	var n := Node3D.new()
	n.position = Vector3(0, 0.752, -0.355) - BODY_ROOT
	n.rotation.x = 0.22
	jacket_bits.add_child(n)
	var c := CylinderMesh.new()
	c.top_radius = 0.030
	c.bottom_radius = 0.052
	c.height = 0.075
	_part(n, c, m, Vector3(0, -0.04, 0))
	var s := SphereMesh.new()
	s.radius = 0.030
	s.height = 0.034
	_part(n, s, m, Vector3(0, -0.002, 0))
	var cl := SphereMesh.new()
	cl.radius = 0.015
	cl.height = 0.03
	_part(n, cl, _bit_mat(Color(0.35, 0.24, 0.14)), Vector3(0, -0.084, 0))

## Шнурок капюшона с узелком.
func _cord(at: Vector3, c: Color) -> void:
	var m := _bit_mat(c)
	(m.next_pass as StandardMaterial3D).grow_amount = 0.004
	var n := Node3D.new()
	n.position = at - BODY_ROOT
	n.rotation.x = 0.42
	jacket_bits.add_child(n)
	var w := CapsuleMesh.new()
	w.radius = 0.009
	w.height = 0.11
	_part(n, w, m, Vector3(0, -0.05, 0))
	var s := SphereMesh.new()
	s.radius = 0.016
	s.height = 0.032
	_part(n, s, m, Vector3(0, -0.108, 0))

## Переодеть сразу (лобби).
func restyle(d: Dictionary) -> void:
	var was := jacket_kind
	wear(d)
	set_skin(skin_color)
	if jacket_kind != was:
		_put_jacket()
	head_look.style(eyes_kind, mouth_kind)
	if hat == null or hat.get_meta("kind", -1) != hat_kind:
		_put_hat()

## Два ледоруба (по одному в каждой руке) и «растянутые рукава» для броска.
func _build_axes() -> void:
	var steel := _mat(Color(0.72, 0.75, 0.8), 0.3, 0.85)
	var grip_m := _mat(Color(0.12, 0.2, 0.42), 0.7)
	var red := _mat(Color(0.85, 0.2, 0.15), 0.5)
	var glove: StandardMaterial3D = Head.skin_mat(self)   # кисти — та же кожа, что и голова
	var thin: StandardMaterial3D = _outline.duplicate()
	thin.grow_amount = 0.007
	glove.next_pass = thin
	for i in 2:
		var axe := Node3D.new()
		axe.top_level = true
		add_child(axe)
		var h := CapsuleMesh.new()
		h.radius = 0.025
		h.height = AXE_LEN
		h.radial_segments = 10
		_part(axe, h, grip_m, Vector3(0, AXE_LEN * 0.5, 0))
		var band := CylinderMesh.new()
		band.top_radius = 0.03
		band.bottom_radius = 0.03
		band.height = 0.06
		band.radial_segments = 10
		_part(axe, band, red, Vector3(0, 0.05, 0))
		# клюв вперёд, лопатка назад, острый шип снизу — всё скруглённое
		for q in [[Vector3(0.026, 0.032, 0.30), Vector3(0, AXE_LEN - 0.02, 0.10), 0.28], [Vector3(0.075, 0.026, 0.15), Vector3(0, AXE_LEN, -0.06), -0.1],
				[Vector3(0.05, 0.06, 0.05), Vector3(0, AXE_LEN, 0), 0.0], [Vector3(0.026, 0.10, 0.026), Vector3(0, -0.03, 0), 0.0]]:
			var sm := SphereMesh.new()
			sm.radius = 0.5
			sm.height = 1.0
			sm.radial_segments = 24
			sm.rings = 12
			var pm := _part(axe, sm, steel, q[1])
			pm.basis = Basis(Vector3.RIGHT, q[2]).scaled_local(q[0])
		axes.append(axe)
		var hd := Hand.new()
		hd.top_level = true
		add_child(hd)
		hd.setup(i == 1, glove)
		hands.append(hd)

func _ready() -> void:
	if not puppet:
		collision_mask |= FRIEND_LAYER       # сквозь друзей не проходим — упираемся
	if not remote:
		wear(Net.my_look if Net.active and not Net.my_look.is_empty() else Outfit.chosen())      # наш герой — как выбрано в лобби
	_build_model()
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.42
	cap.height = 1.4
	col.shape = cap
	col.position = Vector3(0, 0.7, 0)
	add_child(col)
	floor_snap_length = 0.6
	floor_max_angle = deg_to_rad(42)

	rig = Node3D.new()
	rig.position = Vector3(0, EYE_Y, 0)
	add_child(rig)
	spring = SpringArm3D.new()
	spring.spring_length = 6.0
	spring.margin = 0.3
	spring.add_excluded_object(get_rid())
	rig.add_child(spring)
	camera = Camera3D.new()
	camera.fov = 75
	camera.near = 0.04
	camera.far = 9000
	spring.add_child(camera)
	camera.current = not remote
	set_first_person(first_person and not remote)
	if remote:
		controls_enabled = false
		dev_tools = false

func set_first_person(on: bool) -> void:
	first_person = on
	spring.spring_length = 0.0 if on else 6.0
	camera.set_cull_mask_value(2, not on)
	camera.fov = 78 if on else 65

## ---------- жесты (колесо эмоций R; позы — hero_emote.gd) ----------
const Emote := preload("res://scripts/hero_emote.gd")
signal emote_changed(id: String)    # свой жест начался/кончился (id "" — кончился): net_game.gd шлёт друзьям
var emote := ""                # идущий жест
var emote_t := 0.0
var _em_twist := 0.0           # поворот корпуса в танце
var _em_b: Array = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]   # тело жеста этого кадра (hero_emote.gd body)
var _em_ee := 0.0
var _em_hx := 0.0              # сколько жеста сейчас добавлено к наклону головы
var _em_hz := 0.0
var emote_env := 0.0           # 0…1: плавно входим в жест и выходим
var emote_wheel := false       # колесо открыто (мышь не крутит камеру)
var _em_vis := ""              # какой жест сейчас рисуется (дольше emote — пока руки возвращаются)
var _em_w := [0.0, 0.0]
var _em_p := [Vector3.ZERO, Vector3.ZERO]
var _em_v := [Vector3.ZERO, Vector3.ZERO]
var _em_last := -1000.0
var em_len_max := [0.0, 0.0]   # (проверка) самая длинная рука за жест: левая, правая

func can_emote() -> bool:
	if puppet or remote or not controls_enabled or in_scene or dead or downed or limp() or flying or asleep:
		return false
	if carrying != null or carried_by != 0 or helping != null or grip != G_NONE or not ladder.is_empty() or knock_t > 0.0:
		return false
	if eat_t > 0.0 or toss_t > 0.0 or charge >= 0.0 or stun_t > 0.0:
		return false
	return not (in_water and global_position.y < water_y - 0.1)

## Начать жест. from_net — его прислал друг (кукла): ничего не шлём и не проверяем, свободна ли она.
func start_emote(id: String, from_net := false) -> bool:
	if not Emote.valid(id):
		return false
	if not from_net:
		var now := Time.get_ticks_msec() * 0.001
		if not can_emote() or now - _em_last < 0.34:
			return false
		_em_last = now
	emote = id
	emote_t = 0.0
	_em_vis = id
	if not from_net:
		emote_changed.emit(id)
	return true

func stop_emote(from_net := false) -> void:
	if emote == "":
		return
	emote = ""
	if not from_net:
		emote_changed.emit("")

func _emote_tick(d: float, input: Vector2) -> void:
	if _em_vis != "":
		emote_t += d
	if emote != "":
		if emote_t >= Emote.dur(emote):
			stop_emote(puppet)
		elif puppet:
			if limp() or carried_by != 0 or grip != G_NONE or not ladder.is_empty() or Vector2(net_vel.x, net_vel.z).length() > 1.2:
				stop_emote(true)
		elif not can_emote():
			stop_emote()
		elif emote_t > 0.15 and (input.length() > 0.1 or Keys.held("jump")):
			stop_emote()
	emote_env = move_toward(emote_env, 1.0 if emote != "" else 0.0, d / 0.25)
	if emote == "" and emote_env <= 0.0:
		_em_vis = ""

func _unhandled_input(event: InputEvent) -> void:
	if carried_by != 0 and controls_enabled:
		# несут: камера привязана к телу (направление задаёт несущий), мышь не крутит; вырваться — пробелом (STRUGGLE_N раз)
		if Keys.hit(event, "jump"):
			struggle()
		return
	if not controls_enabled or limp():
		return
	# левая кнопка — тянуться руками (первый щелчок только захватывает мышь)
	# (клавиша «руки» — из настроек; щелчок ЛКМ при свободной мыши, как раньше, только захватывает мышь)
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		if event is InputEventMouseButton and event.pressed and (event.button_index == MOUSE_BUTTON_LEFT or Keys.hit(event, "grab")):
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif Keys.hit(event, "grab"):
		want_throw = not no_axes
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		charge = -1.0          # мышь отпускает и паузу открывает pause_menu.gd
	# фотоаппарат в руке: F или колесо мыши — селфи / обычная камера (тестовый полёт теперь на 0)
	if survival and survival.held_id() == "camera" and (Keys.hit(event, "selfie") \
			or (event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and not Keys.used(event))):
		var now := Time.get_ticks_msec() * 0.001
		if now - _selfie_t > 0.3:
			_selfie_t = now
			set_selfie(not selfie)
		get_viewport().set_input_as_handled()
		return
	# правая кнопка — использовать то, что в руке; E — взять; Q — бросить; 1–4 — выбрать ячейку инвентаря
	if Keys.hit(event, "use") and survival and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		survival.use()
	if Keys.hit(event, "take") or Keys.hit(event, "throw"):
		stop_emote()
	if Keys.hit(event, "take") and survival:
		press_e()
	if Keys.hit(event, "jump") and trap_id >= 0:
		trap_press()               # зажат в капкане: каждое нажатие Пробела расшатывает капкан (~17–20 нажатий)
	# Q: держишь — копится сила, отпустил — бросил
	if Keys.is_of(event, "throw") and survival:
		if carrying != null:
			if event.pressed:
				charge = 0.0
				charge_item = CARRY_ITEM
			elif charge >= 0.0 and charge_item == CARRY_ITEM:
				var kk := charge_k()
				charge = -1.0
				throw_friend(kk)
		elif event.pressed:
			if survival.can_toss() and toss_t <= 0.0:
				charge = 0.0
				charge_item = survival.held_id()
		elif charge >= 0.0 and charge_item != CARRY_ITEM:
			var k := charge_k()
			charge = -1.0
			survival.toss(k)
	# Z — лечь спать до утра (у огня, вечером и ночью)
	if Keys.hit(event, "sleep") and survival:
		survival.request_sleep()
	if survival:
		for i in 4:
			if Keys.hit(event, "slot%d" % (i + 1)):
				survival.selected = i
	if dev_tools and event is InputEventKey and event.pressed and not event.echo and not Keys.used(event) and event.keycode == KEY_V:
		set_first_person(not first_person)
	# T — тепло не уходит
	if dev_tools and event is InputEventKey and event.pressed and not event.echo and not Keys.used(event) and event.keycode == KEY_T and survival:
		survival.no_cold = not survival.no_cold
		if survival.brazier:
			survival.brazier.toast.emit("[тест] Тепло не уходит" if survival.no_cold else "[тест] Холод снова действует", self)
	# тестовый полёт — клавиша 0 (F теперь у фотоаппарата: селфи / камера)
	if dev_tools and event is InputEventKey and event.pressed and not event.echo and not Keys.used(event) and event.physical_keycode in [KEY_0, KEY_KP_0]:
		set_flying(not flying)
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		trap_look_t = 0.0
		cam_yaw -= event.relative.x * 0.004 * Cfg.mouse
		cam_pitch = clampf(cam_pitch - event.relative.y * 0.003 * Cfg.mouse, -1.45 if first_person else -1.2, 1.3 if first_person else 0.35)
	if event is InputEventMouseButton and event.pressed and not first_person and not Keys.used(event):
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			spring.spring_length = maxf(2.5, spring.spring_length - 0.5)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			spring.spring_length = minf(14.0, spring.spring_length + 0.5)

func _physics_process(delta: float) -> void:
	if puppet and not in_scene:
		_puppet_step(delta)
		return
	t += delta
	since_hit += delta
	eat_t = maxf(0.0, eat_t - delta)
	safe_t = maxf(0.0, safe_t - delta)
	stun_cd = maxf(0.0, stun_cd - delta)
	if ice_slip > 0.0:
		ice_slip -= delta
		if ((terrain == null or terrain.slide_k(global_position.x, global_position.z) < 0.3) or Vector2(velocity.x, velocity.z).length() < 0.8) and stun_t <= 0.0 and knock_t <= 0.0 and ice_slip < 7.0:
			ice_slip = 0.0
	if thrown_air:
		# брошенный друг летит; после приземления ещё лежит без сознания
		thrown_t += delta
		if thrown_t > 0.25 and (is_on_floor() or in_water):
			thrown_air = false
			stun_t = THROWN_LIE_S
		else:
			stun_t = maxf(stun_t, 1.0)
	elif stun_t > 0.0:
		stun_t -= delta
		_stun_hold = _stun_hold + delta if stun_t < 0.3 else 0.0
		if stun_t < 0.3 and not in_water and _stun_hold < 10.0 and (not is_on_floor() or _limp_rest < 0.3):
			stun_t = 0.3            # пока летит или катится — не очнётся и не встанет на ходу: сперва полежит неподвижно
		if stun_t <= 0.0:
			stun_t = 0.0
			stun_cd = STUN_CD
	_charge_step(delta)
	_carry_tick(delta)
	var input := Vector2.ZERO
	if controls_enabled:
		if Keys.held("forward"): input.y -= 1
		if Keys.held("back"): input.y += 1
		if Keys.held("left"): input.x -= 1
		if Keys.held("right"): input.x += 1
	if auto_walk and (auto_stop_at <= 0.0 or t < auto_stop_at):
		input.y = -1
	input = input.limit_length(1.0)
	_emote_tick(delta, input)
	var move_yaw := auto_yaw if auto_yaw != INF else cam_yaw
	var dir := Basis(Vector3.UP, move_yaw) * Vector3(input.x, 0, input.y)
	if knock_t > 0.0:
		knock_t -= delta
		dir = Vector3.ZERO
	if helping != null and not is_instance_valid(helping):
		helping = null
	if helping != null:
		dir = _trap_helper_dir() if helping.trap_id >= 0 else Vector3.ZERO      # склонился над другом (над зажатым — подходит к нему)
	_trap_vis(delta, Vector2(input.x, input.y))
	if helping != null and helping.trap_id >= 0 and first_person and not puppet and trap_look_t > 0.7:
		cam_pitch = move_toward(cam_pitch, -0.7, delta * 3.0)
		var to_t: Vector3 = helping.trap_ctr - global_position
		cam_yaw = lerp_angle(cam_yaw, atan2(-to_t.x, -to_t.z), minf(1.0, delta * 4.0))       # друг от первого лица смотрит на дуги, а не на голову зажатого
	if trap_id >= 0 and _trap_tick(delta):
		dir = Vector3.ZERO
	var spd := RUN if (auto_run or (auto_run_after > 0.0 and t > auto_run_after) or (not remote and Keys.held("run"))) else WALK
	spd *= cold_slow * pace * (1.0 if in_scene else haste)
	if carrying != null:
		spd = minf(spd, WALK) * CARRY_SLOW        # друг на руках: идёшь медленнее, не бежишь

	# перенесли в другое место или полёт — это не падение
	if flying or _fall_last.distance_squared_to(global_position) > 9.0:
		fall_h = 0.0
	_fall_last = global_position
	if flying:
		_fly(delta, input)
		return
	if carried_by != 0:
		_carried_step(delta)
		return
	if limp():
		_limp_move(delta)
		_scrape()
		rig.rotation = Vector3(cam_pitch, cam_yaw, 0)
		_limp_pose(delta)
		was_on_floor = is_on_floor()
		return
	if knock_t <= 0.0 and _update_grip(delta, dir):
		rig.rotation = Vector3(cam_pitch, cam_yaw, 0)
		_animate(delta, 0.0)
		return
	if knock_t <= 0.0 and not remote and _update_ladder(delta, input, dir):
		rig.rotation = Vector3(cam_pitch, cam_yaw, 0)
		return
	if space_wait and not Keys.held("jump"):
		space_wait = false
	slick = _floor_slick()
	var on_slide: bool = terrain != null and is_on_floor() and slick < 0.5 and terrain.slide_k(global_position.x, global_position.z) >= 0.3
	if on_slide and ice_slip > 0.0:
		slick = 1.0                 # сбит пингвином: горка совсем скользкая, несёт вниз
	floor_stop_on_slope = slick < 0.5
	platform_floor_layers = NO_FRIENDS    # друг под ногами — не платформа: не везёт нас с собой
	var swim := in_water and global_position.y < water_y - 0.1
	if swim:
		# в воде: всплывает, Пробел — выпрыгнуть на лёд
		velocity.y = lerpf(velocity.y, clampf((water_y - 0.75 - global_position.y) * 4.0, -2.0, 3.0), minf(1.0, 8.0 * delta))
		spd *= 0.45
		if controls_enabled and Keys.held("jump") and global_position.y > water_y - 1.5:
			velocity.y = 8.0
	elif not is_on_floor():
		velocity.y -= GRAVITY * delta
	elif trap_id < 0 and (jump_once or (controls_enabled and not space_wait and Keys.held("jump")) or (auto_jump_every > 0.0 and fmod(t, auto_jump_every) < delta and t > 1.0 and (auto_stop_at <= 0.0 or t < auto_stop_at - 0.8))):
		velocity.y = JUMP * leap
		jump_once = false

	var accel := 14.0 if is_on_floor() else 4.0
	if knock_t > 0.0:
		accel = 0.6   # катится по снегу
	elif on_slide and slick < 0.5:
		accel *= 0.45     # ледяная горка: вверх бежать можно, ноги чуть скользят
	if slick > 0.5 and is_on_floor() and knock_t <= 0.0 and velocity.y <= 0.1:
		_ice_move(dir, spd, delta)
	elif trap_id >= 0 and trap_exit >= 0.25:
		velocity.x = move_toward(velocity.x, 0.0, 1.5 * delta)      # подскок после освобождения не гасится
		velocity.z = move_toward(velocity.z, 0.0, 1.5 * delta)
	else:
		velocity.x = move_toward(velocity.x, dir.x * spd, accel * spd * delta)
		velocity.z = move_toward(velocity.z, dir.z * spd, accel * spd * delta)
	var y0 := global_position.y
	if trap_id >= 0 and trap_exit < 0.25:
		velocity.x = 0.0
		velocity.z = 0.0
		velocity.y = minf(velocity.y, 0.0)
	move_and_slide()
	if wind_push != Vector3.ZERO:
		# порыв ветра (scripts/wind_gust.gd): сносит отдельным шагом, своё управление не трогает
		var own := velocity
		velocity = wind_push
		move_and_slide()
		velocity = own
	if trap_id >= 0 and trap_exit < 0.25:
		var kk := minf(1.0, delta * 18.0)
		global_position.x = lerpf(global_position.x, trap_anchor.x, kk)
		global_position.z = lerpf(global_position.z, trap_anchor.z, kk)
	if helping != null and is_instance_valid(helping) and helping.trap_id >= 0:
		_trap_keep_apart(helping)
	_track_fall(y0, delta)
	_scrape()
	_head_slip(delta)

	if first_person and not in_scene:       # в сценке тело смотрит, куда идёт, а не за камерой
		var want_y := cam_yaw
		if trap_id >= 0:        # в капкане тело поворачивается не дальше ±40° от щелчка, дальше только голова и камера
			want_y = trap_body_yaw + clampf(angle_difference(trap_body_yaw, cam_yaw), -0.7, 0.7)
		model.rotation.y = lerp_angle(model.rotation.y, want_y, 14.0 * delta)
	elif helping != null:
		var hd: Vector3 = (helping.trap_ctr if helping.trap_id >= 0 else helping.global_position) - global_position
		model.rotation.y = lerp_angle(model.rotation.y, atan2(-hd.x, -hd.z), 10.0 * delta)
	elif face_yaw != INF:
		model.rotation.y = lerp_angle(model.rotation.y, face_yaw, 1.0 - exp(-face_speed * delta))
	elif dir.length() > 0.05:
		model.rotation.y = lerp_angle(model.rotation.y, atan2(-dir.x, -dir.z), 10.0 * delta)

	if is_on_floor() and not was_on_floor:
		squash = 1.0
		_footstep(1.3)   # приземлился
	was_on_floor = is_on_floor()

	rig.rotation = Vector3(cam_pitch, cam_yaw, 0)
	var hs := Vector2(velocity.x, velocity.z).length()
	# в сценке разворачивается на месте — переступает
	if in_scene and face_yaw != INF and hs < 0.3:
		hs = minf(1.7, absf(angle_difference(model.rotation.y, face_yaw)) * 1.4)
	# скользит — ножки не бегут
	_animate(delta, 0.0 if trap_id >= 0 else minf(hs, spd) * (1.0 if slick < 0.5 else (0.75 if dir.length() > 0.1 else 0.0)))

# ---------- лёд ----------
# ---------- верёвочная лестница ----------
## Идёшь на неё — берёшься сам; W — вверх, S — вниз, Пробел — спрыгнуть. Сил не тратит.
var ladders := []              # все лестницы Царства льда (icekingdom.gd)
var ladder := {}               # на какой сейчас
var ladder_k := 0.0            # 0 — дно, 1 — кромка
var ladder_cd := 0.0
const LADDER_SPEED := 2.4
const LADDER_GAP := 0.50       # тело от верёвок

func _update_ladder(delta: float, input: Vector2, dir: Vector3) -> bool:
	ladder_cd = maxf(0.0, ladder_cd - delta)
	if ladder.is_empty():
		if ladder_cd > 0.0 or dir.length() < 0.3 or grip != G_NONE:
			return false
		for q in ladders:
			if absf(q.top.x - global_position.x) > 4.0 or absf(q.top.z - global_position.z) > 4.0:
				continue
			var ln: Vector3 = q.top - q.bot
			var k := clampf((global_position.y - q.bot.y) / ln.y, 0.0, 1.0)
			var at: Vector3 = q.bot + ln * k + q.out * LADDER_GAP
			var d := global_position - at
			var top: bool = global_position.y > q.top.y - 0.9 and is_on_floor()
			# снизу и с воздуха — если идёт к стене; сверху — если шагает с кромки
			var want: float = dir.dot(q.out) if top else -dir.dot(q.out)
			if want > 0.35 and absf(d.y) < 1.2 and Vector2(d.x, d.z).length() < (1.5 if top else 0.95) and global_position.y > q.bot.y - 1.2:
				ladder = q
				ladder_k = clampf((global_position.y - q.bot.y) / ln.y, 0.0, 0.95)
				_land_fall()
				if dead:
					ladder = {}
					return false
				break
		if ladder.is_empty():
			return false
	var ln2: Vector3 = ladder.top - ladder.bot
	fall_h = 0.0
	_fall_last = global_position
	var v := -input.y * LADDER_SPEED * cold_slow
	ladder_k += v * delta / ln2.length()
	velocity = Vector3.ZERO
	if controls_enabled and Keys.held("jump"):
		velocity = ladder.out * 2.5 + Vector3(0, 2.0, 0)
		ladder = {}
		ladder_cd = 0.6
		return false
	if ladder_k >= 1.0 or (ladder_k <= 0.0 and v < 0.0):
		var up := ladder_k >= 1.0
		var q: Vector3 = ladder.edge if up else ladder.bot + ladder.out * (LADDER_GAP + 0.2)
		var hit := _ray_ground(q + Vector3(0, 1.6, 0), q - Vector3(0, 2.5, 0))
		global_position = (hit.position if hit else q) + Vector3(0, 0.05, 0)
		_fall_last = global_position
		ladder = {}
		ladder_cd = 0.7
		return false
	ladder_k = maxf(ladder_k, 0.0)
	var want_pos: Vector3 = ladder.bot + ln2 * ladder_k + ladder.out * LADDER_GAP
	global_position = global_position.lerp(want_pos, 1.0 - exp(-14.0 * delta))
	model.rotation.y = lerp_angle(model.rotation.y, atan2(ladder.out.x, ladder.out.z), 1.0 - exp(-10.0 * delta))
	stamina = minf(STAMINA_MAX, stamina + REGEN * 0.5 * delta)
	_animate(delta, 0.0)
	# перебирает ножками
	var was := sin(walk_t)
	walk_t += absf(v) * delta * 3.2
	if signf(was) != signf(sin(walk_t)) and absf(v) > 0.1:
		_footstep(0.35)
	skel.set_bone_pose_rotation(B_LEG_L, _rot(0.5 + sin(walk_t) * 0.5, 0))
	skel.set_bone_pose_rotation(B_LEG_R, _rot(0.5 - sin(walk_t) * 0.5, 0))
	return true

var terrain: Node3D            # задаёт main.gd
var slick := 0.0               # под ногами голый лёд
var ice_slip := 0.0            # после удара пингвина: до этого момента горка совсем скользкая
var water_y := -INF            # уровень воды в проруби (icekingdom.gd)
var in_water := false
const DEER_CAUSE := "Олень-оборотень тебя растерзал…"
var death_cause := DEER_CAUSE
const ICE_ACCEL := 0.95        # насколько слабо держат ноги (на земле 14)
const ICE_DRAG := 0.55
const ICE_SLOPE := 0.42        # какая часть тяжести тянет вниз по льду
const ICE_MAX := 15.0

func _floor_slick() -> float:
	if terrain == null or not is_on_floor():
		return slick if not is_on_floor() and slick > 0.5 else 0.0
	for k in get_slide_collision_count():
		var c := get_slide_collision(k)
		if c.get_normal().y < 0.7 or c.get_collider() == null:
			continue
		if c.get_collider().has_meta("lake"):
			return 1.0
		if c.get_collider().has_meta("ground"):
			return terrain.ice_k(global_position.x, global_position.z)
		return 0.0
	return slick

## Ноги почти не держат: разгон и остановка медленные, со склона несёт. Остановиться — воткнуть ледорубы в лёд (_pull_ice).
func _ice_move(dir: Vector3, spd: float, delta: float) -> void:
	var v := Vector2(velocity.x, velocity.z)
	var n := get_floor_normal()
	var pull := Vector2(n.x, n.z) * GRAVITY * n.y * ICE_SLOPE
	if pull.length() < 0.55:
		pull = Vector2.ZERO
	# ледяная горка: вверх бежать почти нормально (чуть скользит); после удара пингвина — полностью скользко
	var on_slide: bool = terrain != null and terrain.slide_k(global_position.x, global_position.z) >= 0.3
	var grip_k := 1.0
	if on_slide and ice_slip <= 0.0:
		grip_k = 7.0
		pull *= 0.45
	v += pull * delta
	if dir.length() > 0.1:
		v = v.move_toward(Vector2(dir.x, dir.z) * spd, ICE_ACCEL * grip_k * spd * delta)
	else:
		v = v.move_toward(Vector2.ZERO, ICE_DRAG * delta)
	v = v.limit_length(ICE_MAX)
	velocity.x = v.x
	velocity.z = v.y

var _scr: AudioStreamPlayer
func _scrape() -> void:
	var on := grip == G_PULL and cling_ice and is_on_floor() and Vector2(velocity.x, velocity.z).length() > 1.0
	if on and _scr == null:
		_scr = AudioStreamPlayer.new()
		_scr.stream = SND_SCRAPE
		_scr.volume_db = -12.0
		add_child(_scr)
	if _scr and on and not _scr.playing:
		_scr.play()
	elif _scr and not on and _scr.playing:
		_scr.stop()

## Тестовый полёт: сквозь горы и стенки, по направлению взгляда.
## Пробел — вверх, Ctrl или C — вниз, Shift — очень быстро.
func set_flying(on: bool) -> void:
	flying = on
	velocity = Vector3.ZERO
	grip = G_NONE
	if not on:
		# если вылетели внутри горы — поставить на поверхность
		var hit := _ray_ground(global_position + Vector3.UP * 400.0, global_position + Vector3.DOWN * 5.0)
		if hit and hit.position.y > global_position.y - 0.5:
			global_position = hit.position + Vector3.UP * 0.6

func _fly(delta: float, input: Vector2) -> void:
	var b := Basis.from_euler(Vector3(cam_pitch, cam_yaw, 0))
	var v := b * Vector3(input.x, 0, input.y)
	if Input.is_physical_key_pressed(KEY_SPACE): v.y += 1
	if Input.is_physical_key_pressed(KEY_CTRL) or Input.is_physical_key_pressed(KEY_C): v.y -= 1
	v = v.limit_length(1.0) * (FLY_FAST if Input.is_physical_key_pressed(KEY_SHIFT) else FLY_SPEED)
	velocity = velocity.lerp(v, clampf(8.0 * delta, 0.0, 1.0))
	global_position += velocity * delta
	model.rotation.y = lerp_angle(model.rotation.y, cam_yaw, 10.0 * delta)
	rig.rotation = Vector3(cam_pitch, cam_yaw, 0)
	_animate(delta, 0.0)

## Куда смотрит игрок: из глаз героя по направлению камеры.
func _aim() -> Array:
	var from := rig.global_position
	var d := -camera.global_transform.basis.z
	return [from, d]

var on_ice := false             # за ледяной стеной снег на любой высоте (задаёт main.gd)
var no_grip: Callable          # точка, куда ледорубы не втыкаются (задаёт main.gd)
signal struck(target: Node3D, dir: Vector3)   # ударил ледорубами зверя
var beast_at: Callable         # beast_at.call(откуда, куда, дальше не смотреть) -> {node, pos} (задаёт main.gd)
var aim_beast: Node3D          # под прицелом зверь, до которого долетят руки
var strike_at: Node3D
var aim_ok := false           # прицел на чём-то, до чего долетят руки
var aim_point := Vector3.ZERO
var aim_dir := Vector3.FORWARD
var aim_n := Vector3.UP
var throw_buffer := 0.0       # нажатие запоминается ненадолго, если руки ещё заняты

func _ray(a: Vector3, b: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b, NO_FRIENDS)
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q)

## То же, но сквозь листву (что под деревом).
func _ray_ground(a: Vector3, b: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b, NO_FRIENDS)
	var ex: Array[RID] = [get_rid()]
	for i in 8:
		q.exclude = ex
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if hit.is_empty() or not hit.collider.has_meta("leaf"):
			return hit
		ex.append(hit.rid)
	return {}

## Что под прицелом не дальше range_m: {pos, normal, hit}. Ничего — точка в воздухе на этом расстоянии.
func look_at_point(range_m: float) -> Dictionary:
	var cam := camera.global_transform
	var cd := -cam.basis.z
	var from := cam.origin + cd * spring.get_hit_length()
	var hit := _ray_ground(from, from + cd * range_m)
	if hit:
		return {"pos": hit.position, "normal": hit.normal, "hit": true}
	return {"pos": from + cd * range_m, "normal": Vector3.UP, "hit": false}

## Откуда вылетает брошенный предмет: из руки, а если рука упёрлась в стену — от глаз.
func toss_from() -> Vector3:
	var eye := rig.global_position
	if not holding:
		return eye
	var hit := _ray_ground(eye, hold_xf.origin)
	return eye if hit else hold_xf.origin

## Сила броска: копится, пока держишь Q.
const CHARGE_S := 0.9
const TAP_S := 0.2            # короче — обычное нажатие: положить перед собой
var charge := -1.0             # сколько секунд держит; меньше нуля — не держит
var charge_item := ""
func charge_k() -> float:
	return clampf((charge - TAP_S) / CHARGE_S, 0.0, 1.0)

func _charge_step(delta: float) -> void:
	if charge < 0.0:
		return
	if charge_item == CARRY_ITEM:
		if not controls_enabled or carrying == null:
			charge = -1.0
			return
		charge += delta
		return
	# передумал: сменил предмет, тянется руками, упал, вышел в меню
	if not controls_enabled or survival == null or survival.held_id() != charge_item or not survival.can_toss():
		charge = -1.0
		return
	charge += delta

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_PAUSED:
		charge = -1.0

## Взмах руки при броске.
const TOSS_S := 0.26
var toss_t := 0.0
var toss_item := ""
func toss_swing(id: String) -> void:
	toss_t = TOSS_S
	toss_item = id

## Куда воткнутся ледорубы: ровно в точку под прицелом (центр экрана),
## если до неё долетают руки.
func _find_target() -> void:
	var eye := rig.global_position
	var cam := camera.global_transform
	var cd := -cam.basis.z
	var far := cam.origin + cd * (spring.spring_length + REACH + 2.0)
	var hit := _ray(cam.origin, far)
	aim_ok = hit and eye.distance_to(hit.position) <= REACH
	# гладкие отвесные скалы между локациями — ледорубы соскальзывают
	if aim_ok and no_grip.is_valid() and no_grip.call(hit.position):
		aim_ok = false
	# листва ледоруб не держит
	if aim_ok and hit.collider and hit.collider.has_meta("leaf"):
		aim_ok = false
	# направление прицела: туда руки летят и при промахе
	var look: Vector3 = hit.position if hit else cam.origin + cd * 1000.0
	aim_dir = (look - eye).normalized()
	if hit:
		aim_point = hit.position
		aim_n = hit.normal
		var on: Object = hit.collider
		aim_ice = on != null and (on.has_meta("lake") or (on.has_meta("ground") and terrain != null and terrain.ice_k(hit.position.x, hit.position.z) > 0.5))
	# зверь ближе стены — ледорубы бьют его
	aim_beast = null
	if beast_at.is_valid():
		var bh: Dictionary = beast_at.call(cam.origin, cd, cam.origin.distance_to(hit.position) if hit else far.distance_to(cam.origin))
		if bh and eye.distance_to(bh.pos) <= REACH:
			aim_beast = bh.node
			aim_ok = false
			aim_point = bh.pos
			aim_dir = (aim_point - eye).normalized()

## Воткнул ледорубы в скользкий лёд: подъезжает к ним и держится на месте.
var aim_ice := false           # под прицелом скользкий лёд
var cling_ice := false         # держится за лёд под ногами
var space_wait := false        # Пробелом отпустил — прыжок только со следующего нажатия
const CLING_GAP := 0.75        # ледорубы воткнуты перед собой
var grip_len := 0.0            # руки как верёвка: дальше этого от ледорубов не отъехать (только ближе)
const GRIP_BREAK := 1.5        # руки растянуло дальше REACH на столько — хват срывается (толчок, перенос)
func _pull_ice() -> bool:
	var dt := get_physics_process_delta_time()
	var to := anchor - global_position
	to.y = 0.0
	var far := to.length() - CLING_GAP
	var v := to.normalized() * (PULL_SPEED if far > 0.25 else 0.0)
	# держится за ледорубы — на склоне не съезжает; падение не копится (раньше вниз уносило сильнее, чем тянуло)
	floor_stop_on_slope = true
	var vy := -1.0
	if not is_on_floor():
		# в воздухе (сорвался с бугра, висит у уступа) — тянет прямо к ледорубам, и вверх тоже
		var up := anchor + Vector3.UP * 0.3 - global_position
		vy = up.normalized().y * PULL_SPEED if far > 0.25 else maxf(velocity.y - GRAVITY * dt, -PULL_SPEED)
	velocity = Vector3(v.x, vy, v.z)
	var y0 := global_position.y
	move_and_slide()
	_ice_rope()
	_track_fall(y0, dt)
	_scrape()
	if grip != G_PULL:
		return true
	if (far <= 0.25 and is_on_floor()) or grip_t > 1.5:
		velocity = Vector3.ZERO
		grip = G_HANG if is_on_floor() else G_NONE
		grip_t = 0.0
		_scrape()
	return true

## Руки не тянутся: отъехал от ледорубов дальше, чем был, — возвращает обратно по линии к ним.
func _ice_rope() -> void:
	var off := global_position - anchor
	var d := off.length()
	if d > grip_len + 0.02 and d > 0.01:
		move_and_collide(-off / d * (d - grip_len))
		d = global_position.distance_to(anchor)
	grip_len = minf(grip_len, maxf(d, 0.3))

## Бросок рук с ледорубами, рывок и висение. Возвращает true, если движением управляют ледорубы.
func _update_grip(delta: float, dir: Vector3) -> bool:
	throw_cd = maxf(0.0, throw_cd - delta)
	grip_t += delta
	if auto_climb > 0.0 and fmod(t, auto_climb) < delta and t > 0.5:
		want_throw = true
	_find_target()
	if want_throw and carrying != null:
		want_throw = false           # на руках друг — ледорубы не бросить
	if want_throw:
		throw_buffer = 0.3
		want_throw = false
	throw_buffer = maxf(0.0, throw_buffer - delta)
	var can := throw_cd <= 0.0 and grip != G_FLY and grip != G_PULL and grip != G_MISS and grip != G_STRIKE
	if throw_buffer > 0.0 and can:
		throw_buffer = 0.0
		throw_cd = 0.25
		if arms_frozen:
			pass   # руки замёрзли — не бросаются
		elif is_instance_valid(aim_beast) and grip != G_HANG and stamina >= MISS_COST * tire * 0.5:
			stamina = maxf(0.0, stamina - MISS_COST * tire)
			strike_at = aim_beast
			anchor = aim_point
			miss_dir = aim_dir
			grip = G_STRIKE
			grip_t = 0.0
		elif aim_ok and stamina >= THROW_COST * tire * 0.5:
			stamina = maxf(0.0, stamina - THROW_COST * tire)
			anchor = aim_point
			anchor_n = aim_n
			cling_ice = aim_ice and aim_n.y > cos(floor_max_angle)
			grip = G_FLY
			grip_t = 0.0
		else:
			stamina = maxf(0.0, stamina - MISS_COST * tire)
			miss_dir = aim_dir
			if grip != G_HANG:
				grip = G_MISS
				grip_t = 0.0
	# руки не резиновые: унесло дальше, чем они долетают, — хват срывается
	if (grip == G_PULL or grip == G_HANG) and rig.global_position.distance_to(anchor) > REACH + GRIP_BREAK:
		grip = G_NONE
		grip_t = 0.0
	match grip:
		G_NONE:
			if is_on_floor():
				stamina = minf(STAMINA_MAX, stamina + REGEN * delta)
			return false
		G_MISS:
			# руки вылетели и вернулись ни с чем
			if grip_t > 0.35:
				grip = G_NONE
			return false
		G_STRIKE:
			# удар по зверю: руки долетели — бьют и возвращаются
			if strike_at != null and grip_t > 0.14:
				if is_instance_valid(strike_at):
					struck.emit(strike_at, miss_dir)
				strike_at = null
			if grip_t > 0.38:
				grip = G_NONE
			return false
		G_FLY:
			# ледорубы летят к стене, герой ещё стоит
			velocity = velocity * 0.85 if is_on_floor() else velocity
			if not is_on_floor():
				velocity.y -= GRAVITY * delta
			var y0 := global_position.y
			move_and_slide()
			_track_fall(y0, delta)
			if grip == G_FLY and grip_t > 0.18:
				grip = G_PULL
				grip_t = 0.0
				grip_len = global_position.distance_to(anchor) + 0.1
				# зацепился за стену или край — спасся; за пол под ногами — всё равно удар
				if anchor_n.y <= cos(floor_max_angle) or anchor.y > global_position.y + 0.5:
					fall_h = 0.0
			return true
		G_PULL:
			# тянет к ледорубам: тело повисает чуть ниже точки удара
			if cling_ice:
				return _pull_ice()
			var target := anchor + anchor_n * 0.45 - Vector3(0, 1.0, 0)
			var to := target - global_position
			velocity = to.normalized() * PULL_SPEED if to.length() > 0.3 else Vector3.ZERO
			move_and_slide()
			if fall_h > 0.0 and is_on_floor():
				_land_fall()
				if grip != G_PULL:
					return true
			if to.length() < 0.35 or grip_t > 1.0:
				# если зацепился за пологое место — небольшой прыжок вперёд и дальше пешком
				if anchor_n.y > cos(floor_max_angle):
					_land_fall()
					var f := Vector3(-anchor_n.x, 0, -anchor_n.z)
					f = f.normalized() if f.length() > 0.01 else (Basis(Vector3.UP, cam_yaw) * Vector3.FORWARD)
					velocity = Vector3(0, 4.2, 0) + (Basis(Vector3.UP, cam_yaw) * Vector3.FORWARD) * 2.0
					grip = G_NONE
				else:
					velocity = Vector3.ZERO
					grip = G_HANG
					grip_t = 0.0
			return true
		G_HANG:
			stamina -= HANG_DRAIN * tire * delta
			velocity = Vector3.ZERO
			var jump := controls_enabled and Keys.held("jump")
			# держится сам, пока не нажмёшь Пробел или не кончатся силы
			if stamina <= 0.0 or arms_frozen:
				stamina = maxf(stamina, 0.0)
				grip = G_NONE
				return false
			if cling_ice:
				# на льду: стоит как вкопанный (со склона не съезжает); отнесло — подтягивается обратно;
				# лёд под ногами провалился — отпускает
				floor_stop_on_slope = true
				var th := anchor - global_position
				th.y = 0.0
				var hf := th.length() - CLING_GAP
				var hv := th.normalized() * minf(PULL_SPEED, hf * 6.0) if hf > 0.2 else Vector3.ZERO
				velocity = Vector3(hv.x, -1.0, hv.z)
				move_and_slide()
				_ice_rope()
				if not is_on_floor() or (jump and grip_t > 0.2):
					velocity = Vector3.ZERO
					grip = G_NONE
					space_wait = jump
					return false
				return true
			if jump and grip_t > 0.2 and stamina < HOP_COST * tire:
				grip = G_NONE      # на толчок сил нет — просто отпускает
				space_wait = true
				return false
			if jump and grip_t > 0.2:
				# толчок вверх по склону — короткий, чтобы не улетать
				stamina -= HOP_COST * tire
				velocity = Vector3(0, 5.2, 0) - Vector3(anchor_n.x, 0, anchor_n.z) * 1.5
				grip = G_NONE
				return false
			return true
	return false

func _rot(x: float, z: float) -> Quaternion:
	return Quaternion(Vector3.RIGHT, x) * Quaternion(Vector3.BACK, z)

func _footstep(loud := 1.0) -> void:
	loud *= steps_k
	if puppet and is_inside_tree():
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			loud *= clampf(1.0 - cam.global_position.distance_to(global_position) / 28.0, 0.0, 1.0)
	if loud < 0.02:
		return
	if feet == null:
		feet = AudioStreamPlayer.new()
		feet.max_polyphony = 2
		add_child(feet)
	var s: Array = STEPS[_surface()]
	# не тот же звук два раза подряд, громкость чуть гуляет — как у живых шагов
	var pick: AudioStream = s[0][randi() % s[0].size()]
	while pick == feet.stream:
		pick = s[0][randi() % s[0].size()]
	feet.stream = pick
	feet.pitch_scale = randf_range(0.9, 1.1)
	feet.volume_db = s[1] + linear_to_db(loud) + randf_range(-1.5, 1.0)
	feet.play()

## По чему идёт: звуки и громкость.
const STEPS := {"earth": [SND_EARTH, -16.0], "stone": [SND_STONE, -16.0], "snow": [SND_SNOW, -21.0], "ice": [SND_ICE, -21.0], "wood": [SND_WOOD, -18.0]}
const ROCK_NY := 0.79          # земля круче этого — уже скала (как цвет в terrain.gd)
var floor_wood := false        # под ногами доски
var floor_stone := false       # под ногами камень или пол пещеры, а не земля

func _surface() -> String:
	if slick > 0.5:
		return "ice"
	for k in get_slide_collision_count():
		var c := get_slide_collision(k)
		if c.get_normal().y > 0.7 and c.get_collider() != null:
			floor_stone = c.get_collider().has_meta("stone")
			floor_wood = c.get_collider().has_meta("wood")
			break
	if floor_wood:
		return "wood"
	var p := global_position
	if floor_stone or (terrain != null and terrain.in_cave(p.x, p.z)):
		return "stone"
	if on_ice or (p.y > SNOW_FROM if terrain == null else terrain.snow_at(p.x, p.z, p.y) > 0.5):
		return "snow"
	return "stone" if _fnormal().y < ROCK_NY else "earth"

func _animate(d: float, hs: float) -> void:
	HeroHat.spin(hat, d)
	head_look.idle(d)
	var on_floor := _floor()
	var moving := hs > 0.3 and on_floor
	if moving:
		walk_t += d * (4.5 + hs * 1.5)
		# шаг — когда нога опускается (каждые полпериода)
		var sn := int(floor(walk_t / PI))
		if sn != step_n:
			step_n = sn
			_footstep(clampf(hs / RUN, 0.4, 1.2))
	var amt := clampf(hs / WALK, 0.0, 1.4) if moving else 0.0
	var sw := sin(walk_t) * amt
	var k := minf(1.0, d * 12.0)
	var air := 0.0 if on_floor else 1.0
	# ножки
	# ножки махают вприпрыжку: нога вперёд с подскоком
	var kick := sin(walk_t) * amt
	a_leg.x = lerpf(a_leg.x, kick * 1.0 - absf(kick) * 0.15 if on_floor else -0.5, k * 1.4)
	a_leg.y = lerpf(a_leg.y, -kick * 1.0 - absf(kick) * 0.15 if on_floor else 0.35, k * 1.4)
	# тело переваливается
	# при беге его как будто тянет назад, при ходьбе идёт ровно
	var run_k := clampf((hs - WALK) / (RUN - WALK), 0.0, 1.0) if on_floor else 0.0
	a_body.x = lerpf(a_body.x, 0.32 * run_k, minf(1.0, d * 6.0))
	a_body.z = lerpf(a_body.z, sin(walk_t) * 0.1 * amt, k)
	a_body.y = 0.0

	_act_pose(d)
	var eb: Array = Emote.body(_em_vis, emote_t, _look_loc()) if _em_vis != "" else [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	var ee := smoothstep(0.0, 1.0, emote_env)
	if _em_vis == "dance" and first_person and not puppet and not remote:
		eb = eb.duplicate()
		eb[2] = 0.0      # от первого лица камера стоит: корпус не качаем и не крутим, иначе руки уезжают из кадра
		eb[6] = 0.0
	var tl_l := 0.0
	var tl_r := 0.0
	var tz_l := 0.0
	var tz_r := 0.0
	if trap_id >= 0 or trap_shake > 0.0:
		# зажатая нога: держится на месте при наклоне (коэффициент 1,0 вместо 0,8), дёргается при рывках; после выхода — встряхивает
		var tl := trap_leg - _act("lean") * 0.2 if trap_id >= 0 else sin(trap_shake * TAU * 8.0) * 0.5 * clampf(trap_shake / 0.3, 0.0, 1.0)
		if trap_side * TRAP_SIDE_SIGN < 0.0:
			tl_l = tl
			tz_l = trap_leg_z
		else:
			tl_r = tl
			tz_r = trap_leg_z
	skel.set_bone_pose_rotation(B_LEG_L, _rot(a_leg.x + _act("stance") * 0.4 - _act("lean") * 0.8 + eb[0] * ee + tl_l, tz_l))
	skel.set_bone_pose_rotation(B_LEG_R, _rot(a_leg.y - _act("stance") * 0.4 - _act("lean") * 0.8 + eb[1] * ee + tl_r, tz_r))
	_eat_pose(d)
	_em_twist = float(eb[6]) * ee
	_em_b = eb
	_em_ee = ee
	skel.set_bone_pose_rotation(B_BODY, Quaternion(Vector3.UP, _em_twist) * _rot(a_body.x + eat_lean + _act("lean") + eb[3] * ee, a_body.z + _act("side") + carry_tilt + eb[2] * ee))
	skel.set_bone_pose_position(B_BODY, BODY_ROOT + Vector3(0, a_body.y, 0))
	head.rotation.x = lerpf(head.rotation.x - _em_hx, sin(walk_t * 2.0) * 0.07 * amt + eat_head, k if eat_t <= 0.0 else minf(1.0, d * 22.0))
	head.rotation.z = lerpf(head.rotation.z - _em_hz, sin(walk_t) * 0.16 * amt + eat_chew * 0.07, k)
	if in_scene and not act.is_empty():
		_em_hx = 0.0
		_em_hz = 0.0
		head.rotation = Vector3(sin(walk_t * 2.0) * 0.05 * amt + _act("hp"), _act("hy"), sin(walk_t) * 0.09 * amt + _act("hr"))
	# подскок на каждом шаге (только визуально, ноги отрываются от земли)
	var hop := pow(absf(sin(walk_t)), 0.6) * 0.16 * minf(amt, 1.2) + float(eb[4]) * ee
	if trap_id >= 0:
		hop = 0.0
	_em_hz = float(eb[5]) * ee        # жест добавляется поверх сглаженного угла и в сглаживание не попадает (иначе наклон копится)
	_em_hx = float(eb[8]) * ee
	head.rotation.z += _em_hz
	head.rotation.x += _em_hx
	_hop_y = lerpf(_hop_y, hop, minf(1.0, d * 20.0))
	model.position.y = _hop_y + trap_off.y       # (раньше сдвиг рывка копился в самом lerp и тело «взлетало»)
	model.position.x = trap_off.x
	model.position.z = trap_off.z
	rig.position = Vector3(0, EYE_Y + model.position.y * 0.5, 0)
	if first_person:
		rig.position += Basis(Vector3.UP, model.rotation.y) * Vector3(0, 0, -0.3) + Vector3(0, -EYE_FP_DROP, 0)
		# от первого лица: кивок к ягоде и лёгкое жевание
		rig.position += Basis(Vector3.UP, cam_yaw) * Vector3(0, -absf(eat_chew) * 0.012, eat_lean * 0.16)
	if first_person and not puppet and helping != null and is_instance_valid(helping) and helping.head != null:
		var hp_w: Vector3 = helping.head.global_position
		var cw: Vector3 = rig.global_position
		if cw.distance_to(hp_w) < 0.5:
			rig.global_position = hp_w + (cw - hp_w).normalized() * 0.5       # камера не внутри головы того, кого разжимаешь
	camera.rotation = Vector3(eat_lean * 0.28 + eat_head * 0.12, 0, eat_chew * 0.010) if first_person else Vector3.ZERO
	if first_person and carrying != null and is_instance_valid(carrying):
		camera.rotation.z += 0.03 * carrying.struggle_wig      # друг брыкается — качает и несущего
	if trap_cam != Vector3.ZERO and first_person:
		camera.rotation += Vector3(trap_cam.x, 0, trap_cam.z)
		rig.position.y += trap_cam.y
	hit_shake = maxf(0.0, hit_shake - d * 2.2)
	knock_vis = maxf(0.0, knock_vis - d)
	if knock_vis > 0.0 and stars == null and head != null:
		stars = preload("res://scripts/stun_stars.gd").new()
		add_child(stars)
		stars.setup(head, _outline)
	if stars:
		stars.on = stun_t > 0.0 or knock_vis > 0.0
	var sh_k := shake + hit_shake * 3.0
	if sh_k > 0.0:
		rig.position += Vector3(sin(t * 61.0), sin(t * 47.0 + 1.0), sin(t * 53.0 + 2.0)) * 0.05 * sh_k
	# дыхание и плюх при приземлении
	squash = maxf(0.0, squash - d * 4.0)
	var breathe := 1.0 + sin(t * 2.2) * 0.015
	var sq := sin(squash * PI) * 0.22
	var cr := _act("crouch") * 0.16 + float(eb[7]) * ee * 0.14
	model.scale = Vector3(1.0 + sq + cr * 0.6, breathe - sq - cr, 1.0 + sq + cr * 0.6)
	# замерзает — дрожит
	var shiver := clampf((1.0 - cold_slow) / 0.45, 0.0, 1.0)
	model.rotation.z = (sin(t * 47.0) * 0.045 + sin(t * 29.0) * 0.02) * shiver
	if first_person and shiver > 0.0:
		rig.position += Vector3(sin(t * 53.0), sin(t * 41.0), 0) * 0.012 * shiver
	if trap_id >= 0 and trap_exit < 0.0:
		trap_ctr = trap_foot()        # по итоговой позе (ноги, сдвиг и сквош тела уже применены): капкан под ступнёй в каждом кадре
		trap_lift = _trap_foot_up
	_simulate_arms(d, sw, air)   # в самом конце: тело и камера уже на местах

## Поза из сценки: каждый канал — пружинка, поэтому движения с разгоном, лёгким перелётом и без рывков.
func _act_pose(d: float) -> void:
	if trap_id >= 0 and not in_scene:
		act = _trap_act()
		act_w = 16.0
		help_pose = 1.0
	elif helping != null and helping.trap_id >= 0 and not in_scene:
		act = _trap_help_act()
		act_w = 13.0
		help_pose = 1.0
	elif helping != null and not in_scene:
		act = {"crouch": 0.9, "lean": -0.34, "fwd": 0.55, "hp": -0.2}
		help_pose = 1.0
	elif help_pose > 0.0 and not in_scene:
		act = {"crouch": 0.0}       # выпрямляется
		help_pose = maxf(0.0, help_pose - d)
		if help_pose <= 0.0:
			act = {}
			_act_x = {}
			_act_v = {}
			act_w = 9.0
	if not in_scene and helping == null and help_pose <= 0.0:
		if knock_vis > 0.0:
			act = {"lean": KNOCK_LEAN, "arms": 1.3}
			_knock_ret = 0.7
		elif _knock_ret > 0.0:
			_knock_ret -= d
			act = {"lean": 0.0, "arms": 0.0}
			if _knock_ret <= 0.0:
				act = {}
				_act_x = {}
				_act_v = {}
	if act.is_empty() or not (in_scene or help_pose > 0.0 or knock_vis > 0.0 or _knock_ret > 0.0):
		return
	d = minf(d, 0.033)
	for k: String in ACTS:
		var x: float = _act_x.get(k, 0.0)
		var v: float = _act_v.get(k, 0.0)
		var w := act_w * (1.25 if k in ["hy", "hp"] else 1.0)      # голова раньше тела
		v += (w * w * (float(act.get(k, 0.0)) - x) - 2.0 * 0.68 * w * v) * d
		_act_x[k] = x + v * d
		_act_v[k] = v

var help_pose := 0.0
const KNOCK_LEAN := -0.52         # отброс: корпус отклоняется на ~30° (знак проверен кадрами)
func _act(k: String) -> float:
	return _act_x.get(k, 0.0)

## Куда тянется рука (головка ледоруба) или INF, если руки свободны.
func _grip_point(si: int, body_g: Transform3D) -> Vector3:
	var side := -1.0 if si == 0 else 1.0
	var right := body_g.basis.x.normalized()
	if not ladder.is_empty():
		# на лестнице перехватывает верёвки по очереди
		var ln: Vector3 = ladder.top - ladder.bot
		var y := global_position.y + 1.45 + 0.28 * sin(walk_t + (PI if si == 0 else 0.0))
		return ladder.bot + ln * ((y - ladder.bot.y) / ln.y) + right * side * 0.26
	match grip:
		G_FLY:
			var k := clampf(grip_t / 0.18, 0.0, 1.0)
			var start := body_g * (Vector3(SHOULDER.x * side, SHOULDER.y, SHOULDER.z) - BODY_ROOT)
			return start.lerp(anchor + right * side * 0.1, k)
		G_PULL, G_HANG:
			return anchor + right * side * 0.1
		G_STRIKE:
			var q := sin(clampf(grip_t / 0.38, 0.0, 1.0) * PI)
			var s0 := body_g * (Vector3(SHOULDER.x * side, SHOULDER.y, SHOULDER.z) - BODY_ROOT)
			return (s0 + miss_dir * 0.5).lerp(anchor, q) + right * side * 0.1
		G_MISS:
			var out := sin(clampf(grip_t / 0.35, 0.0, 1.0) * PI)
			var sh := body_g * (Vector3(SHOULDER.x * side, SHOULDER.y, SHOULDER.z) - BODY_ROOT)
			return sh + miss_dir * (0.5 + out * (REACH - 0.5)) + right * side * 0.1
	return Vector3.INF

## Как повернуть кисть: предмет в кулаке идёт вдоль axis (в сторону большого пальца), рука тянется вдоль arm.
func _hand_basis(si: int, axis: Vector3, arm: Vector3) -> Basis:
	var x := axis.normalized()
	var y := arm - x * arm.dot(x)
	if y.length() < 0.05:
		y = Vector3.DOWN - x * Vector3.DOWN.dot(x)
	y = y.normalized()
	# не даём запястью выворачиваться: кисть повёрнута между «ровно» и «поперёк»
	return Basis(x, y, x.cross(y))

## Куда смотрит рукоять ледоруба: в покое — вперёд, при ударе — вверх вдоль стены, клювом в стену.
func _axe_dir(reach: Vector3, fwd: Vector3, out := Vector3.ZERO) -> Vector3:
	if reach == Vector3.ZERO:
		return (fwd * 0.86 + Vector3.UP * 0.5 + out * 0.35).normalized()
	var up := Vector3.UP - reach * reach.y
	if up.length() < 0.2:
		up = -fwd if reach.y > 0.0 else fwd
	return (up.normalized() * 0.92 + reach * 0.4).normalized()

const PICK_OUT := 0.16         # на сколько клюв выступает вперёд от рукояти

## Запястье там, где сейчас кончается рукав (по костям).
func _wrist(si: int, rest_dir: Vector3) -> Vector3:
	return skel.global_transform * (skel.get_bone_global_pose(B_ARM0[si] + ARM_BONES - 1) * (rest_dir * bone_len))

## Кисть в конце рукава; возвращает точку хвата.
func _place_hand(si: int, b: Basis, rest_dir: Vector3, curl: float, d: float, shape := []) -> Vector3:
	var hd: Node3D = hands[si]
	hd.global_transform = Transform3D(b, _wrist(si, rest_dir))
	hd.want = curl
	hd.shape = shape
	hd.update(d)
	return hd.global_transform * hd.grip_local()

## Ледоруб в кулаке. reach — направление удара (ноль — покой).
func _place_axe(si: int, at: Vector3, shaft: Vector3, reach: Vector3) -> void:
	var y := shaft
	var ref := -reach if reach != Vector3.ZERO else Vector3.UP
	var x := y.cross(ref).normalized()
	var z := x.cross(y).normalized()
	axes[si].global_transform = Transform3D(Basis(-x, y, -z), at - y * AXE_GRIP)
	axe_tip[si] = at + y * (AXE_LEN - AXE_GRIP) + reach * PICK_OUT

## Руки-шланги: цепочка точек с инерцией, гравитацией и сопротивлением воздуха.
func _simulate_arms(d: float, sw: float, air: float) -> void:
	if d <= 0.0:
		return
	# доедает последнюю ягоду — ячейка уже пуста, а рука ещё занята
	var item := eat_id if eat_t > 0.0 else hold_item
	toss_t = maxf(0.0, toss_t - d)
	if toss_t > 0.0:
		item = toss_item
	if _em_vis != "":
		item = ""          # на время жеста вещь из руки убирается (потом рука поднимет её снова)
	var body_basis := Basis(Quaternion(Vector3.UP, _em_twist) * _rot(a_body.x + eat_lean + _act("lean") + float(_em_b[3]) * _em_ee, a_body.z + _act("side") + carry_tilt + float(_em_b[2]) * _em_ee))
	var body_g := skel.global_transform * Transform3D(body_basis, BODY_ROOT + Vector3(0, a_body.y, 0))
	var sk_inv := skel.global_transform.affine_inverse()
	var hv := Vector3(velocity.x, 0, velocity.z)
	hv_smooth = hv_smooth.lerp(hv, minf(1.0, d * 5.0))
	# на ходу руки мягкие, а когда стоит — быстро успокаиваются
	var move_k := clampf(hv.length() / WALK, 0.0, 1.0)
	var damp := 0.88
	var stiff := 0.035
	var fwd := model.global_transform.basis * Vector3.FORWARD
	var ground_y := global_position.y + 0.12
	var body_inv := body_g.affine_inverse()
	var torso_r := TORSO_R
	var torso_c := Vector3(0, 0.56, 0) - BODY_ROOT
	for si in 2:
		var side := -1.0 if si == 0 else 1.0
		var sh_local := Vector3(SHOULDER.x * side, SHOULDER.y, SHOULDER.z) - BODY_ROOT
		var rest_dir := (Vector3(HAND.x * side, HAND.y, HAND.z) - Vector3(SHOULDER.x * side, SHOULDER.y, SHOULDER.z)).normalized()
		# в покое рука свободно висит вниз (HANG), внутрь не загибается
		var shoulder := body_g * sh_local
		var pts: PackedVector3Array = arm_pts[si]
		var prev: PackedVector3Array = arm_prev[si]
		# перенесли в другое место — рука начинает заново, а не летит следом
		if arm_ready and shoulder.distance_squared_to(shoulder_prev[si]) > 4.0:
			pts.resize(0)
			shoulder_prev[si] = shoulder
		if not arm_ready or pts.size() != ARM_SEGS + 1:
			pts.resize(ARM_SEGS + 1)
			prev.resize(ARM_SEGS + 1)
			for j in ARM_SEGS + 1:
				if j > 0:
					pts[j] = pts[j - 1] + (body_g.basis * Vector3(HANG[j - 1].x * side, HANG[j - 1].y, 0.0)).normalized() * seg_len
				else:
					pts[j] = shoulder
				prev[j] = pts[j]
		pts[0] = shoulder
		prev[0] = shoulder
		# силы: тяжесть, руки отстают назад при ходьбе, раскачка в такт шагам, в прыжке — вверх
		var acc := Vector3(0, -9.8, 0) - hv_smooth * 0.9 + fwd * (sw * side * 4.0) + Vector3(0, 14.0, 0) * air + body_g.basis.x * side * 6.0 * air \
			+ Vector3(0, 11.5, 0) * _act("arms") + body_g.basis.x * side * 7.0 * _act("arms") + fwd * 11.0 * _act("fwd") + Vector3(0, 8.0, 0) * _act("fwd")
		var ak := clampf(_act("arms") / 2.0, 0.0, 1.5) if trap_id >= 0 else 0.0
		for j in range(1, ARM_SEGS + 1):
			var cur := pts[j]
			var vel := (cur - prev[j]) * damp
			prev[j] = cur
			pts[j] = cur + vel + acc * d * d
			# мягкая упругость, чтобы рука не была совсем верёвкой
			var hang: Vector2 = HANG[j - 1]
			var up_dir: Vector3 = body_g.basis * Vector3(side * 0.7, 1.3, -0.3) * ak       # руки вверх-в стороны (канал arms): тянем цель, а не только силу
			var target := pts[j - 1] + (body_g.basis * Vector3(hang.x * side, hang.y, 0.0) + up_dir).normalized() * seg_len
			pts[j] = pts[j].lerp(target, [0.6, 0.3, 0.1][j - 1] if j < 4 else stiff)   # у тела держит направление, дальше мягкая
		var touch := PackedByteArray()
		touch.resize(ARM_SEGS + 1)
		var rel: Vector3 = shoulder - shoulder_prev[si] if arm_ready else Vector3.ZERO
		shoulder_prev[si] = shoulder
		for it in 4:
			for j in range(1, ARM_SEGS + 1):
				var v := (pts[j] - pts[j - 1]).normalized()
				# гнётся мягко, но не складывается пополам сама на себя
				if j > 1:
					var before := (pts[j - 1] - pts[j - 2]).normalized()
					var dt := v.dot(before)
					if dt < 0.35:
						v = (v + before * (0.35 - dt)).normalized()
						if v.dot(before) < 0.0:
							v = (v + before * 1.2).normalized()
				if v.length() < 0.5:
					v = Vector3.DOWN
				pts[j] = pts[j - 1] + v * seg_len
				if pts[j].y < ground_y:
					touch[j] = 1
					pts[j].y = ground_y
				# рука ложится по круглому животу, а не проходит сквозь него
				var lp := body_inv * pts[j]
				var q := (lp - torso_c) / torso_r
				if j > 1 and q.length() < 1.0:   # у плеча рукав внутри тела
					var out_p := body_g * (q.normalized() * torso_r + torso_c)
					touch[j] = 1
					pts[j] = out_p
		# упёрлась в живот или землю — мягко гасится, не отскакивает; слишком резких взмахов нет
		for j in range(1, ARM_SEGS + 1):
			var vr: Vector3 = pts[j] - prev[j] - rel
			if touch[j]:
				vr *= 0.6
			prev[j] = pts[j] - rel - vr.limit_length(0.008 * j + 0.006)
		# руки выброшены вперёд: тянутся прямо к ледорубам
		var th := _trap_hands()
		if th.size() == 2:
			# руки на дугах капкана (свои или друга): кисть прицельно на кромке дуги
			arm_pts[si] = pts
			arm_prev[si] = prev
			var hp_t: Vector3 = th[si]
			var elb_t := (shoulder + hp_t) * 0.5 + body_g.basis.x * side * 0.12 + Vector3(0, 0.1, 0)
			var cpt := PackedVector3Array()
			cpt.resize(ARM_BONES + 1)
			for j in ARM_BONES + 1:
				var kk := float(j) / ARM_BONES
				cpt[j] = shoulder * (1.0 - kk) * (1.0 - kk) + elb_t * 2.0 * kk * (1.0 - kk) + hp_t * kk * kk
			_bones_from_points(si, cpt, body_basis, rest_dir, sk_inv)
			var chb_t := _palm_basis(Vector3.DOWN, (hp_t - elb_t).normalized())
			_place_hand(si, chb_t, rest_dir, 0.5, d)
			axes[si].visible = false
			continue
		var reach_pt := _grip_point(si, body_g)
		if reach_pt == Vector3.INF and (carrying != null or net_carry) and grip == G_NONE and not limp():
			# друг на руках: обе руки согнуты и подведены под его тело (он лежит поперёк)
			arm_pts[si] = pts
			arm_prev[si] = prev
			var yb := Basis(Vector3.UP, carry_yaw())
			var base := global_position      # одна формула с телом друга (carry_pos), и от первого лица, и со стороны
			# обе кисти под подмышками друга, который висит перед грудью спиной к несущему
			# подмышки: по бокам груди (рукав у тела друга), ниже плеч, не у головы
			var friend_b: CharacterBody3D = carrying if carrying != null else carry_node
			# цель рук — настоящая кукла друга (если она у этого клиента есть), иначе та же формула
			var fp_pos := friend_b.global_position if (friend_b != null and is_instance_valid(friend_b)) else carry_pos(base, carry_yaw())
			var hp := fp_pos + yb * Vector3(side * 0.36, 0.42, 0.25)
			var elb := fp_pos + yb * Vector3(side * 0.48, 0.40, 0.55)
			if friend_b != null and is_instance_valid(friend_b) and friend_b.struggle_k > 0.0:
				var fm: Transform3D = friend_b.model.global_transform
				hp = hp.lerp(fm * Vector3(side * 0.36, 0.42, 0.25), friend_b.struggle_k)
				elb = elb.lerp(fm * Vector3(side * 0.48, 0.40, 0.55), friend_b.struggle_k)
			var cp := PackedVector3Array()
			cp.resize(ARM_BONES + 1)
			for j in ARM_BONES + 1:
				var k := float(j) / ARM_BONES
				cp[j] = shoulder * (1.0 - k) * (1.0 - k) + elb * 2.0 * k * (1.0 - k) + hp * k * k
			var cdir := (cp[ARM_BONES] - cp[ARM_BONES - 4]).normalized()
			_bones_from_points(si, cp, body_basis, rest_dir, sk_inv)
			# открытая ладонь прижата к боку друга, пальцы вперёд-вверх вдоль рёбер
			var chb := _palm_basis(yb * Vector3(-side, 0.0, 0.25), yb * Vector3(0, 0.5, -1.0))
			_place_hand(si, chb, rest_dir, 0.12, d)
			axes[si].visible = false
			continue
		if si == 1:
			# взял или убрал предмет — рука поднимается и опускается плавно, без скачка
			var want_hold := 1.0 if item != "" and reach_pt == Vector3.INF else 0.0
			hold_k = 0.0 if reach_pt != Vector3.INF else move_toward(hold_k, want_hold, d / HOLD_S)
			if item != "":
				hold_last = item
			var tilt_want := CARRY_TILT * smoothstep(0.0, 1.0, hold_k) if hold_last == "boombox" and not first_person else 0.0
			carry_tilt = move_toward(carry_tilt, tilt_want, d * 0.3)
		if reach_pt == Vector3.INF and si == 1 and (item != "" or hold_k > 0.0):
			arm_pts[si] = pts
			var simp := pts
			arm_prev[si] = prev
			pts = simp.duplicate()
			var hk := smoothstep(0.0, 1.0, hold_k)
			# правая рука держит предмет чуть впереди и сбоку; левая — с ледорубом, как обычно
			var hq: Dictionary = hold_style("camera_selfie" if hold_last == "camera" and selfie else hold_last)
			var off: Vector3 = HOLD_FUEL if hold_last in ["fuel", "drywood"] else hq.get("tp", HOLD_AT)
			var rt := body_g.basis.x.normalized()
			if first_person:
				off = hq.get("fp", HOLD_FP.get(hold_last, HOLD_FP["fuel"]))
			var snap_off := hold_k < 0.15 or first_person != hold_fp
			hold_fp = first_person
			hold_off = off if snap_off else hold_off.lerp(off, minf(1.0, d * 14.0))
			var hp := body_g * hold_off
			if first_person:
				var yb := Basis(Vector3.UP, cam_yaw)
				rt = yb.x
				var bob := Vector3(sin(walk_t) * 0.012, -absf(sin(walk_t)) * 0.016, 0.0) * move_k
				hp = rig.global_position + yb * (hold_off + bob)
			hp += _hold_idle(hold_last, rt)
			if charge >= 0.0:
				# замахивается: рука отходит назад, на полной силе дрожит
				var ck := smoothstep(0.0, 1.0, charge_k())
				var tr := Vector3(sin(t * 61.0), cos(t * 53.0), 0.0) * 0.004 * smoothstep(0.7, 1.0, ck)
				hp += (Basis(Vector3.UP, cam_yaw)) * (Vector3(0.05, 0.06, 0.2) * ck + tr)
			if toss_t > 0.0:
				# взмах: рука вылетает вперёд и вверх
				var tk := sin(clampf(toss_t / TOSS_S, 0.0, 1.0) * PI)
				hp += (Basis(Vector3.UP, cam_yaw) * Basis(Vector3.RIGHT, cam_pitch)) * Vector3(-0.10, 0.16, -0.42) * tk
			# от первого лица локоть опущен, чтобы рукав не закрывал кисть
			var bow := (rt * 0.10 + Vector3.DOWN * 0.22) if first_person else rt * 0.06
			for j in ARM_SEGS + 1:
				var k := float(j) / ARM_SEGS
				pts[j] = shoulder.lerp(hp, k) + bow * 6.75 * k * (1.0 - k) * (1.0 - k)   # у кисти рука прямая
			if eat_hand > 0.0:
				# подносит ягоду ко рту: локоть вперёд и в сторону, кисть повёрнута к лицу
				var mouth := _mouth() if first_person else body_g * (head.transform * Head.MOUTH)
				var b := Basis(Vector3.UP, cam_yaw) if first_person else body_g.basis.orthonormalized()
				var wrist := mouth + b * (Vector3(0.13, -0.10, -0.12) if first_person else Vector3(0.13, -0.11, -0.14))
				var elbow := wrist + b * (Vector3(0.22, -0.24, -0.10) if first_person else Vector3(0.26, -0.22, -0.16))
				for j in ARM_SEGS + 1:
					var k := float(j) / ARM_SEGS
					var q := shoulder * (1.0 - k) * (1.0 - k) + elbow * 2.0 * k * (1.0 - k) + wrist * k * k
					pts[j] = pts[j].lerp(q, eat_hand)
			for j in ARM_SEGS + 1:
				pts[j] = simp[j].lerp(pts[j], hk)
			axes[si].visible = item == "" and not no_axes and not _trap_busy()
			pts = _rubber(pts, 1.0 - hk, body_g)
			_bones_from_points(si, pts, body_basis, rest_dir, sk_inv)
			# запястье прямое: кисть продолжает руку. Жаровню держит за ручку сверху,
			# ветки — сбоку, как факел: большой палец сверху, ладонь к себе
			var arm_d := (pts[ARM_BONES] - pts[ARM_BONES - 2]).normalized()
			var hf := (Basis(Vector3.UP, cam_yaw) * Vector3.FORWARD) if first_person else fwd
			var ax := -rt if hold_last == "brazier" else (Vector3.UP * 0.92 - rt * 0.38)
			if hq.has("ax"):
				var a: Vector3 = hq.ax
				ax = rt * a.x + Vector3.UP * a.y + hf * a.z
				if hold_last == "boombox" and first_person:
					ax = (rt + hf * 0.25).normalized()  # от первого лица динамики к глазам (рука справа — рукав идёт снизу и не закрывает их)
			ax = (ax - arm_d * ax.dot(arm_d)).normalized()
			if hold_last in ["fuel", "drywood"]:
				ax = (ax + arm_d * 0.22).normalized()
			var rest_shaft := _axe_dir(Vector3.ZERO, fwd, body_g.basis.x.normalized())
			var rest_hb := _hand_basis(si, rest_shaft, pts[ARM_BONES] - pts[ARM_BONES - 4])
			var hold_hb := _hand_basis(si, ax, arm_d)
			var tmh := Time.get_ticks_msec() * 0.001
			match hq.get("kind", "fist"):
				"palm":
					# ладонь вверх, чуть повёрнута к глазам; пальцы вперёд и немного внутрь
					var wob := Vector3(sin(tmh * 0.9), 0, cos(tmh * 0.7)) * 0.06 if hold_last == "compass" else Vector3.ZERO
					hold_hb = _palm_basis(Vector3.UP * 0.9 - hf * 0.4 + rt * 0.1 + wob, hf - rt * 0.35)
				"hang":
					# кисть костяшками вперёд, ладонь вниз и внутрь — держит щепотью
					hold_hb = _palm_basis(Vector3.DOWN * 0.55 - rt * 0.75, hf * 0.9 + Vector3.DOWN * 0.2)
				"string":
					# поднята, ладонь внутрь, пальцы вверх — держит верёвочку
					hold_hb = _palm_basis(-rt + hf * 0.2, Vector3.UP * 0.75 + hf * 0.6)
			var fingers: Array = hq.get("fingers", [])
			if _grip_fit.has(hold_last) and item != "":
				fingers = _grip_fit[hold_last].f      # пальцы согнуты ровно до касания вещи
				hands[si].thumb_tgt = _grip_fit[hold_last].tt
			else:
				hands[si].thumb_tgt = []
			if hold_last == "bird" and not fingers.is_empty():
				# сжал птицу — пальцы смыкаются
				var sq := squeeze_k()
				# сжал — пальцы стискиваются ровно настолько, насколько сдавило тельце (не насквозь)
				fingers = [minf(fingers[0] + 0.16 * sq, 1.0), minf(fingers[1] + 0.16 * sq, 1.0), minf(fingers[2] + 0.16 * sq, 1.0), minf(fingers[3] + 0.12 * sq, 1.0)]
			hold_xf = Transform3D(Basis(rest_hb.get_rotation_quaternion().slerp(hold_hb.get_rotation_quaternion(), hk)), Vector3.ZERO)
			hold_xf.origin = _place_hand(si, hold_xf.basis, rest_dir, 1.0 if item in ["", "brazier"] else 0.85, d,
				fingers if item != "" and hk > 0.5 else [])
			if item == "":
				_place_axe(si, hold_xf.origin, hold_xf.basis.x, Vector3.ZERO)
			continue
		var reach := Vector3.ZERO
		if reach_pt != Vector3.INF and (reach_pt - shoulder).length() > 0.1:
			reach = (reach_pt - shoulder).normalized()
		var shaft := _axe_dir(reach, fwd, body_g.basis.x.normalized() * side)   # чуть наружу, мимо живота
		var hb := Basis()
		if reach != Vector3.ZERO:
			# вся рука вытягивается целиком: запястье так, чтобы клюв попал в точку
			hb = _hand_basis(si, shaft, reach)
			var wrist: Vector3 = reach_pt - reach * PICK_OUT - shaft * (AXE_LEN - AXE_GRIP) - hb * hands[si].grip_local()
			var to := wrist - shoulder
			var hand_d := maxf(to.length(), 0.15)
			var hand := shoulder + to.normalized() * hand_d
			for j in ARM_SEGS + 1:
				pts[j] = shoulder.lerp(hand, float(j) / ARM_SEGS)
				prev[j] = pts[j]
		arm_pts[si] = pts
		arm_prev[si] = prev
		var line := _rubber(pts, 1.0, body_g) if reach == Vector3.ZERO else _reach_line(pts, body_g * (Vector3(ARM_OUT.x * side, ARM_OUT.y, 0.0) - BODY_ROOT))
		var emo := {}
		if _em_vis != "" and reach == Vector3.ZERO:
			emo = _emote_arm(si, side, line, shoulder, d)      # жест: рука ведётся пружинкой к своей позе
			if not emo.is_empty() and emo.w > 0.0:
				line = emo.line
		_bones_from_points(si, line, body_basis, rest_dir, sk_inv)
		if reach == Vector3.ZERO:
			hb = _hand_basis(si, shaft, line[ARM_BONES] - line[ARM_BONES - 4])
		if not emo.is_empty() and emo.w > 0.02:
			var ew: float = emo.w
			var eq: Quaternion = hb.get_rotation_quaternion().slerp(emo.basis.get_rotation_quaternion(), ew)
			_place_hand(si, Basis(eq), rest_dir, lerpf(1.0, emo.curl, ew), d, emo.shape if ew > 0.5 else [])
			axes[si].visible = false
		else:
			_place_axe(si, _place_hand(si, hb, rest_dir, 1.0, d), shaft, reach)
			axes[si].visible = not no_axes and _em_vis == "" and not _trap_busy()     # на время жеста ледоруб в другой руке тоже убран
	arm_ready = true
	# предмет в руках
	holding = item != "" and grip == G_NONE and toss_t <= 0.0
	if item == "fuel" and holding:
		if held_sticks == null:
			held_sticks = _make_sticks()
		held_sticks.visible = true
		held_sticks.global_transform = hold_xf * Transform3D(Basis(), Vector3(-0.03, 0.005, 0.024))
	elif held_sticks:
		held_sticks.visible = false
	_show_loot(item)
	_worn_tick(item)
	_grip_apply(item)
	_eat_show()
	if item == "berry" and holding and (eat_t <= 0.0 or eat_t < EAT_S * 0.2 and hold_item == "berry"):
		if held_berry == null:
			held_berry = Node3D.new()
			held_berry.top_level = true
			add_child(held_berry)
			held_berry.add_child(preload("res://scripts/items_look.gd").berries(0.045, 0.005))
		held_berry.visible = true
		held_berry.global_transform = hold_xf * Transform3D(Basis.from_scale(Vector3.ONE * clampf(1.0 - eat_t / (EAT_S * 0.2), 0.05, 1.0)), Vector3(0.0, 0.06, 0.02))
	elif held_berry:
		held_berry.visible = false

## Длина кривой Безье плечо→ctl→кисть по точкам кожи рукава.
func _bez_len(a: Vector3, c: Vector3, h: Vector3) -> float:
	var tot := 0.0
	var prev := a
	for j in range(1, ARM_BONES + 1):
		var k := float(j) / ARM_BONES
		var q := a * (1.0 - k) * (1.0 - k) + c * 2.0 * k * (1.0 - k) + h * k * k
		tot += prev.distance_to(q)
		prev = q
	return tot

## Куда смотрит игрок, в системе тела (x вправо, y вверх, z вперёд).
func _look_loc() -> Vector3:
	var yi := Basis(Vector3.UP, model.global_rotation.y).inverse()
	var lk: Vector3 = yi * (Basis(Vector3.UP, cam_yaw) * Basis(Vector3.RIGHT, cam_pitch) * Vector3.FORWARD)
	return Vector3(lk.x, lk.y, -lk.z)

## Рука во время жеста: цель из hero_emote.gd, кисть догоняет её пружинкой (болтается, перелетает), локоть — дугой.
## Возвращает {w: вес жеста 0…1, line: точки руки, basis: кисть, curl, shape}.
func _emote_arm(si: int, side: float, line: PackedVector3Array, shoulder: Vector3, d: float) -> Dictionary:
	var yb := Basis(Vector3.UP, model.global_rotation.y)
	var yi := yb.inverse()
	var lk := _look_loc()
	var P: Dictionary = Emote.pose(_em_vis, emote_t, side, lk, first_person and not puppet and not remote)
	var on: bool = P.on and emote != ""
	var w: float = _em_w[si]
	if w <= 0.001:
		var rel: Vector3 = yi * (line[ARM_BONES] - shoulder)       # начинаем с того места, где рука сейчас
		_em_p[si] = Vector3(rel.x * side, rel.y, -rel.z)
		_em_v[si] = Vector3.ZERO
	w = move_toward(w, 1.0 if on else 0.0, d / 0.22)
	_em_w[si] = w
	if not P.on:
		_em_w[si] = 0.0
		return {}
	var p: Vector3 = _em_p[si]
	var v: Vector3 = _em_v[si]
	var dt := minf(d, 0.033)
	v += (float(P.k) * (P.h - p) - float(P.c) * v) * dt
	p += v * dt
	_em_p[si] = p
	_em_v[si] = v
	var hw := shoulder + yb * Vector3(p.x * side, p.y, -p.z)
	var reach := hw - shoulder
	var arm_l := (HAND - SHOULDER).length()                # рука в покое (0.585): настоящую длину не тянем
	var cap := 0.80 if (first_person and not puppet and not remote) else 0.58     # свой герой от первого лица: рука тянется дальше, чтобы кисть была в кадре
	var soft := cap * 0.85
	if reach.length() > soft:      # плавно, без излома: кисть не дальше 0.58 от плеча
		var ov := reach.length() - soft
		hw = shoulder + reach.normalized() * (soft + (cap - soft) * tanh(ov / (cap - soft)))
	# «локоть»: bow задаёт только сторону изгиба; величину подбираем бинарным поиском, чтобы длина руки была ≈ как в покое
	var chord := hw - shoulder
	var cd := chord.normalized()
	var bow: Vector3 = P.bow
	var bw: Vector3 = yb * Vector3(bow.x * side, bow.y, -bow.z)
	bw -= cd * bw.dot(cd)
	if bw.length() < 0.05:
		bw = Vector3.DOWN - cd * cd.dot(Vector3.DOWN)
	bw = bw.normalized()
	var mid := (shoulder + hw) * 0.5
	var m := 0.0
	if chord.length() < arm_l * 0.99:
		var lo := 0.0
		var hi := 0.45
		for it in 8:
			m = (lo + hi) * 0.5
			if _bez_len(shoulder, mid + bw * m * 2.0, hw) < arm_l:
				lo = m
			else:
				hi = m
	var ctl := mid + bw * m * 2.0
	em_len_max[si] = maxf(em_len_max[si], _bez_len(shoulder, ctl, hw))
	var ws := smoothstep(0.0, 1.0, w)
	var out := PackedVector3Array()
	out.resize(ARM_BONES + 1)
	for j in ARM_BONES + 1:
		var k := float(j) / ARM_BONES
		var q := shoulder * (1.0 - k) * (1.0 - k) + ctl * 2.0 * k * (1.0 - k) + hw * k * k
		out[j] = line[j].lerp(q, ws)
	var pn: Vector3 = P.palm
	var fg: Vector3 = P.fing
	var pw := yb * Vector3(pn.x * side, pn.y, -pn.z)
	if not hands[si].right:
		pw = -pw          # у левой кисти ладонь смотрит в −Z (модель зеркальная, см. hero_hand.gd)
	var hb := _palm_basis(pw, yb * Vector3(fg.x * side, fg.y, -fg.z))
	return {"w": ws, "line": out, "basis": hb, "curl": P.curl, "shape": P.shape}

## Вещь-лут в руке. Пока ест — её кусочек летит в рот; термос подносит ко рту и наклоняет.
const Loot := preload("res://scripts/loot.gd")
const LootLook := preload("res://scripts/loot_look.gd")
## Как держит каждую вещь (02.12.2026, «у каждой вещи своё держание»).
## kind: fist — в кулаке, вещь идёт вдоль большого пальца; palm — лежит на раскрытой ладони (ладонь вверх, пальцы обхватывают);
## hang — щепотью, вещь свисает и качается; string — за верёвочку, вещь парит над рукой.
## fingers — [мизинец, средний, указательный, большой]: 0 — прямой, 1 — согнут. fp/tp — где кисть (от глаз / от тела).
## ax — куда смотрит вещь в кулаке: (вправо, вверх, вперёд). lift — насколько вещь над ладонью (доля размера).
const HOLDS := {
	"jerky": {"fingers": [0.95, 0.92, 0.62, 0.7], "ax": Vector3(-0.25, 0.9, 0.35)},
	"chocolate": {"fingers": [0.85, 0.75, 0.55, 0.55], "ax": Vector3(-0.3, 0.95, 0.1)},
	# записки путника (20.12.2026): за корешок, обложкой к себе
	"notebook": {"fingers": [0.9, 0.88, 0.8, 0.8], "ax": Vector3(-0.3, 0.95, 0.1)},
	"thermos": {"fingers": [0.75, 0.72, 0.7, 0.75], "ax": Vector3(-0.1, 1.0, 0.0), "fp": Vector3(0.30, -0.40, -0.55), "tp": Vector3(0.36, 0.0, -0.40)},
	"marshmallow": {"fingers": [1.0, 0.98, 0.95, 0.95], "ax": Vector3(-0.3, 0.9, 0.45)},
	"icicle": {"fingers": [1.0, 0.98, 0.95, 0.9], "ax": Vector3(-0.2, 0.9, 0.4)},
	"icicle_lit": {"fingers": [1.0, 0.98, 0.95, 0.9], "ax": Vector3(-0.15, 0.85, 0.55), "fp": Vector3(0.30, -0.22, -0.64), "tp": Vector3(0.40, 0.40, -0.45)},
	"pickaxe": {"fingers": [1.0, 1.0, 0.98, 0.95], "ax": Vector3(-0.35, 0.55, 0.8), "fp": Vector3(0.38, -0.42, -0.60), "tp": Vector3(0.44, -0.05, -0.38)},
	# перцы — в кулаке у себя, хвостиком вверх (раньше свисали из вытянутой руки и в виде сбоку утыкались в живот)
	"pepper": {"fingers": [1.0, 0.98, 0.95, 0.9], "ax": Vector3(-0.2, 0.9, 0.4), "fp": Vector3(0.30, -0.32, -0.52)},
	"dragonpepper": {"fingers": [1.0, 0.98, 0.95, 0.9], "ax": Vector3(-0.2, 0.9, 0.4), "fp": Vector3(0.30, -0.32, -0.52)},
	"mittens": {"kind": "hang", "drop": 0.36, "flip": true, "fingers": [0.95, 0.92, 0.72, 0.8], "fp": Vector3(0.16, -0.24, -0.56), "tp": Vector3(0.62, 0.42, -0.95)},
	"cloud": {"kind": "string", "fingers": [0.95, 0.9, 0.5, 0.6], "fp": Vector3(0.30, -0.30, -0.62), "tp": Vector3(0.42, 0.30, -0.36)},
	"jelly": {"kind": "palm", "lift": 0.31, "fingers": [0.3, 0.25, 0.2, 0.15], "fp": Vector3(0.20, -0.33, -0.50), "tp": Vector3(0.28, 0.08, -0.42)},
	"ember": {"kind": "palm", "lift": 0.75, "fingers": [0.45, 0.4, 0.35, 0.25], "fp": Vector3(0.20, -0.32, -0.50), "tp": Vector3(0.28, 0.08, -0.42)},
	# снежок (scripts/snowballs.gd): лежит на ладони, пальцы чуть обнимают; пока лепит — рука покачивается (_hold_idle)
	"snowball": {"kind": "palm", "lift": 0.5, "fingers": [0.55, 0.5, 0.45, 0.35], "fp": Vector3(0.20, -0.30, -0.48), "tp": Vector3(0.28, 0.10, -0.40)},
	"compass": {"kind": "palm", "lift": 0.17, "fingers": [0.35, 0.3, 0.25, 0.2], "fp": Vector3(0.18, -0.34, -0.46), "tp": Vector3(0.28, 0.06, -0.40)},
	# птица зажата в кулаке: голова торчит над большим пальцем, хвост — под мизинцем; сжал — кричит
	# кулак стоит прямо, большим пальцем вверх — птица торчит головой из кулака, как из стаканчика
	"bird": {"fingers": [1.0, 1.0, 1.0, 1.0], "ax": Vector3(-0.2, 0.9, 0.4), "fp": Vector3(0.24, -0.30, -0.50)},
	# 20.12.2026 фотоаппарат: в кулаке за правый край, корпус влево, объектив вперёд
	"camera": {"fingers": [0.9, 0.88, 0.85, 0.8], "ax": Vector3(-1.0, 0.0, 0.0), "fp": Vector3(0.30, -0.06, -0.60), "tp": Vector3(0.36, 0.10, -0.42)},
	# селфи: рука вытянута вперёд почти прямо, фотоаппарат на расстоянии руки от лица, объектив смотрит на героя
	"camera_selfie": {"fingers": [0.9, 0.88, 0.85, 0.8], "ax": Vector3(-1.0, 0.0, 0.0), "fp": Vector3(0.30, -0.12, -0.56), "tp": Vector3(0.28, 0.36, -0.72)},
	# бумбокс несут за ручку, как ведро: рука прямая вниз у бедра, ручка вдоль шага
	"boombox": {"kind": "handle", "fingers": [1.0, 1.0, 1.0, 0.95], "ax": Vector3(0.0, 0.0, 1.0), "fp": Vector3(0.42, -0.17, -0.64), "tp": Vector3(0.58, -0.10, -0.02)},
}
const PALM := Vector3(0.0, 0.075, 0.03)   # середина ладони (в кисти)
const CARRY_TILT := 0.07                  # рад (~4°): наклон корпуса от бумбокса (знак: от правой руки)
const Boombox := preload("res://scripts/boombox.gd")

# ---------- фотоаппарат: селфи (20.12.2026) ----------
var _selfie_t := 0.0
func set_selfie(on: bool) -> void:
	if on == selfie:
		return
	selfie = on
	_grip_fit.erase("camera")      # вещь повернулась в кулаке — пальцы подгоняются заново

## Куда смотрит объектив в селфи: середина лица.
func selfie_face() -> Vector3:
	return head.global_transform * Vector3(0, Head.H * 0.5, -Head.H * 0.25)

## Откуда снимает селфи: со стороны фотоаппарата в вытянутой руке, чуть дальше и левее руки (толстый рукав
## не закрывает кадр), смотрит на лицо — видно себя и то, что за спиной.
const SELFIE_D := 0.85         # 20.12.2026: совпадает с вытянутой рукой (было 1.05)
func selfie_xf() -> Transform3D:
	var n: Node3D = held_loot.get("camera")
	var face := selfie_face()
	var yb := Basis(Vector3.UP, model.rotation.y)
	var d := yb * Vector3(0.25, 0, -1.0)
	if n != null and n.visible:
		d = n.global_position - face
	d.y = 0.0
	d = d.normalized() if d.length() > 0.05 else yb * Vector3.FORWARD
	var at := face + d * SELFIE_D - yb.x * 0.16 + Vector3.UP * 0.16
	var dir := face + Vector3(0, 0.04, 0) - at
	return Transform3D(Basis.looking_at(dir.normalized(), Vector3.UP), at)
const NOTE_TURN := 0.44                   # ~25°: блокнот повёрнут в кулаке, большой палец ложится на обложку
const BIRD_UP := 0.30                     # насколько птица поднята в кулаке (голова над большим пальцем)

static func hold_style(id: String) -> Dictionary:
	return HOLDS.get(id, {})

## Кисть по направлению ладони (z) и пальцев (y).
static func _palm_basis(palm: Vector3, fingers: Vector3) -> Basis:
	var z := palm.normalized()
	var y := (fingers - z * fingers.dot(z)).normalized()
	return Basis(y.cross(z), y, z)

## Своё движение руки с вещью, пока просто держит.
func _hold_idle(id: String, rt: Vector3) -> Vector3:
	var tm := Time.get_ticks_msec() * 0.001
	match id:
		"icicle_lit":
			return Vector3(sin(tm * 0.8) * 0.012, sin(tm * 1.3) * 0.008, 0)       # факел слегка покачивается
		"cloud":
			return Vector3(0, sin(tm * 1.7) * 0.015, 0) + rt * sin(tm * 0.9) * 0.01   # облачко подёргивает за верёвочку
		"bird":
			var sq := squeeze_k()
			return Vector3(sin(tm * 70.0), cos(tm * 63.0), 0) * 0.004 * sq            # сжал — рука дрожит от усилия
		"compass":
			return Vector3(0, sin(tm * 0.6) * 0.006, 0)
		"snowball":
			if snow_make >= 0.0:     # лепит: ладонь мнёт снег — короткие толчки вверх-вниз и к себе
				return Vector3(sin(tm * 7.0) * 0.012, absf(sin(tm * 9.0)) * 0.035 - 0.02, 0) + rt * sin(tm * 9.0) * 0.015
	return Vector3.ZERO

## Свисающие вещи качаются, как маятник: рука дёрнулась — вещь отстаёт и раскачивается.
var _swing := Vector3.ZERO
var _swing_v := Vector3.ZERO
var _pinch_prev := Vector3.INF
func _swing_tick(pp: Vector3) -> Vector3:
	var dt := maxf(get_process_delta_time(), 0.001)
	var vel := Vector3.ZERO
	if _pinch_prev.is_finite() and _pinch_prev.distance_to(pp) < 1.0:
		vel = (pp - _pinch_prev) / dt
	_pinch_prev = pp
	vel.y = 0.0
	var tm := Time.get_ticks_msec() * 0.001
	var target := (-vel * 0.07).limit_length(0.7) + Vector3(sin(tm * 1.9), 0, cos(tm * 1.4)) * 0.05
	_swing_v += (target - _swing) * 55.0 * dt
	_swing_v *= exp(-2.6 * dt)
	_swing += _swing_v * dt
	_swing = _swing.limit_length(0.9)
	return _swing

# ---------- вещь не проходит сквозь руку ----------
## Для каждой вещи один раз считаем по её форме: насколько отодвинуть её от ладони (и от рукава),
## и насколько согнуть каждый палец, чтобы он лёг на поверхность, а не ушёл внутрь.
## Всё — в координатах кисти (hero_hand.gd): Y — вдоль пальцев, Z — от ладони.
var _grip_fit := {}            # вид → {"push": Vector3 в кисти, "f": [4 сгиба]}
static var _palm_pts: PackedVector3Array
const FIT_STEP := 0.04

func _grip_apply(item: String) -> void:
	if not held_loot.has(item) or not held_loot[item].visible:
		return
	var kind: String = hold_style(item).get("kind", "fist")
	if kind != "fist" and kind != "palm":
		return
	var node: Node3D = held_loot[item]
	var hand: Node3D = hands[1]
	if not _grip_fit.has(item):
		if hold_k < 0.99 or eat_t > 0.0:
			return
		_grip_fit[item] = _grip_compute(item, node, hand, kind)
	var fit: Dictionary = _grip_fit[item]
	node.global_position += hand.global_basis * fit.push
	if item == "compass":
		_point_compass(node)

func _grip_compute(item: String, node: Node3D, hand: Node3D, kind: String) -> Dictionary:
	# точки вещи в кисти, разложенные по тонким ломтикам вдоль X
	var inv := hand.global_transform.affine_inverse()
	var mi: MeshInstance3D = node.get_child(0)
	var to_hand := inv * mi.global_transform
	var pts := PackedVector3Array()
	for si in mi.mesh.get_surface_count():
		var arr: Array = mi.mesh.surface_get_arrays(si)
		for v: Vector3 in arr[Mesh.ARRAY_VERTEX]:
			pts.append(to_hand * v)
	var buckets := {}
	for p in pts:
		var i := floori(p.x / 0.01)
		if not buckets.has(i):
			buckets[i] = PackedVector2Array()
		buckets[i].append(Vector2(p.y, p.z))
	var hulls := {}
	var hull_at := func(x: float) -> PackedVector2Array:
		var i := floori(x / 0.01)
		if not hulls.has(i):
			var all := PackedVector2Array()
			for j in range(i - 2, i + 3):
				if buckets.has(j):
					all.append_array(buckets[j])
			hulls[i] = Geometry2D.convex_hull(all) if all.size() >= 3 else PackedVector2Array()
		return hulls[i]
	var hits := func(p: Vector3, r: float) -> bool:
		var h: PackedVector2Array = hull_at.call(p.x)
		if h.size() < 4:
			return false
		var q := Vector2(p.y, p.z)
		if Geometry2D.is_point_in_polygon(q, h):
			return true
		for e in h.size() - 1:
			if q.distance_to(Geometry2D.get_closest_point_to_segment(q, h[e], h[e + 1])) < r:
				return true
		return false
	var dist := func(p: Vector3) -> float:
		var h: PackedVector2Array = hull_at.call(p.x)
		if h.size() < 4:
			return 1.0
		var q := Vector2(p.y, p.z)
		if Geometry2D.is_point_in_polygon(q, h):
			return 0.0
		var d := 1.0
		for e in h.size() - 1:
			d = minf(d, q.distance_to(Geometry2D.get_closest_point_to_segment(q, h[e], h[e + 1])))
		return d
	# 1) ладонь: отодвигаем вещь от ладони, пока ладонь не перестанет в неё входить
	if _palm_pts.is_empty():
		var hm: Mesh = hand.skel.get_child(0).mesh
		for si in hm.get_surface_count():
			for v: Vector3 in hm.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]:
				if v.y < 0.10 and v.z > -0.005:
					_palm_pts.append(v)
	var push := Vector3.ZERO
	for it in 30:
		var bad := false
		for v in _palm_pts:
			if hits.call(v - push, 0.003):
				bad = true
				break
		if not bad:
			break
		push.z += 0.003
	# 2) вещь на ладони не заходит в рукав: сдвигаем к пальцам
	if kind == "palm":
		var lo := 0.0
		for p in pts:
			var q := p + push
			if q.y < lo and Vector2(q.x, q.z).length() < 0.07:
				lo = q.y
		push.y = minf(-lo, 0.06)
	# 3) пальцы сгибаются до касания
	var hq: Dictionary = hold_style(item)
	var want := 0.85 if kind == "fist" else 0.3
	var desired: Array = hq.get("fingers", [want * 1.04, want, want * 0.97, want])
	# большой палец: перебираем положения вокруг вещи и берём то, где он плотно прилегает снаружи
	var zf := -1.0
	var tt := []
	var ch3: Array = Hand.chain(3)
	var b0: Vector3 = ch3[0]
	var l0: float = (ch3[1] - ch3[0]).length()
	var l1: float = (ch3[2] - ch3[1]).length()
	var best := 1e9
	for a0d in range(20, 125, 8):
		var a0 := deg_to_rad(a0d)
		var d0 := Vector3(-0.15, cos(a0), sin(a0)).normalized()
		var pm := b0 + d0 * l0
		for bend in range(0, 140, 10):
			var a1 := a0 - deg_to_rad(bend)
			var d1 := Vector3(-0.45, cos(a1), sin(a1)).normalized()
			var tp := pm + d1 * l1
			var bad := false
			for t in [0.33, 0.66, 1.0]:
				if hits.call(b0.lerp(pm, t) - push, 0.022) or hits.call(pm.lerp(tp, t) - push, 0.020):
					bad = true
					break
			if bad:
				continue
			# ближе к вещи — лучше; немного предпочитаем сильнее обхватить
			var sc: float = dist.call(tp - push) * 3.0 + dist.call(pm - push) + bend * 0.0004
			if tp.z < 0.02:
				sc += 1.0
			if sc < best:
				best = sc
				tt = [pm, tp]
	var f := [0.0, 0.0, 0.0, 0.0]
	for fi in 4:
		var k := 0.0
		if fi == 3 and not tt.is_empty():
			f[3] = 1.0
			continue
		if fi == 3:
			# большой палец ложится снаружи вещи: ищем самое сильное сжатие, при котором он не внутри
			var kt: float = desired[3]
			while kt > 0.0:
				var hit3 := false
				for sp: Vector3 in _finger_samples(3, kt, tt):
					if hits.call(sp - push, 0.022):
						hit3 = true
						break
				if not hit3:
					break
				kt -= FIT_STEP
			f[3] = maxf(kt, 0.0)
			continue
		while k < desired[fi]:
			var nk := minf(k + FIT_STEP, desired[fi])
			var hit := false
			for sp: Vector3 in _finger_samples(fi, nk, tt):
				if hits.call(sp - push, 0.019 if fi < 3 else 0.022):
					hit = true
					break
			if hit:
				break
			k = nk
		f[fi] = k
	if OS.has_environment("HT_CLOSE"):
		print("ПОДГОНКА ", item, " push=", push, " f=", f, " zf=", zf)
	return {"push": push, "f": f, "tt": tt}

## Точки вдоль пальца при сгибе k (как в hero_hand.gd pose4, правая кисть).
static func _finger_samples(fi: int, k: float, tt := []) -> PackedVector3Array:
	var ch: Array = Hand.chain(fi)
	var out := PackedVector3Array()
	var rots := []
	if fi < 3:
		for j in 3:
			rots.append(Basis(Vector3.RIGHT, deg_to_rad([46.0, 64.0, 62.0][j]) * k))
	else:
		rots = [Basis(Vector3.UP, deg_to_rad(-70.0) * k) * Basis(Vector3.RIGHT, deg_to_rad(10.0) * k), Basis(Vector3.BACK, deg_to_rad(55.0) * k)]
	if fi == 3:
		var tp: Array = Hand.thumb_pts(k, tt)
		for j in 2:
			for t in [0.33, 0.66, 1.0]:
				out.append((tp[j] as Vector3).lerp(tp[j + 1], t))
		return out
	var p: Vector3 = ch[0]
	var b := Basis()
	for j in ch.size() - 1:
		b = b * rots[j]
		var nx: Vector3 = p + b * (ch[j + 1] - ch[j])
		for t in [0.33, 0.66, 1.0]:
			out.append(p.lerp(nx, t))
		p = nx
	return out

var compass_needle := []       # [веточка, материал листка, листок]
var held_loot := {}            # вид → узел
func _show_loot(item: String) -> void:
	for id: String in held_loot:
		held_loot[id].visible = false
	if held_loot.has("boombox") and not (holding and item == "boombox"):
		Boombox.drive(held_loot["boombox"].get_node_or_null("Music") as AudioStreamPlayer3D, false)   # убрал из руки — замолчал
	if not holding or not Loot.ITEMS.has(item):
		return
	var drink: bool = Loot.ITEMS[item].use == "drink"
	var k := 1.0
	if eat_t > 0.0 and not drink:
		if hold_item != item:
			return                 # доедает последнее
		k = clampf(1.0 - eat_t / (EAT_S * 0.2), 0.0, 1.0)
		if k <= 0.0:
			return
	if not held_loot.has(item):
		var n := Node3D.new()
		n.top_level = true
		add_child(n)
		n.add_child(LootLook.make("bird_held" if item == "bird" else item, Loot.ITEMS[item].hand, 0.006 if item == "drywood" else 0.005))
		var lt := LootLook.light(item)
		if lt:
			n.add_child(lt)
		if Loot.ITEMS[item].tier == 2:
			n.add_child(preload("res://scripts/magic_look.gd").aura(0.32, false))   # сияние обвивает руку
		if item == "compass":
			var nd: Array = LootLook.needle(Loot.ITEMS[item].hand, 0.004)
			n.add_child(nd[0])
			compass_needle = nd
		if item == "boombox":
			n.add_child(Boombox.player())
		held_loot[item] = n
	var node: Node3D = held_loot[item]
	node.visible = true
	if item == "drywood":
		node.global_transform = hold_xf * Transform3D(Basis(), Vector3(-0.03, 0.005, 0.024))
		return
	var hq: Dictionary = hold_style(item)
	var size: float = Loot.ITEMS[item].hand
	var tm := Time.get_ticks_msec() * 0.001
	var sk := maxf(k, 0.05)
	var hand: Node3D = hands[1]
	var cam_b := Basis(Vector3.UP, cam_yaw if first_person else model.rotation.y)
	if item == "camera":
		# фотоаппарат в кулаке за край: корпус идёт вдоль кулака, объектив — куда смотрит герой (селфи — на своё лицо)
		var hx := hold_xf.basis.x.normalized()
		var look: Vector3
		if selfie:
			look = selfie_face() - hold_xf.origin
		elif first_person and not puppet:
			look = -camera.global_basis.z
		else:
			look = Basis(Vector3.UP, model.rotation.y) * Vector3.FORWARD
		look -= hx * look.dot(hx)
		if look.length() < 0.01:
			look = cam_b * Vector3.FORWARD
		var cz := -look.normalized()
		var cx := hx if selfie else -hx
		node.global_transform = Transform3D(Basis(cx, cz.cross(cx), cz).scaled(Vector3.ONE * sk), hold_xf.origin + hx * size * 0.36)
		return
	if item == "boombox":
		# висит за ручку под кулаком и чуть качается; динамики качаются в такт музыке
		var pp: Vector3 = hold_xf.origin
		var upd := -(Vector3.DOWN + _swing_tick(pp) * 0.35).normalized()
		var hx := hold_xf.basis.x
		var bx := (hx - upd * hx.dot(upd)).normalized()
		var bb := Basis(bx, upd, bx.cross(upd))
		node.global_transform = Transform3D(bb.scaled(Vector3.ONE * sk), pp - bb * Boombox.grip(size) * sk)
		var beat := Boombox.drive(node.get_node_or_null("Music") as AudioStreamPlayer3D, boombox_on)
		(node.get_child(0) as Node3D).scale = Vector3(1.0 + beat * 0.025, 1.0 + beat * 0.04, 1.0 + beat * 0.025)
		return
	match hq.get("kind", "fist"):
		"palm":
			var hx: Transform3D = hand.global_transform
			var n := hx.basis.z.normalized()                       # куда смотрит ладонь (вверх)
			var fw := hx.basis.y.normalized()                      # куда пальцы
			var lift: float = size * hq.get("lift", 0.5)
			var sc := Vector3.ONE
			var spin := 0.0
			match item:
				"jelly":
					# прыгучее: само подпрыгивает на ладони, приземляется — сплющивается
					var ph := fmod(tm, 2.4)
					var hop := sin(clampf(ph / 0.5, 0.0, 1.0) * PI) * 0.07 if ph < 0.5 else 0.0
					var land := exp(-maxf(0.0, ph - 0.5) * 9.0) * 0.22 if ph >= 0.5 else 0.0
					var w := sin(tm * 21.0) * 0.04 * exp(-maxf(0.0, ph - 0.5) * 2.0) + land
					sc = Vector3(1.0 + w, 1.0 - w, 1.0 + w)
					lift += hop - size * 0.5 * w
				"ember":
					# парит над ладонью и медленно крутится
					lift += sin(tm * 2.0) * 0.012
					spin = tm * 0.9
				"bird":
					# сидит в ладони, пальцы обнимают; вертит головой; сжал — сплющивается
					spin = PI + sin(tm * 0.8) * 0.5
					var sq := squeeze_k()
					var w := sq * 0.32 + sin(tm * 6.0) * 0.015 + sin(tm * 90.0) * 0.04 * sq
					sc = Vector3(1.0 + w, 1.0 - w, 1.0 + w)
					lift -= size * 0.5 * w
			# вещь стоит на ладони: её «верх» — от ладони, «перед» — вдоль пальцев
			var b := Basis(n.cross(-fw).normalized(), n, -fw).orthonormalized()
			b = b * Basis(Vector3.UP, spin)
			var at: Vector3 = hx * PALM + n * lift
			if item == "compass":
				at += fw * size * 0.22         # лежит на ладони и пальцах, не заходит в рукав
			node.global_transform = Transform3D(b.scaled(sc * sk), at)
			if item == "compass":
				_point_compass(node)
			return
		"hang":
			# свисает из щепоти и качается
			var pp: Vector3 = hand.pinch_point()
			var dn := (Vector3.DOWN + _swing_tick(pp)).normalized()
			var up := dn if hq.get("flip", false) else -dn
			var face := cam_b * Vector3.BACK
			face = (face - up * face.dot(up)).normalized()
			var b := Basis(up.cross(face).normalized(), up, face)
			node.global_transform = Transform3D(b.scaled(Vector3.ONE * sk), pp + dn * size * hq.get("drop", 0.45))
			return
		"string":
			# облачко рвётся вверх, верёвочка в щепоти
			var pp: Vector3 = hand.pinch_point()
			var upd := (Vector3.UP - _swing_tick(pp) * 0.7).normalized()
			var face := cam_b * Vector3.BACK
			face = (face - upd * face.dot(upd)).normalized()
			var b := Basis(upd.cross(face).normalized(), upd, face)
			node.global_transform = Transform3D(b.scaled(Vector3.ONE * sk), pp + upd * (size * 0.5 + sin(tm * 1.7) * 0.012))
			return
	# в кулаке: модель стоит вдоль Y, в кулаке предмет идёт вдоль X; up — насколько середина вещи выше кулака
	var up: float = 0.02 if drink else size * {"jerky": 0.42, "chocolate": 0.40, "icicle": 0.36, "icicle_lit": 0.36, "pickaxe": 0.40, "marshmallow": 0.40, "pepper": 0.50, "dragonpepper": 0.48, "bird": 0.07, "notebook": 0.13}.get(item, 0.36)
	# плоское повёрнуто лицом к игроку; маршмеллоу потихоньку крутит на палочке, как над огнём
	var turn := Basis(Vector3.UP, PI * 0.5) if item in ["jerky", "chocolate", "notebook"] else Basis()
	if item == "notebook":
		turn = Basis(Vector3.UP, PI * 0.5 + NOTE_TURN)   # обложкой под большой палец
	if item == "marshmallow":
		turn = Basis(Vector3.UP, tm * 1.4)
	if item == "bird":
		# зажата в кулаке поперёк ладони: голова торчит над большим и указательным, хвост — под мизинцем,
		# спинка наружу, пальцы обхватывают тельце. Сжал — тельце сдавливает, птица вытягивается и кричит.
		var sq := squeeze_k()
		var w := sq * 0.28 + sin(tm * 6.0) * 0.012 + sin(tm * 90.0) * 0.03 * sq
		# стоит в кулаке: «верх» птицы — к большому пальцу (вверх), смотрит на героя, хвост прячется в согнутых пальцах
		var bb := Basis(Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)) * Basis(Vector3.UP, sin(tm * 0.8) * 0.3)
		node.global_transform = hold_xf * Transform3D(bb.scaled_local(Vector3(1.0 - w, 1.0 + w * 0.5, 1.0 - w)).scaled(Vector3.ONE * sk),
			Vector3(BIRD_UP * size, 0.0, 0.0))         # тельце в кулаке, как ручка; голова над указательным
		return
	var xf := hold_xf * Transform3D((Basis(Vector3.BACK, -PI * 0.5) * turn).scaled(Vector3.ONE * sk), Vector3(up, 0.01, 0.02))
	if drink and eat_t > 0.0:
		var rt := Basis(Vector3.UP, cam_yaw if first_person else model.rotation.y).x
		xf.basis = Basis(rt, eat_hand * 1.15) * xf.basis
	node.global_transform = xf

# ---------- что висит на теле (20.12.2026) ----------
## Включённый бумбокс не в руке (другая ячейка, хват ЛКМ, несёт друга) висит на спине на ремне вокруг пояса и играет.
## Горящая сосулька, пока выбрана её ячейка, но рука занята хватом/жестом, — в петле на груди слева и светит.
## Висят на кости тела (body_att): координаты — как у модели, минус BODY_ROOT. Перед героя — -Z, спина — +Z.
const BACK_BB_S := 0.40        # размер бумбокса на спине (как в руке)
const BACK_BB_Y := 0.42        # низ бумбокса на спине
const BACK_Z := 0.375          # спина куртки (тело 0.345) + запас: бумбокс не тонет в куртке
const BELT_Y := 0.50           # ремень вокруг пояса
const BELT_H := 0.042
const STRAP_C := Color(0.45, 0.29, 0.16)
var _back_bb: Node3D
var _body_ice: Node3D

func _worn_tick(item: String) -> void:
	var hand_bb := holding and item == "boombox" and boombox_on
	var bb := boombox_worn and not hand_bb and not dead
	if bb and _back_bb == null:
		_back_bb = _make_back_bb()
	if _back_bb != null:
		_back_bb.visible = bb
		var beat := Boombox.drive(_back_bb.get_node_or_null("Music") as AudioStreamPlayer3D, bb)
		var box: Node3D = _back_bb.get_child(0)
		box.scale = Vector3(1.0 + beat * 0.025, 1.0 + beat * 0.04, 1.0 + beat * 0.025)
	var ice := hold_item == "icicle_lit" and not (holding and item == "icicle_lit") and not dead
	if ice and _body_ice == null:
		_body_ice = _make_body_ice()
	if _body_ice != null:
		_body_ice.visible = ice

func _strap_mat() -> StandardMaterial3D:
	var m := _mat(STRAP_C, 0.9)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func _make_back_bb() -> Node3D:
	var n := Node3D.new()
	n.name = "BackBoombox"
	body_att.add_child(n)
	var mi := Boombox.make(BACK_BB_S, 0.005)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ab := mi.get_aabb()
	# перед модели (+Z, динамики) смотрит назад, от спины; середина по ширине — по оси тела
	var box := Node3D.new()
	n.add_child(box)
	box.position = Vector3(0, BACK_BB_Y, BACK_Z) - BODY_ROOT
	box.add_child(mi)
	mi.position = Vector3(-(ab.position.x + ab.size.x * 0.5), -ab.position.y, -ab.position.z)
	var mus := Boombox.player()
	mus.position = Vector3(0, BACK_BB_Y + ab.size.y * 0.35, BACK_Z + ab.size.z) - BODY_ROOT
	(mus.get_node("Notes") as Node3D).position = Vector3(0, ab.size.y * 0.75, 0)
	n.add_child(mus)
	# ремень: натянут вокруг пояса и поверх бумбокса (выпуклая оболочка сечения тела и коробки)
	var pts := PackedVector2Array()
	for i in 72:
		var a := TAU * i / 72.0
		var k := sqrt(maxf(0.0, 1.0 - pow((BELT_Y - 0.56) / 0.40, 2.0)))
		pts.append(Vector2(cos(a), sin(a)) * Vector2(0.385 * k + 0.024, 0.345 * k + 0.024))           # бока и спина
		var kb := sqrt(maxf(0.0, 1.0 - pow((BELT_Y - 0.50) / 0.28, 2.0)))
		pts.append(Vector2(0, -0.05) + Vector2(cos(a), sin(a)) * Vector2(0.34 * kb + 0.030, 0.315 * kb + 0.030))   # животик
	var hw := ab.size.x * 0.5 + 0.006
	var zb := BACK_Z + ab.size.z + 0.006
	for c in [Vector2(-hw, BACK_Z), Vector2(hw, BACK_Z), Vector2(-hw, zb), Vector2(hw, zb)]:
		pts.append(c)
	var hull := Geometry2D.convex_hull(pts)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y0 := BELT_Y - BELT_H * 0.5 - BODY_ROOT.y
	var y1 := y0 + BELT_H
	var cen := Vector2(0, -0.02)
	for i in hull.size() - 1:
		var p0: Vector2 = hull[i]
		var p1: Vector2 = hull[i + 1]
		var n0 := (p0 - cen).normalized()
		var n1 := (p1 - cen).normalized()
		var a0 := Vector3(p0.x, y0, p0.y)
		var b0 := Vector3(p0.x, y1, p0.y)
		var a1 := Vector3(p1.x, y0, p1.y)
		var b1 := Vector3(p1.x, y1, p1.y)
		for q in [[a0, n0], [b0, n0], [a1, n1], [a1, n1], [b0, n0], [b1, n1]]:
			st.set_normal(Vector3(q[1].x, 0, q[1].y))
			st.add_vertex(q[0])
	var belt := MeshInstance3D.new()
	belt.mesh = st.commit()
	belt.material_override = _strap_mat()
	belt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(belt)
	# пряжка на животе
	var bk := BoxMesh.new()
	bk.size = Vector3(0.05, 0.05, 0.012)
	var front: float = hull[0].y
	for p: Vector2 in hull:
		if absf(p.x) < 0.06:
			front = minf(front, p.y)
	_part(n, bk, _bit_mat(Color(0.72, 0.62, 0.38), 0.4), Vector3(0, BELT_Y - BODY_ROOT.y, front - 0.004))
	if not remote:
		_layer_walk(n, 2)          # от первого лица своя спина не видна — бумбокс не лезет в кадр
	return n

func _make_body_ice() -> Node3D:
	var n := Node3D.new()
	n.name = "BodyIcicle"
	body_att.add_child(n)
	# грудь слева: поверхность куртки около (-0.20, 0.56, -0.31); сосулька обмоткой в петле, остриём вверх и чуть наружу
	n.position = Vector3(-0.20, 0.53, -0.36) - BODY_ROOT
	n.rotation = Vector3(0.28, 0.35, 0.32)
	var mi := LootLook.make("icicle_lit", 0.30, 0.004)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(mi)
	var lt := LootLook.light("icicle_lit")
	lt.light_energy *= 0.6
	lt.position = Vector3(0, 0.04, -0.22)      # свет чуть впереди груди: куртка рядом не засвечивается добела
	n.add_child(lt)
	# петля-ремешок вокруг обмотки
	var tm := TorusMesh.new()
	tm.inner_radius = 0.030
	tm.outer_radius = 0.042
	_part(n, tm, _bit_mat(STRAP_C), Vector3(0, -0.075, 0))
	return n

# ---------- еда ----------
static func _hump(p: float, a: float, b: float, c: float, d: float) -> float:
	return smoothstep(a, b, p) * (1.0 - smoothstep(c, d, p))

## Движения еды: чуть откинулся — потянулся к ягоде — ам! — жуёт — доволен.
func _eat_pose(d: float) -> void:
	# полез на стену, сбили, взял другое — не до еды
	if dead or grip != G_NONE or knock_t > 0.0 or not (hold_item in ["", eat_id]):
		eat_t = 0.0
	if eat_t <= 0.0:
		# прервал — опускает руку и выпрямляется плавно
		eat_hand = move_toward(eat_hand, 0.0, d * 5.0)
		eat_lean = move_toward(eat_lean, 0.0, d * 2.0)
		eat_head = move_toward(eat_head, 0.0, d * 3.0)
		eat_chew = 0.0
		eat_bitten = true
		var gf := _gesture_face()
		_face(gf[0])
		head_look.set_spell(gf[1])
		return
	var p := 1.0 - eat_t / EAT_S
	eat_hand = _hump(p, 0.02, 0.28, 0.42, 0.62)
	# замах назад, наклон вперёд к руке, после — выпрямился
	eat_lean = 0.09 * _hump(p, 0.0, 0.09, 0.10, 0.20) - 0.34 * _hump(p, 0.12, 0.33, 0.40, 0.58) + 0.06 * _hump(p, 0.52, 0.64, 0.80, 0.98)
	# рот к ягоде: голова вверх, на укусе — вниз, потом довольно откинул
	eat_head = 0.26 * _hump(p, 0.08, 0.28, 0.32, 0.37) - 0.18 * _hump(p, 0.34, 0.39, 0.42, 0.54) + 0.12 * _hump(p, 0.80, 0.86, 0.94, 1.0)
	var chew := _hump(p, 0.42, 0.48, 0.78, 0.84)
	eat_chew = sin((p - 0.42) * EAT_S * 15.0) * chew
	eat_head += absf(eat_chew) * 0.05
	if p < 0.10:
		_face("smile")
	elif p < EAT_BITE:
		_face("open")
	elif p < 0.83:
		_face("chew_l" if eat_chew < 0.0 else "chew_r")
	else:
		_face("happy")

## Лицо жеста: [рот/лицо, глаза-«заклинание»]. На время жеста заменяет обычное лицо, потом возвращается своё.
func _gesture_face() -> Array:
	if trap_id >= 0:
		return _trap_face()
	if helping != null and is_instance_valid(helping) and helping.trap_id >= 0:
		return ["happy", "joy"] if helping.help_k >= 0.7 else ["focus", ""]
	if _em_vis == "" or (emote == "" and emote_env <= 0.0):
		return ["smile", ""]
	var t := emote_t
	match _em_vis:
		"wave":      # радость, «привет» ртом в момент замаха
			return ["open" if t < 0.6 else "happy", "joy"]
		"point":     # смотри туда: рот открыт, прищур
			return ["focus" if t > 0.1 else "smile", ""]
		"dance":
			return ["open" if (t >= 4.45 and t < 4.8) else "happy", "joy"]
		"come":
			return ["happy", ""]
		"thumb":
			return ["happy", "joy"]
		"facepalm":
			if t < 0.25:
				return ["open", ""]
			return ["unsure", "sleep" if (t >= 0.5 and t < 2.2) else ""]
		"clap":
			return ["open" if Emote.clap_k(t) > 0.5 else "happy", "joy"]
		"shrug":
			return ["unsure" if t > 0.1 else "smile", ""]
	return ["smile", ""]

func _face(kind: String) -> void:
	head_look.face(kind)
	# жуёт — голова чуть сплющивается
	var c := absf(eat_chew)
	var gape := 0.05 if kind == "open" else 0.0
	head.scale = Vector3(1.0 + c * 0.05 - gape * 0.4, 1.0 - c * 0.07 + gape, 1.0 + c * 0.05 - gape * 0.4)

## Где рот: на голове, от первого лица — под глазами.
func _mouth() -> Vector3:
	if first_person:
		return rig.global_position + Basis(Vector3.UP, cam_yaw) * Vector3(0.0, -0.25, -0.38)
	return head.global_transform * Head.MOUTH

var eat_shown := ""            # чей кусочек сейчас сделан
## Ягодка в пальцах, её полёт в рот и капли сока.
func _eat_show() -> void:
	if eat_t <= 0.0 or eat_bitten and eat_berry == null or eat_id != "berry" and Loot.ITEMS[eat_id].use == "drink":
		if eat_berry:
			eat_berry.visible = false
		return
	if eat_berry == null:
		var look := preload("res://scripts/items_look.gd")
		eat_berry = Node3D.new()
		eat_berry.top_level = true
		add_child(eat_berry)
		eat_shown = ""
		eat_drops = CPUParticles3D.new()
		eat_drops.top_level = true
		eat_drops.emitting = false
		eat_drops.one_shot = true
		eat_drops.amount = 12
		eat_drops.lifetime = 0.55
		eat_drops.explosiveness = 1.0
		eat_drops.spread = 60.0
		eat_drops.initial_velocity_min = 0.6
		eat_drops.initial_velocity_max = 1.5
		eat_drops.gravity = Vector3(0, -6.0, 0)
		eat_drops.scale_amount_min = 0.5
		eat_drops.scale_amount_max = 1.2
		var c := Curve.new()
		c.add_point(Vector2(0, 1))
		c.add_point(Vector2(1, 0))
		eat_drops.scale_amount_curve = c
		var sm := SphereMesh.new()
		sm.radius = 0.014
		sm.height = 0.028
		sm.radial_segments = 8
		sm.rings = 4
		var dm := StandardMaterial3D.new()
		dm.albedo_color = look.BERRY
		dm.roughness = 0.4
		sm.material = dm
		eat_drops.mesh = sm
		add_child(eat_drops)
	if eat_shown != eat_id:
		eat_shown = eat_id
		for n in eat_berry.get_children():
			n.free()
		var lk := preload("res://scripts/items_look.gd")
		eat_berry.add_child(lk.one_berry(0.062, 0.006) if eat_id == "berry" else LootLook.piece(eat_id, 0.005))
		((eat_drops.mesh as SphereMesh).material as StandardMaterial3D).albedo_color = lk.BERRY if eat_id == "berry" else LootLook.juice(eat_id)
	var p := 1.0 - eat_t / EAT_S
	var mouth := _mouth()
	if first_person:
		# летит к самому лицу, под край экрана
		mouth = rig.global_position + Basis(Vector3.UP, cam_yaw) * Vector3(0.0, -0.19, -0.13)
	var held := hold_xf * Vector3(0.035, 0.035, 0.0)
	var fly := smoothstep(EAT_BITE - 0.07, EAT_BITE, p)
	var b := Basis(Vector3.UP, model.rotation.y)
	var grow := smoothstep(0.0, 0.08, p) * (1.0 - 0.55 * fly)
	eat_berry.visible = p < EAT_BITE
	# подпрыгивает дугой из пальцев в рот
	eat_berry.global_transform = Transform3D(b * Basis(Vector3.RIGHT, fly * 4.0) * Basis.from_scale(Vector3.ONE * maxf(grow, 0.02)),
		held.lerp(mouth, fly) + Vector3(0, sin(fly * PI) * 0.06, 0))
	if not eat_bitten and p >= EAT_BITE:
		eat_bitten = true
		eat_drops.global_position = mouth + (b * Vector3(0, 0, -0.2) if first_person else Vector3.ZERO)
		eat_drops.direction = b * Vector3(0, 0.5, -1.0)
		eat_drops.restart()

## Рука при броске: из тела вбок, плавно поворачивает и прямо к цели.
func _reach_line(pts: PackedVector3Array, side_pt: Vector3) -> PackedVector3Array:
	var a := pts[0]
	var hand := pts[ARM_SEGS]
	var dir := (hand - side_pt).normalized()
	var far := hand.distance_to(side_pt)
	var bend := side_pt + dir * minf(0.26, far * 0.4)
	var out := PackedVector3Array()
	for j in ROOT_BONES + 2:
		var u := float(j) / (ROOT_BONES + 1)
		out.append(a.lerp(side_pt, u).lerp(side_pt.lerp(bend, u), u))
	var cuff := hand - dir * minf(bone_len, far * 0.3)
	var n := ARM_BONES - 2 - ROOT_BONES
	for j in range(1, n + 1):
		out.append(bend.lerp(cuff, float(j) / n))
	out[ARM_BONES - 1] = cuff
	out.append(hand)
	return out

## Плавная кривая через точки руки (без изломов), разбитая на кости.
## keep — 1: длина рукава всегда своя; 0: рука тянется, сколько нужно.
func _rubber(pts: PackedVector3Array, keep: float, body_g: Transform3D) -> PackedVector3Array:
	var fine := PackedVector3Array()
	# мягкая кривая: сглаженные точки, затем сплайн через них
	var p := pts.duplicate()
	for j in range(1, ARM_SEGS):
		p[j] = pts[j] * 0.5 + (pts[j - 1] + pts[j + 1]) * 0.25
	for i in 33:
		var u := i / 32.0 * ARM_SEGS
		var k := mini(int(u), ARM_SEGS - 1)
		var before := p[k - 1] if k > 0 else p[0] * 2.0 - p[1]
		var after := p[k + 2] if k + 2 <= ARM_SEGS else p[ARM_SEGS] * 2.0 - p[ARM_SEGS - 1]
		fine.append(p[k].cubic_interpolate(p[k + 1], before, after, u - k))
	var total := 0.0
	for i in 32:
		total += fine[i].distance_to(fine[i + 1])
	var sc := lerpf(1.0, clampf(seg_len * ARM_SEGS / maxf(total, 0.001), 0.9, 1.15), keep)
	# не проходит сквозь живот
	var r := TORSO_R
	var c := Vector3(0, 0.56, 0) - BODY_ROOT
	var inv := body_g.affine_inverse()
	for i in 33:
		fine[i] = fine[0] + (fine[i] - fine[0]) * sc
		if keep > 0.0:
			var q := (inv * fine[i] - c) / r
			var l := q.length()
			if l < 1.0 and l > 0.01:
				var w := smoothstep(0.15, 0.35, i / 32.0) * keep
				fine[i] = fine[i].lerp(body_g * (q / l * r + c), w)
	total = 0.0
	for i in 32:
		total += fine[i].distance_to(fine[i + 1])
	# кости на равном расстоянии, последняя (манжета) не тянется
	var out := PackedVector3Array()
	out.append(fine[0])
	# первые кости у тела не тянутся: спрятанное начало рукава не вылезает при броске
	var root := minf(bone_len, maxf(total - bone_len, 0.05) / (ARM_BONES - 1))
	var step := (maxf(total - bone_len, 0.05) - root * ROOT_BONES) / (ARM_BONES - 1 - ROOT_BONES)
	var i := 0
	var base := 0.0
	var l := fine[0].distance_to(fine[1])
	for j in range(1, ARM_BONES):
		var at := root * mini(j, ROOT_BONES) + step * maxi(j - ROOT_BONES, 0)
		while i < 31 and base + l < at:
			base += l
			i += 1
			l = fine[i].distance_to(fine[i + 1])
		out.append(fine[i].lerp(fine[i + 1], clampf((at - base) / maxf(l, 0.00001), 0.0, 1.0)))
	out.append(fine[32])
	return out

## Точки кривой -> повороты и места костей. Каждая кость чуть доворачивается от прошлой — рукав не перекручивается.
func _bones_from_points(si: int, pts: PackedVector3Array, body_basis: Basis, rest_dir: Vector3, sk_inv: Transform3D) -> void:
	var parent_basis := body_basis
	var dir := (body_basis * rest_dir).normalized()
	var g := body_basis
	for j in ARM_BONES:
		var a := sk_inv * pts[j]
		var b := sk_inv * pts[j + 1]
		var dd := (b - a).normalized()
		if dir.dot(dd) > -0.999 and dd.length() > 0.5:
			g = Basis(Quaternion(dir, dd)) * g
			dir = dd
		skel.set_bone_pose_rotation(B_ARM0[si] + j, (parent_basis.inverse() * g).get_rotation_quaternion())
		if j > 0:
			skel.set_bone_pose_position(B_ARM0[si] + j, rest_dir * (sk_inv * pts[j - 1]).distance_to(a))
		parent_basis = g

## Охапка веток, которую герой держит в руках, когда выбрал топливо.
func _make_sticks() -> Node3D:
	var n := Node3D.new()
	n.top_level = true
	add_child(n)
	var mi: MeshInstance3D = preload("res://scripts/items_look.gd").bundle(0.54, 0.0255, 3, 0.006)
	n.add_child(mi)
	return n

# ---------- редкие вещи ----------
## Магическая кирка: ледорубы на время становятся кристальными (on=false — обычные).
var crystal_on := false
var _axe_mats := []            # [[часть, её обычный материал], ...]
var _crystal_mat: StandardMaterial3D
func set_crystal(on: bool) -> void:
	if on == crystal_on or axes.is_empty():
		return
	crystal_on = on
	if _axe_mats.is_empty():
		for axe: Node3D in axes:
			for mi in axe.get_children():
				if mi is MeshInstance3D:
					_axe_mats.append([mi, mi.material_override])
		_crystal_mat = _mat(LootLook.CRYSTAL, 0.08, 0.1)
		_crystal_mat.emission_enabled = true
		_crystal_mat.emission = LootLook.CRYSTAL.lerp(LootLook.CRYSTAL_2, 0.3)
		_crystal_mat.emission_energy_multiplier = 0.45
	for q in _axe_mats:
		(q[0] as MeshInstance3D).material_override = _crystal_mat if on else q[1]

## Драконий перчик: изо рта идёт дым с искорками.
var breath: CPUParticles3D
func set_breath(on: bool) -> void:
	if breath == null:
		if not on:
			return
		breath = CPUParticles3D.new()
		breath.top_level = true
		breath.amount = 18
		breath.lifetime = 1.2
		breath.direction = Vector3(0, 0.4, -1)
		breath.spread = 18.0
		breath.initial_velocity_min = 0.5
		breath.initial_velocity_max = 0.9
		breath.gravity = Vector3(0, 0.5, 0)
		breath.damping_min = 0.4
		breath.damping_max = 0.8
		breath.scale_amount_min = 0.6
		breath.scale_amount_max = 1.2
		var c := Curve.new()
		c.add_point(Vector2(0, 0.3))
		c.add_point(Vector2(0.4, 1.0))
		c.add_point(Vector2(1, 1.6))
		breath.scale_amount_curve = c
		var g := Gradient.new()
		g.set_color(0, Color(1.0, 0.55, 0.15, 0.9))
		g.set_color(1, Color(0.55, 0.55, 0.58, 0.0))
		g.add_point(0.25, Color(0.75, 0.70, 0.68, 0.7))
		breath.color_ramp = g
		var qm := QuadMesh.new()
		qm.size = Vector2(0.12, 0.12)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.vertex_color_use_as_albedo = true
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		var tex := GradientTexture2D.new()
		var tg := Gradient.new()
		tg.set_color(0, Color(1, 1, 1, 1))
		tg.set_color(1, Color(1, 1, 1, 0))
		tex.gradient = tg
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		m.albedo_texture = tex
		qm.material = m
		breath.mesh = qm
		add_child(breath)
	breath.emitting = on and not dead
	if on:
		# от первого лица дым не лезет в глаза: идёт ниже и вперёд
		var fwd := Basis(Vector3.UP, cam_yaw if first_person else model.rotation.y)
		breath.global_transform = Transform3D(fwd, _mouth() + (fwd * Vector3(0, -0.12, -0.25) if first_person else Vector3.ZERO))

# ---------- суперредкие ----------
## Древесный компас в руке: веточка поворачивается к дровам, листок зелёный (ветки) или золотой (сухие дрова),
## чем ближе — тем ярче светится и больше распускается. Ничего рядом — медленно крутится, ищет.
var _compass_spin := 0.0
func _point_compass(node: Node3D) -> void:
	if compass_needle.is_empty():
		return
	var nd: Node3D = compass_needle[0]
	var leaf_m: StandardMaterial3D = compass_needle[1]
	var leaf: Node3D = compass_needle[2]
	var s := node.global_basis.get_scale().x
	var cb := node.global_basis.orthonormalized()          # стрелка лежит в плоскости циферблата, как бы ни наклонили компас
	var to: Vector3 = survival.compass_to if survival else Vector3.INF
	var a := 0.0
	var near := 0.0
	if to == Vector3.INF:
		_compass_spin += get_process_delta_time() * 1.2
		a = _compass_spin
	else:
		var d := cb.inverse() * (to - node.global_position)
		a = atan2(-d.x, -d.z)
		near = 1.0 - clampf(survival.compass_d / survival.COMPASS_R, 0.0, 1.0)
	var h: float = Loot.ITEMS["compass"].hand
	nd.global_transform = Transform3D((cb * Basis(Vector3.UP, a)).scaled(Vector3.ONE * s), node.global_position + cb.y * 0.075 * h * s)
	var c := Color(1.0, 0.80, 0.22) if survival and survival.compass_gold else LootLook.Look.LEAF_C
	if to == Vector3.INF:
		c = c.darkened(0.45)
	leaf_m.albedo_color = c
	leaf_m.emission = c
	var pulse := 0.85 + 0.15 * sin(Time.get_ticks_msec() * 0.006 * (1.0 + near * 2.0))
	leaf_m.emission_energy_multiplier = lerpf(0.2, 2.6, near * near) * pulse
	leaf.scale = Vector3.ONE * lerpf(0.7, 1.35, near)

## Рукавицы горного деда: вместо голых кистей — красные вязаные варежки с бирюзовым отливом.
var mittens_on := false
var _hand_mats := []
var _mitten_mat: StandardMaterial3D
func set_mittens(on: bool) -> void:
	if on == mittens_on or hands.is_empty():
		return
	mittens_on = on
	if _hand_mats.is_empty():
		for hd in hands:
			var mi: MeshInstance3D = hd.skel.get_child(0)
			_hand_mats.append([mi, mi.material_override])
		_mitten_mat = _mat(LootLook.WOOL_2, 1.0)        # тёмно-фиолетовая шерсть, как у рукавиц-вещи
		_mitten_mat.rim = 0.6
		_mitten_mat.rim_tint = 0.0
		_mitten_mat.emission_enabled = true
		_mitten_mat.emission = preload("res://scripts/magic_look.gd").TEAL
		_mitten_mat.emission_energy_multiplier = 0.08
		_mitten_mat.next_pass = (_hand_mats[0][1] as Material).next_pass
	for q in _hand_mats:
		(q[0] as MeshInstance3D).material_override = _mitten_mat if on else q[1]

## Ручное облачко: летит рядом на верёвочке, привязанной к левой руке; при падении ныряет под ноги — урона нет.
var cloud_safe := false
var cloud_node: Node3D
var cloud_string: MeshInstance3D
var _cloud_pos := Vector3.ZERO
var _cloud_dive := 0.0
func set_cloud(on: bool) -> void:
	cloud_safe = on and not dead
	if on == (cloud_node != null):
		return
	if not on:
		cloud_node.queue_free()
		cloud_string.queue_free()
		cloud_node = null
		return
	cloud_node = Node3D.new()
	cloud_node.top_level = true
	add_child(cloud_node)
	cloud_node.add_child(LootLook.make("cloud", 0.75, 0.006))
	cloud_node.add_child(preload("res://scripts/magic_look.gd").aura(0.55, false))
	cloud_string = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.006
	cm.bottom_radius = 0.006
	cm.height = 1.0
	cm.radial_segments = 4
	cm.rings = 1
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.95, 0.95, 0.98)
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cm.material = sm
	cloud_string.mesh = cm
	cloud_string.top_level = true
	cloud_string.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(cloud_string)
	_cloud_pos = global_position + Vector3(0, 2.5, 0)

func cloud_tick(delta: float) -> void:
	if cloud_node == null:
		return
	_cloud_dive = maxf(0.0, _cloud_dive - delta)
	var falling := fall_h > 4.0 and velocity.y < -5.0
	var yaw := model.rotation.y
	var t := Time.get_ticks_msec() * 0.001
	var want := global_position + Basis(Vector3.UP, yaw) * Vector3(-0.55, 2.2 + 0.12 * sin(t * 1.6), 0.55)
	if falling or _cloud_dive > 0.0:
		want = global_position + Vector3(0, -0.35, 0)
	_cloud_pos = _cloud_pos.lerp(want, 1.0 - exp(-(16.0 if falling else 3.0) * delta))
	cloud_node.global_transform = Transform3D(Basis(Vector3.UP, t * 0.3).scaled(Vector3.ONE * (1.0 + 0.03 * sin(t * 2.1))), _cloud_pos)
	# верёвочка от левой руки к низу облачка
	var a: Vector3 = hands[0].global_position if not hands.is_empty() else global_position + Vector3(0, 0.6, 0)
	var b := _cloud_pos + Vector3(0, -0.2, 0)
	var d := b - a
	var l := d.length()
	cloud_string.visible = l > 0.05 and not falling and _cloud_dive <= 0.0
	if cloud_string.visible:
		var up := d / l
		var x := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
		cloud_string.global_transform = Transform3D(Basis(x, up * l, up.cross(x)), a + d * 0.5)

func _cloud_catch() -> void:
	_cloud_dive = 0.6
	squash = 0.6

# ---------- птица-крикун ----------
const SQUEEZE_S := 0.9
var _squeeze_end := 0.0
func squeezing() -> bool:
	return Time.get_ticks_msec() * 0.001 < _squeeze_end
## 0..1..0 — насколько сейчас сжата птица.
func squeeze_k() -> float:
	var left := _squeeze_end - Time.get_ticks_msec() * 0.001
	if left <= 0.0:
		return 0.0
	return sin(clampf(1.0 - left / SQUEEZE_S, 0.0, 1.0) * PI)

## Сжал птицу: ok / away / call — крик и волны сияния (away и call — потом улетает); pop — хлопок и перья.
func squeeze_bird(fate: String) -> void:
	_squeeze_end = Time.get_ticks_msec() * 0.001 + SQUEEZE_S
	var Magic := preload("res://scripts/magic_look.gd")
	var at: Vector3 = held_loot["bird"].global_position if held_loot.has("bird") else global_position + Vector3.UP
	var snd := AudioStreamPlayer3D.new()
	snd.stream = Loot.bird_sound("pop" if fate == "pop" else "cry")
	snd.volume_db = 4.0
	snd.unit_size = 8.0
	snd.max_distance = 300.0
	get_parent().add_child(snd)
	snd.global_position = at
	snd.play()
	snd.finished.connect(snd.queue_free)
	if fate == "pop":
		Magic.feathers(get_parent(), at)
		return
	Magic.cry_wave(get_parent(), global_position + Vector3.UP * 1.0, global_position.y, fate == "call")
	if fate in ["away", "call"]:
		_bird_away(at)

## Улетает вверх и прочь, хлопая крыльями.
func _bird_away(at: Vector3) -> void:
	var Magic := preload("res://scripts/magic_look.gd")
	var n := Node3D.new()
	get_parent().add_child(n)
	n.global_position = at
	var mi := LootLook.make("bird", Loot.ITEMS.bird.size, 0.006)
	n.add_child(mi)
	n.add_child(Magic.aura(0.5, false))
	var dir := Basis(Vector3.UP, (cam_yaw if first_person else model.rotation.y) + randf_range(-0.8, 0.8)) * Vector3(0, 0, -1)
	n.rotation.y = atan2(-dir.x, -dir.z)
	var flap := AudioStreamPlayer3D.new()
	flap.stream = Loot.bird_sound("flap")
	n.add_child(flap)
	flap.play()
	var tw := n.create_tween()
	tw.set_parallel(true)
	tw.tween_property(n, "global_position", at + dir * 30.0 + Vector3.UP * 22.0, 3.0).set_delay(0.5).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_method(func(k: float) -> void: mi.scale = Vector3(1.0 + 0.3 * absf(sin(k * 60.0)), 1.0, 1.0), 0.0, 1.0, 3.5)
	tw.chain().tween_callback(n.queue_free)


# ---------- стоим на голове у друга ----------
const SLIP_SPEED := 1.2       # друг бежит быстрее (м/с) или в воздухе — соскальзываем
const SLIP_PUSH := 4.0        # с какой скоростью сносит вбок
var _slip_from: CharacterBody3D      # с кого соскользнули: недолго сквозь него, чтобы не встать обратно
var _slip_t := 0.0

## На голове у друга (или бота) стоять можно, пока он стоит. Побежал, прыгнул, полетел — съезжаем с него вбок.
func _head_slip(delta: float) -> void:
	if _slip_t > 0.0:
		_slip_t -= delta
		if _slip_t <= 0.0 and is_instance_valid(_slip_from):
			remove_collision_exception_with(_slip_from)
			_slip_from = null
	if not is_on_floor():
		return
	for k in get_slide_collision_count():
		var c := get_slide_collision(k)
		var f := c.get_collider() as CharacterBody3D
		if f == null or f.get_script() != get_script() or c.get_normal().y < 0.5:
			continue
		var fv := Vector2(f.velocity.x, f.velocity.z)
		if fv.length() < SLIP_SPEED and f._floor():
			return          # друг стоит — стоим у него на голове
		var away := Vector2(global_position.x - f.global_position.x, global_position.z - f.global_position.z)
		if away.length() < 0.15:
			away = -fv if fv.length() > 0.1 else Vector2(1, 0).rotated(randf() * TAU)
		away = away.normalized()
		velocity.x = away.x * SLIP_PUSH + f.velocity.x * 0.3
		velocity.z = away.y * SLIP_PUSH + f.velocity.z * 0.3
		velocity.y = maxf(velocity.y, 1.5)
		if is_instance_valid(_slip_from) and _slip_from != f:
			remove_collision_exception_with(_slip_from)
		_slip_from = f
		_slip_t = 0.45
		add_collision_exception_with(f)
		return

# ---------- сеть: свой герой отправляет позу, чужой её повторяет ----------
func _floor() -> bool:
	return net_floor if puppet and not in_scene else is_on_floor()

func _fnormal() -> Vector3:
	return net_n if puppet and not in_scene else get_floor_normal()

## Поза для остальных игроков (net_game.gd шлёт 20 раз в секунду).
func net_pack() -> Array:
	var yaw := lie_yaw if lie_k > 0.0 else model.rotation.y
	return [global_position, velocity, yaw, cam_yaw, cam_pitch, is_on_floor(), grip, anchor, anchor_n, cling_ice, miss_dir,
		hold_item, eat_t, eat_id, dead, downed, down_left, help_k, stun_t, hp, get_floor_normal(), on_ice]

func net_apply(s: Array) -> void:
	net_pos = s[0]
	net_vel = s[1]
	net_my = s[2]
	cam_yaw = s[3]
	cam_pitch = s[4]
	net_floor = s[5]
	if int(s[6]) != _net_grip:
		_net_grip = int(s[6])
		grip = _net_grip
		grip_t = 0.0
	anchor = s[7]
	anchor_n = s[8]
	cling_ice = s[9]
	miss_dir = s[10]
	hold_item = s[11]
	if float(s[12]) > 0.0 and eat_t <= 0.0:
		eat_bitten = false
	eat_t = s[12]
	eat_id = s[13]
	dead = s[14]
	downed = s[15]
	down_left = s[16]
	help_k = s[17]
	stun_t = s[18]
	hp = s[19]
	net_n = s[20]
	on_ice = s[21]
	if not net_seen:
		net_seen = true
		global_position = net_pos
		model.rotation.y = net_my

## Кукла на верёвочной лестнице (ladder ставит net_world.gd): лезет по ней, перебирая ногами.
var _lad_y := 0.0
var _lad_v := 0.0
func _puppet_ladder(delta: float) -> void:
	model.rotation.y = lerp_angle(model.rotation.y, atan2(ladder.out.x, ladder.out.z), 1.0 - exp(-10.0 * delta))
	_lad_v = lerpf(_lad_v, (global_position.y - _lad_y) / maxf(delta, 0.001), 0.15)
	_lad_y = global_position.y
	_animate(delta, 0.0)
	walk_t += absf(_lad_v) * delta * 3.2
	skel.set_bone_pose_rotation(B_LEG_L, _rot(0.5 + sin(walk_t) * 0.5, 0))
	skel.set_bone_pose_rotation(B_LEG_R, _rot(0.5 - sin(walk_t) * 0.5, 0))

func _puppet_step(delta: float) -> void:
	if not net_seen:
		return          # ещё не пришла ни одна поза
	t += delta
	since_hit += delta
	safe_t = maxf(0.0, safe_t - delta)
	stun_cd = maxf(0.0, stun_cd - delta)
	eat_t = maxf(0.0, eat_t - delta)
	stun_t = maxf(0.0, stun_t - delta)     # между пакетами сети оглушение тикает само (конец не зависает)
	_emote_tick(delta, Vector2.ZERO)
	_trap_vis(delta, Vector2.ZERO)
	if grip != G_NONE:
		grip_t += delta
	# плавно к последней известной точке (и чуть вперёд по скорости, пока не пришло новое)
	net_pos += net_vel * delta
	var off := net_pos - global_position
	if off.length_squared() > 49.0:
		global_position = net_pos
		arm_ready = false
	else:
		global_position += off * (1.0 - exp(-14.0 * delta))
	velocity = net_vel
	_fall_last = global_position
	fall_h = 0.0
	rig.rotation = Vector3(cam_pitch, cam_yaw, 0)
	was_on_floor = net_floor
	var down := dead or stun_t > 0.0 or carried_by != 0
	if carried_by != 0:
		lie_yaw = net_my             # несут: висит перед несущим, смотрит туда же
	if down and not _net_limp:
		_go_limp()
	_net_limp = down
	if limp():
		_limp_pose(delta)
		return
	model.rotation.y = lerp_angle(model.rotation.y, net_my, 1.0 - exp(-14.0 * delta))   # кукла смотрит туда же, куда её хозяин
	if not ladder.is_empty():
		_puppet_ladder(delta)
		return
	var hs := Vector2(net_vel.x, net_vel.z).length()
	_animate(delta, hs)


# ---------- капкан охотника (scripts/traps.gd; решено 18.12.2026) ----------
## Нога зажата: тело стоит на месте, цепь дёргает (рывки), WASD — рывок в ту сторону. Друг держит E ~2,5 с или сам жмёт Пробел много раз.
## Поза и кадры — план korova-animation-reviewer: щелчок (0–0.8 с), «зажат» с рывками, друг присел и тянет дуги, один жмёт, выход ноги.
const TrapLook := preload("res://scripts/trap_look.gd")
const TRAP_SIDE_SIGN := 1.0         # какая кость — какая сторона (проверено кадрами)
const TRAP_SIDE_LEAN := 1.0         # знак наклона к свободной ноге
const TRAP_LEG_BACK := 0.5         # зажатая нога отведена назад
const TRAP_LEG_ZK := 0.7           # …и вбок (знак проверять кадрами)
const TRAP_HELP_R := 1.7            # с какого расстояния друг разжимает
const TRAP_PRESS := 0.06           # одно нажатие Пробела (один: ~17–20 нажатий при откате 4%/с)
const TRAP_SOLO_S := 1.2            # столько секунд после нажатия E поза «тянет сам»
var trap_id := -1                   # номер капкана, в котором нога (−1 — свободен)
var trap_ctr := Vector3.ZERO        # центр капкана под ступнёй (мир)
var trap_yaw := 0.0                 # куда повёрнуты дуги (взгляд при щелчке + 90°: кольцо видно спереди)
var trap_body_yaw := 0.0            # куда смотрел при щелчке
var trap_leg_z := 0.0               # зажатая нога отведена вбок
var trap_chain_dir := Vector3.ZERO  # от капкана к колышку (по земле)
var _trap_sq := false
var _trap_foot_up := 0.0
var _hop_y := 0.0
var trap_tip_y := 0.0               # высота конца кости ноги (для проверки зазора ступня–капкан)
var trap_side := 1.0                # какая нога: +1 справа, −1 слева
var trap_age := 0.0                 # секунд с щелчка
var trap_anchor := Vector3.ZERO     # где стоит тело (мир)
var trap_mgr: Node3D
var trap_ph := -1.0                 # фаза рывка (−1 — нет)
var trap_dir := Vector3.ZERO        # куда рывок
var trap_next := 1.6
var trap_off := Vector3.ZERO        # на сколько корпус ушёл в рывке (визуально)
var trap_lift := 0.0                # капкан поднят над снегом при рывке (≤ 6 см)
var trap_tension := 0.0             # цепь натянута (0…1)
var trap_leg := 0.0                 # поворот зажатой ноги
var trap_solo := 0.0                # недавно жал E сам
var trap_exit := -1.0               # >= 0: нога выходит
var trap_shake := 0.0               # встряхивает ногой после выхода
var trap_cam := Vector3.ZERO        # от первого лица: y — вниз, x — кивок, z — крен
var trap_look_t := 9.0
var trap_jerks := 0
var trap_dip := 0.0
var _trap_cd := 0.0
var _trap_wasd := false
var _trap_hit_done := false
var _trap_snd := 0.0

func trap_begin(id: int, at: Vector3, side: float, _unused: Vector3, chain_to: Vector3, mgr: Node3D) -> void:
	trap_id = id
	trap_mgr = mgr
	trap_side = side
	trap_age = 0.0
	trap_body_yaw = model.rotation.y
	trap_yaw = trap_body_yaw + PI * 0.5
	var bb := Basis(Vector3.UP, trap_body_yaw)
	# нога отведена назад-вбок; капкан ставим ТОЧНО под ступню: берём конец кости ноги в этой позе
	var zz := TRAP_LEG_ZK * side * TRAP_SIDE_SIGN
	var bone := B_LEG_L if side * TRAP_SIDE_SIGN < 0.0 else B_LEG_R
	skel.set_bone_pose_rotation(bone, _rot(TRAP_LEG_BACK, zz))
	var gp: Transform3D = skel.global_transform * skel.get_bone_global_pose(bone)
	var tip: Vector3 = gp * Vector3(0, -0.3, 0)
	tip += bb * Vector3(0, 0, -0.08)       # ботинок чуть впереди оси ноги
	trap_ctr = Vector3(tip.x, terrain.height_at(tip.x, tip.z) if terrain != null else at.y, tip.z)
	trap_anchor = global_position
	help_k = 0.0
	trap_ph = -1.0
	trap_next = randf_range(1.4, 2.2)
	trap_off = Vector3.ZERO
	trap_lift = 0.0
	trap_tension = 0.0
	trap_leg = 0.0
	trap_leg_z = TRAP_LEG_ZK * side * TRAP_SIDE_SIGN
	trap_solo = 0.0
	trap_exit = -1.0
	_trap_sq = false
	trap_shake = 0.0
	trap_jerks = 0
	_trap_cd = 0.0
	_trap_hit_done = false
	stop_emote(puppet)
	eat_t = 0.0
	helping = null
	knock_t = 0.0
	knock_vis = 0.0
	squash = 1.0
	hit_shake = 0.6
	if not puppet:
		velocity = Vector3.ZERO
		grip = G_NONE
		charge = -1.0
		_charge_cancel()

func _charge_cancel() -> void:
	toss_t = 0.0
	want_throw = false

## Капкан открыт (друг разжал, сам выбрался) или зажатый потерял сознание / его понесли (free = false — без анимации выхода).
func trap_end(free: bool) -> void:
	if trap_id < 0:
		return
	if free:
		trap_exit = 0.0
		trap_ph = -1.0
	else:
		_trap_clear()

## Где сейчас ступня зажатой ноги (конец кости, чуть впереди оси), на земле.
func trap_foot() -> Vector3:
	var bone := B_LEG_L if trap_side * TRAP_SIDE_SIGN < 0.0 else B_LEG_R
	var gp: Transform3D = skel.global_transform * skel.get_bone_global_pose(bone)
	var tip: Vector3 = gp * Vector3(0, -0.3, 0)
	tip += Basis(Vector3.UP, trap_body_yaw) * Vector3(0, 0, -0.08)
	var gy: float = terrain.height_at(tip.x, tip.z) if terrain != null else trap_ctr.y
	trap_tip_y = tip.y
	_trap_foot_up = clampf(tip.y - 0.02 - gy, 0.0, 0.22)
	return Vector3(tip.x, gy, tip.z)

func _trap_clear() -> void:
	trap_id = -1
	trap_exit = -1.0
	trap_ph = -1.0
	trap_off = Vector3.ZERO
	trap_lift = 0.0
	trap_tension = 0.0
	trap_leg = 0.0
	trap_cam = Vector3.ZERO
	trap_solo = 0.0
	help_k = 0.0

## Один жмёт Пробел (зовёт _unhandled_input).
func trap_press() -> void:
	if trap_id < 0 or trap_exit >= 0.0 or puppet:
		return
	help_k = minf(1.0, help_k + TRAP_PRESS)
	trap_solo = TRAP_SOLO_S
	_trap_snd -= 1.0
	if trap_mgr != null and _trap_snd < 0.0:
		_trap_snd = 0.25
		trap_mgr.chain_clank(trap_id, 0.3)

## Когда друг подходит к зажатому: куда шагнуть (сбоку, ~0,95 м от центра).
func _trap_helper_dir() -> Vector3:
	var v := helping
	if v == null or not is_instance_valid(v):
		return Vector3.ZERO
	var away := global_position - v.global_position
	away.y = 0.0
	if away.length() < 0.05:
		away = Basis(Vector3.UP, v.trap_body_yaw) * Vector3(v.trap_side, 0, 0)
	var spot: Vector3 = v.trap_ctr + Basis(Vector3.UP, v.trap_body_yaw) * Vector3(v.trap_side * 0.75, 0, 0.0)
	var to := spot - global_position
	to.y = 0.0
	if to.length() < 0.05:
		return Vector3.ZERO
	return to.normalized() * clampf(to.length() * 3.0, 0.0, 0.5)

## Физика своего героя в капкане. true — стоит на месте.
func _trap_tick(delta: float) -> bool:
	if puppet:
		return true
	if trap_exit >= 0.0:
		if trap_exit >= 0.25 and not _trap_hit_done:
			_trap_hit_done = true
			# подскок на 0,3 м в сторону от капкана
			velocity = Basis(Vector3.UP, trap_body_yaw) * Vector3(-trap_side * 2.6, 0, 0) + Vector3(0, 2.6, 0)
			trap_shake = 0.3
			squash = 0.0
		return trap_exit < 0.25
	if limp() or carried_by != 0 or in_scene or dead or flying:
		if trap_mgr != null:
			trap_mgr.request_open(trap_id, "lost")
		else:
			_trap_clear()
		return false
	if help_k >= 1.0 and trap_mgr != null:
		trap_mgr.request_open(trap_id, "free")
		return true
	return true

## Визуальная часть — одинаково у своего героя и у куклы.
func _trap_vis(d: float, wasd: Vector2) -> void:
	trap_look_t += d
	trap_shake = maxf(0.0, trap_shake - d)
	if trap_id < 0:
		trap_cam = trap_cam.move_toward(Vector3.ZERO, d * 2.0)
		return
	trap_age += d
	trap_solo = maxf(0.0, trap_solo - d)
	_trap_cd = maxf(0.0, _trap_cd - d)
	if trap_exit >= 0.0:
		trap_exit += d
		if trap_exit >= 0.1 and not _trap_sq:
			_trap_sq = true
			squash = 0.5
		trap_leg = TRAP_LEG_BACK - 0.5 * sin(clampf(trap_exit / 0.5, 0.0, 1.0) * PI)
		trap_leg_z = lerpf(trap_leg_z, 0.0, minf(1.0, d * 6.0))
		if trap_exit >= 0.6:
			_trap_clear()
		trap_off = trap_off.move_toward(Vector3.ZERO, d * 1.0)
		trap_lift = 0.0
		return
	# в капкане: свободный — только рывки
	var want_yank := false
	var pressed := wasd.length() > 0.1 and not puppet
	if pressed and not _trap_wasd:
		want_yank = true
	_trap_wasd = pressed
	trap_next -= d
	if trap_ph < 0.0 and trap_age > 0.9 and _trap_cd <= 0.0 and (want_yank or trap_next <= 0.0):
		trap_ph = 0.0
		trap_next = randf_range(1.2, 2.0)
		trap_jerks += 1
		if pressed:
			trap_dir = Basis(Vector3.UP, cam_yaw) * Vector3(wasd.x, 0, wasd.y)
		else:
			var a := randf() * TAU
			trap_dir = Vector3(cos(a), 0, sin(a))
		trap_dir.y = 0.0
		trap_dir = trap_dir.normalized()
		_trap_hit_done = false
	if trap_ph >= 0.0:
		trap_ph += d
		var p := trap_ph
		var amp := 0.0
		if p < 0.12:
			amp = -0.03 * smoothstep(0.0, 0.12, p)
			trap_leg = lerpf(trap_leg, TRAP_LEG_BACK, minf(1.0, d * 16.0))
			trap_lift = 0.0
			trap_tension = 0.0
		elif p < 0.22:
			var u := smoothstep(0.12, 0.22, p)
			amp = lerpf(-0.03, 0.13, u)
			trap_leg = lerpf(trap_leg, TRAP_LEG_BACK - 0.08, minf(1.0, d * 30.0))
			trap_lift = 0.08 * u
			trap_tension = u
		elif p < 0.27:
			amp = lerpf(0.13, 0.105, (p - 0.22) / 0.05)
			trap_lift = 0.08
			trap_tension = 1.0
			if not _trap_hit_done:
				_trap_hit_done = true
				hit_shake = maxf(hit_shake, 0.35)
				squash = 0.55
				if trap_mgr != null and not puppet:
					trap_mgr.chain_clank(trap_id, 1.0)
		elif p < 0.52:
			var u := smoothstep(0.27, 0.52, p)
			amp = lerpf(0.105, 0.0, u)
			trap_lift = lerpf(0.08, 0.0, clampf((p - 0.27) / 0.12, 0.0, 1.0))
			trap_tension = 1.0 - u
			trap_leg = lerpf(trap_leg, TRAP_LEG_BACK, minf(1.0, d * 9.0))
		else:
			trap_ph = -1.0
			_trap_cd = 0.3
			squash = maxf(squash, 0.3)
			trap_lift = 0.0
			trap_tension = 0.0
		trap_off = trap_dir * amp * (1.0 if trap_dir.dot(trap_chain_dir) > 0.0 else 0.3)
		trap_off.y = 0.03 * sin(clampf((p - 0.12) / 0.15, 0.0, 1.0) * PI) if p < 0.3 else 0.0
	else:
		trap_off = trap_off.move_toward(Vector3.ZERO, d * 0.6)
		trap_leg = lerpf(trap_leg, TRAP_LEG_BACK + sin(t * 2.0) * 0.02, minf(1.0, d * 8.0))
		trap_lift = 0.0
		trap_tension = move_toward(trap_tension, 0.0, d * 2.0)
	trap_ctr = trap_foot()        # капкан всегда под ступнёй (по позе, а не по расчёту)
	trap_lift = _trap_foot_up     # и поднимается вместе с ней
	# камера от первого лица: кивок после щелчка, лёгкая отдача на рывках, иногда сама смотрит вниз
	var c := Vector3.ZERO
	var snap_k := exp(-trap_age / 0.2) if trap_age < 1.0 else 0.0
	c.y -= 0.05 * snap_k
	if trap_age < 1.6:
		c.x -= 0.2 * (smoothstep(0.0, 0.1, trap_age) if trap_age < 0.5 else exp(-(trap_age - 0.5) / 0.35))
	if trap_ph >= 0.22 and trap_ph < 0.4:
		c.y -= 0.02
		c.z += 0.026 * sign(trap_dir.x + 0.001)
	if trap_jerks > 0 and trap_jerks % 4 == 3 and trap_ph >= 0.6:
		trap_dip = 0.4
	trap_dip = maxf(0.0, trap_dip - d)
	if trap_dip > 0.0:
		c.x -= 0.26 * sin(clampf(1.0 - trap_dip / 0.4, 0.0, 1.0) * PI)
	trap_cam = trap_cam.lerp(c, minf(1.0, d * 20.0))
	# от первого лица после щелчка взгляд сам опускается на капкан (мышь двинул — управление у игрока)
	if not puppet and first_person and trap_age < 1.6 and trap_look_t > 0.4:
		cam_pitch = move_toward(cam_pitch, -0.12, d * 2.0)
	# один: камера плавно вниз до −50°, пока жмёт (двинул мышью — управление у игрока)
	if not puppet and first_person and trap_solo > 0.0 and trap_look_t > 0.7:
		cam_pitch = move_toward(cam_pitch, -0.6, d * 3.0)

func _trap_face() -> Array:
	if trap_exit >= 0.0:
		return ["happy", "joy"]
	if trap_age < 0.35:
		return ["open", ""]
	if trap_ph >= 0.1 and trap_ph < 0.3:
		return ["focus", ""]
	if trap_solo > 0.0:
		return ["unsure" if trap_jerks % 4 == 3 and fmod(t, 1.0) < 0.3 else "focus", ""]
	return ["unsure", ""]

## Каналы позы зажатого.
func _trap_act() -> Dictionary:
	var a := trap_age
	var s := trap_side * TRAP_SIDE_LEAN
	if trap_exit >= 0.0:
		return {"lean": 0.2, "side": 0.08 * s, "hp": 0.1, "arms": 1.2}
	if trap_help_p() > 0.0 and trap_solo <= 0.0:
		var p := trap_help_p()
		return {"lean": 0.05 if p >= 0.7 else -0.12, "side": -0.15 * s, "hp": 0.4, "crouch": 0.15, "arms": 0.4}
	if trap_solo > 0.0 and a > 0.8:
		# один: наклон 0.5, присел, обе кисти на дугах
		return {"lean": -0.5, "crouch": 0.5, "hp": 0.2, "side": 0.05 * s}
	if a < 0.08:
		return {"crouch": 0.25, "lean": 0.1, "arms": 3.0, "hp": -0.2}
	if a < 0.45:
		return {"lean": 0.35, "side": -0.12 * s, "arms": 2.6, "hp": -0.35}
	if a < 0.9:
		return {"lean": 0.12, "side": -0.1 * s, "arms": 0.2, "hp": 0.35, "crouch": 0.1}
	var look_down := 0.3 if sin(t * 0.9) > -0.2 else -0.2
	var out := {"lean": -0.12, "side": -0.10 * s, "hp": look_down, "stance": 0.0}
	if trap_ph >= 0.0:
		if trap_ph < 0.12:
			out["crouch"] = 0.3
		elif trap_ph < 0.27:
			out["lean"] = 0.20
			out["arms"] = 1.5
		else:
			out["lean"] = 0.0
	return out

func trap_help_p() -> float:
	return help_k if help_k > 0.02 else 0.0

## Каналы позы друга, разжимающего капкан.
func _trap_help_act() -> Dictionary:
	var p: float = helping.help_k
	if p >= 0.7:
		return {"crouch": 0.6, "lean": 0.2, "arms": 0.7, "hp": -0.2}
	return {"crouch": 0.9, "lean": -0.30, "hp": -0.3, "fwd": 0.0, "side": sin(t * 5.0) * 0.03}

## Куда лягут кисти: на дуги капкана (жертвы или того, над кем склонился друг).
func _trap_busy() -> bool:
	return trap_id >= 0 or (helping != null and is_instance_valid(helping) and helping.trap_id >= 0)

func _trap_hands() -> Array:
	var src: CharacterBody3D = null
	if trap_id >= 0 and trap_exit < 0.0 and trap_solo > 0.0 and trap_age > 0.8:
		src = self
	elif helping != null and is_instance_valid(helping) and helping.trap_id >= 0 and helping.trap_exit < 0.0:
		src = helping
	if src == null or limp():
		return []
	var ty := Basis(Vector3.UP, src.trap_yaw)
	var p: float = src.help_k
	var k := (1.0 - 0.3 * clampf(p / 0.7, 0.0, 1.0)) if p < 0.7 else 0.0
	var th := k * PI * 0.5
	var shake := Vector3(sin(t * 44.0), 0, cos(t * 37.0)) * 0.006 * clampf(p / 0.7, 0.0, 1.0)
	var ra := TrapLook.G + TrapLook.R * cos(th)
	var ya := TrapLook.R * sin(th) + 0.03
	# обе кисти на БЛИЖНЕЙ к тому, кто тянет, дуге (рука не идёт через тело зажатого), по краям дуги
	var pa: Vector3 = src.trap_ctr + ty * Vector3(ra, ya, 0.0)
	var pb: Vector3 = src.trap_ctr + ty * Vector3(-ra, ya, 0.0)
	var near_p: Vector3 = pa if pa.distance_to(global_position) < pb.distance_to(global_position) else pb
	var along: Vector3 = (ty * Vector3(0, 0, 1)).normalized()
	var right := model.global_transform.basis.x.normalized()
	var q0: Vector3 = near_p - along * 0.09 + shake
	var q1: Vector3 = near_p + along * 0.09 - shake
	var left_pt: Vector3 = q0 if (q0 - global_position).dot(right) < (q1 - global_position).dot(right) else q1
	var right_pt: Vector3 = q1 if left_pt == q0 else q0
	return [left_pt, right_pt]

## Тела друга и зажатого не ближе 0,9 м (центры), иначе входят друг в друга (особенно у куклы по сети).
func _trap_keep_apart(v: CharacterBody3D) -> void:
	var off := global_position - v.global_position
	off.y = 0.0
	if off.length() < 1.1:
		var dir := off.normalized() if off.length() > 0.02 else Basis(Vector3.UP, v.trap_body_yaw) * Vector3(v.trap_side, 0, 0)
		var p := v.global_position + dir * 1.1
		global_position.x = p.x
		global_position.z = p.z
