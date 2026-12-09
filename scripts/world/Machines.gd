## Этап 12 (docs/GDD.md, раздел 5 комнаты 4–5, раздел 7C и 7E): бюрократия и механизмы.
##   «Форма 27-Б» «F» — окошко приёма заявлений. Герой подходит и жмёт «строить»:
##       над окошком появляется бланк, поля-пиктограммы заполняются сами (лицо героя,
##       шашка, каска), внизу шкала со штампом, который ездит туда-сюда. Ещё раз
##       «строить» — штамп опускается. В зелёной зоне — успех: сверху падает зелёная
##       галочка, ограждающая лента «t» убирается, прораб больше не штрафует за взрывы
##       в этой комнате (за обрушение и порчу построенного — штрафует). Мимо — провал:
##       бланк сгорает или сворачивается в бумажный самолётик и летит прорабу в лицо
##       (штраф 1 «form», только для рейтинга); через RETRY_AFTER можно снова.
##       Заявление необязательно: можно сразу взрывать, тогда прораб штрафует как обычно.
##       Окошко закрывается на «обед» после первого взрыва в комнате (свойство closes
##       в Tiled, по умолчанию true; у окошка лифта — false).
##   Ограждающая лента «t» — блок, который не ломается; убирает её только успешный бланк.
##   Лифт «на согласовании» «Y» (кабина 3 клетки шириной, клетка Y — середина пола кабины),
##       лебёдка «W» и деталь-шестерёнка «g»:
##       - без шестерёнки лебёдка не работает. Шестерёнка лежит в комнате или спрятана
##         в блоке (появится, когда блок сломают); её подбирает любой герой, касанием;
##       - принёс к лебёдке — шестерёнка вставлена, но болтается. Закрепить может только
##         Гвоздев: стоять у лебёдки и держать «строить» REPAIR_TIME секунд. Пока он
##         крутит ключом, с потолка сыплются камешки (мораль −PEBBLE_MORALE); крепь
##         рядом с лебёдкой их держит;
##       - починенный лифт всё равно «на согласовании» (на пульте песочные часы):
##         стоит, пока не подан бланк в окошко или не взорван тормоз лебёдки;
##       - бланк подан — лифт сначала едет «не туда» (вниз, в приямок), стоит,
##         и только потом поднимается; тормоз взорван — лифт выстреливает вверх
##         и с «боинг» тормозит наверху (штраф за порчу имущества);
##       - лифт едет, когда в кабине активный герой (в кооперативе — оба); напарник
##         «пуф» появляется в кабине. Кабина наверху, а внизу кто-то остался — она
##         спускается за ним сама.
##   Конвейер «оптимизации» «Z» — блок пола, который возит всё, что на нём стоит
##       (героев, бочки, ящики, шестерёнку), и каждые period секунд (свойство карты
##       conveyor_period, по умолчанию 4) по свистку меняет направление: груз
##       бегает туда-сюда.
## Всё рисуется кодом (заглушки до арта).
class_name Machines
extends Node2D

signal form_started(desk: Dictionary, hero: Player)
## Штамп опустился: ok — в зелёную зону.
signal form_stamped(desk: Dictionary, hero: Player, ok: bool)
signal permit_granted
signal gear_taken(hero: Player)
signal gear_placed(winch: Dictionary)
signal repaired(winch: Dictionary, hero: Player)
## Лифт тронулся: mode — "approved" (бланк, сначала «не туда»), "blown" (тормоз
## взорван), "call" (спускается за оставшимся героем).
signal lift_started(lift: Dictionary, mode: String)
signal lift_arrived(lift: Dictionary)
signal conveyor_flipped(dir: int)

const T := Palette.TILE
## Окошко: на каком расстоянии от него герой может подать бланк.
const DESK_REACH := Vector2(30, 20)
## Поля бланка заполняются за это время, потом начинает ездить штамп.
const FIELDS_TIME := 0.9
## Штамп проходит шкалу туда и обратно за это время.
const NEEDLE_PERIOD := 1.3
## Зелёная зона шкалы (доли от 0 до 1).
const GREEN := Vector2(0.6, 0.82)
## Штамп опускается столько секунд, потом показывается результат.
const STAMP_TIME := 0.25
const RESULT_TIME := 1.6
const RETRY_AFTER := 1.5
## Если штамп так и не опустили, бланк «уходит в архив» через столько секунд.
const FORM_TIMEOUT := 12.0

const WINCH_REACH := 44.0
const REPAIR_TIME := 2.5
const PEBBLE_EVERY := 0.3
const PEBBLE_MORALE := 4.0
const PEBBLE_SPREAD := 2.5   # в клетках от лебёдки

const LIFT_SPEED := 110.0
const LIFT_WRONG := 50.0
const LIFT_WRONG_DEPTH := 2   # клеток вниз «не туда»
const LIFT_WRONG_PAUSE := 0.9
const LIFT_BLOWN_SPEED := 320.0
## Этап 14 (GDD 7K-7): согласованный лифт один раз застревает посередине шахты,
## играет «лифтовая музыка» (нотки), потом кабина ухает вниз и едет дальше.
const LIFT_STUCK_TIME := 1.6
const LIFT_SAG := 0.6         # клеток вниз, когда «ухнул»
const LIFT_SAG_SPEED := 260.0
const LIFT_DEFAULT_HEIGHT := 8
const BRAKE_PAD := 12.0

const CONVEYOR_SPEED := 64.0
const CONVEYOR_PERIOD := 4.0
## Пауза на свисток: лента стоит, потом едет в другую сторону.
const WHISTLE_PAUSE := 0.6

var level: LevelLoader
var heroes: Array = []
var party: Party
var budget: Budget
var morale: Morale
var gags: GagSystem
var enemies: Enemies
var supports: Supports

var enabled := true
## Бланк подан успешно: прораб не штрафует за взрывы в этой комнате.
var permit := false
## В комнате уже что-то взорвалось (окошки с closes закрываются на «обед»).
var blasted_once := false

## Окошки: {cell, pos (ноги), state: open/form/stamp/ok/fail/closed, t, hero, needle, closes, fails, variant}.
var desks: Array[Dictionary] = []
var tapes: Array[Vector2i] = []
## Шестерёнки: {home, pos, vel, state: hidden/loose/carried/slot/fixed, cell, hero}.
var gears: Array[Dictionary] = []
## Лебёдки: {cell, pos, state: broken/slot/fixed, progress, pebble_t, lift}.
var winches: Array[Dictionary] = []
## Лифты: {cell, x, home_y, top_y, y, state, mode, t, approved, body, riders, bump}.
var lifts: Array[Dictionary] = []
var conveyor := {}
var conveyor_dir := 1
var conveyor_period := CONVEYOR_PERIOD
var conveyor_t := 0.0
var conveyor_pause := 0.0
var belt_phase := 0.0
## Летящие кусочки: {kind, pos, vel, life, t, ...} — камешки, галочка, самолётик, пепел, лента.
var bits: Array[Dictionary] = []
## Пузыри над прорабами «бланк в порядке» и «злость»: {e, kind, t}.
var bubbles: Array[Dictionary] = []

var _time := 0.0
var _sfx: SfxBank

func setup(lvl: LevelLoader, hero_list: Array, p: Party, ex: ExplosionSystem, bud: Budget,
		mor: Morale, gag: GagSystem, en: Enemies, sup: Supports) -> void:
	level = lvl
	heroes = hero_list
	party = p
	budget = bud
	morale = mor
	gags = gag
	enemies = en
	supports = sup
	z_index = 3
	_sfx = SfxBank.new().setup(["click", "thud", "knock", "ding", "whistle", "pop", "pickup", "boing",
		"creak", "fizz", "whoosh", "clink", "squeak", "slide", "stamp"], -6.0)
	add_child(_sfx)
	for cell in level.markers.get("F", []):
		var pr: Dictionary = level.object_props.get(cell, {})
		desks.append({"cell": cell, "pos": Vector2((cell.x + 0.5) * T, (cell.y + 1) * T), "state": "open",
			"t": 0.0, "hero": null, "needle": 0.0, "closes": bool(pr.get("closes", true)), "fails": 0,
			"variant": ""})
	for cell in level.cells.keys():
		match level.block_type(cell):
			"tape":
				tapes.append(cell)
			"conveyor":
				conveyor[cell] = true
	conveyor_period = float(level.meta.get("conveyor_period", CONVEYOR_PERIOD))
	if level.meta.has("conveyor_dir"):
		conveyor_dir = -1 if String(level.meta.conveyor_dir) == "left" else 1
	for cell in level.markers.get("g", []):
		var home := level.cell_center(cell)
		gears.append({"home": home, "pos": home, "vel": Vector2.ZERO, "cell": cell, "hero": null,
			"state": "hidden" if level.is_solid(cell) else "loose"})
	for cell in level.markers.get("Y", []):
		_add_lift(cell)
	for cell in level.markers.get("W", []):
		var pr: Dictionary = level.object_props.get(cell, {})
		var w := {"cell": cell, "pos": Vector2((cell.x + 0.5) * T, (cell.y + 1) * T), "progress": 0.0,
			"pebble_t": 0.0, "state": "fixed" if not bool(pr.get("broken", true)) else "broken", "lift": {}}
		w.lift = _nearest_lift(w.pos)
		winches.append(w)
		if w.state == "fixed" and not w.lift.is_empty():
			w.lift.state = "pending"
	for l in lifts:
		# Лифт без лебёдки — просто «на согласовании».
		if l.state == "broken" and _winch_of(l).is_empty():
			l.state = "pending"
	if ex != null:
		ex.blasted.connect(_on_blast)
	for h in heroes:
		if h is Miner:
			h.interact_fn = try_interact

# --- Окошко «Форма 27-Б» ----------------------------------------------------------

## Кнопка «строить» у окошка или лебёдки. true — нажатие занято (крепь не ставим).
func try_interact(h: Player) -> bool:
	if not enabled or h.fired:
		return false
	var d := desk_near(h)
	if not d.is_empty():
		match String(d.state):
			"open":
				start_form(d, h)
				return true
			"form":
				if d.hero == h:
					if d.t >= FIELDS_TIME:
						stamp(d)
					return true
			"closed", "ok":
				_exclaim(h)
				return true
		return true
	var w := winch_near(h)
	if not w.is_empty():
		if w.state == "slot":
			if not (h is Builder):
				_exclaim(h)   # закрепить может только Гвоздев
			return true
		if w.state == "broken":
			_exclaim(h)       # нет детали
			return true
	return false

func desk_near(h: Player) -> Dictionary:
	for d in desks:
		var off: Vector2 = h.global_position - d.pos
		if absf(off.x) <= DESK_REACH.x and absf(off.y) <= DESK_REACH.y:
			return d
	return {}

func start_form(d: Dictionary, h: Player) -> void:
	d.state = "form"
	d.t = 0.0
	d.hero = h
	d.needle = 0.0
	_sfx.play("slide", 1.4)
	form_started.emit(d, h)

## Положение штампа на шкале (0..1): ездит туда и обратно.
func needle_pos(d: Dictionary) -> float:
	var k := fposmod(float(d.needle) / NEEDLE_PERIOD, 1.0)
	return 1.0 - absf(k * 2.0 - 1.0)

func in_green(x: float) -> bool:
	return x >= GREEN.x and x <= GREEN.y

## Опустить штамп (по кнопке; в тестах — напрямую). force_ok — для тестов: -1 как есть.
func stamp(d: Dictionary, force: int = -1) -> void:
	if d.state != "form":
		return
	var ok := in_green(needle_pos(d)) if force < 0 else force == 1
	d.state = "stamp"
	d.t = 0.0
	d.ok = ok
	d.stamp_x = needle_pos(d)
	_sfx.play("stamp", 1.0)

func _finish_stamp(d: Dictionary) -> void:
	var h: Player = d.hero
	if d.ok:
		d.state = "ok"
		d.t = 0.0
		_sfx.play("ding", 1.0)
		bits.append({"kind": "check", "pos": d.pos + Vector2(0, -T * 6), "vel": Vector2.ZERO, "t": 0.0,
			"life": 1.4, "land": d.pos.y - 70.0})
		grant_permit()
	else:
		d.state = "fail"
		d.t = 0.0
		d.fails = int(d.fails) + 1
		var fm := _nearest_foreman(d.pos)
		# Варианты провала по очереди; без прораба рядом — только «сгорел».
		d.variant = "plane" if (not fm.is_empty() and int(d.fails) % 2 == 1) else "burn"
		# Этап 14 (GDD 7K-19): каждый второй «сгоревший» провал — вместо бланка
		# на подавшего падает огромный штамп «отказ».
		if d.variant == "burn":
			d.burns = int(d.get("burns", 0)) + 1
			if int(d.burns) % 2 == 0:
				d.variant = "stamp"
		if d.variant == "plane":
			_sfx.play("whoosh", 1.3)
			bits.append({"kind": "plane", "pos": d.pos + Vector2(0, -70), "from": d.pos + Vector2(0, -70),
				"e": fm, "vel": Vector2.ZERO, "t": 0.0, "life": 1.1})
		elif d.variant == "stamp":
			_sfx.play("whoosh", 0.8)
			var target: Vector2 = h.global_position if is_instance_valid(h) else d.pos
			bits.append({"kind": "bigstamp", "pos": target + Vector2(0, -T * 5), "vel": Vector2.ZERO,
				"t": 0.0, "life": 1.6, "land": target.y - 62.0, "hero": h})
			if budget != null:
				budget.fine("form")
		else:
			_sfx.play("fizz", 0.8)
			for i in 8:
				bits.append({"kind": "ash", "pos": d.pos + Vector2(randf_range(-26, 26), randf_range(-90, -50)),
					"vel": Vector2(randf_range(-20, 20), randf_range(-60, -20)), "t": 0.0, "life": 1.4})
			if budget != null:
				budget.fine("form")
	form_stamped.emit(d, h, d.ok)
	if gags != null and is_instance_valid(h):
		gags.fire("form_ok" if d.ok else "form_fail", h.global_position, h, {"variant": d.get("variant", "")})

## Бланк подан: лента убирается, прорабы больше не штрафуют за взрывы,
## лифты «на согласовании» согласованы.
func grant_permit() -> void:
	if permit:
		return
	permit = true
	if enemies != null:
		enemies.permit = true
	for c in tapes:
		if level.block_type(c) == "tape":
			level.remove_cell(c)
			bits.append({"kind": "tape", "pos": level.cell_center(c), "vel": Vector2(randf_range(-60, 60), -120),
				"t": 0.0, "life": 1.2, "spin": randf_range(-6, 6)})
	tapes.clear()
	for l in lifts:
		l.approved = true
		if l.state == "pending":
			l.state = "ready"
			l.mode = "approved"
	permit_granted.emit()

func _tick_desk(d: Dictionary, delta: float) -> void:
	d.t += delta
	match String(d.state):
		"open":
			if blasted_once and d.closes:
				_close_desk(d)
		"form":
			if d.t >= FIELDS_TIME:
				d.needle = float(d.needle) + delta
			var h = d.hero
			var gone: bool = h == null or not is_instance_valid(h) or h.fired \
				or (h.global_position - d.pos).length() > 90.0
			if gone or d.t > FORM_TIMEOUT:
				d.state = "open"
				d.hero = null
				if blasted_once and d.closes:
					_close_desk(d)
		"stamp":
			if d.t >= STAMP_TIME:
				_finish_stamp(d)
		"fail":
			if d.t >= RETRY_AFTER:
				d.state = "open"
				d.hero = null
				if blasted_once and d.closes:
					_close_desk(d)

func _close_desk(d: Dictionary) -> void:
	d.state = "closed"
	d.t = 0.0
	_sfx.play("slide", 0.8)

func _on_blast(at: Vector2, radius: float, by: Node) -> void:
	if not enabled:
		return
	if not blasted_once:
		blasted_once = true
		for d in desks:
			if d.closes and d.state == "form":
				# Взрыв посреди оформления: бланк сгорает.
				d.state = "stamp"
				d.t = STAMP_TIME
				d.ok = false
				d.stamp_x = needle_pos(d)
	# С разрешением прорабы рядом только кивают: бланк в порядке.
	if permit and enemies != null:
		for e in enemies.of_kind("foreman"):
			if e.state == "office" and e.pos.distance_to(at) <= float(e.cfg.range) * T:
				bubbles.append({"e": e, "kind": "ok", "t": 0.0})
	# Тормоз лебёдки: взрыв рядом с починенной лебёдкой — лифт выстреливает вверх.
	for w in winches:
		if w.state != "fixed" or w.lift.is_empty():
			continue
		var l: Dictionary = w.lift
		if l.state != "pending" and not (l.state == "ready" and l.mode == "approved"):
			continue
		if (w.pos + Vector2(0, -T * 0.5)).distance_to(at) <= radius + BRAKE_PAD:
			l.state = "ready"
			l.mode = "blown"
			l.cable_cut = true
			_sfx.play("clink", 0.7)
			if budget != null:
				budget.fine("property")

# --- Шестерёнка и лебёдка ---------------------------------------------------------

func winch_near(h: Player) -> Dictionary:
	for w in winches:
		if absf(h.global_position.x - w.pos.x) <= WINCH_REACH and absf(h.global_position.y - w.pos.y) <= 24.0:
			return w
	return {}

func _tick_gear(g: Dictionary, delta: float) -> void:
	match String(g.state):
		"hidden":
			if not level.is_solid(g.cell):
				g.state = "loose"
				g.vel = Vector2(randf_range(-40, 40), -160)
				_sfx.play("clink", 1.5)
		"loose":
			_gear_physics(g, delta)
			for h in heroes:
				if is_instance_valid(h) and not h.fired and (h.global_position + Vector2(0, -24)).distance_to(g.pos) <= 26.0:
					g.state = "carried"
					g.hero = h
					_sfx.play("pickup", 0.9)
					gear_taken.emit(h)
					if gags != null:
						gags.fire("gear_found", h.global_position, h, {})
					break
		"carried":
			var h = g.hero
			if h == null or not is_instance_valid(h) or h.fired:
				g.state = "loose"
				g.vel = Vector2(0, -100)
				g.hero = null
				return
			g.pos = h.global_position + Vector2(0, -62)
			for w in winches:
				if w.state == "broken" and h.global_position.distance_to(w.pos) <= WINCH_REACH + 8.0:
					w.state = "slot"
					g.state = "slot"
					g.hero = null
					g.pos = w.pos + Vector2(0, -38)
					g.winch = w
					_sfx.play("click", 0.8)
					gear_placed.emit(w)
					break

## Падает, лежит на полу, едет на конвейере, упирается в стены.
func _gear_physics(g: Dictionary, delta: float) -> void:
	var r := 7.0
	g.vel.y = minf(g.vel.y + 1200.0 * delta, 600.0)
	var below := level.world_to_cell(g.pos + Vector2(0, r + 1))
	var grounded: bool = level.is_solid(below) and g.vel.y >= 0.0
	if grounded:
		g.vel.y = 0.0
		g.pos.y = below.y * T - r
		var push := 0.0
		if conveyor.has(below) and conveyor_pause <= 0.0:
			push = conveyor_dir * CONVEYOR_SPEED
		g.vel.x = move_toward(g.vel.x, push, 600.0 * delta)
	var nx: float = g.pos.x + g.vel.x * delta
	if level.is_solid(level.world_to_cell(Vector2(nx + signf(g.vel.x) * r, g.pos.y))):
		g.vel.x = 0.0
	else:
		g.pos.x = nx
	if not grounded:
		var ny: float = g.pos.y + g.vel.y * delta
		if level.is_solid(level.world_to_cell(Vector2(g.pos.x, ny + r))):
			g.vel.y = 0.0
		else:
			g.pos.y = ny
	# Упала за край — возвращается туда, где лежала.
	if g.pos.y > level.pixel_rect().size.y + T:
		g.pos = g.home
		g.vel = Vector2.ZERO
		Poof.spawn(get_parent(), g.pos)

func _tick_winch(w: Dictionary, delta: float) -> void:
	if w.state != "slot":
		return
	var fixer: Player = null
	for h in heroes:
		if h is Builder and not h.fired and h.tool_held("build") and not winch_near(h).is_empty():
			fixer = h
	if fixer == null:
		return
	repair_step(w, fixer, delta)

## Гвоздев крутит ключом (вызывается каждый кадр, пока держат «строить»).
func repair_step(w: Dictionary, fixer: Player, delta: float) -> void:
	if w.state != "slot":
		return
	w.progress = float(w.progress) + delta
	if fixer.has_method("play_action") and fmod(float(w.progress), 0.35) < delta:
		fixer.play_action("pickaxe", 0.3, 2.4)
		_sfx.play("clink", randf_range(1.3, 1.7))
	w.pebble_t = float(w.pebble_t) - delta
	if w.pebble_t <= 0.0:
		w.pebble_t = PEBBLE_EVERY
		_drop_pebble(w)
	if w.progress >= REPAIR_TIME:
		w.state = "fixed"
		for g in gears:
			if g.get("winch", {}) == w:
				g.state = "fixed"
		_sfx.play("ding", 1.3)
		var l: Dictionary = w.lift
		if not l.is_empty() and l.state == "broken":
			l.state = "ready" if l.approved else "pending"
			l.mode = "approved" if l.approved else ""
		repaired.emit(w, fixer)
		if gags != null:
			gags.fire("repaired", fixer.global_position, fixer, {})

## Камешек с потолка над лебёдкой. Если потолок там держит крепь — не сыплется.
func _drop_pebble(w: Dictionary) -> void:
	var x: float = w.pos.x + randf_range(-PEBBLE_SPREAD, PEBBLE_SPREAD) * T
	var c := level.world_to_cell(Vector2(x, w.pos.y - T * 0.5))
	var ceiling := Vector2i(-9999, -9999)
	for i in 8:
		c += Vector2i.UP
		if level.is_solid(c):
			ceiling = c
			break
	if ceiling.x == -9999 or _held_by_prop(ceiling):
		return
	bits.append({"kind": "pebble", "pos": Vector2(x, (ceiling.y + 1) * T + 4), "vel": Vector2(randf_range(-20, 20), 0),
		"t": 0.0, "life": 2.0})
	_sfx.play("clink", randf_range(1.8, 2.3))

func _held_by_prop(cell: Vector2i) -> bool:
	if supports == null:
		return false
	for p in supports.props:
		if supports.prop_zone(p).has(cell) or (p.top + Vector2i.UP) == cell:
			return true
	return false

# --- Лифт ------------------------------------------------------------------------

func _add_lift(cell: Vector2i) -> void:
	var pr: Dictionary = level.object_props.get(cell, {})
	var home := float((cell.y + 1) * T)
	var height := int(pr.get("height", LIFT_DEFAULT_HEIGHT))
	var l := {"cell": cell, "x": (cell.x + 0.5) * T, "home_y": home, "top_y": home - height * T, "y": home,
		"state": "broken", "mode": "", "t": 0.0, "approved": false, "riders": [], "bump": 0.0,
		"cable_cut": false, "at_top": false}
	var body := AnimatableBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.sync_to_physics = false
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(T * 3 - 2, 10)
	shape.shape = rect
	shape.position = Vector2(0, 5)
	body.add_child(shape)
	add_child(body)
	body.global_position = Vector2(l.x, home)
	l.body = body
	lifts.append(l)

func _nearest_lift(p: Vector2) -> Dictionary:
	var best := {}
	var bd := INF
	for l in lifts:
		var d: float = Vector2(l.x, l.home_y).distance_to(p)
		if d < bd:
			bd = d
			best = l
	return best

func _winch_of(l: Dictionary) -> Dictionary:
	for w in winches:
		if w.lift == l:
			return w
	return {}

## Стоит ли герой в кабине (на её полу).
func in_cabin(l: Dictionary, h: Player) -> bool:
	return absf(h.global_position.x - l.x) <= T * 1.5 - 6.0 and absf(h.global_position.y - l.y) <= 8.0 \
		and not h.fired

func _tick_lift(l: Dictionary, delta: float) -> void:
	l.t += delta
	l.bump = maxf(l.bump - delta, 0.0)
	match String(l.state):
		"ready":
			if _all_aboard(l):
				_depart(l)
		"wrong_down":
			_move_lift(l, l.home_y + LIFT_WRONG_DEPTH * T, LIFT_WRONG, delta)
			if is_equal_approx(l.y, l.home_y + LIFT_WRONG_DEPTH * T):
				l.state = "wrong_pause"
				l.t = 0.0
				_sfx.play("ding", 0.7)
				for h in l.riders:
					var acts = h.get_node_or_null("Acts")
					if acts != null:
						acts.show_emote("?", 1.0)
		"wrong_pause":
			if l.t >= LIFT_WRONG_PAUSE:
				l.state = "up"
				_sfx.play("creak", 1.2)
		"up":
			var spd := LIFT_BLOWN_SPEED if l.mode == "blown" else LIFT_SPEED
			_move_lift(l, l.top_y, spd, delta)
			if is_equal_approx(l.y, l.top_y):
				_arrive(l)
			elif l.mode == "approved" and not l.get("stuck_done", false) \
					and l.y <= (float(l.home_y) + float(l.top_y)) / 2.0:
				l.state = "stuck"
				l.stuck_done = true
				l.t = 0.0
				l.sag_to = l.y + LIFT_SAG * T
				_sfx.play("click", 0.7)
				_fire_lift_gag(l, "lift_stuck")
		"stuck":
			# Висит между этажами, из кабины плывут нотки «лифтовой музыки».
			if fmod(l.t, 0.35) < delta:
				bits.append({"kind": "note", "pos": Vector2(l.x + randf_range(-30, 30), l.y - T * 2.2),
					"vel": Vector2(randf_range(-10, 10), -40), "t": 0.0, "life": 1.0})
			if l.t >= LIFT_STUCK_TIME:
				l.state = "sag"
				_sfx.play("whoosh", 0.7)
		"sag":
			_move_lift(l, l.sag_to, LIFT_SAG_SPEED, delta)
			if is_equal_approx(l.y, l.sag_to):
				l.state = "up"
				l.bump = 0.4
				_sfx.play("thud", 0.8)
				_fire_lift_gag(l, "lift_drop")
		"top":
			# Наверху пусто, а внизу кто-то остался — спускаемся за ним.
			if _someone_below(l) and _nobody_on(l):
				l.state = "down"
				lift_started.emit(l, "call")
				_sfx.play("creak", 0.9)
		"down":
			_move_lift(l, l.home_y, LIFT_SPEED, delta)
			if is_equal_approx(l.y, l.home_y):
				l.state = "ready"
				l.mode = "call"
				l.at_top = false
				_sfx.play("ding", 1.1)

func _fire_lift_gag(l: Dictionary, event: String) -> void:
	if gags != null and party != null and not l.riders.is_empty():
		gags.fire(event, l.riders[0].global_position, party.active_hero())

func _all_aboard(l: Dictionary) -> bool:
	if party == null:
		return false
	for h in party.heroes:
		if h.fired:
			return false
	var need: Array = party.heroes if party.is_coop() else [party.active_hero()]
	for h in need:
		if not in_cabin(l, h) or not h.is_on_floor():
			return false
	return true

func _depart(l: Dictionary) -> void:
	l.riders = []
	for h in party.heroes:
		if not in_cabin(l, h):
			Poof.spawn(h.get_parent(), h.global_position)
			h.teleport(Vector2(l.x + (-18.0 if h.global_position.x < l.x else 18.0), l.y))
			Poof.spawn(h.get_parent(), h.global_position)
		h.frozen = true
		h.velocity = Vector2.ZERO
		l.riders.append(h)
	var mode: String = l.mode
	if mode == "approved" and not l.get("wrong_done", false):
		l.state = "wrong_down"
		l.wrong_done = true
		_sfx.play("creak", 0.8)
	else:
		l.state = "up"
		_sfx.play("whoosh" if mode == "blown" else "creak", 0.9)
	l.t = 0.0
	lift_started.emit(l, mode)
	if gags != null and not l.riders.is_empty():
		gags.fire("lift_ride", l.riders[0].global_position, party.active_hero(), {"mode": mode})

func _arrive(l: Dictionary) -> void:
	l.state = "top"
	l.at_top = true
	l.t = 0.0
	for h in l.riders:
		if is_instance_valid(h):
			h.frozen = false
			if l.mode == "blown":
				h.knockback(Vector2(randf_range(-40, 40), -260))
	if l.mode == "blown":
		l.bump = 0.6
		_sfx.play("boing", 0.8)
		_sfx.play("thud", 0.7)
	else:
		_sfx.play("ding", 1.2)
	l.riders = []
	l.mode = ""
	lift_arrived.emit(l)

func _move_lift(l: Dictionary, to_y: float, speed: float, delta: float) -> void:
	var ny := move_toward(float(l.y), to_y, speed * delta)
	var dy: float = ny - l.y
	l.y = ny
	l.body.global_position = Vector2(l.x, ny)
	for h in l.riders:
		if is_instance_valid(h):
			h.global_position.y += dy

func _someone_below(l: Dictionary) -> bool:
	for h in heroes:
		if is_instance_valid(h) and not h.fired and h.global_position.y > l.top_y + T * 2 \
				and absf(h.global_position.x - l.x) <= T * 4:
			return true
	return false

func _nobody_on(l: Dictionary) -> bool:
	for h in heroes:
		if is_instance_valid(h) and in_cabin(l, h):
			return false
	return true

# --- Конвейер ---------------------------------------------------------------------

func _tick_conveyor(delta: float) -> void:
	if conveyor.is_empty():
		return
	if conveyor_pause > 0.0:
		conveyor_pause -= delta
		if conveyor_pause <= 0.0:
			conveyor_dir = -conveyor_dir
			conveyor_t = 0.0
			conveyor_flipped.emit(conveyor_dir)
		return
	conveyor_t += delta
	belt_phase += conveyor_dir * CONVEYOR_SPEED * delta
	if conveyor_t >= conveyor_period:
		conveyor_pause = WHISTLE_PAUSE
		_sfx.play("whistle", 1.1)
		return
	var dx: float = conveyor_dir * CONVEYOR_SPEED * delta
	for h in heroes:
		if not is_instance_valid(h) or h.frozen or not h.is_on_floor():
			continue
		if conveyor.has(level.world_to_cell(h.global_position + Vector2(0, 4))):
			h.move_and_collide(Vector2(dx, 0))
	for b in get_tree().get_nodes_in_group("chainable"):
		if b is ExplosiveBody and conveyor.has(level.world_to_cell(b.global_position + Vector2(0, 18))):
			b.linear_velocity.x = move_toward(b.linear_velocity.x, conveyor_dir * CONVEYOR_SPEED, 400.0 * delta)

# --- Кадр ------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_time += delta
	if level == null:
		return
	if enabled:
		for d in desks:
			_tick_desk(d, delta)
		for g in gears:
			_tick_gear(g, delta)
		for w in winches:
			_tick_winch(w, delta)
		for l in lifts:
			_tick_lift(l, delta)
		_tick_conveyor(delta)
	_tick_bits(delta)
	queue_redraw()

func _tick_bits(delta: float) -> void:
	var keep: Array[Dictionary] = []
	for b in bits:
		b.t += delta
		match String(b.kind):
			"pebble":
				b.vel.y = minf(b.vel.y + 900.0 * delta, 500.0)
				b.pos += b.vel * delta
				var hit := false
				for h in heroes:
					if is_instance_valid(h) and not h.fired and (h.global_position + Vector2(0, -50)).distance_to(b.pos) <= 14.0:
						hit = true
						if morale != null:
							morale.damage(h, PEBBLE_MORALE, "pebble")
						_sfx.play("knock", 2.0)
						if gags != null:
							gags.fire("bonk", h.global_position, h, {"by": "pebble"})
						break
				if hit or level.is_solid(level.world_to_cell(b.pos + Vector2(0, 3))):
					continue
			"bigstamp":
				if b.pos.y < b.land:
					b.vel.y = minf(b.vel.y + 1400.0 * delta, 900.0)
					b.pos += b.vel * delta
					if b.pos.y >= b.land:
						b.pos.y = b.land
						_sfx.play("stamp", 0.7)
						var sh: Player = b.hero if is_instance_valid(b.get("hero")) else null
						if sh != null and gags != null:
							gags.fire("bonk", sh.global_position, sh, {"by": "stamp"})
			"note":
				b.pos += b.vel * delta
				b.pos.x += sin(b.t * 9.0) * 0.6
			"check":
				if b.pos.y < b.land:
					b.vel.y = minf(b.vel.y + 900.0 * delta, 600.0)
					b.pos += b.vel * delta
					if b.pos.y >= b.land:
						b.pos.y = b.land
						_sfx.play("pop", 1.0)
			"plane":
				var e: Dictionary = b.e
				var to: Vector2 = e.pos + Vector2(0, -16) if not e.is_empty() else b.from + Vector2(200, 0)
				var k := clampf(b.t / float(b.life), 0.0, 1.0)
				b.pos = b.from.lerp(to, k) + Vector2(0, -sin(k * PI) * 40.0)
				if k >= 1.0:
					bubbles.append({"e": e, "kind": "anger", "t": 0.0})
					_sfx.play("knock", 1.6)
					if budget != null:
						budget.fine("form")
					continue
			_:
				b.vel.y += 300.0 * delta
				b.pos += b.vel * delta
		if b.t < b.life:
			keep.append(b)
	bits = keep
	var kb: Array[Dictionary] = []
	for u in bubbles:
		u.t += delta
		if u.t < 1.4:
			kb.append(u)
	bubbles = kb

func _nearest_foreman(p: Vector2) -> Dictionary:
	if enemies == null:
		return {}
	var best := {}
	var bd := INF
	for e in enemies.of_kind("foreman"):
		var d: float = e.pos.distance_to(p)
		if d < bd:
			bd = d
			best = e
	return best

func _exclaim(h: Player) -> void:
	if h.has_node("Badge"):
		h.get_node("Badge").exclaim()

# --- Рисунок (заглушки кодом) ----------------------------------------------------

func _draw() -> void:
	for c in conveyor:
		_draw_belt(c)
	# Ленту-ограждение рисует тайл «tape» (art/tiles, BlockArt); заглушка — если атласов нет.
	if level.block_art == null:
		for c in tapes:
			_draw_tape(c)
	for w in winches:
		_draw_winch(w)
	for l in lifts:
		_draw_lift(l)
	for d in desks:
		_draw_desk(d)
	for g in gears:
		if g.state != "hidden":
			_draw_gear(g.pos, 1.0, _time * (3.0 if g.state == "slot" else 0.0) + (g.pos.x * 0.1 if g.state == "loose" else 0.0))
	for b in bits:
		_draw_bit(b)
	for u in bubbles:
		var e: Dictionary = u.e
		if e.is_empty():
			continue
		var at: Vector2 = e.pos + Vector2(0, -44 - u.t * 6.0)
		draw_circle(at, 10, Palette.OUTLINE)
		draw_circle(at, 9, Palette.WHITE)
		if u.kind == "ok":
			draw_polyline(PackedVector2Array([at + Vector2(-5, 0), at + Vector2(-1, 4), at + Vector2(5, -4)]), Palette.MORALE_GOOD, 3.0)
		else:
			for i in 3:
				var a := TAU * i / 3.0 + _time * 4.0
				draw_line(at, at + Vector2(cos(a), sin(a)) * 6.0, Palette.NO_BLAST, 2.5)

func _draw_belt(c: Vector2i) -> void:
	var o := Vector2(c) * T
	draw_rect(Rect2(o, Vector2(T, 7)), Palette.OUTLINE)
	draw_rect(Rect2(o + Vector2(0, 1), Vector2(T, 5)), Color("3a3540"))
	var ph := fposmod(belt_phase, 8.0)
	for i in range(-1, 5):
		var x := o.x + i * 8.0 + ph
		if x >= o.x and x <= o.x + T - 3:
			draw_rect(Rect2(Vector2(x, o.y + 2), Vector2(3, 3)), Palette.WARNING)
	# Ролики.
	for k in [6.0, T - 6.0]:
		draw_circle(o + Vector2(k, 16), 5, Palette.OUTLINE)
		draw_circle(o + Vector2(k, 16), 4, Palette.LEVER)
		var a := belt_phase * 0.4
		draw_line(o + Vector2(k, 16), o + Vector2(k, 16) + Vector2(cos(a), sin(a)) * 4.0, Palette.OUTLINE, 1.0)
	# Свисток: над лентой во время паузы.
	if conveyor_pause > 0.0 and c == conveyor.keys()[0]:
		var at := o + Vector2(16, -60)
		draw_rect(Rect2(at - Vector2(9, 4), Vector2(18, 8)).grow(1), Palette.OUTLINE)
		draw_rect(Rect2(at - Vector2(9, 4), Vector2(18, 8)), Palette.LEVER)
		draw_circle(at + Vector2(9, 0), 4, Palette.LEVER)
		for i in 3:
			draw_arc(at + Vector2(13, 0), 6.0 + i * 4.0, -0.6, 0.6, 6, Palette.WHITE, 1.5)
		# Стрелка нового направления.
		var d := -conveyor_dir
		draw_colored_polygon(PackedVector2Array([at + Vector2(d * 14, 14), at + Vector2(-d * 4, 8), at + Vector2(-d * 4, 20)]), Palette.WARNING)

func _draw_tape(c: Vector2i) -> void:
	var o := Vector2(c) * T
	# Два столбика и полосатая лента между ними.
	draw_rect(Rect2(o + Vector2(2, 2), Vector2(4, T - 2)), Palette.OUTLINE)
	draw_rect(Rect2(o + Vector2(T - 6, 2), Vector2(4, T - 2)), Palette.OUTLINE)
	for row in [8.0, 20.0]:
		for i in 6:
			var col := Palette.NO_BLAST if i % 2 == 0 else Palette.WHITE
			draw_rect(Rect2(o + Vector2(2 + i * 4.7, row), Vector2(4.7, 5)), col)

func _draw_desk(d: Dictionary) -> void:
	var p: Vector2 = d.pos
	if ObjectArt.has("form_desk"):
		ObjectArt.draw(self, "form_desk_closed" if d.state == "closed" else "form_desk", p)
		_draw_desk_extras(d, p)
		return
	# Будка-окошко.
	var booth := Rect2(p + Vector2(-16, -52), Vector2(32, 52))
	draw_rect(booth.grow(1), Palette.OUTLINE)
	draw_rect(booth, Palette.WOOD_DARK)
	var win := Rect2(p + Vector2(-11, -46), Vector2(22, 18))
	draw_rect(win, Palette.BG_FAR)
	if d.state == "closed":
		# Шторка «обед»: опущена, на ней кружка.
		draw_rect(win, Palette.LEVER)
		for i in 4:
			draw_line(win.position + Vector2(0, 4 + i * 4), win.position + Vector2(22, 4 + i * 4), Palette.MECHANISM_DARK, 1.0)
		var m := win.get_center()
		draw_rect(Rect2(m + Vector2(-4, -3), Vector2(7, 7)), Palette.MUG)
		draw_arc(m + Vector2(4, 0), 2.5, -1.4, 1.4, 6, Palette.MUG, 1.5)
		for i in 2:
			draw_arc(m + Vector2(-2 + i * 3, -6 - sin(_time * 3.0 + i) * 1.5), 2.0, PI, TAU, 5, Palette.WHITE, 1.0)
	else:
		# В окошке — чиновник-крот (одни глаза и очки).
		draw_circle(win.get_center() + Vector2(0, 4), 7, Palette.MOLE)
		draw_circle(win.get_center() + Vector2(-3, 2), 2.5, Palette.WHITE)
		draw_circle(win.get_center() + Vector2(3, 2), 2.5, Palette.WHITE)
	# Полка и печать на полке.
	draw_rect(Rect2(p + Vector2(-18, -28), Vector2(36, 4)), Palette.WOOD)
	if d.state != "stamp":
		draw_rect(Rect2(p + Vector2(8, -34), Vector2(6, 6)), Palette.STAMP_HANDLE)
		draw_rect(Rect2(p + Vector2(6, -30), Vector2(10, 2)), Palette.STAMP_RED)
	# Табличка над окошком: бланк с цифрами 27 (цифры можно).
	var sign := Rect2(p + Vector2(-12, -62), Vector2(24, 10))
	draw_rect(sign.grow(1), Palette.OUTLINE)
	draw_rect(sign, Palette.PAPER)
	_draw_digits(sign.position + Vector2(5, 2), "27", Palette.OUTLINE)
	_draw_desk_extras(d, p)

## Подсказка над окошком и бланк (поверх и заглушки, и арта).
func _draw_desk_extras(d: Dictionary, p: Vector2) -> void:
	# Подсказка: открыто и рядом герой — мигает рука-«нажми».
	if d.state == "open":
		var near := false
		for h in heroes:
			if is_instance_valid(h) and not desk_near(h).is_empty():
				near = true
		if near or fmod(_time, 2.0) < 0.3:
			_draw_form_icon(p + Vector2(0, -78 - absf(sin(_time * 4.0)) * 3.0), 0.7)
	elif d.state in ["form", "stamp", "fail", "ok"] and not (d.state == "ok" and d.t > RESULT_TIME):
		_draw_form(d)

## Бланк над окошком: поля-пиктограммы, шкала, штамп.
func _draw_form(d: Dictionary) -> void:
	var c: Vector2 = d.pos + Vector2(0, -110)
	var paper := Rect2(c - Vector2(38, 30), Vector2(76, 60))
	var burn := 0.0
	if d.state == "fail" and d.variant == "burn":
		burn = clampf(d.t / 0.9, 0.0, 1.0)
	if d.state == "fail" and d.variant == "plane":
		return
	draw_rect(paper.grow(1), Palette.OUTLINE)
	draw_rect(paper, Palette.PAPER.lerp(Palette.OUTLINE, burn * 0.7))
	if burn > 0.0:
		for i in 5:
			var fx := paper.position.x + 8 + i * 15
			draw_colored_polygon(PackedVector2Array([Vector2(fx - 5, paper.end.y), Vector2(fx + 5, paper.end.y),
				Vector2(fx, paper.end.y - 10 - burn * 30 - sin(_time * 12.0 + i) * 4)]), Palette.DYNAMITE)
	# Поля: три клеточки, пиктограммы появляются по очереди.
	var filled := 3 if d.state != "form" else int(clampf(d.t / FIELDS_TIME * 3.0, 0.0, 3.0))
	for i in 3:
		var box := Rect2(paper.position + Vector2(6 + i * 23, 6), Vector2(18, 18))
		draw_rect(box, Palette.OUTLINE, false, 1.0)
		if i < filled:
			var m := box.get_center()
			match i:
				0:   # лицо подавшего
					var h = d.hero
					var col := Palette.BUILDER_HELMET if h is Builder else Palette.DEMOLISHER_HELMET
					draw_circle(m + Vector2(0, 2), 6, Palette.SKIN)
					draw_rect(Rect2(m + Vector2(-7, -6), Vector2(14, 5)), col)
				1:   # шашка
					draw_rect(Rect2(m + Vector2(-2, -6), Vector2(5, 12)), Palette.DYNAMITE)
					draw_line(m + Vector2(0, -6), m + Vector2(3, -9), Palette.OUTLINE, 1.0)
				2:   # каска
					draw_arc(m + Vector2(0, 3), 6.0, PI, TAU, 8, Palette.WARNING, 4.0)
	# Шкала и штамп.
	var bar := Rect2(paper.position + Vector2(6, 34), Vector2(64, 8))
	draw_rect(bar, Palette.MORALE_LOW)
	draw_rect(Rect2(bar.position + Vector2(bar.size.x * GREEN.x, 0), Vector2(bar.size.x * (GREEN.y - GREEN.x), bar.size.y)), Palette.MORALE_GOOD)
	draw_rect(bar, Palette.OUTLINE, false, 1.0)
	var x: float = needle_pos(d) if d.state == "form" else float(d.get("stamp_x", 0.0))
	var sx := bar.position.x + bar.size.x * x
	var drop := 0.0
	if d.state == "form":
		drop = -6.0
	elif d.state == "stamp":
		drop = -6.0 + clampf(d.t / STAMP_TIME, 0.0, 1.0) * 10.0
	else:
		drop = 4.0
	if d.state != "form" or d.t >= FIELDS_TIME:
		var st := Vector2(sx, bar.position.y + drop)
		draw_rect(Rect2(st + Vector2(-2, -14), Vector2(4, 9)), Palette.STAMP_HANDLE)
		draw_rect(Rect2(st + Vector2(-5, -6), Vector2(10, 5)), Palette.STAMP_RED)
	if d.state in ["ok", "fail"] and burn < 0.5:
		var mark := Vector2(sx, bar.end.y + 7)
		draw_circle(mark, 6, Palette.MORALE_GOOD if d.state == "ok" else Palette.STAMP_RED)

func _draw_form_icon(at: Vector2, s: float) -> void:
	var r := Rect2(at - Vector2(9, 11) * s, Vector2(18, 22) * s)
	draw_rect(r.grow(1), Palette.OUTLINE)
	draw_rect(r, Palette.PAPER)
	for i in 3:
		draw_line(r.position + Vector2(3, 5 + i * 5) * s, r.position + Vector2(15, 5 + i * 5) * s, Palette.LEVER, 1.0)
	draw_circle(r.end - Vector2(3, 3) * s, 4 * s, Palette.STAMP_RED)

func _draw_winch(w: Dictionary) -> void:
	var p: Vector2 = w.pos
	var l: Dictionary = w.lift
	var art := ObjectArt.has("winch")
	if art:
		ObjectArt.draw(self, "winch", p)
	else:
		var box := Rect2(p + Vector2(-14, -30), Vector2(28, 30))
		draw_rect(box.grow(1), Palette.OUTLINE)
		draw_rect(box, Palette.MECHANISM)
		# Барабан с тросом.
		draw_circle(p + Vector2(0, -38), 10, Palette.OUTLINE)
		draw_circle(p + Vector2(0, -38), 9, Palette.MECHANISM_DARK)
	if not l.is_empty() and not l.cable_cut:
		draw_line(p + Vector2(0, -48), Vector2(l.x, l.top_y - T * 2), Palette.ROPE, 1.5)
	# Тормоз — красная колодка (её можно взорвать; на арте она уже нарисована).
	if not art and not l.is_empty() and not l.cable_cut:
		draw_rect(Rect2(p + Vector2(10, -44), Vector2(6, 12)), Palette.NO_BLAST)
	# Гнездо для шестерёнки.
	if w.state == "broken":
		var at := p + Vector2(0, -38)
		draw_arc(at, 6, 0, TAU, 10, Palette.WARNING, 1.5)
		if fmod(_time, 1.0) < 0.6:
			# Значок «нет детали»: шестерёнка с вопросом над лебёдкой.
			_draw_gear(p + Vector2(0, -70), 0.8, 0.0)
			draw_line(p + Vector2(-8, -78), p + Vector2(8, -62), Palette.NO_BLAST, 2.5)
	elif w.state == "slot":
		# Закрепить может только Гвоздев: значок гаечного ключа и жёлтая каска.
		var at := p + Vector2(0, -70)
		draw_circle(at, 11, Palette.OUTLINE)
		draw_circle(at, 10, Palette.WHITE)
		draw_rect(Rect2(at + Vector2(-7, -3), Vector2(14, 5)), Palette.BUILDER_HELMET)
		draw_line(at + Vector2(-6, 6), at + Vector2(6, 4), Palette.LEVER, 3.0)
		var k := clampf(float(w.progress) / REPAIR_TIME, 0.0, 1.0)
		draw_rect(Rect2(p + Vector2(-14, 4), Vector2(28, 4)), Palette.OUTLINE)
		draw_rect(Rect2(p + Vector2(-14, 4), Vector2(28 * k, 4)), Palette.MORALE_GOOD)

func _draw_lift(l: Dictionary) -> void:
	var y: float = l.y + (sin(_time * 40.0) * 2.0 if l.bump > 0.0 else 0.0)
	var x: float = l.x
	# Трос до верха шахты.
	if not l.cable_cut:
		draw_line(Vector2(x, l.top_y - T * 2), Vector2(x, y - T * 2 - 6), Palette.ROPE, 2.0)
	else:
		draw_line(Vector2(x, l.top_y - T * 2), Vector2(x + sin(_time * 3.0) * 6.0, l.top_y - T), Palette.ROPE, 2.0)
	# Кабина-клеть: пол, стойки, крыша.
	var w := T * 3 - 2
	if ObjectArt.draw(self, "lift", Vector2(x, y + 10)):
		_draw_lift_panel(l, Vector2(x + w * 0.5 - 2, y - 40))
		return
	draw_rect(Rect2(Vector2(x - w * 0.5, y), Vector2(w, 10)).grow(1), Palette.OUTLINE)
	draw_rect(Rect2(Vector2(x - w * 0.5, y), Vector2(w, 10)), Palette.MECHANISM)
	for sx in [-w * 0.5, w * 0.5 - 4]:
		draw_rect(Rect2(Vector2(x + sx, y - T * 2 - 6), Vector2(4, T * 2 + 6)), Palette.MECHANISM_DARK)
	draw_rect(Rect2(Vector2(x - w * 0.5, y - T * 2 - 8), Vector2(w, 5)), Palette.MECHANISM_DARK)
	_draw_lift_panel(l, Vector2(x + w * 0.5 - 2, y - 40))

## Пульт на стойке лифта: состояние пиктограммой.
func _draw_lift_panel(l: Dictionary, panel: Vector2) -> void:
	draw_rect(Rect2(panel - Vector2(9, 9), Vector2(18, 18)).grow(1), Palette.OUTLINE)
	draw_rect(Rect2(panel - Vector2(9, 9), Vector2(18, 18)), Palette.BG_FAR)
	match String(l.state):
		"broken":
			_draw_gear(panel, 0.6, 0.0)
			draw_line(panel + Vector2(-7, -7), panel + Vector2(7, 7), Palette.NO_BLAST, 2.0)
		"pending":
			# Песочные часы — «на согласовании».
			var k := fmod(_time * 0.5, 1.0)
			draw_colored_polygon(PackedVector2Array([panel + Vector2(-6, -7), panel + Vector2(6, -7), panel]), Palette.WARNING.darkened(k * 0.5))
			draw_colored_polygon(PackedVector2Array([panel + Vector2(-6, 7), panel + Vector2(6, 7), panel]), Palette.WARNING.darkened(0.5 - k * 0.5))
		"ready":
			var b := absf(sin(_time * 5.0)) * 2.0
			draw_colored_polygon(PackedVector2Array([panel + Vector2(0, -7 - b), panel + Vector2(-6, 2 - b), panel + Vector2(6, 2 - b)]), Palette.MORALE_GOOD)
		"wrong_down", "wrong_pause", "sag":
			draw_colored_polygon(PackedVector2Array([panel + Vector2(0, 7), panel + Vector2(-6, -2), panel + Vector2(6, -2)]), Palette.NO_BLAST)
		"stuck":
			# Застрял: лампочка мигает красным и жёлтым.
			draw_circle(panel, 5, Palette.NO_BLAST if fmod(_time * 4.0, 1.0) < 0.5 else Palette.WARNING)
		_:
			draw_circle(panel, 5, Palette.MORALE_GOOD)

func _draw_gear(at: Vector2, s: float, rot: float) -> void:
	if ObjectArt.draw(self, "gear", at, rot, false, Color.WHITE, s):
		return
	var pts := PackedVector2Array()
	for i in 16:
		var a := TAU * i / 16.0 + rot
		var r := (8.0 if i % 2 == 0 else 6.0) * s
		pts.append(at + Vector2(cos(a), sin(a)) * r)
	draw_colored_polygon(pts, Palette.WARNING)
	pts.append(pts[0])
	draw_polyline(pts, Palette.OUTLINE, 1.0)
	draw_circle(at, 2.5 * s, Palette.OUTLINE)

func _draw_bit(b: Dictionary) -> void:
	match String(b.kind):
		"pebble":
			draw_circle(b.pos, 3.5, Palette.OUTLINE)
			draw_circle(b.pos, 2.5, Palette.STONE)
		"check":
			var p: Vector2 = b.pos
			var a := clampf(2.0 - b.t * 1.4, 0.0, 1.0) if b.t > 0.7 else 1.0
			var col := Palette.MORALE_GOOD
			col.a = a
			draw_polyline(PackedVector2Array([p + Vector2(-16, 0), p + Vector2(-5, 12), p + Vector2(18, -14)]), Color(0, 0, 0, a), 9.0)
			draw_polyline(PackedVector2Array([p + Vector2(-16, 0), p + Vector2(-5, 12), p + Vector2(18, -14)]), col, 6.0)
		"plane":
			var p: Vector2 = b.pos
			var d := 1.0 if (b.e.is_empty() or b.e.pos.x >= b.from.x) else -1.0
			draw_colored_polygon(PackedVector2Array([p + Vector2(10 * d, 0), p + Vector2(-8 * d, -6), p + Vector2(-4 * d, 0), p + Vector2(-8 * d, 5)]), Palette.PAPER)
			draw_polyline(PackedVector2Array([p + Vector2(10 * d, 0), p + Vector2(-8 * d, -6), p + Vector2(-4 * d, 0), p + Vector2(-8 * d, 5), p + Vector2(10 * d, 0)]), Palette.OUTLINE, 1.0)
		"ash":
			draw_rect(Rect2(b.pos, Vector2(3, 3)), Palette.OUTLINE.lightened(0.2))
		"note":
			# Нотка «лифтовой музыки».
			var c := Color(Palette.WHITE, clampf(1.0 - b.t / float(b.life), 0.0, 1.0))
			draw_circle(b.pos, 3.0, c)
			draw_line(b.pos + Vector2(2.5, 0), b.pos + Vector2(2.5, -10), c, 1.5)
			draw_line(b.pos + Vector2(2.5, -10), b.pos + Vector2(7, -7), c, 1.5)
		"bigstamp":
			# Огромный штамп «отказ»: ручка, колодка, красный крест на подошве.
			var p: Vector2 = b.pos
			var a := clampf((float(b.life) - b.t) * 3.0, 0.0, 1.0)
			draw_rect(Rect2(p + Vector2(-5, -30), Vector2(10, 16)), Color(Palette.STAMP_HANDLE, a))
			draw_circle(p + Vector2(0, -32), 8.0, Color(Palette.STAMP_HANDLE, a))
			draw_rect(Rect2(p + Vector2(-22, -14), Vector2(44, 14)).grow(1), Color(Palette.OUTLINE, a))
			draw_rect(Rect2(p + Vector2(-22, -14), Vector2(44, 14)), Color(Palette.STAMP_RED, a))
			draw_line(p + Vector2(-8, -12), p + Vector2(8, -2), Color(Palette.WHITE, a), 2.0)
			draw_line(p + Vector2(8, -12), p + Vector2(-8, -2), Color(Palette.WHITE, a), 2.0)
		"tape":
			var p: Vector2 = b.pos
			var r: float = b.t * b.spin
			for i in 4:
				var col := Palette.NO_BLAST if i % 2 == 0 else Palette.WHITE
				var q := p + Vector2(cos(r), sin(r)) * (i * 5.0 - 10.0)
				draw_rect(Rect2(q - Vector2(2.5, 2.5), Vector2(5, 5)), col)

## Простые цифры из палочек (для таблички «27»).
func _draw_digits(at: Vector2, s: String, col: Color) -> void:
	var segs := {"2": [[0, 0, 4, 0], [4, 0, 4, 3], [4, 3, 0, 3], [0, 3, 0, 6], [0, 6, 4, 6]],
		"7": [[0, 0, 4, 0], [4, 0, 1, 6]]}
	for i in s.length():
		for sg in segs.get(s[i], []):
			draw_line(at + Vector2(i * 7 + sg[0], sg[1]), at + Vector2(i * 7 + sg[2], sg[3]), col, 1.2)
