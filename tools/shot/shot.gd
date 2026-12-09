## Скриншоты комнат для проверки арта (не часть игры).
## xvfb-run godot --path . -s res://tools/shot/shot.gd -- <комната.tmj> <out.png> [x y] [кадров]
## x y — куда навести камеру (в клетках); без них — как в игре.
extends SceneTree

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	Engine.get_main_loop()
	var Main = load("res://scripts/Main.gd")
	Main.room_override = a[0]
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	var frames := int(a[4]) if a.size() > 4 else 40
	for i in frames:
		await process_frame
	if a.size() > 3:
		var cam = scene.get_node_or_null("Camera")
		if cam == null:
			for c in scene.get_children():
				if c is Camera2D:
					cam = c
		if cam != null:
			cam.set_process(false)
			cam.set_physics_process(false)
			cam.global_position = Vector2(float(a[2]), float(a[3])) * 32.0
			cam.reset_smoothing()
		for i in 6:
			await process_frame
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(a[1])
	quit()
