extends Node
## Заставка новой игры (~26 с): вечер (корова в загоне, герой закрывает калитку, машет, уходит в избушку, в окне свет) → ночь (свет гаснет, «Z» из окна, храп) → утро (рассвет, потягивается,
## загон пуст, «?», грустный тромбон) → затемнение, управление возвращается у загона.
## Любая клавиша / клик / Esc — пропустить, но не раньше SKIP_AFTER (3.5 с). Не показывается при загрузке сохранения, в сетевой игре и в проверках (кроме --intro).
##
## КАК ВСТАВИТЬ НОВУЮ СЦЕНУ (например, между ночью и утром):
##   1) добавить в SCENES строку [«имя», длина_сек] в нужное место;
##   2) написать _s_имя_start() (расставить героя, корову, время суток) и _s_имя(st, dt) (st — секунды сцены);
##   3) затемнение между сценами делается само (текста в заставке нет), конец — _finish().
## Каждая сцена сама ставит всех при старте, поэтому порядок можно менять; проверка одной сцены: INTRO_SCENE=night.
##
## Герой — настоящий, в режиме «сценки» (in_scene, auto_walk/auto_yaw/pace, act-позы, jump_once): тот же бег и прыжок,
## что в игре. Корова — Cow.glb + CowMesh.smooth, как в меню.
const CowMesh := preload("res://scripts/cow_mesh.gd")
const FONT := preload("res://assets/fonts/PlaypenSans.ttf")
const COW_H := 1.9
const SCENES := [["evening", 9.0], ["night", 5.0], ["morning", 40.0]]     # у последней сцены длина — страховка: она заканчивается сама (end_fade)
const WALK_PACE := 0.85               # спокойный шаг (WALK × это)
const FADE_IN := 0.9
const FADE_OUT := 0.7
const ACT_ZERO := {"lean": 0.0, "side": 0.0, "crouch": 0.0, "hy": 0.0, "hp": 0.0, "hr": 0.0, "arms": 0.0, "fwd": 0.0, "stance": 0.0}

var main: Node3D
var hero: CharacterBody3D
var cabin: Node3D
var pen: Node3D
var O := Vector3.ZERO                 # точка SPAWN: от неё считаются все места
var t := 0.0
var scene_i := -1
var scene_t := 0.0
var done := false
var hour0 := 8.0
var layer: CanvasLayer
var black: ColorRect
var cam: Camera3D
var cow: Node3D
var anim: AnimationPlayer
var cow_k := 1.0
var cow_yaw := 0.0
var follow_was: Node3D
var gate_tw: Tween
var fx: Array = []                    # летящие сердечки и «Z»: [узел, возраст, срок, старт-позиция, снос, рост]
var spawn_cd := 0.0
var q_mark: Label3D
var snd := {}
var flags := {}                       # отметки «уже сделано» внутри сцены
var path_i := 0
var fill: OmniLight3D
var end_fade := -1.0                  # >= 0: идёт финальное затемнение (сек)
const END_FADE_OUT := 0.4
const END_FADE_IN := 0.5
var bots_col := {}
var shown := 0.0                      # сколько секунд заставка уже на экране
const SKIP_AFTER := 3.5               # раньше пропустить нельзя (пробел при входе не проматывает)
var bots: Array = []                  # проверочные боты-напарники (только отладка): на время заставки прячем

# ---------- старт ----------
func start(m: Node3D) -> void:
	main = m
	hero = m.hero
	main.intro_on = true
	cabin = m.cabin_node
	pen = m.pen
	hour0 = m.atmo.hour
	O = m.terrain.spawn_point()
	# друзья, пока у нас заставка, видят нас стоящим на земле там, где мы потом появимся (у калитки)
	main.intro_pose = hero.net_pack()
	main.intro_pose[0] = _end_pos()
	main.intro_pose[1] = Vector3.ZERO
	main.intro_pose[2] = PI
	main.intro_pose[3] = PI
	main.intro_pose[5] = true
	layer = CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	black = ColorRect.new()
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	black.color = Color(0.02, 0.03, 0.06, 1.0)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(black)
	for c in m.get_children():
		var sc: Script = c.get_script()
		if sc != null and sc.resource_path.ends_with("/bot.gd"):
			for b in c.get_children():
				if b is Node3D and b.visible:
					b.visible = false
					bots.append(b)
					if b is CollisionObject3D:       # спрятанный бот не должен подпирать героя
						bots_col[b] = [b.collision_layer, b.collision_mask]
						b.collision_layer = 0
						b.collision_mask = 0
	hero.controls_enabled = false
	hero.in_scene = true
	hero.no_axes = true         # в заставке руки пустые
	hero.velocity = Vector3.ZERO
	_show_puppets(false)       # по сети: друзья прячутся, пока идёт заставка
	_cow()
	cam = Camera3D.new()
	cam.fov = 55.0
	cam.far = 3000.0
	add_child(cam)
	cam.current = true
	follow_was = m.atmo.follow
	m.atmo.follow = cam
	for n: Control in m.hud_own:
		n.visible = false
	m.prompt.visible = false
	m.clock.visible = false
	m.crosshair.visible = false
	q_mark = _label3d("?", Color(1.0, 0.9, 0.3), 0.012)
	q_mark.visible = false
	hero.add_child(q_mark)
	q_mark.position = Vector3(0, 2.15, 0)
	snd["snore"] = _player("res://assets/sounds/snore.ogg", -14.0)
	snd["trombone"] = _player("res://assets/sounds/sad_trombone.ogg", -10.0)
	snd["door"] = _player("res://assets/sounds/door_open.ogg", -8.0)
	_audio_init()
	var want := OS.get_environment("INTRO_SCENE")
	for i in SCENES.size():
		if SCENES[i][0] == want:
			scene_i = i - 1
			for j in i:
				t += SCENES[j][1]
	_shots_init()
	_next_scene()

## Где герой стоит в конце заставки: перед калиткой; по сети у каждого своё место, чтобы не стоять друг в друге.
const END_SPOTS := [Vector2(12.5, 2.5), Vector2(13.4, 1.9), Vector2(12.1, 1.5), Vector2(14.2, 1.2)]
func _end_pos() -> Vector3:
	var e: Vector2 = END_SPOTS[(Net.slot_of(Net.my_id()) if Net.active else 0) % END_SPOTS.size()]
	return G(e.x, e.y)

func _player(path: String, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = load(path)
	p.volume_db = db
	add_child(p)
	return p


func _label3d(txt: String, col: Color, px: float) -> Label3D:
	var l := Label3D.new()
	l.text = txt
	l.font = FONT
	l.font_size = 96
	l.pixel_size = px
	l.modulate = col
	l.outline_size = 14
	l.outline_modulate = Color(0.1, 0.08, 0.15, 0.9)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.shaded = false
	l.fixed_size = false
	return l

func _cow() -> void:
	cow = (load("res://assets/animals/Cow.glb") as PackedScene).instantiate()
	add_child(cow)
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in cow.find_children("*", "MeshInstance3D", true, false):
		var bb := (cow.global_transform.affine_inverse() * mi.global_transform) * mi.get_aabb()
		box = bb if first else box.merge(bb)
		first = false
	cow_k = COW_H / maxf(box.size.y, 0.001)
	for mi: MeshInstance3D in cow.find_children("*", "MeshInstance3D", true, false):
		mi.mesh = CowMesh.smooth(mi.mesh)
	anim = cow.find_child("AnimationPlayer", true, false)
	if anim != null:
		for a in ["Walk", "Idle", "Idle_2", "Idle_Headlow", "Eating", "Gallop"]:
			if anim.has_animation(a):
				anim.get_animation(a).loop_mode = Animation.LOOP_LINEAR
		anim.play("Idle")

func _cow_play(nm: String, speed := 1.0) -> void:
	if anim == null or not anim.has_animation(nm):
		return
	anim.speed_scale = speed
	if anim.current_animation != nm:
		anim.play(nm, 0.25)

func _place_cow(p: Vector3, hop := 0.0) -> void:
	cow.position = p + Vector3(0, hop, 0)
	cow.rotation.y = cow_yaw
	cow.scale = Vector3.ONE * cow_k

# ---------- места ----------
func G(x: float, z: float, dy := 0.0) -> Vector3:
	return Vector3(O.x + x, main.terrain.height_at(O.x + x, O.z + z) + dy, O.z + z)

## Высоты камеры — от земли в точке (чтобы не уйти под склон).
func C(x: float, z: float, h: float) -> Vector3:
	return G(x, z, h)

func _yaw_to(from: Vector3, to: Vector3) -> float:
	return atan2(-(to.x - from.x), -(to.z - from.z))

# ---------- герой ----------
## Идти к точке; true — пришёл.
func _go(p: Vector3, pace: float, run := false, stop_r := 0.3) -> bool:
	var d := p - hero.global_position
	d.y = 0.0
	if d.length() < stop_r:
		hero.auto_walk = false
		return true
	hero.pace = pace
	hero.auto_run = run
	hero.auto_yaw = atan2(-d.x, -d.z)
	hero.auto_walk = true
	hero.face_yaw = INF
	return false

## Встать и смотреть в сторону yaw.
func _stand(yaw: float) -> void:
	hero.auto_walk = false
	hero.face_yaw = yaw

func _hero_put(p: Vector3, yaw: float, vis := true) -> void:
	hero.global_position = p + Vector3(0, 0.15, 0)
	hero.velocity = Vector3.ZERO
	hero.model.rotation.y = yaw
	hero.auto_walk = false
	hero.auto_run = false
	hero.face_yaw = yaw
	hero.visible = vis
	hero.act = ACT_ZERO.duplicate()
	hero._act_x = {}
	hero._act_v = {}
	hero.pace = 1.0

func _cow_go(p: Vector3, speed: float, dt: float) -> bool:
	var d := p - cow.position
	d.y = 0.0
	if d.length() < 0.12:
		return true
	cow_yaw = lerp_angle(cow_yaw, atan2(d.x, d.z), minf(1.0, dt * 5.0))
	var q := cow.position + d.normalized() * minf(speed * dt, d.length())
	q.y = main.terrain.height_at(q.x, q.z)
	_place_cow(q)
	return false

func _set_hour(h: float) -> void:
	main.atmo.hour = h
	main.atmo._update(0.0)

func _once(key: String) -> bool:
	if flags.has(key):
		return false
	flags[key] = true
	return true

func _door(open: float) -> void:
	cabin.set_door(open)

func _door_tween(open: float, secs := 1.0) -> void:
	snd["door"].play()
	var from: float = -cabin.doors[0].rotation.y / 1.9
	var tw := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_method(_door, from, open, secs)

func _gate(open: bool, secs := 1.3) -> void:
	if gate_tw != null:
		gate_tw.kill()
	gate_tw = pen.swing(pen.OPEN if open else 0.0, secs)

# ---------- сцены ----------
func _next_scene() -> void:
	scene_i += 1
	scene_t = 0.0
	flags = {}
	path_i = 0
	if fill != null:
		fill.queue_free()
		fill = null
	if scene_i >= SCENES.size():
		_finish()
		return
	for f in fx:
		if is_instance_valid(f[0]):
			f[0].queue_free()
	fx.clear()
	call("_s_" + SCENES[scene_i][0] + "_start")
	_audio_scene(SCENES[scene_i][0])

# --- 1. Вечер: корова в загоне, герой закрывает калитку, машет и уходит в избушку ---
var ev_wp: Array = []

func _s_evening_start() -> void:
	_set_hour(17.4)
	cabin.lit_override = -1.0
	_door(0.0)
	_gate(true, 0.01)
	cow.visible = true
	hero.visible = true
	_hero_put(G(10.2, 2.4), _yaw_to(G(10.2, 2.4), G(11.6, 3.2)))
	cow_yaw = PI                       # мордой к калитке
	_place_cow(G(13.0, 7.4))
	_cow_play("Eating")
	ev_wp = [G(1.6, 1.6), G(0.0, 2.4), G(0.0, 4.35)]

func _s_evening(st: float, _dt: float) -> void:
	_set_hour(lerpf(17.4, 19.3, smoothstep(0.0, 9.0, st)))
	if st < 0.9:
		pass
	elif st < 2.3:
		_stand(_yaw_to(hero.global_position, G(11.6, 3.0)))
		hero.act = {"fwd": 0.7, "lean": -0.1}
		if _once("gate"):
			_gate(false, 1.2)
			snd["creak"].play()
	elif st < 3.7:
		_stand(_yaw_to(hero.global_position, cow.position))
		hero.act = {"arms": 0.9 + 0.35 * sin(st * 11.0), "side": 0.06 * sin(st * 5.5)}
	else:
		if _once("rel"):
			hero.act = ACT_ZERO.duplicate()
		var i: int = flags.get("hp", 0)
		if hero.visible and i < ev_wp.size():
			if _go(ev_wp[i], WALK_PACE, false, 0.35):
				flags["hp"] = i + 1
		else:
			hero.auto_walk = false
		var dd := Vector2(hero.global_position.x - O.x, hero.global_position.z - O.z).distance_to(Vector2(0, 4.4))
		if dd < 4.5 and _once("dooropen"):
			_door_tween(1.0, 1.0)
		if dd < 0.7 and hero.visible and i >= 2:
			hero.visible = false
			hero.auto_walk = false
			flags["in_t"] = st
		if flags.has("in_t"):
			var it: float = st - flags["in_t"]
			if it > 0.5 and _once("doorclose"):
				_door_tween(0.0, 0.8)
			if it > 1.0:
				cabin.lit_override = 0.12 + 0.88 * smoothstep(1.0, 2.0, it)
	if st < 3.7:
		_cam_shot(C(16.5, -1.2, 1.5), C(15.2, -1.8, 1.6), G(11.8, 4.6, 1.0), G(12.0, 4.8, 1.1), st / 3.7)
	else:
		_cam_shot(C(-4.5, -4.2, 1.9), C(-3.0, -3.8, 2.2), G(0.5, 4.2, 1.5), G(1.5, 4.8, 2.0), clampf((st - 3.7) / 4.5, 0.0, 1.0))

# --- 3. Ночь ---
func _s_night_start() -> void:
	_set_hour(1.2)
	cabin.lit_override = 1.0
	_door(0.0)
	_gate(false, 0.01)
	hero.visible = false
	hero.auto_walk = false
	cow.visible = true
	cow_yaw = atan2(0.0, -1.0)
	_place_cow(G(13.2, 7.6))
	_cow_play("Idle_Headlow", 0.5)
	spawn_cd = 0.6
	fill = OmniLight3D.new()                 # «лунный» подсвет, чтобы корова в загоне была видна
	fill.light_color = Color(0.55, 0.65, 1.0)
	fill.light_energy = 2.0
	fill.omni_range = 14.0
	fill.shadow_enabled = false
	add_child(fill)
	fill.global_position = G(15.0, 5.0, 2.5)

func _s_night(st: float, dt: float) -> void:
	_set_hour(1.2 + st * 0.03)
	cabin.lit_override = 1.0 - smoothstep(0.4, 1.4, st)
	if st > 0.5 and _once("snore"):
		snd["snore"].play()
	spawn_cd -= dt
	if spawn_cd <= 0.0 and st > 1.0:
		spawn_cd = 0.95
		_zzz(cabin.global_position + Vector3(6.4, 2.2, -2.0))
	_cam_shot(C(17.5, 0.8, 2.0), C(16.5, 1.4, 2.1), G(10.5, 7.2, 1.6), G(9.5, 7.6, 2.4), st / 5.0)

# --- (4. сюда вставляется пользовательская сцена между ночью и утром, см. шапку файла) ---

# --- Утро: рассвет, герой выходит, загон пуст, «?», тромбон, плашка ---
func _s_morning_start() -> void:
	if snd["snore"].playing:             # храп длиннее ночи: утром плавно стихает
		create_tween().tween_property(snd["snore"], "volume_db", -60.0, 0.8)
	_set_hour(5.1)
	cabin.lit_override = -1.0
	_door(0.0)
	_gate(true, 0.01)
	cow.visible = false
	hero.visible = false
	_hero_put(G(0.0, 4.35), PI, false)
	q_mark.visible = false

func _s_morning(st: float, _dt: float) -> void:
	_set_hour(5.1 + 1.9 * smoothstep(0.0, 8.0, st))
	var at_gate := _end_pos()            # прямо перед открытой калиткой
	if st > 3.5 and _once("open"):
		_door_tween(1.0, 1.0)
	if st > 4.0 and _once("out"):
		hero.visible = true
		_hero_put(G(0.0, 4.35), PI)
	if st > 4.2 and not flags.has("arr"):
		if flags.has("cl") == false and st > 5.2:
			flags["cl"] = true
			_door_tween(0.0, 0.9)
		var mw := [G(0.2, 1.2), G(3.0, 0.2), G(11.2, 0.6), at_gate]     # подходит к калитке спереди, а не вдоль забора
		var mi: int = flags.get("mw", 0)
		if mi < mw.size():
			var last: bool = mi == mw.size() - 1
			var pc := WALK_PACE
			if last:                      # у калитки замедляется, чтобы не проскочить
				pc *= clampf(hero.global_position.distance_to(mw[mi]) / 1.6, 0.35, 1.0)
			if _go(mw[mi], pc, false, 0.25 if last else 0.5):
				flags["mw"] = mi + 1
				if mi + 1 >= mw.size():
					flags["arr"] = true
					flags["arr_t"] = st
	if flags.has("arr"):
		var a: float = st - flags["arr_t"]
		_stand(PI)
		hero.cam_yaw = PI
		hero.cam_pitch = -0.25
		if a > 0.2:
			q_mark.visible = true
			q_mark.position.y = 2.15 + 0.06 * sin(a * 6.0)
		if a > 0.5 and a < 2.3:
			hero.act = {"hy": 0.9 * sin((a - 0.5) * 3.5), "hp": 0.05}
		elif a >= 2.3:
			if _once("sad"):
				snd["trombone"].play()
				_audio_sad()
			q_mark.visible = a < 2.6
			hero.act = {"lean": -0.15, "hp": -0.4, "crouch": 0.15, "hy": 0.0}
		if a > 3.4 and end_fade < 0.0:
			end_fade = 0.0           # оглянулся, пауза ~1 с: быстро в чёрное, под ним отдаём управление
	# камера: рассвет → дверь → у загона
	if st < 3.7:
		_cam_shot(C(3.5, -0.5, 1.0), C(4.5, -0.4, 1.2), G(40.0, 14.0, 5.0), G(40.0, 14.0, 7.5), st / 3.7)
	elif not flags.has("arr"):
		var lk := G(0.3, 3.6, 1.5).lerp(hero.global_position + Vector3(0, 1.0, 0), smoothstep(4.4, 5.6, st))
		_cam_shot(C(-3.0, -1.8, 1.5), C(-1.0, -2.6, 1.7), lk, lk, clampf((st - 3.7) / 3.0, 0.0, 1.0))
	else:
		var k := smoothstep(0.0, 1.2, st - flags["arr_t"])
		var cp := C(8.0, -2.2, 1.6).lerp(C(9.0, -0.6, 1.4), k)
		var lp := G(11.0, 1.2, 1.2).lerp(G(12.6, 5.2, 1.0), k)
		_cam_shot(cp, cp, lp, lp, 0.0)

# ---------- звук: фон природы и мелодия ----------
## Фон игры (ambience.gd) в заставке тих (-26 дБ) и плавно догоняет час, а час тут прыгает, поэтому на заставку он глушится (hush),
## а свои слои ставятся громкостью сразу при смене сцены. Мелодии: tools/make_music.py intro; звуки: tools/make_sounds.py intro.
## Записи: мычание, скрип, хор — свои (синтез); сова, птицы, сверчки, ветер — из игры.
const BED_DB := {   # сцена: [ветер, сверчки, утренний хор]  (дБ, -80 = выключено)
	"evening": [-23.0, -42.0, -80.0],
	"night": [-27.0, -21.0, -80.0],
	"morning": [-26.0, -80.0, -34.0],
}
const MUSIC_INTRO_DB := -15.0
var beds := {}                        # слои природы: имя -> плеер
var music_i: AudioStreamPlayer
var music_i_db := MUSIC_INTRO_DB
var bird_cd := 1.5
var out_tw: Tween

func _bed(path: String) -> AudioStreamPlayer:
	var st: AudioStreamOggVorbis = load(path).duplicate()
	st.loop = true
	var p := AudioStreamPlayer.new()
	p.stream = st
	p.volume_db = -80.0
	add_child(p)
	p.play(randf() * st.get_length())
	return p

func _audio_init() -> void:
	Ambience.hush = 1.0
	snd["creak"] = _player("res://assets/sounds/gate_creak.ogg", -12.0)
	snd["moo"] = _player("res://assets/sounds/cow_moo.wav", -14.0)
	snd["owl"] = _player("res://assets/sounds/owl.ogg", -17.0)
	snd["bird"] = _player("res://assets/sounds/bird1.ogg", -24.0)
	beds["wind"] = _bed("res://assets/sounds/wind_loop.ogg")
	beds["crickets"] = _bed("res://assets/sounds/crickets_loop.ogg")
	beds["chorus"] = _bed("res://assets/sounds/dawn_chorus.ogg")
	music_i = AudioStreamPlayer.new()
	music_i.volume_db = -80.0
	if AudioServer.get_bus_index("Music") >= 0:
		music_i.bus = "Music"
	add_child(music_i)

## Смена сцены: слои природы встают сразу (сцены разделены чернотой), мелодия сцены начинается заново.
func _audio_scene(nm: String) -> void:
	var db: Array = BED_DB.get(nm, [-80.0, -80.0, -80.0])
	beds["wind"].volume_db = db[0]
	beds["crickets"].volume_db = db[1]
	beds["chorus"].volume_db = -80.0
	if db[2] > -79.0:                                    # утренний хор разгорается за ~2 с, как рассвет
		create_tween().tween_property(beds["chorus"], "volume_db", db[2], 2.0)
	bird_cd = 3.0 if nm == "morning" else 1.0
	var mi := scene_i + 1
	var path := "res://assets/sounds/music_intro%d.ogg" % mi
	if ResourceLoader.exists(path):
		music_i.stream = load(path)
		music_i_db = MUSIC_INTRO_DB if nm != "night" else MUSIC_INTRO_DB - 2.0
		music_i.volume_db = music_i_db
		music_i.play()
	if OS.has_environment("INTRO_AUDIOLOG"):
		get_tree().create_timer(0.3).timeout.connect(_audio_log.bind(nm))

func _audio_log(nm: String) -> void:
	if not is_instance_valid(self) or done:
		return
	var on: Array = []
	for k in beds:
		if beds[k].playing and beds[k].volume_db > -60.0:
			on.append(k)
	if music_i.playing:
		on.append("music")
	print("[заставка-звук] ", nm, ": слышно ", on, " Ambience.hush=", Ambience.hush)

## Разовые звуки по сценам: вечерние птицы, мычание, сова.
func _audio_tick(dt: float) -> void:
	var nm: String = SCENES[scene_i][0]
	bird_cd -= dt
	if nm == "evening" and bird_cd <= 0.0 and scene_t < 8.0:
		bird_cd = randf_range(2.0, 4.5)
		snd["bird"].stream = load("res://assets/sounds/bird%d.ogg" % (1 + randi() % 5))
		snd["bird"].pitch_scale = randf_range(0.9, 1.1)
		snd["bird"].volume_db = randf_range(-27.0, -21.0)
		snd["bird"].play()
	elif nm == "morning" and bird_cd <= 0.0 and not flags.has("sad"):
		bird_cd = randf_range(4.0, 9.0)               # редко: одна-две птички с паузами
		snd["bird"].stream = load("res://assets/sounds/bird%d.ogg" % (1 + randi() % 5))
		snd["bird"].pitch_scale = randf_range(1.0, 1.25)
		snd["bird"].volume_db = randf_range(-30.0, -24.0)
		snd["bird"].play()
	if nm == "evening" and scene_t > 1.6 and _once("moo1"):
		snd["moo"].pitch_scale = 1.0
		snd["moo"].play()
	if nm == "night" and scene_t > 2.4 and _once("owl"):
		snd["owl"].play()

## Тромбон: птицы и мелодия обрываются/затихают, чтобы он был слышен.
func _audio_sad() -> void:
	var tw := create_tween().set_parallel(true)
	tw.tween_property(music_i, "volume_db", -80.0, 0.25)
	tw.tween_property(beds["chorus"], "volume_db", -80.0, 0.6)
	tw.tween_property(beds["wind"], "volume_db", -40.0, 0.8)

## Конец или пропуск: всё гаснет за ~0.5 с (кроме храпа и тромбона при естественном конце).
func _audio_out() -> void:
	if out_tw != null:
		return
	Ambience.hush = 0.0
	out_tw = create_tween().set_parallel(true)
	for p in [music_i, beds["wind"], beds["crickets"], beds["chorus"], snd["bird"], snd["owl"]]:
		out_tw.tween_property(p, "volume_db", -80.0, 0.5)

# ---------- эффекты ----------
func _zzz(p: Vector3) -> void:
	var l := _label3d("Z", Color(0.85, 0.92, 1.0), 0.006)
	add_child(l)
	l.global_position = p
	fx.append([l, 0.0, 3.2, p, Vector3(1.3, 0, 0.4), 1.4])

func _fx_tick(dt: float) -> void:
	for f in fx.duplicate():
		var n: Node3D = f[0]
		if not is_instance_valid(n):
			fx.erase(f)
			continue
		f[1] += dt
		var k: float = f[1] / f[2]
		if k >= 1.0:
			n.queue_free()
			fx.erase(f)
			continue
		var rise := 2.4
		n.global_position = f[3] + Vector3(0, rise * k, 0) + f[4] * k + Vector3(sin(k * 9.0) * 0.12, 0, 0)
		var a := minf(k * 6.0, 1.0) * (1.0 - smoothstep(0.55, 1.0, k))
		var sc: float = lerpf(0.55, 0.55 + f[5], smoothstep(0.0, 1.0, k))
		n.scale = Vector3.ONE * sc * 1.4
		n.modulate.a = a
		n.outline_modulate.a = a * 0.9

# ---------- камера ----------
func _cam_shot(p0: Vector3, p1: Vector3, l0: Vector3, l1: Vector3, k: float) -> void:
	k = smoothstep(0.0, 1.0, clampf(k, 0.0, 1.0))
	cam.global_position = p0.lerp(p1, k)
	cam.look_at(l0.lerp(l1, k))

# ---------- общий цикл ----------
func _input(e: InputEvent) -> void:
	if done:
		return
	if e is InputEventKey and e.pressed and not e.echo or e is InputEventMouseButton and e.pressed:
		get_viewport().set_input_as_handled()
		if shown >= SKIP_AFTER:
			_finish()

func _process(delta: float) -> void:
	if done:
		if OS.has_environment("INTRO_OUT"):      # проверка: снимки после конца заставки (затемнение, игра)
			t += delta
			_snap()
		return
	# дождаться, пока уйдёт экран загрузки: заставка идёт только когда мир показан
	if get_tree().root.has_node("LoadScreen"):
		return
	delta = minf(delta, 0.1)
	t += delta
	shown += delta
	if OS.has_environment("INTRO_SKIP") and shown >= OS.get_environment("INTRO_SKIP").to_float():
		_finish()       # проверка: «нажал пропуск» на этой секунде
		return
	scene_t += delta
	hero.controls_enabled = false
	hero.in_scene = true
	var dur: float = SCENES[scene_i][1]
	if scene_t >= dur:
		_next_scene()
		if done:
			return
		dur = SCENES[scene_i][1]
	call("_s_" + SCENES[scene_i][0], scene_t, delta)
	if done:
		return
	_fx_tick(delta)
	_audio_tick(delta)
	if OS.has_environment("INTRO_CAM"):      # проверка ходьбы: камера сбоку/сзади от героя
		var hp := hero.global_position + Vector3(0, 0.8, 0)
		var fw := Vector3(-sin(hero.model.rotation.y), 0, -cos(hero.model.rotation.y))
		var side := Vector3(fw.z, 0, -fw.x)
		cam.global_position = hp + (side * 3.0 if OS.get_environment("INTRO_CAM") == "side" else -fw * 3.2) + Vector3(0, 0.5, 0)
		cam.look_at(hp)
	if main.brazier != null:
		main.brazier.visible = hero.visible or main.brazier.holder != hero     # жаровня в руках не висит в воздухе, пока герой в избушке
	# чернота между сценами и подпись
	var a := maxf(1.0 - smoothstep(0.0, FADE_IN, scene_t), smoothstep(dur - FADE_OUT, dur, scene_t))
	if scene_i == SCENES.size() - 1:
		a = 1.0 - smoothstep(0.0, FADE_IN, scene_t)
	if end_fade >= 0.0:
		end_fade += delta
		a = maxf(a, end_fade / END_FADE_OUT)
		if end_fade >= END_FADE_OUT:
			black.color.a = 1.0
			scene_i = SCENES.size()          # «дошли до конца»: _finish сочтёт это естественным
			_finish()
			return
	black.color.a = clampf(a, 0.0, 1.0)
	if OS.has_environment("INTRO_OUT"):
		_snap()

## Для проверки: INTRO_OUT=папка — снимки в ключевые моменты (INTRO_SHOTS="2.0,4.5" — свои времена от начала сцены INTRO_SCENE).
var shots: Array = [1.2, 3.0, 5.5, 8.0, 9.6, 11.4, 14.8, 17.0, 20.0, 21.8, 23.5, 25.0, 26.5, 27.6, 28.2, 28.6, 29.0, 29.6]
func _shots_init() -> void:
	if OS.has_environment("INTRO_SHOTS"):
		shots = []
		for v in OS.get_environment("INTRO_SHOTS").split(","):
			shots.append(float(v) + t)

var snapping := false
func _snap() -> void:
	if snapping:
		return
	if shots.is_empty():
		get_tree().quit()
		return
	var want: float = shots[0]
	if t < want:
		return
	snapping = true
	shots.pop_front()
	await RenderingServer.frame_post_draw
	var nm := "intro_%04.1f" % want
	get_viewport().get_texture().get_image().save_png(OS.get_environment("INTRO_OUT") + "/" + nm + ".png")
	snapping = false
	if shots.is_empty():
		await get_tree().create_timer(0.5).timeout
		get_tree().quit()

# ---------- конец ----------
## Куклы друзей (по сети) на время заставки скрыты.
func _exit_tree() -> void:
	Ambience.hush = 0.0
	if not done and main != null:   # заставку убрали снаружи: друзей не оставлять невидимыми
		main.intro_on = false
		_show_puppets(true)

func _show_puppets(on: bool) -> void:
	if main.netgame == null:
		return
	for pp: CharacterBody3D in main.netgame.puppets.values():
		if is_instance_valid(pp):
			pp.visible = on

func _finish() -> void:
	if done:
		return
	done = true
	main.intro_on = false
	_show_puppets(true)
	print("[заставка] конец у ", Net.my_name if Net.active else "одиночка")
	var natural := scene_i >= SCENES.size()
	_audio_out()
	if not natural:
		for k in snd:
			if k in ["snore", "trombone", "door", "creak", "moo"]:
				snd[k].stop()
	if fill != null:
		fill.queue_free()
	for f in fx:
		if is_instance_valid(f[0]):
			f[0].queue_free()
	fx.clear()
	# мир возвращаем в обычное состояние: калитка открыта, дверь закрыта, загон пуст
	if gate_tw != null:
		gate_tw.kill()
	pen.gate.rotation.y = pen.OPEN
	cabin.lit_override = -1.0
	cabin.set_door(0.0)
	main.atmo.hour = hour0
	main.atmo._update(0.0)
	main.atmo.follow = follow_was if follow_was != null else hero.camera
	# герой у загона, смотрит в него; позы сброшены
	var p := _end_pos()
	hero.global_position = p + Vector3(0, 0.15, 0)
	hero.velocity = Vector3.ZERO
	hero.visible = true
	hero.auto_walk = false
	hero.auto_run = false
	hero.auto_yaw = INF
	hero.face_yaw = INF
	hero.pace = 1.0
	hero.jump_once = false
	hero.act = {}
	hero._act_x = {}
	hero._act_v = {}
	hero.in_scene = false
	hero.no_axes = false
	hero.model.rotation.y = PI
	hero.cam_yaw = PI
	hero.cam_pitch = -0.25
	hero.asleep = false
	hero.lie_k = 0.0
	hero.stun_t = 0.0
	if q_mark != null:
		q_mark.queue_free()
	hero.camera.current = true
	for n: Control in main.hud_own:
		n.visible = true
	main.prompt.visible = true
	main.clock.visible = true
	main.crosshair.visible = true
	hero.controls_enabled = true
	if main.brazier != null:
		main.brazier.visible = true
	for b in bots:
		if is_instance_valid(b):
			b.visible = true
			if bots_col.has(b):
				b.collision_layer = bots_col[b][0]
				b.collision_mask = bots_col[b][1]
	if cow != null:
		cow.queue_free()
	cam.queue_free()
	var tw := create_tween()
	if natural:
		tw.tween_property(black, "color:a", 0.0, END_FADE_IN)       # из чёрного прямо в игру
		tw.tween_interval(3.0)                                      # звукам даём доиграть
	else:
		tw.tween_property(black, "color:a", 0.0, 0.25)
		tw.tween_interval(0.3)                                      # фон и мелодия гаснут ~0.5 с
	tw.tween_callback(queue_free)
