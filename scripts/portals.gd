extends Node3D
## Два связанных портала (11.12.2026): в зале пещеры и у первой стены на стороне лагеря.
## Вошёл в один — вышел у другого. Места считает terrain._plan_portals() по зерну — у всех игроков одинаково.
## Работают, пока все в «Подножии»: после прохода через стену обе стороны гаснут (пути назад нет).
## Телепортируется только свой герой; чужие (куклы) просто идут за своими координатами по сети.
## Рисуются только вблизи (кольцо, вихрь, частицы, свет); издалека — ничего.

const SHOW_R := 110.0          # ближе — строим вид
const HIDE_R := 150.0
const TRIGGER_R := 1.3
const SND := preload("res://assets/sounds/magic_chime.ogg")
const SH := preload("res://scripts/portal.gdshader")

var main: Node3D
var terrain: Node3D
var views := [null, null]      # вид каждого портала (Node3D) или null
var dead := false
var busy := false
var cool := 0.0
var _scan := 0.0
var _flash: ColorRect
var _t := 0.0
var _ring_mat: StandardMaterial3D
var _slab_mat: StandardMaterial3D
var _disc_mat: ShaderMaterial
var _dot_mat: StandardMaterial3D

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
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.albedo_color = Color(0.62, 0.55, 1.0)
	_slab_mat = StandardMaterial3D.new()
	_slab_mat.albedo_color = Color(0.40, 0.42, 0.50)
	_slab_mat.roughness = 0.95
	_disc_mat = ShaderMaterial.new()
	_disc_mat.shader = SH
	_dot_mat = StandardMaterial3D.new()
	_dot_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_dot_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_dot_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_dot_mat.vertex_color_use_as_albedo = true
	_dot_mat.albedo_color = Color(1, 1, 1, 0.9)

## Место портала на земле (y — настоящая высота; null — земля ещё не готова).
func spot(i: int) -> Variant:
	var p: Vector3 = terrain.portals[i][0]
	if i == 0:
		var cave: Node3D = main.cave
		if cave == null or not is_instance_valid(cave):
			return null
		var q: Vector2 = terrain.cave_local(p.x, p.z)
		return cave.point(q.x, q.y)
	if not terrain.ready_at(p.x, p.z):
		return null
	return Vector3(p.x, terrain.height_at(p.x, p.z), p.z)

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
				if sp != null:
					views[i] = _build(i, sp)
			elif views[i] != null and d > HIDE_R:
				views[i].queue_free()
				views[i] = null
	for i in 2:
		if views[i] != null:
			_animate(views[i], delta)
	if busy or cool > 0.0 or views[0] == null and views[1] == null:
		return
	if hero.puppet or hero.dead or hero.downed or hero.flying or hero.knock_t > 0.0 or not hero.controls_enabled or hero.carried_by != 0:
		return
	for i in 2:
		if views[i] == null:
			continue
		var c: Vector3 = (views[i] as Node3D).global_position
		var d := hero.global_position - c
		if Vector2(d.x, d.z).length() < TRIGGER_R and absf(d.y) < 2.5:
			_go(i)
			return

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
	_chime(hero.global_position)
	var tw := create_tween()
	tw.tween_property(_flash, "color:a", 1.0, 0.22)
	await tw.finished
	var p: Vector3 = terrain.portals[j][0]
	var f := face(j)
	var dest := p + f * 2.6
	main.locations.load_around(Vector3(dest.x, p.y, dest.z), 60.0)
	if main.locations.current != 0:
		busy = false
		return
	var sp: Variant = spot(j)
	var g: Vector3 = sp if sp != null else p
	var gy := maxf(g.y, terrain.height_at(dest.x, dest.z)) if j == 1 else g.y
	hero.global_position = Vector3(dest.x, gy + 0.3, dest.z)
	hero.velocity = Vector3.ZERO
	hero.cam_yaw = atan2(-f.x, -f.z)
	_chime(hero.global_position)
	cool = 1.5
	_scan = 0.0
	await get_tree().create_timer(0.12).timeout
	var tw2 := create_tween()
	tw2.tween_property(_flash, "color:a", 0.0, 0.5)
	busy = false

func _chime(at: Vector3) -> void:
	var a := AudioStreamPlayer3D.new()
	a.stream = SND
	a.volume_db = -2.0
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
	# плита
	var slab := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 2.3
	cm.bottom_radius = 2.5
	cm.height = 0.8
	cm.radial_segments = 20
	slab.mesh = cm
	slab.material_override = _slab_mat
	slab.position.y = -0.25
	root.add_child(slab)
	# кольцо
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 1.55
	tm.outer_radius = 1.9
	tm.rings = 40
	tm.ring_segments = 10
	ring.mesh = tm
	ring.material_override = _ring_mat
	ring.rotation.x = PI * 0.5
	ring.position.y = 2.0
	ring.name = "ring"
	root.add_child(ring)
	# вихрь
	var disc := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(3.9, 3.9)
	disc.mesh = qm
	disc.material_override = _disc_mat
	disc.position.y = 2.0
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(disc)
	# кристаллики вокруг
	var orbit := Node3D.new()
	orbit.name = "orbit"
	orbit.position.y = 2.0
	root.add_child(orbit)
	for k in 6:
		var m := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.16
		sm.height = 0.32
		sm.radial_segments = 6
		sm.rings = 3
		m.mesh = sm
		m.material_override = _ring_mat
		var an := TAU * k / 6.0
		m.position = Vector3(cos(an), sin(an), 0) * 2.35
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		orbit.add_child(m)
	# мягкие искорки
	var pc := CPUParticles3D.new()
	pc.amount = 22
	pc.lifetime = 2.6
	pc.local_coords = false
	pc.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	pc.emission_ring_axis = Vector3(0, 0, 1)
	pc.emission_ring_radius = 1.85
	pc.emission_ring_inner_radius = 1.5
	pc.emission_ring_height = 0.2
	pc.direction = Vector3(0, 1, 0)
	pc.spread = 60.0
	pc.gravity = Vector3(0, 0.25, 0)
	pc.initial_velocity_min = 0.2
	pc.initial_velocity_max = 0.6
	pc.scale_amount_min = 0.05
	pc.scale_amount_max = 0.12
	var qd := QuadMesh.new()
	qd.size = Vector2(1, 1)
	qd.material = _dot_mat
	pc.mesh = qd
	var gr := Gradient.new()
	gr.colors = PackedColorArray([Color(0.7, 0.95, 1.0, 0.0), Color(0.85, 0.7, 1.0, 0.9), Color(0.6, 0.9, 1.0, 0.0)])
	gr.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
	pc.color_ramp = gr
	pc.position.y = 2.0
	root.add_child(pc)
	# свет
	var lt := OmniLight3D.new()
	lt.light_color = Color(0.6, 0.55, 1.0)
	lt.light_energy = 1.4
	lt.omni_range = 9.0
	lt.shadow_enabled = false
	lt.position = Vector3(0, 2.0, 0.8)
	root.add_child(lt)
	return root

func _animate(v: Node3D, _delta: float) -> void:
	var orbit: Node3D = v.get_node_or_null("orbit")
	if orbit != null:
		orbit.rotation.z = _t * 0.5
	var ring: Node3D = v.get_node_or_null("ring")
	if ring != null:
		var s := 1.0 + sin(_t * 2.0) * 0.015
		ring.scale = Vector3(s, 1.0, s)
