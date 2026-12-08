## Автотест этапа 9: запускается без окна.
##   godot --headless --path . res://tests/test_stage9.tscn
## «Моральное состояние», «увольнение», «приём на работу» и чекпоинты.
## Проверяет: витрина «Пункт охраны труда» открывается первой; мораль 100 у обоих;
## взрыв снимает 15–60 (ближе — больше), полсекунды неуязвимости; падение с полки
## снимает 40; запасная каска спасает от удара; блок по голове — 25; яма без дна —
## 30 и к флажку; мораль понемногу растёт в спокойствии; новый флажок
## восстанавливает до 100; на нуле — «увольнение» (герой прячется, не мешает,
## штраф 3), через 3 с «приём на работу» у последнего флажка с моралью 100;
## разрушения и запас при этом сохраняются; 4 варианта, без повтора подряд, все
## проигрываются; выход ждёт уволенного; напарник реагирует гэгом; HUD — лица
## и лужица без текста; F5 «увольняет» активного героя.
## Код выхода 0 — всё хорошо, 1 — есть ошибки.
extends Node

const T := Palette.TILE
const ROOM := "res://levels/test_r06.tmj"

var MainScript := load("res://scripts/Main.gd")
var failures := 0
var main: Node
var level: LevelLoader
var bahlan: Demolisher
var gvozdev: Builder
var party: Party
var stock: Stock
var budget: Budget
var explosions: ExplosionSystem
var stability: StabilitySystem
var flow: RoomFlow
var morale: Morale
var gags: GagSystem
var hud: Hud
var fired_log: Array = []
var hurt_log: Array = []

func _ready() -> void:
	await _test_room()
	await _test_blast()
	await _test_fall_and_helmet()
	await _test_bonk_and_pit()
	await _test_regen_and_flag()
	await _test_fire_and_rehire()
	await _test_variants()
	await _test_exit_waits_and_companion()
	await _test_hud()
	print("")
	if failures == 0:
		print("ЭТАП 9: ВСЕ ПРОВЕРКИ ПРОЙДЕНЫ")
	else:
		print("ЭТАП 9: ОШИБОК: %d" % failures)
	get_tree().quit(1 if failures > 0 else 0)

# --- Помощники -------------------------------------------------------------------

func _reset_statics() -> void:
	MainScript.carry_stock = {}
	MainScript.restarting = false
	MainScript.entry_path = ""
	MainScript.entry_stock = {}
	MainScript.room_override = ""
	MainScript.run_stars = []

func _open(path: String = ROOM) -> void:
	_reset_statics()
	main = load("res://scenes/main.tscn").instantiate()
	main.get_node("Level").level_path = path
	add_child(main)
	level = main.get_node("Level")
	bahlan = main.get_node("Bahlan")
	gvozdev = main.get_node("Gvozdev")
	party = main.get_node("Party")
	stock = main.get_node("Stock")
	budget = main.get_node("Budget")
	explosions = main.get_node("Explosions")
	stability = main.get_node("Stability")
	flow = main.get_node("Flow")
	morale = main.get_node("Morale")
	gags = main.get_node("Gags")
	hud = main.get_node("Hud")
	fired_log = []
	hurt_log = []
	morale.fired.connect(func(h, v): fired_log.append([h, v]))
	morale.hurt.connect(func(h, a, c): hurt_log.append([h, a, c]))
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

## Взрыв без шашки: прямо в точку (как бочка).
func boom_at(at: Vector2, radius: float = 2.5 * T) -> void:
	explosions.explode(at, radius, null)

## Поставить героя «стоять» на пол в клетке (col, 12) — пол комнаты.
func park(h: Player, col: float) -> void:
	h.teleport(feet(col, 12))

# --- 1. Комната ------------------------------------------------------------------

func _test_room() -> void:
	print("Комната-витрина «Пункт охраны труда»:")
	var scene_level := ""
	var st: SceneState = (load("res://scenes/main.tscn") as PackedScene).get_state()
	for i in st.get_node_count():
		if st.get_node_name(i) == "Level":
			for k in st.get_node_property_count(i):
				if st.get_node_property_name(i, k) == "level_path":
					scene_level = st.get_node_property_value(i, k)
	# Этап 10: первой открывается комната 1 «Вводный инструктаж», витрина — в списке F4 после зоны 1.
	# Этап 11: первой открывается витрина врагов «Бухгалтерия».
	check(scene_level == MainScript.SHOWCASE and MainScript.ROOMS.has(ROOM), "витрина есть в списке F4 (первой теперь открывается витрина этапа 11)")
	await _open()
	check(level.meta.get("name", "") == "Пункт охраны труда", "имя комнаты")
	check(flow.checkpoints.size() == 2 and flow.exits.size() == 1, "два флажка и выход")
	check(InputMap.has_action("debug_fire"), "есть кнопка F5 «уволить активного»")
	check(morale.value(bahlan) == 100.0 and morale.value(gvozdev) == 100.0, "у обоих мораль 100")
	check(morale.variants.size() >= 4, "в реестре %d варианта «увольнения» (нужно 4)" % morale.variants.size())
	await secs(2.0)
	check(hurt_log.is_empty(), "сама по себе комната мораль не снимает")
	await _close()

# --- 2. Взрыв --------------------------------------------------------------------

func _test_blast() -> void:
	print("Взрыв:")
	await _open()
	await make_active(bahlan)
	park(bahlan, 20)
	park(gvozdev, 50)
	await frames(10)
	boom_at(bahlan.global_position + Vector2(0, -27))
	await frames(2)
	var near := 100.0 - morale.value(bahlan)
	check(near >= 55.0 and near <= 60.0, "взрыв в упор снял %.0f (55–60)" % near)
	check(morale.value(gvozdev) == 100.0, "далёкого напарника не задело")
	boom_at(bahlan.global_position + Vector2(0, -27))
	await frames(2)
	check(100.0 - morale.value(bahlan) == near, "второй взрыв сразу — неуязвимость, урона нет")
	await secs(0.6)
	park(bahlan, 20)
	await frames(5)
	var before := morale.value(bahlan)
	boom_at(bahlan.global_position + Vector2(3.5 * T, -27))
	await frames(2)
	var far := before - morale.value(bahlan)
	check(far >= 15.0 and far < near, "взрыв в 3,5 тайла снял %.0f — меньше, чем в упор" % far)
	await _close()

# --- 3. Падение и каска ----------------------------------------------------------

func _test_fall_and_helmet() -> void:
	print("Падение с полки и запасная каска:")
	await _open()
	await make_active(bahlan)
	park(gvozdev, 3)
	# Полка — 3-й ряд, пол — 12-й: прыгаем вниз с края полки (9 тайлов).
	bahlan.teleport(feet(15, 3))
	await frames(10)
	Input.action_press("p1_right")
	await frames(20)
	Input.action_release("p1_right")
	await secs(1.5)
	var lost := 100.0 - morale.value(bahlan)
	check(bahlan.is_on_floor() and lost >= 35.0 and lost <= 45.0, "прыжок с полки снял %.0f (≈40)" % lost)
	check(hurt_log.size() == 1 and hurt_log[0][2] == "fall", "причина — падение")
	# Каска с полки: подобрать и снова прыгнуть.
	await secs(0.6)
	bahlan.teleport(feet(10, 3))
	await frames(5)
	Input.action_press("p1_right")
	await secs(0.5)
	Input.action_release("p1_right")
	var acts: HeroActs = bahlan.get_node("Acts")
	check(acts.extra_helmets == 1, "на полке подобрал каску (лишних касок: %d)" % acts.extra_helmets)
	var v0 := morale.value(bahlan)
	var shields := [0]
	morale.shielded.connect(func(_h, _c): shields[0] += 1)
	bahlan.teleport(feet(15, 3))
	await frames(5)
	Input.action_press("p1_right")
	await frames(20)
	Input.action_release("p1_right")
	await secs(1.5)
	check(morale.value(bahlan) >= v0 and acts.extra_helmets == 0 and shields[0] == 1,
		"второй прыжок: слетела каска, мораль цела (%.0f → %.0f)" % [v0, morale.value(bahlan)])
	await _close()

# --- 4. Блок по голове и яма без дна -----------------------------------------------

func _test_bonk_and_pit() -> void:
	print("Навес и яма без дна:")
	await _open()
	await make_active(bahlan)
	park(gvozdev, 3)
	# Встать под навес рядом со столбом и выбить столб.
	park(bahlan, 44)
	await frames(10)
	for y in [9, 10, 11]:
		level.damage_cell(Vector2i(46, y), 99, "pickaxe", bahlan.global_position)
	await secs(3.0)
	var bonks := hurt_log.filter(func(e): return e[0] == bahlan and e[2] == "bonk")
	check(bonks.size() >= 1 and absf(bonks[0][1] - 25.0) < 0.1, "навес рухнул на голову — минус 25")
	# Яма без дна: сначала поднять второй флажок.
	await secs(0.6)
	var cp: Dictionary = flow.checkpoints[1]
	bahlan.teleport(cp.pos)
	await frames(5)
	check(flow.current == 1, "второй флажок поднят")
	var v0 := morale.value(bahlan)
	bahlan.teleport(feet(35, 10))
	await secs(2.0)
	# Куда возвращает (правило этапа 8б): к напарнику, если тот стоит на полу, иначе к флажку.
	var back := bahlan.global_position.distance_to(cp.pos) < T or bahlan.global_position.distance_to(gvozdev.global_position) < T
	check(back and absf(v0 - morale.value(bahlan) - 30.0) < 0.1, "упал в яму без дна — минус 30 и обратно к напарнику")
	await _close()

# --- 5. Восстановление и флажок ----------------------------------------------------

func _test_regen_and_flag() -> void:
	print("Восстановление морали:")
	await _open()
	await make_active(bahlan)
	park(bahlan, 20)
	park(gvozdev, 3)
	await frames(5)
	morale.damage(bahlan, 50.0, "test")
	await secs(3.0)
	check(morale.value(bahlan) == 50.0, "первые 4 с мораль не растёт")
	await secs(3.0)
	var v := morale.value(bahlan)
	check(v > 54.0 and v < 64.0, "дальше растёт понемногу (%.0f через 6 с)" % v)
	bahlan.teleport(flow.checkpoints[1].pos)
	await frames(5)
	check(morale.value(bahlan) == 100.0, "новый флажок — мораль 100")
	await _close()

# --- 6. «Увольнение» и «приём на работу» ----------------------------------------------

func _test_fire_and_rehire() -> void:
	print("«Увольнение» и «приём на работу»:")
	await _open()
	await make_active(bahlan)
	park(gvozdev, 3)
	var cp: Dictionary = flow.checkpoints[1]
	bahlan.teleport(cp.pos)
	await frames(5)
	# Пробить стенку навеса — разрушение должно остаться после смерти.
	level.damage_cell(Vector2i(46, 11), 99, "pickaxe", bahlan.global_position)
	await frames(5)
	# Больше минимума комнаты, чтобы ящик у флажка ничего не добавил.
	stock.reset({"dynamite": 6, "wood": 3, "stone": 1})
	var snap := stock.snapshot()
	park(bahlan, 22)
	await frames(10)
	var fines0 := budget.fines
	morale.damage(bahlan, 30.0, "test")
	await secs(0.6)
	morale.damage(bahlan, 80.0, "test")
	await frames(2)
	check(morale.is_fired(bahlan) and bahlan.fired and bahlan.frozen, "мораль на нуле — герой «уволен»")
	check(fired_log.size() == 1 and morale.variants.any(func(x): return x.id == fired_log[0][1]),
		"играет вариант из реестра: %s" % (fired_log[0][1] if fired_log.size() > 0 else "—"))
	check(budget.fines - fines0 == 3 and budget.fine_log.get("fired", 0) == 3, "штраф за увольнение 3 (только рейтинг)")
	await frames(3)
	check(bahlan.get_node("Collision").disabled, "уволенный не мешает ходить (без столкновений)")
	boom_at(bahlan.global_position + Vector2(0, -27))
	await frames(2)
	check(morale.value(bahlan) == 0.0 and bahlan.velocity == Vector2.ZERO, "уволенного взрыв не трогает")
	await secs(2.0)
	check(not bahlan.visual.visible, "после анимации герой спрятан")
	check(morale.is_fired(bahlan), "через 2 с ещё ждёт")
	await secs(1.1)
	check(not morale.is_fired(bahlan) and not bahlan.fired and not bahlan.frozen, "через 3 с снова в строю")
	check(bahlan.global_position.distance_to(cp.pos) < 2.0, "появился у последнего флажка")
	check(morale.value(bahlan) == 100.0, "мораль снова 100")
	await secs(1.0)
	check(bahlan.visual.visible and absf(bahlan.visual.scale.y - 1.0) < 0.2 and not bahlan.get_node("Collision").disabled,
		"вылез из папки: виден, обычного размера (± поза-гэг), сталкивается")
	check(not level.is_solid(Vector2i(46, 11)) and stock.snapshot() == snap, "разрушения и запас сохранились")
	var gag_hits := gags.history.filter(func(e): return String(e.id).begins_with("fired_other") or String(e.id).begins_with("rehired"))
	check(gag_hits.size() >= 1, "гэги: напарник реагирует / принятый радуется (%d)" % gag_hits.size())
	# F5 — «уволить» активного.
	Input.action_press("debug_fire")
	await frames(3)
	Input.action_release("debug_fire")
	await frames(2)
	check(morale.is_fired(bahlan), "F5 «увольняет» активного героя")
	await secs(3.5)
	await _close()

# --- 7. Варианты ------------------------------------------------------------------

func _test_variants() -> void:
	print("Варианты «увольнения»:")
	await _open()
	var seen := {}
	var repeat := false
	var prev := ""
	for i in 60:
		var v: String = morale.pick_variant().id
		seen[v] = true
		if v == prev:
			repeat = true
		prev = v
	check(not repeat and seen.size() == morale.variants.size(), "60 выборов: все %d варианта, без повтора подряд" % seen.size())
	await make_active(bahlan)
	park(gvozdev, 3)
	for x in morale.variants:
		park(bahlan, 20)
		await frames(5)
		morale.fire_hero(bahlan, x.id)
		await secs(0.5)
		var fx_ok := main.get_children().any(func(n): return n is FiringFx and n.id == x.id)
		await secs(3.0)
		check(fx_ok and not morale.is_fired(bahlan) and bahlan.visual.visible, "«%s» проигрывается, герой вернулся" % x.id)
	await secs(1.0)
	await _close()

# --- 8. Выход и напарник ----------------------------------------------------------------

func _test_exit_waits_and_companion() -> void:
	print("Выход ждёт уволенного, напарник-«хвост»:")
	await _open()
	await make_active(bahlan, false)
	var door: Dictionary = flow.exits[0]
	park(gvozdev, 50)
	park(bahlan, 52)
	await frames(10)
	morale.fire_hero(gvozdev)
	await frames(5)
	bahlan.teleport(door.pos)
	await secs(1.0)
	check(flow.state == "play", "пока напарник «уволен», выход не срабатывает")
	var g := gvozdev.global_position
	await secs(1.0)
	check(gvozdev.global_position == g, "уволенного напарника не телепортирует к игроку")
	await secs(1.5)
	check(not morale.is_fired(gvozdev), "напарник «принят на работу»")
	await secs(1.0)
	check(flow.state != "play", "после этого выход сработал")
	await _close()

# --- 9. HUD ------------------------------------------------------------------------

func _test_hud() -> void:
	print("HUD:")
	await _open()
	await make_active(bahlan)
	park(bahlan, 20)
	park(gvozdev, 3)
	await frames(5)
	check(hud.morale_moods() == ["grin", "grin"], "у обоих улыбка до ушей")
	morale.damage(bahlan, 40.0, "test")
	await frames(2)
	check(hud.morale_moods()[0] == "smile", "60 — улыбка")
	await secs(0.6)
	morale.damage(bahlan, 20.0, "test")
	await frames(2)
	check(hud.morale_moods()[0] == "worried", "40 — тревога")
	await secs(0.6)
	morale.damage(bahlan, 25.0, "test")
	await frames(2)
	check(hud.morale_moods()[0] == "cry", "15 — плачет")
	await secs(2.0)
	check(hud.puddle_level() > 0.3, "под шкалой растёт лужица (%.2f)" % hud.puddle_level())
	morale.fire_hero(bahlan)
	await frames(2)
	check(hud.morale_moods()[0] == "fired", "уволен — лицо с крестиками")
	var texts := []
	for n in hud.get_children():
		if n is Label and n.visible and n.text != "" and n != hud._hint:
			texts.append(n.text)
	check(texts.is_empty(), "мораль показана без слов (только значки)")
	await secs(3.5)
	check(hud.morale_moods()[0] == "grin", "после приёма на работу — снова улыбка")
	await _close()
