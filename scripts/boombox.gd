extends RefCounted
## Бумбокс (20.12.2026): модель из Blender (assets/models/boombox/Boombox.glb, скрипт ~/Desktop/Blender-бумбокс/make_boombox.py)
## и музыка. Перед — +Z, низ в нуле, ручка вдоль X; пустышка Grip — середина ручки (точка хвата).
## Играет первый звуковой файл из res://assets/music/boombox/ (.ogg/.mp3/.wav) на повторе, пусто — мелодия радио с крыльца.
## У всех игроков песня идёт «с одного места»: позиция = системное время по модулю длины песни.

const GLB := "res://assets/models/boombox/Boombox.glb"
const DIR := "res://assets/music/boombox/"
const FALLBACK := "res://assets/sounds/music_radio.ogg"
const WIDTH := 0.56            # ширина модели в Blender, м
const GRIP_Y := 0.4195         # высота середины ручки в модели (пустышка Grip), м
const BPM := 126.0             # для покачивания динамиков (примерно)
const HEAR := 22.0             # дальше не слышно (как радио на крыльце, cabin.gd)

static var _song_path := ""         # (ресурсы в статических переменных не держим — иначе утечки при выходе)

## Вся модель одним мешем (несколько поверхностей), размер s — ширина в метрах, w — толщина контура.
static func make(s: float, w: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _build(s / WIDTH, w)      # зовут редко: loot.gd и hero.gd держат готовую модель у себя
	return mi

## Где ручка (точка хвата) у модели ширины s.
static func grip(s: float) -> Vector3:
	return Vector3(0, GRIP_Y * s / WIDTH, 0)

## Антенна в модели клонится к ручке и в руке проходила сквозь кулак — отгибаем её наружу (20.12.2026).
const ANT_ROOT := Vector3(0.23, 0.27, -0.05)
const ANT_TURN := Basis(Vector3(0, 0, 1), -0.7)
static func _antenna(v: Vector3) -> bool:
	return v.z < -0.03 and v.y > 0.26 and v.x > 0.06

static func _build(k: float, w: float) -> ArrayMesh:
	var out := ArrayMesh.new()
	var ps: PackedScene = load(GLB)
	if ps == null:
		return out
	var root := ps.instantiate()
	var list: Array = root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		list.append(root)
	for mi: MeshInstance3D in list:
		var xf := Transform3D()
		var n: Node = mi
		while n != null and n != root:
			if n is Node3D:
				xf = (n as Node3D).transform * xf
			n = n.get_parent()
		for si in mi.mesh.get_surface_count():
			var arr: Array = mi.mesh.surface_get_arrays(si)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] if arr[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
			var src_m: Material = mi.get_active_material(si)
			var silver := src_m != null and src_m.resource_name == "Silver"
			for i in vs.size():
				var v := xf * vs[i]
				if silver and _antenna(v):
					v = ANT_ROOT + ANT_TURN * (v - ANT_ROOT)
					if i < ns.size():
						ns[i] = ANT_TURN * ns[i]
				vs[i] = v * k
			for i in ns.size():
				ns[i] = (xf.basis * ns[i]).normalized()
			arr[Mesh.ARRAY_VERTEX] = vs
			if not ns.is_empty():
				arr[Mesh.ARRAY_NORMAL] = ns
			arr[Mesh.ARRAY_TANGENT] = null
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			var src: Material = mi.get_active_material(si)
			var m: StandardMaterial3D = (src.duplicate() as StandardMaterial3D) if src is StandardMaterial3D else StandardMaterial3D.new()
			# как остальные вещи: мягкий ободок света и тёмный контур (scripts/items_look.gd)
			m.rim_enabled = true
			m.rim = 0.3
			m.rim_tint = 0.6
			if w > 0.0:
				m.next_pass = preload("res://scripts/items_look.gd").outline(w)
			out.surface_set_material(out.get_surface_count() - 1, m)
	root.free()
	return out

# ---------- музыка ----------
## Первый звуковой файл из папки (в собранной игре файлы лежат как .import/.remap — их имена тоже понимаем).
static func song() -> AudioStream:
	if _song_path != "":
		return load(_song_path)
	var names := []
	for f: String in DirAccess.get_files_at(DIR):
		var nm := f.trim_suffix(".import").trim_suffix(".remap")
		if nm.get_extension().to_lower() in ["ogg", "mp3", "wav"] and nm not in names:
			names.append(nm)
	names.sort()
	_song_path = FALLBACK
	for nm: String in names:
		var s: AudioStream = load(DIR + nm)
		if s != null and s.get_length() > 1.0:
			_song_path = DIR + nm
			break
	return load(_song_path)

## Звук из бумбокса: 3D, шина Music, слышно всем рядом.
static func player() -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.name = "Music"
	p.stream = song()
	p.bus = &"Music"
	p.unit_size = 2.5
	p.max_distance = HEAR
	p.volume_db = -6.0
	p.attenuation_filter_cutoff_hz = 9000.0
	p.position = Vector3(0, 0.13, 0)
	p.finished.connect(func() -> void:
		if p.has_meta("on") and p.get_meta("on"):
			p.play(0.0))
	p.add_child(_notes())
	return p

## Нотки над играющим бумбоксом (20.12.2026): 1–2 в секунду, всплывают на ~0.4 м и тают. Видно только вблизи.
const NOTE_COL := Color(1.0, 0.827, 0.42)       # #FFD36B
const NOTES_SEE := HEAR         # нотки видно там же, где слышно
static func _notes() -> GPUParticles3D:
	var g := GPUParticles3D.new()
	g.name = "Notes"
	g.amount = 3
	g.lifetime = 1.8
	g.emitting = false
	g.randomness = 0.5
	g.position = Vector3(0, 0.25, 0)
	g.visibility_aabb = AABB(Vector3(-1, -0.5, -1), Vector3(2, 2, 2))
	g.visibility_range_end = NOTES_SEE
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 25.0
	pm.initial_velocity_min = 0.18
	pm.initial_velocity_max = 0.26
	pm.gravity = Vector3.ZERO
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.14, 0.03, 0.05)
	pm.angle_min = -18.0
	pm.angle_max = 18.0
	pm.scale_min = 0.8
	pm.scale_max = 1.15
	var ramp := Gradient.new()
	ramp.set_color(0, Color(NOTE_COL, 0.0))
	ramp.set_color(1, Color(NOTE_COL, 0.0))
	ramp.add_point(0.15, NOTE_COL)
	ramp.add_point(0.7, NOTE_COL)
	var gt := GradientTexture1D.new()
	gt.gradient = ramp
	pm.color_ramp = gt
	g.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.09, 0.09)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _note_tex()
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	q.material = m
	g.draw_pass_1 = q
	return g

## Картинка нотки: белая с тёмным контуром (цвет даёт частица).
static func _note_tex() -> ImageTexture:
	const N := 48
	var img := Image.create(N, N, true, Image.FORMAT_RGBA8)
	for y in N:
		for x in N:
			var px := Vector2(x + 0.5, y + 0.5)
			# головка — наклонный овал, палочка вверх, флажок вправо
			var hp := (px - Vector2(17, 36)).rotated(0.45) / Vector2(10.0, 7.0)
			var head := hp.length() - 1.0
			var stem := maxf(absf(px.x - 25.5) - 2.0, maxf(7.0 - px.y, px.y - 36.0)) / 7.0
			var fl := px - Vector2(25.5, 7.0)
			var flag := maxf(absf(fl.y - fl.x * 0.55 - 4.0) - 3.5, maxf(-fl.x, fl.x - 12.0)) / 7.0
			var dd := minf(head, minf(stem, flag)) * 7.0      # ~ в пикселях
			var c := Color(0, 0, 0, 0)
			if dd < 0.0:
				c = Color(1, 1, 1, 1)
			elif dd < 2.5:
				c = Color(0.38, 0.24, 0.08, 1.0)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

## С какого места песни сейчас играют все бумбоксы.
static func now_pos() -> float:
	var s := song()
	var l: float = s.get_length() if s != null else 0.0
	return fmod(Time.get_unix_time_from_system(), l) if l > 1.0 else 0.0

## Включить/выключить. Возвращает «пульс» в такт (0…1) для покачивания.
static func drive(p: AudioStreamPlayer3D, on: bool) -> float:
	if p == null:
		return 0.0
	p.set_meta("on", on)
	var nt := p.get_node_or_null("Notes") as GPUParticles3D
	if nt != null and nt.emitting != on:
		nt.emitting = on
	if on and not p.playing and p.stream != null:
		p.play(now_pos())
	elif not on and p.playing:
		p.stop()
	if not on:
		return 0.0
	var b := fmod(p.get_playback_position() * BPM / 60.0, 1.0)
	return exp(-b * 7.0)
