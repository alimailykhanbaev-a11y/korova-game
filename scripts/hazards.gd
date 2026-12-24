extends Node3D
## Опасности на склонах: снежные мостики над трещинами и лавины.
## В мультиплеере: мостики и лавины — общие (решает хост), удар лавины — у каждого героя свой.

signal toast(text: String)

var terrain: Node3D
var hero: CharacterBody3D
var atmo: Node3D
var survival: Node
var rng := RandomNumberGenerator.new()

# ---------- снежные мостики ----------
var bridges := []        # [StaticBody3D, Node3D (вид), центр, полудлина, полуширина, направление, сломан?, таймер]
var snow_mat: StandardMaterial3D
var netw: Node            # по сети: scripts/net_world.gd (лавины решает хост, мостики общие)
var broken_keys := {}     # ключи рухнувших мостиков (по сети: упал у кого-то — упал у всех)

static func bkey(c: Vector3) -> Vector2i:
	return Vector2i(roundi(c.x), roundi(c.z))

## Мостик рухнул у другого игрока: начинаем обваливать и у себя.
func net_bridge(c: Vector3) -> void:
	var k := bkey(c)
	broken_keys[k] = true
	for br in bridges:
		if not br[6] and br[7] < 0.0 and bkey(br[2]) == k:
			br[7] = 0.45

func setup(tr: Node3D, h: CharacterBody3D, a: Node3D, surv: Node) -> void:
	terrain = tr
	hero = h
	atmo = a
	survival = surv
	rng.randomize()
	snow_mat = StandardMaterial3D.new()
	snow_mat.albedo_color = Color(0.93, 0.96, 1.0)
	snow_mat.roughness = 0.95
	aval_timer = rng.randf_range(50.0, 90.0)
	aval_mat = StandardMaterial3D.new()
	aval_mat.albedo_color = Color(0.84, 0.87, 0.93)
	aval_mat.roughness = 1.0

func add_bridge(c: Array) -> void:
	_make_bridge(c)

## Локация выключена — её мостиков больше нет.
func drop_bridges(loc: int) -> void:
	for br in bridges.duplicate():
		if br[8] == loc:
			if not br[6]:
				(br[0] as Node3D).queue_free()
			bridges.erase(br)

## Обвал прохода: снежная пыль и тряска.
var quake := 0.0
func collapse(at: Vector3) -> void:
	quake = 1.0
	_puff(at, Vector3(13, 5, 9), 34, 5.0, 0.2)
	_puff(at - Vector3(0, 2.0, 0), Vector3(14, 2, 12), 44, 2.6, 0.32)

## Тонкая снежная корка над трещиной: повторяет склон, каким он был до трещины,
## и покрашена тем же снегом, что и земля, — сверху её не отличить.
func _make_bridge(c: Array) -> void:
	var center: Vector3 = c[0]
	if broken_keys.has(bkey(center)):
		return
	var along: Vector3 = c[1]
	var length: float = c[2]
	var hw: float = c[3]
	var perp := Vector3(-along.z, 0, along.x)
	var half_l := length * 0.5
	var half_w := hw + 1.8
	var nt := int(length / 1.0) + 1
	var ns := int(half_w * 2.0 / 1.0) + 1
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := []
	for j in ns:
		var row := []
		for i in nt:
			var t := lerpf(-half_l, half_l, float(i) / (nt - 1))
			var sv := lerpf(-half_w, half_w, float(j) / (ns - 1)) + sin(t * 0.11) * 1.8
			var p := center + along * t + perp * sv
			p.y = terrain.pre_height_at(p.x, p.z) + 0.06
			row.append(p)
		pts.append(row)
	var snow := Color(0.92, 0.95, 1.0)
	for j in ns - 1:
		for i in nt - 1:
			var a: Vector3 = pts[j][i]
			var b: Vector3 = pts[j][i + 1]
			var cc: Vector3 = pts[j + 1][i]
			var d: Vector3 = pts[j + 1][i + 1]
			for v in [a, b, cc, b, d, cc]:
				st.set_color(snow)
				st.add_vertex(v - center)
	st.generate_normals()
	var mesh := st.commit()
	var body := StaticBody3D.new()
	add_child(body)
	body.global_position = center
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = terrain.ground_mat
	mi.visibility_range_end = 700.0
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	body.add_child(cs)
	bridges.append([body, mi, center, half_l, half_w, along, false, -1.0, c[6]])

func _update_bridges(delta: float) -> void:
	var p := hero.global_position
	for br in bridges:
		if br[6]:
			continue
		var body: StaticBody3D = br[0]
		if br[7] >= 0.0:
			br[7] -= delta
			# корка трясётся и оседает
			(br[1] as Node3D).position = Vector3(randf_range(-0.04, 0.04), -0.3 * (1.0 - br[7] / 0.45), randf_range(-0.04, 0.04))
			if br[7] <= 0.0:
				_break_bridge(br)
			continue
		var on_it := false
		for k in hero.get_slide_collision_count():
			if hero.get_slide_collision(k).get_collider() == body:
				on_it = true
		if on_it:
			br[7] = 0.45
			toast.emit("Трещит снег под ногами!")
			if netw != null:
				netw.send("w_bridge", br[2])

func _break_bridge(br: Array) -> void:
	br[6] = true
	broken_keys[bkey(br[2])] = true
	var body: StaticBody3D = br[0]
	_puff(body.global_position, Vector3(br[3] * 2.0, 1.0, br[4] * 2.0), 60)
	body.queue_free()
	if hero.global_position.distance_to(body.global_position) < 30.0:
		toast.emit("Снежный мост провалился! Выбирайся ледорубами")

## Облачко снега.
func _puff(pos: Vector3, box: Vector3, amount: int, size := 1.6, alpha := 0.85) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = 1.6
	p.one_shot = true
	p.explosiveness = 0.9
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = box * 0.5
	pm.direction = Vector3.UP
	pm.spread = 70.0
	pm.initial_velocity_min = 1.0
	pm.initial_velocity_max = 3.5
	pm.gravity = Vector3(0, -2.0, 0)
	pm.damping_min = 1.0
	pm.damping_max = 2.0
	pm.scale_min = 0.6
	pm.scale_max = 1.4
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, alpha))
	g.set_color(1, Color(1, 1, 1, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	p.process_material = pm
	p.draw_pass_1 = _cloud_quad(size)
	add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(3.0).timeout.connect(p.queue_free)
	return p

var _cloud_mesh: QuadMesh
func _cloud_quad(size: float, shaded := false) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	if size > 2.0:
		m.proximity_fade_enabled = true      # не режется краем о лёд и снег
		m.proximity_fade_distance = 1.6
	# лавина — с тенью от солнца, чтобы было видно объём на белом склоне
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL if shaded else BaseMaterial3D.SHADING_MODE_UNSHADED
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	m.albedo_texture = t
	q.material = m
	return q

# ---------- лавины ----------
const AVAL_ON := false         # лавин больше нет (решение 25.12.2026); --aval для проверки ещё работает
const AVAL_MIN_H := 320.0      # лавины только высоко в снегах
const AVAL_WIDTH := 26.0
const AVAL_MAX_SPEED := 24.0
var aval_timer := 60.0
var avals := []                # [Node3D, скорость, пройдено, частицы]
var hit_cd := 0.0
var aval_mat: StandardMaterial3D

func _process(delta: float) -> void:
	if hero == null:
		return
	_update_bridges(delta)
	hit_cd = maxf(0.0, hit_cd - delta)
	# новая лавина: только когда герой высоко; в снегопад и метель чаще
	aval_timer -= delta * (1.0 + atmo.fog_level * 2.0)
	if AVAL_ON and aval_timer <= 0.0:
		aval_timer = rng.randf_range(70.0, 140.0)
		if netw != null:
			# по сети решает только хост: выбирает кого-то из высоко стоящих игроков
			if netw.is_host() and avals.size() < 2:
				var who: Array = []
				for h: Node3D in netw.people():
					if h.global_position.y > AVAL_MIN_H and not terrain.in_kingdom(h.global_position.x, h.global_position.z):
						who.append(h)
				if not who.is_empty():
					start_avalanche(who[rng.randi() % who.size()])
		elif hero.global_position.y > AVAL_MIN_H and not terrain.in_kingdom(hero.global_position.x, hero.global_position.z) and avals.size() < 2:
			start_avalanche()
	quake = maxf(0.0, quake - delta * 0.6)
	var shake := quake * 0.8
	for a in avals.duplicate():
		shake = maxf(shake, _update_aval(a, delta))
	hero.shake = shake

## Куда вниз по склону в целом (по высотам на 12 м вокруг — мелкие уступы не мешают).
func _downhill(x: float, z: float) -> Vector3:
	var e := 12.0
	var gx: float = terrain.height_at(x - e, z) - terrain.height_at(x + e, z)
	var gz: float = terrain.height_at(x, z - e) - terrain.height_at(x, z + e)
	return Vector3(gx, 0, gz) / (2.0 * e)   # длина = крутизна склона

## Запустить лавину выше героя по склону.
func start_avalanche(who: Node3D = null, net_args: Array = []) -> bool:
	var q := Vector2.ZERO
	var tid := 0
	var sd := 0
	if not net_args.is_empty():
		# лавина от хоста: точка, зерно облика и кого «тянет»
		q = Vector2(net_args[0], net_args[1])
		sd = int(net_args[2])
		tid = int(net_args[3])
	else:
		var tgt: Node3D = who if who != null else hero
		var r := _find_aval_start(tgt.global_position)
		if r.is_empty():
			return false
		q = r[0]
		sd = rng.randi()
		tid = netw.id_of(tgt) if netw != null else 0
		if netw != null:
			netw.send("w_aval", [q.x, q.y, sd, tid])
	_spawn_aval(q, sd, tid)
	return true

## Где лавине сойти выше точки p (Vector2 в массиве) или пусто, если выше склона нет.
func _find_aval_start(p: Vector3) -> Array:
	# идём вверх по склону от героя
	var q := Vector2(p.x, p.z)
	var dist := rng.randf_range(90.0, 140.0)
	var stepped := 0.0
	while stepped < dist:
		var dn := _downhill(q.x, q.y)
		if dn.length() < 0.05:
			break
		q -= Vector2(dn.x, dn.z).normalized() * 4.0
		stepped += 4.0
	if stepped < 40.0 or terrain.height_at(q.x, q.y) < p.y + 25.0:
		return []   # выше склона нет — лавине неоткуда сойти
	if terrain.ring_s(q.x, q.y) > -60.0 or terrain.ring_s(p.x, p.z) > -30.0 or terrain.in_wall(q.x, q.y, 20.0) or terrain.location_at(q.x, q.y) != terrain.location_at(p.x, p.z):
		return []   # лавины только выше первой стены и не через стену
	q += Vector2(rng.randf_range(-12.0, 12.0), rng.randf_range(-12.0, 12.0))
	return [q]

func _spawn_aval(q: Vector2, sd: int, tid: int) -> void:
	var lr := RandomNumberGenerator.new()
	lr.seed = sd
	var node := Node3D.new()
	add_child(node)
	node.global_position = Vector3(q.x, terrain.height_at(q.x, q.y), q.y)
	# снежный вал: пыль впереди и над валом
	var dust := GPUParticles3D.new()
	dust.amount = 700
	dust.lifetime = 3.5
	dust.local_coords = false
	dust.visibility_aabb = AABB(Vector3(-60, -20, -60), Vector3(120, 60, 120))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(AVAL_WIDTH * 0.55, 3.0, 4.0)
	pm.direction = Vector3.UP
	pm.spread = 60.0
	pm.initial_velocity_min = 3.0
	pm.initial_velocity_max = 9.0
	pm.gravity = Vector3(0, -0.8, 0)
	pm.damping_min = 0.4
	pm.damping_max = 1.0
	pm.scale_min = 3.5
	pm.scale_max = 7.0
	var sc := Curve.new()
	sc.add_point(Vector2(0, 0.5))
	sc.add_point(Vector2(1, 1.6))
	var sct := CurveTexture.new()
	sct.curve = sc
	pm.scale_curve = sct
	var g := Gradient.new()
	g.set_color(0, Color(0.86, 0.89, 0.95, 0.95))
	g.add_point(0.6, Color(0.8, 0.84, 0.9, 0.7))
	g.set_color(g.get_point_count() - 1, Color(0.78, 0.82, 0.9, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	dust.process_material = pm
	dust.draw_pass_1 = _cloud_quad(3.0, true)
	node.add_child(dust)
	# сам вал: ряд снежных комьев
	var lumps := Node3D.new()
	node.add_child(lumps)
	for i in 13:
		var m := SphereMesh.new()
		m.radius = 1.0
		m.height = 2.0
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.material_override = snow_mat
		mi.position = Vector3(lerpf(-AVAL_WIDTH * 0.48, AVAL_WIDTH * 0.48, i / 12.0), 1.0, lr.randf_range(-1.5, 1.5))
		mi.scale = Vector3(4.2, lr.randf_range(3.0, 4.8), 4.0)
		mi.material_override = aval_mat
		lumps.add_child(mi)
	var start_dir := _downhill(q.x, q.y).normalized()
	avals.append([node, 3.0, 0.0, dust, lumps, start_dir, tid])
	if netw == null or hero.global_position.distance_to(node.global_position) < 260.0:
		toast.emit("Сверху сходит лавина! Уходи в сторону!")

## Куда тянется лавина: к тому игроку, ради которого сошла (у всех одинаково).
func _aim_pos(tid: int) -> Vector3:
	if netw != null and tid != 0:
		var h: Node3D = netw.hero_of(tid)
		if h != null:
			return h.global_position
	return hero.global_position

## Двигает лавину вниз по склону. Возвращает, насколько трясёт камеру героя.
func _update_aval(a: Array, delta: float) -> float:
	var node: Node3D = a[0]
	var pos := node.global_position
	var g := _downhill(pos.x, pos.z)
	var steep := g.length()
	var down: Vector3 = a[5]
	if steep > 0.03:
		# катится вниз по склону и немного тянется к герою (он ведь ниже)
		var want := g.normalized()
		var to_hero := _aim_pos(a[6]) - pos
		to_hero.y = 0.0
		if to_hero.length() > 1.0 and to_hero.normalized().dot(want) > 0.2:
			want = (want + to_hero.normalized() * 0.5).normalized()
		down = down.lerp(want, minf(1.0, delta * 1.5)).normalized()
	a[5] = down
	# разгон на крутом, торможение на пологом
	a[1] = clampf(a[1] + (steep * 30.0 - 2.5) * delta, 0.0, AVAL_MAX_SPEED)
	var step: Vector3 = down * a[1] * delta
	pos += step
	pos.y = terrain.height_at(pos.x, pos.z)
	a[2] += step.length()
	node.global_transform = Transform3D(Basis.looking_at(-down, Vector3.UP), pos)
	for l in (a[4] as Node3D).get_children():
		(l as Node3D).position.y = 1.0 + sin(Time.get_ticks_msec() * 0.01 + l.position.x) * 0.4
	# конец: остановилась, ушла ниже снегов или далеко
	if a[1] < 1.5 and a[2] > 30.0 or pos.y < AVAL_MIN_H - 120.0 or a[2] > 600.0 or terrain.in_wall(pos.x, pos.z, 4.0):
		(a[3] as GPUParticles3D).emitting = false
		(a[4] as Node3D).visible = false
		avals.erase(a)
		get_tree().create_timer(3.0).timeout.connect(node.queue_free)
		return 0.0
	# удар по герою
	var rel := hero.global_position - pos
	var lateral := absf(rel.dot(node.global_transform.basis.x))
	var ahead := rel.dot(down)
	if hit_cd <= 0.0 and lateral < AVAL_WIDTH * 0.5 and ahead > -3.0 and ahead < 3.5 and absf(rel.y) < 6.0:
		hit_cd = 4.0
		hero.knock(down * (a[1] + 6.0) + Vector3.UP * 5.0, 1.6)
		survival.warmth = maxf(0.0, survival.warmth - 20.0)
		toast.emit("Тебя накрыло лавиной!")
	var d := rel.length()
	return clampf(1.0 - d / 160.0, 0.0, 1.0) * clampf(a[1] / 10.0, 0.3, 1.0)
