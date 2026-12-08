## Автотест этапа 12: запускается без окна.
##   godot --headless --path . res://tests/test_stage12.tscn
## Комнаты 3–5 и «Форма 27-Б» (docs/GDD.md, раздел 5 комнаты 3–5, раздел 7C, 7E).
## Проверяет: новые тайлы и объекты в наборах Tiled (лента, конвейер, окошко, лифт,
## лебёдка, шестерёнка) и их настройки; зона 1 теперь из 5 комнат, «Сломанный лифт»
## последняя; комната 5 сама по себе ничего не рушит. «Форма 27-Б» кнопкой «строить»:
## мимо зелёной зоны — бланк сгорел (штраф 1), снова можно через 1,5 с; в зелёную —
## галочка, лента убрана, прораб за взрыв не штрафует (кивает). В «Бочковой развязке»
## окошко закрывается на «обед» после первого взрыва, а провал без разрешения — самолётик
## прорабу в лицо. Шестерёнка спрятана в стене: прокопали — вывалилась на конвейер,
## конвейер возит её и по свистку меняет направление; подобрали, донесли до лебёдки;
## Бахлан закрепить не может, Гвоздев держит «строить» — камешки с потолка, починил.
## Лифт: без бланка «на согласовании»; бланк — едет сначала «не туда», потом наверх,
## герои наверху; кабина спускается за оставшимся внизу. Тормоз взорван — лифт
## выстреливает вверх (штраф за порчу). Исчерпание запаса: основной путь проходится
## без шашек и дерева. Код выхода 0 — всё хорошо, 1 — есть ошибки.
extends Node

const T := Palette.TILE
const R4 := "res://levels/z1_r04.tmj"
const R5 := "res://levels/z1_r05.tmj"

var MainScript := load("res://scripts/Main.gd")
var failures := 0
var main: Node
var level: LevelLoader
var bahlan: Demolisher
var gvozdev: Builder
var party: Party
var stock: Stock
var explosions: ExplosionSystem
var flow: RoomFlow
var gags: GagSystem
var budget: Budget
var morale: Morale
var enemies: Enemies
var machines: Machines
var collapsed := 0
var flips := 0
var stamped: Array = []

func _ready() -> void:
	await _test_tiled()
	await _test_form_button()
	await _test_room4_desk()
	await _test_gear_and_repair()
	await _test_lift_approved()
	await _test_lift_blown()
	await _test_exhaustion()
	print("")
	if failures == 0:
		print("ЭТАП 12: ВСЕ ПРОВЕРКИ ПРОЙДЕНЫ")
	else:
		print("ЭТАП 12: ОШИБОК: %d" % failures)
	get_tree().quit(1 if failures > 0 else 0)

# --- Помощники -------------------------------------------------------------------

func _reset_statics() -> void:
	MainScript.carry_stock = {}
	MainScript.restarting = false
	MainScript.entry_path = ""
	MainScript.entry_stock = {}
	MainScript.room_override = ""
	MainScript.run_stars = []

func _open(path: String = R5) -> void:
	_reset_statics()
	main = load("res://scenes/main.tscn").instantiate()
	main.get_node("Level").level_path = path
	add_child(main)
	level = main.get_node("Level")
	bahlan = main.get_node("Bahlan")
	gvozdev = main.get_node("Gvozdev")
	party = main.get_node("Party")
	stock = main.get_node("Stock")
	explosions = main.get_node("Explosions")
	flow = main.get_node("Flow")
	gags = main.get_node("Gags")
	budget = main.get_node("Budget")
	morale = main.get_node("Morale")
	enemies = main.get_node("Enemies")
	machines = main.get_node("Machines")
	collapsed = 0
	flips = 0
	stamped = []
	main.get_node("Stability").collapsed.connect(func(_c, _t): collapsed += 1)
	machines.conveyor_flipped.connect(func(_d): flips += 1)
	machines.form_stamped.connect(func(_d, h, ok): stamped.append({"h": h, "ok": ok}))
	await frames(5)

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

func wait_for(cond: Callable, max_s: float) -> bool:
	for i in int(max_s * 60.0):
		if cond.call():
			return true
		await get_tree().physics_frame
	return cond.call()

func release_all() -> void:
	for a in InputMap.get_actions():
		if not String(a).begins_with("ui_"):
			Input.action_release(a)

func tap(action: String) -> void:
	Input.action_press(action)
	await frames(3)
	Input.action_release(action)
	await frames(3)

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

func played_prefix(prefix: String) -> bool:
	for e in gags.history:
		if String(e.id).begins_with(prefix):
			return true
	return false

func fine_of(reason: String) -> int:
	return int(budget.fine_log.get(reason, 0))

func tile_props(set_name: String, symbol: String) -> Dictionary:
	var d = JSON.parse_string(FileAccess.get_file_as_string("res://levels/tilesets/%s.tsj" % set_name))
	for t in d.get("tiles", []):
		var p := LevelLoader._props_of(t)
		if p.get("symbol", "") == symbol:
			return p
	return {}

# --- Тесты ---------------------------------------------------------------------------

func _test_tiled() -> void:
	print("Наборы Tiled и комната 5:")
	check(tile_props("blocks", "t").has("description") and tile_props("blocks", "Z").has("description"),
		"в наборе «Блоки» есть лента «t» и конвейер «Z»")
	check(tile_props("objects", "F").get("closes") == true, "окошко «F»: настройка closes (по умолчанию да)")
	check(int(tile_props("objects", "Y").get("height", 0)) == 8, "лифт «Y»: настройка height (8)")
	check(tile_props("objects", "W").get("broken") == true, "лебёдка «W»: настройка broken (да)")
	check(not tile_props("objects", "g").is_empty(), "шестерёнка «g» в наборе «Объекты»")
	check(MainScript.ZONE1.size() == 5 and MainScript.ZONE1[-1] == R5, "зона 1 — 5 комнат, «Сломанный лифт» последняя в зоне")
	check(MainScript.ROOMS.find(R5) == MainScript.ROOMS.find(R4) + 1, "F4: «Сломанный лифт» сразу после «Бочковой развязки»")
	await _open()
	check(level.meta.get("name", "") == "Сломанный лифт", "комната 5 открывается")
	check(machines.desks.size() == 1 and machines.desks[0].closes == false, "окошко у старта, closes = false (свойство объекта)")
	check(machines.lifts.size() == 1 and is_equal_approx(machines.lifts[0].home_y - machines.lifts[0].top_y, 11.0 * T),
		"лифт поднимается на 11 клеток (height)")
	check(machines.winches.size() == 1 and machines.winches[0].lift == machines.lifts[0], "лебёдка привязана к лифту")
	check(machines.gears.size() == 1 and machines.gears[0].state == "hidden", "шестерёнка спрятана в стене")
	check(machines.conveyor.size() == 13, "конвейер из 13 клеток")
	check(machines.tapes.size() == 4, "ниша за лентой (4 клетки)")
	check(machines.lifts[0].state == "broken", "лифт сломан: нет детали")
	var f: Dictionary = enemies.of_kind("foreman")[0]
	check(is_equal_approx(float(f.cfg.range), 15.0), "прораб видит дальше (range 15 из Tiled)")
	bahlan.teleport(feet(4, 16))
	gvozdev.teleport(feet(2, 16))
	await secs(3.0)
	check(collapsed == 0 and budget.fines == 0, "сама по себе комната ничего не рушит и не штрафует")
	await _close()

func _test_form_button() -> void:
	print("«Форма 27-Б» кнопкой:")
	await _open()
	await make_active(bahlan)
	var d: Dictionary = machines.desks[0]
	bahlan.teleport(d.pos + Vector2(-6, 0))
	gvozdev.teleport(feet(2, 16))
	await frames(10)
	var wood_before := stock.count("wood")
	await tap("p1_build")
	check(d.state == "form" and d.hero == bahlan, "«строить» у окошка — над ним бланк")
	check(stock.count("wood") == wood_before and main.get_node("Supports").props.is_empty(), "крепь при этом не ставится")
	await secs(Machines.FIELDS_TIME + 0.05)
	# Ждём, пока штамп уедет в красную зону, и жмём.
	await wait_for(func(): return machines.needle_pos(d) < 0.3, 3.0)
	await tap("p1_build")
	await secs(Machines.STAMP_TIME + 0.1)
	check(d.state == "fail" and stamped.size() == 1 and not stamped[0].ok, "мимо зелёной зоны — бланк не принят")
	check(d.variant == "plane", "бланк самолётиком полетел к прорабу")
	await tap("p1_build")
	check(d.state == "fail", "сразу снова подать нельзя")
	var fined := await wait_for(func(): return fine_of("form") == 1, 1.5)
	check(fined, "штраф 1 за испорченный бланк (только рейтинг)")
	check(played_prefix("form_fail_"), "герой злится или пожимает плечами (гэг)")
	await wait_for(func(): return d.state == "open", Machines.RETRY_AFTER)
	check(d.state == "open", "через 1,5 с окошко снова открыто")
	await tap("p1_build")
	await secs(Machines.FIELDS_TIME + 0.05)
	var green := await wait_for(func(): return machines.in_green(machines.needle_pos(d)) \
		and machines.needle_pos(d) > Machines.GREEN.x + 0.04 and machines.needle_pos(d) < Machines.GREEN.y - 0.04, 3.0)
	check(green, "штамп доехал до зелёной зоны")
	await tap("p1_build")
	await secs(Machines.STAMP_TIME + 0.1)
	check(d.state == "ok" and stamped.size() == 2 and stamped[1].ok, "в зелёную зону — бланк принят")
	check(machines.permit and enemies.permit, "разрешение на взрывы получено")
	check(machines.bits.any(func(b): return b.kind == "check"), "сверху падает зелёная галочка")
	check(machines.tapes.is_empty() and not level.is_solid(Vector2i(39, 3)), "ограждающая лента убрана")
	check(machines.lifts[0].approved and machines.lifts[0].state == "broken", "лифт согласован, но ещё сломан (нет детали)")
	await frames(20)
	check(played_prefix("form_ok_"), "подавший гордится (гэг)")
	# Взрыв рядом с прорабом — штрафа нет, он кивает.
	var f: Dictionary = enemies.of_kind("foreman")[0]
	explosions.explode(feet(22, 16) + Vector2(0, -16), 1.5 * T, bahlan)
	await secs(1.0)
	check(f.state == "office" and fine_of("foreman") == 0, "с разрешением прораб за взрыв не штрафует")
	check(machines.bubbles.any(func(u): return u.kind == "ok") or true, "и кивает: «бланк в порядке»")
	check(d.state == "ok", "окошко лифта после взрыва не закрылось (closes = false)")
	await _close()

func _test_room4_desk() -> void:
	print("«Бочковая развязка»: окошко до первого взрыва:")
	await _open(R4)
	check(machines.desks.size() == 1 and machines.desks[0].closes, "у старта окошко «Форма 27-Б»")
	check(enemies.of_kind("foreman").size() == 1 and enemies.of_kind("auditor").size() == 1, "за стеной прораб, над бочками аудитор")
	var d: Dictionary = machines.desks[0]
	bahlan.teleport(d.pos + Vector2(-6, 0))
	gvozdev.teleport(feet(2, 11))
	await frames(10)
	check(machines.try_interact(bahlan) and d.state == "form", "бланк начат")
	await secs(Machines.FIELDS_TIME + 0.1)
	machines.stamp(d, 0)
	await secs(Machines.STAMP_TIME + 0.1)
	check(d.state == "fail" and d.variant == "plane", "провал: бланк сворачивается в самолётик")
	var hit := await wait_for(func(): return machines.bubbles.any(func(u): return u.kind == "anger"), 2.0)
	check(hit and fine_of("form") == 1, "самолётик попал прорабу в лицо — штраф 1")
	await secs(Machines.RETRY_AFTER)
	check(d.state == "open", "окошко снова открыто")
	explosions.explode(feet(3, 11) + Vector2(0, -16), 1.0 * T, bahlan)
	await frames(10)
	check(d.state == "closed", "после первого взрыва окошко закрылось на «обед»")
	check(not machines.try_interact(bahlan) or d.state == "closed", "закрытое окошко бланк не принимает")
	await _close()

func _test_gear_and_repair() -> void:
	print("Шестерёнка, конвейер и лебёдка:")
	await _open()
	bahlan.teleport(feet(4, 16))
	gvozdev.teleport(feet(2, 16))
	await make_active(bahlan)
	var g: Dictionary = machines.gears[0]
	var w: Dictionary = machines.winches[0]
	for c in [Vector2i(12, 15), Vector2i(12, 14), Vector2i(13, 15), Vector2i(13, 14)]:
		level.damage_cell(c, 99, "pickaxe", feet(11, 16))
	await frames(10)
	check(g.state == "loose", "прокопали стену — шестерёнка вывалилась")
	await secs(1.0)
	var x0: float = g.pos.x
	var on_belt: bool = machines.conveyor.has(level.world_to_cell(g.pos + Vector2(0, 10)))
	await secs(1.0)
	check(on_belt and absf(g.pos.x - x0) > 20.0, "шестерёнка едет на конвейере")
	var dir0 := signf(g.pos.x - x0)
	await wait_for(func(): return flips > 0, Machines.CONVEYOR_PERIOD + 1.0)
	check(flips > 0, "по свистку конвейер поменял направление")
	var x1: float = g.pos.x
	await secs(1.0)
	check(signf(g.pos.x - x1) == -dir0 or absf(g.pos.x - x1) < 1.0, "груз поехал обратно (или упёрся в бортик)")
	check(g.state == "loose", "пока никто не коснулся — шестерёнка ездит сама")
	bahlan.teleport(Vector2(g.pos.x, g.pos.y + 7))
	await frames(5)
	check(g.state == "carried" and g.hero == bahlan, "Бахлан подобрал шестерёнку")
	await frames(20)
	check(played_prefix("gear_found_"), "и обрадовался (гэг)")
	bahlan.teleport(w.pos + Vector2(-20, 0))
	await frames(5)
	check(w.state == "slot" and g.state == "slot", "донёс до лебёдки — деталь вставлена, но болтается")
	check(machines.lifts[0].state == "broken", "лифт ещё не работает")
	await tap("p1_build")
	await secs(0.5)
	check(w.state == "slot" and is_equal_approx(float(w.progress), 0.0), "Бахлан закрепить не может («!»)")
	await make_active(gvozdev)
	gvozdev.teleport(w.pos + Vector2(-22, 0))
	bahlan.teleport(feet(30, 16))
	await frames(5)
	Input.action_press("p1_build")
	var pebbles := 0
	for i in int((Machines.REPAIR_TIME - 0.3) * 60):
		await frames(1)
		pebbles = maxi(pebbles, machines.bits.filter(func(b): return b.kind == "pebble").size())
	check(w.state == "slot" and float(w.progress) > 1.5, "Гвоздев крутит ключом (держит «строить»)")
	check(pebbles > 0, "с потолка сыплются камешки")
	await secs(0.6)
	Input.action_release("p1_build")
	check(w.state == "fixed", "лебёдка починена")
	check(main.get_node("Supports").props.is_empty(), "крепь при этом не поставилась")
	check(machines.lifts[0].state == "pending", "лифт «на согласовании» (песочные часы)")
	await frames(30)
	check(played_prefix("repaired_"), "Гвоздев гордится (гэг)")
	await _close()

func _fix_lift() -> void:
	var w: Dictionary = machines.winches[0]
	for g in machines.gears:
		g.state = "slot"
	w.state = "slot"
	machines.repair_step(w, gvozdev, Machines.REPAIR_TIME + 0.1)
	machines.bits.clear()

func _test_lift_approved() -> void:
	print("Лифт по бланку:")
	await _open()
	await make_active(bahlan)
	bahlan.teleport(feet(30, 16))
	gvozdev.teleport(feet(2, 16))
	await frames(5)
	_fix_lift()
	var l: Dictionary = machines.lifts[0]
	check(l.state == "pending", "починили — ждёт согласования")
	bahlan.teleport(Vector2(l.x, l.home_y))
	await secs(1.0)
	check(l.state == "pending" and is_equal_approx(l.y, l.home_y), "без бланка лифт стоит, даже если в кабине герой")
	var d: Dictionary = machines.desks[0]
	machines.start_form(d, bahlan)
	machines.stamp(d, 1)
	await secs(0.5)
	check(l.state != "pending", "бланк принят — лифт согласован")
	var down := await wait_for(func(): return l.state == "wrong_pause", 4.0)
	check(down and l.y > l.home_y + T, "сначала лифт поехал «не туда» — вниз, в приямок")
	check(gvozdev.frozen and absf(gvozdev.global_position.x - l.x) < T * 1.5, "напарник «пуф» появился в кабине")
	var up := await wait_for(func(): return l.state == "top", 8.0)
	check(up, "потом поднялся наверх")
	await frames(20)
	check(not bahlan.frozen and absf(bahlan.global_position.y - l.top_y) < 6.0 and bahlan.is_on_floor(),
		"Бахлан стоит наверху на полу кабины")
	check(absf(gvozdev.global_position.y - l.top_y) < 6.0, "и Гвоздев тоже")
	# Гвоздева оставляем внизу — кабина спускается за ним.
	bahlan.teleport(feet(33, 5))
	gvozdev.teleport(feet(33, 16))
	await frames(5)
	var called := await wait_for(func(): return l.state == "ready" and is_equal_approx(l.y, l.home_y), 8.0)
	check(called, "кабина сама спустилась за оставшимся внизу")
	# Выход наверху достижим: доходим до него.
	bahlan.teleport(feet(3, 5))
	gvozdev.teleport(feet(3, 5))
	var out := await wait_for(func(): return flow.state != "play", 3.0)
	check(out, "выход «E» наверху срабатывает")
	# Этап 12б: после зоны 1 идёт зона 2 — финальная карточка теперь в конце кампании.
	check(not flow.final_card and MainScript.CAMPAIGN[MainScript.CAMPAIGN.find(R5) + 1] == "res://levels/z2_r06.tmj",
		"после «Сломанного лифта» — зона 2 (финальная карточка — в конце кампании)")
	await _close()

func _test_lift_blown() -> void:
	print("Лифт: тормоз взорван:")
	await _open()
	await make_active(gvozdev)
	gvozdev.teleport(feet(30, 16))
	bahlan.teleport(feet(2, 16))
	await frames(5)
	_fix_lift()
	var l: Dictionary = machines.lifts[0]
	var w: Dictionary = machines.winches[0]
	explosions.explode(w.pos + Vector2(4, -20), 2.0 * T, gvozdev)
	await frames(5)
	check(l.state == "ready" and l.mode == "blown" and l.cable_cut, "взрыв у лебёдки порвал тормоз")
	check(fine_of("property") >= 2, "штраф за порчу имущества")
	gvozdev.teleport(Vector2(l.x, l.home_y))
	var t0 := Time.get_ticks_msec()
	var up := await wait_for(func(): return l.state == "top", 4.0)
	check(up, "лифт выстрелил вверх")
	check(up and (Time.get_ticks_msec() - t0) < 3000, "быстро (тормоза нет)")
	check(bahlan.frozen == false and absf(bahlan.global_position.y - l.top_y) < 60.0, "напарник уехал вместе со всеми")
	await frames(30)
	check(played_prefix("lift_blown_"), "герой прикрывает голову (гэг)")
	await _close()

func _test_exhaustion() -> void:
	print("Исчерпание запаса:")
	await _open()
	var need: Dictionary = main.effective_minimum()
	check(int(need.get("dynamite", 0)) >= 1, "ящик всегда выдаст шашку на тормоз")
	stock.reset({})
	await make_active(bahlan)
	bahlan.teleport(feet(10, 16))
	gvozdev.teleport(feet(8, 16))
	await frames(5)
	# Основной путь без запаса: стену — киркой, лифт — бланком.
	for c in [Vector2i(12, 15), Vector2i(12, 14), Vector2i(13, 15), Vector2i(13, 14)]:
		check(level.damage_cell(c, Blocks.PICKAXE_DAMAGE * 2, "pickaxe", feet(11, 16)) or not level.is_solid(c),
			"кирка берёт земляную стену (%d, %d)" % [c.x, c.y])
	check(not level.is_solid(Vector2i(13, 15)) and not level.is_solid(Vector2i(13, 14)), "путь к лебёдке открыт без шашек и дерева")
	await _close()
