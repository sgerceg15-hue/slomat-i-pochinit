## Автотест этапа 15: запускается без окна.
##   godot --headless --path . res://tests/test_stage15.tscn
## Интерфейс без текста (docs/GDD.md, разделы 7D, 7J3, 9):
##   - чистая логика без сцены: убегающие кнопки (MenuLogic), отчёт об эффективности
##     (ReportLogic), «Индекс Обрушения» (CollapseIndexLogic);
##   - главное меню и настройки (сцена menu.tscn, шины громкости);
##   - экран загрузки (крот на ленте);
##   - в игре: пауза (игра замирает, «заново»), шкала индекса и «внеплановое
##     обрушение», отчёт после выхода из комнаты.
extends "res://tests/TestBase.gd"

const R01 := "res://levels/z1_r01.tmj"

func _ready() -> void:
	_test_menu_logic()
	_test_report_logic()
	_test_index_logic()
	await _test_menu_scene()
	await _test_loading()
	await _test_pause()
	await _test_index_in_room()
	await _test_report_in_room()
	finish("15")

# --- Чистая логика ---------------------------------------------------------------------

func _menu() -> MenuLogic:
	return MenuLogic.new().configure(DataFile.section(Settings.UI_FILE, "menu"))

func _test_menu_logic() -> void:
	print("Убегающие кнопки (логика):")
	var m := _menu()
	check(m.buttons.size() == 3 and m.by_id("start").style == "barrier", "три кнопки, «Начать смену» — шлагбаум")
	var st: Dictionary = m.by_id("settings")
	var qu: Dictionary = m.by_id("quit")
	# Курсор подходит к кнопке «Выйти» — она убегает, «Начать смену» стоит.
	var cur: Vector2 = qu.pos + Vector2(0, -10)
	for i in 30:
		m.tick(1.0 / 60.0, cur)
	check(qu.pos.distance_to(qu.home) > 40.0, "«Выйти» убегает от курсора (%.0f px)" % qu.pos.distance_to(qu.home))
	check(m.by_id("start").pos == m.by_id("start").home, "«Начать смену» не убегает")
	# Одинаковый подход к двум кнопкам: «Выйти» убегает дальше.
	var m2 := _menu()
	var a: Dictionary = m2.by_id("settings")
	var b: Dictionary = m2.by_id("quit")
	for i in 30:
		m2.tick(1.0 / 60.0, a.home + Vector2(-20, 0))
	var da: float = a.pos.distance_to(a.home)
	var m3 := _menu()
	var b3: Dictionary = m3.by_id("quit")
	for i in 30:
		m3.tick(1.0 / 60.0, b3.home + Vector2(-20, 0))
	var db: float = b3.pos.distance_to(b3.home)
	check(db > da * 1.5, "«Выйти» убегает дальше всех (%.0f против %.0f px)" % [db, da])
	# Устала: стоит, её можно нажать.
	var tired := false
	var events: Array = []
	for i in 600:
		var cursor: Vector2 = qu.pos + Vector2(4, 0)
		for e in m.tick(1.0 / 60.0, cursor):
			events.append(e)
		if qu.tired > 0.0:
			tired = true
			break
	check(tired and events.any(func(e): return e.type == "tired"), "выдохлась и устала (капля пота)")
	var still: Vector2 = qu.pos
	m.tick(0.3, still)
	check(qu.pos == still, "уставшая кнопка стоит на месте")
	var ev := m.click(still)
	check(ev.any(func(e): return e.type == "action" and e.id == "quit"), "уставшую «Выйти» можно нажать")
	# Внутри экрана: кнопка никогда не уходит за край.
	var m4 := _menu()
	var q4: Dictionary = m4.by_id("quit")
	var inside := true
	for i in 400:
		m4.tick(1.0 / 60.0, q4.pos + Vector2(-6, -6))
		var r := m4.rect_of(q4)
		if r.position.x < 0 or r.position.y < 0 or r.end.x > 640 or r.end.y > 360:
			inside = false
	check(inside, "кнопка убегает только внутри экрана (скользит вдоль края)")
	# Курсор ушёл — домой.
	for i in 600:
		m4.tick(1.0 / 60.0, Vector2.INF)
	check(q4.pos.distance_to(q4.home) < 1.0, "курсор ушёл — кнопка вернулась домой")
	# Клавиатура: кнопки не убегают, шлагбаум поднимается, потом действие.
	var k := _menu()
	k.focus = 0
	var pressed := k.confirm()
	check(pressed.size() == 1 and pressed[0].type == "pressed" and k.lifting == "start", "Enter на «Начать смену» — шлагбаум поднимается")
	var acted := false
	for i in 60:
		for e in k.tick(1.0 / 60.0):
			if e.type == "action" and e.id == "start":
				acted = true
	check(acted and k.by_id("start").lift >= 1.0, "поднялся — смена начинается")
	k.move_focus(-1)
	check(k.focused_id() == "quit", "выбор стрелками по кругу")

func _test_report_logic() -> void:
	print("Отчёт об эффективности (логика):")
	var cfg := DataFile.section(Settings.UI_FILE, "report")
	var r := ReportLogic.new().configure(cfg).setup({"stars": 1, "destroyed": 40, "plan": 20, "coins": 3, "fines": 2})
	var s0 := r.state_at(0.2)
	check(s0.bar > 0.0 and s0.bar < 1.0 and s0.stars_lit == 3 and s0.escape == 0.0, "сначала столбик растёт, горят все три звезды")
	var s1 := r.state_at(float(r.cfg.bar_time) + float(r.cfg.escape_time))
	check(s1.over and s1.escape >= 1.0, "план перевыполнен вдвое — столбик пробил линию и улетел")
	var s2 := r.state_at(r.stars_done_at() + 0.01)
	check(s2.stars_lit == 1, "лишние звёзды осыпались по одной — осталась одна")
	var mid := r.state_at(float(r.cfg.star_from) + float(r.cfg.star_every) * 0.5)
	check(mid.stars_lit == 3 and mid.crumbling > 0.3, "звезда осыпается постепенно")
	var s3 := r.state_at(float(r.cfg.stamp_at) + float(r.cfg.break_after) + 0.1)
	check(s3.stamp >= 1.0 and s3.thumb_broken, "печать упала, при одной звезде палец сломался")
	check(s3.facepalm and s1.puff > 0.5, "штрафы — Строитель закрыл лицо; перевыполнили — Подрывник раздулся")
	check(r.state_at(float(r.cfg.length)).done, "отчёт заканчивается")
	var good := ReportLogic.new().configure(cfg).setup({"stars": 3, "destroyed": 5, "plan": 0, "fines": 0})
	var g := good.state_at(10.0)
	check(g.stars_lit == 3 and not g.thumb_broken and not g.over and not g.facepalm and good.stats.plan == int(cfg.plan_default),
		"три звезды, план не задан — берётся план по умолчанию, палец цел")

func _test_index_logic() -> void:
	print("Индекс Обрушения (логика):")
	var ix := CollapseIndexLogic.new().configure(DataFile.section(Settings.UI_FILE, "collapse_index"))
	ix.add("explosion")
	check(is_equal_approx(ix.value, float(ix.cfg.explosion)) and ix.kick > 0.0, "взрыв поднимает индекс, стрелка дрожит")
	var maxed := false
	for i in 20:
		ix.add("explosion")
		for e in ix.tick(0.01):
			maxed = maxed or e.type == "max"
	check(maxed and ix.maxed == 1 and ix.value <= 100.0, "на 100 — «внеплановое обрушение» (один раз)")
	var v := ix.value
	ix.tick(1.0)
	check(is_equal_approx(ix.value, v), "сразу не спадает")
	for i in 10:
		ix.tick(1.0)
	check(ix.value < v, "в тишине медленно спадает")

# --- Меню и экран загрузки ----------------------------------------------------------------

func _test_menu_scene() -> void:
	print("Главное меню и настройки:")
	var menu: MainMenu = load("res://scenes/menu.tscn").instantiate()
	add_child(menu)
	await frames(5)
	check(menu.logic.buttons.size() == 3, "в меню три кнопки")
	for b in menu.logic.buttons:
		check(Strings.get_text(b.label) != b.label, "у кнопки «%s» есть название" % Strings.get_text(b.label))
	menu.do_action("settings")
	await frames(2)
	check(menu.settings.visible, "«Настройки» открывают панель")
	Settings.set_value("sfx", 0.5)
	var db := AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Sfx"))
	check(absf(db - linear_to_db(0.5)) < 0.1, "громкость звуков меняет шину Sfx (%.1f дБ)" % db)
	check(AudioServer.get_bus_index("Music") >= 0, "есть шина музыки")
	Settings.set_value("sfx", 0.8)
	menu.settings.close()
	check(not menu.settings.visible, "панель закрывается")
	MainScript.new_run()
	check(MainScript.room_override == MainScript.CAMPAIGN[0] and MainScript.run_stars.is_empty(), "«Начать смену» — кампания с первой комнаты")
	MainScript.room_override = ""
	menu.queue_free()
	await frames(2)

func _test_loading() -> void:
	print("Экран загрузки:")
	LoadingScreen.target = ""
	LoadingScreen.min_time = 1.0
	var ls: LoadingScreen = load("res://scenes/loading.tscn").instantiate()
	add_child(ls)
	await secs(0.5)
	check(ls.progress() > 0.3 and ls.progress() < 0.8, "крот тащит папку (%.2f)" % ls.progress())
	ls.queue_free()
	await frames(2)

# --- В игре -------------------------------------------------------------------------------

func _test_pause() -> void:
	print("Пауза:")
	await open_room(R01)
	await make_active(bahlan)
	var pm: PauseMenu = main.pause_menu
	check(pm != null and not pm.is_open, "пауза есть и закрыта")
	pm.open()
	check(get_tree().paused and pm.is_open, "пауза: игра замерла")
	var x := bahlan.global_position.x
	Input.action_press("p1_right")
	await frames(20)
	Input.action_release("p1_right")
	check(absf(bahlan.global_position.x - x) < 0.5, "на паузе герой не двигается")
	check(pm.logic.buttons.size() == 4 and pm.logic.buttons.all(func(b): return b.flee == 0.0), "четыре кнопки-значка, не убегают")
	pm.do_action("resume")
	check(not get_tree().paused and not pm.is_open, "«продолжить» — игра идёт дальше")
	var asked := [false]
	main.room_change_requested.connect(func(): asked[0] = true)
	pm.open()
	pm.do_action("restart")
	check(not get_tree().paused and asked[0] and MainScript.restarting, "«заново» — комната начинается сначала")
	MainScript.restarting = false
	await close_room()

func _test_index_in_room() -> void:
	print("Индекс Обрушения в игре:")
	await open_room(R01)
	await make_active(bahlan)
	var ix: CollapseIndexLogic = main.collapse_index
	check(ix != null and main.get_node("Hud").gauge != null, "шкала индекса в HUD")
	explosions.explode(bahlan.global_position + Vector2(T * 6, -T), 1.5 * T, null)
	await frames(3)
	check(ix.value > 0.0, "взрыв поднял индекс (%.0f)" % ix.value)
	ix.value = 99.0
	explosions.explode(bahlan.global_position + Vector2(T * 6, -T), 1.5 * T, null)
	await frames(3)
	check(ix.maxed == 1 and gags.played_count("index_max_dust") == 1, "на максимуме — пыль с потолка и каска-стрелка улетает")
	await close_room()

func _test_report_in_room() -> void:
	print("Отчёт после комнаты:")
	await open_room(R01)
	await make_active(bahlan)
	var broke := 0
	for c in level.cells.keys():
		if broke >= 3:
			break
		if level.cells[c] == "dirt" and not level.is_protected(c):
			level.damage_cell(c, 99)
			broke += 1
	await frames(3)
	check(flow.destroyed == broke, "отчёт считает разрушенные блоки (%d)" % flow.destroyed)
	var done := [false]
	flow.finished.connect(func(): done[0] = true)
	bahlan.teleport(flow.exits[0].pos)
	var out := await wait_for(func(): return flow.state == "report", 3.0)
	check(out and flow.report != null and int(flow.report.stats.destroyed) == broke, "вошли в выход — отчёт с цифрами комнаты")
	var fin := await wait_for(func(): return done[0], float(flow.report.cfg.length) + 1.0)
	check(fin, "отчёт показался целиком и закончился")
	await close_room()
