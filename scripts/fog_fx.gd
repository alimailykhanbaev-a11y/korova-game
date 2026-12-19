extends Node3D
## Картинка тумана (сам туман считает atmosphere.gd): клочья у земли, ореол жаровни, виньетка,
## гашение ников дальше 8 м и «тени» для ложного голоса (show_shadow).
## Для ложного голоса: atmo.fog_k (0..1, >0.5 густой), сигнал atmo.fog_thick_changed(on),
## atmo.fog_fx.show_shadow(точка_мира, FogFx.PUFF или FogFx.COW) — силуэт настоящей модели (scripts/fog_silhouette.gd) на 1,5 с, ближе 19 м растворяется.

const PUFF := 0
const COW := 1
const Silh := preload("res://scripts/fog_silhouette.gd")
const COW_TURN := 0.9        # на сколько радиан корова поворачивает голову
const WISPS := 10
const NAME_SEE := 6.0          # в густом тумане ники дальше этого скрыты

var atmo: Node3D
var terrain: Node3D
var brazier: Node3D
var cam: Camera3D
var wisps: Array = []          # {mi, vel, yo}
var wisp_mat: StandardMaterial3D
var halo: MeshInstance3D
var halo_mat: StandardMaterial3D
var vig_mat: ShaderMaterial
var vig: ColorRect
var shadows: Array = []        # {mi, back, t, dur, kind}
var _tex_clump: ImageTexture
var _soft: ImageTexture
var _rng := RandomNumberGenerator.new()
var _idle := false

func setup(tr: Node3D, brz: Node3D) -> void:
	terrain = tr
	brazier = brz

func _ready() -> void:
	_rng.randomize()
	_soft = _make_soft()
	_tex_clump = _make_blob(0)
	# клочья
	wisp_mat = StandardMaterial3D.new()
	wisp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wisp_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wisp_mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	wisp_mat.disable_fog = true
	wisp_mat.albedo_texture = _make_wisp()
	wisp_mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	wisp_mat.distance_fade_min_distance = 4.5
	wisp_mat.distance_fade_max_distance = 2.5
	var q := QuadMesh.new()
	q.size = Vector2(4.0, 1.2)
	q.material = wisp_mat
	for i in WISPS:
		var mi := MeshInstance3D.new()
		mi.mesh = q
		mi.top_level = true
		mi.visible = false
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		wisps.append({"mi": mi, "vel": Vector3.ZERO, "yo": 0.5, "fresh": true})
	# ореол жаровни
	halo_mat = StandardMaterial3D.new()
	halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	halo_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	halo_mat.disable_fog = true
	halo_mat.albedo_texture = _soft
	halo_mat.albedo_color = Color(1.0, 0.6, 0.29, 0.0)
	halo = MeshInstance3D.new()
	var hq := QuadMesh.new()
	hq.size = Vector2(3.5, 3.5)
	hq.material = halo_mat
	halo.mesh = hq
	halo.top_level = true
	halo.visible = false
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(halo)
	# лёгкая виньетка цветом тумана
	var cl := CanvasLayer.new()
	cl.layer = -1
	add_child(cl)
	vig = ColorRect.new()
	vig.set_anchors_preset(Control.PRESET_FULL_RECT)
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = "shader_type canvas_item;\nuniform vec4 tint : source_color = vec4(0.7, 0.8, 0.83, 1.0);\nuniform float amount = 0.0;\nvoid fragment() {\n\tfloat d = length(UV - vec2(0.5)) * 1.414;\n\tCOLOR = vec4(tint.rgb, smoothstep(0.4, 1.0, d) * amount);\n}\n"
	vig_mat = ShaderMaterial.new()
	vig_mat.shader = sh
	vig.material = vig_mat
	vig.visible = false
	cl.add_child(vig)

func _make_soft() -> ImageTexture:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var d := Vector2(x - 31.5, y - 31.5).length() / 31.5
			img.set_pixel(x, y, Color(1, 1, 1, clampf(1.0 - d, 0.0, 1.0) ** 2.0))
	return ImageTexture.create_from_image(img)

## Мягкий клочок 4×1,2 м: вытянутое облако с шумом, края плавно в ноль.
func _make_wisp() -> ImageTexture:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.035
	n.seed = 77
	var img := Image.create(128, 40, false, Image.FORMAT_RGBA8)
	for y in 40:
		for x in 128:
			var e := Vector2((x - 63.5) / 63.5, (y - 19.5) / 19.5).length()
			var a := clampf(1.0 - e, 0.0, 1.0)
			a = a * a * (3.0 - 2.0 * a)
			a *= clampf(0.55 + 0.7 * n.get_noise_2d(x, y * 1.8), 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)

## Размытая «тень»: 0 — просто клочок, 1 — пухлик (голова и тело стоя), 2 — корова (длинное тело, голова, ноги).
func _make_blob(kind: int) -> ImageTexture:
	var W := 64 if kind != 2 else 96
	var H := 80 if kind != 2 else 64
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	for y in H:
		for x in W:
			var u := (x + 0.5) / W - 0.5       # -0.5..0.5
			var v := 0.5 - (y + 0.5) / H       # вниз -0.5, вверх 0.5
			var f := 0.0
			match kind:
				0:
					f = 1.0 - Vector2(u * 1.6, v * 2.2).length() * 1.6
				1:
					f = maxf(1.0 - Vector2(u * 3.0, (v + 0.12) * 1.45).length() * 1.7,
						1.0 - Vector2(u * 3.4, (v - 0.27) * 3.4).length() * 1.9)
				2:
					# корова одним пятном (кадр 2.1×1.4 м): тело низом на 0.55 м, 4 ноги 0.18 м, голова спереди на 0.9 м
					var X := u * 2.1
					var Y := (v + 0.5) * 1.4
					var body := 1.0 - Vector2((X + 0.05) / 0.78, (Y - 0.86) / 0.33).length()
					var head := 1.0 - Vector2((X - 0.74) / 0.26, (Y - 0.95) / 0.22).length()
					var legs := -1.0
					for lx: float in [-0.6, -0.36, 0.3, 0.54]:
						var dy := maxf(0.0, maxf(Y - 0.8, 0.06 - Y))
						legs = maxf(legs, 1.0 - Vector2(absf(X - lx) / 0.11, dy / 0.11).length())
					f = minf(1.0, maxf(body * 2.4, maxf(head * 2.4, legs * 1.3))) * 0.8
			img.set_pixel(x, y, Color(1, 1, 1, clampf(f * 1.5, 0.0, 1.0) ** 1.2))
	return ImageTexture.create_from_image(img)

func _ground(x: float, z: float) -> float:
	if terrain != null and terrain.ready_at(x, z):
		return terrain.height_at(x, z)
	return cam.global_position.y - 1.6

func _spawn_wisp(w: Dictionary, far_edge: bool) -> void:
	var a := _rng.randf() * TAU
	var r := _rng.randf_range(17.0, 20.0) if far_edge else _rng.randf_range(6.0, 18.0)
	var c := cam.global_position
	var x := c.x + cos(a) * r
	var z := c.z + sin(a) * r
	w.yo = _rng.randf_range(0.2, 1.5)
	# ползёт вниз по склону
	var gx := _ground(x + 2.0, z) - _ground(x - 2.0, z)
	var gz := _ground(x, z + 2.0) - _ground(x, z - 2.0)
	var down := Vector3(-gx, 0, -gz)
	down = down.normalized() if down.length() > 0.05 else Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)).normalized()
	w.vel = down * 0.3
	var mi: MeshInstance3D = w.mi
	mi.global_position = Vector3(x, _ground(x, z) + w.yo, z)
	mi.rotation = Vector3.ZERO
	w.fresh = false

func _process(delta: float) -> void:
	cam = atmo.follow as Camera3D if is_instance_valid(atmo.follow) else null
	if cam == null:
		return
	var gk: float = atmo.ground_k
	var fk: float = atmo.fog_k
	var fc: Color = atmo.env.fog_light_color
	if gk < 0.001 and fk < 0.001 and shadows.is_empty():
		if not _idle:       # тумана нет: всё прячем один раз и ничего не считаем
			_idle = true
			for w in wisps:
				w.mi.visible = false
			halo.visible = false
			vig.visible = false
			for n in get_tree().get_nodes_in_group("nametag"):
				if n is Label3D:
					n.modulate.a = 1.0
					n.outline_modulate.a = 1.0
					n.visible = true
			if brazier != null and brazier.light != null:
				brazier.light.light_volumetric_fog_energy = 1.0
		return
	_idle = false
	# клочья
	var want := ceili(WISPS * gk)
	wisp_mat.albedo_color = Color(minf(fc.r * 1.25, 1.0), minf(fc.g * 1.25, 1.0), minf(fc.b * 1.25, 1.0), 0.35 * minf(1.0, gk * 1.5))
	var cp := cam.global_position
	for i in WISPS:
		var w: Dictionary = wisps[i]
		var mi: MeshInstance3D = w.mi
		var on := i < want
		if mi.visible != on:
			mi.visible = on
			if on:
				_spawn_wisp(w, false)
		if not on:
			continue
		var p: Vector3 = mi.global_position + (w.vel as Vector3) * delta
		var dx: float = p.x - cp.x
		var dz: float = p.z - cp.z
		if dx * dx + dz * dz > 21.0 * 21.0 or w.fresh:
			_spawn_wisp(w, true)
			continue
		p.y = _ground(p.x, p.z) + w.yo
		mi.global_position = p
		mi.transparency = 1.0 - (1.0 - smoothstep(10.0, 18.0, sqrt(dx * dx + dz * dz)))
	# ореол жаровни
	var lit: bool = brazier != null and brazier.lit and gk > 0.02
	halo.visible = lit
	if lit:
		halo.global_position = brazier.fire_pos() + Vector3(0, 0.1, 0)
		var fl := 1.0 + 0.08 * sin(Time.get_ticks_msec() * 0.011)
		halo_mat.albedo_color.a = 0.4 * clampf(gk * 1.4, 0.0, 1.0) * fl
	if brazier != null and brazier.light != null:
		brazier.light.light_volumetric_fog_energy = lerpf(1.0, 2.0, fk)
	# виньетка
	vig.visible = fk > 0.01
	if vig.visible:
		vig_mat.set_shader_parameter("tint", fc)
		vig_mat.set_shader_parameter("amount", 0.15 * fk)
	# ники дальше 8 м в густом тумане гаснут
	var hide := smoothstep(0.3, 0.6, fk)
	for n in get_tree().get_nodes_in_group("nametag"):
		var l := n as Label3D
		if l == null:
			continue
		var a := 1.0 - hide * smoothstep(NAME_SEE - 0.5, NAME_SEE + 1.0, cp.distance_to(l.global_position))
		l.modulate.a = a
		l.outline_modulate.a = a
		l.visible = a > 0.02
	_tick_shadows(delta, cp, fc)

## Силуэт из настоящей модели в клочке тумана в точке мира (на 1,5 с). Ближе 19 м растворяется. Только в густом тумане.
## kind: PUFF (наш герой; friend — герой-друг, тогда в его куртке и шапке) или COW (корова). Возвращает узел или null.
## keep_close=true — только для теста: не растворять вблизи.
func show_shadow(pos: Vector3, kind := PUFF, dur := 1.5, friend: Node = null, keep_close := false) -> Node3D:
	if atmo.fog_k < 0.5:
		return null
	var back := MeshInstance3D.new()      # сгусток тумана позади
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	bm.disable_fog = true
	bm.albedo_texture = _tex_clump
	bm.albedo_color = Color(0, 0, 0, 0)
	var bq := QuadMesh.new()
	bq.size = Vector2(3.4, 2.4)
	bq.material = bm
	back.mesh = bq
	back.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(back)
	# плоский цвет силуэта и мягкая кромка: вторая копия чуть толще и прозрачнее
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS     # только передняя поверхность — без просвечивания слоёв
	m.disable_fog = true
	m.albedo_color = Color(0, 0, 0, 0)
	var hm := m.duplicate() as StandardMaterial3D
	hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hm.cull_mode = BaseMaterial3D.CULL_FRONT                               # мягкая кромка только по контуру
	hm.grow = true
	hm.grow_amount = 0.045 if kind == PUFF else 0.07
	if kind == PUFF:
		m.next_pass = hm          # у коровы кромка даёт сетку граней — без неё
	var info := {}
	if kind == PUFF:
		var jk := 0
		var hk := 1       # без друга — в шапке-бини
		if friend != null and is_instance_valid(friend):
			jk = int(friend.get("jacket_kind"))
			hk = int(friend.get("hat_kind"))
		info = Silh.build_hero(jk, hk, m)
	else:
		info = Silh.build_cow(m)
		hm.grow_amount = 0.05 / float(info.unit)      # у коровы единицы меша мелкие: иначе кромка раздувается в «осколки»
	var mi: Node3D = info.root
	add_child(mi)
	var gy := _ground(pos.x, pos.z)
	mi.global_position = Vector3(pos.x, gy, pos.z)
	back.global_position = mi.global_position + Vector3(0, 0.6, 0)
	shadows.append({"mi": mi, "back": back, "m": m, "hm": hm, "t": 0.0, "dur": dur, "kind": kind, "info": info, "keep": keep_close})
	return mi

func _tick_shadows(delta: float, cp: Vector3, fc: Color) -> void:
	for i in range(shadows.size() - 1, -1, -1):
		var s: Dictionary = shadows[i]
		s.t += delta
		var mi: Node3D = s.mi
		var back: MeshInstance3D = s.back
		var d := Vector2(mi.global_position.x - cp.x, mi.global_position.z - cp.z).length()
		if s.t >= s.dur or (d < 18.5 and not s.keep):
			mi.queue_free()
			back.queue_free()
			shadows.remove_at(i)
			continue
		var k := minf(s.t / 0.4, 1.0) * minf((s.dur - s.t) / 0.4, 1.0)
		if not s.keep:
			k *= smoothstep(19.0, 21.5, d)
		# лицом к игроку (друг — вполоборота), корова боком
		var yaw := atan2(cp.x - mi.global_position.x, cp.z - mi.global_position.z)
		var life: float = s.t
		if s.kind == PUFF:
			mi.rotation = Vector3(0, yaw + PI + 0.5 + 0.03 * sin(life * 1.3), 0.012 * sin(life * 1.1))
			mi.scale = Vector3(1, 1.0 + 0.012 * sin(life * 2.2), 1)
		else:
			mi.rotation = Vector3(0, yaw + PI * 0.5, 0)
			_cow_head(s.info, clampf(life / 1.5, 0.0, 1.0))
		(s.m as StandardMaterial3D).albedo_color = Color(fc.r * 0.45, fc.g * 0.45, fc.b * 0.45, 0.55 * k)
		(s.hm as StandardMaterial3D).albedo_color = Color(fc.r * 0.45, fc.g * 0.45, fc.b * 0.45, 0.22 * k)
		(back.mesh as QuadMesh).material.albedo_color = Color(fc.r * 1.1, fc.g * 1.1, fc.b * 1.1, 0.3 * k)

## Корова медленно поворачивает голову к игроку (u: 0..1 за время жизни).
func _cow_head(info: Dictionary, u: float) -> void:
	var skel: Skeleton3D = info.skel
	var e := smoothstep(0.0, 1.0, u)
	for nm in ["Neck1", "Neck2", "Head"]:
		var bi: int = info.bones[nm]
		if bi < 0:
			continue
		var rest := skel.get_bone_rest(bi).basis.get_rotation_quaternion()
		skel.set_bone_pose_rotation(bi, rest * Quaternion(Vector3.FORWARD, COW_TURN * e / 3.0))

