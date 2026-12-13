extends RefCounted
## Голова героя по рисунку пользователя (30.11.2026): глаза-пуговицы; форма — плоский овал вширь (просьба того же дня, «груша» и «яйцо» в длину отклонены).
## Цвет — skin_color героя (общий с кистями). В покое лёгкая улыбка.

const H := 0.31                 # высота головы
const R := 0.935               # половина ширины (в долях высоты): голова плоская, овал вширь
const DEEP := 0.90             # вперёд-назад почти такая же, как вширь
const SQ := 2.5                # приплюснутость: 2 — ровный овал, больше — площе макушка и низ
# глаза: где и какие (в долях высоты)
const EYE := Vector2(0.378, 0.635)
const EYE_R := 0.146
## Насколько глаз выступает: узел стоит почти на коже, а сам глаз сплющен вперёд-назад (раньше сильно выпирал, 13.12.2026).
const EYE_OUT := 0.004
const EYE_FLAT := 0.62
const EYE_TURN := 0.6          # насколько глаз повёрнут по изгибу головы (1 — прямо по коже, 0 — строго вперёд)

## Поворот глаза по изгибу головы: тогда внешний край глаза лежит на коже, а не торчит.
static func eye_turn(x: float, r: float) -> float:
	return -atan2(x, sqrt(maxf(r * r - x * x, 0.0)) / DEEP) * EYE_TURN
const PUPIL_R := 0.073
const MOUTH_LAYER := 512
const MOUTH_H := 0.42
const MOUTH := Vector3(0, MOUTH_H * H, -0.81 * H)

var eyes: Array[Node3D] = []
var mouths := {}
var kind := "smile"
var owner: Node3D
var root: Node3D
var lid_mat: StandardMaterial3D
var eyes_kind := 0             # виды глаз и рта — по порядку из outfit.gd
var mouth_kind := 0
var talk_v := 0.0                # насколько открыт рот при разговоре (0 — закрыт)
var _light := false
var spell := ""               # "sleep" — без сознания, глаза закрыты; "dizzy" — оглушён, в глазах кружится
var spell_eyes := {}
var hypno: Array[Node3D] = []     # спирали «гипноз»: крутятся всегда

static var _mesh: ArrayMesh
static var _tex := {}

## Половина ширины на высоте h (0 — низ, 1 — макушка), в долях высоты.
static func half_w(h: float) -> float:
	return R * pow(maxf(0.0, 1.0 - pow(absf(2.0 * h - 1.0), SQ)), 1.0 / SQ)

static func _head_mesh() -> ArrayMesh:
	if _mesh:
		return _mesh
	var rows: Array[Vector2] = []
	var N := 144
	for i in N + 1:
		var a := PI * i / N
		rows.append(Vector2(R * pow(maxf(sin(a), 0.0), 2.0 / SQ), 0.5 - 0.5 * signf(cos(a)) * pow(absf(cos(a)), 2.0 / SQ)))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var S := 64
	for i in N + 1:
		var a := rows[maxi(i - 1, 0)]
		var b := rows[mini(i + 1, N)]
		var nv := Vector2(b.y - a.y, a.x - b.x).normalized()
		if i == 0:
			nv = Vector2(0, -1)
		elif i == N:
			nv = Vector2(0, 1)
		# книзу цвет гуще, как на рисунке
		var sh := lerpf(0.88, 1.0, smoothstep(0.0, 0.55, rows[i].y))
		for j in S + 1:
			var an := TAU * j / S
			st.set_color(Color(sh, sh, sh))
			st.set_normal(Vector3(cos(an) * nv.x, nv.y, sin(an) * nv.x / DEEP).normalized())
			st.add_vertex(Vector3(cos(an) * rows[i].x, rows[i].y, sin(an) * rows[i].x * DEEP) * H)
	for i in N:
		for j in S:
			var p := i * (S + 1) + j
			for q in [p, p + 1, p + S + 1, p + 1, p + S + 2, p + S + 1]:
				st.add_index(q)
	_mesh = st.commit()
	return _mesh

## Пуговица: круглая, с мягким краем, смотрит вдоль −Z.
static func _button(r: float, thick: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var N := 20
	var S := 40
	for i in N + 1:
		var a := PI * 0.5 * i / N
		# край круглый, середина почти плоская
		var p := Vector2(r * pow(sin(a), 0.62), thick * pow(cos(a), 0.62))
		var nv := Vector2(pow(sin(a), 1.38) / r, pow(cos(a), 1.38) / thick).normalized()
		for j in S + 1:
			var an := TAU * j / S
			st.set_normal(Vector3(cos(an) * nv.x, sin(an) * nv.x, -nv.y))
			st.add_vertex(Vector3(cos(an) * p.x, sin(an) * p.x, -p.y))
	for i in N:
		for j in S:
			var p := i * (S + 1) + j
			for q in [p, p + S + 1, p + 1, p + 1, p + S + 1, p + S + 2]:
				st.add_index(q)
	return st.commit()

## Кожа: общая для головы и кистей.
static func skin_mat(hero: Node3D) -> StandardMaterial3D:
	var skin: StandardMaterial3D = hero._mat(hero.skin_color, 1.0)
	skin.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP   # свет плавно переходит в тень
	hero.skin_mats.append(skin)
	skin.metallic_specular = 0.0       # матовая: ни блика, ни светлого ободка, ни отражения горизонта
	skin.rim_enabled = false
	return skin

## hero — чтобы взять его материалы и слой; node — узел у низа головы.
func build(hero: Node3D, node: Node3D) -> void:
	var skin := skin_mat(hero)
	skin.vertex_color_use_as_albedo = true
	skin.vertex_color_is_srgb = true
	var top: MeshInstance3D = hero._part(node, _head_mesh(), skin)
	# тень бросает копия поменьше: от полной на лице резкий край
	top.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shade: MeshInstance3D = hero._part(node, _head_mesh(), skin, Vector3(0, 0.105 * H, 0))
	shade.scale = Vector3.ONE * 0.75
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	# слой только для рта: иначе он отпечатывается и на перчатке
	if hero.remote:
		top.layers |= MOUTH_LAYER
	owner = hero
	root = node
	lid_mat = skin_mat(hero)
	lid_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	lid_mat.next_pass = null
	_build_eyes(hero.eyes_kind)
	for k in ["smile", "open", "chew_l", "chew_r", "happy", "sleep", "dizzy", "talk"]:
		var dec := Decal.new()
		dec.texture_albedo = _mouth_tex(k)
		dec.size = Vector3(0.846, 1.026, 0.846) * H
		dec.rotation = Vector3(PI / 2, 0, 0)
		dec.position = Vector3(0, MOUTH_H, -0.795) * H
		dec.upper_fade = 0.0
		dec.lower_fade = 0.0
		dec.layers = 1 if hero.remote else 2
		dec.cull_mask = MOUTH_LAYER if hero.remote else 2
		dec.visible = k == kind
		if k == "talk":
			dec.visible = false
		node.add_child(dec)
		mouths[k] = dec
	mouth_kind = hero.mouth_kind
	tone(hero.skin_color)

## Сменить глаза и рот (лобби).
func style(e: int, m: int) -> void:
	if e != eyes_kind:
		_build_eyes(e)
	mouth_kind = m
	mouths["smile"].texture_albedo = _mouth_tex("smile", _light, mouth_kind)

func _build_eyes(k: int) -> void:
	for e in eyes:
		e.queue_free()
	eyes.clear()
	hypno.clear()
	eyes_kind = k
	var white: StandardMaterial3D = owner._mat(Color(0.97, 0.95, 0.92), 0.4)
	var black: StandardMaterial3D = owner._mat(Color(0.045, 0.045, 0.05), 0.35)
	white.rim_enabled = false
	white.next_pass = null
	black.next_pass = null
	black.rim_enabled = false
	black.metallic_specular = 0.2      # иначе в зрачках отражается земля
	var ink: StandardMaterial3D = owner._mat(Color(0.045, 0.045, 0.05), 1.0)   # без блика
	ink.rim_enabled = false
	ink.next_pass = null
	ink.metallic_specular = 0.0
	ink.cull_mode = BaseMaterial3D.CULL_DISABLED
	for side: float in [-1.0, 1.0]:
		var x: float = EYE.x * side
		var r := half_w(EYE.y)
		var e := Node3D.new()
		e.position = Vector3(x, EYE.y, -sqrt(r * r - x * x) * DEEP - EYE_OUT) * H
		e.scale.z = EYE_FLAT
		e.rotation.y = eye_turn(x, r)
		root.add_child(e)
		eyes.append(e)
		var big := 1.0
		var pupil := PUPIL_R
		match k:
			4: pupil = PUPIL_R * 1.28
			5: big = 1.22 if side < 0.0 else 0.80
		if k == 1:       # бусинки
			_eye_part(e, _button(0.088 * H, 0.085 * H), black)
			_eye_part(e, _button(0.088 * H, 0.085 * H), lid_mat).rotation.y = PI
			_eye_part(e, _button(0.024 * H, 0.012 * H), white, Vector3(-0.026, 0.032, -0.074) * H)
			continue
		if k == 6:       # довольные дуги
			_eye_part(e, _arc(0.118 * H, 0.027 * H), ink, Vector3(0, -0.045, -0.02) * H)
			continue
		if k == 11:      # крестики
			for t: float in [-1.0, 1.0]:
				var c := CapsuleMesh.new()
				c.radius = 0.024 * H
				c.height = 0.24 * H
				_eye_part(e, c, ink, Vector3(0, 0, -0.015) * H).rotation.z = PI * 0.25 * t
			continue
		if k == 14:      # светящиеся, без зрачка
			var g: StandardMaterial3D = owner._mat(Color(0.55, 0.98, 0.92), 0.4)
			g.next_pass = null
			g.emission_enabled = true
			g.emission = Color(0.40, 0.95, 0.90)
			g.emission_energy_multiplier = 1.8
			# тёмный ободок, как у робота, внутри — светящееся стекло с ярким пятнышком
			var rim: StandardMaterial3D = owner._mat(Color(0.14, 0.22, 0.26), 0.3)
			rim.next_pass = null
			_eye_part(e, _button(EYE_R * 1.02 * H, 0.06 * H), rim)
			_eye_part(e, _button(EYE_R * 1.02 * H, 0.06 * H), lid_mat).rotation.y = PI
			_eye_part(e, _button(EYE_R * 0.80 * H, 0.04 * H), g, Vector3(0, 0, -0.032 * H))
			var core: StandardMaterial3D = owner._mat(Color(0.92, 1.0, 1.0), 0.4)
			core.next_pass = null
			core.emission_enabled = true
			core.emission = Color(0.85, 1.0, 1.0)
			core.emission_energy_multiplier = 2.6
			_eye_part(e, _button(0.040 * H, 0.012 * H), core, Vector3(-0.03, 0.03, -0.07) * H)
			continue
		if k == 15:      # пришитые пуговицы
			var btn: StandardMaterial3D = owner._mat(Color(0.20, 0.21, 0.30), 0.3)
			btn.next_pass = null
			btn.rim_enabled = false
			_eye_part(e, _button(EYE_R * 1.02 * H, 0.035 * H), btn)
			_eye_part(e, _button(EYE_R * 1.02 * H, 0.05 * H), lid_mat).rotation.y = PI
			# выпуклый ободок пуговицы
			var rim := TorusMesh.new()
			rim.inner_radius = EYE_R * 0.80 * H
			rim.outer_radius = EYE_R * 1.02 * H
			rim.rings = 32
			rim.ring_segments = 10
			_eye_part(e, rim, btn, Vector3(0, 0, -0.02 * H)).rotation.x = PI * 0.5
			var thread: StandardMaterial3D = owner._mat(Color(0.95, 0.90, 0.80), 0.9)
			thread.next_pass = null
			for t: float in [-1.0, 1.0]:
				var c := CapsuleMesh.new()
				c.radius = 0.012 * H
				c.height = 0.12 * H
				_eye_part(e, c, thread, Vector3(0, 0, -0.040) * H).rotation.z = PI * 0.25 * t
			for q in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
				_eye_part(e, _button(0.016 * H, 0.004 * H), ink, Vector3(q.x * 0.034, q.y * 0.034, -0.037) * H)
			continue
		if k == 12:      # аниме: большие, с цветной радужкой
			big = 1.18
		var er: float = EYE_R * big
		var lidded := k == 2 or k == 3
		if not lidded:      # у глаз с веком белок и зрачок — только ниже века (ниже, в блоке века)
			_eye_part(e, _button(er * H, 0.085 * H), white)
		var pu: MeshInstance3D
		match k:
			8:           # звёздочки: золотые, с тёмной обводкой
				var gold: StandardMaterial3D = owner._mat(Color(1.0, 0.80, 0.24), 0.35)
				gold.next_pass = null
				gold.rim_enabled = false
				_eye_part(e, star_mesh(0.112 * H, 0.054 * H, 0.010 * H), ink, Vector3(0, 0, -0.076 * H))
				pu = _eye_part(e, star_mesh(0.094 * H, 0.043 * H, 0.010 * H), gold, Vector3(0, 0, -0.080 * H))
			9:           # сердечки
				var red: StandardMaterial3D = owner._mat(Color(0.88, 0.16, 0.26), 0.35)
				red.next_pass = null
				red.rim_enabled = false
				_eye_part(e, heart_mesh(0.108 * H, 0.010 * H), ink, Vector3(0, -0.006, -0.076) * H)
				pu = _eye_part(e, heart_mesh(0.093 * H, 0.010 * H), red, Vector3(0, -0.006, -0.080) * H)
				_eye_part(e, _button(0.018 * H, 0.006 * H), white, Vector3(-0.030, 0.022, -0.092) * H)
			10:          # гипноз: спираль крутится
				pu = _eye_part(e, _spiral(0.118 * H, 0.016 * H), ink, Vector3(0, 0, -0.080 * H))
				hypno.append(pu)
			12:
				var iris: StandardMaterial3D = owner._mat(Color(0.30, 0.56, 0.88), 0.35)
				iris.next_pass = null
				iris.rim_enabled = false
				_eye_part(e, _button(PUPIL_R * 1.75 * big * H, 0.026 * H), iris, Vector3(0, -0.012, -0.076) * H)
				pu = _eye_part(e, _button(PUPIL_R * 0.85 * H, 0.020 * H), black, Vector3(0, -0.012, -0.090) * H)
				_eye_part(e, _button(0.040 * H, 0.010 * H), white, Vector3(-0.045, 0.040, -0.104) * H)
				_eye_part(e, _button(0.020 * H, 0.008 * H), white, Vector3(0.040, -0.050, -0.100) * H)
			_:
				if not lidded:
					pu = _eye_part(e, _button(pupil * big * H, 0.026 * H), black, Vector3(0, 0, -0.078 * H))
		if k == 7:       # кошачьи: узкий зрачок
			pu.scale = Vector3(0.52, 1.5, 1.0)
		if k == 8:
			_eye_part(e, _button(0.018 * H, 0.006 * H), white, Vector3(-0.026, 0.026, -0.092) * H)
		if k == 13:      # злые: брови домиком вниз
			var br := CapsuleMesh.new()
			br.radius = 0.033 * H
			br.height = 0.26 * H
			var bm := _eye_part(e, br, ink, Vector3(0.0, 0.175, -0.035) * H)
			bm.rotation.z = PI * 0.5 + 0.42 * side
		# задняя половина пуговицы утоплена в голову, чтобы сбоку не было щели
		# задняя половина — цвета кожи: на изгибе головы она видна сбоку и не должна белеть
		_eye_part(e, _button(er * H, 0.085 * H), lid_mat).rotation.y = PI
		if k == 4:
			_eye_part(e, _button(0.034 * H, 0.012 * H), white, Vector3(-0.036, 0.040, -0.099) * H)
		if k == 2 or k == 3:
			# веко — тонкая кожа прямо по выпуклости глаза, низ века — изогнутая чёрная линия
			var lid := Node3D.new()
			e.add_child(lid)
			lid.rotation.z = 0.0 if k == 2 else 0.36 * side
			var lr := er + 0.022
			var cut := -0.10 * er if k == 2 else 0.12 * er     # сонные прикрыты больше половины
			# белок и зрачок только ниже века: выше их нет, поэтому нигде не выглядывают
			_eye_part(lid, _cap_below(er * H, 0.085 * H, (cut + 0.01) * H), white)
			_eye_part(lid, _cap_below(pupil * big * H, 0.026 * H, (cut + 0.01) * H), black, Vector3(0, 0, -0.078 * H))
			_eye_part(lid, _lid(lr * H, cut * H, pupil * big * H), lid_mat)
			# и задняя половина: веко закрывает глаз и сбоку, до самой кожи
			_eye_part(lid, _lid(lr * H, cut * H, 0.0), lid_mat).rotation.y = PI
			_eye_part(lid, _lid_edge(lr * H, cut * H, pupil * big * H, 0.015 * H), ink)

## Глаза без сознания и оглушённого: поверх обычных, обычные на это время спрятаны.
func set_spell(s: String) -> void:
	if s == spell:
		return
	spell = s
	if s != "" and not spell_eyes.has(s):
		var list := []
		var white: StandardMaterial3D = owner._mat(Color(0.97, 0.95, 0.92), 0.4)
		white.rim_enabled = false
		white.next_pass = null
		var ink: StandardMaterial3D = owner._mat(Color(0.045, 0.045, 0.05), 1.0)
		ink.rim_enabled = false
		ink.next_pass = null
		ink.metallic_specular = 0.0
		ink.cull_mode = BaseMaterial3D.CULL_DISABLED
		for side: float in [-1.0, 1.0]:
			var x: float = EYE.x * side
			var r := half_w(EYE.y)
			var e := Node3D.new()
			e.position = Vector3(x, EYE.y, -sqrt(r * r - x * x) * DEEP - EYE_OUT) * H
			e.scale.z = EYE_FLAT
			e.rotation.y = eye_turn(x, r)
			root.add_child(e)
			if s == "sleep":
				_eye_part(e, _arc(0.118 * H, 0.027 * H), ink, Vector3(0, 0.06, -0.02) * H).rotation.z = PI
			else:
				_eye_part(e, _button(EYE_R * 1.08 * H, 0.085 * H), white)
				_eye_part(e, _button(EYE_R * 1.08 * H, 0.085 * H), lid_mat).rotation.y = PI
				_eye_part(e, _spiral(0.118 * H, 0.016 * H), ink, Vector3(0, 0, -0.080 * H))
			list.append(e)
		spell_eyes[s] = list
	for e in eyes:
		e.visible = s == ""
	for k: String in spell_eyes:
		for e in spell_eyes[k]:
			e.visible = k == s

## Каждый кадр: спирали «гипноз» медленно крутятся.
func idle(d: float) -> void:
	for i in hypno.size():
		hypno[i].rotation.z += d * (1.6 if i == 0 else -1.6)

## Плоская фигурка толщиной depth: лицом в −Z (как пуговицы).
static func flat(poly: PackedVector2Array, depth: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var area := 0.0
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		area += a.x * b.y - b.x * a.y
	if area < 0.0:
		poly.reverse()
	var tri := Geometry2D.triangulate_polygon(poly)
	var put := func(a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
		if (c - a).cross(b - a).dot(n) < 0.0:
			var t := b
			b = c
			c = t
		for v in [a, b, c]:
			st.set_normal(n)
			st.add_vertex(v)
	for i in range(0, tri.size(), 3):
		var a := poly[tri[i]]
		var b := poly[tri[i + 1]]
		var c := poly[tri[i + 2]]
		put.call(Vector3(a.x, a.y, -depth), Vector3(b.x, b.y, -depth), Vector3(c.x, c.y, -depth), Vector3(0, 0, -1))
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var n := Vector3(b.y - a.y, a.x - b.x, 0).normalized()
		put.call(Vector3(a.x, a.y, -depth), Vector3(b.x, b.y, -depth), Vector3(b.x, b.y, 0), n)
		put.call(Vector3(a.x, a.y, -depth), Vector3(b.x, b.y, 0), Vector3(a.x, a.y, 0), n)
	return st.commit()

## Звезда с пятью лучами.
static func star_mesh(r1: float, r2: float, depth: float) -> ArrayMesh:
	var p := PackedVector2Array()
	for i in 10:
		var a := PI * 0.5 + TAU * i / 10.0
		var r := r1 if i % 2 == 0 else r2
		p.append(Vector2(cos(a), sin(a)) * r)
	return flat(p, depth)

## Сердечко.
static func heart_mesh(r: float, depth: float) -> ArrayMesh:
	var p := PackedVector2Array()
	for i in 40:
		var t := TAU * i / 40.0
		p.append(Vector2(16.0 * pow(sin(t), 3.0), 13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t)) * r / 16.0)
	return flat(p, depth)

## Спирали в глазах крутятся навстречу друг другу.
func spin(d: float) -> void:
	if spell == "dizzy":
		for i in 2:
			var mi: Node3D = spell_eyes["dizzy"][i].get_child(2)
			mi.rotation.z += d * (4.2 if i == 0 else -4.2)

static func _spiral(r: float, tube: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var N := 70
	var S := 8
	for i in N + 1:
		var f := float(i) / N
		var a := f * TAU * 2.25
		var out := Vector3(cos(a), sin(a), 0)
		var t := tube * sqrt(maxf(0.0, 1.0 - pow(absf(2.0 * f - 1.0), 14.0)))
		# пуговица глаза выпуклая: к краю спираль уходит назад
		var c := out * r * f + Vector3(0, 0, 0.022 * H * pow(f, 2.6))
		for j in S + 1:
			var b := TAU * j / S
			var n := out * cos(b) + Vector3(0, 0, -sin(b))
			st.set_normal(n)
			st.add_vertex(c + n * t)
	for i in N:
		for j in S:
			var p := i * (S + 1) + j
			for q in [p, p + 1, p + S + 1, p + 1, p + S + 2, p + S + 1]:
				st.add_index(q)
	return st.commit()

func _eye_part(e: Node3D, mesh: Mesh, mat: Material, at := Vector3.ZERO) -> MeshInstance3D:
	var mi: MeshInstance3D = owner._part(e, mesh, mat, at)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

## Высота пуговицы (r, thick) над точкой (x, y): та же форма, что в _button().
static func _dome(x: float, y: float, r: float, thick: float) -> float:
	var s := pow(minf(Vector2(x, y).length() / r, 1.0), 1.0 / 0.62)
	return thick * pow(maxf(1.0 - s * s, 0.0), 0.31)

## Где поверхность века над точкой глаза: чуть выше белка и чуть выше зрачка (pr — его радиус).
static func _lid_z(x: float, y: float, r: float, pr: float) -> float:
	# над глазом чуть приподнято, а к краю — ровно в ноль: передняя и задняя половины века сходятся без щели
	var e := 1.0 - pow(minf(Vector2(x, y).length() / r, 1.0), 4.0)
	return maxf(_dome(x, y, r, 0.093 * H), 0.078 * H + _dome(x, y, pr + 0.006 * H, 0.032 * H)) + 0.004 * H * e

## Веко: часть глаза выше линии cut, лежит прямо на нём.
static func _lid(r: float, cut: float, pr: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var NY := 18
	var NX := 30
	for i in NY + 1:
		var y := lerpf(cut, r, 1.0 - pow(1.0 - float(i) / NY, 1.6))
		var w := sqrt(maxf(r * r - y * y, 0.0))
		for j in NX + 1:
			var u := float(j) / NX * 2.0 - 1.0
			var x := w * signf(u) * pow(absf(u), 0.7)      # к краю гуще: там поверхность круто уходит к голове
			st.set_color(Color.WHITE)
			st.add_vertex(Vector3(x, y, -_lid_z(x, y, r, pr)))
	for i in NY:
		for j in NX:
			var p := i * (NX + 1) + j
			for q in [p, p + 1, p + NX + 1, p + 1, p + NX + 2, p + NX + 1]:
				st.add_index(q)
	st.generate_normals()
	return st.commit()

## Часть пуговицы (радиус r, толщина thick) ниже линии cut — белок и зрачок под веком.
static func _cap_below(r: float, thick: float, cut: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var NY := 18
	var NX := 30
	var top := minf(cut, r)
	for i in NY + 1:
		var y := lerpf(top, -r, 1.0 - pow(1.0 - float(i) / NY, 1.6))
		var w := sqrt(maxf(r * r - y * y, 0.0))
		for j in NX + 1:
			var u := float(j) / NX * 2.0 - 1.0
			var x := w * signf(u) * pow(absf(u), 0.7)
			st.add_vertex(Vector3(x, y, -_dome(x, y, r, thick)))
	for i in NY:
		for j in NX:
			var p := i * (NX + 1) + j
			for q in [p, p + NX + 1, p + 1, p + 1, p + NX + 1, p + NX + 2]:
				st.add_index(q)
	st.generate_normals()
	return st.commit()

## Край века: трубочка вдоль линии cut по самой поверхности глаза, концы круглые.
static func _lid_edge(r: float, cut: float, pr: float, tube: float) -> ArrayMesh:
	var w := sqrt(maxf(r * r - cut * cut, 0.0)) - tube * 0.3
	var pts: Array[Vector3] = []
	for i in 33:
		var x := lerpf(-w, w, i / 32.0)
		pts.append(Vector3(x, cut, -_lid_z(x, cut, r, pr) - tube * 0.35))
	return tube(pts, tube)

## Трубочка по точкам, к концам сужается до круглого кончика.
static func tube(pts: Array[Vector3], tube: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var S := 10
	var N := pts.size() - 1
	for i in N + 1:
		var f := float(i) / N
		var dir := (pts[mini(i + 1, N)] - pts[maxi(i - 1, 0)]).normalized()
		var a := dir.cross(Vector3(0, 0, -1)).normalized()
		if a.length() < 0.5:
			a = Vector3.UP
		var b := a.cross(dir).normalized()      # так треугольники смотрят наружу
		var t := tube * sqrt(maxf(0.0, 1.0 - pow(absf(2.0 * f - 1.0), 10.0)))
		for j in S + 1:
			var an := TAU * j / S
			var n := a * cos(an) + b * sin(an)
			st.set_normal(n)
			st.add_vertex(pts[i] + n * t)
	for i in N:
		for j in S:
			var p := i * (S + 1) + j
			for q in [p, p + 1, p + S + 1, p + 1, p + S + 2, p + S + 1]:
				st.add_index(q)
	return st.commit()

## Дуга-трубочка «довольный глаз» с круглыми концами.
static func _arc(r: float, tube: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var N := 32
	var S := 14
	for i in N + 1:
		var f := float(i) / N
		var a := lerpf(0.25, PI - 0.25, f)
		var out := Vector3(cos(a), sin(a), 0)
		var t := tube * sqrt(maxf(0.0, 1.0 - pow(absf(2.0 * f - 1.0), 8.0)))
		for j in S + 1:
			var b := TAU * j / S
			var n := out * cos(b) + Vector3(0, 0, -sin(b))
			st.set_normal(n)
			st.add_vertex(out * r + n * t)
	for i in N:
		for j in S:
			var p := i * (S + 1) + j
			for q in [p, p + 1, p + S + 1, p + 1, p + S + 2, p + S + 1]:
				st.add_index(q)
	return st.commit()

## На тёмной коже рот рисуется светлым, иначе его не видно.
func tone(c: Color) -> void:
	_light = c.get_luminance() < 0.25
	for m: String in mouths:
		mouths[m].texture_albedo = _mouth_tex(m, _light, mouth_kind if m == "smile" else 0)

## Лицо: smile — обычное (лёгкая улыбка), open — рот открыт, chew_l/chew_r — жуёт, happy — доволен.
func face(k: String) -> void:
	if k == kind:
		return
	kind = k
	for m: String in mouths:
		mouths[m].visible = m == k
	var s := 1.0
	match k:
		"open": s = 1.12
		"chew_l", "chew_r": s = 0.62
		"happy": s = 0.80
	for e in eyes:
		e.scale = Vector3(lerpf(1.0, s, 0.4) if s > 1.0 else 1.0, s, EYE_FLAT)

## Говорит: v 0..1 — насколько открыт рот (по громкости голоса). Работает только на обычном лице («smile»):
## сон, оглушение, еда сами рисуют рот. Овал растёт вверх-вниз от центра; 0 — обычная улыбка.
func talk(v: float) -> void:
	var t: Decal = mouths.get("talk")
	if t == null:
		return
	if v < 0.06 or kind != "smile":
		if t.visible:
			t.visible = false
			mouths["smile"].visible = kind == "smile"
		talk_v = 0.0
		return
	talk_v = v
	t.size.z = 1.026 * H * lerpf(0.12, 0.6, v)
	t.size.x = 0.846 * H * lerpf(0.55, 0.8, v)
	if not t.visible:
		t.visible = true
		mouths["smile"].visible = false

## Новые рты (8 и дальше): фигуры по расстоянию до формы (SDF), рисуются в 512×512 с мягким краем,
## сначала общая обводка, потом заливка — без лишних линий внутри. Координаты — как у старых ртов (256).
static func _mouth_v2(look: int, light: bool) -> ImageTexture:
	var S := 512
	var K := S / 256.0
	var img := Image.create(S, S, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var ink := Color(0.96, 0.94, 0.92) if light else Color(0.12, 0.06, 0.14)
	var tooth := Color(0.98, 0.96, 0.90)
	var deep := Color(0.32, 0.07, 0.13)
	var tongue := Color(0.90, 0.38, 0.44)
	# закрасить форму: f(точка) -> расстояние (минус — внутри), grow — шире на столько (для обводки)
	var paint := func(f: Callable, col: Color, box: Rect2, grow := 0.0) -> void:
		var b := box.grow(grow + 2.0)
		for y in range(maxi(int(b.position.y * K), 0), mini(int(b.end.y * K) + 1, S)):
			for x in range(maxi(int(b.position.x * K), 0), mini(int(b.end.x * K) + 1, S)):
				var d: float = f.call(Vector2((x + 0.5) / K, (y + 0.5) / K)) - grow
				var al := clampf(0.5 - d * K, 0.0, 1.0)
				if al > 0.0:
					img.set_pixel(x, y, img.get_pixel(x, y).blend(Color(col.r, col.g, col.b, al)))
	var seg := func(q: Vector2, a: Vector2, b: Vector2, ra: float, rb: float) -> float:
		var pa := q - a
		var ba := b - a
		var h := clampf(pa.dot(ba) / ba.dot(ba), 0.0, 1.0)
		return (pa - ba * h).length() - lerpf(ra, rb, h)
	# ломаная с толщиной по точкам
	var line := func(q: Vector2, pts: Array, rad: Array) -> float:
		var d := 1e9
		for i in pts.size() - 1:
			d = minf(d, seg.call(q, pts[i], pts[i + 1], rad[i], rad[i + 1]))
		return d
	var ell := func(q: Vector2, c: Vector2, r: Vector2) -> float:
		var u := (q - c) / r
		return (u.length() - 1.0) * minf(r.x, r.y)
	var arc := func(c: Vector2, rx: float, ry: float, a0: float, a1: float, n: int) -> Array:
		var pts := []
		for i in n:
			var a := lerpf(a0, a1, i / float(n - 1))
			pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
		return pts
	var flat := func(n: int, r: float) -> Array:
		var out := []
		for i in n:
			out.append(r)
		return out
	var box := Rect2(40, 60, 176, 130)
	match look:
		8:      # клыки: улыбка и два острых клыка поверх губы
			var sm: Array = arc.call(Vector2(128, 100), 44.0, 30.0, 0.45, PI - 0.45, 24)
			for x in [111.0, 145.0]:
				var t: float = (x - 128.0) / 44.0
				var y0 := 100.0 + 30.0 * sqrt(1.0 - t * t)
				var fang := func(q: Vector2) -> float: return seg.call(q, Vector2(x, y0 - 2.0), Vector2(x + (x - 128.0) * 0.06, y0 + 19.0), 6.5, 0.8)
				paint.call(fang, ink, box, 2.6)
				paint.call(fang, tooth, box)
			var r24: Array = flat.call(24, 3.8)
			paint.call(func(q: Vector2) -> float: return line.call(q, sm, r24), ink, box)
		9:      # усы-подкова с закрученными кончиками, под ними маленькая улыбка
			var hair := Color(0.92, 0.88, 0.82) if light else Color(0.34, 0.21, 0.12)
			var lobes := []
			for sgn in [-1.0, 1.0]:
				var pts := []
				var rad := []
				for i in 16:
					var q := i / 15.0
					var x: float = 128.0 + sgn * (2.0 + q * 54.0)
					var y := 101.0 + 7.0 * sin(q * PI * 0.9) - 20.0 * pow(smoothstep(0.62, 1.0, q), 1.4)
					x -= sgn * 7.0 * pow(smoothstep(0.80, 1.0, q), 2.0)
					pts.append(Vector2(x, y))
					rad.append(lerpf(10.5, 2.0, pow(q, 1.3)) * (0.85 + 0.15 * sin(q * PI)))
				lobes.append([pts, rad])
			var must := func(q: Vector2) -> float: return minf(line.call(q, lobes[0][0], lobes[0][1]), line.call(q, lobes[1][0], lobes[1][1]))
			var sm: Array = arc.call(Vector2(128, 112), 18.0, 12.0, 0.4, PI - 0.4, 14)
			var r14: Array = flat.call(14, 3.4)
			paint.call(func(q: Vector2) -> float: return line.call(q, sm, r14), ink, box)
			paint.call(must, ink, box, 2.8)
			paint.call(must, hair, box)
			paint.call(func(q: Vector2) -> float: return line.call(q, [Vector2(104, 98), Vector2(118, 96)], [1.4, 1.4]), hair.lightened(0.25), box)
		10:     # волнистый — неуверенный
			var pts := []
			for i in 33:
				var q := i / 32.0
				pts.append(Vector2(86.0 + q * 84.0, 122.0 + sin(q * TAU * 2.0) * 7.0))
			var r33: Array = flat.call(33, 4.2)
			paint.call(func(q: Vector2) -> float: return line.call(q, pts, r33), ink, box)
		11:     # чмок: губы бантиком
			var lip := Color(0.93, 0.40, 0.52)
			var lips := func(q: Vector2) -> float:
				var d: float = ell.call(q, Vector2(121, 118), Vector2(10, 8.5))
				d = minf(d, ell.call(q, Vector2(135, 118), Vector2(10, 8.5)))
				return minf(d, ell.call(q, Vector2(128, 129), Vector2(14, 9.5)))
			paint.call(lips, ink, box, 2.8)
			paint.call(lips, lip, box)
			paint.call(func(q: Vector2) -> float: return seg.call(q, Vector2(117, 124), Vector2(139, 124), 1.3, 1.3), lip.darkened(0.35), box)
			paint.call(func(q: Vector2) -> float: return ell.call(q, Vector2(121, 114), Vector2(3.5, 2.2)), Color(1, 0.86, 0.9), box)
		12:     # брекеты: широкая улыбка, зубы с проволокой и замочками
			var mouth := func(q: Vector2) -> float: return maxf(ell.call(q, Vector2(128, 104), Vector2(50, 40)), 104.0 - q.y)
			paint.call(mouth, ink, box, 3.2)
			paint.call(mouth, deep, box)
			paint.call(func(q: Vector2) -> float: return maxf(mouth.call(q), q.y - 124.0), tooth, box)
			paint.call(func(q: Vector2) -> float: return maxf(mouth.call(q) + 1.5, ell.call(q, Vector2(128, 140), Vector2(22, 9))), tongue, box)
			for x in [98.0, 112.0, 126.0, 140.0, 154.0]:
				paint.call(func(q: Vector2) -> float: return maxf(seg.call(q, Vector2(x + 7.0, 105), Vector2(x + 7.0, 124), 0.7, 0.7), mouth.call(q)), Color(0.80, 0.78, 0.72), box)
			paint.call(func(q: Vector2) -> float: return maxf(seg.call(q, Vector2(80, 115), Vector2(176, 115), 1.5, 1.5), mouth.call(q)), Color(0.55, 0.58, 0.64), box)
			for x in [98.0, 112.0, 126.0, 140.0, 154.0]:
				var br := func(q: Vector2) -> float:
					var u := (q - Vector2(x, 115)).abs() - Vector2(3.2, 3.2)
					return Vector2(maxf(u.x, 0.0), maxf(u.y, 0.0)).length() + minf(maxf(u.x, u.y), 0.0) - 0.8
				paint.call(br, Color(0.45, 0.47, 0.52), box, 0.8)
				paint.call(br, Color(0.80, 0.82, 0.86), box)
		13:     # шов: зашитый рот
			var pts := []
			for i in 17:
				var q := i / 16.0
				pts.append(Vector2(88.0 + q * 80.0, 122.0 + 4.0 * sin(q * PI)))
			var r17: Array = flat.call(17, 3.2)
			paint.call(func(q: Vector2) -> float: return line.call(q, pts, r17), ink, box)
			for i in 6:
				var x := 96.0 + i * 13.0
				var y := 122.0 + 4.0 * sin((x - 88.0) / 80.0 * PI)
				paint.call(func(q: Vector2) -> float: return seg.call(q, Vector2(x - 3.0, y - 10.0), Vector2(x + 3.0, y + 10.0), 2.4, 2.4), ink, box)
		14:     # жвачка: губы трубочкой и розовый пузырь с бликом
			var gum := Color(0.98, 0.64, 0.80)
			var bub := func(q: Vector2) -> float: return (q - Vector2(150, 120)).length() - 30.0
			paint.call(func(q: Vector2) -> float: return (q - Vector2(112, 130)).length() - 9.0, ink, box, 2.5)
			paint.call(func(q: Vector2) -> float: return (q - Vector2(112, 130)).length() - 5.0, deep, box)
			paint.call(bub, ink, box, 3.2)
			paint.call(bub, gum, box)
			paint.call(func(q: Vector2) -> float: return ell.call(q, Vector2(139, 107), Vector2(8, 5)), Color(1, 0.92, 0.96), box)
			paint.call(func(q: Vector2) -> float: return (q - Vector2(132, 117)).length() - 2.5, Color(1, 0.92, 0.96), box)
		15:     # чеширская: широкая улыбка до ушей, два ряда зубов
			var cres := func(q: Vector2) -> float:
				var u := clampf((q.x - 128.0) / 68.0, -1.0, 1.0)
				var top := 100.0 + 10.0 * (1.0 - u * u)
				var bot := 100.0 + 40.0 * sqrt(maxf(1.0 - u * u, 0.0))
				return maxf(maxf(top - q.y, q.y - bot), absf(q.x - 128.0) - 66.0)
			paint.call(cres, ink, box, 3.4)
			paint.call(cres, tooth, box)
			var mid := []
			for i in 25:
				var u := lerpf(-0.97, 0.97, i / 24.0)
				mid.append(Vector2(128.0 + u * 68.0, 100.0 + 25.0 * sqrt(1.0 - u * u) - 4.0 * (1.0 - u * u)))
			var r25: Array = flat.call(25, 1.4)
			paint.call(func(q: Vector2) -> float: return maxf(line.call(q, mid, r25), cres.call(q)), ink, box)
			for i in 11:
				var x := 73.0 + i * 11.0
				paint.call(func(q: Vector2) -> float: return maxf(seg.call(q, Vector2(x, 90), Vector2(x, 150), 1.1, 1.1), cres.call(q)), ink, box)
	return ImageTexture.create_from_image(img)

## Рты рисуются один раз на всех героев.
static func _mouth_tex(k: String, light := false, look := 0) -> ImageTexture:
	var id := k + ("_light" if light else "") + str(look)
	if _tex.has(id):
		return _tex[id]
	if k == "smile" and look >= 8:
		_tex[id] = _mouth_v2(look, light)
		return _tex[id]
	var S := 256
	var img := Image.create(S, S, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var ink := Color(0.96, 0.94, 0.92, 1) if light else Color(0.12, 0.06, 0.14, 1)
	var dot := func(cx: float, cy: float, r: float, col: Color) -> void:
		for y in range(maxi(int(cy - r - 2), 0), mini(int(cy + r + 2), S)):
			for x in range(maxi(int(cx - r - 2), 0), mini(int(cx + r + 2), S)):
				var a := clampf(r - Vector2(x - cx, y - cy).length() + 0.5, 0.0, 1.0)
				if a > 0.0:
					img.set_pixel(x, y, img.get_pixel(x, y).blend(Color(col.r, col.g, col.b, a * col.a)))
	var pink := Color(0.95, 0.38, 0.58, 0.6)
	var line := func(a: Vector2, b: Vector2, r: float, col: Color) -> void:
		for i in 41:
			var q := a.lerp(b, i / 40.0)
			dot.call(q.x, q.y, r, col)
	# стереть всё выше линии улыбки: язык и зубы растут только вниз
	var cut := func(cy: float, ry: float) -> void:
		for x in S:
			var u := clampf((x - 128.0) / 50.0, -1.0, 1.0)
			for y in mini(int(cy + ry * sqrt(1.0 - u * u)), S):
				img.set_pixel(x, y, Color(0, 0, 0, 0))
	var tooth := Color(0.98, 0.96, 0.90, 1)
	var tongue := Color(0.90, 0.36, 0.42, 1)
	var deep := Color(0.30, 0.07, 0.12, 1)
	# закрашенный треугольник (зубы, клыки)
	var tri := func(a: Vector2, b: Vector2, c: Vector2, col: Color) -> void:
		var lo := Vector2(minf(a.x, minf(b.x, c.x)), minf(a.y, minf(b.y, c.y)))
		var hi := Vector2(maxf(a.x, maxf(b.x, c.x)), maxf(a.y, maxf(b.y, c.y)))
		for y in range(maxi(int(lo.y), 0), mini(int(hi.y) + 1, S)):
			for x in range(maxi(int(lo.x), 0), mini(int(hi.x) + 1, S)):
				var q := Vector2(x, y)
				var d1 := (b - a).cross(q - a)
				var d2 := (c - b).cross(q - b)
				var d3 := (a - c).cross(q - c)
				if (d1 >= 0 and d2 >= 0 and d3 >= 0) or (d1 <= 0 and d2 <= 0 and d3 <= 0):
					img.set_pixel(x, y, col)
	var smile_y := func(x: float) -> float:
		var u := clampf((x - 128.0) / 46.0, -1.0, 1.0)
		return 104.0 + 34.0 * sqrt(1.0 - u * u)
	var smile_line := func() -> void:
		for i in 60:
			var a := lerpf(0.35, PI - 0.35, i / 59.0)
			dot.call(128.0 + cos(a) * 46.0, 104.0 + sin(a) * 34.0, 7.5, ink)
	match k if look == 0 else k + str(look):
		"smile1":       # ровный
			line.call(Vector2(92, 124), Vector2(164, 124), 7.5, ink)
		"smile2":       # зубастик: два зуба
			for x in [113.0, 143.0]:
				for y in 5:
					line.call(Vector2(x - 8, 138 + y * 6), Vector2(x + 8, 138 + y * 6), 9.0, ink)
				for y in 5:
					line.call(Vector2(x - 7, 138 + y * 5), Vector2(x + 7, 138 + y * 5), 5.5, tooth)
			cut.call(106.0, 30.0)
			for i in 60:
				var a := lerpf(0.35, PI - 0.35, i / 59.0)
				dot.call(128.0 + cos(a) * 50.0, 106.0 + sin(a) * 30.0, 7.5, ink)
		"smile3":       # язычок
			line.call(Vector2(140, 138), Vector2(142, 156), 23.0, ink)
			line.call(Vector2(140, 136), Vector2(142, 155), 17.0, tongue)
			line.call(Vector2(141, 140), Vector2(142, 154), 2.5, Color(0.70, 0.22, 0.30, 1))
			cut.call(104.0, 34.0)
			for i in 60:
				var a := lerpf(0.35, PI - 0.35, i / 59.0)
				dot.call(128.0 + cos(a) * 50.0, 104.0 + sin(a) * 34.0, 7.5, ink)
		"smile4":       # ухмылка
			for i in 60:
				var q := i / 59.0
				dot.call(86.0 + q * 84.0, 132.0 - pow(q, 2.2) * 30.0, 7.5, ink)
			line.call(Vector2(166, 93), Vector2(176, 108), 6.0, ink)
		"smile5":       # кошачий
			for side in [-1.0, 1.0]:
				for i in 50:
					var a := lerpf(0.1, PI - 0.1, i / 49.0)
					dot.call(128.0 + side * 25.0 + cos(a) * 25.0, 112.0 + sin(a) * 24.0, 7.0, ink)
		"smile6":       # хохот: открытая улыбка
			for pass_i in 2:
				for y in range(0, 47, 2):
					var hw := 52.0 * sqrt(maxf(0.0, 1.0 - pow(y / 48.0, 2.0)))
					line.call(Vector2(128 - hw, 104 + y), Vector2(128 + hw, 104 + y), 11.0 if pass_i == 0 else 4.5, ink if pass_i == 0 else deep)
			line.call(Vector2(86, 107), Vector2(170, 107), 7.0, tooth)
			line.call(Vector2(114, 142), Vector2(142, 142), 11.0, tongue)
		"smile7":       # удивлённый
			line.call(Vector2(128, 118), Vector2(128, 132), 25.0, ink)
			line.call(Vector2(128, 118), Vector2(128, 132), 17.0, deep)
		"smile":
			for i in 60:
				var a := lerpf(0.35, PI - 0.35, i / 59.0)
				dot.call(128.0 + cos(a) * 46.0, 104.0 + sin(a) * 34.0, 7.5, ink)
		"sleep":        # без сознания: маленький приоткрытый рот
			line.call(Vector2(116, 128), Vector2(140, 128), 17.0, ink)
			line.call(Vector2(117, 130), Vector2(139, 130), 10.0, deep)
		"dizzy":        # оглушён: рот волной, язык набок
			line.call(Vector2(148, 138), Vector2(154, 160), 19.0, ink)
			line.call(Vector2(148, 138), Vector2(154, 159), 13.0, tongue)
			for i in 60:
				var q := i / 59.0
				dot.call(80.0 + q * 96.0, 128.0 + sin(q * TAU * 1.5) * 10.0, 8.0, ink)
		"talk":         # говорит: тёмный овал с языком; по высоте его меняют размером декали (talk())
			for i in 13:
				dot.call(100.0 + i * 4.8, 128.0, 52.0, ink)
			for i in 13:
				dot.call(104.0 + i * 4.0, 128.0, 44.0, Color(0.30, 0.07, 0.12, 1))
			for i in 9:
				dot.call(112.0 + i * 4.0, 156.0, 20.0, Color(0.90, 0.36, 0.42, 1))
		"open":
			for i in 13:
				dot.call(104.0 + i * 4.0, 128.0, 42.0, ink)
			if light:
				for i in 13:
					dot.call(104.0 + i * 4.0, 128.0, 35.0, Color(0.30, 0.07, 0.12, 1))
			for i in 9:
				dot.call(112.0 + i * 4.0, 152.0, 14.0, Color(0.90, 0.30, 0.30, 1))
		"chew_l", "chew_r":
			var m := -1.0 if k == "chew_l" else 1.0
			dot.call(128.0 + m * 82.0, 122.0, 28.0, pink)
			for i in 40:
				var q := i / 39.0
				dot.call(98.0 + q * 60.0 + m * 10.0, 130.0 + sin(q * TAU) * 7.0 * m, 8.0, ink)
		"happy":
			for x in [40.0, 216.0]:
				dot.call(x, 104.0, 22.0, pink)
			for i in 60:
				var a := lerpf(0.2, PI - 0.2, i / 59.0)
				dot.call(128.0 + cos(a) * 58.0, 98.0 + sin(a) * 48.0, 8.5, ink)
	_tex[id] = ImageTexture.create_from_image(img)
	return _tex[id]
