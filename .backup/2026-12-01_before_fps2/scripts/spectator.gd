extends Node3D
## Погиб и ждёт, пока живой подойдёт к костру: смотрит за живыми. Мышь — крутить, левая кнопка — другой игрок.

const Cfg := preload("res://scripts/settings.gd")
var people: Callable           # живые игроки
var who: CharacterBody3D
var cam: Camera3D
var yaw := 0.0
var pitch := -0.25
var _at := Vector3.INF

func setup(get_people: Callable, from_yaw: float) -> void:
	people = get_people
	yaw = from_yaw
	cam = Camera3D.new()
	cam.far = 9000.0
	cam.near = 0.1
	cam.fov = 65
	add_child(cam)
	cam.current = true

func _pick(step: int) -> void:
	var list: Array = people.call()
	if list.is_empty():
		return
	who = list[posmod(list.find(who) + step, list.size())]

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= e.relative.x * 0.004 * Cfg.mouse
		pitch = clampf(pitch - e.relative.y * 0.003 * Cfg.mouse, -1.2, 0.35)
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_pick(1)
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _process(delta: float) -> void:
	if not is_instance_valid(who) or not (who in people.call()):
		who = null
		_pick(0)
		if who == null:
			return
	var c: Vector3 = who.global_position + Vector3(0, 1.1, 0)
	_at = c if _at == Vector3.INF or _at.distance_to(c) > 12.0 else _at.lerp(c, 1.0 - exp(-12.0 * delta))
	var back := Basis.from_euler(Vector3(pitch, yaw, 0)) * Vector3(0, 0, 4.6)
	var hit: Dictionary = who._ray(_at, _at + back)
	if hit:
		back *= maxf(0.15, (_at.distance_to(hit.position) - 0.25) / back.length())
	cam.global_position = _at + back
	cam.look_at(_at, Vector3.UP)
