extends Control
## Значок микрофона (слева под часами): белый — микрофон включён, зелёный и ободок по громкости — говоришь,
## красный с чертой — выключен (клавиша M). Рисуется кодом, как остальной HUD.

var level := 0.0
var on := true

func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	var c := Vector2(44, 128)
	var talk := on and level > 0.05
	var col := Color(0.35, 1.0, 0.45) if talk else (Color.WHITE if on else Color(1.0, 0.35, 0.35))
	var shade := Color(0.06, 0.08, 0.16, 0.45)
	if talk:
		draw_arc(c, 22.0 + level * 8.0, 0.0, TAU, 32, Color(0.35, 1.0, 0.45, 0.35 + 0.4 * level), 3.0)
	for k in 2:
		var o := Vector2(0, 2) if k == 0 else Vector2.ZERO
		var cc := shade if k == 0 else col
		draw_circle(c + o + Vector2(0, -9), 6.5, cc)
		draw_circle(c + o + Vector2(0, -1), 6.5, cc)
		draw_rect(Rect2(c + o + Vector2(-6.5, -9), Vector2(13, 8)), cc)
		draw_arc(c + o + Vector2(0, -2), 11.0, 0.15, PI - 0.15, 16, cc, 2.5)
		draw_line(c + o + Vector2(0, 9), c + o + Vector2(0, 15), cc, 2.5)
		draw_line(c + o + Vector2(-6, 15), c + o + Vector2(6, 15), cc, 2.5)
		if not on:
			draw_line(c + o + Vector2(-14, -15), c + o + Vector2(14, 17), cc, 3.5)
