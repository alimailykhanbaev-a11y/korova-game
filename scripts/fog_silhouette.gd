extends RefCounted
## Силуэты для «теней» в тумане (fog_fx.show_shadow): НАСТОЯЩИЕ модели — наш герой (тело, куртка, шапка, руки до пола)
## и корова Cow.glb. Без лица, один плоский цвет (материал задаёт fog_fx). Ресурсы грузятся один раз (кэш движка).

const Outfit := preload("res://scripts/outfit.gd")
const HeroHat := preload("res://scripts/hero_hat.gd")
const Head := preload("res://scripts/hero_head.gd")

const BODY_ROOT := Vector3(0, 0.6, 0)
const SHOULDER := Vector3(0.315, 0.745, 0.0)
const HIP := Vector3(0.17, 0.34, 0.0)
const HAND := Vector3(0.737, 0.340, 0.0)
const ARM_BONES := 12
const HEAD_Y := 0.77
## Рука свисает «лапшой»: (в сторону, вниз) по звеньям, как HANG в hero.gd.
const HANG := [Vector2(0.45, -0.89), Vector2(0.22, -0.97), Vector2(0.06, -1), Vector2(0, -1), Vector2(-0.02, -1), Vector2(-0.02, -1), Vector2(-0.02, -1)]     # висят вдоль тела почти до земли
const COW_H := 1.55

## Герой: корень на земле, лицом в −Z. look — словарь друга (jacket_kind, hat_kind) или пусто.
static func build_hero(jacket_kind: int, hat_kind: int, mat: Material) -> Dictionary:
	var root := Node3D.new()
	var skel := Skeleton3D.new()
	root.add_child(skel)
	skel.add_bone("body")
	skel.set_bone_rest(0, Transform3D(Basis(), BODY_ROOT))
	for side in [-1.0, 1.0]:
		var i := skel.add_bone("leg_l" if side < 0 else "leg_r")
		skel.set_bone_parent(i, 0)
		skel.set_bone_rest(i, Transform3D(Basis(), Vector3(HIP.x * side, HIP.y, HIP.z) - BODY_ROOT))
	var bone_len := (HAND - SHOULDER).length() / ARM_BONES
	var dirs := []
	for si in 2:
		var side := -1.0 if si == 0 else 1.0
		var sh := Vector3(SHOULDER.x * side, SHOULDER.y, SHOULDER.z)
		var dirv := (Vector3(HAND.x * side, HAND.y, HAND.z) - sh).normalized()
		dirs.append(dirv)
		var parent := 0
		for j in ARM_BONES:
			var i := skel.add_bone("arm_%s_%d" % ["l" if si == 0 else "r", j])
			skel.set_bone_parent(i, parent)
			var off := (sh - BODY_ROOT) if j == 0 else dirv * bone_len
			skel.set_bone_rest(i, Transform3D(Basis(), off))
			parent = i
	skel.reset_bone_poses()
	var skin := Skin.new()
	for i in skel.get_bone_count():
		skin.add_bind(i, skel.get_bone_global_rest(i).affine_inverse())
	# руки висят: каждое звено повёрнуто по HANG
	var hand_xf: Array = []
	for si in 2:
		var side := -1.0 if si == 0 else 1.0
		var pos := Vector3(SHOULDER.x * side, SHOULDER.y, SHOULDER.z)
		var last := Basis()
		for j in ARM_BONES:
			var h: Vector2 = HANG[mini(int(j * HANG.size() / ARM_BONES), HANG.size() - 1)]
			var d := Vector3(h.x * side, h.y, 0.0).normalized()
			last = Basis(Quaternion(dirs[si], d))
			if j > 0:
				pos += d * bone_len
			skel.set_bone_global_pose(3 + si * ARM_BONES + j, Transform3D(last, pos - BODY_ROOT * 0.0))
		hand_xf.append(Transform3D(last, pos + last * dirs[si] * bone_len))
	var jk := clampi(jacket_kind, 0, Outfit.JACKETS.size() - 1)
	var bi := MeshInstance3D.new()
	bi.mesh = load("res://characters/hero_body%s.res" % Outfit.JACKETS[jk][1])
	bi.skin = skin
	bi.material_override = mat
	bi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	skel.add_child(bi)
	bi.skeleton = bi.get_path_to(skel)
	# кисти: пальцами вниз
	for si in 2:
		var hm := MeshInstance3D.new()
		hm.mesh = load("res://characters/hero_hand_%s.res" % ("l" if si == 0 else "r"))
		hm.material_override = mat
		hm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var hx: Transform3D = hand_xf[si]
		hm.transform = Transform3D(Basis(Vector3(0, 0, 1), PI), hx.origin)
		root.add_child(hm)
	# голова и шапка
	var hd := MeshInstance3D.new()
	hd.mesh = Head._head_mesh()
	hd.material_override = mat
	hd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hd.position = Vector3(0, HEAD_Y, 0)
	root.add_child(hd)
	if HeroHat.MESHES.has(hat_kind):
		var hm := MeshInstance3D.new()
		hm.mesh = load("res://characters/hats/%s.res" % HeroHat.MESHES[hat_kind])
		hm.material_override = mat
		hm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hm.position = Vector3(0, HEAD_Y, 0)
		root.add_child(hm)
	return {"root": root}

## Корова: стоит боком (морда в −Z у корня). Возвращает {root, skel, bones} — голову крутит fog_fx.
static func build_cow(mat: Material) -> Dictionary:
	var root := Node3D.new()
	var cow: Node3D = (load("res://assets/animals/Cow.glb") as PackedScene).instantiate()
	root.add_child(cow)
	var skel: Skeleton3D = cow.find_children("*", "Skeleton3D", true, false)[0]
	var ap := cow.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap:
		ap.play("Idle")
		ap.seek(0.0, true)
		ap.pause()
	var box := AABB()
	var first := true
	for n in cow.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var bb := _xf_to(mi, cow) * mi.mesh.get_aabb()
		box = bb if first else box.merge(bb)
		first = false
	var k := COW_H / maxf(box.size.y, 0.001)
	cow.scale = Vector3.ONE * k
	cow.position.y = -box.position.y * k
	var bones := {}
	for nm in ["Neck1", "Neck2", "Head"]:
		bones[nm] = skel.find_bone(nm)
	# во сколько раз единицы меша меньше метров (кромка grow считается в единицах меша)
	var mh := 0.0
	for n in cow.find_children("*", "MeshInstance3D", true, false):
		mh = maxf(mh, (n as MeshInstance3D).mesh.get_aabb().size.y)
	return {"root": root, "skel": skel, "bones": bones, "cow": cow, "unit": COW_H / maxf(mh, 0.0001)}

static func _xf_to(n: Node3D, top: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var c: Node3D = n
	while c != null and c != top:
		t = c.transform * t
		c = c.get_parent() as Node3D
	return t
