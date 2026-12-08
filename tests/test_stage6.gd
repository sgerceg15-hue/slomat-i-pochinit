## Автотест этапа 6: запускается без окна.
##   godot --headless --path . res://tests/test_stage6.tscn
## Проверяет устойчивость (пролёты земли, дерева и камня, висячие и лежачие
## блоки), обрушение без крепей и устойчивость с крепями, крепь «в последний
## момент», перегрузку крепи, проверку порциями (≤200 блоков за кадр),
## повторяемость, ресурсы из обломков, общий запас, постройки Гвоздева
## (крепь, мост, лестница), слабые кирку и динамит Гвоздева, хрупкую доску
## Бахлана, взрыв крепи и комнату «Подпорки».
## Код выхода 0 — всё хорошо, 1 — есть ошибки.
extends Node

const T := Palette.TILE
const W := 70
const FLOOR_ROW := 12
const FLOOR_Y := FLOOR_ROW * T
## Зал: стены из коренной породы в столбцах 20 и 34 (ряды 3–11), потолок строим сами.
const HALL_L := 20
const HALL_R := 34

var failures := 0
var main: Node
var level: LevelLoader
var bahlan: Demolisher
var gvozdev: Builder
var party: Party
var stability: StabilitySystem
var supports: Supports
var stock: Stock
var drops: ResourceDrops
var frame_no := 0

func _physics_process(_d: float) -> void:
	frame_no += 1

func _ready() -> void:
	_write_level()
	await _open("user://test_stage6.txt")
	await _test_spans()
	await _test_ceiling_collapses()
	await _test_ceiling_with_prop()
	await _test_prop_last_moment()
	await _test_overload()
	await _test_chunked()
	await _test_repeatable()
	await _test_resources()
	await _test_stock_dynamite()
	await _test_builder_prop()
	await _test_builder_bridge()
	await _test_builder_ladder()
	await _test_builder_weak_tools()
	await _test_fragile_platform()
	await _test_explosion_breaks_prop()
	await _close()
	await _open("res://levels/test_r02.tmj")
	await _test_room_shelf()
	await _test_room_pillar_no_props()
	await _close()
	await _open("res://levels/test_r02.tmj")
	await _test_room_pillar_with_prop()
	await _close()
	print("")
	if failures == 0:
		print("ЭТАП 6: ВСЕ ПРОВЕРКИ ПРОЙДЕНЫ")
	else:
		print("ЭТАП 6: ОШИБОК: %d" % failures)
	get_tree().quit(1 if failures > 0 else 0)

# --- Помощники -------------------------------------------------------------------

func _write_level() -> void:
	var rows: Array[String] = []
	for y in FLOOR_ROW + 2:
		var line := ""
		for x in W:
			var ch := "."
			if x == 0 or x == W - 1 or y == 0 or y == FLOOR_ROW + 1:
				ch = "X"
			elif y == FLOOR_ROW:
				ch = "." if x >= 62 and x <= 64 else "d"   # яма под мост
			elif (x == HALL_L or x == HALL_R) and y >= 3:
				ch = "X"                                    # стены зала
			elif x == 12 and y >= 9:
				ch = "X"                                    # стенка в 3 тайла под лестницу
			elif x == 40 and y == 5:
				ch = "X"                                    # «гвоздь» для пролётов
			elif y == FLOOR_ROW - 1 and x == 3:
				ch = "@"
			elif y == FLOOR_ROW - 1 and x == 1:
				ch = "&"
			line += ch
		rows.append(line)
	var f := FileAccess.open("user://test_stage6.txt", FileAccess.WRITE)
	f.store_string("\n".join(rows))
	f.close()

func _open(path: String) -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.get_node("Level").level_path = path
	add_child(main)
	level = main.get_node("Level")
	bahlan = main.get_node("Bahlan")
	gvozdev = main.get_node("Gvozdev")
	party = main.get_node("Party")
	stability = main.get_node("Stability")
	supports = main.get_node("Supports")
	stock = main.get_node("Stock")
	drops = main.get_node("Drops")
	await frames(20)

func _close() -> void:
	release_all()
	main.queue_free()
	await frames(3)

func check(ok: bool, what: String) -> void:
	print(("  OK    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1

func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func release_all() -> void:
	for a in InputMap.get_actions():
		if not String(a).begins_with("ui_"):
			Input.action_release(a)

func tap(action: String) -> void:
	Input.action_press(action)
	await frames(2)
	Input.action_release(action)
	await frames(2)

func hold(action: String, n: int) -> void:
	Input.action_press(action)
	await frames(n)
	Input.action_release(action)

## Герои в сторонке, чтобы не мешали (и не попадали под обвалы).
func park() -> void:
	release_all()
	bahlan.teleport(Vector2(5.5 * T, FLOOR_Y))
	gvozdev.teleport(Vector2(3.5 * T, FLOOR_Y))
	await frames(2)

## Убирает блоки и опоры в прямоугольнике (включительно).
func clear_rect(x0: int, y0: int, x1: int, y1: int) -> void:
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var c := Vector2i(x, y)
			if supports.has_support(c):
				supports.remove_support(c)
			if level.is_solid(c):
				level.remove_cell(c)
			stability.shaking.erase(c)

func fill(x0: int, y0: int, x1: int, y1: int, type_name: String) -> void:
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			level.set_block(Vector2i(x, y), type_name)

## Ждём, пока всё упадёт и проверка устойчивости догонит мир.
func settle(max_frames: int = 300) -> void:
	var n := 0
	while n < max_frames and (not stability.falling.is_empty() or not stability.is_fresh()):
		await frames(1)
		n += 1

## Зал без потолка и без крепей.
func reset_hall() -> void:
	clear_rect(HALL_L + 1, 1, HALL_R - 1, FLOOR_ROW - 1)
	for p in supports.props.duplicate():
		supports.break_prop(p)
	drops.items.clear()
	await settle()

func solid_count(x0: int, y0: int, x1: int, y1: int) -> int:
	var n := 0
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			if level.is_solid(Vector2i(x, y)):
				n += 1
	return n

func prop_cells(col: int) -> Array[Vector2i]:
	return supports.prop_cells(col, FLOOR_ROW - 1)

## Бросаем Гвоздева в бой: он активный герой, стоит в клетке tx.
func as_gvozdev(tx: float, facing: int, feet_y: float = FLOOR_Y) -> void:
	release_all()
	if party.active_hero() != gvozdev:
		await tap("switch_hero")
	gvozdev.teleport(Vector2((tx + 0.5) * T, feet_y))
	gvozdev.facing = facing
	await frames(4)

func as_bahlan(tx: float, facing: int) -> void:
	release_all()
	if party.active_hero() != bahlan:
		await tap("switch_hero")
	bahlan.teleport(Vector2((tx + 0.5) * T, FLOOR_Y))
	bahlan.facing = facing
	await frames(4)

# --- Правила устойчивости ---------------------------------------------------------

func _test_spans() -> void:
	print("Пролёты и опоры:")
	await park()
	# От «гвоздя» из коренной породы (40,5) вправо: земля держится 3, дерево 4, камень 6.
	for case in [["dirt", 3], ["wood", 4], ["stone", 6]]:
		clear_rect(41, 5, 50, 5)
		fill(41, 5, 41 + case[1], 5, case[0])
		stability.check_now()
		var ok := true
		for i in range(1, case[1] + 1):
			ok = ok and stability.supported.has(Vector2i(40 + i, 5))
		var last_ok: bool = not stability.supported.has(Vector2i(41 + case[1], 5))
		check(ok and last_ok, "%s: пролёт %d держится, %d-й блок — нет" % [case[0], case[1], case[1] + 1])
	clear_rect(41, 5, 50, 5)
	# Висит под коренной породой — держится; лежит на полу — держится; в воздухе — нет.
	fill(40, 6, 40, 8, "dirt")
	fill(45, 9, 45, 11, "dirt")
	fill(50, 3, 50, 3, "dirt")
	stability.check_now()
	check(stability.supported.has(Vector2i(40, 8)), "столбик земли висит под коренной породой")
	check(stability.supported.has(Vector2i(45, 9)), "столбик земли стоит на полу")
	check(not stability.supported.has(Vector2i(50, 3)) and stability.shaking.has(Vector2i(50, 3)),
		"блок в воздухе не подпёрт и шатается")
	# Блок на пределе пролёта — «на грани», подрагивает рядом с героем.
	fill(41, 5, 43, 5, "dirt")
	stability.check_now()
	check(stability.at_risk.has(Vector2i(43, 5)) and not stability.at_risk.has(Vector2i(42, 5)),
		"блок на пределе пролёта помечен «на грани»")
	clear_rect(40, 6, 50, 11)
	clear_rect(41, 3, 50, 5)
	await settle()

func _test_ceiling_collapses() -> void:
	print("Потолок без крепей рушится:")
	await reset_hall()
	release_all()
	# Бахлан стоит под серединой зала.
	bahlan.teleport(Vector2(27.5 * T, FLOOR_Y))
	var hits := [0]
	var on_hit := func(h): if h == bahlan: hits[0] += 1
	stability.hero_hit.connect(on_hit)
	fill(HALL_L + 1, 6, HALL_R - 1, 6, "dirt")     # 13 блоков, пролёт 3 от каждой стены
	stability.check_now()
	var mid := range(HALL_L + 4, HALL_R - 3)        # 24..30 — дальше 3 от стен
	var all_shake := true
	for x in mid:
		all_shake = all_shake and stability.shaking.has(Vector2i(x, 6))
	check(all_shake and stability.shaking.size() == mid.size(),
		"середина потолка (%d блоков) шатается, края у стен — нет" % mid.size())
	await frames(int(stability.shake_time * 60) - 6)
	check(solid_count(24, 6, 30, 6) == 7, "%.1f с шатается, ещё не упал" % (stability.shake_time - 0.1))
	await frames(14)
	check(solid_count(24, 6, 30, 6) == 0, "через %.1f с обрушился" % stability.shake_time)
	check(solid_count(21, 6, 23, 6) == 3 and solid_count(31, 6, 33, 6) == 3, "края у стен остались")
	await settle()
	check(hits[0] >= 1, "падающий блок попал в Бахлана (%d)" % hits[0])
	stability.hero_hit.disconnect(on_hit)
	await park()

func _test_ceiling_with_prop() -> void:
	print("С крепью потолок держится:")
	await reset_hall()
	fill(HALL_L + 1, 6, HALL_R - 1, 6, "dirt")
	supports.add_prop(prop_cells(27))
	stability.check_now()
	check(stability.shaking.is_empty(), "с крепью в середине ничего не шатается")
	check(supports.props[0].load > 0.0 and supports.props[0].load <= Supports.PROP_CAPACITY,
		"нагрузка на крепь %.1f (не больше %d)" % [supports.props[0].load, int(Supports.PROP_CAPACITY)])
	await frames(150)
	check(solid_count(HALL_L + 1, 6, HALL_R - 1, 6) == 13, "через 2,5 с потолок цел")
	# Две крепи делят нагрузку двухрядного потолка.
	await reset_hall()
	fill(HALL_L + 1, 5, HALL_R - 1, 6, "dirt")
	supports.add_prop(prop_cells(25))
	supports.add_prop(prop_cells(29))
	stability.check_now()
	var loads: Array = supports.props.map(func(p): return snappedf(p.load, 0.1))
	check(stability.shaking.is_empty() and supports.props.all(func(p): return p.creak < 0.0),
		"двухрядный потолок держат две крепи (нагрузки %s)" % [loads])

func _test_prop_last_moment() -> void:
	print("Крепь в последний момент:")
	await reset_hall()
	fill(HALL_L + 1, 6, HALL_R - 1, 6, "dirt")
	stability.check_now()
	check(stability.shaking.size() == 7, "потолок шатается")
	await frames(int(stability.shake_time * 60) - 2)   # за 0,03 с до обрушения
	supports.add_prop(prop_cells(27))
	await frames(30)
	check(solid_count(HALL_L + 1, 6, HALL_R - 1, 6) == 13 and stability.shaking.is_empty(),
		"крепь, поставленная за 0,03 с до конца тряски, спасла потолок")
	# Поздно: сначала обрушилось, потом поставили — упавшее не возвращается.
	await reset_hall()
	fill(HALL_L + 1, 6, HALL_R - 1, 6, "dirt")
	stability.check_now()
	await frames(int(stability.shake_time * 60) + 6)
	var cells := prop_cells(27)
	check(cells.is_empty(), "после обрушения крепь ставить уже некуда (потолка нет)")

func _test_overload() -> void:
	print("Перегрузка крепи:")
	await reset_hall()
	fill(HALL_L + 1, 5, HALL_R - 1, 6, "dirt")   # 2 ряда: 14 блоков держатся только крепью
	var p := supports.add_prop(prop_cells(27))
	var over := [0]
	stability.prop_overloaded.connect(func(_p): over[0] += 1)
	stability.check_now()
	check(p.load > Supports.PROP_CAPACITY, "нагрузка %.0f больше %d" % [p.load, int(Supports.PROP_CAPACITY)])
	check(over[0] == 1 and p.creak > 0.0, "крепь скрипит и краснеет")
	check(stability.shaking.is_empty(), "пока крепь цела, потолок не шатается")
	await frames(int(stability.creak_time * 60) - 6)
	check(supports.props.has(p), "через %.1f с ещё держит" % (stability.creak_time - 0.1))
	await frames(14)
	check(not supports.props.has(p), "через %.0f с сломалась" % stability.creak_time)
	await frames(int(stability.shake_time * 60) + 20)
	check(solid_count(24, 5, 30, 6) == 0, "и потолок над ней обрушился")
	await settle()

func _test_chunked() -> void:
	print("Проверка порциями:")
	await reset_hall()
	fill(41, 1, 60, 11, "dirt")   # 220 блоков сверх уровня
	stability.max_cells_in_frame = 0
	var before := stability.checks_done
	var f0 := frame_no
	while stability.checks_done == before and frame_no - f0 < 120:
		await frames(1)
	var took := frame_no - f0
	check(stability.max_cells_in_frame <= stability.cells_per_frame,
		"за кадр не больше %d блоков (было %d)" % [stability.cells_per_frame, stability.max_cells_in_frame])
	check(took >= 3, "большая проверка заняла %d кадров" % took)
	check(level.cells.size() > stability.cells_per_frame * 2, "блоков в уровне %d" % level.cells.size())
	clear_rect(41, 1, 60, 11)
	await settle()

func _collapse_log() -> Array:
	await reset_hall()
	await park()
	fill(HALL_L + 1, 5, HALL_R - 1, 6, "dirt")
	var log: Array = []
	var f0 := frame_no
	var on_c := func(c, _t): log.append([frame_no - f0, c])
	stability.collapsed.connect(on_c)
	stability.check_now()
	await frames(150)
	await settle()
	stability.collapsed.disconnect(on_c)
	return log

func _test_repeatable() -> void:
	print("Повторяемость:")
	var a: Array = await _collapse_log()
	var b: Array = await _collapse_log()
	check(a.size() == 14, "обрушилось 14 блоков (%d)" % a.size())
	check(a == b, "второй раз — те же блоки в те же кадры")

# --- Ресурсы и запас -----------------------------------------------------------------

func _test_resources() -> void:
	print("Ресурсы из обломков:")
	await reset_hall()
	stock.reset({"dynamite": 0, "wood": 0, "stone": 0})
	await as_bahlan(14.0, 1)
	level.set_block(Vector2i(15, 11), "wood")
	level.set_block(Vector2i(16, 11), "stone")
	level.set_block(Vector2i(17, 11), "dirt")
	await settle()
	level.damage_cell(Vector2i(15, 11), 99)
	check(drops.count("wood") == 1, "из дерева выпало дерево")
	level.damage_cell(Vector2i(16, 11), 99)
	check(drops.count("stone") == 1, "из камня выпал камень")
	level.damage_cell(Vector2i(17, 11), 99)
	check(drops.count() == 2, "из земли ничего не выпало")
	await frames(20)
	await hold("p1_right", 40)
	await frames(10)
	check(stock.count("wood") == 1 and stock.count("stone") == 1,
		"Бахлан подобрал (дерево %d, камень %d)" % [stock.count("wood"), stock.count("stone")])
	# Гвоздев тоже подбирает; обрушенный деревянный блок тоже даёт дерево.
	await as_gvozdev(26.0, 1)
	fill(HALL_L + 1, 6, HALL_R - 1, 6, "wood")   # дерево держится 4: середина (25–29) рухнет
	stability.check_now()
	await frames(int(stability.shake_time * 60) + 60)
	await settle()
	check(stock.count("wood") >= 2, "Гвоздев подобрал дерево из обрушения (запас %d)" % stock.count("wood"))
	await park()
	await reset_hall()

func _test_stock_dynamite() -> void:
	print("Шашки из общего запаса:")
	await as_bahlan(8.0, -1)
	stock.reset({"dynamite": 1, "wood": 0, "stone": 2})
	await tap("p1_throw")
	await frames(10)
	check(stock.count("dynamite") == 0, "шашка взята из запаса")
	await tap("p1_throw")
	await frames(10)
	check(stock.count("stone") == 0 and get_tree().get_nodes_in_group("dynamite").size() == 2,
		"нет шашек — Бахлан собрал шашку из 2 камней")
	await tap("p1_throw")
	await frames(10)
	check(get_tree().get_nodes_in_group("dynamite").size() == 2, "нет ни шашек, ни камня — бросать нечего")
	await park()
	await frames(150)
	stock.reset({"dynamite": 5, "wood": 10, "stone": 0})

# --- Гвоздев строит --------------------------------------------------------------------

func _test_builder_prop() -> void:
	print("Гвоздев ставит крепь:")
	await reset_hall()
	fill(HALL_L + 1, 6, HALL_R - 1, 6, "dirt")
	stock.reset({"dynamite": 5, "wood": 3, "stone": 0})
	await as_gvozdev(28.0, -1)
	stability.check_now()
	await tap("p1_build")
	check(supports.props.size() == 1 and supports.props[0].cells[0] == Vector2i(27, FLOOR_ROW - 1),
		"крепь встала перед Гвоздевым (столбец 27)")
	check(supports.props.size() == 1 and supports.props[0].cells.size() == 5, "от пола до потолка (5 клеток)")
	check(stock.count("wood") == 1, "потрачено 2 дерева (осталось %d)" % stock.count("wood"))
	await frames(int(stability.shake_time * 60) + 30)
	check(solid_count(HALL_L + 1, 6, HALL_R - 1, 6) == 13, "потолок устоял")
	var fails := [0]
	gvozdev.build_failed.connect(func(): fails[0] += 1)
	gvozdev.teleport(Vector2(24.5 * T, FLOOR_Y))
	await frames(3)
	await tap("p1_build")
	check(supports.props.size() == 1 and fails[0] == 1, "дерева мало (1) — крепь не ставится, «!» (%d, %d)" % [supports.props.size(), fails[0]])
	stock.reset({"dynamite": 5, "wood": 10, "stone": 0})
	gvozdev.teleport(Vector2(8.5 * T, FLOOR_Y))   # потолка нет
	await frames(3)
	await tap("p1_build")
	check(supports.props.size() == 1 and fails[0] == 2, "в чистом поле крепь не нужна — «!»")
	await reset_hall()

func _test_builder_bridge() -> void:
	print("Гвоздев строит мост:")
	stock.reset({"dynamite": 5, "wood": 10, "stone": 0})
	await as_gvozdev(61.0, 1)
	gvozdev.global_position.x = 61.5 * T + 8   # у самого края ямы
	await frames(3)
	for i in 3:
		await tap("p1_build")
	var ok := true
	for x in range(62, 65):
		ok = ok and supports.kind(Vector2i(x, FLOOR_ROW)) == "bridge"
	check(ok, "мост из 3 досок над ямой (62–64)")
	check(stock.count("wood") == 7, "потрачено 3 дерева")
	await hold("p1_right", 60)
	check(gvozdev.global_position.x > 65 * T and absf(gvozdev.global_position.y - FLOOR_Y) < 2.0,
		"Гвоздев перешёл яму по мосту, не провалившись")
	check(not supports.can_bridge(Vector2i(50, 6)), "мост в воздухе (не у края) не ставится")

func _test_builder_ladder() -> void:
	print("Гвоздев ставит лестницу и лезет:")
	stock.reset({"dynamite": 5, "wood": 10, "stone": 0})
	await as_gvozdev(11.0, 1)   # перед стенкой высотой 3 (столбец 12, ряды 9–11)
	await hold("p1_right", 10)
	Input.action_press("p1_down")
	await tap("p1_build")
	Input.action_release("p1_down")
	var col := 11
	var ok := supports.is_ladder(Vector2i(col, 11)) and supports.is_ladder(Vector2i(col, 9)) \
		and not supports.is_ladder(Vector2i(col, 8))
	check(ok, "лестница в 3 клетки, вровень со стенкой")
	check(stock.count("wood") == 8, "потрачено 2 дерева")
	Input.action_press("p1_jump")
	var n := 0
	while gvozdev.global_position.y > 9 * T + 1 and n < 120:
		await frames(1)
		n += 1
	Input.action_release("p1_jump")
	await frames(10)
	check(absf(gvozdev.global_position.y - 9 * T) < 2.0 and gvozdev.is_on_floor(),
		"долез до верха и стоит на лестнице (%.2f с)" % (n / 60.0))
	await hold("p1_right", 12)
	await frames(10)
	check(gvozdev.global_position.x > 12 * T and absf(gvozdev.global_position.y - 9 * T) < 2.0,
		"сошёл на стенку")
	await hold("p1_left", 18)
	await frames(10)
	Input.action_press("p1_down")
	await frames(70)
	Input.action_release("p1_down")
	check(gvozdev.global_position.y > FLOOR_Y - 2.0, "спустился по лестнице вниз")
	# Напарник-«хвост» тоже умеет по лестнице: Бахлан лезет, Гвоздев следом.
	await as_bahlan(9.0, 1)
	gvozdev.teleport(Vector2(7.5 * T, FLOOR_Y))
	var tps := [0]
	party.companion_teleported.connect(func(_h): tps[0] += 1)
	await frames(10)
	await hold("p1_right", 14)
	Input.action_press("p1_jump")
	await frames(40)
	Input.action_release("p1_jump")
	await hold("p1_right", 10)
	var m := 0
	while gvozdev.global_position.y > 9 * T + 2 and m < 240:
		await frames(1)
		m += 1
	check(bahlan.global_position.y < 9 * T + 2, "Бахлан поднялся по лестнице")
	check(gvozdev.global_position.y < 9 * T + 2 and tps[0] == 0,
		"напарник Гвоздев залез следом по лестнице, без телепорта (%.1f с)" % (m / 60.0))
	await as_gvozdev(11.0, 1)
	# Без лестницы Гвоздев на стенку в 3 тайла не запрыгивает.
	supports.remove_support(Vector2i(col, 9))
	supports.remove_support(Vector2i(col, 10))
	supports.remove_support(Vector2i(col, 11))
	gvozdev.teleport(Vector2(11.5 * T, FLOOR_Y))
	await frames(3)
	Input.action_press("p1_right")
	await hold("p1_jump", 40)
	await frames(30)
	Input.action_release("p1_right")
	check(gvozdev.global_position.x < 12 * T, "а без лестницы — не запрыгнуть")

func _test_builder_weak_tools() -> void:
	print("Слабые кирка и динамит Гвоздева:")
	await as_gvozdev(14.0, 1)
	level.set_block(Vector2i(15, 11), "stone")
	await hold("p1_dig", 90)
	check(level.block_hp(Vector2i(15, 11)) == 5, "камень Гвоздев не ломает")
	level.remove_cell(Vector2i(15, 11))
	stock.reset({"dynamite": 5, "wood": 10, "stone": 0})
	await tap("p1_throw")
	await frames(6)
	await tap("p1_throw")
	await frames(6)
	var sticks := get_tree().get_nodes_in_group("dynamite")
	check(sticks.size() == 1, "одна шашка за раз")
	check(sticks.size() == 1 and is_equal_approx(sticks[0].radius, 1.5 * T), "малый радиус взрыва (1,5 тайла)")
	await park()
	await frames(150)

func _test_fragile_platform() -> void:
	print("Хрупкая доска Бахлана:")
	await as_bahlan(8.0, 1)
	var wood := stock.count("wood")
	await tap("p1_build")
	check(supports.kind(Vector2i(9, 11)) == "fragile", "доска-ступенька перед Бахланом")
	check(stock.count("wood") == wood, "бесплатно")
	check(supports.props.is_empty(), "крепи Бахлан не ставит")
	bahlan.teleport(Vector2(6.5 * T, FLOOR_Y))
	await frames(3)
	await tap("p1_build")
	var n := 0
	for c in supports.kind_at:
		if supports.kind_at[c] == "fragile":
			n += 1
	check(n == 1 and supports.kind(Vector2i(7, 11)) == "fragile", "доска одна: новая заменила старую")
	await frames(int(Supports.FRAGILE_TIME * 60) + 10)
	check(supports.kind(Vector2i(7, 11)) == "", "через %.0f с рассыпалась" % Supports.FRAGILE_TIME)

func _test_explosion_breaks_prop() -> void:
	print("Взрыв ломает крепь:")
	await reset_hall()
	await park()
	fill(HALL_L + 1, 6, HALL_R - 1, 6, "dirt")
	supports.add_prop(prop_cells(27))
	stability.check_now()
	main.get_node("Explosions").explode(Vector2(27.5 * T, FLOOR_Y - 8), 1.5 * T)
	await frames(5)
	check(supports.props.is_empty(), "крепь сломана взрывом")
	await frames(int(stability.shake_time * 60) + 30)
	check(solid_count(24, 6, 30, 6) == 0, "и потолок без неё рухнул")
	await settle()

# --- Комната «Подпорки» -----------------------------------------------------------------

func _test_room_shelf() -> void:
	print("Комната «Подпорки»:")
	check(level.meta.get("name", "") == "Подпорки", "загружена комната «Подпорки»")
	check(stock.count("wood") == 4 and stock.count("dynamite") == 6, "стартовый запас из .json")
	check(supports.props.size() == 1, "крепь «^» у старта")
	stability.check_now()
	check(stability.shaking.is_empty(), "полка над стартом держится на крепи")
	check(supports.kind(Vector2i(38, 13)) == "ladder", "лестница в яме")

## Ломаем низ левого столба (ряды 10–11): потолок над ним рушится.
func _dig_pillar() -> void:
	await as_bahlan(16.0, 1)
	bahlan.global_position.x = 17.5 * T - 2
	await frames(3)
	Input.action_press("p1_dig")
	var n := 0
	while (level.is_solid(Vector2i(18, 11)) or level.is_solid(Vector2i(18, 10))) and n < 400:
		await frames(1)
		n += 1
	Input.action_release("p1_dig")
	bahlan.teleport(Vector2(9.5 * T, FLOOR_Y))   # отходим
	await frames(int(stability.shake_time * 60) + 40)
	await settle()

func _test_room_pillar_no_props() -> void:
	await _dig_pillar()
	check(solid_count(17, 5, 21, 6) == 0, "без крепей: низ столба выбит — потолок над ним рухнул")
	check(solid_count(14, 5, 16, 6) == 6 and solid_count(22, 5, 30, 6) == 18, "остальной потолок цел")

func _test_room_pillar_with_prop() -> void:
	print("Комната «Подпорки»: сначала крепь, потом столб:")
	# Этап 6б: у старта аварийный ящик — уводим Бахлана, чтобы ящик не вернул дерево.
	bahlan.teleport(Vector2(12.5 * T, FLOOR_Y))
	await as_gvozdev(20.0, -1)
	await tap("p1_build")
	check(supports.props.size() == 2 and supports.prop_at(Vector2i(19, 11)).size() > 0, "Гвоздев поставил крепь у столба")
	check(stock.count("wood") == 2, "потрачено 2 дерева из 4")
	await _dig_pillar()
	check(solid_count(14, 5, 30, 6) == 34, "с крепью потолок устоял")
	check(stock.count("wood") >= 3, "из столба выпало дерево и подобрано (%d)" % stock.count("wood"))
