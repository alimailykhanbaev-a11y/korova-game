extends Node
## Пока игрок в меню, гора для следующей игры потихоньку строится в фоне (2 потока из всех).
## Живёт под корнем, в игре её забирает main.gd (take).

const Terrain := preload("res://scripts/terrain.gd")
var terrain: Node3D
var taken := false

static func start(tree: SceneTree) -> Node:
	var old := tree.root.get_node_or_null("WorldPrep")
	if old:
		return old
	var p: Node = load("res://scripts/world_prep.gd").new()
	p.name = "WorldPrep"
	tree.root.add_child.call_deferred(p)
	return p

func _ready() -> void:
	randomize()
	terrain = Terrain.new()
	terrain.set_seed(randi_range(1, 999999))
	# не в дереве: в меню горы не видно
	terrain.build(get_tree())

func take() -> Node3D:
	taken = true
	queue_free()
	return terrain

func _exit_tree() -> void:
	if not taken and terrain != null and terrain._gid >= 0:
		WorkerThreadPool.wait_for_group_task_completion(terrain._gid)
		terrain._gid = -1

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and not taken and is_instance_valid(terrain):
		terrain.free()
