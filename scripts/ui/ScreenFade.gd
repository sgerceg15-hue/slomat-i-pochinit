## Плавный переход между экранами: тёплое тёмное затемнение (не чистый чёрный),
## которое мягко проявляется или уходит. ScreenFade.reveal(узел) — сцена
## проявляется из темноты; ScreenFade.cover(узел, потом) — сцена уходит в темноту,
## затем вызывается «потом» (обычно смена сцены). Время — data/ui.json, fade.
class_name ScreenFade
extends CanvasLayer

signal done

var dir := 1.0         # 1 — темнеет, -1 — проявляется
var length := 0.3
var _t := 0.0
var _rect: Control

static func _time(key: String, def: float) -> float:
	return float(DataFile.section(Settings.UI_FILE, "fade").get(key, def))

## Сцена проявляется из темноты.
static func reveal(host: Node, seconds: float = -1.0) -> ScreenFade:
	var f := ScreenFade.new()
	f.dir = -1.0
	f.length = seconds if seconds >= 0.0 else _time("in", 0.35)
	host.add_child(f)
	return f

## Сцена уходит в темноту, потом вызывается then.
static func cover(host: Node, then: Callable, seconds: float = -1.0) -> ScreenFade:
	var f := ScreenFade.new()
	f.dir = 1.0
	f.length = seconds if seconds >= 0.0 else _time("out", 0.3)
	f.done.connect(then, CONNECT_ONE_SHOT)
	host.add_child(f)
	return f

func _init() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS

func _ready() -> void:
	_rect = Control.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.draw.connect(_draw_shade)
	add_child(_rect)

## Насколько темно сейчас (0..1).
func amount() -> float:
	var k := clampf(_t / maxf(length, 0.001), 0.0, 1.0)
	k = k * k * (3.0 - 2.0 * k)
	return k if dir > 0.0 else 1.0 - k

func _process(delta: float) -> void:
	_t += delta
	_rect.queue_redraw()
	if _t >= length:
		set_process(false)
		done.emit()
		if dir < 0.0:
			queue_free()

func _draw_shade() -> void:
	var a := amount()
	if a <= 0.0:
		return
	_rect.draw_rect(Rect2(Vector2.ZERO, _rect.get_viewport_rect().size), Color(ScreenArt.SHADE, a))
