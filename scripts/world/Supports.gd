## Слой «support» (docs/GDD.md, раздел 4): крепи, мосты, лестницы и хрупкая
## доска Бахлана. Всё это не блоки: сквозь крепь и лестницу можно пройти,
## на мост и верх лестницы можно встать (они пропускают снизу, как полка).
##
##   Крепь (prop, «^» в уровне) — деревянная стойка от пола до потолка, высотой
##     не больше PROP_MAX_HEIGHT. Подпирает потолок: радиус PROP_RADIUS_X тайла
##     в стороны и PROP_REACH_UP тайла вверх от своей верхушки. Держит не больше
##     PROP_CAPACITY «веса» блоков (Blocks.gd), при перегрузке 1 с скрипит и
##     ломается (это считает StabilitySystem). Ломается взрывом, падающим
##     блоком и если из-под неё выбили пол.
##   Мост (bridge, «=») — доска на уровне пола. Ставится только рядом с блоком
##     или другим куском моста. Устойчивость на мосты не действует.
##   Лестница (ladder, «H») — по ней лазают (прыжок — вверх, «вниз» — вниз).
##   Хрупкая доска Бахлана (fragile) — одна, живёт FRAGILE_TIME секунд.
##   Гнилой мост (rotten, «~» в уровне, этап 8б) — старые доски над пропастью.
##     Стоит любому герою встать на доску — мост трещит ROTTEN_DELAY секунды
##     и осыпается доска за доской от того места, где наступили (ROTTEN_STEP
##     между досками). Дерева не даёт (труха), штрафа нет — он и так гнилой.
##   Грибной мост (mushroom, этап 12б) — шляпки, которые выросли из грибницы от воды
##     (scripts/logic/WaterLogic.gd, scripts/world/Caves.gd). Площадка, как мост;
##     ломается взрывом и падающим блоком, дерева не даёт, штрафа нет — дорастёт.
## Все заглушки рисуются кодом.
class_name Supports
extends Node2D

signal built(kind: String, cells: Array)
signal broken(kind: String, cells: Array)

## Слой столкновений «полок» (мосты, верх лестниц, хрупкая доска): слой 5.
const LAYER_BIT := 16
const PROP_MAX_HEIGHT := 5
const PROP_RADIUS_X := 3
const PROP_REACH_UP := 4
## Сколько «веса» держит одна крепь (земля весит 1, дерево 0,6, камень 2).
const PROP_CAPACITY := 12.0
## Цена в дереве.
const COST := {"prop": 2, "bridge": 1, "ladder": 2}
const LADDER_MAX := 5
## На сколько досок вперёд Гвоздев может нарастить мост, стоя на краю.
const BRIDGE_REACH := 6
const FRAGILE_TIME := 3.0
## Гнилой мост: через сколько секунд после шага осыпается первая доска
## и через сколько — каждая следующая.
const ROTTEN_DELAY := 0.25
const ROTTEN_STEP := 0.07

# Кадры атласа слоя.
const TILE_BRIDGE := Vector2i(0, 0)
const TILE_LADDER := Vector2i(1, 0)
const TILE_LADDER_TOP := Vector2i(2, 0)
const TILE_FRAGILE := Vector2i(3, 0)
const TILE_ROTTEN := Vector2i(4, 0)
const TILE_MUSHROOM := Vector2i(5, 0)
## Картинки построек (арт): клетки 32×32 в ряд, порядок как TILE_* выше.
const BUILD_ART := "res://art/objects/build_tiles.png"

var level: LevelLoader
## Счётчик изменений (для StabilitySystem).
var revision := 0
## Крепи: {cells: Array[Vector2i] снизу вверх, top: Vector2i, load: float, creak: float}.
## creak < 0 — не скрипит; иначе сколько секунд осталось до поломки.
var props: Array[Dictionary] = []
## Что стоит в клетке: "prop", "bridge", "ladder", "fragile".
var kind_at := {}
## Хрупкая доска: клетка и сколько ей осталось (одна на всю игру).
var fragile_cell := Vector2i(-9999, -9999)
var fragile_left := 0.0

var layer: TileMapLayer
var _time := 0.0
## Этап 8б: герои (кто наступил на гнилой мост) и доски гнилого моста,
## которые уже трещат: клетка → сколько секунд осталось до падения.
var heroes: Array = []
var rotten_timers := {}

func setup(lvl: LevelLoader) -> void:
	level = lvl
	_build_layer()
	level.block_broken.connect(_on_block_broken)
	_load_from_markers()

# --- Запросы ---------------------------------------------------------------

func has_support(cell: Vector2i) -> bool:
	return kind_at.has(cell)

func kind(cell: Vector2i) -> String:
	return kind_at.get(cell, "")

func is_ladder(cell: Vector2i) -> bool:
	return kind_at.get(cell, "") == "ladder"

## На эту клетку можно встать сверху (мост, хрупкая доска, верх лестницы).
func is_platform(cell: Vector2i) -> bool:
	var k: String = kind_at.get(cell, "")
	return k == "bridge" or k == "fragile" or k == "rotten" or k == "mushroom" \
		or (k == "ladder" and not is_ladder(cell + Vector2i.UP))

## Свободная клетка: нет ни блока, ни опоры.
func is_free(cell: Vector2i) -> bool:
	return not level.is_solid(cell) and not kind_at.has(cell)

func prop_at(cell: Vector2i) -> Dictionary:
	for p in props:
		if p.cells.has(cell):
			return p
	return {}

## Клетки, которые подпирает крепь (только область, блоки там или нет — неважно).
func prop_zone(p: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var top: Vector2i = p.top
	for dy in range(1, PROP_REACH_UP + 1):
		for dx in range(-PROP_RADIUS_X, PROP_RADIUS_X + 1):
			out.append(top + Vector2i(dx, -dy))
	return out

# --- Крепи -------------------------------------------------------------------

## Клетки будущей крепи в столбце col, если её низ в ряду bottom_row:
## снизу должен быть блок, сверху (не выше PROP_MAX_HEIGHT) — потолок.
## Пустой массив — поставить нельзя.
func prop_cells(col: int, bottom_row: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if not level.is_solid(Vector2i(col, bottom_row + 1)):
		return out
	for i in PROP_MAX_HEIGHT:
		var c := Vector2i(col, bottom_row - i)
		if level.is_solid(c):
			return out if out.size() > 0 else ([] as Array[Vector2i])
		if kind_at.has(c):
			return [] as Array[Vector2i]
		out.append(c)
	# Потолка не нашли: в чистом поле крепь не нужна.
	if level.is_solid(Vector2i(col, bottom_row - PROP_MAX_HEIGHT)):
		return out
	return [] as Array[Vector2i]

func add_prop(cells: Array[Vector2i]) -> Dictionary:
	var p := {"cells": cells, "top": cells[-1], "load": 0.0, "creak": -1.0, "age": 0.0}
	props.append(p)
	for c in cells:
		kind_at[c] = "prop"
	_changed()
	built.emit("prop", cells)
	return p

func break_prop(p: Dictionary) -> void:
	if not props.has(p):
		return
	props.erase(p)
	for c in p.cells:
		kind_at.erase(c)
	_changed()
	broken.emit("prop", p.cells)

# --- Мосты, лестницы, хрупкая доска ----------------------------------------

## Мост можно поставить в свободную клетку рядом (слева или справа)
## с блоком или другим куском моста.
func can_bridge(cell: Vector2i) -> bool:
	if not is_free(cell):
		return false
	for side in [Vector2i.LEFT, Vector2i.RIGHT]:
		var n: Vector2i = cell + side
		if level.is_solid(n) or kind_at.get(n, "") == "bridge":
			return true
	return false

func add_bridge(cell: Vector2i) -> void:
	kind_at[cell] = "bridge"
	layer.set_cell(cell, 0, TILE_BRIDGE)
	_changed()
	built.emit("bridge", [cell])

## Этап 12б: шляпка грибного моста (её выращивает Caves.gd, когда грибница намокла).
func add_mushroom(cell: Vector2i) -> bool:
	if not is_free(cell):
		return false
	kind_at[cell] = "mushroom"
	layer.set_cell(cell, 0, TILE_MUSHROOM)
	_changed()
	built.emit("mushroom", [cell])
	return true

## Клетки лестницы в столбце col, низ — ряд bottom_row (там, где ноги героя).
## Лестница растёт вверх до уступа со стороны facing (верх лестницы встаёт
## вровень с уступом), но не выше LADDER_MAX; если уступа нет — 3 клетки.
func ladder_cells(col: int, bottom_row: int, facing: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if not level.is_solid(Vector2i(col, bottom_row + 1)) and not is_platform(Vector2i(col, bottom_row + 1)):
		return out
	var height := 3
	for k in range(1, LADDER_MAX + 1):
		var front := Vector2i(col + facing, bottom_row - k)
		var below_front := Vector2i(col + facing, bottom_row - k + 1)
		if not level.is_solid(front) and level.is_solid(below_front):
			height = k
			break
	for i in height:
		var c := Vector2i(col, bottom_row - i)
		if not is_free(c):
			break
		out.append(c)
	return out

func add_ladder(cells: Array[Vector2i]) -> void:
	for c in cells:
		kind_at[c] = "ladder"
	_refresh_ladder_tiles(cells)
	_changed()
	built.emit("ladder", cells)

## Хрупкая доска Бахлана: одна, через FRAGILE_TIME секунд рассыпается.
func place_fragile(cell: Vector2i) -> bool:
	if not is_free(cell):
		return false
	if kind_at.get(fragile_cell, "") == "fragile":
		remove_support(fragile_cell)
	fragile_cell = cell
	fragile_left = FRAGILE_TIME
	kind_at[cell] = "fragile"
	layer.set_cell(cell, 0, TILE_FRAGILE)
	_changed()
	built.emit("fragile", [cell])
	return true

# --- Поломка -----------------------------------------------------------------

## Ломает то, что стоит в клетке (крепь — целиком).
func remove_support(cell: Vector2i) -> void:
	var k: String = kind_at.get(cell, "")
	if k == "":
		return
	if k == "prop":
		break_prop(prop_at(cell))
		return
	kind_at.erase(cell)
	layer.erase_cell(cell)
	if k == "ladder":
		_refresh_ladder_tiles([cell + Vector2i.UP, cell + Vector2i.DOWN])
	_changed()
	broken.emit(k, [cell])

## Взрыв ломает опоры, центр клетки которых попал в круг.
func break_in_radius(at: Vector2, radius: float) -> void:
	for c in kind_at.keys():
		if kind_at.has(c) and level.cell_center(c).distance_to(at) <= radius:
			remove_support(c)

func _on_block_broken(cell: Vector2i, _t: String, _cause: String, _from: Vector2) -> void:
	check_footing(cell)

## Из-под крепи выбили пол — крепь падает.
func check_footing(cell: Vector2i) -> void:
	for p in props.duplicate():
		if p.cells[0] + Vector2i.DOWN == cell:
			break_prop(p)

func _process(delta: float) -> void:
	_time += delta
	if not rotten_timers.is_empty() or not heroes.is_empty():
		_tick_rotten(delta)
	if kind_at.get(fragile_cell, "") == "fragile":
		fragile_left -= delta
		if fragile_left <= 0.0:
			remove_support(fragile_cell)
	for p in props:
		p.age += delta
	queue_redraw()

func _changed() -> void:
	revision += 1
	queue_redraw()

# Верхняя клетка лестницы — «полка», остальные пропускают насквозь.
func _refresh_ladder_tiles(cells: Array) -> void:
	for c in cells:
		for cc in [c + Vector2i.UP, c, c + Vector2i.DOWN]:
			if is_ladder(cc):
				layer.set_cell(cc, 0, TILE_LADDER if is_ladder(cc + Vector2i.UP) else TILE_LADDER_TOP)

# --- Загрузка из уровня ---------------------------------------------------------

func _load_from_markers() -> void:
	# «^» — клетки крепи: подряд по вертикали — одна крепь.
	var prop_marks: Array = level.markers.get("^", [])
	var seen := {}
	for c in prop_marks:
		if seen.has(c):
			continue
		var bottom: Vector2i = c
		while prop_marks.has(bottom + Vector2i.DOWN):
			bottom += Vector2i.DOWN
		var cells: Array[Vector2i] = []
		var cur := bottom
		while prop_marks.has(cur):
			cells.append(cur)
			seen[cur] = true
			cur += Vector2i.UP
		add_prop(cells)
	for c in level.markers.get("=", []):
		add_bridge(c)
	var ladder: Array[Vector2i] = []
	for c in level.markers.get("H", []):
		ladder.append(c)
	if ladder.size() > 0:
		add_ladder(ladder)
	for c in level.markers.get("~", []):
		kind_at[c] = "rotten"
		layer.set_cell(c, 0, TILE_ROTTEN)

# --- Гнилой мост (этап 8б) ---------------------------------------------------------

## Кто-то наступил на гнилую доску cell: весь пролёт начинает осыпаться
## от этого места в обе стороны.
func crumble_rotten(cell: Vector2i) -> void:
	if kind_at.get(cell, "") != "rotten" or rotten_timers.has(cell):
		return
	for dir in [Vector2i.LEFT, Vector2i.RIGHT]:
		var c: Vector2i = cell
		var i := 0
		while kind_at.get(c, "") == "rotten":
			if not rotten_timers.has(c):
				rotten_timers[c] = ROTTEN_DELAY + ROTTEN_STEP * i
			c += dir
			i += 1
	if not has_node("Creak"):
		var p := AudioStreamPlayer.new()
		p.name = "Creak"
		p.stream = Synth.creak()
		p.volume_db = -4.0
		p.bus = &"Sfx"
		add_child(p)
	get_node("Creak").play()

func _tick_rotten(delta: float) -> void:
	for h in heroes:
		if is_instance_valid(h) and h.is_on_floor():
			var under := level.world_to_cell(h.global_position + Vector2(0, 2))
			if kind_at.get(under, "") == "rotten":
				crumble_rotten(under)
	for c in rotten_timers.keys():
		rotten_timers[c] -= delta
		if rotten_timers[c] <= 0.0:
			rotten_timers.erase(c)
			if kind_at.get(c, "") == "rotten":
				remove_support(c)

# --- Рисование заглушек ---------------------------------------------------------

func _build_layer() -> void:
	var T := Palette.TILE
	var img := Image.create(T * 6, T, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_paint_plank(img, 0, Palette.WOOD, Palette.WOOD_DARK)
	_paint_ladder(img, T, false)
	_paint_ladder(img, T * 2, true)
	_paint_plank(img, T * 3, Palette.WOOD.lightened(0.25), Palette.WOOD)
	_paint_rotten(img, T * 4)
	_paint_mushroom(img, T * 5)
	# Арт PixelLab: полоса 6 клеток (мост, лестница, верх лестницы, хрупкая доска, гнилой мост, гриб).
	if ResourceLoader.exists(BUILD_ART) and not ObjectArt.disabled:
		var art: Image = (load(BUILD_ART) as Texture2D).get_image()
		if art.get_width() >= T * 6 and art.get_height() >= T:
			art.convert(Image.FORMAT_RGBA8)
			# Пустая клетка в арте — остаётся заглушка.
			for i in 6:
				var cell := art.get_region(Rect2i(i * T, 0, T, T))
				if not cell.is_invisible():
					img.fill_rect(Rect2i(i * T, 0, T, T), Color(0, 0, 0, 0))
					img.blit_rect(cell, Rect2i(0, 0, T, T), Vector2i(i * T, 0))
	var ts := TileSet.new()
	ts.tile_size = Vector2i(T, T)
	ts.add_physics_layer()
	ts.set_physics_layer_collision_layer(0, LAYER_BIT)
	var src := TileSetAtlasSource.new()
	src.texture = ImageTexture.create_from_image(img)
	src.texture_region_size = Vector2i(T, T)
	ts.add_source(src, 0)
	var h := T / 2.0
	# «Полка»: тонкая площадка сверху клетки, пропускает снизу.
	var shelf := PackedVector2Array([Vector2(-h, -h), Vector2(h, -h), Vector2(h, -h + 6), Vector2(-h, -h + 6)])
	for i in 6:
		var coords := Vector2i(i, 0)
		src.create_tile(coords)
		if coords == TILE_LADDER:
			continue
		var data := src.get_tile_data(coords, 0)
		data.add_collision_polygon(0)
		data.set_collision_polygon_points(0, 0, shelf)
		data.set_collision_polygon_one_way(0, 0, true)
	layer = TileMapLayer.new()
	layer.name = "SupportTiles"
	layer.tile_set = ts
	layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(layer)

static func _paint_plank(img: Image, x0: int, fill: Color, dark: Color) -> void:
	var T := Palette.TILE
	for x in T:
		for y in 7:
			var c := fill
			if y == 0:
				c = fill.lightened(0.2)
			elif y >= 5:
				c = dark
			img.set_pixel(x0 + x, y, c)
		if x % 11 == 3:
			img.set_pixel(x0 + x, 3, dark)
	# Подкосы под доской.
	for i in 6:
		img.set_pixel(x0 + 2 + i, 7 + i, dark)
		img.set_pixel(x0 + T - 3 - i, 7 + i, dark)

## Гнилая доска: серо-зелёная, с дырками и мхом, подкосы поломаны.
static func _paint_rotten(img: Image, x0: int) -> void:
	var T := Palette.TILE
	var fill := Palette.WOOD.lerp(Color("6f7a5a"), 0.55)
	var dark := fill.darkened(0.35)
	for x in T:
		for y in 7:
			var c := fill
			if y == 0:
				c = fill.lightened(0.15)
			elif y >= 5:
				c = dark
			# Дырки в трухлявой доске.
			if (x in [6, 7, 19, 27] and y in [2, 3]) or (x == 13 and y >= 4):
				c = Color(0, 0, 0, 0)
			img.set_pixel(x0 + x, y, c)
		if x % 5 == 1:
			img.set_pixel(x0 + x, 0, Color("7fa04a"))
	# Подкос остался только один, и тот надломлен.
	for i in 4:
		img.set_pixel(x0 + 3 + i, 7 + i, dark)

## Этап 12б: шляпка гриба — бирюзовая, в светлых пятнышках, снизу пластинки.
static func _paint_mushroom(img: Image, x0: int) -> void:
	var T := Palette.TILE
	for x in T:
		# Шляпка чуть выпуклая: по краям тоньше.
		var edge := 1 if x < 3 or x > T - 4 else 0
		for y in range(edge, 8 - edge):
			var c := Palette.MUSHROOM_CAP
			if y <= edge:
				c = Palette.MUSHROOM_CAP.lightened(0.25)
			elif y >= 6 - edge:
				c = Palette.MUSHROOM_GILLS
			img.set_pixel(x0 + x, y, c)
		if x % 4 == 1 and x > 2 and x < T - 3:
			img.set_pixel(x0 + x, 8 - edge, Palette.MUSHROOM_GILLS.darkened(0.2))
	for p in [Vector2i(5, 2), Vector2i(6, 2), Vector2i(15, 3), Vector2i(24, 2), Vector2i(25, 2), Vector2i(19, 1)]:
		img.set_pixel(x0 + p.x, p.y, Palette.MUSHROOM_SPOT)

static func _paint_ladder(img: Image, x0: int, top: bool) -> void:
	var T := Palette.TILE
	for y in T:
		for x in [6, 7, 24, 25]:
			img.set_pixel(x0 + x, y, Palette.WOOD_DARK if x == 7 or x == 25 else Palette.WOOD)
	for y in [4, 12, 20, 28]:
		for x in range(8, 24):
			img.set_pixel(x0 + x, y, Palette.WOOD)
			img.set_pixel(x0 + x, y + 1, Palette.WOOD_DARK)
	if top:
		for x in range(4, 28):
			img.set_pixel(x0 + x, 0, Palette.WOOD.lightened(0.2))
			img.set_pixel(x0 + x, 1, Palette.WOOD)

## Крепь из картинок: стойка повторяется по высоте, сверху перекладина, снизу подпятник.
func _draw_prop_art(p: Dictionary, x: float, y0: float, y1: float, creaking: bool) -> void:
	var mod := Color.WHITE
	if creaking:
		mod = Color.WHITE.lerp(Color(1.4, 0.55, 0.5), 0.5 + 0.5 * sin(_time * 20.0))
	var post := ObjectArt.texture("prop_post")
	var pw := float(post.get_width())
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	draw_texture_rect(post, Rect2(Vector2(roundf(x - pw / 2.0), y1), Vector2(pw, y0 - y1)), true, mod)
	texture_repeat = CanvasItem.TEXTURE_REPEAT_PARENT_NODE
	ObjectArt.draw(self, "prop_beam", Vector2(x, y1), 0.0, false, mod)
	ObjectArt.draw(self, "prop_foot", Vector2(x, y0), 0.0, false, mod)
	var k := clampf(p.age / 0.4, 0.0, 1.0)
	var hy := lerpf(y1 - 20.0, y1 + 10.0, k)
	if not ObjectArt.draw(self, "helmet_yellow", Vector2(x, hy + 7)):
		draw_rect(Rect2(x - 7, hy, 14, 6), Palette.BUILDER_HELMET)
		draw_rect(Rect2(x - 9, hy + 5, 18, 2), Palette.BUILDER_HELMET.darkened(0.3))
	if creaking:
		for i in 3:
			var ph := fmod(_time * 1.8 + i * 0.33, 1.0)
			draw_circle(Vector2(x + (i - 1) * 9, y1 + 16 + ph * 22), 2.0, Color(0.6, 0.85, 1.0, 1.0 - ph))

## Крепи рисуются поверх тайлов: стойка, перекладина и маленькая каска
## (гэг из GDD 7J: «крепь надевает каску»). При перегрузке краснеет, трясётся
## и «потеет» каплями.
func _draw() -> void:
	var T := float(Palette.TILE)
	for p in props:
		var bottom: Vector2i = p.cells[0]
		var top: Vector2i = p.top
		var x := (bottom.x + 0.5) * T
		var y0 := (bottom.y + 1) * T
		var y1 := top.y * T
		var creaking: bool = p.creak >= 0.0
		var jitter := sin(_time * 70.0) * 1.5 if creaking else 0.0
		var wood := Palette.WOOD
		if creaking:
			wood = wood.lerp(Color("d23c32"), 0.5 + 0.5 * sin(_time * 20.0))
		if ObjectArt.has("prop_post"):
			_draw_prop_art(p, x + jitter, y0, y1, creaking)
			continue
		# Стойка.
		draw_rect(Rect2(x - 5 + jitter, y1, 10, y0 - y1).grow(1), Palette.OUTLINE)
		draw_rect(Rect2(x - 5 + jitter, y1, 10, y0 - y1), wood)
		draw_rect(Rect2(x + 2 + jitter, y1, 3, y0 - y1), Palette.WOOD_DARK)
		# Перекладина под потолком (на всю клетку) и подпятник у пола.
		draw_rect(Rect2(x - T * 0.5, y1, T, 6).grow(1), Palette.OUTLINE)
		draw_rect(Rect2(x - T * 0.5, y1, T, 6), wood)
		draw_rect(Rect2(x - 9, y0 - 4, 18, 4), Palette.WOOD_DARK)
		# Каска на стойке: надевается в первые 0,4 с после установки.
		var k := clampf(p.age / 0.4, 0.0, 1.0)
		var hy := lerpf(y1 - 20.0, y1 + 10.0, k)
		draw_rect(Rect2(x - 7 + jitter, hy, 14, 6), Palette.BUILDER_HELMET)
		draw_rect(Rect2(x - 9 + jitter, hy + 5, 18, 2), Palette.BUILDER_HELMET.darkened(0.3))
		if creaking:
			# Капли «пота».
			for i in 3:
				var ph := fmod(_time * 1.8 + i * 0.33, 1.0)
				draw_circle(Vector2(x + (i - 1) * 9, y1 + 16 + ph * 22), 2.0, Color(0.6, 0.85, 1.0, 1.0 - ph))
	# Хрупкая доска мигает перед тем, как рассыпаться.
	if kind_at.get(fragile_cell, "") == "fragile" and fragile_left < 1.0 and fmod(_time, 0.2) < 0.1:
		draw_rect(Rect2(Vector2(fragile_cell) * T, Vector2(T, 7)), Color(1, 1, 1, 0.6))
