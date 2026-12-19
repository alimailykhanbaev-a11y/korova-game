extends Node
## Ложный голос тумана (19.12.2026). В густом тумане (atmo.fog_k > 0.5) раз в 40-70 с у каждого игрока ЛОКАЛЬНО:
## - если рядом друзья: проигрывается запомненная фраза ближайшего друга из точки в 14-16 м в ложную сторону
##   (минимум 90 градусов от настоящего друга) + тёмный клочок тумана;
## - одиночка: мычание коровы из случайной стороны + тень коровы.
## По сети ничего не шлётся: каждый слышит свой обман. Фразы копит voice.gd.
const FogFx := preload("res://scripts/fog_fx.gd")
const BUS := "FogVoice"
const FAR := 15.0                  # друг ближе — не обманываем
const DIST := Vector2(14.0, 16.0)  # откуда звучит
const RATE := 16000

var main: Node3D
var interval := Vector2(40.0, 70.0)   # тесты могут сжать
var log_on := false
var _left := -1.0                     # сколько секунд до следующего обмана; <0 — не идёт отсчёт
var _moo: AudioStream
var _player: AudioStreamPlayer3D
var plays := 0                        # сколько раз сыграно (для тестов)

func setup(m: Node3D) -> void:
	main = m
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--fogvoice"):
			log_on = true
	_moo = load("res://assets/sounds/cow_moo.ogg")
	_build_bus()
	main.atmo.fog_thick_changed.connect(func(on: bool) -> void:
		_left = _roll() if on else -1.0)

func _roll() -> float:
	return randf_range(interval.x, interval.y)

func _build_bus() -> void:
	if AudioServer.get_bus_index(BUS) >= 0:
		return
	AudioServer.add_bus()
	var i := AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, BUS)
	AudioServer.set_bus_send(i, "Master")
	var lp := AudioEffectLowPassFilter.new()
	lp.cutoff_hz = 1200.0
	AudioServer.add_bus_effect(i, lp)
	var dl := AudioEffectDelay.new()
	dl.dry = 1.0
	dl.tap1_active = true
	dl.tap1_delay_ms = 320.0
	dl.tap1_level_db = -14.0
	dl.tap2_active = true
	dl.tap2_delay_ms = 640.0
	dl.tap2_level_db = -20.0
	dl.feedback_active = false
	AudioServer.add_bus_effect(i, dl)
	var rv := AudioEffectReverb.new()
	rv.room_size = 0.85
	rv.damping = 0.6
	rv.dry = 1.0
	rv.wet = 0.12
	AudioServer.add_bus_effect(i, rv)

func _process(delta: float) -> void:
	if _left < 0.0 or main.hero == null or main.atmo.fog_k <= 0.5:
		return
	_left -= delta
	if _left > 0.0:
		return
	if _blocked():
		_left = 3.0                       # занят — попробуем чуть позже
		return
	_left = _roll()
	trigger()

func _blocked() -> bool:
	var h: CharacterBody3D = main.hero
	if h.dead or h.downed or h.in_scene or main.sleeping or main.intro_on:
		return true
	var ng: Node = main.netgame
	return ng != null and ng.voice != null and ng.voice.friend_talking()

## Один обман (сам по таймеру; тесты зовут напрямую). Возвращает true, если сыграл.
func trigger() -> bool:
	var h: CharacterBody3D = main.hero
	var me := h.global_position
	var ng: Node = main.netgame
	var fid := -1
	var fpos := Vector3.ZERO
	var fd := 1e9
	if ng != null:
		for id: int in ng.puppets:
			var pup: CharacterBody3D = ng.puppets[id]
			if not is_instance_valid(pup) or not pup.visible:
				continue
			var d := Vector2(pup.global_position.x - me.x, pup.global_position.z - me.z).length()
			if d < fd:
				fd = d
				fid = id
				fpos = pup.global_position
	var kind := FogFx.COW
	var friend: Node = null
	var stream: AudioStream = _moo
	var ang := randf() * TAU
	var what := "мычание коровы"
	var rel := -1.0
	var real := 0.0
	if fid >= 0:
		if fd < FAR:
			if log_on:
				print("FOGVOICE пропуск: друг ближе ", FAR, " м (", snappedf(fd, 0.1), ")")
			return false
		var list: Array = ng.voice.phrases.get(fid, [])
		if list.is_empty():
			if log_on:
				print("FOGVOICE пропуск: у друга ", fid, " ещё нет запомненных фраз")
			return false
		var ph: PackedFloat32Array = list[randi() % list.size()]
		stream = _make_wav(ph)
		kind = FogFx.PUFF
		real = atan2(fpos.x - me.x, fpos.z - me.z)         # направление на настоящего друга
		ang = real + randf_range(PI * 0.5, PI * 1.5)       # >= 90 градусов в любую сторону
		what = "фраза друга %d (%.1f с)" % [fid, float(ph.size()) / RATE]
	var dist := randf_range(DIST.x, DIST.y)
	var pt := me + Vector3(sin(ang), 0.0, cos(ang)) * dist
	var gy: float = main.terrain.height_at(pt.x, pt.z)
	pt.y = gy + 1.2
	_play(stream, pt)
	main.atmo.fog_fx.show_shadow(Vector3(pt.x, gy, pt.z), kind, 1.5, friend)
	plays += 1
	if fid >= 0:
		rel = rad_to_deg(absf(angle_difference(ang, real)))
	if log_on:
		print("FOGVOICE сыграно: ", what, ", точка ", pt.snapped(Vector3.ONE * 0.1), ", дистанция ", snappedf(dist, 0.1),
			(", друг %d на %.1f м, угол к настоящему другу %.0f град" % [fid, fd, rel]) if fid >= 0 else ", друзей нет")
	return true

func _make_wav(ph: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(ph.size() * 2)
	for i in ph.size():
		data.encode_s16(i * 2, int(clampf(ph[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w

func _play(stream: AudioStream, pt: Vector3) -> void:
	if _player == null or not is_instance_valid(_player):
		_player = AudioStreamPlayer3D.new()
		_player.bus = BUS
		_player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED   # громкость задаём сами
		_player.volume_db = -6.0
		main.add_child(_player)
	_player.stream = stream
	_player.global_position = pt
	_player.play()
