extends Node
## Облёт камерой для видео (только для проверки): -- --tour=белка. Точки: [время, где камера, куда смотрит].
const PATHS := {
	"белка": [
		[0.0, Vector3(14, 14, 1706), Vector3(-40, 30, 1600)],
		[3.0, Vector3(-10, 40, 1660), Vector3(-160, 140, 1250)],
		[7.0, Vector3(-150, 190, 1340), Vector3(-270, 320, 890)],
		[11.0, Vector3(-262, 338, 1030), Vector3(-288, 326, 890)],
		[14.0, Vector3(-283, 327, 935), Vector3(-289, 319, 892)],
		[16.5, Vector3(-287.5, 319.5, 905), Vector3(-291, 317.2, 891)],
		[19.0, Vector3(-288.2, 317.6, 894), Vector3(-294.6, 316.8, 888.9)],
		[21.5, Vector3(-290.2, 317.0, 889.8), Vector3(-294.9, 316.8, 888.7)],
		[25.0, Vector3(-291.9, 316.9, 888.7), Vector3(-295.0, 316.8, 888.6)],
		[28.5, Vector3(-291.7, 317.2, 887.2), Vector3(-294.9, 316.85, 888.3)],
		[32.0, Vector3(-289.6, 317.2, 888.6), Vector3(-295.0, 316.8, 888.6)],
	],
}
const CAPS := {"белка": [[0.4, "Лагерь"], [4.5, "Ледяная стена — вход в Снежный лес"], [11.5, "Проход-трещина"], [18.5, "Белка во льду"], [23.0, ""]]}
var main: Node3D
var name_t := ""
var t := -0.5
var cam := Camera3D.new()
var lab := Label.new()

func _ready() -> void:
	cam.far = 9000.0
	cam.fov = 62.0
	add_child(cam)
	cam.current = true
	for l in main.find_children("*", "CanvasLayer", true, false):
		l.visible = false
	var cl := CanvasLayer.new()
	add_child(cl)
	lab.add_theme_font_size_override("font_size", 46)
	lab.add_theme_constant_override("outline_size", 12)
	lab.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	lab.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	lab.offset_top = -130.0
	lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cl.add_child(lab)

func _process(dt: float) -> void:
	t += dt
	cam.current = true
	var p: Array = PATHS[name_t]
	var u := clampf(t, 0.0, p[-1][0])
	var i := 0
	while i < p.size() - 2 and u > p[i + 1][0]:
		i += 1
	var a: Array = p[i]
	var b: Array = p[i + 1]
	var a0: Array = p[maxi(i - 1, 0)]
	var b1: Array = p[mini(i + 2, p.size() - 1)]
	var k: float = (u - a[0]) / (b[0] - a[0])
	var pos: Vector3 = a[1].cubic_interpolate_in_time(b[1], a0[1], b1[1], k, b[0] - a[0], minf(a0[0] - a[0], -0.5), maxf(b1[0] - a[0], b[0] - a[0] + 0.5))
	var look: Vector3 = a[2].cubic_interpolate_in_time(b[2], a0[2], b1[2], k, b[0] - a[0], minf(a0[0] - a[0], -0.5), maxf(b1[0] - a[0], b[0] - a[0] + 0.5))
	pos.y = maxf(pos.y, main.terrain.height_at(pos.x, pos.z) + 1.3)
	cam.global_position = pos
	cam.look_at(look, Vector3.UP)
	lab.text = ""
	for c in CAPS[name_t]:
		if t >= c[0]:
			lab.text = c[1]
	if t > p[-1][0] + 0.5:
		get_tree().quit()
