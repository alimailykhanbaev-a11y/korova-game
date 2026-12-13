extends Node3D
## Два связанных портала (11.12.2026): объёмный пад-излучатель в зале пещеры в горе (портал 0)
## и пад на палубе большого обломка летающей тарелки в подземной ледяной пещере у первой стены (портал 1).
## Встал на круг — портал «просыпается» (≈1.3 с: разгорается неон, раскручиваются кольца, столб света, звук), потом вспышка и телепорт.
## Сошёл раньше — плавно гаснет. В покое — выключенное устройство (тёмный металл, еле мерцают пазы).
## Места считает terrain._plan_portals() по зерну — у всех игроков одинаково. Работают, пока все в «Подножии».
## Телепортируется только свой герой (друзьям уходит событие «portal»: у них «вжух» и вспышка; светится и от чужих героев). Рисуются только вблизи; меши строятся заранее в фоновом потоке (без рывка).

const SHOW_R := 110.0          # ближе — строим вид
const HIDE_R := 150.0
const CHARGE_T := 1.3          # сколько секунд нужно стоять на круге
const SND := preload("res://assets/sounds/portal_whoosh.ogg")
const SH := preload("res://scripts/portal.gdshader")
const BEAM_SH := preload("res://scripts/portal_beam.gdshader")
const DOME_SH := preload("res://scripts/portal_dome.gdshader")
const HULL_SH := preload("res://scripts/ship_hull.gdshader")
const GLASS_SH := preload("res://scripts/ship_glass.gdshader")
const ICE_SH := preload("res://scripts/ice_cheap.gdshader")
const Ship := preload("res://scripts/ship_wreck.gd")
const PAD_SCALE := [1.8, 1.0]  # размер пада у порталов 0 и 1
const ARRIVE := [0.0, 0.0]     # на сколько метров перед падом выходит герой (0 — прямо в центр пада, 13.12.2026)

var main: Node3D
var terrain: Node3D
var views := [null, null]      # вид каждого портала (Node3D) или null
var dead := false
var busy := false
var cool := 0.0
var stay := -1                 # на этот пад героя только что выкинуло: не заряжается, пока не сойдёт
var stay_net := {}             # друзья, которых только что выкинуло на пад: id → [пад, время]; их пад не светится, пока не сойдут
var charge := [0.0, 0.0]       # заряд 0..1, пока герой стоит на круге
var flare := [0.0, 0.0]        # вспышка после телепорта (портал коротко горит и гаснет)
var _scan := 0.0
var _flash: ColorRect
var _t := 0.0
var _hull_mat: ShaderMaterial
var _glass_mat: ShaderMaterial
var _ice_mat: ShaderMaterial
var _field_mat: ShaderMaterial
var _beam_mat: ShaderMaterial
var _dome_mat: ShaderMaterial
var _dot_mat: StandardMaterial3D
var _res := [null, null]       # готовые меши (из фонового потока)
var _task := [-1, -1]

func setup(m: Node3D) -> void:
	main = m
	terrain = m.terrain
	var cl := CanvasLayer.new()
	cl.layer = 80
	add_child(cl)
	_flash = ColorRect.new()
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.color = Color(0.85, 0.8, 1.0, 0.0)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cl.add_child(_flash)
	_hull_mat = ShaderMaterial.new()
	_hull_mat.shader = HULL_SH
	_glass_mat = ShaderMaterial.new()
	_glass_mat.shader = GLASS_SH
	_ice_mat = ShaderMaterial.new()
	_ice_mat.shader = ICE_SH
	_ice_mat.set_shader_parameter("alpha", 0.55)
	_ice_mat.set_shader_parameter("noise_tex", terrain.ground_mat.get_shader_parameter("noise_tex"))
	_field_mat = ShaderMaterial.new()
	_field_mat.shader = SH
	_beam_mat = ShaderMaterial.new()
	_beam_mat.shader = BEAM_SH
	_dome_mat = ShaderMaterial.new()
	_dome_mat.shader = DOME_SH
	_dot_mat = StandardMaterial3D.new()
	_dot_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_dot_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_dot_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_dot_mat.vertex_color_use_as_albedo = true
	_dot_mat.albedo_color = Color(1, 1, 1, 0.9)
	# меши строим заранее в потоке: на подходе к порталу никакого рывка
	for i in 2:
		_task[i] = WorkerThreadPool.add_task(_job.bind(i))
	if Net.active:
		Net.event_in.connect(_on_net)

## Кто-то из друзей телепортировался (i → j): «вжух» в обеих точках, оба портала вспыхивают.
func _on_net(from: int, kind: String, d: Variant) -> void:
	if kind != "portal" or dead or terrain == null or terrain.portals.size() < 2:
		return
	var i := int(d[0])
	var j := int(d[1])
	if i < 0 or i > 1 or j < 0 or j > 1:
		return
	_chime(_pad_pos(i))
	_chime(_pad_pos(j) + face(j) * float(ARRIVE[j]))
	stay_net[from] = [j, _t]
	flare[i] = 1.0
	flare[j] = 1.0
	charge[i] = 0.0

func _pad_pos(i: int) -> Vector3:
	var v: Node3D = views[i]
	if v != null:
		return v.global_position
	var sp: Variant = spot(i)
	return sp if sp != null else terrain.portals[i][0]

func _job(i: int) -> void:
	_res[i] = Ship.new().build(i, i == 1, 8.0, PAD_SCALE[i])

func _meshes(i: int) -> Variant:
	if _res[i] == null:
		return null
	if _task[i] >= 0:
		WorkerThreadPool.wait_for_task_completion(_task[i])
		_task[i] = -1
	return _res[i]

## Место портала на земле (y — настоящая высота; null — земля ещё не готова).
func spot(i: int) -> Variant:
	var p: Vector3 = terrain.portals[i][0]
	var cave: Node3D = main.caves[i] if i < main.caves.size() else null
	if cave == null or not is_instance_valid(cave):
		return null
	var q: Vector2 = terrain.cave_local(p.x, p.z, i)
	return cave.point(q.x, q.y)

func face(i: int) -> Vector3:
	var f: Vector2 = terrain.portals[i][1]
	return Vector3(f.x, 0, f.y)

func _process(delta: float) -> void:
	if dead or terrain == null or terrain.portals.size() < 2:
		return
	if main.locations.current != 0:
		_collapse()
		return
	_t += delta
	cool = maxf(0.0, cool - delta)
	var hero: CharacterBody3D = main.hero
	_scan -= delta
	if _scan <= 0.0:
		_scan = 0.4
		for i in 2:
			var c: Vector3 = terrain.portals[i][0]
			var d := Vector2(hero.global_position.x - c.x, hero.global_position.z - c.z).length()
			if views[i] == null and d < SHOW_R:
				var sp: Variant = spot(i)
				if sp != null and _meshes(i) != null:
					views[i] = _build(i, sp)
			elif views[i] != null and d > HIDE_R:
				views[i].queue_free()
				views[i] = null
	# кто на круге
	var on_i := -1
	var can: bool = not (busy or cool > 0.0 or hero.puppet or hero.dead or hero.downed or hero.flying or hero.knock_t > 0.0 or not hero.controls_enabled or hero.carried_by != 0)
	for i in 2:
		if views[i] == null:
			continue
		var d := hero.global_position - (views[i] as Node3D).global_position
		var inside: bool = Vector2(d.x, d.z).length() < 1.2 * PAD_SCALE[i] and absf(d.y) < 2.5
		if i == stay and not inside and not busy:
			stay = -1
		if inside and can and i != stay:
			on_i = i
	# чужие герои на круге: портал светится и для них (сами они телепортируются у себя)
	var other := [false, false]
	if main.netgame != null:
		for id: int in main.netgame.puppets:
			var pp: CharacterBody3D = main.netgame.puppets[id]
			if not is_instance_valid(pp) or not pp.visible:
				continue
			for i in 2:
				if views[i] == null:
					continue
				var dp := pp.global_position - (views[i] as Node3D).global_position
				var inside: bool = Vector2(dp.x, dp.z).length() < 1.2 * PAD_SCALE[i] and absf(dp.y) < 2.5
				if stay_net.has(id) and int(stay_net[id][0]) == i:
					# только что прилетел сюда: молчим, пока не сойдёт (первые 2 с позиция могла ещё не дойти)
					if not inside and _t - float(stay_net[id][1]) > 2.0:
						stay_net.erase(id)
					continue
				if inside:
					other[i] = true
	for i in 2:
		if views[i] == null:
			continue
		if busy and charge[i] >= 1.0:
			pass
		elif i == on_i or other[i]:
			charge[i] = minf(1.0, charge[i] + delta / CHARGE_T)
		else:
			charge[i] = maxf(0.0, charge[i] - delta / 0.7)
		flare[i] = maxf(0.0, flare[i] - delta / 1.4)
		_animate(views[i], i, delta, i == on_i or other[i])
	if on_i >= 0 and charge[on_i] >= 1.0:
		_go(on_i)

## Позади стена: пара гаснет и больше не нужна.
func _collapse() -> void:
	dead = true
	for i in 2:
		var v: Node3D = views[i]
		views[i] = null
		if v != null:
			var tw := v.create_tween()
			tw.tween_property(v, "scale", Vector3.ONE * 0.01, 0.5).set_ease(Tween.EASE_IN)
			tw.tween_callback(v.queue_free)
	print("порталы: погасли (все прошли стену)")

func _go(i: int) -> void:
	busy = true
	var hero: CharacterBody3D = main.hero
	var j := 1 - i
	var tw := create_tween()
	tw.tween_property(_flash, "color:a", 1.0, 0.22)
	await tw.finished
	var p: Vector3 = terrain.portals[j][0]
	var f := face(j)
	var dest: Vector3 = p + f * float(ARRIVE[j])
	main.locations.load_around(Vector3(dest.x, p.y, dest.z), 60.0)
	if main.locations.current != 0:
		busy = false
		return
	# подземная пещера: ждём, пока под ногами появится пол (тёмный экран всё прикрывает)
	var tries := 0
	while (spot(j) == null or not terrain.ready_at(dest.x, dest.z)) and tries < 200:
		await get_tree().create_timer(0.05).timeout
		tries += 1
	var sp: Variant = spot(j)
	var g: Vector3 = sp if sp != null else p
	if float(ARRIVE[j]) <= 0.0:
		# прямо на пад: по центру, чуть выше палубы. Пад строим заранее, иначе он появится в герое и вытолкнет его вбок
		if views[j] == null and sp != null and _meshes(j) != null:
			views[j] = _build(j, sp)
		var m: Variant = _meshes(j)
		var deck: float = m.deck if m is Dictionary and m.has("deck") else 0.0
		hero.global_position = Vector3(g.x, g.y + deck + 0.4, g.z)
		stay = j
	else:
		hero.global_position = Vector3(dest.x, g.y + 0.3, dest.z)
	hero.velocity = Vector3.ZERO
	hero.cam_yaw = atan2(-f.x, -f.z)
	_chime(hero.global_position)
	if Net.active:
		Net.send_event("portal", [i, j])
	charge = [0.0, 0.0]
	flare[i] = 1.0
	flare[j] = 1.0
	cool = 1.5
	_scan = 0.0
	await get_tree().create_timer(0.12).timeout
	var tw2 := create_tween()
	tw2.tween_property(_flash, "color:a", 0.0, 0.5)
	busy = false

func _chime(at: Vector3) -> void:
	var a := AudioStreamPlayer3D.new()
	a.stream = SND
	a.volume_db = 0.0
	a.max_distance = 70.0
	add_child(a)
	a.global_position = at
	a.finished.connect(a.queue_free)
	a.play()

# ---------------- вид ----------------

func _build(i: int, g: Vector3) -> Node3D:
	var root := Node3D.new()
	add_child(root)
	root.global_position = g
	var f := face(i)
	root.global_transform = Transform3D(Basis.looking_at(-f, Vector3.UP), g)
	var m: Dictionary = _meshes(i)
	var ps: float = m.ps
	var cut: float = m.cut
	var pad := MeshInstance3D.new()
	pad.name = "pad"
	pad.mesh = m.pad
	pad.material_override = _hull_mat
	pad.position.z = cut
	pad.set_instance_shader_parameter("glow", 0.03)
	root.add_child(pad)
	if m.ship:
		var hull := MeshInstance3D.new()
		hull.mesh = m.hull
		hull.material_override = _hull_mat
		hull.position.z = cut
		hull.set_instance_shader_parameter("glow", 1.0)
		root.add_child(hull)
		var gl := MeshInstance3D.new()
		gl.mesh = m.glass
		gl.material_override = _glass_mat
		gl.position.z = cut
		gl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(gl)
		var ic := MeshInstance3D.new()
		ic.mesh = m.ice
		ic.material_override = _ice_mat
		ic.position.z = cut
		ic.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(ic)
	var body := StaticBody3D.new()
	body.set_meta("stone", true)
	var cs := CollisionShape3D.new()
	cs.shape = m.shape
	body.add_child(cs)
	body.position.z = cut
	root.add_child(body)
	var by: float = (m.deck if m.has("deck") else 0.0)
	# энергополе на площадке
	var field := MeshInstance3D.new()
	field.name = "field"
	var qm := QuadMesh.new()
	qm.size = Vector2(2.7, 2.7) * ps
	field.mesh = qm
	field.material_override = _field_mat
	field.rotation.x = -PI * 0.5
	field.position = Vector3(0, by + 0.31 * ps, 0)
	field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	field.visible = false
	root.add_child(field)
	# столб света
	var col := MeshInstance3D.new()
	col.name = "column"
	var cm := CylinderMesh.new()
	cm.top_radius = 1.0 * ps
	cm.bottom_radius = 1.3 * ps
	cm.height = 3.4 * ps
	cm.radial_segments = 24
	cm.rings = 1
	cm.cap_top = false
	cm.cap_bottom = false
	col.mesh = cm
	col.material_override = _beam_mat
	col.position = Vector3(0, by + 0.32 * ps + 1.7 * ps, 0)
	col.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	col.visible = false
	root.add_child(col)
	# линза света над кругом
	var dome := MeshInstance3D.new()
	dome.name = "dome"
	var sm := SphereMesh.new()
	sm.radius = 1.5 * ps
	sm.height = 1.5 * ps
	sm.is_hemisphere = true
	sm.radial_segments = 24
	sm.rings = 8
	dome.mesh = sm
	dome.material_override = _dome_mat
	dome.position = Vector3(0, by + 0.32 * ps, 0)
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dome.visible = false
	root.add_child(dome)
	# парящие кольца-эмиттеры (материал свой у каждого вида: разгораются отдельно)
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(0.13, 0.12, 0.16)
	rm.metallic = 0.7
	rm.roughness = 0.4
	rm.emission_enabled = true
	rm.emission = Color(0.8, 0.45, 1.0)
	rm.emission_energy_multiplier = 0.0
	root.set_meta("ring_mat", rm)
	for k in 2:
		var ring := MeshInstance3D.new()
		ring.name = "ring%d" % k
		var tm := TorusMesh.new()
		var rr := (1.45 if k == 0 else 1.0) * ps
		tm.inner_radius = rr - 0.07 * ps
		tm.outer_radius = rr + 0.07 * ps
		tm.rings = 40
		tm.ring_segments = 8
		ring.mesh = tm
		ring.material_override = rm
		ring.position = Vector3(0, by + (1.7 if k == 0 else 2.6) * ps, 0)
		ring.rotation.x = deg_to_rad(6.0 if k == 0 else -8.0)
		for b in 3:
			var bead := MeshInstance3D.new()
			var bm := SphereMesh.new()
			bm.radius = 0.13 * ps
			bm.height = 0.26 * ps
			bm.radial_segments = 8
			bm.rings = 4
			bead.mesh = bm
			bead.material_override = rm
			var an := TAU * b / 3.0
			bead.position = Vector3(cos(an) * rr, 0, sin(an) * rr)
			bead.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ring.add_child(bead)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(ring)
	# частицы по спирали
	var pc := CPUParticles3D.new()
	pc.name = "sparks"
	pc.amount = 48
	pc.lifetime = 2.6
	pc.local_coords = true
	pc.emitting = false
	pc.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	pc.emission_ring_axis = Vector3(0, 1, 0)
	pc.emission_ring_radius = 1.2 * ps
	pc.emission_ring_inner_radius = 0.8 * ps
	pc.emission_ring_height = 0.1
	pc.direction = Vector3(0, 1, 0)
	pc.spread = 4.0
	pc.gravity = Vector3.ZERO
	pc.initial_velocity_min = 0.8 * ps
	pc.initial_velocity_max = 1.4 * ps
	pc.orbit_velocity_min = 0.35
	pc.orbit_velocity_max = 0.6
	pc.radial_accel_min = -0.25
	pc.radial_accel_max = -0.1
	pc.scale_amount_min = 0.04 * ps
	pc.scale_amount_max = 0.1 * ps
	var qd := QuadMesh.new()
	qd.size = Vector2(1, 1)
	qd.material = _dot_mat
	pc.mesh = qd
	var gr := Gradient.new()
	gr.colors = PackedColorArray([Color(0.9, 0.6, 1.0, 0.0), Color(0.95, 0.75, 1.0, 1.0), Color(0.6, 0.25, 1.0, 0.0)])
	gr.offsets = PackedFloat32Array([0.0, 0.15, 1.0])
	pc.color_ramp = gr
	pc.position = Vector3(0, by + 0.4 * ps, 0)
	root.add_child(pc)
	# свет (включается только при разгоне)
	var lt := OmniLight3D.new()
	lt.name = "light"
	lt.light_color = Color(0.8, 0.55, 1.0)
	lt.light_energy = 0.0
	lt.omni_range = 8.0 * ps
	lt.shadow_enabled = false
	lt.position = Vector3(0, by + 1.6 * ps, 0)
	lt.visible = false
	root.add_child(lt)
	# звук разгона
	var snd := AudioStreamPlayer3D.new()
	snd.name = "snd"
	snd.stream = SND
	snd.max_distance = 70.0
	snd.position = Vector3(0, 1.0, 0)
	root.add_child(snd)
	return root

func _animate(v: Node3D, i: int, delta: float, on: bool) -> void:
	var act: float = maxf(smoothstep(0.0, 1.0, charge[i]), flare[i] * flare[i])
	var idle := 0.03 + 0.025 * sin(_t * 1.7 + i * 2.0) * sin(_t * 0.6 + i)
	var pad: MeshInstance3D = v.get_node("pad")
	pad.set_instance_shader_parameter("glow", idle + act * 1.3)
	for nm in ["field", "column", "dome"]:
		var n: MeshInstance3D = v.get_node(nm)
		n.visible = act > 0.01
		if n.visible:
			n.set_instance_shader_parameter("fade", act)
	var rm: StandardMaterial3D = v.get_meta("ring_mat")
	rm.emission_energy_multiplier = act * 2.5 + idle * 0.5
	var spin := 0.1 + act * 3.4
	for k in 2:
		var ring: Node3D = v.get_node("ring%d" % k)
		ring.rotate_y(spin * delta * (1.0 if k == 0 else -1.3))
	var pc: CPUParticles3D = v.get_node("sparks")
	pc.emitting = act > 0.1
	var lt: OmniLight3D = v.get_node("light")
	lt.visible = act > 0.02
	lt.light_energy = act * 1.4
	var snd: AudioStreamPlayer3D = v.get_node("snd")
	if on and charge[i] > 0.0 and not snd.playing and charge[i] < 1.0:
		snd.volume_db = 0.0
		snd.play()
	elif not on and snd.playing and not busy:
		snd.volume_db = linear_to_db(maxf(charge[i], 0.001)) - 6.0
		if charge[i] <= 0.03:
			snd.stop()
