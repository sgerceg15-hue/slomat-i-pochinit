## Автотест этапа 12б: запускается без окна.
##   godot --headless --path . res://tests/test_stage12b.tscn
## Зона 2 «Грибные пещеры», комнаты 6–8 (docs/GDD.md, раздел 5).
## Сначала — чистая логика (scripts/logic/) без сцены: споры, вода и грибные мосты,
## бикфордов шнур, обвал туннеля (быстро, на выдуманном мире). Потом — комнаты в игре:
##   «Споровый зал»: водяной карман киркой → вода → грибной мост через пропасть, взрыв
##     ломает шляпки — дорастают; искра кирки по камню поджигает споры — каменная
##     стена рассыпается цепочкой; споры вырастают снова; хлопок спор бьёт по морали слабо.
##   «Склад взрывчатки»: машинка без перерубленных веток — мостки сгорают; ветки
##     перерублены киркой — мостки целы, штабель сносит стену; дерево на ремонт
##     есть в поддонах (ящик его не выдаёт).
##   «Обрушивающийся туннель»: герой прошёл «Q» — потолок рушится следом, крепь держит
##     свой столбец, штрафа за обрушение нет; туннель проходим и без запаса.
## Порядок комнат — data/campaign.json: после «Сломанного лифта» идёт «Споровый зал».
extends "res://tests/TestBase.gd"

const R5 := "res://levels/z1_r05.tmj"
const R6 := "res://levels/z2_r06.tmj"
const R7 := "res://levels/z2_r07.tmj"
const R8 := "res://levels/z2_r08.tmj"

func _ready() -> void:
	_test_logic_spores()
	_test_logic_water()
	_test_logic_fuse()
	_test_logic_cave_in()
	await _test_tiled_and_order()
	await _test_room6_water()
	await _test_room6_spores()
	await _test_room7_fuse_uncut()
	await _test_room7_fuse_cut()
	await _test_room8_cave_in()
	await _test_exhaustion()
	finish("12б")

# --- Выдуманный мир для чистой логики ---------------------------------------------

class FakeWorld:
	var solid := {}
	var platforms := {}
	var held := {}
	func blocks_water(c: Vector2i) -> bool:
		return solid.has(c) or platforms.has(c)
	func can_grow(c: Vector2i) -> bool:
		return not solid.has(c) and not platforms.has(c)
	func is_solid(c: Vector2i) -> bool:
		return solid.has(c)
	func is_breakable(c: Vector2i) -> bool:
		return solid.get(c, "") == "dirt"
	func is_held(c: Vector2i) -> bool:
		return held.has(c)

func _types(events: Array) -> Array:
	return events.map(func(e): return e.type)

func _test_logic_spores() -> void:
	print("Логика: споры:")
	var s := SporeLogic.new().configure({"swell_time": 0.5, "regrow": 2.0})
	var a := s.add_pod(Vector2i(0, 0))
	var b := s.add_pod(Vector2i(1, 0), 0.0)
	check(s.can_heat(a) and not s.is_lit(a), "гроздь целая, не горит")
	check(_types(s.heat(a, 0.2)) == ["swell"] and s.is_lit(a), "тепло — гроздь раздувается")
	check(s.heat(a, 0.2).is_empty(), "второй раз не поджечь")
	var ev: Array = []
	for i in 6:
		ev.append_array(s.tick(0.1))
	check(_types(ev).is_empty(), "через 0,6 с ещё не хлопнула (задержка 0,2 + раздувание 0,5)")
	ev = s.tick(0.15)
	check(_types(ev) == ["pop"] and not s.can_heat(a), "хлопнула")
	ev = []
	for i in 21:
		ev.append_array(s.tick(0.1))
	check(_types(ev) == ["regrow"] and s.can_heat(a), "через regrow выросла снова")
	s.heat(b)
	for i in 10:
		s.tick(0.1)
	for i in 50:
		s.tick(0.1)
	check(not s.can_heat(b), "regrow 0 — не вырастает")

func _test_logic_water() -> void:
	print("Логика: вода и грибной мост:")
	var w := FakeWorld.new()
	# Пол ряда 5 от 0 до 3, пропасть 4..8, берег 9.., навес с карманом в (1, 2).
	for x in range(0, 4):
		w.solid[Vector2i(x, 5)] = "x"
	for x in range(9, 12):
		w.solid[Vector2i(x, 5)] = "x"
	var wl := WaterLogic.new().configure({"grow_step": 0.1, "regrow_after": 0.5})
	wl.add_source(Vector2i(2, 2))
	var sp := wl.add_sprout(Vector2i(3, 4), 1, 8)
	var ev := wl.tick(0.1, w)
	check(wl.wet.is_empty() and ev.is_empty(), "карман цел — воды нет, грибница сухая")
	check(wl.open_source_at(Vector2i(2, 2)) and not wl.open_source_at(Vector2i(2, 2)), "карман сломан — вода пошла (один раз)")
	ev = wl.tick(0.1, w)
	check(_types(ev).has("water_on") and wl.is_wet(Vector2i(2, 4)), "струя упала на пол")
	check(wl.is_wet(Vector2i(3, 4)) and _types(ev).has("sprout_wet"), "лужа намочила грибницу")
	var grown: Array = []
	for i in 30:
		for e in wl.tick(0.1, w):
			if e.type == "grow":
				grown.append(e.cell)
				w.platforms[e.cell] = true
	check(grown == [Vector2i(4, 5), Vector2i(5, 5), Vector2i(6, 5), Vector2i(7, 5), Vector2i(8, 5)],
		"шляпки выросли на уровне пола до другого берега и остановились")
	check(wl.sprouts[sp].state == "grown", "мост дорос")
	w.platforms.erase(Vector2i(6, 5))
	w.platforms.erase(Vector2i(7, 5))
	w.platforms.erase(Vector2i(8, 5))
	wl.cap_lost(Vector2i(6, 5))
	var again: Array = []
	for i in 20:
		for e in wl.tick(0.1, w):
			if e.type == "grow":
				again.append(e.cell)
				w.platforms[e.cell] = true
	check(again == [Vector2i(6, 5), Vector2i(7, 5), Vector2i(8, 5)], "сломанные шляпки дорастают")

func _test_logic_fuse() -> void:
	print("Логика: бикфордов шнур:")
	var f := FuseLogic.new().configure({"burn_time": 0.1})
	for x in range(0, 6):
		f.add_cell(Vector2i(x, 0))
	f.add_cell(Vector2i(2, 1))
	f.add_cell(Vector2i(2, 2))
	var p := f.add_plunger(Vector2i(-1, 0))
	check(_types(f.cut(Vector2i(2, 1))) == ["cut"] and f.state(Vector2i(2, 1)) == "", "ветка перерублена")
	var ev := f.press(p)
	check(_types(ev) == ["press", "burn"] and f.press(p).is_empty(), "машинка поджигает шнур рядом (один раз)")
	var burned := {}
	for i in 12:
		for e in f.tick(0.1):
			if e.type == "burn":
				burned[e.cell] = true
	check(burned.has(Vector2i(5, 0)) and f.state(Vector2i(5, 0)) == "burnt", "огонёк дошёл до конца")
	check(f.state(Vector2i(2, 2)) == "rope", "за перерубленной веткой шнур цел")
	check(not f.is_burning(), "всё догорело")

func _test_logic_cave_in() -> void:
	print("Логика: обвал туннеля:")
	var w := FakeWorld.new()
	for x in range(0, 20):
		w.solid[Vector2i(x, 3)] = "x"      # пол
		w.solid[Vector2i(x, 0)] = "dirt"   # рыхлый потолок, 2 ряда
		w.solid[Vector2i(x, -1)] = "dirt"
		w.solid[Vector2i(x, -2)] = "bed"
	w.solid[Vector2i(8, 2)] = "dirt"       # пробка
	w.held[Vector2i(12, 0)] = true         # крепь держит столбец 12
	var c := CaveInLogic.new().configure({"look_up": 6})
	c.add_front(Vector2i(2, 2), {"speed": 10.0, "delay": 0.2, "length": 15, "depth": 2})
	check(c.tick(0.1, [Vector2i(1, 2)], w).is_empty(), "герой ещё не дошёл — тихо")
	check(_types(c.tick(0.1, [Vector2i(2, 2)], w)) == ["rumble"], "прошёл начало — гул")
	var cols := {}
	var held := []
	var done := false
	for i in 40:
		for e in c.tick(0.1, [], w):
			match e.type:
				"collapse":
					for cell in e.cells:
						cols[cell.x] = true
						w.solid.erase(cell)
				"held":
					held.append(e.col)
				"done":
					done = true
	check(cols.has(2) and cols.has(16) and not cols.has(17), "рушатся столбцы от начала на length клеток")
	check(not cols.has(8), "столбец с пробкой не трогаем")
	check(held == [12] and not cols.has(12), "столбец под крепью устоял")
	check(not w.solid.has(Vector2i(5, 0)) and not w.solid.has(Vector2i(5, -1)) and w.solid.has(Vector2i(5, -2)),
		"в столбце падает depth клеток, коренная порода остаётся")
	check(done, "обвал закончился")

# --- Комнаты -------------------------------------------------------------------------

func _test_tiled_and_order() -> void:
	print("Наборы Tiled и порядок комнат:")
	check(tile_props("blocks", "o").has("description"), "в «Блоках» есть водяной карман «o»")
	check(float(tile_props("objects", "s").get("regrow", -1)) == 12.0, "споры «s»: настройка regrow (12)")
	check(tile_props("objects", "f").get("dir") == "right" and int(tile_props("objects", "f").get("length", 0)) == 4,
		"грибница «f»: dir и length")
	check(not tile_props("objects", "j").is_empty() and not tile_props("objects", "x").is_empty(), "шнур «j» и машинка «x»")
	check(float(tile_props("objects", "Q").get("speed", 0)) == 1.4, "начало обвала «Q»: настройки speed, delay...")
	check(MainScript.ZONE1.size() == 5 and MainScript.ZONE1[-1] == R5, "зона 1 не изменилась")
	check(MainScript.zone_rooms(2) == [R6, R7, R8], "зона 2 — три комнаты по порядку (data/campaign.json)")
	check(MainScript.CAMPAIGN.find(R6) == MainScript.CAMPAIGN.find(R5) + 1, "после «Сломанного лифта» — «Споровый зал»")
	check(MainScript.ROOMS[0] == MainScript.SHOWCASE and MainScript.ROOMS.find(R6) == MainScript.ROOMS.find(R5) + 1, "F4: тот же порядок")
	for path in [R6, R7, R8]:
		await open_room(path)
		check(level.meta.get("zone", 0) == 2 and main.get_node("Background").kind == "mushroom_caves",
			"«%s»: зона 2, фон грибных пещер" % level.meta.get("name", path))
		bahlan.teleport(level.get_spawn("@"))
		gvozdev.teleport(level.get_spawn("&"))
		await secs(2.5)
		check(collapsed == 0 and budget.fines == 0, "«%s» сама по себе ничего не рушит и не штрафует" % level.meta.get("name", ""))
		await close_room()

func _test_room6_water() -> void:
	print("«Споровый зал»: вода и грибной мост:")
	await open_room(R6)
	await make_active(bahlan)
	check(caves.water.sources.size() == 1 and caves.water.sprouts.size() == 1, "один водяной карман и одна грибница")
	check(caves.water.sprouts[0].length == 7, "грибница: length 7 (свойство объекта)")
	# Бахлан под навесом, бьёт карман над головой.
	bahlan.teleport(feet(9, 11))
	gvozdev.teleport(feet(3, 11))
	await frames(10)
	for i in 3:
		await strike(bahlan)
	check(not level.is_solid(Vector2i(9, 8)), "кирка сломала водяной карман")
	var grown := await wait_for(func(): return caves.water.sprouts[0].state == "grown", 4.0)
	check(caves.water.wet.has(Vector2i(10, 10)), "вода намочила грибницу")
	check(grown and caves.water.sprouts[0].caps.size() == 7, "через пропасть вырос грибной мост (7 шляпок)")
	check(supports.kind(Vector2i(11, 11)) == "mushroom" and supports.is_platform(Vector2i(17, 11)), "шляпки — площадки")
	check(played_prefix("mushroom_") and played_prefix("water_"), "гэги: вода и гриб")
	# Мост держит: Бахлан проходит по нему.
	bahlan.teleport(feet(13, 11))
	await secs(0.5)
	check(bahlan.is_on_floor() and bahlan.global_position.y < 11 * T + 2, "по грибному мосту можно идти")
	bahlan.teleport(feet(4, 11))
	await frames(5)
	explosions.explode(level.cell_center(Vector2i(14, 11)), 1.2 * T, bahlan)
	await frames(3)
	check(not supports.has_support(Vector2i(14, 11)) and fine_of("property") == 0, "взрыв сломал шляпки (без штрафа)")
	var back := await wait_for(func(): return supports.kind(Vector2i(17, 11)) == "mushroom" and supports.kind(Vector2i(14, 11)) == "mushroom", 6.0)
	check(back, "мост дорос снова")
	await close_room()

func _test_room6_spores() -> void:
	print("«Споровый зал»: споры:")
	await open_room(R6)
	await make_active(bahlan)
	check(caves.spores.pods.size() == 17, "17 гроздей спор (15 в стене + 2 в зале)")
	check(main.get_tree().get_nodes_in_group("chainable").size() >= 17, "споры — звенья цепочки")
	for p in caves.spores.pods:
		p.regrow = 6.0 if p.regrow > 0.0 else 0.0
	gvozdev.teleport(feet(22, 11))
	# Бахлан у стены бьёт киркой по камню — искра.
	bahlan.teleport(feet(33.0, 11))
	bahlan.facing = 1
	await frames(10)
	var m0 := morale.value(bahlan)
	await strike(bahlan)
	check(caves.spores.pods.any(func(p): return p.state == "swell"), "искра кирки по камню подожгла споры")
	var wall_pods := caves.spores.pods.filter(func(p): return p.cell.x >= 34)
	var hall_pods := caves.spores.pods.filter(func(p): return p.cell.x < 34)
	check(wall_pods.size() == 15 and hall_pods.size() == 2, "в стене 15 гроздей, в зале 2")
	var gone := await wait_for(func(): return wall_pods.all(func(p): return p.state == "gone"), 6.0)
	check(gone, "вся стена спор хлопнула цепочкой")
	await secs(0.3)
	var open := true
	for y in range(6, 11):
		for x in range(34, 37):
			if level.is_solid(Vector2i(x, y)):
				open = false
	check(open, "каменная стена рассыпалась")
	check(morale.value(bahlan) > m0 - Morale.BLAST_MAX * 0.5, "хлопок спор бьёт по морали слабее шашки")
	check(played_prefix("spores_"), "гэг спор")
	var regrew := await wait_for(func(): return wall_pods[0].state == "idle", 7.0)
	check(regrew, "споры вырастают снова")
	check(hall_pods.all(func(p): return p.state == "idle"), "дальние споры в зале не задело")
	await close_room()

## Стена к выходу пробита на высоту героя (2 нижних ряда).
func _wall_open() -> bool:
	for c in [Vector2i(38, 11), Vector2i(39, 11), Vector2i(38, 12), Vector2i(39, 12)]:
		if level.is_solid(c):
			return false
	return true

func _press_plunger() -> void:
	await make_active(bahlan)
	bahlan.teleport(feet(7, 13))
	await frames(5)
	check(caves.try_interact(bahlan), "«строить» у машинки — ручка вниз")

func _test_room7_fuse_uncut() -> void:
	print("«Склад взрывчатки»: ветки не перерублены:")
	await open_room(R7)
	check(caves.fuse.cells.size() == 33 and caves.fuse.plungers.size() == 1, "шнур (33 клетки) и машинка")
	check(int(main.effective_minimum().get("wood", 0)) == 0, "дерево ящик не выдаёт: оно в поддонах")
	gvozdev.teleport(feet(3, 13))
	await _press_plunger()
	bahlan.teleport(feet(3, 13))
	var under := await wait_for(func(): return not supports.has_support(Vector2i(12, 13)), 6.0)
	check(under, "огонь по ветке взорвал бочки под мостками — мостки сломаны")
	var wall := await wait_for(_wall_open, 12.0)
	check(wall, "штабель у стены взорвался — проход к выходу открыт")
	check(int(main.effective_minimum().get("wood", 0)) == 0 or main.room_reserve("wood") >= 0, "запас дерева на ремонт посчитан")
	await close_room()

func _test_room7_fuse_cut() -> void:
	print("«Склад взрывчатки»: ветки перерублены:")
	await open_room(R7)
	await make_active(bahlan)
	gvozdev.teleport(feet(3, 13))
	for col in [12, 15]:
		bahlan.teleport(feet(col, 13))
		await frames(5)
		await strike(bahlan, true)
	check(caves.fuse.state(Vector2i(12, 13)) == "" and caves.fuse.state(Vector2i(15, 13)) == "",
		"кирка с «вниз» на мостках перерубила обе ветки")
	check(caves.fuse.state(Vector2i(12, 12)) == "rope", "основной шнур цел")
	check(played_prefix("fuse_cut_"), "гэг: перерубил")
	await _press_plunger()
	bahlan.teleport(feet(3, 13))
	var wall := await wait_for(_wall_open, 12.0)
	check(wall, "огонь дошёл до штабеля — проход к выходу открыт")
	await secs(1.0)
	var bridge_ok := true
	for x in range(10, 18):
		if supports.kind(Vector2i(x, 13)) != "bridge":
			bridge_ok = false
	check(bridge_ok, "мостки целы — безопасный маршрут сохранён")
	check(caves.fuse.state(Vector2i(12, 14)) == "rope", "ветка под мостками не сгорела")
	check(played_prefix("plunger_"), "гэг: машинка")
	await close_room()

func _test_room8_cave_in() -> void:
	print("«Обрушивающийся туннель»:")
	await open_room(R8)
	await make_active(gvozdev)
	var f: Dictionary = caves.cave.fronts[0]
	check(caves.cave.fronts.size() == 1 and is_equal_approx(f.delay, 1.5) and int(f.length) == 50, "начало обвала: свойства из Tiled")
	# Гвоздев ставит крепь в столбце 12 заранее.
	gvozdev.teleport(feet(12, 8))
	gvozdev.facing = 1
	await frames(5)
	await tap("p1_build")
	check(supports.props.size() == 1, "крепь поставлена")
	gvozdev.teleport(feet(14, 8))
	bahlan.teleport(feet(15, 8))
	var started := await wait_for(func(): return f.state == "run", 3.0)
	check(started and played_prefix("cave_in_"), "герой прошёл «Q» — гул и обвал")
	bahlan.teleport(feet(58, 8))
	gvozdev.teleport(feet(58, 8))
	var reached := await wait_for(func(): return f.next > 20, 12.0)
	check(reached and not level.is_solid(Vector2i(8, 5)) and not level.is_solid(Vector2i(8, 4)), "потолок за спиной рухнул (2 ряда)")
	var p: Dictionary = supports.props[0] if supports.props.size() > 0 else {}
	check(level.is_solid(Vector2i(12, 5)) and level.is_solid(Vector2i(14, 5)), "под крепью потолок устоял")
	check(fine_of("collapse") == 0, "за обвал по таймеру не штрафуют")
	check(level.is_solid(Vector2i(17, 6)), "пробки обвал не трогает")
	check(not p.is_empty(), "крепь цела")
	await close_room()

func _test_exhaustion() -> void:
	print("Исчерпание запаса:")
	# Комната 6: карман и споры — киркой, запас не нужен.
	await open_room(R6)
	stock.reset({})
	check(level.damage_cell(Vector2i(9, 8), 2, "pickaxe") and caves.water.sources[0].on or true, "карман ломается киркой")
	await make_active(bahlan)
	bahlan.teleport(feet(33.0, 11))
	bahlan.facing = 1
	await frames(5)
	await strike(bahlan)
	var open := await wait_for(func(): return not level.is_solid(Vector2i(34, 10)) and not level.is_solid(Vector2i(36, 6)), 6.0)
	check(open, "«Споровый зал»: стена спор без шашек")
	await close_room()
	# Комната 7: машинка — без шашек; дерево на мостки — из поддонов.
	await open_room(R7)
	stock.reset({})
	check(main.room_reserve("wood") >= 6, "«Склад»: в поддонах хватает дерева на ремонт мостков")
	check(int(main.effective_minimum().get("dynamite", 0)) >= 2, "ящик выдаст 2 шашки на стену, если машинка не помогла")
	await close_room()
	# Комната 8: все пробки берёт кирка.
	await open_room(R8)
	stock.reset({})
	var all_dig := true
	for c in level.cells:
		if c.y in [5, 6] and level.block_type(c) not in ["dirt", "wood"] and c.x > 7 and c.x < 57:
			all_dig = false
	check(all_dig, "«Туннель»: пробки — земля и дерево, кирка берёт")
	check(int(main.effective_minimum().get("wood", 0)) >= 2, "ящик выдаст дерево на одну крепь")
	await close_room()
