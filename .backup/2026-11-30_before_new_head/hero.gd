extends CharacterBody3D
## Герой: маленький, кругленький, цельное мягкое тело, длинные руки почти до земли,
## короткие ножки, на голову надето перевёрнутое ведро со смайликом.

const Cfg := preload("res://scripts/settings.gd")
const WALK := 4.2
const RUN := 6.8
const JUMP := 6.0
const GRAVITY := 17.0
const BODY_MESH := "res://characters/hero_body.res"

# точки скелета — те же, что в tools/build_hero_body.gd
const BODY_ROOT := Vector3(0, 0.6, 0)
const SHOULDER := Vector3(0.32, 0.74, 0.0)
const HIP := Vector3(0.17, 0.34, 0.0)
const HAND := Vector3(0.623, 0.27, -0.016)    # запястье; дальше — кисть (hero_hand.gd)
const Hand := preload("res://scripts/hero_hand.gd")
const ARM_SEGS := 4
const EYE_Y := 1.3
enum { B_BODY, B_LEG_L, B_LEG_R }
const B_ARM0 := [3, 7]   # первое звено левой и правой руки

var cam_yaw := 0.0
var cam_pitch := -0.32
var rig: Node3D
var spring: SpringArm3D
var camera: Camera3D

var model: Node3D
var skel: Skeleton3D
var bucket: Node3D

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
const SND_SCRAPE := preload("res://assets/sounds/ice_scrape.ogg")
const SNOW_FROM := 385.0       # выше этой высоты под ногами снег
var t := 0.0
var squash := 0.0
var was_on_floor := true
var controls_enabled := true
var first_person := true
# ---------- тестовые штуки (только для разработчика) ----------
# OS.is_debug_build(): true при запуске из Godot, false в выпускной сборке.
var dev_tools := OS.is_debug_build()
# не наш герой (бот, позже — другой игрок): без камеры и клавиш, ведро видно всегда
var remote := false
var jacket := Color(0.93, 0.42, 0.20)
var jacket_trim := Color(0.78, 0.31, 0.14)
var steps_k := 1.0             # громкость шагов
var in_scene := false          # идёт сценка: героя никто не трогает
var pace := 1.0                # множитель скорости (сценки: плавно трогается и останавливается)
var face_yaw := INF            # сценки: куда повёрнуто тело, даже если идёт в другую сторону
var face_speed := 6.0
var act := {}                  # сценки: какую позу принять {канал: цель}; лицо не меняется — его выбирает игрок
var act_w := 9.0               # резкость движений
var _act_x := {}               # где канал сейчас и его скорость
var _act_v := {}
## Каналы: lean — наклон (> 0 назад), side — вбок, crouch — присел, hy/hp/hr — ведро: вбок, вверх, набок,
## arms — руки вверх и в стороны, fwd — руки перед собой, stance — одна нога назад.
const ACTS := ["lean", "side", "crouch", "hy", "hp", "hr", "arms", "fwd", "stance"]

## Внешний вид игрока. Будущие скины добавлять сюда: сценки одевают своих актёров через skin() → wear().
func skin() -> Dictionary:
	return {"jacket": jacket, "jacket_trim": jacket_trim}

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
var seg_len := 0.0
var hv_smooth := Vector3.ZERO   # сглаженная скорость, чтобы руки не дёргались при остановке
var auto_stop_at := 0.0
var auto_run_after := 0.0
# сглаженные углы для анимации
var a_leg := Vector2.ZERO
var a_body := Vector3.ZERO

var _outline := StandardMaterial3D.new()
var brazier: Node3D            # жаровня (scripts/brazier.gd) — одна на всех, может быть у другого игрока
var survival: Node             # тепло и инвентарь этого игрока (scripts/survival.gd)
var hold_item := ""            # что держит в руках (выбрано в инвентаре): "", "brazier", "fuel"
var hold_xf := Transform3D()   # где предмет в руках (между ладонями)
var holding := false           # сейчас держит предмет (ледорубы спрятаны)
var held_sticks: Node3D        # вязанка топлива в руках
var held_berry: Node3D
const HOLD_FUEL := Vector3(0.47, -0.02, -0.38)  # ветки — сбоку у пояса
const HOLD_AT := Vector3(0.41, 0.08, -0.45)  # где правая рука держит предмет (относительно тела)
# от первого лица — относительно глаз: рука с предметом чуть видна снизу справа и не скачет на бегу
const HOLD_FP := {"brazier": Vector3(0.33, -0.31, -0.66), "fuel": Vector3(0.36, -0.40, -0.62), "berry": Vector3(0.34, -0.34, -0.62)}
var cold_slow := 1.0           # холодно — идёт медленнее (1 — нормально)
var arms_frozen := false       # замёрз — руки не бросаются
var knock_t := 0.0             # сбит лавиной: несёт, управление не слушается
var shake := 0.0               # тряска камеры (лавина рядом)

# ---------- здоровье ----------
signal hurt(dmg: float)
signal died
const HP_MAX := 100.0
# само здоровье не восстанавливается — только едой (решение 30.11.2026)
const EAT_S := 1.7             # сколько длится одна ягода
const EAT_BITE := 0.36         # когда ягода попадает в рот (доля от EAT_S)
var eat_t := 0.0               # > 0 — ест
var eat_hand := 0.0            # 0 — рука внизу, 1 — у рта
var eat_lean := 0.0            # наклон тела (меньше нуля — вперёд)
var eat_head := 0.0            # наклон ведра
var eat_chew := 0.0            # жуёт: −1…1
var eat_bitten := true         # ягода уже во рту
var eat_berry: Node3D          # ягодка в пальцах
var eat_drops: CPUParticles3D  # капли сока
var faces := {}                # лица на ведре: обычное, рот открыт, жуёт, доволен
var hp := HP_MAX
var dead := false
var since_hit := 99.0
var hit_shake := 0.0

## Удар монстра: урон, отброс, тряска камеры. ХП кончились — died.
func take_hit(dmg: float, push: Vector3) -> void:
	if dead or in_scene:
		return
	hp = maxf(0.0, hp - dmg)
	since_hit = 0.0
	knock(push, 0.55)
	hit_shake = 1.0
	hurt.emit(dmg)
	if hp <= 0.0:
		dead = true
		died.emit()

## Съесть: прибавить здоровья. false — ещё жуёт прошлое.
func eat(heal: float) -> bool:
	if dead or eat_t > 0.0:
		return false
	eat_t = EAT_S
	eat_bitten = false
	hp = minf(HP_MAX, hp + heal)
	return true

## Ожить с полным здоровьем (после смерти или сна).
func heal_full() -> void:
	hp = HP_MAX
	dead = false
	since_hit = 99.0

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
	if dmg < 1.0 or dead or remote:
		return
	if dmg >= hp:
		death_cause = FALL_CAUSE
	_footstep(3.0)
	take_hit(dmg, Vector3.ZERO)
	fell.emit(h, dmg)

## Удар: отбросить и ненадолго лишить управления (лавина).
func knock(v: Vector3, time: float) -> void:
	fall_h = 0.0
	grip = G_NONE
	velocity = v
	knock_t = time
	squash = 1.0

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
	if parent == bucket or (bucket and bucket.is_ancestor_of(parent)):
		mi.layers = 1 if remote else 2
	return mi

## Лицо на ведре. Рисуется один раз на все вёдра.
static var _face_cache := {}
func _smiley_texture(kind := "smile") -> ImageTexture:
	if _face_cache.has(kind):
		return _face_cache[kind]
	var S := 256
	var img := Image.create(S, S, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var ink := Color(0.08, 0.07, 0.1, 1)
	var dot := func(cx: float, cy: float, r: float, col: Color) -> void:
		for y in range(int(cy - r - 2), int(cy + r + 2)):
			for x in range(int(cx - r - 2), int(cx + r + 2)):
				if x < 0 or y < 0 or x >= S or y >= S:
					continue
				var a := clampf(r - Vector2(x - cx, y - cy).length() + 0.5, 0.0, 1.0)
				if a > 0.0:
					img.set_pixel(x, y, img.get_pixel(x, y).blend(Color(col.r, col.g, col.b, a * col.a)))
	var arc := func(cx: float, cy: float, rx: float, ry: float, a0: float, a1: float, r: float) -> void:
		for i in 60:
			var a := lerpf(a0, a1, i / 59.0)
			dot.call(cx + cos(a) * rx, cy + sin(a) * ry, r, ink)
	var pink := Color(0.95, 0.42, 0.42, 0.55)
	match kind:
		"open":
			# глаза шире, рот нараспашку
			for i in 11:
				dot.call(86.0, 78.0 + i * 3.0, 17.0, ink)
				dot.call(170.0, 78.0 + i * 3.0, 17.0, ink)
			for i in 13:
				dot.call(104.0 + i * 4.0, 180.0, 40.0, ink)
			for i in 9:
				dot.call(112.0 + i * 4.0, 203.0, 14.0, Color(0.90, 0.30, 0.30, 1))
		"chew_l", "chew_r":
			# щека надута, глаза зажмурены
			var m := -1.0 if kind == "chew_l" else 1.0
			for x in [88.0, 168.0]:
				arc.call(x, 112.0, 20.0, 15.0, PI + 0.15, TAU - 0.15, 8.0)
			dot.call(128.0 + m * 76.0, 168.0, 27.0, pink)
			arc.call(128.0 + m * 76.0, 168.0, 30.0, 30.0, -1.1 if m > 0.0 else PI - 1.1, 1.1 if m > 0.0 else PI + 1.1, 6.0)
			for i in 40:
				var q := i / 39.0
				dot.call(98.0 + q * 60.0 + m * 10.0, 176.0 + sin(q * TAU) * 7.0 * m, 8.5, ink)
		"happy":
			for x in [86.0, 170.0]:
				arc.call(x, 116.0, 22.0, 24.0, PI + 0.1, TAU - 0.1, 9.5)
			for x in [56.0, 200.0]:
				dot.call(x, 146.0, 20.0, pink)
			arc.call(128.0, 132.0, 66.0, 66.0, 0.18, PI - 0.18, 10.0)
		_:
			for i in 9:
				dot.call(88.0, 92.0 + i * 3.0, 15.0, ink)
				dot.call(168.0, 92.0 + i * 3.0, 15.0, ink)
			for i in 60:
				var a := lerpf(0.18, PI - 0.18, i / 59.0)
				dot.call(128.0 + cos(a) * 72.0, 128.0 + sin(a) * 62.0, 9.0, ink)
	_face_cache[kind] = ImageTexture.create_from_image(img)
	return _face_cache[kind]

## Ведро одной поверхностью: стенка с ободками, без стыков.
func _bucket_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := []          # радиус, высота, тёмный ли
	rows.append([0.300, 0.004, 1.0])
	var N := 160
	for i in N + 1:
		var y := lerpf(0.0, 0.5, float(i) / N)
		var r := lerpf(0.32, 0.25, y / 0.5)
		var k := 0.0
		for q in [[0.024, 0.030, 0.024], [0.262, 0.026, 0.016], [0.478, 0.026, 0.018]]:
			var u: float = (y - q[0]) / q[1]
			if absf(u) < 1.0:
				r += pow(cos(u * PI * 0.5), 1.5) * q[2]
				k = cos(u * PI * 0.5)
		rows.append([r, y, k])
	rows.append([0.236, 0.502, 0.0])
	rows.append([0.222, 0.492, 0.0])
	rows.append([0.0, 0.492, 0.0])
	var S := 56
	var c0 := Color(0.74, 0.78, 0.82)
	var c1 := Color(0.55, 0.58, 0.63)
	for i in rows.size():
		var a: Array = rows[maxi(i - 1, 0)]
		var b: Array = rows[mini(i + 1, rows.size() - 1)]
		var nv := Vector2(b[1] - a[1], a[0] - b[0]).normalized()
		for j in S + 1:
			var an := TAU * j / S
			st.set_color(c0.lerp(c1, rows[i][2]))
			st.set_normal(Vector3(cos(an) * nv.x, nv.y, sin(an) * nv.x))
			st.add_vertex(Vector3(cos(an) * rows[i][0], rows[i][1], sin(an) * rows[i][0]))
	for i in rows.size() - 1:
		for j in S:
			var p := i * (S + 1) + j
			for q in [p, p + 1, p + S + 1, p + 1, p + S + 2, p + S + 1]:
				st.add_index(q)
	return st.commit()

## Дужка ведра: трубка по полуокружности.
func _handle_mesh(radius: float, tube: float, tilt: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var N := 24
	var R := 8
	var ring := []
	for i in N + 1:
		var a := PI * i / N
		var c := Vector3(cos(a) * radius, -sin(a) * radius * cos(tilt), -sin(a) * radius * sin(tilt))
		var tan := Vector3(-sin(a), -cos(a) * cos(tilt), -cos(a) * sin(tilt)).normalized()
		var n1 := tan.cross(Vector3.FORWARD if absf(tan.z) < 0.9 else Vector3.UP).normalized()
		var n2 := tan.cross(n1)
		var pts := []
		for j in R:
			var b := TAU * j / R
			var nn := n1 * cos(b) + n2 * sin(b)
			pts.append([c + nn * tube, nn])
		ring.append(pts)
	for i in N:
		for j in R:
			var j2 := (j + 1) % R
			for q in [[i, j], [i + 1, j], [i + 1, j2], [i, j], [i + 1, j2], [i, j2]]:
				var v = ring[q[0]][q[1]]
				st.set_normal(v[1])
				st.add_vertex(v[0])
	return st.commit()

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
	for si in 2:
		var side := -1.0 if si == 0 else 1.0
		var sh := Vector3(SHOULDER.x * side, SHOULDER.y, SHOULDER.z)
		var dirv := (Vector3(HAND.x * side, HAND.y, HAND.z) - sh).normalized()
		var parent := B_BODY
		for j in ARM_SEGS:
			var i := skel.add_bone("arm_%s_%d" % ["l" if si == 0 else "r", j])
			skel.set_bone_parent(i, parent)
			var off := (sh - BODY_ROOT) if j == 0 else dirv * seg_len
			skel.set_bone_rest(i, Transform3D(Basis(), off))
			parent = i
	skel.reset_bone_poses()
	var skin := Skin.new()
	for i in skel.get_bone_count():
		skin.add_bind(i, skel.get_bone_global_rest(i).affine_inverse())

	# цельное тело
	var body_mi := MeshInstance3D.new()
	body_mi.mesh = load(BODY_MESH)
	body_mi.skin = skin
	var bm := ShaderMaterial.new()
	bm.shader = load("res://scripts/hero_body.gdshader")
	bm.set_shader_parameter("shoulder", SHOULDER)
	bm.set_shader_parameter("hand", HAND)
	bm.set_shader_parameter("jacket_c", jacket)
	bm.set_shader_parameter("trim_c", jacket_trim)
	bm.next_pass = _outline
	body_mi.material_override = bm
	skel.add_child(body_mi)
	body_mi.skeleton = body_mi.get_path_to(skel)

	# ведро на голове — едет вместе с телом
	var att := BoneAttachment3D.new()
	att.bone_name = "body"
	skel.add_child(att)
	bucket = Node3D.new()
	bucket.position = Vector3(0, 0.885, 0) - BODY_ROOT  # край ведра чуть выше воротника, тела не касается
	att.add_child(bucket)
	var metal := _mat(Color.WHITE, 0.35, 0.75)
	metal.vertex_color_use_as_albedo = true
	metal.vertex_color_is_srgb = true
	var dark := _mat(Color(0.10, 0.10, 0.12), 0.9)
	dark.next_pass = null
	var metal_dark := _mat(Color(0.55, 0.58, 0.63), 0.4, 0.8)
	_part(bucket, _bucket_mesh(), metal)
	# внутри ведра темно
	var inner := CylinderMesh.new()
	inner.top_radius = 0.23
	inner.bottom_radius = 0.298
	inner.height = 0.46
	inner.radial_segments = 40
	inner.cap_bottom = false
	inner.flip_faces = true
	_part(bucket, inner, dark, Vector3(0, 0.25, 0))
	# ушки у края и дужка: лежит спереди на ободе
	for side in [-1.0, 1.0]:
		var ear := SphereMesh.new()
		ear.radius = 0.036
		ear.height = 0.072
		_part(bucket, ear, metal_dark, Vector3(0.325 * side, 0.12, 0))
	var hm := _part(bucket, _handle_mesh(0.333, 0.014, deg_to_rad(84)), metal_dark, Vector3(0, 0.12, 0))
	hm.scale = Vector3(1, 1, 1.12)
	# смайлик нарисован на ведре
	for kind in ["smile", "open", "chew_l", "chew_r", "happy"]:
		var dec := Decal.new()
		dec.texture_albedo = _smiley_texture(kind)
		dec.size = Vector3(0.42, 0.5, 0.34)
		dec.rotation = Vector3(PI / 2, 0, 0)
		dec.position = Vector3(0, 0.27, -0.12)
		dec.upper_fade = 0.0
		dec.lower_fade = 0.0
		dec.layers = 1 if remote else 2
		dec.visible = kind == "smile"
		bucket.add_child(dec)
		faces[kind] = dec
	_build_axes()

## Два ледоруба (по одному в каждой руке) и «растянутые рукава» для броска.
func _build_axes() -> void:
	var steel := _mat(Color(0.72, 0.75, 0.8), 0.3, 0.85)
	var grip_m := _mat(Color(0.12, 0.2, 0.42), 0.7)
	var red := _mat(Color(0.85, 0.2, 0.15), 0.5)
	var glove := _mat(Color(0.16, 0.55, 0.55), 0.78)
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

func _unhandled_input(event: InputEvent) -> void:
	if not controls_enabled:
		return
	# левая кнопка — тянуться руками (первый щелчок только захватывает мышь)
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			want_throw = true
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		charge = -1.0
	# правая кнопка — использовать то, что в руке; E — взять; Q — бросить; 1–4 — выбрать ячейку инвентаря
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT and survival and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		survival.use()
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_E and survival:
		survival.take()
	# Q: держишь — копится сила, отпустил — бросил
	if event is InputEventKey and not event.echo and event.physical_keycode == KEY_Q and survival:
		if event.pressed:
			if survival.can_toss() and toss_t <= 0.0:
				charge = 0.0
				charge_item = survival.held_id()
		elif charge >= 0.0:
			var k := charge_k()
			charge = -1.0
			survival.toss(k)
	# Z — лечь спать до утра (у огня, вечером и ночью)
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_Z and survival:
		survival.request_sleep()
	if event is InputEventKey and event.pressed and not event.echo and survival and event.keycode >= KEY_1 and event.keycode <= KEY_4:
		survival.selected = event.keycode - KEY_1
	if dev_tools and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_V:
		set_first_person(not first_person)
	# T — тепло не уходит
	if dev_tools and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_T and survival:
		survival.no_cold = not survival.no_cold
		if survival.brazier:
			survival.brazier.toast.emit("[тест] Тепло не уходит" if survival.no_cold else "[тест] Холод снова действует", self)
	if dev_tools and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F:
		set_flying(not flying)
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		cam_yaw -= event.relative.x * 0.004 * Cfg.mouse
		cam_pitch = clampf(cam_pitch - event.relative.y * 0.003 * Cfg.mouse, -1.45 if first_person else -1.2, 1.3 if first_person else 0.35)
	if event is InputEventMouseButton and event.pressed and not first_person:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			spring.spring_length = maxf(2.5, spring.spring_length - 0.5)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			spring.spring_length = minf(14.0, spring.spring_length + 0.5)

func _physics_process(delta: float) -> void:
	t += delta
	since_hit += delta
	eat_t = maxf(0.0, eat_t - delta)
	_charge_step(delta)
	var input := Vector2.ZERO
	if controls_enabled:
		if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP): input.y -= 1
		if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN): input.y += 1
		if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT): input.x -= 1
		if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT): input.x += 1
	if auto_walk and (auto_stop_at <= 0.0 or t < auto_stop_at):
		input.y = -1
	input = input.limit_length(1.0)
	var move_yaw := auto_yaw if auto_yaw != INF else cam_yaw
	var dir := Basis(Vector3.UP, move_yaw) * Vector3(input.x, 0, input.y)
	if knock_t > 0.0:
		knock_t -= delta
		dir = Vector3.ZERO
	var spd := RUN if (auto_run or (auto_run_after > 0.0 and t > auto_run_after) or (not remote and Input.is_physical_key_pressed(KEY_SHIFT))) else WALK
	spd *= cold_slow * pace

	# перенесли в другое место или полёт — это не падение
	if flying or _fall_last.distance_squared_to(global_position) > 9.0:
		fall_h = 0.0
	_fall_last = global_position
	if flying:
		_fly(delta, input)
		return
	if knock_t <= 0.0 and _update_grip(delta, dir):
		rig.rotation = Vector3(cam_pitch, cam_yaw, 0)
		_animate(delta, 0.0)
		return
	slick = _floor_slick()
	floor_stop_on_slope = slick < 0.5
	var swim := in_water and global_position.y < water_y - 0.1
	if swim:
		# в воде: всплывает, Пробел — выпрыгнуть на лёд
		velocity.y = lerpf(velocity.y, clampf((water_y - 0.75 - global_position.y) * 4.0, -2.0, 3.0), minf(1.0, 8.0 * delta))
		spd *= 0.45
		if controls_enabled and Input.is_physical_key_pressed(KEY_SPACE) and global_position.y > water_y - 1.5:
			velocity.y = 8.0
	elif not is_on_floor():
		velocity.y -= GRAVITY * delta
	elif jump_once or (controls_enabled and Input.is_physical_key_pressed(KEY_SPACE)) or (auto_jump_every > 0.0 and fmod(t, auto_jump_every) < delta and t > 1.0 and (auto_stop_at <= 0.0 or t < auto_stop_at - 0.8)):
		velocity.y = JUMP
		jump_once = false

	var accel := 14.0 if is_on_floor() else 4.0
	if knock_t > 0.0:
		accel = 0.6   # катится по снегу
	braking = false
	if slick > 0.5 and is_on_floor() and knock_t <= 0.0 and velocity.y <= 0.1:
		_ice_move(dir, spd, delta)
	else:
		velocity.x = move_toward(velocity.x, dir.x * spd, accel * spd * delta)
		velocity.z = move_toward(velocity.z, dir.z * spd, accel * spd * delta)
	var y0 := global_position.y
	move_and_slide()
	_track_fall(y0, delta)
	_scrape()

	if first_person:
		model.rotation.y = lerp_angle(model.rotation.y, cam_yaw, 14.0 * delta)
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
	_animate(delta, minf(hs, spd) * (1.0 if slick < 0.5 else (0.75 if dir.length() > 0.1 else 0.0)))

# ---------- лёд ----------
var terrain: Node3D            # задаёт main.gd
var slick := 0.0               # под ногами голый лёд
var braking := false
var water_y := -INF            # уровень воды в проруби (icekingdom.gd)
var in_water := false
const DEER_CAUSE := "Олень-оборотень тебя растерзал…"
var death_cause := DEER_CAUSE
const ICE_ACCEL := 0.95        # насколько слабо держат ноги (на земле 14)
const ICE_DRAG := 0.55
const ICE_SLOPE := 0.42        # какая часть тяжести тянет вниз по льду
const ICE_MAX := 15.0
const BRAKE := 13.0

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

## Ноги почти не держат: разгон и остановка медленные, со склона несёт. Ctrl — тормозить ледорубом.
func _ice_move(dir: Vector3, spd: float, delta: float) -> void:
	var v := Vector2(velocity.x, velocity.z)
	var n := get_floor_normal()
	braking = controls_enabled and not arms_frozen and (Input.is_physical_key_pressed(KEY_CTRL) or Input.is_physical_key_pressed(KEY_C)) or auto_brake
	var pull := Vector2(n.x, n.z) * GRAVITY * n.y * ICE_SLOPE
	if pull.length() < 0.55:
		pull = Vector2.ZERO
	if braking:
		v = v.move_toward(Vector2.ZERO, BRAKE * delta)
		# зацепился — можно медленно идти
		if dir.length() > 0.1 and v.length() < 1.8:
			v = v.move_toward(Vector2(dir.x, dir.z) * 1.6, 12.0 * delta)
	else:
		v += pull * delta
		if dir.length() > 0.1:
			v = v.move_toward(Vector2(dir.x, dir.z) * spd, ICE_ACCEL * spd * delta)
		else:
			v = v.move_toward(Vector2.ZERO, ICE_DRAG * delta)
	v = v.limit_length(ICE_MAX)
	velocity.x = v.x
	velocity.z = v.y

var auto_brake := false
var _scr: AudioStreamPlayer
func _scrape() -> void:
	var on := braking and is_on_floor() and Vector2(velocity.x, velocity.z).length() > 1.0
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
	var q := PhysicsRayQueryParameters3D.create(a, b)
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q)

## То же, но сквозь листву (что под деревом).
func _ray_ground(a: Vector3, b: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b)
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
	# зверь ближе стены — ледорубы бьют его
	aim_beast = null
	if beast_at.is_valid():
		var bh: Dictionary = beast_at.call(cam.origin, cd, cam.origin.distance_to(hit.position) if hit else far.distance_to(cam.origin))
		if bh and eye.distance_to(bh.pos) <= REACH:
			aim_beast = bh.node
			aim_ok = false
			aim_point = bh.pos
			aim_dir = (aim_point - eye).normalized()

## Бросок рук с ледорубами, рывок и висение. Возвращает true, если движением управляют ледорубы.
func _update_grip(delta: float, dir: Vector3) -> bool:
	throw_cd = maxf(0.0, throw_cd - delta)
	grip_t += delta
	if auto_climb > 0.0 and fmod(t, auto_climb) < delta and t > 0.5:
		want_throw = true
	_find_target()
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
		elif is_instance_valid(aim_beast) and grip != G_HANG and stamina >= MISS_COST * 0.5:
			stamina = maxf(0.0, stamina - MISS_COST)
			strike_at = aim_beast
			anchor = aim_point
			miss_dir = aim_dir
			grip = G_STRIKE
			grip_t = 0.0
		elif aim_ok and stamina >= THROW_COST * 0.5:
			stamina = maxf(0.0, stamina - THROW_COST)
			anchor = aim_point
			anchor_n = aim_n
			grip = G_FLY
			grip_t = 0.0
		else:
			stamina = maxf(0.0, stamina - MISS_COST)
			miss_dir = aim_dir
			if grip != G_HANG:
				grip = G_MISS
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
				# зацепился за стену или край — спасся; за пол под ногами — всё равно удар
				if anchor_n.y <= cos(floor_max_angle) or anchor.y > global_position.y + 0.5:
					fall_h = 0.0
			return true
		G_PULL:
			# тянет к ледорубам: тело повисает чуть ниже точки удара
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
			stamina -= HANG_DRAIN * delta
			velocity = Vector3.ZERO
			var jump := controls_enabled and Input.is_physical_key_pressed(KEY_SPACE)
			var drop := controls_enabled and Input.is_physical_key_pressed(KEY_S) and grip_t > 0.3
			if stamina <= 0.0 or drop or arms_frozen:
				stamina = maxf(stamina, 0.0)
				grip = G_NONE
				return false
			if jump and grip_t > 0.2 and stamina >= HOP_COST:
				# толчок вверх по склону — короткий, чтобы не улетать
				stamina -= HOP_COST
				velocity = Vector3(0, 5.2, 0) - Vector3(anchor_n.x, 0, anchor_n.z) * 1.5
				grip = G_NONE
				return false
			return true
	return false

func _rot(x: float, z: float) -> Quaternion:
	return Quaternion(Vector3.RIGHT, x) * Quaternion(Vector3.BACK, z)

func _footstep(loud := 1.0) -> void:
	loud *= steps_k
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
const STEPS := {"earth": [SND_EARTH, -16.0], "stone": [SND_STONE, -16.0], "snow": [SND_SNOW, -21.0], "ice": [SND_ICE, -21.0]}
const ROCK_NY := 0.79          # земля круче этого — уже скала (как цвет в terrain.gd)
var floor_stone := false       # под ногами камень или пол пещеры, а не земля

func _surface() -> String:
	if slick > 0.5:
		return "ice"
	for k in get_slide_collision_count():
		var c := get_slide_collision(k)
		if c.get_normal().y > 0.7 and c.get_collider() != null:
			floor_stone = c.get_collider().has_meta("stone")
			break
	var p := global_position
	if floor_stone or (terrain != null and terrain.in_cave(p.x, p.z)):
		return "stone"
	if on_ice or (p.y > SNOW_FROM if terrain == null else terrain.snow_at(p.x, p.z, p.y) > 0.5):
		return "snow"
	return "stone" if get_floor_normal().y < ROCK_NY else "earth"

func _animate(d: float, hs: float) -> void:
	var on_floor := is_on_floor()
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
	skel.set_bone_pose_rotation(B_LEG_L, _rot(a_leg.x + _act("stance") * 0.4 - _act("lean") * 0.8, 0))
	skel.set_bone_pose_rotation(B_LEG_R, _rot(a_leg.y - _act("stance") * 0.4 - _act("lean") * 0.8, 0))
	_eat_pose()
	skel.set_bone_pose_rotation(B_BODY, _rot(a_body.x + eat_lean + _act("lean"), a_body.z + _act("side")))
	skel.set_bone_pose_position(B_BODY, BODY_ROOT + Vector3(0, a_body.y, 0))
	bucket.rotation.x = lerpf(bucket.rotation.x, sin(walk_t * 2.0) * 0.07 * amt + eat_head, k if eat_t <= 0.0 else minf(1.0, d * 22.0))
	bucket.rotation.z = lerpf(bucket.rotation.z, sin(walk_t) * 0.16 * amt + eat_chew * 0.07, k)
	if in_scene and not act.is_empty():
		bucket.rotation = Vector3(sin(walk_t * 2.0) * 0.05 * amt + _act("hp"), _act("hy"), sin(walk_t) * 0.09 * amt + _act("hr"))
	# подскок на каждом шаге (только визуально, ноги отрываются от земли)
	var hop := pow(absf(sin(walk_t)), 0.6) * 0.16 * minf(amt, 1.2)
	model.position.y = lerpf(model.position.y, hop, minf(1.0, d * 20.0))
	rig.position = Vector3(0, EYE_Y + model.position.y * 0.5, 0)
	if first_person:
		rig.position += Basis(Vector3.UP, model.rotation.y) * Vector3(0, 0, -0.3)
		# от первого лица: кивок к ягоде и лёгкое жевание
		rig.position += Basis(Vector3.UP, cam_yaw) * Vector3(0, -absf(eat_chew) * 0.012, eat_lean * 0.16)
	camera.rotation = Vector3(eat_lean * 0.28 + eat_head * 0.12, 0, eat_chew * 0.010) if first_person else Vector3.ZERO
	hit_shake = maxf(0.0, hit_shake - d * 2.2)
	var sh_k := shake + hit_shake * 3.0
	if sh_k > 0.0:
		rig.position += Vector3(sin(t * 61.0), sin(t * 47.0 + 1.0), sin(t * 53.0 + 2.0)) * 0.05 * sh_k
	_simulate_arms(d, sw, air)

	# дыхание и плюх при приземлении
	squash = maxf(0.0, squash - d * 4.0)
	var breathe := 1.0 + sin(t * 2.2) * 0.015
	var sq := sin(squash * PI) * 0.22
	var cr := _act("crouch") * 0.16
	model.scale = Vector3(1.0 + sq + cr * 0.6, breathe - sq - cr, 1.0 + sq + cr * 0.6)
	# замерзает — дрожит
	var shiver := clampf((1.0 - cold_slow) / 0.45, 0.0, 1.0)
	model.rotation.z = (sin(t * 47.0) * 0.045 + sin(t * 29.0) * 0.02) * shiver
	if first_person and shiver > 0.0:
		rig.position += Vector3(sin(t * 53.0), sin(t * 41.0), 0) * 0.012 * shiver

## Поза из сценки: каждый канал — пружинка, поэтому движения с разгоном, лёгким перелётом и без рывков.
func _act_pose(d: float) -> void:
	if not in_scene or act.is_empty():
		return
	d = minf(d, 0.033)
	for k: String in ACTS:
		var x: float = _act_x.get(k, 0.0)
		var v: float = _act_v.get(k, 0.0)
		var w := act_w * (1.25 if k in ["hy", "hp"] else 1.0)      # голова раньше тела
		v += (w * w * (float(act.get(k, 0.0)) - x) - 2.0 * 0.68 * w * v) * d
		_act_x[k] = x + v * d
		_act_v[k] = v

func _act(k: String) -> float:
	return _act_x.get(k, 0.0)

## Растягивает кости руки (длина, не толщина): звенья 1..3 отодвигаются от плеча.
var _stretch_k := [1.0, 1.0]
func _set_stretch(si: int, rest_dir: Vector3, k: float) -> void:
	_stretch_k[si] = lerpf(_stretch_k[si], k, 0.6) if k > _stretch_k[si] else k
	for j in range(1, ARM_SEGS):
		skel.set_bone_pose_position(B_ARM0[si] + j, rest_dir * seg_len * _stretch_k[si])

## Куда тянется рука (головка ледоруба) или INF, если руки свободны.
func _grip_point(si: int, body_g: Transform3D) -> Vector3:
	var side := -1.0 if si == 0 else 1.0
	var right := body_g.basis.x.normalized()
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
	return skel.global_transform * (skel.get_bone_global_pose(B_ARM0[si] + ARM_SEGS - 1) * (rest_dir * seg_len))

## Кисть в конце рукава; возвращает точку хвата.
func _place_hand(si: int, b: Basis, rest_dir: Vector3, curl: float, d: float) -> Vector3:
	var hd: Node3D = hands[si]
	hd.global_transform = Transform3D(b, _wrist(si, rest_dir))
	hd.want = curl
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
	var item := "berry" if eat_t > 0.0 else hold_item
	toss_t = maxf(0.0, toss_t - d)
	if toss_t > 0.0:
		item = toss_item
	var body_basis := Basis(_rot(a_body.x + eat_lean + _act("lean"), a_body.z + _act("side")))
	var body_g := skel.global_transform * Transform3D(body_basis, BODY_ROOT + Vector3(0, a_body.y, 0))
	var sk_inv := skel.global_transform.affine_inverse()
	var hv := Vector3(velocity.x, 0, velocity.z)
	hv_smooth = hv_smooth.lerp(hv, minf(1.0, d * 5.0))
	# на ходу руки мягкие, а когда стоит — быстро успокаиваются
	var move_k := clampf(hv.length() / WALK, 0.0, 1.0)
	var damp := lerpf(0.8, 0.93, move_k)
	var stiff := lerpf(0.16, 0.06, move_k)
	var fwd := model.global_transform.basis * Vector3.FORWARD
	var ground_y := global_position.y + 0.2
	var body_inv := body_g.affine_inverse()
	var torso_r := Vector3(0.37, 0.40, 0.37) + Vector3.ONE * 0.085
	var torso_c := Vector3(0, 0.56, 0) - BODY_ROOT
	for si in 2:
		var side := -1.0 if si == 0 else 1.0
		var sh_local := Vector3(SHOULDER.x * side, SHOULDER.y, SHOULDER.z) - BODY_ROOT
		var rest_dir := (Vector3(HAND.x * side, HAND.y, HAND.z) - Vector3(SHOULDER.x * side, SHOULDER.y, SHOULDER.z)).normalized()
		var rest_w := (body_g.basis * rest_dir).normalized()
		# в покое рука просто висит вниз (чуть наружу), а не торчит как в исходной позе
		var hang_w := (body_g.basis * Vector3(0.12 * side, -1.0, 0.0)).normalized()
		var shoulder := body_g * sh_local
		var pts: PackedVector3Array = arm_pts[si]
		var prev: PackedVector3Array = arm_prev[si]
		if not arm_ready or pts.size() != ARM_SEGS + 1:
			pts.resize(ARM_SEGS + 1)
			prev.resize(ARM_SEGS + 1)
			for j in ARM_SEGS + 1:
				pts[j] = shoulder + rest_w * seg_len * j
				prev[j] = pts[j]
		pts[0] = shoulder
		prev[0] = shoulder
		# силы: тяжесть, руки отстают назад при ходьбе, раскачка в такт шагам, в прыжке — вверх
		var acc := Vector3(0, -9.8, 0) - hv_smooth * 1.25 + fwd * (sw * side * 7.0) + Vector3(0, 14.0, 0) * air + body_g.basis.x * side * 6.0 * air \
			+ Vector3(0, 11.5, 0) * _act("arms") + body_g.basis.x * side * 7.0 * _act("arms") + fwd * 11.0 * _act("fwd") + Vector3(0, 8.0, 0) * _act("fwd")
		for j in range(1, ARM_SEGS + 1):
			var cur := pts[j]
			var vel := (cur - prev[j]) * damp
			prev[j] = cur
			pts[j] = cur + vel + acc * d * d
			# мягкая упругость, чтобы рука не была совсем верёвкой
			var target := pts[j - 1] + hang_w * seg_len
			pts[j] = pts[j].lerp(target, stiff)
		for it in 4:
			for j in range(1, ARM_SEGS + 1):
				var v := pts[j] - pts[j - 1]
				pts[j] = pts[j - 1] + v.normalized() * seg_len
				if pts[j].y < ground_y:
					pts[j].y = ground_y
				# рука ложится по круглому животу, а не проходит сквозь него
				var lp := body_inv * pts[j]
				var q := (lp - torso_c) / torso_r
				if q.length() < 1.0:
					pts[j] = body_g * (q.normalized() * torso_r + torso_c)
		# руки выброшены вперёд: тянутся прямо к ледорубам
		var reach_pt := _grip_point(si, body_g)
		if reach_pt == Vector3.INF and item != "" and si == 1:
			# правая рука держит предмет чуть впереди и сбоку; левая — с ледорубом, как обычно
			var hp := body_g * (HOLD_FUEL if item == "fuel" else HOLD_AT)
			var rt := body_g.basis.x.normalized()
			if first_person:
				var yb := Basis(Vector3.UP, cam_yaw)
				rt = yb.x
				var bob := Vector3(sin(walk_t) * 0.012, -absf(sin(walk_t)) * 0.016, 0.0) * move_k
				hp = rig.global_position + yb * (HOLD_FP.get(item, HOLD_FP["fuel"]) + bob)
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
				prev[j] = pts[j]
			if eat_hand > 0.0:
				# подносит ягоду ко рту: локоть вперёд и в сторону, кисть повёрнута к лицу
				var mouth := _mouth()
				var b := Basis(Vector3.UP, cam_yaw) if first_person else body_g.basis.orthonormalized()
				var wrist := mouth + b * (Vector3(0.13, -0.10, -0.12) if first_person else Vector3(0.13, -0.11, -0.14))
				var elbow := wrist + b * (Vector3(0.22, -0.24, -0.10) if first_person else Vector3(0.26, -0.22, -0.16))
				for j in ARM_SEGS + 1:
					var k := float(j) / ARM_SEGS
					var q := shoulder * (1.0 - k) * (1.0 - k) + elbow * 2.0 * k * (1.0 - k) + wrist * k * k
					pts[j] = pts[j].lerp(q, eat_hand)
					prev[j] = pts[j]
			var dist := 0.0
			for j in ARM_SEGS:
				dist += pts[j].distance_to(pts[j + 1])
			_set_stretch(si, rest_dir, maxf(0.3, (dist - seg_len) / (seg_len * (ARM_SEGS - 1))))
			arm_pts[si] = pts
			arm_prev[si] = prev
			axes[si].visible = false
			_bones_from_points(si, pts, body_basis, rest_dir, sk_inv)
			# запястье прямое: кисть продолжает руку. Жаровню держит за ручку сверху,
			# ветки — сбоку, как факел: большой палец сверху, ладонь к себе
			var arm_d := (pts[ARM_SEGS] - pts[ARM_SEGS - 1]).normalized()
			var ax := -rt if item == "brazier" else (Vector3.UP * 0.92 - rt * 0.38)
			ax = (ax - arm_d * ax.dot(arm_d)).normalized()
			if item == "fuel":
				ax = (ax + arm_d * 0.22).normalized()
			hold_xf = Transform3D(_hand_basis(si, ax, arm_d), Vector3.ZERO)
			hold_xf.origin = _place_hand(si, hold_xf.basis, rest_dir, 1.0 if item == "brazier" else 0.85, d)
			continue
		var k_stretch := 1.0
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
			k_stretch = maxf(0.25, (hand_d - seg_len) / (seg_len * (ARM_SEGS - 1)))
			for j in ARM_SEGS + 1:
				pts[j] = shoulder.lerp(hand, float(j) / ARM_SEGS)
				prev[j] = pts[j]
		_set_stretch(si, rest_dir, k_stretch)
		arm_pts[si] = pts
		arm_prev[si] = prev
		_bones_from_points(si, pts, body_basis, rest_dir, sk_inv)
		if reach == Vector3.ZERO:
			hb = _hand_basis(si, shaft, pts[ARM_SEGS] - pts[ARM_SEGS - 2])
		_place_axe(si, _place_hand(si, hb, rest_dir, 1.0, d), shaft, reach)
		axes[si].visible = true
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

# ---------- еда ----------
static func _hump(p: float, a: float, b: float, c: float, d: float) -> float:
	return smoothstep(a, b, p) * (1.0 - smoothstep(c, d, p))

## Движения еды: чуть откинулся — потянулся к ягоде — ам! — жуёт — доволен.
func _eat_pose() -> void:
	# полез на стену, сбили, взял другое — не до еды
	if dead or grip != G_NONE or knock_t > 0.0 or not (hold_item in ["", "berry"]):
		eat_t = 0.0
	if eat_t <= 0.0:
		eat_hand = 0.0
		eat_lean = 0.0
		eat_head = 0.0
		eat_chew = 0.0
		eat_bitten = true
		_face("smile")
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

func _face(kind: String) -> void:
	for f: String in faces:
		faces[f].visible = f == kind
	# жуёт — ведро чуть сплющивается
	var c := absf(eat_chew)
	var gape := 0.05 if kind == "open" else 0.0
	bucket.scale = Vector3(1.0 + c * 0.05 - gape * 0.4, 1.0 - c * 0.07 + gape, 1.0 + c * 0.05 - gape * 0.4)

## Где рот: на ведре, от первого лица — под глазами.
func _mouth() -> Vector3:
	if first_person:
		return rig.global_position + Basis(Vector3.UP, cam_yaw) * Vector3(0.0, -0.25, -0.38)
	return bucket.global_transform * Vector3(0, 0.185, -0.30)

## Ягодка в пальцах, её полёт в рот и капли сока.
func _eat_show() -> void:
	if eat_t <= 0.0 or eat_bitten and eat_berry == null:
		if eat_berry:
			eat_berry.visible = false
		return
	if eat_berry == null:
		var look := preload("res://scripts/items_look.gd")
		eat_berry = Node3D.new()
		eat_berry.top_level = true
		add_child(eat_berry)
		eat_berry.add_child(look.one_berry(0.062, 0.006))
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

## Точки руки -> повороты костей.
func _bones_from_points(si: int, pts: PackedVector3Array, body_basis: Basis, rest_dir: Vector3, sk_inv: Transform3D) -> void:
	var parent_basis := body_basis
	var r := rest_dir
	for j in ARM_SEGS:
		var a := sk_inv * pts[j]
		var b := sk_inv * pts[j + 1]
		var dd := (b - a).normalized()
		var g := Basis(Quaternion(r, dd)) if r.dot(dd) > -0.999 else Basis()
		var local := parent_basis.inverse() * g
		skel.set_bone_pose_rotation(B_ARM0[si] + j, local.get_rotation_quaternion())
		parent_basis = g

## Охапка веток, которую герой держит в руках, когда выбрал топливо.
func _make_sticks() -> Node3D:
	var n := Node3D.new()
	n.top_level = true
	add_child(n)
	var mi: MeshInstance3D = preload("res://scripts/items_look.gd").bundle(0.54, 0.0255, 3, 0.006)
	n.add_child(mi)
	return n
