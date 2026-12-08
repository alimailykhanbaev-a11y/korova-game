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
## Свои позы пальцев (вещи в руке): [мизинец, средний, указательный, большой], 0 — прямой, 1 — согнут.
## Пусто — все пальцы по want.
var shape: Array = []
var cur := [0.0, 0.0, 0.0, 0.0]
## Куда ложится большой палец в кулаке: [сустав, кончик] в кисти (правая). Пусто — вокруг тонкой ручки.
## Палец обходит вещь спереди и ложится поверх согнутых пальцев, как в настоящем кулаке.
var thumb_tgt: Array = []
var _tgt_shown: Array = []
const THUMB_MID := Vector3(0.056, 0.074, 0.098)
const THUMB_TIP := Vector3(0.016, 0.114, 0.124)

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
	var w: Array = shape if shape.size() == 4 else [want * 1.04, want, want * 0.97, want]
	var k := minf(1.0, d * 14.0)
	var moved := false
	for i in 4:
		var v := lerpf(cur[i], w[i], k)
		if absf(v - cur[i]) > 0.0005:
			moved = true
		cur[i] = v
	curl = lerpf(curl, want, k)
	if thumb_tgt != _tgt_shown:
		_tgt_shown = thumb_tgt.duplicate()
		moved = true
	if moved:
		pose4(cur)

func pose(c: float) -> void:
	curl = c
	cur = [c * 1.04, c, c * 0.97, c]
	pose4(cur)

func pose4(fs: Array) -> void:
	var m := 1.0 if right else -1.0
	var c: float = fs[3]
	for f in 3:
		var k: float = fs[f]
		for j in 3:
			skel.set_bone_pose_rotation(bone(f, j), Quaternion(Vector3.RIGHT, deg_to_rad([46.0, 64.0, 62.0][j]) * k * m))
	# большой палец обходит вещь спереди и ложится поверх остальных
	var tq := thumb_rot(c, thumb_tgt, m)
	skel.set_bone_pose_rotation(bone(3, 0), tq[0])
	skel.set_bone_pose_rotation(bone(3, 1), tq[1])

## Повороты двух суставов большого пальца: c — насколько согнут (0 — прямой), tgt — [сустав, кончик] (правая кисть).
static func thumb_rot(c: float, tgt: Array, m := 1.0) -> Array:
	var ch := chain(3)
	var mz := Vector3(1, 1, m)
	var mid: Vector3 = (tgt[0] if tgt.size() == 2 else THUMB_MID) * mz
	var tip: Vector3 = (tgt[1] if tgt.size() == 2 else THUMB_TIP) * mz
	var b0: Vector3 = ch[0] * mz
	var r0: Vector3 = (ch[1] - ch[0]) * mz
	var r1: Vector3 = (ch[2] - ch[1]) * mz
	var q0 := Quaternion(r0.normalized(), (mid - b0).normalized())
	var pm := b0 + q0 * r0
	var q1w := Quaternion((q0 * r1).normalized(), (tip - pm).normalized())
	var q1 := q0.inverse() * q1w * q0
	return [Quaternion.IDENTITY.slerp(q0, c), Quaternion.IDENTITY.slerp(q1, c)]

## Суставы большого пальца [основание, сустав, кончик] в кисти (правая) — для подгонки хвата.
static func thumb_pts(c: float, tgt: Array) -> Array:
	var ch := chain(3)
	var tq := thumb_rot(c, tgt)
	var q0: Quaternion = tq[0]
	var q1: Quaternion = tq[1]
	var pm: Vector3 = ch[0] + q0 * (ch[1] - ch[0])
	return [ch[0], pm, pm + (q0 * q1) * (ch[2] - ch[1])]

## Точка между кончиками большого и указательного пальцев (щепоть), в мире.
func pinch_point() -> Vector3:
	var m := 1.0 if right else -1.0
	var gt := skel.global_transform
	var ch := chain(2)
	var ti: Vector3 = gt * (skel.get_bone_global_pose(bone(2, 2)) * ((ch[3] - ch[2]) * Vector3(1, 1, m)))
	var tt: Vector3 = gt * skel.get_bone_global_pose(bone(3, 2)).origin
	return (ti + tt) * 0.5
