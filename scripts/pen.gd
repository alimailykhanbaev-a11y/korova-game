extends Node3D
## Загон у избушки: невысокая ограда из жердей и калитка на петле (в стиле избушки). Постоянная часть лагеря.
## Калитка: gate_angle 0 — закрыта, OPEN — распахнута наружу. После заставки новой игры стоит открытой, загон пуст.
## Ставится из main.gd рядом с избушкой; деревья и трава здесь не растут (terrain.PEN).
const Cabin := preload("res://scripts/cabin.gd")
const SX := 7.0                 # ширина (вдоль X)
const SZ := 6.5                 # глубина (вдоль Z); калитка в южной стене (z = -SZ/2, к деревне)
const GATE_W := 1.9
const OPEN := 1.7               # на сколько повёрнута открытая калитка (рад)
const POST_H := 1.45
const RAILS := [0.55, 1.05]

var terrain: Node
var gate: Node3D                # петля калитки (поворачивается)
var gate_snd: AudioStreamPlayer3D

func y_at(x: float, z: float) -> float:
	return terrain.height_at(position.x + x, position.z + z) - position.y

func setup(t: Node, open := true) -> void:
	terrain = t
	position.y = terrain.height_at(position.x, position.z)
	var cb := Cabin.new()
	cb.rng.seed = 4242
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body := StaticBody3D.new()
	body.set_meta("wood", true)
	add_child(body)
	var hx := SX * 0.5
	var hz := SZ * 0.5
	var gx := GATE_W * 0.5
	# столбы по углам, у калитки и через ~2.3 м
	var posts: Array[Vector2] = []
	for x in [-hx, hx]:
		for z in [-hz, hz]:
			posts.append(Vector2(x, z))
	posts.append_array([Vector2(-gx - 0.1, -hz), Vector2(gx + 0.1, -hz), Vector2(0, hz), Vector2(-hx, 0), Vector2(hx, 0), Vector2(-hx * 0.5, hz), Vector2(hx * 0.5, hz)])
	posts.append(Vector2(-hx, -hz * 0.4))
	posts.append(Vector2(hx, -hz * 0.4))
	posts.append(Vector2(hx, hz * 0.4))
	posts.append(Vector2(-hx, hz * 0.4))
	for p in posts:
		var y := y_at(p.x, p.y)
		cb.log_(st, Vector3(p.x, y - 0.3, p.y), Vector3(p.x, y + POST_H, p.y), 0.14, Cabin.DARK * cb.rng.randf_range(0.95, 1.05))
	# жерди: по одной длинной на сторону и ярус (на южной — два куска вокруг калитки)
	var sides := [
		[Vector2(-hx, hz), Vector2(hx, hz)],
		[Vector2(-hx, -hz), Vector2(-hx, hz)],
		[Vector2(hx, -hz), Vector2(hx, hz)],
		[Vector2(-hx, -hz), Vector2(-gx - 0.1, -hz)],
		[Vector2(gx + 0.1, -hz), Vector2(hx, -hz)],
	]
	for s in sides:
		var a: Vector2 = s[0]
		var b: Vector2 = s[1]
		for ry: float in RAILS:
			var pa := Vector3(a.x, (y_at(a.x, a.y) + y_at(b.x, b.y)) * 0.5 + ry, a.y)
			var pb := Vector3(b.x, pa.y, b.y)
			pa.y = y_at(a.x, a.y) + ry
			pb.y = y_at(b.x, b.y) + ry
			cb.log_(st, pa, pb, 0.085, Cabin.LOG * cb.rng.randf_range(0.95, 1.05))
		# невидимая стенка: сплошная, чтобы нельзя было пролезть между жердями
		var mid := Vector3((a.x + b.x) * 0.5, (y_at(a.x, a.y) + y_at(b.x, b.y)) * 0.5 + 0.7, (a.y + b.y) * 0.5)
		var ln := (b - a).length()
		var cs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = Vector3(ln, 1.6, 0.3) if absf(a.y - b.y) < 0.01 else Vector3(0.3, 1.6, ln)
		cs.shape = bx
		cs.position = mid
		body.add_child(cs)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = Cabin.wood_mat()
	add_child(mi)
	_gate(cb)
	cb.free()
	gate.rotation.y = OPEN if open else 0.0
	gate_snd = AudioStreamPlayer3D.new()
	gate_snd.stream = load("res://assets/sounds/door_open.ogg")
	gate_snd.volume_db = -10.0
	gate_snd.max_distance = 40.0
	add_child(gate_snd)

## Калитка: рама из двух жердей и двух поперечин, косая подпорка; петля у западного столба.
func _gate(cb: Node) -> void:
	var gx := GATE_W * 0.5
	gate = Node3D.new()
	var hz := SZ * 0.5
	gate.position = Vector3(-gx, y_at(0, -hz), -hz)
	add_child(gate)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := GATE_W - 0.1
	for ry: float in [0.35, 0.75, 1.15]:
		cb.log_(st, Vector3(0.05, ry, 0), Vector3(w, ry, 0), 0.07, Cabin.LOG)
	cb.log_(st, Vector3(w, 0.1, 0), Vector3(w, 1.3, 0), 0.08, Cabin.DARK)
	cb.log_(st, Vector3(0.1, 0.45, 0.02), Vector3(w - 0.1, 1.15, 0.02), 0.05, Cabin.LOG * 0.9)
	cb.box(st, Vector3(w - 0.12, 0.85, -0.1), Vector3(0.1, 0.1, 0.14), Cabin.BRASS)      # щеколда
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = Cabin.wood_mat()
	gate.add_child(mi)
	var body := StaticBody3D.new()
	body.set_meta("wood", true)
	gate.add_child(body)
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(w, 1.5, 0.2)
	cs.shape = bx
	cs.position = Vector3(w * 0.5, 0.75, 0)
	body.add_child(cs)

func swing(to_angle: float, secs: float) -> Tween:
	if gate_snd != null:
		gate_snd.play()
	var tw := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(gate, "rotation:y", to_angle, secs)
	return tw

## Центр загона внутри (на земле) и точка перед калиткой снаружи.
func inside() -> Vector3:
	var p := global_position + Vector3(0.6, 0, 0.8)
	p.y = terrain.height_at(p.x, p.z)
	return p

func front() -> Vector3:
	var p := global_position + Vector3(0, 0, -SZ * 0.5 - 1.6)
	p.y = terrain.height_at(p.x, p.z)
	return p
