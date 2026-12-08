extends Node3D
## Йети — один на всё Царство льда (main.gd _yeti_home → chunks.FIXED "yeti": живёт, только когда герой рядом).
## Пока мирный: бродит по ровным местам, стоит и озирается, на героя рядом оборачивается и смотрит.
## Ходьба: каждая нога ставится на землю лучом (лёд, снег, мосты) и сгибается по расчёту (IK),
## таз опускается так, чтобы обе ноги доставали, ступня ложится по наклону земли — сквозь землю не проходит.
## Модель: assets/yeti.res (tools/make_yeti.py → bake_yeti.gd), мех и раскачка — yeti_shell.gdshader (sway/wind).

## SIZE — во сколько раз модель (2,34 м) увеличена: 1.88 → 4,4 м, в 4 раза выше героя (решение пользователя 06.12.2026).
## Все расстояния ниже — для модели 1:1, в коде умножаются на SIZE; шаг у большого реже (× √SIZE).
const SIZE := 1.88
const SPEED := 0.9             # шаг, м/с (при SIZE 1)
const T := 1.4                 # полный цикл шагов (левой + правой), с (при SIZE 1)
const SWING := 0.42            # доля цикла, когда нога в воздухе
const LIFT := 0.17             # как высоко поднимает ступню, м
const ANKLE := 0.14            # высота лодыжки над подошвой, м
const HIP_STAND := 0.84        # таз над лодыжками, когда стоит (ноги чуть согнуты)
const HOME_R := 45.0           # бродит в этом радиусе от места появления
const TURN := 1.6              # поворот, рад/с
const LOOK_R := 20.0           # на героя ближе — оборачивается
const ACTIVE_R := 160.0        # дальше от всех героев — замирает (не считаем)
const SEE_R := 130.0           # дальше — не рисуем
const NEAR_SHELLS := 10        # слоёв ворса вблизи (всего их в модели 16; все 16 — минус ~30 кадров/с вблизи)
## Проверка: YETILOG=1 — раз в секунду печатает, насколько ноги ушли в землю / висят над ней.
static var log_on := OS.get_environment("YETILOG") == "1"

var terrain: Node3D
var heroes: Array = []
var home := Vector3.ZERO
var rng := RandomNumberGenerator.new()
var skel := Skeleton3D.new()
var body := MeshInstance3D.new()
var solid := AnimatableBody3D.new()
var B := {}
var rest := {}                 # имя кости → положение в исходной позе (в осях модели)
var shells: Array[ShaderMaterial] = []

var yaw := 0.0
var target := Vector3.INF
var speed := 0.0
var idle_t := 2.0
var check_t := 0.0
var ph := 0.0
var feet := []                 # [сторона, где стоит, откуда шагнула, в воздухе?, земля-нормаль]
var hip_y := 0.0
var look := 0.0                # поворот головы
var watch: Node3D = null
var cp0 := Vector3.ZERO
var cp1 := Vector3.ZERO
var off := Vector3.ZERO
var offv := Vector3.ZERO
var t := 0.0
var _log_t := 0.0
var _pen := 0.0                # самое глубокое проникновение подошвы в землю за секунду
var _gap := 0.0                # самый большой зазор под стоящей ногой
var _excl: Array[RID] = []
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
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.48 * S
	cap.height = 2.3 * S
	cs.shape = cap
	cs.position = Vector3(0, 1.15 * S, 0)
	solid.add_child(cs)
	solid.sync_to_physics = false
	add_child(solid)
	_excl = [solid.get_rid()]
	for h in heroes:
		if is_instance_valid(h) and h is CollisionObject3D:
			_excl.append(h.get_rid())

# ---------------- земля ----------------

## Земля под точкой: [точка, нормаль]. Луч ловит и лёд, и мосты; не нашёл — карта высот.
func _ground(x: float, z: float, near_y: float) -> Array:
	if is_inside_tree():
		var q := PhysicsRayQueryParameters3D.create(Vector3(x, near_y + 1.6 * S, z), Vector3(x, near_y - 4.0 * S, z))
		q.exclude = _excl
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			return [hit.position, hit.normal]
	return [Vector3(x, terrain.height_at(x, z), z), terrain.normal_at(x, z)]

## Можно ли тут стоять: ровно, не озеро, не провал, не внутри волны/шпиля.
func _ok(x: float, z: float) -> bool:
	if not terrain.in_kingdom(x, z, 15.0) or terrain.in_lake(x, z, 4.0 * S) or terrain.near_crevasse(x, z, 6.0 * S):
		return false
	if terrain.in_wall(x, z, 12.0) or terrain.normal_at(x, z).y < 0.88:
		return false
	if is_inside_tree():
		var h: float = terrain.height_at(x, z)
		var q := PhysicsRayQueryParameters3D.create(Vector3(x, h + 6.0, z), Vector3(x, h - 1.0, z))
		q.exclude = _excl
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty() and hit.position.y > h + 0.45:
			return false
	return true

## Прямая дорога свободна (без ям, волн и крутых ступенек)?
func _path_ok(a: Vector3, b: Vector3) -> bool:
	var n := int(ceil(a.distance_to(b) / 1.5))
	var prev: float = terrain.height_at(a.x, a.z)
	for i in range(1, n + 1):
		var p := a.lerp(b, float(i) / n)
		if not _ok(p.x, p.z):
			return false
		var h: float = terrain.height_at(p.x, p.z)
		if absf(h - prev) > 0.55 * S:
			return false
		prev = h
	if is_inside_tree():
		# три луча по ширине плеч на высоте колен и груди — большой, не должен задевать волны и шпили
		var side := Vector3(b.z - a.z, 0, a.x - b.x).normalized() * 0.55 * S
		for y in [0.6 * S, 1.6 * S]:
			for o in [Vector3.ZERO, side, -side]:
				var q := PhysicsRayQueryParameters3D.create(a + o + Vector3(0, y, 0), b + o + Vector3(0, y, 0))
				q.exclude = _excl
				if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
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

# ---------------- поведение ----------------

func _near_hero() -> Node3D:
	var best: Node3D = null
	var bd := INF
	for h in heroes:
		if not is_instance_valid(h) or h.get("dead"):
			continue
		var d: float = Vector2(skel.global_position.x - h.global_position.x, skel.global_position.z - h.global_position.z).length()
		if d < bd:
			bd = d
			best = h
	return best

func _process(dt: float) -> void:
	if terrain == null or dt <= 0.0:
		return
	_lod()
	var nh := _near_hero()
	var hd := INF if nh == null else Vector2(skel.global_position.x - nh.global_position.x, skel.global_position.z - nh.global_position.z).length()
	if hd > ACTIVE_R:
		return
	t += dt
	_think(dt, nh, hd)
	_move(dt)
	_legs(dt)
	_upper(dt)
	_fur(dt)
	solid.global_transform = Transform3D(Basis(Vector3.UP, yaw), skel.global_position)
	if log_on:
		_log(dt)

func _think(dt: float, nh: Node3D, hd: float) -> void:
	watch = nh if hd < LOOK_R else null
	if watch:
		# герой рядом — останавливается и смотрит на него
		target = Vector3.INF
		idle_t = maxf(idle_t, 2.0)
		return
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
	if target != Vector3.INF and Vector2(target.x - skel.global_position.x, target.z - skel.global_position.z).length() < 0.8 * S:
		target = Vector3.INF
		idle_t = rng.randf_range(4.0, 9.0)

func _move(dt: float) -> void:
	var want := 0.0
	var c := skel.global_position
	var face := yaw
	if target != Vector3.INF:
		face = atan2(target.x - c.x, target.z - c.z)
		var da := angle_difference(yaw, face)
		want = vmax * clampf(1.0 - absf(da) / 1.2, 0.15, 1.0)
	elif watch:
		var w := watch.global_position
		face = atan2(w.x - c.x, w.z - c.z)
	var da2 := angle_difference(yaw, face)
	# голова поворачивается первой, тело догоняет
	if absf(da2) > 0.6 or target != Vector3.INF:
		yaw += clampf(da2, -TURN * dt, TURN * dt)
	speed = move_toward(speed, want, dt * 1.2 * S)
	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	c += fwd * speed * dt
	_place_root(c)

func _place_root(c: Vector3) -> void:
	# точка скелета — на уровне подошв в исходной позе; по высоте ставим так, чтобы бедро было на hip_y
	skel.global_transform = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * S), Vector3(c.x, hip_y - rest["Thigh.L"].y * S, c.z))

## Где стоит нога, если стоять ровно: под бедром.
func _foot_home(c: Vector3, k: float) -> Vector3:
	var b := Basis(Vector3.UP, yaw)
	return c + b * Vector3(rest["Foot.L"].x * k, 0, rest["Foot.L"].z + 0.02) * S

# ---------------- ноги ----------------

func _legs(dt: float) -> void:
	var c := skel.global_position
	var vel := Vector3(sin(yaw), 0, cos(yaw)) * speed
	var swinging := false
	var far := false
	for f in feet:
		var h := _foot_home(Vector3(c.x, 0, c.z), f[0])
		if Vector2(f[1].x - h.x, f[1].z - h.z).length() > 0.12 * S:
			far = true
		if f[3]:
			swinging = true
	if speed > 0.05 or far or swinging:
		ph += dt / cyc
	for i in 2:
		var f: Array = feet[i]
		var u := fposmod(ph + 0.5 * i, 1.0)
		if u < SWING:
			if not f[3]:
				f[3] = true
				f[2] = f[1]
			var s := u / SWING
			# куда встанет: под бедро + сколько тело пройдёт до конца шага и полстойки
			var lead := vel * (cyc * SWING * (1.0 - s) + cyc * (1.0 - SWING) * 0.5)
			var land := _foot_home(Vector3(c.x, 0, c.z), f[0]) + lead
			var g := _ground(land.x, land.z, f[2].y)
			var e := s * s * (3.0 - 2.0 * s)
			var p: Vector3 = f[2].lerp(g[0], e)
			# дуга над землёй: и над самой высокой точкой между началом и концом
			var mid: float = maxf(_ground(p.x, p.z, p.y)[0].y, p.y)
			p.y = mid + LIFT * S * sin(PI * s) * clampf(f[2].distance_to(g[0]) / (0.3 * S), 0.2, 1.0)
			f[1] = p
			f[4] = (f[4] as Vector3).slerp(g[1], e)
		elif f[3]:
			# приземлилась — прижать точно к земле
			f[3] = false
			var g := _ground(f[1].x, f[1].z, f[1].y)
			f[1] = g[0]
			f[4] = g[1]
	# таз: над ногами, но так, чтобы обе доставали
	var want: float = (feet[0][1].y + feet[1][1].y) * 0.5 + (ANKLE + HIP_STAND) * S
	var bob := 0.025 * S * cos(ph * TAU * 2.0) * clampf(speed / vmax, 0.0, 1.0)
	want += bob - 0.04 * S * clampf(speed / vmax, 0.0, 1.0)
	hip_y = lerpf(hip_y, want, minf(1.0, dt * 10.0))
	var lmax := (_len("Thigh.L", "Shin.L") + _len("Shin.L", "Foot.L") - 0.015) * S
	var b := Basis(Vector3.UP, yaw)
	for f in feet:
		var hp: Vector3 = Vector3(c.x, 0, c.z) + b * Vector3(rest["Thigh.L"].x * f[0], 0, rest["Thigh.L"].z) * S
		var ank: Vector3 = f[1] + (f[4] as Vector3) * ANKLE * S
		var dh := Vector2(ank.x - hp.x, ank.z - hp.z).length()
		if dh < lmax:
			hip_y = minf(hip_y, ank.y + sqrt(lmax * lmax - dh * dh))
	skel.global_position.y = hip_y - rest["Thigh.L"].y * S
	# корпус
	var a := clampf(speed / vmax, 0.0, 1.0)
	var sw := sin(ph * TAU)
	skel.set_bone_pose_rotation(B["Hips"], Quaternion(Basis(Vector3.UP, -0.09 * sw * a) * Basis(Vector3.BACK, 0.04 * sw * a)))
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
	var l1 := r1.length()
	var l2 := r2.length()
	var d := a - hip
	var dist := clampf(d.length(), absf(l1 - l2) + 0.02, l1 + l2 - 0.001)
	var dir := d.normalized()
	var pole := Vector3(0.12 * (1.0 if n == "L" else -1.0), 0, 1).normalized()
	var pd := (pole - dir * pole.dot(dir)).normalized()
	var ca := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var knee := hip + dir * ca * l1 + pd * sqrt(1.0 - ca * ca) * l1
	var qt := Quaternion(r1.normalized(), (knee - hip).normalized())
	var qs := Quaternion((qt * r2).normalized(), (hip + dir * dist - knee).normalized()) * qt
	var qf := Quaternion(Vector3.UP, nrm)
	skel.set_bone_pose_rotation(B["Thigh." + n], hips.basis.get_rotation_quaternion().inverse() * qt)
	skel.set_bone_pose_rotation(B["Shin." + n], qt.inverse() * qs)
	skel.set_bone_pose_rotation(B["Foot." + n], qs.inverse() * qf)

# ---------------- корпус, руки, голова ----------------

func _bone(nm: String, rx: float, ry := 0.0, rz := 0.0) -> void:
	skel.set_bone_pose_rotation(B[nm], Quaternion(Basis(Vector3.UP, ry) * Basis(Vector3.RIGHT, rx) * Basis(Vector3.BACK, rz)))

func _upper(dt: float) -> void:
	var a := clampf(speed / vmax, 0.0, 1.0)
	var sw := sin(ph * TAU)
	var breath := sin(t * 1.7) * 0.025
	# голова: на героя или озирается
	var want := sin(t * 0.37 + rng.seed % 7) * 0.5 * (1.0 - a)
	if watch:
		var lp := skel.global_transform.affine_inverse() * watch.global_position
		want = clampf(atan2(lp.x, lp.z), -1.0, 1.0)
	look = lerpf(look, want, minf(1.0, dt * 3.0))
	var growl := 0.0
	if watch:
		growl = clampf(1.0 - skel.global_position.distance_to(watch.global_position) / LOOK_R, 0.0, 1.0)
	_bone("Spine", 0.05 * a + breath * 0.5, 0.06 * sw * a + look * 0.15)
	_bone("Chest", 0.13 * a + 0.06 + breath, 0.08 * sw * a + look * 0.2, -0.03 * sw * a)
	_bone("Neck", 0.0, look * 0.3)
	_bone("Head", 0.06 - 0.08 * growl, look * 0.35)
	_bone("Jaw", 0.04 + 0.22 * growl + absf(breath) * 0.5)
	for k in [1.0, -1.0]:
		var n: String = "L" if k > 0 else "R"
		_bone("UpperArm." + n, 0.3 * sw * k * a - 0.08 - 0.25 * growl, 0, (0.1 + 0.12 * growl) * k)
		_bone("ForeArm." + n, -0.28 - 0.16 * sw * k * a - 0.25 * growl)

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
		print("yeti %s скорость %.2f  подошва в земле до %.3f м, зазор до %.3f м  %s" % [name, speed, _pen, _gap, "смотрит" if watch else ("идёт" if target != Vector3.INF else "стоит")])
		_pen = 0.0
		_gap = 0.0
