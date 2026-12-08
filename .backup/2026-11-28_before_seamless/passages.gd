extends Node3D
## Проходы в скалах между локациями. Сам проход прорезан в земле (terrain._carve_tunnels),
## а здесь над ним каменный свод до самого верха скалы, валуны у входа и темнота в глубине.
## Чем глубже заходишь — тем темнее; в самом конце грузится следующая карта (main.gd).
## На второй карте проход, через который пришли, завален камнями.

const ROCKS := ["res://assets/nature/Rock Medium.glb", "res://assets/nature/Rock Medium-JQxF95498B.glb", "res://assets/nature/Rock Medium-s1OJ3bBzqc.glb"]

var terrain: Node3D
var rng := RandomNumberGenerator.new()
var n := FastNoiseLite.new()
var dark_mat: StandardMaterial3D

func setup(tr: Node3D) -> void:
	terrain = tr
	rng.seed = 999
	n.seed = 5
	n.frequency = 0.18
	dark_mat = StandardMaterial3D.new()
	dark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dark_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	dark_mat.albedo_color = Color(0.0, 0.0, 0.0, 0.32)
	dark_mat.disable_receive_shadows = true
	for t in terrain.tunnels:
		_build(t)
	if terrain.ring_on:
		_foot_rocks()

## Валуны и осыпи у подножия кольца — скала выглядит живой, а не вырезанной.
func _foot_rocks() -> void:
	var made := 0
	for k in 700:
		var a := rng.randf() * TAU
		var u := Vector2(cos(a), sin(a))
		var p0: Vector2 = u * terrain.RING_R
		var r0: float = terrain.RING_R - terrain.ring_s(p0.x, p0.y)
		var p: Vector2 = u * (r0 + rng.randf_range(2.0, 14.0))
		if terrain.in_tunnel(p.x, p.y, 6.0):
			continue
		_rock(Vector3(p.x, 0, p.y), rng.randf_range(1.2, 4.5), true)
		made += 1
		if made >= 260:
			break

func _build(t: Array) -> void:
	var m: Vector3 = t[1]
	var inward: Vector3 = t[2]
	var top: float = t[3]
	var is_exit: bool = t[4]
	var side := Vector3(-inward.z, 0, inward.x)
	var hw: float = terrain.TUNNEL_HW + 2.6       # свод заходит в стенки
	var y0: float = m.y + terrain.TUNNEL_H
	var y1: float = maxf(top + 5.0, y0 + 12.0)
	var l0 := 4.5                                  # свод нависает над входом лбом
	var l1: float = terrain.TUNNEL_IN + 4.0
	var size := Vector3(hw * 2.0, y1 - y0, l1 - l0)
	var basis := Basis(side, Vector3.UP, inward)
	var xf := Transform3D(basis, m + inward * ((l0 + l1) * 0.5) + Vector3(0, (y0 + y1) * 0.5 - m.y, 0))
	_rock_block(xf, size, hw, y0)
	# темнота в глубине: несколько полупрозрачных завес, к концу совсем черно
	if not is_exit:
		for k in 6:
			var along := 12.0 + k * 4.4
			var q := MeshInstance3D.new()
			var qm := QuadMesh.new()
			qm.size = Vector2(terrain.TUNNEL_HW * 2.0 + 3.0, terrain.TUNNEL_H + 2.0)
			q.mesh = qm
			q.material_override = dark_mat
			q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(q)
			var c := m + inward * along + Vector3(0, terrain.TUNNEL_H * 0.5 - 0.5 + along * 0.05, 0)
			q.global_transform = Transform3D(Basis(side, Vector3.UP, -inward), c)
		var end := MeshInstance3D.new()
		var em := QuadMesh.new()
		em.size = Vector2(terrain.TUNNEL_HW * 2.0 + 4.0, terrain.TUNNEL_H + 3.0)
		end.mesh = em
		var bm := StandardMaterial3D.new()
		bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bm.albedo_color = Color(0, 0, 0)
		bm.cull_mode = BaseMaterial3D.CULL_DISABLED
		end.material_override = bm
		add_child(end)
		end.global_transform = Transform3D(Basis(side, Vector3.UP, -inward), m + inward * (terrain.TUNNEL_IN - 2.0) + Vector3(0, terrain.TUNNEL_H * 0.5, 0))
	# валуны по бокам входа — вход выглядит как настоящий, а не вырезанный
	for sgn in [-1.0, 1.0]:
		for k in 2:
			var p: Vector3 = m + side * sgn * (terrain.TUNNEL_HW + 4.2 + k * 3.5) + inward * (1.0 - k * 2.5)
			_rock(p, rng.randf_range(2.6, 4.0) - k * 0.8, true, m.y)
	# проход, через который пришли, завален
	if is_exit:
		for k in 9:
			var p: Vector3 = m + inward * rng.randf_range(10.0, 17.0) + side * rng.randf_range(-terrain.TUNNEL_HW, terrain.TUNNEL_HW)
			_rock(p, rng.randf_range(2.2, 3.6), false)
		var b := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(terrain.TUNNEL_HW * 2.0 + 4.0, terrain.TUNNEL_H + 2.0, 8.0)
		cs.shape = box
		b.add_child(cs)
		add_child(b)
		b.global_transform = Transform3D(basis, m + inward * 15.0 + Vector3(0, terrain.TUNNEL_H * 0.5, 0))

## Каменная глыба-свод: неровный ящик, низ выгнут аркой, цвет как у скал.
func _rock_block(xf: Transform3D, size: Vector3, hw: float, y0: float) -> void:
	var bm := BoxMesh.new()
	bm.size = size
	bm.subdivide_width = 10
	bm.subdivide_height = 12
	bm.subdivide_depth = 14
	var arr := bm.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var hy := size.y * 0.5
	var hz := size.z * 0.5
	for i in verts.size():
		var v := verts[i]
		var w := xf * v
		var d := Vector3(n.get_noise_3d(w.x, w.y, w.z), n.get_noise_3d(w.x + 40.0, w.y, w.z), n.get_noise_3d(w.x, w.y + 40.0, w.z))
		v += d * 1.4
		# низ свода — арка: посередине выше, к стенкам ниже
		var bottom := smoothstep(-hy + 3.0, -hy, v.y)
		v.y += bottom * 1.8 * (1.0 - pow(clampf(v.x / hw, -1.0, 1.0), 2.0))
		# лоб над входом выпирает неровно
		var front := smoothstep(-hz + 4.0, -hz, v.z)
		v.z -= front * (n.get_noise_2d(w.x * 0.6, w.y * 0.6) * 0.5 + 0.5) * 2.2
		# верх свода прячем под поверхность скалы (какой она была до прорезания прохода):
		# снаружи видно только нависающий край над входом
		var wv := xf * v
		var cap: float = maxf(terrain.pre_height_at(wv.x, wv.z) - 0.4, y0 + 2.2 + d.y)
		if wv.y > cap:
			wv.y = cap
			v = xf.affine_inverse() * wv
		verts[i] = v
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in range(0, idx.size(), 3):
		for j in [0, 1, 2]:
			var vv := verts[idx[k + j]]
			var w := xf * vv
			var nv: float = n.get_noise_2d(w.x * 0.3, w.y * 0.3) * 0.5 + 0.5
			st.set_color(Color(0.44, 0.41, 0.39).lerp(Color(0.53, 0.5, 0.46), nv))
			st.add_vertex(vv)
	st.generate_normals()
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = terrain.ground_mat
	add_child(mi)
	mi.global_transform = xf
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size - Vector3(0.4, 1.0, 0.4)
	cs.shape = box
	b.add_child(cs)
	add_child(b)
	b.global_transform = xf.translated_local(Vector3(0, 0.5, 0))

func _rock(p: Vector3, s: float, collide: bool, floor_y := INF) -> void:
	var ps: PackedScene = load(ROCKS[rng.randi() % ROCKS.size()])
	if ps == null:
		return
	var r: Node3D = ps.instantiate()
	add_child(r)
	r.scale = Vector3(s, s, s)
	r.rotation.y = rng.randf() * TAU
	# у входа ставим на уровень пола, а не на склон скалы — иначе висят в воздухе
	var gy: float = minf(terrain.height_at(p.x, p.z), floor_y + 0.5)
	r.global_position = Vector3(p.x, gy - 0.25 * s, p.z)
	if collide:
		var b := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.8 * s
		cyl.height = 1.4 * s
		cs.shape = cyl
		b.add_child(cs)
		add_child(b)
		b.global_position = r.global_position + Vector3(0, cyl.height * 0.5, 0)
