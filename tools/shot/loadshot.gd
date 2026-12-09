## Скриншот экрана загрузки: xvfb-run godot --path . -s res://tools/shot/loadshot.gd -- <зона> <out.png> <кадров>
extends SceneTree
func _init() -> void:
	var a := OS.get_cmdline_user_args()
	LoadingScreen.target = ""
	LoadingScreen.min_time = 2.0
	LoadingScreen.zone = a[0]
	LoadingScreen.new_zone = true
	var scene: Node = load("res://scenes/loading.tscn").instantiate()
	root.add_child(scene)
	for i in int(a[2]):
		await process_frame
	root.get_viewport().get_texture().get_image().save_png(a[1])
	quit()
