## Общие помощники автотестов (этап 12б и дальше): открыть комнату, подождать кадры,
## нажать кнопку, проверить и посчитать ошибки. Тест этапа наследуется от этого
## скрипта (extends "res://tests/TestBase.gd") и пишет только сами проверки.
## Тесты старых этапов не переделывались — у них свои копии этих помощников.
extends Node

const T := Palette.TILE

var MainScript := load("res://scripts/Main.gd")
var failures := 0
var main: Node
var level: LevelLoader
var bahlan: Demolisher
var gvozdev: Builder
var party: Party
var stock: Stock
var explosions: ExplosionSystem
var stability: StabilitySystem
var supports: Supports
var flow: RoomFlow
var gags: GagSystem
var budget: Budget
var morale: Morale
var enemies: Enemies
var machines: Machines
var caves: Caves
var offices: Offices
var boss: Boss
var collapsed := 0

## Чистый лист: статические переменные Main (перенос запаса, звёзды забега...).
func reset_statics() -> void:
	MainScript.carry_stock = {}
	MainScript.restarting = false
	MainScript.entry_path = ""
	MainScript.entry_stock = {}
	MainScript.room_override = ""
	MainScript.run_stars = []

## Открыть комнату path в главной сцене игры (внутри теста).
func open_room(path: String) -> void:
	reset_statics()
	main = load("res://scenes/main.tscn").instantiate()
	main.get_node("Level").level_path = path
	add_child(main)
	level = main.get_node("Level")
	bahlan = main.get_node("Bahlan")
	gvozdev = main.get_node("Gvozdev")
	party = main.get_node("Party")
	stock = main.get_node("Stock")
	explosions = main.get_node("Explosions")
	stability = main.get_node("Stability")
	supports = main.get_node("Supports")
	flow = main.get_node("Flow")
	gags = main.get_node("Gags")
	budget = main.get_node("Budget")
	morale = main.get_node("Morale")
	enemies = main.get_node("Enemies")
	machines = main.get_node("Machines")
	caves = main.get_node("Caves")
	offices = main.get_node("Offices")
	boss = main.get_node("Boss")
	collapsed = 0
	stability.collapsed.connect(func(_c, _t): collapsed += 1)
	after_open()
	await frames(5)

## Наследник может подписаться на сигналы новой комнаты здесь.
func after_open() -> void:
	pass

func close_room() -> void:
	release_all()
	Engine.time_scale = 1.0
	main.queue_free()
	await frames(3)

func check(ok: bool, what: String) -> void:
	print(("  OK    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1

## Итог теста и выход (код 0 — всё хорошо, 1 — есть ошибки).
func finish(stage: String) -> void:
	print("")
	if failures == 0:
		print("ЭТАП %s: ВСЕ ПРОВЕРКИ ПРОЙДЕНЫ" % stage)
	else:
		print("ЭТАП %s: ОШИБОК: %d" % [stage, failures])
	get_tree().quit(1 if failures > 0 else 0)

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

## Точка у ног героя, стоящего в клетке (col, row - 1) на полу ряда row.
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

## Удар киркой героем h прямо сейчас (без ожидания взмаха). down — с «вниз».
func strike(h: Miner, down: bool = false) -> void:
	var act := h.input_prefix + "_down"
	if down:
		Input.action_press(act)
	await frames(1)
	h.strike()
	if down:
		Input.action_release(act)
	await frames(1)
