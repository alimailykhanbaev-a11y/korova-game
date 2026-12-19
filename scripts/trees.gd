extends RefCounted
## Мультяшные деревья, кусты и камни: пухлые, гладкие, лепятся прямо в коде.
## Имена те же, что у прежних моделей (Pine, Tree, ...), поэтому где что растёт — не меняется.

const Blob := preload("res://scripts/blob.gd")
const SHADER := preload("res://scripts/toon_nature.gdshader")

## сосны: высота, радиус, ярусов, откуда крона, цвет тёмный, цвет светлый
const PINE := {
	"Pine": [8.6, 2.55, 5, 1.35, Color(0.12, 0.35, 0.27), Color(0.33, 0.60, 0.36)],
	"Pine-699sFuLCN2": [9.6, 2.35, 6, 1.6, Color(0.10, 0.32, 0.30), Color(0.27, 0.55, 0.42)],
	"Pine-79gmlLnweB": [10.2, 2.75, 6, 1.6, Color(0.13, 0.36, 0.22), Color(0.38, 0.62, 0.31)],
	"Pine-Zt62gceKXZ": [7.0, 2.6, 4, 1.0, Color(0.15, 0.40, 0.25), Color(0.43, 0.67, 0.33)],
	"Pine-rfnxJv0Rqa": [7.4, 2.3, 4, 1.6, Color(0.11, 0.33, 0.29), Color(0.30, 0.58, 0.40)],
}
## лиственные: высота ствола, радиус кроны, высота кроны, комков, цвет тёмный, светлый, изгиб
const LEAF := {
	"Tree": [3.6, 2.1, 1.9, 8, Color(0.24, 0.48, 0.15), Color(0.58, 0.76, 0.24), 0.3],
	"Tree-QVOop92WmG": [4.2, 2.0, 2.3, 8, Color(0.18, 0.44, 0.18), Color(0.46, 0.70, 0.26), 0.5],
	"Tree-aVOxaHRPWe": [2.9, 2.4, 1.6, 9, Color(0.30, 0.51, 0.14), Color(0.68, 0.79, 0.27), 0.4],
	"Twisted Tree": [4.8, 3.1, 2.2, 10, Color(0.72, 0.28, 0.13), Color(0.98, 0.62, 0.22), 1.2],
	"Twisted Tree-8oraKn9m0x": [4.4, 3.3, 2.0, 10, Color(0.66, 0.18, 0.17), Color(0.95, 0.42, 0.28), -1.1],
}
const DEADS := {"Dead Tree": 1, "Dead Tree-CD4edbPSGm": 2}
const BUSH := {"Bush": 0, "Bush with Flowers": 1}
## камни: размер главной глыбы, смещение и размер второй
const ROCK := {
	"Rock Medium": [Vector3(1.5, 1.0, 1.15), Vector3(0.75, -0.1, 0.45), 0.62, 11],
	"Rock Medium-JQxF95498B": [Vector3(1.15, 1.35, 1.2), Vector3(-0.95, -0.2, 0.5), 0.6, 23],
	"Rock Medium-s1OJ3bBzqc": [Vector3(1.35, 1.2, 1.1), Vector3(0.2, -0.2, 1.05), 0.55, 37],
	# Вершина (горная местность): крупные глыбы, плиты-карнизы и шпили. Пятый — сужение кверху, шестой — насколько тёмный камень
	"Rock Crag": [Vector3(2.0, 1.55, 1.7), Vector3(1.35, -0.2, 0.7), 0.58, 51, 0.0, 0.8],
	"Rock Crag-gT4oQ1": [Vector3(1.7, 1.9, 1.8), Vector3(-1.1, -0.3, 0.9), 0.55, 53, 0.25, 0.8],
	"Rock Slab": [Vector3(2.7, 0.9, 1.6), Vector3(-1.4, 0.0, 0.5), 0.55, 61, 0.0, 0.85],
	"Rock Slab-hK8nB5": [Vector3(2.3, 1.1, 2.0), Vector3(1.0, -0.1, -0.8), 0.5, 67, 0.15, 0.85],
	"Rock Spire": [Vector3(1.7, 2.7, 1.6), Vector3(0.9, -0.5, 0.5), 0.55, 73, 0.5, 0.78],
	"Rock Spire-yR2wD7": [Vector3(1.6, 2.4, 1.7), Vector3(-0.8, -0.5, 0.4), 0.6, 79, 0.45, 0.78],
}
const BARK := Color(0.56, 0.38, 0.26)
const BARK_DARK := Color(0.44, 0.29, 0.21)

static func has(name: String) -> bool:
	return PINE.has(name) or LEAF.has(name) or DEADS.has(name) or BUSH.has(name) or ROCK.has(name)

## lift — на сколько поднять крону (Снежный лес). mossy — мох на камнях (только где тепло).
## Возвращает [меш, тела]; тело — [точки выпуклой оболочки, листва ли это].
static func make(name: String, snowy: bool, lift := 0.0, mossy := true) -> Array:
	var b := Builder.new()
	b.rng.seed = hash(name)
	if PINE.has(name):
		_pine(b, PINE[name], lift)
	elif LEAF.has(name):
		_leafy(b, LEAF[name])
	elif DEADS.has(name):
		_dead(b, DEADS[name])
	elif BUSH.has(name):
		_bush(b, BUSH[name] == 1)
	else:
		b.body(_rock(b, ROCK[name]), false)
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("snow", 1.0 if snowy else 0.0)
	mat.set_shader_parameter("snow_cut", 0.3 if name.begins_with("Rock Crag") or name.begins_with("Rock Slab") or name.begins_with("Rock Spire") else 0.0)
	mat.set_shader_parameter("lichen", 1.0 if name.begins_with("Rock Crag") or name.begins_with("Rock Slab") or name.begins_with("Rock Spire") else 0.0)
	mat.set_shader_parameter("moss", 1.0 if ROCK.has(name) and mossy and not snowy else 0.0)
	mat.set_shader_parameter("sway", 0.0 if ROCK.has(name) else 1.0)
	return [b.commit(mat), b.bodies]

static func _a(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, a)

# ---------------- сосна: пухлые юбки одна над другой ----------------
static func _pine(b: Builder, d: Array, lift: float) -> void:
	var H: float = d[0] + lift
	var bot: float = d[3] + lift
	var n: int = d[2]
	var lean := Vector3(b.rng.randf_range(-0.25, 0.25), 0, b.rng.randf_range(-0.25, 0.25))
	_trunk(b, [Vector3(0, -0.5, 0), Vector3(0, 0.05, 0), Vector3(0, 0.6, 0), Vector3(0, bot * 0.6, 0), Vector3(0, bot + 1.8, 0) + lean * 0.3], [0.62, 0.50, 0.36, 0.30, 0.16], 18, true, BARK_DARK, BARK, [0, 2, 4])
	var span := H - bot
	var crown := PackedVector3Array()
	for i in n:
		var f := float(i) / n
		var y0 := bot + span * pow(f, 0.92)
		var y1 := minf(y0 + span / n * lerpf(2.1, 1.75, f), H)
		if i == n - 1:
			y1 = H
		var R: float = d[1] * lerpf(1.0, 0.30, pow(f, 0.9))
		if i == 0:
			R *= 0.94
		_skirt(b, lean * f, y0, y1, R, 7 + (n - i) / 2, d[4], d[5], f)
		# тело кроны — одна оболочка вокруг всех юбок
		for k in 10:
			var dir := Vector3(cos(TAU * k / 10), 0, sin(TAU * k / 10))
			crown.append(lean * f + dir * R * 1.07 + Vector3(0, y0 - 0.1, 0))
			if i == 0:
				crown.append(dir * R * 0.5 + Vector3(0, y0 + 0.1, 0))
	crown.append(lean * (float(n - 1) / n) + Vector3(0, H, 0))
	b.body(crown, true)

static func _skirt(b: Builder, c: Vector3, y0: float, y1: float, R: float, lobes: int, dark: Color, light: Color, f: float) -> void:
	var seg := lobes * (8 if f < 0.25 else 5)
	var ph := b.rng.randf() * TAU
	var rows := []
	var cols := []
	var rings := 6
	var wob := b.rng.randf_range(0.0, TAU)
	for i in rings + 4:
		var row := PackedVector3Array()
		var cr := PackedColorArray()
		for k in seg:
			var an := TAU * k / seg
			var sc := 0.5 + 0.5 * cos(lobes * an + ph)
			var uneven := 1.0 + 0.07 * sin(an * 2.0 + wob)
			var r := 0.0
			var y := 0.0
			var col := dark
			if i <= rings:
				var t := float(i) / rings
				# между конусом и куполом — пухлая юбка, снизу чуть отгибается наружу
				r = R * lerpf(sin(t * PI * 0.5), t, 0.55) * (1.0 + 0.16 * (sc - 0.6) * t * t) * uneven
				y = lerpf(y1, y0, lerpf(1.0 - cos(t * PI * 0.5), t, 0.5)) - 0.30 * sc * t * t * t * clampf(R * 0.5, 0.3, 1.0)
				col = dark.lerp(light, smoothstep(0.15, 1.0, t) * (0.45 + 0.4 * sc) + f * 0.2)
			else:
				# изнанка: последнее кольцо сходится в точку внутри ствола, чтобы дырки не было
				var q := float(i - rings) / 2.0 if i < rings + 3 else 1.0
				r = R * lerpf(0.94, 0.25, q) * (1.0 + 0.14 * (sc - 0.6) * (1.0 - q)) * uneven
				y = y0 - 0.22 * sc * (1.0 - q) * clampf(R * 0.5, 0.3, 1.0) + lerpf(0.05, 0.55, q) * minf(R * 0.45, 0.8)
				col = dark.lerp(light, 0.12).darkened(0.12 * q)
				if i == rings + 3:
					r = 0.02
			row.append(c + Vector3(cos(an) * r, y, sin(an) * r))
			cr.append(_a(col, 1.0))
		rows.append(row)
		cols.append(cr)
	b.tube(rows, cols)

## Ствол или ветка: точки от основания к концу и толщина в каждой.
static func _trunk(b: Builder, path: Array, rad: Array, seg := 14, roots := true, c0 := BARK_DARK, c1 := BARK, solid := []) -> void:
	var rows := []
	var cols := []
	var ph := b.rng.randf() * TAU
	var n := path.size()
	for i in range(n - 1, -1, -1):
		var v: Vector3 = (path[maxi(i - 1, 0)] - path[mini(i + 1, n - 1)]).normalized()
		var e1 := v.cross(Vector3(0, 0, 1) if absf(v.z) < 0.9 else Vector3(1, 0, 0)).normalized()
		var e2 := v.cross(e1)
		var row := PackedVector3Array()
		var cr := PackedColorArray()
		for k in seg:
			var an := TAU * k / seg
			var r: float = rad[i]
			if roots and i < 2:
				r *= 1.0 + 0.28 * cos(an * 4.0 + ph)        # корни
			row.append(path[i] + (e1 * cos(an) + e2 * sin(an)) * r)
			cr.append(_a(c0.lerp(c1, float(i) / (n - 1)), 0.0))
		rows.append(row)
		cols.append(cr)
	b.tube(rows, cols)
	# тело ствола — по самому стволу, кусок за куском (вместе с изгибом и корнями)
	for j in solid.size() - 1:
		var pts := PackedVector3Array()
		for i in range(solid[j], solid[j + 1] + 1):
			var row: PackedVector3Array = rows[n - 1 - i]
			for k in seg:
				pts.append(row[k])
		b.body(pts, false)

## Плавная кривая через точки Безье.
static func _curve(p0: Vector3, p1: Vector3, p2: Vector3, n: int) -> Array:
	var out := []
	for i in n + 1:
		var t := float(i) / n
		out.append(p0.lerp(p1, t).lerp(p1.lerp(p2, t), t))
	return out

static func _taper(r0: float, r1: float, n: int) -> Array:
	var out := []
	for i in n + 1:
		out.append(lerpf(r0, r1, float(i) / n))
	return out

# ---------------- лиственное: крона из мягких комков ----------------
static func _leafy(b: Builder, d: Array) -> void:
	var H: float = d[0]
	var R: float = d[1]
	var top := Vector3(d[6] * 0.7, H, -d[6] * 0.4)
	var path := _curve(Vector3(0, 0.0, 0), Vector3(-d[6] * 0.6, H * 0.5, d[6] * 0.3), top, 5)
	path.push_front(Vector3(0, -0.5, 0))
	var mid := top + Vector3(0, d[2] * 0.55, 0)
	path.append(mid)        # ствол заходит в самую середину кроны
	_trunk(b, path, [0.72, 0.58, 0.42, 0.36, 0.32, 0.28, 0.24, 0.12], 16, true, BARK_DARK, BARK, [0, 2, 4, 6])
	var blobs := [[mid, Vector3(R * 0.82, d[2] * 1.0, R * 0.82)]]
	for i in d[3]:
		var an: float = TAU * i / d[3] + b.rng.randf_range(-0.25, 0.25)
		var low: bool = i % 3 != 0
		var rr := R * (0.62 if low else 0.40)
		var s := R * b.rng.randf_range(0.42, 0.58)
		var p := mid + Vector3(cos(an) * rr, d[2] * (b.rng.randf_range(-0.45, 0.1) if low else b.rng.randf_range(0.45, 0.8)), sin(an) * rr)
		blobs.append([p, Vector3(s, s * 0.82, s)])
		if low and i % 2 == 0:
			var br := _curve(path[4], path[4].lerp(p, 0.5) + Vector3(0, -0.3, 0), p, 3)
			_trunk(b, br, _taper(0.17, 0.07, 3), 6, false, BARK, BARK)
	for q in blobs:
		b.solid_blob(q[0], q[1])
		b.blob(q[0], q[1], 3 if q == blobs[0] else 2, 0.13, d[4], d[5], mid, mid.y - d[2] * 1.1, mid.y + d[2] * 1.4, 0.5)

# ---------------- сухое дерево: гладкие изогнутые сучья ----------------
static func _dead(b: Builder, kind: int) -> void:
	var c0 := Color(0.33, 0.27, 0.24)
	var c1 := Color(0.56, 0.49, 0.43)
	var H := 8.2 if kind == 1 else 9.6
	var sg := 1.0 if kind == 1 else -1.0
	var path := _curve(Vector3.ZERO, Vector3(sg * 1.1, H * 0.5, 0.4), Vector3(-sg * 0.5, H, -0.5), 9)
	path.push_front(Vector3(0, -0.5, 0))
	_trunk(b, path, [0.78, 0.60, 0.46, 0.40, 0.35, 0.30, 0.25, 0.20, 0.14, 0.09, 0.03], 14, true, c0, c1, [0, 2, 4, 6, 10])
	for i in 8:
		var pi := 4 + i % 5
		var p: Vector3 = path[pi]
		var an := i * 2.4 + kind
		var L := lerpf(2.9, 1.2, float(pi - 4) / 5.0) * b.rng.randf_range(0.8, 1.15)
		var out := Vector3(cos(an), 0, sin(an))
		var tip := p + out * L + Vector3(0, L * 0.75, 0)
		var br := _curve(p, p + out * L * 0.75 + Vector3(0, L * 0.05, 0), tip, 6)
		var r0 := lerpf(0.20, 0.10, float(pi - 4) / 5.0)
		_trunk(b, br, _taper(r0, 0.02, 6), 7, false, c1, c1)
		for j in 2:
			var bp: Vector3 = br[3 + j]
			var dr := out.rotated(Vector3.UP, 0.9 if j == 0 else -0.9)
			var tw := _curve(bp, bp + dr * L * 0.25, bp + dr * L * 0.35 + Vector3(0, L * 0.3, 0), 4)
			_trunk(b, tw, _taper(r0 * 0.45, 0.015, 4), 5, false, c1, c1)

## комки куста: середина, размер (по ним же items_look.gd развешивает ягоды)
const BUSH_LUMPS := [[Vector3(0, 0.55, 0), 0.72], [Vector3(0.55, 0.35, 0.2), 0.5], [Vector3(-0.5, 0.38, 0.28), 0.52], [Vector3(0.1, 0.35, -0.55), 0.5], [Vector3(-0.2, 0.3, 0.6), 0.42]]

static func _bush(b: Builder, flowers: bool) -> void:
	for q in BUSH_LUMPS:
		b.solid_blob(q[0], Vector3(q[1], q[1] * 0.85, q[1]))
		b.blob(q[0], Vector3(q[1], q[1] * 0.85, q[1]), 2, 0.15, Color(0.17, 0.42, 0.17), Color(0.47, 0.69, 0.27), Vector3(0, 0.3, 0), 0.0, 1.3, 0.4)
	if flowers:
		for i in 14:
			var an := i * 2.4
			var y := b.rng.randf_range(0.4, 1.15)
			var r := 0.78 * sqrt(maxf(0.1, 1.0 - pow((y - 0.4) / 0.95, 2.0)))
			var c: Color = [Color(0.98, 0.55, 0.65), Color(1.0, 0.85, 0.4), Color(0.97, 0.95, 0.95)][i % 3]
			b.blob(Vector3(cos(an) * r, y, sin(an) * r), Vector3(0.10, 0.08, 0.10), 0, 0.0, c, c, Vector3(0, 0.4, 0), 0.0, 1.0, 0.0)

# ---------------- камень: обкатанная глыба ----------------
static func _rock(b: Builder, d: Array) -> PackedVector3Array:
	var pts := PackedVector3Array()
	var tone: float = d[5] if d.size() > 5 else 1.0
	var taper: float = d[4] if d.size() > 4 else 0.0
	var dark := Color(0.40, 0.40, 0.42) * tone
	var light := Color(0.60, 0.59, 0.57) * tone
	if d.size() > 5:      # скалы Вершины: тёплый гранит #5A5560
		dark = Color("55505A") * tone * 1.1
		light = Color("6B6670") * tone * 1.15
	dark.a = 1.0
	light.a = 1.0
	for i in 2:
		var size: Vector3 = d[0] if i == 0 else d[0] * d[2]
		var at: Vector3 = Vector3(0, d[0].y * 0.65, 0) if i == 0 else Vector3(d[1].x, d[0].y * 0.45 + d[1].y, d[1].z)
		b.stone(at, size, d[3] + i * 5, 3 if i == 0 else 2, dark, light, d[0].y * 1.6, taper)
		for p: Vector3 in Blob.sphere(1)[0]:
			pts.append(Builder.stone_pt(p, at, size, b.stone_noise(d[3] + i * 5), taper))
	return pts

## Лёгкие силуэты издалека: те же формы, но несколько десятков треугольников.
static func far(kind: String) -> Mesh:
	var b := Builder.new()
	if kind == "pine" or kind == "snow":
		var lift := 2.1 if kind == "snow" else 0.0
		var dark := Color(0.12, 0.35, 0.27)
		var light := Color(0.30, 0.56, 0.35)
		b.cone(Vector3.ZERO, 0.0, 2.2 + lift, 0.36, 0.22, 5, BARK_DARK, BARK_DARK)
		for q in [[1.4, 4.9, 2.4], [3.5, 6.8, 1.85], [5.6, 8.6, 1.2]]:
			b.cone(Vector3.ZERO, q[0] + lift, q[1] + lift, q[2], 0.0, 8, _a(Color(0.30, 0.49, 0.44) if kind == "snow" else dark.lerp(light, 0.35), 1.0), _a(Color(1.0, 1.0, 1.0) if kind == "snow" else dark.lerp(light, 0.6), 1.0))
			# донышко: снизу конус не должен быть пустым
			b.cone(Vector3.ZERO, q[0] + lift, q[0] + lift + 0.3, q[2], 0.0, 8, _a(dark, 1.0), _a(dark, 1.0), true)
	else:
		var d: Array = LEAF["Tree" if kind == "leafy" else "Twisted Tree"]
		b.cone(Vector3.ZERO, 0.0, d[0] + 0.5, 0.45, 0.3, 5, BARK_DARK, BARK)
		var mid := Vector3(0, d[0] + d[2] * 0.6, 0)
		b.blob(mid, Vector3(d[1] * 1.05, d[2] * 1.15, d[1] * 1.05), 1, 0.2, d[4], d[5], mid, mid.y - d[2], mid.y + d[2], 1.0)
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	# совсем издалека (от ~350 м в окне) — те же ярусы, но проще: ёлок по всей горе десятки тысяч
	var full := b.ids.duplicate()
	b.ids = PackedInt32Array()
	if kind == "pine" or kind == "snow":
		var lift := 2.1 if kind == "snow" else 0.0
		var dark := Color(0.12, 0.35, 0.27)
		var light := Color(0.30, 0.56, 0.35)
		for q in [[1.4, 4.9, 2.4], [3.5, 6.8, 1.85], [5.6, 8.6, 1.2]]:
			b.spike(q[0] + lift, q[1] + lift, q[2], 5, _a(Color(0.30, 0.49, 0.44) if kind == "snow" else dark.lerp(light, 0.35), 1.0), _a(Color(1.0, 1.0, 1.0) if kind == "snow" else dark.lerp(light, 0.6), 1.0))
		# один ствол вместо пустоты под нижним ярусом
		b.spike(0.0, 3.0 + lift, 0.36, 3, BARK_DARK, BARK_DARK)
	else:
		var d: Array = LEAF["Tree" if kind == "leafy" else "Twisted Tree"]
		b.spike(0.0, d[0] + 1.5, 0.45, 3, BARK_DARK, BARK)
		var mid := Vector3(0, d[0] + d[2] * 0.6, 0)
		b.blob(mid, Vector3(d[1] * 1.05, d[2] * 1.15, d[1] * 1.05), 0, 0.2, d[4], d[5], mid, mid.y - d[2], mid.y + d[2], 1.0)
	var low := b.ids
	b.ids = full
	return b.commit(mat, {FAR_SIMPLE: low})

const FAR_SIMPLE := 0.9        # насколько упрощена дальняя ёлка: больше — упрощается дальше

class Builder:
	var v := PackedVector3Array()
	var nr := PackedVector3Array()
	var c := PackedColorArray()
	var ids := PackedInt32Array()
	var rng := RandomNumberGenerator.new()
	var bodies := []              # [точки оболочки, листва ли]

	func body(pts: PackedVector3Array, leaf: bool) -> void:
		bodies.append([pts, leaf])

	func solid_blob(at: Vector3, size: Vector3) -> void:
		var pts := PackedVector3Array()
		for p: Vector3 in Blob.sphere(1)[0]:
			pts.append(at + p * size)
		body(pts, true)

	func _face(a: int, b: int, d: int) -> void:
		var n := (v[d] - v[a]).cross(v[b] - v[a])
		for q in [a, b, d]:
			nr[q] += n
		ids.append_array([a, b, d])

	func _add(p: Vector3, col: Color) -> void:
		v.append(p)
		c.append(col)
		nr.append(Vector3.ZERO)

	## Кольца точек друг за другом (сверху вниз), замкнутые по кругу.
	func tube(rows: Array, cols: Array) -> void:
		var o := v.size()
		var seg: int = rows[0].size()
		for i in rows.size():
			for k in seg:
				_add(rows[i][k], cols[i][k])
		for i in rows.size() - 1:
			for k in seg:
				var k2 := (k + 1) % seg
				var a := o + i * seg + k
				var a2 := o + i * seg + k2
				_face(a, a + seg, a2)
				_face(a2, a + seg, a2 + seg)
		# у вершинки все точки сошлись — нормаль общая
		var sum := Vector3.ZERO
		for k in seg:
			sum += nr[o + k]
		if rows[0][0].distance_to(rows[0][seg / 2]) < 0.05:
			for k in seg:
				nr[o + k] = sum

	func cone(at: Vector3, y0: float, y1: float, r0: float, r1: float, seg: int, c0: Color, c1: Color, inside := false) -> void:
		var rows := [PackedVector3Array(), PackedVector3Array()]
		var cols := [PackedColorArray(), PackedColorArray()]
		for k in seg:
			var d := Vector3(cos(TAU * k / seg), 0, sin(TAU * k / seg))
			rows[0].append(at + d * maxf(r1, 0.01) + Vector3(0, y1, 0))
			rows[1].append(at + d * r0 + Vector3(0, y0, 0))
			cols[0].append(c1)
			cols[1].append(c0)
		if inside:          # лицом вниз
			rows.reverse()
			cols.reverse()
		tube(rows, cols)

	func _ball(n: int, f: Callable, col: Callable) -> int:
		var s: Array = Blob.sphere(n)
		var o := v.size()
		for p: Vector3 in s[0]:
			var q: Vector3 = f.call(p)
			_add(q, col.call(q, p))
		var t: PackedInt32Array = s[1]
		for i in range(0, t.size(), 3):
			_face(o + t[i], o + t[i + 2], o + t[i + 1])
		return o

	## Комок листвы. round_k — насколько нормали смотрят от середины кроны (швы между комками не видны).
	func blob(at: Vector3, size: Vector3, n: int, rough: float, dark: Color, light: Color, mid: Vector3, y0: float, y1: float, round_k: float) -> void:
		var ns: FastNoiseLite = Blob._noise(rng.randi() & 0xffff)
		ns.frequency = 1.0
		var o := _ball(n, func(p: Vector3) -> Vector3: return at + p * size * (1.0 + ns.get_noise_3dv(p) * rough),
			func(q: Vector3, p: Vector3) -> Color:
				var t := clampf((q.y - y0) / (y1 - y0), 0.0, 1.0) * 0.75 + (p.y * 0.5 + 0.5) * 0.25
				var cl := dark.lerp(light, t)
				cl.a = 1.0
				return cl)
		for i in range(o, v.size()):
			nr[i] = nr[i].normalized().lerp((v[i] - mid).normalized(), round_k).normalized()

	func stone_noise(sd: int) -> FastNoiseLite:
		return Blob._noise(sd)

	static func stone_pt(p: Vector3, at: Vector3, size: Vector3, ns: FastNoiseLite, taper := 0.0) -> Vector3:
		# между шаром и кубом — обкатанный валун с мягкими гранями
		var k := pow(pow(absf(p.x), 3.6) + pow(absf(p.y), 3.6) + pow(absf(p.z), 3.6), 1.0 / 3.6)
		var q := p / k * size * (0.92 + ns.get_noise_3dv(p * 1.1) * 0.34 + ns.get_noise_3dv(p * 3.2) * 0.04)
		if taper > 0.0:
			# шпиль: к макушке уже, у подножия шире
			var t := clampf(p.y / k * 0.5 + 0.5, 0.0, 1.0)
			var w := lerpf(1.0 + taper * 0.3, 1.0 - taper * 0.62, t)
			q.x *= w
			q.z *= w
		return at + q

	func stone(at: Vector3, size: Vector3, sd: int, n: int, dark: Color, light: Color, top: float, taper := 0.0) -> void:
		var ns := stone_noise(sd)
		_ball(n, func(p: Vector3) -> Vector3: return stone_pt(p, at, size, ns, taper),
			func(q: Vector3, _p: Vector3) -> Color:
				var cl := dark.lerp(light, clampf(q.y / top, 0.0, 1.0))
				cl.a = 0.0
				return cl)

	## Ярус из seg треугольников с одной вершинкой (для самой дали).
	func spike(y0: float, y1: float, r: float, seg: int, c0: Color, c1: Color) -> void:
		var o := v.size()
		_add(Vector3(0, y1, 0), c1)
		for k in seg:
			_add(Vector3(cos(TAU * k / seg) * r, y0, sin(TAU * k / seg) * r), c0)
		for k in seg:
			_face(o, o + 1 + k, o + 1 + (k + 1) % seg)

	func commit(mat: Material, lods := {}) -> ArrayMesh:
		for i in nr.size():
			nr[i] = nr[i].normalized() if nr[i].length() > 0.00001 else Vector3.UP
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = nr
		arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_INDEX] = ids
		if lods.is_empty():
			# копии попроще для дали и теней: вблизи модель прежняя
			var im := ImporterMesh.new()
			im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr)
			im.generate_lods(25.0, 60.0, [])
			for i in im.get_surface_lod_count(0):
				lods[im.get_surface_lod_size(0, i)] = im.get_surface_lod_indices(0, i)
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], lods)
		m.surface_set_material(0, mat)
		return m
