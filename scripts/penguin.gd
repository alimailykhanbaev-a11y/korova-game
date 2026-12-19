extends RefCounted
## Модель пингвина: assets/penguin.glb из репо blender (проекты/korova/penguin, 19.12.2026) — хохлатый пингвин
## с текстурой «бархата», скелет root > body > head, flipper_L/R; foot_L/R. Рост в Blender ~0.56 м, в игре ×SCALE ≈ 0.70 м
## (герой 1.7 м). Смотрит в -Z, ноги на y=0. Позы и движение — в scripts/penguins.gd (там же склоны, сеть, удары): он крутит
## «шарниры» как раньше, а узел Sync каждый кадр переносит их на кости модели.
## build() → корень с полями в мета: lean (поворот вокруг лап), body, head, fl, fr (ласты), ll, lr (лапы), spray (брызги).
## Старая модель из шариков — в истории git (до 19.12.2026). Просмотр: tools/penguin_view.tscn.

const SCALE := 1.25
const MODEL := preload("res://assets/penguin.glb")

## Переносит повороты/сдвиги шарниров на кости: кость = S⁻¹ · (шарнир · шарнир_в_покое⁻¹) · S · кость_в_покое.
class Sync extends Node:
	var vis: Node3D
	var skel: Skeleton3D
	var s: Transform3D          # из пространства скелета в пространство vis
	var s_inv: Transform3D
	var bones: Array = []       # [индекс кости, шарнир, шарнир в покое⁻¹, кость в покое (глоб.)], родители раньше детей

	func _chain(n: Node3D) -> Transform3D:
		var t := Transform3D.IDENTITY
		while n != vis:
			t = n.transform * t
			n = n.get_parent()
		return t

	func _process(_dt: float) -> void:
		if not vis.is_visible_in_tree():
			return
		for b in bones:
			var d: Transform3D = _chain(b[1]) * b[2]
			skel.set_bone_global_pose(b[0], s_inv * d * s * b[3])

static func _pivot(parent: Node3D, at: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = at
	parent.add_child(n)
	return n

static func _find_skel(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var k := _find_skel(c)
		if k != null:
			return k
	return null

static func build() -> Node3D:
	var root := Node3D.new()
	var vis := _pivot(root, Vector3.ZERO)
	vis.scale = Vector3.ONE * SCALE
	var model: Node3D = MODEL.instantiate()
	model.rotation.y = PI                      # в glb пингвин смотрит в +Z
	vis.add_child(model)
	var skel := _find_skel(model)
	var sync := Sync.new()
	sync.vis = vis
	sync.skel = skel
	var st := Transform3D.IDENTITY
	var n: Node3D = skel
	while n != vis:
		st = n.transform * st
		n = n.get_parent()
	sync.s = st
	sync.s_inv = st.affine_inverse()
	# шарниры в точках костей (как раньше: таз 0.10, шея 0.34, ласты 0.32, лапы 0.095)
	var at := func(bn: String) -> Vector3: return st * skel.get_bone_global_rest(skel.find_bone(bn)).origin
	var lean := _pivot(vis, Vector3.ZERO)
	var body := _pivot(lean, at.call("body"))
	var head := _pivot(body, at.call("head") - body.position)
	var P := {"lean": lean, "body": body, "head": head}
	var order := [["root", lean], ["body", body], ["head", head]]
	for side in [["flipper_L", "flipper_R"], ["foot_L", "foot_R"]]:
		for bn in side:
			var w: Vector3 = at.call(bn)
			var fl: bool = side[0].begins_with("flipper")
			var nm: String = ("f" if fl else "l") + ("l" if w.x < 0.0 else "r")
			var pv := _pivot(body, w - body.position) if fl else _pivot(lean, w)
			P[nm] = pv
			order.append([bn, pv])
	for o in order:
		var bi := skel.find_bone(o[0])
		var pv: Node3D = o[1]
		sync.bones.append([bi, pv, sync._chain(pv).affine_inverse(), skel.get_bone_global_rest(bi)])
	sync.process_priority = 10                 # после penguins.gd
	root.add_child(sync)

	var spray := CPUParticles3D.new()
	spray.amount = 30
	spray.lifetime = 0.4
	spray.emitting = false
	spray.local_coords = false
	spray.direction = Vector3(0, 0.35, 1)
	spray.spread = 40.0
	spray.initial_velocity_min = 1.5
	spray.initial_velocity_max = 3.0
	spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	spray.emission_box_extents = Vector3(0.15, 0.02, 0.02)
	spray.gravity = Vector3(0, -9, 0)
	spray.scale_amount_min = 0.8
	spray.scale_amount_max = 1.8
	var cv := Curve.new()
	cv.add_point(Vector2(0, 1))
	cv.add_point(Vector2(1, 0))
	spray.scale_amount_curve = cv
	var pm := SphereMesh.new()
	pm.radius = 0.035
	pm.height = 0.07
	pm.radial_segments = 8
	pm.rings = 4
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.95, 0.98, 1.0)
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.material = sm
	spray.mesh = pm
	spray.position = Vector3(0, 0.1, 0.25)
	root.add_child(spray)
	P["spray"] = spray
	root.set_meta("p", P)
	return root
