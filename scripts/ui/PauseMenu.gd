## Этап 15. Пауза (GDD, раздел 9 и 7J3): Esc / Start. Игра замирает, экран темнеет,
## герои присаживаются отдохнуть с термосом, прораб размахивает флажком.
## Внизу — схема управления на пиктограммах и клавишах (для обоих игроков),
## посередине — ряд кнопок-значков: продолжить, начать комнату заново, настройки,
## в главное меню. Кнопки не убегают (MenuLogic с flee = 0, раскладка — data/ui.json).
class_name PauseMenu
extends CanvasLayer

signal resumed
signal restart_requested
signal menu_requested

var logic: MenuLogic
var settings: SettingsPanel
var is_open := false
var _view: Control
var _time := 0.0
var _sfx: SfxBank

func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	_view = Control.new()
	_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_STOP
	_view.draw.connect(_draw_view)
	_view.gui_input.connect(_on_gui_input)
	_view.visible = false
	add_child(_view)
	logic = MenuLogic.new().configure(DataFile.section(Settings.UI_FILE, "pause"))
	settings = SettingsPanel.new()
	add_child(settings)
	_sfx = SfxBank.new().setup(["click", "whistle"], -6.0)
	add_child(_sfx)

func open() -> void:
	if is_open:
		return
	is_open = true
	logic.focus = 0
	_view.visible = true
	get_tree().paused = true
	_sfx.play("whistle", 1.2)

func close() -> void:
	if not is_open:
		return
	is_open = false
	settings.visible = false
	_view.visible = false
	get_tree().paused = false
	resumed.emit()

func _process(delta: float) -> void:
	if not is_open:
		return
	_time += delta
	_handle(logic.tick(delta))
	_view.queue_redraw()

func _on_gui_input(e: InputEvent) -> void:
	if settings.visible:
		return
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		_handle(logic.click(e.position))

func _unhandled_input(e: InputEvent) -> void:
	if not is_open or settings.visible:
		return
	if e.is_action_pressed("pause") or e.is_action_pressed("ui_cancel"):
		close()
	elif e.is_action_pressed("ui_right") or e.is_action_pressed("ui_down"):
		logic.move_focus(1)
		_sfx.play("click", 1.3)
	elif e.is_action_pressed("ui_left") or e.is_action_pressed("ui_up"):
		logic.move_focus(-1)
		_sfx.play("click", 1.3)
	elif e.is_action_pressed("ui_accept"):
		_handle(logic.confirm())
	else:
		return
	get_viewport().set_input_as_handled()

func _handle(events: Array) -> void:
	for ev in events:
		if ev.type == "pressed":
			_sfx.play("click")
		elif ev.type == "action":
			do_action(ev.id)

func do_action(id: String) -> void:
	match id:
		"resume":
			close()
		"restart":
			close()
			restart_requested.emit()
		"settings":
			settings.open()
		"menu":
			close()
			menu_requested.emit()

# --- Рисунок (заглушки) ----------------------------------------------------------

func _draw_view() -> void:
	var size := _view.get_viewport_rect().size
	_view.draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.72))
	var c := size / 2.0
	# Отдых: два героя сидят, у одного термос с паром; прораб машет флажком.
	var floor_y := c.y - 30.0
	UiDraw.hero(_view, Vector2(c.x - 70, floor_y), Palette.DEMOLISHER_BODY, Palette.DEMOLISHER_HELMET, 1.2, true)
	UiDraw.hero(_view, Vector2(c.x - 30, floor_y), Palette.BUILDER_BODY, Palette.BUILDER_HELMET, 1.2, true)
	var cup := Vector2(c.x - 50, floor_y - 14)
	_view.draw_rect(Rect2(cup - Vector2(4, 4), Vector2(8, 8)), Palette.MUG)
	for i in 3:
		var q := fmod(_time * 1.2 + i * 0.33, 1.0)
		_view.draw_circle(cup + Vector2(sin(q * 8.0 + i) * 3.0, -8 - q * 16.0), 1.5 + q * 2.0, Color(Palette.WHITE, 0.6 * (1.0 - q)))
	var fm := Vector2(c.x + 60, floor_y)
	_view.draw_circle(fm + Vector2(0, -14), 12.0, Palette.MOLE)
	_view.draw_circle(fm + Vector2(11, -16), 4.0, Palette.BOSS_NOSE)
	_view.draw_rect(Rect2(fm + Vector2(-10, -30), Vector2(20, 6)), Palette.BOSS_HELMET)
	var wave := sin(_time * 9.0) * 0.5
	var pole_top := fm + Vector2(16, -44)
	_view.draw_line(fm + Vector2(12, -12), pole_top, Palette.WOOD_DARK, 2.0)
	_view.draw_colored_polygon(PackedVector2Array([pole_top, pole_top + Vector2(18, 4 + wave * 8), pole_top + Vector2(0, 10)]), Palette.NO_BLAST)
	# Кнопки-значки.
	for i in logic.buttons.size():
		var b: Dictionary = logic.buttons[i]
		var r := logic.rect_of(b)
		UiDraw.board(_view, r, i == logic.focus, Palette.STONE_DARK)
		UiDraw.icon(_view, b.icon, r.get_center(), 1.1, _time)
	_draw_controls(Vector2(c.x, size.y - 62))

## Схема управления: клавиши игрока 1 и игрока 2 под пиктограммами действий.
func _draw_controls(at: Vector2) -> void:
	var acts := [["jump", "W", "up"], ["pickaxe", "E", "Ctl"], ["dynamite", "Q", "Ent"], ["build", "Sh", "Sh"],
		["switch", "Tab", ""], ["stay", "F", ""], ["coop", "F2", ""], ["restart", "F3", ""]]
	var w := 54.0
	var x0 := at.x - (acts.size() - 1) * w / 2.0
	UiDraw.hero(_view, Vector2(x0 - 46, at.y + 14), Palette.DEMOLISHER_BODY, Palette.DEMOLISHER_HELMET, 0.55)
	UiDraw.hero(_view, Vector2(x0 - 46, at.y + 38), Palette.BUILDER_BODY, Palette.BUILDER_HELMET, 0.55)
	for i in acts.size():
		var a: Array = acts[i]
		var p := Vector2(x0 + i * w, at.y)
		UiDraw.icon(_view, a[0], p + Vector2(0, -12), 0.8, _time)
		UiDraw.keycap(_view, p + Vector2(0, 10), a[1], 26.0 if a[1].length() > 1 else 18.0)
		if a[2] != "":
			UiDraw.keycap(_view, p + Vector2(0, 32), a[2], 26.0 if a[2].length() > 1 else 18.0)
