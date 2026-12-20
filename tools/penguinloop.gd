extends Node
## Пингвины катаются по кругу (20.12.2026): Godot --path . -- --penguinloop=.shots/penguins --seed=5 --pos=0,-700
## Ускоряет время ×4, ~150 игровых секунд считает на горке 0: сколько проехало, сколько вернулось наверх, не прячется ли кто.
## Кадры (1600×900, без интерфейса): наверху, в спуске, на подъёме.
var main: Node3D
var dir := ""
var cam: Camera3D
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout
func _hide_ui(n: Node) -> void:
	for c in n.get_children():
		if c is CanvasLayer:
			c.visible = false
		_hide_ui(c)
func snap(n: String) -> void:
	var h: CharacterBody3D = main.hero
	if h.downed:
		h.get_up(h.HP_MAX)
	h.hp = h.HP_MAX
	main.survival.warmth = main.survival.WARMTH_MAX
	h.visible = false
	cam.current = true
	_hide_ui(main)
	await wait(0.15)
	RenderingServer.force_draw()
	get_viewport().get_texture().get_image().save_png(dir + "/" + n + ".png")
	print("кадр ", n)
func _ready() -> void:
	await wait(9.0)
	get_window().size = Vector2i(1600, 900)
	DirAccess.make_dir_recursive_absolute(dir)
	_hide_ui(main)
	var T: Node3D = main.terrain
	var H: CharacterBody3D = main.hero
	if main.penguins == null and T.slides.size() > 0:      # Царство льда ещё не загружено — идём к горке 0
		var p0: Vector2 = T.slides[0].p0
		H.global_position = Vector3(p0.x, T.height_at(p0.x, p0.y) + 3.0, p0.y)
		H.velocity = Vector3.ZERO
		main.locations.load_around(H.global_position, 150.0)
		for i in 300:
			if main.penguins != null:
				break
			await wait(0.1)
	var PM: Node3D = main.penguins
	if PM == null or PM.pgs.is_empty():
		print("пингвинов нет")
		get_tree().quit()
		return
	var K: Node3D = main.locations.kingdom
	var I: Dictionary = PM.info[0]
	H.controls_enabled = false
	var mid: Vector3 = K.slide_point(0, 0.5, 0.0)
	H.global_position = mid + I.side * (I.hw + 12.0) + Vector3.UP * 2.0
	H.velocity = Vector3.ZERO
	main.locations.load_around(H.global_position, 150.0)
	for i in 100:
		if T.ready_at(H.global_position.x, H.global_position.z):
			break
		await wait(0.1)
	cam = Camera3D.new()
	cam.far = 2000.0
	cam.fov = 55.0
	add_child(cam)
	cam.make_current()
	var mine: Array = PM.pgs.filter(func(q): return q.slide == 0)
	print("горок ", PM.info.size(), " всего на горках ", PM.n_slide, "; на горке 0: ", mine.size(), " длина ", I.len, " полуширина ", I.hw)
	var last := {}
	var rides := {}
	var tops := {}
	var hid := 0
	Engine.time_scale = 4.0
	for k in 300:                     # 300 × 0,5 с игрового = 150 с
		await wait(0.5)
		for q in mine:
			var was: int = last.get(q.id, -1)
			if q.state == PM.SLIDE and was != PM.SLIDE and was != PM.TUMBLE and was != -1:
				rides[q.id] = int(rides.get(q.id, 0)) + 1
			if was == PM.WALK and q.state == PM.LIE:
				tops[q.id] = int(tops.get(q.id, 0)) + 1
			if q.state == PM.HIDDEN and was != PM.HIDDEN and was != -1:
				hid += 1
			last[q.id] = q.state
		if k % 40 == 0:
			var st := []
			for q in mine:
				st.append("%d:%s s=%d u=%.1f%s" % [q.id, ["H", "W", "L", "S", "St", "T", "I"][q.state], int(q.s), q.u, "↑" if q.climb else ""])
			print("t=", k / 2, " ", st)
	Engine.time_scale = 1.0
	print("за 150 с: заездов ", rides, "; дошли наверх и легли ", tops, "; спрятались ", hid)
	# кадры: наверху, в спуске, на подъёме
	var want := {"top": func(q): return q.state == PM.WALK and not q.climb or q.state == PM.LIE,
		"slide": func(q): return q.state == PM.SLIDE and q.v > 4.0,
		"climb": func(q): return q.state == PM.WALK and q.climb and q.s > 15.0}
	for nm in ["top", "slide", "climb"]:
		var got: Variant = null
		for tries in 120:
			for q in PM.pgs:
				if q.slide >= 0 and q.node != null and want[nm].call(q):
					got = q
					break
			if got != null:
				break
			# пингвина рядом нет — переносим героя к любому подходящему
			for q in PM.pgs:
				if q.slide >= 0 and want[nm].call(q):
					var Ij: Dictionary = PM.info[q.slide]
					H.global_position = q.pos + Ij.side * (Ij.hw + 10.0) + Vector3.UP * 3.0
					H.velocity = Vector3.ZERO
					main.locations.load_around(H.global_position, 120.0)
					break
			await wait(0.25)
		if got == null:
			print("нет кадра ", nm)
			continue
		var Iq: Dictionary = PM.info[got.slide]
		for n in 2:
			var p: Vector3 = got.pos
			if n == 0:
				cam.global_position = p + Iq.side * 3.0 * (1.0 if got.u <= 0.0 else -1.0) + Iq.tdn * 1.5 + Vector3.UP * 1.0
			else:
				cam.global_position = p - Iq.tdn * 6.0 + Iq.side * 2.0 + Vector3.UP * 3.0
			cam.look_at(p + Vector3.UP * 0.3)
			await snap("%s_%d" % [nm, n])
			await wait(0.6)
	get_tree().quit()
