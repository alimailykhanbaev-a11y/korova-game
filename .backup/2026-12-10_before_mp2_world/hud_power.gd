extends Control
## Сила броска: дуга вокруг прицела, пока держишь Q. Зелёная — до точки под прицелом долетит.

const R := 30.0
const W := 5.0
const FROM := PI * 0.75         # дуга снизу слева направо через верх
const SWEEP := PI * 1.5
var hero: CharacterBody3D
var k := 0.0                    # сила 0…1
var a := 0.0                    # видимость
var reach := false
var pulse := 0.0

func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(delta: float) -> void:
	var on: bool = hero != null and hero.charge >= 0.0
	# короткое нажатие шкалу не показывает
	var want := 1.0 if on and hero.charge > hero.TAP_S else 0.0
	if on:
		k = hero.charge_k()
		reach = hero.look_at_point(hero.survival.toss_range(k)).hit
	var was := a
	a = move_toward(a, want, delta * 8.0)
	pulse += delta
	if a > 0.0 or was > 0.0:
		queue_redraw()

func _draw() -> void:
	if a <= 0.0:
		return
	var c := size * 0.5
	draw_arc(c, R, FROM, FROM + SWEEP, 64, Color(0.04, 0.05, 0.1, 0.45 * a), W + 4.0, true)
	var col := Color(0.50, 0.95, 0.45) if reach else Color(1.0, 0.80, 0.25).lerp(Color(1.0, 0.45, 0.2), k)
	if k >= 1.0:
		col = col.lightened(0.18 + 0.18 * sin(pulse * 14.0))
	if k > 0.01:
		var e := FROM + SWEEP * k
		draw_arc(c, R, FROM, e, 64, Color(col, a), W, true)
		for an in [FROM, e]:
			draw_circle(c + Vector2.from_angle(an) * R, W * 0.5, Color(col, a), true, -1.0, true)
