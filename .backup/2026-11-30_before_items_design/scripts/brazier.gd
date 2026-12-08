extends Node3D
## Жаровня — одна на всю игру, это предмет. Пока её несут, она лежит в ячейке инвентаря:
## выбрана — герой держит её в руках за кольцо, не выбрана — её не видно. Гореть может только на земле:
##   жаровня в руке + E — поставить на землю;
##   топливо в руке + E у жаровни — подкинуть (и зажечь);
##   пустая рука + E у жаровни — погасить горящую или поднять потухшую.
## Греет всех, кто стоит рядом. Топливо подкидывать может любой игрок.

signal toast(text: String, who: Node3D)

const BrazierTimer := preload("res://scripts/brazier_timer.gd")
const BURN_TIME := 45.0        # сколько секунд горит одна порция топлива
const HEAT := 5.0              # тепла в секунду тем, кто рядом
const HEAT_R := 5.0            # на каком расстоянии греет
const USE_R := 2.4             # откуда можно дотянуться

var terrain: Node3D
var holder: CharacterBody3D    # кто несёт; null — стоит на земле
var ground_pos := Vector3.ZERO
var lit := false
var burn := 0.0                # сколько ещё горит текущая порция
var fuel_in := 0               # сколько порций подкинуто про запас

var swing := Vector2.ZERO      # раскачка на цепочках (вперёд-назад, вбок)
var swing_v := Vector2.ZERO
var last_vel := Vector3.ZERO
var flicker_t := 0.0
var kingdom: Node3D            # Царство льда (когда открыто): огонь плавит лёд
var sink := 0.0                # на сколько протопилась в лёд
var stuck := 0                 # вмёрзла: сколько раз ещё стукнуть ледорубом
var base_y := 0.0
var puddle: MeshInstance3D
const SINK_MAX := 0.5
const SINK_SPEED := 0.014      # метров в секунду
const LAKE_S := 14.0           # столько горит на озере, пока лёд не проломится

var pivot: Node3D              # точка подвеса (крючок на дужке ведра)
var basket: Node3D
var light: OmniLight3D
var flames: GPUParticles3D
var smoke: GPUParticles3D
var coals_mat: StandardMaterial3D
const DROP := 0.24             # длина цепочек

func _mat(c: Color, rough := 0.7, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m

func _mesh(parent: Node3D, mesh: Mesh, mat: Material, pos := Vector3.ZERO, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	# свой огонь не должен давать тень от самой корзинки
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

func _build() -> void:
	pivot = Node3D.new()
	add_child(pivot)
	basket = Node3D.new()
	pivot.add_child(basket)
	var iron := _mat(Color(0.2, 0.19, 0.2), 0.55, 0.7)
	var rust := _mat(Color(0.42, 0.22, 0.12), 0.8, 0.3)
	# дно-чаша
	var bowl := CylinderMesh.new()
	bowl.top_radius = 0.12
	bowl.bottom_radius = 0.075
	bowl.height = 0.07
	bowl.radial_segments = 16
	_mesh(basket, bowl, iron, Vector3(0, -DROP - 0.16, 0))
	# прутья корзинки
	for i in 8:
		var a := TAU * i / 8.0
		var bar := CylinderMesh.new()
		bar.top_radius = 0.008
		bar.bottom_radius = 0.008
		bar.height = 0.17
		bar.radial_segments = 5
		var p := Vector3(cos(a) * 0.115, -DROP - 0.08, sin(a) * 0.115)
		var mi := _mesh(basket, bar, iron, p)
		mi.rotation = Vector3(sin(a) * 0.12, 0, -cos(a) * 0.12)
	# обручи сверху и посередине
	for r in [[0.12, -DROP, 0.012], [0.118, -DROP - 0.09, 0.009]]:
		var tm := TorusMesh.new()
		tm.inner_radius = r[0] - r[2]
		tm.outer_radius = r[0] + r[2]
		tm.rings = 20
		tm.ring_segments = 6
		_mesh(basket, tm, rust, Vector3(0, r[1], 0))
	# три ножки-завитка снизу
	for i in 3:
		var a := TAU * i / 3.0 + 0.5
		var leg := SphereMesh.new()
		leg.radius = 0.018
		leg.height = 0.036
		_mesh(basket, leg, iron, Vector3(cos(a) * 0.06, -DROP - 0.2, sin(a) * 0.06))
	# цепочки к крючку
	for i in 3:
		var a := TAU * i / 3.0 + 0.5
		var top := Vector3.ZERO
		var bot := Vector3(cos(a) * 0.12, -DROP, sin(a) * 0.12)
		var links := 9
		for j in links:
			var tm := TorusMesh.new()
			tm.inner_radius = 0.007
			tm.outer_radius = 0.016
			tm.rings = 8
			tm.ring_segments = 4
			var pos := top.lerp(bot, (j + 0.5) / links)
			var d := (bot - top).normalized()
			var mi := _mesh(basket, tm, iron, pos)
			mi.basis = Basis(Quaternion(Vector3.UP, d)) * Basis(Vector3.UP, PI * 0.5 * j) * Basis(Vector3.RIGHT, PI * 0.5)
	var hook := TorusMesh.new()
	hook.inner_radius = 0.012
	hook.outer_radius = 0.026
	_mesh(basket, hook, rust, Vector3(0, 0.01, 0), Vector3(PI / 2, 0, 0))
	# деревянная ручка, за неё держат
	var bar := CylinderMesh.new()
	bar.top_radius = 0.017
	bar.bottom_radius = 0.017
	bar.height = 0.2
	bar.radial_segments = 12
	_mesh(basket, bar, _mat(Color(0.45, 0.28, 0.15), 0.8), Vector3(0, 0.01, 0), Vector3(0, 0, PI / 2))
	# угли: горят, когда жаровня зажжена
	coals_mat = _mat(Color(0.08, 0.06, 0.05), 0.9)
	coals_mat.emission_enabled = true
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 9:
		var c := SphereMesh.new()
		c.radius = rng.randf_range(0.03, 0.045)
		c.height = c.radius * 1.4
		c.radial_segments = 8
		c.rings = 4
		var a := rng.randf() * TAU
		var rr := rng.randf_range(0.0, 0.07)
		_mesh(basket, c, coals_mat, Vector3(cos(a) * rr, -DROP - 0.11 + rng.randf() * 0.03, sin(a) * rr))
	# огонь
	flames = GPUParticles3D.new()
	flames.amount = 18
	flames.lifetime = 0.55
	flames.local_coords = false
	flames.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.045
	pm.direction = Vector3.UP
	pm.spread = 12.0
	pm.initial_velocity_min = 0.5
	pm.initial_velocity_max = 0.9
	pm.gravity = Vector3(0, 1.2, 0)
	pm.damping_min = 1.0
	pm.damping_max = 2.0
	var sc := Curve.new()
	sc.add_point(Vector2(0, 0.7))
	sc.add_point(Vector2(0.3, 1.0))
	sc.add_point(Vector2(1, 0.0))
	var sct := CurveTexture.new()
	sct.curve = sc
	pm.scale_curve = sct
	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 0.8, 0.4, 0.55))
	grad.set_color(1, Color(1.0, 0.25, 0.05, 0.0))
	grad.add_point(0.45, Color(1.0, 0.45, 0.1, 0.45))
	var gt := GradientTexture1D.new()
	gt.gradient = grad
	pm.color_ramp = gt
	flames.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.08, 0.11)
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	fm.vertex_color_use_as_albedo = true
	fm.albedo_texture = _soft_dot()
	q.material = fm
	flames.draw_pass_1 = q
	flames.position = Vector3(0, -DROP - 0.09, 0)
	basket.add_child(flames)
	# дымок
	smoke = GPUParticles3D.new()
	smoke.amount = 10
	smoke.lifetime = 2.2
	smoke.local_coords = false
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sm := ParticleProcessMaterial.new()
	sm.direction = Vector3.UP
	sm.spread = 15.0
	sm.initial_velocity_min = 0.35
	sm.initial_velocity_max = 0.6
	sm.gravity = Vector3(0.15, 0.25, 0)
	sm.scale_min = 0.6
	sm.scale_max = 1.0
	var ssc := Curve.new()
	ssc.add_point(Vector2(0, 0.3))
	ssc.add_point(Vector2(1, 1.6))
	var ssct := CurveTexture.new()
	ssct.curve = ssc
	sm.scale_curve = ssct
	var sg := Gradient.new()
	sg.set_color(0, Color(0.5, 0.48, 0.46, 0.35))
	sg.set_color(1, Color(0.6, 0.6, 0.6, 0.0))
	var sgt := GradientTexture1D.new()
	sgt.gradient = sg
	sm.color_ramp = sgt
	smoke.process_material = sm
	var sq := QuadMesh.new()
	sq.size = Vector2(0.18, 0.18)
	var smm := StandardMaterial3D.new()
	smm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	smm.vertex_color_use_as_albedo = true
	smm.albedo_texture = _soft_dot()
	smm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sq.material = smm
	smoke.draw_pass_1 = sq
	smoke.position = Vector3(0, -DROP - 0.02, 0)
	basket.add_child(smoke)
	# свет: тёплый, мерцает
	light = OmniLight3D.new()
	light.light_color = Color(1.0, 0.62, 0.3)
	light.omni_range = 12.0
	light.omni_attenuation = 1.3
	light.shadow_enabled = true
	light.shadow_bias = 0.06
	light.position = Vector3(0, -DROP + 0.12, -0.12)
	basket.add_child(light)

func _soft_dot() -> Texture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	t.width = 64
	t.height = 64
	return t

func setup(tr: Node3D, h: CharacterBody3D) -> void:
	terrain = tr
	_build()
	var timer := BrazierTimer.new()     # отсчёт прямо на жаровне
	add_child(timer)
	timer.setup(self)
	_set_lit(false)
	if h:
		holder = h

func _set_lit(on: bool) -> void:
	lit = on
	flames.emitting = on
	smoke.emitting = on
	light.visible = on
	coals_mat.emission = Color(1.0, 0.35, 0.08) if on else Color(0, 0, 0)
	coals_mat.emission_energy_multiplier = 2.0 if on else 0.0
	coals_mat.albedo_color = Color(0.35, 0.12, 0.05) if on else Color(0.08, 0.06, 0.05)

## Где огонь (для тепла).
func fire_pos() -> Vector3:
	return basket.global_position + Vector3(0, -DROP - 0.1, 0)

## Стоит на земле и до неё можно дотянуться.
func in_reach(h: Node3D) -> bool:
	return holder == null and h.global_position.distance_to(ground_pos) < USE_R

## Поставить на землю перед собой (из руки).
func place(h: CharacterBody3D) -> bool:
	if holder != h:
		return false
	var fwd: Vector3 = (h.model.global_transform.basis * Vector3.FORWARD).normalized()
	var p := h.global_position + fwd * 1.1
	ground_pos = Vector3(p.x, terrain.height_at(p.x, p.z), p.z)
	# стоит на том, что под ногами: земля, мост, лёд озера
	var hit: Dictionary = h._ray_ground(Vector3(p.x, h.global_position.y + 1.2, p.z), Vector3(p.x, h.global_position.y - 2.5, p.z))
	if hit:
		ground_pos = hit.position
	base_y = ground_pos.y
	sink = 0.0
	stuck = 0
	holder = null
	if on_ice():
		toast.emit("Осторожно: на льду огонь протопит лёд! Ставь на снег", h)
		return true
	toast.emit("Жаровня стоит на земле. Возьми топливо (1–4) и нажми E", h)
	return true

## Поднять потухшую жаровню.
func pick_up(h: CharacterBody3D) -> bool:
	if not in_reach(h):
		return false
	if lit:
		toast.emit("Горячо! Сначала погаси (пустая рука + E)", h)
		return false
	if stuck > 0:
		stuck -= 1
		toast.emit("Вмёрзла в лёд! Выруби ледорубом: ещё %d × E" % stuck if stuck > 0 else "Вырубил! Теперь можно поднять", h)
		return false
	sink = 0.0
	holder = h
	swing = Vector2.ZERO
	swing_v = Vector2.ZERO
	last_vel = h.velocity
	toast.emit("Жаровня у тебя", h)
	return true

## Проход завалило, а жаровня осталась внизу: на всю игру она одна, поэтому она снова у героя.
func rescue(h: CharacterBody3D) -> void:
	_set_lit(false)
	burn = 0.0
	fuel_in = 0
	sink = 0.0
	stuck = 0
	holder = h
	last_vel = h.velocity

## Подкинуть порцию топлива; если не горела — загорается.
func feed(h: CharacterBody3D) -> bool:
	if not in_reach(h):
		return false
	if sink >= SINK_MAX or _drowned():
		toast.emit("Не горит: жаровня во льду. Сначала достань её", h)
		return false
	if lit:
		fuel_in += 1
		toast.emit("Подкинул топливо: горит ещё %d с" % int(burn + fuel_in * BURN_TIME), h)
	else:
		if burn <= 0.0:
			burn = BURN_TIME
		else:
			fuel_in += 1
		_set_lit(true)
		toast.emit("Жаровня горит: тепло и свет", h)
	return true

func put_out(h: CharacterBody3D) -> void:
	_set_lit(false)
	toast.emit("Жаровня погашена. Угли и запас топлива остались", h)

## Ночёвка: прожечь sec секунд разом. Когда порция кончается, спящий подкидывает
## топливо из своего инвентаря (surv). Возвращает, сколько секунд реально горело.
func consume(sec: float, surv: Node) -> float:
	if not lit:
		return 0.0
	var done := 0.0
	while sec > 0.0:
		var take := minf(sec, burn)
		burn -= take
		sec -= take
		done += take
		if burn <= 0.0:
			if fuel_in > 0:
				fuel_in -= 1
				burn = BURN_TIME
			elif surv and surv.take_fuel():
				burn = BURN_TIME
			else:
				burn = 0.0
				_set_lit(false)
				break
	return done

## Сколько ещё будет гореть со всем запасом.
func time_left() -> float:
	return burn + fuel_in * BURN_TIME

## Греет ли жаровня того, кто стоит в этой точке.
func heats(pos: Vector3) -> bool:
	return lit and pos.distance_to(fire_pos()) < HEAT_R

## Стоит на голом льду или на льду озера.
func on_ice() -> bool:
	if holder != null or terrain == null or not terrain.in_kingdom(ground_pos.x, ground_pos.z):
		return false
	if terrain.in_lake(ground_pos.x, ground_pos.z):
		return true
	return terrain.ice_k(ground_pos.x, ground_pos.z) > 0.5 and absf(base_y - terrain.height_at(ground_pos.x, ground_pos.z)) < 0.4

func _drowned() -> bool:
	if holder != null or terrain == null:
		return false
	var L = terrain.lake_at(ground_pos.x, ground_pos.z)
	return L != null and ground_pos.y < L[0].y - 0.6

## Огонь плавит лёд: жаровня уходит вниз, на озере — проваливается под лёд.
func _melt(delta: float) -> void:
	if not on_ice() or _drowned():
		return
	var L = terrain.lake_at(ground_pos.x, ground_pos.z)
	var was := sink
	sink += (SINK_MAX / LAKE_S if L != null else SINK_SPEED) * delta
	if was < SINK_MAX * 0.4 and sink >= SINK_MAX * 0.4:
		toast.emit("Лёд под жаровней тает! Погаси и убери её", null)
	ground_pos.y = base_y - sink * (0.3 if L != null else 0.8)
	if sink < SINK_MAX:
		return
	_set_lit(false)
	burn = 0.0
	if L != null:
		if kingdom and is_instance_valid(kingdom):
			kingdom.break_ice(ground_pos, 1.8)
		ground_pos.y = L[0].y - terrain.LAKE_DEPTH + 0.1
		fuel_in = 0
		toast.emit("Жаровня ушла под лёд! Достать можно только из воды", null)
	else:
		stuck = 4
		toast.emit("Жаровня протопила лёд, погасла и вмёрзла", null)

func _puddle() -> void:
	if puddle == null:
		puddle = MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 1.0
		c.bottom_radius = 1.0
		c.height = 0.02
		puddle.mesh = c
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.05, 0.20, 0.32)
		m.roughness = 0.05
		puddle.material_override = m
		add_child(puddle)
	puddle.visible = holder == null and sink > 0.01 and not _drowned()
	if puddle.visible:
		var r := lerpf(0.2, 0.75, clampf(sink / SINK_MAX, 0.0, 1.0))
		puddle.global_transform = Transform3D(Basis.from_scale(Vector3(r, 1, r)), Vector3(ground_pos.x, base_y + 0.02, ground_pos.z))

func _physics_process(delta: float) -> void:
	if sink > 0.0 or puddle:
		_puddle()
	if not lit:
		return
	_melt(delta)
	burn -= delta
	if burn <= 0.0:
		if fuel_in > 0:
			fuel_in -= 1
			burn = BURN_TIME
		else:
			burn = 0.0
			_set_lit(false)
			toast.emit("Жаровня погасла: кончилось топливо", null)

func _process(delta: float) -> void:
	flicker_t += delta
	if lit:
		var f := 0.78 + sin(flicker_t * 13.0) * 0.08 + sin(flicker_t * 31.0 + 1.3) * 0.06 + randf() * 0.06
		light.light_energy = 1.25 * f
		coals_mat.emission_energy_multiplier = 0.9 + f * 0.6
	if holder == null:
		# стоит на земле на ножках
		pivot.visible = true
		pivot.global_transform = Transform3D(Basis(), ground_pos + Vector3(0, DROP + 0.22, 0))
		return
	var hero := holder
	# в инвентаре, но не в руках — не видно
	pivot.visible = hero.holding and hero.hold_item == "brazier"
	if not pivot.visible:
		swing = Vector2.ZERO
		swing_v = Vector2.ZERO
		last_vel = hero.velocity
		return
	# держит за ручку в кулаке, корзинка качается на цепочках
	var hook: Vector3 = hero.hold_xf.origin - Vector3(0, 0.01, 0)
	var fwd: Vector3 = (hero.model.global_transform.basis * Vector3.FORWARD).normalized()
	var right := fwd.cross(Vector3.UP).normalized()
	# раскачка: корзинка отстаёт при разгоне и раскачивается на шагах
	var v: Vector3 = hero.velocity
	var acc := (v - last_vel) / maxf(delta, 0.001)
	last_vel = v
	var push := Vector2(acc.dot(fwd), acc.dot(right)) * 0.012
	push += Vector2(0, sin(hero.walk_t) * 0.05) * clampf(Vector2(v.x, v.z).length() / hero.WALK, 0.0, 1.3)
	swing_v += (-swing * 38.0 - push * 30.0) * delta
	swing_v *= exp(-2.2 * delta)
	swing += swing_v * delta
	swing = swing.clamp(Vector2(-0.7, -0.7), Vector2(0.7, 0.7))
	pivot.global_transform = Transform3D(Basis(Vector3.UP, hero.model.rotation.y) * Basis(Vector3.RIGHT, -swing.x) * Basis(Vector3.BACK, swing.y), hook)
