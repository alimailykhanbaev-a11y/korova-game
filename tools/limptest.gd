extends Node
## Проверка физики вялого тела: отлёт как от козла вверх и вниз по склону разной крутизны.
## -- --limptest=1 --seed=5 --nocold --hour=12
## Печатает: дальность, насколько поднялся по земле после приземления, когда остановился,
## и с какой скоростью очнулся (должно быть ~0: на ходу не встаёт).
var main: Node3D
var dir := ""
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout

func slope_deg(x: float, z: float) -> float:
	return rad_to_deg(acos(clampf(main.terrain.normal_at(x, z).y, -1.0, 1.0)))

## Точка рядом с героем с нужной крутизной.
func find_spot(lo: float, hi: float) -> Vector3:
	var c: Vector3 = main.hero.global_position
	for r in range(10, 400, 6):
		for i in 24:
			var a := TAU * i / 24.0
			var x := c.x + cos(a) * r
			var z := c.z + sin(a) * r
			var s := slope_deg(x, z)
			if s >= lo and s <= hi and slope_deg(x + 4, z) >= lo - 6 and slope_deg(x - 4, z) <= hi + 6 and main.terrain.slide_k(x, z) < 0.3:
				return Vector3(x, main.terrain.height_at(x, z), z)
	return Vector3.INF

func run(name: String, p: Vector3, up_hill: bool) -> void:
	var h: CharacterBody3D = main.hero
	var n: Vector3 = main.terrain.normal_at(p.x, p.z)
	var down := Vector3(n.x, 0, n.z)
	down = down.normalized() if down.length() > 0.01 else Vector3.FORWARD
	var d := -down if up_hill else down
	h.global_position = p + Vector3(0, 0.6, 0)
	h.velocity = Vector3.ZERO
	await wait(1.0)
	var start := h.global_position
	h.knock(d * 7.5 + Vector3.UP * 10.5, 0.6, 3.5)
	h.stun_t = 3.5
	h._go_limp()
	var t := 0.0
	var landed := -1.0
	var land_y := 0.0
	var climb := 0.0
	var stop_t := -1.0
	var woke_v := -1.0
	var maxsp := 0.0
	var roll_s := 0.0
	while t < 14.0:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		var sp := h.velocity.length()
		if h.rolling > 0.5:
			roll_s += get_physics_process_delta_time()
		if landed < 0.0 and t > 0.3 and h.is_on_floor():
			landed = t
			land_y = h.global_position.y
		if landed >= 0.0:
			climb = maxf(climb, h.global_position.y - land_y)
			maxsp = maxf(maxsp, sp)
			if sp > 0.6 or not h.is_on_floor():
				stop_t = -1.0
			elif stop_t < 0.0:
				stop_t = t
		if OS.get_cmdline_user_args().has("--trace") and up_hill and name == "очень_крутой" and t > 1.0 and fmod(t, 0.5) < get_physics_process_delta_time():
			print("  t=", snappedf(t, 0.01), " sp=", snappedf(sp, 0.01), " tv=", snappedf(h._limp_tv.length(), 0.01), " rest=", snappedf(h._limp_rest, 0.01), " slow=", snappedf(h._limp_slow, 0.01), " wall=", h.is_on_wall(), " floor=", h.is_on_floor(), " stun=", snappedf(h.stun_t, 0.01), " lie=", snappedf(h.lie_k, 0.01), " y=", snappedf(h.global_position.y, 0.01), " sl=", snappedf(slope_deg(h.global_position.x, h.global_position.z), 1.0))
		if woke_v < 0.0 and h.stun_t <= 0.0:
			woke_v = Vector2(h.velocity.x, h.velocity.z).length()
		if stop_t >= 0.0 and woke_v >= 0.0 and t > stop_t + 1.0:
			break
	var e := h.global_position - start
	print("LIMP ", name, (" вверх" if up_hill else " вниз"), " склон=", snappedf(slope_deg(p.x, p.z), 1.0),
		"° приземлился=", snappedf(landed, 0.01), "с по_земле_вверх=", snappedf(climb, 0.01),
		"м макс_скор_на_земле=", snappedf(maxsp, 0.1), " остановился=", snappedf(stop_t, 0.01),
		"с дальность=", snappedf(Vector2(e.x, e.z).length(), 0.1), "м высота=", snappedf(e.y, 0.1),
		"м очнулся_на_скорости=", snappedf(woke_v, 0.01), " кувырком=", snappedf(roll_s, 0.1), "с склон_где_лёг=", snappedf(slope_deg(h.global_position.x, h.global_position.z), 1.0))
	await wait(1.5)

func _ready() -> void:
	await wait(5.0)
	main.hero.safe_t = 999.0
	var list := [[0.0, 6.0, "ровно"], [18.0, 26.0, "средний"], [30.0, 38.0, "крутой"], [40.0, 55.0, "очень_крутой"]]
	for s in list:
		var p := find_spot(s[0], s[1])
		if p == Vector3.INF:
			print("LIMP ", s[2], ": нет места")
			continue
		await run(s[2], p, true)
		await run(s[2], p, false)
	print("LIMP done")
	get_tree().quit()
