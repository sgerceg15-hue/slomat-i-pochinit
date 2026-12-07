## Подсказка внизу экрана: в каком режиме игра и какие кнопки нажимать,
## плюс короткое сообщение посередине, когда режим меняется.
## Этап 6: слева вверху общий запас — шашки, дерево, камень (значки и цифры,
## без слов). Число мигает, когда меняется.
class_name Hud
extends CanvasLayer

const TOAST_TIME := 2.0

var party: Party
var _hint: Label
var _toast: Label
var _toast_time := 0.0
var stock: Stock
var _stock_bar: Control
var _blink := {}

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

## Показать общий запас (значки рисует ResourceDrops.draw_icon).
func setup_stock(st: Stock) -> void:
	stock = st
	_stock_bar = Control.new()
	_stock_bar.position = Vector2(6, 6)
	_stock_bar.size = Vector2(200, 20)
	_stock_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stock_bar.draw.connect(_draw_stock)
	add_child(_stock_bar)
	stock.changed.connect(func(kind, _n):
		_blink[kind] = 0.6
		_stock_bar.queue_redraw())

func stock_text() -> String:
	if stock == null:
		return ""
	return "%d %d %d" % [stock.count("dynamite"), stock.count("wood"), stock.count("stone")]

func _draw_stock() -> void:
	var x := 0.0
	var font := ThemeDB.fallback_font
	for kind in Stock.KINDS:
		_stock_bar.draw_rect(Rect2(x, 0, 44, 20), Color(Palette.OUTLINE, 0.55))
		ResourceDrops.draw_icon(_stock_bar, kind, Vector2(x + 11, 10), 1.0)
		var col := Palette.WHITE
		if _blink.get(kind, 0.0) > 0.0 and fmod(_blink[kind], 0.2) < 0.1:
			col = Palette.EXIT
		_stock_bar.draw_string_outline(font, Vector2(x + 22, 15), str(stock.count(kind)), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 3, Palette.OUTLINE)
		_stock_bar.draw_string(font, Vector2(x + 22, 15), str(stock.count(kind)), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
		x += 48.0

func _process(delta: float) -> void:
	if not _blink.is_empty() and _stock_bar != null:
		for k in _blink.keys():
			_blink[k] -= delta
			if _blink[k] <= 0.0:
				_blink.erase(k)
		_stock_bar.queue_redraw()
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
