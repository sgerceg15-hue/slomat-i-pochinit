## Этап 15. Панель настроек без слов: строки-пиктограммы (громкость общая — динамик,
## музыка — нотки, звуки — «бах», полный экран — рамка, назад — стрелка). Громкость —
## 10 делений. Управление: вверх/вниз — строка, влево/вправо — меньше/больше,
## подтверждение — переключить или «назад»; мышью — щелчок по делению или значку.
## Значения хранит Settings (user://settings.json). Используется в меню и в паузе.
class_name SettingsPanel
extends Control

signal closed

const ROW_H := 30.0
const SEGMENTS := 10

var rows: Array = ["master", "music", "sfx", "fullscreen", "back"]
var step := 0.1
var row := 0
var _time := 0.0

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	var cfg := DataFile.section(Settings.UI_FILE, "settings")
	rows = cfg.get("rows", rows)
	step = float(cfg.get("step", step))
	visible = false

func open() -> void:
	Settings.ensure()
	row = 0
	visible = true
	queue_redraw()

func close() -> void:
	visible = false
	closed.emit()

func _process(delta: float) -> void:
	if visible:
		_time += delta
		queue_redraw()

func _origin() -> Vector2:
	var size := get_viewport_rect().size
	return Vector2(size.x / 2.0 - 110.0, size.y / 2.0 - ROW_H * rows.size() / 2.0)

func _row_center(i: int) -> Vector2:
	return _origin() + Vector2(0, ROW_H * (i + 0.5))

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		for i in rows.size():
			var c := _row_center(i)
			if absf(e.position.y - c.y) > ROW_H / 2.0:
				continue
			row = i
			var key: String = rows[i]
			if key == "back":
				close()
			elif key == "fullscreen":
				Settings.set_value(key, not bool(Settings.get_value(key)))
			else:
				var x0 := c.x + 40.0
				var k := clampf((e.position.x - x0) / (SEGMENTS * 16.0), 0.0, 1.0)
				Settings.set_value(key, ceilf(k * SEGMENTS) / SEGMENTS)
			accept_event()

func _unhandled_input(e: InputEvent) -> void:
	if not visible:
		return
	var key: String = rows[row]
	if e.is_action_pressed("ui_cancel"):
		close()
	elif e.is_action_pressed("ui_down"):
		row = posmod(row + 1, rows.size())
	elif e.is_action_pressed("ui_up"):
		row = posmod(row - 1, rows.size())
	elif e.is_action_pressed("ui_left") or e.is_action_pressed("ui_right"):
		var d := -1.0 if e.is_action_pressed("ui_left") else 1.0
		if key == "fullscreen":
			Settings.set_value(key, not bool(Settings.get_value(key)))
		elif key != "back":
			Settings.set_value(key, float(Settings.get_value(key)) + d * step)
	elif e.is_action_pressed("ui_accept"):
		if key == "back":
			close()
		elif key == "fullscreen":
			Settings.set_value(key, not bool(Settings.get_value(key)))
	else:
		return
	get_viewport().set_input_as_handled()

func _draw() -> void:
	if not visible:
		return
	var size := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.7))
	var o := _origin()
	var panel := Rect2(o + Vector2(-30, -14), Vector2(280, ROW_H * rows.size() + 28))
	draw_rect(panel.grow(2), Palette.OUTLINE)
	draw_rect(panel, Palette.PAPER.darkened(0.55))
	var icons := {"master": "speaker", "music": "notes", "sfx": "bang", "fullscreen": "screen", "back": "back"}
	for i in rows.size():
		var key: String = rows[i]
		var c := _row_center(i)
		if i == row:
			draw_rect(Rect2(c + Vector2(-24, -ROW_H / 2.0 + 2), Vector2(268, ROW_H - 4)), Color(Palette.COIN, 0.25))
		UiDraw.icon(self, icons.get(key, "gear"), c, 1.0, _time)
		if key == "fullscreen":
			var on := bool(Settings.get_value(key))
			var box := Rect2(c + Vector2(40, -8), Vector2(16, 16))
			draw_rect(box.grow(1), Palette.OUTLINE)
			draw_rect(box, Palette.MORALE_GOOD if on else Palette.STONE_DARK)
			if on:
				draw_polyline(PackedVector2Array([box.position + Vector2(3, 8), box.position + Vector2(7, 12), box.position + Vector2(13, 3)]), Palette.WHITE, 2.0)
		elif key != "back":
			var v := float(Settings.get_value(key))
			for s in SEGMENTS:
				var lit := (s + 0.5) / SEGMENTS <= v
				var r := Rect2(c + Vector2(40 + s * 16, 6 - 4 - s * 1.2), Vector2(12, 6 + s * 1.2))
				draw_rect(r.grow(1), Palette.OUTLINE)
				draw_rect(r, Palette.MORALE_GOOD if lit else Palette.STONE_DARK)
