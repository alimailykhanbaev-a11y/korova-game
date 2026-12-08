extends RefCounted
## Голова героя по рисунку пользователя (30.11.2026): мягкая «груша», глаза-пуговицы.
## Цвет — skin_color героя (общий с кистями). В покое лёгкая улыбка.

const H := 0.88                # высота головы (ширина почти такая же)
const DEEP := 0.94             # чуть приплюснута спереди назад
# силуэт снят с рисунка: радиус снизу вверх через каждые 1/24 высоты (в долях высоты)
const PROFILE := [0.0, 0.2265, 0.3133, 0.3683, 0.4088, 0.4407, 0.4624, 0.4797, 0.4899, 0.4942, 0.4913, 0.4855, 0.4725,
	0.4493, 0.4247, 0.4001, 0.3842, 0.3712, 0.3567, 0.3394, 0.3148, 0.2851, 0.2424, 0.1773, 0.0]
# глаза: где и какие (в долях высоты)
const EYE := Vector2(0.158, 0.585)
const EYE_R := 0.132
const PUPIL_R := 0.080
const MOUTH_LAYER := 512
const MOUTH_H := 0.415
const MOUTH := Vector3(0, MOUTH_H * H, -0.465 * H)
const FACE_H := 0.5            # лицо рисуется картинкой: середина и размер (в долях высоты)
const FACE_W := 0.75
const TEX := 384

var pupils: Array[Node3D] = []
var blink_t := 1.5             # сколько до следующего моргания
var look_t := 1.0              # сколько до следующего взгляда
var look := Vector2.ZERO
var eye_s := 1.0
var eyes: Array[Node3D] = []
var mouths := {}
var kind := "smile"

static var _mesh: ArrayMesh
static var _tex := {}

## Точка силуэта: u 0 — низ, 1 — макушка. Возвращает (радиус, высота) в долях высоты.
static func _prof(u: float) -> Vector2:
	var n := PROFILE.size() - 1
	var f := clampf(u, 0.0, 1.0) * n
	var i := mini(int(f), n - 1)
	var at := func(k: int) -> Vector2:
		if k < 0:
			return Vector2(-PROFILE[-k], float(-k) / n)
		if k > n:
			return Vector2(-PROFILE[2 * n - k], float(2 * n - k) / n)
		return Vector2(PROFILE[k], float(k) / n)
	var a: Vector2 = at.call(i)
	var b: Vector2 = at.call(i + 1)
	return a.cubic_interpolate(b, at.call(i - 1), at.call(i + 2), f - i)

static func _head_mesh() -> ArrayMesh:
	if _mesh:
		return _mesh
	var rows: Array[Vector2] = []
	var N := 144
	for i in N + 1:
		rows.append(_prof(float(i) / N))
	# ступеньки пикселей рисунка — сгладить
	for pass_i in 14:
		var old := rows.duplicate()
		# полюса сглаживаем со своим отражением, иначе макушка острая
		rows[0].y = (old[0].y + old[1].y) * 0.5
		rows[N].y = (old[N].y + old[N - 1].y) * 0.5
		for i in range(1, N):
			rows[i] = (old[i - 1] + old[i] * 2.0 + old[i + 1]) * 0.25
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
	var skin: StandardMaterial3D = hero._mat(hero.skin_color, 0.8)
	skin.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP   # свет плавно переходит в тень
	skin.rim = 0.12
	skin.metallic_specular = 0.12      # матовая: иначе на лице полосой отражается горизонт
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
	var white: StandardMaterial3D = hero._mat(Color(0.97, 0.95, 0.92), 0.4)
	var black: StandardMaterial3D = hero._mat(Color(0.045, 0.045, 0.05), 0.35)
	white.rim_enabled = false
	var glint: StandardMaterial3D = hero._mat(Color.WHITE, 0.4)
	glint.rim_enabled = false
	glint.next_pass = null
	white.next_pass = null
	black.next_pass = null
	for side in [-1.0, 1.0]:
		var e := Node3D.new()
		var r := _prof(EYE.y).x
		e.position = Vector3(EYE.x * side, EYE.y, -sqrt(r * r - EYE.x * EYE.x) * DEEP + 0.012) * H
		# развёрнуты по голове только наполовину — смотрят вперёд
		e.rotation = Vector3(0.16, -0.20 * side, 0)
		node.add_child(e)
		var pup := Node3D.new()
		e.add_child(pup)
		var bits := [hero._part(e, _button(EYE_R * H, 0.052 * H), white),
			hero._part(pup, _button(PUPIL_R * H, 0.016 * H), black, Vector3(0, 0, -0.048 * H)),
			hero._part(pup, _button(0.026 * H, 0.006 * H), glint, Vector3(0.028, 0.034, -0.0615) * H),
			hero._part(pup, _button(0.012 * H, 0.005 * H), glint, Vector3(-0.030, -0.030, -0.0615) * H)]
		for m: MeshInstance3D in bits:
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pupils.append(pup)
		eyes.append(e)
	for k in ["smile", "open", "chew_l", "chew_r", "happy"]:
		var dec := Decal.new()
		dec.texture_albedo = _mouth_tex(k)
		dec.size = Vector3(FACE_W * H, 0.40, FACE_W * H)
		dec.rotation = Vector3(PI / 2, 0, 0)
		dec.position = Vector3(0, FACE_H * H, -0.31)
		dec.upper_fade = 0.0
		dec.lower_fade = 0.0
		dec.layers = 1 if hero.remote else 2
		dec.cull_mask = MOUTH_LAYER if hero.remote else 2
		dec.visible = k == kind
		node.add_child(dec)
		mouths[k] = dec

## Лицо: smile — обычное (лёгкая улыбка), open — рот открыт, chew_l/chew_r — жуёт, happy — доволен.
func face(k: String) -> void:
	if k == kind:
		return
	kind = k
	for m: String in mouths:
		mouths[m].visible = m == k
	# жуёт и доволен — глаза зажмурены дужками (нарисованы вместе со ртом)
	for e in eyes:
		e.visible = k in ["smile", "open"]

## Живые глаза: моргает и иногда поглядывает по сторонам.
func update(d: float) -> void:
	blink_t -= d
	if blink_t < -0.14:
		blink_t = randf_range(0.25, 0.4) if randf() < 0.15 else randf_range(2.2, 5.5)
	look_t -= d
	if look_t <= 0.0:
		look_t = randf_range(0.8, 3.0)
		look = Vector2.ZERO if randf() < 0.55 else Vector2(randf_range(-1.0, 1.0), randf_range(-0.6, 0.6)) * 0.030 * H
	var lid := 1.0
	if blink_t < 0.0:
		lid = maxf(0.06, absf(blink_t + 0.07) / 0.07)
	eye_s = lerpf(eye_s, 1.12 if kind == "open" else 1.0, 1.0 - exp(-14.0 * d))
	for e in eyes:
		e.scale = Vector3(lerpf(1.0, eye_s, 0.6), eye_s * lid, 1.0)
	for p in pupils:
		p.position = p.position.lerp(Vector3(look.x, look.y, 0.0), 1.0 - exp(-16.0 * d))

## Рты (и зажмуренные глаза) рисуются один раз на всех героев.
static func _mouth_tex(k: String) -> ImageTexture:
	if _tex.has(k):
		return _tex[k]
	var S := TEX
	var img := Image.create(S, S, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var ink := Color(0.13, 0.06, 0.16, 1)
	var pink := Color(1.0, 0.45, 0.62, 0.6)
	var u := S / FACE_W            # точек в доле высоты
	# кружок: x, h — в долях высоты головы
	var dot := func(hx: float, hh: float, hr: float, col: Color, soft := 0.5) -> void:
		var cx := S * 0.5 + hx * u
		var cy := S * 0.5 - (hh - FACE_H) * u
		var r := hr * u
		var b := r + soft + 1.0
		for y in range(maxi(int(cy - b), 0), mini(int(cy + b) + 1, S)):
			for x in range(maxi(int(cx - b), 0), mini(int(cx + b) + 1, S)):
				var a := clampf((r - Vector2(x - cx, y - cy).length()) / (soft * 2.0) + 0.5, 0.0, 1.0)
				if a > 0.0:
					img.set_pixel(x, y, img.get_pixel(x, y).blend(Color(col.r, col.g, col.b, a * col.a)))
	# дуга: > 0 — улыбка вниз, < 0 — домик вверх
	var arc := func(hx: float, hh: float, rx: float, ry: float, r: float, cut := 0.25) -> void:
		for i in 50:
			var a := lerpf(cut, PI - cut, i / 49.0)
			dot.call(hx + cos(a) * rx, hh - sin(a) * ry, r, ink)
	var squint := func() -> void:
		for x in [-EYE.x, EYE.x]:
			arc.call(x, EYE.y - 0.03, 0.075, -0.080, 0.016)
	var m := -1.0 if k == "chew_l" else 1.0
	for x in [-0.262, 0.262]:
		dot.call(x, 0.445, 0.050 if k != "happy" else 0.058, pink, 5.0)
	match k:
		"smile":
			arc.call(0.0, MOUTH_H + 0.032, 0.082, 0.068, 0.0135)
		"open":
			for i in 11:
				dot.call(-0.030 + i * 0.006, MOUTH_H, 0.066, ink)
			for i in 9:
				dot.call(-0.020 + i * 0.005, MOUTH_H - 0.038, 0.024, Color(0.98, 0.42, 0.48, 1))
		"chew_l", "chew_r":
			squint.call()
			dot.call(m * 0.20, 0.425, 0.066, pink, 4.0)
			for i in 40:
				var q := i / 39.0
				dot.call(-0.055 + q * 0.11 + m * 0.018, MOUTH_H + sin(q * TAU) * 0.013 * m, 0.0135, ink)
		"happy":
			squint.call()
			for i in 45:
				var a := lerpf(0.0, PI, i / 44.0)
				for q in 5:
					dot.call(cos(a) * 0.088 * q / 4.0, MOUTH_H + 0.038 - sin(a) * 0.085 * q / 4.0, 0.016, ink)
			for i in 30:
				dot.call(lerpf(-0.088, 0.088, i / 29.0), MOUTH_H + 0.038, 0.016, ink)
			for i in 9:
				dot.call(-0.024 + i * 0.006, MOUTH_H - 0.022, 0.020, Color(0.98, 0.42, 0.48, 1))
	_tex[k] = ImageTexture.create_from_image(img)
	return _tex[k]
