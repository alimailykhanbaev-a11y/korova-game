extends Node
## Витрина вещей-лута крупно: -- --itemshow --seed=5 --hour=12 --weather=clear, снимки в LT_OUT=папка
var main: Node3D
const IDS := ["jerky", "chocolate", "thermos", "drywood", "pepper", "icicle", "icicle_lit", "marshmallow", "jelly", "pickaxe",
	"dragonpepper", "ember", "mittens", "compass", "cloud", "bird"]
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout
func snap(nm: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("LT_OUT") + "/" + nm + ".png")
func _ready() -> void:
	await wait(3.0)
	var LootLook := preload("res://scripts/loot_look.gd")
	var sp: Vector2 = main.terrain.SPAWN
	var base := Vector3(sp.x, main.terrain.height_at(sp.x, sp.y + 40.0) + 12.0, sp.y + 40.0)
	var root := Node3D.new()
	main.add_child(root)
	for i in IDS.size():
		var mi: MeshInstance3D = LootLook.make(IDS[i], 0.5, 0.007)
		root.add_child(mi)
		var c := i % 8
		var r := i / 8
		mi.global_position = base + Vector3((c - 3.5) * 0.62, -r * 0.75, 0)
		mi.rotation.y = 0.35
		var lt := LootLook.light(IDS[i])
		if lt:
			mi.add_child(lt)
	var cam := Camera3D.new()
	add_child(cam)
	cam.fov = 40.0
	cam.global_position = base + Vector3(0, 0.35, 6.4)
	cam.look_at(base + Vector3(0, -0.38, 0))
	cam.current = true
	main.hero.global_position = base + Vector3(30, 0, 0)
	await wait(1.0)
	await snap("show_day")
	for ch in root.get_children():
		ch.rotation.y = -0.9
	await wait(0.3)
	await snap("show_side")
	main.atmo.hour = 22.0
	await wait(1.0)
	await snap("show_night")
	get_tree().quit()
