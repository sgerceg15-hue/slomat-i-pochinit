## Автотест этапа 2: запускается без окна.
##   godot --headless --path . res://tests/test_stage2.tscn
## Проверяет второго героя, переключение Tab/Y, напарника-«хвост» (следует,
## перепрыгивает ступеньку, ждёт по команде, телепортируется, если застрял),
## кооператив (две раскладки, геймпады), резинку и общую камеру.
## Код выхода 0 — всё хорошо, 1 — есть ошибки.
extends Node

const T := Palette.TILE
const W := 80                 # ширина тестовой комнаты в тайлах
const FLOOR_ROW := 12         # верх пола — ряд 12
const FLOOR_Y := FLOOR_ROW * T
const STEP_X := 34            # ступенька высотой 2 тайла (x 34–36)
const WALL_X := 52            # стена высотой 7 тайлов (не перепрыгнуть)

var failures := 0
var main: Node
var party: Party
var bahlan: Player
var gvozdev: Player
var camera: SharedCamera
var teleports := 0

func _ready() -> void:
	_write_level()
	main = load("res://scenes/main.tscn").instantiate()
	main.get_node("Level").level_path = "user://test_stage2.txt"
	add_child(main)
	party = main.get_node("Party")
	bahlan = main.get_node("Bahlan")
	gvozdev = main.get_node("Gvozdev")
	camera = main.get_node("Camera")
	party.companion_teleported.connect(func(_h): teleports += 1)
	await frames(30)

	await _test_setup()
	await _test_builder_params()
	await _test_switch()
	await _test_follow_flat()
	await _test_follow_step()
	await _test_stay()
	await _test_stuck_teleport()
	await _test_fall_out()
	await _test_coop_join()
	await _test_gamepads()
	await _test_rubber_band()
	await _test_coop_leave()
	await _test_pad2_join()
	print("")
	if failures == 0:
		print("ЭТАП 2: ВСЕ ПРОВЕРКИ ПРОЙДЕНЫ")
	else:
		print("ЭТАП 2: ОШИБОК: %d" % failures)
	get_tree().quit(1 if failures > 0 else 0)

# --- Помощники ----------------------------------------------------------------

## Комната: ровный пол, ступенька в 2 тайла и высокая стена.
func _write_level() -> void:
	var rows: Array[String] = []
	for y in FLOOR_ROW + 2:
		var line := ""
		for x in W:
			var ch := "."
			if x == 0 or x == W - 1 or y == FLOOR_ROW + 1:
				ch = "X"
			elif y == FLOOR_ROW:
				ch = "d"
			elif x >= STEP_X and x <= STEP_X + 2 and y >= FLOOR_ROW - 2:
				ch = "#"
			elif x == WALL_X and y >= FLOOR_ROW - 7:
				ch = "X"
			elif y == FLOOR_ROW - 1 and x == 5:
				ch = "@"
			elif y == FLOOR_ROW - 1 and x == 3:
				ch = "&"
			line += ch
		rows.append(line)
	var f := FileAccess.open("user://test_stage2.txt", FileAccess.WRITE)
	f.store_string("\n".join(rows))
	f.close()

func check(ok: bool, what: String) -> void:
	print(("  OK    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1

func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func release_all() -> void:
	for a in InputMap.get_actions():
		if not String(a).begins_with("ui_"):
			Input.action_release(a)

func tap(action: String) -> void:
	Input.action_press(action)
	await frames(2)
	Input.action_release(action)
	await frames(2)

func tiles_apart() -> float:
	return bahlan.global_position.distance_to(gvozdev.global_position) / T

func feet(tx: float) -> Vector2:
	return Vector2(tx * T, FLOOR_Y)

## Держит кнопку n кадров.
func hold(action: String, n: int) -> void:
	Input.action_press(action)
	await frames(n)
	Input.action_release(action)

# --- Проверки ------------------------------------------------------------------

func _test_setup() -> void:
	print("Два героя:")
	check(bahlan.is_on_floor() and gvozdev.is_on_floor(), "оба стоят на полу после старта")
	check(not party.is_coop(), "по умолчанию — режим одного игрока")
	check(party.active_hero() == bahlan, "игрок управляет Бахланом")
	check(main.get_node("Hud").hint_text().contains("Tab"), "внизу подсказка режима «один игрок»")
	check(gvozdev.control == Player.Ctrl.COMPANION, "Гвоздев — напарник-«хвост»")
	var vb: HeroVisual = bahlan.get_node("Visual")
	var vg: HeroVisual = gvozdev.get_node("Visual")
	check(vg.using_art and vb.using_art, "оба героя нарисованы артом из art/pixellab")
	check(vg.placeholder_body != vb.placeholder_body and vg.placeholder_helmet_overhang > vb.placeholder_helmet_overhang,
		"силуэты различаются (цвет, огромная каска)")

func _test_builder_params() -> void:
	print("Гвоздев медленнее и прыгает ниже:")
	check(gvozdev.max_speed < bahlan.max_speed, "скорость %.0f < %.0f" % [gvozdev.max_speed, bahlan.max_speed])
	party.switch_hero()
	await frames(2)
	gvozdev.teleport(feet(20))
	await frames(10)
	var y0 := gvozdev.global_position.y
	var top := y0
	Input.action_press("p1_jump")
	for i in 60:
		await frames(1)
		top = minf(top, gvozdev.global_position.y)
	release_all()
	var h := (y0 - top) / T
	check(h > 2.2 and h < 3.1, "прыжок Гвоздева %.1f тайла (Бахлан — %.1f)" % [h, bahlan.jump_height_tiles])
	party.switch_hero()
	await frames(2)

func _test_switch() -> void:
	print("Переключение героя (Tab / Y):")
	bahlan.teleport(feet(10))
	gvozdev.teleport(feet(7))
	await frames(10)
	await tap("switch_hero")
	check(party.active_hero() == gvozdev, "Tab: теперь игрок управляет Гвоздевым")
	check(bahlan.control == Player.Ctrl.COMPANION, "Бахлан стал напарником")
	var gx := gvozdev.global_position.x
	await hold("p1_right", 20)
	check(gvozdev.global_position.x - gx > 40.0, "кнопки игрока 1 двигают Гвоздева (+%.0f px)" % (gvozdev.global_position.x - gx))
	await frames(40)
	var c := camera.get_screen_center_position()
	check(absf(c.x - gvozdev.global_position.x) < 120.0, "камера перешла на Гвоздева")
	var badge: HeroBadge = gvozdev.get_node("Badge")
	check(badge.player_color.a > 0.0 and (bahlan.get_node("Badge") as HeroBadge).player_color.a == 0.0,
		"значок игрока над активным героем")
	await tap("switch_hero")
	check(party.active_hero() == bahlan, "Tab ещё раз: снова Бахлан")
	await frames(60)

func _test_follow_flat() -> void:
	print("Напарник следует по ровному полу:")
	bahlan.teleport(feet(8))
	gvozdev.teleport(feet(6))
	party.brain.reset_trail()
	await frames(10)
	await hold("p1_right", 70)
	await frames(150)
	var d := (bahlan.global_position.x - gvozdev.global_position.x) / T
	check(d >= 1.8 and d <= 4.5, "держится позади на %.1f тайла (нужно 2–4)" % d)
	check(gvozdev.is_on_floor(), "стоит на полу")

func _test_follow_step() -> void:
	print("Напарник идёт по следу через ступеньку в 2 тайла:")
	bahlan.teleport(feet(STEP_X - 10))
	gvozdev.teleport(feet(STEP_X - 12))
	party.brain.reset_trail()
	await frames(10)
	teleports = 0
	Input.action_press("p1_right")
	var jump_at := -1
	for i in 200:
		await frames(1)
		if jump_at < 0 and bahlan.global_position.x > (STEP_X - 3) * T:
			Input.action_press("p1_jump")
			jump_at = i
		if jump_at >= 0 and i > jump_at + 5 and bahlan.velocity.y >= 0.0:
			Input.action_release("p1_jump")
		if bahlan.global_position.x > (STEP_X + 9) * T:
			break
	release_all()
	print("    Бахлан на x = %.1f тайла" % (bahlan.global_position.x / T))
	await frames(240)
	check(gvozdev.global_position.x > (STEP_X + 3) * T, "Гвоздев перебрался через ступеньку (x = %.1f тайла)" % (gvozdev.global_position.x / T))
	check(teleports == 0, "сам, без телепорта (телепортов: %d)" % teleports)
	check(tiles_apart() <= 4.5, "и догнал: %.1f тайла" % tiles_apart())

func _test_stay() -> void:
	print("«Стой здесь» / «За мной» (F / LB):")
	await tap("companion_toggle")
	check(party.staying, "напарник ждёт")
	check((gvozdev.get_node("Badge") as HeroBadge).staying, "над ним знак «стоп»")
	var gx := gvozdev.global_position.x
	await hold("p1_right", 50)
	await frames(60)
	check(absf(gvozdev.global_position.x - gx) < 4.0, "стоит на месте, пока игрок уходит")
	await tap("companion_toggle")
	await frames(180)
	check(not party.staying and tiles_apart() <= 4.5, "снова идёт за игроком (%.1f тайла)" % tiles_apart())

func _test_stuck_teleport() -> void:
	print("Застрял — телепорт через 3 секунды:")
	gvozdev.teleport(feet(WALL_X - 3))
	bahlan.teleport(feet(WALL_X - 1))
	party.brain.reset_trail()
	await frames(10)
	# Игрок за стеной в 7 тайлов: Гвоздеву её не перепрыгнуть.
	bahlan.teleport(feet(WALL_X + 6))
	await frames(5)
	await hold("p1_right", 10)
	teleports = 0
	var t := 0
	while teleports == 0 and t < 330:
		await frames(1)
		t += 1
	check(teleports == 1, "напарник телепортировался")
	check(t > 150 and t < 300, "через %.1f с (ждём около 3 с)" % (t / 60.0))
	await frames(10)
	check(gvozdev.global_position.x > WALL_X * T and tiles_apart() <= 4.0, "оказался рядом с игроком (%.1f тайла)" % tiles_apart())

func _test_fall_out() -> void:
	print("Упал за край уровня:")
	gvozdev.teleport(Vector2(30 * T, FLOOR_Y + 10 * T))
	await frames(20)
	check(tiles_apart() < 3.0, "напарника вернуло к игроку")

func _test_coop_join() -> void:
	print("Стрелки в игре одному и включение кооператива (F2):")
	bahlan.teleport(feet(20))
	gvozdev.teleport(feet(17))
	party.brain.reset_trail()
	await frames(10)
	var bx0 := bahlan.global_position.x
	await hold("p2_right", 40)
	await frames(150)
	check(not party.is_coop(), "стрелки НЕ включают кооператив случайно")
	check(bahlan.global_position.x - bx0 > 60.0, "в игре одному стрелки тоже двигают активного героя (+%.0f px)" % (bahlan.global_position.x - bx0))
	check(tiles_apart() <= 4.5 and gvozdev.global_position.x > 18 * T, "напарник после стрелок по-прежнему идёт следом (%.1f тайла)" % tiles_apart())
	bahlan.teleport(feet(20))
	gvozdev.teleport(feet(17))
	await frames(10)
	await tap("coop_toggle")
	check(party.is_coop(), "F2 включил кооператив")
	check(main.get_node("Hud").hint_text().contains("WASD"), "подсказка сменилась на «вдвоём»")
	check(gvozdev.control == Player.Ctrl.PLAYER and gvozdev.input_prefix == "p2", "Гвоздев у игрока 2 (стрелки)")
	check(bahlan.input_prefix == "p1", "Бахлан у игрока 1 (WASD)")
	await frames(40)
	var bx := bahlan.global_position.x
	var gx := gvozdev.global_position.x
	await hold("p1_right", 20)
	await frames(15)
	check(bahlan.global_position.x - bx > 40.0 and absf(gvozdev.global_position.x - gx) < 2.0, "WASD двигает только Бахлана")
	bx = bahlan.global_position.x
	await hold("p2_left", 20)
	check(gvozdev.global_position.x < gx - 30.0 and absf(bahlan.global_position.x - bx) < 6.0, "стрелки двигают только Гвоздева")
	await tap("switch_hero")
	check(party.active_hero() == bahlan, "в кооперативе Tab ничего не переключает")
	await frames(30)

func _joy(device: int, button: int, pressed: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.device = device
	e.button_index = button
	e.pressed = pressed
	Input.parse_input_event(e)

func _test_gamepads() -> void:
	print("Геймпады:")
	release_all()
	_joy(1, JOY_BUTTON_A, true)
	await frames(1)
	check(Input.is_action_pressed("p2_jump") and not Input.is_action_pressed("p1_jump"), "кнопка A второго геймпада — прыжок игрока 2")
	_joy(1, JOY_BUTTON_A, false)
	_joy(0, JOY_BUTTON_A, true)
	await frames(1)
	check(Input.is_action_pressed("p1_jump") and not Input.is_action_pressed("p2_jump"), "кнопка A первого геймпада — прыжок игрока 1")
	_joy(0, JOY_BUTTON_A, false)
	await frames(30)
	var has_y := false
	for e in InputMap.action_get_events("switch_hero"):
		if e is InputEventJoypadButton and e.button_index == JOY_BUTTON_Y:
			has_y = true
	check(has_y, "переключение героя есть на кнопке Y")

func _test_rubber_band() -> void:
	print("Резинка и общая камера:")
	bahlan.teleport(feet(30))
	gvozdev.teleport(feet(26))
	await frames(30)
	var worst := 0.0
	var all_visible := true
	Input.action_press("p1_right")
	Input.action_press("p2_left")
	for i in 300:
		await frames(1)
		var d := absf(bahlan.global_position.x - gvozdev.global_position.x)
		worst = maxf(worst, d)
		if i > 120:
			var r := camera.visible_rect()
			for h in [bahlan, gvozdev]:
				if not r.has_point(h.global_position + Vector2(0, -27)):
					all_visible = false
	release_all()
	check(worst <= party.max_separation_x + 4.0, "разойтись дальше %.0f px нельзя (было максимум %.0f)" % [party.max_separation_x, worst])
	check(worst > party.max_separation_x - 20.0, "но до предела дойти можно")
	check(camera.zoom.x < 0.9, "камера отдалилась (масштаб %.2f)" % camera.zoom.x)
	check(all_visible, "оба героя всё время в кадре")
	# Сходятся — камера приближается обратно.
	Input.action_press("p1_left")
	Input.action_press("p2_right")
	await frames(110)
	release_all()
	await frames(90)
	check(camera.zoom.x > 0.97, "сошлись — камера вернулась к обычному масштабу (%.2f)" % camera.zoom.x)

func _test_coop_leave() -> void:
	print("Выход из кооператива (F2):")
	await tap("coop_toggle")
	check(not party.is_coop(), "снова режим одного игрока")
	check(gvozdev.control == Player.Ctrl.COMPANION, "Гвоздев снова напарник")

func _test_pad2_join() -> void:
	print("Второй геймпад подключает игрока 2:")
	_joy(1, JOY_BUTTON_A, true)
	await frames(2)
	_joy(1, JOY_BUTTON_A, false)
	await frames(2)
	check(party.is_coop(), "кнопка второго геймпада включила кооператив")
	await tap("coop_toggle")
	check(not party.is_coop(), "F2 — снова одному")
