extends Control
## Стрелочка к оставленной жаровне: видна, только если жаровня стоит на земле и до неё далеко.
## Жаровня в кадре — значок висит над ней (и сквозь гору), вне кадра — у края экрана в её сторону.
## У каждого игрока своя; если жаровню кто-то несёт — не показывается.

const FROM := 15.0      # ближе этого стрелки нет
const FULL := 22.0      # с этого расстояния видна полностью
const R := 17.0         # радиус значка
# поля: значок не заезжает на полоски, ячейки и подсказки
const PAD_X := 60.0
const PAD_TOP := 200.0
const PAD_BOTTOM := 185.0

var hero: Node3D
var brazier: Node3D
var at := Vector2.ZERO
var dir := Vector2.DOWN
var alpha := 0.0

func setup(h: Node3D, b: Node3D) -> void:
	hero = h
	brazier = b
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_priority = 100      # после камеры, чтобы значок не отставал на кадр

func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var want := 0.0
	if cam and brazier.holder == null:
		want = clampf((hero.global_position.distance_to(brazier.ground_pos) - FROM) / (FULL - FROM), 0.0, 1.0)
	var was := alpha
	alpha = move_toward(alpha, want, delta * 3.0)
	if alpha <= 0.0 or cam == null:
		if was > 0.0:
			queue_redraw()
		return
	_aim(cam)
	queue_redraw()

func _aim(cam: Camera3D) -> void:
	var target: Vector3 = brazier.ground_pos + Vector3(0, 0.9, 0)
	var v: Vector3 = cam.global_transform.affine_inverse() * target
	var mid := size * 0.5
	var box := Rect2(PAD_X, PAD_TOP, size.x - PAD_X * 2.0, size.y - PAD_TOP - PAD_BOTTOM)
	if v.z < -0.1:
		var p := cam.unproject_position(target) - Vector2(0, R + 22.0)
		if box.has_point(p):
			at = p
			dir = Vector2.DOWN
			return
	# не в кадре: луч от середины экрана до края; то, что сзади, — вниз
	var d := Vector2(v.x, -v.y + maxf(v.z, 0.0) * 2.0)
	d = d.normalized() if d.length() > 0.001 else Vector2.DOWN
	var k := INF
	if absf(d.x) > 0.0001:
		k = minf(k, ((box.end.x if d.x > 0.0 else box.position.x) - mid.x) / d.x)
	if absf(d.y) > 0.0001:
		k = minf(k, ((box.end.y if d.y > 0.0 else box.position.y) - mid.y) / d.y)
	at = mid + d * k
	dir = d

func _draw() -> void:
	if alpha <= 0.0:
		return
	var a := alpha * 0.9
	var dark := Color(0.06, 0.06, 0.1, 0.6 * a)
	var fire := Color(1.0, 0.66, 0.25, a)
	draw_circle(at, R, dark, true, -1.0, true)
	draw_arc(at, R, 0.0, TAU, 40, Color(fire, a * 0.8), 1.8, true)
	# остриё стрелки
	var n := dir.orthogonal()
	var tip := PackedVector2Array([at + dir * (R + 18.0), at + dir * (R + 3.0) + n * 10.0, at + dir * (R + 3.0) - n * 10.0])
	draw_colored_polygon(tip, fire)
	draw_polyline(PackedVector2Array([tip[0], tip[1], tip[2], tip[0]]), Color(0.06, 0.06, 0.1, a), 1.5, true)
	# маленькая жаровня; горит — с огоньком
	var c := at + Vector2(0, 2)
	if brazier.lit:
		draw_colored_polygon(PackedVector2Array([c + Vector2(-6, -2), c + Vector2(-4, -8), c + Vector2(-1.5, -5), c + Vector2(1, -13), c + Vector2(4, -6), c + Vector2(6, -2)]), Color(1.0, 0.5, 0.15, a))
	draw_colored_polygon(PackedVector2Array([c + Vector2(-9, -2), c + Vector2(9, -2), c + Vector2(5.5, 8), c + Vector2(-5.5, 8)]), Color(0.62, 0.6, 0.64, a))
	draw_line(c + Vector2(-10, -2), c + Vector2(10, -2), Color(0.8, 0.45, 0.22, a), 2.5, true)
