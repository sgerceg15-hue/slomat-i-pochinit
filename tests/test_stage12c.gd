## Автотест этапа 12в: запускается без окна.
##   godot --headless --path . res://tests/test_stage12c.tscn
## Зона 3 «Подземные офисы», комнаты 9–10 (docs/GDD.md, раздел 5).
## Сначала — чистая логика (scripts/logic/) без сцены: двери, кресла, трон, капканы.
## Потом — комнаты в игре:
##   «Кабинеты»: перегородка ломается с одного удара — штраф «перепланировка»; дверь
##     бьёт стоящего за ней; рычаг открывает тайник с троном — смыв и «премия»;
##     лифт по бланку поднимает к выходу.
##   «Совещание»: кресла пинаются и разлетаются от взрыва (близкий — ломает, штраф);
##     заготовку капкана берёт только Гвоздев, капкан ловит прораба, удар киркой —
##     бланки разлетаются, штрафа нет; заготовка возвращается.
## Порядок комнат — data/campaign.json: после «Обрушивающегося туннеля» — «Кабинеты».
extends "res://tests/TestBase.gd"

const R8 := "res://levels/z2_r08.tmj"
const R9 := "res://levels/z3_r09.tmj"
const R10 := "res://levels/z3_r10.tmj"

func _ready() -> void:
	_test_logic_doors()
	_test_logic_chairs()
	_test_logic_throne()
	_test_logic_traps()
	await _test_tiled_and_order()
	await _test_room9_partition_and_door()
	await _test_room9_secret_throne()
	await _test_room9_lift()
	await _test_room10_chairs()
	await _test_room10_traps()
	await _test_exhaustion()
	finish("12в")

# --- Выдуманный мир для чистой логики ---------------------------------------------

class FakeWorld:
	var solid := {}
	func is_solid(c: Vector2i) -> bool:
		return solid.has(c)
	## Капкан: клетка пустая, под ней пол.
	func can_trap(c: Vector2i) -> bool:
		return not solid.has(c) and solid.has(c + Vector2i.DOWN)

## Пол на строке row от x0 до x1 и стены по краям.
func _floor_world(x0: int, x1: int, row: int) -> FakeWorld:
	var w := FakeWorld.new()
	for x in range(x0, x1 + 1):
		w.solid[Vector2i(x, row)] = true
	for y in range(row - 4, row):
		w.solid[Vector2i(x0, y)] = true
		w.solid[Vector2i(x1, y)] = true
	return w

func _types(events: Array) -> Array:
	return events.map(func(e): return e.type)

func _hero(id: int, x: float, y: float, vx: float = 0.0) -> Dictionary:
	return {"id": id, "pos": Vector2(x, y), "vel": Vector2(vx, 0)}

func _test_logic_doors() -> void:
	print("Логика: двери:")
	var d := DoorLogic.new().configure({"tile": 32.0, "open_time": 1.0})
	d.add_door(Vector2i(5, 3))   # проём x 160..192, ноги на y 128
	var ev := d.tick(0.1, [_hero(0, 100.0, 128.0, 100.0), _hero(1, 210.0, 128.0)])
	check(ev.is_empty() and d.doors[0].state == "closed", "никого в проёме — дверь закрыта")
	ev = d.tick(0.1, [_hero(0, 172.0, 128.0, 100.0), _hero(1, 210.0, 128.0)])
	check(_types(ev) == ["open", "smack"] and d.doors[0].dir == 1, "вошёл — дверь распахнулась вправо, стоящий за ней получил по лбу")
	check(ev[1].hero == 1, "по лбу — тот, кто за дверью")
	ev = d.tick(0.5, [_hero(0, 172.0, 128.0, 0.0), _hero(1, 260.0, 128.0)])
	check(ev.is_empty() and d.doors[0].state == "open", "пока в проёме кто-то есть — открыта, второй раз не бьёт")
	ev = []
	for i in 12:
		ev.append_array(d.tick(0.1, [_hero(0, 260.0, 128.0)]))
	check(_types(ev) == ["close"], "проём пуст — через open_time закрылась")
	ev = d.tick(0.1, [_hero(0, 180.0, 128.0, -80.0), _hero(1, 100.0, 128.0)])
	check(_types(ev) == ["open"] and d.doors[0].dir == -1, "идёт влево — открывается влево; далеко стоящего не задело")

func _test_logic_chairs() -> void:
	print("Логика: кресла:")
	var w := _floor_world(0, 30, 5)
	var c := ChairLogic.new().configure({"tile": 32.0})
	var a := c.add_chair(Vector2(320.0, 160.0))
	var b := c.add_chair(Vector2(500.0, 160.0))
	var ev := c.tick(1.0 / 60.0, w, [])
	check(ev.is_empty() and c.chairs[a].pos.y == 160.0, "стоит на полу, никуда не едет")
	ev = c.tick(1.0 / 60.0, w, [_hero(0, 305.0, 160.0, 320.0)])
	check(_types(ev) == ["kick"] and c.chairs[a].vel.x > 320.0, "герой на ходу пнул — кресло покатилось")
	var all: Array = []
	for i in 120:
		all.append_array(c.tick(1.0 / 60.0, w, []))
	check(_types(all).has("clack") and c.chairs[b].pos.x > 500.0, "докатилось до второго — передало скорость (кегли)")
	c.chairs[b].vel.x = 450.0
	for i in 400:
		all.append_array(c.tick(1.0 / 60.0, w, []))
	check(_types(all).has("bump") and absf(c.chairs[b].vel.x) < 1.0 and c.chairs[b].pos.x < 30.0 * 32.0,
		"стукнулось о стену, отскочило, трение остановило")
	# Разогнанное кресло сбивает героя.
	var c2 := ChairLogic.new().configure({"tile": 32.0})
	var k := c2.add_chair(Vector2(200.0, 160.0))
	c2.chairs[k].vel.x = 300.0
	ev = c2.tick(1.0 / 60.0, w, [_hero(0, 220.0, 160.0)])
	check(_types(ev) == ["bowl"] and ev[0].dir == 1.0 and c2.chairs[k].vel.x < 120.0, "быстрое кресло сбило героя и затормозило")
	# Взрыв: близко — ломает, дальше — толкает, ещё дальше — не трогает.
	var c3 := ChairLogic.new().configure({"tile": 32.0})
	var n1 := c3.add_chair(Vector2(100.0, 160.0))
	var n2 := c3.add_chair(Vector2(200.0, 160.0))
	var n3 := c3.add_chair(Vector2(600.0, 160.0))
	ev = c3.blast(Vector2(110.0, 150.0), 80.0)
	check(_types(ev) == ["broken"] and c3.chairs[n1].state == "broken", "близкий взрыв ломает кресло")
	check(c3.chairs[n2].vel.x > 0.0 and c3.chairs[n2].vel.y < 0.0, "дальнее отлетает от взрыва вверх и в сторону")
	check(c3.chairs[n3].vel == Vector2.ZERO, "совсем дальнее не задело")
	check(c3.ok_chairs().size() == 2, "сломанное кресло больше не катается")

func _test_logic_throne() -> void:
	print("Логика: трон:")
	var t := ThroneLogic.new().configure({"sit_time": 1.0, "cooldown": 2.0, "coins": 3})
	var id := t.add_throne(Vector2i(4, 4))
	check(_types(t.touch(id, 1)) == ["sit"], "коснулся — сел")
	check(t.touch(id, 0).is_empty(), "занято — второй не сядет")
	var ev: Array = []
	for i in 11:
		ev.append_array(t.tick(0.1))
	check(_types(ev) == ["flush"] and ev[0].coins == 3 and ev[0].hero == 1, "посидел — смыв и «премия» 3 монеты")
	check(t.touch(id, 0).is_empty(), "после смыва трон отдыхает")
	for i in 21:
		t.tick(0.1)
	t.touch(id, 0)
	ev = []
	for i in 11:
		ev.append_array(t.tick(0.1))
	check(_types(ev) == ["flush"] and ev[0].coins == 0, "второй раз — смыв без премии")

func _test_logic_traps() -> void:
	print("Логика: капканы:")
	var w := _floor_world(0, 20, 5)
	var t := TrapLogic.new().configure({"hold": 2.0, "respawn": 1.0, "max": 2})
	t.add_kit(Vector2i(3, 4))
	t.add_kit(Vector2i(4, 4))
	t.add_kit(Vector2i(5, 4))
	check(t.touch(0, Vector2i(3, 4), false).is_empty(), "Бахлан (не строитель) заготовку не берёт")
	check(_types(t.touch(1, Vector2i(3, 4), true)) == ["kit_taken"] and not t.carried_by(1).is_empty(), "Гвоздев взял заготовку")
	check(t.touch(1, Vector2i(4, 4), true).is_empty(), "две сразу не носит")
	check(_types(t.place(1, Vector2i(0, 4), w)) == ["fail"], "в стену не поставить")
	var ev := t.place(1, Vector2i(8, 4), w)
	check(_types(ev) == ["set"] and t.trap_at(Vector2i(8, 4)) == 0 and t.carried_by(1).is_empty(), "поставил капкан на пол")
	check(t.step("ally", Vector2i(7, 4)).is_empty(), "мимо капкана — ничего")
	ev = t.step("foreman", Vector2i(8, 4))
	check(_types(ev) == ["caught"] and ev[0].target == "foreman" and t.holding("foreman"), "наступил — попался")
	check(t.step("other", Vector2i(8, 4)).is_empty(), "захлопнутый капкан второго не ловит")
	ev = t.tick(1.1)
	check(_types(ev) == ["kit_back"] and t.kits[0].state == "ready", "заготовка вернулась на место")
	ev = t.tick(1.0)
	check(_types(ev) == ["released"] and not t.holding("foreman"), "через hold пойманный вырвался")
	# Не больше max: третий капкан убирает самый старый взведённый.
	for x in [10, 12, 14]:
		t.touch(1, Vector2i(3, 4), true)
		if t.carried_by(1).is_empty():
			t.tick(1.1)
			t.touch(1, Vector2i(3, 4), true)
		ev = t.place(1, Vector2i(x, 4), w)
	check(_types(ev) == ["released", "set"] and t.armed_count() == 2 and t.trap_at(Vector2i(10, 4)) < 0,
		"больше двух не стоит: самый старый убран")
	t.step("boss", Vector2i(12, 4))
	check(_types(t.release("boss")) == ["released"] and t.trap_at(Vector2i(12, 4)) < 0, "ударили пойманного — капкан разломан")

# --- Комнаты ------------------------------------------------------------------------------

func _test_tiled_and_order() -> void:
	print("Наборы Tiled и порядок комнат:")
	check(tile_props("blocks", "I").has("description") and tile_props("blocks", "-").has("description"),
		"в «Блоках» есть перегородка «I» и стол «-»")
	for s in ["N", "U", "J", "%"]:
		check(tile_props("objects", s).has("description"), "в «Объектах» есть «%s»" % s)
	check(MainScript.zone_rooms(3).slice(0, 2) == [R9, R10], "зона 3 — «Кабинеты», потом «Совещание» (data/campaign.json)")
	check(MainScript.CAMPAIGN.find(R9) == MainScript.CAMPAIGN.find(R8) + 1, "после «Туннеля» — «Кабинеты»")
	check(MainScript.ROOMS.find(R9) == MainScript.ROOMS.find(R8) + 1, "F4: тот же порядок")
	for path in [R9, R10]:
		await open_room(path)
		check(level.meta.get("zone", 0) == 3 and main.get_node("Background").kind == "offices",
			"«%s»: зона 3, фон офисов" % level.meta.get("name", path))
		bahlan.teleport(level.get_spawn("@"))
		gvozdev.teleport(level.get_spawn("&"))
		await secs(2.5)
		check(collapsed == 0 and budget.fines == 0, "«%s» сама по себе ничего не рушит и не штрафует" % level.meta.get("name", ""))
		var still := true
		for c in offices.chairs.chairs:
			still = still and c.vel.length() < 1.0
		check(still, "кресла стоят на месте")
		await close_room()

func _test_room9_partition_and_door() -> void:
	print("«Кабинеты»: перегородки и двери:")
	await open_room(R9)
	check(offices.doors.doors.size() == 5 and offices.chairs.chairs.size() == 4 and offices.thrones.thrones.size() == 1,
		"пять дверей, четыре кресла, трон")
	check(level.block_type(Vector2i(9, 13)) == "partition", "у дверей — перегородки")
	var broken: Array = []
	offices.partition_broken.connect(func(c): broken.append(c))
	check(level.damage_cell(Vector2i(9, 13), 1, "pickaxe"), "перегородка ломается с одного удара")
	await frames(3)
	check(broken == [Vector2i(9, 13)] and fine_of("remodel") == 1, "штраф «перепланировка»")
	check(played_prefix("remodel_"), "герой виновато прикрывает глаза (гэг)")
	check(level.block_type(Vector2i(9, 12)) == "partition" and collapsed == 0, "верхняя половина висит, ничего не рухнуло")
	# Дверь: Бахлан входит, Гвоздев стоит прямо за ней.
	await make_active(bahlan)
	var smacked: Array = []
	offices.door_smacked.connect(func(h): smacked.append(h))
	var m0 := morale.value(gvozdev)
	gvozdev.teleport(feet(17.0, 16))
	bahlan.teleport(feet(14.6, 16))
	await frames(5)
	Input.action_press("p1_right")
	var hit := await wait_for(func(): return not smacked.is_empty(), 2.0)
	Input.action_release("p1_right")
	check(hit and smacked[0] == gvozdev, "дверь распахнулась — Гвоздев получил по лбу")
	check(morale.value(gvozdev) < m0, "по морали чуть-чуть")
	await secs(0.3)
	check(played_prefix("door_smack_"), "звёздочки над головой (гэг)")
	var opened := offices.doors.doors.filter(func(d): return d.cell == Vector2i(16, 15))
	check(opened.size() == 1 and opened[0].state == "open" and opened[0].dir == 1, "дверь открыта вправо")
	bahlan.teleport(feet(20.0, 16))
	gvozdev.teleport(feet(20.0, 16))
	var closed := await wait_for(func(): return opened[0].state == "closed", 3.0)
	check(closed, "проём пуст — дверь закрылась")
	await close_room()

func _test_room9_secret_throne() -> void:
	print("«Кабинеты»: тайник и трон:")
	await open_room(R9)
	await make_active(bahlan)
	check(level.block_type(Vector2i(43, 3)) == "secret_door", "тайник за дверью «O»")
	bahlan.teleport(feet(38.2, 6))
	gvozdev.teleport(feet(30.0, 6))
	bahlan.facing = 1
	await frames(5)
	await tap("p1_dig")
	var open := await wait_for(func(): return not level.is_solid(Vector2i(43, 5)), 3.0)
	check(open, "кирка по рычагу «не вскрывать» — дверь тайника рассыпалась")
	var flushed: Array = []
	offices.flushed.connect(func(h, coins): flushed.append([h, coins]))
	var c0 := budget.coins
	gvozdev.teleport(feet(46.0, 6))
	var ok := await wait_for(func(): return not flushed.is_empty(), 4.0)
	check(ok and flushed[0][0] == gvozdev and flushed[0][1] == 3, "Гвоздев сел на трон — смыв")
	check(budget.coins >= c0 + 3, "«премия начальника» — 3 монеты")
	await frames(3)
	check(gvozdev.velocity.y < 0.0 or not gvozdev.is_on_floor(), "фонтан подбросил")
	await secs(0.5)
	check(played_prefix("throne_"), "гордится (гэг)")
	check(main.get_node("Secrets").secrets.any(func(s): return s.found), "секрет найден")
	await close_room()

func _test_room9_lift() -> void:
	print("«Кабинеты»: лифт по бланку:")
	await open_room(R9)
	await make_active(bahlan)
	check(machines.lifts.size() == 1 and machines.winches.is_empty(), "лифт без лебёдки")
	var l: Dictionary = machines.lifts[0]
	check(l.state == "pending" and is_equal_approx(l.home_y - l.top_y, 10.0 * T), "«на согласовании», высота 10")
	check(machines.desks.size() == 1 and not machines.desks[0].closes, "окошко бланка не закрывается на обед")
	bahlan.teleport(Vector2(l.x, l.home_y))
	gvozdev.teleport(feet(30, 16))
	await frames(5)
	var d: Dictionary = machines.desks[0]
	machines.start_form(d, bahlan)
	machines.stamp(d, 1)
	var up := await wait_for(func(): return l.state == "top", 12.0)
	check(up, "бланк принят — лифт поднялся наверх")
	await frames(20)
	check(absf(bahlan.global_position.y - l.top_y) < 6.0 and bahlan.is_on_floor(), "Бахлан наверху на полу")
	bahlan.teleport(feet(2, 6))
	gvozdev.teleport(feet(2, 6))
	var out := await wait_for(func(): return flow.state != "play", 3.0)
	check(out, "выход «E» наверху срабатывает")
	await close_room()

func _test_room10_chairs() -> void:
	print("«Совещание»: кресла:")
	await open_room(R10)
	await make_active(bahlan)
	check(offices.chairs.chairs.size() == 4 and offices.traps.kits.size() == 2, "четыре кресла и две заготовки капканов")
	var ends: Array = offices.chairs.chairs.filter(func(c): return is_equal_approx(c.pos.x, 13.5 * T))
	check(ends.size() == 1 and is_equal_approx(ends[0].pos.y, 11.0 * T), "кресло у торца стола стоит на полу")
	var ch: Dictionary = ends[0]
	var x0: float = ch.pos.x
	bahlan.teleport(feet(10.0, 11))
	gvozdev.teleport(feet(2.0, 11))
	await frames(5)
	Input.action_press("p1_right")
	var kicked := await wait_for(func(): return ch.vel.x > 30.0, 2.0)
	Input.action_release("p1_right")
	check(kicked, "Бахлан на ходу пнул кресло")
	await secs(1.5)
	check(ch.pos.x > x0 and ch.pos.x < 15.0 * T, "оно покатилось и упёрлось в стол")
	# Взрыв на столе: кресло на столе ломается (штраф), стоящее в стороне — отлетает.
	var on_table: Dictionary = offices.chairs.chairs.filter(func(c): return absf(c.pos.x - 17.5 * T) < 4.0)[0]
	var far: Dictionary = offices.chairs.chairs.filter(func(c): return absf(c.pos.x - 25.5 * T) < 4.0)[0]
	var p0 := fine_of("property")
	explosions.explode(on_table.pos + Vector2(4, -10), 2.5 * T, bahlan)
	await frames(3)
	check(on_table.state == "broken" and fine_of("property") == p0 + Budget.FINE_COST.property, "близкий взрыв разнёс кресло — штраф за имущество")
	explosions.explode(far.pos + Vector2(-3.0 * T, -10), 2.5 * T, bahlan)
	await frames(3)
	check(far.state == "ok" and far.vel.x > 50.0, "кресло подальше отлетело")
	await secs(0.5)
	check(played_prefix("chair_broken_"), "вздох над обломками (гэг)")
	await close_room()

func _test_room10_traps() -> void:
	print("«Совещание»: капкан на прораба:")
	await open_room(R10)
	await make_active(gvozdev)
	var foreman: Dictionary = enemies.of_kind("foreman")[0]
	check(foreman.state == "office", "прораб за стеной сидит в кабинете")
	# Бахлан у заготовки — не берёт.
	bahlan.teleport(feet(7.0, 11))
	gvozdev.teleport(feet(2.0, 11))
	await frames(10)
	check(offices.traps.kits[0].state == "ready", "Бахлан заготовку не подбирает")
	gvozdev.teleport(feet(7.0, 11))
	var took := await wait_for(func(): return not offices.traps.carried_by(1).is_empty(), 1.0)
	check(took, "Гвоздев подобрал заготовку")
	await secs(0.3)
	check(played_prefix("trap_kit_"), "Гвоздев доволен находкой (гэг)")
	# Стену разобрали; капкан — на пути прораба.
	for y in range(6, 11):
		level.remove_cell(Vector2i(34, y))
		level.remove_cell(Vector2i(35, y))
	gvozdev.teleport(feet(36.0, 11))
	gvozdev.facing = 1
	bahlan.teleport(feet(30.0, 11))
	await frames(5)
	check(offices.try_interact(gvozdev), "«строить» с заготовкой — ставит капкан")
	check(offices.traps.armed_count() == 1 and offices.traps.trap_at(Vector2i(37, 10)) >= 0, "капкан стоит перед ним")
	gvozdev.teleport(feet(28.0, 11))
	await frames(5)
	var caught: Array = []
	offices.caught.connect(func(t, _c): caught.append(t))
	explosions.explode(Vector2(31.0 * T, 9.0 * T), 1.0 * T, bahlan)
	var got := await wait_for(func(): return not caught.is_empty(), 6.0)
	check(got and enemies.is_trapped(foreman), "прораб побежал штрафовать — и попался в капкан")
	var f0 := fine_of("foreman")
	await secs(1.0)
	check(enemies.is_trapped(foreman) and fine_of("foreman") == f0, "стоит в капкане, никого не штрафует")
	# Бахлан бьёт пойманного киркой.
	await make_active(bahlan)
	bahlan.teleport(Vector2(foreman.pos.x - 30.0, 11.0 * T))
	bahlan.facing = 1
	await frames(3)
	var whacked: Array = []
	enemies.blasted.connect(func(e, _by, cancelled): whacked.append(cancelled))
	await strike(bahlan)
	await frames(3)
	check(whacked.size() == 1 and whacked[0], "удар киркой — бланки разлетелись, штраф отменён")
	check(not offices.traps.holding(foreman), "капкан разломан")
	await secs(0.5)
	check(played_prefix("trap_whack_") and played_prefix("trap_caught_"), "гэги: поймали, стукнули")
	await secs(3.0)
	check(fine_of("foreman") == f0, "прораб так и не оштрафовал")
	check(offices.traps.kits[0].state == "ready", "заготовка вернулась на место")
	await close_room()

func _test_exhaustion() -> void:
	print("Исчерпание запаса:")
	await open_room(R9)
	stock.reset({})
	check(main.effective_minimum().values().all(func(v): return int(v) == 0), "«Кабинеты»: запас не нужен — лифт по бланку")
	await close_room()
	await open_room(R10)
	stock.reset({})
	var diggable := true
	for c in level.cells:
		if c.x in [34, 35] and level.block_type(c) not in ["stone", "dirt"] and c.y >= 1 and c.y < 11:
			diggable = false
	check(diggable, "«Совещание»: стена — камень и земля, кирка Бахлана берёт")
	check(int(main.effective_minimum().get("dynamite", 0)) >= 1, "ящик выдаст шашку, чтобы выманить прораба")
	await close_room()
