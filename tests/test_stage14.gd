## Автотест этапа 14: запускается без окна.
##   godot --headless --path . res://tests/test_stage14.tscn
## Расширение гэгов и idle-анимаций (docs/GDD.md, раздел 7: «Приёмка и запас», J1, J6, K):
##   - данные: в data/gags.json не меньше 40 записей, у каждого героя 10 idle-сценок,
##     все записи проходят проверку GagSystem.validate();
##   - каждая idle-сценка играется до конца без ошибок;
##   - плотность: герой стоит без дела 40 с — смешное не реже раза в 10–15 с;
##   - реакции неактивного напарника (один игрок): прячется от обвала рядом;
##   - события-гэги 7K: «подкинуло взрывом» (7K-1), кротик грызёт крепь (7K-3),
##     лифт застрял между этажами (7K-7), гонка бочек (7K-15), кофемашина (7K-17),
##     штамп вместо бланка (7K-19).
extends "res://tests/TestBase.gd"

const R05 := "res://levels/z1_r05.tmj"      # «Сломанный лифт»: окошко, лифт
const R09 := "res://levels/z3_r09.tmj"      # «Кабинеты»: кофемашина у окошка
const RB := "res://levels/test_r05.tmj"     # склад «Не взрывать»: бочки
const R01 := "res://levels/z1_r01.tmj"

func _ready() -> void:
	await _test_data()
	await _test_idles_play()
	await _test_density()
	await _test_companion()
	await _test_boosted()
	await _test_gnawer()
	await _test_lift_stuck()
	await _test_stamp()
	await _test_barrel_race()
	await _test_coffee()
	finish("14")

# --- Данные ---------------------------------------------------------------------

func _test_data() -> void:
	print("Данные гэгов:")
	await open_room(R01)
	check(gags.gags.size() >= 40, "в gags.json %d записей (цель 40)" % gags.gags.size())
	var errs := gags.validate()
	check(errs.is_empty(), "все записи проходят проверку %s" % [errs.slice(0, 3)])
	for id in ["bahlan", "gvozdev"]:
		var list: Array = gags.idle_sets.get(id, [])
		check(list.size() >= 10, "%s: %d idle-сценок (цель 10)" % [id, list.size()])
		var uniq := {}
		for a in list:
			uniq[a] = true
		check(uniq.size() == list.size(), "%s: сценки не повторяются" % id)
	var events := {}
	for g in gags.gags:
		events[g.b] = true
	for e in ["boosted", "lift_stuck", "lift_drop", "barrel_race"]:
		check(events.has(e), "на событие «%s» есть гэг" % e)
	var companions := gags.gags.filter(func(g): return g.a == "companion")
	check(companions.size() >= 5, "реакций неактивного напарника: %d" % companions.size())
	await close_room()

# --- Idle-сценки ------------------------------------------------------------------

func _test_idles_play() -> void:
	print("Все idle-сценки играются:")
	await open_room(R01)
	await make_active(bahlan)
	gvozdev.teleport(bahlan.global_position + Vector2(T * 3, 0))
	await frames(10)
	var all_ok := true
	for h in [bahlan, gvozdev]:
		var acts: HeroActs = h.get_node("Acts")
		for act in acts.idle_list:
			acts.stop()
			var ok := acts.play_idle(act)
			var length: float = HeroActs.IDLES[act]
			await secs(length * 0.5)
			var mid: bool = acts.pose == act
			await secs(length * 0.5 + 0.2)
			if not (ok and mid and acts.pose != act):
				all_ok = false
				print("    сценка %s у %s не сыграла" % [act, h.name])
	check(all_ok, "все 20 сценок начинаются и заканчиваются")
	# Сразу может начаться следующая сценка (тишина) — останавливаем и смотрим, что поза сброшена.
	for h in [bahlan, gvozdev]:
		h.get_node("Acts").stop()
	await frames(2)
	check(bahlan.visual.position == Vector2.ZERO and gvozdev.visual.rotation == 0.0, "после сценок герой стоит как обычно")
	await close_room()

func _test_density() -> void:
	print("Плотность юмора (стоим 40 с):")
	await open_room(R01)
	await make_active(bahlan)
	var marks: Array[float] = [0.0]
	var clock := [0.0]
	for h in [bahlan, gvozdev]:
		h.get_node("Acts").act_started.connect(func(_a, _i): marks.append(clock[0]))
	gags.gag_played.connect(func(_id, _s): marks.append(clock[0]))
	for i in 40 * 60:
		clock[0] += 1.0 / 60.0
		await get_tree().physics_frame
	marks.append(clock[0])
	var gap := 0.0
	for i in range(1, marks.size()):
		gap = maxf(gap, marks[i] - marks[i - 1])
	check(gap <= 12.0, "самая долгая пауза без смешного — %.1f с (нужно не больше 10–15)" % gap)
	var idles := {}
	for e in gags.history:
		idles[e.id] = true
	check(marks.size() >= 6, "за 40 с — %d смешных моментов" % marks.size())
	await close_room()

func _test_companion() -> void:
	print("Неактивный напарник реагирует:")
	await open_room(R01)
	await make_active(bahlan)
	var at := gvozdev.global_position + Vector2(T * 2, -T * 2)
	gags.fire("crash", at, null, {"material": "stone"})
	await frames(3)
	check(played_prefix("companion_crash"), "камень рухнул рядом — Гвоздев прикрывает голову или смотрит вверх")
	await close_room()

# --- События-гэги 7K ---------------------------------------------------------------

func _test_boosted() -> void:
	print("7K-1: взрыв подбросил на платформу выше:")
	await open_room(R01)
	await make_active(bahlan)
	await frames(5)
	# Находим место, где над полом есть уступ: проще всего — поставить блок-площадку.
	var base := bahlan.global_position
	var c := level.world_to_cell(base + Vector2(T * 3, -T * 3))
	level.set_block(c, "stone")
	await frames(2)
	bahlan.knocked.emit(Vector2(0, -500))
	# teleport сбрасывает «время в воздухе», поэтому ставим героя на 2 клетки выше уступа.
	bahlan.teleport(level.cell_center(c) + Vector2(0, -T * 2.5))
	var ok := await wait_for(func(): return gags.played_count("boosted_surprised") + gags.played_count("boosted_proud") > 0, 2.0)
	check(ok, "герой оказался на уступе — удивляется или гордится")
	await close_room()

func _test_gnawer() -> void:
	print("7K-3: кротик грызёт новую крепь:")
	await open_room(R01)
	var fx := GagFx.spawn(main, "gnawer", bahlan.global_position + Vector2(0, -40), 1.0, level)
	await frames(3)
	check(is_instance_valid(fx) and absf(fx.global_position.y - bahlan.global_position.y) < T, "кротик встал на пол рядом с крепью")
	await secs(3.2)
	check(not is_instance_valid(fx), "погрыз и убежал (эффект закончился)")
	var g: Dictionary = {}
	for e in gags.gags:
		if e.id == "built_prop_gnawer":
			g = e
	check(not g.is_empty() and g.b == "built" and g.get("if", {}).get("kind", "") == "prop", "гэг висит на «построена крепь»")
	await close_room()

func _test_lift_stuck() -> void:
	print("7K-7: лифт застревает между этажами:")
	await open_room(R05)
	await make_active(bahlan)
	gvozdev.teleport(feet(2, 16))
	var w: Dictionary = machines.winches[0]
	for g in machines.gears:
		g.state = "slot"
	w.state = "slot"
	machines.repair_step(w, gvozdev, Machines.REPAIR_TIME + 0.1)
	machines.bits.clear()
	var l: Dictionary = machines.lifts[0]
	bahlan.teleport(Vector2(l.x, l.home_y))
	await secs(0.5)
	machines.start_form(machines.desks[0], bahlan)
	machines.stamp(machines.desks[0], 1)
	var stuck := await wait_for(func(): return l.state == "stuck", 8.0)
	check(stuck and l.y < l.home_y and l.y > l.top_y, "застрял посередине шахты")
	await secs(0.5)
	check(machines.bits.any(func(b): return b.kind == "note"), "играет «лифтовая музыка» (нотки)")
	var sag := await wait_for(func(): return l.state == "sag", 3.0)
	check(sag, "ухнул вниз")
	var up := await wait_for(func(): return l.state == "top", 8.0)
	check(up and absf(bahlan.global_position.y - l.top_y) < 6.0, "и всё-таки доехал наверх")
	check(gags.played_count("lift_stuck_wait") == 1 and gags.played_count("lift_drop_flinch") == 1, "гэги «застрял» и «ухнул» сыграли по разу")
	await close_room()

func _test_stamp() -> void:
	print("7K-19: на героя падает штамп вместо бланка:")
	await open_room(R09)
	await make_active(bahlan)
	var d: Dictionary = machines.desks[0]
	bahlan.teleport(d.pos)
	await frames(5)
	var variants: Array = []
	# С прорабом в комнате провалы идут так: самолётик, сгорел, самолётик, штамп.
	for i in 4:
		machines.start_form(d, bahlan)
		machines.stamp(d, 0)
		await secs(Machines.STAMP_TIME + 0.1)
		variants.append(d.variant)
		await secs(Machines.RESULT_TIME + Machines.RETRY_AFTER + 0.2)
	check(variants.has("stamp"), "провалы по очереди: %s — среди них штамп" % [variants])
	check(gags.played_count("form_fail_stamp_dizzy") == 1, "под штампом герой видит звёздочки")
	await close_room()

func _test_barrel_race() -> void:
	print("7K-15: гонка бочек:")
	await open_room(RB)
	var ex: Explosives = main.get_node("Explosives")
	var raced := [0]
	ex.race.connect(func(_at, _by): raced[0] += 1)
	# Две свои бочки на полу у старта, в 3 клетках друг от друга.
	var foot := level.get_spawn("@")
	var a: ExplosiveBody = ex.add_body("barrel", foot + Vector2(T * 3, 0))
	var b: ExplosiveBody = ex.add_body("barrel", foot + Vector2(T * 6, 0))
	bahlan.teleport(foot + Vector2(-T * 6, 0))
	await frames(5)
	check(a.global_position.distance_to(b.global_position) < Explosives.RACE_REACH * T, "две бочки рядом")
	a.light(bahlan)
	b.light(bahlan)
	ex._check_race(b, bahlan)
	await frames(3)
	check(raced[0] == 1 and gags.played_count("barrel_race_rivals") == 1, "вторая горящая рядом — «гонка», между бочками молния")
	check(b.fuse_left <= a.fuse_left + 0.31, "фитили почти равны — непонятно, кто первая")
	await close_room()

func _test_coffee() -> void:
	print("7K-17: кофемашина:")
	await open_room(R09)
	await make_active(bahlan)
	var props: Props = main.get_node("Props")
	var cm: Array = props.items.filter(func(it): return it.kind == "coffee")
	check(cm.size() == 1, "в «Кабинетах» стоит кофемашина")
	if cm.is_empty():
		await close_room()
		return
	var it: Dictionary = cm[0]
	bahlan.teleport(it.pos + Vector2(T * 4, 0))
	await frames(10)
	bahlan.teleport(it.pos + Vector2(4, 0))
	var brewed := await wait_for(func(): return it.state == "brew", 1.0)
	check(brewed and gags.played_count("coffee_brew") == 1, "подошёл — наливает кружку")
	await secs(1.8)
	bahlan.teleport(it.pos + Vector2(T * 8, 0))
	await frames(5)
	explosions.explode(it.pos + Vector2(T * 3, -T * 0.5), 1.0 * T, null)
	var fountain := await wait_for(func(): return it.state == "fountain", 1.0)
	check(fountain, "взрыв рядом — кофейный фонтан")
	var repair := await wait_for(func(): return it.state == "repair", 3.0)
	check(repair, "потом «на ремонте»")
	await close_room()
