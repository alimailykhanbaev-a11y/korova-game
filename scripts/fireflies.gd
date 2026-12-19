class_name Fireflies
extends Node3D
## Светлячки Снежного леса: рои появляются в сумерках и освещают снег и стволы.
## Место роя зависит только от номера горы и квадрата — у всех игроков они одинаковые.

const CELL := 13.0             # один рой на квадрат
const CHANCE := 0.95
const RADIUS := 75.0           # дальше роёв нет
const PER_SWARM := 16
const LIGHT := 0.95             # яркость света роя
const LIGHT_RANGE := 17.0
const LIGHT_FAR := 55.0        # дальше свет не считаем, видны только точки
const MAX_NEW_PER_FRAME := 2

var terrain: Node3D
var atmo: Node3D
var cam: Node3D
var cells := {}                # квадрат -> рой (или null, если там пусто)
var quad: QuadMesh
var mat: ShaderMaterial
var k := 0.0                   # 0 днём, 1 ночью
var t := 0.0
var scan_t := 0.0
var queue := []

func setup(tr: Node3D, at: Node3D, c: Node3D) -> void:
	terrain = tr
	atmo = at
	cam = c
	mat = ShaderMaterial.new()
	mat.shader = load("res://scripts/fireflies.gdshader")
	quad = QuadMesh.new()
	quad.material = mat
	k = _want()

## Сколько светлячков сейчас: вылетают на закате, прячутся на рассвете, в метель светят слабее.
func _want() -> float:
	var h: float = fmod(atmo.hour, 24.0)
	var n := clampf(smoothstep(17.5, 19.5, h) + 1.0 - smoothstep(5.5, 7.0, h), 0.0, 1.0)
	return n * lerpf(1.0, 0.5, smoothstep(0.5, 1.0, atmo.fog_level))

func _process(delta: float) -> void:
	if cam == null:
		return
	t += delta
	k = move_toward(k, _want(), delta * 0.5)
	visible = k > 0.01
	if not visible:
		return
	mat.set_shader_parameter("amount", k)
	mat.set_shader_parameter("fogk", atmo.fog_k)
	scan_t -= delta
	if scan_t <= 0.0:
		scan_t = 0.3
		_scan()
	for i in mini(MAX_NEW_PER_FRAME, queue.size()):
		var c: Vector2i = queue.pop_front()
		if not cells.has(c) and terrain.ready_at((c.x + 0.5) * CELL, (c.y + 0.5) * CELL):
			cells[c] = _make(c)
	for c in cells:
		var s: Node3D = cells[c]
		if s:
			_glow(s)

func _glow(s: Node3D) -> void:
	var l: OmniLight3D = s.get_child(0)
	l.visible = s.global_position.distance_squared_to(cam.global_position) < LIGHT_FAR * LIGHT_FAR
	if l.visible:
		var ph: float = s.get_meta("ph")
		l.light_energy = LIGHT * k * (1.0 + 0.16 * sin(t * 0.9 + ph) + 0.07 * sin(t * 2.3 + ph * 3.0))
		l.position = Vector3(sin(t * 0.31 + ph), 2.8 + 0.3 * sin(t * 0.5 + ph), cos(t * 0.27 + ph))

## Какие рои нужны вокруг камеры (ближние первыми), далёкие убираем.
func _scan() -> void:
	var p := Vector2(cam.global_position.x, cam.global_position.z)
	for c in cells.keys():
		if _mid(c).distance_to(p) > RADIUS + CELL * 2.0:
			if cells[c]:
				cells[c].queue_free()
			cells.erase(c)
	var n := ceili(RADIUS / CELL)
	var o := Vector2i(floori(p.x / CELL), floori(p.y / CELL))
	queue.clear()
	for dz in range(-n, n + 1):
		for dx in range(-n, n + 1):
			var c := o + Vector2i(dx, dz)
			if not cells.has(c) and _mid(c).distance_to(p) < RADIUS:
				queue.append(c)
	queue.sort_custom(func(a, b): return _mid(a).distance_squared_to(p) < _mid(b).distance_squared_to(p))

func _mid(c: Vector2i) -> Vector2:
	return (Vector2(c) + Vector2(0.5, 0.5)) * CELL

func _make(c: Vector2i) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([c, terrain.world_seed, "fireflies"])
	if rng.randf() > CHANCE:
		return null
	var x := (c.x + rng.randf_range(0.2, 0.8)) * CELL
	var z := (c.y + rng.randf_range(0.2, 0.8)) * CELL
	if not terrain.ready_at(x, z) or not terrain.is_snow_forest(terrain.location_at(x, z)):
		return null
	if terrain.in_wall(x, z, 3.0) or terrain.near_crevasse(x, z, 2.0):
		return null
	var s := Node3D.new()
	s.set_meta("ph", rng.randf() * TAU)
	add_child(s)
	var base := Vector3(x, terrain.height_at(x, z), z)
	s.global_position = base
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.88, 0.7).lerp(Color(0.9, 0.98, 0.78), rng.randf())
	l.omni_range = LIGHT_RANGE
	l.omni_attenuation = 0.9
	l.light_specular = 0.1
	l.shadow_enabled = false
	l.distance_fade_enabled = true
	l.distance_fade_begin = LIGHT_FAR - 18.0
	l.distance_fade_length = 16.0
	l.position.y = 1.8
	s.add_child(l)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = PER_SWARM
	for i in PER_SWARM:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * 5.0
		var q := Vector3(cos(a) * r, 0, sin(a) * r)
		# каждый над своей землёй, чтобы на склоне не уходили в снег
		q.y = terrain.height_at(x + q.x, z + q.z) - base.y + rng.randf_range(0.9, 4.0)
		mm.set_instance_transform(i, Transform3D(Basis(), q))
		mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 2.5
	s.add_child(mi)
	return s
