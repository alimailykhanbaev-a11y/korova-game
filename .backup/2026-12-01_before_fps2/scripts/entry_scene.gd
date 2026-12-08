extends CanvasLayer
## Сценка при входе в новую локацию: герои выходят из прохода, за спиной с грохотом рушится лёд, они пугаются,
## выдыхают, поворачиваются, осматриваются — и камера показывает место. Лица не меняются: их выбирает игрок.
## Движения — позы-цели для пружинок в hero.gd (act); у каждого героя свой темп (_late). Не запись: актёры — те же модели на том же скелете,
## одетые в скины игроков (hero.skin), поэтому новые скины появятся здесь сами.
## Пока она идёт, плитки вокруг догружаются быстрее обычного. Пробел, Enter, Esc или щелчок — пропустить.

signal done

const Hero := preload("res://scripts/hero.gd")
const FONT := preload("res://assets/fonts/PlaypenSans.ttf")
const STOP_S := 2.7            # идут, плавно останавливаются
const RUMBLE_S := 2.2          # загудело, трясёт
const FALL_S := 3.0            # проход рушится
const BACK_S := 3.9            # пятятся от обвала
const PHEW_S := 5.2            # выдохнули
const TURN_S := 6.5            # повернулись к новому месту
const WOW_S := 8.6             # увидели: выпрямились, радуются
const VIEW_S := 10.4           # показ места
const END_S := 13.4
const WAIT_S := 8.0            # дольше этого загрузку не ждём

var main: Node3D
var locations: Node3D
var terrain: Node3D
var players := []              # настоящие герои, которых прячем
var actors := []
var _late := []                # насколько каждый запаздывает
var _look: Vector3
var _eye: Vector3
var _shot := -1
var _hopped := []
var cam: Camera3D
var t := 0.0
var dark: ColorRect            # начало — из темноты
var from: Vector3              # середина прохода на выходе
var dir: Vector3
var bars := []
var hidden := []               # спрятанный на время интерфейс
var hint: Label
var stage := 0
var wall := 0
var titled := false
var on_title: Callable
var over := false

func play(m: Node3D, people: Array, tunnel: Array, title: Callable) -> void:
	layer = 20
	main = m
	locations = m.locations
	terrain = m.terrain
	players = people
	on_title = title
	dir = tunnel[2]
	wall = tunnel[5]
	from = tunnel[1] + dir * (terrain.WALL_T + 1.5)
	var side := Vector3(-dir.z, 0, dir.x)
	for i in players.size():
		var h: CharacterBody3D = players[i]
		h.in_scene = true
		h.visible = false
		h.velocity = Vector3.ZERO
		h.set_physics_process(false)
		h.set_meta("was", [h.collision_layer, h.collision_mask, h.controls_enabled])
		h.collision_layer = 0
		h.collision_mask = 0
		h.controls_enabled = false
		var a := Hero.new()
		a.remote = true
		a.wear(h.skin())
		main.add_child(a)
		a.terrain = terrain
		a.on_ice = true
		a.steps_k = 0.7 if i == 0 else 0.3
		a.in_scene = true
		a.auto_walk = true
		a.auto_yaw = atan2(-dir.x, -dir.z)
		a.model.rotation.y = a.auto_yaw
		# первый впереди, остальные появляются сзади него — по двое в ряд
		var row := (i + 1) / 2
		var p := from + dir * 0.6
		if i > 0:
			p += side * (1.0 if i % 2 else -1.0) * 1.15 - dir * (0.25 + 1.0 * row)
		p.y = terrain.height_at(p.x, p.z) + 0.2
		a.global_position = p
		actors.append(a)
		a.act = {"lean": 0.0}
		_late.append(i * 0.16)
		_hopped.append(0)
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
	locations.busy_budget = 7000
	cam = Camera3D.new()
	cam.far = 9000.0
	cam.near = 0.1
	main.add_child(cam)
	cam.current = true
	var ca := CameraAttributesPractical.new()
	ca.dof_blur_far_distance = 9.0
	ca.dof_blur_far_transition = 8.0
	ca.dof_blur_amount = 0.07
	cam.attributes = ca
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
	hint = Label.new()
	hint.text = "Пробел — пропустить"
	hint.add_theme_font_override("font", FONT)
	hint.add_theme_font_size_override("font_size", 20)
	hint.modulate = Color(1, 1, 1, 0.55)
	add_child(hint)
	_update(0.0)

func _middle() -> Vector3:
	var c := Vector3.ZERO
	for a in actors:
		c += a.global_position
	return c / actors.size()

func _ground(p: Vector3, up: float) -> Vector3:
	p.y = maxf(p.y, terrain.height_at(p.x, p.z) + up)
	return p

func _process(delta: float) -> void:
	if over:
		return
	_update(delta)

func _update(delta: float) -> void:
	t += delta
	var vs := get_viewport().get_visible_rect().size
	var bh := vs.y * 0.085 * smoothstep(0.0, 0.5, t) * smoothstep(0.0, 0.4, END_S - t if _ready_to_go() else 1.0)
	dark.color.a = smoothstep(0.55, 0.05, t)
	bars[0].size = Vector2(vs.x, bh)
	bars[1].size = Vector2(vs.x, bh)
	bars[1].position = Vector2(0, vs.y - bh)
	hint.position = Vector2(vs.x - 250.0, vs.y - 40.0)
	hint.visible = t > 1.0
	var c := _middle()
	var side := Vector3(-dir.z, 0, dir.x)
	if t > RUMBLE_S and stage < 1:
		stage = 1
		main.hazards.quake = 0.45
	if t > FALL_S and stage < 2:
		stage = 2
		locations.seal_now(wall)
	for i in actors.size():
		_direct(i, actors[i], t - _late[i])
	_film(c, side)
	if t > VIEW_S + 0.4 and not titled:
		titled = true
		on_title.call()
	var q: float = main.hazards.quake * 0.16
	if q > 0.0:
		cam.global_position += Vector3(sin(t * 61.0), sin(t * 47.0 + 1.0), sin(t * 53.0 + 2.0)) * q
	if t > END_S and (_ready_to_go() or t > END_S + WAIT_S):
		_finish()

func _ready_to_go() -> bool:
	return locations.near_ready(_middle(), 180.0)

## Что делает герой i в момент q (своего времени).
func _direct(i: int, a: CharacterBody3D, q: float) -> void:
	var s := 1.0 if i % 2 == 0 else -1.0
	var front := atan2(-dir.x, -dir.z)
	var rear := front + PI * 0.97 * s
	var pose := {}
	var w := 8.0
	a.auto_yaw = front
	if q < STOP_S:
		# трогается, идёт, тормозит; посматривает по сторонам
		a.pace = 0.72 * smoothstep(-0.3, 0.5, q) * smoothstep(STOP_S, STOP_S - 0.8, q)
		a.auto_walk = a.pace > 0.04
		a.face_yaw = front
		pose = {"hy": sin(q * 1.9 + i * 1.3) * 0.28, "hp": 0.10, "lean": -0.05}
		if q > RUMBLE_S:
			# что-то загудело: замер, прислушался
			pose = {"hy": 0.30 * s, "hp": 0.02, "hr": -0.16 * s, "lean": -0.02, "crouch": 0.25}
	elif q < FALL_S + 0.10:
		a.auto_walk = false
		pose = {"hy": 0.45 * s, "hp": 0.0, "hr": -0.18 * s, "crouch": 0.35}
	elif q < FALL_S + 0.42:
		# вздрогнул: сжался, плечи вперёд, подскочил
		w = 19.0
		pose = {"crouch": 1.0, "lean": -0.22, "hp": -0.16, "fwd": 0.8, "hy": 0.1 * s}
		if q > FALL_S + 0.2 and _hopped[i] == 0:
			_hopped[i] = 1
			a.velocity.y = 3.4
			a.velocity += dir * 1.5
	elif q < BACK_S:
		# оборачивается: сначала голова, потом тело
		w = 13.0
		a.face_yaw = rear
		a.face_speed = 8.5
		pose = {"lean": 0.16, "hy": clampf(angle_difference(a.model.rotation.y, rear), -0.8, 0.8) * 0.6, "fwd": 0.95, "crouch": 0.15, "stance": 0.6}
	elif q < PHEW_S:
		# пятится пару шагов, потом стоит, отклонившись; мелко дрожит
		w = 10.0
		a.face_yaw = rear
		var u := q - BACK_S
		a.pace = 0.34 * smoothstep(0.0, 0.2, u) * smoothstep(0.85, 0.45, u)
		a.auto_walk = a.pace > 0.04
		var shake := sin(q * 46.0) * 0.018 * smoothstep(1.3, 0.3, u)
		pose = {"lean": 0.20 * smoothstep(1.4, 0.5, u) + 0.02, "side": shake, "hr": shake * 1.6, "hp": 0.20, "fwd": 0.7 * smoothstep(1.1, 0.2, u), "stance": 0.5 * smoothstep(1.3, 0.8, u), "crouch": 0.15}
	elif q < TURN_S:
		# вдох — выдох: вырос, обмяк; глянул на соседа
		a.auto_walk = false
		w = 6.5
		var u := q - PHEW_S
		if u < 0.45:
			pose = {"crouch": -0.35, "lean": 0.10, "hp": 0.16, "arms": 0.12}
		elif u < 0.95:
			pose = {"crouch": 0.45, "lean": -0.12, "hp": -0.24}
		else:
			pose = {"hy": (0.55 if actors.size() > 1 else 0.2) * -s, "hr": 0.08 * s}
	elif q < WOW_S:
		# поворачивается шажками, медленно обводит место взглядом снизу вверх
		w = 5.5
		a.face_speed = 3.6
		var u := q - TURN_S
		a.face_yaw = front + (sin((u - 1.0) * 2.2) * 0.22 * s if u > 1.0 else 0.0)
		var turning := clampf(angle_difference(a.model.rotation.y, front), -0.9, 0.9)
		pose = {"hy": turning * 0.6 + smoothstep(0.7, 1.1, u) * sin((u - 0.7) * 2.6) * 0.55 * s, "hp": 0.10 + 0.22 * smoothstep(0.8, 2.0, u), "lean": 0.05 * smoothstep(0.8, 2.0, u), "side": 0.04 * sin(u * 1.7)}
	elif q < VIEW_S + 0.3:
		# увидел: присел для разгона, подпрыгнул, раскинул руки, покачивается
		a.face_yaw = front
		var u := q - WOW_S
		w = 12.0 if u < 0.6 else 6.0
		if u < 0.2:
			pose = {"crouch": 0.8, "lean": -0.08, "hp": 0.15}
		else:
			pose = {"arms": 0.85 * smoothstep(2.0, 1.0, u) + 0.1, "lean": 0.12, "hp": 0.26, "crouch": -0.1 + 0.1 * sin(u * 6.0), "side": sin(u * 4.2) * 0.07, "hr": sin(u * 4.2 - 0.5) * 0.09}
			if _hopped[i] < 2:
				_hopped[i] = 2
				a.velocity.y = 3.9
	else:
		# стоят и смотрят вдаль
		w = 4.5
		a.face_yaw = front
		pose = {"hy": sin(q * 1.1 + i) * 0.22, "hp": 0.18, "side": sin(q * 1.4 + i) * 0.03, "lean": 0.03}
	a.act = pose
	a.act_w = w

## Камера: в каждом кадре едет плавно, между кадрами — склейка.
func _film(c: Vector3, side: Vector3) -> void:
	var shot := 0
	var eye: Vector3
	var look: Vector3
	var fov := 52.0
	if t < FALL_S - 0.35:
		# идут на нас из прохода
		eye = _ground(from + dir * (15.5 - t * 0.55) + side * 1.4 + Vector3(0, 1.5, 0), 1.3)
		look = c + Vector3(0, 1.15, 0)
	elif t < PHEW_S:
		# видно и героев, и как рушится проход у них за спиной
		shot = 1
		var k := smoothstep(0.0, 1.0, (t - FALL_S + 0.35) / (PHEW_S - FALL_S + 0.35))
		fov = 62.0
		eye = _ground(c + dir * lerpf(5.6, 4.4, k) + side * lerpf(1.6, 2.4, k) + Vector3(0, 1.0, 0), 0.8)
		look = c.lerp(from, 0.35) + Vector3(0, lerpf(2.6, 1.5, k), 0)
	elif t < TURN_S + 0.3:
		# со стороны обвала: лица, пока они на него смотрят
		shot = 2
		var k := (t - PHEW_S) / (TURN_S - PHEW_S)
		fov = 42.0
		eye = _ground(c - dir * (3.4 + 0.5 * actors.size()) + side * lerpf(-1.3, -0.7, k) + Vector3(0, 1.0, 0), 0.7)
		look = c + Vector3(0, 0.95, 0)
	elif t < VIEW_S:
		# спереди, медленный облёт: поворачиваются и видят
		shot = 3
		var k := (t - TURN_S) / (VIEW_S - TURN_S)
		fov = 44.0
		var an := lerpf(0.55, -0.15, smoothstep(0.0, 1.0, k))
		var far := lerpf(4.2, 3.6, k) + 0.6 * actors.size()
		eye = _ground(c + (dir * cos(an) + side * sin(an)) * far + Vector3(0, 0.95, 0), 0.7)
		look = c + Vector3(0, 1.05, 0)
	else:
		# из-за спин: герои внизу кадра, впереди всё место
		shot = 4
		var k := smoothstep(0.0, 1.0, (t - VIEW_S) / (END_S - VIEW_S))
		fov = lerpf(54.0, 62.0, k)
		eye = _ground(c - dir * lerpf(4.0, 6.4, k) + side * 0.5 + Vector3(0, lerpf(1.5, 3.0, k), 0), 1.2)
		var ahead := c + dir * 34.0
		ahead.y = lerpf(c.y, terrain.height_at(ahead.x, ahead.z), 0.75) + 2.0
		look = (c + dir * 5.0 + Vector3(0, 1.5, 0)).lerp(ahead, lerpf(0.04, 0.14, k))
		# сбоку видно лагерь — чуть доворачиваемся к нему
		if main.camp != null:
			look += side * signf((main.camp.global_position - c).dot(side)) * lerpf(0.4, 1.9, k)
	if shot != _shot:
		_shot = shot
		_eye = eye
		_look = look
		var ca: CameraAttributesPractical = cam.attributes
		ca.dof_blur_far_enabled = shot in [2, 3]
	var f := 1.0 - exp(-7.0 * get_process_delta_time())
	_eye = _eye.lerp(eye, f)
	_look = _look.lerp(look, f)
	cam.fov = fov
	# чуть дышит, как в руках
	cam.global_position = _eye + Vector3(sin(t * 0.9), sin(t * 1.3 + 1.0), 0) * 0.015
	cam.look_at(_look, Vector3.UP)

func _input(e: InputEvent) -> void:
	if over:
		return
	var key: bool = e is InputEventKey and e.pressed and not e.echo
	if key and e.physical_keycode in [KEY_SPACE, KEY_ENTER, KEY_ESCAPE] or (e is InputEventMouseButton and e.pressed):
		get_viewport().set_input_as_handled()
		if t > 0.6 and _ready_to_go():
			if not titled:
				titled = true
				on_title.call()
			_finish()

func _finish() -> void:
	over = true
	locations.seal_now(wall)      # пропустили до обвала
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
		# пропустили посреди прохода — герой всё равно за стеной
		var along: float = (h.global_position - from).dot(dir)
		if along < 6.0:
			var p := h.global_position + dir * (6.0 - along)
			p.y = terrain.height_at(p.x, p.z) + 0.3
			h.global_position = p
		h.velocity = Vector3.ZERO
		h._fall_last = Vector3.INF
		h.fall_h = 0.0
		h.cam_yaw = a.auto_yaw
		h.cam_pitch = -0.05
		h.model.rotation.y = a.auto_yaw
		h.arm_ready = false
		h.visible = true
		h.in_scene = false
		h.set_physics_process(true)
	for a in actors:
		a.queue_free()
	for c in hidden:
		if is_instance_valid(c):
			c.visible = true
	main.survival.set_physics_process(true)
	main.brazier.visible = true
	locations.busy_budget = 0
	main.hero.camera.current = true
	cam.queue_free()
	done.emit()
	queue_free()
