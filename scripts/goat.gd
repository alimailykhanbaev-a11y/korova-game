extends Node3D
## Горный козёл (модель: репо blender, проекты/korova/goat/model.py → assets/goat.glb).
## Живёт в «Крутых скалах» (локация 3). Бродит, щиплет мох (колокольчика нет — пользователю не понравился, 19.12.2026).
## Заметил героя — поднимает голову, бьёт копытом, фыркает, опускает рога (предупреждение ~1,7 с)
## и таранит почти по прямой. Убежать нельзя (он быстрее), увернуться вбок — можно.
## Попал — герой отлетает ~10 м (на краю — летит вниз) и лежит без сознания, как от брошенной вещи.
## Промахнулся — тормозит юзом, разворачивается и пробует ещё. Попал — трясёт головой и уходит.
## Мультиплеер: решает хост; гости видят куклу (scripts/net_mobs.gd, «mob_goat»).

signal hit_hero(hero: Node3D, dmg: float)

const MODEL := preload("res://assets/goat.glb")
const SND_HOOF := [
	preload("res://assets/sounds/hoof1.ogg"),
	preload("res://assets/sounds/hoof2.ogg"),
	preload("res://assets/sounds/hoof3.ogg"),
	preload("res://assets/sounds/hoof4.ogg"),
]
# настоящие записи, CC0 (assets/sounds/LICENSE goat (CC0).txt): заметил — «мэ», разбег — длинное «мэ-э», удар — глухой стук
const SND := {
	"snort": [preload("res://assets/sounds/goat_alert.wav"), preload("res://assets/sounds/goat_alert2.wav")],
	"bleat": [preload("res://assets/sounds/goat_charge.wav")],
	"thud": [preload("res://assets/sounds/goat_hit.wav")],
}
const CAUSE := "Тебя сбросил горный козёл…"

const WALK := 0.9
const CHARGE_V := 9.5          # герой бегает 6,8 м/с: убежать нельзя, отскочить вбок — можно
const NOTICE_R := 18.0         # замечает героя перед собой
const NOTICE_NEAR := 7.0       # а так близко — и сзади
const FORGET_R := 32.0
const FOV := 150.0
const WINDUP := 1.7            # предупреждение перед разбегом
const CHARGE_MAX := 2.6        # сколько бежит, если не попал
const TURN := 0.9              # рад/с: в разбеге почти не сворачивает
const HIT_R := 1.2             # от лба до героя
const HIT_DMG := 12.0
const KNOCK_H := 7.5           # отлёт высокой дугой: по воздуху ~10 м, катится немного (tools/goattest.gd)
const KNOCK_V := 10.5
const STUN_S := 3.5            # без сознания, как от удара другом (hero.gd STUN_S)
const CD_HIT := 9.0            # попал — столько не трогает
const CD_MISS := 2.0
const FLAT := 0.5              # круче не ходит (козёл — по крутому может)
const REACH_Y := 2.5           # герой выше/ниже на столько — не достать, только смотрит
const GIRTH := 0.55
const SEE_R := 140.0           # дальше не рисуется и не анимируется

enum { GRAZE, WANDER, ALERT, CHARGE, SKID, RECOVER }
const NAMES := ["GRAZE", "WANDER", "ALERT", "CHARGE", "SKID", "RECOVER"]

var terrain: Node3D
var heroes: Array = []
var home := Vector3.ZERO
var home_loc := 3
var rng := RandomNumberGenerator.new()
var puppet := false            # гость: кукла, двигается по сообщениям хоста
var state := GRAZE
var state_t := 0.0
var state_len := 3.0
var yaw := 0.0
var spd := 0.0                 # текущая скорость, м/с
var goal := Vector3.ZERO
var target: Node3D
var cd := 0.0
var hit_ok := false            # в этом разбеге уже попал
var t := 0.0
var h_dist := INF

var model: Node3D
var skel: Skeleton3D
var B := {}                    # имя кости → номер
var _rest := {}                # номер → поворот покоя
var _gbasis := {}              # номер → базис кости в покое (в осях козла)
var _pose := {}                # номер → добавочный поворот в этом кадре
var walk_ph := 0.0
var head_k := 0.0              # опустил голову к траве
var ram_k := 0.0               # опустил рога для удара
var up_k := 0.0                # вскинул голову (насторожился)
var stamp_k := 0.0
var shake_k := 0.0
var look := 0.0                # поворот головы к герою
var ear_t := 1.0
var ear_k := 0.0
var tilt := Basis()
var _foot_prev := [0.0, 0.0, 0.0, 0.0]

var solid := AnimatableBody3D.new()
var voice := AudioStreamPlayer3D.new()
var hooves := AudioStreamPlayer3D.new()

# кукла (гость)
var _net_p := Vector3.ZERO
var _net_yaw := 0.0
var _net_prev := Vector3.ZERO

func setup(tr: Node3D, hs: Array, pos: Vector3, seed_v: int) -> void:
	terrain = tr
	heroes = hs
	rng.seed = seed_v
	home = pos
	home_loc = terrain.location_at(pos.x, pos.z)
	position = _push_out(pos, terrain.solids_near(pos.x, pos.z, 3.0))
	position.y = terrain.height_at(position.x, position.z)
	_net_p = position
	yaw = rng.randf() * TAU
	_net_yaw = yaw
	walk_ph = rng.randf() * TAU
	_build()
	_go(GRAZE)

# ---------------- внешний вид ----------------
func _build() -> void:
	model = MODEL.instantiate()
	add_child(model)
	skel = _find_skel(model)
	for i in skel.get_bone_count():
		B[skel.get_bone_name(i)] = i
		_rest[i] = skel.get_bone_rest(i).basis.get_rotation_quaternion()
	var sb := (model.transform * _rel(skel)).basis.orthonormalized()
	for i in skel.get_bone_count():
		_gbasis[i] = (sb * skel.get_bone_global_rest(i).basis).orthonormalized()
	for mi: MeshInstance3D in _meshes(model):
		if mi.name.begins_with("Hoof_"):
			mi.visible = false      # круглые чёрные копыта торчат кругляшами, когда нога поднята (пользователь 19.12.2026)
			continue
		mi.visibility_range_end = SEE_R
		mi.extra_cull_margin = 0.5
		for s in mi.mesh.get_surface_count():
			var m: Material = mi.get_active_material(s)
			# шерсть и рога окрашены по вершинам (model.py: color_at)
			if m is StandardMaterial3D and m.resource_name in ["Sherst", "Roga"]:
				var nm: StandardMaterial3D = m.duplicate()
				nm.vertex_color_use_as_albedo = true
				var horn: bool = m.resource_name == "Roga"
				nm.albedo_color = Color.WHITE if horn else Color(0.8, 0.78, 0.74)     # белая шерсть на снегу не слепит
				nm.roughness = 0.45 if horn else 1.0
				nm.specular_mode = BaseMaterial3D.SPECULAR_DISABLED if not horn else BaseMaterial3D.SPECULAR_SCHLICK_GGX
				mi.set_surface_override_material(s, nm)
	_build_fur()
	# твёрдое тело: герой не проходит сквозь козла
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.55, 0.75, 1.3)
	cs.shape = box
	cs.position = Vector3(0, 0.95, 0)
	solid.add_child(cs)
	solid.sync_to_physics = false
	add_child(solid)
	for p: AudioStreamPlayer3D in [voice, hooves]:
		p.unit_size = 8.0
		p.max_distance = 70.0
		p.position = Vector3(0, 1.0, 0.4)
		add_child(p)

## Мех слоями (в Blender он из волосков-частиц, а они в .glb не попадают): копия тела Body с местом покоя
## и длиной шерсти в CUSTOM0, поверх — FUR_LAYERS раздутых слоёв scripts/goat_shell.gdshader.
const FUR_LAYERS := 9
const FUR_RANGE := 26.0         # дальше ворс не рисуется
static var _fur_mesh: ArrayMesh
static var _fur_mat: Material
func _build_fur() -> void:
	var body_mi: MeshInstance3D = null
	for mi: MeshInstance3D in _meshes(model):
		if mi.name == "Body":
			body_mi = mi
	if body_mi == null:
		return
	if _fur_mesh == null:
		var arr: Array = body_mi.mesh.surface_get_arrays(0)
		var V: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		# морда — у кости головы: там шерсть короткая, чтобы не лезла на глаза и нос
		var xf := _rel(body_mi).affine_inverse() * _rel(skel)
		var h0: Vector3 = xf * skel.get_bone_global_rest(B["Head"]).origin
		var h1: Vector3 = xf * (skel.get_bone_global_rest(B["Head"]) * Vector3(0, 0.32, 0))
		var top := -INF
		for v in V:
			top = maxf(top, v.y)
		var R := PackedFloat32Array()
		for v in V:
			var seg := Geometry3D.get_closest_point_to_segment(v, h0, h1)
			var face := smoothstep(0.1, 0.24, v.distance_to(seg))
			var hoof := smoothstep(0.05, 0.2, v.y / top)          # над копытами короче
			R.append_array([v.x, v.y, v.z, maxf(0.15, face) * lerpf(0.35, 1.0, hoof)])
		arr[Mesh.ARRAY_CUSTOM0] = R
		_fur_mesh = ArrayMesh.new()
		_fur_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {},
			Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		var sh: Shader = load("res://scripts/goat_shell.gdshader")
		var prev: ShaderMaterial = null
		for k in FUR_LAYERS:
			var sm := ShaderMaterial.new()
			sm.shader = sh
			sm.set_shader_parameter("layer", float(k + 1) / FUR_LAYERS)
			if prev == null:
				_fur_mat = sm
			else:
				prev.next_pass = sm
			prev = sm
	var fur := MeshInstance3D.new()
	fur.mesh = _fur_mesh
	fur.skin = body_mi.skin
	fur.material_override = _fur_mat
	fur.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fur.visibility_range_end = FUR_RANGE
	fur.extra_cull_margin = 0.5
	body_mi.get_parent().add_child(fur)
	fur.transform = body_mi.transform
	fur.skeleton = fur.get_path_to(skel)

func _find_skel(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var s := _find_skel(c)
		if s:
			return s
	return null

func _meshes(n: Node) -> Array:
	var out := []
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		out.append_array(_meshes(c))
	return out

## Положение узла внутри модели (от модели до узла).
func _rel(n: Node3D) -> Transform3D:
	var xf := Transform3D()
	var p: Node = n
	while p != model and p is Node3D:
		xf = (p as Node3D).transform * xf
		p = p.get_parent()
	return xf

## Повернуть кость вокруг оси козла (x — влево, y — вверх, z — вперёд).
func _rot(nm: String, ax: Vector3, a: float) -> void:
	if not B.has(nm) or absf(a) < 0.0001:
		return
	var i: int = B[nm]
	var gb: Basis = _gbasis[i]
	var la: Vector3 = gb.inverse() * ax
	var cur: Quaternion = _pose.get(i, Quaternion.IDENTITY)
	_pose[i] = cur * Quaternion(la.normalized(), a)

# ---------------- поведение ----------------
func _go(s: int) -> void:
	state = s
	state_t = 0.0
	match s:
		GRAZE:
			state_len = rng.randf_range(3.0, 8.0)
		WANDER:
			_new_goal()
			state_len = 14.0
		RECOVER:
			state_len = 1.6

func _new_goal() -> void:
	for i in 12:
		var a := rng.randf() * TAU
		var r := rng.randf_range(4.0, 14.0)
		var p := home + Vector3(cos(a) * r, 0, sin(a) * r)
		if _can_step(p):
			goal = p
			return
	goal = home

func _can_step(p: Vector3) -> bool:
	if terrain.location_at(p.x, p.z) != home_loc or terrain.in_wall(p.x, p.z, 4.0):
		return false
	if terrain.near_crevasse(p.x, p.z, 1.5):
		return false
	return terrain.normal_at(p.x, p.z).y > FLAT

func _can_hit(h: Node3D) -> bool:
	if h == null or not is_instance_valid(h) or h.get("dead") or h.get("in_scene"):
		return false
	if h.has_method("limp") and h.limp():
		return false      # лежачего не бьёт
	return absf(h.global_position.y - position.y) < REACH_Y

func _nearest() -> Node3D:
	var best: Node3D = null
	h_dist = INF
	for h: Node3D in heroes:
		if not is_instance_valid(h) or h.get("dead"):
			continue
		var d := h.global_position.distance_to(global_position)
		if d < h_dist:
			h_dist = d
			best = h
	return best

func _sees(h: Node3D) -> bool:
	var to := h.global_position - global_position
	var d := Vector2(to.x, to.z).length()
	if d < NOTICE_NEAR:
		return true
	if d > NOTICE_R:
		return false
	var fwd := Vector2(sin(yaw), cos(yaw))
	return fwd.dot(Vector2(to.x, to.z) / d) > cos(deg_to_rad(FOV * 0.5))

func _yaw_to(p: Vector3) -> float:
	return atan2(p.x - position.x, p.z - position.z)

func _process(dt: float) -> void:
	dt = minf(dt, 0.1)
	t += dt
	state_t += dt
	cd = maxf(0.0, cd - dt)
	if puppet:
		_puppet_tick(dt)
	else:
		var nh := _nearest()
		if h_dist > SEE_R * 1.5 and state != CHARGE:
			return      # далеко от всех: стоит как стоял, ничего не считает
		_think(dt, nh)
	_animate(dt)

func _think(dt: float, nh: Node3D) -> void:
	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	match state:
		GRAZE, WANDER:
			spd = move_toward(spd, WALK if state == WANDER else 0.0, dt * 2.0)
			if state == WANDER:
				_turn_to(_yaw_to(goal), 2.0, dt)
				if Vector2(goal.x - position.x, goal.z - position.z).length() < 1.0:
					_go(GRAZE)
			if state_t > state_len:
				_go(WANDER if state == GRAZE else GRAZE)
			if cd <= 0.0 and nh != null and _can_hit(nh) and _sees(nh):
				target = nh
				_go(ALERT)
				_say("snort", 1.0)
		ALERT:
			spd = move_toward(spd, 0.0, dt * 4.0)
			if not _can_hit(target) or target.global_position.distance_to(global_position) > FORGET_R:
				target = null
				_go(WANDER)
			else:
				_turn_to(_yaw_to(target.global_position), 3.5, dt)
				# бьёт копытом дважды, потом опускает рога
				for k: float in [0.65, 1.0]:
					if state_t - dt < k and state_t >= k:
						_hoof(0.7)
				if state_t - dt < 1.2 and state_t >= 1.2:
					_say("snort", 0.85)
				if state_t >= WINDUP:
					hit_ok = false
					_go(CHARGE)
					_say("bleat", 1.0)
		CHARGE:
			spd = move_toward(spd, CHARGE_V, dt * 22.0)
			if target != null and is_instance_valid(target) and not hit_ok:
				var to := target.global_position - global_position
				# пробежал мимо — не разворачивается на ходу
				if Vector2(to.x, to.z).dot(Vector2(fwd.x, fwd.z)) > 0.5:
					_turn_to(_yaw_to(target.global_position), TURN, dt)
			_ram_check()
			if state_t > CHARGE_MAX:
				_go(SKID)
		SKID:
			spd = move_toward(spd, 0.0, dt * 13.0)
			if spd <= 0.05:
				if hit_ok:
					cd = CD_HIT
					_go(RECOVER)
				else:
					cd = CD_MISS
					_go(GRAZE if target == null or not _can_hit(target) else ALERT)
					if state == GRAZE:
						state_len = 1.0
		RECOVER:
			spd = 0.0
			if state_t > state_len:
				# отходит в сторону от сбитого
				if target != null and is_instance_valid(target):
					var away := position - target.global_position
					away.y = 0.0
					home = position + away.normalized() * 6.0 if away.length() > 0.1 else home
				target = null
				_go(WANDER)
	_step(dt, fwd)

func _turn_to(want: float, rate: float, dt: float) -> void:
	yaw = rotate_toward(yaw, want, rate * dt)

func _step(dt: float, _fwd: Vector3) -> void:
	if spd < 0.01:
		_fit_ground()
		return
	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	var np := position + fwd * spd * dt
	var solids: Array = terrain.solids_near(np.x, np.z, GIRTH + 0.5)
	var blocked := not _can_step(np)
	if not blocked:
		var pushed := _push_out(np, solids)
		if pushed.distance_to(np) > 0.05:
			blocked = state == CHARGE      # в разбеге влетел в камень — встаёт как вкопанный
			np = pushed
	if blocked:
		if state == CHARGE:
			_say("thud", 0.8)
			spd = minf(spd, 1.0)
			_go(SKID)
		elif state == WANDER:
			_go(GRAZE)
		spd = 0.0
		_fit_ground()
		return
	position = np
	_fit_ground()

func _push_out(p: Vector3, solids: Array) -> Vector3:
	for i in 4:
		var hit := false
		for s: Vector3 in solids:
			var v := Vector2(p.x - s.x, p.z - s.y)
			var need := s.z + GIRTH
			if v.length() >= need - 0.001:
				continue
			hit = true
			v = v.normalized() if v.length() > 0.01 else Vector2(1, 0)
			p.x = s.x + v.x * need
			p.z = s.y + v.y * need
		if not hit:
			break
	return p

func _fit_ground() -> void:
	position.y = terrain.height_at(position.x, position.z)

## Лоб козла: здесь проверяем, попал ли.
func head_pos() -> Vector3:
	return global_position + Vector3(sin(yaw), 0, cos(yaw)) * 0.85 + Vector3(0, 0.9, 0)

func _ram_check() -> void:
	if hit_ok:
		return
	for h: Node3D in heroes:
		if not _can_hit(h):
			continue
		var c: Vector3 = h.global_position + Vector3(0, 0.6, 0)
		var hp := head_pos()
		if Vector2(c.x - hp.x, c.z - hp.z).length() < HIT_R and absf(c.y - hp.y) < 1.3:
			_ram(h)
			return

## Удар: герой летит ~10 м и лежит без сознания.
func _ram(h: Node3D) -> void:
	hit_ok = true
	target = h
	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	var away := h.global_position - global_position
	away.y = 0.0
	var dir := (fwd * 0.65 + away.normalized() * 0.35).normalized() if away.length() > 0.05 else fwd
	var v := dir * KNOCK_H + Vector3.UP * KNOCK_V
	_say("thud", 1.0)
	if h.get("puppet") == true:
		# гость: удар и отлёт применяет его компьютер (net_mobs.gd «mob_hit», net_game.gd «knock»)
		Net.send_event("mob_hit", [HIT_DMG, v, CAUSE], h.net_id)
		h.knock(v, 0.6, STUN_S)
	else:
		if h.get("hp") != null and h.hp <= HIT_DMG:
			h.death_cause = CAUSE
		h.take_hit(HIT_DMG, v)
		if not h.dead:
			h.knock(v, 0.6, STUN_S)
	hit_hero.emit(h, HIT_DMG)
	print("козёл: таран −", HIT_DMG, " отлёт ", v.round())
	_go(SKID)

# ---------------- кукла (гость) ----------------
func puppet_set(p: Vector3, y: float, st: int) -> void:
	_net_p = p
	_net_yaw = y
	if st != state:
		state = st
		state_t = 0.0
		if st == CHARGE:
			_say("bleat", 1.0)
		elif st == ALERT:
			_say("snort", 1.0)

func _puppet_tick(dt: float) -> void:
	var prev := position
	if position.distance_to(_net_p) > 6.0:
		position = _net_p
	else:
		position = position.lerp(_net_p, minf(1.0, dt * 10.0))
	yaw = lerp_angle(yaw, _net_yaw, minf(1.0, dt * 10.0))
	var v := Vector2(position.x - prev.x, position.z - prev.z).length() / maxf(dt, 0.001)
	spd = lerpf(spd, v, minf(1.0, dt * 8.0))
	if state == ALERT:
		for k: float in [0.65, 1.0]:
			if state_t - dt < k and state_t >= k:
				_hoof(0.7)

# ---------------- анимация ----------------
func _animate(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam != null and cam.global_position.distance_to(global_position) > SEE_R:
		return
	_pose.clear()
	var run := clampf((spd - 2.0) / 5.0, 0.0, 1.0)      # 0 — шаг, 1 — галоп
	var stride := lerpf(0.75, 2.3, run)
	walk_ph = fmod(walk_ph + spd / stride * TAU * dt, TAU * 100.0)
	var amp := clampf(spd * 0.22, 0.0, 0.32) + run * 0.3
	# голова: трава, насторожился, рога вперёд, трясёт после удара
	head_k = move_toward(head_k, 1.0 if state == GRAZE and spd < 0.3 else 0.0, dt * 1.5)
	up_k = move_toward(up_k, 1.0 if state == ALERT and state_t < 1.2 else 0.0, dt * 4.0)
	ram_k = move_toward(ram_k, 1.0 if (state == ALERT and state_t >= 1.15) or (state == CHARGE and not hit_ok) else 0.0, dt * 4.0)
	stamp_k = 1.0 if state == ALERT and state_t > 0.45 and state_t < 1.15 else move_toward(stamp_k, 0.0, dt * 4.0)
	shake_k = move_toward(shake_k, 1.0 if state == RECOVER or (state == SKID and hit_ok) else 0.0, dt * 3.0)
	var want_look := 0.0
	if target != null and is_instance_valid(target) and state in [ALERT, SKID]:
		want_look = clampf(wrapf(_yaw_to(target.global_position) - yaw, -PI, PI), -0.8, 0.8)
	look = lerpf(look, want_look, minf(1.0, dt * 5.0))
	var X := Vector3.RIGHT      # ось «кивка»: + опускает вперёд направленное и отводит ногу назад
	# ноги: шаг — поочерёдно (зад-лев, перед-лев, зад-прав, перед-прав), галоп — парами
	var legs := [["Arm_U.L", "Arm_L.L", "Foot_F.L", true], ["Arm_U.R", "Arm_L.R", "Foot_F.R", true],
		["Leg_U.L", "Leg_L.L", "Foot_B.L", false], ["Leg_U.R", "Leg_L.R", "Foot_B.R", false]]
	var off_walk := [0.25, 0.75, 0.0, 0.5]
	var off_run := [0.0, 0.12, 0.5, 0.62]
	for i in 4:
		var L: Array = legs[i]
		var ph: float = walk_ph + TAU * lerpf(off_walk[i], off_run[i], run)
		var s := sin(ph)
		var lift := maxf(0.0, cos(ph)) * minf(1.0, spd * 1.5)
		var front: bool = L[3]
		_rot(L[0], X, -s * amp * (1.0 if front else 0.85))
		if front:
			_rot(L[1], X, lift * (0.5 + run * 0.6))
			_rot(L[2], X, lift * 0.4)
		else:
			_rot(L[1], X, -lift * (0.45 + run * 0.5))
			_rot(L[2], X, lift * 0.35)
		# стук копыта, когда нога встаёт на землю
		var c := cos(ph)
		if spd > 0.4 and _foot_prev[i] > 0.0 and c <= 0.0:
			_hoof(0.25 + run * 0.6)
		_foot_prev[i] = c
	# бьёт правым передним копытом
	if stamp_k > 0.0:
		var sp := sin(state_t * TAU * 2.8)
		_rot("Arm_U.R", X, -maxf(0.0, sp) * 0.55 * stamp_k)
		_rot("Arm_L.R", X, maxf(0.0, sp) * 0.9 * stamp_k)
	# спина: в галопе качается
	_rot("Spine", X, sin(walk_ph) * 0.06 * run - ram_k * 0.05)
	_rot("Hips", X, -sin(walk_ph + 0.6) * 0.05 * run)
	# шея и голова
	_rot("Neck", X, head_k * 0.95 + ram_k * 0.5 - up_k * 0.25 + sin(t * 1.3) * 0.03)
	_rot("Head", X, head_k * 0.35 + ram_k * 0.65 - up_k * 0.1)
	_rot("Neck", Vector3.UP, look * 0.6)
	_rot("Head", Vector3.UP, look * 0.4)
	if shake_k > 0.0:
		_rot("Head", Vector3.BACK, sin(t * 22.0) * 0.35 * shake_k)
	_rot("Jaw", X, -(sin(t * 9.0) * 0.5 + 0.5) * 0.12 * head_k)
	# уши подёргиваются, хвостик виляет
	ear_t -= dt
	if ear_t <= 0.0:
		ear_t = rng.randf_range(1.5, 5.0)
		ear_k = 1.0
	ear_k = move_toward(ear_k, 0.0, dt * 5.0)
	var ef := sin(ear_k * PI) * 0.5
	_rot("Ear.L", Vector3.BACK, ef - up_k * 0.3 + ram_k * 0.4)
	_rot("Ear.R", Vector3.BACK, -ef + up_k * 0.3 - ram_k * 0.4)
	_rot("Tail", X, -0.3 * up_k + sin(t * 7.0) * 0.15 * maxf(head_k, run))
	for i in skel.get_bone_count():
		var q: Quaternion = _rest[i]
		if _pose.has(i):
			q = q * _pose[i]
		skel.set_bone_pose_rotation(i, q)
	# тело: подпрыгивает в галопе, кренится по склону
	var bob := absf(sin(walk_ph)) * 0.09 * run
	model.position = Vector3(0, bob - ram_k * 0.04, 0)
	var n: Vector3 = terrain.normal_at(global_position.x, global_position.z)
	var want := Basis(Quaternion(Vector3.UP, n.lerp(Vector3.UP, 0.5).normalized()))
	tilt = tilt.slerp(want, minf(1.0, dt * 6.0))
	basis = tilt * Basis(Vector3.UP, yaw)
# ---------------- звук ----------------
func _say(nm: String, pitch: float) -> void:
	var list: Array = SND[nm]
	voice.stream = list[rng.randi() % list.size()]
	voice.pitch_scale = pitch * rng.randf_range(0.94, 1.06)
	voice.play()

func _hoof(loud: float) -> void:
	hooves.stream = SND_HOOF[rng.randi() % SND_HOOF.size()]
	hooves.volume_db = linear_to_db(clampf(loud, 0.05, 1.0)) + 2.0
	hooves.pitch_scale = rng.randf_range(1.05, 1.25)      # копытца меньше оленьих
	hooves.play()
