## Автотест этапа 8: запускается без окна.
##   godot --headless --path . res://tests/test_stage8.tscn
## Проверяет бочки и цепные реакции в комнате «Склад "Не взрывать"»:
## бочки, ящик и газ расставлены по уровню; герой толкает бочку, просто идя в неё;
## бочка пугается горящего фитиля и отпрыгивает; кирка поджигает бочку, и та бежит
## к герою; искра кирки по камню поджигает газ, газ горит по клеткам по очереди
## (0,15 с на звено) и поджигает бочку — цепочка из 5 даёт конфетти и фанфары;
## большая цепочка «шашка → 6 бочек → ящик» идёт слева направо через 0,15 с,
## на пике замедляет время на 0,1 с (и возвращает), трясёт камеру, пробивает
## стену к выходу, не тормозит игру; короткая цепочка бонуса не даёт; рухнувший
## блок поджигает бочку; перезапуск посреди замедления не ломает время.
## Код выхода 0 — всё хорошо, 1 — есть ошибки.
extends Node

const T := Palette.TILE
const ROOM := "res://levels/test_r05.tmj"
const FLOOR_Y := 9 * T   # пол склада — ряд 9

var MainScript := load("res://scripts/Main.gd")
var failures := 0
var main: Node
var level: LevelLoader
var bahlan: Demolisher
var gvozdev: Builder
var party: Party
var gags: GagSystem
var explosions: ExplosionSystem
var explosives: Explosives
var chain_fx: ChainReaction
var stability: StabilitySystem
var camera: SharedCamera
## Звенья цепочек: [{id, count, at, peak, frame}].
var links: Array = []
var _frame := 0

func _ready() -> void:
	_reset_statics()
	await _open(ROOM)
	await _test_room()
	await _test_push()
	await _test_scared()
	await _test_pick_lights_barrel()
	await _test_gas()
	await _test_big_chain()
	await _test_short_chain()
	await _test_crash_ignites()
	await _test_restart_in_slowmo()
	await _close()
	await _test_rooms_still_load()
	print("")
	if failures == 0:
		print("ЭТАП 8: ВСЕ ПРОВЕРКИ ПРОЙДЕНЫ")
	else:
		print("ЭТАП 8: ОШИБОК: %d" % failures)
	get_tree().quit(1 if failures > 0 else 0)

# --- Помощники -------------------------------------------------------------------

func _reset_statics() -> void:
	MainScript.carry_stock = {}
	MainScript.restarting = false
	MainScript.entry_path = ""
	MainScript.entry_stock = {}
	MainScript.room_override = ""

func _open(path: String) -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.get_node("Level").level_path = path
	add_child(main)
	level = main.get_node("Level")
	bahlan = main.get_node("Bahlan")
	gvozdev = main.get_node("Gvozdev")
	party = main.get_node("Party")
	gags = main.get_node("Gags")
	explosions = main.get_node("Explosions")
	explosives = main.get_node("Explosives")
	chain_fx = main.get_node("ChainFx")
	stability = main.get_node("Stability")
	camera = main.get_node("Camera")
	for g in gags.gags:
		g.erase("chance")
	links.clear()
	explosions.chain_link.connect(func(id, count, at, peak):
		links.append({"id": id, "count": count, "at": at, "peak": peak, "frame": _frame}))
	await frames(30)

func _close() -> void:
	release_all()
	main.queue_free()
	await frames(3)

func _physics_process(_delta: float) -> void:
	_frame += 1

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

## Одиночная игра, Бахлан активный, напарник «стоит».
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
	gags._cooldown.clear()
	gags._hero_free.clear()
	gags._big_until = 0.0
	for h in [bahlan, gvozdev]:
		h.get_node("Acts").stop()

func played_since(id: String, from: int) -> bool:
	for i in range(from, gags.history.size()):
		if gags.history[i].id == id:
			return true
	return false

## Бочка или ящик, стоящие ближе всего к столбцу x (в тайлах).
func body_at(x: float, kind: String = "") -> ExplosiveBody:
	for b in explosives.alive_bodies(kind):
		if absf(b.global_position.x - (x + 0.5) * T) < T * 0.6:
			return b
	return null

## Звенья цепочки id по порядку.
func chain_links(id: int) -> Array:
	return links.filter(func(l): return l.id == id)

# --- 1. Комната ------------------------------------------------------------------

func _test_room() -> void:
	print("Комната «Склад \"Не взрывать\"»:")
	check(MainScript.ROOMS.has(ROOM), "склад есть среди комнат (F4)")
	check(explosives.alive_bodies("barrel").size() == 8 and explosives.alive_bodies("crate").size() == 1
		and explosives.alive_gas().size() == 4, "8 бочек, ящик с динамитом и 4 клетки газа (%d, %d, %d)"
		% [explosives.alive_bodies("barrel").size(), explosives.alive_bodies("crate").size(), explosives.alive_gas().size()])
	var standing := true
	for b in explosives.alive_bodies():
		standing = standing and absf(b.global_position.y + b.size.y / 2.0 - FLOOR_Y) < 3.0
	check(standing, "бочки и ящик стоят на полу")
	check(gags.validate().is_empty(), "data/gags.json без ошибок (%d записей)" % gags.gags.size())
	check(level.meta.get("required_budget", {}).get("dynamite", 0) >= 1, "у склада есть минимум шашек и аварийный ящик")

# --- 2. Толкать бочку --------------------------------------------------------------

func _test_push() -> void:
	print("Толкнуть бочку:")
	var b := body_at(12)
	await place(10.0, 3.0)
	bahlan.facing = 1
	var x0 := b.global_position.x
	Input.action_press("p1_right")
	await secs(0.6)
	Input.action_release("p1_right")
	await frames(20)
	check(b.global_position.x - x0 > 8.0, "Бахлан идёт в бочку — бочка покатилась (%.0f px)" % (b.global_position.x - x0))
	check(not b.is_lit(), "от толчка бочка не загорается")

# --- 3. Пугливая бочка ---------------------------------------------------------------

func _test_scared() -> void:
	print("Бочка боится огня:")
	await place(48.0, 3.0)
	var b := explosives.add_body("barrel", Vector2(53.0 * T, FLOOR_Y))
	await frames(20)
	var from := gags.history.size()
	var x0 := b.global_position.x
	var d := explosions.throw_dynamite(Vector2(50.5 * T, FLOOR_Y - 8), Vector2.ZERO, bahlan)
	await frames(30)
	check(b.scares == 1, "увидела горящий фитиль — испугалась")
	check(is_instance_valid(b) and b.global_position.x - x0 > 10.0, "отпрыгнула от огня (%.0f px)" % (b.global_position.x - x0))
	check(played_since("scared_barrel_huh", from), "герой удивляется («?»)")
	await secs(2.2)
	check(not is_instance_valid(d), "шашка взорвалась")
	for x in [b]:
		if is_instance_valid(x) and not x.is_lit():
			x.queue_free()
	await frames(30)

# --- 4. Кирка поджигает бочку -----------------------------------------------------------

func _test_pick_lights_barrel() -> void:
	print("Кирка по бочке:")
	await place(52.0, 3.0)
	bahlan.facing = 1
	var b := explosives.add_body("barrel", Vector2(53.0 * T, FLOOR_Y))
	await frames(20)
	var from := gags.history.size()
	Input.action_press("p1_dig")
	await frames(14)
	Input.action_release("p1_dig")
	await frames(4)
	check(b.is_lit() and b.running, "искра — фитиль горит, у бочки выросли ножки")
	check(played_since("lit_barrel_oops", from), "Бахлан понял, что натворил («!», череп)")
	# Бахлан отходит — бочка бежит за ним.
	Input.action_press("p1_left")
	await secs(0.5)
	Input.action_release("p1_left")
	var gap0: float = absf(b.global_position.x - bahlan.global_position.x)
	var x0 := b.global_position.x
	await secs(0.8)
	check(is_instance_valid(b) and b.global_position.x < x0 - 20.0, "бочка бежит к герою (%.0f px)" % (x0 - b.global_position.x))
	check(is_instance_valid(b) and absf(b.global_position.x - bahlan.global_position.x) < gap0, "и догоняет его")
	await secs(1.6)
	check(not is_instance_valid(b), "через 2,5 с взорвалась")
	await frames(30)

# --- 5. Газ ----------------------------------------------------------------------------

func _test_gas() -> void:
	print("Газовый карман:")
	await place(19.5, 3.0)
	bahlan.facing = 1
	var gas := explosives.alive_gas()
	gas.sort_custom(func(a, b): return a.global_position.x < b.global_position.x)
	var barrel := body_at(24, "barrel")
	check(barrel != null, "у края ямы с газом стоит бочка")
	var from := gags.history.size()
	var n0 := links.size()
	var bonus0 := chain_fx.bonuses
	Input.action_press("p1_down")
	Input.action_press("p1_dig")
	await frames(10)
	Input.action_release("p1_dig")
	Input.action_release("p1_down")
	check(gas[0].is_lit(), "искра кирки по камню подожгла газ")
	await secs(1.5)
	var ln: Array = links.slice(n0)
	check(ln.size() == 5, "газ сгорел по клеткам и поджёг бочку: 5 звеньев (%d)" % ln.size())
	if ln.size() == 5:
		var same := true
		var order := true
		var gaps := true
		var gl := []
		for i in range(1, ln.size()):
			gl.append(ln[i].frame - ln[i - 1].frame)
			same = same and ln[i].id == ln[0].id
			order = order and ln[i].at.x > ln[i - 1].at.x
			var g: int = ln[i].frame - ln[i - 1].frame
			gaps = gaps and g >= 8 and g <= 11
		check(same and ln[-1].count == 5 and ln[-1].peak, "одна цепочка, пятое звено — пик")
		check(order, "горит слева направо, как бикфордов шнур")
		check(gaps, "по 0,15 с на звено — видно глазом (кадров: %s)" % str(gl))
	check(chain_fx.bonuses == bonus0 + 1, "цепочка из 5 — бонус: конфетти и фанфары")
	check(played_since("chain_bonus_proud", from), "Бахлан гордится цепочкой")
	check(played_since("lit_gas_cover", from), "Бахлан прикрыл голову, когда вспыхнул газ")
	check(Engine.time_scale == 1.0, "после замедления время снова идёт нормально")
	await frames(30)

# --- 6. Большая цепочка ---------------------------------------------------------------------

func _test_big_chain() -> void:
	print("Большая цепочка: шашка → 6 бочек → ящик → стена:")
	await place(5.0, 3.0)
	for c in [Vector2i(45, 7), Vector2i(45, 8), Vector2i(46, 7), Vector2i(46, 8)]:
		check(level.is_solid(c), "до взрыва стена к выходу цела %s" % c) if c == Vector2i(45, 7) else null
	var n0 := links.size()
	var bonus0 := chain_fx.bonuses
	var slow0 := chain_fx.slowmos
	var min_scale := 1.0
	var max_shake := 0.0
	var d := explosions.throw_dynamite(Vector2(30.0 * T, FLOOR_Y - 8), Vector2.ZERO, bahlan)
	d.fuse_left = 0.05
	var t0 := Time.get_ticks_usec()
	var nframes := 0
	var slow_frames := 0
	for i in 120:
		await get_tree().physics_frame
		nframes += 1
		min_scale = minf(min_scale, Engine.time_scale)
		max_shake = maxf(max_shake, camera._shake)
		if chain_fx.is_slow():
			slow_frames += 1
	var ms := (Time.get_ticks_usec() - t0) / 1000.0 / nframes
	var ln: Array = links.slice(n0)
	var ids := {}
	for l in ln:
		ids[l.id] = true
	check(ln.size() == 8 and ids.size() == 1, "шашка, 6 бочек и ящик — одна цепочка из 8 звеньев (%d звеньев, цепочек %d)" % [ln.size(), ids.size()])
	if ln.size() == 8:
		var order := true
		var gaps := true
		var gl := []
		for i in range(1, ln.size()):
			gl.append(ln[i].frame - ln[i - 1].frame)
			order = order and ln[i].at.x > ln[i - 1].at.x - 4.0
			var g: int = ln[i].frame - ln[i - 1].frame
			gaps = gaps and g >= 8 and g <= 11
		check(order, "взрывы идут по ряду слева направо")
		check(gaps, "между звеньями 0,15 с (кадров: %s)" % str(gl))
		if not gaps:
			print(ln.map(func(l): return "%.1f,%.1f" % [l.at.x / T, l.at.y / T]))
		var peaks := ln.filter(func(l): return l.peak)
		check(peaks.size() == 1 and ln[-1].peak, "пик — последний взрыв (ящик)")
	check(chain_fx.slowmos == slow0 + 1 and min_scale <= ChainReaction.SLOW_SCALE + 0.01,
		"на пике время замедлилось (до ×%.1f)" % min_scale)
	check(slow_frames >= 4 and slow_frames <= 8, "замедление короткое: 0,1 с (%d кадр. по 1/60 с)" % slow_frames)
	check(Engine.time_scale == 1.0, "и вернулось")
	check(max_shake >= 6.0, "камера трясётся (%.1f px)" % max_shake)
	check(chain_fx.bonuses == bonus0 + 1 and chain_fx.best >= 8, "конфетти и фанфары за цепочку от 5")
	var hole := true
	for c in [Vector2i(45, 7), Vector2i(45, 8), Vector2i(46, 7), Vector2i(46, 8)]:
		hole = hole and not level.is_solid(c)
	check(hole, "ящик пробил стену к выходу")
	print("        (цепочка из 8: %.1f мс на кадр, норма для 50 FPS — до 20)" % ms)
	check(ms < 20.0, "цепочка не тормозит игру")
	check(explosives.alive_bodies("crate").is_empty() and body_at(31) == null, "ряд бочек и ящик взорвались")
	# Дойти до выхода.
	await secs(1.0)
	bahlan.teleport(Vector2(42.0 * T, level.get_spawn("@").y))
	var floor_y := _floor_under(42)
	bahlan.teleport(Vector2(42.5 * T, floor_y))
	await frames(10)
	Input.action_press("p1_right")
	for i in 16:
		Input.action_press("p1_jump")
		await frames(8)
		Input.action_release("p1_jump")
		await frames(12)
	Input.action_release("p1_right")
	check(bahlan.global_position.x > 50.0 * T, "через пролом можно пройти к выходу (x = %.1f тайла)" % (bahlan.global_position.x / T))

func _floor_under(col: int) -> float:
	for y in range(2, level.size_tiles.y):
		if level.is_solid(Vector2i(col, y)):
			return float(y * T)
	return FLOOR_Y

# --- 7. Короткая цепочка ------------------------------------------------------------------

func _test_short_chain() -> void:
	print("Короткая цепочка — без бонуса:")
	await place(5.0, 3.0)
	var bonus0 := chain_fx.bonuses
	var slow0 := chain_fx.slowmos
	var n0 := links.size()
	var a := explosions.throw_dynamite(Vector2(55.0 * T, FLOOR_Y - 8), Vector2.ZERO)
	var b := explosions.throw_dynamite(Vector2(56.5 * T, FLOOR_Y - 8), Vector2.ZERO)
	a.fuse_left = 0.05
	await frames(40)
	var ln: Array = links.slice(n0)
	check(ln.size() == 2 and ln[1].count == 2 and ln[1].peak, "две шашки — цепочка из 2")
	check(chain_fx.bonuses == bonus0 and chain_fx.slowmos == slow0, "без замедления и конфетти (они от 3 и от 5 звеньев)")
	check(not is_instance_valid(b), "вторая шашка взорвалась")

# --- 8. Обвал поджигает бочку --------------------------------------------------------------

func _test_crash_ignites() -> void:
	print("Рухнувший блок падает на бочку:")
	await place(5.0, 3.0)
	var b := explosives.add_body("barrel", Vector2(56.0 * T, _floor_under(55)))
	await frames(20)
	var cell := level.world_to_cell(b.global_position)
	stability.landed.emit(cell, "stone")
	await frames(2)
	check(b.is_lit(), "блок упал на бочку — она загорелась")
	await frames(20)
	check(not is_instance_valid(b), "и взорвалась")

# --- 9. Перезапуск посреди замедления ---------------------------------------------------------

func _test_restart_in_slowmo() -> void:
	print("Перезапуск посреди замедления:")
	chain_fx.on_link(999, 3, Vector2(10 * T, 5 * T), true)
	check(Engine.time_scale < 1.0, "замедление включилось")
	main.queue_free()
	await frames(2)
	check(Engine.time_scale == 1.0, "комнату закрыли — время идёт нормально")
	_reset_statics()
	await _open(ROOM)

# --- 10. Комнаты ----------------------------------------------------------------------------------

func _test_rooms_still_load() -> void:
	print("Комнаты:")
	for path in MainScript.ROOMS:
		_reset_statics()
		await _open(path)
		var n := explosives.alive_bodies().size() + explosives.alive_gas().size()
		check(path != ROOM or n == 13, "%s загружается (взрывчатки: %d)" % [path.get_file(), n])
		await _close()
