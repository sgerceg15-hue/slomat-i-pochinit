extends SceneTree
## Скриншот любой сцены: xvfb-run godot --path . -s res://tools/shot/sceneshot.gd -- <сцена> <out.png> [кадров]
func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var scene: Node = load(a[0]).instantiate()
	root.add_child(scene)
	var frames := int(a[2]) if a.size() > 2 else 30
	for i in frames:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png(a[1])
	quit()
