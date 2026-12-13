extends RefCounted
## Ведро со смайликом — прежняя «голова» героя (до 30.11.2026). СЕЙЧАС В ИГРЕ НЕ ИСПОЛЬЗУЕТСЯ:
## лежит про запас, потом станет головным убором (решение пользователя).
## Надеть: var b := BucketHat.new(); b.build(hero, узел_на_голове) — узел стоит у края ведра (его низ).
## Размер подогнан под старую голову (радиус края 0.32); под новую масштабировать узел.

var faces := {}                # лица на ведре: обычное, рот открыт, жуёт, доволен

## Лицо на ведре. Рисуется один раз на все вёдра.
static var _face_cache := {}
func _smiley_texture(kind := "smile") -> ImageTexture:
	if _face_cache.has(kind):
		return _face_cache[kind]
	var S := 256
	var img := Image.create(S, S, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var ink := Color(0.08, 0.07, 0.1, 1)
	var dot := func(cx: float, cy: float, r: float, col: Color) -> void:
		for y in range(int(cy - r - 2), int(cy + r + 2)):
			for x in range(int(cx - r - 2), int(cx + r + 2)):
				if x < 0 or y < 0 or x >= S or y >= S:
					continue
				var a := clampf(r - Vector2(x - cx, y - cy).length() + 0.5, 0.0, 1.0)
				if a > 0.0:
					img.set_pixel(x, y, img.get_pixel(x, y).blend(Color(col.r, col.g, col.b, a * col.a)))
	var arc := func(cx: float, cy: float, rx: float, ry: float, a0: float, a1: float, r: float) -> void:
		for i in 60:
			var a := lerpf(a0, a1, i / 59.0)
			dot.call(cx + cos(a) * rx, cy + sin(a) * ry, r, ink)
	var pink := Color(0.95, 0.42, 0.42, 0.55)
	match kind:
		"open":
			# глаза шире, рот нараспашку
			for i in 11:
				dot.call(86.0, 78.0 + i * 3.0, 17.0, ink)
				dot.call(170.0, 78.0 + i * 3.0, 17.0, ink)
			for i in 13:
				dot.call(104.0 + i * 4.0, 180.0, 40.0, ink)
			for i in 9:
				dot.call(112.0 + i * 4.0, 203.0, 14.0, Color(0.90, 0.30, 0.30, 1))
		"chew_l", "chew_r":
			# щека надута, глаза зажмурены
			var m := -1.0 if kind == "chew_l" else 1.0
			for x in [88.0, 168.0]:
				arc.call(x, 112.0, 20.0, 15.0, PI + 0.15, TAU - 0.15, 8.0)
			dot.call(128.0 + m * 76.0, 168.0, 27.0, pink)
			arc.call(128.0 + m * 76.0, 168.0, 30.0, 30.0, -1.1 if m > 0.0 else PI - 1.1, 1.1 if m > 0.0 else PI + 1.1, 6.0)
			for i in 40:
				var q := i / 39.0
				dot.call(98.0 + q * 60.0 + m * 10.0, 176.0 + sin(q * TAU) * 7.0 * m, 8.5, ink)
		"happy":
			for x in [86.0, 170.0]:
				arc.call(x, 116.0, 22.0, 24.0, PI + 0.1, TAU - 0.1, 9.5)
			for x in [56.0, 200.0]:
				dot.call(x, 146.0, 20.0, pink)
			arc.call(128.0, 132.0, 66.0, 66.0, 0.18, PI - 0.18, 10.0)
		_:
			for i in 9:
				dot.call(88.0, 92.0 + i * 3.0, 15.0, ink)
				dot.call(168.0, 92.0 + i * 3.0, 15.0, ink)
			for i in 60:
				var a := lerpf(0.18, PI - 0.18, i / 59.0)
				dot.call(128.0 + cos(a) * 72.0, 128.0 + sin(a) * 62.0, 9.0, ink)
	_face_cache[kind] = ImageTexture.create_from_image(img)
	return _face_cache[kind]

## Ведро одной поверхностью: стенка с ободками, без стыков.
func _bucket_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := []          # радиус, высота, тёмный ли
	rows.append([0.300, 0.004, 1.0])
	var N := 160
	for i in N + 1:
		var y := lerpf(0.0, 0.5, float(i) / N)
		var r := lerpf(0.32, 0.25, y / 0.5)
		var k := 0.0
		for q in [[0.024, 0.030, 0.024], [0.262, 0.026, 0.016], [0.478, 0.026, 0.018]]:
			var u: float = (y - q[0]) / q[1]
			if absf(u) < 1.0:
				r += pow(cos(u * PI * 0.5), 1.5) * q[2]
				k = cos(u * PI * 0.5)
		rows.append([r, y, k])
	rows.append([0.236, 0.502, 0.0])
	rows.append([0.222, 0.492, 0.0])
	rows.append([0.0, 0.492, 0.0])
	var S := 56
	var c0 := Color(0.74, 0.78, 0.82)
	var c1 := Color(0.55, 0.58, 0.63)
	for i in rows.size():
		var a: Array = rows[maxi(i - 1, 0)]
		var b: Array = rows[mini(i + 1, rows.size() - 1)]
		var nv := Vector2(b[1] - a[1], a[0] - b[0]).normalized()
		for j in S + 1:
			var an := TAU * j / S
			st.set_color(c0.lerp(c1, rows[i][2]))
			st.set_normal(Vector3(cos(an) * nv.x, nv.y, sin(an) * nv.x))
			st.add_vertex(Vector3(cos(an) * rows[i][0], rows[i][1], sin(an) * rows[i][0]))
	for i in rows.size() - 1:
		for j in S:
			var p := i * (S + 1) + j
			for q in [p, p + 1, p + S + 1, p + 1, p + S + 2, p + S + 1]:
				st.add_index(q)
	return st.commit()

## Дужка ведра: трубка по полуокружности.
func _handle_mesh(radius: float, tube: float, tilt: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var N := 24
	var R := 8
	var ring := []
	for i in N + 1:
		var a := PI * i / N
		var c := Vector3(cos(a) * radius, -sin(a) * radius * cos(tilt), -sin(a) * radius * sin(tilt))
		var tan := Vector3(-sin(a), -cos(a) * cos(tilt), -cos(a) * sin(tilt)).normalized()
		var n1 := tan.cross(Vector3.FORWARD if absf(tan.z) < 0.9 else Vector3.UP).normalized()
		var n2 := tan.cross(n1)
		var pts := []
		for j in R:
			var b := TAU * j / R
			var nn := n1 * cos(b) + n2 * sin(b)
			pts.append([c + nn * tube, nn])
		ring.append(pts)
	for i in N:
		for j in R:
			var j2 := (j + 1) % R
			for q in [[i, j], [i + 1, j], [i + 1, j2], [i, j], [i + 1, j2], [i, j2]]:
				var v = ring[q[0]][q[1]]
				st.set_normal(v[1])
				st.add_vertex(v[0])
	return st.commit()

## with_face — рисовать смайлик (на герое-шляпе не нужен: лицо уже есть).
func build(hero: Node3D, hat: Node3D, with_face := true) -> void:
	var metal: StandardMaterial3D = hero._mat(Color.WHITE, 0.35, 0.75)
	metal.vertex_color_use_as_albedo = true
	metal.vertex_color_is_srgb = true
	var dark: StandardMaterial3D = hero._mat(Color(0.10, 0.10, 0.12), 0.9)
	dark.next_pass = null
	var metal_dark: StandardMaterial3D = hero._mat(Color(0.55, 0.58, 0.63), 0.4, 0.8)
	hero._part(hat, _bucket_mesh(), metal)
	# внутри ведра темно
	var inner := CylinderMesh.new()
	inner.top_radius = 0.23
	inner.bottom_radius = 0.298
	inner.height = 0.46
	inner.radial_segments = 40
	inner.cap_bottom = false
	inner.flip_faces = true
	hero._part(hat, inner, dark, Vector3(0, 0.25, 0))
	# ушки у края и дужка: лежит спереди на ободе
	for side in [-1.0, 1.0]:
		var ear := SphereMesh.new()
		ear.radius = 0.036
		ear.height = 0.072
		hero._part(hat, ear, metal_dark, Vector3(0.325 * side, 0.12, 0))
	var hm: MeshInstance3D = hero._part(hat, _handle_mesh(0.333, 0.014, deg_to_rad(84)), metal_dark, Vector3(0, 0.12, 0))
	hm.scale = Vector3(1, 1, 1.12)
	# смайлик нарисован на ведре
	if not with_face:
		return
	for kind in ["smile", "open", "chew_l", "chew_r", "happy"]:
		var dec := Decal.new()
		dec.texture_albedo = _smiley_texture(kind)
		dec.size = Vector3(0.42, 0.5, 0.34)
		dec.rotation = Vector3(PI / 2, 0, 0)
		dec.position = Vector3(0, 0.27, -0.12)
		dec.upper_fade = 0.0
		dec.lower_fade = 0.0
		dec.layers = 1 if hero.remote else 2
		dec.visible = kind == "smile"
		hat.add_child(dec)
		faces[kind] = dec
