extends CanvasLayer
## Вторая сценка при входе в Царство льда (после обычной, entry_scene.gd): герои радуются, что прошли, шумят —
## резкая склейка: снаружи тёмный вход в скалу, камера наезжает, слышно эхо радости, потом тишина и гул — и сразу крупно ГЛАЗА
## в темноте (scripts/ice_eyes.gdshader), открываются от шума и светятся — рык — затемнение. Тела и меха йети в сценке нет.
## Актёры — те же модели в скинах игроков (как в entry_scene). Вход и глаза строятся на время сценки высоко над миром
## на отдельном слое 2 (солнце и снег их не касаются); после сценки всё убирается. Настоящий йети в мире не трогается.
## Пробел, Enter, Esc или щелчок — пропустить на любом этапе.

signal done

const Hero := preload("res://scripts/hero.gd")
const Yeti := preload("res://scripts/yeti.gd")
const Blob := preload("res://scripts/blob.gd")
const JOY_S := 5.0             # радуются
const WIDE_S := 8.4            # пещера издалека
const OPEN_S := 10.0           # глаз начинает открываться
const GROWL_S := 12.0          # тихий рык
const FADE_S := 12.9           # затемнение
const END_S := 13.9
const DEN := Vector3(0, 5000, 0)   # где строится пещера
const LAYER := 2               # слой пещеры (бит 2 = значение 2)
const BUS := "IceEcho"
const RATE := 16000

static var cheers: Array = []  # выкрики радости assets/sounds/cheer (голоса macOS say, питч вверх, эхо — tools/make_cheers.sh)
static var drone_cache: AudioStreamWAV

var main: Node3D
var terrain: Node3D
var players := []
var actors := []
var dir := Vector3.FORWARD
var cam: Camera3D
var t := 0.0
var dark: ColorRect
var bars := []
var hidden := []
var over := false
var den: Node3D
var eyes: Node3D
var eye_mats: Array[ShaderMaterial] = []
var env_den: Environment
var env_eyes: Environment
var in_den := false
var _hop := []
var _pool: Array[AudioStreamPlayer] = []
var _pool_echo: Array[AudioStreamPlayer] = []
var _last := -1
var _drone: AudioStreamPlayer
var _voice: AudioStreamPlayer
var _fired := {}
var _msk := {}                 # маски света солнца и луны до сценки

func play(m: Node3D, people: Array, d: Vector3) -> void:
	layer = 20
	main = m
	terrain = m.terrain
	players = people
	dir = Vector3(d.x, 0, d.z).normalized()
	var side := Vector3(-dir.z, 0, dir.x)
	for i in players.size():
		var h: CharacterBody3D = players[i]
		h.in_scene = true
		h.visible = false
		h.velocity = Vector3.ZERO
		h.set_physics_process(false)
		h.set_meta("was", [h.collision_layer, h.collision_mask, h.controls_enabled, h.cam_yaw, h.cam_pitch])
		h.collision_layer = 0
		h.collision_mask = 0
		h.controls_enabled = false
		var a := Hero.new()
		a.remote = true
		a.wear(h.skin())
		main.add_child(a)
		a.terrain = terrain
		a.on_ice = true
		a.in_scene = true
		a.auto_yaw = atan2(-dir.x, -dir.z)
		a.model.rotation.y = a.auto_yaw
		a.global_position = h.global_position + Vector3(0, 0.05, 0)
		a.act = {"lean": 0.0}
		actors.append(a)
		_hop.append(0.0)
	for a in actors:
		for b in actors:
			if a != b:
				a.add_collision_exception_with(b)
	main.survival.set_physics_process(false)
	if main.brazier.holder != null:
		main.brazier.visible = false
	for c in main.get_children():
		if c is CanvasLayer and c != self and c.layer < 5 and c.visible:
			c.visible = false
			hidden.append(c)
	cam = Camera3D.new()
	cam.far = 9000.0
	cam.near = 0.05
	main.add_child(cam)
	cam.current = true
	for i in 2:
		var b := ColorRect.new()
		b.color = Color.BLACK
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(b)
		bars.append(b)
	dark = ColorRect.new()
	dark.color = Color.BLACK
	dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dark)
	_sounds()
	# пещера и йети строятся заранее, пока радуются, и «прогреваются» (шейдеры, ворс), чтобы после склейки всё было целым
	_build_den()
	_update(0.0)

# ---------------- ввод ----------------

func _input(e: InputEvent) -> void:
	if over:
		return
	var skip := false
	if e is InputEventKey and e.pressed and not e.echo:
		skip = e.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE]
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		skip = true
	if skip:
		get_viewport().set_input_as_handled()
		_finish()

# ---------------- звук ----------------

func _sounds() -> void:
	if cheers.is_empty():
		for i in range(1, 17):
			cheers.append(load("res://assets/sounds/cheer/cheer_%02d.ogg" % i))
	if drone_cache == null:
		drone_cache = _make_drone()
	Yeti._load_sounds()
	# отдельная шина для эха из пещеры: глухо, с повтором и гулом
	AudioServer.add_bus()
	var bi := AudioServer.bus_count - 1
	AudioServer.set_bus_name(bi, BUS)
	var lp := AudioEffectLowPassFilter.new()
	lp.cutoff_hz = 1300.0
	AudioServer.add_bus_effect(bi, lp)
	var dl := AudioEffectDelay.new()
	dl.tap1_active = true
	dl.tap1_delay_ms = 380.0
	dl.tap1_level_db = -7.0
	dl.tap2_active = true
	dl.tap2_delay_ms = 760.0
	dl.tap2_level_db = -13.0
	dl.feedback_active = false
	AudioServer.add_bus_effect(bi, dl)
	var rv := AudioEffectReverb.new()
	rv.room_size = 0.9
	rv.wet = 0.5
	rv.dry = 0.6
	AudioServer.add_bus_effect(bi, rv)
	for i in actors.size() * 2 + 2:
		_pool.append(_player(null, "Master", 0.0))
	for i in 3:
		_pool_echo.append(_player(null, BUS, -8.0))
	_drone = _player(drone_cache, "Master", -80.0)
	_voice = _player(null, "Master", -6.0)

## Выкрик: случайный, не подряд один и тот же; у каждого свой тон.
func _shout(pool: Array[AudioStreamPlayer], db: float) -> void:
	var k := randi() % cheers.size()
	if k == _last:
		k = (k + 5) % cheers.size()
	_last = k
	for p in pool:
		if not p.playing:
			p.stream = cheers[k]
			p.pitch_scale = randf_range(0.92, 1.12)
			p.volume_db = db + randf_range(-2.0, 1.0)
			p.play()
			return

func _player(s: AudioStream, bus: String, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.bus = bus
	p.volume_db = db
	add_child(p)
	return p

## Низкий гул напряжения: две близкие ноты (бьются) и медленная дрожь, склеен в петлю.
func _make_drone() -> AudioStreamWAV:
	var n := RATE * 4
	var pcm := PackedByteArray()
	pcm.resize(n * 2)
	for i in n:
		var u := float(i) / RATE
		var s := sin(TAU * 49.0 * u) * 0.55 + sin(TAU * 52.0 * u) * 0.45 + sin(TAU * 98.0 * u) * 0.12
		s *= 0.6 + 0.4 * sin(TAU * 0.5 * u)
		pcm.encode_s16(i * 2, int(s * 0.5 * 32000.0))
	return _wav(pcm, true, n)

func _wav(pcm: PackedByteArray, loop: bool, n: int) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = pcm
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = n
	return w

# ---------------- пещера ----------------

func _build_den() -> void:
	den = Node3D.new()
	main.add_child(den)
	den.global_position = DEN
	var rock := ShaderMaterial.new()
	rock.shader = load("res://scripts/rock.gdshader")
	for k in ["noise_tex", "noise_normal"]:
		rock.set_shader_parameter(k, terrain.ground_mat.get_shader_parameter(k))
	var snow := StandardMaterial3D.new()
	snow.albedo_color = Color(0.36, 0.41, 0.52)
	snow.roughness = 0.9
	# вход в скалу снаружи: заснеженная земля, глыбы с тёмным проёмом посередине
	_rock(Blob.mesh(3, 0.05, Vector3(45.0, 1.0, 45.0), Color.WHITE), snow, Vector3(0, -1.0, -8.0))
	_rock(Blob.mesh(20, 0.3, Vector3(9.0, 6.5, 7.0), Color.WHITE), rock, Vector3(0, 2.5, -13.0))
	_rock(Blob.mesh(21, 0.35, Vector3(3.6, 4.2, 3.4), Color.WHITE), rock, Vector3(-5.6, 2.0, -9.2))
	_rock(Blob.mesh(22, 0.35, Vector3(3.2, 3.6, 3.0), Color.WHITE), rock, Vector3(5.8, 1.8, -9.6))
	_rock(Blob.mesh(23, 0.3, Vector3(5.0, 2.0, 3.0), Color.WHITE), rock, Vector3(0.2, 5.9, -8.6))
	_rock(Blob.mesh(24, 0.4, Vector3(8.0, 5.5, 6.0), Color.WHITE), rock, Vector3(-13.0, 2.5, -12.0))
	_rock(Blob.mesh(25, 0.4, Vector3(8.0, 5.0, 6.0), Color.WHITE), rock, Vector3(13.5, 2.2, -12.0))
	for i in 7:
		var x := -7.0 + i * 2.3
		_rock(Blob.mesh(40 + i, 0.3, Vector3(1.8 + (i % 3) * 0.6, 0.7, 1.4), Color.WHITE), snow, Vector3(x, -0.15, -5.4 + (i % 2) * 2.2))
	var black := StandardMaterial3D.new()
	black.albedo_color = Color.BLACK
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var sp := SphereMesh.new()
	sp.radius = 1.0
	sp.height = 2.0
	var hole := MeshInstance3D.new()
	hole.mesh = sp
	hole.material_override = black
	hole.scale = Vector3(2.0, 2.5, 1.2)
	hole.position = Vector3(0, 2.3, -6.6)
	den.add_child(hole)
	# ледяные клыки над входом
	var ice := StandardMaterial3D.new()
	ice.albedo_color = Color(0.7, 0.88, 1.0)
	ice.roughness = 0.15
	for i in 6:
		var c := CylinderMesh.new()
		c.top_radius = 0.0
		c.bottom_radius = 0.22
		c.height = 0.9 + (i % 3) * 0.4
		c.radial_segments = 6
		var mi := MeshInstance3D.new()
		mi.mesh = c
		mi.material_override = ice
		mi.position = Vector3(-2.0 + i * 0.8, 4.6 - c.height * 0.5, -5.3)
		mi.rotation_degrees = Vector3(180, 0, 0)
		den.add_child(mi)
	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.6, 0.72, 1.0)
	moon.light_energy = 0.55
	moon.light_cull_mask = LAYER
	moon.rotation_degrees = Vector3(-30, 25, 0)
	den.add_child(moon)
	# глаза: свой уголок мира, только глаза на чёрном
	eyes = Node3D.new()
	main.add_child(eyes)
	eyes.global_position = DEN + Vector3(400, 0, 0)
	var sh := load("res://scripts/ice_eyes.gdshader") as Shader
	for k in [1.0, -1.0]:
		var q := QuadMesh.new()
		q.size = Vector2(1.5, 1.5)
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("side", k)
		m.render_priority = 1
		var mi := MeshInstance3D.new()
		mi.mesh = q
		mi.material_override = m
		mi.position = Vector3(0.82 * k, 0, 0)
		mi.rotation.y = -0.05 * k
		eyes.add_child(mi)
		eye_mats.append(m)
	_layer(den)
	_layer(eyes)
	for l in [main.atmo.sun, main.atmo.moon]:
		if l != null:
			_msk[l] = l.light_cull_mask
			l.light_cull_mask = 0xFFFFF & ~LAYER
	env_den = Environment.new()
	env_den.background_mode = Environment.BG_COLOR
	env_den.background_color = Color(0.035, 0.05, 0.11)
	env_den.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env_den.ambient_light_color = Color(0.2, 0.25, 0.36)
	env_den.ambient_light_energy = 0.7
	env_den.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env_den.fog_enabled = true
	env_den.fog_light_color = Color(0.05, 0.07, 0.14)
	env_den.fog_density = 0.02
	env_eyes = Environment.new()
	env_eyes.background_mode = Environment.BG_COLOR
	env_eyes.background_color = Color.BLACK
	env_eyes.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env_eyes.ambient_light_color = Color.BLACK
	env_eyes.glow_enabled = true
	env_eyes.glow_intensity = 0.6
	env_eyes.glow_hdr_threshold = 0.9
	env_eyes.glow_bloom = 0.15

func _rock(m: Mesh, mat: Material, p: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.position = p
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	den.add_child(mi)

func _layer(n: Node) -> void:
	if n is VisualInstance3D:
		n.layers = LAYER
	for c in n.get_children():
		_layer(c)

# ---------------- ход сценки ----------------

func _process(delta: float) -> void:
	if over:
		return
	_update(delta)

func _update(delta: float) -> void:
	t += delta
	var vs := get_viewport().get_visible_rect().size
	var bh := vs.y * 0.085 * smoothstep(0.0, 0.5, t) * smoothstep(0.0, 0.4, END_S - t)
	bars[0].size = Vector2(vs.x, bh)
	bars[1].size = Vector2(vs.x, bh)
	bars[1].position = Vector2(0, vs.y - bh)
	# затемнение: в начале из темноты, в конце — в темноту
	dark.color.a = maxf(smoothstep(0.55, 0.05, t), smoothstep(FADE_S, END_S - 0.1, t))
	if t < JOY_S:
		_joy()
	else:
		if not in_den:
			_enter_den()
		_den()
	if t > END_S:
		_finish()

func _once(k: String) -> bool:
	if _fired.has(k):
		return false
	_fired[k] = true
	return true

func _middle() -> Vector3:
	var c := Vector3.ZERO
	for a in actors:
		c += a.global_position
	return c / maxf(actors.size(), 1)

func _joy() -> void:
	var c := _middle()
	var side := Vector3(-dir.z, 0, dir.x)
	for i in actors.size():
		var a: CharacterBody3D = actors[i]
		var q := t - i * 0.13
		var u := q * 5.2
		a.auto_walk = false
		a.face_yaw = atan2(cam.global_position.x - a.global_position.x, cam.global_position.z - a.global_position.z) + PI
		a.face_speed = 5.0
		a.act = {"arms": 0.55 + 0.45 * sin(u * 1.5), "lean": 0.1, "hp": 0.22 + 0.1 * sin(u), "hy": sin(u * 0.7 + i) * 0.35,
			"crouch": -0.15 + 0.25 * maxf(0.0, -sin(u)), "side": sin(u * 0.75) * 0.1, "hr": sin(u * 1.5) * 0.12}
		a.act_w = 14.0
		_hop[i] -= get_process_delta_time()
		if _hop[i] <= 0.0 and a.is_on_floor():
			_hop[i] = 0.62 + 0.1 * i
			a.velocity.y = 4.2
			_shout(_pool, 0.0)
	# камера спереди, медленно обходит; склеек нет, но чуть ближе к концу
	var an := lerpf(0.5, -0.5, t / JOY_S)
	var far := 4.6 + 0.55 * actors.size() - 0.5 * smoothstep(2.5, 5.0, t)
	var eye := c - (dir * cos(an) + side * sin(an)) * far
	eye.y = c.y + 1.15
	cam.fov = 58.0
	cam.global_position = eye + Vector3(sin(t * 0.9), sin(t * 1.3 + 1.0), 0) * 0.02
	cam.look_at(c + Vector3(0, 1.2 + 0.1 * sin(t * 5.0), 0), Vector3.UP)
	# ко времени склейки звук обрывается резко (см. _enter_den)

func _enter_den() -> void:
	in_den = true
	for a in actors:
		a.visible = false
	for p in _pool:
		p.stop()
	cam.cull_mask = LAYER
	cam.environment = env_den
	# тишина: природа и музыка стихают, издалека доходит эхо шума
	_drone.volume_db = -80.0
	_drone.play()

func _den() -> void:
	Ambience.hush = 1.0
	var k := t - JOY_S
	# гул напряжения нарастает; эхо стихает
	_drone.volume_db = lerpf(-34.0, -13.0, smoothstep(JOY_S + 1.0, GROWL_S, t)) if t < FADE_S else lerpf(-13.0, -50.0, (t - FADE_S) / (END_S - FADE_S))
	# эхо шума издалека: те же выкрики, глухо и с повтором
	for et in [5.2, 5.9, 6.6, 7.4]:
		if t > et and _once("echo%s" % et):
			_shout(_pool_echo, -5.0 - (et - 5.2) * 1.6)
	if t > GROWL_S and _once("growl"):
		_voice.stream = Yeti.S_NEAR[Yeti.ANGRY[0] - 1]
		_voice.pitch_scale = 0.62
		_voice.volume_db = -6.0
		_voice.play()
	if t < WIDE_S:
		# снаружи: тёмный вход, камера медленно наезжает
		var u := k / (WIDE_S - JOY_S)
		cam.environment = env_den
		cam.fov = 50.0
		cam.global_position = DEN + Vector3(1.4 - 1.0 * u, 2.6, 17.0 - 5.5 * u) + Vector3(sin(t * 0.9), sin(t * 1.3 + 1.0), 0) * 0.015
		cam.look_at(DEN + Vector3(0.0, 2.4, -6.0), Vector3.UP)
		return
	# резко: только глаза в темноте. Сначала закрыты, потом открываются (левый чуть раньше), светятся
	cam.environment = env_eyes
	var open := smoothstep(OPEN_S, OPEN_S + 2.3, t)
	open = open * open * (3.0 - 2.0 * open)
	var open2 := smoothstep(OPEN_S + 0.25, OPEN_S + 2.5, t)
	open2 = open2 * open2 * (3.0 - 2.0 * open2)
	var tw := sin(t * 23.0) * 0.03 * smoothstep(OPEN_S, OPEN_S + 0.8, t) * smoothstep(OPEN_S + 2.0, OPEN_S + 0.8, t)
	eye_mats[0].set_shader_parameter("blink", clampf(1.0 - open + tw, 0.0, 1.0))
	eye_mats[1].set_shader_parameter("blink", clampf(1.0 - open2 + tw, 0.0, 1.0))
	for m in eye_mats:
		m.set_shader_parameter("glow", lerpf(0.5, 2.6, open))
	var u := (t - WIDE_S) / (END_S - WIDE_S)
	cam.fov = 34.0
	cam.global_position = eyes.global_position + Vector3(sin(t * 0.7) * 0.02, sin(t * 1.1) * 0.02, 3.6 - 1.0 * smoothstep(0.0, 1.0, u))
	cam.look_at(eyes.global_position, Vector3.UP)

func _finish() -> void:
	if over:
		return
	over = true
	for i in players.size():
		var h: CharacterBody3D = players[i]
		if not is_instance_valid(h):
			continue
		var a: CharacterBody3D = actors[i]
		var was: Array = h.get_meta("was")
		h.collision_layer = was[0]
		h.collision_mask = was[1]
		h.controls_enabled = was[2]
		h.global_position = a.global_position + Vector3(0, 0.05, 0)
		h.velocity = Vector3.ZERO
		h._fall_last = Vector3.INF
		h.fall_h = 0.0
		h.cam_yaw = was[3]
		h.cam_pitch = was[4]
		h.model.rotation.y = a.auto_yaw
		h.arm_ready = false
		h.visible = true
		h.in_scene = false
		h.set_physics_process(true)
	for a in actors:
		a.queue_free()
	for l in _msk:
		if is_instance_valid(l):
			l.light_cull_mask = _msk[l]
	if den != null:
		den.queue_free()
	if eyes != null:
		eyes.queue_free()
	Ambience.hush = 0.0
	var bi := AudioServer.get_bus_index(BUS)
	if bi >= 0:
		for p in _pool + _pool_echo + [_drone, _voice]:
			p.stop()
			p.bus = "Master"
		AudioServer.remove_bus(bi)
	for c in hidden:
		if is_instance_valid(c):
			c.visible = true
	main.survival.set_physics_process(true)
	main.brazier.visible = true
	main.hero.camera.current = true
	cam.queue_free()
	done.emit()
	queue_free()
