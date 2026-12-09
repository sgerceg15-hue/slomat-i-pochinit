extends SceneTree
## Скриншот отчёта или финала: xvfb-run godot --path . -s res://tools/shot/reportshot.gd -- <out.png> <секунда> [final]
func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(c)
	var bg := ColorRect.new(); bg.color = Color("5a6a5a"); bg.size = Vector2(640, 360); c.add_child(bg)
	var flow := RoomFlow.new()
	var rep := ReportLogic.new()
	rep.configure(DataFile.section(Settings.UI_FILE, "report")).setup({"destroyed": 18, "plan": 25, "coins": 7, "fines": 2, "stars": 1, "secrets_total": 2, "secrets_found": 1})
	flow.report = rep
	flow.state = "report"
	flow._t = float(a[1])
	flow._time = float(a[1])
	flow._card = Control.new()
	flow._card.size = Vector2(640, 360)
	c.add_child(flow._card)
	if a.size() > 2:
		flow.final_card = true
		flow.run_stars = [3, 2, 3, 1, 2, 3, 3, 2, 3, 2, 3]
	flow._card.draw.connect(flow._draw_card)
	for i in 5:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png(a[0])
	quit()
