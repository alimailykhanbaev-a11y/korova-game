extends Node
## Сетевая проверка голоса (13.12.2026). Микрофон заменён синтезом речи (voice.gd synth).
## Друг (--join) «говорит» по приказу хоста; хост (--host) встаёт на 3/15/40/80 м и меряет: уровень на шине друга,
## громкость/эхо/рот, тихий и громкий голос. Запуск: INTRO_SKIP=1 … -- --host --autostart=2 --seed=5 --voicetest
## и --join=127.0.0.1:24680 --voicetest
var main: Node3D
const SP := "/private/tmp/claude-501/s/237723692922/scratchpad/"

func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout

func _ready() -> void:
	while main.hero == null or main.hero.in_scene or not main.hero.controls_enabled or get_tree().root.has_node("LoadScreen"):
		await wait(0.3)
	await wait(3.0)
	var v: Node = main.netgame.voice
	if v == null:
		print("VOICE нет голоса (voice == null)")
		get_tree().quit()
		return
	if not Net.is_host:
		await _friend(v)
	else:
		await _listener(v)

func _friend(v: Node) -> void:
	Net.event_in.connect(func(_from: int, kind: String, d: Variant) -> void:
		if kind == "vt":
			print("VOICE друг: приказ громкость ", d, " synth=", v.synth)
			v.synth_amp = float(d)
		elif kind == "vt_end":
			print("VOICE друг: отправлено кусков ", v.sent)
			get_tree().quit())
	var mx := 0.0
	var rms := 0.0
	for i in 2000:
		if i < 100 and i % 10 == 0 and v.synth_amp == 0.0:
			Net.send_event("vt_ready", 0, 1)
		await wait(0.1)
		mx = maxf(mx, v.main.hero.head_look.talk_v)
		rms = maxf(rms, v.my_rms)
		if i % 100 == 99:
			print("VOICE друг: мой рот max ", snappedf(mx, 0.01), ", мой rms max ", snappedf(rms, 0.001), ", отправлено ", v.sent)
			mx = 0.0
			rms = 0.0

func _listener(v: Node) -> void:
	var ng: Node = main.netgame
	var id: int = ng.puppets.keys()[0]
	var pup: CharacterBody3D = ng.puppets[id]
	var h: CharacterBody3D = main.hero
	var ready := [false]
	Net.event_in.connect(func(_from: int, kind: String, _d: Variant) -> void:
		if kind == "vt_ready":
			ready[0] = true)
	while not ready[0]:
		await wait(0.2)
	await wait(2.0)
	var base := pup.global_position
	print("VOICE друг найден, id ", id, ", кукла у ", base.snapped(Vector3.ONE * 0.1))
	var rows := []
	for d in [3.0, 15.0, 40.0, 80.0]:
		for loud in [false, true]:
			var amp := 1.6 if loud else 0.15
			var pos := base + Vector3(d, 0, 0)
			pos.y = main.terrain.height_at(pos.x, pos.z) + 1.0
			h.global_position = pos
			h.velocity = Vector3.ZERO
			Net.send_event("vt", amp, id)
			await wait(1.0)
			var peak := -120.0
			var mouth := 0.0
			var f: Dictionary = v.friends.get(id, {})
			for i in 20:
				h.global_position = pos
				h.velocity = Vector3.ZERO
				await wait(0.1)
				var bi := AudioServer.get_bus_index("Voice_%d" % id)
				if bi >= 0:
					peak = maxf(peak, AudioServer.get_bus_peak_volume_left_db(bi, 0))
				mouth = maxf(mouth, pup.head_look.talk_v)
			f = v.friends.get(id, {})
			var bi2 := AudioServer.get_bus_index("Voice_%d" % id)
			var lp: AudioEffectLowPassFilter = AudioServer.get_bus_effect(bi2, 0)
			var dl: AudioEffectDelay = AudioServer.get_bus_effect(bi2, 1)
			var rv: AudioEffectReverb = AudioServer.get_bus_effect(bi2, 2)
			print("VOICE d=", d, " ", "КРИК " if loud else "тихо ", "дист ", snappedf(f.get("dist", 0.0), 0.1), " дальность ", snappedf(f.get("range", 0.0), 1.0),
				" громк.пакета ", snappedf(f.get("lvl", 0.0), 0.01), " vol_db ", snappedf(f.get("db", 0.0), 0.1), " пик шины дБ ", snappedf(peak, 0.1),
				" эхо ", snappedf(f.get("echo", 0.0), 0.01), " tap1 дБ ", snappedf(dl.tap1_level_db, 0.1), " dry ", dl.dry, "/", rv.dry, " reverb wet ", snappedf(rv.wet, 0.001), " tap2 дБ ", snappedf(dl.tap2_level_db, 0.1), " срез Гц ", snappedf(lp.cutoff_hz, 1.0), " эхо тише голоса на дБ ", snappedf(-dl.tap1_level_db, 0.1),
				" рот max ", snappedf(mouth, 0.01), " принято ", v.recv)
	# тишина: рот закрыт
	Net.send_event("vt", 0.0, id)
	await wait(2.5)
	print("VOICE тишина: рот куклы ", snappedf(pup.head_look.talk_v, 0.01), " (талк-декаль видна: ", pup.head_look.mouths["talk"].visible, ")")
	# крупный снимок с открытым ртом
	var fwd: Vector3 = -pup.head.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var pos2: Vector3 = pup.global_position + fwd * 1.0
	pos2.y = main.terrain.height_at(pos2.x, pos2.z) + 0.5
	var to: Vector3 = pup.global_position - pos2
	h.global_position = pos2
	h.velocity = Vector3.ZERO
	h.auto_yaw = atan2(-to.x, -to.z)
	h.cam_yaw = h.auto_yaw
	h.cam_pitch = 0.0
	Net.send_event("vt", 1.6, id)
	var shot := false
	for i in 40:
		h.global_position = pos2
		h.velocity = Vector3.ZERO
		await wait(0.1)
		if not shot and i > 12 and pup.head_look.talk_v > 0.6:
			shot = true
			await RenderingServer.frame_post_draw
			main.get_viewport().get_texture().get_image().save_png(SP + "voice_mouth.png")
			print("VOICE снимок: рот ", snappedf(pup.head_look.talk_v, 0.01))
	print("VOICE снимок сделан: ", shot, "; принято ", v.recv)
	Net.send_event("vt_end", 0, id)
	await wait(1.0)
	get_tree().quit()
