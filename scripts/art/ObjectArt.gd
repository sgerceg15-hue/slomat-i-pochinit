## Спрайты предметов, врагов и построек (арт PixelLab, art/objects/ и art/enemies/).
## Какие есть — data/object_sprites.json: имя → файл и точка привязки.
## Если файла нет, draw() возвращает false и вызывающий код рисует свою заглушку.
##
## Точка привязки (anchor) — какое место картинки ставится в точку `at`:
##   "bottom" — середина низа (стоит на полу), "top" — середина верха (висит),
##   "center" — центр; [x, y] — свой пиксель. offset — сдвиг в пикселях после этого.
class_name ObjectArt
extends RefCounted

const DATA := "res://data/object_sprites.json"

static var _defs := {}       # имя → {tex: Texture2D, anchor: Vector2}
static var _loaded := false
static var _missing := {}    # имена, которых нет (чтобы не искать файл каждый кадр)

## Отключить арт (автотесты заглушек, сравнение «до/после»).
static var disabled := false

static func _load() -> void:
	_loaded = true
	if not FileAccess.file_exists(DATA):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	if not d is Dictionary:
		return
	var folder := String(d.get("_folder", "res://art/objects/"))
	for k in d:
		if String(k).begins_with("_"):
			continue
		var e: Dictionary = d[k] if d[k] is Dictionary else {"file": String(d[k])}
		var path := String(e.get("file", k + ".png"))
		if not path.begins_with("res://"):
			path = folder + path
		_defs[k] = {"path": path, "anchor": e.get("anchor", "bottom"), "offset": e.get("offset", [0, 0]),
				"frames": int(e.get("frames", 1)), "fps": float(e.get("fps", 12.5)), "loop": bool(e.get("loop", true))}

static func _def(name: String) -> Variant:
	if disabled:
		return null
	if not _loaded:
		_load()
	if _missing.has(name):
		return null
	var d = _defs.get(name)
	if d == null:
		_missing[name] = true
		return null
	if not d.has("tex"):
		if not ResourceLoader.exists(d.path):
			_missing[name] = true
			return null
		var tex: Texture2D = load(d.path)
		d.tex = tex
		var sz := Vector2(tex.get_size())
		sz.x = floorf(sz.x / maxi(int(d.frames), 1))   # у полосы кадров — размер одного кадра
		var a = d.anchor
		var p := Vector2.ZERO
		if a is Array:
			p = Vector2(float(a[0]), float(a[1]))
		else:
			match String(a):
				"top": p = Vector2(floorf(sz.x / 2.0), 0)
				"center": p = (sz / 2.0).floor()
				_: p = Vector2(floorf(sz.x / 2.0), sz.y)
		var o: Array = d.offset
		d.pivot = p - Vector2(float(o[0]), float(o[1]))
	return d

## Есть ли картинка с таким именем.
static func has(name: String) -> bool:
	return _def(name) != null

static func texture(name: String) -> Texture2D:
	var d = _def(name)
	return d.tex if d != null else null

## Размер картинки (или ноль, если её нет).
static func size_of(name: String) -> Vector2:
	var d = _def(name)
	return Vector2(d.tex.get_size()) if d != null else Vector2.ZERO

## Нарисовать спрайт в точке `at` (поворот rot, зеркально flip, масштаб s, цвет mod).
## Сбрасывает draw_set_transform. Вернёт false, если картинки нет.
static func draw(ci: CanvasItem, name: String, at: Vector2, rot: float = 0.0, flip: bool = false,
		mod: Color = Color.WHITE, s: float = 1.0) -> bool:
	var d = _def(name)
	if d == null:
		return false
	if rot == 0.0 and s == 1.0:
		at = at.round()   # ровные пиксели, без дрожи
	ci.draw_set_transform(at, rot, Vector2(-s if flip else s, s))
	ci.draw_texture(d.tex, -d.pivot, mod)
	ci.draw_set_transform(Vector2.ZERO)
	return true

## Нарисовать часть картинки (полоса кадров: кадр i из n по горизонтали).
static func draw_frame(ci: CanvasItem, name: String, i: int, n: int, at: Vector2, rot: float = 0.0,
		flip: bool = false, mod: Color = Color.WHITE) -> bool:
	var d = _def(name)
	if d == null:
		return false
	var sz := Vector2(d.tex.get_size())
	var fw := floorf(sz.x / n)
	var pivot := Vector2(floorf(fw / 2.0), d.pivot.y)
	if rot == 0.0:
		at = at.round()
	ci.draw_set_transform(at, rot, Vector2(-1 if flip else 1, 1))
	ci.draw_texture_rect_region(d.tex, Rect2(-pivot, Vector2(fw, sz.y)), Rect2(Vector2(fw * posmod(i, n), 0), Vector2(fw, sz.y)), mod)
	ci.draw_set_transform(Vector2.ZERO)
	return true

## Нарисовать с разным масштабом по x и y (монета «крутится», сплющивание).
static func draw_scaled(ci: CanvasItem, name: String, at: Vector2, scale: Vector2, rot: float = 0.0,
		mod: Color = Color.WHITE) -> bool:
	var d = _def(name)
	if d == null:
		return false
	ci.draw_set_transform(at, rot, scale)
	ci.draw_texture(d.tex, -d.pivot, mod)
	ci.draw_set_transform(Vector2.ZERO)
	return true

## Анимация-полоса: сколько в ней кадров (1 — обычная картинка).
static func frame_count(name: String) -> int:
	var d = _def(name)
	return int(d.frames) if d != null else 0

## Длительность анимации-полосы в секундах (0, если картинки нет).
static func duration(name: String) -> float:
	var d = _def(name)
	return float(maxi(int(d.frames), 1)) / float(d.fps) if d != null else 0.0

## Нарисовать кадр анимации по времени t (секунды от начала): зациклена или стоит на последнем.
static func draw_anim(ci: CanvasItem, name: String, t: float, at: Vector2, rot: float = 0.0, flip: bool = false,
		mod: Color = Color.WHITE) -> bool:
	var d = _def(name)
	if d == null:
		return false
	var n := maxi(int(d.frames), 1)
	var i := int(t * float(d.fps))
	i = posmod(i, n) if d.loop else mini(i, n - 1)
	var sz := Vector2(d.tex.get_size())
	var fw := floorf(sz.x / n)
	if rot == 0.0:
		at = at.round()
	ci.draw_set_transform(at, rot, Vector2(-1 if flip else 1, 1))
	ci.draw_texture_rect_region(d.tex, Rect2(-d.pivot, Vector2(fw, sz.y)), Rect2(Vector2(fw * i, 0), Vector2(fw, sz.y)), mod)
	ci.draw_set_transform(Vector2.ZERO)
	return true
