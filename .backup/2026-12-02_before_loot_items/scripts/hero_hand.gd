extends Node3D
## Кисть в перчатке: ладонь, три пальца и большой. Пальцы сжимаются вокруг предмета.
## Оси: Y — вдоль пальцев, Z — куда смотрит ладонь (у левой — наоборот), X — в сторону большого пальца.
## Предмет в кулаке идёт вдоль X через точку GRIP.

const GRIP := Vector3(0, 0.113, 0.054)
const R0 := [0.0265, 0.028, 0.027, 0.030]
const R1 := [0.022, 0.023, 0.023, 0.025]

## Суставы пальца в прямой позе (0–2 — пальцы, 3 — большой).
static func chain(f: int) -> Array:
	if f == 3:
		return [Vector3(0.052, 0.045, 0.012), Vector3(0.100, 0.080, 0.026), Vector3(0.128, 0.132, 0.034)]
	var x: float = [-0.054, 0.0, 0.054][f]
	var L: float = [0.9, 1.06, 1.0][f]
	var d := Vector3([-0.13, 0.0, 0.13][f], 1.0, 0.0).normalized()
	var a := Vector3(x, 0.112 if f == 1 else 0.106, 0)
	return [a, a + d * 0.054 * L, a + d * 0.101 * L, a + d * 0.139 * L]

static func bone(f: int, j: int) -> int:
	return 1 + f * 3 + j

var right := true
var skel: Skeleton3D
var curl := 0.0
var want := 0.0          # 0 — раскрыта, 1 — кулак вокруг тонкой ручки

func setup(is_right: bool, mat: Material) -> void:
	right = is_right
	var m := 1.0 if right else -1.0
	skel = Skeleton3D.new()
	add_child(skel)
	skel.add_bone("palm")
	for f in 4:
		var ch := chain(f)
		for j in 3:
			var b := skel.add_bone("f%d_%d" % [f, j])
			skel.set_bone_parent(b, 0 if j == 0 else b - 1)
			var at := Vector3.ZERO
			if j < ch.size() - 1:
				at = ch[j] if j == 0 else ch[j] - ch[j - 1]
			skel.set_bone_rest(b, Transform3D(Basis(), at * Vector3(1, 1, m)))
	skel.reset_bone_poses()
	var skin := Skin.new()
	for i in skel.get_bone_count():
		skin.add_bind(i, skel.get_bone_global_rest(i).affine_inverse())
	var mi := MeshInstance3D.new()
	mi.mesh = load("res://characters/hero_hand_%s.res" % ("r" if right else "l"))
	mi.skin = skin
	mi.material_override = mat
	skel.add_child(mi)
	mi.skeleton = mi.get_path_to(skel)
	pose(0.25)

func grip_local() -> Vector3:
	return GRIP * Vector3(1, 1, 1.0 if right else -1.0)

## Плавно сжать или разжать.
func update(d: float) -> void:
	var c := lerpf(curl, want, minf(1.0, d * 14.0))
	if absf(c - curl) > 0.0005:
		pose(c)

func pose(c: float) -> void:
	curl = c
	var m := 1.0 if right else -1.0
	for f in 3:
		var k: float = c * [1.04, 1.0, 0.97][f]
		for j in 3:
			skel.set_bone_pose_rotation(bone(f, j), Quaternion(Vector3.RIGHT, deg_to_rad([46.0, 64.0, 62.0][j]) * k * m))
	# большой палец ложится навстречу остальным
	var q := Quaternion(Vector3.UP, deg_to_rad(-70.0) * c * m) * Quaternion(Vector3.RIGHT, deg_to_rad(10.0) * c * m)
	skel.set_bone_pose_rotation(bone(3, 0), q)
	skel.set_bone_pose_rotation(bone(3, 1), Quaternion(Vector3.BACK, deg_to_rad(55.0) * c))
