## Автотест этапа 10: запускается без окна.
##   godot --headless --path . res://tests/test_stage10.tscn
## Комнаты в Tiled, комнаты 1–2, знаки-пиктограммы, секреты и параллакс-фон.
## Проверяет: все комнаты — карты Tiled (.tmj), у каждого тайла наборов есть символ,
## и игра знает каждый символ; карта читает слои «Блоки»/«Постройки»/«Объекты»,
## прямоугольники, свойства объектов и карты, группы слоёв, встроенный набор,
## отражённые тайлы; ASCII по-прежнему читается. Порядок: игра начинается
## с комнаты 1 «Вводный инструктаж», за ней «Завал». Комната 1: ничего не рушится,
## тайник за трещиной спрятан, кирка вскрывает трещину, секрет находится (фанфары,
## HUD 1/1), спящий крот ворчит; яма и ступеньки проходятся прыжком; землю у выхода
## прокапывает кирка, знак «выход» обижается и уходит; бочка под «не взрывать» —
## знак дёргается и падает на голову; гномы «перекура» разбегаются и возвращаются.
## «Завал»: каска с плаката «охрана труда» прыгает на крепь (и пропадает с ней),
## рычаг «не вскрывать» киркой — открывает люк в тайник. Фон — 3 слоя.
## Код выхода 0 — всё хорошо, 1 — есть ошибки.
extends Node

const T := Palette.TILE
const R1 := "res://levels/z1_r01.tmj"
const R2 := "res://levels/z1_r02.tmj"

var MainScript := load("res://scripts/Main.gd")
var failures := 0
var main: Node
var level: LevelLoader
var bahlan: Demolisher
var gvozdev: Builder
var party: Party
var stock: Stock
var supports: Supports
var stability: StabilitySystem
var explosions: ExplosionSystem
var explosives: Explosives
var flow: RoomFlow
var gags: GagSystem
var props: Props
var secrets: Secrets
var background: Background
var hud: Hud
var budget: Budget
var collapsed := 0

func _ready() -> void:
	await _test_tiled_files()
	await _test_tiled_parser()
	await _test_order()
	await _test_room1_secret()
	await _test_room1_route()
	await _test_room1_barrel_and_gnomes()
	await _test_room2()
	print("")
	if failures == 0:
		print("ЭТАП 10: ВСЕ ПРОВЕРКИ ПРОЙДЕНЫ")
	else:
		print("ЭТАП 10: ОШИБОК: %d" % failures)
	get_tree().quit(1 if failures > 0 else 0)

# --- Помощники -------------------------------------------------------------------

func _reset_statics() -> void:
	MainScript.carry_stock = {}
	MainScript.restarting = false
	MainScript.entry_path = ""
	MainScript.entry_stock = {}
	MainScript.room_override = ""
	MainScript.run_stars = []

func _open(path: String) -> void:
	_reset_statics()
	main = load("res://scenes/main.tscn").instantiate()
	main.get_node("Level").level_path = path
	add_child(main)
	level = main.get_node("Level")
	bahlan = main.get_node("Bahlan")
	gvozdev = main.get_node("Gvozdev")
	party = main.get_node("Party")
	stock = main.get_node("Stock")
	supports = main.get_node("Supports")
	stability = main.get_node("Stability")
	explosions = main.get_node("Explosions")
	explosives = main.get_node("Explosives")
	flow = main.get_node("Flow")
	gags = main.get_node("Gags")
	props = main.get_node("Props")
	secrets = main.get_node("Secrets")
	background = main.get_node("Background")
	hud = main.get_node("Hud")
	budget = main.get_node("Budget")
	collapsed = 0
	stability.collapsed.connect(func(_c, _t): collapsed += 1)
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

func feet(col: float, row: int) -> Vector2:
	return Vector2((col + 0.5) * T, row * T)

## Идём в сторону dir (с киркой, если dig); упёрлись — прыгаем.
func walk(h: Player, prefix: String, dir: int, until_x: float, max_s: float, dig: bool = false) -> void:
	Input.action_press(prefix + ("_right" if dir > 0 else "_left"))
	if dig:
		Input.action_press(prefix + "_dig")
	var n := 0
	var last_x := h.global_position.x
	var still := 0
	while (h.global_position.x - until_x) * dir < 0.0 and n < int(max_s * 60) and flow.state == "play":
		await frames(1)
		n += 1
		if absf(h.global_position.x - last_x) < 0.5:
			still += 1
		else:
			still = 0
		last_x = h.global_position.x
		if still > 40:
			Input.action_press(prefix + "_jump")
			await frames(30)
			Input.action_release(prefix + "_jump")
			still = 0
	release_all()

func played(id: String) -> bool:
	for e in gags.history:
		if e.id == id:
			return true
	return false

func item(kind: String) -> Dictionary:
	for it in props.items:
		if it.kind == kind:
			return it
	return {}

# --- 1. Файлы Tiled --------------------------------------------------------------

func _test_tiled_files() -> void:
	print("Комнаты в Tiled:")
	var all_tmj := true
	for path in MainScript.ROOMS:
		all_tmj = all_tmj and String(path).ends_with(".tmj") and FileAccess.file_exists(path)
	check(all_tmj, "все %d комнат — карты Tiled (.tmj)" % MainScript.ROOMS.size())
	var known := LevelLoader.SOLID_TILES.keys()
	for ch in LevelLoader.FUTURE_SYMBOLS:
		known.append(ch)
	known.append("@")
	known.append("&")
	var seen := {}
	var no_symbol := 0
	var unknown: Array = []
	for set_name in ["blocks", "build", "objects"]:
		var d = JSON.parse_string(FileAccess.get_file_as_string("res://levels/tilesets/%s.tsj" % set_name))
		check(d is Dictionary and int(d.tilecount) == (d.tiles as Array).size() and int(d.tilewidth) == T,
			"набор «%s»: %d тайлов 32×32" % [set_name, (d.tiles as Array).size() if d is Dictionary else 0])
		for tile in d.tiles:
			var sym := ""
			for p in tile.get("properties", []):
				if p.name == "symbol":
					sym = p.value
			if sym == "":
				no_symbol += 1
			elif not known.has(sym):
				unknown.append(sym)
			seen[sym] = true
	var missing: Array = []
	for ch in known:
		if not seen.has(ch):
			missing.append(ch)
	check(no_symbol == 0 and unknown.is_empty(), "у каждого тайла есть символ, и игра его знает %s" % str(unknown))
	check(missing.is_empty(), "каждый символ игры есть в наборах Tiled %s" % str(missing))
	# Наборы с запасом: firstgid в картах через 100, чтобы наборы можно было пополнять.
	var gaps_ok := true
	for path in MainScript.ROOMS:
		var m = JSON.parse_string(FileAccess.get_file_as_string(path))
		var firsts: Array = []
		for ts in m.tilesets:
			firsts.append(int(ts.firstgid))
		gaps_ok = gaps_ok and firsts == [1, 101, 201]
	check(gaps_ok, "в картах наборы подключены с запасом (1, 101, 201)")
	check(FileAccess.file_exists("res://docs/TILED.md"), "есть инструкция docs/TILED.md")

# --- 2. Разбор карты -------------------------------------------------------------

func _test_tiled_parser() -> void:
	print("Чтение карт Tiled:")
	var lv := LevelLoader.new()
	lv.level_path = ""
	add_child(lv)
	lv.load_from_file(R1)
	check(lv.meta.get("name", "") == "Вводный инструктаж" and int(lv.meta.get("zone", 0)) == 1, "свойства карты → имя и зона комнаты")
	var need: Dictionary = lv.meta.get("required_budget", {})
	var start: Dictionary = lv.meta.get("start_resources", {})
	check(need.has("dynamite") and need.has("wood") and int(start.get("dynamite", 0)) == 2,
		"start_*/need_* → стартовый запас и минимум (%s, %s)" % [start, need])
	var s_cells: Array = lv.markers.get("S", [])
	check(s_cells.size() == 4 and s_cells.has(Vector2i(16, 6)) and s_cells.has(Vector2i(17, 7)),
		"прямоугольник «secret» закрывает 4 клетки тайника (%s)" % str(s_cells))
	var e_cell: Vector2i = lv.markers.get("e", [Vector2i(-1, -1)])[0]
	check(String(lv.object_props.get(e_cell, {}).get("dir", "")) == "right", "свойство объекта dir у знака «выход»")
	check(lv.spawns.has("@") and lv.spawns.has("&") and lv.cells.get(Vector2i(19, 6), "") == "cracked",
		"герои, блоки и трещиноватая стена на месте")
	# Самодельная карта: группа слоёв, встроенный набор, отражённый тайл, точка и прямоугольник по классу.
	var flip := 0x80000000
	var map := {
		"orientation": "orthogonal", "width": 4, "height": 3, "tilewidth": 32, "tileheight": 32,
		"properties": [{"name": "name", "type": "string", "value": "Проба"}, {"name": "need_wood", "type": "int", "value": 3},
			{"name": "earn_first", "type": "string", "value": "wood, stone"}],
		"tilesets": [{"firstgid": 1, "name": "inline", "tiles": [
			{"id": 0, "type": "bedrock", "properties": [{"name": "symbol", "type": "string", "value": "X"}]},
			{"id": 1, "type": "barrel", "properties": [{"name": "symbol", "type": "string", "value": "B"}]},
			{"id": 2, "type": "secret", "properties": [{"name": "symbol", "type": "string", "value": "S"}]}]}],
		"layers": [{"type": "group", "name": "Группа", "layers": [
			{"type": "tilelayer", "name": "Блоки", "width": 4, "height": 3, "data": [0, 0, 0, 0, 0, 0, 0, 0, 1, 1 | flip, 1, 1]},
			{"type": "objectgroup", "name": "Объекты", "objects": [
				{"id": 1, "gid": 2, "x": 32, "y": 64, "width": 32, "height": 32},
				{"id": 2, "type": "secret", "x": 64, "y": 0, "width": 64, "height": 32},
				{"id": 3, "type": "barrel", "point": true, "x": 10, "y": 40},
				{"id": 4, "type": "hero_bahlan", "x": 0, "y": 0, "width": 32, "height": 32, "properties": [{"name": "symbol", "type": "string", "value": "@"}]}]}]}],
	}
	lv.meta = {}
	var ok := lv.load_from_tiled(JSON.stringify(map), "res://levels")
	check(ok and lv.size_tiles == Vector2i(4, 3) and lv.cells.size() == 4 and lv.cells.get(Vector2i(1, 2), "") == "bedrock",
		"группа слоёв, встроенный набор, отражённый тайл")
	check(lv.markers.get("B", []) == [Vector2i(0, 1), Vector2i(1, 1)], "тайл-объект и точка по классу «barrel» (%s)" % str(lv.markers.get("B", [])))
	check(lv.markers.get("S", []) == [Vector2i(2, 0), Vector2i(3, 0)], "прямоугольник по классу «secret»")
	check(lv.spawns.has("@") and lv.meta.get("name", "") == "Проба" and float(lv.meta.required_budget.wood) == 3.0
		and lv.meta.get("earn_first", []) == ["wood", "stone"], "символ из свойства объекта; свойства карты")
	lv.load_from_text("XXXX\nX@.X\nXXXX")
	check(lv.size_tiles == Vector2i(4, 3) and lv.spawns.has("@"), "ASCII по-прежнему читается (автотесты, наброски)")
	lv.queue_free()
	await frames(2)

# --- 3. Порядок комнат -----------------------------------------------------------

func _test_order() -> void:
	print("Порядок комнат:")
	var scene_level := ""
	var st: SceneState = (load("res://scenes/main.tscn") as PackedScene).get_state()
	for i in st.get_node_count():
		if st.get_node_name(i) == "Level":
			for k in st.get_node_property_count(i):
				if st.get_node_property_name(i, k) == "level_path":
					scene_level = st.get_node_property_value(i, k)
	# Этап 11: первой открывается витрина врагов «Бухгалтерия», а сразу за ней — комната 1.
	check(scene_level == MainScript.SHOWCASE and MainScript.ROOMS[0] == MainScript.SHOWCASE and MainScript.ROOMS[1] == R1,
		"игра открывается витриной этапа 11, за ней комната 1 «Вводный инструктаж» (и так же в F4)")
	check(MainScript.ZONE1 == [R1, R2, "res://levels/z1_r03.tmj", "res://levels/z1_r04.tmj", "res://levels/z1_r05.tmj"],
		"зона 1: комната 1, потом «Завал», мост, бочки, лифт (этап 12)")
	await _open(R1)
	main._on_room_finished()
	check(MainScript.room_override == R2, "выход из комнаты 1 ведёт в «Завал»")
	await _close()

# --- 4. Комната 1: тайник ----------------------------------------------------------

func _test_room1_secret() -> void:
	print("Комната 1 «Вводный инструктаж»: тайник за трещиной:")
	await _open(R1)
	var spawn := level.get_spawn("@")
	check(flow.checkpoints.size() >= 1 and absf(flow.checkpoints[0].pos.x - spawn.x) < 5 * T, "флажок у старта")
	check((main.get_node("Crates") as SupplyCrates).crates.size() >= 1, "аварийный ящик у старта")
	check(background.layers.size() == 3 and background.kind == "upper_adits" and background.art_layers == 0,
		"параллакс-фон верхних штолен: 3 слоя (пока заглушки)")
	var scales: Array = background.layers.map(func(l): return l.scroll_scale.x)
	check(scales[0] < scales[1] and scales[1] < scales[2] and scales[2] < 1.0, "дальний слой движется медленнее ближнего (%s)" % str(scales))
	check(secrets.total() == 1 and secrets.is_hidden(0) and hud.secrets_text() == "0/1", "один тайник, он спрятан; в HUD 0/1")
	await secs(2.0)
	check(collapsed == 0 and stability.shaking.is_empty(), "сама по себе комната не рушится")
	# Бахлан на уступе бьёт киркой влево по трещине.
	await make_active(bahlan)
	bahlan.teleport(feet(21, 8))
	await frames(5)
	await walk(bahlan, "p1", -1, 16.6 * T, 8.0, true)
	check(not level.is_solid(Vector2i(19, 7)), "трещиноватая стена поддалась кирке")
	await frames(20)
	check(secrets.found_count() == 1 and hud.secrets_text() == "1/1", "секрет найден, в HUD 1/1")
	check(played("secret_found_proud"), "герой гордится, фанфары")
	await secs(0.8)
	check(secrets.secrets[0].cover < 0.05, "скала над тайником растаяла")
	# Спящий крот ворчит, если его тронуть.
	var sl := item("sleeper")
	bahlan.teleport(Vector2(sl.pos.x + 20.0, sl.pos.y))
	await frames(4)
	bahlan.teleport(Vector2(sl.pos.x + 4.0, sl.pos.y))
	await frames(10)
	check(played("sleeper_grumbles"), "спящий крот ворчит и переворачивается")
	# Гвоздев тоже вскрывает трещину (у него слабая кирка, но трещине хватает).
	level.set_block(Vector2i(19, 7), "cracked")
	await make_active(gvozdev)
	gvozdev.teleport(feet(21, 8))
	await frames(4)
	await walk(gvozdev, "p1", -1, 18.6 * T, 4.0, true)
	check(not level.is_solid(Vector2i(19, 7)), "Гвоздев тоже ломает трещину")
	await _close()

# --- 5. Комната 1: маршрут ---------------------------------------------------------

func _test_room1_route() -> void:
	print("Комната 1: ступенька, яма, земляная стенка, знак «выход», выход:")
	await _open(R1)
	await make_active(bahlan, false)
	var sign := item("exitsign")
	check(sign.state == "point" and sign.dir == 1 and sign.wall == Vector2i(38, 10), "знак «выход» показывает на земляную стенку")
	await walk(bahlan, "p1", 1, 34.0 * T, 25.0)
	check(bahlan.global_position.x >= 34.0 * T, "ступеньку и яму перепрыгнули (%.1f)" % (bahlan.global_position.x / T))
	await walk(bahlan, "p1", 1, 41.0 * T, 25.0, true)
	check(bahlan.global_position.x >= 41.0 * T, "кирка прокопала стенку")
	check(played("exit_sign_sulks") and sign.state in ["sulk", "leaving", "gone"], "знак обиделся (%s)" % sign.state)
	await secs(3.0)
	check(sign.state in ["leaving", "gone"] and sign.dir == -1, "стрелка развернулась, знак уходит на ножках")
	check(collapsed == 0 and budget.fines == 0, "без обвалов и штрафов")
	await walk(bahlan, "p1", 1, flow.exits[0].pos.x, 20.0)
	await frames(30)
	check(flow.state != "play", "дошли до выхода")
	await _close()

# --- 6. Комната 1: бочка и гномы ------------------------------------------------------

func _test_room1_barrel_and_gnomes() -> void:
	print("Комната 1: «не взрывать» и «перекур»:")
	await _open(R1)
	await make_active(bahlan)
	var nb := item("noblast")
	var smoke := item("smoke")
	check(nb.state == "hang" and smoke.state == "sit", "знак висит, гномы сидят")
	bahlan.teleport(feet(43, 11))
	await frames(5)
	# Бочку поджигаем киркой: она шипит — знак дёргается и падает на голову.
	bahlan.teleport(feet(44.2, 11))
	bahlan.facing = 1
	await frames(3)
	Input.action_press("p1_dig")
	await frames(25)
	release_all()
	await frames(20)
	check(played("noblast_barrel_hiss"), "бочка зашипела — знак «не взрывать» дёрнулся")
	await secs(1.2)
	check(nb.state in ["falling", "down"] and nb.get("bonked", false), "знак упал герою на голову (%s)" % nb.state)
	# Убегаем от бочки.
	bahlan.teleport(feet(30, 11))
	await secs(3.0)
	# Гномы: шашка рядом — разбегаются, потом возвращаются.
	explosions.throw_dynamite(feet(16, 11) + Vector2(0, -4), Vector2.ZERO, bahlan)
	await secs(2.6)
	check(smoke.state == "scatter", "гномы «перекура» разбежались от взрыва")
	await secs(7.0)
	check(smoke.state == "sit", "и вернулись допивать")
	await _close()

# --- 7. «Завал» ---------------------------------------------------------------------

func _test_room2() -> void:
	print("Комната 2 «Завал»: плакат, рычаг, тайник:")
	await _open(R2)
	await secs(2.0)
	check(collapsed == 0, "сама по себе ничего не рушится")
	check(secrets.total() == 1 and secrets.is_hidden(0), "тайник под полом спрятан")
	var sign := item("exitsign")
	check(sign.wall == Vector2i(16, 9), "знак «выход» показывает на завал")
	var poster := item("safety")
	check(poster.state == "full", "на плакате «охрана труда» крепь в каске")
	var cells := supports.prop_cells(12, 9)
	supports.add_prop(cells)
	await secs(1.2)
	check(props.hats.size() == 1 and poster.state == "empty", "каска спрыгнула с плаката на крепь")
	await secs(4.0)
	check(poster.state == "full", "на плакате выросла новая каска")
	supports.break_prop(supports.props[0])
	await frames(5)
	check(props.hats.is_empty(), "крепь сломали — каска пропала с ней")
	# Рычаг «не вскрывать»: просто пройти мимо — ничего; кирка — открывает люк.
	await make_active(bahlan)
	var lever := item("lever")
	bahlan.teleport(Vector2(lever.pos.x - 60.0, lever.pos.y))
	await walk(bahlan, "p1", 1, lever.pos.x + 40.0, 4.0)
	check(lever.state == "idle" and level.is_solid(Vector2i(26, 10)), "мимо рычага прошли — ничего не случилось")
	bahlan.teleport(Vector2(lever.pos.x - 28.0, lever.pos.y))
	bahlan.facing = 1
	await frames(3)
	await tap("p1_dig")
	await secs(0.6)
	check(lever.state == "stuck" and played("lever_stuck_pull"), "кирка по рычагу: застрял, герой дёргает")
	await secs(1.2)
	check(lever.state == "off" and not level.is_solid(Vector2i(26, 10)) and not level.is_solid(Vector2i(27, 10)),
		"рычаг оторвался — люк в полу открылся")
	await secs(0.6)
	check(secrets.secrets[0].cover < 0.05 and secrets.found_count() == 0, "тайник видно, но он ещё не найден")
	bahlan.teleport(feet(26.5, 10))
	await secs(1.5)
	check(secrets.found_count() == 1, "спрыгнули в тайник — секрет найден")
	var coins_before := budget.coins
	await walk(bahlan, "p1", 1, 28.6 * T, 3.0)
	check(budget.coins > coins_before, "монеты в тайнике собираются")
	check(collapsed == 0, "ничего не обрушилось")
	await _close()
