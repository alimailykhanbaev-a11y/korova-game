extends Control
## Левый верхний угол: время крупно, под ним день и погода. Просто текст, без рамок.

const FONT := preload("res://assets/fonts/PlaypenSans.ttf")
const AT := Vector2(24, 56)      # левый край и низ цифр времени
const BIG := 40
const SMALL := 25
const LINE := 35.0               # до второй строки

var s := 1.0:                    # во сколько раз крупнее (main.gd _hud_fit: ×1,4 при 900 строк, 20.12.2026)
	set(v):
		if v != s:
			s = v
			queue_redraw()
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

func _say(f: Font, t: String, px: int, pos: Vector2) -> void:
	# мягкая тень: видно и на снегу
	var sh := Vector2(0, 2.0 * s)
	for i in 3:
		draw_string_outline(f, pos + sh, t, HORIZONTAL_ALIGNMENT_LEFT, -1, px, int((3 + i * 4) * s), Color(0.06, 0.08, 0.16, 0.18))
	draw_string(f, pos + sh, t, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(0.10, 0.13, 0.24, 0.8))
	draw_string(f, pos, t, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color.WHITE)

func _draw() -> void:
	var at := Vector2(AT.x, AT.y * s)
	_say(_big, time, int(BIG * s), at)
	_say(_small, about, int(SMALL * s), at + Vector2(1, LINE * s))
