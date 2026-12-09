## Ход комнаты (этап 8б, docs/GDD.md, раздел 5): чекпоинты «C» и выход «E».
##
## Чекпоинт — столбик с флажком (пиктограмма «Пункт охраны труда»). Герой подошёл —
## флажок взлетает вверх. Упавший за край уровня появляется у последнего
## поднятого флажка (Party.respawn_fn), здесь же «принимают на работу» после
## «увольнения» (этап 9, Morale). Новый флажок восстанавливает мораль героя.
## Перезапуск комнаты — F3 / Start в любом месте.
##
## Выход — жёлтый проём. В одиночной игре достаточно войти в него активным героем:
## напарник «пуф» появляется рядом (маршрут дважды проходить не надо).
## В кооперативе нужны оба: первый ждёт в проёме, проём светится наполовину.
## Затем герои замирают, экран темнеет и показывается отчёт на пиктограммах.
## Этап 15: отчёт об эффективности (GDD 7D) — столбик «обрушено» против плана,
## осыпающиеся звёзды, монеты, штрафы, секреты, печать; правила — ReportLogic,
## рисунок — ReportCard, тайминги — data/ui.json (report). План комнаты — свойство
## "plan" в Tiled (сколько блоков обрушить), иначе report.plan_default.
## После последней комнаты — солнце (выбрались наверх) и сумма звёзд.
class_name RoomFlow
extends Node2D

signal checkpoint_reached(index: int, hero: Player)
## Герои вошли в выход (началось затемнение).
signal exit_entered
## Отчёт показан — пора грузить следующую комнату.
signal finished

const T := Palette.TILE
const CP_DIST_X := 26.0
const CP_DIST_Y := 48.0
const DOOR_DIST_X := 14.0
const DOOR_DIST_Y := 24.0
const LEAVE_TIME := 0.6
const REPORT_TIME := 2.5
## Отчёт можно пролистать прыжком не раньше этого.
const SKIP_AFTER := 0.8

var level: LevelLoader
var party: Party
var budget: Budget
## Этап 10: секреты комнаты — в отчёте сундучок и точки найденных.
var secrets: Secrets
## Флажки: {cell, pos (низ, середина), raised: bool, t}.
var checkpoints: Array[Dictionary] = []
var current := -1
## Проёмы выхода: {cell, pos}.
var exits: Array[Dictionary] = []
## "play" → "leaving" (герои входят в дверь) → "report" → "done".
var state := "play"
var _t := 0.0
var _time := 0.0
## Звёзды за комнату и, для финала, звёзды по всем комнатам забега.
var stars := 0
var final_card := false
var run_stars: Array = []
var _door_half := 0.0
var _sfx: SfxBank
var _overlay: CanvasLayer
var _card: Control
## Этап 15: сколько блоков разрушено в комнате (для отчёта) и сам отчёт.
var destroyed := 0
var report: ReportLogic
var _report_cfg := {}

func setup(lvl: LevelLoader, p: Party, bud: Budget) -> void:
	level = lvl
	party = p
	budget = bud
	z_index = 1
	for cell in level.markers.get("C", []):
		checkpoints.append({"cell": cell, "pos": Vector2((cell.x + 0.5) * T, (cell.y + 1) * T), "raised": false, "t": 0.0})
	for cell in level.markers.get("E", []):
		exits.append({"cell": cell, "pos": Vector2((cell.x + 0.5) * T, (cell.y + 1) * T)})
	level.block_broken.connect(func(_c, _t, _cause, _from): destroyed += 1)
	_report_cfg = DataFile.section(Settings.UI_FILE, "report")
	_sfx = SfxBank.new().setup(["ding", "whoosh", "clap", "fanfare", "thud", "crumble"], -6.0)
	add_child(_sfx)
	_overlay = CanvasLayer.new()
	_overlay.layer = 20
	add_child(_overlay)
	_card = Control.new()
	_card.set_anchors_preset(Control.PRESET_FULL_RECT)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.draw.connect(_draw_card)
	_overlay.add_child(_card)

## Куда вернуть упавшего героя: к последнему флажку, иначе на его старт.
func respawn_point(hero_index: int) -> Vector2:
	if current >= 0:
		return checkpoints[current].pos + Vector2(-14.0 if hero_index == 1 else 0.0, 0)
	return level.get_spawn("@" if hero_index == 0 else "&")

func _physics_process(delta: float) -> void:
	if level == null:
		return
	_time += delta
	for cp in checkpoints:
		cp.t += delta
	match state:
		"play":
			_check_checkpoints()
			_check_exit()
		"leaving":
			_t += delta
			if _t >= LEAVE_TIME:
				state = "report"
				_t = 0.0
		"report":
			var before := _t
			_t += delta
			_report_sounds(before, _t)
			var length := REPORT_TIME if final_card or report == null else float(report.cfg.length)
			var skip_after := float(_report_cfg.get("skip_after", SKIP_AFTER))
			var skip := _t >= skip_after and (Input.is_action_just_pressed("p1_jump") or Input.is_action_just_pressed("p2_jump"))
			if _t >= length or skip:
				state = "done"
				finished.emit()
	queue_redraw()
	_card.queue_redraw()

func _check_checkpoints() -> void:
	for i in checkpoints.size():
		var cp: Dictionary = checkpoints[i]
		for h in party.heroes:
			if h.fired:
				continue
			var d: Vector2 = h.global_position - cp.pos
			if absf(d.x) <= CP_DIST_X and absf(d.y) <= CP_DIST_Y:
				if i != current:
					var first: bool = not cp.raised
					current = i
					cp.raised = true
					cp.t = 0.0
					if first:
						_sfx.play("ding", 1.2)
					checkpoint_reached.emit(i, h)
				break

func _in_door(h: Player) -> Dictionary:
	for e in exits:
		var d: Vector2 = h.global_position - e.pos
		if absf(d.x) <= DOOR_DIST_X and absf(d.y) <= DOOR_DIST_Y and h.is_on_floor():
			return e
	return {}

func _check_exit() -> void:
	if exits.is_empty():
		return
	# Этап 9: пока кого-то «уволили», выход ждёт его «приёма на работу» (3 с).
	for h in party.heroes:
		if h.fired:
			_door_half = 0.0
			return
	var need: Array = party.heroes if party.is_coop() else [party.active_hero()]
	var inside := 0
	var door := {}
	for h in need:
		var e := _in_door(h)
		if not e.is_empty():
			inside += 1
			door = e
	_door_half = float(inside) / float(need.size()) if party.is_coop() else 0.0
	if inside < need.size():
		return
	# Все на месте: напарник «пуф» появляется в проёме, герои замирают.
	for h in party.heroes:
		if _in_door(h).is_empty():
			Poof.spawn(h.get_parent(), h.global_position)
			h.teleport(door.pos + Vector2(-10, 0))
			Poof.spawn(h.get_parent(), h.global_position)
		h.frozen = true
		h.velocity = Vector2.ZERO
	stars = budget.rating() if budget != null else 3
	report = ReportLogic.new().configure(_report_cfg).setup({
		"stars": stars, "destroyed": destroyed, "plan": int(level.meta.get("plan", 0)),
		"coins": budget.coins if budget != null else 0, "fines": budget.fines if budget != null else 0,
		"secrets_found": secrets.found_count() if secrets != null else 0,
		"secrets_total": secrets.total() if secrets != null else 0})
	state = "leaving"
	_t = 0.0
	_sfx.play("whoosh")
	exit_entered.emit()

## Показать отчёт (и, если это последняя комната, финальную карточку).
func set_run(all_stars: Array, is_final: bool) -> void:
	run_stars = all_stars
	final_card = is_final

# --- Рисунок в мире: флажки и подсветка проёма ------------------------------------

func _draw() -> void:
	for cp in checkpoints:
		_draw_checkpoint(cp)
	for e in exits:
		var r := Rect2(Vector2(e.cell) * T + Vector2(4, -T + 4), Vector2(T - 8, T * 2 - 4))
		if state != "play":
			# Дверь «закрывается»: тёмная створка едет сверху вниз.
			var k := clampf(_t / LEAVE_TIME, 0.0, 1.0) if state == "leaving" else 1.0
			draw_rect(Rect2(r.position, Vector2(r.size.x, r.size.y * k)), Palette.OUTLINE)
		elif _door_half > 0.0:
			draw_rect(Rect2(r.position, Vector2(r.size.x * _door_half, r.size.y)), Color(Palette.EXIT, 0.35 + 0.15 * sin(_time * 8.0)))
		else:
			# Стрелка вверх над выходом — «наверх, к поверхности».
			var top := r.position + Vector2(r.size.x / 2.0, -10.0 + sin(_time * 3.0) * 2.0)
			draw_colored_polygon(PackedVector2Array([top + Vector2(0, -7), top + Vector2(6, 0), top + Vector2(-6, 0)]), Palette.EXIT)

func _draw_checkpoint(cp: Dictionary) -> void:
	var base: Vector2 = cp.pos
	if ObjectArt.has("checkpoint_pole"):
		ObjectArt.draw(self, "checkpoint_pole", base)
		var k0 := clampf(cp.t / 0.4, 0.0, 1.0) if cp.raised else 0.0
		var fy0 := lerpf(-14.0, -42.0, k0 * k0 * (3.0 - 2.0 * k0)) if cp.raised else -14.0
		var wave := 1.0 + 0.08 * sin(_time * 6.0) if cp.raised else 1.0
		ObjectArt.draw_scaled(self, "flag_up" if cp.raised else "flag_down", base + Vector2(1, fy0), Vector2(wave, 1.0))
		return
	draw_rect(Rect2(base + Vector2(-7, -3), Vector2(14, 3)), Palette.MECHANISM_DARK)
	draw_rect(Rect2(base + Vector2(-1.5, -44), Vector2(3, 41)).grow(1), Palette.OUTLINE)
	draw_rect(Rect2(base + Vector2(-1.5, -44), Vector2(3, 41)), Palette.WHITE.darkened(0.2))
	# Флажок: внизу — серый, поднят — зелёный с белым крестом и развевается.
	var k := clampf(cp.t / 0.4, 0.0, 1.0) if cp.raised else 0.0
	var fy := lerpf(-14.0, -42.0, k * k * (3.0 - 2.0 * k)) if cp.raised else -14.0
	var wave := sin(_time * 6.0) * 2.0 if cp.raised else 0.0
	var col := Color("4caf50") if cp.raised else Color("8a8a8a")
	var pts := PackedVector2Array([base + Vector2(1.5, fy), base + Vector2(17, fy + 3 + wave), base + Vector2(1.5, fy + 12)])
	draw_colored_polygon(pts, col)
	pts.append(pts[0])
	draw_polyline(pts, Palette.OUTLINE, 1.0)
	if cp.raised:
		var m := base + Vector2(7, fy + 6)
		draw_rect(Rect2(m + Vector2(-1, -3), Vector2(2, 6)), Palette.WHITE)
		draw_rect(Rect2(m + Vector2(-3, -1), Vector2(6, 2)), Palette.WHITE)

# --- Отчёт (на экране) -----------------------------------------------------------

func _draw_card() -> void:
	if state == "play":
		return
	var size := _card.get_viewport_rect().size
	var fade := clampf(_t / LEAVE_TIME, 0.0, 1.0) if state == "leaving" else 1.0
	fade = fade * fade * (3.0 - 2.0 * fade)
	# Затемнение тёплое и мягкое: сверху темнее, к низу чуть светлее (не чистый чёрный).
	ScreenArt.gradient(_card, Rect2(Vector2.ZERO, size), Color(ScreenArt.SHADE, 0.85 * fade), Color(ScreenArt.SHADE, 0.7 * fade))
	if state == "leaving":
		return
	var c := size / 2.0
	var pop := clampf(_t / 0.25, 0.0, 1.0)
	if final_card:
		# Финал: выбрались наверх — тот же вход в шахту, но утром (рассвет проявляется).
		if ScreenArt.has("final_bg"):
			var k := clampf(_t / 0.8, 0.0, 1.0)
			ScreenArt.cover(_card, "final_bg", size, 2.0, Color(1, 1, 1, k * k * (3.0 - 2.0 * k)))
			# Герои вышли из шахты и стоят у входа; звёзды — на мягкой тёмной подложке.
			ScreenArt.hero(_card, "bahlan", "idle", int(_time * 12.5), Vector2(400, 340), 1)
			ScreenArt.hero(_card, "gvozdev", "idle", int(_time * 12.5) + 3, Vector2(446, 340), -1)
			var rows := ceili(run_stars.size() / 5.0)
			var panel := Rect2(c + Vector2(-206, -34), Vector2(412, rows * 22.0 + 66.0))
			_card.draw_rect(panel, Color(ScreenArt.SHADE, 0.4 * k))
		else:
			_draw_sun(c + Vector2(0, -60), 22.0 * pop)
		var total := 0
		for s in run_stars:
			total += int(s)
		# Этап 12б: комнат много — звёзды рядами по 5 (по порядку прохождения).
		var per_row := 5
		for i in run_stars.size():
			var row := i / per_row
			var in_row := mini(per_row, run_stars.size() - row * per_row)
			var x := (i % per_row - (in_row - 1) / 2.0) * 78.0
			_draw_stars(c + Vector2(x, -10 + row * 22), int(run_stars[i]), 0.8 * pop)
		var below := -10.0 + ceili(run_stars.size() / float(per_row)) * 22.0 + 24.0
		_draw_star(c + Vector2(-20, below), 10.0 * pop, true)
		_card.draw_string(ThemeDB.fallback_font, c + Vector2(-4, below + 6), "%d/%d" % [total, run_stars.size() * 3],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Palette.WHITE)
		return
	if report != null:
		ReportCard.draw(_card, size, report, _t, _time, secrets)

## Звуки отчёта по его временной шкале: звезда осыпалась, печать упала.
func _report_sounds(t0: float, t1: float) -> void:
	if report == null or final_card:
		return
	var cfg := report.cfg
	for i in 3 - int(report.stats.stars):
		var at := float(cfg.star_from) + (i + 1) * float(cfg.star_every)
		if t0 < at and t1 >= at:
			_sfx.play("crumble", 1.4)
	if t0 < float(cfg.stamp_at) + float(cfg.stamp_fall) and t1 >= float(cfg.stamp_at) + float(cfg.stamp_fall):
		_sfx.play("thud", 1.2)

func _draw_stars(at: Vector2, n: int, s: float) -> void:
	for i in 3:
		_draw_star(at + Vector2((i - 1) * 34.0 * s, 0), 13.0 * s, i < n)

func _draw_star(at: Vector2, r: float, lit: bool) -> void:
	if r <= 0.5:
		return
	var pts := PackedVector2Array()
	for i in 10:
		var a := -PI / 2.0 + TAU * i / 10.0
		pts.append(at + Vector2(cos(a), sin(a)) * (r if i % 2 == 0 else r * 0.45))
	_card.draw_colored_polygon(pts, Palette.COIN if lit else Color(0.3, 0.3, 0.35))
	pts.append(pts[0])
	_card.draw_polyline(pts, Palette.OUTLINE, 1.5)

func _draw_sun(at: Vector2, r: float) -> void:
	if r <= 0.5:
		return
	for i in 12:
		var a := TAU * i / 12.0 + _time * 0.6
		_card.draw_line(at + Vector2(cos(a), sin(a)) * r * 1.2, at + Vector2(cos(a), sin(a)) * r * 1.7, Palette.COIN, 3.0)
	_card.draw_circle(at, r, Palette.COIN)
