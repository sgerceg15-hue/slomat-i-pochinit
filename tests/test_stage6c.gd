## Автотест этапа 6в: запускается без окна.
##   godot --headless --path . res://tests/test_stage6c.tscn
## Проверяет смешные реакции и гэги: data/gags.json читается и без ошибок,
## записей не меньше 15, у каждого героя не меньше 3 idle-сценок; сценки
## начинаются через 3 с безделья, не повторяются подряд и обрываются, когда
## герой пошёл; напарник реагирует на взрыв, фитиль и цепочку; предметы
## реагируют на взрыв, удар и касание (лампа, табличка, плакат, каска, кактус,
## летучая мышь, крот); рухнувшая земля «чихает»; за одно событие реагирует
## не больше одного героя, а занятый реакцией герой новую не начинает;
## в тишине нет пауз дольше 10 с; новая запись в gags.json добавляет гэг
## без правок кода. Код выхода 0 — всё хорошо, 1 — есть ошибки.
extends Node

const T := Palette.TILE
const ROOM := "res://levels/test_r04.tmj"
const EXTRA := "user://gags_extra.json"
const FLOOR_Y := 9 * T   # пол «Курилки» — ряд 9

var MainScript := load("res://scripts/Main.gd")
var failures := 0
var main: Node
var level: LevelLoader
var bahlan: Demolisher
var gvozdev: Builder
var party: Party
var props: Props
var gags: GagSystem
var explosions: ExplosionSystem
var stock: Stock
var budget: Budget
var stability: StabilitySystem
## Все начатые позы и сценки: [{hero, act, idle, time}].
var acts_log: Array = []
var _clock := 0.0

func _ready() -> void:
	_test_data_file()
	_reset_statics()
	await _open(ROOM)
	await _test_idle_acts()
	await _test_sign()
	await _test_helmet_and_cactus()
	await _test_lamp_poster_bat_mole()
	await _test_pickaxe_reactions()
	await _test_collapse_sneeze()
	await _test_crate_glove()
	await _test_companion_reactions()
	await _test_no_overlap()
	await _test_density("«Курилка»")
	await _close()
	_reset_statics()
	await _open("res://levels/test_r02.tmj")
	await _test_density("«Подпорки» (без предметов)")
	await _close()
	await _test_new_gag_from_data()
	await _test_rooms_still_load()
	print("")
	if failures == 0:
		print("ЭТАП 6в: ВСЕ ПРОВЕРКИ ПРОЙДЕНЫ")
	else:
		print("ЭТАП 6в: ОШИБОК: %d" % failures)
	get_tree().quit(1 if failures > 0 else 0)

# --- Помощники -------------------------------------------------------------------

func _reset_statics() -> void:
	MainScript.carry_stock = {}
	MainScript.restarting = false
	MainScript.entry_path = ""
	MainScript.entry_stock = {}
	MainScript.room_override = ""

func _open(path: String, gags_path: String = "") -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.get_node("Level").level_path = path
	if gags_path != "":
		main.get_node("Gags").data_path = gags_path
	add_child(main)
	level = main.get_node("Level")
	bahlan = main.get_node("Bahlan")
	gvozdev = main.get_node("Gvozdev")
	party = main.get_node("Party")
	props = main.get_node("Props")
	gags = main.get_node("Gags")
	explosions = main.get_node("Explosions")
	stock = main.get_node("Stock")
	budget = main.get_node("Budget")
	stability = main.get_node("Stability")
	# Для проверок убираем случайность: каждый гэг срабатывает наверняка.
	for g in gags.gags:
		g.erase("chance")
	acts_log.clear()
	for h in [bahlan, gvozdev]:
		var acts: HeroActs = h.get_node("Acts")
		acts.act_started.connect(func(a, idle): acts_log.append({"hero": h.name, "act": a, "idle": idle, "time": _clock}))
	await frames(20)

func _close() -> void:
	release_all()
	main.queue_free()
	await frames(3)

func _physics_process(delta: float) -> void:
	_clock += delta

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

func acts(h: Player) -> HeroActs:
	return h.get_node("Acts")

## Сбросить состояние гэгов: перезарядки, занятость героев, позы.
func calm() -> void:
	release_all()
	await frames(2)
	gags._cooldown.clear()
	gags._hero_free.clear()
	gags._big_until = 0.0
	gags._pending.clear()
	for h in [bahlan, gvozdev]:
		acts(h).stop()
		acts(h).emote = ""
	acts_log.append({"hero": "*", "act": "reset", "idle": true, "time": _clock})

## Поставить героев (в одиночной игре, Бахлан активный, напарник «стоит»).
func place(bx: float, gx: float) -> void:
	release_all()
	if party.is_coop():
		party.set_coop(false)
	if party.active_hero() != bahlan:
		party.switch_hero()
	if not party.staying:
		party.toggle_stay()
	bahlan.teleport(Vector2(bx * T, FLOOR_Y))
	gvozdev.teleport(Vector2(gx * T, FLOOR_Y))
	await frames(4)
	await calm()

func played_since(id: String, from: int) -> bool:
	for i in range(from, gags.history.size()):
		if gags.history[i].id == id:
			return true
	return false

func item(kind: String) -> Dictionary:
	for it in props.items:
		if it.kind == kind:
			return it
	return {}

# --- 1. Данные -------------------------------------------------------------------

func _test_data_file() -> void:
	print("Файл data/gags.json:")
	var g := GagSystem.new()
	var ok := g.load_data("res://data/gags.json")
	check(ok, "файл читается")
	var errs := g.validate()
	for e in errs:
		print("        " + e)
	check(errs.is_empty(), "в записях нет неизвестных событий, предметов и реакций")
	check(g.gags.size() >= 15, "записей-гэгов не меньше 15 (сейчас %d, цель 40)" % g.gags.size())
	var events := {}
	var subjects := {}
	for e in g.gags:
		events[e.b] = true
		subjects[e.a] = true
	check(events.size() >= 15 and subjects.size() >= 10,
		"матрица широкая: %d событий × %d видов реагирующих" % [events.size(), subjects.size()])
	for hero_id in ["bahlan", "gvozdev"]:
		var list: Array = g.idle_sets.get(hero_id, [])
		var uniq := {}
		for a in list:
			uniq[a] = true
		check(uniq.size() >= 3, "у %s не меньше 3 разных idle-сценок (%d)" % [hero_id, uniq.size()])
	check(float(g.settings.quiet_after) <= 10.0, "тишина длиннее 10 с не допускается (quiet_after %.0f с)" % g.settings.quiet_after)
	g.free()

# --- 2. Idle-сценки --------------------------------------------------------------

func _test_idle_acts() -> void:
	print("Idle-сценки:")
	await place(3.5, 1.5)
	var from := acts_log.size()
	await secs(2.5)
	var early := acts_log.slice(from).filter(func(e): return e.idle)
	check(early.is_empty(), "первые 2,5 с безделья сценок нет")
	await secs(1.2)
	var b_act := acts(bahlan).pose
	var g_act := acts(gvozdev).pose
	check(HeroActs.IDLES.has(b_act) and gags.idle_sets.bahlan.has(b_act), "через 3 с Бахлан занялся своим: %s" % b_act)
	check(HeroActs.IDLES.has(g_act) and gags.idle_sets.gvozdev.has(g_act), "напарник Гвоздев тоже живёт своей жизнью: %s" % g_act)
	await secs(24.0)
	var seq: Array = acts_log.slice(from).filter(func(e): return e.idle and e.hero == "Bahlan").map(func(e): return e.act)
	var repeats := 0
	for i in range(1, seq.size()):
		if seq[i] == seq[i - 1]:
			repeats += 1
	check(seq.size() >= 3 and repeats == 0, "сценки сменяются без повтора подряд: %s" % [seq])
	# Пошёл — сценка обрывается, Visual возвращается на место.
	acts(bahlan).play_idle("sandwich")
	Input.action_press("p1_right")
	await frames(10)
	Input.action_release("p1_right")
	check(acts(bahlan).pose == "" and bahlan.visual.position == Vector2.ZERO and bahlan.visual.rotation == 0.0,
		"герой пошёл — сценка оборвалась, поза сброшена")

func _test_crate_glove() -> void:
	print("Аварийный ящик:")
	await place(12.5, 14.5)
	while stock.can_take_stick():
		stock.take_stick()
	var from := gags.history.size()
	bahlan.teleport(Vector2(7.5 * T, FLOOR_Y))
	await frames(20)
	check(played_since("crate_spring_glove", from), "ящик пополнил запас — выпрыгнула пружинная перчатка")

# --- 3. Напарник реагирует ---------------------------------------------------------

func _test_companion_reactions() -> void:
	print("Реакции напарника:")
	# Бахлан бросает шашку — Гвоздев закрывает глаза.
	await place(5.5, 3.5)
	bahlan.facing = 1
	var from := gags.history.size()
	Input.action_press("p1_throw")
	await frames(3)
	Input.action_release("p1_throw")
	await frames(10)
	check(played_since("fuse_gvozdev_covers_eyes", from) and acts(gvozdev).pose == "cover_eyes",
		"Бахлан поджёг фитиль — Гвоздев закрыл глаза руками")
	await secs(2.4)
	var boom_other := false
	var boom_actor := false
	for i in range(from, gags.history.size()):
		var e: Dictionary = gags.history[i]
		if e.event == "explosion" and e.subject in ["bahlan", "gvozdev"]:
			boom_other = boom_other or e.id.begins_with("boom_other")
			boom_actor = boom_actor or e.id == "boom_actor_innocent"
	check(boom_other or boom_actor, "на взрыв реагирует герой (вздрогнул, спрятался или «я ни при чём»)")
	# Цепочка из двух взрывов — напарник хлопает, звучат аплодисменты
	# (конфетти с этапа 8 — бонус за цепочку от 5 звеньев, см. test_stage8).
	await place(10.5, 4.5)
	from = gags.history.size()
	explosions.explode(Vector2(9 * T, 8 * T), 40.0, null)
	await frames(6)
	explosions.explode(Vector2(9.5 * T, 8 * T), 40.0, null)
	await frames(40)
	check(played_since("chain_clap", from), "цепочка взрывов — аплодисменты")
	check(played_since("chain_applaud", from), "цепочка взрывов — напарник аплодирует")

# --- 4. Табличка -------------------------------------------------------------------

func _test_sign() -> void:
	print("Табличка «осторожно, падает»:")
	var sign := item("sign")
	check(not sign.is_empty() and sign.state == "hang", "табличка висит над дорогой")
	await place(8.5, 4.5)
	var from := gags.history.size()
	Input.action_press("p1_right")
	var n := 0
	while sign.state == "hang" and n < 60:
		await frames(1)
		n += 1
	Input.action_release("p1_right")
	await secs(1.0)
	check(played_since("sign_falls_on_head", from), "встал под табличкой — она упала")
	check(played_since("bonk_sign_dizzy", from), "попала по голове: звёздочки, герой шатается")
	check(played_since("bonk_sign_partner_laughs", from), "напарник смеётся")
	await secs(0.6)
	check(sign.state == "down", "табличка лежит на полу (второй раз не падает)")

# --- 5. Каска и кактус --------------------------------------------------------------

func _test_helmet_and_cactus() -> void:
	print("Каска и кактус:")
	var helmet := item("helmet")
	await place(11.5, 4.5)
	acts(bahlan).extra_helmets = 0
	Input.action_press("p1_right")
	var n := 0
	while helmet.state != "gone" and n < 60:
		await frames(1)
		n += 1
	Input.action_release("p1_right")
	await frames(10)
	check(helmet.state == "gone" and acts(bahlan).extra_helmets == 1, "подобрал каску — надел поверх своей")
	bahlan.knockback(Vector2(-200, -200))
	await frames(5)
	check(acts(bahlan).extra_helmets == 0, "от удара верхняя каска слетела")
	var cactus := item("cactus")
	await place(14.5, 4.5)
	var from := gags.history.size()
	Input.action_press("p1_right")
	await frames(25)
	Input.action_release("p1_right")
	await frames(5)
	check(played_since("cactus_prickles", from), "задел кактус — укололся (вздрогнул, «!»)")
	await place(14.5, 4.5)
	from = gags.history.size()
	explosions.explode(cactus.pos + Vector2(-40, -10), 30.0, null)
	await frames(5)
	check(cactus.state == "flying", "взрыв подбросил кактус")
	n = 0
	while cactus.state == "flying" and n < 200:
		await frames(1)
		n += 1
	check(cactus.state == "idle", "кактус приземлился стоя и покачивается")

# --- 6. Лампа, плакат, мышь, крот ----------------------------------------------------

func _test_lamp_poster_bat_mole() -> void:
	print("Лампа, плакат, летучая мышь, крот:")
	await place(4.5, 2.5)
	var lamps := props.items.filter(func(it): return it.kind == "lamp")
	var near_lamp: Dictionary = lamps[0]
	var far_lamp: Dictionary = lamps[1]
	explosions.explode(near_lamp.pos + Vector2(0, 50), 20.0, null)
	await frames(3)
	check(near_lamp.state == "broken", "взрыв прямо под лампой — лампа лопнула")
	check(absf(far_lamp.angv) > 0.5 or absf(far_lamp.ang) > 0.02, "дальняя лампа закачалась")
	var poster := item("poster")
	check(poster.state == "crumbled", "у плаката от взрыва раскрошилась вершина горы")
	var bat := item("bat")
	check(bat.state == "flying", "летучая мышь проснулась от шума")
	await secs(6.5)
	check(near_lamp.state == "spider" or near_lamp.state == "on", "паучок-электрик спустился чинить лампу")
	await secs(2.8)
	check(near_lamp.state == "on", "лампа снова горит")
	check(bat.state == "sleep", "мышь вернулась спать")
	var mole := item("mole")
	await place(40.5, 38.5)
	explosions.explode(mole.pos + Vector2(-90, -10), 10.0, null)
	await frames(10)
	check(mole.state == "up" and mole.get("faint", false), "крот выглянул и упал в обморок от взрыва")

# --- 7. Кирка ------------------------------------------------------------------------

func _test_pickaxe_reactions() -> void:
	print("Кирка:")
	await place(23.5, 20.5)
	bahlan.facing = 1
	var from := gags.history.size()
	Input.action_press("p1_dig")
	await frames(15)
	Input.action_release("p1_dig")
	await frames(10)
	check(played_since("pick_bedrock_shiver", from), "кирка по механизму — Бахлана трясёт, дует на руки")

# --- 8. Обвал -------------------------------------------------------------------------

func _test_collapse_sneeze() -> void:
	print("Обвал навеса:")
	await place(35.5, 30.5)
	bahlan.facing = 1
	var from := gags.history.size()
	Input.action_press("p1_dig")
	var n := 0
	while (level.is_solid(Vector2i(36, 8)) or level.is_solid(Vector2i(36, 7))) and n < 600:
		await frames(1)
		n += 1
	Input.action_release("p1_dig")
	bahlan.teleport(Vector2(31.5 * T, FLOOR_Y))
	await secs(3.0)
	check(not level.is_solid(Vector2i(36, 8)) and not level.is_solid(Vector2i(36, 4)), "деревянный столб выбит, навес рухнул")
	check(played_since("crash_dirt_sneezes", from), "рухнувшая земля «чихает»")
	check(played_since("shaking_other_looks_up", from) or played_since("shaking_bat_wake", from), "на тряску потолка кто-то отреагировал")

# --- 9. Не накладываются -------------------------------------------------------------

func _test_no_overlap() -> void:
	print("Гэги не накладываются:")
	await place(20.5, 18.5)
	var from := gags.history.size()
	explosions.explode(Vector2(19.5 * T, 7 * T), 30.0, bahlan)
	await frames(2)
	var heroes_reacted := {}
	for i in range(from, gags.history.size()):
		var e: Dictionary = gags.history[i]
		var g := _gag(e.id)
		if e.subject in ["bahlan", "gvozdev"] and not g.get("always", false):
			heroes_reacted[e.subject] = true
	check(heroes_reacted.size() <= 1, "за один взрыв реагирует не больше одного героя (%s)" % [heroes_reacted.keys()])
	var who := ""
	for k in heroes_reacted:
		who = k
	var busy_pose := acts(gvozdev if who == "gvozdev" else bahlan).pose
	await frames(50)   # дольше окна цепочки, но реакция ещё идёт
	from = gags.history.size()
	explosions.explode(Vector2(19.5 * T, 7 * T), 30.0, bahlan)
	await frames(2)
	var again := false
	for i in range(from, gags.history.size()):
		var e: Dictionary = gags.history[i]
		if e.subject == who and not _gag(e.id).get("always", false):
			again = true
	check(who == "" or not again, "герой, который уже реагирует (%s), новую реакцию не начинает" % busy_pose)
	# Позы-реакции одного героя не перебивают друг друга во всём тесте.
	var overlaps := 0
	var last_end := {}
	for e in acts_log:
		if e.act == "reset":
			last_end.clear()   # тест сам остановил позы (calm)
			continue
		if e.idle:
			continue
		var end: float = last_end.get(e.hero, -1.0)
		if e.time < end - 0.05 and not _forced(e.act):
			overlaps += 1
			print("        наложение: %s %s в %.2f (предыдущая до %.2f)" % [e.hero, e.act, e.time, end])
		last_end[e.hero] = e.time + float(HeroActs.POSES.get(e.act, 0.0))
	check(overlaps == 0, "позы-реакции одного героя не перебивают друг друга (наложений: %d)" % overlaps)

func _gag(id: String) -> Dictionary:
	for g in gags.gags:
		if g.id == id:
			return g
	return {}

## Позы, которые может начать механика (удар по голове) или продолжение того же гэга.
func _forced(act: String) -> bool:
	return act in ["dizzy", "hide", "applaud"]

# --- 10. Плотность юмора -----------------------------------------------------------

func _test_density(room: String) -> void:
	print("Плотность в %s:" % room)
	await place(3.5, 1.5)
	if party.staying:
		party.toggle_stay()
	var marks: Array = [_clock]
	var h0 := gags.history.size()
	var a0 := acts_log.size()
	# Игрок ходит туда-сюда (не стоит — idle-сценок у активного героя нет).
	for i in 8:
		Input.action_press("p1_right" if i % 2 == 0 else "p1_left")
		await secs(1.5)
		Input.action_release("p1_right" if i % 2 == 0 else "p1_left")
		await secs(2.0)
	var end := _clock
	for i in range(h0, gags.history.size()):
		marks.append(gags.history[i].time - gags._time + end)
	for i in range(a0, acts_log.size()):
		marks.append(acts_log[i].time)
	marks.append(end)
	marks.sort()
	var worst := 0.0
	for i in range(1, marks.size()):
		worst = maxf(worst, marks[i] - marks[i - 1])
	check(worst <= 10.0, "за %.0f с без событий пауза без смешного не дольше 10 с (самая длинная %.1f с, событий %d)" % [end - marks[0], worst, marks.size() - 2])

# --- 11. Новый гэг — только данными ----------------------------------------------------

func _test_new_gag_from_data() -> void:
	print("Новый гэг через gags.json:")
	var d = JSON.parse_string(FileAccess.get_file_as_string("res://data/gags.json"))
	d.gags.append({"id": "test_cactus_blooms_on_fine", "a": "cactus", "b": "fine", "near": 5000, "do": [{"react": "bloom"}]})
	var f := FileAccess.open(EXTRA, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()
	_reset_statics()
	await _open(ROOM, EXTRA)
	check(gags.validate().is_empty(), "новая запись прошла проверку")
	budget.fine("collapse")
	await frames(3)
	check(gags.played_count("test_cactus_blooms_on_fine") == 1 and item("cactus").state == "bloom",
		"«кактус × штраф → расцветает» сработал без правок кода")
	await _close()

# --- 12. Все комнаты --------------------------------------------------------------------

func _test_rooms_still_load() -> void:
	print("Комнаты:")
	check(MainScript.ROOMS.has(ROOM), "«Курилка» есть среди комнат (F4)")
	for path in MainScript.ROOMS:
		_reset_statics()
		await _open(path)
		check(gags.gags.size() >= 15 and bahlan.has_node("Acts") and gvozdev.has_node("Acts"), "%s: гэги подключены" % path.get_file())
		await _close()
