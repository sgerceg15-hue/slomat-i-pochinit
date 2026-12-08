## Загрузчик ASCII-уровней (формат из docs/GDD.md, раздел 8).
## Читает текстовый файл уровня и строит из него тайлы.
## Строки, начинающиеся с «;», считаются комментариями.
## Метаданные комнаты лежат рядом в файле с тем же именем и расширением .json.
class_name LevelLoader
extends Node2D

signal level_loaded
## Блок получил урон, но устоял (hp_left > 0).
signal block_damaged(cell: Vector2i, type_name: String, hp_left: int)
## Блок разрушен. cause: "pickaxe" или "explosion"; from — откуда пришёл удар (для обломков).
signal block_broken(cell: Vector2i, type_name: String, cause: String, from: Vector2)
## Удар по неразрушимому блоку (коренная порода).
signal block_resisted(cell: Vector2i, type_name: String)

## Типы блоков: символ → [имя, цвет, тёмный цвет].
## Прочность и «вес» — в scripts/world/Blocks.gd.
const SOLID_TILES := {
	"d": ["dirt", Palette.DIRT, Palette.DIRT_DARK],
	"#": ["stone", Palette.STONE, Palette.STONE_DARK],
	"w": ["wood", Palette.WOOD, Palette.WOOD_DARK],
	"X": ["bedrock", Palette.BEDROCK, Palette.BEDROCK_DARK],
	"M": ["mechanism", Palette.MECHANISM, Palette.MECHANISM_DARK],
	"_": ["hatch", Palette.HATCH, Palette.WOOD_DARK],
}

## Символы, которые понадобятся на следующих этапах. Пока их просто пропускаем
## (без предупреждений), чтобы уровни можно было рисовать заранее.
## Крепи «^», мосты «=» и лестницы «H» тоже попадают в markers: их строит
## scripts/world/Supports.gd (этап 6).
## «$» — отчётная монета (этап 6б), «R» — аварийный ящик снабжения.
## Этап 6в: предметы-реакции (scripts/world/Props.gd): L лампа, T табличка,
## p плакат, h каска, c кактус, b летучая мышь, m норка крота.
## Этап 8: B бочка, D ящик с динамитом, G газовый карман (scripts/world/Explosives.gd).
## Этап 8б: C чекпоинт и E выход (scripts/game/RoomFlow.gd), ~ гнилой мост (Supports.gd).
const FUTURE_SYMBOLS := "BTCEKASP=^GRH$LphcbmD~"

@export_file("*.txt") var level_path := "res://levels/test_r00.txt"

var tile_layer: TileMapLayer
var size_tiles := Vector2i.ZERO
## Стартовые точки в пикселях (точка у ног героя, на полу клетки).
var spawns := {}
## Тип блока в каждой клетке: Vector2i → имя типа.
var cells := {}
## Оставшаяся прочность повреждённых блоков: Vector2i → hp (целые блоки не хранятся).
var damage_hp := {}
## Прочие метки (выход, чекпоинты и т. д.): символ → массив клеток.
var markers := {}
var meta := {}
## Этап 6б, защита от блокировки: клетки, которые не ломаются ничем
## (пол под выходом «E» и под аварийным ящиком «R»). Как и коренная порода,
## они служат опорой для устойчивости.
var protected := {}
## Этап 6б, антиэксплойт: блоки, поставленные героями (а не нарисованные в уровне).
## Их разрушение ресурсов не даёт.
var built := {}
## Клетки, где последний разрушенный блок был поставлен героями.
var _removed_built := {}
## Счётчик изменений блоков: растёт при каждом разрушении или установке блока.
## По нему StabilitySystem понимает, что пора пересчитать устойчивость.
var revision := 0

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
	level_path = path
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
	_protect_key_floors()
	queue_redraw()
	level_loaded.emit()

## Выход «E» пока рисуется простой жёлтой рамкой-проёмом (арт появится позже).
func _draw() -> void:
	var T := float(Palette.TILE)
	for cell in markers.get("E", []):
		var r := Rect2(Vector2(cell) * T + Vector2(4, -T + 4), Vector2(T - 8, T * 2 - 4))
		draw_rect(r, Palette.EXIT.darkened(0.6))
		draw_rect(r, Palette.EXIT, false, 3.0)
	# Неразрушимый пол под выходом и ящиком: по углам заклёпки.
	for cell in protected:
		var o := Vector2(cell) * T
		for k in [Vector2(5, 5), Vector2(T - 7, 5), Vector2(5, T - 7), Vector2(T - 7, T - 7)]:
			draw_rect(Rect2(o + k, Vector2(3, 3)), Palette.MECHANISM.lightened(0.35))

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

# --- Защита от блокировки (этап 6б) ------------------------------------------

## Пол под выходом и под аварийным ящиком не ломается: к ним всегда можно подойти.
func _protect_key_floors() -> void:
	for sym in ["E", "R"]:
		for cell in markers.get(sym, []):
			for dy in range(1, size_tiles.y):
				var below: Vector2i = cell + Vector2i(0, dy)
				if cells.has(below):
					protected[below] = true
					break

func is_protected(cell: Vector2i) -> bool:
	return protected.has(cell)

## Даст ли ресурсы разрушение блока, только что убранного из клетки cell:
## нет, если блок поставили герои (ремонт). Каждый блок разрушается один раз,
## поэтому и ресурсы за него выдаются один раз.
func yields_on_break(cell: Vector2i) -> bool:
	return not _removed_built.has(cell)

# --- Разрушение блоков (этап 4) ----------------------------------------------

## Клетка, в которой лежит точка мира.
func world_to_cell(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / Palette.TILE), floori(p.y / Palette.TILE))

## Центр клетки в координатах мира.
func cell_center(cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.5)) * Palette.TILE

func is_solid(cell: Vector2i) -> bool:
	return cells.has(cell)

func block_type(cell: Vector2i) -> String:
	return cells.get(cell, "")

## Текущая прочность блока (-1 — неразрушимый, 0 — пусто).
func block_hp(cell: Vector2i) -> int:
	if not cells.has(cell):
		return 0
	var t: String = cells[cell]
	if not Blocks.is_breakable(t) or protected.has(cell):
		return -1
	return damage_hp.get(cell, Blocks.max_hp(t))

## Наносит блоку урон. Возвращает true, если блок разрушен.
func damage_cell(cell: Vector2i, amount: int, cause: String = "pickaxe", from: Vector2 = Vector2.INF) -> bool:
	if not cells.has(cell) or amount <= 0:
		return false
	var t: String = cells[cell]
	if not Blocks.is_breakable(t) or protected.has(cell):
		block_resisted.emit(cell, t)
		return false
	var hp := block_hp(cell) - amount
	if hp > 0:
		damage_hp[cell] = hp
		block_damaged.emit(cell, t, hp)
		return false
	remove_cell(cell)
	block_broken.emit(cell, t, cause, cell_center(cell) if from == Vector2.INF else from)
	return true

## Убирает блок без эффектов (сам сигнал не шлёт).
func remove_cell(cell: Vector2i) -> void:
	if built.has(cell):
		built.erase(cell)
		_removed_built[cell] = true
	else:
		_removed_built.erase(cell)
	cells.erase(cell)
	damage_hp.erase(cell)
	tile_layer.erase_cell(cell)
	revision += 1

## Ставит целый блок типа type_name (например, "dirt") в клетку.
## by_heroes — блок поставили герои (ремонт): при разрушении он ресурсов не даст.
func set_block(cell: Vector2i, type_name: String, by_heroes: bool = false) -> void:
	var ch: String = Blocks.def(type_name).get("symbol", "")
	if not _atlas_index.has(ch):
		return
	cells[cell] = type_name
	if by_heroes:
		built[cell] = true
	else:
		built.erase(cell)
	damage_hp.erase(cell)
	tile_layer.set_cell(cell, 0, Vector2i(_atlas_index[ch], 0))
	revision += 1

func _clear() -> void:
	revision += 1
	damage_hp.clear()
	cells.clear()
	protected.clear()
	built.clear()
	_removed_built.clear()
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
	move_child(tile_layer, 0)  # трещины и прочие слои уровня рисуются поверх

func _load_meta(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}
