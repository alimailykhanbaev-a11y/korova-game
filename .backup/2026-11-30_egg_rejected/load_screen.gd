extends CanvasLayer
## Экран загрузки: вечерняя гора, вверх по ней тянется цепочка следов — это и есть полоска загрузки,
## впереди следов идёт герой. Внизу короткие советы.

const FONT := preload("res://assets/fonts/PlaypenSans.ttf")
const TIPS := [
	"Ночью держись у огня: оборотень к нему не подходит.",
	"Ветки в лесу лежат у корней сосен.",
	"На голом льду тормози ледорубом — Ctrl. На снегу не скользко.",
	"Ягоды на кустах лечат. Сами по себе раны не заживают.",
	"Тонкий лёд трещит под ногами — не стой на месте.",
	"Днём оленей лучше не бить. Они запоминают.",
	"До ночи найди место для лагеря: спать у огня теплее.",
	"Под снегом прячутся трещины. Смотри под ноги.",
]
var k := 0.0                   # сколько загружено
var shown := 0.0
var t := 0.0
var tip := 0
var art: Control
var bold: FontVariation

func _init() -> void:
	layer = 50
	art = Control.new()
	art.set_anchors_preset(Control.PRESET_FULL_RECT)
	art.mouse_filter = Control.MOUSE_FILTER_STOP
	art.draw.connect(_draw)
	add_child(art)
	bold = FontVariation.new()
	bold.base_font = FONT
	bold.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 700}
	tip = randi() % TIPS.size()

func _process(delta: float) -> void:
	# после тяжёлого кадра не дёргаемся
	delta = minf(delta, 0.05)
	t += delta
	shown = move_toward(shown, k, delta * maxf(0.12, (k - shown) * 3.0))
	if fmod(t, 5.0) < delta:
		tip = (tip + 1) % TIPS.size()
	art.queue_redraw()

func fade_in() -> Tween:
	art.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(art, "modulate:a", 1.0, 0.5)
	return tw

func leave() -> void:
	k = 1.0
	var tw := create_tween()
	tw.tween_property(art, "modulate:a", 0.0, 0.8)
	tw.tween_callback(queue_free)

## Тропа вверх по горе: u от 0 до 1, координаты в долях экрана.
func _path(u: float) -> Vector2:
	return Vector2(0.20 + 0.385 * u + 0.055 * sin(u * 9.0) * (1.0 - u), 0.84 - 0.545 * pow(u, 1.15))

func _ridge(pts: Array, col: Color, s: Vector2) -> void:
	var p := PackedVector2Array()
	for q: Vector2 in pts:
		p.append(q * s)
	p.append(Vector2(s.x, s.y))
	p.append(Vector2(0, s.y))
	art.draw_colored_polygon(p, col)

func _draw() -> void:
	var s := art.size
	var u := s.y / 900.0
	# небо
	for i in 48:
		var f := i / 47.0
		art.draw_rect(Rect2(0, s.y * f * 0.9, s.x, s.y / 48.0 + 2.0), Color(0.16, 0.20, 0.38).lerp(Color(0.98, 0.70, 0.52), pow(f, 1.4)))
	var r := RandomNumberGenerator.new()
	r.seed = 4
	for i in 60:
		var p := Vector2(r.randf() * s.x, r.randf() * s.y * 0.4)
		art.draw_circle(p, r.randf_range(0.8, 2.0) * u, Color(1, 1, 1, (0.25 + 0.35 * sin(t * r.randf_range(0.6, 1.8) + i)) * (1.0 - p.y / (s.y * 0.45))))
	_ridge([Vector2(0, 0.62), Vector2(0.10, 0.50), Vector2(0.18, 0.57), Vector2(0.30, 0.42), Vector2(0.42, 0.56), Vector2(0.62, 0.48), Vector2(0.78, 0.40), Vector2(0.90, 0.52), Vector2(1, 0.45)], Color(0.45, 0.42, 0.60), s)
	# главная гора и снежная шапка
	_ridge([Vector2(0, 0.86), Vector2(0.16, 0.80), Vector2(0.30, 0.66), Vector2(0.42, 0.50), Vector2(0.50, 0.37), Vector2(0.585, 0.235), Vector2(0.64, 0.30), Vector2(0.72, 0.46), Vector2(0.84, 0.64), Vector2(1, 0.78)], Color(0.30, 0.34, 0.54), s)
	var cap := PackedVector2Array()
	for q: Vector2 in [Vector2(0.585, 0.235), Vector2(0.64, 0.30), Vector2(0.685, 0.39), Vector2(0.65, 0.375), Vector2(0.625, 0.42), Vector2(0.595, 0.37), Vector2(0.56, 0.425), Vector2(0.535, 0.38), Vector2(0.485, 0.42), Vector2(0.50, 0.37)]:
		cap.append(q * s)
	art.draw_colored_polygon(cap, Color(0.93, 0.95, 1.0))
	# избушка на вершине: окошко светится
	var top := Vector2(0.585, 0.235) * s
	art.draw_rect(Rect2(top + Vector2(-11, -13) * u, Vector2(22, 15) * u), Color(0.24, 0.16, 0.14))
	art.draw_colored_polygon(PackedVector2Array([top + Vector2(-16, -12) * u, top + Vector2(0, -25) * u, top + Vector2(16, -12) * u]), Color(0.93, 0.95, 1.0))
	art.draw_rect(Rect2(top + Vector2(-4, -9) * u, Vector2(8, 7) * u), Color(1.0, 0.78, 0.35, 0.8 + 0.2 * sin(t * 3.0)))
	# ближний склон с ёлками
	_ridge([Vector2(0, 0.83), Vector2(0.2, 0.87), Vector2(0.45, 0.85), Vector2(0.7, 0.88), Vector2(1, 0.82)], Color(0.15, 0.18, 0.32), s)
	for i in 34:
		var x := r.randf()
		var h := r.randf_range(40.0, 95.0) * u
		var b := Vector2(x * s.x, s.y * r.randf_range(0.875, 0.91))
		for j in 3:
			var y := b.y - h * (0.18 + j * 0.25)
			var w := h * (0.30 - j * 0.07)
			art.draw_colored_polygon(PackedVector2Array([Vector2(b.x - w, y), Vector2(b.x, y - h * 0.42), Vector2(b.x + w, y)]), Color(0.11, 0.14, 0.26))
	# следы
	var n := 30
	for i in n:
		var f := (i + 0.5) / n
		var p := _path(f) * s
		var d := ((_path(f + 0.01) - _path(f - 0.01)) * s).normalized()
		var side := Vector2(-d.y, d.x) * (5.0 if i % 2 == 0 else -5.0) * u
		var on := smoothstep(0.0, 0.03, shown - f)
		art.draw_set_transform(p + side, d.angle(), Vector2(1.0, 0.6))
		art.draw_circle(Vector2.ZERO, lerpf(6.5, 4.6, f) * u, Color(1, 1, 1, 0.13).lerp(Color(1.0, 0.88, 0.62, 0.95), on))
	art.draw_set_transform(Vector2.ZERO)
	# герой вприпрыжку
	var hp := _path(shown) * s + Vector2(0, -absf(sin(t * 6.0)) * 7.0 * u)
	var z := lerpf(1.25, 0.8, shown) * u
	art.draw_set_transform(hp, sin(t * 6.0) * 0.10, Vector2.ONE * z)
	art.draw_circle(Vector2(0, -14), 15, Color(0.93, 0.42, 0.20))
	art.draw_rect(Rect2(-10, -4, 7, 8), Color(0.16, 0.24, 0.45))
	art.draw_rect(Rect2(3, -4, 7, 8), Color(0.16, 0.24, 0.45))
	var skull := PackedVector2Array()
	var prof: Array = preload("res://scripts/hero_head.gd").PROFILE
	for k in prof.size():
		skull.append(Vector2(prof[k] * 40.0, -17.0 - 40.0 * k / (prof.size() - 1)))
	for k in range(prof.size() - 2, 0, -1):
		skull.append(Vector2(-prof[k] * 40.0, -17.0 - 40.0 * k / (prof.size() - 1)))
	art.draw_colored_polygon(skull, Color(0.73, 0.64, 0.90))
	art.draw_arc(Vector2(0, -33.5), 4.5, 0.35, PI - 0.35, 12, Color(0.12, 0.06, 0.14), 1.6)
	for x in [-5.4, 5.4]:
		art.draw_circle(Vector2(x, -41), 4.5, Color(0.97, 0.95, 0.92))
		art.draw_circle(Vector2(x, -41), 2.2, Color(0.06, 0.06, 0.07))
	art.draw_set_transform(Vector2.ZERO)
	# слова
	var head := int(54 * u)
	art.draw_string(bold, Vector2(0, s.y * 0.115), "Идём искать Зорьку…", HORIZONTAL_ALIGNMENT_CENTER, s.x, head, Color(1.0, 0.97, 0.9))
	var fl := fmod(t, 5.0)
	art.draw_string(bold, Vector2(0, s.y * 0.965), TIPS[tip], HORIZONTAL_ALIGNMENT_CENTER, s.x, int(27 * u), Color(1.0, 0.95, 0.85, smoothstep(0.0, 0.4, fl) * smoothstep(5.0, 4.6, fl)))
