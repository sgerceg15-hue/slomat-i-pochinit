## Автотест этапа 1: запускается без окна.
##   godot --headless --path . res://tests/test_stage1.tscn
## Проверяет загрузку уровня, бег, прыжок полной и короткой высоты,
## «время койота» и буфер прыжка. Код выхода 0 — всё хорошо, 1 — есть ошибки.
extends Node

const LEVEL := """
X..............................X
X..............................X
X..............................X
X..............................X
X..............................X
X..............................X
dddddddddd.....................X
X..............................X
X..............................X
X..............................X
X..............................X
XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX
"""
const PLATFORM_EDGE_X := 320.0     # правый край верхней площадки
const PLATFORM_TOP := 192.0        # верх площадки (ряд 6)
const FLOOR_TOP := 352.0           # верх нижнего пола (ряд 11)

var failures := 0
var level: LevelLoader
var hero: Player

func _ready() -> void:
	await _test_main_scene()
	level = LevelLoader.new()
	level.level_path = ""
	add_child(level)
	level.load_from_text(LEVEL)
	hero = load("res://scenes/bahlan.tscn").instantiate()
	add_child(hero)
	await _test_run()
	await _test_full_and_short_jump()
	await _test_coyote()
	await _test_buffer()
	print("")
	if failures == 0:
		print("ЭТАП 1: ВСЕ ПРОВЕРКИ ПРОЙДЕНЫ")
	else:
		print("ЭТАП 1: ОШИБОК: %d" % failures)
	get_tree().quit(1 if failures > 0 else 0)

func check(ok: bool, what: String) -> void:
	print(("  OK    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1

func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func release_all() -> void:
	for a in ["p1_left", "p1_right", "p1_jump", "p1_down"]:
		Input.action_release(a)

## Ставит героя на пол и ждёт, пока он устоится.
func place(pos: Vector2) -> void:
	release_all()
	hero.teleport(pos)
	await frames(10)

func _test_main_scene() -> void:
	print("Главная сцена:")
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await frames(60)
	var lv: LevelLoader = main.get_node("Level")
	var b: Player = main.get_node("Bahlan")
	check(lv.cells.size() > 100, "уровень загружен (%d блоков, %s тайлов)" % [lv.cells.size(), lv.size_tiles])
	check(lv.spawns.has("@"), "есть старт «@»")
	check(b.is_on_floor(), "Бахлан стоит на полу после старта")
	var vis: HeroVisual = b.get_node("Visual")
	check(vis.using_art, "анимации Бахлана из art/pixellab подключены")
	main.queue_free()
	await frames(2)

func _test_run() -> void:
	print("Бег:")
	await place(Vector2(600, FLOOR_TOP))
	check(hero.is_on_floor(), "стоит на полу")
	var x0 := hero.global_position.x
	Input.action_press("p1_right")
	await frames(6)
	check(hero.velocity.x >= hero.max_speed * 0.9, "разгон до полной скорости за 0,1 с (%.0f)" % hero.velocity.x)
	await frames(30)
	check(hero.global_position.x - x0 > 100.0, "пробежал вправо %.0f px" % (hero.global_position.x - x0))
	check(hero.visual.current == "run", "анимация бега (%s)" % hero.visual.current)
	Input.action_release("p1_right")
	await frames(8)
	check(absf(hero.velocity.x) < 1.0, "остановка за 0,13 с")
	check(hero.visual.current == "idle", "анимация покоя (%s)" % hero.visual.current)
	Input.action_press("p1_left")
	await frames(3)
	check(hero.visual.facing == -1, "разворот влево")
	release_all()

func _jump_height(hold_frames: int) -> float:
	await place(Vector2(600, FLOOR_TOP))
	var y0 := hero.global_position.y
	var top := y0
	Input.action_press("p1_jump")
	for i in 90:
		await frames(1)
		if i == hold_frames:
			Input.action_release("p1_jump")
		top = minf(top, hero.global_position.y)
		if i > 3 and hero.is_on_floor():
			break
	release_all()
	return y0 - top

func _test_full_and_short_jump() -> void:
	print("Прыжок:")
	var expected := hero.jump_height_tiles * Palette.TILE
	var full := await _jump_height(999)
	check(absf(full - expected) < 8.0, "полный прыжок %.0f px (ждём ~%.0f)" % [full, expected])
	var short := await _jump_height(3)
	check(short < full * 0.5 and short > 10.0, "короткое нажатие — низкий прыжок %.0f px" % short)

## Сходим с края площадки и жмём прыжок через wait_frames кадров.
func _edge_jump(wait_frames: int) -> bool:
	await place(Vector2(PLATFORM_EDGE_X - 40, PLATFORM_TOP))
	Input.action_press("p1_right")
	for i in 60:
		await frames(1)
		if not hero.is_on_floor():
			break
	await frames(wait_frames)
	Input.action_press("p1_jump")
	await frames(2)
	var jumped := hero.velocity.y < 0.0
	release_all()
	await frames(40)
	return jumped

func _test_coyote() -> void:
	print("Время койота (0,1 с):")
	check(await _edge_jump(3), "прыжок через 0,05 с после схода с края срабатывает")
	check(not await _edge_jump(8), "прыжок через 0,13 с после схода уже не срабатывает")

## Роняем героя и жмём прыжок примерно за lead секунд до приземления.
func _buffered_landing(lead: float) -> bool:
	release_all()
	hero.teleport(Vector2(600, FLOOR_TOP - 4 * Palette.TILE))
	var pressed := false
	for i in 120:
		await frames(1)
		var dist := FLOOR_TOP - hero.global_position.y
		if not pressed and hero.velocity.y > 0.0 and dist / hero.velocity.y <= lead:
			Input.action_press("p1_jump")
			await frames(1)
			Input.action_release("p1_jump")
			pressed = true
		if pressed and hero.is_on_floor():
			break
	await frames(2)
	var jumped := hero.velocity.y < 0.0 or not hero.is_on_floor()
	release_all()
	await frames(60)
	return jumped

func _test_buffer() -> void:
	print("Буфер прыжка (0,1 с):")
	check(await _buffered_landing(0.06), "нажатие за 0,06 с до приземления даёт прыжок")
	check(not await _buffered_landing(0.25), "нажатие за 0,25 с до приземления игнорируется")
