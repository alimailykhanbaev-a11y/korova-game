extends Node
## Картинки предметов для ячеек: снимки настоящих моделей (scripts/items_look.gd) на прозрачном фоне.

const Look := preload("res://scripts/items_look.gd")
const LootLook := preload("res://scripts/loot_look.gd")
const PX := 224

var tex := {}

func _ready() -> void:
	var n := Node3D.new()
	Look.brazier(n, 0.24)
	n.rotation = Vector3(0, 0.25, 0)
	_shot("brazier", n, Vector3(0, -0.213, 0), 0.53, Vector3(0, 0.40, 1.0))
	n = Node3D.new()
	var b: MeshInstance3D = Look.bundle(0.52, 0.030, 3, 0.007)
	n.add_child(b)
	n.rotation = Vector3(0, 0.62, 0)
	b.rotation = Vector3(0, 0, 0.42)
	_shot("fuel", n, Vector3(0, 0.015, 0), 0.54, Vector3(0, 0.35, 1.0))
	n = Node3D.new()
	n.add_child(Look.berries(0.1, 0.008))
	n.rotation = Vector3(0, 0.3, 0)
	_shot("berry", n, Vector3(0, 0.02, 0), 0.50, Vector3(0, 0.3, 1.0))
	for id in ["jerky", "thermos", "chocolate", "pepper", "icicle", "icicle_lit", "dragonpepper", "marshmallow", "jelly", "pickaxe", "ember", "mittens", "compass", "cloud", "bird"]:
		n = Node3D.new()
		var li: MeshInstance3D = LootLook.make(id, 0.42, 0.007)
		n.add_child(li)
		n.rotation = Vector3(0, 0.35, 0)
		li.rotation = Vector3(0, 0, -0.35)
		_shot(id, n, Vector3(0, 0, 0), 0.52, Vector3(0, 0.25, 1.0))
	# фотоаппарат и бумбокс (20.12.2026): чуть сбоку, чтобы были видны объектив и динамики
	n = Node3D.new()
	var cm: MeshInstance3D = LootLook.make("camera", 0.44, 0.008)
	n.add_child(cm)
	n.rotation = Vector3(0.0, PI + 0.5, 0)      # объектив (−Z) к свету и к зрителю
	_shot("camera", n, Vector3(0, 0.0, 0), 0.50, Vector3(0, 0.3, 1.0))
	n = Node3D.new()
	var bm: MeshInstance3D = LootLook.make("boombox", 0.46, 0.008)
	n.add_child(bm)
	bm.position.y = -0.17
	n.rotation = Vector3(0, -0.45, 0)
	_shot("boombox", n, Vector3(0, 0.0, 0), 0.52, Vector3(0, 0.2, 1.0))
	# записки путника (20.12.2026): обложкой к зрителю, чуть наискосок
	n = Node3D.new()
	var nb: MeshInstance3D = LootLook.make("notebook", 0.46, 0.008)
	n.add_child(nb)
	n.rotation = Vector3(0, 0.38, 0)
	nb.rotation = Vector3(0, 0, -0.2)
	_shot("notebook", n, Vector3(0, 0.0, 0), 0.54, Vector3(0, 0.25, 1.0))
	n = Node3D.new()
	b = LootLook.make("drywood", 0.52, 0.007)
	n.add_child(b)
	n.rotation = Vector3(0, 0.62, 0)
	b.rotation = Vector3(0, 0, 0.42)
	_shot("drywood", n, Vector3(0, 0.015, 0), 0.54, Vector3(0, 0.35, 1.0))

func _shot(id: String, model: Node3D, mid: Vector3, height: float, from: Vector3) -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(PX, PX)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_8X
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(vp)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.80, 0.86, 1.0)
	env.ambient_light_energy = 0.75
	we.environment = env
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.95, 0.85)
	sun.light_energy = 1.25
	vp.add_child(sun)
	sun.look_at_from_position(Vector3(-1.0, 1.5, 1.3), Vector3.ZERO)
	vp.add_child(model)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = height
	cam.near = 0.01
	cam.far = 10.0
	vp.add_child(cam)
	cam.look_at_from_position(mid + from.normalized() * 2.0, mid)
	cam.current = true
	tex[id] = vp.get_texture()
