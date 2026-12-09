## Этап 11. Враги (docs/GDD.md, раздел 7E): крот-прораб «K» и летучий аудитор «A».
## Враги никого не убивают и не мешают пройти комнату: сквозь них можно ходить,
## штрафы идут только в рейтинг (Budget), инструменты и запас не трогаются.
##
## Крот-прораб «K» — сидит в своей «конторе» (там, где его поставили в Tiled)
## и штампует бумажки. Заметил нарушение рядом (взрыв, обрушение, сломанную
## постройку) — подпрыгивает с «!», бежит к виновнику (кто бросил шашку, иначе
## ближайший герой), тычет бланком в лицо: из кармана героя сыплются монетки,
## штраф «foreman». Потом убегает в контору, оглядываясь.
##   Усиление: каждое новое нарушение, пока он бежит, — ещё один лист в бланке
##   (бланк толще, штраф больше; не больше 3 листов).
##   Не может добежать (стена, высоко, далеко) — ныряет под землю, бугорок
##   земли ползёт к герою, и крот выныривает прямо рядом с ним.
##   Киркой копать можно сколько угодно — тихая работа его не волнует.
## Летучий аудитор «A» — висит под потолком со счётами. Когда что-то рушится
## рядом (взрыв, разрушенные взрывом блоки, обрушение, сломанные постройки),
## подлетает поближе и пересчитывает каждый блок по костяшке: чем больше
## насчитал, тем быстрее щёлкают костяшки и сильнее он потеет. Насчитал break_at — счёты ломаются (костяшки
## во все стороны, штраф «audit»), аудитор падает в обморок прямо на голову
## ближайшему герою (мораль −bonk, запасная каска спасает), лежит со звёздочками,
## достаёт из кармана новые счёты и улетает на место. Через 5 с тишины счёт
## потихоньку обнуляется.
## Общее правило «взрыв рвёт бумаги»: попал взрывом по врагу — его бумаги пропали.
## Прораб кувыркается, бланки разлетаются по всей комнате, его штраф отменён,
## дальше он ходит с пластырем. Аудитор кувыркается, счёты разлетаются, счёт
## обнулён (и падая, он тоже может свалиться кому-нибудь на голову).
##
## Настройки — свойства объекта в Tiled (у тайлов «K» и «A» в наборе «Объекты»
## они уже есть со значениями по умолчанию, их можно поменять у любого врага):
##   K: range (тайлы, откуда замечает нарушения), fine (штраф за один лист),
##      rest (сколько секунд отдыхает в конторе после штрафа), speed (тайлов в секунду);
##   A: range (тайлы), break_at (сколько насчитать до поломки счётов),
##      fine (штраф за сломанные счёты), bonk (сколько морали снимает падение на голову).
## Рисуются кодом (заглушки), арт подключится позже.
class_name Enemies
extends Node2D

## Прораб вручил бланк (amount — штраф).
signal fined(enemy: Dictionary, hero: Player, amount: int)
## Аудитор досчитался: счёты сломались.
signal abacus_broken(enemy: Dictionary)
## Аудитор упал герою на голову.
signal bonked(enemy: Dictionary, hero: Player)
## Взрыв попал по врагу (by — кто устроил взрыв). cancelled — штраф прораба отменён.
signal blasted(enemy: Dictionary, by: Node, cancelled: bool)

const DEFAULTS := {
	"foreman": {"range": 10.0, "fine": 2, "rest": 5.0, "speed": 4.5},
	"auditor": {"range": 10.0, "break_at": 12, "fine": 3, "bonk": 10.0},
}
const GRAVITY := 1400.0
const MAX_FALL := 620.0
const MOLE_HALF := 9.0
const MOLE_H := 22.0
## Прораб вручает бланк, когда он ближе стольких пикселей к герою.
const SERVE_DIST := 30.0
const SERVE_TIME := 1.3
const POKE_AT := 0.4
const ALARM_TIME := 0.45
const MAX_PAGES := 3
## Нарушения ближе по времени считаются одним (взрыв и обрушение от него).
const INCIDENT_GAP := 0.6
## Не продвинулся за столько секунд — ныряет под землю.
const STUCK_TIME := 0.7
const TUNNEL_SPEED := 260.0
const DIG_TIME := 0.45
const DAZED_TIME := 2.0
## Аудитор: счёт обнуляется после стольких секунд тишины.
const CALM_AFTER := 5.0
const AUDITOR_DRIFT := 70.0
const BREAK_TIME := 0.8
## Попадание взрывом: ближе radius * BLAST_HIT + BLAST_PAD.
const BLAST_HIT := 1.0
const BLAST_PAD := 10.0

var level: LevelLoader
var heroes: Array = []
var budget: Budget
var morale: Morale
var gags: GagSystem
## Выключено — враги замирают (герои ушли в выход, идёт отчёт).
var enabled := true
## Этап 12: «Форма 27-Б» подана — за взрывы прорабы не штрафуют (за обрушение
## и сломанные постройки — как обычно). Ставит scripts/world/Machines.gd.
var permit := false
## Враги: словари {kind, cell, home, pos, vel, state, t, face, ...}.
var enemies: Array[Dictionary] = []
## Разлетевшиеся бланки, монетки, костяшки, перья: {kind, p, v, t, life, rot, spin}.
var bits: Array[Dictionary] = []
## Все состояния, в которых побывали враги (для автотестов): "foreman:tunnel"...
var seen_states := {}

var _time := 0.0
var _sfx: SfxBank

func setup(lvl: LevelLoader, hero_list: Array, ex: ExplosionSystem, stab: StabilitySystem,
		sup: Supports, bud: Budget, mor: Morale, gag: GagSystem) -> void:
	level = lvl
	heroes = hero_list
	budget = bud
	morale = mor
	gags = gag
	z_index = 4
	_sfx = SfxBank.new().setup(["knock", "pickup", "click", "pop", "boing", "thud", "whoosh", "crumble", "squeak", "ding", "calc"], -7.0)
	add_child(_sfx)
	enemies.clear()
	for cell in level.markers.get("K", []):
		add_enemy("foreman", cell)
	for cell in level.markers.get("A", []):
		add_enemy("auditor", cell)
	if ex != null:
		ex.blasted.connect(_on_blast)
	if stab != null:
		stab.collapsed.connect(func(cell, _t): _on_incident(level.cell_center(cell), null, 1, "collapse"))
	if sup != null:
		sup.broken.connect(func(kind, cells):
			if kind != "fragile" and kind != "rotten" and not cells.is_empty():
				_on_incident(level.cell_center(cells[0]), null, 2, "property"))
	level.block_broken.connect(func(cell, _t, cause, _from):
		if cause == "explosion":
			_count_auditors(level.cell_center(cell), 1))

## Поставить врага в клетку (так же делает загрузчик). Свойства — из Tiled.
func add_enemy(kind: String, cell: Vector2i) -> Dictionary:
	var cfg: Dictionary = DEFAULTS[kind].duplicate()
	var p: Dictionary = level.object_props.get(cell, {})
	for k in cfg:
		if p.has(k):
			cfg[k] = float(p[k]) if cfg[k] is float else int(p[k])
	var e := {"kind": kind, "cell": cell, "cfg": cfg, "state": "", "t": 0.0, "face": -1,
		"vel": Vector2.ZERO, "rot": 0.0, "spin": 0.0}
	if kind == "foreman":
		var feet := Vector2((cell.x + 0.5) * Palette.TILE, (cell.y + 1) * Palette.TILE)
		e.home = feet
		e.pos = feet
		e.target = null
		e.pages = 0
		e.cooldown = 0.0
		e.bandage = false
		e.last_incident = -10.0
		e.stuck_t = 0.0
		e.best_x = feet.x
		e.goal = "fine"
	else:
		var c := level.cell_center(cell)
		e.home = c
		e.pos = c
		e.tally = 0
		e.pending = 0
		e.progress = 0.0
		e.calm = 0.0
		e.focus_x = c.x
		e.beads = 0.0
		e.target = null
	_set_state(e, "office" if kind == "foreman" else "hover")
	enemies.append(e)
	return e

## Этап 12в: капкан Гвоздева (scripts/logic/TrapLogic.gd) поймал прораба — стоит
## seconds секунд, никого не штрафует. Ударить его — бумаги разлетаются (как от взрыва).
func trap(e: Dictionary, seconds: float) -> void:
	e.vel = Vector2.ZERO
	e.trap_time = seconds
	_set_state(e, "trapped")

func is_trapped(e: Dictionary) -> bool:
	return e.state == "trapped"

## Удар киркой по пойманному прорабу: бумаги разлетаются, штраф отменён.
func whack(e: Dictionary, by: Node) -> void:
	var from: Vector2 = _center(e) + Vector2(-signf(_center(e).x - by.global_position.x) * 12.0, 0)
	_blast_hit(e, from, by)

func of_kind(kind: String) -> Array:
	return enemies.filter(func(e): return e.kind == kind)

## Скорость щёлканья костяшек (костяшек в секунду): растёт со счётом.
func bead_rate(e: Dictionary) -> float:
	return 1.5 + float(e.tally) * 1.4

func _set_state(e: Dictionary, s: String) -> void:
	e.state = s
	e.t = 0.0
	seen_states["%s:%s" % [e.kind, s]] = true

# --- События мира --------------------------------------------------------------

func _on_blast(at: Vector2, radius: float, by: Node) -> void:
	if not enabled:
		return
	var hit_any := false
	for e in enemies:
		if _visible(e) and _center(e).distance_to(at) <= radius * BLAST_HIT + BLAST_PAD:
			_blast_hit(e, at, by)
			hit_any = true
	_on_incident(at, by, 2, "explosion", hit_any)

## Нарушение рядом: прорабы замечают, аудиторы считают.
func _on_incident(at: Vector2, by: Node, weight: int, _why: String, skip_hit := false) -> void:
	if not enabled:
		return
	_count_auditors(at, weight)
	for e in enemies:
		if e.kind != "foreman":
			continue
		if skip_hit and e.state in ["blasted", "dazed"]:
			continue
		if permit and _why == "explosion":
			continue
		if e.pos.distance_to(at) > float(e.cfg.range) * Palette.TILE:
			continue
		_notice(e, at, by)

func _notice(e: Dictionary, at: Vector2, by: Node) -> void:
	var fresh: bool = _time - float(e.last_incident) > INCIDENT_GAP
	e.last_incident = _time
	match String(e.state):
		"office":
			if float(e.cooldown) > 0.0:
				return
			var culprit = by if (by is Player and not by.fired) else _nearest_hero(at, INF)
			if culprit == null:
				return
			e.target = culprit
			e.pages = 1
			e.face = 1 if culprit.global_position.x > e.pos.x else -1
			_set_state(e, "alarm")
			_sfx.play("ding", 1.3)
		"alarm", "run", "dig", "tunnel", "emerge":
			if fresh:
				e.pages = mini(int(e.pages) + 1, MAX_PAGES)
				_sfx.play("click", 1.2 + 0.1 * int(e.pages))
		"serve":
			if fresh and e.t < POKE_AT:
				e.pages = mini(int(e.pages) + 1, MAX_PAGES)

func _count_auditors(at: Vector2, n: int) -> void:
	if not enabled:
		return
	for e in enemies:
		if e.kind != "auditor" or not (e.state in ["hover", "count"]):
			continue
		if e.pos.distance_to(at) > float(e.cfg.range) * Palette.TILE:
			continue
		# Насчитанное он не узнаёт мгновенно, а пересчитывает на счётах по одной
		# костяшке: чем больше уже насчитал, тем быстрее щёлкает (bead_rate).
		e.pending = int(e.pending) + n
		e.calm = 0.0
		e.focus_x = at.x
		if e.state == "hover":
			_set_state(e, "count")

func _blast_hit(e: Dictionary, at: Vector2, by: Node) -> void:
	var dir := signf(_center(e).x - at.x)
	if dir == 0.0:
		dir = 1.0
	var cancelled := false
	if e.kind == "foreman":
		cancelled = e.state in ["alarm", "run", "dig", "tunnel", "emerge"] or (e.state == "serve" and e.t < POKE_AT) \
			or (e.state == "trapped" and int(e.pages) > 0)
		e.pages = 0
		e.target = null
		for i in 14:
			_bit("paper", _center(e), Vector2(randf_range(-260, 260), randf_range(-380, -120)), randf_range(3.5, 5.5))
	else:
		e.tally = 0
		e.pending = 0
		for i in 10:
			_bit("bead", _center(e), Vector2(randf_range(-220, 220), randf_range(-260, -40)), 1.6)
		for i in 5:
			_bit("feather", _center(e), Vector2(randf_range(-120, 120), randf_range(-160, -40)), 2.5)
	e.vel = Vector2(dir * 240.0, -340.0)
	e.spin = dir * 14.0
	_set_state(e, "blasted")
	_sfx.play("whoosh", 1.2)
	blasted.emit(e, by, cancelled)
	if gags != null:
		gags.fire("enemy_blasted", _center(e), by if by is Player else null, {"enemy": e.kind, "cancelled": cancelled})

func _break_abacus(e: Dictionary) -> void:
	e.pending = 0
	_set_state(e, "broken")
	for i in 12:
		_bit("bead", e.pos + Vector2(0, 12), Vector2(randf_range(-200, 200), randf_range(-240, -30)), 1.8)
	_sfx.play("pop", 0.8)
	_sfx.play("crumble", 1.4)
	if budget != null:
		budget.fine("audit", 1, int(e.cfg.fine))
	abacus_broken.emit(e)
	if gags != null:
		var h := _nearest_hero(e.pos, INF)
		gags.fire("abacus_broken", e.pos, h, {"enemy": "auditor"})

# --- Кадр ----------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_time += delta
	if enabled:
		for e in enemies:
			e.t += delta
			if e.kind == "foreman":
				_tick_foreman(e, delta)
			else:
				_tick_auditor(e, delta)
	_tick_bits(delta)
	queue_redraw()

func _tick_foreman(e: Dictionary, delta: float) -> void:
	var speed: float = float(e.cfg.speed) * Palette.TILE
	if e.cooldown > 0.0:
		e.cooldown = maxf(e.cooldown - delta, 0.0)
	var tgt = e.target
	if tgt != null and (not is_instance_valid(tgt) or tgt.fired) and e.state in ["alarm", "run", "dig", "tunnel", "emerge", "serve"]:
		_go_home(e)
		return
	match String(e.state):
		"office":
			_fall_only(e, delta)
		"alarm":
			if e.t >= ALARM_TIME:
				_start_run(e, "fine")
		"run":
			var goal: Vector2 = _goal_pos(e)
			var dx: float = goal.x - e.pos.x
			e.face = 1 if dx > 0.0 else -1
			if e.goal == "fine" and absf(dx) <= SERVE_DIST and absf(goal.y - e.pos.y) <= 26.0 and _on_floor(e.pos):
				_set_state(e, "serve")
				return
			if e.goal == "home" and absf(dx) <= 4.0 and absf(goal.y - e.pos.y) <= 8.0:
				e.pos = e.home
				e.target = null
				_set_state(e, "office")
				return
			_walk(e, signf(dx) if absf(dx) > 2.0 else 0.0, speed, delta)
			# Застрял или цель высоко/низко — под землю.
			if absf(e.pos.x - float(e.best_x)) >= 6.0:
				e.best_x = e.pos.x
				e.stuck_t = 0.0
			else:
				e.stuck_t += delta
			var unreachable: bool = absf(dx) < 48.0 and absf(goal.y - e.pos.y) > 40.0
			if (e.stuck_t >= STUCK_TIME or unreachable) and _on_floor(e.pos):
				_start_dig(e)
			if e.pos.y > level.pixel_rect().end.y + 64.0:
				e.pos = e.home
				e.vel = Vector2.ZERO
		"dig":
			if e.t >= DIG_TIME:
				var to := _emerge_spot(e)
				e.tunnel_from = e.pos
				e.tunnel_to = to
				e.tunnel_len = maxf(e.pos.distance_to(to) / TUNNEL_SPEED, 0.35)
				_set_state(e, "tunnel")
		"tunnel":
			var k: float = clampf(e.t / float(e.tunnel_len), 0.0, 1.0)
			e.pos = (e.tunnel_from as Vector2).lerp(e.tunnel_to, k)
			if int(e.t * 10.0) % 2 == 0 and randf() < 0.5:
				_bit("dirt", e.pos, Vector2(randf_range(-60, 60), randf_range(-120, -40)), 0.5)
			if k >= 1.0:
				_set_state(e, "emerge")
				_sfx.play("pop", 0.9)
		"emerge":
			if e.t >= 0.35:
				_start_run(e, e.goal)
		"serve":
			if tgt != null:
				e.face = 1 if tgt.global_position.x > e.pos.x else -1
			if e.t >= POKE_AT and not e.get("poked", false):
				e.poked = true
				_poke(e)
			if e.t >= SERVE_TIME:
				e.poked = false
				e.cooldown = float(e.cfg.rest)
				_go_home(e)
		"blasted":
			e.rot += e.spin * delta
			e.vel.y = minf(e.vel.y + GRAVITY * delta, MAX_FALL)
			e.vel.x = move_toward(e.vel.x, 0.0, 120.0 * delta)
			_move_body(e, delta)
			if e.t > 0.2 and _on_floor(e.pos) and e.vel.y >= 0.0:
				e.rot = 0.0
				e.bandage = true
				_sfx.play("thud", 1.1)
				_set_state(e, "dazed")
			elif e.pos.y > level.pixel_rect().end.y + 64.0:
				e.pos = e.home
				e.rot = 0.0
				e.bandage = true
				_set_state(e, "dazed")
		"dazed":
			_fall_only(e, delta)
			if e.t >= DAZED_TIME:
				e.cooldown = float(e.cfg.rest) * 2.0
				_go_home(e)
		"trapped":
			# Этап 12в: в капкане — стоит и дёргает ногой; вырвался — домой.
			_fall_only(e, delta)
			if e.t >= float(e.get("trap_time", 6.0)):
				e.cooldown = float(e.cfg.rest)
				_go_home(e)

func _start_run(e: Dictionary, goal: String) -> void:
	e.goal = goal
	e.stuck_t = 0.0
	e.best_x = e.pos.x
	_set_state(e, "run")

func _go_home(e: Dictionary) -> void:
	e.target = null
	e.pages = 0
	if e.pos.distance_to(e.home) <= 4.0:
		e.pos = e.home
		_set_state(e, "office")
	else:
		_start_run(e, "home")

func _start_dig(e: Dictionary) -> void:
	_set_state(e, "dig")
	_sfx.play("crumble", 1.6)
	for i in 6:
		_bit("dirt", e.pos, Vector2(randf_range(-90, 90), randf_range(-160, -60)), 0.6)

func _goal_pos(e: Dictionary) -> Vector2:
	if e.goal == "home":
		return e.home
	var tgt = e.target
	if tgt == null or not is_instance_valid(tgt):
		return e.home
	return tgt.global_position

## Куда вынырнуть: рядом с героем (со стороны, откуда крот шёл), на полу под ним.
func _emerge_spot(e: Dictionary) -> Vector2:
	var goal := _goal_pos(e)
	if e.goal == "home":
		return e.home
	var side := -1.0 if e.pos.x < goal.x else 1.0
	for off in [side * 22.0, -side * 22.0, 0.0]:
		var x: float = goal.x + off
		var floor_y := _floor_below(Vector2(x, goal.y - 4.0))
		if not is_nan(floor_y) and absf(floor_y - goal.y) <= 64.0:
			return Vector2(x, floor_y)
	return goal

## Верх ближайшего пола под точкой (NAN — нет пола в 10 клетках).
func _floor_below(p: Vector2) -> float:
	var c := level.world_to_cell(p)
	if level.is_solid(c):
		return NAN
	for dy in range(0, 10):
		var below := c + Vector2i(0, dy + 1)
		if level.is_solid(below):
			return float(below.y * Palette.TILE)
	return NAN

func _poke(e: Dictionary) -> void:
	var h: Player = e.target
	var amount: int = int(e.cfg.fine) * int(e.pages)
	if budget != null:
		budget.fine("foreman", 1, amount)
	var head := h.global_position + Vector2(0, -30)
	for i in 3 + int(e.pages) * 2:
		_bit("coin", head + Vector2(randf_range(-6, 6), 8), Vector2(randf_range(-110, 110), randf_range(-220, -90)), 1.1)
	_sfx.play("knock", 1.1)
	_sfx.play("pickup", 0.7)
	fined.emit(e, h, amount)
	if gags != null:
		gags.fire("foreman_fine", h.global_position, h, {"pages": e.pages})

func _tick_auditor(e: Dictionary, delta: float) -> void:
	match String(e.state):
		"hover":
			e.pos.x = move_toward(e.pos.x, e.home.x, AUDITOR_DRIFT * delta)
			e.pos.y = e.home.y + sin(_time * 2.2 + e.home.x) * 3.0
			e.beads += delta * bead_rate(e) * 0.4
		"count":
			e.calm += delta
			e.pos.x = move_toward(e.pos.x, clampf(e.focus_x, e.home.x - 3.0 * Palette.TILE, e.home.x + 3.0 * Palette.TILE), AUDITOR_DRIFT * delta)
			e.pos.y = e.home.y + sin(_time * 4.0) * 2.0
			if int(e.pending) > 0:
				e.calm = 0.0
				e.progress += delta * bead_rate(e)
				while e.progress >= 1.0 and int(e.pending) > 0:
					e.progress -= 1.0
					e.pending -= 1
					e.tally += 1
					e.beads += 1.0
					_sfx.play("calc", 1.0 + minf(float(e.tally) * 0.05, 0.8))   # этап 16: «пинг» калькулятора
				if int(e.tally) >= int(e.cfg.break_at):
					_break_abacus(e)
					return
			else:
				e.progress = 0.0
				e.beads += delta * 0.6
			if e.calm >= CALM_AFTER:
				e.tally = maxi(int(e.tally) - 1, 0)
				e.calm = CALM_AFTER - 0.5
				if int(e.tally) == 0:
					_set_state(e, "hover")
		"broken":
			e.pos.y = e.home.y + sin(e.t * 30.0) * 1.5
			if e.t >= BREAK_TIME:
				e.target = _nearest_hero(e.pos, INF)
				e.vel = Vector2.ZERO
				_set_state(e, "fall")
				_sfx.play("squeak", 0.7)
		"fall", "blasted", "drop":
			if e.state == "blasted":
				e.rot += e.spin * delta
				e.vel.x = move_toward(e.vel.x, 0.0, 100.0 * delta)
			e.vel.y = minf(e.vel.y + GRAVITY * delta, MAX_FALL)
			var tgt = e.target
			if e.state == "fall" and tgt != null and is_instance_valid(tgt):
				# Падает «прицельно»: съезжает к голове героя.
				var want: float = tgt.global_position.x - e.pos.x
				e.vel.x = clampf(want * 6.0, -260.0, 260.0)
			e.pos += e.vel * delta
			if e.state != "drop":
				var h := _head_under(e.pos)
				if h != null:
					_bonk(e, h)
					return
			var fy := _floor_below(e.pos - Vector2(0, 10))
			if not is_nan(fy) and e.pos.y + 10.0 >= fy and e.vel.y > 0.0:
				e.pos.y = fy - 10.0
				e.rot = 0.0
				_sfx.play("thud", 1.3)
				_set_state(e, "dazed")
			elif level.is_solid(level.world_to_cell(e.pos)) or e.pos.y > level.pixel_rect().end.y + 64.0:
				e.pos = e.home
				e.rot = 0.0
				_set_state(e, "rise")
		"dazed":
			if e.t >= DAZED_TIME:
				_set_state(e, "rise")
				_sfx.play("pickup", 1.6)
		"rise":
			e.pos = e.pos.move_toward(e.home, 120.0 * delta)
			if e.pos.distance_to(e.home) <= 2.0:
				e.pos = e.home
				e.tally = 0
				e.target = null
				_set_state(e, "hover")

## Чья голова под аудитором (ближе 18 пикселей по горизонтали).
func _head_under(p: Vector2) -> Player:
	for h in heroes:
		if not is_instance_valid(h) or h.fired:
			continue
		var head: Vector2 = h.global_position + Vector2(0, -50)
		if absf(p.x - head.x) <= 18.0 and p.y + 8.0 >= head.y and p.y <= head.y + 24.0:
			return h
	return null

func _bonk(e: Dictionary, h: Player) -> void:
	if morale != null:
		morale.damage(h, float(e.cfg.bonk), "auditor", true)
	_sfx.play("boing", 0.9)
	bonked.emit(e, h)
	if gags != null:
		gags.fire("auditor_bonk", h.global_position, h, {})
	# Отскакивает от каски и падает рядом.
	e.vel = Vector2((1.0 if e.pos.x >= h.global_position.x else -1.0) * 90.0, -200.0)
	_set_state(e, "drop")

# --- Движение крота ------------------------------------------------------------

func _walk(e: Dictionary, dir: float, speed: float, delta: float) -> void:
	e.vel.x = dir * speed
	e.vel.y = minf(e.vel.y + GRAVITY * delta, MAX_FALL)
	_move_body(e, delta)

func _fall_only(e: Dictionary, delta: float) -> void:
	if _on_floor(e.pos):
		e.vel = Vector2.ZERO
		return
	e.vel.x = 0.0
	e.vel.y = minf(e.vel.y + GRAVITY * delta, MAX_FALL)
	_move_body(e, delta)

## Простая «тайловая» физика: шаг вверх на одну клетку, стены, пол, потолок.
func _move_body(e: Dictionary, delta: float) -> void:
	var T := float(Palette.TILE)
	var p: Vector2 = e.pos
	# По горизонтали.
	if e.vel.x != 0.0:
		var nx: float = p.x + e.vel.x * delta
		var front: float = nx + signf(e.vel.x) * MOLE_HALF
		var feet_cell := level.world_to_cell(Vector2(front, p.y - 2.0))
		var head_cell := level.world_to_cell(Vector2(front, p.y - MOLE_H))
		if level.is_solid(head_cell) and head_cell != feet_cell:
			nx = p.x
			e.vel.x = 0.0
		elif level.is_solid(feet_cell):
			var up := feet_cell + Vector2i(0, -1)
			var above_me := level.world_to_cell(Vector2(p.x, p.y - T - 2.0))
			if _on_floor(p) and not level.is_solid(up) and not level.is_solid(above_me) \
					and not level.is_solid(level.world_to_cell(Vector2(front, p.y - T - MOLE_H + 4.0))):
				p.y = float(feet_cell.y) * T   # шаг на ступеньку
			else:
				nx = p.x
				e.vel.x = 0.0
		p.x = nx
	# По вертикали.
	var ny: float = p.y + e.vel.y * delta
	if e.vel.y > 0.0:
		for x in [p.x - MOLE_HALF + 2.0, p.x + MOLE_HALF - 2.0]:
			var c := level.world_to_cell(Vector2(x, ny))
			if level.is_solid(c) and float(c.y) * T >= p.y - 1.0:
				ny = float(c.y) * T
				e.vel.y = 0.0
				break
	elif e.vel.y < 0.0:
		var c := level.world_to_cell(Vector2(p.x, ny - MOLE_H))
		if level.is_solid(c):
			ny = p.y
			e.vel.y = 0.0
	p.y = ny
	e.pos = p

func _on_floor(p: Vector2) -> bool:
	for x in [p.x - MOLE_HALF + 2.0, p.x + MOLE_HALF - 2.0]:
		if level.is_solid(level.world_to_cell(Vector2(x, p.y + 1.0))):
			return true
	return false

# --- Помощники -----------------------------------------------------------------

func _visible(e: Dictionary) -> bool:
	return not (e.state in ["tunnel", "dig", "blasted"])

func _center(e: Dictionary) -> Vector2:
	return e.pos + (Vector2(0, -MOLE_H * 0.5) if e.kind == "foreman" else Vector2.ZERO)

func _nearest_hero(at: Vector2, max_dist: float) -> Player:
	var best: Player = null
	var bd := max_dist
	for h in heroes:
		if is_instance_valid(h) and not h.fired:
			var d: float = h.global_position.distance_to(at)
			if d < bd:
				bd = d
				best = h
	return best

func _bit(kind: String, at: Vector2, v: Vector2, life: float) -> void:
	if bits.size() > 160:
		return
	bits.append({"kind": kind, "p": at, "v": v, "t": 0.0, "life": life, "rot": randf() * TAU, "spin": randf_range(-8, 8)})

func _tick_bits(delta: float) -> void:
	var keep: Array[Dictionary] = []
	for b in bits:
		b.t += delta
		if b.t >= b.life:
			continue
		if b.kind == "paper" or b.kind == "feather":
			# Бланки и перья планируют: медленно падают и качаются.
			b.v.y = minf(b.v.y + 500.0 * delta, 45.0)
			b.v.x = move_toward(b.v.x, sin(b.t * 3.0 + b.rot) * 50.0, 300.0 * delta)
			b.spin = sin(b.t * 4.0) * 3.0
		else:
			b.v.y += GRAVITY * delta
		b.p += b.v * delta
		b.rot += b.spin * delta
		keep.append(b)
	bits = keep

# --- Рисование (заглушки кодом) ------------------------------------------------

func _draw() -> void:
	for e in enemies:
		if e.kind == "foreman":
			_draw_office(e)
			_draw_foreman(e)
		else:
			_draw_auditor(e)
	for b in bits:
		_draw_bit(b)

## Контора прораба: столик со стопкой бумаг и штемпельной подушкой.
func _draw_office(e: Dictionary) -> void:
	var base: Vector2 = e.home + Vector2(-20 if e.face > 0 else 20, 0)
	draw_rect(Rect2(base + Vector2(-9, -14), Vector2(18, 3)).grow(1), Palette.OUTLINE)
	draw_rect(Rect2(base + Vector2(-9, -14), Vector2(18, 3)), Palette.WOOD)
	draw_rect(Rect2(base + Vector2(-7, -11), Vector2(2, 11)), Palette.WOOD_DARK)
	draw_rect(Rect2(base + Vector2(5, -11), Vector2(2, 11)), Palette.WOOD_DARK)
	var stack := 3 if e.state == "office" else 1
	for i in stack:
		draw_rect(Rect2(base + Vector2(-6, -17 - i * 2), Vector2(9, 2)), Palette.PAPER)
	draw_rect(Rect2(base + Vector2(4, -16), Vector2(4, 2)), Palette.STAMP_RED)

func _draw_foreman(e: Dictionary) -> void:
	var p: Vector2 = e.pos
	var f: float = e.face
	if e.state == "tunnel":
		# Бугорок земли ползёт по полу.
		var hump := p + Vector2(0, 0)
		draw_circle(hump, 9.0, Palette.OUTLINE)
		draw_circle(hump, 8.0, Palette.DIRT)
		draw_rect(Rect2(hump + Vector2(-10, 0), Vector2(20, 6)), Palette.DIRT_DARK)
		return
	var sink := 0.0
	# С артом нырок нарисован в самой анимации (крот уходит в ямку) — не опускаем картинку.
	var dive_art := ObjectArt.has("foreman_dig")
	if e.state == "dig" and not dive_art:
		sink = clampf(e.t / DIG_TIME, 0.0, 1.0) * MOLE_H
	elif e.state == "emerge" and not dive_art:
		sink = (1.0 - clampf(e.t / 0.35, 0.0, 1.0)) * MOLE_H
	var run: bool = e.state == "run"
	var bob := absf(sin(_time * 16.0)) * 2.0 if run else 0.0
	var origin := p + Vector2(0, sink - bob)
	if ObjectArt.has("foreman_idle"):
		_draw_foreman_art(e, origin, f)
		return
	draw_set_transform(origin, float(e.rot))
	# Ножки.
	if sink < MOLE_H * 0.6:
		var step := sin(_time * 16.0) * 4.0 if run else 0.0
		draw_rect(Rect2(Vector2(-6 + step, -4), Vector2(5, 4)), Palette.OUTLINE)
		draw_rect(Rect2(Vector2(1 - step, -4), Vector2(5, 4)), Palette.OUTLINE)
	# Тело-груша.
	var body := PackedVector2Array()
	for i in 16:
		var a := TAU * i / 16.0
		body.append(Vector2(cos(a) * 10.0, -11.0 + sin(a) * 10.0))
	draw_colored_polygon(body, Palette.MOLE)
	body.append(body[0])
	draw_polyline(body, Palette.OUTLINE, 1.5)
	# Галстук.
	draw_colored_polygon(PackedVector2Array([Vector2(-2, -15), Vector2(2, -15), Vector2(3, -6), Vector2(0, -3), Vector2(-3, -6)]), Palette.DEMOLISHER_HELMET)
	# Голова: глаза и нос смотрят по ходу (при бегстве домой — оглядывается).
	var look: float = f
	if e.state == "run" and e.goal == "home":
		look = -f if fmod(_time, 0.8) < 0.45 else f
	var head := Vector2(look * 4.0, -20.0)
	draw_circle(head + Vector2(look * 5.0, 1.0), 2.5, Palette.RUBBER_BAND)   # розовый нос
	if e.state == "dazed":
		for s in [-1.0, 1.0]:
			var eye := head + Vector2(s * 3.0, -2.0)
			draw_line(eye + Vector2(-1.5, -1.5), eye + Vector2(1.5, 1.5), Palette.OUTLINE, 1.0)
			draw_line(eye + Vector2(-1.5, 1.5), eye + Vector2(1.5, -1.5), Palette.OUTLINE, 1.0)
	else:
		draw_circle(head + Vector2(-2.0 + look, -2.0), 1.3, Palette.OUTLINE)
		draw_circle(head + Vector2(3.0 + look, -2.0), 1.3, Palette.OUTLINE)
	# Каска прораба (белая, начальственная).
	draw_rect(Rect2(Vector2(-8, -31), Vector2(16, 5)).grow(1), Palette.OUTLINE)
	draw_rect(Rect2(Vector2(-8, -31), Vector2(16, 5)), Palette.WHITE)
	draw_rect(Rect2(Vector2(-10, -27), Vector2(20, 2)), Palette.WHITE)
	if e.bandage:
		draw_line(Vector2(3, -27), Vector2(9, -21), Palette.PAPER, 3.0)
		draw_line(Vector2(9, -27), Vector2(3, -21), Palette.PAPER, 3.0)
	# Бланк: в руке; при вручении — вытянут к лицу героя.
	var pages := maxi(int(e.pages), 1)
	if e.state == "serve":
		var reach := minf(e.t / POKE_AT, 1.0)
		var at := Vector2(f * (8.0 + 16.0 * reach), -30.0 - 6.0 * reach)
		_draw_form(at, 1.0 + 0.4 * reach, pages)
	elif e.state != "blasted" and e.state != "dazed":
		_draw_form(Vector2(-f * 9.0, -12.0), 0.6, pages)
	draw_set_transform(Vector2.ZERO)
	# Значки над головой.
	var top := p + Vector2(0, sink - 40.0)
	if e.state == "alarm":
		_draw_mark(top, "!")
	elif e.state == "dazed":
		for i in 3:
			var a := _time * 5.0 + TAU * i / 3.0
			draw_circle(top + Vector2(cos(a) * 10.0, sin(a) * 3.0 + 8.0), 2.0, Palette.COIN)
	elif e.state == "run" and e.goal == "home":
		draw_circle(top + Vector2(-f * 8.0, 10.0), 2.0, Palette.TEAR)   # пот
	elif e.state == "office":
		# Штампует бумажку.
		var k := absf(sin(_time * 2.5))
		var st: Vector2 = e.home + Vector2(-20 if e.face > 0 else 20, -24.0 - 6.0 * k)
		draw_rect(Rect2(st + Vector2(-2, -4), Vector2(4, 5)), Palette.STAMP_HANDLE)
		draw_rect(Rect2(st + Vector2(-3, 1), Vector2(6, 2)), Palette.STAMP_RED)

## Арт PixelLab: анимация по состоянию; значки над головой — как у заглушки.
func _draw_foreman_art(e: Dictionary, origin: Vector2, f: float) -> void:
	var anim := "foreman_idle"
	match String(e.state):
		"run":
			anim = "foreman_run"
		"serve":
			anim = "foreman_serve"
		"dazed", "blasted", "trapped":
			anim = "foreman_dazed"
		"dig", "emerge":
			anim = "foreman_dig"
	if not ObjectArt.has(anim):
		anim = "foreman_idle"
	var t: float = e.t if anim in ["foreman_serve", "foreman_dig"] else _time
	if e.state == "emerge":
		# Вылезает: нырок задом наперёд.
		t = (1.0 - clampf(float(e.t) / 0.35, 0.0, 1.0)) * ObjectArt.duration(anim) * 0.999
	ObjectArt.draw_anim(self, anim, t, origin, float(e.rot), f < 0.0)
	if e.bandage:
		draw_line(origin + Vector2(3, -27), origin + Vector2(9, -21), Palette.PAPER, 3.0)
		draw_line(origin + Vector2(9, -27), origin + Vector2(3, -21), Palette.PAPER, 3.0)
	var top := origin + Vector2(0, -44.0)
	if e.state == "alarm":
		_draw_mark(top, "!")
	elif e.state == "dazed":
		for i in 3:
			var a := _time * 5.0 + TAU * i / 3.0
			draw_circle(top + Vector2(cos(a) * 10.0, sin(a) * 3.0 + 8.0), 2.0, Palette.COIN)
	elif e.state == "run" and e.goal == "home":
		draw_circle(top + Vector2(-f * 8.0, 10.0), 2.0, Palette.TEAR)
	elif e.state == "office":
		var k := absf(sin(_time * 2.5))
		var st: Vector2 = e.home + Vector2(-20 if e.face > 0 else 20, -24.0 - 6.0 * k)
		draw_rect(Rect2(st + Vector2(-2, -4), Vector2(4, 5)), Palette.STAMP_HANDLE)
		draw_rect(Rect2(st + Vector2(-3, 1), Vector2(6, 2)), Palette.STAMP_RED)

func _draw_form(at: Vector2, s: float, pages: int) -> void:
	for i in range(pages - 1, -1, -1):
		var o := at + Vector2(i * 1.5, -i * 1.5) * s
		var r := Rect2(o + Vector2(-6, -8) * s, Vector2(12, 16) * s)
		draw_rect(r.grow(1), Palette.OUTLINE)
		draw_rect(r, Palette.PAPER)
	var r0 := Rect2(at + Vector2(-6, -8) * s, Vector2(12, 16) * s)
	for k in 3:
		draw_line(r0.position + Vector2(2, 3 + k * 3.5) * s, r0.position + Vector2(10, 3 + k * 3.5) * s, Palette.STONE, 1.0)
	draw_circle(r0.position + Vector2(9, 13) * s, 2.2 * s, Palette.STAMP_RED)

func _draw_mark(at: Vector2, txt: String) -> void:
	draw_circle(at, 7.0, Palette.OUTLINE)
	draw_circle(at, 6.0, Palette.WHITE)
	draw_string(ThemeDB.fallback_font, at + Vector2(-2.5, 5), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Palette.STAMP_RED)

func _draw_auditor(e: Dictionary) -> void:
	var p: Vector2 = e.pos
	var limp: bool = e.state in ["fall", "drop", "dazed", "blasted"]
	if ObjectArt.has("auditor_fly"):
		var anim := "auditor_fly"
		if limp and ObjectArt.has("auditor_fall"):
			anim = "auditor_fall"
		elif e.state == "count" and ObjectArt.has("auditor_count"):
			anim = "auditor_count"
		ObjectArt.draw_anim(self, anim, e.t if limp else _time, p, float(e.rot), false)
		if e.state == "broken":
			draw_rect(Rect2(p + Vector2(-13, 9), Vector2(9, 11)), Palette.WOOD)
			draw_rect(Rect2(p + Vector2(4, 11), Vector2(9, 9)), Palette.WOOD)
		elif e.state == "count":
			var heat := clampf(float(e.tally) / float(e.cfg.break_at), 0.0, 1.0)
			if heat > 0.35:
				draw_circle(p + Vector2(9, -7 + fmod(_time * 20.0, 6.0)), 1.6, Palette.TEAR)
			if heat > 0.7:
				for i in 2:
					draw_circle(p + Vector2(-6 + i * 12, 5 - fmod(_time * 25.0 + i * 7.0, 14.0)), 2.5, Palette.DUST)
		if e.state == "dazed":
			for i in 3:
				var a := _time * 5.0 + TAU * i / 3.0
				draw_circle(p + Vector2(cos(a) * 11.0, -12.0 + sin(a) * 3.0), 2.0, Palette.COIN)
		return
	draw_set_transform(p, float(e.rot))
	# Крылья: машут, а в обмороке висят.
	var flap := sin(_time * (22.0 if e.state == "count" else 12.0)) * 6.0 if not limp else 5.0
	for s in [-1.0, 1.0]:
		draw_colored_polygon(PackedVector2Array([Vector2(s * 5, -2), Vector2(s * 17, -6 - flap), Vector2(s * 13, 3), Vector2(s * 8, 2)]), Palette.BAT)
	draw_circle(Vector2.ZERO, 8.0, Palette.OUTLINE)
	draw_circle(Vector2.ZERO, 7.0, Palette.BAT)
	# Ушки.
	draw_colored_polygon(PackedVector2Array([Vector2(-6, -5), Vector2(-4, -12), Vector2(-1, -6)]), Palette.BAT)
	draw_colored_polygon(PackedVector2Array([Vector2(6, -5), Vector2(4, -12), Vector2(1, -6)]), Palette.BAT)
	# Очки.
	for s in [-1.0, 1.0]:
		var g := Vector2(s * 3.2, -1.5)
		draw_arc(g, 2.6, 0, TAU, 10, Palette.WHITE, 1.0)
		if limp:
			draw_line(g + Vector2(-1.2, -1.2), g + Vector2(1.2, 1.2), Palette.WHITE, 1.0)
			draw_line(g + Vector2(-1.2, 1.2), g + Vector2(1.2, -1.2), Palette.WHITE, 1.0)
		else:
			draw_circle(g + Vector2(0, 0.5), 0.9, Palette.WHITE)
	# Счёты: рамка и три ряда костяшек.
	if e.state in ["hover", "count"]:
		var a := Vector2(-11, 7)
		draw_rect(Rect2(a, Vector2(22, 13)).grow(1), Palette.OUTLINE)
		draw_rect(Rect2(a, Vector2(22, 13)), Palette.WOOD)
		draw_rect(Rect2(a + Vector2(2, 2), Vector2(18, 9)), Palette.WOOD_DARK)
		for row in 3:
			var y := a.y + 3.5 + row * 3.0
			draw_line(Vector2(a.x + 2, y), Vector2(a.x + 20, y), Palette.LEVER, 1.0)
			var shift := fposmod(float(e.beads) + row * 1.7, 4.0)
			for b in 3:
				var bx := a.x + 3.0 + fposmod(b * 5.0 + shift * 3.5, 15.0)
				draw_rect(Rect2(Vector2(bx, y - 1.0), Vector2(2.5, 2.2)), Palette.CONFETTI[(row + b) % 5])
		# Пот и дымок: чем больше насчитал, тем сильнее.
		var heat := clampf(float(e.tally) / float(e.cfg.break_at), 0.0, 1.0)
		if heat > 0.35:
			draw_circle(Vector2(9, -7 + fmod(_time * 20.0, 6.0)), 1.6, Palette.TEAR)
		if heat > 0.7:
			for i in 2:
				var sm := Vector2(-6 + i * 12, 5 - fmod(_time * 25.0 + i * 7.0, 14.0))
				draw_circle(sm, 2.5, Palette.DUST)
	elif e.state == "broken":
		# Счёты сломаны пополам.
		draw_rect(Rect2(Vector2(-13, 9), Vector2(9, 11)), Palette.WOOD)
		draw_rect(Rect2(Vector2(4, 11), Vector2(9, 9)), Palette.WOOD)
	draw_set_transform(Vector2.ZERO)
	if e.state == "dazed":
		for i in 3:
			var a := _time * 5.0 + TAU * i / 3.0
			draw_circle(p + Vector2(cos(a) * 11.0, -12.0 + sin(a) * 3.0), 2.0, Palette.COIN)

func _draw_bit(b: Dictionary) -> void:
	var fade := 1.0 - maxf(b.t / b.life - 0.7, 0.0) / 0.3
	draw_set_transform(b.p, b.rot)
	match String(b.kind):
		"paper":
			draw_rect(Rect2(-4, -5, 8, 10).grow(1), Color(Palette.OUTLINE, fade))
			draw_rect(Rect2(-4, -5, 8, 10), Color(Palette.PAPER, fade))
			draw_line(Vector2(-2, -2), Vector2(2, -2), Color(Palette.STONE, fade), 1.0)
			draw_circle(Vector2(2, 3), 1.5, Color(Palette.STAMP_RED, fade))
		"coin":
			draw_circle(Vector2.ZERO, 3.5, Color(Palette.OUTLINE, fade))
			draw_circle(Vector2.ZERO, 2.8, Color(Palette.COIN, fade))
		"bead":
			draw_rect(Rect2(-1.5, -1.2, 3, 2.4), Color(Palette.CONFETTI[int(b.rot * 10.0) % 5], fade))
		"feather":
			draw_line(Vector2(-3, 0), Vector2(3, 0), Color(Palette.BAT.lightened(0.3), fade), 2.0)
		"dirt":
			draw_rect(Rect2(-1.5, -1.5, 3, 3), Color(Palette.DIRT, fade))
	draw_set_transform(Vector2.ZERO)
