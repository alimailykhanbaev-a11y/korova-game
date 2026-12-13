extends Node3D
## Лобби: выглядит как избушка изнутри, но это отдельное место — стоит в мире меню, в стороне от камеры,
## поэтому в окнах настоящая гора. Пока игрок тут, в фоне строится мир (world_prep.gd).
## Мультиплеер — позже: места для друзей — SPOTS, герои — players. У зеркала — смена внешности: игрок смотрит на своё отражение (dress_panel.gd, outfit.gd).

signal go                      # игрок открыл дверь — начинаем игру

const Cabin := preload("res://scripts/cabin.gd")
const Hero := preload("res://scripts/hero.gd")
const Look := preload("res://scripts/items_look.gd")
const HudPrompt := preload("res://scripts/hud_prompt.gd")
const DressPanel := preload("res://scripts/dress_panel.gd")
const Outfit := preload("res://scripts/outfit.gd")
const Cfg := preload("res://scripts/settings.gd")
const STONE := Cabin.STONE
const F := Cabin.FLOOR
const W := Cabin.W
const D := Cabin.D
## Где появляются игроки (первый — мы).
const SPOTS := [Vector3(0, 0, 0.9), Vector3(1.3, 0, 1.3), Vector3(-1.3, 0, 1.3), Vector3(2.4, 0, 0.4), Vector3(-2.2, 0, 0.2), Vector3(0.9, 0, -1.0), Vector3(-0.9, 0, -1.0), Vector3(3.2, 0, -1.2)]
const DOOR_NEAR := 1.9

var cabin: Cabin
var hero: CharacterBody3D
var players := []
var prompt: HudPrompt
var body: StaticBody3D
var fire_light: OmniLight3D
var t := 0.0
var leaving := false
var paused := false
var mirror_cam: Camera3D
var mirror_vp: SubViewport
var mirror_quad: MeshInstance3D
var mirror_mat: ShaderMaterial
var mirror_env_t := 0.0
const MIRROR := Vector2(0.95, 1.85)
var w := SurfaceTool.new()     # дерево
var p := SurfaceTool.new()     # ткань, бумага, всякое

func setup() -> void:
	cabin = Cabin.new()
	add_child(cabin)
	cabin.setup(true)
	body = StaticBody3D.new()
	body.set_meta("wood", true)
	add_child(body)
	w.begin(Mesh.PRIMITIVE_TRIANGLES)
	p.begin(Mesh.PRIMITIVE_TRIANGLES)
	_shell()
	_fireplace()
	_hearth_seats()
	_table()
	_bunks()
	_wardrobe()
	_mirror()
	_by_door()
	_walls_decor()
	_lights()
	cabin.add_mesh(w, Cabin.wood_mat())
	cabin.add_mesh(p, Cabin.flat_mat())
	_probe()
	var layer := CanvasLayer.new()
	add_child(layer)
	prompt = HudPrompt.new()
	layer.add_child(prompt)
	_dot(layer)
	_dress_ui(layer)
	_hero()
	if Net.active:
		_net_setup(layer)

func _hero() -> void:
	hero = Hero.new()
	hero.no_axes = true
	hero.dev_tools = false
	add_child(hero)
	hero.position = SPOTS[_my_spot()] + Vector3(0, F + 0.05, 0)
	hero.cam_pitch = -0.06
	hero.cam_yaw = global_rotation.y      # лицом к двери и горе
	hero.model.rotation.y = hero.cam_yaw
	hero.camera.far = 3000.0
	players = [hero]
	if "--mpthird" in OS.get_cmdline_user_args():      # проверка: вид со стороны
		hero.set_first_person(false)
		hero.spring.spring_length = 3.2

# ---------- стены и пол ----------
func _shell() -> void:
	cabin.solid(body, Vector3(0, F - 0.5, 0), Vector3(W + 2, 1.0, D + 2))
	cabin.solid(body, Vector3(0, 5.0, 0), Vector3(W + 2, 0.5, D + 2))
	for s in [-1.0, 1.0]:
		cabin.solid(body, Vector3(s * (W * 0.5 + 0.3), 2.5, 0), Vector3(1.0, 6, D + 2))
		cabin.solid(body, Vector3(0, 2.5, s * (D * 0.5 + 0.3)), Vector3(W + 2, 6, 1.0))

func _cyl(st: SurfaceTool, a: Vector3, b: Vector3, r: float, col: Color, seg := 18) -> void:
	cabin.log_(st, a, b, r, col, seg)

func _to(root: Node3D, n: Node3D) -> Transform3D:
	var x := Transform3D.IDENTITY
	var q: Node = n
	while q != root:
		x = (q as Node3D).transform * x
		q = q.get_parent()
	return x

# ---------- камин ----------
func _fireplace() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z := D * 0.5 - 0.25       # стена
	for s in [-1.0, 1.0]:
		for k in 3:
			var wd: float = [1.05, 0.9, 1.0][k]
			cabin.rock(st, Vector3(s * 1.3, F + 0.28 + k * 0.5, z - 0.5), Vector3(wd, 0.6, 1.15), cabin.tint(STONE), Basis.IDENTITY, 0.45, 0.06)
	for k in 3:
		cabin.rock(st, Vector3((k - 1) * 1.15, F + 1.78, z - 0.5), Vector3(1.3, 0.62, 1.1), cabin.tint(STONE), Basis.IDENTITY, 0.45, 0.05)
	# труба: камни в два ряда вперевязку
	for k in 6:
		var wd := 2.2 - k * 0.16
		var cut := 0.12 if k % 2 == 0 else -0.14
		for s in [-1.0, 1.0]:
			var half: float = wd * 0.5 - s * cut
			cabin.rock(st, Vector3(s * half * 0.5 + cut, F + 2.4 + k * 0.5, z - 0.35), Vector3(half * 1.12, 0.62, 0.95), cabin.tint(STONE), Basis.IDENTITY, 0.45, 0.06)
	cabin.box(st, Vector3(0, F + 0.75, z - 0.1), Vector3(2.0, 1.6, 0.1), Color(0.20, 0.13, 0.11))
	cabin.box(st, Vector3(0, F + 0.03, z - 0.8), Vector3(3.9, 0.14, 1.8), STONE * 0.8)
	cabin.add_mesh(st, Cabin.flat_mat())
	cabin.box(w, Vector3(0, F + 2.1, z - 0.6), Vector3(4.0, 0.24, 1.25), Cabin.DARK)
	cabin.solid(body, Vector3(0, 1.6, z - 0.6), Vector3(3.6, 3.2, 1.3))
	var mid := Vector3(0, F + 0.12, z - 0.62)
	for s in [-1.0, 1.0]:
		_cyl(w, mid + Vector3(-0.5, 0.09, s * 0.16), mid + Vector3(0.5, 0.09, s * 0.16), 0.12, Cabin.DARK)
	for q in [[Vector3(0, 0.1, -0.02), 2.8], [Vector3(-0.3, 0.06, 0.05), 1.8], [Vector3(0.3, 0.06, 0.02), 1.9]]:
		var fl := Look.flame()
		(fl.mesh as QuadMesh).size *= q[1]
		(fl.mesh as QuadMesh).center_offset *= q[1]
		fl.position = mid + q[0]
		add_child(fl)
	fire_light = OmniLight3D.new()
	fire_light.light_color = Color(1.0, 0.66, 0.36)
	fire_light.omni_range = 7.5
	fire_light.omni_attenuation = 1.2
	fire_light.shadow_enabled = true
	fire_light.shadow_bias = 0.06
	fire_light.position = mid + Vector3(0, 0.55, -0.75)
	add_child(fire_light)
	var snd := AudioStreamPlayer3D.new()
	var os: AudioStreamOggVorbis = load("res://assets/sounds/fire_loop.ogg").duplicate()
	os.loop = true
	snd.stream = os
	snd.unit_size = 3.0
	snd.volume_db = -19.0
	snd.position = mid
	add_child(snd)
	snd.play.call_deferred()
	_bell(Vector3(0.9, F + 2.22, z - 0.75))

## Колокольчик коровы — она ушла без него.
func _bell(at: Vector3) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = Cabin.BRASS
	m.roughness = 0.6
	var c := CylinderMesh.new()
	c.top_radius = 0.09
	c.bottom_radius = 0.15
	c.height = 0.24
	_mi(c, m, at + Vector3(0, 0.12, 0))
	var s := SphereMesh.new()
	s.radius = 0.09
	s.height = 0.1
	_mi(s, m, at + Vector3(0, 0.24, 0))
	var tor := TorusMesh.new()
	tor.inner_radius = 0.04
	tor.outer_radius = 0.06
	_mi(tor, m, at + Vector3(0, 0.32, 0), Vector3(PI / 2, 0, 0))

func _mi(mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	add_child(mi)
	return mi

# ---------- у огня ----------
func _hearth_seats() -> void:
	# круглый половик
	var cols := [Cabin.CLOTH, Cabin.CREAM, Cabin.MOSS]
	for i in cols.size():
		var rr := 1.75 - i * 0.5
		var c := CylinderMesh.new()
		c.top_radius = rr
		c.bottom_radius = rr
		c.height = 0.02
		c.radial_segments = 56
		var m := StandardMaterial3D.new()
		m.albedo_color = cols[i]
		m.roughness = 1.0
		_mi(c, m, Vector3(0, F + 0.012 + i * 0.004, 1.15))
	# две лавки-бревна и пеньки
	for s in [-1.0, 1.0]:
		var a := Vector3(s * 2.35, F + 0.34, 0.5)
		var b := Vector3(s * 2.05, F + 0.34, 2.35)
		_cyl(w, a, b, 0.24, Cabin.LOG)
		for k in [0.18, 0.82]:
			var q := a.lerp(b, k)
			cabin.box(w, Vector3(q.x, F + 0.09, q.z), Vector3(0.62, 0.18, 0.2), Cabin.DARK, Basis(Vector3.UP, s * 0.16))
		cabin.solid(body, a.lerp(b, 0.5) + Vector3(0, -0.1, 0), Vector3(0.5, 0.55, 1.9), Basis(Vector3.UP, s * 0.16))

# ---------- стол с картой ----------
const TABLE := Vector3(-4.35, 0.0, -0.1)
func _table() -> void:
	var top := F + 0.8
	cabin.box(w, TABLE + Vector3(0, top - 0.02, 0), Vector3(1.5, 0.15, 2.5), Cabin.LOG)
	for sx in [-0.52, 0.52]:
		for sz in [-1.05, 1.05]:
			_cyl(w, TABLE + Vector3(sx, F, sz), TABLE + Vector3(sx, top, sz), 0.13, Cabin.DARK)
	cabin.solid(body, TABLE + Vector3(0, F + 0.42, 0), Vector3(1.5, 0.86, 2.5))
	# лавка у стены
	cabin.box(w, TABLE + Vector3(1.15, F + 0.42, 0), Vector3(0.46, 0.14, 2.1), Cabin.LOG)
	for sz in [-0.8, 0.8]:
		cabin.box(w, TABLE + Vector3(1.15, F + 0.2, sz), Vector3(0.36, 0.4, 0.2), Cabin.DARK)
	cabin.solid(body, TABLE + Vector3(1.15, F + 0.22, 0), Vector3(0.42, 0.46, 2.1))
	# карта
	var vp := SubViewport.new()
	vp.size = Vector2i(768, 544)
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var art := Control.new()
	art.size = Vector2(vp.size)
	art.draw.connect(_draw_map.bind(art))
	vp.add_child(art)
	add_child(vp)
	var q := PlaneMesh.new()
	q.size = Vector2(1.5, 1.06)
	var m := StandardMaterial3D.new()
	m.albedo_texture = vp.get_texture()
	m.roughness = 1.0
	_mi(q, m, TABLE + Vector3(0.02, top + 0.062, 0), Vector3(0, PI / 2, 0))

func _draw_map(c: Control) -> void:
	var sz := c.size
	var ink := Color(0.42, 0.26, 0.16)
	c.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.96, 0.88, 0.70))
	# гора со снежной шапкой
	c.draw_colored_polygon(PackedVector2Array([Vector2(330, 400), Vector2(530, 110), Vector2(730, 400)]), Color(0.56, 0.62, 0.72))
	c.draw_colored_polygon(PackedVector2Array([Vector2(530, 110), Vector2(612, 229), Vector2(570, 205), Vector2(530, 240), Vector2(490, 205), Vector2(448, 229)]), Color(1, 1, 1))
	for q in [Vector2(120, 250), Vector2(190, 210), Vector2(250, 270), Vector2(170, 320)]:
		c.draw_colored_polygon(PackedVector2Array([q + Vector2(-30, 0), q + Vector2(0, -78), q + Vector2(30, 0)]), Color(0.32, 0.58, 0.38))
	# тропа и крестик
	var cv := Curve2D.new()
	var road := [Vector2(110, 455), Vector2(240, 400), Vector2(350, 460), Vector2(450, 370), Vector2(530, 320)]
	for i in road.size():
		var v: Vector2 = (road[mini(i + 1, road.size() - 1)] - road[maxi(i - 1, 0)]) / 6.0
		cv.add_point(road[i], -v, v)
	var d := 0.0
	while d < cv.get_baked_length() - 10.0:
		c.draw_circle(cv.sample_baked(d), 8.0, Color(0.80, 0.25, 0.20), true, -1.0, true)
		d += 30.0
	for s in [-1.0, 1.0]:
		c.draw_line(Vector2(502, 300 - 28 * s), Vector2(558, 300 + 28 * s), Color(0.80, 0.20, 0.16), 15.0, true)
	c.draw_string(Cabin.FONT, Vector2(60, 110), "Корова?", HORIZONTAL_ALIGNMENT_LEFT, -1, 76, ink)

# ---------- кровати ----------
func _bunks() -> void:
	for side in 2:
		var z := 3.0 if side == 0 else 0.3
		var x := W * 0.5 - 1.0
		cabin.box(w, Vector3(x, F + 0.3, z), Vector3(1.3, 0.3, 2.35), Cabin.DARK)
		for s in [-1.0, 1.0]:
			cabin.box(w, Vector3(x, F + (0.55 if s > 0 else 0.35), z + s * 1.16), Vector3(1.4, 1.0 if s > 0 else 0.6, 0.18), Cabin.LOG)
		cabin.rock(p, Vector3(x, F + 0.5, z), Vector3(1.2, 0.36, 2.2), Cabin.CREAM, Basis.IDENTITY, 0.35)
		cabin.rock(p, Vector3(x, F + 0.56, z - 0.32), Vector3(1.34, 0.4, 1.6), Cabin.CLOTH if side == 0 else Cabin.MOSS, Basis.IDENTITY, 0.4)
		cabin.rock(p, Vector3(x, F + 0.72, z + 0.78), Vector3(0.9, 0.3, 0.5), Color(0.92, 0.89, 0.82), Basis.IDENTITY, 0.6)
		cabin.solid(body, Vector3(x, F + 0.35, z), Vector3(1.4, 0.75, 2.5))

# ---------- шкаф и зеркало ----------
func _wardrobe() -> void:
	var c := Vector3(-W * 0.5 + 0.8, 0, 3.3)
	cabin.box(w, c + Vector3(0, F + 1.15, 0), Vector3(0.95, 2.3, 1.6), Cabin.LOG)
	cabin.box(w, c + Vector3(0, F + 2.32, 0), Vector3(1.1, 0.2, 1.76), Cabin.DARK)
	for s in [-1.0, 1.0]:
		cabin.box(w, c + Vector3(0.47, F + 1.15, s * 0.38), Vector3(0.12, 1.95, 0.7), Cabin.DOOR)
		cabin.rock(p, c + Vector3(0.57, F + 1.1, s * 0.13), Vector3(0.13, 0.13, 0.13), Cabin.BRASS, Basis.IDENTITY, 1.0)
	cabin.solid(body, c + Vector3(0, F + 1.1, 0), Vector3(1.15, 2.4, 1.8))

## Настоящее зеркало: вторая камера смотрит из-за стены, картинка перевёрнута.
func _mirror() -> void:
	var at := Vector3(-3.25, F + 1.2, D * 0.5 - 0.62)
	var yaw := PI - 0.3                         # лицом в комнату (−Z) и чуть к середине
	var root := Node3D.new()
	root.position = at
	root.rotation.y = yaw
	add_child(root)
	mirror_vp = SubViewport.new()
	mirror_vp.msaa_3d = Viewport.MSAA_4X
	mirror_vp.use_hdr_2d = true
	mirror_vp.mesh_lod_threshold = 0.5
	mirror_vp.positional_shadow_atlas_size = 2048
	mirror_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(mirror_vp)
	mirror_cam = Camera3D.new()
	mirror_cam.cull_mask = 0xFFFFF & ~(1 << 10)
	mirror_vp.add_child(mirror_cam)
	var q := QuadMesh.new()
	q.size = MIRROR
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/mirror.gdshader")
	m.set_shader_parameter("pic", mirror_vp.get_texture())
	m.set_shader_parameter("full", MIRROR)
	mirror_mat = m
	mirror_quad = MeshInstance3D.new()
	mirror_quad.mesh = q
	mirror_quad.material_override = m
	mirror_quad.layers = 1 << 10
	mirror_quad.position.z = 0.03
	root.add_child(mirror_quad)
	# рама — толстые брёвнышки
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var e := MIRROR * 0.5 + Vector2(0.08, 0.08)
	for s in [-1.0, 1.0]:
		cabin.box(st, Vector3(s * e.x, -0.1, 0), Vector3(0.2, MIRROR.y + 0.5, 0.2), Cabin.DARK)
		cabin.box(st, Vector3(0, s * e.y, 0), Vector3(MIRROR.x + 0.36, 0.2, 0.2), Cabin.DARK)
	cabin.box(st, Vector3(0, 0, -0.04), Vector3(MIRROR.x, MIRROR.y, 0.05), Cabin.DARK)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = Cabin.wood_mat()
	root.add_child(mi)
	cabin.solid(body, at, Vector3(1.2, 2.4, 0.35), Basis(Vector3.UP, yaw))

func _update_mirror(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var mx := mirror_quad.global_transform.orthonormalized()
	var lp := mx.affine_inverse() * cam.global_position
	var near := lp.z > 0.12 and lp.length() < 8.0 and (-cam.global_basis.z).dot(mx.origin - cam.global_position) > 0.0
	mirror_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if near else SubViewport.UPDATE_DISABLED
	if not near:
		mirror_env_t = 0.0
		return
	# цвета правит общий экран; тут — без этого, иначе отражение выходит ярче и желтее комнаты
	mirror_env_t -= delta
	if mirror_env_t <= 0.0 and get_world_3d().environment:
		mirror_env_t = 1.0
		var e: Environment = get_world_3d().environment.duplicate()
		e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		e.tonemap_exposure = 1.0
		e.glow_enabled = false
		e.adjustment_enabled = false
		mirror_cam.environment = e
	# какой кусок зеркала виден на экране: снимаем только его, поэтому вблизи так же чётко
	var screen := Vector2(get_window().size)
	var c := Vector2.ZERO
	var size := MIRROR
	if dress_k > 0.02:
		var lo := Vector2(INF, INF)
		var hi := -lo
		var vs := get_viewport().get_visible_rect().size
		for u: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
			# камера у зеркала со сдвигом (frustum) — лучи считаем сами
			var half := Vector2(dress_tall * 0.5 * vs.x / vs.y, dress_tall * 0.5)
			var ray := Vector3((u.x * 2.0 - 1.0) * half.x + dress_shift, (u.y * 2.0 - 1.0) * half.y, -0.04)
			var dir := mx.basis.inverse() * (cam.global_basis * ray).normalized()
			if dir.z < -0.01:
				var hit := lp - dir * (lp.z / dir.z)
				lo = lo.min(Vector2(hit.x, hit.y))
				hi = hi.max(Vector2(hit.x, hit.y))
			else:
				lo = -MIRROR
				hi = MIRROR
		lo = lo.clamp(-MIRROR * 0.5, MIRROR * 0.5)
		hi = hi.clamp(-MIRROR * 0.5, MIRROR * 0.5)
		c = (lo + hi) * 0.5
		size = (hi - lo).max(Vector2(0.2, 0.2))
	var tall := clampf(screen.y, 800.0, 1600.0)
	var px := Vector2i(int(tall * MIRROR.x / MIRROR.y), int(tall))
	if dress_k > 0.02:
		var wide := screen.x / screen.y
		tall = clampf(screen.y * 1.2, 800.0, 1600.0)
		px = Vector2i(int(tall * wide), int(tall))
		# форма снимка постоянная — кусок дополняем до неё
		size = Vector2(maxf(size.x, size.y * wide), maxf(size.y, size.x / wide)) * 1.02
	if mirror_vp.size != px:
		mirror_vp.size = px
	mirror_mat.set_shader_parameter("rect", Vector4(c.x, c.y, size.x, size.y))
	# отражённый глаз — за стеклом; смотрит сквозь него в комнату
	mirror_cam.global_transform = Transform3D(mx.basis * Basis(Vector3.UP, PI), mx * Vector3(lp.x, lp.y, -lp.z))
	mirror_cam.set_frustum(size.y, Vector2(lp.x - c.x, c.y - lp.y), lp.z, 90.0)

# ---------- у двери ----------
func _by_door() -> void:
	cabin.box(p, Vector3(0, F + 0.02, -D * 0.5 + 1.25), Vector3(1.8, 0.05, 1.0), Cabin.CLOTH)

# ---------- на стенах ----------
func _walls_decor() -> void:
	# портрет коровы: гладкая модель из меню на нарисованном лугу
	var vp := SubViewport.new()
	vp.size = Vector2i(640, 640)
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(vp)
	var back := CanvasLayer.new()
	back.layer = -1
	vp.add_child(back)
	var art := Control.new()
	art.size = Vector2(vp.size)
	art.draw.connect(_draw_meadow.bind(art))
	back.add_child(art)
	var cow: Node3D = (load("res://assets/animals/Cow.glb") as PackedScene).instantiate()
	vp.add_child(cow)
	var box := AABB()
	for mi: MeshInstance3D in cow.find_children("*", "MeshInstance3D", true, false):
		box = box.merge(_to(cow, mi) * mi.get_aabb())
		mi.mesh = CowMesh.smooth(mi.mesh)
	var ap: AnimationPlayer = cow.find_child("AnimationPlayer", true, false)
	ap.play("Idle")
	ap.advance(0.1)
	ap.pause()
	cow.scale = Vector3.ONE * (2.0 / maxf(box.size.y, 0.001))
	cow.rotation.y = 0.42
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CANVAS
	e.background_canvas_max_layer = -1
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.95, 0.93, 1.0)
	e.ambient_light_energy = 0.75
	env.environment = e
	vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.94, 0.82)
	sun.light_energy = 1.1
	sun.rotation = Vector3(-0.6, 0.6, 0)
	vp.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 19
	vp.add_child(cam)
	cam.position = PORTRAIT[0]
	cam.look_at_from_position(PORTRAIT[0], PORTRAIT[1])
	cam.current = true
	# в рамке над кроватями
	var at := Vector3(W * 0.5 - 0.34, F + 2.0, 1.65)
	for s in [-1.0, 1.0]:
		cabin.box(w, at + Vector3(0, 0, s * 0.62), Vector3(0.18, 1.42, 0.18), Cabin.DARK)
		cabin.box(w, at + Vector3(0, s * 0.62, 0), Vector3(0.18, 0.18, 1.42), Cabin.DARK)
	cabin.box(w, at + Vector3(0.05, 0, 0), Vector3(0.06, 1.2, 1.2), Cabin.DARK)
	var q := QuadMesh.new()
	q.size = Vector2(1.16, 1.16)
	var m := StandardMaterial3D.new()
	m.albedo_texture = vp.get_texture()
	m.roughness = 1.0
	m.metallic_specular = 0.1
	_mi(q, m, at + Vector3(0.0, 0, 0), Vector3(0, -PI / 2, 0))

const CowMesh := preload("res://scripts/cow_mesh.gd")
const PORTRAIT := [Vector3(1.5, 2.1, 6.4), Vector3(0.74, 1.68, 0.6)]

## Фон портрета: небо, снежная гора, холмы.
func _draw_meadow(c: Control) -> void:
	var sz := c.size
	for i in 64:
		var f := i / 63.0
		c.draw_rect(Rect2(0, sz.y * f * 0.8, sz.x, sz.y / 64.0 + 2.0), Color(0.47, 0.69, 0.86).lerp(Color(0.95, 0.90, 0.78), f))
	var poly := func(pts: Array, col: Color) -> void:
		var v := PackedVector2Array()
		for q: Vector2 in pts:
			v.append(q * sz)
		c.draw_colored_polygon(v, col)
	poly.call([Vector2(0.48, 0.72), Vector2(0.78, 0.16), Vector2(1.1, 0.72)], Color(0.56, 0.63, 0.74))
	poly.call([Vector2(0.78, 0.16), Vector2(0.882, 0.34), Vector2(0.83, 0.31), Vector2(0.78, 0.38), Vector2(0.73, 0.31), Vector2(0.684, 0.34)], Color(0.97, 0.98, 1.0))
	for h in [[0.64, 0.05, 2.2, 0.4, Color(0.50, 0.66, 0.38)], [0.76, 0.04, 3.0, 2.0, Color(0.40, 0.58, 0.28)]]:
		var v := PackedVector2Array()
		for i in 41:
			var x := i / 40.0
			v.append(Vector2(x, h[0] - h[1] * sin(x * h[2] * 2.0 + h[3])) * sz)
		v.append(sz)
		v.append(Vector2(0, sz.y))
		c.draw_colored_polygon(v, h[4])

# ---------- свет ----------
func _lights() -> void:
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(1.0, 0.85, 0.55)
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.74, 0.40)
	glow.emission_energy_multiplier = 1.4
	for at in [Vector3(-3.0, 0, -1.0), Vector3(3.0, 0, -1.0)]:
		var y := Cabin.TOP - 0.75
		_cyl(w, at + Vector3(0, y + 0.2, 0), at + Vector3(0, y + 0.75, 0), 0.03, Cabin.DARK)
		cabin.rock(w, at + Vector3(0, y + 0.22, 0), Vector3(0.36, 0.16, 0.36), Cabin.DARK, Basis.IDENTITY, 0.8)
		var s := SphereMesh.new()
		s.radius = 0.2
		s.height = 0.4
		var b := _mi(s, glow, at + Vector3(0, y, 0))
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var o := OmniLight3D.new()
		o.light_color = Color(1.0, 0.84, 0.62)
		o.light_energy = 1.1
		o.omni_range = 7.5
		o.position = at + Vector3(0, y - 0.3, 0)
		add_child(o)

## Внутри свой мягкий тёплый свет вместо света неба.
func _probe() -> void:
	var pr := ReflectionProbe.new()
	pr.size = Vector3(W - 0.1, 8.0, D - 0.1)
	pr.position = Vector3(0, F + 3.6, 0)
	pr.origin_offset = Vector3(0, -2.0, 0)
	pr.interior = true
	pr.box_projection = true
	pr.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	pr.ambient_color = Color(1.0, 0.92, 0.82)
	pr.ambient_color_energy = 0.85
	pr.update_mode = ReflectionProbe.UPDATE_ONCE
	add_child(pr)

## Точка посередине экрана.
var dot: Panel
func _dot(layer: CanvasLayer) -> void:
	var d := Panel.new()
	dot = d
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(4)
	sb.bg_color = Color(1, 1, 1, 0.6)
	d.add_theme_stylebox_override("panel", sb)
	d.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	d.offset_left = -3
	d.offset_top = -3
	d.offset_right = 3
	d.offset_bottom = 3
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(d)

# ---------- внешность: у зеркала ----------
const DRESS_NEAR := 2.3         # с какого расстояния работает E
const DRESS_D := 1.2            # как далеко от стекла встаёт герой
var dressing := false
var dress_busy := false
var dress: DressPanel
var dress_cam: Camera3D
var dress_yaw := 0.0
var dress_k := 0.0              # 0 — обычный взгляд, 1 — смотрит в зеркало
var dress_face := 0.0           # 1 — лицо крупно
var dress_from := Transform3D()
var dress_fov := 78.0
var dress_first := true
var dress_tall := 0.08          # окно камеры у зеркала: высота и сдвиг
var dress_shift := 0.0
var dress_scale := 1.0
var dress_leaving := false      # взгляд возвращается к обычному

func _dress_ui(layer: CanvasLayer) -> void:
	dress = DressPanel.new()
	layer.add_child(dress)
	dress.picked.connect(func(tab: int, i: int) -> void:
		Cfg.set_look(tab, i)
		hero.restyle(Outfit.chosen())
		Net.set_look(Outfit.chosen()))
	dress.tabbed.connect(func(tab: int) -> void: _dress_view(tab, 0.45))
	dress.done.connect(dress_close)
	dress.turn.connect(func(dx: float) -> void: dress_yaw -= dx * 0.01)
	dress_cam = Camera3D.new()
	dress_cam.far = 3000.0
	dress_cam.set_cull_mask_value(2, false)      # своей головы изнутри не видно
	add_child(dress_cam)

func _mirror_yaw() -> float:
	var n := mirror_quad.global_basis.z
	return atan2(n.x, n.z)

## Кожа и куртка — отражение целиком, глаза и рот — лицо поближе.
func _dress_view(tab: int, time: float) -> void:
	create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).tween_property(self, "dress_face", 0.0 if tab < 2 else (0.72 if tab == 4 else 1.0), time)
	if tab >= 2:
		dress_yaw = _mirror_yaw()

## Глаза героя перед зеркалом. Отражение сдвинуто влево, чтобы карточка его не закрывала.
func _dress_look() -> void:
	var mx := mirror_quad.global_transform.orthonormalized()
	var feet: float = global_position.y + F - mx.origin.y
	var eye := Vector3(0, feet + 1.04, DRESS_D - 0.34)
	var look := Vector3(0, feet + lerpf(0.60, 0.91, dress_face), -DRESS_D)
	var goal := Transform3D(mx.basis * Basis.looking_at(look - eye), mx * eye)
	var k := smoothstep(0.0, 1.0, dress_k)
	dress_cam.global_transform = Transform3D(Basis(dress_from.basis.get_rotation_quaternion().slerp(goal.basis.get_rotation_quaternion(), k)), dress_from.origin.lerp(goal.origin, k))
	var fov := lerpf(dress_fov, lerpf(50.0, 27.0, dress_face), k)
	var near := 0.04
	var tall := 2.0 * near * tan(deg_to_rad(fov) * 0.5)
	var vs := get_viewport().get_visible_rect().size
	var left := 1.0 - dress.card().position.x * dress.k() / vs.x      # середина свободной части экрана
	dress_tall = tall
	dress_shift = left * tall * 0.5 * vs.x / vs.y * k
	dress_cam.set_frustum(tall, Vector2(dress_shift, 0.0), near, 3000.0)

## Рядом с зеркалом и смотрит в его сторону.
func dress_near() -> bool:
	var mx := mirror_quad.global_transform.orthonormalized()
	var lp := mx.affine_inverse() * hero.global_position
	var to := mx.origin - hero.global_position
	to.y = 0.0
	return lp.z > 0.0 and Vector2(lp.x, lp.z).length() < DRESS_NEAR and (Basis(Vector3.UP, hero.cam_yaw) * Vector3.FORWARD).dot(to.normalized()) > 0.4

## Встаёт перед зеркалом и смотрит на своё отражение.
func dress_open() -> void:
	if dressing or dress_busy or leaving:
		return
	dress_busy = true
	dressing = true
	hero.controls_enabled = false
	hero.velocity = Vector3.ZERO
	prompt.put("", [])
	dot.visible = false
	dress_first = hero.first_person
	# у зеркала картинка в полную чёткость, какая бы ни стояла в настройках
	dress_scale = get_window().scaling_3d_scale
	get_window().scaling_3d_scale = maxf(dress_scale, 1.0)
	dress_from = hero.camera.global_transform
	dress_fov = hero.camera.fov
	hero.set_first_person(true)
	dress_yaw = _mirror_yaw()
	dress_k = 0.0
	dress_face = 0.0
	dress.tab = 0
	for i in 5:
		dress.on[i] = clampi([Cfg.skin, Cfg.jacket, Cfg.eyes, Cfg.mouth, Cfg.hat][i], 0, dress.count(i) - 1)
	_dress_look()
	dress_cam.current = true
	var spot := to_local(mirror_quad.global_transform.orthonormalized() * Vector3(0, 0, DRESS_D))
	spot.y = hero.position.y
	var tw := create_tween().set_parallel()
	tw.tween_property(self, "dress_k", 1.0, 0.55)
	tw.tween_property(hero, "position", spot, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await tw.finished
	dress.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	dress_busy = false

func dress_close() -> void:
	if not dressing or dress_busy:
		return
	dress_busy = true
	Cfg.save_file()
	dress.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	hero.set_first_person(dress_first)
	dress_yaw = _mirror_yaw()
	hero.cam_pitch = -0.1
	dress_leaving = true
	var tw := create_tween().set_parallel()
	tw.tween_property(self, "dress_face", 0.0, 0.3)
	tw.tween_property(self, "dress_k", 0.0, 0.5)
	await tw.finished
	hero.cam_yaw = dress_yaw
	hero.model.rotation.y = dress_yaw
	hero.camera.current = true
	dressing = false
	dress_leaving = false
	get_window().scaling_3d_scale = dress_scale
	dot.visible = true
	hero.controls_enabled = not paused and not leaving
	dress_busy = false

## Пока переодевается, клавиши — только карточке (Esc не открывает паузу).
func _input(event: InputEvent) -> void:
	if (dressing or dress_busy) and event is InputEventKey:
		if event.pressed and dressing and not dress_busy:
			dress.key(event)
		get_viewport().set_input_as_handled()

# ---------- что делает игрок ----------
## Всей игрой дверь открывает хост (в одиночной игре — сам игрок).
func can_open() -> bool:
	return not Net.active or Net.is_host

func door_near() -> bool:
	var d := hero.position - Vector3(0, F, -D * 0.5 + 0.3)
	return Vector2(d.x, d.z).length() < DOOR_NEAR

func set_paused(on: bool) -> void:
	paused = on
	hero.controls_enabled = not on and not leaving
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on else Input.MOUSE_MODE_CAPTURED

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_I and Net.active and Net.mode == "steam" and Net.is_host:
		Net.steam_invite()
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_E and not paused and not leaving:
		if door_near():
			if can_open():
				leave()
		elif dress_near():
			dress_open()

## Дверь распахивается — и в путь.
func leave() -> void:
	leaving = true
	hero.controls_enabled = false
	prompt.put("", [])
	var snd := AudioStreamPlayer.new()
	snd.stream = load("res://assets/sounds/door_open.ogg")
	snd.volume_db = -8.0
	add_child(snd)
	snd.play()
	var tw := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(cabin.doors[0], "rotation:y", -1.9, 1.1).set_delay(0.15)
	tw.tween_property(cabin.doors[1], "rotation:y", 1.9, 1.1).set_delay(0.15)
	tw.tween_property(hero, "cam_pitch", 0.02, 0.8)
	var yaw: float = hero.cam_yaw + angle_difference(hero.cam_yaw, global_rotation.y)
	tw.tween_property(hero, "cam_yaw", yaw, 0.8)
	tw.chain().tween_callback(go.emit)

func _process(delta: float) -> void:
	t += delta
	fire_light.light_energy = 1.9 + sin(t * 9.0) * 0.25 + sin(t * 23.0) * 0.18 + sin(t * 5.3) * 0.2
	if dressing:
		hero.cam_yaw = lerp_angle(hero.cam_yaw, dress_yaw, 1.0 - exp(-14.0 * delta))
		if dress_leaving:
			dress_from = hero.camera.global_transform
			dress_fov = hero.camera.fov
		_dress_look()
	_update_mirror(delta)
	# страховка: выпал сквозь пол
	if hero.position.y < -3.0:
		hero.position = SPOTS[0] + Vector3(0, F + 0.1, 0)
		hero.velocity = Vector3.ZERO
	if leaving or paused or dressing or dress_busy:
		return
	if Net.active:
		_net_tick(delta)
	prompt.put("", ["E — отправиться в путь" if can_open() else "Дверь откроет хост"] if door_near() else (["E — переодеться"] if dress_near() else []))


# ---------- по сети: друзья в избушке ----------
var puppets := {}              # id пира → кукла-герой
var net_label: Label
var net_t := 0.0
var upnp_text := ""

func _my_spot() -> int:
	return clampi(Net.slot_of(Net.my_id()), 0, SPOTS.size() - 1) if Net.active else 0

func _net_setup(layer: CanvasLayer) -> void:
	net_label = Label.new()
	net_label.position = Vector2(24, 18)
	net_label.add_theme_font_size_override("font_size", 22)
	net_label.add_theme_color_override("font_color", Color(1, 0.96, 0.86))
	net_label.add_theme_color_override("font_outline_color", Color(0.12, 0.07, 0.04))
	net_label.add_theme_constant_override("outline_size", 8)
	layer.add_child(net_label)
	Net.roster_changed.connect(_net_roster)
	Net.state_in.connect(_net_state)
	Net.upnp_done.connect(func(ok: bool, _ip: String, msg: String) -> void:
		upnp_text = msg if ok else msg
		_net_roster())
	_net_roster()
	if "--lookswap" in OS.get_cmdline_user_args() and not Net.is_host:
		_look_test()
	if "--dresstest" in OS.get_cmdline_user_args() and OS.is_debug_build():
		_dress_test()

## Проверка: --host --dresstest — открыть зеркало, снять все вкладки в ET_OUT и выйти.
func _dress_test() -> void:
	await get_tree().create_timer(4.0).timeout
	dress_open()
	for t in 5:
		dress.set_tab(t)
		dress.on[t] = [3, 6, 12, 9, 1][t]      # без pick: настройки игрока не трогаем
		await get_tree().create_timer(1.2).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/dress_%d.png" % [OS.get_environment("ET_OUT"), t])
	get_tree().quit()

## Проверка: --join=.. --lookswap — гость через 3 с переодевается у «зеркала», хост пишет, что увидел.
func _look_test() -> void:
	await get_tree().create_timer(3.0).timeout
	for t in 5:
		Cfg.set_look(t, [2, 6, 10, 9, 1][t])
	hero.restyle(Outfit.chosen())
	Net.set_look(Outfit.chosen())
	print("[тест] переоделся: ", Outfit.chosen())

func _net_roster() -> void:
	if not Net.active or net_label == null:
		return
	for id: int in Net.others():
		if not puppets.has(id):
			_net_add(id)
		else:      # друг переоделся у зеркала
			var lk: Dictionary = Net.roster.get(id, {}).get("look", {})
			if not lk.is_empty() and lk != puppets[id].skin():
				puppets[id].restyle(lk)
				print("[сеть] друг ", id, " переоделся: куртка ", lk.get("jacket_kind"), " глаза ", lk.get("eyes_kind"),  " рот ", lk.get("mouth_kind"), " голова ", lk.get("hat_kind"))
	for id: int in puppets.keys():
		if not Net.roster.has(id):
			var gone: Node = puppets[id]
			puppets.erase(id)
			players.erase(gone)
			gone.queue_free()
	var lines := ["Игроки (%d из %d):" % [Net.order.size(), Net.MAX_PLAYERS]]
	for id: int in Net.order:
		lines.append("  %s%s" % [Net.name_of(id), " (хост)" if id == 1 else ""])
	if Net.is_host:
		lines.append("")
		lines.append(Net.address if Net.mode == "steam" else "Адрес для друзей: " + Net.address)
		if Net.mode == "steam":
			lines.append("I — пригласить друзей (Steam)")
		elif upnp_text != "":
			lines.append(upnp_text)
		lines.append("Дверь открываешь ты: E у двери")
	else:
		lines.append("")
		lines.append("Ждём, пока хост откроет дверь")
	net_label.text = "\n".join(lines)

func _net_add(id: int) -> void:
	var h: CharacterBody3D = Hero.new()
	h.no_axes = true
	h.dev_tools = false
	h.remote = true
	h.puppet = true
	h.net_id = id
	h.nick = Net.name_of(id)
	h.wear(Net.roster.get(id, {}).get("look", {}))
	add_child(h)
	h.collision_layer = 0
	h.collision_mask = 0
	h.position = SPOTS[clampi(Net.slot_of(id), 0, SPOTS.size() - 1)] + Vector3(0, F + 0.05, 0)
	h.model.rotation.y = hero.model.rotation.y
	puppets[id] = h
	players.append(h)
	hero.spring.add_excluded_object(h.get_rid())
	var tag := Label3D.new()
	tag.text = h.nick
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.font_size = 48
	tag.outline_size = 14
	tag.pixel_size = 0.004
	tag.position = Vector3(0, 1.65, 0)
	h.add_child(tag)

func _net_state(from: int, s: Array) -> void:
	var h: CharacterBody3D = puppets.get(from)
	if h != null and s.size() >= 24 and int(s[23]) == 0:
		h.net_apply(s)

func _net_tick(delta: float) -> void:
	net_t += delta
	if net_t >= 0.05:
		net_t = 0.0
		Net.send_state(hero.net_pack() + [0, 0])
