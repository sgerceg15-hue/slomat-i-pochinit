## Автотест этапа 4: запускается без окна.
##   godot --headless --path . res://tests/test_stage4.tscn
## Проверяет блоки (прочность, типы), кирку (вперёд, вверх, вниз), динамит
## (дуга, фитиль 2 с, цепочка), взрыв (разрушение по прочности, толчок),
## обломки (лимит 150, «запекание», падение россыпи) и комнату «Завал»:
## туннель прорывается киркой, каменная стена берётся двумя взрывами.
## Код выхода 0 — всё хорошо, 1 — есть ошибки.
extends Node

const T := Palette.TILE
const FLOOR_ROW := 12
const FLOOR_Y := FLOOR_ROW * T

var failures := 0
var main: Node
var level: LevelLoader
var bahlan: Demolisher
var gvozdev: Player
var party: Party
var explosions: ExplosionSystem
var debris: DebrisSystem
var blasts: Array = []   # [кадр, точка] каждого взрыва
var frame_no := 0

func _physics_process(_d: float) -> void:
	frame_no += 1

func _ready() -> void:
	_write_level()
	await _open("user://test_stage4.txt")
	await _test_block_types()
	await _test_pickaxe_front()
	await _test_pickaxe_stone_and_bedrock()
	await _test_pickaxe_down_and_up()
	await _test_builder_has_no_pickaxe()
	await _test_throw_arc_and_fuse()
	await _test_explosion_damage()
	await _test_knockback()
	await _test_chain()
	await _test_debris_limit()
	await _test_rubble_falls()
	await _test_debris_settles()
	await _close()
	await _open("res://levels/test_r01.tmj")
	await _test_room_tunnel()
	await _test_room_wall()
	await _close()
	print("")
	if failures == 0:
		print("ЭТАП 4: ВСЕ ПРОВЕРКИ ПРОЙДЕНЫ")
	else:
		print("ЭТАП 4: ОШИБОК: %d" % failures)
	get_tree().quit(1 if failures > 0 else 0)

# --- Помощники ----------------------------------------------------------------

## Пол из земли (ряд 12) на коренной породе; отдельные блоки для проверок.
func _write_level() -> void:
	var W := 70
	var rows: Array[String] = []
	for y in FLOOR_ROW + 2:
		var line := ""
		for x in W:
			var ch := "."
			if x == 0 or x == W - 1 or y == FLOOR_ROW + 1:
				ch = "X"
			elif y == FLOOR_ROW:
				ch = "d"
			elif x == 10 and y >= 10:
				ch = "d"          # стенка из земли в 2 блока
			elif x == 14 and y == 11:
				ch = "#"          # камень
			elif x == 18 and y == 11:
				ch = "X"          # коренная порода
			elif x == 22 and y == 8:
				ch = "w"          # дерево над головой
			elif y == 11 and x == 5:
				ch = "@"
			elif y == 11 and x == 2:
				ch = "&"
			line += ch
		rows.append(line)
	var f := FileAccess.open("user://test_stage4.txt", FileAccess.WRITE)
	f.store_string("\n".join(rows))
	f.close()

func _open(path: String) -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.get_node("Level").level_path = path
	add_child(main)
	# Этап 6: в искусственной комнате блоки висят в воздухе нарочно —
	# устойчивость здесь выключена (её проверяет tests/test_stage6.gd).
	if path.begins_with("user://"):
		main.get_node("Stability").enabled = false
	level = main.get_node("Level")
	bahlan = main.get_node("Bahlan")
	gvozdev = main.get_node("Gvozdev")
	party = main.get_node("Party")
	explosions = main.get_node("Explosions")
	debris = main.get_node("Debris")
	blasts.clear()
	explosions.exploded.connect(func(at, _r): blasts.append([frame_no, at]))
	await frames(20)

func _close() -> void:
	release_all()
	main.queue_free()
	await frames(3)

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

func hold(action: String, n: int) -> void:
	Input.action_press(action)
	await frames(n)
	Input.action_release(action)

## Ставит Бахлана ногами в клетку tx (по центру) на пол и поворачивает.
func place(tx: float, facing: int = 1, row_floor: int = FLOOR_ROW) -> void:
	release_all()
	bahlan.teleport(Vector2((tx + 0.5) * T, row_floor * T))
	bahlan.facing = facing
	await frames(6)

func cell_center(x: int, y: int) -> Vector2:
	return level.cell_center(Vector2i(x, y))

# --- Проверки ------------------------------------------------------------------

func _test_block_types() -> void:
	print("Блоки:")
	check(Blocks.max_hp("dirt") == 2 and Blocks.max_hp("wood") == 3 and Blocks.max_hp("stone") == 5,
		"прочность: земля 2, дерево 3, камень 5")
	check(not Blocks.is_breakable("bedrock"), "коренная порода неразрушима")
	check(Blocks.EXPLOSION_DAMAGE >= Blocks.max_hp("wood") and Blocks.EXPLOSION_DAMAGE < Blocks.max_hp("stone")
		and Blocks.EXPLOSION_DAMAGE * 2 >= Blocks.max_hp("stone"),
		"взрыв ломает землю и дерево, камень выдерживает ровно один взрыв")
	for t in ["dirt", "wood", "stone", "bedrock"]:
		check(Blocks.def(t).has("weight"), "у «%s» есть вес" % t)
	check(level.block_type(Vector2i(14, 11)) == "stone" and level.block_type(Vector2i(22, 8)) == "wood",
		"загрузчик ставит типы блоков по символам")
	check(BlockFx.crack_stage(5, 5) == 0 and BlockFx.crack_stage(4, 5) == 1 and BlockFx.crack_stage(1, 5) == 3,
		"трещины: 3 стадии по прочности")

func _test_pickaxe_front() -> void:
	print("Кирка вперёд:")
	await place(9.0, 1)
	var broken := []
	var on_break := func(c, _t, _cause, _f): broken.append(c)
	level.block_broken.connect(on_break)
	Input.action_press("p1_dig")
	await frames(10)
	check(bahlan.visual.current == "pickaxe", "анимация удара киркой (%s)" % bahlan.visual.current)
	check(level.block_hp(Vector2i(10, 11)) == 1, "первый удар: нижний блок земли треснул (hp %d)" % level.block_hp(Vector2i(10, 11)))
	await frames(30)
	check(not level.is_solid(Vector2i(10, 11)), "второй удар: нижний блок разрушен")
	await frames(40)
	check(not level.is_solid(Vector2i(10, 10)), "затем верхний блок (за 4 взмаха проход высотой 2)")
	Input.action_release("p1_dig")
	level.block_broken.disconnect(on_break)
	check(broken == [Vector2i(10, 11), Vector2i(10, 10)], "порядок: сначала нижний, потом верхний")
	check(debris.active_count() >= 4, "из блоков вылетели обломки (%d)" % debris.active_count())
	await hold("p1_right", 30)
	check(bahlan.global_position.x > 11 * T, "Бахлан прошёл через прорытый проход")

func _test_pickaxe_stone_and_bedrock() -> void:
	print("Камень и коренная порода:")
	await place(13.0, 1)
	var hits := 0
	Input.action_press("p1_dig")
	while level.is_solid(Vector2i(14, 11)) and hits < 200:
		await frames(1)
		hits += 1
	Input.action_release("p1_dig")
	check(not level.is_solid(Vector2i(14, 11)), "камень разбит киркой за %.1f с (5 ударов)" % (hits / 60.0))
	check(hits > 60, "камень крепче земли (не меньше секунды)")
	await place(17.0, 1)
	var resisted := [0]
	var on_res := func(_c, _t): resisted[0] += 1
	level.block_resisted.connect(on_res)
	await hold("p1_dig", 90)
	level.block_resisted.disconnect(on_res)
	check(level.is_solid(Vector2i(18, 11)), "коренная порода не ломается")
	check(resisted[0] >= 3, "по коренной породе — искры и «дзынь» (%d)" % resisted[0])

func _test_pickaxe_down_and_up() -> void:
	print("Кирка вниз и вверх:")
	await place(26.0, 1)
	Input.action_press("p1_down")
	await hold("p1_dig", 40)
	Input.action_release("p1_down")
	await frames(30)
	check(not level.is_solid(Vector2i(26, FLOOR_ROW)), "с «вниз» кирка бьёт под ноги")
	check(bahlan.global_position.y > FLOOR_Y + 8, "Бахлан провалился в выкопанную яму")
	check(level.is_solid(Vector2i(26, FLOOR_ROW + 1)), "коренная порода под ямой цела")
	# Дерево висит над головой (ряд 8), герой стоит на полу: голова в ряду 10, над ней 9 пусто.
	# Подставляем блок прямо над головой и бьём вверх.
	await place(22.0, 1)
	level.remove_cell(Vector2i(22, 8))
	var c := Vector2i(22, 9)
	level.cells[c] = "wood"
	level.tile_layer.set_cell(c, 0, Vector2i(2, 0))
	await frames(2)
	await hold("p1_dig", 80)
	check(not level.is_solid(c), "если впереди пусто, кирка бьёт над головой")

func _test_builder_has_no_pickaxe() -> void:
	# Этап 6: у Гвоздева теперь слабая кирка и слабый динамит (подробно — в test_stage6).
	print("Гвоздев: кирка медленная, камень не берёт:")
	await tap("switch_hero")
	check(party.active_hero() == gvozdev, "управляем Гвоздевым")
	gvozdev.teleport(Vector2(9.5 * T, FLOOR_Y))
	level.set_block(Vector2i(10, 11), "stone")
	gvozdev.facing = 1
	await frames(5)
	await hold("p1_dig", 70)
	check(level.block_hp(Vector2i(10, 11)) == 5, "камень цел — Гвоздев камень не ломает")
	await frames(40)   # последний взмах долетает уже после отпускания кнопки
	level.set_block(Vector2i(10, 11), "dirt")
	await frames(2)
	await hold("p1_dig", 40)
	check(level.block_hp(Vector2i(10, 11)) == 1, "по земле — один удар за 0,67 с, у Бахлана два (hp %d)" % level.block_hp(Vector2i(10, 11)))
	level.set_block(Vector2i(10, 11), "dirt")
	await tap("switch_hero")
	check(party.active_hero() == bahlan, "снова Бахлан")

func _test_throw_arc_and_fuse() -> void:
	print("Динамит:")
	await place(45.0, 1)
	var start_x := bahlan.global_position.x
	Input.action_press("p1_throw")
	await frames(3)
	Input.action_release("p1_throw")
	await frames(6)
	var sticks := get_tree().get_nodes_in_group("dynamite")
	check(sticks.size() == 1, "шашка брошена")
	check(bahlan.visual.current == "throw", "анимация броска (%s)" % bahlan.visual.current)
	if sticks.is_empty():
		return
	var d: Dynamite = sticks[0]
	var y0 := d.global_position.y
	var min_y := y0
	var t := 0
	var max_x := d.global_position.x
	var n0 := blasts.size()
	while is_instance_valid(d) and t < 200:
		min_y = minf(min_y, d.global_position.y)
		max_x = maxf(max_x, d.global_position.x)
		await frames(1)
		t += 1
	check(min_y < y0 - 20.0, "шашка летит дугой вверх (подъём %.0f px)" % (y0 - min_y))
	check(max_x > start_x + 2 * T, "и вперёд (%.1f тайла)" % ((max_x - start_x) / T))
	var fuse := (t + 6 - 4) / 60.0
	check(absf(fuse - 2.0) < 0.15, "фитиль горит 2 с (%.2f с)" % fuse)
	check(blasts.size() == n0 + 1, "взрыв произошёл")
	# Лимит шашек.
	await place(45.0, 1)
	for i in 5:
		await tap("p1_throw")
		await frames(8)
	check(get_tree().get_nodes_in_group("dynamite").size() == bahlan.max_sticks,
		"одновременно не больше %d шашек" % bahlan.max_sticks)
	await frames(150)
	# Под ноги с «вниз».
	await place(45.0, 1)
	Input.action_press("p1_down")
	await tap("p1_throw")
	Input.action_release("p1_down")
	await frames(30)
	var s2 := get_tree().get_nodes_in_group("dynamite")
	check(s2.size() == 1 and absf(s2[0].global_position.x - bahlan.global_position.x) < T,
		"с «вниз» шашка кладётся под ноги")
	bahlan.teleport(Vector2(30 * T, FLOOR_Y))   # уходим, пусть взрывается без нас
	await frames(130)

func _test_explosion_damage() -> void:
	print("Взрыв:")
	# Стенка 3×3: земля, дерево, камень, коренная порода по краю.
	var cells := {}
	for x in range(55, 58):
		for y in range(9, 12):
			cells[Vector2i(x, y)] = "dirt"
	cells[Vector2i(56, 10)] = "stone"
	cells[Vector2i(55, 11)] = "wood"
	cells[Vector2i(57, 9)] = "bedrock"
	var atlas := {"dirt": 0, "stone": 1, "wood": 2, "bedrock": 3}
	for c in cells:
		level.cells[c] = cells[c]
		level.tile_layer.set_cell(c, 0, Vector2i(atlas[cells[c]], 0))
	bahlan.teleport(Vector2(40 * T, FLOOR_Y))
	await frames(4)
	explosions.explode(cell_center(56, 10), 2.5 * T)
	await frames(2)
	check(not level.is_solid(Vector2i(55, 9)) and not level.is_solid(Vector2i(57, 11)), "земля в радиусе разрушена")
	check(not level.is_solid(Vector2i(55, 11)), "дерево разрушено")
	check(level.block_type(Vector2i(56, 10)) == "stone" and level.block_hp(Vector2i(56, 10)) == 1,
		"камень выдержал один взрыв (осталось hp %d)" % level.block_hp(Vector2i(56, 10)))
	check(level.block_type(Vector2i(57, 9)) == "bedrock", "коренная порода цела")
	check(level.is_solid(Vector2i(56, FLOOR_ROW + 1)), "коренная порода пола цела")
	check(not level.is_solid(Vector2i(56, FLOOR_ROW)), "земля пола под взрывом разрушена")
	check(level.is_solid(Vector2i(60, FLOOR_ROW)), "земля вне радиуса цела")
	explosions.explode(cell_center(56, 10), 2.5 * T)
	await frames(2)
	check(not level.is_solid(Vector2i(56, 10)), "второй взрыв ломает камень")
	await frames(30)

func _test_knockback() -> void:
	print("Толчок:")
	await place(34.0, 1)
	var at := bahlan.global_position + Vector2(50, -20)
	explosions.explode(at, 2.5 * T)
	await frames(1)
	check(bahlan.velocity.x < -150.0, "Бахлана отбросило от взрыва (vx %.0f)" % bahlan.velocity.x)
	check(bahlan.velocity.y < -100.0, "и подбросило вверх (vy %.0f)" % bahlan.velocity.y)
	check(bahlan.visual.current == "hurt", "анимация «ушибся» (%s)" % bahlan.visual.current)
	var x0 := bahlan.global_position.x
	await frames(30)
	check(x0 - bahlan.global_position.x > 40.0, "отлетел на %.0f px" % (x0 - bahlan.global_position.x))
	# Обломки и шашки тоже толкает.
	var d := debris.spawn("dirt", Vector2(20 * T, FLOOR_Y - 6), Vector2(8, 8), Vector2.ZERO)
	await frames(20)
	var p0 := d.global_position
	explosions.explode(p0 + Vector2(-30, 10), 2.5 * T)
	await frames(6)
	check(d.global_position.x - p0.x > 3.0 and d.linear_velocity.length() > 50.0, "обломок отбросило взрывом")
	await frames(60)

func _test_chain() -> void:
	print("Цепочка шашек:")
	bahlan.teleport(Vector2(30 * T, FLOOR_Y))
	var a := explosions.throw_dynamite(Vector2(50 * T, FLOOR_Y - 8), Vector2.ZERO)
	var b := explosions.throw_dynamite(Vector2(51.5 * T, FLOOR_Y - 8), Vector2.ZERO)
	var far := explosions.throw_dynamite(Vector2(60 * T, FLOOR_Y - 8), Vector2.ZERO)
	await frames(3)
	a.fuse_left = 0.05
	var n0 := blasts.size()
	await frames(30)
	check(blasts.size() == n0 + 2, "первая шашка подожгла соседнюю (взрывов: %d)" % (blasts.size() - n0))
	if blasts.size() >= n0 + 2:
		var gap: int = blasts[n0 + 1][0] - blasts[n0][0]
		check(gap >= 8 and gap <= 11, "с задержкой 0,15 с — цепочка видна глазом (%d кадров)" % gap)
	check(is_instance_valid(far) and far.fuse_left > 1.0, "дальняя шашка не задета")
	far.queue_free()
	await frames(5)

func _test_debris_limit() -> void:
	print("Лимит обломков:")
	var max_seen := 0
	for i in 320:
		debris.spawn("stone", Vector2(randf_range(30, 60) * T, randf_range(2, 8) * T), Vector2(8, 8), Vector2.ZERO)
		max_seen = maxi(max_seen, debris.active_count())
	await frames(2)
	check(max_seen <= debris.max_active and debris.max_active == 150, "физических обломков не больше 150 (было %d)" % max_seen)
	check(debris.rubble.size() >= 170, "лишние превратились в неподвижную россыпь (%d)" % debris.rubble.size())
	var t0 := Time.get_ticks_usec()
	await frames(60)
	var ms := (Time.get_ticks_usec() - t0) / 60000.0
	print("        (150 обломков: %.1f мс на кадр, норма до 16,7)" % ms)
	check(ms < 25.0, "150 обломков не тормозят игру")

func _test_rubble_falls() -> void:
	print("Россыпь падает, если выбить опору:")
	for d in debris.active.duplicate():
		d.queue_free()
	await frames(2)
	debris.rubble.clear()
	var c := Vector2i(64, FLOOR_ROW)
	check(level.is_solid(c), "под россыпью есть блок")
	debris.rubble.append({"pos": Vector2((c.x + 0.5) * T, c.y * T - 4), "size": Vector2(8, 8), "rot": 0.0, "type": "dirt"})
	var before := debris.active_count()
	level.damage_cell(c, 99)
	await frames(2)
	check(debris.rubble.is_empty(), "россыпь снова стала обломками")
	check(debris.active_count() > before, "и падает (%d → %d)" % [before, debris.active_count()])

func _test_debris_settles() -> void:
	print("Улёгшиеся обломки запекаются:")
	for d in debris.active.duplicate():
		d.queue_free()
	await frames(2)
	debris.rubble.clear()
	debris.spawn("dirt", Vector2(40 * T, FLOOR_Y - 20), Vector2(8, 8), Vector2.ZERO)
	await frames(int((debris.settle_time + 1.5) * 60))
	check(debris.active_count() == 0 and debris.rubble.size() == 1, "через %.0f с лежащий обломок стал россыпью" % debris.settle_time)

# --- Комната «Завал» -----------------------------------------------------------

func _test_room_tunnel() -> void:
	print("Комната «Завал»: туннель киркой:")
	check(level.meta.get("name", "") == "Завал", "загружена комната «Завал»")
	check(bahlan.is_on_floor(), "Бахлан стоит на старте")
	Input.action_press("p1_right")
	Input.action_press("p1_dig")
	var t := 0
	var max_active := 0
	while bahlan.global_position.x < 31.5 * T and t < 60 * 60:
		await frames(1)
		t += 1
		max_active = maxi(max_active, debris.active_count())
	release_all()
	check(bahlan.global_position.x >= 31.5 * T, "Бахлан прорыл завал насквозь за %.1f с" % (t / 60.0))
	check(max_active <= 150, "обломков в работе не больше 150 (%d)" % max_active)
	check(level.is_solid(Vector2i(20, 6)), "туннель высотой 2 блока: выше завал цел")

func _test_room_wall() -> void:
	print("Комната «Завал»: каменная стена динамитом:")
	await place(40.0, 1)
	await tap("p1_throw")
	await frames(10)
	bahlan.teleport(Vector2(34.5 * T, FLOOR_Y))   # отходим от взрыва
	await frames(130)
	check(level.block_type(Vector2i(44, 11)) == "stone" and level.block_hp(Vector2i(44, 11)) == 1,
		"после первого взрыва камень устоял, но треснул (hp %d)" % level.block_hp(Vector2i(44, 11)))
	await place(40.0, 1)
	await tap("p1_throw")
	await frames(10)
	bahlan.teleport(Vector2(34.5 * T, FLOOR_Y))
	await frames(130)
	# Вторая шашка обычно скатывается в воронку от первой, поэтому гарантированно
	# пробит нижний ряд; верхний — по ситуации (добивается киркой).
	check(not level.is_solid(Vector2i(44, 11)), "второй взрыв пробил камень")
	check(level.is_solid(Vector2i(44, 3)), "потолок из коренной породы цел")
	# Остаток стены — киркой, и к выходу.
	await place(40.0, 1)
	Input.action_press("p1_right")
	Input.action_press("p1_dig")
	var t := 0
	var exit_x: float = (level.markers["E"][0].x + 0.5) * T
	while bahlan.global_position.x < exit_x and t < 40 * 60:
		await frames(1)
		t += 1
	# Этап 6б: пол под выходом не ломается. Если Бахлан прокопался в ямку
	# у самого выхода, он выпрыгивает из неё.
	if bahlan.global_position.x < exit_x:
		Input.action_press("p1_jump")
		while bahlan.global_position.x < exit_x and t < 45 * 60:
			await frames(1)
			t += 1
	release_all()
	check(bahlan.global_position.x >= exit_x, "Бахлан дошёл до выхода за %.1f с" % (t / 60.0))
