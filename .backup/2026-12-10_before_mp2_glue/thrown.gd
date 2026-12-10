extends Node3D
## Брошенный предмет в полёте (Q). Скорость подобрана так, чтобы он упал ровно туда, куда смотрел прицел.
## Долетел до ровного места — ложится там; стукнулся о стену или дерево — падает под ними.

const SPEED := 3.5             # насколько резко летит слабый бросок
const SPEED_MAX := {"brazier": 11.0, "fuel": 16.0, "berry": 16.5}   # и в полную силу
const G := Vector3(0, -17.0, 0)
const FLAT := 0.6              # на месте круче этого не ложится
const LOST_S := 7.0            # столько летит — улетел в пропасть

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
var glow := 0.0                # горящая сосулька: сколько ещё светить
var nid := ""                  # сеть: номер брошенной вещи
var vis_only := false          # сеть: чужой бросок — только полёт, вещь появится по сообщению о посадке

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
	elif surv.loot and surv.loot.ITEMS.has(id):
		shape = surv.loot.model(id)
	if shape:
		add_child(shape)
		shape.rotation.y = by.cam_yaw + 0.4
		spin = Vector3(-7.0, 1.5, 0)
	global_position = pos

func _physics_process(delta: float) -> void:
	# жаровня за это время оказалась в лагере (завалило проход)
	if id == "brazier" and not surv.brazier.flying:
		queue_free()
		return
	fly_t += delta
	var to := pos + vel * delta + G * delta * delta * 0.5
	vel += G * delta
	if vel.length() > HIT_SPEED and not vis_only and _hit_player(to):
		return
	var hit: Dictionary = by._ray_ground(pos, to + vel.normalized() * 0.04)
	if hit:
		var n: Vector3 = hit.normal
		pos = hit.position + n * 0.03
		if (n.y > FLAT and not hit.collider is CharacterBody3D) or bounces > 6:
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

const HIT_SPEED := 4.5         # медленнее — просто положили рядом
const BODY_R := 0.52
var _bumped := []
## Попал в другого игрока: тот падает оглушённый, вещь отскакивает.
func _hit_player(to: Vector3) -> bool:
	if not surv.people.is_valid():
		return false
	for h: CharacterBody3D in surv.people.call():
		if h == by or h in _bumped or h.dead:
			continue
		var base := h.global_position
		var q := Geometry3D.get_closest_points_between_segments(pos, to, base + Vector3(0, 0.35, 0), base + Vector3(0, 1.05, 0))
		if q[0].distance_to(q[1]) > BODY_R:
			continue
		_bumped.append(h)
		h.stun(vel.normalized())
		pos = q[0]
		vel = Vector3(-vel.x * 0.22, 2.0, -vel.z * 0.22)
		_show()
		return true
	return false

func _show() -> void:
	global_position = pos
	if shape:
		var k := get_physics_process_delta_time()
		shape.rotate_object_local(Vector3.RIGHT, spin.x * k)
		shape.rotate_y(spin.y * k)
	if id == "brazier":
		surv.brazier.ground_pos = pos

func _land(at: Vector3, n: Vector3) -> void:
	if vis_only:
		queue_free()
		return
	var tr: Node3D = surv.brazier.terrain
	var L = tr.lake_at(at.x, at.z)
	if id == "brazier":
		surv.brazier.landed(at)
	else:
		# в проруби плавает
		if L != null and at.y < L[0].y - 0.3:
			at.y = L[0].y - 0.44
			n = Vector3.UP
		var yaw: float = by.cam_yaw + 0.4
		if id == "fuel":
			surv.fuel.add_thrown(at, n, yaw)
		elif id == "berry":
			surv.berries.add_thrown(at, n, yaw)
		else:
			surv.loot.add_thrown(id, at, n, yaw, glow)
		if nid != "" and surv.netitems != null:
			surv.netitems.on_land(nid, id, at, n, yaw, glow)
	queue_free()

## Не долетел ни до чего (провалился сквозь землю). Жаровня на всю игру одна — ложится на землю в этом месте.
func _lost() -> void:
	if vis_only:
		queue_free()
		return
	if nid != "" and surv.netitems != null:
		surv.netitems.on_lost(nid)
	if id == "brazier":
		var tr: Node3D = surv.brazier.terrain
		surv.brazier.landed(Vector3(pos.x, tr.height_at(pos.x, pos.z), pos.z))
	queue_free()
