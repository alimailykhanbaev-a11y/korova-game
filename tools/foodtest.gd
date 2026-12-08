extends Node
## Еда: сначала голод, потом здоровье. -- --foodtest
var main: Node3D
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout
func _ready() -> void:
	await wait(3.0)
	var H: CharacterBody3D = main.hero
	var S: Node = main.survival
	for c in [[60.0, 50.0, "jerky"], [95.0, 50.0, "jerky"], [100.0, 50.0, "berry"], [70.0, 50.0, "berry"], [30.0, 40.0, "marshmallow"]]:
		S.food = c[0]
		H.hp = c[1]
		S.slots = [{"id": c[2], "n": 1}, null, null, null]
		S.selected = 0
		await wait(0.3)
		var f0: float = S.food
		var h0: float = H.hp
		S.use()
		await wait(3.0)
		print("ЕДА ", c[2], ": сытость ", snappedf(f0, 0.1), " → ", snappedf(S.food, 0.1), ", здоровье ", snappedf(h0, 0.1), " → ", snappedf(H.hp, 0.1))
	get_tree().quit()
