extends Node
## Следит за плавностью: если игра не успевает за 60 кадров/с — понемногу снижает чёткость картинки,
## а если и этого мало — выключает дорогие мелочи. Стало легко — осторожно возвращает.
## Ставит main.gd (только в настоящей игре, не в проверках-снимках).

const SLOW := 18.5             # мс на кадр: больше — не успеваем
const FINE := 17.3             # меньше — успеваем
const WINDOW := 1.5            # сколько секунд смотрим, прежде чем решать
## ступени: во сколько раз меньше чёткость; 1 — без мягких теней в углах (SSAO); 2 — ещё тени ближе
const STEPS := [[1.0, 0], [0.88, 0], [0.88, 1], [0.76, 1], [0.66, 1], [0.66, 2]]
const MIN_SCALE := 0.4

const Cfg := preload("res://scripts/settings.gd")
var atmo: Node
var step := 0
var _f := PackedFloat32Array()
var _t := 0.0
var _good := 0.0               # сколько секунд подряд всё хорошо
var _try := 12.0               # через сколько хороших секунд пробуем сделать красивее
var _last_up := -1000.0
var _now := 0.0
var _skip := 3.0               # сразу после загрузки не смотрим

func _ready() -> void:
	add_to_group("quality")       # графику поменяли в паузе — пересчитать чёткость со своей ступенью
	get_window().size_changed.connect(func() -> void:
		_skip = 1.0
		_apply.call_deferred())
	_apply()

func _process(delta: float) -> void:
	_now += delta
	if _skip > 0.0:
		_skip -= delta
		_f.clear()
		_t = 0.0
		return
	if not get_window().has_focus() and not OS.has_environment("AUTOFPS"):
		_skip = 0.5                # окно в стороне — система сама придерживает кадры
		return
	_f.append(delta * 1000.0)
	_t += delta
	if _t < WINDOW:
		return
	_f.sort()
	var m := _f[_f.size() / 2]     # середина: отдельные рывки загрузки не считаются
	_f.clear()
	_t = 0.0
	if m > SLOW:
		_good = 0.0
		if step < STEPS.size() - 1:
			if _now - _last_up < 6.0:
				_try = minf(_try * 2.0, 240.0)     # зря повысили — в другой раз ждём дольше
			# сильно не успеваем — сразу на две ступени
			_switch(mini(step + (2 if m > 26.0 else 1), STEPS.size() - 1))
	elif m < FINE:
		_good += WINDOW
		if step > 0 and _good >= _try:
			_good = 0.0
			_last_up = _now
			_switch(step - 1)
	else:
		_good = 0.0

func _switch(s: int) -> void:
	step = s
	_skip = 0.6
	_apply()

func apply_quality() -> void:
	_skip = 1.0
	_apply()

func _apply() -> void:
	var w := get_window()
	w.scaling_3d_scale = maxf(minf(MIN_SCALE, Cfg.scale_for(w)), Cfg.scale_for(w) * STEPS[step][0])
	if is_instance_valid(atmo):
		atmo.set_detail(STEPS[step][1])
