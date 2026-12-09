## Графика экранов вне комнаты: титульный экран, экран загрузки между комнатами,
## затемнение при выходе, отчёт и финальная карточка. Картинки — PixelLab
## (art/screens/, журнал — art/pixellab/title/ и art/pixellab/screens/). Если
## картинки нет, каждый экран рисует прежнюю заглушку кодом.
## Здесь же общие приёмы: мягкий вертикальный градиент, «виньетка» по краям,
## фон зоны (те же три слоя, что в комнате, неподвижно) — чтобы экраны
## переходов были в тех же спокойных цветах, что и сама игра.
class_name ScreenArt
extends RefCounted

const DIR := "res://art/screens/"
## Тёплый тёмный цвет затемнений (вместо чистого чёрного).
const SHADE := Color("17121a")

static var _cache := {}

## Картинка из art/screens/ (без расширения) или null, если её нет.
static func tex(name: String) -> Texture2D:
	if _cache.has(name):
		return _cache[name]
	var path := DIR + name + ".png"
	var t: Texture2D = load(path) if ResourceLoader.exists(path) else null
	_cache[name] = t
	return t

static func has(name: String) -> bool:
	return tex(name) != null

## Нарисовать картинку целиком, растянув в целое число раз k, левым верхним углом в at.
static func blit(ci: CanvasItem, name: String, at: Vector2, k: float = 1.0, mod: Color = Color.WHITE) -> bool:
	var t := tex(name)
	if t == null:
		return false
	ci.draw_texture_rect(t, Rect2(at.round(), Vector2(t.get_size()) * k), false, mod)
	return true

## Картинка-фон на весь экран: растянута в k раз и выровнена по центру.
static func cover(ci: CanvasItem, name: String, size: Vector2, k: float = 2.0, mod: Color = Color.WHITE) -> bool:
	var t := tex(name)
	if t == null:
		return false
	var s := Vector2(t.get_size()) * k
	return blit(ci, name, ((size - s) / 2.0).floor(), k, mod)

## Картинка, растянутая в прямоугольник r (для листа отчёта). false — картинки нет.
static func stretch(ci: CanvasItem, name: String, r: Rect2, mod: Color = Color.WHITE) -> bool:
	var t := tex(name)
	if t == null:
		return false
	ci.draw_texture_rect(t, Rect2(r.position.round(), r.size.round()), false, mod)
	return true

# --- Герои на экранах (кадры принятого арта, data/hero_sprites.json) ----------------

static var _hero_cfg := {}

## Нарисовать кадр анимации героя ногами в точке feet. facing 1 — вправо, -1 — влево.
## false — арта героя нет (тогда экран рисует заглушку).
static func hero(ci: CanvasItem, id: String, anim: String, frame: int, feet: Vector2, facing: int = 1, s: float = 1.0) -> bool:
	if _hero_cfg.is_empty():
		var path := "res://data/hero_sprites.json"
		var all = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		_hero_cfg = all if all is Dictionary else {"_none": true}
	if not _hero_cfg.has(id):
		return false
	var cfg: Dictionary = _hero_cfg[id]
	if not cfg.anims.has(anim):
		anim = "idle"
	var a: Dictionary = cfg.anims[anim]
	var pick: Array = a.get("pick", range(int(a.get("frames", 1))))
	var i := int(pick[posmod(frame, pick.size())]) if a.get("loop", true) else int(pick[clampi(frame, 0, pick.size() - 1)])
	var key := "%s/%s/%d" % [id, a.src, i]
	if not _cache.has(key):
		var fp := "%s%s/east/frame_%03d.png" % [cfg.folder, a.src, i]
		_cache[key] = load(fp) if ResourceLoader.exists(fp) else null
	var t: Texture2D = _cache[key]
	if t == null:
		return false
	var cv: Dictionary = cfg.canvases[a.canvas]
	var k := float(cv.scale) * s
	ci.draw_set_transform(feet.round(), 0.0, Vector2(k * facing, k))
	ci.draw_texture(t, -Vector2(cv.feet[0], cv.feet[1]))
	ci.draw_set_transform(Vector2.ZERO)
	return true

## Плавный вертикальный градиент (цвета вершин, без полос).
static func gradient(ci: CanvasItem, r: Rect2, top: Color, bottom: Color) -> void:
	ci.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([top, top, bottom, bottom]))

## Мягкое затемнение краёв экрана (сверху и снизу сильнее, по бокам слабее).
static func vignette(ci: CanvasItem, size: Vector2, a: float = 0.6, col: Color = SHADE) -> void:
	var clear := Color(col, 0.0)
	var edge := Color(col, a)
	var h := size.y * 0.35
	gradient(ci, Rect2(Vector2.ZERO, Vector2(size.x, h)), edge, clear)
	gradient(ci, Rect2(Vector2(0, size.y - h), Vector2(size.x, h)), clear, edge)
	var w := size.x * 0.18
	ci.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w, 0), Vector2(w, size.y), Vector2(0, size.y)]),
		PackedColorArray([edge, clear, clear, edge]))
	ci.draw_polygon(PackedVector2Array([Vector2(size.x - w, 0), Vector2(size.x, 0), Vector2(size.x, size.y), Vector2(size.x - w, size.y)]),
		PackedColorArray([clear, edge, edge, clear]))

# --- Фон зоны (неподвижный, для экрана загрузки) ------------------------------------

static var _zones := {}

## Слои фона зоны из data/backgrounds.json: [{tex, scale, align, tint}].
static func _zone_layers(zone: String) -> Array:
	if _zones.has(zone):
		return _zones[zone]
	var out: Array = []
	var path := "res://data/backgrounds.json"
	if FileAccess.file_exists(path):
		var all = JSON.parse_string(FileAccess.get_file_as_string(path))
		if all is Dictionary and all.has(zone):
			for ld in all[zone].get("layers", []):
				var img := String(ld.get("image", ""))
				if img == "" or not ResourceLoader.exists(img):
					continue
				var tint = ld.get("tint", [1, 1, 1])
				out.append({"tex": load(img), "scale": float(ld.get("scale", 2)), "align": String(ld.get("align", "center")),
					"tint": Color(float(tint[0]), float(tint[1]), float(tint[2]))})
	_zones[zone] = out
	return out

## Есть ли картинки фона у зоны.
static func has_zone(zone: String) -> bool:
	return not _zone_layers(zone).is_empty()

## Фон зоны на весь экран, слои чуть сдвинуты (drift, пикс.) — медленный параллакс.
## dim — насколько затемнить поверх (0..1).
static func zone_backdrop(ci: CanvasItem, zone: String, size: Vector2, drift: float = 0.0, dim: float = 0.35) -> bool:
	var layers := _zone_layers(zone)
	if layers.is_empty():
		return false
	ci.draw_rect(Rect2(Vector2.ZERO, size), SHADE)
	var i := 0
	for l in layers:
		var t: Texture2D = l.tex
		var k: float = l.scale
		var s := Vector2(t.get_size()) * k
		var y := floorf((size.y - s.y) / 2.0)
		if l.align == "bottom":
			y = size.y - s.y
		elif l.align == "top":
			y = 0.0
		# Слои ближе движутся быстрее; картинку повторяем по горизонтали.
		var x := -fposmod(drift * (0.3 + 0.35 * i), s.x)
		while x < size.x:
			ci.draw_texture_rect(t, Rect2(Vector2(roundf(x), y), s), false, l.tint)
			x += s.x
		i += 1
	if dim > 0.0:
		ci.draw_rect(Rect2(Vector2.ZERO, size), Color(SHADE, dim))
	return true
