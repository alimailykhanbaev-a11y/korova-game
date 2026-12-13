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
		e.position = Vector3(x, EYE.y, -sqrt(r * r - x * x) * DEEP - 0.035) * H
		# глаза не развёрнуты по голове: оба смотрят прямо вперёд
		root.add_child(e)
		eyes.append(e)
		var big := 1.0
		var pupil := PUPIL_R
		match k:
			4: pupil = PUPIL_R * 1.28
			5: big = 1.22 if side < 0.0 else 0.80
		if k == 1:       # бусинки
			_eye_part(e, _button(0.088 * H, 0.085 * H), black)
			_eye_part(e, _button(0.088 * H, 0.085 * H), black).rotation.y = PI
			_eye_part(e, _button(0.024 * H, 0.012 * H), white, Vector3(-0.026, 0.032, -0.074) * H)
			continue
		if k == 6:       # довольные дуги
			_eye_part(e, _arc(0.118 * H, 0.027 * H), ink, Vector3(0, -0.045, -0.02) * H)
			continue
		var er: float = EYE_R * big
		_eye_part(e, _button(er * H, 0.085 * H), white)
		var pu := _eye_part(e, _button(pupil * big * H, 0.026 * H), black, Vector3(0, 0, -0.078 * H))
		if k == 7:       # кошачьи: узкий зрачок
			pu.scale = Vector3(0.52, 1.5, 1.0)
		# задняя половина пуговицы утоплена в голову, чтобы сбоку не было щели
		_eye_part(e, _button(er * H, 0.085 * H), white).rotation.y = PI
		if k == 4:
			_eye_part(e, _button(0.034 * H, 0.012 * H), white, Vector3(-0.036, 0.040, -0.099) * H)
		if k == 2 or k == 3:
			var tilt: float = 0.0 if k == 2 else 0.36 * side
			_eye_part(e, _lid((er + 0.016) * H, 0.118 * H), lid_mat, Vector3(0, 0.0, 0.004) * H).rotation.z = tilt
			var edge := CapsuleMesh.new()
			edge.radius = 0.014 * H
			edge.height = 2.0 * (er + 0.02) * H
			var mi := _eye_part(e, edge, ink, Vector3(0, 0, -0.086) * H)
			mi.rotation.z = PI * 0.5 + tilt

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
			e.position = Vector3(x, EYE.y, -sqrt(r * r - x * x) * DEEP - 0.035) * H
			root.add_child(e)
			if s == "sleep":
				_eye_part(e, _arc(0.118 * H, 0.027 * H), ink, Vector3(0, 0.06, -0.02) * H).rotation.z = PI
			else:
				_eye_part(e, _button(EYE_R * 1.08 * H, 0.085 * H), white)
				_eye_part(e, _button(EYE_R * 1.08 * H, 0.085 * H), white).rotation.y = PI
				_eye_part(e, _spiral(0.118 * H, 0.016 * H), ink, Vector3(0, 0, -0.080 * H))
			list.append(e)
		spell_eyes[s] = list
	for e in eyes:
		e.visible = s == ""
	for k: String in spell_eyes:
		for e in spell_eyes[k]:
			e.visible = k == s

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

## Веко: верхняя половина пуговицы.
static func _lid(r: float, thick: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var N := 14
	var S := 28
	for i in N + 1:
		var a := PI * 0.5 * i / N
		var p := Vector2(r * pow(sin(a), 0.62), thick * pow(cos(a), 0.62))
		var nv := Vector2(pow(sin(a), 1.38) / r, pow(cos(a), 1.38) / thick).normalized()
		for j in S + 1:
			var an := PI * j / S
			st.set_color(Color.WHITE)
			st.set_normal(Vector3(cos(an) * nv.x, sin(an) * nv.x, -nv.y))
			st.add_vertex(Vector3(cos(an) * p.x, sin(an) * p.x, -p.y))
	for i in N:
		for j in S:
			var p := i * (S + 1) + j
			for q in [p, p + S + 1, p + 1, p + 1, p + S + 1, p + S + 2]:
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
		e.scale = Vector3(lerpf(1.0, s, 0.4) if s > 1.0 else 1.0, s, 1.0)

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

## Рты рисуются один раз на всех героев.
static func _mouth_tex(k: String, light := false, look := 0) -> ImageTexture:
	var id := k + ("_light" if light else "") + str(look)
	if _tex.has(id):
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
