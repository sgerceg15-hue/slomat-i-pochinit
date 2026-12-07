## «Мозг» напарника-хвоста в режиме одного игрока (docs/GDD.md, раздел 2).
## Напарник ничего не делает сам: только идёт и прыгает по следу активного героя,
## держится в 2–4 тайлах позади, по команде ждёт на месте, а если застрял
## или отстал больше чем на 3 секунды, телепортируется к игроку.
##
## Как это работает: активный герой оставляет «след» из точек (где стоял,
## где прыгнул). Напарник идёт от точки к точке и прыгает там, где прыгал игрок.
class_name CompanionBrain
extends RefCounted

signal teleport_requested(hero: Player, to: Vector2)

const TILE := Palette.TILE
## Держаться на таком расстоянии по следу (в пикселях): 2–4 тайла.
const STOP_DIST := TILE * 2.5
const RESUME_DIST := TILE * 3.5
## Если отстал больше чем на столько, догоняет чуть быстрее (×1,3).
const CATCH_UP_DIST := TILE * 5.0
const CATCH_UP_MULT := 1.3
## Отстал дальше этого (по прямой) — считаем, что потерялся.
const LOST_DIST := TILE * 8.0
## Столько секунд без продвижения (или в «потерянном» состоянии) → телепорт.
const STUCK_TIME := 3.0
## Точки следа ставятся не чаще, чем через столько пикселей.
const CRUMB_STEP := 6.0
const MAX_CRUMBS := 3000

var leader: Player
var staying := false

## След: массив словарей {p: Vector2, jump: bool, floor: bool}.
var trail: Array[Dictionary] = []
var cursor := 0

var _resting := true
var _jump_hold := 0.0
var _stuck_time := 0.0
var _lost_time := 0.0
var _mark_cursor := 0
var _mark_dist := INF

## Назначает, за кем идти. След начинается заново.
func set_leader(l: Player) -> void:
	if leader != null and leader.jumped.is_connected(_on_leader_jumped):
		leader.jumped.disconnect(_on_leader_jumped)
	leader = l
	if leader != null:
		leader.jumped.connect(_on_leader_jumped)
	reset_trail()

func reset_trail() -> void:
	trail.clear()
	cursor = 0
	_stuck_time = 0.0
	_lost_time = 0.0
	_mark_cursor = 0
	_mark_dist = INF
	if leader != null:
		_add(leader.global_position, false, leader.is_on_floor())

## Вызывается каждый кадр физики после того, как активный герой сдвинулся.
func record() -> void:
	if leader == null:
		return
	var p := leader.global_position
	if trail.is_empty() or p.distance_to(trail[-1].p) >= CRUMB_STEP:
		_add(p, false, leader.is_on_floor())

func _on_leader_jumped() -> void:
	# Сигнал приходит в момент отрыва от земли: запоминаем точку прыжка.
	_add(leader.global_position, true, true)

func _add(p: Vector2, jump: bool, on_floor: bool) -> void:
	trail.append({"p": p, "jump": jump, "floor": on_floor})
	if trail.size() > MAX_CRUMBS:
		var drop := trail.size() - MAX_CRUMBS
		trail = trail.slice(drop)
		cursor = maxi(cursor - drop, 0)

## Длина пути по следу от героя до активного героя.
func path_length(hero: Player) -> float:
	if leader == null:
		return 0.0
	if cursor >= trail.size():
		return hero.global_position.distance_to(leader.global_position)
	var total := hero.global_position.distance_to(trail[cursor].p)
	for i in range(cursor, trail.size() - 1):
		total += trail[i].p.distance_to(trail[i + 1].p)
	total += trail[-1].p.distance_to(leader.global_position)
	return total

## Решает, куда идти и прыгать ли. Возвращает [ось -1..1(×1,3), прыжок зажат].
func think(hero: Player, delta: float) -> Array:
	if leader == null or staying:
		_stuck_time = 0.0
		_lost_time = 0.0
		_mark_dist = INF
		_jump_hold = 0.0
		return [0.0, false]

	var pos := hero.global_position
	var on_floor := hero.is_on_floor()
	var want_jump := false

	# Продвигаем «курсор» по следу: какие точки уже пройдены.
	_skip_ahead(pos)
	while cursor < trail.size() and _reached(pos, trail[cursor]):
		if trail[cursor].jump and on_floor:
			want_jump = true
		cursor += 1

	var path := path_length(hero)
	# Держим дистанцию 2–4 тайла (с запасом, чтобы не дёргался туда-сюда).
	if _resting and path > RESUME_DIST:
		_resting = false
	elif not _resting and path < STOP_DIST and on_floor:
		_resting = true

	var target: Vector2 = leader.global_position if cursor >= trail.size() else trail[cursor].p
	var dx := target.x - pos.x
	var axis := 0.0
	if not _resting or not on_floor:
		if absf(dx) > 3.0:
			axis = clampf(dx / 14.0, -1.0, 1.0)
		if path > CATCH_UP_DIST:
			axis *= CATCH_UP_MULT

	if on_floor and not _resting:
		# Упёрся в стенку, а цель дальше — подпрыгнуть.
		if hero.is_on_wall() and absf(dx) > 8.0:
			want_jump = true
		# Цель заметно выше и близко по горизонтали — подпрыгнуть.
		if target.y < pos.y - TILE * 1.2 and absf(dx) < TILE * 2.5:
			want_jump = true

	if want_jump and on_floor and _jump_hold <= 0.0:
		_jump_hold = 0.45
	var jump_held := false
	if _jump_hold > 0.0:
		_jump_hold -= delta
		jump_held = true
		# Отпускаем, когда подъём закончился (тогда следующий прыжок снова сработает).
		if hero.velocity.y >= 0.0 and _jump_hold < 0.35:
			_jump_hold = 0.0
			jump_held = false

	# Лестница: если цель выше, лезем вверх (держим «прыжок»), не сворачивая.
	if (hero.climbing or hero.on_ladder()) and target.y < pos.y - 6.0 and absf(dx) < TILE * 1.5:
		jump_held = true
		if hero.climbing:
			axis = 0.0

	_check_stuck(hero, path, delta)
	return [axis, jump_held]

# Точка следа пройдена: близко по горизонтали и примерно на той же высоте.
# Точки в воздухе (игрок был в прыжке) считаются пройденными по одной горизонтали.
func _reached(pos: Vector2, c: Dictionary) -> bool:
	var d: Vector2 = c.p - pos
	if absf(d.x) > 8.0:
		return false
	return absf(d.y) < TILE * 0.9 or not c.floor

# Если по следу дальше есть точка совсем рядом с героем (срезал угол, упал вниз),
# перескакиваем на неё, чтобы не бегать назад.
func _skip_ahead(pos: Vector2) -> void:
	var last := mini(trail.size(), cursor + 40)
	for i in range(last - 1, cursor, -1):
		if trail[i].p.distance_to(pos) < 10.0:
			cursor = i
			return

# Телепорт: 3 секунды без продвижения по следу (застрял),
# или 3 секунды подряд дальше LOST_DIST по прямой (отстал).
func _check_stuck(hero: Player, _path: float, delta: float) -> void:
	var direct := hero.global_position.distance_to(leader.global_position)
	_lost_time = _lost_time + delta if direct > LOST_DIST else 0.0
	var to_crumb: float = direct if cursor >= trail.size() else hero.global_position.distance_to(trail[cursor].p)
	if _resting or cursor > _mark_cursor or to_crumb < _mark_dist - 4.0:
		_mark_cursor = cursor
		_mark_dist = to_crumb
		_stuck_time = 0.0
	else:
		_stuck_time += delta
	if _stuck_time >= STUCK_TIME or _lost_time >= STUCK_TIME:
		_stuck_time = 0.0
		_lost_time = 0.0
		teleport_requested.emit(hero, _teleport_point())
		_mark_cursor = cursor
		_mark_dist = INF

## Куда телепортироваться: точка следа на земле примерно в 2 тайлах позади игрока.
func _teleport_point() -> Vector2:
	var walked := 0.0
	for i in range(trail.size() - 1, -1, -1):
		if i < trail.size() - 1:
			walked += trail[i].p.distance_to(trail[i + 1].p)
		if walked > TILE * 4.0 or trail[i].p.distance_to(leader.global_position) > TILE * 3.0:
			break
		if walked >= TILE * 2.0 and trail[i].floor and not trail[i].jump:
			cursor = i + 1
			return trail[i].p
	cursor = trail.size()
	return leader.global_position
