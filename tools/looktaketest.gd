extends Node
## Проверка «E по взгляду»: -- --looktaketest. Для вещи на земле на разных расстояниях ищет, на сколько градусов
## от центра камеры (вниз/вверх/вбок) вещь ещё берётся (survival.take_target не пуст).
var main: Node3D
func wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout
func _ready() -> void:
	await wait(3.0)
	var H: CharacterBody3D = main.hero
	var S: Node = main.survival
	var L: Node3D = main.loot
	H.set_first_person(true)
	S.slots = [null, null, null, null]
	var idx := -1
	for i in L.items.size():
		if not L.items[i][3]:
			idx = i
			break
	var ipos: Vector3 = L.items[idx][1]
	print("вещь: ", L.items[idx][0], " в ", ipos)
	for dist in [0.5, 1.0, 1.5, 2.0]:
		for axis in ["вниз", "вверх", "вбок"]:
			var best := -1
			for deg in range(0, 41, 1):
				H.global_position = ipos + Vector3(0, 0.05, dist)
				H.velocity = Vector3.ZERO
				H.cam_yaw = 0.0
				await get_tree().physics_frame
				await get_tree().physics_frame
				var cam: Vector3 = H.camera.global_position
				var to: Vector3 = ipos + Vector3(0, 0.12, 0) - cam
				var pitch := atan2(to.y, Vector2(to.x, to.z).length())
				var yaw := atan2(-to.x, -to.z)
				var a := deg_to_rad(float(deg))
				match axis:
					"вниз":
						pitch += a
					"вверх":
						pitch -= a
					"вбок":
						yaw += a
				H.cam_yaw = yaw
				H.cam_pitch = pitch
				await get_tree().physics_frame
				await get_tree().physics_frame
				if S.take_target().is_empty():
					break
				best = deg
			print("до вещи %.1f м, камера смотрит мимо %s: берётся до %d градусов" % [dist, axis, best])
	get_tree().quit()
