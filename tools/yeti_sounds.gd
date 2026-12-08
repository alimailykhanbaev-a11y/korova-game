extends SceneTree
## Сохранить звуки йети в файлы, чтобы послушать: Godot --path . -s tools/yeti_sounds.gd -- ПАПКА
func _init() -> void:
	var dir: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "/tmp"
	var Y := load("res://scripts/yeti.gd")
	for k in ["roar", "growl", "huff", "hit", "thump", "whoosh"]:
		var w: AudioStreamWAV = Y.sound(k)
		w.save_to_wav(dir + "/yeti_" + k + ".wav")
		print("сохранено ", k)
	quit()
