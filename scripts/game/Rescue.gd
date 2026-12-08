## Защита от блокировки для героев (docs/GDD.md, раздел 4):
##
## 1. Выход из ямы. Герой упал за один раз глубже pit_depth тайлов (по умолчанию 4,
##    можно задать "pit_depth" в .json комнаты) и стоит на дне на месте
##    PIT_WAIT секунд — сверху спускается верёвка и выдёргивает его обратно
##    на последний безопасный тайл (где он стоял до падения). Если герой
##    пошёл гулять по дну (значит, это нужный путь), верёвки не будет.
## 2. Спасение напарника. Герой «застрял», если его засыпало (в теле блок)
##    или он заперт в закутке: крошечном (меньше SMALL_POCKET клеток) или
##    таком, откуда киркой не прокопаться на простор (вместе с блоками, которые
##    герой может пробить сам, меньше POCKET_LIMIT клеток).
##    Над ним «...» и кружок. Второй герой может вытащить его: подойти ближе
##    RESCUE_REACH и держать «строить» (Shift / RB): Бахлан тянет 1 с,
##    Гвоздев 0,5 с (по таблице раздела 3 он быстрее). Никто не помог —
##    через TRAP_TELEPORT (5 с) застрявший сам с «пуф» появляется рядом
##    с напарником (или на последнем безопасном тайле).
## Безопасный тайл — где герой недавно стоял на твёрдом полу (не на хрупкой
## доске, не на шатающемся блоке). Хранится несколько последних, берётся
## самый свежий, который всё ещё цел.
class_name Rescue
extends Node2D

signal rope_started(hero: Player)
signal rope_finished(hero: Player)
signal trapped_changed(hero: Player, trapped: bool)
signal pulled_out(hero: Player, by: Player)
signal freed_by_teleport(hero: Player)

const T := Palette.TILE
const PIT_DEPTH := 4
const PIT_WAIT := 2.0
## Отошёл от места падения дальше этого — значит, гуляет по дну, верёвки не будет.
const PIT_STAY := T * 2.0
const ROPE_DROP_TIME := 0.5
const ROPE_PULL_TIME := 0.6
const TRAP_CHECK := 0.25
const TRAP_TELEPORT := 5.0
## Закуток меньше SMALL_POCKET клеток — застрял всегда. Иначе застрял, если
## даже с киркой доступно меньше POCKET_LIMIT клеток (стенки — коренная порода,
## механизм, а для Гвоздева ещё и камень): из обычной земли можно прокопаться самому.
const SMALL_POCKET := 8
const POCKET_LIMIT := 40
const RESCUE_REACH := T * 2.5
const SAFE_KEEP := 12
const SAFE_STEP := 16.0

var level: LevelLoader
var supports: Supports
var stability: StabilitySystem
var heroes: Array[Player] = []
var pit_depth := PIT_DEPTH
## Состояние каждого героя: Player → Dictionary.
var state := {}
var _sfx := {}

func setup(lvl: LevelLoader, sup: Supports, stab: StabilitySystem, hero_list: Array[Player]) -> void:
	level = lvl
	supports = sup
	stability = stab
	heroes = hero_list
	pit_depth = int(level.meta.get("pit_depth", PIT_DEPTH))
	z_index = 6
	for h in heroes:
		state[h] = {"safe": [] as Array[Vector2], "was_floor": true, "floor_y": h.global_position.y,
			"pit": false, "pit_pos": Vector2.ZERO, "pit_t": 0.0, "pit_from": Vector2.ZERO,
			"rope": "", "rope_t": 0.0, "rope_from": Vector2.ZERO, "rope_to": Vector2.ZERO,
			"trapped": false, "trap_t": 0.0, "check_t": 0.0, "help": 0.0}
		_remember_safe(h)
	for n in ["boing", "poof", "click"]:
		var p := AudioStreamPlayer.new()
		p.stream = {"boing": Synth.boing(), "poof": Synth.poof(), "click": Synth.click()}[n]
		p.volume_db = -6.0
		p.bus = &"Sfx"
		add_child(p)
		_sfx[n] = p

## Этап 9: героя «приняли на работу» у флажка — яма и завал отсчитываются заново.
func reset_hero(h: Player) -> void:
	if not state.has(h):
		return
	var s: Dictionary = state[h]
	s.floor_y = h.global_position.y
	s.was_floor = true
	s.pit = false
	s.pit_t = 0.0
	if s.trapped:
		s.trapped = false
		trapped_changed.emit(h, false)
	s.trap_t = 0.0
	s.help = 0.0

func is_trapped(h: Player) -> bool:
	return state.has(h) and state[h].trapped

func on_rope(h: Player) -> bool:
	return state.has(h) and state[h].rope != ""

## Сколько секунд держать «строить», чтобы вытащить напарника.
static func rescue_time(by: Player) -> float:
	return 0.5 if by is Builder else 1.0

## Рядом с героем by застрявший напарник — значит, «строить» сейчас означает «тянуть».
func rescue_target(by: Player) -> Player:
	for h in heroes:
		if h != by and is_trapped(h) and h.global_position.distance_to(by.global_position) <= RESCUE_REACH:
			return h
	return null

func _physics_process(delta: float) -> void:
	if level == null:
		return
	for h in heroes:
		if is_instance_valid(h) and not h.fired:
			_tick(h, state[h], delta)
	queue_redraw()

func _tick(h: Player, s: Dictionary, delta: float) -> void:
	if s.rope != "":
		_tick_rope(h, s, delta)
		return
	var on_floor := h.is_on_floor() and not h.climbing
	# --- Яма ---
	if on_floor and not s.was_floor:
		var drop: float = h.global_position.y - s.floor_y
		if drop >= pit_depth * T - 4.0 and h.control != Player.Ctrl.COMPANION:
			s.pit = true
			s.pit_t = 0.0
			s.pit_pos = h.global_position
	if on_floor:
		s.floor_y = h.global_position.y
	elif h.climbing:
		s.floor_y = h.global_position.y
	s.was_floor = on_floor
	if s.pit:
		if h.climbing or absf(h.global_position.x - s.pit_pos.x) > PIT_STAY \
				or h.global_position.y < s.pit_pos.y - T * 1.5:
			s.pit = false   # выбрался сам или гуляет по дну
		elif on_floor:
			s.pit_t += delta
			if s.pit_t >= PIT_WAIT:
				_start_rope(h, s)
				return
	elif on_floor and not s.trapped:
		_remember_safe(h)
	# --- Завал ---
	s.check_t -= delta
	if s.check_t <= 0.0:
		s.check_t = TRAP_CHECK
		var tr := _is_stuck(h)
		if tr != s.trapped:
			s.trapped = tr
			s.trap_t = 0.0
			s.help = 0.0
			trapped_changed.emit(h, tr)
	if s.trapped:
		s.trap_t += delta
		var by := _helper(h)
		if by != null:
			s.help += delta
			if s.help >= rescue_time(by):
				_pull_out(h, s, by)
				return
		else:
			s.help = maxf(s.help - delta * 2.0, 0.0)
		if s.trap_t >= TRAP_TELEPORT:
			_free_by_teleport(h, s)

# --- Безопасные тайлы -------------------------------------------------------------

func _remember_safe(h: Player) -> void:
	var p := h.global_position
	if not _valid_spot(p, true):
		return
	var safe: Array = state[h].safe
	if not safe.is_empty() and safe[-1].distance_to(p) < SAFE_STEP:
		safe[-1] = p
		return
	safe.append(p)
	if safe.size() > SAFE_KEEP:
		safe.pop_front()

## В точке (ноги) можно стоять: две клетки свободны, под ногами пол.
## strict — пол твёрдый и не шатается (хрупкая доска не считается).
func _valid_spot(p: Vector2, strict: bool = false) -> bool:
	var c := level.world_to_cell(p + Vector2(0, -1))
	if level.is_solid(c) or level.is_solid(c + Vector2i.UP):
		return false
	var f := c + Vector2i.DOWN
	if level.is_solid(f):
		return not (strict and stability != null and stability.shaking.has(f))
	if supports != null and supports.is_platform(f):
		return not (strict and supports.kind(f) == "fragile")
	return false

## Самый свежий безопасный тайл, который всё ещё цел.
func safe_spot(h: Player) -> Vector2:
	var safe: Array = state[h].safe
	for i in range(safe.size() - 1, -1, -1):
		if _valid_spot(safe[i]):
			return safe[i]
	var other := _other(h)
	if other != null and other.is_on_floor() and not is_trapped(other):
		return other.global_position
	return level.get_spawn("@" if heroes.find(h) == 0 else "&")

func _other(h: Player) -> Player:
	for o in heroes:
		if o != h:
			return o
	return null

# --- Верёвка из ямы ---------------------------------------------------------------

func _start_rope(h: Player, s: Dictionary) -> void:
	s.pit = false
	s.rope = "drop"
	s.rope_t = 0.0
	s.rope_from = h.global_position
	s.rope_to = safe_spot(h)
	h.frozen = true
	h.velocity = Vector2.ZERO
	_sfx.boing.play()
	rope_started.emit(h)

func _tick_rope(h: Player, s: Dictionary, delta: float) -> void:
	s.rope_t += delta
	if s.rope == "drop":
		if s.rope_t >= ROPE_DROP_TIME:
			s.rope = "pull"
			s.rope_t = 0.0
			_sfx.click.play()
			if h.has_node("Badge"):
				h.get_node("Badge").exclaim()
		return
	var k := clampf(s.rope_t / ROPE_PULL_TIME, 0.0, 1.0)
	var e := k * k * (3.0 - 2.0 * k)
	var from: Vector2 = s.rope_from
	var to: Vector2 = s.rope_to
	# Тянут сначала вверх, потом вбок — дугой.
	h.global_position = Vector2(lerpf(from.x, to.x, e * e), lerpf(from.y, to.y - T, e) + T * e * e)
	if k >= 1.0:
		h.frozen = false
		h.teleport(to)
		s.rope = ""
		s.floor_y = to.y
		s.was_floor = true
		Poof.spawn(h.get_parent(), to)
		rope_finished.emit(h)

## Где висит верёвка (верхний конец): над безопасным тайлом, на 3 тайла выше.
func _rope_anchor(s: Dictionary) -> Vector2:
	return Vector2(s.rope_from.x, minf(s.rope_to.y, s.rope_from.y) - T * 3.0)

# --- Завал и спасение -------------------------------------------------------------

## Засыпало (в теле блок) или заперт в крошечном закутке.
func _is_stuck(h: Player) -> bool:
	if h.frozen:
		return false
	var p := h.global_position
	var body := Rect2(p + Vector2(-7, -50), Vector2(14, 46))
	var c0 := level.world_to_cell(body.position)
	var c1 := level.world_to_cell(body.end)
	for y in range(c0.y, c1.y + 1):
		for x in range(c0.x, c1.x + 1):
			if level.is_solid(Vector2i(x, y)):
				return true
	var start := level.world_to_cell(p + Vector2(0, -16))
	if _region_size(h, start, false) < SMALL_POCKET:
		return true
	# Из закутка можно прокопаться киркой? Считаем пустые клетки вместе с теми,
	# что герою по силам пробить. Мало — значит, заперт.
	return _region_size(h, start, true) < POCKET_LIMIT

## Может ли герой сам пробить этот блок киркой.
func _can_break(h: Player, c: Vector2i) -> bool:
	var t := level.block_type(c)
	if not Blocks.is_breakable(t) or level.is_protected(c):
		return false
	return not (t == "stone" and h is Miner and not h.pick_breaks_stone)

## Сколько клеток можно обойти от start (не больше POCKET_LIMIT): только пустые
## или (dig) ещё и те, что герой пробьёт сам.
func _region_size(h: Player, start: Vector2i, dig: bool) -> int:
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	var qi := 0
	var r := Rect2i(Vector2i.ZERO, level.size_tiles)
	while qi < queue.size():
		var c: Vector2i = queue[qi]
		qi += 1
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n: Vector2i = c + d
			if seen.has(n):
				continue
			if level.is_solid(n) and not (dig and _can_break(h, n)):
				continue
			if not r.has_point(n):
				return POCKET_LIMIT   # вышли за край уровня — точно не закуток
			seen[n] = true
			if seen.size() >= POCKET_LIMIT:
				return POCKET_LIMIT
			queue.append(n)
	return seen.size()

## Кто сейчас тянет застрявшего h (держит «строить» рядом).
func _helper(h: Player) -> Player:
	for by in heroes:
		if by == h or is_trapped(by) or by.frozen:
			continue
		if by.control == Player.Ctrl.PLAYER and by.tool_held("build") and _reach(by, h) <= RESCUE_REACH:
			return by
	return null

## Этап 8б: тянут за ноги или за каску — что ближе. Так из погреба под люком
## (герой ниже пола) напарника можно вытащить, стоя на крышке или рядом с ней.
func _reach(by: Player, h: Player) -> float:
	var p := by.global_position
	return minf(p.distance_to(h.global_position), p.distance_to(h.global_position + Vector2(0, -50)))

func _pull_out(h: Player, s: Dictionary, by: Player) -> void:
	var to := by.global_position
	_move_free(h, s, to)
	_sfx.boing.play()
	pulled_out.emit(h, by)

func _free_by_teleport(h: Player, s: Dictionary) -> void:
	var to := safe_spot(h)
	var other := _other(h)
	if other != null and not is_trapped(other) and other.is_on_floor():
		to = other.global_position
	_move_free(h, s, to)
	_sfx.poof.play()
	freed_by_teleport.emit(h)

func _move_free(h: Player, s: Dictionary, to: Vector2) -> void:
	Poof.spawn(h.get_parent(), h.global_position)
	h.teleport(to)
	Poof.spawn(h.get_parent(), to)
	if h.has_node("Badge"):
		h.get_node("Badge").exclaim()
	s.trapped = false
	s.trap_t = 0.0
	s.help = 0.0
	s.check_t = TRAP_CHECK * 2.0
	s.floor_y = to.y
	s.pit = false
	trapped_changed.emit(h, false)

# --- Рисунок ----------------------------------------------------------------------

func _draw() -> void:
	for h in heroes:
		if not is_instance_valid(h):
			continue
		var s: Dictionary = state[h]
		if s.rope != "":
			_draw_rope(h, s)
		if s.trapped:
			_draw_trapped(h, s)

func _draw_rope(h: Player, s: Dictionary) -> void:
	var top := _rope_anchor(s)
	var hand := h.global_position + Vector2(0, -56)
	var end := hand
	if s.rope == "drop":
		end = top.lerp(hand, clampf(s.rope_t / ROPE_DROP_TIME, 0.0, 1.0))
	else:
		top = Vector2(lerpf(top.x, s.rope_to.x, clampf(s.rope_t / ROPE_PULL_TIME, 0.0, 1.0)), top.y)
	# Верёвка чуть провисает и покачивается.
	var pts := PackedVector2Array()
	for i in 9:
		var k := i / 8.0
		var sway := sin(k * PI) * sin(Time.get_ticks_msec() / 120.0) * 3.0
		pts.append(top.lerp(end, k) + Vector2(sway, 0))
	draw_polyline(pts, Palette.OUTLINE, 4.0)
	draw_polyline(pts, Palette.ROPE, 2.0)
	# Петля-крюк на конце.
	draw_arc(end + Vector2(0, 4), 4.0, 0.0, PI, 8, Palette.ROPE, 2.0)

func _draw_trapped(h: Player, s: Dictionary) -> void:
	var at := h.global_position + Vector2(0, -108)
	# «...» — герой ждёт помощи.
	for i in 3:
		var y := sin(Time.get_ticks_msec() / 150.0 + i) * 1.5
		draw_circle(at + Vector2(-6 + i * 6, y), 2.2, Palette.WHITE)
	# Кружок: сколько осталось до «пуф» (и прогресс помощи, если тянут).
	var left := 1.0 - clampf(s.trap_t / TRAP_TELEPORT, 0.0, 1.0)
	draw_arc(at + Vector2(0, -12), 6.0, -PI / 2, -PI / 2 + TAU * left, 16, Color(Palette.WHITE, 0.6), 2.0)
	var by := _helper(h)
	if s.help > 0.0 and by != null:
		var k := clampf(s.help / rescue_time(by), 0.0, 1.0)
		draw_arc(at + Vector2(0, -12), 9.0, -PI / 2, -PI / 2 + TAU * k, 16, Palette.EXIT, 3.0)
