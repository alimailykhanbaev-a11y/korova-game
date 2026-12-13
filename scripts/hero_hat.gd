extends RefCounted
## Что на голове героя: шапки, шляпы, причёски и странные штуки (просьба пользователя 13.12.2026).
## Порядок — outfit.gd HATS (номер хранится в настройках: новые добавлять только в конец).
## Голова — scripts/hero_head.gd: низ в нуле узла head, макушка на H, лицо смотрит в −Z.
## Почти всё — гладкие модели из tools/build_hats.gd (форма по самой голове, без щелей); пропеллер, нимб и ведро — здесь.

const Head := preload("res://scripts/hero_head.gd")
const Bucket := preload("res://scripts/bucket_hat.gd")
const H := Head.H
const D := Head.DEEP
const OUTLINE := 0.009          # обводка шапок — почти как у тела (0.011), тоньше рвётся

## Готовые гладкие модели (tools/build_hats.gd собирает их в characters/hats/). Номер — как в outfit.gd HATS.
const MESHES := {1: "scientist", 2: "beanie", 4: "tophat", 5: "wizard", 6: "crown", 7: "propcap", 8: "quiff", 9: "ushanka",
		10: "cowboy", 12: "afro", 13: "mohawk", 14: "pinecap", 15: "bear", 16: "ninja", 17: "shaggy", 18: "spiky"}

static func build(hero: Node3D, head: Node3D, k: int) -> Node3D:
	var root := Node3D.new()
	head.add_child(root)
	if MESHES.has(k):
		var mesh: Mesh = load("res://characters/hats/%s.res" % MESHES[k])
		var m: StandardMaterial3D
		if k == 18:      # колючие волосы — цвета кожи, перекрашиваются вместе с ней
			m = Head.skin_mat(hero)
			m.next_pass = hero._outline.duplicate()
			(m.next_pass as StandardMaterial3D).grow_amount = OUTLINE
		else:
			m = hero._bit_mat(Color.WHITE, 0.4 if k == 6 else 0.85)
			m.vertex_color_use_as_albedo = true
			m.vertex_color_is_srgb = true
			(m.next_pass as StandardMaterial3D).grow_amount = OUTLINE
			if k == 6:
				m.metallic = 0.45
		_p(hero, root, mesh, m)
	match k:
		3: _bucket(hero, root)
		7: _propeller(hero, root)
		11: _halo(hero, root)
	return root

## Пропеллер крутится, нимб покачивается.
static func spin(hat: Node3D, d: float) -> void:
	if hat == null or not hat.has_meta("anim"):
		return
	var t: float = hat.get_meta("t", 0.0) + d
	hat.set_meta("t", t)
	var n: Node3D = hat.get_meta("anim")
	match hat.get_meta("kind", -1):
		7: n.rotation.y += d * 14.0
		11: n.position.y = n.get_meta("y0") + sin(t * 2.2) * 0.012

# ---------- общие кусочки ----------
static func _m(hero: Node3D, c: Color, rough := 0.75, metal := 0.0) -> StandardMaterial3D:
	var m: StandardMaterial3D = hero._bit_mat(c, rough)
	m.metallic = metal
	return m

## Светится само, без обводки.
static func _glow(hero: Node3D, c: Color, e := 1.6) -> StandardMaterial3D:
	var m: StandardMaterial3D = hero._mat(c, 0.5)
	m.next_pass = null
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = e
	return m

static func _p(hero: Node3D, at: Node3D, mesh: Mesh, mat: Material, pos := Vector3.ZERO, rot := Vector3.ZERO, sc := Vector3.ONE) -> MeshInstance3D:
	var mi: MeshInstance3D = hero._part(at, mesh, mat, pos)
	mi.rotation = rot
	mi.scale = sc
	return mi

static func _sph(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 24
	s.rings = 12
	return s

static func _cyl(top: float, bot: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bot
	c.height = h
	c.radial_segments = 32
	c.rings = 1
	return c

static func _torus(R: float, r: float) -> TorusMesh:
	var t := TorusMesh.new()
	t.inner_radius = R - r
	t.outer_radius = R + r
	t.rings = 40
	t.ring_segments = 12
	return t

## Точка на голове: a — угол от лица (0 — перед, PI — затылок, плюс — вправо), h — высота 0..1, out — на сколько над кожей.
static func on_head(a: float, h: float, out := 0.0) -> Vector3:
	var n := _n2(h)
	var w := Head.half_w(h) * H + n.x * out
	return Vector3(sin(a) * w, h * H + n.y * out, -cos(a) * w * D)

## Наружу от головы в этой точке.
static func head_dir(a: float, h: float) -> Vector3:
	var n := _n2(h)
	return Vector3(sin(a) * n.x, n.y, -cos(a) * n.x / D).normalized()

## Нормаль профиля головы (вширь, вверх) на высоте h.
static func _n2(h: float) -> Vector2:
	var w := Head.half_w(h) / Head.R
	var u := 2.0 * h - 1.0
	return Vector2(pow(w, Head.SQ - 1.0) / Head.R, 2.0 * pow(absf(u), Head.SQ - 1.0) * signf(u)).normalized()

## Ведро — прежняя голова героя (scripts/bucket_hat.gd), стоит набекрень.
static func _bucket(hero: Node3D, r: Node3D) -> void:
	var n := Node3D.new()
	r.add_child(n)
	n.position = Vector3(0.02, H - 0.035, 0.0)
	n.rotation = Vector3(0.10, 0.0, -0.16)
	n.scale = Vector3.ONE * 0.50
	Bucket.new().build(hero, n, false)

## Пропеллер на кепке (крутится); сама кепка — модель propcap.
static func _propeller(hero: Node3D, r: Node3D) -> void:
	var top := Vector3(0, H + 0.06, 0)
	_p(hero, r, _cyl(0.008, 0.008, 0.06), _m(hero, Color(0.7, 0.7, 0.74), 0.4, 0.5), top + Vector3(0, 0.025, 0))
	var sp := Node3D.new()
	r.add_child(sp)
	sp.position = top + Vector3(0, 0.058, 0)
	_p(hero, sp, _sph(0.016), _m(hero, Color(0.98, 0.80, 0.30)))
	for s: float in [-1.0, 1.0]:
		var b := _sph(0.05)
		_p(hero, sp, b, _m(hero, Color(0.27, 0.53, 0.84) if s > 0 else Color(0.38, 0.68, 0.36)), Vector3(0.062 * s, 0, 0), Vector3(0.35 * s, 0, 0), Vector3(1.3, 0.12, 0.42))
	r.set_meta("anim", sp)

## Нимб над головой, светится и покачивается.
static func _halo(hero: Node3D, r: Node3D) -> void:
	var n := Node3D.new()
	r.add_child(n)
	n.position = Vector3(0, H + 0.11, 0.02)
	n.set_meta("y0", n.position.y)
	n.rotation.x = -0.15
	_p(hero, n, _torus(0.15, 0.018), _glow(hero, Color(1.0, 0.86, 0.40), 1.8), Vector3.ZERO, Vector3.ZERO, Vector3(1, 1, D))
	r.set_meta("anim", n)

