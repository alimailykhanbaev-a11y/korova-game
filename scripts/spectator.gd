extends Node3D
## Камера со стороны. Два случая:
## own — смотрит на своё лежащее тело (без сознания, оглушён, погиб): плавно отъезжает от глаз;
## иначе — погиб и наблюдает за другими игроками: мышь — крутить, колесо — ближе и дальше,
## левая кнопка / D — следующий игрок, правая / A — предыдущий.

const Cfg := preload("res://scripts/settings.gd")
const Keys := preload("res://scripts/keys.gd")
const DIP := 0.22               # за сколько темнеет при переключении
var people: Callable           # за кем можно смотреть
var ready_at := Callable()     # готова ли земля в этом месте (ждём под затемнением)
var who: CharacterBody3D
var own := false
var drift := false             # смерть: камера сама медленно поднимается и кружит
var cam: Camera3D
var yaw := 0.0
var pitch := -0.25
var dist := 4.6
var veil := 0.0                # затемнение при переключении (рисует down_screen.gd)
var next: CharacterBody3D
var _wait := 0.0
var _at := Vector3.INF
var _d := 4.6
var _from := Transform3D()
var _from_k := 1.0

func setup(get_people: Callable, from_yaw: float) -> void:
	people = get_people
	yaw = from_yaw
	cam = Camera3D.new()
	cam.far = 9000.0
	cam.near = 0.1
	cam.fov = 65
	add_child(cam)
	cam.current = true

## Смотреть на своё тело, начиная от глаз.
func watch_own(h: CharacterBody3D) -> void:
	own = true
	who = h
	dist = 3.4
	pitch = -0.9 if h.dead else -0.6
	yaw = h.lie_yaw + PI * 0.5 + 0.25      # лежит на спине — видно лицо
	_from = h.camera.global_transform
	_from_k = 0.0
	_place(0.0)

func list() -> Array:
	return people.call()

func _pick(step: int) -> void:
	var l := list()
	if l.is_empty() or own:
		return
	var cur := next if next != null else who
	var to: CharacterBody3D = l[posmod(l.find(cur) + step, l.size())]
	if to == who and next == null:
		return
	next = to
	_wait = 0.0

func _unhandled_input(e: InputEvent) -> void:
	if drift:
		return
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= e.relative.x * 0.004 * Cfg.mouse
		pitch = clampf(pitch - e.relative.y * 0.003 * Cfg.mouse, -1.2, 0.35)
	elif e is InputEventMouseButton and e.pressed:
		match e.button_index:
			MOUSE_BUTTON_LEFT:
				if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
					_pick(1)
				else:
					Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			MOUSE_BUTTON_RIGHT:
				_pick(-1)
			MOUSE_BUTTON_WHEEL_UP:
				dist = maxf(2.2, dist - 0.5)
			MOUSE_BUTTON_WHEEL_DOWN:
				dist = minf(10.0, dist + 0.5)
	elif e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		elif Keys.hit(e, "right") or e.keycode == KEY_RIGHT:
			_pick(1)
		elif Keys.hit(e, "left") or e.keycode == KEY_LEFT:
			_pick(-1)

func _process(delta: float) -> void:
	if not own:
		_switch(delta)
	if is_instance_valid(who):
		_place(delta)

## Смена игрока: темнеет, камера уже у другого, земля вокруг готова — светлеет.
func _switch(delta: float) -> void:
	var l := list()
	if next != null and not (next in l):
		next = null
	if next == null and not l.is_empty() and (not is_instance_valid(who) or not (who in l)):
		next = l[0]
	if next != null:
		veil = move_toward(veil, 1.0, delta / DIP)
		if veil >= 1.0 or not is_instance_valid(who):
			veil = 1.0
			who = next
			next = null
			_at = Vector3.INF
			yaw = who.model.global_rotation.y
			pitch = -0.25
			_d = dist
			_wait = 0.0
		return
	if veil > 0.0 and is_instance_valid(who):
		_wait += delta
		var p := who.global_position
		if _wait > 0.12 and (_wait > 2.5 or not ready_at.is_valid() or ready_at.call(p.x, p.z)):
			veil = move_toward(veil, 0.0, delta / DIP)

var _lift := 0.0
func _back(lift: float) -> Vector3:
	return Basis.from_euler(Vector3(maxf(pitch - lift, minf(pitch, -1.35)), yaw, 0)) * Vector3(0, 0, 1)

## Сколько свободного места позади.
func _free(lift: float) -> float:
	var hit: Dictionary = who._ray(_at, _at + _back(lift) * (dist + 0.3))
	return maxf(0.5, _at.distance_to(hit.position) - 0.3) if hit else dist

func _place(delta: float) -> void:
	if drift:
		yaw += delta * 0.10
		pitch = lerpf(pitch, -0.95, 1.0 - exp(-0.5 * delta))
		dist = lerpf(dist, 7.5, 1.0 - exp(-0.35 * delta))
	var c: Vector3 = who.global_position + Vector3(0, lerpf(1.1, 0.6, who.lie_k), 0)
	_at = c if _at == Vector3.INF or _at.distance_to(c) > 12.0 else _at.lerp(c, 1.0 - exp(-12.0 * delta))
	# сзади склон или стена — камера поднимается выше, а не утыкается в спину
	var lift := 0.0
	var best := -1.0
	for l: float in [0.0, 0.3, 0.6, 0.9]:
		var f := _free(l)
		if f > best + 0.4:
			best = f
			lift = l
		if best >= dist * 0.75:
			break
	_lift = lerpf(_lift, lift, 1.0 - exp(-4.0 * delta)) if delta > 0.0 else lift
	var back := _back(_lift)
	var want := _free(_lift)
	# к препятствию — сразу, обратно — плавно
	_d = minf(want, lerpf(_d, want, 1.0 - exp(-6.0 * delta)))
	var xf := Transform3D(Basis(), _at + back * _d).looking_at(_at, Vector3.UP)
	if _from_k < 1.0:
		_from_k = minf(1.0, _from_k + delta / 0.9)
		xf = _from.interpolate_with(xf, smoothstep(0.0, 1.0, _from_k))
	cam.global_transform = xf
