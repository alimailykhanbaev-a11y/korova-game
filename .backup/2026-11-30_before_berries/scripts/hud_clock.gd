extends Control
## Левый верхний угол: время крупно, под ним день и погода. Просто текст, без рамок.

const FONT := preload("res://assets/fonts/PlaypenSans.ttf")
const AT := Vector2(24, 56)      # левый край и низ цифр времени
const BIG := 40
const SMALL := 25
const LINE := 35.0               # до второй строки

var time := ""
var about := ""
var _big: FontVariation
var _small: FontVariation

func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_big = _font(800)
	_small = _font(700)

func _font(w: int) -> FontVariation:
	var f := FontVariation.new()
	f.base_font = FONT
	var ts := TextServerManager.get_primary_interface()
	f.variation_opentype = {ts.name_to_tag("wght"): w}
	f.opentype_features = {ts.name_to_tag("tnum"): 1}     # цифры одной ширины — время не прыгает
	return f

func put(new_time: String, new_about: String) -> void:
	if new_time != time or new_about != about:
		time = new_time
		about = new_about
		queue_redraw()

func _say(f: Font, s: String, px: int, pos: Vector2) -> void:
	# мягкая тень: видно и на снегу
	for i in 3:
		draw_string_outline(f, pos + Vector2(0, 2), s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 3 + i * 4, Color(0.06, 0.08, 0.16, 0.18))
	draw_string(f, pos + Vector2(0, 2), s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(0.10, 0.13, 0.24, 0.8))
	draw_string(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color.WHITE)

func _draw() -> void:
	_say(_big, time, BIG, AT)
	_say(_small, about, SMALL, AT + Vector2(1, LINE))
