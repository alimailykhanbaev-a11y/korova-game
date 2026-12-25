extends CanvasLayer
## Всё, что на экране, когда герой без сознания, оглушён, погиб или наблюдает за другими;
## и значки над друзьями, которых надо поднять. Решает main.gd, здесь только вид.

const FONT := preload("res://assets/fonts/PlaypenSans.ttf")
const SHADE := Color(0.10, 0.13, 0.24)
const ALARM_S := 20.0          # столько осталось — кольцо краснеет
const WHITE_RED := Color(1.0, 0.36, 0.32)
const GREEN := Color(0.56, 0.93, 0.52)

var hero: CharacterBody3D
var people: Callable
var spectator: Callable        # камера наблюдения или null
var hopeless := false          # помочь некому

var down_k := 0.0              # 0…1: без сознания
var stun_k := 0.0
var dead_k := 0.0              # серый и тёмный экран смерти
var watch_k := 0.0             # подписи наблюдения
var death_speed := 1.0
var title := "Ты погиб"
var hush := false              # надпись больше не рисуем: поверх лёг экран итогов
var death_t := -1.0            # идёт ли надпись смерти
var cause := ""
var tail := ""                 # строка под причиной
var black := 0.0
var give_up := 0.0             # держит Пробел: 0…1
var t := 0.0
var beat := 0.0

var fx: ColorRect
var mat: ShaderMaterial
var art: Control
var _xb: FontVariation
var _b: FontVariation
var _m: FontVariation
var _flakes := []

func _init() -> void:
	layer = 4
	fx = ColorRect.new()
	fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
uniform sampler2D scr : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float gray = 0.0;
uniform float blur = 0.0;
uniform float close = 0.0;
uniform float dark = 0.0;
uniform float sway = 0.0;
uniform float aspect = 1.78;
uniform vec4 tint : source_color = vec4(0.03, 0.03, 0.07, 1.0);
void fragment(){
	vec2 d = SCREEN_UV - 0.5;
	d.x *= aspect * 0.72;
	float r = length(d);
	vec2 off = vec2(sway, sway * 0.4);
	float lod = blur * smoothstep(0.05, 0.75, r);
	vec3 c = textureLod(scr, SCREEN_UV, lod).rgb;
	if (abs(sway) > 0.0002) {
		c = mix(c, textureLod(scr, clamp(SCREEN_UV + off, vec2(0.001), vec2(0.999)), lod).rgb, 0.22);
	}
	float g = dot(c, vec3(0.3, 0.59, 0.11));
	c = mix(c, vec3(g) * vec3(0.86, 0.91, 1.0), gray);
	float v = smoothstep(0.80 - close * 0.62, 1.02 - close * 0.36, r);
	c = mix(c, tint.rgb, v * min(1.0, close * 3.0));
	c = mix(c, tint.rgb, dark);
	COLOR = vec4(c, 1.0);
}"""
	mat = ShaderMaterial.new()
	mat.shader = sh
	fx.material = mat
	fx.visible = false
	add_child(fx)
	art = Control.new()
	art.set_anchors_preset(Control.PRESET_FULL_RECT)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.draw.connect(_draw)
	add_child(art)
	_xb = _font(800, 0.7)
	_b = _font(700)
	_m = _font(600)
	var r := RandomNumberGenerator.new()
	r.seed = 3
	for i in 46:
		_flakes.append([r.randf(), r.randf(), r.randf_range(1.2, 3.6), r.randf_range(0.02, 0.06), r.randf() * TAU])
	process_priority = 100     # после камеры

func _font(w: int, bold := 0.0) -> FontVariation:
	var f := FontVariation.new()
	f.base_font = FONT
	var ts := TextServerManager.get_primary_interface()
	f.variation_opentype = {ts.name_to_tag("wght"): w}
	f.variation_embolden = bold
	return f

## Надпись смерти. why — причина, then — что дальше.
func play_death(why: String, then: String, speed := 1.0, head := "Ты погиб") -> void:
	title = head
	hush = false
	death_speed = speed         # быстрее проступают буквы (погибли все)
	cause = why
	tail = then
	death_t = 0.0

func clear() -> void:
	death_t = -1.0
	black = 0.0
	give_up = 0.0

func _process(delta: float) -> void:
	t += delta
	var sp: Node3D = spectator.call()
	var watching: bool = sp != null and not sp.own
	down_k = move_toward(down_k, 1.0 if hero.downed else 0.0, delta * 1.4)
	_hit_t = _hit_t + delta if hero.stun_t < hero.STUN_S - 0.05 else 0.0
	stun_k = move_toward(stun_k, 1.0 if hero.stun_t > 0.0 else 0.0, delta * 4.0)
	dead_k = move_toward(dead_k, 1.0 if death_t >= 0.0 else 0.0, delta / (1.8 if death_t >= 0.0 else 0.8))
	watch_k = move_toward(watch_k, 1.0 if watching else 0.0, delta * 3.0)
	if death_t >= 0.0:
		death_t += delta * death_speed
	# сердце стучит всё реже
	var left: float = hero.down_left / hero.DOWN_S
	beat += delta * lerpf(0.65, 1.25, left)
	var on := down_k > 0.0 or stun_k > 0.0 or dead_k > 0.0
	fx.visible = on
	if on:
		var thump := _thump()
		var dk := smoothstep(0.0, 1.0, down_k)
		var ek := smoothstep(0.0, 1.0, dead_k)
		mat.set_shader_parameter("gray", maxf(dk * lerpf(0.85, 0.45, left), ek * 0.95))
		mat.set_shader_parameter("blur", maxf(maxf(dk * (2.2 + thump * 0.8), stun_k * 2.0), ek * 2.2))
		mat.set_shader_parameter("close", maxf(maxf(dk * (0.30 + 0.42 * (1.0 - left) + thump * 0.03), stun_k * 0.26), ek * 0.6))
		mat.set_shader_parameter("dark", ek * 0.58)
		mat.set_shader_parameter("sway", sin(t * 2.6) * 0.012 * stun_k)
		mat.set_shader_parameter("aspect", art.size.x / maxf(art.size.y, 1.0))
	art.queue_redraw()

func _thump() -> float:
	var q := fposmod(beat, 1.0)
	return exp(-q * 14.0) + 0.6 * exp(-absf(q - 0.22) * 18.0)

# ---------- рисунок ----------
func _w(f: Font, s: String, px: int) -> float:
	return f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x

## Строка по центру x; y — середина букв.
func _say(f: Font, s: String, px: int, mid: Vector2, a: float, c := Color.WHITE) -> void:
	if a <= 0.0 or s == "":
		return
	var pos := Vector2(mid.x - _w(f, s, px) * 0.5, mid.y + (f.get_ascent(px) - f.get_descent(px)) * 0.5)
	for i in 3:
		art.draw_string_outline(f, pos + Vector2(0, 2), s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 3 + i * 4, Color(0.06, 0.08, 0.16, 0.18 * a))
	art.draw_string(f, pos + Vector2(0, 2), s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(SHADE, 0.8 * a))
	art.draw_string(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(c, c.a * a))

func _key(s: String, mid: Vector2, a: float, fill := 0.0) -> float:
	var w := maxf(32.0, _w(_b, s, 18) + 20.0)
	var r := Rect2(mid.x, mid.y - 16, w, 32)
	for q in [[Rect2(r.position + Vector2(0, 3), r.size), Color(0.55, 0.58, 0.68, a)], [r, Color(1, 1, 1, a)]]:
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(9)
		sb.bg_color = q[1]
		art.draw_style_box(sb, q[0])
	if fill > 0.0:
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(9)
		sb.bg_color = Color(1.0, 0.62, 0.55, a)
		art.draw_style_box(sb, Rect2(r.position, Vector2(maxf(18.0, w * fill), r.size.y)))
	art.draw_string(_b, Vector2(mid.x + (w - _w(_b, s, 18)) * 0.5, mid.y + (_b.get_ascent(18) - _b.get_descent(18)) * 0.5), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.13, 0.14, 0.2, a))
	return w

## Клавиши со словами по центру: [[клавиша, слова], ...].
func _keys(list: Array, mid: Vector2, a: float, fill := 0.0) -> void:
	var total := -26.0
	for q in list:
		total += 26.0 + (maxf(32.0, _w(_b, q[0], 18) + 20.0) if q[0] != "" else -10.0) + 10.0 + _w(_m, q[1], 19)
	var x := mid.x - total * 0.5
	for q in list:
		if q[0] != "":
			x += _key(q[0], Vector2(x, mid.y), a, fill) + 10.0
		var w := _w(_m, q[1], 19)
		_say(_m, q[1], 19, Vector2(x + w * 0.5, mid.y), a)
		x += w + 26.0

func _heart(c: Vector2, r: float, col: Color) -> void:
	var p := PackedVector2Array()
	for i in 48:
		var a := TAU * i / 48
		p.append(c + Vector2(16.0 * pow(sin(a), 3.0), -(13.0 * cos(a) - 5.0 * cos(2.0 * a) - 2.0 * cos(3.0 * a) - cos(4.0 * a)) - 2.0) * r / 16.0)
	art.draw_colored_polygon(p, col)
	p.append(p[0])
	art.draw_polyline(p, col, 1.5, true)

## Кольцо: сколько осталось, а когда поднимают — сколько поднято.
func _ring(c: Vector2, r: float, h: CharacterBody3D, a: float, thick := 7.0) -> void:
	var left: float = clampf(h.down_left / h.DOWN_S, 0.0, 1.0)
	var alarm := 1.0 - smoothstep(ALARM_S - 4.0, ALARM_S, h.down_left)
	var col := Color.WHITE.lerp(WHITE_RED, alarm)
	art.draw_circle(c, r + thick, Color(0.06, 0.07, 0.12, 0.45 * a), true, -1.0, true)
	art.draw_arc(c, r, 0.0, TAU, 72, Color(1, 1, 1, 0.16 * a), thick, true)
	var k := left
	if h.help_k > 0.0:
		k = h.help_k
		col = GREEN
	if k > 0.002:
		var a0 := -PI * 0.5
		art.draw_arc(c, r, a0, a0 + TAU * k, 72, Color(col, a), thick, true)
		for q: float in [a0, a0 + TAU * k]:
			art.draw_circle(c + Vector2(cos(q), sin(q)) * r, thick * 0.5, Color(col, a), true, -1.0, true)
	_heart(c + Vector2(0, 1), r * (0.46 + 0.07 * _thump()), Color(col if h.help_k > 0.0 else Color(0.98, 0.36, 0.38), a))

static func clock(s: float) -> String:
	var n := ceili(maxf(s, 0.0))
	return "%d:%02d" % [n / 60, n % 60]

func _draw() -> void:
	var mid := Vector2(art.size.x * 0.5, 0)
	if black > 0.0 or _veil() > 0.0:
		art.draw_rect(Rect2(Vector2.ZERO, art.size), Color(0.02, 0.02, 0.04, maxf(black, _veil())))
	if stun_k > 0.0:
		_draw_dizzy()
	_draw_friends()
	if down_k > 0.0 and death_t < 0.0:
		_draw_down(mid)
	if death_t >= 0.0 and not hush:
		_draw_death(mid)
	if watch_k > 0.0:
		_draw_watch(mid)

# ---------- оглушён: искры, звёздочки и птички перед глазами ----------
const GOLD := Color(1.0, 0.82, 0.28)
const RING_N := 9              # каждая третья — птичка
var _hit_t := 9.0              # сколько прошло с удара

func _draw_dizzy() -> void:
	var sz := art.size
	var u := sz.y / 900.0
	var a := smoothstep(0.0, 1.0, stun_k)
	# искры вспыхивают и гаснут по краям, середина чистая
	for i in 26:
		var life := t * (0.75 + 0.35 * fposmod(i * 0.37, 1.0)) + i * 0.618
		var n := floorf(life)
		var q := life - n
		var rx := fposmod(sin(n * 12.9898 + i * 78.233) * 43758.5453, 1.0)
		var ry := fposmod(sin(n * 39.346 + i * 11.135) * 24634.6345, 1.0)
		var ang := rx * TAU
		var far := lerpf(0.62, 1.02, ry)
		var at := sz * 0.5 + Vector2(cos(ang) * sz.x * 0.5, sin(ang) * sz.y * 0.5) * far
		var k := sin(q * PI)
		_spark(at, (9.0 + 15.0 * ry) * u * k, q * 0.9 + i, Color(1.0, 0.95, 0.75, 0.9 * k * a))
	# первая вспышка: искры разлетаются от середины
	if _hit_t < 0.6:
		var q := _hit_t / 0.6
		for i in 14:
			var d := Vector2.from_angle(TAU * i / 14.0 + 0.2)
			var e := 1.0 - pow(1.0 - q, 3.0)
			_star(sz * 0.5 + d * Vector2(1.5, 1.0) * lerpf(60.0, 430.0, e) * u, 20.0 * u * (1.0 - q) + 2.0, q * 4.0 + i, (1.0 - q) * a)
	# хоровод вокруг головы: овал вокруг экрана сверху, дальние — меньше и бледнее, рисуются первыми
	var list := []
	for i in RING_N:
		var g := t * 1.5 + TAU * i / RING_N
		list.append([sin(g), g, i])
	list.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	for q in list:
		var z: float = q[0] * 0.5 + 0.5            # 0 — далеко, 1 — у самых глаз
		var g: float = q[1]
		var i: int = q[2]
		var at := Vector2(sz.x * (0.5 + 0.40 * cos(g)), sz.y * (0.17 + 0.075 * q[0]) + sin(t * 3.1 + i * 2.0) * 9.0 * u)
		at.y += (1.0 - a) * -80.0 * u
		var k := lerpf(0.55, 1.15, z) * u * (0.6 + 0.4 * a)
		var al := lerpf(0.6, 1.0, z) * a
		if i % 3 == 0:
			_bird(at, k, -signf(sin(g)), t * 15.0 + i * 1.3, al)
		else:
			_star(at, 23.0 * k * (1.0 + 0.10 * sin(t * 6.0 + i)), sin(t * 2.4 + i) * 0.5, al)

## Мелкая четырёхлучевая искра.
func _spark(c: Vector2, r: float, rot: float, col: Color) -> void:
	if r < 1.5:
		return
	var p := PackedVector2Array()
	for i in 8:
		p.append(c + Vector2.from_angle(rot + TAU * i / 8.0) * (r if i % 2 == 0 else r * 0.24))
	art.draw_colored_polygon(p, col)
	art.draw_circle(c, r * 0.9, Color(col, col.a * 0.10), true, -1.0, true)

## Пухлая звёздочка, как над головой героя.
func _star(c: Vector2, r: float, rot: float, a: float) -> void:
	if r < 2.0 or a <= 0.01:
		return
	for pass_i in 3:
		var k: float = [1.24, 1.0, 0.56][pass_i]
		var p := PackedVector2Array()
		for i in 60:
			var g := TAU * i / 60.0
			var w := r * k * (0.72 + 0.28 * cos(g * 5.0) + 0.05 * cos(g * 10.0))
			p.append(c + Vector2(sin(g + rot), -cos(g + rot)) * w)
		art.draw_colored_polygon(p, [Color(0.16, 0.10, 0.16, a), Color(GOLD, a), Color(1.0, 0.93, 0.62, a)][pass_i])

func _blob(c: Vector2, rx: float, ry: float, rot: float, col: Color) -> void:
	var p := PackedVector2Array()
	for i in 32:
		p.append(c + Vector2(cos(TAU * i / 32.0) * rx, sin(TAU * i / 32.0) * ry).rotated(rot))
	art.draw_colored_polygon(p, col)
	p.append(p[0])
	art.draw_polyline(p, col, 1.2, true)

## Круглая голубая птичка: летит в сторону dir, машет крылышками.
func _bird(c: Vector2, k: float, dir: float, flap: float, a: float) -> void:
	var ink := Color(0.16, 0.10, 0.16, a)
	var body := Color(0.45, 0.78, 0.98, a)
	var light := Color(0.93, 0.97, 1.0, a)
	var beak := Color(1.0, 0.62, 0.22, a)
	dir = 1.0 if dir == 0.0 else dir
	var f := sin(flap)
	c.y -= f * 3.0 * k
	var v := func(x: float, y: float) -> Vector2: return c + Vector2(x * dir, y) * k
	# хвостик и дальнее крыло
	for o: float in [3.0, 0.0]:
		_blob(v.call(-27, -4), (12.0 + o) * k, (5.0 + o) * k, -0.45 * -dir, ink if o > 0.0 else body.darkened(0.15))
	_wing(v.call(-1, -10), k * 0.85, dir, f, ink, body.darkened(0.22))
	# тело, брюшко
	_blob(c, 26.0 * k, 23.5 * k, 0.0, ink)
	_blob(c, 23.0 * k, 20.5 * k, 0.0, body)
	_blob(v.call(5, 8), 14.0 * k, 10.5 * k, 0.0, light)
	# клюв
	for o: float in [2.6, 0.0]:
		art.draw_colored_polygon(PackedVector2Array([v.call(19 - o, -7 - o), v.call(34 + o * 1.6, -1), v.call(19 - o, 5 + o)]), ink if o > 0.0 else beak)
	# глаз
	_blob(v.call(11, -8), 6.6 * k, 7.4 * k, 0.0, ink)
	_blob(v.call(11, -8), 5.2 * k, 6.0 * k, 0.0, Color(1, 1, 1, a))
	_blob(v.call(12.6, -7.4), 2.7 * k, 3.4 * k, 0.0, ink)
	# хохолок и ближнее крыло
	for x: float in [-3.0, 3.0]:
		art.draw_line(v.call(x * 0.5, -21), v.call(x - 3.0, -31), ink, 3.6 * k, true)
	_wing(v.call(-6, -2), k, dir, f, ink, body.lightened(0.18))

func _wing(root: Vector2, k: float, dir: float, f: float, ink: Color, col: Color) -> void:
	var rot := (-0.15 - f * 0.95) * -dir
	var off := Vector2(-11.0 * dir, 0).rotated(rot) * k
	_blob(root + off, 16.5 * k, 9.5 * k, rot, ink)
	_blob(root + off, 13.8 * k, 6.9 * k, rot, col)

func _veil() -> float:
	var sp: Node3D = spectator.call()
	return smoothstep(0.0, 1.0, sp.veil) if sp != null and not sp.own else 0.0

func _draw_down(mid: Vector2) -> void:
	var a := smoothstep(0.25, 1.0, down_k)
	var c := Vector2(mid.x, art.size.y * 0.745)
	if hopeless:
		_say(_b, "Ты теряешь сознание…", 40, c, a)
		return
	_ring(c, 46.0, hero, a, 8.0)
	_say(_b, "Ты без сознания", 38, c + Vector2(0, 92), a)
	if hero.help_k > 0.0:
		_say(_m, "Друг поднимает тебя…", 23, c + Vector2(0, 130), a, Color(0.80, 1.0, 0.76))
	else:
		var d := INF
		for h: CharacterBody3D in people.call():
			if h != hero and not h.dead:
				d = minf(d, h.global_position.distance_to(hero.global_position))
		var s := "Друг может поднять тебя: " + clock(hero.down_left)
		if d < INF:
			s += " · до него %d м" % roundi(d)
		_say(_m, s, 23, c + Vector2(0, 130), a)
	_keys([[preload("res://scripts/keys.gd").name("jump"), "Держи, чтобы не ждать"]], c + Vector2(0, 176), a * 0.9, give_up)

const PX := 132
func _draw_death(mid: Vector2) -> void:
	var out := 1.0 - smoothstep(0.0, 0.9, black)
	var y := art.size.y * 0.42
	# снежинки медленно уходят вверх
	var fa := smoothstep(0.6, 2.4, death_t) * 0.75 * out
	for f in _flakes:
		var p := Vector2(fposmod(f[0] + sin(t * 0.4 + f[4]) * 0.015, 1.0), fposmod(f[1] - t * f[3], 1.0))
		var edge: float = smoothstep(0.0, 0.15, p.y) * smoothstep(1.0, 0.85, p.y)
		art.draw_circle(p * art.size, f[2], Color(1, 1, 1, 0.5 * fa * edge), true, -1.0, true)
	# буквы проступают от середины к краям, сначала широко, потом сходятся
	var q := death_t - 0.7
	var gap := lerpf(34.0, 9.0, 1.0 - pow(1.0 - clampf(q / 2.6, 0.0, 1.0), 3.0)) + maxf(0.0, q - 2.6) * 0.9
	var xs := []
	var width := -gap
	for ch in title:
		xs.append(width + gap)
		width += gap + _w(_xb, ch, PX)
	var base := y + _xb.get_ascent(PX) * 0.36
	for pass_i in 5:
		for i in title.length():
			var far := absf(i - (title.length() - 1) * 0.5) / (title.length() * 0.5)
			var k := clampf((q - far * 0.55) / 1.1, 0.0, 1.0)
			var e := 1.0 - pow(1.0 - k, 3.0)
			var a := smoothstep(0.0, 1.0, k) * out
			if a <= 0.0:
				continue
			var at := Vector2(mid.x - width * 0.5 + xs[i], base + (1.0 - e) * 26.0)
			var ch := title[i]
			if pass_i < 3:
				# мягкое свечение: пока буква проступает, оно шире — буква как из тумана
				art.draw_string_outline(_xb, at, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, PX, 6 + (2 - pass_i) * 12 + int((1.0 - e) * 26.0), Color(0.80, 0.88, 1.0, 0.055 * a))
			elif pass_i == 3:
				art.draw_string(_xb, at + Vector2(0, 5), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, PX, Color(SHADE, 0.75 * a))
			else:
				art.draw_string(_xb, at, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, PX, Color(1, 1, 1, a * lerpf(0.4, 1.0, e)))
	# черта с сердцем под словами
	var l := smoothstep(1.5, 2.6, death_t)
	if l > 0.02:
		var c := Vector2(mid.x, y + 92.0)
		for s: float in [-1.0, 1.0]:
			art.draw_colored_polygon(PackedVector2Array([c + Vector2(s * 34.0, -2.6), c + Vector2(s * (34.0 + 300.0 * l), 0), c + Vector2(s * 34.0, 2.6)]), Color(1, 1, 1, 0.9 * l * out))
			art.draw_circle(c + Vector2(s * 34.0, 0), 4.2, Color(1, 1, 1, 0.9 * l * out), true, -1.0, true)
		_heart(c, 15.0, Color(0.98, 0.36, 0.38, l * out))
	_say(_b, cause, 30, Vector2(mid.x, y + 146.0 + 8.0 * (1.0 - smoothstep(2.0, 2.8, death_t))), smoothstep(2.0, 2.8, death_t) * out)
	_say(_m, tail, 22, Vector2(mid.x, y + 192.0), smoothstep(2.7, 3.4, death_t) * 0.8 * out)

func _draw_watch(mid: Vector2) -> void:
	var sp: Node3D = spectator.call()
	if sp == null or not is_instance_valid(sp.who) or sp.own:
		return
	var a := smoothstep(0.0, 1.0, watch_k) * (1.0 - _veil())
	var h: CharacterBody3D = sp.who
	var l: Array = sp.list()
	var y := art.size.y - 186.0
	_say(_m, "Наблюдаешь", 20, Vector2(mid.x, y - 46.0), a * 0.85)
	_say(_b, h.nick, 46, Vector2(mid.x, y), a)
	if l.size() > 1:
		var w := _w(_b, h.nick, 46) * 0.5 + 46.0
		for s: float in [-1.0, 1.0]:
			var c := Vector2(mid.x + s * (w + sin(t * 3.0) * 3.0), y + 2.0)
			for o: Array in [[Vector2(0, 2), Color(SHADE, 0.8 * a)], [Vector2.ZERO, Color(1, 1, 1, a)]]:
				art.draw_polyline(PackedVector2Array([c + o[0] + Vector2(-s * 7, -12), c + o[0] + Vector2(s * 6, 0), c + o[0] + Vector2(-s * 7, 12)]), o[1], 5.0, true)
		for i in l.size():
			var on: bool = l[i] == h
			art.draw_circle(Vector2(mid.x + (i - (l.size() - 1) * 0.5) * 20.0, y + 72.0), 5.0 if on else 3.6, Color(1, 1, 1, a * (1.0 if on else 0.45)), true, -1.0, true)
	# здоровье того, за кем смотришь
	var r := Rect2(mid.x - 84, y + 42, 188, 11)
	_heart(Vector2(mid.x - 104, y + 47), 12.0, Color(0.9, 0.2, 0.22, a))
	for q in [[r.size.x, Color(0.05, 0.05, 0.08, 0.55 * a)], [maxf(11.0, r.size.x * h.hp / h.HP_MAX) if h.hp > 0.0 else 0.0, Color(0.85, 0.15, 0.15, a)]]:
		if q[0] > 0.0:
			var sb := StyleBoxFlat.new()
			sb.set_corner_radius_all(6)
			sb.bg_color = q[1]
			art.draw_style_box(sb, Rect2(r.position, Vector2(q[0], r.size.y)))
	var keys := []
	if l.size() > 1:
		keys = [[preload("res://scripts/keys.gd").name("left"), "Прошлый игрок"], [preload("res://scripts/keys.gd").name("right"), "Следующий игрок"]]
	keys.append(["", "Мышь — осмотреться, колесо — ближе и дальше"])
	_keys(keys, Vector2(mid.x, y + 106.0), a * 0.95)
	_say(_m, "Друг оживит тебя у костра", 19, Vector2(mid.x, y + 148.0), a * 0.75)

## Над друзьями без сознания — сердце в кольце, видно издалека; не в кадре — у края экрана.
func _draw_friends() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or (hero.dead and watch_k <= 0.0):
		return
	for h: CharacterBody3D in people.call():
		if h == hero or not h.downed:
			continue
		var p := h.global_position + Vector3(0, 1.25, 0)
		var v: Vector3 = cam.global_transform.affine_inverse() * p
		var box := Rect2(70, 110, art.size.x - 140, art.size.y - 330)
		var at := Vector2.ZERO
		var inside := false
		if v.z < -0.1:
			at = cam.unproject_position(p)
			inside = box.has_point(at)
		if not inside:
			var d := Vector2(v.x, -v.y + maxf(v.z, 0.0) * 2.0)
			d = d.normalized() if d.length() > 0.001 else Vector2.DOWN
			var c := box.get_center()
			var k := minf(box.size.x * 0.5 / maxf(absf(d.x), 0.0001), box.size.y * 0.5 / maxf(absf(d.y), 0.0001))
			at = c + d * k
		var helped: bool = hero.helping == h
		_ring(at, 24.0, h, 1.0, 5.0)
		_say(_b, h.nick, 20, at + Vector2(0, 46), 1.0)
		if not helped:
			_say(_m, "%s · %d м" % [clock(h.down_left), roundi(cam.global_position.distance_to(h.global_position))], 17, at + Vector2(0, 70), 0.9)
		if helped:
			var c := Vector2(art.size.x * 0.5, art.size.y * 0.66)
			_ring(c, 40.0, h, 1.0, 8.0)
			_say(_b, "Поднимаешь: " + h.nick, 26, c + Vector2(0, 76), 1.0)
