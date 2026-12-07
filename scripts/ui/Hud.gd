## Подсказка внизу экрана: в каком режиме игра и какие кнопки нажимать,
## плюс короткое сообщение посередине, когда режим меняется.
class_name Hud
extends CanvasLayer

const TOAST_TIME := 2.0

var party: Party
var _hint: Label
var _toast: Label
var _toast_time := 0.0

func _ready() -> void:
	layer = 10
	_hint = _make_label(10)
	_hint.anchor_left = 0.0
	_hint.anchor_right = 1.0
	_hint.anchor_top = 1.0
	_hint.anchor_bottom = 1.0
	_hint.offset_top = -17
	_hint.offset_bottom = -2
	_hint.modulate.a = 0.85
	_toast = _make_label(16)
	_toast.anchor_left = 0.0
	_toast.anchor_right = 1.0
	_toast.offset_top = 40
	_toast.offset_bottom = 64
	_toast.visible = false

func _make_label(size: int) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Palette.WHITE)
	l.add_theme_color_override("font_outline_color", Palette.OUTLINE)
	l.add_theme_constant_override("outline_size", 3)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l

func setup(p: Party) -> void:
	party = p
	party.mode_changed.connect(func(coop): toast("toast_coop" if coop else "toast_solo"))
	party.stay_changed.connect(func(staying): toast("toast_stay" if staying else "toast_follow"))
	_refresh()

## Показать сообщение посередине на пару секунд.
func toast(key: String) -> void:
	_toast.text = Strings.get_text(key)
	_toast.visible = true
	_toast_time = TOAST_TIME
	_refresh()

func _process(delta: float) -> void:
	if _toast_time > 0.0:
		_toast_time -= delta
		_toast.modulate.a = clampf(_toast_time / 0.5, 0.0, 1.0)
		if _toast_time <= 0.0:
			_toast.visible = false

func _refresh() -> void:
	if party != null:
		_hint.text = Strings.get_text("hud_coop" if party.is_coop() else "hud_solo")

func hint_text() -> String:
	return _hint.text
