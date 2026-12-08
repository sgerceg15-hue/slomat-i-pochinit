## Автотест этапа 16: запускается без окна.
##   godot --headless --path . res://tests/test_stage16.tscn
## Звук, полировка, прогон демо (docs/GDD.md, разделы 7H и 11):
##   - «лифтовая» музыка (MusicLogic без сцены): ровно в такт, ломается от обрушений
##     (ноты плывут, проскакивают, темп спотыкается), чинится постройкой и в тишине;
##   - новые синтезированные звуки (штамп, «пинг» калькулятора, инструменты музыки);
##   - прогон всего демо — 10 комнат и босс подряд, одним игроком и вдвоём:
##     каждая комната открывается без ошибок, герои стоят на полу, запаса хватает
##     на основной маршрут, сама по себе комната не рушится, выход ведёт в следующую
##     комнату с запасом, после босса — финальная карточка и снова комната 1.
##     Само прохождение комнат (копать, взрывать, строить, бой с боссом) проверяют
##     тесты этапов 8б–13; здесь герои «входят в выход» сразу, чтобы прогнать цепочку.
extends "res://tests/TestBase.gd"

func _ready() -> void:
	_test_music_logic()
	_test_sounds()
	await _test_music_in_room()
	await _test_demo_run(false)
	await _test_demo_run(true)
	finish("16")

# --- Музыка ------------------------------------------------------------------------

func _music() -> MusicLogic:
	var m := MusicLogic.new().configure(DataFile.read("res://data/music.json"))
	m.rng.seed = 42
	return m

## Сыграть seconds секунд кусочками по 1/60 с; вернуть все ноты с временем.
func _play(m: MusicLogic, seconds: float) -> Array:
	var out: Array = []
	for i in int(seconds * 60.0):
		for e in m.tick(1.0 / 60.0):
			e["at"] = m.t
			out.append(e)
	return out

func _test_music_logic() -> void:
	print("«Лифтовая» музыка (логика):")
	var m := _music()
	var beats_in_loop := 0.0
	for n in m.cfg.lead:
		beats_in_loop += float(n[1])
	var loop := beats_in_loop * 60.0 / float(m.cfg.bpm)
	var clean := _play(m, loop)
	var lead := clean.filter(func(e): return e.voice == "lead")
	var expected: int = m.cfg.lead.filter(func(n): return int(n[0]) >= 0).size()
	check(lead.size() == expected or lead.size() == expected + 1, "целая музыка: все %d нот мелодии за круг (%d)" % [expected, lead.size()])
	check(clean.all(func(e): return absf(e.cents) < 0.001), "целая музыка не фальшивит")
	check(clean.any(func(e): return e.voice == "bass"), "есть бас")
	# Обвал: ломается.
	for i in 10:
		m.on("collapse")
	check(m.broken >= 0.99, "обвал сломал музыку (%.2f)" % m.broken)
	var bad := _play(m, loop * 0.5)
	var bad_lead := bad.filter(func(e): return e.voice == "lead")
	var max_cents := 0.0
	for e in bad:
		max_cents = maxf(max_cents, absf(e.cents))
	check(max_cents > 20.0, "ноты плывут по высоте (до %.0f центов)" % max_cents)
	check(bad_lead.size() < expected * 0.5 * 0.95, "часть нот проскакивает, темп спотыкается (%d нот за полкруга)" % bad_lead.size())
	check(m.beat_len() > 60.0 / float(m.cfg.bpm), "темп замедлился")
	check(absf(m.wobble()) <= float(m.cfg.wobble) + 0.001, "плёнка «плавает» в пределах настроек")
	# Починка.
	var b := m.broken
	m.on("built")
	check(m.broken < b, "поставили крепь — музыка выправляется (%.2f → %.2f)" % [b, m.broken])
	m.on("repaired")
	m.on("repaired")
	check(m.broken == 0.0, "починили лебёдку — снова чисто")
	m.on("explosion")
	var after := m.broken
	_play(m, 2.0)
	check(is_equal_approx(m.broken, after), "сразу после взрыва не выправляется")
	_play(m, 6.0)
	check(m.broken < after, "в тишине понемногу выправляется")

func _test_sounds() -> void:
	print("Синтезированные звуки:")
	for n in ["stamp", "calc"]:
		check(Synth.NAMES.has(n) and Synth.by_name(n).data.size() > 100, "звук «%s» есть" % n)
	var key := Synth.lift_key()
	var bass := Synth.lift_bass()
	check(key.data.size() > 1000 and bass.data.size() > 1000, "инструменты музыки синтезируются")

func _test_music_in_room() -> void:
	print("Музыка в комнате:")
	await open_room("res://levels/z1_r01.tmj")
	var mu: Music = main.music
	check(mu != null and mu.get_child_count() == 2, "в комнате играет музыка (мелодия и бас)")
	check(mu.get_children().all(func(p): return p.bus == &"Music"), "музыка — в шине Music (громкость в настройках)")
	explosions.explode(bahlan.global_position + Vector2(T * 6, -T), 1.5 * T, null)
	await frames(3)
	check(mu.logic.broken > 0.0, "взрыв — музыка сфальшивила (%.2f)" % mu.logic.broken)
	await close_room()

# --- Прогон демо ---------------------------------------------------------------------------

## Открыть комнату, не обнуляя забег (звёзды и запас — как при настоящем переходе).
func _open_keep(path: String) -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.get_node("Level").level_path = path
	MainScript.room_override = ""
	add_child(main)
	level = main.get_node("Level")
	bahlan = main.get_node("Bahlan")
	gvozdev = main.get_node("Gvozdev")
	party = main.get_node("Party")
	stock = main.get_node("Stock")
	explosions = main.get_node("Explosions")
	stability = main.get_node("Stability")
	flow = main.get_node("Flow")
	budget = main.get_node("Budget")
	morale = main.get_node("Morale")
	collapsed = 0
	stability.collapsed.connect(func(_c, _t): collapsed += 1)
	await frames(5)

func _test_demo_run(coop: bool) -> void:
	print("Прогон демо: %s" % ("вдвоём" if coop else "одним игроком"))
	reset_statics()
	MainScript.new_run()
	var rooms: Array = MainScript.CAMPAIGN
	check(rooms.size() == 11, "в кампании 10 комнат и босс (%d)" % rooms.size())
	var path: String = MainScript.room_override
	var problems: Array = []
	for i in rooms.size():
		if path != rooms[i]:
			problems.append("комната %d не по порядку: %s" % [i + 1, path])
		await _open_keep(path)
		if coop:
			party.set_coop(true)
		await secs(1.0)
		var name := String(level.meta.get("name", path.get_file()))
		var standing := bahlan.is_on_floor() and gvozdev.is_on_floor()
		var enough := true
		var need: Dictionary = main.effective_minimum()
		for k in need:
			if stock.count(k) < int(need[k]):
				enough = false
		await secs(2.0)
		var quiet := collapsed == 0 and not bahlan.fired and not gvozdev.fired
		if not (standing and enough and quiet and flow.exits.size() >= 1 and flow.checkpoints.size() >= 1):
			problems.append("%s: на полу %s, запас %s, тихо %s, выход %d, флажков %d" % [name, standing, enough, quiet,
				flow.exits.size(), flow.checkpoints.size()])
		# В выход: одному — активным героем, вдвоём — обоими.
		var door: Vector2 = flow.exits[0].pos
		var changed := [false]
		main.room_change_requested.connect(func(): changed[0] = true)
		party.active_hero().teleport(door)
		if coop:
			party.companion().teleport(door + Vector2(-6, 0))
		var out := await wait_for(func(): return flow.state != "play", 3.0)
		var last := i == rooms.size() - 1
		if last:
			check(out and flow.final_card and MainScript.run_stars.size() == rooms.size(),
				"после босса — финальная карточка: звёзды за все %d комнат" % rooms.size())
		var done := await wait_for(func(): return changed[0], 6.0)
		if not (out and done):
			problems.append("%s: выход не сработал" % name)
		var next: String = MainScript.room_override
		if last:
			check(next == rooms[0] and MainScript.run_stars.is_empty(), "и снова комната 1, забег с нуля")
		elif next != rooms[i + 1]:
			problems.append("%s: выход ведёт в %s" % [name, next])
		elif MainScript.carry_stock.is_empty():
			problems.append("%s: запас не перенёсся" % name)
		print("    %d. %s — ок" % [i + 1, name] if problems.is_empty() else "    %d. %s" % [i + 1, name])
		await close_room()
		path = next
	check(problems.is_empty(), "все 11 комнат: герои на полу, запаса хватает, ничего не рушится само, выход ведёт дальше %s" % [problems])
