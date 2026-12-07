## Загрузчик ASCII-уровней (формат из docs/GDD.md, раздел 8).
## Читает текстовый файл уровня и строит из него тайлы.
## Строки, начинающиеся с «;», считаются комментариями.
## Метаданные комнаты лежат рядом в файле с тем же именем и расширением .json.
class_name LevelLoader
extends Node2D

signal level_loaded

## Типы блоков: символ → [имя, цвет, тёмный цвет, твёрдый ли].
## Прочность и «вес» блоков появятся на этапе 4.
const SOLID_TILES := {
	"d": ["dirt", Palette.DIRT, Palette.DIRT_DARK],
	"#": ["stone", Palette.STONE, Palette.STONE_DARK],
	"w": ["wood", Palette.WOOD, Palette.WOOD_DARK],
	"X": ["bedrock", Palette.BEDROCK, Palette.BEDROCK_DARK],
}

## Символы, которые понадобятся на следующих этапах. Пока их просто пропускаем
## (без предупреждений), чтобы уровни можно было рисовать заранее.
const FUTURE_SYMBOLS := "BTCEKASP=^GRM"

@export_file("*.txt") var level_path := "res://levels/test_r00.txt"

var tile_layer: TileMapLayer
var size_tiles := Vector2i.ZERO
## Стартовые точки в пикселях (точка у ног героя, на полу клетки).
var spawns := {}
## Тип блока в каждой клетке: Vector2i → имя типа. Пригодится для разрушений.
var cells := {}
## Прочие метки (выход, чекпоинты и т. д.): символ → массив клеток.
var markers := {}
var meta := {}

var _atlas_index := {}

func _ready() -> void:
	if level_path != "":
		load_from_file(level_path)

func load_from_file(path: String) -> bool:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("Не найден файл уровня: %s" % path)
		return false
	var text := f.get_as_text()
	meta = _load_meta(path.get_basename() + ".json")
	load_from_text(text)
	return true

func load_from_text(text: String) -> void:
	_clear()
	_build_layer()
	var rows: Array[String] = []
	for raw in text.split("\n"):
		var line := raw.strip_edges(false, true)
		if line.begins_with(";"):
			continue
		rows.append(line)
	# Убираем пустые строки в начале и в конце файла.
	while rows.size() > 0 and rows[0] == "":
		rows.pop_front()
	while rows.size() > 0 and rows[-1] == "":
		rows.pop_back()
	var width := 0
	for y in rows.size():
		var line: String = rows[y]
		width = maxi(width, line.length())
		for x in line.length():
			_place(line[x], Vector2i(x, y))
	size_tiles = Vector2i(width, rows.size())
	level_loaded.emit()

## Размер уровня в пикселях.
func pixel_rect() -> Rect2:
	return Rect2(Vector2.ZERO, Vector2(size_tiles * Palette.TILE))

## Точка старта героя: «@» для игрока 1, «&» для игрока 2.
func get_spawn(symbol: String = "@") -> Vector2:
	if spawns.has(symbol):
		return spawns[symbol]
	return Vector2(Palette.TILE * 2, Palette.TILE * 2)

func _place(ch: String, cell: Vector2i) -> void:
	if ch == "." or ch == " ":
		return
	if SOLID_TILES.has(ch):
		var type_name: String = SOLID_TILES[ch][0]
		tile_layer.set_cell(cell, 0, Vector2i(_atlas_index[ch], 0))
		cells[cell] = type_name
		return
	if ch == "@" or ch == "&":
		# Ноги героя стоят на нижней границе клетки.
		spawns[ch] = Vector2((cell.x + 0.5) * Palette.TILE, (cell.y + 1) * Palette.TILE)
		return
	if FUTURE_SYMBOLS.contains(ch):
		if not markers.has(ch):
			markers[ch] = []
		markers[ch].append(cell)
		return
	push_warning("Неизвестный символ «%s» в уровне, клетка %s" % [ch, cell])

func _clear() -> void:
	cells.clear()
	spawns.clear()
	markers.clear()
	if tile_layer:
		tile_layer.queue_free()
		tile_layer = null

## Создаёт слой тайлов и набор тайлов из процедурных заглушек.
func _build_layer() -> void:
	var colors: Array = []
	var i := 0
	for ch in SOLID_TILES:
		colors.append([SOLID_TILES[ch][1], SOLID_TILES[ch][2]])
		_atlas_index[ch] = i
		i += 1
	var tex := ImageTexture.create_from_image(ProceduralSprites.tile_atlas(colors))

	var ts := TileSet.new()
	ts.tile_size = Vector2i(Palette.TILE, Palette.TILE)
	ts.add_physics_layer()
	var src := TileSetAtlasSource.new()
	src.texture = tex
	src.texture_region_size = Vector2i(Palette.TILE, Palette.TILE)
	ts.add_source(src, 0)
	var h := Palette.TILE / 2.0
	var square := PackedVector2Array([Vector2(-h, -h), Vector2(h, -h), Vector2(h, h), Vector2(-h, h)])
	for n in colors.size():
		var coords := Vector2i(n, 0)
		src.create_tile(coords)
		var data := src.get_tile_data(coords, 0)
		data.add_collision_polygon(0)
		data.set_collision_polygon_points(0, 0, square)

	tile_layer = TileMapLayer.new()
	tile_layer.name = "Solid"
	tile_layer.tile_set = ts
	tile_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(tile_layer)

func _load_meta(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}
