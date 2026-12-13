extends Node3D
## Наша большая избушка: лобби внутри и она же снаружи, в лагере. Размеры общие.
## Вход смотрит на −Z (к горе). y = 0 — земля, пол на высоте FLOOR.
## Стиль — как у деревьев и героя: гладкие крупные формы, чистые цвета, без текстур и мелочей.
## setup(false) — снаружи: дверь заперта, внутрь не попасть. setup(true) — лобби: двери открываются, стёкла прозрачные.

const W := 12.0                # вдоль X
const D := 9.0                 # вдоль Z
const FLOOR := 0.4
const PITCH := 0.5             # высота венца
const ROWS := 7
const TOP := FLOOR + PITCH * ROWS
const RISE := 3.0              # конёк выше стен на столько
const R := 0.285               # радиус бревна
const OVER := 0.75             # свес крыши
const PORCH := 2.2             # крыльцо
const DOOR_W := 1.9
const DOOR_H := PITCH * 5
const WIN_Y0 := FLOOR + PITCH * 2
const WIN_Y1 := FLOOR + PITCH * 5
## окна: [стена, середина, ширина]; стены: "f" перед, "b" зад, "l" x = −W/2, "r" x = +W/2
const WINDOWS := [["f", -3.5, 2.0], ["f", 3.5, 2.0], ["l", -0.4, 2.0], ["r", -2.0, 1.8]]

const LOG := Color(0.62, 0.45, 0.31)
const DARK := Color(0.37, 0.25, 0.17)
const PLANK := Color(0.66, 0.50, 0.35)
const STONE := Color(0.50, 0.50, 0.51)
const ROOF := Color(0.40, 0.30, 0.23)
const DOOR := Color(0.52, 0.35, 0.22)
const SHUTTER := Color(0.33, 0.43, 0.29)
const CLOTH := Color(0.60, 0.30, 0.24)
const CREAM := Color(0.86, 0.78, 0.62)
const MOSS := Color(0.35, 0.44, 0.30)
const BRASS := Color(0.78, 0.60, 0.28)

var inside := false
var atmo: Node3D
var rng := RandomNumberGenerator.new()
var wood := SurfaceTool.new()  # дерево
var stone := SurfaceTool.new()
var glass := SurfaceTool.new()
var glass_mat: StandardMaterial3D
var doors: Array[Node3D] = []
var night_k := -1.0
var lit_override := -1.0       # заставка: 0…1 — свет в окнах и фонарь вручную (-1 — по времени суток)
var win_lights: Array[OmniLight3D] = []
var bar_mi: MeshInstance3D     # засов снаружи

static func wood_mat() -> StandardMaterial3D:
	return flat_mat(0.9)

static func flat_mat(rough := 0.95) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = rough
	m.metallic_specular = 0.2
	return m

func setup(for_lobby: bool) -> void:
	inside = for_lobby
	rng.seed = 1207
	for s: SurfaceTool in [wood, stone, glass]:
		s.begin(Mesh.PRIMITIVE_TRIANGLES)
	_walls()
	_gables()
	_roof()
	_openings()
	if not inside:             # из лобби крыльцо закрыло бы вид на гору
		_porch()
	_base()
	_chimney()
	add_mesh(wood, wood_mat())
	add_mesh(stone, flat_mat())
	glass_mat = StandardMaterial3D.new()
	glass_mat.roughness = 0.15
	if inside:
		glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glass_mat.albedo_color = Color(0.85, 0.93, 1.0, 0.07)
	else:
		glass_mat.albedo_color = Color(0.45, 0.3, 0.17)
		glass_mat.emission_enabled = true
		glass_mat.emission = Color(1.0, 0.66, 0.28)
	var g := add_mesh(glass, glass_mat)
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_door_leaves()
	if not inside:
		_lantern()
		_collision_out()
		_window_lights()

func add_mesh(s: SurfaceTool, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = s.commit()
	mi.material_override = mat
	add_child(mi)
	return mi

# ---------- кирпичики ----------
func tint(c: Color, k := 0.04) -> Color:
	var v := rng.randf_range(1.0 - minf(k, 0.05), 1.0 + minf(k, 0.05))
	return Color(c.r * v, c.g * v, c.b * v)

## Бревно от a до b: гладкое, края торцов скруглены, торец светлый.
func log_(st: SurfaceTool, a: Vector3, b: Vector3, r: float, col: Color, seg := 20) -> void:
	seg = maxi(seg, 16)
	var ax := (b - a).normalized()
	var sx := ax.cross(Vector3.UP if absf(ax.y) < 0.9 else Vector3.RIGHT).normalized()
	var sy := ax.cross(sx)
	var L := (b - a).length()
	var e := minf(r * 0.3, L * 0.3)
	# профиль вдоль оси: [где, радиус, наклон нормали]
	var prof := []
	for k in 4:
		var an := PI * 0.5 * (1.0 - k / 3.0)
		prof.append([e * (1.0 - sin(an)), r - e * (1.0 - cos(an)), -sin(an)])
	for k in 4:
		var q: Array = prof[3 - k]
		prof.append([L - q[0], q[1], -q[2]])
	for i in prof.size() - 1:
		for k in seg:
			for t in [[0, 0], [1, 1], [1, 0], [0, 0], [0, 1], [1, 1]]:
				var an: float = TAU * (k + t[0]) / seg
				var d := sx * cos(an) + sy * sin(an)
				var q: Array = prof[i + t[1]]
				st.set_color(col)
				st.set_normal((d * sqrt(maxf(0.0, 1.0 - q[2] * q[2])) + ax * q[2]).normalized())
				st.add_vertex(a + ax * q[0] + d * q[1])
	for s in [0, 1]:
		var c := a if s == 0 else b
		var n := -ax if s == 0 else ax
		st.set_color(col.lerp(Color(1.0, 0.86, 0.62), 0.55))
		for k in seg:
			var d0 := sx * cos(TAU * k / seg) + sy * sin(TAU * k / seg)
			var d1 := sx * cos(TAU * (k + 1) / seg) + sy * sin(TAU * (k + 1) / seg)
			_tri(st, c, c + d0 * (r - e), c + d1 * (r - e), n)

func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
	if (b - a).cross(c - a).dot(n) > 0.0:
		var t := b
		b = c
		c = t
	for p in [a, b, c]:
		st.set_normal(n)
		st.add_vertex(p)

## Брусок с мягкими скруглёнными краями.
func box(st: SurfaceTool, c: Vector3, s: Vector3, col: Color, b := Basis.IDENTITY) -> void:
	var e := s * 0.5
	var bev := minf(0.07, minf(e.x, minf(e.y, e.z)) * 0.6)
	var inn := e - Vector3.ONE * bev
	st.set_color(col)
	const N := 4
	for ax in 3:
		var i1 := (ax + 1) % 3
		var i2 := (ax + 2) % 3
		for sg in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[ax] = sg
			var q := []
			for k in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
				var p := Vector3.ZERO
				p[ax] = e[ax] * sg
				p[i1] = inn[i1] * k[0]
				p[i2] = inn[i2] * k[1]
				q.append(p)
			_quad(st, c, b, q, [n, n, n, n])
		# рёбра вдоль оси ax
		for s1 in [-1.0, 1.0]:
			for s2 in [-1.0, 1.0]:
				for k in N:
					var v := []
					var ns := []
					for t in [[k, -1], [k + 1, -1], [k + 1, 1], [k, 1]]:
						var an: float = PI * 0.5 * t[0] / N
						var n := Vector3.ZERO
						n[i1] = cos(an) * s1
						n[i2] = sin(an) * s2
						var p := n * bev
						p[ax] = inn[ax] * t[1]
						p[i1] += inn[i1] * s1
						p[i2] += inn[i2] * s2
						v.append(p)
						ns.append(n)
					_quad(st, c, b, v, ns)
	# углы
	for x in [-1.0, 1.0]:
		for y in [-1.0, 1.0]:
			for z in [-1.0, 1.0]:
				var at := Vector3(inn.x * x, inn.y * y, inn.z * z)
				for j in N:
					for i in N:
						var v := []
						var ns := []
						for t in [[i, j], [i + 1, j], [i + 1, j + 1], [i, j + 1]]:
							var th: float = PI * 0.5 * t[0] / N
							var ph: float = PI * 0.5 * t[1] / N
							var n := Vector3(cos(ph) * cos(th) * x, sin(ph) * y, cos(ph) * sin(th) * z)
							ns.append(n)
							v.append(at + n * bev)
						_quad(st, c, b, v, ns)

func _quad(st: SurfaceTool, c: Vector3, b: Basis, q: Array, n: Array) -> void:
	var idx := [0, 1, 2, 0, 2, 3]
	if (q[2] - q[0]).cross(q[3] - q[1]).dot(n[0] + n[2]) > 0.0:
		idx = [0, 2, 1, 0, 3, 2]
	for i in idx:
		st.set_normal((b * (n[i] as Vector3)).normalized())
		st.add_vertex(c + b * (q[i] as Vector3))

## Камень: округлый; lump — насколько неровный.
func rock(st: SurfaceTool, c: Vector3, s: Vector3, col: Color, b := Basis.IDENTITY, soft := 0.5, lump := 0.0) -> void:
	const NU := 20
	const NV := 12
	var pw := func(x: float) -> float: return signf(x) * pow(absf(x), soft)
	var pts := []
	for j in NV + 1:
		var row := []
		var ph := -PI / 2 + PI * j / NV
		for i in NU + 1:
			var th := TAU * i / NU
			row.append(Vector3(pw.call(cos(ph)) * pw.call(cos(th)), pw.call(sin(ph)), pw.call(cos(ph)) * pw.call(sin(th))))
		pts.append(row)
	if lump > 0.0:
		var ph := Vector3(rng.randf(), rng.randf(), rng.randf()) * TAU
		for row: Array in pts:
			for i in row.size():
				var q: Vector3 = row[i]
				var f := sin(q.x * 3.1 + ph.x) + sin(q.y * 3.7 + ph.y) + sin(q.z * 3.3 + ph.z) + 0.5 * sin((q.x - q.z) * 6.0 + ph.y)
				row[i] = q * (1.0 + lump * f)
	st.set_color(col)
	for j in NV:
		for i in NU:
			for k in [[0, 0], [1, 1], [1, 0], [0, 0], [0, 1], [1, 1]]:
				var p: Vector3 = pts[j + k[0]][i + k[1]]
				var nn := Vector3(p.x / s.x, p.y / s.y, p.z / s.z)
				if lump > 0.0:
					var jj: int = clampi(j + k[0], 1, NV - 1)
					var ii: int = (i + k[1]) % NU
					var du: Vector3 = (pts[jj][(ii + 1) % NU] - pts[jj][(ii + NU - 1) % NU]) * s
					var dv: Vector3 = (pts[jj + 1][ii] - pts[jj - 1][ii]) * s
					var cr := du.cross(dv)
					if cr.length() > 0.0001 and j + k[0] > 0 and j + k[0] < NV:
						nn = cr * signf(cr.dot(nn))
				st.set_normal((b * nn).normalized())
				st.add_vertex(c + b * (p * s * 0.5))

# ---------- сруб ----------
func _cuts(wall: String, y: float) -> Array:
	var out := []
	for w in WINDOWS:
		if w[0] == wall and y > WIN_Y0 - 0.02 and y < WIN_Y1 + 0.02:
			out.append([w[1] - w[2] * 0.5, w[1] + w[2] * 0.5])
	if wall == "f" and y < FLOOR + DOOR_H + 0.02:
		out.append([-DOOR_W * 0.5, DOOR_W * 0.5])
	return out

func _row(wall: String, y: float, half: float) -> void:
	var cuts := _cuts(wall, y)
	cuts.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
	var col := tint(LOG)
	var x := -half
	cuts.append([half, INF])
	for c in cuts:
		if c[0] - x > 0.05:
			log_(wood, _on(wall, x, y), _on(wall, c[0], y), R, col)
		x = c[1]

func _on(wall: String, t: float, y: float) -> Vector3:
	match wall:
		"f": return Vector3(t, y, -D * 0.5)
		"b": return Vector3(t, y, D * 0.5)
		"l": return Vector3(-W * 0.5, y, t)
	return Vector3(W * 0.5, y, t)

func _walls() -> void:
	for i in ROWS:
		var y := FLOOR + PITCH * (i + 0.5)
		for w in ["f", "b"]:
			_row(w, y, W * 0.5 + 0.55)
		for w in ["l", "r"]:
			_row(w, y + 0.1, D * 0.5 + 0.55)
	for w in ["f", "b"]:
		_row(w, TOP + 0.1, W * 0.5 + 0.55)

## Высота крыши (низ) на расстоянии |z| от конька.
static func roof_y(z: float) -> float:
	return TOP + 0.2 + RISE * (1.0 - absf(z) / (D * 0.5))

func _gables() -> void:
	var y := TOP + PITCH * 0.5 + 0.1
	while y < TOP + RISE:
		var half := D * 0.5 * (1.0 - (y + 0.02 - TOP - 0.2) / RISE)
		if half > 0.15:
			for w in ["l", "r"]:
				_row(w, y, half)
		y += PITCH

func _roof() -> void:
	var slope := atan2(RISE, D * 0.5)
	for side in [-1.0, 1.0]:
		var ext: float = PORCH + 0.35 if side < 0 and not inside else OVER
		var run: float = D * 0.5 + ext
		var ln := run / cos(slope)
		var b := Basis(Vector3.RIGHT, slope * side)
		# потолок изнутри
		box(wood, Vector3(0, roof_y(0) + 0.06 - RISE / (D * 0.5) * run * 0.5, side * run * 0.5), Vector3(W + OVER * 2, 0.14, ln), PLANK * 0.85, b)
		# снаружи крыша толстыми мягкими ярусами, как юбки у ёлок
		var rows := 5 if side < 0 and not inside else 4
		for j in rows:
			var d := (j + 0.5) * ln / rows
			var at := Vector3(0, roof_y(0) + 0.32 - d * sin(slope), side * d * cos(slope))
			box(wood, at, Vector3(W + OVER * 2 + 0.3, 0.3, ln / rows + 0.3), ROOF * (1.06 if j % 2 == 0 else 0.94), Basis(Vector3.RIGHT, (slope - 0.1) * side))
	log_(wood, Vector3(-W * 0.5 - OVER - 0.3, roof_y(0) + 0.42, 0), Vector3(W * 0.5 + OVER + 0.3, roof_y(0) + 0.42, 0), 0.3, DARK)
	if inside:
		for x in [-3.0, 3.0]:
			log_(wood, Vector3(x, TOP + 0.05, -D * 0.5), Vector3(x, TOP + 0.05, D * 0.5), 0.22, DARK)

func _openings() -> void:
	for w in WINDOWS:
		var y := (WIN_Y0 + WIN_Y1) * 0.5
		var h := WIN_Y1 - WIN_Y0
		var across: bool = w[0] == "f" or w[0] == "b"
		var put := func(dt: float, dy: float, sw: float, sh: float, th: float, col: Color) -> void:
			box(wood, _on(w[0], w[1] + dt, y + dy), Vector3(sw, sh, th) if across else Vector3(th, sh, sw), col)
		for s in [-1.0, 1.0]:
			put.call(s * w[2] * 0.5, 0.0, 0.24, h + 0.3, 0.72, DARK)
			put.call(0.0, s * h * 0.5, w[2] + 0.4, 0.24, 0.76, DARK)
		put.call(0.0, 0.0, 0.11, h, 0.12, DARK)
		put.call(0.0, 0.0, w[2], 0.11, 0.12, DARK)
		box(glass, _on(w[0], w[1], y), Vector3(w[2], h, 0.02) if across else Vector3(0.02, h, w[2]), Color.WHITE)
		if inside:
			continue
		# ставни
		var out := Vector3(0, 0, -1) if w[0] == "f" else (Vector3(-1, 0, 0) if w[0] == "l" else Vector3(1, 0, 0))
		for s in [-1.0, 1.0]:
			var tt: float = w[1] + s * (w[2] * 0.5 + 0.5)
			box(wood, _on(w[0], tt, y) + out * 0.34, Vector3(0.7, h + 0.1, 0.14) if across else Vector3(0.14, h + 0.1, 0.7), SHUTTER)
	for s in [-1.0, 1.0]:
		box(wood, Vector3(s * (DOOR_W * 0.5 + 0.04), FLOOR + DOOR_H * 0.5, -D * 0.5), Vector3(0.28, DOOR_H + 0.1, 0.76), DARK)
	box(wood, Vector3(0, FLOOR + DOOR_H + 0.04, -D * 0.5), Vector3(DOOR_W + 0.7, 0.3, 0.8), DARK)

## Порог и две створки на петлях (в лобби распахиваются наружу).
func _door_leaves() -> void:
	var th := SurfaceTool.new()
	th.begin(Mesh.PRIMITIVE_TRIANGLES)
	box(th, Vector3(0, FLOOR - 0.03, -D * 0.5), Vector3(DOOR_W + 0.1, 0.14, 0.62), DARK)
	add_mesh(th, wood_mat())
	for s in [-1.0, 1.0]:
		var hinge := Node3D.new()
		hinge.position = Vector3(s * (DOOR_W * 0.5 - 0.08), FLOOR, -D * 0.5 - 0.08)
		add_child(hinge)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var lw := DOOR_W * 0.5 - 0.1
		for k in 3:
			box(st, Vector3(-s * (k + 0.5) * lw / 3, DOOR_H * 0.5, 0), Vector3(lw / 3 + 0.01, DOOR_H - 0.06, 0.16), DOOR * (0.94 if k == 1 else 1.0))
		for y in [0.45, DOOR_H - 0.5]:
			box(st, Vector3(-s * lw * 0.5, y, 0), Vector3(lw - 0.1, 0.2, 0.24), DOOR * 0.78)
		for side in [-1.0, 1.0]:
			rock(st, Vector3(-s * (lw - 0.14), DOOR_H * 0.45, side * 0.13), Vector3(0.15, 0.15, 0.15), BRASS, Basis.IDENTITY, 1.0)
		if s < 0:
			box(st, Vector3(lw + 0.06, DOOR_H * 0.5, -0.1), Vector3(0.2, DOOR_H - 0.06, 0.1), DOOR * 0.78)
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = wood_mat()
		hinge.add_child(mi)
		doors.append(hinge)
	if inside:
		return
	# снаружи: засов
	var bar := SurfaceTool.new()
	bar.begin(Mesh.PRIMITIVE_TRIANGLES)
	box(bar, Vector3(0, FLOOR + 0.95, -D * 0.5 - 0.36), Vector3(1.8, 0.24, 0.16), DARK)
	bar_mi = add_mesh(bar, wood_mat())

const FONT := preload("res://assets/fonts/PlaypenSans.ttf")
func sign_text(s: String, size_px: int, col := Color(0.22, 0.12, 0.07)) -> Label3D:
	var f := FontVariation.new()
	f.base_font = FONT
	f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 700}
	var l := Label3D.new()
	l.text = s
	l.font = f
	l.font_size = size_px
	l.pixel_size = 0.0027
	l.modulate = col
	l.outline_size = 0
	l.double_sided = false
	l.shaded = true
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return l

func _part(to: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	to.add_child(mi)
	return mi

func _porch() -> void:
	var z0 := -D * 0.5 - 0.2
	for i in 4:
		box(wood, Vector3(0, FLOOR - 0.1, z0 - (i + 0.5) * PORCH / 4), Vector3(W + 0.6, 0.2, PORCH / 4 - 0.01), PLANK)
	var ze := z0 - PORCH + 0.25
	for x in [-W * 0.5, -2.1, 2.1, W * 0.5]:
		log_(wood, Vector3(x, -0.6, ze), Vector3(x, roof_y(ze) - 0.05, ze), 0.2, DARK)
	for s in [-1.0, 1.0]:
		log_(wood, Vector3(s * 2.1, FLOOR + 0.75, ze), Vector3(s * W * 0.5, FLOOR + 0.75, ze), 0.12, LOG)
		log_(wood, Vector3(s * W * 0.5, FLOOR + 0.75, ze), Vector3(s * W * 0.5, FLOOR + 0.75, z0), 0.12, LOG)
	box(wood, Vector3(0, 0.1, z0 - PORCH - 0.26), Vector3(3.8, 0.22, 0.55), PLANK)
	_radio(Vector3(1.7, FLOOR, z0 - 0.55))

## старое радио на ящике у стены рядом с дверью; звук слышно только рядом
func _radio(at: Vector3) -> void:
	var bakel := Color(0.36, 0.20, 0.12)
	box(wood, at + Vector3(0, 0.18, 0), Vector3(0.6, 0.36, 0.42), DARK)         # ящик
	box(wood, at + Vector3(0, 0.36 + 0.11, 0), Vector3(0.35, 0.22, 0.15), bakel)  # корпус
	box(wood, at + Vector3(-0.06, 0.47, -0.08), Vector3(0.18, 0.15, 0.02), Color(0.82, 0.72, 0.5))  # решётка
	for i in 4:
		box(wood, at + Vector3(-0.06, 0.42 + i * 0.035, -0.092), Vector3(0.18, 0.008, 0.01), DARK)
	box(wood, at + Vector3(0.1, 0.5, -0.08), Vector3(0.07, 0.04, 0.02), CREAM)   # шкала
	for dx in [0.095, 0.145]:
		log_(wood, at + Vector3(dx, 0.43, -0.075), at + Vector3(dx, 0.43, -0.105), 0.022, BRASS, 8)
	log_(wood, at + Vector3(0.14, 0.58, 0.03), at + Vector3(0.0, 0.88, 0.1), 0.006, BRASS, 6)  # антенна
	var pl := AudioStreamPlayer3D.new()
	pl.stream = load("res://assets/sounds/music_radio.ogg")
	if pl.stream is AudioStreamOggVorbis:
		pl.stream.loop = true
	pl.unit_size = 2.5
	pl.max_distance = 22.0
	pl.volume_db = -6.0
	if AudioServer.get_bus_index("Music") >= 0:
		pl.bus = "Music"
	pl.volume_db = -60.0
	pl.position = at + Vector3(0, 0.5, 0)
	add_child(pl)
	radio_pl = pl
	radio_fx = Node3D.new()
	radio_fx.position = at + Vector3(-0.06, 0.47, -0.11)     # из решётки динамика
	add_child(radio_fx)
	for i in 2:                                            # волны: две тонкие, едва видные
		var t := TorusMesh.new()
		t.inner_radius = 0.485
		t.outer_radius = 0.5
		t.rings = 20
		t.ring_segments = 4
		var rm := StandardMaterial3D.new()
		rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rm.albedo_color = Color(1.0, 0.9, 0.6, 0.0)
		var mi := MeshInstance3D.new()
		mi.mesh = t
		mi.material_override = rm
		mi.rotation.x = PI * 0.5
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		radio_fx.add_child(mi)
		radio_waves.append(mi)
	for i in 2:                                            # нотки: две маленькие, полупрозрачные
		var l := Label3D.new()
		l.text = "♪" if i != 1 else "♫"
		l.font_size = 48
		l.pixel_size = 0.0022
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.shaded = false
		l.double_sided = true
		l.no_depth_test = false
		l.outline_size = 0
		l.modulate = Color(1.0, 0.92, 0.55, 0.0)
		radio_fx.add_child(l)
		radio_notes.append(l)

func _radio_fx(delta: float, on: bool) -> void:
	radio_t += delta
	var cam := get_viewport().get_camera_3d()
	var show := on and cam != null and cam.global_position.distance_to(radio_fx.global_position) < 30.0
	radio_fx.visible = show
	if not show:
		return
	for i in radio_waves.size():
		var k := fposmod(radio_t / 3.0 + i / 2.0, 1.0)
		var m: MeshInstance3D = radio_waves[i]
		m.position.z = -k * 0.35
		m.scale = Vector3.ONE * lerpf(0.15, 0.45, k)
		(m.material_override as StandardMaterial3D).albedo_color.a = 0.10 * sin(k * PI) * (1.0 - k)
	for i in radio_notes.size():
		var k := fposmod(radio_t / 4.0 + i * 0.5, 1.0)
		var l: Label3D = radio_notes[i]
		l.position = Vector3(sin(k * 6.0 + i * 2.0) * 0.06 + (i - 0.5) * 0.1, 0.1 + k * 0.5, -0.15 - k * 0.1)
		l.modulate.a = sin(k * PI) * 0.35

func _base() -> void:
	# фундамент: крупные округлые камни
	for w in ["f", "b", "l", "r"]:
		var half := (W if w == "f" or w == "b" else D) * 0.5 + 0.1
		var n := 7 if w == "f" or w == "b" else 5
		for i in n:
			var st := half * 2.0 / n
			rock(stone, _on(w, -half + (i + 0.5) * st, FLOOR - 0.65), Vector3(st * 1.1, 1.2, 1.0), tint(STONE), Basis.IDENTITY, 0.55, 0.05)
	if not inside:
		return
	for q in [["l", 0.0, D], ["r", 0.0, D], ["b", 0.0, W], ["f", -(W + DOOR_W) * 0.25, (W - DOOR_W) * 0.5], ["f", (W + DOOR_W) * 0.25, (W - DOOR_W) * 0.5]]:
		var across: bool = q[0] == "f" or q[0] == "b"
		var at := _on(q[0], q[1], FLOOR + 0.06)
		at -= Vector3(0, 0, signf(at.z) * 0.22) if across else Vector3(signf(at.x) * 0.22, 0, 0)
		box(wood, at, Vector3(q[2], 0.3, 0.24) if across else Vector3(0.24, 0.3, q[2]), DARK)
	# пол: широкие доски чуть разных оттенков, с тёмными щелями
	box(wood, Vector3(0, FLOOR - 0.2, 0), Vector3(W + 0.5, 0.1, D + 0.5), DARK)
	var tones := [0.80, 0.90, 0.75, 0.86, 0.78, 0.92, 0.82]
	for i in 16:
		box(wood, Vector3(-W * 0.5 + (i + 0.5) * W / 16, FLOOR - 0.09, 0), Vector3(W / 16 - 0.02, 0.18, D), PLANK * tones[i % 7])

func _chimney() -> void:
	var z := D * 0.5 - 0.55
	var y := TOP + 0.6
	while y < roof_y(0) + 1.7:
		rock(stone, Vector3(0, y, z), Vector3(1.35, 0.85, 1.25), tint(STONE), Basis.IDENTITY, 0.5, 0.05)
		y += 0.66
	rock(stone, Vector3(0, y - 0.15, z), Vector3(1.6, 0.5, 1.5), STONE * 0.85, Basis.IDENTITY, 0.5)

func chimney_top() -> Vector3:
	return Vector3(0, roof_y(0) + 2.4, D * 0.5 - 0.55)

## Фонарь у двери.
var lamp: OmniLight3D
var radio_fx: Node3D
var radio_waves: Array[MeshInstance3D] = []
var radio_notes: Array[Label3D] = []
var radio_t := 0.0
var radio_pl: AudioStreamPlayer3D   # молчит, пока идёт заставка
const RADIO_DB := -6.0

func _lantern() -> void:
	var sm := SphereMesh.new()
	sm.radius = 0.11
	sm.height = 0.24
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.8, 0.45)
	m.emission_enabled = true
	m.emission = Color(1.0, 0.66, 0.3)
	m.emission_energy_multiplier = 2.5
	var p := Vector3(1.5, FLOOR + 2.0, -D * 0.5 - 0.42)
	_part(self, sm, m, p)
	lamp = OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.68, 0.38)
	lamp.omni_range = 7.0
	lamp.light_energy = 0.0
	lamp.position = p + Vector3(0, 0, -0.2)
	add_child(lamp)

## Тёплый свет из окон (включается только в заставке: lit_override).
func _window_lights() -> void:
	for w in WINDOWS:
		if w[0] == "b":
			continue
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.7, 0.35)
		l.omni_range = 6.5
		l.light_energy = 0.0
		l.shadow_enabled = false
		l.visible = false
		var out := Vector3(0, 0, -1) if w[0] == "f" else (Vector3(-1, 0, 0) if w[0] == "l" else Vector3(1, 0, 0))
		l.position = _on(w[0], w[1], (WIN_Y0 + WIN_Y1) * 0.5) + out * 1.0
		add_child(l)
		win_lights.append(l)

func _process(delta: float) -> void:
	if radio_pl != null:
		var par := get_parent()
		var quiet: bool = par != null and par.get("intro_on") == true
		_radio_fx(delta, not quiet)
		if quiet:
			radio_pl.stop()
			radio_pl.volume_db = -60.0
		else:
			if not radio_pl.playing:
				radio_pl.play()
			radio_pl.volume_db = move_toward(radio_pl.volume_db, RADIO_DB, delta * 30.0)   # плавное появление
	if inside or atmo == null:
		return
	var h: float = fmod(atmo.hour, 24.0)
	var to := 1.0 if h > 18.5 or h < 6.5 else 0.0
	night_k = to if night_k < 0.0 else move_toward(night_k, to, delta * 0.2)
	var k := night_k if lit_override < 0.0 else lit_override
	glass_mat.emission_energy_multiplier = lerpf(0.35, 3.0, k) if lit_override < 0.0 else lerpf(0.0, 3.0, k)
	lamp.light_energy = 1.8 * k
	lamp.visible = k > 0.0
	for l in win_lights:
		l.light_energy = 2.2 * lit_override if lit_override > 0.0 else 0.0
		l.visible = lit_override > 0.0

## Створки двери: open 0 — закрыты, 1 — распахнуты наружу (засов на время убирается).
func set_door(open: float) -> void:
	doors[0].rotation.y = -1.9 * open
	doors[1].rotation.y = 1.9 * open
	if bar_mi != null:
		bar_mi.visible = open < 0.02

# ---------- столкновения ----------
func solid(body: StaticBody3D, c: Vector3, s: Vector3, b := Basis.IDENTITY) -> void:
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = s
	cs.shape = bx
	cs.transform = Transform3D(b, c)
	body.add_child(cs)

func _collision_out() -> void:
	var body := StaticBody3D.new()
	body.set_meta("wood", true)
	add_child(body)
	solid(body, Vector3(0, TOP * 0.5 - 0.3, 0), Vector3(W + 0.5, TOP + 0.6, D + 0.5))
	var z0 := -D * 0.5 - 0.2
	solid(body, Vector3(0, FLOOR * 0.5 - 0.31, z0 - PORCH * 0.5), Vector3(W + 0.6, FLOOR + 0.58, PORCH))
	# ступеньки — пологий скат, чтобы не запинаться
	solid(body, Vector3(0, FLOOR * 0.5 - 0.16, z0 - PORCH - 0.4), Vector3(3.8, 0.3, 1.0), Basis(Vector3.RIGHT, -0.40))
	var ze := z0 - PORCH + 0.25
	for x in [-W * 0.5, -2.1, 2.1, W * 0.5]:
		solid(body, Vector3(x, 1.4, ze), Vector3(0.3, 3.0, 0.3))
	for s in [-1.0, 1.0]:
		solid(body, Vector3(s * (W * 0.5 + 2.1) * 0.5, FLOOR + 0.45, ze), Vector3(W * 0.5 - 2.1, 0.9, 0.16))
		solid(body, Vector3(s * W * 0.5, FLOOR + 0.45, z0 - PORCH * 0.5), Vector3(0.16, 0.9, PORCH))
	# крыша — два ската
	var slope := atan2(RISE, D * 0.5)
	for side in [-1.0, 1.0]:
		var run: float = D * 0.5 + (PORCH + 0.35 if side < 0 else OVER)
		solid(body, Vector3(0, roof_y(0) + 0.1 - RISE / (D * 0.5) * run * 0.5, side * run * 0.5), Vector3(W + OVER * 2, 0.4, run / cos(slope)), Basis(Vector3.RIGHT, slope * side))
	var hull := CollisionShape3D.new()
	var cv := ConvexPolygonShape3D.new()
	var pts := PackedVector3Array()
	for x in [-W * 0.5, W * 0.5]:
		pts.append_array([Vector3(x, TOP, -D * 0.5), Vector3(x, TOP, D * 0.5), Vector3(x, TOP + RISE, 0)])
	cv.points = pts
	hull.shape = cv
	body.add_child(hull)
	solid(body, Vector3(0, TOP + RISE * 0.5 + 0.6, D * 0.5 - 0.55), Vector3(1.4, RISE + 1.6, 1.3))
