extends Node
## Проверка перчиков: -- --peppertest --seed=5 --hour=12 --weather=clear
var main: Node3D
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout
func _ready() -> void:
	await wait(3.0)
	var H: CharacterBody3D = main.hero
	var S: Node = main.survival
	var sp: Vector2 = main.terrain.SPAWN
	H.global_position = Vector3(sp.x, main.terrain.height_at(sp.x, sp.y - 60.0) + 0.5, sp.y - 60.0)
	await wait(1.0)
	S.warmth = 60.0
	S.slots = [{"id": "pepper", "n": 1}, {"id": "dragonpepper", "n": 2}, null, null]
	S.selected = 0
	S.use()
	await wait(2.0)
	print("ПЕРЧИК: холод ", S.cold_rate, " баф ", S.buff_list())
	S.buffs["pepper"] = 0.3
	await wait(1.0)
	print("  кончился: холод ", snappedf(S.cold_rate, 0.01), " бафы ", S.buffs)
	S.selected = 1
	S.use()
	await wait(2.0)
	print("ДРАКОНИЙ: холод ", S.cold_rate, " баф ", S.buff_list(), " ещё можно: ", S.can_use_loot())
	S.clear_buffs(true)
	print("  после сна: ", S.buffs)
	S.lose_all()
	print("  после смерти: ", S.buffs)
	get_tree().quit()
