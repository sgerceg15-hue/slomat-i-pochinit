## Рисунок блоков (тайлсет «Блоки», art/tiles/). Только картинка, без физики:
## столкновения по-прежнему даёт слой LevelLoader.tile_layer.
##
## Каждый тип блока — одна и та же клетка 32×32, бесшовная сама с собой: в игре блок
## выглядит ровно как в Tiled (значки levels/tilesets/blocks.png — те же клетки).
## (Атлас может быть и крупнее, N×N клеток: тогда клетка берёт кусок по x mod N, y mod N.)
## Где сосед — пустота, поверх ложится кромка
## (16 масок: верх, право, низ, лево) со скруглёнными наружными углами.
##
## Атласы собирает tools/art/tilegen/build.py; здесь они склеиваются в готовые клетки
## «материал + вариант + маска» один раз за запуск игры (по материалу, когда он впервые нужен).
class_name BlockArt
extends TileMapLayer

const BASE_PATH := "res://art/tiles/blocks_base.png"
const EDGES_PATH := "res://art/tiles/blocks_edges.png"
## Порядок материалов в атласах = id тайлов в levels/tilesets/blocks.tsj.
const ORDER := ["dirt", "stone", "wood", "bedrock", "mechanism", "hatch", "cracked",
		"secret_door", "tape", "conveyor", "water_pocket", "partition", "table"]
## Прозрачные блоки: сами без кромок, а соседи считают их пустотой.
const SEE_THROUGH := ["tape"]

static var VARIANTS := 1  # период текстуры в клетках (высота blocks_base.png / 32)
static var _base: Image
static var _edges: Image
static var _textures := {}  # материал -> Texture2D (32×32 клеток: 8×8 вариантов × 16 масок)

var level: LevelLoader
var _sources := {}  # материал -> id источника в tile_set

func setup(level_ref: LevelLoader) -> void:
	level = level_ref
	name = "BlockArt"
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tile_set = TileSet.new()
	tile_set.tile_size = Vector2i(Palette.TILE, Palette.TILE)

## Перерисовать все блоки уровня.
func rebuild() -> void:
	clear()
	for c in level.cells:
		refresh(c)

## Перерисовать клетку и её 4 соседей (после того как блок сломали или поставили).
func refresh_around(cell: Vector2i) -> void:
	refresh(cell)
	for d in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
		refresh(cell + d)

func refresh(cell: Vector2i) -> void:
	var t: String = level.cells.get(cell, "")
	var src := _source_for(t)
	if src < 0:
		erase_cell(cell)
		return
	var mask := 0
	if t not in SEE_THROUGH:
		if _is_air(cell + Vector2i.UP): mask |= 1
		if _is_air(cell + Vector2i.RIGHT): mask |= 2
		if _is_air(cell + Vector2i.DOWN): mask |= 4
		if _is_air(cell + Vector2i.LEFT): mask |= 8
	var coords := Vector2i(posmod(cell.x, VARIANTS) + VARIANTS * (mask % 4),
			posmod(cell.y, VARIANTS) + VARIANTS * (mask / 4))
	var atlas := tile_set.get_source(src) as TileSetAtlasSource
	if not atlas.has_tile(coords):
		atlas.create_tile(coords)
	set_cell(cell, src, coords)

func _is_air(c: Vector2i) -> bool:
	# За краем комнаты — сплошная порода: внешние стены без кромки.
	var s := level.size_tiles
	if c.x < 0 or c.y < 0 or (s.x > 0 and c.x >= s.x) or (s.y > 0 and c.y >= s.y):
		return false
	var t: String = level.cells.get(c, "")
	return t == "" or t in SEE_THROUGH

func _source_for(t: String) -> int:
	var i := ORDER.find(t)
	if i < 0:
		return -1
	if not _sources.has(t):
		var tex := material_texture(t)
		if tex == null:
			return -1
		var src := TileSetAtlasSource.new()
		src.texture = tex
		src.texture_region_size = Vector2i(Palette.TILE, Palette.TILE)
		tile_set.add_source(src, i)
		_sources[t] = i
	return _sources[t]

static func _load_images() -> bool:
	if _base != null:
		return true
	var b = load(BASE_PATH)
	var e = load(EDGES_PATH)
	if b == null or e == null:
		push_warning("BlockArt: нет атласов блоков, остаются заглушки")
		return false
	_base = (b as Texture2D).get_image()
	_edges = (e as Texture2D).get_image()
	_base.decompress()
	_edges.decompress()
	_base.convert(Image.FORMAT_RGBA8)
	VARIANTS = maxi(1, _base.get_height() / Palette.TILE)
	_edges.convert(Image.FORMAT_RGBA8)
	return true

## Готовые клетки материала: 8×8 вариантов для каждой из 16 масок кромки.
static func material_texture(t: String) -> Texture2D:
	if _textures.has(t):
		return _textures[t]
	if not _load_images():
		return null
	var i := ORDER.find(t)
	var T := Palette.TILE
	var img := Image.create_empty(T * VARIANTS * 4, T * VARIANTS * 4, false, Image.FORMAT_RGBA8)
	var shape_row := ORDER.size()  # строка с формой (срезанные углы)
	var see_through := t in SEE_THROUGH
	for mask in 16:
		var shape := _edges.get_region(Rect2i(mask * T, shape_row * T, T, T))
		for vy in VARIANTS:
			for vx in VARIANTS:
				var dst := Vector2i((vx + VARIANTS * (mask % 4)) * T, (vy + VARIANTS * (mask / 4)) * T)
				var tile := _base.get_region(Rect2i((i * VARIANTS + vx) * T, vy * T, T, T))
				if see_through or mask == 0:
					img.blit_rect(tile, Rect2i(0, 0, T, T), dst)
				else:
					img.blit_rect_mask(tile, shape, Rect2i(0, 0, T, T), dst)
					img.blend_rect(_edges, Rect2i(mask * T, i * T, T, T), dst)
	var tex := ImageTexture.create_from_image(img)
	_textures[t] = tex
	return tex
