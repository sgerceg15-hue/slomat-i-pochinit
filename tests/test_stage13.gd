## Автотест этапа 13: запускается без окна.
##   godot --headless --path . res://tests/test_stage13.tscn
## Босс Крот-Прораб на «Проходной» (docs/GDD.md, раздел 5 «Босс»).
## Сначала — чистая логика BossLogic без сцены (на выдуманном мире): пробуждение, бланки,
## таран и стена, капкан и удар, ямы второй фазы, глыбы третьей фазы, победа.
## Потом — бой целиком в игре одним игроком с переключением героев:
##   фаза 1 — Гвоздев ставит капкан, крот попадается на таране, Бахлан бьёт киркой;
##   фаза 2 — крот роет ямы, снова капкан, взрыв по застрявшему;
##   фаза 3 — глыба над героем трясётся и падает; капкан под глыбой, шашка — глыба на крота;
##   победа — лента у выхода исчезает, выход ведёт к финальной карточке.
## Исправление «босса нельзя убить»: капкан на дне ямы (пол вырыт во второй фазе) тоже
## ловит крота, его достают киркой с края ямы; в третьей фазе шашка у застрявшего
## крота роняет глыбу прямо над ним.
extends "res://tests/TestBase.gd"

const R10 := "res://levels/z3_r10.tmj"
const RB := "res://levels/z3_boss.tmj"

func _ready() -> void:
	_test_logic_wake_and_forms()
	_test_logic_charge_and_trap()
	_test_logic_phase2_pits()
	_test_logic_phase3_boulders()
	_test_logic_trap_in_pit()
	await _test_room_and_order()
	await _test_fight()
	await _test_trap_in_pit_ingame()
	await _test_exhaustion()
	finish("13")

# --- Выдуманный мир для чистой логики ---------------------------------------------

class FakeWorld:
	var solid := {}
	var traps := {}
	var dirt := {}
	var held := {}
	func is_solid(c: Vector2i) -> bool:
		return solid.has(c) or dirt.has(c)
	func catch_boss(c: Vector2i) -> bool:
		if traps.has(c):
			traps.erase(c)
			return true
		return false
	func can_dig(c: Vector2i) -> bool:
		return dirt.has(c)
	func is_held(c: Vector2i) -> bool:
		return held.has(c)

## Арена x 0..30 клеток, пол — земля в рядах 10–11, потолок — ряд 4 (глыбы в нём).
func _world() -> FakeWorld:
	var w := FakeWorld.new()
	for x in range(-1, 32):
		w.dirt[Vector2i(x, 10)] = true
		w.dirt[Vector2i(x, 11)] = true
		w.solid[Vector2i(x, 12)] = true
		w.solid[Vector2i(x, 4)] = true
	for y in range(5, 10):
		w.solid[Vector2i(-1, y)] = true
		w.solid[Vector2i(31, y)] = true
	return w

func _boss(cfg: Dictionary = {}) -> BossLogic:
	var b := BossLogic.new().configure({"tile": 32.0, "intro": 0.5, "prowl": [1.0, 1.0], "form_every": 0.4})
	b.configure(cfg)
	b.setup(Vector2(24.5 * 32.0, 320.0), 0.0, 31.0 * 32.0)
	return b

func _types(events: Array) -> Array:
	return events.map(func(e): return e.type)

func _hero(id: int, x: float, active := true) -> Dictionary:
	return {"id": id, "pos": Vector2(x, 320.0), "vel": Vector2.ZERO, "active": active}

## Гоняем логику seconds секунд; все события подряд.
func _run(b: BossLogic, w: FakeWorld, heroes: Array, seconds: float, stop := "") -> Array:
	var all: Array = []
	for i in int(seconds * 60.0):
		var ev := b.tick(1.0 / 60.0, w, heroes)
		all.append_array(ev)
		if stop != "" and _types(ev).has(stop):
			break
	return all

func _test_logic_wake_and_forms() -> void:
	print("Логика босса: пробуждение и бланки:")
	var w := _world()
	var b := _boss()
	var far := [_hero(0, 32.0)]
	check(_run(b, w, far, 1.0).is_empty() and b.state() == "wait", "герой у входа — крот ждёт")
	var ev := _run(b, w, [_hero(0, 5.0 * 32.0)], 0.1)
	check(_types(ev).has("wake") and b.state() == "intro", "герой зашёл на арену — рёв")
	ev = _run(b, w, [_hero(0, 5.0 * 32.0)], 0.6)
	check(b.state() == "prowl", "после рёва рыщет")
	var x0: float = b.boss.pos.x
	ev = _run(b, w, [_hero(0, 5.0 * 32.0)], 0.45)
	check(b.boss.pos.x < x0 and b.boss.dir == -1, "идёт к герою")
	check(_types(ev).has("form_throw") and not b.forms.is_empty(), "кидает бланк «оформить акт»")
	# Бланк летит к герою и попадает.
	var b2 := _boss({"form_every": 0.2, "prowl": [9.0, 9.0]})
	b2.boss.state = "prowl"
	b2.boss.prowl_for = 9.0
	ev = _run(b2, w, [_hero(0, 20.0 * 32.0)], 2.0, "form_hit")
	check(_types(ev).has("form_hit"), "бланк попал в героя")

func _test_logic_charge_and_trap() -> void:
	print("Логика босса: таран, стена, капкан, удар:")
	var w := _world()
	var b := _boss()
	b.boss.state = "prowl"
	b.boss.prowl_for = 0.2
	var hero := [_hero(0, 10.5 * 32.0)]
	var ev := _run(b, w, hero, 0.3, "windup")
	check(_types(ev).has("windup") and b.boss.dir == -1, "разбег в сторону героя")
	ev = _run(b, w, hero, 1.0, "charge")
	check(b.state() == "charge", "таран")
	ev = _run(b, w, hero, 3.0, "wall")
	check(_types(ev).has("ram") and ev[_types(ev).find("ram")].hero == 0, "сбил героя на пути")
	check(_types(ev).has("wall") and b.state() == "dizzy", "врезался в стену — трясёт головой")
	check(b.hit(1, b.boss.pos + Vector2(-30, -25), 1).size() <= 1 and b.boss.hp == 3, "оглушённого киркой не взять")
	ev = _run(b, w, hero, 2.0)
	check(b.state() == "prowl", "очнулся — снова рыщет")
	# Капкан на пути тарана.
	var b2 := _boss()
	b2.boss.state = "windup"
	b2.boss.dir = -1
	w.traps[Vector2i(18, 9)] = true
	ev = _run(b2, w, [_hero(0, 5.0 * 32.0)], 3.0, "caught")
	check(_types(ev).has("caught") and b2.state() == "trapped" and is_equal_approx(b2.boss.pos.x, 18.5 * 32.0),
		"наступил на капкан — застрял")
	check(b2.is_vulnerable(), "уязвим")
	# Рыщет — капканы переступает.
	var b4 := _boss()
	b4.boss.state = "prowl"
	b4.boss.prowl_for = 9.0
	var w4 := _world()
	w4.traps[Vector2i(20, 9)] = true
	ev = _run(b4, w4, [_hero(0, 5.0 * 32.0)], 3.0)
	check(not _types(ev).has("caught") and b4.boss.pos.x < 19.0 * 32.0 and w4.traps.has(Vector2i(20, 9)),
		"когда просто рыщет — капкан переступает (ловит только таран)")
	var c: Vector2 = b2.boss.pos + Vector2(0, -25)
	check(b2.hit(1, c + Vector2(-80, 0), 1).is_empty(), "издалека киркой не достать")
	check(_types(b2.hit(1, c + Vector2(-30, 0), -1)).is_empty(), "спиной к кроту — мимо")
	ev = b2.hit(1, c + Vector2(-30, 0), 1)
	check(_types(ev) == ["hit", "spill"] and ev[0].by == 1 and b2.boss.hp == 2, "удар киркой — попадание, бланки сыплются")
	ev = _run(b2, w, [_hero(0, 5.0 * 32.0)], 2.0, "phase")
	check(_types(ev).has("phase") and b2.phase() == 2, "после «ой» — фаза 2")
	# Не ударили — вырвался.
	var b3 := _boss({"trap_time": 1.0})
	b3.boss.state = "trapped"
	ev = _run(b3, w, [_hero(0, 5.0 * 32.0)], 1.2)
	check(_types(ev).has("escape") and b3.state() == "prowl" and b3.boss.hp == 3, "не ударили — через trap_time вырвался")

func _test_logic_phase2_pits() -> void:
	print("Логика босса: фаза 2 — ямы:")
	var w := _world()
	var b := _boss()
	b.boss.phase = 2
	b.boss.state = "prowl"
	b.boss.prowl_for = 0.2
	var hero := [_hero(0, 10.5 * 32.0)]
	var ev := _run(b, w, hero, 0.5, "dig")
	check(_types(ev).has("dig"), "ныряет под пол")
	ev = _run(b, w, hero, 1.0)
	check(b.state() == "tunnel" and b.is_hidden(), "под землёй его не видно")
	ev = _run(b, w, hero, 10.0, "emerge")
	var pits := ev.filter(func(e): return e.type == "pit")
	check(pits.size() == 2, "две ямы")
	check(pits[0].cells.has(Vector2i(10, 10)) and pits[0].cells.has(Vector2i(10, 11)) and pits[0].cells.size() == 6,
		"яма под героем: 3 клетки шириной, 2 глубиной")
	check(_types(ev).has("emerge") and absf(b.boss.pos.x - 10.5 * 32.0) >= 2.0 * 32.0, "вынырнул в стороне от ямы")
	ev = _run(b, w, hero, 1.0, "windup")
	check(_types(ev).has("windup"), "и снова таран")
	# Бетон не роет.
	var w2 := _world()
	w2.dirt.clear()
	for x in range(-1, 32):
		w2.solid[Vector2i(x, 10)] = true
	check(b._dig_pit(w2, 300.0).is_empty(), "не земля — ям нет")
	# Застрявшего во второй фазе берёт и взрыв.
	b.boss.state = "trapped"
	ev = b.blast(b.boss.pos + Vector2(20, -10), 80.0)
	check(_types(ev) == ["hit", "spill"] and b.boss.hp == 2, "взрыв по застрявшему — попадание")

func _test_logic_phase3_boulders() -> void:
	print("Логика босса: фаза 3 — глыбы:")
	var w := _world()
	var b := _boss({"stomp_every": 0.3, "warn": 0.5, "regrow": 1.0, "prowl": [20.0, 20.0]})
	for x in range(1, 30, 3):
		b.add_boulder(Vector2i(x, 4))
	b.boss.phase = 3
	b.boss.hp = 1
	b.boss.state = "prowl"
	b.boss.prowl_for = 20.0
	var hero := [_hero(0, 10.5 * 32.0)]
	var ev := _run(b, w, hero, 0.4, "shake")
	var sh := ev.filter(func(e): return e.type == "shake")
	check(_types(ev).has("stomp") and sh.size() == 1 and b.boulders[sh[0].boulder].cell == Vector2i(10, 4),
		"топнул — трясётся глыба прямо над героем")
	ev = _run(b, w, hero, 2.0, "landed")
	check(_types(ev).has("fall") and _types(ev).has("crush"), "не подпёрли — глыба упала герою на голову")
	var landed: Dictionary = ev.filter(func(e): return e.type == "landed")[0]
	check(not landed.on_boss and b.boss.hp == 1, "крота не задело")
	ev = _run(b, w, [_hero(0, 4.5 * 32.0)], 1.2, "regrow")
	check(_types(ev).has("regrow") and b.boulders[sh[0].boulder].state == "idle", "глыба нарастает снова")
	# Под крепью держится; крепь убрали — падает.
	var b2 := _boss({"stomp_every": 0.3, "warn": 0.5, "prowl": [20.0, 20.0]})
	b2.add_boulder(Vector2i(10, 4))
	b2.boss.phase = 3
	b2.boss.state = "prowl"
	b2.boss.prowl_for = 20.0
	w.held[Vector2i(10, 4)] = true
	ev = _run(b2, w, hero, 1.5, "held")
	check(_types(ev).has("held") and b2.boulders[0].state == "held", "под крепью глыба держится")
	w.held.clear()
	ev = _run(b2, w, hero, 0.1)
	check(_types(ev) == ["fall"] or b2.boulders[0].state == "fall", "крепь убрали — падает")
	# Застрявший крот: киркой не взять, глыба — да.
	var b3 := _boss()
	b3.add_boulder(Vector2i(18, 4))
	b3.boss.phase = 3
	b3.boss.hp = 1
	b3.boss.state = "trapped"
	b3.boss.pos.x = 18.5 * 32.0
	var c: Vector2 = b3.boss.pos + Vector2(0, -25)
	check(_types(b3.hit(1, c + Vector2(-30, 0), 1)) == ["clang"], "в третьей фазе кирка только звякает")
	ev = b3.blast(c, 80.0)
	check(_types(ev) == ["fall", "clang"] and b3.boss.hp == 1, "взрыв по нему самому не берёт, но глыба над ним падает")
	ev = _run(b3, w, [_hero(0, 4.5 * 32.0)], 1.0, "landed")
	var l3: Dictionary = ev.filter(func(e): return e.type == "landed")[0]
	check(l3.on_boss and _types(ev).has("hit") and b3.boss.hp == 0, "глыба на крота — попадание")
	ev = _run(b3, w, [_hero(0, 4.5 * 32.0)], 2.0, "defeated")
	check(_types(ev).has("defeated") and b3.state() == "defeated", "третье попадание — победа")
	ev = _run(b3, w, [_hero(0, 4.5 * 32.0)], 1.0)
	check(b3.state() == "defeated" and not _types(ev).has("charge"), "побеждённый больше не дерётся")

func _test_logic_trap_in_pit() -> void:
	print("Логика босса: капкан на дне ямы (пол вырыт):")
	var w := _world()
	# Яма 3×2 под клетками 15..17 (пол — ряды 10–11), капкан на дне — ряд 11.
	for x in range(15, 18):
		w.dirt.erase(Vector2i(x, 10))
		w.dirt.erase(Vector2i(x, 11))
	w.traps[Vector2i(16, 11)] = true
	var b := _boss()
	b.boss.phase = 2
	b.boss.hp = 2
	b.boss.state = "charge"
	b.boss.dir = -1
	var hero := [_hero(0, 5.5 * 32.0)]
	var ev := _run(b, w, hero, 3.0, "caught")
	check(_types(ev).has("caught") and b.state() == "trapped", "таран над ямой — крот провалился в капкан на дне")
	check(is_equal_approx(b.boss.pos.x, 16.5 * 32.0) and is_equal_approx(b.boss.pos.y, 12.0 * 32.0), "сидит в яме, на капкане")
	var c: Vector2 = b.boss.pos + Vector2(0, -25)
	# Бахлан стоит на краю ямы (на полу) и бьёт вниз-вбок.
	ev = b.hit(1, Vector2(14.5 * 32.0, 320.0 - 27.0), 1)
	check(_types(ev) == ["hit", "spill"] and b.boss.hp == 1, "с края ямы киркой достать можно")
	_run(b, w, hero, 2.0, "phase")
	check(b.state() == "prowl" and is_equal_approx(b.boss.pos.y, 320.0), "после удара вылез из ямы на пол")
	# Глубже ямы не проваливается: капкан под землёй (за твёрдой клеткой) не ловит.
	var w2 := _world()
	w2.traps[Vector2i(16, 11)] = true
	var b2 := _boss()
	b2.boss.state = "charge"
	b2.boss.dir = -1
	ev = _run(b2, w2, hero, 3.0, "caught")
	check(not _types(ev).has("caught"), "капкан под целым полом не ловит")
	# Фаза 3: шашка у застрявшего крота роняет глыбу над ним, даже если потолок высоко.
	var b3 := _boss()
	b3.add_boulder(Vector2i(18, 0))   # потолок далеко: до глыбы ~300 px
	b3.boss.phase = 3
	b3.boss.hp = 1
	b3.boss.state = "trapped"
	b3.boss.pos.x = 18.5 * 32.0
	ev = b3.blast(b3.boss.pos + Vector2(10, -10), 80.0)
	check(_types(ev) == ["fall", "clang"], "фаза 3: шашка у застрявшего — глыба над ним падает")
	var w3 := _world()
	w3.solid.erase(Vector2i(18, 4))
	ev = _run(b3, w3, [_hero(0, 4.5 * 32.0)], 2.0, "landed")
	check(_types(ev).has("hit") and b3.boss.hp == 0, "глыба на крота — попадание")
	# Шашка далеко от крота глыбу над ним не роняет.
	var b4 := _boss()
	b4.add_boulder(Vector2i(18, 0))
	b4.boss.phase = 3
	b4.boss.state = "trapped"
	b4.boss.pos.x = 18.5 * 32.0
	check(not _types(b4.blast(b4.boss.pos + Vector2(200, -10), 80.0)).has("fall"), "шашка в стороне — глыба висит")

# --- В игре -------------------------------------------------------------------------------

func _test_room_and_order() -> void:
	print("Комната «Проходная» и порядок:")
	check(tile_props("objects", "*").has("description") and tile_props("objects", "0").has("description"),
		"в «Объектах» есть босс «*» и глыба «0»")
	check(MainScript.CAMPAIGN[-1] == RB and MainScript.CAMPAIGN[-2] == R10, "босс — после «Совещания», последним")
	await open_room(RB)
	check(boss.enabled and boss.logic.state() == "wait", "крот ждёт")
	check(is_equal_approx(boss.logic.x_min, 8.0 * T) and is_equal_approx(boss.logic.x_max, 44.0 * T),
		"арена — от турникета до ленты")
	check(boss.logic.boulders.size() == 18, "18 глыб в потолке, через клетку")
	check(level.block_type(Vector2i(44, 8)) == "tape", "выход закрыт лентой")
	check(offices.traps.kits.size() == 2, "две заготовки капканов у старта")
	await secs(2.0)
	check(boss.logic.state() == "wait" and budget.fines == 0, "пока герои у старта — тихо")
	await close_room()
	await open_room(R10)
	check(not boss.enabled, "в других комнатах босса нет")
	await close_room()

func _take_kit() -> void:
	gvozdev.teleport(feet(3.0, 11))
	var ok := await wait_for(func(): return not offices.traps.carried_by(1).is_empty(), 1.0)
	if not ok:
		gvozdev.teleport(feet(6.0, 11))
		ok = await wait_for(func(): return not offices.traps.carried_by(1).is_empty(), 6.0)
	check(ok, "Гвоздев взял заготовку")

func _test_fight() -> void:
	print("Бой целиком (один игрок, переключение героев):")
	await open_room(RB)
	var L: BossLogic = boss.logic
	var phases: Array = []
	boss.phase_changed.connect(func(p): phases.append(p))
	var hits: Array = []
	boss.boss_hit.connect(func(how, hp): hits.append(how))
	var won := []
	boss.defeated.connect(func(): won.append(true))
	# --- Фаза 1 ---
	await make_active(gvozdev)
	bahlan.teleport(feet(2.0, 11))
	await _take_kit()
	gvozdev.teleport(feet(20.0, 11))
	gvozdev.facing = 1
	await frames(5)
	check(offices.try_interact(gvozdev) and offices.traps.trap_at(Vector2i(21, 10)) >= 0, "капкан перед Гвоздевым")
	var awake := await wait_for(func(): return L.state() != "wait", 2.0)
	check(awake, "герой на арене — крот проснулся")
	var forms := await wait_for(func(): return not L.forms.is_empty(), 6.0)
	check(forms, "кидается бланками")
	var caught := await wait_for(func(): return L.state() == "trapped", 14.0)
	check(caught and offices.traps.holding("boss"), "фаза 1: крот попался в капкан")
	await make_active(bahlan)
	bahlan.teleport(Vector2(L.boss.pos.x - 30.0, 11.0 * T))
	bahlan.facing = 1
	await frames(3)
	await strike(bahlan)
	await frames(3)
	check(hits == ["pickaxe"] and L.boss.hp == 2, "Бахлан ударил киркой — попадание")
	check(not offices.traps.holding("boss"), "капкан разломан")
	var p2 := await wait_for(func(): return phases.has(2), 3.0)
	check(p2, "фаза 2")
	await secs(0.3)
	check(played_prefix("boss_hit_"), "Бахлан гордится (гэг)")
	# --- Фаза 2 ---
	await make_active(gvozdev)
	await _take_kit()
	gvozdev.teleport(feet(14.0, 11))
	bahlan.teleport(feet(12.0, 11))
	gvozdev.facing = 1
	await frames(5)
	check(offices.try_interact(gvozdev), "новый капкан")
	var dirt0 := _dirt_count()
	var dug := await wait_for(func(): return _dirt_count() < dirt0, 12.0)
	check(dug, "фаза 2: крот роет ямы в полу")
	caught = await wait_for(func(): return L.state() == "trapped", 14.0)
	check(caught, "вынырнул, бросился тараном — и попался (капкан стоял ещё до ям)")
	await make_active(bahlan)
	explosions.explode(L.boss.pos + Vector2(-20, -20), 2.5 * T, bahlan)
	await frames(3)
	check(hits.size() == 2 and hits[1] == "blast" and L.boss.hp == 1, "взрыв по застрявшему — попадание")
	var p3 := await wait_for(func(): return phases.has(3), 3.0)
	check(p3, "фаза 3")
	# --- Фаза 3 ---
	await make_active(gvozdev)
	gvozdev.teleport(feet(24.0, 11))
	bahlan.teleport(feet(20.0, 11))
	var shook := await wait_for(func(): return L.boulders.any(func(b): return b.state != "idle"), 10.0)
	check(shook, "фаза 3: крот топает — над героем трясётся глыба")
	await _take_kit()
	gvozdev.teleport(feet(29.0, 11))
	bahlan.teleport(feet(26.0, 11))
	gvozdev.facing = 1
	await frames(5)
	# Пол под капканом мог быть вырыт во второй фазе — тогда ставим на соседнюю клетку.
	var placed := offices.try_interact(gvozdev) and offices.traps.armed_count() >= 1
	check(placed, "капкан под глыбой")
	var tcell := Vector2i(-1, -1)
	for t in offices.traps.traps:
		if t.state == "armed":
			tcell = t.cell
	caught = await wait_for(func(): return L.state() == "trapped", 16.0)
	check(caught, "крот снова в капкане")
	var hp_before: int = L.boss.hp
	await make_active(bahlan)
	# Глыба над ним могла упасть раньше — ждём, пока над кротом есть целая (нарастает за 3 с).
	var ready := await wait_for(func(): return L.boulders.any(func(b): return b.state == "idle" and absf(b.x - L.boss.pos.x) <= T), 4.0)
	check(ready and L.state() == "trapped", "над застрявшим кротом висит глыба")
	explosions.explode(Vector2(L.boss.pos.x, 10.5 * T), 2.5 * T, bahlan)
	var down := await wait_for(func(): return not won.is_empty(), 4.0)
	check(down and hits[-1] == "boulder" and hp_before == 1, "шашка под глыбой — глыба на крота, победа")
	check(not level.is_solid(Vector2i(44, 8)) and level.block_type(Vector2i(44, 8)) == "", "лента у выхода исчезла")
	await secs(0.3)
	check(played_prefix("boss_defeated_"), "конфетти и аплодисменты (гэг)")
	bahlan.teleport(feet(47.0, 11))
	gvozdev.teleport(feet(47.0, 11))
	var out := await wait_for(func(): return flow.state != "play", 3.0)
	check(out and flow.final_card, "выход — финальная карточка игры")
	print("    (клетка капкана фазы 3: %s)" % tcell)
	await close_room()

## Как играют на самом деле: во второй фазе крот вырыл яму под Гвоздевым, капкан ставится
## на дне ямы — крот всё равно попадается, Бахлан бьёт с края. Раньше тут был тупик.
func _test_trap_in_pit_ingame() -> void:
	print("Бой: капкан в яме (раньше босса было не убить):")
	await open_room(RB)
	var L: BossLogic = boss.logic
	await make_active(gvozdev)
	bahlan.teleport(feet(2.0, 11))
	await _take_kit()
	gvozdev.teleport(feet(20.0, 11))
	var awake := await wait_for(func(): return L.state() != "wait", 3.0)
	L.boss.phase = 2
	L.boss.hp = 2
	var dug := await wait_for(func(): return not level.is_solid(Vector2i(20, 11)), 15.0)
	await secs(0.5)
	check(awake and dug and floori(gvozdev.global_position.y / T) == 12, "крот вырыл яму под Гвоздевым")
	gvozdev.facing = -1
	check(offices.try_interact(gvozdev) and offices.traps.armed_count() == 1, "капкан на дне ямы")
	var cell := Vector2i(-1, -1)
	for t in offices.traps.traps:
		if t.state == "armed":
			cell = t.cell
	var caught := await wait_for(func(): return L.state() == "trapped", 20.0)
	check(caught and cell.y == 12 and offices.traps.holding("boss"), "крот провалился в яму и попался")
	await make_active(bahlan)
	var side := -1 if level.is_solid(Vector2i(cell.x - 2, 11)) else 1
	var edge := cell.x - 2 if side == -1 else cell.x + 2
	bahlan.teleport(feet(edge + 0.5, 11))
	bahlan.facing = -side
	await frames(3)
	var hp0: int = L.boss.hp
	await strike(bahlan)
	await frames(3)
	check(L.boss.hp == hp0 - 1, "Бахлан ударил с края ямы — попадание")
	await close_room()

func _dirt_count() -> int:
	var n := 0
	for c in level.cells:
		if level.cells[c] == "dirt":
			n += 1
	return n

func _test_exhaustion() -> void:
	print("Исчерпание запаса:")
	await open_room(RB)
	stock.reset({})
	check(int(main.effective_minimum().get("dynamite", 0)) >= 2, "ящик выдаст шашки (глыба в фазе 3)")
	check(int(main.effective_minimum().get("wood", 0)) >= 4, "и дерево на мосты и крепь")
	await close_room()
