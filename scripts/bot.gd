extends Node
## [тест] Бот — второй такой же герой, ходит за игроком; старая версия стоит статуей у старта.
## Только в проверочной сборке (main.gd).

const Hero := preload("res://scripts/hero.gd")
const HeroOld := preload("res://scripts/hero_old.gd")     # старая версия — для сравнения
const NEAR := 2.6              # ближе не подходит
const FAR := 4.0               # дальше — идёт следом
const RUN_FROM := 8.0
const LOST := 45.0             # совсем отстал — появляется рядом
const STUCK_S := 6.0

var target: CharacterBody3D
var body: CharacterBody3D
var terrain: Node3D
var going := false
var stuck_t := 0.0
var statue := false
var still_t := 0.0

var main: Node3D               # задаёт main.gd
var fire_t := 0.0              # игрок погиб: сколько уже идём к костру
const FIRE_S := 14.0           # дольше не идёт — появляется у костра

var side := 1.0                # с какой стороны от игрока появляется

func setup(player: CharacterBody3D, tr: Node3D, old := false) -> void:
	if old:
		side = -1.0
	target = player
	terrain = tr
	body = HeroOld.new() if old else Hero.new()
	body.remote = true
	if not old:
		body.jacket = Color(0.36, 0.62, 0.30)
		body.jacket_trim = Color(0.24, 0.46, 0.22)
	add_child(body)
	body.terrain = tr
	body.no_grip = tr.no_grip
	var p := player.global_position + Vector3(1.6 * side, 0, -2.6)
	body.global_position = Vector3(p.x, tr.height_at(p.x, p.z) + 0.6, p.z)
	statue = old
	if not old:
		add_to_group("bot")      # в сценках — второй игрок
		var n := get_tree().get_nodes_in_group("bot").size()
		body.nick = "Бот" if n == 1 else "Бот %d" % n
		# удар ледорубами по игроку
		body.struck.connect(func(d: Node3D, dir: Vector3) -> void:
			if d is CharacterBody3D:
				d.stun(dir))
	body.model.rotation.y = atan2(p.x - player.global_position.x, p.z - player.global_position.z)
	# камера игрока не натыкается на бота
	player.spring.add_excluded_object(body.get_rid())
	var tag := Label3D.new()
	tag.text = "Старая версия" if old else body.nick
	tag.add_to_group("nametag")     # в густом тумане дальше 8 м гаснет (fog_fx.gd)
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.font_size = 48
	tag.outline_size = 14
	tag.pixel_size = 0.004
	tag.position = Vector3(0, 1.65, 0)
	body.add_child(tag)

func _physics_process(delta: float) -> void:
	if body == null or not is_instance_valid(target) or body.in_scene if not statue else body == null:
		return
	if statue:
		# встал на землю, руки успокоились — замер
		still_t += delta
		if still_t > 3.0 and body.is_on_floor():
			body.set_physics_process(false)
			set_physics_process(false)
		return
	body.helping = null
	if body.limp():
		body.auto_walk = false
		return
	var goal := target.global_position
	# кто-то лежит без сознания — бежит поднимать
	var friend: CharacterBody3D = main.downed_near(body, 400.0) if main != null else null
	if friend != null:
		goal = friend.global_position
		if body.global_position.distance_to(goal) < body.HELP_R - 0.3:
			body.helping = friend
			body.auto_walk = false
			going = false
			stuck_t = 0.0
			return
	if friend != null:
		fire_t = 0.0
	elif target.dead and main != null and main.camp != null:
		# друг погиб — идёт к костру, чтобы тот ожил
		fire_t += delta
		goal = main.camp.fire_at
		if fire_t > FIRE_S:
			fire_t = 0.0
			var q: Vector3 = main.camp.spot(0)
			body.global_position = Vector3(q.x, terrain.height_at(q.x, q.z) + 0.3, q.z)
			body.velocity = Vector3.ZERO
			body.arm_ready = false
	else:
		fire_t = 0.0
	var to := goal - body.global_position
	var flat := Vector2(to.x, to.z).length()
	body.on_ice = target.on_ice
	body.steps_k = clampf(1.0 - flat / 18.0, 0.0, 0.7)
	if friend != null:
		going = flat > 1.2
	elif flat > FAR:
		going = true
	elif flat < NEAR:
		going = false
	var yaw := atan2(-to.x, -to.z)
	body.auto_yaw = yaw
	body.auto_walk = going
	body.auto_run = flat > RUN_FROM or target.dead or friend != null
	if not going and flat > 0.3:
		# стоит — смотрит на игрока
		body.model.rotation.y = lerp_angle(body.model.rotation.y, yaw, minf(1.0, 5.0 * delta))
	# упёрся — подпрыгивает, долго не может пройти — появляется рядом с игроком
	var sp := Vector2(body.velocity.x, body.velocity.z).length()
	if going and sp < 1.0 and body.knock_t <= 0.0:
		stuck_t += delta
		if body.is_on_floor() and fmod(stuck_t, 0.8) < delta and stuck_t > 0.4:
			body.jump_once = true
	else:
		stuck_t = maxf(0.0, stuck_t - delta * 2.0)
	var fell: bool = body.global_position.y < terrain.alt0 - 40.0
	if friend != null:
		# не может дойти — появляется рядом с другом
		if fell or stuck_t > STUCK_S:
			stuck_t = 0.0
			body.global_position = friend.global_position + Vector3(1.0 * side, 0.6, 0.6)
			body.velocity = Vector3.ZERO
			body.arm_ready = false
		return
	if target.dead or target.limp():
		return
	if fell or to.length() > LOST or (stuck_t > STUCK_S and to.length() > 6.0):
		_come()

## [тест] L — подходит и бьёт игрока.
func punch() -> void:
	if body.limp() or target.limp():
		return
	if body.global_position.distance_to(target.global_position) > 5.5:
		_come()
		await get_tree().create_timer(0.6).timeout
	var to := target.global_position - body.global_position
	body.model.rotation.y = atan2(-to.x, -to.z)
	body.strike_at = target
	body.anchor = target.global_position + Vector3(0, 0.8, 0)
	body.miss_dir = to.normalized()
	body.grip = body.G_STRIKE
	body.grip_t = 0.0

## Появиться позади игрока, когда тот твёрдо стоит на земле.
func _come() -> void:
	if target.flying or not target.is_on_floor() or target.in_water:
		return
	var back: Vector3 = Basis(Vector3.UP, target.cam_yaw + 0.4 * side) * Vector3(0, 0, 2.6)
	for p: Vector3 in [target.global_position + back, target.global_position + back.rotated(Vector3.UP, 1.2 * side), target.global_position + back.rotated(Vector3.UP, 2.0 * side)]:
		# под ногами должна быть опора, и между нами — ничего
		var ground: Dictionary = target._ray_ground(p + Vector3.UP * 2.0, p - Vector3.UP * 2.0)
		if ground.is_empty() or ground.normal.y < 0.75:
			continue
		var mid := target.global_position + Vector3.UP * 0.8
		if not target._ray(mid, ground.position + Vector3.UP * 0.8).is_empty():
			continue
		body.global_position = ground.position + Vector3.UP * 0.3
		body.velocity = Vector3.ZERO
		body.knock_t = 0.0
		body.arm_ready = false
		stuck_t = 0.0
		return
