class_name Ambience
extends Node3D
## Фон: тихая музыка (флейта: днём весёлая, ночью спокойная), ветер, птицы, сверчки, сова.
## Звуки делает tools/make_sounds.py, музыку — tools/make_music.py.

const MUSIC_DB := -22.0        # музыка совсем тихая, только чтобы не было пусто

var atmo: Node3D
var listener: Node3D           # вокруг кого звучит природа (камера героя)
var music_day: AudioStreamPlayer      # днём играет music_calm (имя оставлено для старых тестов)
var music_night: AudioStreamPlayer
## Редкая музыка: пауза до следующей мелодии (сек). Для тестов: --musicwait=<сек> сокращает ожидание.
var music_wait := 240.0
var music_gain := 0.0                 # 0…1, плавное появление и затухание
var music_cur: AudioStreamPlayer
var wait_scale := 1.0
var wind: AudioStreamPlayer
var crickets: AudioStreamPlayer
var birds: AudioStreamPlayer3D
var owl: AudioStreamPlayer3D
var bird_t := 3.0
var hum: AudioStreamPlayer
var fog_bus := -1
var owl_t := 30.0
var rng := RandomNumberGenerator.new()
## Йети рядом (0…1, задаёт scripts/yeti.gd): природа и музыка затихают — «слишком тихо, значит, он рядом».
static var hush := 0.0
var hush_k := 0.0

const SND_BIRDS := [
	preload("res://assets/sounds/bird1.ogg"), preload("res://assets/sounds/bird2.ogg"),
	preload("res://assets/sounds/bird3.ogg"), preload("res://assets/sounds/bird4.ogg"),
	preload("res://assets/sounds/bird5.ogg"),
]

func setup(at: Node3D, who: Node3D) -> void:
	atmo = at
	listener = who
	rng.randomize()
	music_day = _once("res://assets/sounds/music_calm.ogg")
	music_night = _once("res://assets/sounds/music_night.ogg")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--musicwait="):
			wait_scale = maxf(a.get_slice("=", 1).to_float(), 1.0) / 240.0
	music_wait = rng.randf_range(180.0, 300.0) * wait_scale
	for m in [music_day, music_night]:
		if AudioServer.get_bus_index("Music") >= 0:
			m.bus = "Music"      # громкость музыки из настроек
	wind = _loop("res://assets/sounds/wind_loop.ogg")
	crickets = _loop("res://assets/sounds/crickets_loop.ogg")
	_make_fog_sound()
	birds = AudioStreamPlayer3D.new()
	birds.unit_size = 12.0
	birds.max_distance = 90.0
	add_child(birds)
	owl = AudioStreamPlayer3D.new()
	owl.stream = preload("res://assets/sounds/owl.ogg")
	owl.unit_size = 16.0
	owl.max_distance = 140.0
	add_child(owl)
	_update(0.0, true)

func _once(path: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = load(path)
	p.volume_db = -80.0
	add_child(p)
	return p

## Музыка заходит редко: ждём, играем один раз целиком, снова тишина 5–10 минут.
func _music_tick(delta: float) -> void:
	if music_cur == null:
		music_wait -= delta
		if music_wait <= 0.0:
			music_cur = music_night if _night_k() > 0.5 else music_day
			music_cur.play()
		music_gain = move_toward(music_gain, 0.0, delta / 4.0)
		return
	if not music_cur.playing:
		music_cur = null
		music_gain = 0.0
		music_wait = rng.randf_range(300.0, 600.0) * wait_scale
		return
	var pos := music_cur.get_playback_position()
	var left := music_cur.stream.get_length() - pos
	music_gain = minf(clampf(pos / 6.0, 0.0, 1.0), clampf(left / 8.0, 0.0, 1.0))

func _loop(path: String) -> AudioStreamPlayer:
	var s: AudioStreamOggVorbis = load(path).duplicate()
	s.loop = true
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.volume_db = -80.0
	add_child(p)
	p.play(rng.randf() * s.get_length())
	return p

func _process(delta: float) -> void:
	_update(delta, false)

func _night_k() -> float:
	# 0 днём, 1 ночью, плавно на закате и рассвете
	var h: float = fmod(atmo.hour, 24.0)
	return clampf(smoothstep(19.5, 21.0, h) + 1.0 - smoothstep(5.0, 6.5, h), 0.0, 1.0)

func _set_vol(p: AudioStreamPlayer, k: float, db: float, delta: float, instant: bool) -> void:
	var target := db + linear_to_db(maxf(k * (1.0 - 0.92 * hush_k), 0.0001))
	p.volume_db = target if instant else move_toward(p.volume_db, target, delta * 12.0)

func _update(delta: float, instant: bool) -> void:
	if listener == null:
		return
	var nk := _night_k()
	hush_k = move_toward(hush_k, hush, delta * 0.35)     # затихает медленно, за несколько секунд
	var y := listener.global_position.y
	var storm: float = atmo.level
	var high := smoothstep(250.0, 650.0, y)          # чем выше, тем сильнее ветер и тише лес
	_music_tick(delta)
	_set_vol(music_day, music_gain if music_cur == music_day else 0.0, MUSIC_DB, delta, instant)
	_set_vol(music_night, music_gain if music_cur == music_night else 0.0, MUSIC_DB + 2.0, delta, instant)
	var fk: float = atmo.fog_k
	_set_vol(wind, (0.25 + 0.75 * maxf(storm, high)) * lerpf(1.0, 0.25, fk), -14.0, delta, instant)   # в тумане ветер −12 дБ
	_set_vol(hum, fk, -28.0, delta, instant)
	if fog_bus >= 0:
		(AudioServer.get_bus_effect(fog_bus, 0) as AudioEffectLowPassFilter).cutoff_hz = lerpf(20000.0, 1200.0, fk)
	_set_vol(crickets, nk * (1.0 - high) * (1.0 - storm), -26.0, delta, instant)

	var lp := listener.global_position
	# птицы днём, внизу, когда нет метели
	bird_t -= delta
	if bird_t <= 0.0:
		bird_t = rng.randf_range(3.0, 11.0)
		var chance := (1.0 - nk) * (1.0 - high) * (1.0 - storm) * (1.0 - smoothstep(0.1, 0.5, atmo.fog_k))   # в тумане птиц нет
		if rng.randf() < chance * (1.0 - hush_k):
			birds.stream = SND_BIRDS[rng.randi() % SND_BIRDS.size()]
			birds.pitch_scale = rng.randf_range(0.9, 1.15)
			birds.volume_db = rng.randf_range(-16.0, -9.0)
			birds.global_position = lp + _around(14.0, 35.0, 5.0)
			birds.play()
	# сова ночью, изредка
	owl_t -= delta
	if owl_t <= 0.0:
		owl_t = rng.randf_range(35.0, 90.0)
		if nk > 0.8 and high < 0.6 and storm < 0.5 and hush_k < 0.3:
			owl.volume_db = rng.randf_range(-14.0, -8.0)
			owl.global_position = lp + _around(30.0, 60.0, 10.0)
			owl.play()

func _around(r0: float, r1: float, up: float) -> Vector3:
	var a := rng.randf() * TAU
	var r := rng.randf_range(r0, r1)
	return Vector3(cos(a) * r, up, sin(a) * r)

## Туман: ветер идёт через свою шину с фильтром, плюс низкий гул 55–70 Гц (4 с по кругу, без шва).
func _make_fog_sound() -> void:
	if AudioServer.get_bus_index("FogWind") < 0:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, "FogWind")
		AudioServer.set_bus_send(i, "Sfx" if AudioServer.get_bus_index("Sfx") >= 0 else "Master")
		AudioServer.add_bus_effect(i, AudioEffectLowPassFilter.new())
	fog_bus = AudioServer.get_bus_index("FogWind")
	wind.bus = "FogWind"
	var rate := 22050
	var n := rate * 4
	var data := PackedByteArray()
	data.resize(n * 2)
	for k in n:
		var t := float(k) / rate
		var v := 0.5 * sin(TAU * 55.0 * t) + 0.35 * sin(TAU * 62.5 * t) + 0.25 * sin(TAU * 70.0 * t)
		v *= 0.75 + 0.25 * sin(TAU * 0.5 * t)
		data.encode_s16(k * 2, int(clampf(v, -1.0, 1.0) * 14000.0))
	var st := AudioStreamWAV.new()
	st.format = AudioStreamWAV.FORMAT_16_BITS
	st.mix_rate = rate
	st.data = data
	st.loop_mode = AudioStreamWAV.LOOP_FORWARD
	st.loop_end = n
	hum = AudioStreamPlayer.new()
	hum.stream = st
	hum.volume_db = -80.0
	add_child(hum)
	hum.play()
