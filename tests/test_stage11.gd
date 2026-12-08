## Автотест этапа 11: запускается без окна.
##   godot --headless --path . res://tests/test_stage11.tscn
## Враги: крот-прораб «K» и летучий аудитор «A» (docs/GDD.md, раздел 7E).
## Проверяет: у тайлов врагов в наборе Tiled есть настройки по умолчанию, игра
## берёт их из набора, а свои свойства объекта важнее; витрина «Бухгалтерия»
## открывается первой и ведёт в комнату 1; сама по себе ничего не рушится.
## Прораб: взрыв рядом — прибегает к тому, кто бросил шашку, и штрафует
## (монетки сыплются, герой реагирует), потом возвращается в контору; второе
## нарушение, пока бежит, — бланк толще и штраф больше; копать киркой можно без
## штрафа; на навес не добежать — роет ход под землёй и выныривает рядом с героем;
## обрушение видит издалека строгий прораб (range из Tiled). Взрыв по прорабу —
## бланки разлетаются, штраф отменён, пластырь, домой. Аудитор: считает обрушение
## всё быстрее, счёты ломаются (штраф), падает на голову ближайшему (мораль −10),
## отлёживается и возвращается; взрыв по аудитору — счёт обнулён без штрафа.
## Штрафы не трогают запас. Код выхода 0 — всё хорошо, 1 — есть ошибки.
extends Node

const T := Palette.TILE
const R7 := "res://levels/test_r07.tmj"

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
var collapsed := 0
var fined_log: Array = []
var bonk_log: Array = []
var blast_log: Array = []
var broke := 0

func _ready() -> void:
	await _test_tiled()
	await _test_order()
	await _test_foreman_fine()
	await _test_foreman_pages()
	await _test_foreman_tunnel()
	await _test_auditor_collapse()
	await _test_foreman_blasted()
	await _test_auditor_blasted()
	print("")
	if failures == 0:
		print("ЭТАП 11: ВСЕ ПРОВЕРКИ ПРОЙДЕНЫ")
	else:
		print("ЭТАП 11: ОШИБОК: %d" % failures)
	get_tree().quit(1 if failures > 0 else 0)

# --- Помощники -------------------------------------------------------------------

func _reset_statics() -> void:
	MainScript.carry_stock = {}
	MainScript.restarting = false
	MainScript.entry_path = ""
	MainScript.entry_stock = {}
	MainScript.room_override = ""
	MainScript.run_stars = []

func _open(path: String = R7) -> void:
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
	collapsed = 0
	fined_log = []
	bonk_log = []
	blast_log = []
	broke = 0
	main.get_node("Stability").collapsed.connect(func(_c, _t): collapsed += 1)
	enemies.fined.connect(func(e, h, amount): fined_log.append({"e": e, "h": h, "amount": amount}))
	enemies.bonked.connect(func(e, h): bonk_log.append({"e": e, "h": h}))
	enemies.blasted.connect(func(e, by, cancelled): blast_log.append({"e": e, "by": by, "cancelled": cancelled}))
	enemies.abacus_broken.connect(func(_e): broke += 1)
	await frames(30)
	await make_active(bahlan)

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

## Ждём, пока cond() не станет true (не дольше max_s секунд).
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

func make_active(h: Player, stay: bool = true) -> void:
	release_all()
	if party.is_coop():
		party.set_coop(false)
	if party.active_hero() != h:
		party.switch_hero()
	if party.staying != stay:
		party.toggle_stay()
	await frames(2)

## Точка у ног героя, стоящего на клетке (col, row) (row — ряд пола).
func feet(col: float, row: int) -> Vector2:
	return Vector2((col + 0.5) * T, row * T)

func played_prefix(prefix: String) -> bool:
	for e in gags.history:
		if String(e.id).begins_with(prefix):
			return true
	return false

## Прораб по номеру клетки (9 — первый, 50 — строгий).
func foreman(col: int) -> Dictionary:
	for e in enemies.of_kind("foreman"):
		if e.cell.x == col:
			return e
	return {}

func auditor() -> Dictionary:
	var a := enemies.of_kind("auditor")
	return a[0] if not a.is_empty() else {}

func fine_of(reason: String) -> int:
	return int(budget.fine_log.get(reason, 0))

# --- 1. Tiled ---------------------------------------------------------------------

func _test_tiled() -> void:
	print("Враги в Tiled:")
	var ts = JSON.parse_string(FileAccess.get_file_as_string("res://levels/tilesets/objects.tsj"))
	var want := {"mole_foreman": ["range", "fine", "rest", "speed"], "auditor": ["range", "break_at", "fine", "bonk"]}
	for cls in want:
		var names := []
		for tile in ts.tiles:
			if tile.type == cls:
				for p in tile.properties:
					names.append(p.name)
		var ok := true
		for n in want[cls]:
			ok = ok and names.has(n)
		check(ok, "у тайла «%s» в наборе есть настройки %s" % [cls, ", ".join(want[cls])])
	await _open()
	var f1 := foreman(9)
	var f2 := foreman(50)
	var a := auditor()
	check(enemies.of_kind("foreman").size() == 2 and enemies.of_kind("auditor").size() == 1, "в «Бухгалтерии» два прораба и аудитор")
	check(not f1.is_empty() and float(f1.cfg.range) == 10.0 and int(f1.cfg.fine) == 2, "первый прораб: настройки из набора тайлов (range 10, fine 2)")
	check(not f2.is_empty() and float(f2.cfg.range) == 22.0 and int(f2.cfg.fine) == 3 and float(f2.cfg.rest) == 3.0
		and float(f2.cfg.speed) == 4.5, "строгий прораб: свои свойства из Tiled важнее (range 22, fine 3, rest 3)")
	check(not a.is_empty() and int(a.cfg.break_at) == 12 and float(a.cfg.bonk) == 10.0, "аудитор: break_at 12, bonk 10")
	check(f1.state == "office" and a.state == "hover", "прораб в конторе, аудитор висит под потолком")
	check(gags.validate().is_empty(), "все гэги врагов в data/gags.json правильные %s" % [gags.validate()])
	await secs(2.5)
	check(collapsed == 0 and f1.state == "office" and fine_of("foreman") == 0, "сама по себе комната не рушится, штрафов нет")
	# ASCII тоже годится (так устроены быстрые наброски): настройки по умолчанию.
	var lv := LevelLoader.new()
	lv.level_path = ""
	add_child(lv)
	lv.load_from_text("X....K..A..X\nXXXXXXXXXXXX")
	check(lv.markers.get("K", []).size() == 1 and lv.markers.get("A", []).size() == 1, "в ASCII-уровне враги тоже читаются (K, A)")
	lv.queue_free()
	await _close()

# --- 2. Порядок комнат -----------------------------------------------------------

func _test_order() -> void:
	print("Порядок комнат:")
	var scene_level := ""
	var st: SceneState = (load("res://scenes/main.tscn") as PackedScene).get_state()
	for i in st.get_node_count():
		if st.get_node_name(i) == "Level":
			for k in st.get_node_property_count(i):
				if st.get_node_property_name(i, k) == "level_path":
					scene_level = st.get_node_property_value(i, k)
	check(scene_level == R7 and MainScript.ROOMS[0] == R7, "игра открывается витриной «Бухгалтерия» (и она первая в F4)")
	await _open()
	main._on_room_finished()
	check(MainScript.room_override == MainScript.ZONE1[0], "выход из витрины ведёт в комнату 1 «Вводный инструктаж»")
	await _close()

# --- 3. Прораб: штраф за взрыв ---------------------------------------------------

func _test_foreman_fine() -> void:
	print("Крот-прораб: взрыв — штраф:")
	await _open()
	var f := foreman(9)
	var stock_before: Dictionary = stock.snapshot()
	bahlan.teleport(feet(3, 12))
	gvozdev.teleport(feet(1, 12))
	await frames(10)
	# Сначала тихо копаем стену киркой — прорабу всё равно.
	level.damage_cell(Vector2i(15, 11), 99, "pickaxe", feet(14, 12))
	await secs(1.0)
	check(f.state == "office" and fine_of("foreman") == 0, "прокопали стену киркой — прораб сидит в конторе, штрафа нет")
	# Взрыв у стены: шашку бросил Бахлан.
	explosions.explode(feet(15, 12) + Vector2(0, -48), 2.0 * T, bahlan)
	var alarmed := await wait_for(func(): return f.state == "alarm" or f.state == "run", 1.0)
	check(alarmed, "прораб заметил взрыв и подпрыгнул с «!» (%s)" % f.state)
	var served := await wait_for(func(): return not fined_log.is_empty(), 6.0)
	check(served and fined_log[0].h == bahlan, "прибежал к Бахлану (он бросил шашку) и сунул бланк в лицо")
	check(fine_of("foreman") == 2 and fined_log[0].amount == 2, "штраф прораба — 2 (из настроек fine)")
	check(enemies.bits.any(func(b): return b.kind == "coin"), "из кармана героя сыплются монетки")
	await frames(20)
	check(played_prefix("foreman_fine_"), "герой реагирует на бланк (гэг из data/gags.json)")
	check(stock.snapshot() == stock_before, "штраф не тронул запас (только рейтинг)")
	var home := await wait_for(func(): return f.state == "office", 10.0)
	check(home and f.pos.distance_to(f.home) <= 4.0, "прораб убежал обратно в контору, оглядываясь")
	check(f.cooldown > 0.0, "и отдыхает после штрафа (rest)")
	check(auditor().tally == 0, "аудитор далеко — этот взрыв он не считает")
	await _close()

func _test_foreman_pages() -> void:
	print("Крот-прораб: второе нарушение — бланк толще:")
	await _open()
	var f := foreman(9)
	bahlan.teleport(feet(3, 12))
	gvozdev.teleport(feet(1, 12))
	await frames(10)
	explosions.explode(feet(15, 12) + Vector2(0, -48), 2.0 * T, bahlan)
	await secs(0.8)
	explosions.explode(feet(15, 12) + Vector2(0, -200), 1.5 * T, bahlan)
	await frames(2)
	check(f.pages == 2, "пока бежал, случилось ещё одно — в бланке 2 листа")
	var served := await wait_for(func(): return not fined_log.is_empty(), 6.0)
	check(served and fined_log[0].amount == 4 and fine_of("foreman") == 4, "штраф вдвое больше: 4")
	await _close()

# --- 4. Прораб роет ход ----------------------------------------------------------

func _test_foreman_tunnel() -> void:
	print("Строгий прораб: на навес не добежать — роет ход:")
	await _open()
	var f := foreman(50)
	gvozdev.teleport(feet(2, 12))
	bahlan.teleport(feet(30, 7))   # на земляном навесе
	await frames(20)
	check(bahlan.is_on_floor(), "Бахлан стоит на навесе")
	explosions.explode(feet(44, 12) + Vector2(0, -16), 2.0 * T, bahlan)
	var served := await wait_for(func(): return not fined_log.is_empty(), 12.0)
	check(enemies.seen_states.has("foreman:dig") and enemies.seen_states.has("foreman:tunnel"), "прораб нырнул под землю (бугорок ползёт)")
	check(served and fined_log[0].h == bahlan, "вынырнул рядом с Бахланом на навесе и вручил бланк")
	check(fine_of("foreman") == 3, "строгий прораб штрафует на 3 (fine из Tiled)")
	var home := await wait_for(func(): return f.state == "office", 15.0)
	check(home, "и вернулся к себе (тоже под землёй)")
	await _close()

# --- 5. Аудитор и обрушение ------------------------------------------------------

func _test_auditor_collapse() -> void:
	print("Летучий аудитор: обрушение — счёты ломаются:")
	await _open()
	var a := auditor()
	bahlan.teleport(feet(2, 12))
	gvozdev.teleport(feet(25, 12))
	await frames(20)
	var morale_before := morale.value(gvozdev)
	# Выбиваем деревянный столб под навесом — навес шатается и рушится.
	for y in [11, 10, 9]:
		level.damage_cell(Vector2i(30, y), 99, "pickaxe", feet(29, 12))
	var counting := await wait_for(func(): return a.state == "count", 4.0)
	check(counting, "аудитор начал считать обрушение")
	await frames(6)
	var rate_early: float = enemies.bead_rate(a)
	var tally_early: int = a.tally
	var rate_late := rate_early
	var tally_late := tally_early
	var broken := false
	for i in 8 * 60:
		if broke > 0:
			broken = true
			break
		if a.state == "count":
			rate_late = enemies.bead_rate(a)
			tally_late = a.tally
		await get_tree().physics_frame
	check(tally_early < tally_late and rate_late > rate_early,
		"считает по костяшке и всё быстрее (%d → %d, %.1f → %.1f в секунду)" % [tally_early, tally_late, rate_early, rate_late])
	check(broken, "насчитал %d — счёты сломались" % a.cfg.break_at)
	# Обрушение кончилось: Гвоздев выходит туда, где был навес (ближе всех к аудитору).
	gvozdev.teleport(feet(30, 12))
	check(fine_of("audit") == 3, "штраф аудитора — 3")
	var bonked := await wait_for(func(): return not bonk_log.is_empty(), 4.0)
	check(bonked and bonk_log[0].h == gvozdev, "аудитор упал в обморок на голову ближайшему — Гвоздеву")
	check(is_equal_approx(morale.value(gvozdev), morale_before - 10.0), "мораль Гвоздева −10 (%.0f → %.0f)" % [morale_before, morale.value(gvozdev)])
	await frames(10)
	check(played_prefix("auditor_bonk_"), "Гвоздев хватается за голову (гэг)")
	var dazed := await wait_for(func(): return a.state == "dazed", 3.0)
	check(dazed, "аудитор лежит со звёздочками")
	var back := await wait_for(func(): return a.state == "hover", 8.0)
	check(back and a.tally == 0, "достал новые счёты и вернулся под потолок, счёт с нуля")
	# Обрушение заметил и строгий прораб издалека (range 22).
	var fine2 := await wait_for(func(): return fine_of("foreman") > 0, 8.0)
	check(fine2, "строгий прораб прибежал оштрафовать прямо во время обрушения")
	await _close()

# --- 6. Взрыв по врагам ----------------------------------------------------------

func _test_foreman_blasted() -> void:
	print("Взрыв по прорабу — бланки разлетаются:")
	await _open()
	var f := foreman(50)
	bahlan.teleport(feet(40, 12))
	gvozdev.teleport(feet(2, 12))
	await frames(10)
	# Взрыв рядом — прораб бежит штрафовать; по дороге ловит второй взрыв.
	explosions.explode(feet(44, 12) + Vector2(0, -60), 1.5 * T, bahlan)
	var running := await wait_for(func(): return f.state == "run", 2.0)
	check(running, "прораб побежал штрафовать")
	explosions.explode(f.pos + Vector2(0, -10), 1.5 * T, bahlan)
	await frames(2)
	check(not blast_log.is_empty() and blast_log[0].e == f and blast_log[0].cancelled, "взрыв попал по прорабу — его штраф отменён")
	check(enemies.bits.filter(func(b): return b.kind == "paper").size() >= 10, "бланки разлетелись по комнате")
	await frames(10)
	check(played_prefix("enemy_blasted_"), "Бахлан гордится (гэг)")
	var dazed := await wait_for(func(): return f.state == "dazed", 3.0)
	check(dazed and f.bandage, "прораб лежит со звёздочками, теперь с пластырем")
	var home := await wait_for(func(): return f.state == "office", 12.0)
	check(home, "и ушёл в контору")
	check(fine_of("foreman") == 0, "штрафа так и не было")
	await _close()

func _test_auditor_blasted() -> void:
	print("Взрыв по аудитору — счёт обнулён:")
	await _open()
	var a := auditor()
	bahlan.teleport(feet(20, 12))
	gvozdev.teleport(feet(2, 12))
	await frames(10)
	a.tally = 7
	a.state = "count"
	explosions.explode(a.pos + Vector2(6, 0), 1.5 * T, bahlan)
	await frames(2)
	check(a.state == "blasted" and a.tally == 0, "аудитор кувыркается, счёты разлетелись, счёт 0")
	check(enemies.bits.any(func(b): return b.kind == "bead"), "костяшки во все стороны")
	var back := await wait_for(func(): return a.state == "hover", 10.0)
	check(back, "отлежался и вернулся")
	check(fine_of("audit") == 0, "штрафа аудитора нет")
	await _close()
