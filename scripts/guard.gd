extends "res://scripts/yeti.gd"
## Каменный страж — «Крутые скалы» (решение пользователя 20.12.2026, «ИГРА — всё по проекту.md»).
## От йети (scripts/yeti.gd) — только скелет-пропорции (рост ~3,7 м, руки, ноги), походка и поиск пути.
## Тело — свои глыбы: каждый кусок камня висит на своей кости, между кусками зазоры (меш йети спрятан).
## Камень — тот же toon_nature.gdshader, что у скал «Крутых скал» (trees.gd «Rock Crag»), узор и снег приклеены к куску.
## Пока НИ ОДИН игрок на него не смотрит (в кадре его камеры и не загорожен скалой) — идёт к ближайшему.
## Смотрят — замирает статуей в той позе, где остановился (поза и шаг не обновляются).
## Дошёл — хватает кулаком за грудь (только если ладонь дотянулась), поднимает перед собой, заводит руку назад-вверх
## и бросает со скалы (~20 м по горизонтали, к обрыву); дальше обычные падение и урон.
## После броска уходит на место и остывает 20–30 с.
## Сеть: решает хост (chunks.heroes — все игроки), гостям — кукла (net_mobs.gd «mob_guard»).
## Кукла у гостя замирает и сама, как только на неё смотрит свой герой, — без задержки сети.

signal threw(hero: Node3D)

const TOON := preload("res://scripts/toon_nature.gdshader")
const Trees := preload("res://scripts/trees.gd")
const G_SIZE := 1.6             # йети 1.88 (4,4 м) — страж на голову ниже (~3,7 м)
const AGGRO_R := 60.0           # замечает игрока на своей локации ближе этого (по горизонтали)
const AGGRO_DY := 25.0
const GRAB_R := 1.35            # (× S) с какого расстояния хватает
const GRAB_DY := 2.2            # герой выше/ниже на столько — не достать
const THROW_H := 15.0           # бросок: по горизонтали ~20 м (tools/guardtest.gd меряет)
const THROW_V := 10.0
const THROW_STUN := 3.5
const COOL := Vector2(20.0, 30.0)
const LOOK_MAX := 125.0         # дальше тело не рисуется (yeti SEE_R 130) — значит, и не «видно»
const LOOK_POINTS := ["Head", "Chest", "Hips", "Shin.L", "Shin.R"]

enum { G_IDLE, G_STALK, G_GRAB, G_COOL }
const G_NAMES := ["стоит", "идёт к игроку", "хватает", "остывает"]

var g_state := G_IDLE
var home_loc := 3
var frozen := false             # на него смотрят — стоит статуей
var cool_t := 0.0
var victim: Node3D = null
var net_frozen := false
var _thrown := false
var _tdir := Vector3.ZERO       # куда бросит (выбрано, когда схватил)
var _glow := 1.0
var _repick := 0.0
var _pull_t0 := -1.0            # когда схватил: 0,1 с подтягивает героя к ладони
var _pull_from := Vector3.ZERO
var pieces := []                # [MeshInstance3D, кость]
var _eye_mat: StandardMaterial3D
const THROW_AT := 2.0           # в этот миг рука летит вперёд — отпускает

## Поза хвата: [время, таз, поясница, грудь, поворот груди, голова, челюсть, кисть L, кисть R, вес рук] (как KEYS у йети).
## Выпад → держит перед грудью → замах назад-вверх (плечо назад, корпус откинут) → резкий выброс вперёд → проводка.
const G_KEYS := {
	"grab": [[0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, L0, R0, 0.0],
		[0.4, 0.3, 0.15, 0.3, 0.2, -0.15, 0.5, Vector3(0.75, 1.1, 0.5), Vector3(-0.25, 1.0, 1.5), 1.0],
		[0.9, 0.0, 0.0, 0.05, 0.1, -0.15, 0.3, Vector3(0.75, 1.05, 0.4), Vector3(-0.3, 1.55, 1.05), 1.0],
		[1.5, 0.0, 0.0, 0.0, 0.05, -0.15, 0.25, Vector3(0.75, 1.05, 0.4), Vector3(-0.32, 1.6, 1.0), 1.0],
		[1.95, -0.08, -0.1, -0.2, -0.6, -0.1, 0.3, Vector3(0.8, 1.25, 0.6), Vector3(-1.0, 2.5, -0.45), 1.0],
		[2.08, 0.15, 0.1, 0.3, 0.45, 0.05, 0.45, Vector3(0.75, 1.0, 0.4), Vector3(-0.1, 1.85, 1.5), 1.0],
		[2.38, 0.22, 0.12, 0.35, 0.5, 0.1, 0.3, Vector3(0.75, 0.95, 0.4), Vector3(0.15, 1.15, 1.3), 1.0],
		[2.9, 0.0, 0.0, 0.0, 0.0, 0.0, 0.05, L0, R0, 0.0]],
	"grab_miss": [[0.0, 0.3, 0.15, 0.3, 0.2, -0.15, 0.5, Vector3(0.75, 1.1, 0.5), Vector3(-0.25, 1.0, 1.5), 1.0],
		[0.7, 0.0, 0.0, 0.0, 0.0, 0.0, 0.05, L0, R0, 0.0]],
}

func _init() -> void:
	S = G_SIZE
	vmax = SPEED * sqrt(S)
	cyc = T * sqrt(S)

func setup(tr: Node3D, hs: Array, pos: Vector3, seed_v: int) -> void:
	terrain = tr
	heroes = hs
	home_loc = tr.location_at(pos.x, pos.z)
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
	_sync_pieces()
	print("каменный страж в ", p.round())

func _build() -> void:
	super._build()
	shells.clear()
	# меш йети не рисуем — только его скелет (пропорции и движения)
	body.visible = false
	for c in skel.get_children():
		if c is MeshInstance3D:
			(c as MeshInstance3D).visible = false
	_build_stones()

# ---------------- тело из глыб ----------------

static var _shader: Shader
static var _mats := {}
static var _meshes := {}         # общий набор кусков на всех стражей (разный только оттенок)

## Тот же шейдер, что у скал, но узор, оттенок и снег считаются от самого куска, а не от мира:
## иначе на идущем страже текстура «плывёт» по камню.
static func _stone_shader() -> Shader:
	if _shader:
		return _shader
	var code: String = TOON.code
	var rep := [["render_mode cull_back;", "render_mode cull_back;\ninstance uniform vec3 org_fix;"],
		["vec3 org = MODEL_MATRIX[3].xyz;", "vec3 org = org_fix;"],
		["wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);", "wn = normalize(NORMAL);"],
		["wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;", "wp = VERTEX + org_fix;"]]
	for r: Array in rep:
		if code.find(r[0]) < 0:
			push_warning("страж: toon_nature.gdshader изменился, камень без привязки узора")
			_shader = TOON
			return _shader
		code = code.replace(r[0], r[1])
	_shader = Shader.new()
	_shader.code = code
	return _shader

static func _stone_mat() -> ShaderMaterial:
	if _mats.has("rock"):
		return _mats.rock
	var m := ShaderMaterial.new()
	m.shader = _stone_shader()
	# как у скал Вершины/Крутых скал (trees.gd make: «Rock Crag» под снегом)
	m.set_shader_parameter("snow", 1.0)
	m.set_shader_parameter("snow_cut", 0.3)
	m.set_shader_parameter("lichen", 1.0)
	m.set_shader_parameter("moss", 0.0)
	m.set_shader_parameter("sway", 0.0)
	_mats.rock = m
	return m

## Кусок между точками a и b скелета (в покое), толщина r — на кости bone.
func _seg(bone: String, a: Vector3, b: Vector3, r: Vector2, sd: int, gap := 0.06) -> void:
	var d := b - a
	var hy := maxf(0.03, d.length() * 0.5 - gap)
	_blk(bone, (a + b) * 0.5, Vector3(r.x, hy, r.y), sd, Basis(Quaternion(Vector3.UP, d.normalized())))

## Глыба с серединой c (оси скелета в покое) и полуразмерами hs, повёрнутая rot.
func _blk(bone: String, c: Vector3, hs: Vector3, sd: int, rot := Basis(), n := 2) -> void:
	var key := "%s|%d" % [bone, sd]
	var m: ArrayMesh = _meshes.get(key)
	if m == null:
		var b := Trees.Builder.new()
		var tone := 0.88 + 0.16 * fposmod(sd * 0.618, 1.0)
		var dark := Color("55505A") * tone * 1.1
		var light := Color("6B6670") * tone * 1.15
		dark.a = 1.0
		light.a = 1.0
		b.stone(Vector3(0, hs.y, 0) * S, hs * S, sd, n, dark, light, hs.y * 2.0 * S)
		var off: Vector3 = (c - (rest[bone] as Vector3)) * S
		for i in b.v.size():
			b.v[i] = rot * (b.v[i] - Vector3(0, hs.y * S, 0)) + off
			b.nr[i] = rot * b.nr[i]
		m = b.commit(_stone_mat())
		_meshes[key] = m
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.top_level = true
	mi.visibility_range_end = SEE_R
	add_child(mi)
	mi.set_instance_shader_parameter("org_fix", Vector3(rng.randf() * 500.0, 0.0, rng.randf() * 500.0))
	pieces.append([mi, B[bone]])

func _build_stones() -> void:
	var R: Dictionary = rest
	# туловище: таз, живот, грудь-глыба с горбом, голова с надбровьем, челюсть
	_blk("Hips", Vector3(0, 1.0, -0.06), Vector3(0.3, 0.14, 0.22), 3)
	_blk("Spine", Vector3(0, 1.33, 0.0), Vector3(0.32, 0.16, 0.25), 5)
	_blk("Chest", Vector3(0, 1.7, 0.05), Vector3(0.5, 0.23, 0.34), 7, Basis(Vector3.RIGHT, 0.08))
	_blk("Chest", Vector3(0, 1.87, -0.15), Vector3(0.34, 0.16, 0.2), 9, Basis(Vector3.RIGHT, -0.25))
	_blk("Head", Vector3(0, 2.08, 0.38), Vector3(0.19, 0.16, 0.2), 11)
	_blk("Head", Vector3(0, 2.17, 0.5), Vector3(0.2, 0.05, 0.08), 13, Basis(Vector3.RIGHT, 0.2), 1)
	_blk("Jaw", Vector3(0, 1.95, 0.47), Vector3(0.15, 0.06, 0.13), 15)
	for k in [1.0, -1.0]:
		var n: String = "L" if k > 0 else "R"
		var sd := 20 if k > 0 else 60
		# рука: плечо-валун, плечевой камень, толстое предплечье, кулак-глыба, пальцы
		_blk("UpperArm." + n, R["UpperArm." + n] + Vector3(0.04 * k, 0.02, 0), Vector3(0.22, 0.19, 0.22), sd + 1)
		_seg("UpperArm." + n, R["UpperArm." + n], R["ForeArm." + n], Vector2(0.15, 0.15), sd + 2, 0.1)
		_seg("ForeArm." + n, R["ForeArm." + n], R["Hand." + n], Vector2(0.18, 0.17), sd + 3, 0.05)
		_blk("Hand." + n, R["Hand." + n] + Vector3(0, -0.08, 0.01), Vector3(0.12, 0.12, 0.14), sd + 4)
		var i := 5
		for fg in ["Index", "Middle", "Ring", "Thumb"]:
			var f1: Vector3 = R[fg + "1." + n]
			var f2: Vector3 = R[fg + "2." + n]
			var tip := f2 + (f2 - f1).normalized() * 0.08
			_seg(fg + "1." + n, f1, f2, Vector2(0.056, 0.05), sd + i, -0.01)
			_seg(fg + "2." + n, f2, tip, Vector2(0.05, 0.046), sd + i + 1, 0.0)
			i += 2
		# нога: бедро, голень, ступня-плита (низ ровно по подошве)
		_seg("Thigh." + n, R["Thigh." + n], R["Shin." + n], Vector2(0.2, 0.2), sd + 20, 0.05)
		_seg("Shin." + n, R["Shin." + n], R["Foot." + n], Vector2(0.16, 0.17), sd + 21, 0.05)
		_blk("Foot." + n, R["Foot." + n] + Vector3(0, -0.062, 0.1), Vector3(0.15, 0.07, 0.25), sd + 22)
	# глаза-угольки во впадинах под надбровьем
	_eye_mat = StandardMaterial3D.new()
	_eye_mat.albedo_color = Color(0.95, 0.55, 0.15)
	_eye_mat.emission_enabled = true
	_eye_mat.emission = Color(1.0, 0.5, 0.12)
	_eye_mat.emission_energy_multiplier = 2.5 * _glow
	for k in [1.0, -1.0]:
		var e := SphereMesh.new()
		e.radius = 0.04 * S
		e.height = 0.06 * S
		e.radial_segments = 10
		e.rings = 6
		e.material = _eye_mat
		var mi := MeshInstance3D.new()
		mi.mesh = e
		mi.top_level = true
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = SEE_R
		add_child(mi)
		pieces.append([mi, B["Head"], (Vector3(0.075 * k, 2.1, 0.565) - rest["Head"]) * S])

## Куски — за своими костями.
func _sync_pieces() -> void:
	if not is_inside_tree():
		return
	var gx := skel.global_transform
	for p in pieces:
		var x: Transform3D = gx * skel.get_bone_global_pose(p[1])
		var bs := x.basis.orthonormalized()
		var o: Vector3 = x.origin + (bs * (p[2] as Vector3) if p.size() > 2 else Vector3.ZERO)
		(p[0] as MeshInstance3D).global_transform = Transform3D(bs, o)

## Поза из своих ключей (хват с замахом), остальное — как у йети.
func _act_now() -> Array:
	if state == ATTACK and G_KEYS.has(atk):
		return _eval(G_KEYS[atk], atk_t)
	return super._act_now()

# ---------------- где можно ходить ----------------

## Можно стоять: своя локация, не круто (полка), не у трещины/озера, не внутри скалы или камня.
func _ok(x: float, z: float, lake_ok := false) -> bool:
	if terrain.location_at(x, z) != home_loc:
		return false
	if terrain.in_wall(x, z, 6.0) or terrain.near_crevasse(x, z, 1.5 * S) or terrain.in_lake(x, z, 2.0):
		return false
	if terrain.normal_at(x, z).y < (0.74 if lake_ok else 0.8):
		return false
	if is_inside_tree():
		var h: float = terrain.height_at(x, z)
		var q := PhysicsRayQueryParameters3D.create(Vector3(x, h + 6.0, z), Vector3(x, h - 1.0, z), NO_FRIENDS)
		q.exclude = _excl
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty() and hit.position.y > h + 0.35 * S:
			return false
	return true

# ---------------- смотрят ли на него ----------------

## Хоть один живой игрок видит стража: точка тела в кадре его камеры и луч до неё не упирается в скалу.
func _watched() -> bool:
	for h in heroes:
		if is_instance_valid(h) and not h.get("dead") and not h.get("in_scene") and _seen_by(h):
			return true
	return false

func _seen_by(h: Node3D) -> bool:
	var c := skel.global_position
	if Vector2(c.x - h.global_position.x, c.z - h.global_position.z).length() > LOOK_MAX:
		return false
	var cam: Camera3D = null
	if h.get("puppet") != true:
		var hc: Variant = h.get("camera")
		if hc is Camera3D and is_instance_valid(hc) and (hc as Camera3D).is_inside_tree():
			cam = hc
	var eye: Vector3
	var inv := Basis()
	var tx := tan(deg_to_rad(37.5)) * 16.0 / 9.0
	var ty := tan(deg_to_rad(37.5))
	if cam:
		eye = cam.global_position
	else:
		# друг по сети: камера — по его наклону и повороту (приходят с позой), глаза над головой
		eye = h.global_position + Vector3(0, 1.5, 0)
		inv = Basis.from_euler(Vector3(float(h.get("cam_pitch")), float(h.get("cam_yaw")), 0)).inverse()
	var space := get_world_3d().direct_space_state
	var ex: Array[RID] = [solid.get_rid()]
	for o in heroes:
		if is_instance_valid(o) and o is CollisionObject3D:
			ex.append((o as CollisionObject3D).get_rid())
	for nm: String in LOOK_POINTS:
		var p: Vector3 = skel.global_transform * skel.get_bone_global_pose(B[nm]).origin
		if cam:
			if not cam.is_position_in_frustum(p):
				continue
		else:
			var l := inv * (p - eye)
			if l.z > -0.2 or absf(l.x) > -l.z * tx or absf(l.y) > -l.z * ty:
				continue
		var q := PhysicsRayQueryParameters3D.create(eye, p, NO_FRIENDS)
		q.exclude = ex
		if space.intersect_ray(q).is_empty():
			return true
	return false

# ---------------- поведение (хост и одиночная игра) ----------------

func _process(dt: float) -> void:
	if terrain == null or dt <= 0.0:
		return
	if puppet:
		_puppet_process(dt)
		return
	var nh := _near_hero()
	var hd := INF if nh == null else _d2(nh.global_position)
	if hd > ACTIVE_R and held == null:
		return
	cool_t -= dt
	free_t -= dt
	atk_cd -= dt
	frozen = g_state != G_GRAB and _watched()
	if frozen:
		# статуя: ни шага, ни вздоха — поза остаётся та, в которой застали
		vel = Vector3.ZERO
		_set_glow(0.55, dt)
		return
	_set_glow(1.0, dt)
	t += dt
	st_t += dt
	_g_think(dt)
	_move(dt)
	_pose_body(dt)
	_legs(dt)
	_arms(dt)
	_hold()
	solid.global_transform = Transform3D(Basis(Vector3.UP, yaw), skel.global_position)
	solid_cs.disabled = held != null or free_t > 0.0
	_follow_node()
	_sync_pieces()

func _g_go(s: int) -> void:
	g_state = s
	match s:
		G_IDLE:
			_go(WANDER)
			target = Vector3.INF
			watch = null
		G_STALK:
			_go(HUNT)
		G_COOL:
			_go(TRACK)
			noise_at = home
			hot = 0.0
			watch = null

func _can_target(h: Node3D) -> bool:
	if h == null or not is_instance_valid(h) or h.get("dead") or h.get("in_scene"):
		return false
	if h.has_method("limp") and h.limp():
		return false             # лежачего не трогает
	if int(h.get("carried_by") if h.get("carried_by") != null else 0) != 0:
		return false
	var p := h.global_position
	if terrain.location_at(p.x, p.z) != home_loc:
		return false
	return _d2(p) < AGGRO_R and absf(p.y - skel.global_position.y) < AGGRO_DY

func _pick() -> Node3D:
	var best: Node3D = null
	var bd := INF
	for h in heroes:
		if _can_target(h):
			var d := _d2(h.global_position)
			if d < bd:
				bd = d
				best = h
	return best

func _g_think(dt: float) -> void:
	match g_state:
		G_IDLE:
			if cool_t <= 0.0:
				var h := _pick()
				if h != null:
					victim = h
					_g_go(G_STALK)
					return
			if state == WANDER and _d2(home) > 2.0 * S:
				_go(TRACK)            # стоит не дома — идёт домой (cool_t не трогаем)
				noise_at = home
			if state == TRACK and _d2(home) < 1.0 * S:
				_go(WANDER)
				target = Vector3.INF
		G_STALK:
			_repick -= dt
			if _repick <= 0.0:
				_repick = 1.0
				var h := _pick()       # к ближайшему: кто ближе, к тому и идёт
				if h != null:
					victim = h
			var keep: bool = victim != null and is_instance_valid(victim) and not victim.get("dead") and not victim.get("in_scene") \
				and not (victim.has_method("limp") and victim.limp()) \
				and terrain.location_at(victim.global_position.x, victim.global_position.z) == home_loc \
				and _d2(victim.global_position) < AGGRO_R * 1.3
			if not keep:
				victim = null
				cool_t = 0.0
				_g_go(G_COOL)
				return
			prey = victim
			watch = victim
			var vp := victim.global_position
			hunt_goal = Vector3(vp.x, terrain.height_at(vp.x, vp.z), vp.z)
			hunt_t = 1.0
			var lp := skel.global_transform.affine_inverse() * vp
			if atk_cd <= 0.0 and _can_target(victim) and _d2(vp) < GRAB_R * S + vel.length() * 0.3 \
					and absf(vp.y - _h(skel.global_position.x, skel.global_position.z)) < GRAB_DY \
					and lp.z > 0.0 and absf(atan2(lp.x, lp.z)) < 0.9:
				_start_grab()
		G_GRAB:
			_grab(dt)
		G_COOL:
			if state == TRACK and _d2(home) < 1.0 * S:
				_go(WANDER)
				target = Vector3.INF
			if state == TRACK and stuck_t > 6.0:
				_go(WANDER)               # домой не пройти — стоит, где стоит
				target = Vector3.INF
				home = skel.global_position
			if cool_t <= 0.0:
				_g_go(G_IDLE)

func _start_grab() -> void:
	g_state = G_GRAB
	_go(ATTACK)
	_aim_at = Vector3.INF
	atk = "grab"
	atk_t = 0.0
	atk_done = false
	_thrown = false
	prey = victim
	_say("huff", 0.55)

func _grab(dt: float) -> void:
	atk_t += dt
	var h := victim
	var alive: bool = h != null and is_instance_valid(h) and not h.get("dead")
	if atk == "grab":
		if held == null and not atk_done and atk_t > 0.25 and atk_t < 0.55 and alive and _can_target(h):
			# только если ладонь/рука правда дотянулась до героя (не «прилипает» издалека)
			var hc := h.global_position + Vector3(0, 0.55, 0)
			if _hand_w("R").distance_to(hc) < 0.6 * S or _arm_d("R", hc) < 0.4 * S:
				held = h
				_pull_t0 = t
				_pull_from = h.global_position
				atk_done = true
				_tdir = _throw_dir(h.global_position)
				_say("hit", 0.6)
				print("страж: схватил ", h.get("nick"))
		if not atk_done and atk_t >= 0.55:
			atk = "grab_miss"
			atk_t = 0.0
			atk_done = true
		if held != null:
			# держит и разворачивается к обрыву, чтобы бросить вперёд
			yaw = rotate_toward(yaw, atan2(_tdir.x, _tdir.z), 2.2 * dt)
			if atk_t >= THROW_AT and not _thrown:
				_throw_off()
	var keys: Array = G_KEYS[atk]
	if atk_t >= keys[-1][0]:
		_drop()
		if _thrown:
			cool_t = rng.randf_range(COOL.x, COOL.y)
			_g_go(G_COOL)
		else:
			atk_cd = 1.2
			_g_go(G_STALK)
		_thrown = false

## Держит героя в правом кулаке за грудь: герой висит вертикально, ногами вниз, лицом к стражу.
## В миг хвата 0,1 с подтягивается к ладони (не телепорт).
const HOLD_CHEST := 0.9          # грудь героя над его стопами, м
func _hold() -> void:
	if held == null:
		return
	if not is_instance_valid(held) or held.get("dead"):
		held = null
		return
	var hand := skel.global_transform * skel.get_bone_global_pose(B["Hand.R"])
	var palm: Vector3 = hand * Vector3(0.0, -0.13, 0.02)
	# кулак обхватывает спереди: грудь героя чуть впереди ладони (от стража)
	var out := Vector3(palm.x - skel.global_position.x, 0, palm.z - skel.global_position.z)
	out = out.normalized() if out.length() > 0.1 else Vector3(sin(yaw), 0, cos(yaw))
	var want := palm + out * 0.12 * S - Vector3(0, HOLD_CHEST, 0)
	var k := clampf((t - _pull_t0) / 0.1, 0.0, 1.0) if _pull_t0 >= 0.0 else 1.0
	held.global_position = _pull_from.lerp(want, k * k * (3.0 - 2.0 * k))
	held.velocity = Vector3.ZERO
	held.knock_t = 0.3
	_face_held(held)
	if held.get("puppet") == true and t - _hold_sent > 0.04:
		_hold_sent = t
		Net.send_event("mob_hold", held.global_position, held.net_id)

## Герой в кулаке — стоймя и лицом к стражу (модель героя смотрит по −Z).
func _face_held(h: Node3D) -> void:
	var m: Variant = h.get("model")
	if not (m is Node3D):
		return
	var to := skel.global_position - h.global_position
	(m as Node3D).transform = Transform3D(Basis(Vector3.UP, atan2(-to.x, -to.z)), Vector3.ZERO)

## Куда бросать: туда, где земля уходит вниз сильнее всего (к обрыву), лучше — от самого стража.
func _throw_dir(from: Vector3) -> Vector3:
	var c := skel.global_position
	var away := Vector3(from.x - c.x, 0, from.z - c.z)
	away = away.normalized() if away.length() > 0.1 else Vector3(sin(yaw), 0, cos(yaw))
	var h0: float = terrain.height_at(from.x, from.z)
	var best := away
	var best_s := -INF
	for i in 24:
		var a := TAU * i / 24.0
		var d := Vector3(sin(a), 0, cos(a))
		var drop := 0.0
		for r: float in [6.0, 12.0, 20.0]:
			drop += h0 - terrain.height_at(from.x + d.x * r, from.z + d.z * r)
		var s := drop / 3.0 + d.dot(away) * 4.0
		if s > best_s:
			best_s = s
			best = d
	return best

func _throw_off() -> void:
	var h := held
	held = null
	free_t = 0.8
	_thrown = true
	if h == null or not is_instance_valid(h):
		return
	var dir := Vector3(sin(yaw), 0, cos(yaw)).lerp(_tdir, 0.5).normalized()
	var v := dir * THROW_H + Vector3.UP * THROW_V
	_say("whoosh", 0.7)
	if h.get("puppet") == true:
		Net.send_event("mob_free", null, h.net_id)
	h.knock(v, 0.8, THROW_STUN)      # у гостя применит его компьютер (net_game.gd «knock»)
	threw.emit(h)
	print("страж: бросил ", h.get("nick"), " скорость ", v.round(), " из ", h.global_position.round())

# ---------------- звуки: камень не дышит и не рычит ----------------

func _say(kind: String, pitch: float) -> void:
	voice.stream = sound(kind)
	voice.pitch_scale = pitch * rng.randf_range(0.95, 1.05)
	voice.volume_db = {"huff": -6.0, "hit": 0.0, "whoosh": -2.0}.get(kind, -4.0)
	voice.global_position = Vector3(skel.global_position.x, hip_y + 0.8 * S, skel.global_position.z)
	voice.play()

func _breath(_dt: float) -> void:
	pass

## Каменная ступня встала на землю — глухой стук.
func _landed(p: Vector3) -> void:
	breath.stream = sound("thump")
	breath.volume_db = -15.0
	breath.pitch_scale = rng.randf_range(0.5, 0.62)
	breath.global_position = p
	breath.play()

func _set_glow(want: float, dt: float) -> void:
	var g := move_toward(_glow, want, dt * 3.0)
	if g != _glow:
		_glow = g
		if _eye_mat:
			_eye_mat.emission_energy_multiplier = 2.5 * _glow

# ---------------- сеть ----------------

func net_pack() -> Array:
	var pid: int = id_of.call(victim) if victim != null and is_instance_valid(victim) and g_state in [G_STALK, G_GRAB] else 0
	var hid: int = id_of.call(held) if held != null and is_instance_valid(held) else 0
	return [skel.global_position, yaw, vel, state, atk, atk_t, st_t, pid, hid, skid, frozen, g_state]

func net_apply(a: Array) -> void:
	super.net_apply(a)
	net_frozen = bool(a[10])
	g_state = int(a[11])

## Кукла у гостя: идёт за хостом; замирает, если хост сказал или если смотрит свой герой.
func _puppet_process(dt: float) -> void:
	if not net_ok:
		return
	var mine: bool = me != null and is_instance_valid(me) and not me.get("dead") and _seen_by(me)
	frozen = state != ATTACK and (net_frozen or mine)
	if frozen:
		_set_glow(0.55, dt)
		return
	_set_glow(1.0, dt)
	t += dt
	st_t += dt
	if state == ATTACK:
		var was := atk_t
		atk_t += dt
		if atk == "grab" and was < THROW_AT and atk_t >= THROW_AT and net_held != 0:
			_say("whoosh", 0.7)
	if state == ATTACK and not G_KEYS.has(atk):
		atk = "grab"
	prey = hero_of.call(net_prey) if net_prey != 0 else null
	held = hero_of.call(net_held) if net_held != 0 else null
	watch = prey if state in [HUNT, ATTACK] else null
	atk_done = state == ATTACK and atk_t > 0.55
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
	solid.global_transform = Transform3D(Basis(Vector3.UP, yaw), skel.global_position)
	solid_cs.disabled = held != null
	_follow_node()
	_sync_pieces()
	if held != null and held == me:
		_face_held(held)
