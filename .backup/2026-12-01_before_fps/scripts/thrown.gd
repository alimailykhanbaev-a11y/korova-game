extends Node3D
## Брошенный предмет в полёте (Q). Скорость подобрана так, чтобы он упал ровно туда, куда смотрел прицел.
## Долетел до ровного места — ложится там; стукнулся о стену или дерево — падает под ними.

const SPEED := 3.5             # насколько резко летит слабый бросок
const SPEED_MAX := {"brazier": 11.0, "fuel": 16.0, "berry": 16.5}   # и в полную силу
const G := Vector3(0, -17.0, 0)
const FLAT := 0.6              # на месте круче этого не ложится
const LOST_S := 7.0            # столько летит — улетел в пропасть
const PIT := 6.0               # упал в трещину или ущелье глубже этого — жаровню не достать

var id := ""
var by: CharacterBody3D
var surv: Node
var pos := Vector3.ZERO
var vel := Vector3.ZERO
var start_y := 0.0
var fly_t := 0.0
var bounces := 0
var spin := Vector3.ZERO
var shape: Node3D              # жаровня летит своей моделью

func launch(what: String, s: Node, from: Vector3, target: Vector3, power := 1.0) -> void:
	id = what
	surv = s
	by = s.hero
	pos = from
	start_y = by.global_position.y
	var way := target - from
	var T := clampf(way.length() / lerpf(SPEED, SPEED_MAX.get(id, 16.0), power), 0.12, 1.2)
	vel = way / T - G * T * 0.5
	if id == "fuel":
		shape = surv.fuel.model()
	elif id == "berry":
		shape = surv.berries.model()
	if shape:
		add_child(shape)
		shape.rotation.y = by.cam_yaw + 0.4
		spin = Vector3(-7.0, 1.5, 0)
	global_position = pos

func _physics_process(delta: float) -> void:
	# жаровню за это время вернули герою (завалило проход)
	if id == "brazier" and not surv.brazier.flying:
		queue_free()
		return
	fly_t += delta
	var to := pos + vel * delta + G * delta * delta * 0.5
	vel += G * delta
	var hit: Dictionary = by._ray_ground(pos, to + vel.normalized() * 0.04)
	if hit:
		var n: Vector3 = hit.normal
		pos = hit.position + n * 0.03
		if n.y > FLAT or bounces > 6:
			_land(hit.position, n)
			return
		bounces += 1
		# от стены почти не отскакивает
		vel = vel.bounce(n)
		vel = vel - n * vel.dot(n) * 0.85
		vel.x *= 0.45
		vel.z *= 0.45
	else:
		pos = to
	_show()
	if fly_t > LOST_S or pos.y < start_y - 250.0:
		_lost()

func _show() -> void:
	global_position = pos
	if shape:
		var k := get_physics_process_delta_time()
		shape.rotate_object_local(Vector3.RIGHT, spin.x * k)
		shape.rotate_y(spin.y * k)
	if id == "brazier":
		surv.brazier.ground_pos = pos

func _land(at: Vector3, n: Vector3) -> void:
	var tr: Node3D = surv.brazier.terrain
	var L = tr.lake_at(at.x, at.z)
	if id == "brazier":
		var pit: bool = tr.near_gorge(at.x, at.z, 0.0) or tr.near_crevasse(at.x, at.z, 0.0)
		if pit and at.y < start_y - PIT:
			_lost()
			return
		surv.brazier.landed(at)
	else:
		# в проруби плавает
		if L != null and at.y < L[0].y - 0.3:
			at.y = L[0].y - 0.44
			n = Vector3.UP
		var yaw: float = by.cam_yaw + 0.4
		if id == "fuel":
			surv.fuel.add_thrown(at, n, yaw)
		else:
			surv.berries.add_thrown(at, n, yaw)
	queue_free()

## Улетел туда, откуда не достать. Жаровня на всю игру одна — она возвращается к герою.
func _lost() -> void:
	if id == "brazier":
		if surv.add_item("brazier", 1):
			surv.brazier.rescue(by)
		else:
			surv.brazier.landed(Vector3(by.global_position))
	queue_free()
