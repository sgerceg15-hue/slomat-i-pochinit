## Загрузчик уровней. Два формата, результат одинаковый:
##   1) Карта Tiled (.tmj, этап 10) — основной формат комнат. Слой тайлов «Блоки»
##      (земля, камень, дерево...), слой тайлов «Постройки» (крепи, мосты, лестницы,
##      гнилой мост) и слой объектов «Объекты» (герои, флажки, выход, бочки, знаки,
##      секреты...). Какой символ у тайла, игра узнаёт из набора тайлов
##      (levels/tilesets/*.tsj, свойство "symbol"), так что карту можно рисовать
##      в Tiled как угодно. Прямоугольный объект закрывает все клетки под собой
##      (например, секрет «secret» на всю комнату-тайник). Свойства объекта
##      (например, dir у знака «выход») доступны через object_props; у тайл-объекта
##      туда же попадают настройки его тайла из набора (этап 11: range, fine... у врагов),
##      если объект не задал свои.
##      Метаданные комнаты — свойства карты (docs/TILED.md).
##   2) ASCII-текст (формат из docs/GDD.md, раздел 8) — для автотестов и быстрых
##      набросков. Строки, начинающиеся с «;», — комментарии.
## Метаданные можно положить и рядом в .json с тем же именем (свойства карты Tiled
## важнее).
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
	# Этап 10, секреты: трещиноватая стена (ломается с одного удара) и дверь тайника
	# (не ломается, открывается рычагом «не вскрывать»). Подсказки рисует Secrets.gd.
	"q": ["cracked", Palette.CRACKED, Palette.CRACKED_DARK],
	"O": ["secret_door", Palette.SECRET_DOOR, Palette.BEDROCK_DARK],
	# Этап 12 (scripts/world/Machines.gd): ограждающая лента «t» (не ломается, убирает
	# её только принятая «Форма 27-Б») и конвейер «оптимизации» «Z» (пол, который возит).
	"t": ["tape", Palette.TAPE, Palette.TAPE_DARK],
	"Z": ["conveyor", Palette.CONVEYOR, Palette.CONVEYOR_DARK],
	# Этап 12б (scripts/world/Caves.gd): водяной карман «o» — сломали, полилась вода.
	"o": ["water_pocket", Palette.WATER_POCKET, Palette.WATER_POCKET_DARK],
	# Этап 12в (scripts/world/Offices.gd): перегородка «I» и стол переговоров «-».
	"I": ["partition", Palette.PARTITION, Palette.PARTITION_DARK],
	"-": ["table", Palette.TABLE, Palette.TABLE_DARK],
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
## Этап 10: знаки-пиктограммы (scripts/world/Props.gd): n «не взрывать», e «выход»
## со стрелкой, k «перекур» с гномами, v рычаг «не вскрывать», u плакат «охрана
## труда», z спящий крот; S — секрет (scripts/world/Secrets.gd).
## Этап 12: F окошко «Форма 27-Б», Y лифт, W лебёдка, g шестерёнка (scripts/world/Machines.gd).
## Этап 12б: s споры, f грибница, j бикфордов шнур, x взрывная машинка, Q начало обвала
## (scripts/world/Caves.gd).
## Этап 12в: N дверь кабинета, U унитаз-трон, J кресло, % заготовка капкана (scripts/world/Offices.gd).
## Этап 13: * босс Крот-Прораб, 0 глыба в потолке (scripts/world/Boss.gd).
const FUTURE_SYMBOLS := "BTCEKASP=^GRH$LphcbmD~nekvuzFYWgsfjxQNUJ%*0y"

@export_file("*.tmj", "*.txt") var level_path := "res://levels/test_r00.tmj"

var tile_layer: TileMapLayer
## Рисунок блоков (тайлсет art/tiles/): tile_layer остаётся для столкновений.
var block_art: BlockArt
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
## Этап 10: свойства объектов из Tiled: клетка → {имя свойства: значение}.
var object_props := {}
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
## Этап 11: gid тайла → его свойства-настройки по умолчанию (без symbol и description).
var _gid_props := {}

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
	if path.get_extension().to_lower() == "tmj":
		return load_from_tiled(text, path.get_base_dir())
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
	_finish_load()

func _finish_load() -> void:
	# Метки — в порядке чтения (сверху вниз, слева направо), как в ASCII:
	# от этого зависит, например, какой флажок первый.
	for sym in markers:
		markers[sym].sort_custom(func(a, b): return a.y < b.y or (a.y == b.y and a.x < b.x))
	_protect_key_floors()
	if block_art:
		block_art.rebuild()
	queue_redraw()
	level_loaded.emit()

# --- Карты Tiled (этап 10) --------------------------------------------------------

## Читает карту Tiled в формате JSON (.tmj). base_dir — папка карты (для наборов тайлов).
func load_from_tiled(text: String, base_dir: String = "res://levels") -> bool:
	var map = JSON.parse_string(text)
	if not (map is Dictionary) or map.get("orientation", "orthogonal") != "orthogonal":
		push_error("Карта Tiled не читается (нужен JSON .tmj, ортогональная): %s" % level_path)
		return false
	_clear()
	_build_layer()
	var tw := float(map.get("tilewidth", Palette.TILE))
	var th := float(map.get("tileheight", Palette.TILE))
	if int(tw) != Palette.TILE or int(th) != Palette.TILE:
		push_warning("Размер тайла в карте %dx%d, игра ждёт %d" % [tw, th, Palette.TILE])
	# Наборы тайлов: gid → символ, и класс → символ (для прямоугольников и точек).
	var gid_symbol := {}
	var class_symbol := {}
	# Этап 11: настройки тайла по умолчанию (например, range у врагов) — объект
	# получает их, если не задал свои.
	_gid_props.clear()
	for ts in map.get("tilesets", []):
		var first := int(ts.get("firstgid", 1))
		var data: Dictionary = ts
		if ts.has("source"):
			var src_path := base_dir.path_join(String(ts.source))
			var parsed = JSON.parse_string(FileAccess.get_file_as_string(src_path)) if FileAccess.file_exists(src_path) else null
			if not (parsed is Dictionary):
				push_error("Не найден набор тайлов: %s" % src_path)
				continue
			data = parsed
		for tile in data.get("tiles", []):
			var sym := String(_props_of(tile).get("symbol", ""))
			if sym == "":
				continue
			gid_symbol[first + int(tile.get("id", 0))] = sym
			var defaults := _props_of(tile)
			defaults.erase("symbol")
			defaults.erase("description")
			if not defaults.is_empty():
				_gid_props[first + int(tile.get("id", 0))] = defaults
			var cls := String(tile.get("type", tile.get("class", "")))
			if cls != "":
				class_symbol[cls] = sym
	meta.merge(_meta_from_props(_props_of(map)), true)
	var w := int(map.get("width", 0))
	var h := int(map.get("height", 0))
	size_tiles = Vector2i(w, h)
	for layer in map.get("layers", []):
		_tiled_layer(layer, gid_symbol, class_symbol, w)
	_finish_load()
	return true

const GID_MASK := 0x0FFFFFFF   # без битов отражения/поворота

func _tiled_layer(layer: Dictionary, gid_symbol: Dictionary, class_symbol: Dictionary, w: int) -> void:
	if not layer.get("visible", true):
		return
	match String(layer.get("type", "")):
		"group":
			for sub in layer.get("layers", []):
				_tiled_layer(sub, gid_symbol, class_symbol, w)
		"tilelayer":
			var data = layer.get("data", [])
			if not (data is Array):
				push_error("Слой «%s»: сохраняйте тайлы как CSV (Карта → Свойства → Формат слоя)" % layer.get("name", ""))
				return
			var lw := int(layer.get("width", w))
			var off := Vector2i(int(layer.get("x", 0)), int(layer.get("y", 0)))
			for i in data.size():
				var g := int(data[i]) & GID_MASK
				if g == 0:
					continue
				var sym: String = gid_symbol.get(g, "")
				if sym == "":
					push_warning("Слой «%s»: у тайла %d нет свойства symbol" % [layer.get("name", ""), g])
					continue
				_place(sym, off + Vector2i(i % lw, i / lw))
		"objectgroup":
			for obj in layer.get("objects", []):
				_tiled_object(obj, gid_symbol, class_symbol)

func _tiled_object(obj: Dictionary, gid_symbol: Dictionary, class_symbol: Dictionary) -> void:
	if not obj.get("visible", true):
		return
	var T := float(Palette.TILE)
	var sym := ""
	var cls := String(obj.get("type", obj.get("class", "")))
	var props := _props_of(obj)
	if obj.has("gid") and _gid_props.has(int(obj.gid) & GID_MASK):
		var merged: Dictionary = _gid_props[int(obj.gid) & GID_MASK].duplicate()
		merged.merge(props, true)
		props = merged
	if props.has("symbol"):
		sym = String(props.symbol)
	elif obj.has("gid"):
		sym = gid_symbol.get(int(obj.gid) & GID_MASK, "")
	if sym == "" and cls != "":
		sym = class_symbol.get(cls, "")
	if sym == "":
		push_warning("Объект «%s» (%s): неизвестный вид" % [obj.get("name", ""), cls])
		return
	var x := float(obj.get("x", 0))
	var y := float(obj.get("y", 0))
	var ow := float(obj.get("width", 0))
	var oh := float(obj.get("height", 0))
	var cells_to: Array[Vector2i] = []
	if obj.has("gid"):
		# Тайл-объект: x, y — левый нижний угол.
		cells_to.append(Vector2i(floori((x + ow * 0.5) / T), floori((y - oh * 0.5) / T)))
	elif ow > 1.0 and oh > 1.0:
		# Прямоугольник — все клетки, которые он закрывает больше чем наполовину.
		for cy in range(roundi(y / T), maxi(roundi((y + oh) / T), roundi(y / T) + 1)):
			for cx in range(roundi(x / T), maxi(roundi((x + ow) / T), roundi(x / T) + 1)):
				cells_to.append(Vector2i(cx, cy))
	else:
		cells_to.append(Vector2i(floori(x / T), floori(y / T)))
	for c in cells_to:
		_place(sym, c)
		if not props.is_empty():
			object_props[c] = props

static func _props_of(d: Dictionary) -> Dictionary:
	var out := {}
	var p = d.get("properties", [])
	if p is Array:
		for e in p:
			if e is Dictionary and e.has("name"):
				out[String(e.name)] = e.get("value")
	elif p is Dictionary:
		out = p.duplicate()
	return out

## Свойства карты → метаданные комнаты: start_dynamite → start_resources.dynamite,
## need_wood → required_budget.wood, earn_first — через запятую; строки в виде
## JSON ({...} или [...]) читаются как JSON.
static func _meta_from_props(props: Dictionary) -> Dictionary:
	var out := {}
	for k in props:
		var v = props[k]
		if k.begins_with("start_") or k.begins_with("need_"):
			var key := "start_resources" if k.begins_with("start_") else "required_budget"
			if not out.has(key):
				out[key] = {}
			out[key][k.substr(k.find("_") + 1)] = float(v)   # как числа из .json
		elif k == "earn_first" and v is String:
			var arr: Array = []
			for part in v.split(",", false):
				arr.append(part.strip_edges())
			out[k] = arr
		elif v is String and (v.begins_with("{") or v.begins_with("[")):
			var parsed = JSON.parse_string(v)
			out[k] = parsed if parsed != null else v
		else:
			out[k] = v
	return out

## Выход «E» пока рисуется простой жёлтой рамкой-проёмом (арт появится позже).
func _draw() -> void:
	var T := float(Palette.TILE)
	for cell in markers.get("E", []):
		if ObjectArt.draw(self, "exit_door", Vector2((cell.x + 0.5) * T, (cell.y + 1) * T)):
			continue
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
	if block_art:
		block_art.refresh_around(cell)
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
	if block_art:
		block_art.refresh_around(cell)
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
	object_props.clear()
	if tile_layer:
		tile_layer.queue_free()
		tile_layer = null
	if block_art:
		block_art.queue_free()
		block_art = null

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
	# Настоящий арт блоков. Если атласы на месте, заглушки становятся невидимыми
	# (слой с заглушками остаётся: на нём столкновения).
	if BlockArt.material_texture("bedrock") != null:
		block_art = BlockArt.new()
		block_art.setup(self)
		add_child(block_art)
		move_child(block_art, 1)
		tile_layer.self_modulate = Color(1, 1, 1, 0)

func _load_meta(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}
