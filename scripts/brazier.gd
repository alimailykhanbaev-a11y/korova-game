extends Node3D
## Жаровня — одна на всю игру, это предмет. Пока её несут, она лежит в ячейке инвентаря:
## выбрана — герой держит её в руках за кольцо, не выбрана — её не видно. Гореть может только на земле:
##   жаровня в руке + правая кнопка — поставить туда, куда смотришь; Q — бросить (scripts/thrown.gd);
##   топливо в руке + правая кнопка у жаровни — подкинуть (и зажечь);
##   кто нёс, погиб — лежит там же; группа ушла в новую локацию без неё — ждёт там в лагере;
##   что угодно другое + правая кнопка у жаровни — погасить горящую; E — поднять потухшую.
## Греет всех, кто стоит рядом. Топливо подкидывать может любой игрок.

signal toast(text: String, who: Node3D)

const Look := preload("res://scripts/items_look.gd")
const BrazierTimer := preload("res://scripts/brazier_timer.gd")
const BURN_TIME := 45.0        # сколько секунд горит одна порция топлива
const HEAT := 5.0              # тепла в секунду тем, кто рядом
const HEAT_R := 5.0            # на каком расстоянии греет
const USE_R := 2.4             # откуда можно дотянуться

var terrain: Node3D
var holder: CharacterBody3D    # кто несёт; null — стоит на земле
var ground_pos := Vector3.ZERO
var lit := false
var flying := false             # брошена и ещё летит
var burn := 0.0                # сколько ещё горит текущая порция
var fuel_in := 0               # сколько порций подкинуто про запас
var ember := false             # внутри негаснущий уголёк: горит без дров, пока его не достанут
var ember_aura: Node3D
const _light_c := Color(1.0, 0.62, 0.3)

var swing := Vector2.ZERO      # раскачка на цепочках (вперёд-назад, вбок)
var swing_v := Vector2.ZERO
var last_vel := Vector3.ZERO
var flicker_t := 0.0
var kingdom: Node3D            # Царство льда (когда открыто): огонь плавит лёд
var sink := 0.0                # на сколько протопилась в лёд
var stuck := 0                 # вмёрзла: сколько раз ещё стукнуть ледорубом
var base_y := 0.0
var puddle: Decal             # талая вода: пятно ложится на лёд по его форме (20.12.2026 — был плоский диск, висел над неровным льдом)
var lake_pud: MeshInstance3D   # то же на ровном прозрачном льду озера
static var _pud_tex: Array = []   # [albedo, normal, orm] — рисуются один раз на все жаровни
const SINK_MAX := 0.5
const SINK_SPEED := 0.014      # метров в секунду
const LAKE_S := 14.0           # столько горит на озере, пока лёд не проломится

var pivot: Node3D              # точка подвеса (крючок на дужке ведра)
var basket: Node3D
var pot_mat: ShaderMaterial
var fire: MeshInstance3D       # мультяшное пламя
var light: OmniLight3D
var flames: GPUParticles3D
var smoke: GPUParticles3D
var coals_mat: StandardMaterial3D
const DROP := 0.24             # длина цепочек

func _build() -> void:
	pivot = Node3D.new()
	add_child(pivot)
	basket = Node3D.new()
	pivot.add_child(basket)
	var look: Dictionary = Look.brazier(basket, DROP)
	pot_mat = look.pot
	coals_mat = look.coals
	fire = Look.flame()
	fire.position = Vector3(0, -DROP - 0.055, 0)
	basket.add_child(fire)
	# искорки
	flames = GPUParticles3D.new()
	flames.amount = 7
	flames.lifetime = 0.9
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
	grad.set_color(0, Color(1.0, 0.85, 0.4, 1.0))
	grad.set_color(1, Color(1.0, 0.25, 0.05, 0.0))
	grad.add_point(0.45, Color(1.0, 0.5, 0.1, 0.9))
	var gt := GradientTexture1D.new()
	gt.gradient = grad
	pm.color_ramp = gt
	flames.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.026, 0.026)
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
	light.light_cull_mask = 0xFFFFF & ~16     # сам котелок светится изнутри (items_look.gd)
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
	fire.visible = on
	pot_mat.set_shader_parameter("heat", 1.0 if on else 0.0)
	smoke.emitting = on
	light.visible = on
	coals_mat.emission = Color(1.0, 0.35, 0.08) if on else Color(0, 0, 0)
	coals_mat.emission_energy_multiplier = 2.0 if on else 0.0
	coals_mat.albedo_color = Color(0.35, 0.12, 0.05) if on else Color(0.16, 0.14, 0.16)

## Где огонь (для тепла).
func fire_pos() -> Vector3:
	return basket.global_position + Vector3(0, -DROP - 0.1, 0)

## Стоит на земле и до неё можно дотянуться.
func in_reach(h: Node3D) -> bool:
	return holder == null and not flying and h.global_position.distance_to(ground_pos) < USE_R

## Поставить из руки: туда, куда смотрит прицел, если там рядом ровно, иначе перед собой.
const PLACE_R := 3.0
func place(h: CharacterBody3D, at := Vector3.INF, n := Vector3.UP) -> bool:
	if holder != h:
		return false
	if at != Vector3.INF and n.y > 0.75 and h.global_position.distance_to(at) < PLACE_R:
		landed(at)
		return true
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
	toast.emit("Жаровня стоит на земле. Возьми топливо в руку и нажми " + preload("res://scripts/keys.gd").name("use"), h)
	return true

## Бросили: летит (двигает её scripts/thrown.gd).
func launch(h: CharacterBody3D) -> bool:
	if holder != h:
		return false
	holder = null
	flying = true
	ground_pos = h.toss_from() - Vector3(0, DROP + 0.22, 0)
	if h._ray_ground(h.rig.global_position, ground_pos):
		ground_pos = h.rig.global_position
	return true

## Встала на землю в этой точке.
func landed(at: Vector3) -> void:
	flying = false
	holder = null
	ground_pos = at
	base_y = at.y
	sink = 0.0
	stuck = 0

## Поднять потухшую жаровню.
func pick_up(h: CharacterBody3D) -> bool:
	if not in_reach(h):
		return false
	if lit:
		toast.emit(("Горячо! Сначала достань уголёк (%s)" if ember else "Горячо! Сначала погаси (%s)") % preload("res://scripts/keys.gd").name("use"), h)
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

## Сразу в руки (продолжили игру; проверки).
func give(h: CharacterBody3D) -> void:
	_set_lit(false)
	flying = false
	sink = 0.0
	stuck = 0
	holder = h
	last_vel = h.velocity

## Проход завалило, а жаровня осталась внизу: на всю игру она одна, поэтому ждёт в лагере новой локации.
func to_camp(at: Vector3) -> void:
	_set_lit(false)
	burn = 0.0
	fuel_in = 0
	landed(at)
	if ember:
		_set_lit(true)         # уголёк остался внутри — горит и в новом лагере

## Тот, кто её нёс, погиб: падает на землю прямо под ним (в трещине — на дно).
func drop_at(h: CharacterBody3D) -> void:
	if holder != h:
		return
	var p := h.global_position
	var hit: Dictionary = h._ray_ground(p + Vector3(0, 0.6, 0), p - Vector3(0, 400.0, 0))
	landed(hit.position if hit else Vector3(p.x, terrain.height_at(p.x, p.z), p.z))

## Подкинуть топливо (n порций: сухие дрова — 2); если не горела — загорается.
func feed(h: CharacterBody3D, n := 1) -> bool:
	if not in_reach(h):
		return false
	if sink >= SINK_MAX or _drowned():
		toast.emit("Не горит: жаровня во льду. Сначала достань её", h)
		return false
	if lit:
		fuel_in += n
		toast.emit("Подкинул топливо: горит ещё %d с" % int(burn + fuel_in * BURN_TIME), h)
	else:
		fuel_in += n
		if burn <= 0.0:
			burn = BURN_TIME
			fuel_in -= 1
		_set_lit(true)
		toast.emit("Жаровня горит: тепло и свет", h)
	return true

func put_out(h: CharacterBody3D) -> void:
	_set_lit(false)
	toast.emit("Жаровня погашена. Угли и запас топлива остались", h)

## Положить негаснущий уголёк: жаровня загорается и горит без дров.
func put_ember(h: CharacterBody3D) -> bool:
	if not in_reach(h) or ember:
		return false
	if sink >= SINK_MAX or _drowned():
		toast.emit("Не горит: жаровня во льду. Сначала достань её", h)
		return false
	_show_ember(true)
	_set_lit(true)
	toast.emit("Уголёк в жаровне: горит без дров, сколько угодно", h)
	return true

## Достать уголёк обратно. Остался запас топлива — догорает его, нет — гаснет.
func take_ember(h: CharacterBody3D) -> bool:
	if not in_reach(h) or not ember:
		return false
	_show_ember(false)
	if burn <= 0.0 and fuel_in > 0:
		fuel_in -= 1
		burn = BURN_TIME
	if burn <= 0.0:
		_set_lit(false)
	toast.emit("Достал уголёк", h)
	return true

## Уголёк внутри: огонь с фиолетовыми искрами и сиянием над жаровней.
func _show_ember(on: bool) -> void:
	ember = on
	light.light_color = Color(1.0, 0.62, 0.55) if on else _light_c
	if on and ember_aura == null:
		ember_aura = preload("res://scripts/magic_look.gd").aura(0.8, false)
		basket.add_child(ember_aura)
		ember_aura.position.y = -0.1
	if ember_aura:
		ember_aura.visible = on

## Ночёвка: прожечь sec секунд разом. Когда порция кончается, спящий подкидывает
## топливо из своего инвентаря (surv). Возвращает, сколько секунд реально горело.
func consume(sec: float, surv: Node) -> float:
	if not lit:
		return 0.0
	if ember:
		return sec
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
			else:
				var got: int = surv.take_fuel() if surv else 0
				if got > 0:
					burn = BURN_TIME
					fuel_in += got - 1
					continue
				burn = 0.0
				_set_lit(false)
				break
	return done

## Сколько ещё будет гореть со всем запасом.
func time_left() -> float:
	return INF if ember else burn + fuel_in * BURN_TIME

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

## Талая вода вокруг жаровни на льду (20.12.2026; был плоский диск, на неровном льду висел в воздухе).
## Голый лёд (рельеф): Decal проецируется сверху — на изгибе и склоне пятно повторяет поверхность.
## Лёд озера прозрачный, на него Decal не ложится, зато он ровный: там плоская вода ровно на его высоте.
## Вертикальные бока (ножки жаровни, ноги героя) не мокнут (normal_fade).
func _puddle() -> void:
	var L = terrain.lake_at(ground_pos.x, ground_pos.z) if terrain else null
	if puddle == null:
		if _pud_tex.is_empty():
			_pud_tex = _puddle_textures()
		puddle = Decal.new()
		puddle.texture_albedo = _pud_tex[0]
		puddle.texture_normal = _pud_tex[1]
		puddle.texture_orm = _pud_tex[2]
		puddle.normal_fade = 0.6
		puddle.upper_fade = 0.1
		puddle.lower_fade = 0.3
		puddle.distance_fade_enabled = true
		puddle.distance_fade_begin = 45.0
		puddle.distance_fade_length = 15.0
		puddle.rotation.y = randf() * TAU
		add_child(puddle)
		lake_pud = MeshInstance3D.new()
		var q := PlaneMesh.new()
		q.size = Vector2(2, 2)
		lake_pud.mesh = q
		var m := StandardMaterial3D.new()
		m.albedo_texture = _pud_tex[0]
		m.normal_enabled = true
		m.normal_texture = _pud_tex[1]
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.roughness = 0.04
		m.metallic_specular = 0.8
		m.cast_shadow = false
		lake_pud.material_override = m
		lake_pud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lake_pud.rotation.y = puddle.rotation.y
		add_child(lake_pud)
	var show := holder == null and sink > 0.01 and not _drowned()
	puddle.visible = show and L == null
	lake_pud.visible = show and L != null
	if not show:
		return
	var k := clampf(sink / SINK_MAX, 0.0, 1.0)
	var r := lerpf(0.4, 1.0, sqrt(k))
	if L != null:
		lake_pud.global_transform = Transform3D(Basis(Vector3.UP, lake_pud.rotation.y).scaled(Vector3(r, 1, r)), Vector3(ground_pos.x, L[0].y + 0.02, ground_pos.z))
		(lake_pud.material_override as StandardMaterial3D).albedo_color = Color(0.75, 0.85, 0.9, lerpf(0.8, 1.0, k))
		return
	# коробка проекции: выше льда с запасом (на изгибе край пятна выше жаровни) и вниз до ямы, куда ушла жаровня
	puddle.size = Vector3(r * 2.0, 1.4 + sink, r * 2.0)
	var top := base_y + 0.7
	puddle.global_position = Vector3(ground_pos.x, top - puddle.size.y * 0.5, ground_pos.z)
	puddle.albedo_mix = 1.0
	puddle.modulate = Color(1, 1, 1, lerpf(0.6, 1.0, k))

static func _puddle_textures() -> Array:
	const N := 256
	var edge := FastNoiseLite.new()
	edge.seed = 7
	edge.frequency = 1.6
	var rip := FastNoiseLite.new()
	rip.seed = 31
	rip.frequency = 2.5
	var alb := Image.create(N, N, false, Image.FORMAT_RGBA8)
	var orm := Image.create(N, N, false, Image.FORMAT_RGBA8)
	var hgt := PackedFloat32Array()
	hgt.resize(N * N)
	for y in N:
		for x in N:
			var u := (x + 0.5) / N * 2.0 - 1.0
			var v := (y + 0.5) / N * 2.0 - 1.0
			var d := Vector2(u, v).length()
			var ang := atan2(v, u)
			# рваный край: радиус гуляет по шуму (по кругу без шва)
			var rr := 0.8 + 0.13 * edge.get_noise_2d(cos(ang) * 0.6, sin(ang) * 0.6)
			var wet := 1.0 - smoothstep(rr - 0.07, rr, d)        # вода: край мягкий, но чёткий
			var deep := 1.0 - smoothstep(0.0, rr * 0.85, d)      # середина — глубже, темнее
			var rim := (smoothstep(rr - 0.16, rr - 0.04, d) - smoothstep(rr - 0.03, rr + 0.04, d)) * 0.8  # светлая кромка подтаявшего льда
			var c := Color(0.16, 0.36, 0.48).lerp(Color(0.07, 0.21, 0.31), deep)
			c = c.lerp(Color(0.80, 0.92, 0.97), clampf(rim, 0.0, 1.0) * 0.6)
			c.a = clampf(wet * lerpf(0.92, 1.0, deep) + rim * 0.5, 0.0, 1.0)
			alb.set_pixel(x, y, c)
			# ORM: затенение 1, шероховатость — вода гладкая (кромка чуть матовее), металл 0
			orm.set_pixel(x, y, Color(1.0, lerpf(0.02, 0.35, clampf(rim, 0.0, 1.0)), 0.0, maxf(wet, rim)))
			hgt[y * N + x] = rip.get_noise_2d(u * 3.0, v * 3.0) * deep * 0.25 + clampf(rim, 0.0, 1.0) * 0.5
	var nrm := Image.create(N, N, false, Image.FORMAT_RGBA8)
	for y in N:
		for x in N:
			var dx := hgt[y * N + mini(x + 1, N - 1)] - hgt[y * N + maxi(x - 1, 0)]
			var dy := hgt[mini(y + 1, N - 1) * N + x] - hgt[maxi(y - 1, 0) * N + x]
			var n := Vector3(-dx * 3.8, -dy * 3.8, 1.0).normalized()
			nrm.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5, alb.get_pixel(x, y).a))
	for im: Image in [alb, nrm, orm]:
		im.generate_mipmaps()
	return [ImageTexture.create_from_image(alb), ImageTexture.create_from_image(nrm), ImageTexture.create_from_image(orm)]

func _physics_process(delta: float) -> void:
	if holder != null:
		_hold(delta, true)
	if sink > 0.0 or puddle:
		_puddle()
	if not lit:
		return
	_melt(delta)
	if ember:
		return                 # уголёк: топливо не тратится
	burn -= delta
	if burn <= 0.0:
		if fuel_in > 0:
			fuel_in -= 1
			burn = BURN_TIME
		else:
			burn = 0.0
			_set_lit(false)
			toast.emit("Жаровня погасла: кончилось топливо", null)

func _ready_prio() -> void:
	process_priority = 100
	process_physics_priority = 100

func _process(delta: float) -> void:
	if process_priority != 100:
		_ready_prio()
	if holder != null:
		_hold(delta, false)
	flicker_t += delta
	if lit:
		var f := 0.78 + sin(flicker_t * 13.0) * 0.08 + sin(flicker_t * 31.0 + 1.3) * 0.06 + randf() * 0.06
		light.light_energy = 1.25 * f
		coals_mat.emission_energy_multiplier = 0.9 + f * 0.6
		pot_mat.set_shader_parameter("heat", f * 1.2)
	if holder == null:
		# стоит на земле на ножках
		pivot.visible = true
		pivot.global_transform = Transform3D(Basis(), ground_pos + Vector3(0, DROP + 0.22, 0))
		return
	return

## Жаровня в руке: считаем в физическом кадре после героя (priority 100) — рука уже на месте, корзинка не отстаёт.
func _hold(delta: float, sim: bool) -> void:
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
	if sim:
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
