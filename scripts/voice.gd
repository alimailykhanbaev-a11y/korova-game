extends Node
## Голосовой чат по близости (13.12.2026). Создаёт net_game.gd в сетевой игре.
## Микрофон -> 16 кГц моно -> µ-law 8 бит -> куски по 30 мс через Net.send_voice (ненадёжно, канал 1).
## Приём: у каждой куклы свой AudioStreamGenerator на AudioStreamPlayer3D у головы и своя шина «Voice_<id>»
## с эхом/реверберацией. Громче кричишь — дальше слышно; дальше говорящий — больше горного эха.
## Клавиша M — микрофон вкл/выкл. Тест без микрофона: --voicetest (синтез речи, см. tools/voicenet.gd).

const RATE := 16000
const FRAME := 480                 # 30 мс
const GATE := 0.012                # ниже — тишина, не шлём
const HOLD := 0.35                 # после речи ещё столько шлём (хвосты слов)
const PRE := 1100                  # кадров тишины перед началом речи: джиттер-буфер ~70 мс
const MAX_BUF := 3300              # больше ~200 мс в буфере — новое выкидываем (не копим задержку)
const BUS_MIC := "VoiceMic"
const ECHO := false                # эхо выключено (пользователь 13.12.2026: проверит с другом и скажет, вернуть ли). Глухость издалека осталась
const RANGE_QUIET := 40.0          # слышно на таком расстоянии обычную речь
const RANGE_SHOUT := 150.0         # и крик
const NEAR := 2.0                  # ближе — полная громкость

var main: Node3D
var netgame: Node
var mic_on := true
var synth := false                 # проверка: вместо микрофона речеподобный синтез
var synth_amp := 0.0               # его громкость (0 — тишина)
var my_level := 0.0                # моя громкость 0..1 (для значка и рта)
var my_rms := 0.0
var sent := 0                      # проверка: сколько кусков отправлено
var recv := 0                      # и принято
const PH_MIN := 0.4                # фраза короче — не запоминаем
const PH_MAX := 3.0                # длиннее — режем
const PH_KEEP := 12                # сколько фраз на друга
var phrases := {}                  # id -> Array[PackedFloat32Array]: запомненные фразы друзей (только у меня, по сети не шлём)
var friends := {}                  # id -> {player, pb, bus, last, lvl, mouth, seq, rms, db, echo, buf}

var _cap: AudioEffectCapture
var _mic_player: AudioStreamPlayer
var _pos := 0.0
var _sum := 0.0
var _cnt := 0.0
var _frame := PackedFloat32Array()
var _hold := 0.0
var _seq := 0
var _synth_t := 0.0
var _synth_acc := 0.0
var _mu := PackedFloat32Array()
var _icon: Control
var _my_mouth := 0.0

func setup(m: Node3D, ng: Node) -> void:
	main = m
	netgame = ng
	for i in 128:
		_mu.append((pow(256.0, i / 127.0) - 1.0) / 255.0)
	synth = _has_arg("--voicetest") or _has_arg("--fogvoicenet")
	Net.voice_in.connect(_on_voice)
	Net.peer_left.connect(_drop)
	_build_icon()
	if not synth:
		_start_mic()

func _has_arg(pre: String) -> bool:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(pre):
			return true
	return false

# ---------- микрофон ----------
func _start_mic() -> void:
	if AudioServer.get_bus_index(BUS_MIC) < 0:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, BUS_MIC)
		AudioServer.set_bus_mute(i, true)         # себя не слышим
		_cap = AudioEffectCapture.new()
		_cap.buffer_length = 0.2
		AudioServer.add_bus_effect(i, _cap)
	else:
		_cap = AudioServer.get_bus_effect(AudioServer.get_bus_index(BUS_MIC), 0)
	_mic_player = AudioStreamPlayer.new()
	_mic_player.stream = AudioStreamMicrophone.new()
	_mic_player.bus = BUS_MIC
	add_child(_mic_player)
	_mic_player.play()        # на macOS здесь Godot спросит доступ; без доступа просто тишина

func _unhandled_input(e: InputEvent) -> void:
	if preload("res://scripts/keys.gd").hit(e, "mic"):
		mic_on = not mic_on
		_icon.queue_redraw()

func _process(delta: float) -> void:
	if synth:
		_synth(delta)
	elif _cap != null and mic_on:
		_grab()
	elif _cap != null:
		_cap.clear_buffer()
	my_level = move_toward(my_level, 0.0, delta * 3.0)
	_own_mouth()
	_play_friends(delta)
	if _icon != null:
		_icon.set("level", my_level)
		_icon.set("on", mic_on)
		_icon.queue_redraw()

func _grab() -> void:
	var n := _cap.get_frames_available()
	if n <= 0:
		return
	var ratio := AudioServer.get_mix_rate() / RATE
	for v: Vector2 in _cap.get_buffer(n):
		_sum += (v.x + v.y) * 0.5
		_cnt += 1.0
		_pos += 1.0
		if _pos >= ratio:
			_pos -= ratio
			_feed(_sum / _cnt)
			_sum = 0.0
			_cnt = 0.0

## Речеподобный звук для проверки: гласные (гармоники) с «слогами» ~4 Гц.
func _synth(delta: float) -> void:
	_synth_acc += delta * RATE
	while _synth_acc >= 1.0:
		_synth_acc -= 1.0
		_synth_t += 1.0 / RATE
		var f0 := 140.0 + 20.0 * sin(_synth_t * 2.0)
		var ph := _synth_t * f0
		var s := 0.0
		for h in range(1, 7):
			s += sin(TAU * ph * h) / h
		var syl := 0.5 + 0.5 * sin(_synth_t * TAU * 3.5)
		_feed(s * 0.45 * syl * synth_amp * (0.3 + 0.7 * syl))

func _feed(x: float) -> void:
	_frame.append(x)
	if _frame.size() >= FRAME:
		_send(_frame)
		_frame = PackedFloat32Array()

func _send(fr: PackedFloat32Array) -> void:
	var e := 0.0
	for x in fr:
		e += x * x
	var rms := sqrt(e / fr.size())
	my_rms = rms
	var lvl := clampf(sqrt(rms / 0.5), 0.0, 1.0)
	if rms > GATE:
		_hold = HOLD
		my_level = maxf(my_level, lvl)
	else:
		_hold -= float(FRAME) / RATE
	if _hold <= 0.0 or not mic_on:
		return
	var pk := PackedByteArray()
	pk.resize(3 + fr.size())
	_seq = (_seq + 1) & 0xFFFF
	pk[0] = _seq & 255
	pk[1] = _seq >> 8
	pk[2] = int(lvl * 255.0)
	var k := 3
	for x in fr:
		var a := minf(absf(x), 1.0)
		var q := int(log(1.0 + 255.0 * a) / log(256.0) * 127.0 + 0.5)
		pk[k] = q | (128 if x < 0.0 else 0)
		k += 1
	sent += 1
	Net.send_voice(pk)

# ---------- приём ----------
func _on_voice(from: int, pk: PackedByteArray) -> void:
	if pk.size() < 4:
		return
	var f: Dictionary = friends.get(from, {})
	if f.is_empty():
		f = _make_friend(from)
		if f.is_empty():
			return
	var seq := pk[0] | (pk[1] << 8)
	var d := (seq - int(f.seq)) & 0xFFFF
	if int(f.seq) >= 0 and (d == 0 or d > 32768):
		return                                  # старый или повтор
	f.seq = seq
	recv += 1
	var lvl := pk[2] / 255.0
	f.lvl = lvl if lvl > float(f.lvl) else lerpf(float(f.lvl), lvl, 0.04)
	var p: AudioStreamPlayer3D = f.player
	if not p.playing:
		p.play()
		f.pb = p.get_stream_playback()
	var pb: AudioStreamGeneratorPlayback = f.pb
	if pb == null:
		return
	var buffered: int = int(RATE * 0.5) - pb.get_frames_available()
	if buffered > MAX_BUF:
		return                                  # накопилась задержка — выкидываем
	var frames := PackedVector2Array()
	if buffered < 200:                          # речь началась (или буфер иссяк): небольшой запас от рваности сети
		frames.resize(PRE)
	var e := 0.0
	var cur: PackedFloat32Array = f.cur
	for i in range(3, pk.size()):
		var q := pk[i]
		var x: float = _mu[q & 127]
		if q & 128:
			x = -x
		e += x * x
		frames.append(Vector2(x, x))
		cur.append(x)
	f.cur = cur
	if cur.size() >= int(PH_MAX * RATE):
		_end_phrase(from, f)
	f.rms = sqrt(e / maxf(pk.size() - 3, 1))
	f.last = Time.get_ticks_msec() / 1000.0
	pb.push_buffer(frames)

func _make_friend(id: int) -> Dictionary:
	var pup: CharacterBody3D = netgame.puppets.get(id)
	if pup == null or pup.head == null:
		return {}
	var bus := "Voice_%d" % id
	if AudioServer.get_bus_index(bus) < 0:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, bus)
		AudioServer.set_bus_send(i, "Voice" if AudioServer.get_bus_index("Voice") >= 0 else "Master")   # громкость «Голоса друзей»
		var lp := AudioEffectLowPassFilter.new()     # издалека голос глуше (срез высоких)
		lp.cutoff_hz = 8000.0
		lp.resonance = 0.5
		AudioServer.add_bus_effect(i, lp)
		var dl := AudioEffectDelay.new()
		dl.dry = 1.0
		dl.tap1_active = ECHO
		dl.tap1_delay_ms = 380.0
		dl.tap1_level_db = -60.0
		dl.tap2_active = ECHO
		dl.tap2_delay_ms = 760.0
		dl.tap2_level_db = -60.0
		dl.feedback_active = false
		AudioServer.add_bus_effect(i, dl)
		var rv := AudioEffectReverb.new()
		rv.room_size = 0.85
		rv.damping = 0.6
		rv.dry = 1.0
		rv.wet = 0.0
		AudioServer.add_bus_effect(i, rv)
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = RATE
	gen.buffer_length = 0.5
	var p := AudioStreamPlayer3D.new()
	p.stream = gen
	p.bus = bus
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED   # громкость считаем сами (_play_friends)
	p.volume_db = -80.0
	pup.head.add_child(p)
	var f := {"player": p, "pb": null, "bus": bus, "last": 0.0, "lvl": 0.0, "mouth": 0.0, "seq": -1,
		"cur": PackedFloat32Array(), "rms": 0.0, "db": -80.0, "echo": 0.0, "dist": 0.0, "range": RANGE_QUIET}
	friends[id] = f
	return f

## Конец фразы: тишина в приёме. Хвост тишины (HOLD) обрезаем.
func _end_phrase(id: int, f: Dictionary) -> void:
	var cur: PackedFloat32Array = f.cur
	f.cur = PackedFloat32Array()
	var n := cur.size()
	while n > 0 and absf(cur[n - 1]) < 0.01:
		n -= 1
	n = mini(n + int(0.05 * RATE), cur.size())
	if n < int(PH_MIN * RATE):
		return
	var list: Array = phrases.get(id, [])
	list.append(cur.slice(0, n))
	while list.size() > PH_KEEP:
		list.remove_at(0)
	phrases[id] = list
	if OS.is_debug_build() and _has_arg("--fogvoice"):
		print("FOGVOICE фраза друга ", id, " запомнена: ", snappedf(float(n) / RATE, 0.1), " с, всего ", list.size())

## Кто-то из друзей говорит прямо сейчас?
func friend_talking() -> bool:
	var now := Time.get_ticks_msec() / 1000.0
	for id: int in friends:
		if now - float(friends[id].last) < 0.5:
			return true
	return false

func _drop(id: int) -> void:
	phrases.erase(id)
	var f: Dictionary = friends.get(id, {})
	if f.is_empty():
		return
	friends.erase(id)
	if is_instance_valid(f.player):
		f.player.queue_free()
	var i := AudioServer.get_bus_index(f.bus)
	if i >= 0:
		AudioServer.remove_bus(i)

## Громкость, эхо и рот каждого друга.
func _play_friends(_delta: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var me: Vector3 = main.hero.global_position
	for id: int in friends.keys():
		var f: Dictionary = friends[id]
		var pup: CharacterBody3D = netgame.puppets.get(id)
		var p: AudioStreamPlayer3D = f.player
		if pup == null or not is_instance_valid(p):
			continue
		var talking := now - float(f.last) < 0.25
		if not talking and not (f.cur as PackedFloat32Array).is_empty() and now - float(f.last) > 0.15:
			_end_phrase(id, f)
		# рот: по громкости голоса друга
		var want := clampf(sqrt(float(f.rms) / 0.2), 0.0, 1.0) if talking else 0.0
		f.mouth = lerpf(float(f.mouth), want, 0.45)
		pup.head_look.talk(float(f.mouth))
		if not talking and p.playing and now - float(f.last) > 1.5:
			p.stop()
			f.pb = null
			f.lvl = 0.0
		var d := p.global_position.distance_to(me)
		var shout := clampf((float(f.lvl) - 0.25) / 0.5, 0.0, 1.0)
		var rng := lerpf(RANGE_QUIET, RANGE_SHOUT, shout)
		var x := clampf((d - NEAR) / (rng - NEAR), 0.0, 1.0)
		var g := (1.0 - x) * (1.0 - x)
		f.dist = d
		f.range = rng
		f.db = linear_to_db(g) if g > 0.001 else -80.0
		p.volume_db = f.db
		# эхо: чем дальше и чем громче крик — тем сильнее; вблизи сухо
		var echo := clampf((d - 10.0) / 80.0, 0.0, 1.0) * (0.55 + 0.45 * shout)
		f.echo = echo
		var bi := AudioServer.get_bus_index(f.bus)
		if bi >= 0:
			var lp: AudioEffectLowPassFilter = AudioServer.get_bus_effect(bi, 0)
			var dl: AudioEffectDelay = AudioServer.get_bus_effect(bi, 1)
			var rv: AudioEffectReverb = AudioServer.get_bus_effect(bi, 2)
			# эхо — тихий хвост ПОД голосом (dry всегда 1.0): первый отзвук не громче -20 дБ от голоса, второй -26, реверб wet <= 0.12
			lp.cutoff_hz = lerpf(8000.0, 1300.0, clampf((d - 6.0) / 90.0, 0.0, 1.0))
			if not ECHO:
				echo = 0.0
				f.echo = 0.0
			dl.tap1_level_db = lerpf(-60.0, -20.0, sqrt(echo)) if echo > 0.01 else -60.0
			dl.tap2_level_db = lerpf(-60.0, -26.0, sqrt(echo)) if echo > 0.01 else -60.0
			rv.wet = echo * 0.12

## Рот своего героя (его видно от третьего лица).
func _own_mouth() -> void:
	var want := clampf(sqrt(my_rms / 0.2), 0.0, 1.0) if (my_level > 0.05 and mic_on) else 0.0
	_my_mouth = lerpf(_my_mouth, want, 0.45)
	main.hero.head_look.talk(_my_mouth)

# ---------- значок ----------
func _build_icon() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 3
	add_child(layer)
	_icon = Control.new()
	_icon.set_script(preload("res://scripts/hud_mic.gd"))
	layer.add_child(_icon)
