## Автотест этапа 6б: запускается без окна.
##   godot --headless --path . res://tests/test_stage6b.tscn
## Проверяет защиту от блокировки и экономику: гарантированный запас комнаты
## (required_budget) при входе, переходе и перезапуске; аварийный ящик «R»
## (пополняет до минимума, не выше); неразрушимые механизмы «M» и пол под
## выходом и ящиком; антиэксплойт (поставленный героями блок ресурсов не даёт,
## постройки не возвращают дерево); монеты и штрафы (штрафы не трогают запас);
## верёвку из ямы; спасение заваленного напарника (кнопкой и телепортом
## через 5 с); и главное — «исчерпание ресурсов» в комнате «Подпорки»: всё
## потрачено, а выход всё равно достижим через аварийный ящик.
## Код выхода 0 — всё хорошо, 1 — есть ошибки.
extends Node

const T := Palette.TILE
const W := 60
const FLOOR_ROW := 12
const FLOOR_Y := FLOOR_ROW * T
const H := 20
## Шахта-яма глубиной 6 тайлов (столбцы 30–31).
const SHAFT_L := 30
const SHAFT_R := 31
const SHAFT_BOTTOM := 18   # ряд коренной породы на дне
const LEVEL := "user://test_stage6b.txt"
const META := {
	"name": "Тест 6б",
	"start_resources": {"dynamite": 1, "wood": 0, "stone": 0},
	"required_budget": {"dynamite": 2, "wood": 3, "stone": 0},
}

var MainScript := load("res://scripts/Main.gd")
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
var budget: Budget
var crates: SupplyCrates
var rescue: Rescue
var explosions: ExplosionSystem

func _ready() -> void:
	_write_level()
	_reset_statics()
	await _open(LEVEL)
	await _test_stock_top_up()
	await _test_room_entry()
	await _test_crate()
	await _test_mechanism()
	await _test_anti_exploit()
	await _test_coins_and_fines()
	await _test_pit_rope()
	await _test_rescue_by_partner()
	await _test_rescue_by_teleport()
	await _test_pocket()
	await _close()
	await _test_restart_and_carry()
	_reset_statics()
	await _open("res://levels/test_r02.tmj")
	await _test_exhaustion_r02()
	await _close()
	_reset_statics()
	await _open("res://levels/test_r03.tmj")
	await _test_showcase_r03()
	await _close()
	await _test_rooms_have_crates()
	print("")
	if failures == 0:
		print("ЭТАП 6б: ВСЕ ПРОВЕРКИ ПРОЙДЕНЫ")
	else:
		print("ЭТАП 6б: ОШИБОК: %d" % failures)
	get_tree().quit(1 if failures > 0 else 0)

# --- Помощники -------------------------------------------------------------------

func _write_level() -> void:
	var rows: Array[String] = []
	for y in H:
		var line := ""
		for x in W:
			var ch := "."
			if x == 0 or x == W - 1 or y == 0 or y >= SHAFT_BOTTOM:
				ch = "X"
			elif y == FLOOR_ROW:
				ch = "." if x >= SHAFT_L and x <= SHAFT_R else "d"
			elif y > FLOOR_ROW:
				ch = "." if x >= SHAFT_L and x <= SHAFT_R else "X"
			elif x == 20 and y >= 6:
				ch = "M"                                    # механизм: столб до пола
			elif x == 3 and y == FLOOR_ROW - 1:
				ch = "@"
			elif x == 1 and y == FLOOR_ROW - 1:
				ch = "&"
			elif x == 8 and y == FLOOR_ROW - 1:
				ch = "R"
			elif x == 12 and y == FLOOR_ROW - 1:
				ch = "$"
			elif x == 56 and y == FLOOR_ROW - 1:
				ch = "E"
			line += ch
		rows.append(line)
	var f := FileAccess.open(LEVEL, FileAccess.WRITE)
	f.store_string("\n".join(rows))
	f.close()
	f = FileAccess.open(LEVEL.get_basename() + ".json", FileAccess.WRITE)
	f.store_string(JSON.stringify(META))
	f.close()

func _reset_statics() -> void:
	MainScript.carry_stock = {}
	MainScript.restarting = false
	MainScript.entry_path = ""
	MainScript.entry_stock = {}
	MainScript.room_override = ""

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
	budget = main.get_node("Budget")
	crates = main.get_node("Crates")
	rescue = main.get_node("Rescue")
	explosions = main.get_node("Explosions")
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

func amounts(d: int, w: int, s: int) -> Dictionary:
	return {"dynamite": d, "wood": w, "stone": s}

func stock_is(d: int, w: int, s: int) -> bool:
	return stock.count("dynamite") == d and stock.count("wood") == w and stock.count("stone") == s

func stock_str() -> String:
	return "шашки %d, дерево %d, камень %d" % [stock.count("dynamite"), stock.count("wood"), stock.count("stone")]

## Герои в сторонке, подальше от ящика.
func park() -> void:
	release_all()
	if party.is_coop():
		party.set_coop(false)
	if party.active_hero() != bahlan:
		party.switch_hero()
	bahlan.teleport(Vector2(40.5 * T, FLOOR_Y))
	gvozdev.teleport(Vector2(42.5 * T, FLOOR_Y))
	await frames(3)

func make_active(h: Player) -> void:
	if party.active_hero() != h:
		party.switch_hero()

func fill(x0: int, y0: int, x1: int, y1: int, type_name: String) -> void:
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			level.set_block(Vector2i(x, y), type_name)

func clear_rect(x0: int, y0: int, x1: int, y1: int) -> void:
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			if level.is_solid(Vector2i(x, y)):
				level.remove_cell(Vector2i(x, y))

func settle(max_frames: int = 400) -> void:
	var n := 0
	while n < max_frames and (not stability.falling.is_empty() or not stability.is_fresh()):
		await frames(1)
		n += 1

# --- Запас ---------------------------------------------------------------------------

func _test_stock_top_up() -> void:
	print("Пополнение запаса до минимума:")
	var s := Stock.new()
	s.reset(amounts(0, 5, 1))
	var added := s.top_up(amounts(2, 3, 4))
	check(s.count("dynamite") == 2 and s.count("wood") == 5 and s.count("stone") == 4,
		"не хватало — добавлено до минимума, лишнее не тронуто")
	check(added == {"dynamite": 2, "stone": 3}, "добавлено ровно недостающее")
	check(not s.below(amounts(2, 3, 4)) and s.top_up(amounts(2, 3, 4)).is_empty(), "второй раз ничего не добавляет")
	s.free()

func _test_room_entry() -> void:
	print("Вход в комнату:")
	# Старт комнаты 1/0/0, минимум 2/3/0 → 2/3/0.
	check(stock_is(2, 3, 0), "стартовый запас поднят до required_budget (%s)" % stock_str())

# --- Аварийный ящик -------------------------------------------------------------------

func _test_crate() -> void:
	print("Аварийный ящик «R»:")
	check(crates.crates.size() == 1, "ящик на месте")
	await park()
	var uses := [0]
	crates.refilled.connect(func(_i, _a): uses[0] += 1)
	stock.reset(amounts(0, 0, 0))
	bahlan.teleport(Vector2(6.5 * T, FLOOR_Y))
	Input.action_press("p1_right")
	await frames(30)
	release_all()
	await frames(5)
	check(uses[0] == 1 and stock_is(2, 3, 0), "всё потрачено — ящик выдал минимум (%s)" % stock_str())
	check(budget.crate_uses == 1 and budget.fines == 0, "ящик бесплатный: без штрафа")
	# Много камня и шашек, но нет дерева: добавляется только дерево.
	await frames(int(SupplyCrates.COOLDOWN * 60) + 5)
	stock.reset(amounts(5, 0, 9))
	await frames(5)
	check(uses[0] == 2 and stock_is(5, 3, 9), "добавлено только недостающее дерево (%s)" % stock_str())
	# Всего хватает — ящик ничего не даёт, сколько ни стой.
	await frames(int(SupplyCrates.COOLDOWN * 60) + 30)
	check(uses[0] == 2 and stock_is(5, 3, 9), "когда всего хватает, ящик ничего не даёт")
	# Пол под ящиком не ломается.
	var floor_cell := Vector2i(8, FLOOR_ROW)
	check(level.is_protected(floor_cell) and not level.damage_cell(floor_cell, 99) and level.is_solid(floor_cell),
		"пол под ящиком не ломается")
	await park()

# --- Механизмы -------------------------------------------------------------------------

func _test_mechanism() -> void:
	print("Неразрушимые механизмы «M» и пол под выходом:")
	await park()
	var m := Vector2i(20, 10)
	check(level.block_type(m) == "mechanism", "«M» в уровне — механизм")
	check(not level.damage_cell(m, 99) and level.is_solid(m), "кирка и любой урон его не берут")
	explosions.explode(level.cell_center(Vector2i(21, 10)), 2.5 * T)
	await frames(5)
	var all_m := true
	for y in range(6, FLOOR_ROW):
		all_m = all_m and level.block_type(Vector2i(20, y)) == "mechanism"
	check(all_m, "взрыв вплотную — механизм цел")
	var exit_floor := Vector2i(56, FLOOR_ROW)
	explosions.explode(level.cell_center(Vector2i(56, FLOOR_ROW - 1)), 2.5 * T)
	await frames(5)
	check(level.is_solid(exit_floor), "взрыв у выхода — пол под выходом цел")
	check(not level.is_solid(Vector2i(54, FLOOR_ROW)), "а соседний обычный пол взрыв выбил")
	# Механизм — опора: блок, висящий на нём, держится.
	level.set_block(Vector2i(21, 6), "dirt")
	level.set_block(Vector2i(22, 6), "dirt")
	stability.check_now()
	check(stability.supported.has(Vector2i(22, 6)), "земля, прилепленная к механизму, держится")
	clear_rect(21, 6, 22, 6)
	fill(50, FLOOR_ROW, 58, FLOOR_ROW, "dirt")
	await settle()

# --- Антиэксплойт -------------------------------------------------------------------

func _test_anti_exploit() -> void:
	print("Антиэксплойт: ресурсы не размножаются:")
	await park()
	drops.items.clear()
	var c := Vector2i(36, FLOOR_ROW - 1)
	level.set_block(c, "wood")                       # «нарисованный» блок
	level.damage_cell(c, 99)
	check(drops.count("wood") == 1, "обычный деревянный блок дал 1 дерево")
	drops.items.clear()
	level.set_block(c, "wood", true)                 # поставлен героями (ремонт)
	level.damage_cell(c, 99)
	check(drops.count() == 0, "блок, поставленный героями, при разрушении ничего не дал")
	# Поставленный героями блок, рухнувший при обвале, тоже ничего не даёт.
	level.set_block(Vector2i(36, 5), "stone", true)
	stability.check_now()
	await frames(int(stability.shake_time * 60) + 40)
	await settle()
	check(not level.is_solid(Vector2i(36, 5)) and drops.count() == 0, "рухнувший поставленный блок ничего не дал")
	# Цикл «поставь — сломай» только тратит: крепь 2 дерева, взрыв ничего не возвращает.
	stock.reset(amounts(0, 6, 0))
	fill(44, 7, 50, 7, "bedrock")
	make_active(gvozdev)
	var start_total := stock.total()
	var max_total := start_total
	for i in 3:
		gvozdev.teleport(Vector2(46.5 * T, FLOOR_Y))
		gvozdev.facing = 1
		await frames(3)
		await tap("p1_build")
		max_total = maxi(max_total, stock.total())
		explosions.explode(level.cell_center(Vector2i(47, 9)), 1.5 * T)
		await frames(20)
		max_total = maxi(max_total, stock.total())
	check(supports.props.is_empty() and stock.count("wood") == 0 and max_total == start_total,
		"3 раза поставил крепь и взорвал: дерево только уходит (осталось %d)" % stock.count("wood"))
	clear_rect(44, 7, 50, 7)
	drops.items.clear()
	await settle()

# --- Монеты и штрафы ------------------------------------------------------------------

func _test_coins_and_fines() -> void:
	print("Отчётные монеты и штрафы:")
	await park()
	check(budget.coins_left() == 1, "монета «$» лежит в комнате")
	bahlan.teleport(Vector2(10.5 * T, FLOOR_Y))
	Input.action_press("p1_right")
	await frames(25)
	release_all()
	check(budget.coins == 1 and budget.coins_left() == 0, "Бахлан подобрал монету")
	await park()
	stock.reset(amounts(3, 3, 3))
	var before := budget.fines
	# Обвал вдали от героев: штраф есть, материалы не тронуты.
	fill(26, 4, 27, 4, "dirt")
	stability.check_now()
	await frames(int(stability.shake_time * 60) + 40)
	await settle()
	drops.items.clear()
	check(budget.fines > before and budget.fine_log.get("collapse", 0) >= 2, "за обрушение выписан штраф (%d)" % budget.fines)
	check(stock_is(3, 3, 3), "штраф не отнял ни одного материала (%s)" % stock_str())
	budget.fine("property", 50)
	check(stock_is(3, 3, 3) and budget.rating() == 1, "даже огромный штраф меняет только рейтинг")

# --- Выход из ямы ---------------------------------------------------------------------

func _test_pit_rope() -> void:
	print("Выход из ямы (верёвка):")
	await park()
	make_active(bahlan)
	bahlan.teleport(Vector2(27.5 * T, FLOOR_Y))
	await frames(10)
	var ropes := [0]
	rescue.rope_started.connect(func(h): if h == bahlan: ropes[0] += 1)
	Input.action_press("p1_right")
	var n := 0
	while bahlan.global_position.y < (SHAFT_BOTTOM - 1) * T and n < 120:
		await frames(1)
		n += 1
	release_all()
	await frames(10)
	check(bahlan.is_on_floor() and bahlan.global_position.y > (SHAFT_BOTTOM - 1) * T,
		"Бахлан упал в шахту глубиной 6")
	await frames(int(Rescue.PIT_WAIT * 60) - 30)
	check(ropes[0] == 0, "сразу верёвка не появляется (вдруг игрок хочет вниз)")
	await frames(40)
	check(ropes[0] == 1 and rescue.on_rope(bahlan), "постоял на дне — спустилась верёвка")
	await frames(int((Rescue.ROPE_DROP_TIME + Rescue.ROPE_PULL_TIME) * 60) + 10)
	var p := bahlan.global_position
	check(not rescue.on_rope(bahlan) and absf(p.y - FLOOR_Y) < 2.0 and p.x < SHAFT_L * T,
		"вытащили на последний безопасный тайл (%.1f, %.1f)" % [p.x / T, p.y / T])
	# Неглубокая ямка (2 тайла) — верёвки нет.
	clear_rect(36, FLOOR_ROW, 37, FLOOR_ROW)
	fill(36, FLOOR_ROW + 1, 37, FLOOR_ROW + 1, "bedrock")
	bahlan.teleport(Vector2(36.5 * T, FLOOR_Y - T * 1.0))
	await frames(int(Rescue.PIT_WAIT * 60) + 30)
	check(ropes[0] == 1, "в неглубокой ямке верёвки нет")
	fill(36, FLOOR_ROW, 37, FLOOR_ROW, "dirt")
	await park()

# --- Спасение напарника --------------------------------------------------------------

## Засыпать героя: земля вплотную со всех сторон (остаётся только его «ниша»).
func bury(h: Player) -> void:
	var c := level.world_to_cell(h.global_position + Vector2(0, -2))
	for d in [Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(1, 0), Vector2i(1, -1), Vector2i(0, -2),
			Vector2i(-1, -2), Vector2i(1, -2)]:
		level.set_block(c + d, "dirt")
	stability.check_now()

func unbury_area() -> void:
	clear_rect(38, 8, 46, FLOOR_ROW - 1)
	await settle()

func _test_rescue_by_partner() -> void:
	print("Спасение заваленного напарника:")
	await park()
	stock.reset(amounts(3, 5, 0))
	# Один игрок: засыпало Гвоздева-напарника, Бахлан держит «строить».
	make_active(bahlan)
	party.toggle_stay()            # напарник стоит на месте
	gvozdev.teleport(Vector2(42.5 * T, FLOOR_Y))
	bahlan.teleport(Vector2(44.5 * T, FLOOR_Y))
	await frames(5)
	bury(gvozdev)
	await frames(20)
	check(rescue.is_trapped(gvozdev), "Гвоздева засыпало — он «застрял»")
	var pulled := [null]
	var on_pull := func(h, by): if h == gvozdev: pulled[0] = by
	rescue.pulled_out.connect(on_pull)
	Input.action_press("p1_build")
	var n := 0
	while pulled[0] == null and n < 120:
		await frames(1)
		n += 1
	release_all()
	await frames(5)
	check(pulled[0] == bahlan, "Бахлан вытащил его, держа «строить» (%.2f с)" % (n / 60.0))
	check(n >= int(Rescue.rescue_time(bahlan) * 60) - 2, "Бахлан тянет около 1 с")
	check(not rescue.is_trapped(gvozdev) and not level.is_solid(level.world_to_cell(gvozdev.global_position + Vector2(0, -2))),
		"Гвоздев свободен")
	check(supports.fragile_cell == Vector2i(-9999, -9999) or supports.kind(supports.fragile_cell) != "fragile",
		"пока тянул, Бахлан ничего не построил")
	party.toggle_stay()
	await unbury_area()
	# Кооператив: засыпало Бахлана, Гвоздев тянет быстрее.
	party.set_coop(true)
	await frames(3)
	bahlan.teleport(Vector2(42.5 * T, FLOOR_Y))
	gvozdev.teleport(Vector2(44.5 * T, FLOOR_Y))
	await frames(5)
	bury(bahlan)
	await frames(20)
	var wood := stock.count("wood")
	pulled[0] = null
	rescue.pulled_out.disconnect(on_pull)
	rescue.pulled_out.connect(func(h, by): if h == bahlan: pulled[0] = by)
	Input.action_press("p2_build")
	n = 0
	while pulled[0] == null and n < 120:
		await frames(1)
		n += 1
	release_all()
	check(pulled[0] == gvozdev and n < 50, "Гвоздев вытащил Бахлана быстрее (%.2f с)" % (n / 60.0))
	check(stock.count("wood") == wood and supports.props.is_empty(), "пока тянул, Гвоздев не потратил дерево на крепь")
	await unbury_area()
	party.set_coop(false)
	await park()

func _test_rescue_by_teleport() -> void:
	print("Застрял, а помочь некому — телепорт через 5 с:")
	await park()
	party.set_coop(true)            # в кооперативе «мозга» напарника нет — проверяем именно Rescue
	await frames(3)
	gvozdev.teleport(Vector2(42.5 * T, FLOOR_Y))
	bahlan.teleport(Vector2(10.5 * T, FLOOR_Y))
	await frames(5)
	bury(gvozdev)
	var freed := [-1]
	var n := [0]
	rescue.freed_by_teleport.connect(func(h): if h == gvozdev: freed[0] = n[0])
	while freed[0] < 0 and n[0] < 60 * 8:
		await frames(1)
		n[0] += 1
	check(freed[0] >= int(Rescue.TRAP_TELEPORT * 60) - 5 and freed[0] <= int(Rescue.TRAP_TELEPORT * 60) + 30,
		"освобождён телепортом через %.1f с" % (freed[0] / 60.0))
	check(absf(gvozdev.global_position.x - bahlan.global_position.x) < 4.0, "появился рядом с напарником")
	await unbury_area()
	party.set_coop(false)
	await park()

func _test_pocket() -> void:
	print("Заперт в закутке:")
	await park()
	party.set_coop(true)
	await frames(3)
	gvozdev.teleport(Vector2(42.5 * T, FLOOR_Y))
	await frames(10)
	# Земляная коробка вокруг клеток (41..43, 9..11): прокопаться можно — не застрял.
	fill(40, 8, 44, 8, "dirt")
	fill(40, 9, 40, 11, "dirt")
	fill(44, 9, 44, 11, "dirt")
	await frames(20)
	check(not rescue.is_trapped(gvozdev), "в земляной коробке из 9 клеток — не застрял (прокопается сам)")
	# Та же коробка из коренной породы (и пол тоже) — застрял.
	fill(40, 8, 44, 8, "bedrock")
	fill(40, 9, 40, 11, "bedrock")
	fill(44, 9, 44, 11, "bedrock")
	fill(40, FLOOR_ROW, 44, FLOOR_ROW, "bedrock")
	await frames(20)
	check(rescue.is_trapped(gvozdev), "в коробке из коренной породы — «застрял»")
	# Каменная коробка: Бахлану не помеха, Гвоздев камень не берёт — застрял.
	fill(40, 8, 44, 8, "stone")
	fill(40, 9, 40, 11, "stone")
	fill(44, 9, 44, 11, "stone")
	await frames(20)
	check(rescue.is_trapped(gvozdev), "Гвоздев в каменной коробке — «застрял» (камень ему не пробить)")
	bahlan.teleport(Vector2(42.5 * T, FLOOR_Y))
	gvozdev.teleport(Vector2(30.5 * T, 9 * T))
	await frames(20)
	check(not rescue.is_trapped(bahlan), "Бахлан в той же коробке — не застрял (камень он пробьёт)")
	clear_rect(40, 8, 44, 11)
	fill(40, FLOOR_ROW, 44, FLOOR_ROW, "dirt")
	party.set_coop(false)
	await park()

# --- Перезапуск и переход ---------------------------------------------------------------

func _test_restart_and_carry() -> void:
	print("Перезапуск комнаты и переход между комнатами:")
	# Пришли из другой комнаты с запасом 5/1/7 → дерево поднимается до 3.
	_reset_statics()
	MainScript.carry_stock = amounts(5, 1, 7)
	await _open(LEVEL)
	check(stock_is(5, 3, 7), "принесённый запас сохранён и поднят до минимума (%s)" % stock_str())
	# Тратим, ломаем, получаем штраф — и перезапускаем (F3).
	stock.reset(amounts(0, 0, 0))
	level.damage_cell(Vector2i(25, FLOOR_ROW), 99)
	budget.fine("collapse", 3)
	budget.add_coins(2)
	MainScript.restarting = true
	await _close()
	await _open(LEVEL)
	check(stock_is(5, 3, 7), "после перезапуска запас как при входе (%s)" % stock_str())
	check(level.is_solid(Vector2i(25, FLOOR_ROW)), "комната вернулась в начальное состояние")
	check(budget.fines == 0 and budget.coins == 0, "штрафы и монеты комнаты обнулены")
	await _close()
	# Новая комната без принесённого запаса — стартовый, поднятый до минимума.
	_reset_statics()
	await _open(LEVEL)
	check(stock_is(2, 3, 0), "первая комната — стартовый запас до минимума (%s)" % stock_str())
	await _close()

# --- Исчерпание ресурсов: комната «Подпорки» -----------------------------------------

## Идём вправо с зажатой киркой; упёрлись — прыгаем (и лезем по лестнице).
func walk_right(h: Player, prefix: String, until_x: float, max_s: float, dig: bool = true) -> void:
	Input.action_press(prefix + "_right")
	if dig:
		Input.action_press(prefix + "_dig")
	var n := 0
	var last_x := h.global_position.x
	var still := 0
	while h.global_position.x < until_x and n < int(max_s * 60):
		await frames(1)
		n += 1
		if absf(h.global_position.x - last_x) < 0.5:
			still += 1
		else:
			still = 0
		last_x = h.global_position.x
		if still > 40:
			Input.action_press(prefix + "_jump")
			await frames(40)
			Input.action_release(prefix + "_jump")
			still = 0
	release_all()

func _test_exhaustion_r02() -> void:
	print("Исчерпание ресурсов, комната «Подпорки»:")
	var req: Dictionary = level.meta.get("required_budget", {})
	check(int(req.get("wood", 0)) >= Supports.COST.ladder, "в .json задан required_budget (дерево %d)" % int(req.get("wood", 0)))
	check(crates.crates.size() >= 1, "в комнате есть аварийный ящик")
	# 1. Тратим всё дерево: Гвоздев ставит крепи в зале под земляным потолком.
	# (Бахлан ждёт подальше от ящика, иначе ящик сразу всё вернёт.)
	make_active(gvozdev)
	party.toggle_stay()
	bahlan.teleport(Vector2(12.5 * T, 12 * T))
	var fails := [0]
	gvozdev.build_failed.connect(func(): fails[0] += 1)
	for col in [15, 21]:
		gvozdev.teleport(Vector2((col + 0.5) * T, 12 * T))
		gvozdev.facing = 1
		await frames(4)
		await tap("p1_build")
	check(stock.count("wood") == 0 and supports.props.size() == 3, "Гвоздев потратил всё дерево на 2 крепи")
	await tap("p1_build")
	check(fails[0] >= 1, "дерева нет — крепь не ставится («!»)")
	# 2. Тратим все шашки: Бахлан бросает их в угол у выхода (пол под выходом не ломается).
	make_active(bahlan)
	var thrown := 0
	var guard := 0
	while stock.can_take_stick() and guard < 40:
		guard += 1
		bahlan.teleport(Vector2(53.5 * T, 12 * T))
		bahlan.facing = 1
		gvozdev.teleport(Vector2(40.5 * T, 12 * T))
		await frames(3)
		await tap("p1_throw")
		await frames(10)           # шашка вылетает через 0,08 с после нажатия
		thrown += 1
		bahlan.teleport(Vector2(40.5 * T, 12 * T))
		await frames(150)
	check(stock.total() == 0, "Бахлан бросил все шашки (%d), запас пуст (%s)" % [thrown, stock_str()])
	check(level.is_solid(Vector2i(52, 12)), "пол под выходом цел после всех взрывов")
	var bfails := [0]
	bahlan.build_failed.connect(func(): bfails[0] += 1)
	await tap("p1_throw")
	check(bfails[0] >= 1, "шашек нет — бросить нечего («!»)")
	party.toggle_stay()
	# 3. Возвращаемся к старту: аварийный ящик выдаёт минимум комнаты.
	var refills := [0]
	crates.refilled.connect(func(_i, _a): refills[0] += 1)
	bahlan.teleport(level.get_spawn("@"))
	gvozdev.teleport(level.get_spawn("&"))
	await frames(10)
	check(refills[0] == 1 and stock_is(int(req.get("dynamite", 0)), int(req.get("wood", 0)), int(req.get("stone", 0))),
		"ящик у старта выдал ровно минимум комнаты (%s)" % stock_str())
	# Дальше по пути ничего не подбираем: проходим только на том, что дал ящик.
	drops.stock = null
	await walk_right(bahlan, "p1", 33.0 * T, 40.0)
	# 4. Через яму с лестницей — к стене из коренной породы высотой 4.
	await walk_right(bahlan, "p1", 43.0 * T, 25.0, false)
	check(bahlan.global_position.x > 40.0 * T and bahlan.global_position.y <= 12 * T + 1 and stock.count("wood") == int(req.get("wood", 0)),
		"Бахлан прошёл яму по лестнице (%.1f, %.1f)" % [bahlan.global_position.x / T, bahlan.global_position.y / T])
	# 5. Стену берёт Гвоздев: лестница из дерева, выданного ящиком.
	party.switch_hero()
	gvozdev.teleport(bahlan.global_position + Vector2(-T, 0))
	await frames(5)
	await walk_right(gvozdev, "p1", 43.5 * T, 6.0, false)
	gvozdev.facing = 1
	var wood_before := stock.count("wood")
	Input.action_press("p1_down")
	await frames(2)
	await tap("p1_build")
	Input.action_release("p1_down")
	check(stock.count("wood") == wood_before - Supports.COST.ladder, "Гвоздев поставил лестницу к стене")
	Input.action_press("p1_jump")
	await frames(90)
	Input.action_release("p1_jump")
	var exit_x: float = (level.markers["E"][0].x + 0.5) * T
	await walk_right(gvozdev, "p1", exit_x, 15.0, false)
	# Этап 8б: выход «E» работает — герой, вошедший в проём, замирает чуть раньше середины.
	var entered: bool = main.get_node("Flow").state != "play"
	check((gvozdev.global_position.x >= exit_x - 4.0 or entered) and absf(gvozdev.global_position.y - 12 * T) < 2.0,
		"Гвоздев дошёл до выхода (%.1f, %.1f)" % [gvozdev.global_position.x / T, gvozdev.global_position.y / T])

## Комната-витрина «Аварийный выход»: всё новое видно сразу.
func _test_showcase_r03() -> void:
	print("Комната «Аварийный выход»:")
	check(level.meta.get("name", "") == "Аварийный выход", "загружена комната «Аварийный выход»")
	check(stock_is(3, 4, 0), "при входе запас поднят до минимума комнаты (%s)" % stock_str())
	var ropes := [0]
	rescue.rope_started.connect(func(h): if h == bahlan: ropes[0] += 1)
	# Бахлан бежит вправо: монета у старта, потом прыжок в яму за монетой на дне.
	Input.action_press("p1_right")
	var n := 0
	while bahlan.global_position.y < 16 * T and n < 300:
		await frames(1)
		n += 1
	release_all()
	await frames(int((Rescue.PIT_WAIT + Rescue.ROPE_DROP_TIME + Rescue.ROPE_PULL_TIME) * 60) + 40)
	check(budget.coins >= 2, "подобраны монета у старта и монета на дне ямы (%d)" % budget.coins)
	check(ropes[0] == 1 and absf(bahlan.global_position.y - 11 * T) < 2.0 and bahlan.global_position.x < 13 * T,
		"из ямы вытащила верёвка (%.1f, %.1f)" % [bahlan.global_position.x / T, bahlan.global_position.y / T])
	# Выбили столб — навес рухнул, пришёл штраф, материалы целы.
	bahlan.teleport(Vector2(23.5 * T, 11 * T))
	gvozdev.teleport(Vector2(20.5 * T, 11 * T))
	await frames(5)
	for y in [10, 9, 8]:
		level.damage_cell(Vector2i(25, y), 99)
	bahlan.teleport(Vector2(40.5 * T, 11 * T))
	gvozdev.teleport(Vector2(42.5 * T, 11 * T))
	drops.stock = null
	await frames(int(stability.shake_time * 60) + 60)
	await settle()
	check(budget.fines > 0 and stock_is(3, 4, 0), "навес рухнул: штраф %d, запас не тронут" % budget.fines)
	explosions.explode(level.cell_center(Vector2i(38, 10)), 2.5 * T)
	await frames(5)
	check(level.block_type(Vector2i(39, 10)) == "mechanism", "механизм «M» пережил взрыв")

func _test_rooms_have_crates() -> void:
	print("Все тестовые комнаты:")
	for path in MainScript.ROOMS:
		var lv := LevelLoader.new()
		lv.level_path = ""
		add_child(lv)
		lv.load_from_file(path)
		var ok: bool = lv.markers.get("R", []).size() >= 1 and lv.meta.has("required_budget")
		var rf := true
		for cell in lv.markers.get("E", []) + lv.markers.get("R", []):
			rf = rf and lv.is_protected(cell + Vector2i.DOWN)
		check(ok and rf, "%s: есть ящик «R», required_budget, пол под выходом и ящиком защищён" % lv.meta.get("name", path))
		lv.queue_free()
	await frames(2)
