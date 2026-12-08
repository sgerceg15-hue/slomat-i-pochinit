## Устойчивость и обрушение (docs/GDD.md, раздел 4). Правила простые и
## одинаковые при каждом запуске:
##
## 1. Опоры: коренная порода «X», нижний ряд уровня и блоки в зоне крепи
##    (Supports.prop_zone: 3 тайла в стороны и до 4 вверх от верхушки крепи).
## 2. От опор идёт «заливка» (flood fill) по соседним блокам:
##    - блок, лежащий на подпёртом блоке или висящий под ним, держится так же,
##      как тот (пролёт тот же); над и под опорой пролёт 0;
##    - сосед слева/справа — пролёт +1.
##    Так толстый потолок не «держит сам себя»: важно, далеко ли столб до опоры.
##    Если пролёт больше предельного для материала (SPAN: земля 3, дерево 4,
##    камень 6), блок не подпёрт, даже если с края он связан с землёй.
## 3. Неподпёртый блок «шатается» shake_time (1,5 с): трясётся, сыплет пыль,
##    скрипит. Если за это время его подпёрли (поставили крепь), он успокаивается.
##    Иначе обрушивается: падает вниз по своему столбцу, бьёт героев, ломает
##    мосты, лестницы и крепи на пути, а внизу разлетается обломками
##    и ресурсами (дерево, камень).
## 4. Нагрузка на крепь — суммарный «вес» блоков в её зоне, которые без крепей
##    не держались бы (делится между крепями, если зоны перекрываются).
##    Больше PROP_CAPACITY (12) — крепь 1 с скрипит и краснеет, затем ломается.
## 5. Проверка идёт каждые check_interval (0,2 с) и сразу после любых изменений,
##    по частям: не больше cells_per_frame (200) блоков за кадр.
##    Обрушение случается, только если последняя проверка учла все изменения
##    (поэтому крепь, поставленная до конца тряски, точно успевает).
## 6. Блоки «на пределе» (пролёт равен предельному) слегка подрагивают,
##    когда рядом герой: видно, что тут лучше не копать.
class_name StabilitySystem
extends Node2D

signal shaking_started(cells: Array)
signal calmed(cells: Array)
signal collapsed(cell: Vector2i, type_name: String)
signal landed(cell: Vector2i, type_name: String)
signal hero_hit(hero: Node)
signal prop_overloaded(prop: Dictionary)
signal check_finished

## Предельный неподпёртый пролёт по горизонтали (в тайлах).
const SPAN := {"dirt": 3, "wood": 4, "stone": 6}

@export var enabled := true
@export var shake_time := 1.5
@export var creak_time := 1.0
@export var check_interval := 0.2
@export var cells_per_frame := 200
@export var fall_gravity := 1800.0
@export var fall_max_speed := 700.0

var level: LevelLoader
var supports: Supports
var debris: DebrisSystem
var drops: ResourceDrops
var heroes: Array = []

## Итог последней проверки: клетка → пролёт (только подпёртые блоки).
var supported := {}
## Подпёртые без учёта крепей.
var natural := {}
## Блоки на пределе пролёта.
var at_risk := {}
## Шатающиеся блоки: клетка → сколько осталось до обрушения.
var shaking := {}
## Падающие блоки: [{type, pos (левый верх), vy, hit (герои)}].
var falling: Array[Dictionary] = []
## Какая версия мира учтена в последней проверке (-1 — ещё не проверяли).
var checked_rev := -1
## Статистика для автотеста: больше всего блоков, обработанных за кадр.
var max_cells_in_frame := 0
var checks_done := 0

var _job: FillJob = null
var _timer := 0.0
var _time := 0.0
var _sfx: SfxBank

func setup(lvl: LevelLoader, sup: Supports, deb: DebrisSystem, drp: ResourceDrops, hero_list: Array) -> void:
	level = lvl
	supports = sup
	debris = deb
	drops = drp
	heroes = hero_list
	z_index = 2
	_sfx = SfxBank.new().setup(["creak", "crumble", "thud"], -6.0)
	add_child(_sfx)

## Текущая «версия» мира: меняется при любом изменении блоков или опор.
func world_rev() -> int:
	return level.revision + supports.revision

func is_fresh() -> bool:
	return checked_rev == world_rev()

## Проверить всё сразу, без порций (для автотестов и загрузки).
func check_now() -> void:
	_job = _new_job()
	_job.step(1 << 30)
	_finish_job()

# --- Кадр ------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if level == null or not enabled:
		return
	_time += delta
	_run_check(delta)
	_tick_shaking(delta)
	_tick_props(delta)
	_tick_falling(delta)
	queue_redraw()

func _run_check(delta: float) -> void:
	_timer -= delta
	if _job == null and (_timer <= 0.0 or not is_fresh()):
		_timer = check_interval
		_job = _new_job()
	if _job == null:
		return
	if _job.rev != world_rev():
		# Мир изменился посреди проверки — начинаем заново.
		_job = _new_job()
	var n := _job.step(cells_per_frame)
	max_cells_in_frame = maxi(max_cells_in_frame, n)
	if _job.done():
		_finish_job()

func _new_job() -> FillJob:
	var zones := {}
	for p in supports.props:
		for c in supports.prop_zone(p):
			zones[c] = true
	return FillJob.new(level, zones, world_rev())

func _finish_job() -> void:
	var job := _job
	_job = null
	if job.rev != world_rev():
		return
	supported = job.result
	natural = job.natural if job.has_props else job.result
	checked_rev = job.rev
	checks_done += 1
	_update_props()
	_update_at_risk()
	var started: Array = []
	var calm: Array = []
	for c in level.cells:
		var t: String = level.cells[c]
		if not Blocks.is_breakable(t) or level.is_protected(c):
			continue
		if not supported.has(c) and not shaking.has(c):
			shaking[c] = shake_time
			started.append(c)
	for c in shaking.keys():
		if supported.has(c) or not level.is_solid(c):
			shaking.erase(c)
			if level.is_solid(c):
				calm.append(c)
	if started.size() > 0:
		_sfx.play("creak", randf_range(0.9, 1.1))
		shaking_started.emit(started)
	if calm.size() > 0:
		calmed.emit(calm)
	check_finished.emit()

## Нагрузка на крепи: блоки в зоне крепи, которые держатся только благодаря крепям.
func _update_props() -> void:
	var cover := {}
	for p in supports.props:
		for c in supports.prop_zone(p):
			cover[c] = cover.get(c, 0) + 1
	for p in supports.props:
		var load := 0.0
		for c in supports.prop_zone(p):
			if supported.has(c) and not natural.has(c):
				load += float(Blocks.def(level.block_type(c)).get("weight", 1.0)) / cover[c]
		p.load = load
		if load > Supports.PROP_CAPACITY:
			if p.creak < 0.0:
				p.creak = creak_time
				_sfx.play("creak", 0.7)
				prop_overloaded.emit(p)
		else:
			p.creak = -1.0

func _update_at_risk() -> void:
	at_risk.clear()
	for c in supported:
		var limit: int = SPAN.get(level.block_type(c), 99)
		if supported[c] >= limit:
			at_risk[c] = true

func _tick_shaking(delta: float) -> void:
	if shaking.is_empty():
		return
	var due: Array[Vector2i] = []
	for c in shaking.keys():
		if not level.is_solid(c):
			shaking.erase(c)
			continue
		shaking[c] = maxf(shaking[c] - delta, 0.0)
		if shaking[c] <= 0.0:
			due.append(c)
	# Рушим, только если проверка учла все изменения (крепь могли поставить
	# в последний момент — тогда сначала досчитаем).
	if due.is_empty() or not is_fresh():
		return
	due.sort_custom(func(a, b): return a.y > b.y)  # нижние падают первыми
	for c in due:
		collapse(c)

func _tick_props(delta: float) -> void:
	for p in supports.props.duplicate():
		if p.creak < 0.0:
			continue
		p.creak = maxf(p.creak - delta, 0.0)
		if p.creak <= 0.0 and is_fresh():
			supports.break_prop(p)
			_spawn_prop_debris(p)

## Причина текущего обрушения (видна обработчикам сигнала collapsed): "" — блок
## потерял опору (виноваты герои), "cave_in" — обвал по таймеру в туннеле (этап 12б),
## "boss" — потолок обрушил босс (этап 13). Штраф «обрушение» — только за "".
var collapse_cause := ""

## Блок обрушивается: исчезает из сетки и падает вниз.
## cause — кто виноват (см. collapse_cause).
func collapse(c: Vector2i, cause: String = "") -> void:
	var t := level.block_type(c)
	if t == "":
		return
	shaking.erase(c)
	level.remove_cell(c)
	# Этап 6б: блок, поставленный героями, ресурсов не даёт (антиэксплойт).
	var gives := level.yields_on_break(c)
	supports.check_footing(c)
	if debris != null:
		debris.release_above(c)
	falling.append({"type": t, "pos": Vector2(c) * Palette.TILE, "vy": 0.0, "hit": [], "yield": gives})
	collapse_cause = cause
	collapsed.emit(c, t)
	collapse_cause = ""

# --- Падающие блоки ----------------------------------------------------------------

func _tick_falling(delta: float) -> void:
	var T := float(Palette.TILE)
	for f in falling.duplicate():
		f.vy = minf(f.vy + fall_gravity * delta, fall_max_speed)
		var new_y: float = f.pos.y + f.vy * delta
		var col := floori((f.pos.x + T * 0.5) / T)
		# Проверяем клетки, в которые входит нижний край блока.
		var row_from := floori((f.pos.y + T - 0.01) / T) + 1
		var row_to := floori((new_y + T - 0.01) / T)
		var landed_row := -1
		for row in range(row_from, row_to + 1):
			var cell := Vector2i(col, row)
			if supports.has_support(cell):
				supports.remove_support(cell)  # мост, лестница, крепь ломаются
				_sfx.play("thud", 0.8)
			if level.is_solid(cell):
				landed_row = row
				break
		if landed_row >= 0:
			f.pos.y = (landed_row - 1) * T
			_land(f, Vector2i(col, landed_row))
			falling.erase(f)
			continue
		f.pos.y = new_y
		_hit_heroes(f)
		if f.pos.y > level.pixel_rect().end.y + T * 4:
			falling.erase(f)

func _hit_heroes(f: Dictionary) -> void:
	var r := Rect2(f.pos + Vector2(3, 3), Vector2(Palette.TILE - 6, Palette.TILE - 6))
	for h in heroes:
		if not is_instance_valid(h) or f.hit.has(h):
			continue
		var body := Rect2(h.global_position + Vector2(-10, -54), Vector2(20, 54))
		if r.intersects(body):
			f.hit.append(h)
			var side := signf(h.global_position.x - (f.pos.x + Palette.TILE * 0.5))
			if side == 0.0:
				side = 1.0
			h.knockback(Vector2(side * 200.0, -160.0))
			hero_hit.emit(h)

func _land(f: Dictionary, below: Vector2i) -> void:
	var T := float(Palette.TILE)
	var center: Vector2 = f.pos + Vector2(T, T) * 0.5
	_hit_heroes(f)
	# Каменная глыба тяжёлая: трескает блок, на который упала.
	if f.type == "stone":
		level.damage_cell(below, 1, "collapse", center)
	if debris != null:
		var n := int(Blocks.def(f.type).get("debris", 3))
		for i in n:
			var sz := Vector2(randi_range(6, 11), randi_range(5, 9))
			debris.spawn(f.type, center + Vector2(randf_range(-10, 10), randf_range(-4, 8)), sz,
				Vector2(randf_range(-120, 120), randf_range(-160, -60)))
	if drops != null and f.get("yield", true):
		drops.drop(f.type, center)
	_sfx.play("crumble", randf_range(0.8, 1.0))
	landed.emit(below, f.type)

func _spawn_prop_debris(p: Dictionary) -> void:
	if debris == null:
		return
	for c in p.cells:
		debris.spawn("wood", level.cell_center(c), Vector2(6, 12), Vector2(randf_range(-90, 90), randf_range(-140, -40)))

# --- Рисование -----------------------------------------------------------------------

func _draw() -> void:
	if level == null:
		return
	var T := float(Palette.TILE)
	# Шатающиеся блоки: трясутся всё сильнее, сверху сыплется пыль.
	for c in shaking:
		var k: float = 1.0 - shaking[c] / shake_time
		var amp := 1.0 + 2.0 * k
		var off := Vector2(sin(_time * 55.0 + c.x * 1.7) * amp, cos(_time * 47.0 + c.y) * amp * 0.5)
		_draw_block(c, off, Color(1.0, 0.85, 0.7))
		for i in 2:
			var ph := fmod(_time * 1.6 + i * 0.5 + c.x * 0.13, 1.0)
			draw_rect(Rect2(Vector2(c.x * T + 6 + i * 16, (c.y + 1) * T + ph * 30), Vector2(3, 3)),
				Color(Palette.DUST, 1.0 - ph))
	# Блоки на пределе слегка подрагивают, если рядом герой.
	for c in at_risk:
		if shaking.has(c) or not _hero_near(level.cell_center(c), T * 2.5):
			continue
		var off := Vector2(sin(_time * 30.0 + c.x) * 0.8, 0)
		_draw_block(c, off, Color.WHITE)
	for f in falling:
		_draw_falling(f)

func _hero_near(p: Vector2, dist: float) -> bool:
	for h in heroes:
		if is_instance_valid(h) and (h.global_position + Vector2(0, -27)).distance_to(p) < dist:
			return true
	return false

func _draw_block(c: Vector2i, off: Vector2, tint: Color) -> void:
	var T := float(Palette.TILE)
	var def := Blocks.def(level.block_type(c))
	var r := Rect2(Vector2(c) * T + off, Vector2(T, T))
	draw_rect(r, Color(def.get("color", Palette.DIRT)) * tint)
	draw_rect(r, def.get("dark", Palette.DIRT_DARK), false, 2.0)

func _draw_falling(f: Dictionary) -> void:
	var T := float(Palette.TILE)
	var def := Blocks.def(f.type)
	var r := Rect2(f.pos, Vector2(T, T))
	draw_rect(r.grow(1), Palette.OUTLINE)
	draw_rect(r, def.get("color", Palette.DIRT))
	draw_rect(Rect2(r.position + Vector2(0, T - 4), Vector2(T, 4)), def.get("dark", Palette.DIRT_DARK))

# --- Заливка по частям -------------------------------------------------------------------

## Одна проверка устойчивости. Если есть крепи, идёт в два прохода:
## без крепей (чтобы знать, что держится само) и с крепями.
class FillJob:
	var level: LevelLoader
	var rev := 0
	var zones := {}
	var has_props := false
	var natural := {}
	var result := {}
	var _pass := 0          # 0 — без крепей (если крепи есть), 1 — с крепями
	var _keys: Array = []
	var _seed_i := 0
	var _span := {}
	var _queue: Array[Vector2i] = []
	var _qi := 0
	var _finished := false

	func _init(lvl: LevelLoader, zone_cells: Dictionary, r: int) -> void:
		level = lvl
		zones = zone_cells
		rev = r
		has_props = not zones.is_empty()
		_pass = 0 if has_props else 1
		_keys = level.cells.keys()

	func done() -> bool:
		return _finished

	## Обрабатывает не больше budget блоков. Возвращает, сколько обработал.
	func step(budget: int) -> int:
		var n := 0
		while n < budget and not _finished:
			if _seed_i < _keys.size():
				_seed(_keys[_seed_i])
				_seed_i += 1
			elif _qi < _queue.size():
				_visit(_queue[_qi])
				_qi += 1
			else:
				_next_pass()
			n += 1
		return n

	func _seed(c: Vector2i) -> void:
		var t := level.block_type(c)
		if t == "":
			return
		if Blocks.is_anchor(t) or level.is_protected(c) or c.y >= level.size_tiles.y - 1 or (_pass == 1 and zones.has(c)):
			_offer(c, 0)

	func _visit(c: Vector2i) -> void:
		if not level.is_solid(c):
			return
		var s: int = _span[c]
		_offer(c + Vector2i.UP, s)          # лежит на подпёртом — держится так же
		_offer(c + Vector2i.DOWN, s)        # висит под подпёртым — тоже
		_offer(c + Vector2i.LEFT, s + 1)
		_offer(c + Vector2i.RIGHT, s + 1)

	func _offer(c: Vector2i, s: int) -> void:
		var t := level.block_type(c)
		if t == "":
			return
		if Blocks.is_anchor(t) or level.is_protected(c):
			s = 0
		elif s > int(SPAN.get(t, 99)):
			return
		if _span.has(c) and _span[c] <= s:
			return
		_span[c] = s
		_queue.append(c)

	func _next_pass() -> void:
		if _pass == 0:
			natural = _span
			_span = {}
			_queue.clear()
			_qi = 0
			_seed_i = 0
			_pass = 1
		else:
			result = _span
			_finished = true
