extends Node
## Пока игрок в меню, гора для следующей игры потихоньку строится в фоне (2 потока из всех).
## Живёт под корнем, в игре её забирает main.gd (take).

const Terrain := preload("res://scripts/terrain.gd")
var terrain: Node3D
var taken := false
var sd := -1
var saved := false             # гора из сохранения
var unwanted := false          # уже не нужна

## sd — зерно (продолжить сохранённую игру); −1 — новая гора. Строилась другая — она достроится и сама уберётся.
static func start(tree: SceneTree, sd := -1) -> Node:
	var old := tree.root.get_node_or_null("WorldPrep")
	if old:
		if sd < 0 and not old.saved or sd >= 0 and old.saved and old.terrain.world_seed == sd:
			return old
		old.name = "WorldPrepOld"
		old.unwanted = true
	var p: Node = load("res://scripts/world_prep.gd").new()
	p.sd = sd
	p.saved = sd >= 0
	p.name = "WorldPrep"
	tree.root.add_child.call_deferred(p)
	return p

func _ready() -> void:
	randomize()
	terrain = Terrain.new()
	terrain.set_seed(sd if sd >= 0 else randi_range(1, 999999))
	# не в дереве: в меню горы не видно
	await terrain.build(get_tree())

func _process(_dt: float) -> void:
	if unwanted and terrain.built >= 1.0:
		queue_free()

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
