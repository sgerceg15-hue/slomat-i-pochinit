extends SceneTree
# godot --path . -s sceneshot.gd -- <scene> <out.png> [frames]
func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var scene: Node = load(a[0]).instantiate()
	root.add_child(scene)
	var frames := int(a[2]) if a.size() > 2 else 30
	for i in frames:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png(a[1])
	quit()
