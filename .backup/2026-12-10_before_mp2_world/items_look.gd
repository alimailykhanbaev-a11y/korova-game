extends RefCounted
## Как выглядят предметы: вязанка веток и жаровня. Пухлые, гладкие, с тёмным контуром — как герой.
## Одни и те же модели в мире, в руке и на картинках в ячейках (scripts/item_icons.gd).

const Trees := preload("res://scripts/trees.gd")
const BARK := Color(0.60, 0.37, 0.22)
const BARK_2 := Color(0.74, 0.48, 0.28)
const DRY := Color(0.83, 0.66, 0.42)
const DRY_2 := Color(0.93, 0.80, 0.57)
const CUT := Color(0.99, 0.84, 0.58)
const CUT_RING := Color(0.86, 0.62, 0.37)
const ROPE := Color(0.86, 0.22, 0.17)        # красная, как ледорубы (бирюзовая сливалась с перчаткой)
const LEAF_C := Color(0.47, 0.76, 0.25)
const OUTLINE := Color(0.1, 0.08, 0.12)

static func outline(w: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = OUTLINE
	m.cull_mode = BaseMaterial3D.CULL_FRONT
	m.grow = true
	m.grow_amount = w
	return m

static func paint(w: float, rough := 0.75, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = rough
	m.metallic = metal
	m.rim_enabled = true
	m.rim = 0.3
	m.rim_tint = 0.6
	if w > 0.0:
		m.next_pass = outline(w)
	return m

## Труба по точкам: path — середины, rad — радиусы, col — цвета.
static func tube(b, path: Array, rad: Array, col: Array, seg := 12) -> void:
	var rows := []
	var cols := []
	var u := Vector3.ZERO
	for i in path.size():
		var d: Vector3 = path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]
		d = d.normalized() if d.length() > 0.00001 else Vector3.RIGHT
		if u == Vector3.ZERO:
			u = d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
		u = (u - d * u.dot(d)).normalized()
		var w := d.cross(u)
		var ring := PackedVector3Array()
		var rc := PackedColorArray()
		for k in seg:
			var a := TAU * k / seg
			ring.append(path[i] + (u * cos(a) + w * sin(a)) * maxf(rad[i], 0.0004))
			rc.append(col[i])
		rows.append(ring)
		cols.append(rc)
	b.tube(rows, cols)

## Тело вращения: prof — [радиус, высота] сверху вниз.
static func lathe(b, prof: Array, col: Array, seg := 36) -> void:
	var rows := []
	var cols := []
	for i in prof.size():
		var ring := PackedVector3Array()
		var rc := PackedColorArray()
		for k in seg:
			var a := TAU * k / seg
			ring.append(Vector3(cos(a) * prof[i].x, prof[i].y, sin(a) * prof[i].x))
			rc.append(col[i])
		rows.append(ring)
		cols.append(rc)
	b.tube(rows, cols)

## Обруч; arc < TAU — дуга не нужна, всегда полный круг.
static func ring(b, y: float, r: float, w: float, c: Color) -> void:
	var prof := []
	var col := []
	for i in 13:
		var a := -TAU * i / 12.0 + PI * 0.5
		prof.append(Vector2(r + cos(a) * w, y + sin(a) * w))
		col.append(c)
	lathe(b, prof, col)

static func ball(b, at: Vector3, size: Vector3, c: Color) -> void:
	b._ball(2, func(p: Vector3) -> Vector3: return at + p * size, func(_q: Vector3, _p: Vector3) -> Color: return c)

## Одна ветка вдоль X: чуть гнутая, с узелками и светлыми спилами.
static func _stick(b, rng: RandomNumberGenerator, mid: Vector3, dir: Vector3, length: float, r: float, c: Color) -> void:
	var bend := Vector3(0, rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * length * 0.022
	var path := []
	var rad := []
	var col := []
	var at := func(t: float) -> Vector3:
		return mid + dir * (t - 0.5) * length + bend * sin(t * PI)
	var r0 := r * 1.1
	var r1 := r * 0.9
	for q in [[0.0, CUT], [0.40, CUT], [0.44, CUT_RING], [0.56, CUT_RING], [0.60, CUT], [0.74, CUT], [0.80, c.darkened(0.15)]]:
		path.append(at.call(0.0) + dir * q[0] * 0.0006)
		rad.append(r0 * q[0])
		col.append(q[1])
	var knot := rng.randf_range(0.2, 0.8)
	var n := 12
	for i in n + 1:
		var t := i / float(n)
		var k := lerpf(r0, r1, t) * (1.0 + 0.16 * exp(-pow((t - knot) * 14.0, 2.0)) + rng.randf_range(-0.03, 0.03))
		var e := minf(t, 1.0 - t) * length
		path.append(at.call(clampf(t, r * 0.22 / length, 1.0 - r * 0.22 / length)))
		rad.append(k * (0.94 if e < 0.001 else 1.0))
		col.append(c.lightened(0.10 * sin(t * 19.0 + knot * 9.0)) if sin(t * 19.0 + knot * 9.0) > 0.0 else c.darkened(-0.14 * sin(t * 19.0 + knot * 9.0)))
	for q in [[0.80, c.darkened(0.15)], [0.74, CUT], [0.60, CUT], [0.56, CUT_RING], [0.44, CUT_RING], [0.40, CUT], [0.0, CUT]]:
		path.append(at.call(1.0) - dir * q[0] * 0.0006)
		rad.append(r1 * q[0])
		col.append(q[1])
	tube(b, path, rad, col)
	# сучок
	if rng.randf() < 0.75:
		var t := rng.randf_range(0.14, 0.26) if rng.randf() < 0.5 else rng.randf_range(0.74, 0.86)
		var p: Vector3 = at.call(t)
		var o := (p - dir * p.dot(dir))
		o = o.normalized() if o.length() > 0.01 else Vector3.UP
		var g := (o + dir * 0.5).normalized()
		tube(b, [p, p + g * r * 1.5, p + g * r * 2.0, p + g * r * 2.02, p + g * r * 2.03], [r * 0.6, r * 0.52, r * 0.46, r * 0.4, 0.0], [c, c, c, CUT, CUT], 8)

static func _leaf(b, at: Vector3, dir: Vector3, up: Vector3, s: float) -> void:
	var side := dir.cross(up).normalized()
	b._ball(2, func(p: Vector3) -> Vector3:
		var t := p.x * 0.5 + 0.5
		return at + dir * t * s + side * p.z * s * 0.30 * sin(clampf(t, 0.0, 1.0) * PI * 0.92 + 0.1) + up * (p.y * s * 0.07 + sin(t * PI) * s * 0.12),
		func(_q: Vector3, p: Vector3) -> Color: return LEAF_C.darkened(0.25 * absf(1.0 - minf(1.0, absf(p.z) * 4.0))))

## Вязанка: 6 веток вдоль X, перевязана красной верёвкой. Середина — в нуле.
## dry — сухие дрова: светлые, без коры и листьев, верёвка жёлтая.
static func bundle(length: float, r: float, sd: int, w: float, dry := false) -> MeshInstance3D:
	var rope := Color(1.0, 0.70, 0.14) if dry else ROPE
	var b = Trees.Builder.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = sd
	var pack := r * 2.0
	for i in 6:
		var a := TAU * i / 5.0 + 0.3
		var off := Vector3.ZERO if i == 5 else Vector3(0, sin(a), cos(a)) * pack
		var dir := Vector3(1, rng.randf_range(-0.04, 0.04), rng.randf_range(-0.04, 0.04))
		# концы чуть расходятся веером
		off.x = rng.randf_range(-0.06, 0.06) * length
		_stick(b, rng, off, dir.normalized(), length * rng.randf_range(0.88, 1.04), r * rng.randf_range(0.9, 1.1), (DRY.lerp(DRY_2, rng.randf()) if dry else BARK.lerp(BARK_2, rng.randf())))
	# верёвка: два витка рядом и узелок сверху
	var R := pack + r * 0.98
	for x in [-0.20, 0.20]:
		for dx in [-0.55, 0.55]:
			var path := []
			var rad := []
			var col := []
			for i in 33:
				var a := TAU * i / 32.0
				var k := R * (1.0 - 0.055 * (0.5 - 0.5 * cos((a - PI * 0.0) * 5.0 - 1.5)))
				path.append(Vector3(x * length + dx * r, sin(a) * k, cos(a) * k))
				rad.append(r * 0.5)
				col.append(rope.lightened(0.12) if i % 4 < 2 else rope)
			tube(b, path, rad, col, 8)
	var top := Vector3(0.20 * length, R + r * 0.2, 0)
	ball(b, top, Vector3(r * 0.85, r * 0.62, r * 0.85), rope.lightened(0.08))
	for s in [-1.0, 1.0]:
		var e: Vector3 = top + Vector3(r * 1.1, -r * 0.1, s * r * 2.1)
		tube(b, [top, top.lerp(e, 0.5) + Vector3(0, r * 0.5, 0), e, e + (e - top) * 0.03], [r * 0.34, r * 0.34, r * 0.36, 0.0], [rope, rope, rope.lightened(0.2), rope.lightened(0.2)], 8)
	# пара листиков на конце
	var lp := Vector3(0.40 * length, pack + r * 0.7, 0)
	if not dry:
		_leaf(b, lp, Vector3(0.7, 0.5, 0.5).normalized(), Vector3(-0.4, 0.9, -0.2).normalized(), r * 4.2)
		_leaf(b, lp, Vector3(0.8, 0.45, -0.45).normalized(), Vector3(-0.4, 0.9, 0.2).normalized(), r * 3.4)
	var mi := MeshInstance3D.new()
	mi.mesh = b.commit(paint(w))
	return mi

# ---------------- жаровня ----------------
const STEEL := Color(0.45, 0.52, 0.62)
const STEEL_D := Color(0.30, 0.36, 0.47)
const ORANGE := Color(1.0, 0.45, 0.16)       # как куртка героя
const WOOD := Color(0.72, 0.45, 0.25)
const POT_W := 0.006

## Пузатый котелок с окошками, дужкой и деревянной ручкой. Ручка в нуле, край котелка на -drop, низ ножек на -drop-0.22.
## Возвращает {pot, coals} — материалы, которые раскаляются.
static func brazier(parent: Node3D, drop: float) -> Dictionary:
	var o := Vector3(0, -drop, 0)
	# корпус
	var b = Trees.Builder.new()
	var pr := []
	var pc := []
	for q in [[0.126, -0.004], [0.137, -0.018], [0.147, -0.04], [0.156, -0.068], [0.159, -0.095], [0.155, -0.122], [0.143, -0.148], [0.122, -0.170], [0.092, -0.185], [0.055, -0.193], [0.0005, -0.195]]:
		pr.append(Vector2(q[0], q[1]))
		pc.append(STEEL_D.lerp(STEEL, clampf(1.0 + (q[1] + 0.02) / 0.15, 0.0, 1.0)))
	lathe(b, pr, pc, 48)
	var pot := ShaderMaterial.new()
	pot.shader = _pot_shader()
	pot.next_pass = outline(POT_W)
	_put(parent, b.commit(pot), o)
	# нутро: тёмная стенка и дно под углями
	b = Trees.Builder.new()
	lathe(b, [Vector2(0.0005, -0.062), Vector2(0.10, -0.062), Vector2(0.128, -0.058), Vector2(0.128, -0.03), Vector2(0.127, 0.0)], [Color(0.07, 0.06, 0.07), Color(0.07, 0.06, 0.07), Color(0.08, 0.07, 0.08), Color(0.12, 0.10, 0.11), Color(0.16, 0.14, 0.15)], 36)
	var dark := paint(0.0, 0.95)
	dark.cull_mode = BaseMaterial3D.CULL_DISABLED
	dark.rim_enabled = false
	_put(parent, b.commit(dark), o)
	# оранжевый край, ножки, дужка
	b = Trees.Builder.new()
	ring(b, 0.0, 0.134, 0.0175, ORANGE)
	for i in 3:
		var a := TAU * i / 3.0 + 0.5
		var d := Vector3(cos(a), 0, sin(a))
		tube(b, [d * 0.085 + Vector3(0, -0.165, 0), d * 0.105 + Vector3(0, -0.19, 0), d * 0.118 + Vector3(0, -0.208, 0), d * 0.121 + Vector3(0, -0.217, 0), d * 0.122 + Vector3(0, -0.22, 0)],
			[0.030, 0.027, 0.024, 0.016, 0.0], [STEEL_D, STEEL_D, STEEL_D, STEEL_D, STEEL_D], 12)
	for s in [-1.0, 1.0]:
		ball(b, Vector3(0.15 * s, 0.002, 0), Vector3(0.026, 0.026, 0.026), ORANGE.darkened(0.12))
	var path := []
	var rad := []
	var col := []
	for i in 25:
		var t := i / 24.0
		var x := cos(t * PI)
		# от ушка вверх и плавно к ручке
		path.append(Vector3(0.15 * signf(x) * pow(absf(x), 0.75), drop * pow(sin(t * PI), 0.7) + 0.004, 0))
		rad.append(0.0105)
		col.append(STEEL)
	tube(b, path, rad, col, 10)
	_put(parent, b.commit(paint(POT_W, 0.5, 0.25)), o)
	# деревянная ручка с пухлыми концами
	b = Trees.Builder.new()
	path = []
	rad = []
	col = []
	for q in [[-0.104, 0.0], [-0.1035, 0.010], [-0.100, 0.017], [-0.092, 0.0225], [-0.08, 0.0235], [-0.07, 0.020], [-0.04, 0.0185], [0.0, 0.0190], [0.04, 0.0185], [0.07, 0.020], [0.08, 0.0235], [0.092, 0.0225], [0.100, 0.017], [0.1035, 0.010], [0.104, 0.0]]:
		path.append(Vector3(q[0], 0.006, 0))
		rad.append(q[1])
		col.append(WOOD.lightened(0.12) if absf(q[0]) > 0.075 else WOOD)
	tube(b, path, rad, col, 14)
	_put(parent, b.commit(paint(POT_W)), Vector3.ZERO)
	# угли
	b = Trees.Builder.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 11:
		var a := i * 2.4
		var rr := 0.029 * sqrt(i) + 0.004
		var sz := rng.randf_range(0.032, 0.042)
		ball(b, Vector3(cos(a) * rr, -0.046 + rng.randf_range(-0.006, 0.008) - rr * 0.08, sin(a) * rr), Vector3(sz, sz * 0.75, sz * rng.randf_range(0.85, 1.1)), Color.WHITE)
	var coals := StandardMaterial3D.new()
	coals.albedo_color = Color(0.16, 0.14, 0.16)
	coals.roughness = 0.85
	coals.emission_enabled = true
	_put(parent, b.commit(coals), o)
	return {"pot": pot, "coals": coals}

static func _put(parent: Node3D, mesh: Mesh, pos: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	# свой огонь не освещает котелок снаружи и не даёт от него тени (см. light_cull_mask)
	mi.layers = 16
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

static func _pot_shader() -> Shader:
	var s := Shader.new()
	s.code = """shader_type spatial;
// гладкий крашеный котелок; окошки темнеют, а при огне светятся
uniform float heat = 0.0;
varying vec3 lp;
varying vec3 vc;
void vertex() { lp = VERTEX; vc = pow(COLOR.rgb, vec3(2.2)); }
void fragment() {
	float n = 7.0;
	float a = atan(lp.z, lp.x) / 6.2831853 * n;
	float x = (fract(a) - 0.5) / n * 6.2831853 * 0.157;
	vec2 d = abs(vec2(x, lp.y + 0.092)) - vec2(0.0, 0.021);
	float sd = length(max(d, 0.0)) - 0.0185;
	float aa = max(fwidth(lp.y), 0.0006);
	float hole = 1.0 - smoothstep(-aa, aa, sd);
	float lip = (1.0 - smoothstep(0.0055 - aa, 0.0055 + aa, sd)) * (1.0 - hole);
	float up = clamp((lp.y + 0.13) / 0.08, 0.0, 1.0);
	vec3 glow = mix(vec3(1.0, 0.62, 0.16), vec3(1.0, 0.24, 0.04), up);
	vec3 col = mix(vc, vec3(0.012, 0.010, 0.016), max(hole, lip));
	// отсвет огня вокруг окошек и у края
	float halo = exp(-max(sd, 0.0) * 55.0) + exp(min(lp.y, 0.0) * 45.0) * 0.6;
	ALBEDO = col;
	METALLIC = 0.25 * (1.0 - hole);
	ROUGHNESS = 0.45;
	RIM = 0.3;
	RIM_TINT = 0.6;
	EMISSION = glow * heat * (hole * 1.5 + (1.0 - max(hole, lip)) * halo * 0.16);
}"""
	return s

## Мультяшный огонь: один лист, повёрнутый к камере, три слоя цвета.
static func flame() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.28, 0.36)
	q.center_offset = Vector3(0, 0.18, 0)
	mi.mesh = q
	var s := Shader.new()
	s.code = """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform float power = 1.0;
void vertex() {
	vec3 up = normalize(mix(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[1].xyz, 0.55));
	vec3 rt = INV_VIEW_MATRIX[0].xyz;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(rt, 0.0), vec4(up, 0.0), vec4(normalize(cross(rt, up)), 0.0), MODEL_MATRIX[3]);
}
float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5); }
float vn(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1.0, 0.0)), f.x), mix(h2(i + vec2(0.0, 1.0)), h2(i + vec2(1.0, 1.0)), f.x), f.y);
}
float tongue(vec2 p, float w, float tall, float seed) {
	float h = p.y / tall;
	if (h <= 0.0 || h >= 1.0) return -1.0;
	float t = TIME * 2.6;
	p.x += (vn(vec2(seed, h * 2.2 - t)) - 0.5) * 0.55 * h;
	float wd = w * sin(3.14159 * pow(h, 0.55)) * (1.15 - 0.35 * h);
	return wd - abs(p.x);
}
void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y);
	float b = 1.0 + (vn(vec2(TIME * 3.0, 2.0)) - 0.5) * 0.18;
	float f = tongue(p, 0.56, 0.9 * b, 1.0);
	f = max(f, tongue(p + vec2(0.36, 0.0), 0.34, 0.56 * (2.0 - b), 7.0));
	f = max(f, tongue(p - vec2(0.38, 0.0), 0.32, 0.62 * (2.0 - b), 13.0));
	float m = max(tongue(p, 0.36, 0.62 * b, 3.0), max(tongue(p + vec2(0.3, 0.0), 0.17, 0.36, 9.0), tongue(p - vec2(0.3, 0.0), 0.17, 0.4, 15.0)));
	float c = tongue(p, 0.21, 0.38 * b, 5.0);
	float aa = max(fwidth(p.x) * 1.2, 0.015);
	vec3 col = mix(vec3(0.95, 0.16, 0.02), vec3(1.0, 0.30, 0.03), p.y);
	col = mix(col, vec3(1.0, 0.50, 0.05), smoothstep(-aa, aa, m));
	col = mix(col, vec3(1.0, 0.86, 0.38), smoothstep(-aa, aa, c));
	ALBEDO = col * 1.15;
	ALPHA = smoothstep(-aa, aa, f) * 0.95 * power;
}"""
	var m := ShaderMaterial.new()
	m.shader = s
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

# ---------------- ягоды ----------------
const BERRY := Color(0.88, 0.10, 0.16)
const BERRY_2 := Color(1.0, 0.30, 0.24)

static func _berry(b, at: Vector3, r: float, c: Color) -> void:
	b._ball(2, func(p: Vector3) -> Vector3: return at + p * r,
		func(_q: Vector3, p: Vector3) -> Color:
			return c.lerp(Color(1.0, 0.86, 0.82), smoothstep(0.80, 0.95, p.dot(Vector3(-0.45, 0.75, 0.48)))).darkened(0.22 * clampf(-p.y, 0.0, 1.0)))

## Гроздья ягод по всему кусту (в единицах модели куста).
static func bush_berries(sd: int) -> Mesh:
	var b = Trees.Builder.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = sd
	var spots: Array[Vector3] = []
	var tries := 0
	while spots.size() < 13 and tries < 600:
		tries += 1
		var q: Array = Trees.BUSH_LUMPS[rng.randi() % Trees.BUSH_LUMPS.size()]
		var dir := Vector3(rng.randfn(), rng.randfn() * 0.8 + 0.35, rng.randfn()).normalized()
		var at: Vector3 = q[0] + dir * Vector3(q[1], q[1] * 0.85, q[1]) * 0.97       # чуть утоплены, чтобы не висели
		var ok := at.y > 0.28
		for w: Array in Trees.BUSH_LUMPS:
			var e: Vector3 = (at - w[0]) / Vector3(w[1], w[1] * 0.85, w[1])
			if w != q and e.length() < 1.0:
				ok = false        # внутри соседнего комка — не видно
		for s in spots:
			if s.distance_to(at) < 0.30:
				ok = false
		if not ok:
			continue
		spots.append(at)
		var side := dir.cross(Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT).normalized()
		var up := side.cross(dir).normalized()
		var a0 := rng.randf() * TAU
		for i in 3:
			var a := a0 + TAU * i / 3.0
			_berry(b, at + (side * cos(a) + up * sin(a)) * 0.072, rng.randf_range(0.066, 0.082), BERRY.lerp(BERRY_2, rng.randf()))
		_leaf(b, at, (up + side * 0.3).normalized(), dir, 0.17)
	return b.commit(paint(0.012, 0.35))

## Горсть ягод с листиками: в руке и на картинке. Середина — в нуле.
static func berries(r: float, w: float) -> MeshInstance3D:
	var b = Trees.Builder.new()
	for q in [[Vector3(-0.95, -0.35, 0.25), 0.0], [Vector3(0.95, -0.30, 0.15), 0.6], [Vector3(0.0, -0.85, 0.75), 0.3], [Vector3(0.05, 0.45, 0.35), 0.9], [Vector3(0.0, -0.25, -0.85), 0.5]]:
		_berry(b, q[0] * r, r * 0.98, BERRY.lerp(BERRY_2, q[1]))
	for q in [[Vector3(-0.8, 0.75, 0.0), 2.3], [Vector3(0.85, 0.65, 0.1), 2.2], [Vector3(0.1, 0.8, -0.6), 1.8]]:
		_leaf(b, Vector3(0, 1.1, 0.1) * r, (q[0] as Vector3).normalized(), Vector3.UP, q[1] * r)
	tube(b, [Vector3(0, 0.9, 0.1) * r, Vector3(0.06, 1.7, 0.05) * r, Vector3(0.25, 2.2, 0.0) * r, Vector3(0.26, 2.22, 0.0) * r], [0.17 * r, 0.15 * r, 0.17 * r, 0.0], [BARK, BARK, BARK_2, CUT], 8)
	var mi := MeshInstance3D.new()
	mi.mesh = b.commit(paint(w, 0.35))
	return mi

## Одна крупная ягода с листиками (её герой кладёт в рот).
static func one_berry(r: float, w: float) -> MeshInstance3D:
	var b = Trees.Builder.new()
	_berry(b, Vector3.ZERO, r, BERRY.lerp(BERRY_2, 0.35))
	for i in 4:
		var a := TAU * i / 4.0 + 0.4
		_leaf(b, Vector3(0, 0.90 * r, 0), Vector3(cos(a), 0.15, sin(a)).normalized(), Vector3.UP, r * 0.95)
	tube(b, [Vector3(0, 0.9, 0) * r, Vector3(0.05, 1.35, 0) * r, Vector3(0.15, 1.7, 0) * r, Vector3(0.155, 1.72, 0) * r], [0.12 * r, 0.10 * r, 0.12 * r, 0.0], [BARK, BARK, BARK_2, CUT], 8)
	var mi := MeshInstance3D.new()
	mi.mesh = b.commit(paint(w, 0.35))
	return mi
