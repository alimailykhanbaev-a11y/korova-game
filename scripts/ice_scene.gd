extends CanvasLayer
## Вторая сценка при входе в Царство льда (после обычной, entry_scene.gd): герои радуются, что прошли, шумят —
## резкая склейка: НАСТОЯЩЕЕ логово йети в мире (icekingdom.gd _put_den, место — den_spot), камера медленно наезжает на вход
## при реальном небе, тумане и снеге, тёмный вход, слышно эхо радости; потом тишина и гул — и сразу крупно голова йети
## (настоящая модель, мех спрятан) в темноте: веки (yeti_eye.gdshader, blink) открываются, глаза светятся — рык — затемнение.
## Актёры — те же модели в скинах игроков (как в entry_scene). Голова строится на время сценки высоко над миром на слое 2
## (солнце и снег её не касаются); после сценки убирается. Настоящий йети в мире не трогается.
## Пробел, Enter, Esc или щелчок — пропустить на любом этапе.

signal done

const Hero := preload("res://scripts/hero.gd")
const Yeti := preload("res://scripts/yeti.gd")
const JOY_S := 5.0             # радуются
const WIDE_S := 9.4            # пещера издалека
const OPEN_S := 11.0           # глаз начинает открываться
const GROWL_S := 13.0          # тихий рык
const FADE_S := 13.9           # затемнение
const END_S := 14.9
const HEAD_AT := Vector3(0, 5000, 0)   # где на время сценки стоит голова йети (высоко над миром)
const IceKing := preload("res://scripts/icekingdom.gd")
const LAYER := 2               # слой головы (бит 2 = значение 2)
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
var hidden_yeti := []
var over := false
var pass_n := -1               # проход входа (-1 — ближайший к героям; для проверок можно задать)
var den_at := Vector3.INF      # земля у входа в логово
var den_yaw := 0.0
var eyes: Node3D
var yskel := Skeleton3D.new()
var ybody := MeshInstance3D.new()
var yB := {}
var shade: ColorRect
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
	# логово и голова строятся заранее, пока радуются, и «прогреваются» (шейдеры), чтобы после склейки всё было целым
	_build()
	_update(0.0)

# ---------------- ввод ----------------

func _input(e: InputEvent) -> void:
	if over:
		return
	var skip := false
	if e is InputEventKey and e.pressed and not e.echo:
		skip = e.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE] or preload("res://scripts/keys.gd").hit(e, "jump")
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
	if AudioServer.get_bus_index("Sfx") >= 0:
		AudioServer.set_bus_send(bi, "Sfx")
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

func _build() -> void:
	# логово ставится при входе (оно может уже стоять — при загрузке сохранения), номер прохода — тот, через который вошли
	var pn: int = pass_n if pass_n >= 0 else main.entry_pass(_middle())
	var den: Array = main.place_den(pn)
	if den.size() != 2:
		den_at = _middle() + dir * 60.0       # логова нет (не должно быть): просто смотрим на склон
		den_yaw = atan2(-dir.x, -dir.z)
	else:
		var c: Vector2 = den[0]
		den_at = Vector3(c.x, terrain.height_at(c.x, c.y), c.y)
		den_yaw = den[1]
	# настроение: сумрак и тёмные края кадра, мир вокруг настоящий
	shade = ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sm := ShaderMaterial.new()
	sm.shader = Shader.new()
	sm.shader.code = "shader_type canvas_item;\nuniform float k = 0.0;\nvoid fragment() { vec2 d = (UV - 0.5) * vec2(1.25, 1.0); float v = smoothstep(0.22, 0.8, length(d)); COLOR = vec4(0.02, 0.04, 0.11, (0.22 + 0.5 * v) * k); }"
	shade.material = sm
	add_child(shade)
	move_child(shade, 0)
	# настоящий йети (он живёт у этого логова) на время сценки не показываем
	for y in main.chunks.alive("yeti"):
		if is_instance_valid(y) and y.visible:
			y.visible = false
			hidden_yeti.append(y)
	# голова йети: настоящая модель, мех (слои ворса) не рисуется — только кожа, брови, веки и глаза
	eyes = Node3D.new()
	main.add_child(eyes)
	eyes.global_position = HEAD_AT
	var r: Array = preload("res://tools/yeti_view.gd").make_mesh()
	var m: ArrayMesh = r[0]
	var bones: Array = m.get_meta("bones")
	for i in bones.size():
		var b: Array = bones[i]
		yskel.add_bone(b[0])
		yB[b[0]] = i
		var at := Vector3(b[2], b[3], b[4])
		var par := int(b[1])
		if par >= 0:
			yskel.set_bone_parent(i, par)
			at -= Vector3(bones[par][2], bones[par][3], bones[par][4])
		yskel.set_bone_rest(i, Transform3D(Basis(), at))
		yskel.set_bone_pose_position(i, at)
	eyes.add_child(yskel)
	var fur: Material = (m.surface_get_material(0) as Material).duplicate()
	fur.next_pass = null
	ybody.mesh = m
	ybody.skin = r[1]
	ybody.set_surface_override_material(0, fur)
	ybody.set_surface_override_material(1, m.surface_get_material(1))
	ybody.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ybody.extra_cull_margin = 5.0
	ybody.ignore_occlusion_culling = true
	yskel.add_child(ybody)
	ybody.skeleton = NodePath("..")
	# слабый холодный свет только на голову: сверху-спереди и тусклая подсветка сбоку
	var key := SpotLight3D.new()
	key.light_color = Color(0.55, 0.75, 1.0)
	key.light_energy = 3.2
	key.spot_range = 4.0
	key.spot_angle = 6.5
	key.spot_angle_attenuation = 3.2
	key.light_cull_mask = LAYER
	key.position = Vector3(0.25, 2.55, 1.6)
	eyes.add_child(key)
	key.look_at_from_position(eyes.global_position + key.position, eyes.global_position + Vector3(0, 2.06, 0.55), Vector3.UP)
	_layer(eyes)
	for l in [main.atmo.sun, main.atmo.moon]:
		if l != null:
			_msk[l] = l.light_cull_mask
			l.light_cull_mask = 0xFFFFF & ~LAYER
	env_eyes = Environment.new()
	env_eyes.background_mode = Environment.BG_COLOR
	env_eyes.background_color = Color.BLACK
	env_eyes.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env_eyes.ambient_light_color = Color(0.008, 0.014, 0.03)
	env_eyes.ambient_light_energy = 1.0
	env_eyes.glow_enabled = true
	env_eyes.glow_intensity = 0.6
	env_eyes.glow_hdr_threshold = 0.9
	env_eyes.glow_bloom = 0.15
	_pose(0.0)

## Голова: спит (опущена), просыпаясь, чуть поднимается. open — 0…1.
func _pose(open: float) -> void:
	var q := Quaternion(Vector3.RIGHT, lerpf(0.12, -0.04, open))
	yskel.set_bone_pose_rotation(yB["Head"], q)
	yskel.set_bone_pose_rotation(yB["Jaw"], Quaternion(Vector3.RIGHT, 0.04 + 0.1 * open))

func _layer(n: Node) -> void:
	if n is VisualInstance3D:
		n.layers = LAYER
	for c in n.get_children():
		_layer(c)

# ---------------- ход сценки ----------------

func _process(delta: float) -> void:
	if over:
		return
	_update(minf(delta, 0.1))      # после долгой загрузки время сценки не перескакивает

func _update(delta: float) -> void:
	t += delta
	for y in main.chunks.alive("yeti"):      # йети мог ожить уже во время сценки — не показываем
		if is_instance_valid(y) and y.visible:
			y.visible = false
			hidden_yeti.append(y)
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
	cam.cull_mask = 0xFFFFF & ~LAYER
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
		# снаружи: настоящее логово, тёмный вход, камера медленно наезжает
		var u := smoothstep(0.0, 1.0, k / (WIDE_S - JOY_S))
		shade.material.set_shader_parameter("k", smoothstep(0.0, 0.8, k))
		var fw := Vector3(sin(den_yaw), 0, cos(den_yaw))
		var rt := Vector3(fw.z, 0, -fw.x)
		var at := den_at + fw * lerpf(31.0, 19.0, u) + rt * lerpf(7.0, 2.0, u)
		at.y = maxf(terrain.height_at(at.x, at.z), den_at.y) + lerpf(2.3, 1.9, u)
		# ничего не загораживает вход: если между камерой и входом бугор — поднять камеру
		var mouth := den_at + Vector3(0, 2.6, 0)
		for i in range(1, 12):
			var f := i / 12.0
			var px := lerpf(at.x, mouth.x, f)
			var pz := lerpf(at.z, mouth.z, f)
			at.y = maxf(at.y, (terrain.height_at(px, pz) + 1.2 - f * mouth.y) / (1.0 - f))
		cam.fov = 46.0
		cam.cull_mask = 0xFFFFF & ~LAYER
		cam.global_position = at + Vector3(sin(t * 0.9), sin(t * 1.3 + 1.0), 0) * 0.02
		cam.look_at(den_at + Vector3(0, 2.6, 0) + fw * 1.0 - rt * lerpf(0.0, 0.5, u), Vector3.UP)
		return
	# резко: только голова в темноте. Глаза закрыты, потом открываются и светятся
	shade.material.set_shader_parameter("k", 0.0)
	cam.cull_mask = LAYER
	cam.environment = env_eyes
	var open := smoothstep(OPEN_S, OPEN_S + 2.4, t)
	open = open * open * (3.0 - 2.0 * open)
	var tw := sin(t * 23.0) * 0.03 * smoothstep(OPEN_S, OPEN_S + 0.8, t) * smoothstep(OPEN_S + 2.0, OPEN_S + 0.8, t)
	ybody.set_instance_shader_parameter("blink", clampf(1.0 - open + tw, 0.0, 1.0))
	ybody.set_instance_shader_parameter("glow", lerpf(0.5, 2.6, open))
	_pose(open)
	var u := (t - WIDE_S) / (END_S - WIDE_S)
	var tgt := eyes.global_position + Vector3(0, 2.06, 0.55)
	cam.fov = 26.0
	cam.global_position = tgt + Vector3(sin(t * 0.7) * 0.01, 0.02 + sin(t * 1.1) * 0.01, 1.15 - 0.2 * smoothstep(0.0, 1.0, u))
	cam.look_at(tgt, Vector3.UP)

func _finish() -> void:
	if over:
		return
	over = true
	for i in players.size():
		var h: CharacterBody3D = players[i]
		if not is_instance_valid(h):
			continue
		var a: CharacterBody3D = actors[i] if i < actors.size() and is_instance_valid(actors[i]) else null
		var was: Array = h.get_meta("was")
		h.collision_layer = was[0]
		h.collision_mask = was[1]
		h.controls_enabled = was[2]
		if a != null:
			h.global_position = a.global_position + Vector3(0, 0.05, 0)
		h.velocity = Vector3.ZERO
		h._fall_last = Vector3.INF
		h.fall_h = 0.0
		h.cam_yaw = was[3]
		h.cam_pitch = was[4]
		if a != null:
			h.model.rotation.y = a.auto_yaw
		h.arm_ready = false
		h.visible = true
		h.in_scene = false
		h.set_physics_process(true)
	for a in actors:
		if is_instance_valid(a):
			a.queue_free()
	for l in _msk:
		if is_instance_valid(l):
			l.light_cull_mask = _msk[l]
	if eyes != null:
		eyes.queue_free()
	Ambience.hush = 0.0
	var bi := AudioServer.get_bus_index(BUS)
	if bi >= 0:
		for p in _pool + _pool_echo + [_drone, _voice]:
			p.stop()
			p.bus = "Master"
		AudioServer.remove_bus(bi)
	for c in hidden + hidden_yeti:
		if is_instance_valid(c):
			c.visible = true
	main.survival.set_physics_process(true)
	main.brazier.visible = true
	main.hero.camera.current = true
	cam.queue_free()
	done.emit()
	queue_free()
