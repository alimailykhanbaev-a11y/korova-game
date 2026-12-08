extends SceneTree
## Проверка стены и проходов: godot --headless -s tools/ring_check.gd
func _init() -> void:
	var t = load("res://scripts/terrain.gd").new()
	get_root().add_child(t)
	t.build()
	var lo := 1e9
	var hi := 0.0
	for k in 720:
		var a := TAU * k / 720.0
		var r: float = t.ring_r(a)
		var h: float = t.height_at(cos(a) * r, sin(a) * r)
		lo = minf(lo, h)
		hi = maxf(hi, h)
	for d in [0, 30, 50, 80, 120, 160, 200, 300, 450, 600]:
		print("r=", d, " юг ", int(t.height_at(0, d)), " восток ", int(t.height_at(d, 0)), " север ", int(t.height_at(0, -d)), " запад ", int(t.height_at(-d, 0)))
	print("земля у стены от ", int(lo), " до ", int(hi), " м; вершина ", t.height_at(0, 0))
	for tn in t.tunnels:
		var worst := 1.0
		var steep := []
		for i in range(-90, 116, 2):
			var p: Vector3 = tn[1] + tn[2] * i
			worst = minf(worst, t.normal_at(p.x, p.z).y)
			if t.normal_at(p.x, p.z).y < 0.743:
				steep.append(i)
		print("проход ", int(rad_to_deg(tn[0])), "° вид ", tn[4], " ", tn[1].round(), " уклон ", snappedf(tn[3], 0.01), " самое крутое место тропы ", int(rad_to_deg(acos(worst))), "° (можно до 42°) круто на: ", steep)
	quit()
