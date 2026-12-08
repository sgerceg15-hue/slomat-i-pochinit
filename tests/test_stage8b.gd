## Автотест этапа 8б (контрольная точка): запускается без окна.
##   godot --headless --path . res://tests/test_stage8b.tscn
## Прототип из трёх комнат зоны 1: «Завал», «Гнилой мост», «Бочковая развязка».
## Проверяет: порядок комнат и что игра начинается с первой; в каждой комнате
## флажок-чекпоинт и аварийный ящик у старта, выход, минимум материалов;
## «Завал» — без крепи плита рушится (штраф), с крепью Гвоздева держится и
## Бахлан проходит к выходу; выход — напарник «пуф» в проёме, отчёт, следующая
## комната с запасом; в кооперативе нужны оба; «Гнилой мост» — ящик не выдаёт
## дерево, пока цела баррикада; гнилой мост осыпается, верёвка вытаскивает;
## дерево из баррикады → мост Гвоздева → переход; люк-ловушка ловит героя,
## напарник вытаскивает (или телепорт через 5 с), «хвост» на люк не попадается;
## чекпоинт — упавший за край появляется у флажка; «Бочковая развязка» — бочка
## у крепи рушит потолок, откатить её — цепочка пробивает стену и открывает
## секрет без обвала; исчерпание ресурсов в каждой комнате; финал прототипа.
## Код выхода 0 — всё хорошо, 1 — есть ошибки.
extends Node

const T := Palette.TILE
const R_ZAVAL := "res://levels/z1_r02.tmj"
const R_BRIDGE := "res://levels/z1_r03.tmj"
const R_BARRELS := "res://levels/z1_r04.tmj"

var MainScript := load("res://scripts/Main.gd")
var failures := 0
var main: Node
var level: LevelLoader
var bahlan: Demolisher
var gvozdev: Builder
var party: Party
var stock: Stock
var supports: Supports
var stability: StabilitySystem
var budget: Budget
var crates: SupplyCrates
var rescue: Rescue
var drops: ResourceDrops
var explosions: ExplosionSystem
var explosives: Explosives
var hatches: Hatches
var flow: RoomFlow
var gags: GagSystem
var collapsed := 0
var chain_max := 0
var room_changes := 0

func _ready() -> void:
	_reset_statics()
	await _test_rooms()
	await _test_zaval_no_prop()
	await _test_zaval_with_prop()
	await _test_coop_exit()
	await _test_bridge_crate()
	await _test_rotten_bridge()
	await _test_build_bridge()
	await _test_hatch_rescue()
	await _test_hatch_teleport_and_companion()
	await _test_checkpoint_respawn()
	await _test_barrels_wrong()
	await _test_barrels_right()
	await _test_exhaustion()
	print("")
	if failures == 0:
		print("ЭТАП 8б: ВСЕ ПРОВЕРКИ ПРОЙДЕНЫ")
	else:
		print("ЭТАП 8б: ОШИБОК: %d" % failures)
	get_tree().quit(1 if failures > 0 else 0)

# --- Помощники -------------------------------------------------------------------

func _reset_statics() -> void:
	MainScript.carry_stock = {}
	MainScript.restarting = false
	MainScript.entry_path = ""
	MainScript.entry_stock = {}
	MainScript.room_override = ""
	MainScript.run_stars = []

func _open(path: String) -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.get_node("Level").level_path = path
	add_child(main)
	level = main.get_node("Level")
	bahlan = main.get_node("Bahlan")
	gvozdev = main.get_node("Gvozdev")
	party = main.get_node("Party")
	stock = main.get_node("Stock")
	supports = main.get_node("Supports")
	stability = main.get_node("Stability")
	budget = main.get_node("Budget")
	crates = main.get_node("Crates")
	rescue = main.get_node("Rescue")
	drops = main.get_node("Drops")
	explosions = main.get_node("Explosions")
	explosives = main.get_node("Explosives")
	hatches = main.get_node("Hatches")
	flow = main.get_node("Flow")
	gags = main.get_node("Gags")
	collapsed = 0
	chain_max = 0
	room_changes = 0
	stability.collapsed.connect(func(c, _t): collapsed += (c.size() if c is Array else 1))
	explosions.chain_link.connect(func(_id, count, _at, _peak): chain_max = maxi(chain_max, count))
	main.room_change_requested.connect(func(): room_changes += 1)
	await frames(30)

func _close() -> void:
	release_all()
	Engine.time_scale = 1.0
	main.queue_free()
	await frames(3)

func check(ok: bool, what: String) -> void:
	print(("  OK    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1

func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func secs(s: float) -> void:
	await frames(int(s * 60.0))

func release_all() -> void:
	for a in InputMap.get_actions():
		if not String(a).begins_with("ui_"):
			Input.action_release(a)

func tap(action: String) -> void:
	Input.action_press(action)
	await frames(3)
	Input.action_release(action)
	await frames(3)

## Одиночная игра, активный герой h; напарник «стоит» (или идёт следом).
func make_active(h: Player, stay: bool = true) -> void:
	release_all()
	if party.is_coop():
		party.set_coop(false)
	if party.active_hero() != h:
		party.switch_hero()
	if party.staying != stay:
		party.toggle_stay()
	await frames(2)

func feet(col: float, row: int) -> Vector2:
	return Vector2((col + 0.5) * T, row * T)

## Идём вправо (с киркой, если dig); упёрлись — прыгаем.
func walk_right(h: Player, prefix: String, until_x: float, max_s: float, dig: bool = false) -> void:
	Input.action_press(prefix + "_right")
	if dig:
		Input.action_press(prefix + "_dig")
	var n := 0
	var last_x := h.global_position.x
	var still := 0
	while h.global_position.x < until_x and n < int(max_s * 60) and flow.state == "play":
		await frames(1)
		n += 1
		if absf(h.global_position.x - last_x) < 0.5:
			still += 1
		else:
			still = 0
		last_x = h.global_position.x
		if still > 40:
			if OS.has_environment("DEBUG_WALK"):
				print("    jump at ", h.global_position / T)
			Input.action_press(prefix + "_jump")
			await frames(30)
			Input.action_release(prefix + "_jump")
			still = 0
	release_all()

func solid_count(x0: int, y0: int, x1: int, y1: int) -> int:
	var n := 0
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			if level.is_solid(Vector2i(x, y)):
				n += 1
	return n

func stock_str() -> String:
	return "%d/%d/%d" % [stock.count("dynamite"), stock.count("wood"), stock.count("stone")]

## Шашка, брошенная прямо в точку (под ноги), от имени героя by.
func bomb(at: Vector2, by: Player) -> void:
	explosions.throw_dynamite(at, Vector2.ZERO, by)

# --- 1. Комнаты прототипа --------------------------------------------------------------

func _test_rooms() -> void:
	print("Прототип из трёх комнат:")
	check(MainScript.PROTOTYPE == [R_ZAVAL, R_BRIDGE, R_BARRELS], "порядок: «Завал» → «Гнилой мост» → «Бочковая развязка»")
	var scene_level: String = ""
	var packed: PackedScene = load("res://scenes/main.tscn")
	var st := packed.get_state()
	for i in st.get_node_count():
		if st.get_node_name(i) == "Level":
			for k in st.get_node_property_count(i):
				if st.get_node_property_name(i, k) == "level_path":
					scene_level = st.get_node_property_value(i, k)
	# Этап 10: первой открывается комната 1 «Вводный инструктаж», прототип — сразу за ней.
	# Этап 11: перед комнатой 1 стоит витрина врагов (её выход ведёт в комнату 1).
	check(scene_level == MainScript.ROOMS[0] and MainScript.ZONE1[1] == R_ZAVAL
		and MainScript.ROOMS.find(R_ZAVAL) == MainScript.ROOMS.find(MainScript.ZONE1[0]) + 1, "прототип идёт сразу за комнатой 1")
	var names := {R_ZAVAL: "Завал", R_BRIDGE: "Гнилой мост", R_BARRELS: "Бочковая развязка"}
	for path in MainScript.PROTOTYPE:
		await _open(path)
		var spawn := level.get_spawn("@")
		var cp_ok: bool = flow.checkpoints.size() >= 1 and absf(flow.checkpoints[0].pos.x - spawn.x) < 5 * T
		var crate_ok: bool = crates.crates.size() >= 1 and absf(crates.crates[0].pos.x - spawn.x) < 5 * T
		check(level.meta.get("name", "") == names[path] and cp_ok and crate_ok and flow.exits.size() == 1
			and level.meta.has("required_budget"),
			"«%s»: флажок и ящик у старта, выход, минимум материалов" % names[path])
		await secs(2.0)
		check(collapsed == 0 and stability.shaking.is_empty(), "«%s»: сама по себе ничего не рушится" % names[path])
		await _close()
	# Этап 15: Start на геймпаде открывает паузу, а в ней — кнопка «начать комнату заново».
	check(InputMap.action_get_events("pause").any(func(e): return e is InputEventJoypadButton and e.button_index == JOY_BUTTON_START),
		"перезапуск комнаты есть и на геймпаде (Start → пауза → «заново»)")

# --- 2. «Завал» -------------------------------------------------------------------

## Шашка под ноги (с «вниз») в столбце col, ряд пола floor_row; герой отходит в back.
func drop_bomb(col: float, floor_row: int, back: float) -> void:
	bahlan.teleport(feet(col, floor_row))
	bahlan.facing = 1
	await frames(3)
	Input.action_press("p1_down")
	await frames(2)
	await tap("p1_throw")
	Input.action_release("p1_down")
	await frames(6)
	bahlan.teleport(feet(back, floor_row))
	await secs(2.6)

## Завал (столбцы 16–19, ряды 6–9) держит середину плиты (ряды 4–5, столбцы 10–19).
func clear_pile() -> void:
	for y in range(6, 10):
		for x in range(16, 20):
			level.damage_cell(Vector2i(x, y), 99, "explosion", feet(12, 9))
	await frames(2)

func _test_zaval_no_prop() -> void:
	print("«Завал» без крепи:")
	_reset_statics()
	await _open(R_ZAVAL)
	await clear_pile()
	await secs(3.0)
	check(collapsed >= 6 and solid_count(13, 4, 16, 5) == 0, "убрали завал — середина плиты рухнула (%d блоков)" % collapsed)
	check(budget.fines > 0 and budget.rating() < 3, "обвал — штраф (%d), звёзд меньше трёх" % budget.fines)
	check(solid_count(10, 4, 12, 5) == 6 and solid_count(17, 4, 19, 5) == 6, "края плиты у стен устояли")
	await _close()

func _test_zaval_with_prop() -> void:
	print("«Завал»: сначала подпереть, потом взрывать:")
	_reset_statics()
	await _open(R_ZAVAL)
	check(stock.count("dynamite") == 4 and stock.count("wood") == 2, "старт: 4 шашки и 2 дерева (%s)" % stock_str())
	# Гвоздев ставит крепь под плитой, в 3 клетках от завала.
	await make_active(gvozdev)
	gvozdev.teleport(feet(11, 10))
	gvozdev.facing = 1
	await frames(4)
	await tap("p1_build")
	check(supports.props.size() == 1 and supports.props[0].cells[0].x == 12, "Гвоздев поставил крепь под плитой")
	# Бахлан взрывает завал: шашки под ноги у самого завала.
	await make_active(bahlan)
	gvozdev.teleport(feet(3, 10))
	var thrown := 0
	var col := 15.0
	await drop_bomb(15, 10, 9)
	await drop_bomb(16, 10, 9)
	thrown = 2
	await secs(1.0)
	# Остатки завала Бахлан докапывает киркой.
	bahlan.teleport(feet(10, 10))
	await walk_right(bahlan, "p1", 21.5 * T, 15.0, true)
	check(bahlan.global_position.x >= 21.0 * T, "Бахлан взорвал завал (%d шашки) и докопал проход (%.1f)" % [thrown, bahlan.global_position.x / T])
	check(collapsed == 0 and supports.props.size() == 1, "крепь цела, плита держится — обвала нет")
	check(budget.fines == 0, "штрафов нет")
	# Проход к выходу (остатки завала Бахлан докапывает).
	bahlan.teleport(feet(10, 10))
	party.toggle_stay()   # напарник снова идёт следом
	await frames(2)
	var exit_x: float = flow.exits[0].pos.x
	await walk_right(bahlan, "p1", exit_x, 40.0, false)
	await frames(30)
	check(flow.state != "play", "Бахлан вошёл в выход (%.1f, %.1f)" % [bahlan.global_position.x / T, bahlan.global_position.y / T])
	await frames(5)
	check(gvozdev.global_position.distance_to(flow.exits[0].pos) < T and gvozdev.frozen and bahlan.frozen,
		"напарник «пуф» появился в проёме, оба замерли")
	check(flow.stars == 3 and MainScript.run_stars == [3], "отчёт: 3 звезды")
	var left_stock: Dictionary = stock.snapshot()
	await secs(4.4)   # этап 15: отчёт длиннее (3,4 с + 0,6 с ухода)
	check(room_changes == 1 and MainScript.room_override == R_BRIDGE and MainScript.carry_stock == left_stock,
		"после отчёта — «Гнилой мост», запас с собой (%s)" % str(MainScript.carry_stock))
	await _close()

func _test_coop_exit() -> void:
	print("Выход в кооперативе:")
	_reset_statics()
	await _open(R_ZAVAL)
	party.set_coop(true)
	await frames(2)
	var door: Vector2 = flow.exits[0].pos
	bahlan.teleport(door)
	gvozdev.teleport(door + Vector2(-6 * T, 0))
	await frames(20)
	check(flow.state == "play" and flow._door_half == 0.5, "один в проёме — ждёт второго (проём светится наполовину)")
	gvozdev.teleport(door + Vector2(-4, 0))
	await frames(10)
	check(flow.state != "play", "оба в проёме — уходят")
	await _close()

# --- 3. «Гнилой мост» -----------------------------------------------------------------

func _test_bridge_crate() -> void:
	print("«Гнилой мост»: дерево добыть самим:")
	_reset_statics()
	await _open(R_BRIDGE)
	check(stock.count("wood") == 0 and main.room_reserve("wood") == 8, "дерева нет, в баррикаде 8 (%s)" % stock_str())
	check(int(main.effective_minimum().wood) == 0, "пока баррикада цела, ящик дерево не выдаёт")
	bahlan.teleport(crates.crates[0].pos)
	await frames(10)
	check(stock.count("wood") == 0, "у ящика дерева не прибавилось")
	await _close()

func _test_rotten_bridge() -> void:
	print("Гнилой мост осыпается:")
	_reset_statics()
	await _open(R_BRIDGE)
	await make_active(bahlan)
	gvozdev.teleport(feet(3, 12))
	bahlan.teleport(feet(17, 12))
	await frames(10)
	var ropes := [0]
	rescue.rope_finished.connect(func(_h): ropes[0] += 1)
	Input.action_press("p1_right")
	await secs(0.5)
	Input.action_release("p1_right")
	await secs(0.6)
	var left := 0
	for x in range(20, 26):
		if supports.kind(Vector2i(x, 12)) == "rotten":
			left += 1
	check(left == 0, "наступил — все 6 гнилых досок осыпались")
	check(budget.fines == 0, "за гнилой мост штрафа нет")
	await secs(1.0)
	check(bahlan.global_position.y > 15 * T, "Бахлан упал в пропасть (ряд %.1f)" % (bahlan.global_position.y / T))
	await secs(3.5)
	check(ropes[0] == 1 and bahlan.global_position.y <= 12 * T + 1 and bahlan.global_position.x < 20 * T,
		"верёвка вытащила его обратно к краю (%.1f, %.1f)" % [bahlan.global_position.x / T, bahlan.global_position.y / T])
	await _close()

func _test_build_bridge() -> void:
	print("Обломки → дерево → мост:")
	_reset_statics()
	await _open(R_BRIDGE)
	await make_active(bahlan)
	gvozdev.teleport(feet(2, 12))
	# Бахлан взрывает баррикаду (две шашки под ноги вплотную), остатки рубит киркой.
	await drop_bomb(9, 12, 4)
	await drop_bomb(11, 12, 4)
	await secs(0.5)
	bahlan.teleport(feet(8, 12))
	await walk_right(bahlan, "p1", 18.5 * T, 12.0, true)
	check(solid_count(10, 11, 13, 11) == 0, "баррикада разбита (2 шашки и кирка)")
	# Собираем выпавшее дерево: проходим ещё раз до края пропасти.
	await secs(1.0)
	bahlan.teleport(feet(5, 12))
	await walk_right(bahlan, "p1", 19.3 * T, 6.0)
	check(stock.count("wood") >= 6, "дерево подобрано: %s" % stock_str())
	# Гвоздев у края: сначала гнилой мост осыпается под Бахланом... нет — снимаем его сразу.
	for x in range(20, 26):
		supports.crumble_rotten(Vector2i(x, 12))
	await secs(1.0)
	await make_active(gvozdev)
	bahlan.teleport(feet(15, 12))
	gvozdev.teleport(feet(19, 12))
	gvozdev.facing = 1
	await frames(5)
	for i in 6:
		await tap("p1_build")
		await frames(4)
	var planks := 0
	for x in range(20, 26):
		if supports.kind(Vector2i(x, 12)) == "bridge":
			planks += 1
	check(planks == 6, "Гвоздев построил мост из 6 досок (%d)" % planks)
	await walk_right(gvozdev, "p1", 29.5 * T, 5.0)
	check(gvozdev.global_position.x >= 27.0 * T and absf(gvozdev.global_position.y - 12 * T) < 2.0,
		"по новому мосту перешли пропасть (%.1f, %.1f)" % [gvozdev.global_position.x / T, gvozdev.global_position.y / T])
	check(flow.current == 1, "за мостом поднят второй флажок")
	await _close()

func _test_hatch_rescue() -> void:
	print("Люк-ловушка и спасение напарника:")
	_reset_statics()
	await _open(R_BRIDGE)
	check(hatches.hatches.size() == 1, "в комнате один люк")
	await make_active(bahlan)
	gvozdev.teleport(feet(30, 12))
	bahlan.teleport(feet(33, 12))
	await frames(5)
	var opened := [0]
	hatches.opened.connect(func(_c, _h): opened[0] += 1)
	var coins0 := budget.coins
	Input.action_press("p1_right")
	await secs(0.5)
	Input.action_release("p1_right")
	await secs(1.5)
	check(opened[0] == 1 and budget.coins > coins0, "побежал за монетой — крышка распахнулась")
	check(bahlan.global_position.y > 14 * T and level.is_solid(Vector2i(36, 12)), "Бахлан в погребе, крышка захлопнулась")
	check(rescue.is_trapped(bahlan), "Бахлан застрял («...»)")
	# Игрок переключается на Гвоздева, подходит к люку и держит «строить».
	party.switch_hero()
	await frames(2)
	gvozdev.teleport(feet(35, 12))
	await frames(5)
	var pulled := [0]
	rescue.pulled_out.connect(func(_h, _by): pulled[0] += 1)
	Input.action_press("p1_build")
	await secs(1.0)
	Input.action_release("p1_build")
	check(pulled[0] == 1 and bahlan.global_position.y <= 12 * T + 1, "Гвоздев вытащил Бахлана из погреба")
	check(hatches.hatches[0].state == "closed", "спасатель стоял у люка и сам не провалился")
	await _close()

func _test_hatch_teleport_and_companion() -> void:
	print("Люк: никто не помог / напарник-хвост:")
	_reset_statics()
	await _open(R_BRIDGE)
	await make_active(bahlan)
	gvozdev.teleport(feet(29, 12))
	bahlan.teleport(feet(36, 12))
	await secs(1.5)
	check(rescue.is_trapped(bahlan), "Бахлан провалился в погреб")
	var freed := [0]
	rescue.freed_by_teleport.connect(func(_h): freed[0] += 1)
	await secs(5.5)
	check(freed[0] == 1 and bahlan.global_position.y <= 12 * T + 1, "через 5 с сам «пуф» появился рядом с напарником")
	# Напарник-«хвост» стоит на люке — люк его не ловит.
	bahlan.teleport(feet(40, 12))
	gvozdev.teleport(feet(36, 12))
	await secs(1.0)
	check(hatches.hatches[0].state == "closed" and gvozdev.global_position.y <= 12 * T + 1, "напарника-«хвоста» люк не ловит")
	await _close()

func _test_checkpoint_respawn() -> void:
	print("Чекпоинт:")
	_reset_statics()
	await _open(R_BRIDGE)
	await make_active(bahlan)
	var cp: Dictionary = flow.checkpoints[1]
	bahlan.teleport(cp.pos)
	await frames(5)
	check(flow.current == 1 and cp.raised, "подошёл к флажку — флажок поднялся")
	bahlan.teleport(Vector2(cp.pos.x + 6 * T, level.pixel_rect().end.y + 6 * T))
	gvozdev.teleport(Vector2(cp.pos.x + 7 * T, level.pixel_rect().end.y + 6 * T))
	await frames(5)
	check(bahlan.global_position.distance_to(cp.pos) < T, "упал за край — появился у флажка (%.1f, %.1f)" % [bahlan.global_position.x / T, bahlan.global_position.y / T])
	await _close()

# --- 4. «Бочковая развязка» -------------------------------------------------------------

func body_at(x: float, kind: String = "") -> ExplosiveBody:
	for b in explosives.alive_bodies(kind):
		if absf(b.global_position.x - (x + 0.5) * T) < T * 0.6:
			return b
	return null

func _test_barrels_wrong() -> void:
	print("«Бочковая развязка»: бочку у крепи взорвали на месте:")
	_reset_statics()
	await _open(R_BARRELS)
	check(explosives.alive_bodies("barrel").size() == 6 and explosives.alive_bodies("crate").size() == 2
		and supports.props.size() == 1, "6 бочек, 2 ящика с динамитом, старая крепь")
	await make_active(bahlan)
	gvozdev.teleport(feet(3, 11))
	bahlan.teleport(feet(8, 11))
	bomb(feet(17, 11) + Vector2(0, -8), bahlan)
	await secs(5.0)
	check(supports.props.is_empty(), "взрыв у крепи сломал её")
	check(collapsed >= 4 and budget.fines > 0, "плита над складом рухнула: обвал и штраф (%d блоков, штраф %d)" % [collapsed, budget.fines])
	check(explosives.alive_bodies("barrel").size() == 5, "остальной ряд не задело (бочки далеко)")
	await _close()

func _test_barrels_right() -> void:
	print("«Бочковая развязка»: откатить бочку, потом цепочка:")
	_reset_statics()
	MainScript.run_stars = [3, 3]
	await _open(R_BARRELS)
	await make_active(bahlan)
	gvozdev.teleport(feet(3, 11))
	var b0 := body_at(16, "barrel")
	bahlan.teleport(feet(14, 11))
	await frames(5)
	Input.action_press("p1_right")
	var n := 0
	while is_instance_valid(b0) and b0.global_position.x < 18.6 * T and n < 300:
		await frames(1)
		n += 1
	Input.action_release("p1_right")
	await frames(30)
	check(is_instance_valid(b0) and b0.global_position.x >= 18.5 * T and not b0.is_lit(),
		"Бахлан откатил бочку от крепи (%.1f)" % (b0.global_position.x / T if is_instance_valid(b0) else -1.0))
	bahlan.teleport(feet(9, 11))
	await frames(5)
	bomb(feet(b0.global_position.x / T - 0.5, 11) + Vector2(-T, -8), bahlan)
	await secs(5.0)
	check(chain_max >= 7, "цепочка из %d звеньев" % chain_max)
	check(supports.props.size() == 1 and collapsed == 0, "крепь цела, обвала нет")
	check(solid_count(31, 8, 32, 10) == 0, "ящики пробили стену к выходу")
	check(solid_count(23, 11, 25, 11) == 0, "цепочка вскрыла пол — тайник открыт")
	# Тайник: спрыгнуть за монетами и выпрыгнуть обратно.
	await secs(1.0)
	var coins0 := budget.coins
	bahlan.teleport(feet(23, 13))
	await frames(10)
	bahlan.teleport(feet(24, 13))
	await frames(10)
	check(budget.coins >= coins0 + 2, "в тайнике монеты (%d)" % (budget.coins - coins0))
	Input.action_press("p1_right")
	Input.action_press("p1_jump")
	await secs(0.5)
	Input.action_release("p1_jump")
	await secs(0.3)
	Input.action_release("p1_right")
	await frames(20)
	check(bahlan.global_position.y <= 11 * T + 1, "из тайника выпрыгнули (ряд %.1f)" % (bahlan.global_position.y / T))
	# К выходу — финал прототипа.
	party.toggle_stay()
	await walk_right(bahlan, "p1", flow.exits[0].pos.x, 20.0, false)
	await frames(30)
	# Этап 12: после «Бочковой развязки» — комната 5 «Сломанный лифт», финал теперь там.
	check(flow.state != "play" and not flow.final_card and MainScript.run_stars.size() == 3, "вышли — отчёт комнаты (звёзды в копилку)")
	await secs(4.4)   # этап 15: отчёт длиннее (3,4 с + 0,6 с ухода)
	check(MainScript.room_override == "res://levels/z1_r05.tmj" and not MainScript.carry_stock.is_empty(),
		"дальше — комната 5 «Сломанный лифт», запас с собой")
	await _close()

# --- 5. Исчерпание ресурсов ---------------------------------------------------------------

func _test_exhaustion() -> void:
	print("Исчерпание ресурсов:")
	# «Завал»: всё потратили — ящик у старта выдаёт минимум.
	_reset_statics()
	await _open(R_ZAVAL)
	stock.reset({"dynamite": 0, "wood": 0, "stone": 0})
	bahlan.teleport(crates.crates[0].pos)
	await frames(10)
	check(stock.count("dynamite") == 4 and stock.count("wood") == 2, "«Завал»: ящик выдал 4 шашки и 2 дерева (%s)" % stock_str())
	await _close()
	# «Гнилой мост»: баррикаду разбили, дерево потеряли — ящик за мостом не нужен, у старта выдаёт 6 дерева.
	_reset_statics()
	await _open(R_BRIDGE)
	for y in range(10, 12):
		for x in range(10, 14):
			level.remove_cell(Vector2i(x, y))
	stock.reset({"dynamite": 0, "wood": 0, "stone": 0})
	await frames(2)
	check(int(main.effective_minimum().wood) == 6, "дерева в комнате не осталось — минимум снова 6")
	bahlan.teleport(crates.crates[0].pos)
	await frames(10)
	check(stock.count("wood") == 6 and stock.count("dynamite") == 2, "«Гнилой мост»: ящик выдал 6 дерева и 2 шашки (%s)" % stock_str())
	await _close()
	# «Бочковая развязка»: шашек нет — ящик выдаёт 2.
	_reset_statics()
	await _open(R_BARRELS)
	stock.reset({"dynamite": 0, "wood": 0, "stone": 0})
	bahlan.teleport(crates.crates[0].pos)
	await frames(10)
	check(stock.count("dynamite") == 2, "«Бочковая развязка»: ящик выдал 2 шашки (%s)" % stock_str())
	await _close()
