extends RefCounted
## Голова героя по рисунку пользователя (30.11.2026): глаза-пуговицы; форма — овал (просьба того же дня, «груша» отклонена).
## Цвет — skin_color героя (общий с кистями). В покое лёгкая улыбка.

const H := 0.79                # высота головы
const DEEP := 0.94             # чуть приплюснута спереди назад
# овал: радиус снизу вверх через каждые 1/24 высоты (в долях высоты)
const PROFILE := [0.0000, 0.1539, 0.2128, 0.2547, 0.2870, 0.3127, 0.3334, 0.3500, 0.3630, 0.3728, 0.3796, 0.3837, 0.3850, 0.3837, 0.3796, 0.3728, 0.3630, 0.3500, 0.3334, 0.3127, 0.2870, 0.2547, 0.2128, 0.1539, 0.0000]
# глаза: где и какие (в долях высоты)
const EYE := Vector2(0.124, 0.625)
const EYE_R := 0.100
const PUPIL_R := 0.049
const MOUTH_LAYER := 512
const MOUTH_H := 0.435
const MOUTH := Vector3(0, MOUTH_H * H, -0.36 * H)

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
	white.next_pass = null
	black.next_pass = null
	for side in [-1.0, 1.0]:
		var e := Node3D.new()
		var r := _prof(EYE.y).x
		e.position = Vector3(EYE.x * side, EYE.y, -sqrt(r * r - EYE.x * EYE.x) * DEEP + 0.012) * H
		# развёрнуты по голове только наполовину — смотрят вперёд
		e.rotation = Vector3(0.08, -0.20 * side, 0)
		node.add_child(e)
		var w: MeshInstance3D = hero._part(e, _button(EYE_R * H, 0.052 * H), white)
		var b: MeshInstance3D = hero._part(e, _button(PUPIL_R * H, 0.016 * H), black, Vector3(0, 0, -0.048 * H))
		w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		eyes.append(e)
	for k in ["smile", "open", "chew_l", "chew_r", "happy"]:
		var dec := Decal.new()
		dec.texture_albedo = _mouth_tex(k)
		dec.size = Vector3(0.36, 0.4, 0.36)
		dec.rotation = Vector3(PI / 2, 0, 0)
		dec.position = Vector3(0, MOUTH_H * H, -0.28)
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
	var s := 1.0
	match k:
		"open": s = 1.12
		"chew_l", "chew_r": s = 0.62
		"happy": s = 0.80
	for e in eyes:
		e.scale = Vector3(lerpf(1.0, s, 0.4) if s > 1.0 else 1.0, s, 1.0)

## Рты рисуются один раз на всех героев.
static func _mouth_tex(k: String) -> ImageTexture:
	if _tex.has(k):
		return _tex[k]
	var S := 256
	var img := Image.create(S, S, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var ink := Color(0.12, 0.06, 0.14, 1)
	var dot := func(cx: float, cy: float, r: float, col: Color) -> void:
		for y in range(maxi(int(cy - r - 2), 0), mini(int(cy + r + 2), S)):
			for x in range(maxi(int(cx - r - 2), 0), mini(int(cx + r + 2), S)):
				var a := clampf(r - Vector2(x - cx, y - cy).length() + 0.5, 0.0, 1.0)
				if a > 0.0:
					img.set_pixel(x, y, img.get_pixel(x, y).blend(Color(col.r, col.g, col.b, a * col.a)))
	var pink := Color(0.95, 0.38, 0.58, 0.6)
	match k:
		"smile":
			for i in 60:
				var a := lerpf(0.35, PI - 0.35, i / 59.0)
				dot.call(128.0 + cos(a) * 46.0, 104.0 + sin(a) * 34.0, 7.5, ink)
		"open":
			for i in 13:
				dot.call(104.0 + i * 4.0, 128.0, 42.0, ink)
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
	_tex[k] = ImageTexture.create_from_image(img)
	return _tex[k]
