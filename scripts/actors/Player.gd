## Общий герой-платформер: ходьба, прыжок с переменной высотой,
## «время койота» и буфер прыжка. Параметры подбираются в инспекторе.
## Точка (0, 0) героя — его ноги.
class_name Player
extends CharacterBody2D

signal jumped
signal landed
signal knocked(v: Vector2)

@export_group("Управление")
## Префикс действий InputMap: "p1" → p1_left, p1_right, p1_jump, p1_down.
@export var input_prefix := "p1"
## Мир (нужен для лестниц и инструментов; задаётся из Main через setup_tools).
var level: LevelLoader
var supports: Supports

## Запасной набор кнопок (в игре одному активным героем можно управлять
## и WASD, и стрелками: alt_prefix = "p2"). Пусто — запасного нет.
var alt_prefix := ""

## Кто управляет героем: игрок (кнопки InputMap с input_prefix)
## или «мозг» напарника-хвоста (CompanionBrain), который только ходит и прыгает.
enum Ctrl { PLAYER, COMPANION, NONE }
var control := Ctrl.PLAYER
## «Мозг» напарника: объект с методом think(hero, delta) -> [ось, прыжок зажат].
var brain: Object = null

@export_group("Лестница")
## Скорость подъёма и спуска по лестнице.
@export var climb_speed := 140.0
## Лезет по лестнице прямо сейчас.
var climbing := false
## Этап 6б: героя тянут (верёвка из ямы) — физика и управление на паузе.
var frozen := false
## Этап 9: герой «уволен» (мораль на нуле) и ждёт «приёма на работу» (Morale).
var fired := false

@export_group("Бег (пиксели/сек)")
@export var max_speed := 190.0
@export var ground_accel := 1900.0
@export var ground_decel := 2400.0
@export var air_accel := 1400.0
@export var air_decel := 900.0
## Скорость, ниже которой показываем шаг, а не бег (для стика геймпада).
@export var walk_anim_threshold := 0.6

@export_group("Прыжок")
## Высота полного прыжка в тайлах (кнопка зажата).
@export var jump_height_tiles := 3.4
## Время подъёма до верхней точки, сек.
@export var time_to_apex := 0.36
## Во сколько раз гравитация сильнее при падении (прыжок «упругий», не «лунный»).
@export var fall_gravity_mult := 1.7
## Во сколько раз гасим скорость вверх, если кнопку прыжка отпустили рано.
@export var jump_cut := 0.4
@export var max_fall_speed := 620.0
## «Время койота»: можно прыгнуть ещё столько секунд после схода с края.
@export var coyote_time := 0.1
## Буфер прыжка: нажатие за столько секунд до приземления всё равно сработает.
@export var jump_buffer_time := 0.1

var jump_velocity := 0.0
var gravity_up := 0.0
var facing := 1

var _coyote := 0.0
var _buffer := 0.0
var _jump_held_prev := false
var _is_jumping := false   # прыжок ещё «в силе» (можно срезать высоту)
var _air_time := 0.0
var _land_timer := 0.0
## Взрыв отбросил героя: пока таймер идёт, управление почти не гасит скорость.
var _knock_time := 0.0
## Анимация действия (удар киркой, бросок) поверх ходьбы: имя и сколько ещё играть.
var _action_anim := ""
var _action_time := 0.0
var _tool_prev := {}

@onready var visual: HeroVisual = $Visual

func _ready() -> void:
	_recalc_jump()

## Пересчитывает скорость прыжка и гравитацию из высоты и времени подъёма.
## h = v·t/2 и v = g·t, отсюда g = 2h/t², v = 2h/t.
func _recalc_jump() -> void:
	var h := jump_height_tiles * Palette.TILE
	gravity_up = 2.0 * h / (time_to_apex * time_to_apex)
	jump_velocity = -2.0 * h / time_to_apex

func _physics_process(delta: float) -> void:
	if frozen:
		velocity = Vector2.ZERO
		return
	var axis := 0.0
	var jump_held := false
	match control:
		Ctrl.PLAYER:
			axis = Input.get_axis(input_prefix + "_left", input_prefix + "_right")
			jump_held = Input.is_action_pressed(input_prefix + "_jump")
			if alt_prefix != "":
				axis = clampf(axis + Input.get_axis(alt_prefix + "_left", alt_prefix + "_right"), -1.0, 1.0)
				jump_held = jump_held or Input.is_action_pressed(alt_prefix + "_jump")
		Ctrl.COMPANION:
			if brain != null:
				var cmd: Array = brain.think(self, delta)
				axis = cmd[0]
				jump_held = cmd[1]
	# «Только что нажал» считаем сами: так нажатие не теряется между кадрами.
	var jump_pressed := jump_held and not _jump_held_prev
	_jump_held_prev = jump_held

	if _ladder_step(axis, jump_held, _down_held(), delta):
		return

	# Таймеры койота и буфера.
	if is_on_floor():
		_coyote = coyote_time
		_is_jumping = false
	else:
		_coyote = maxf(_coyote - delta, 0.0)
	if jump_pressed:
		_buffer = jump_buffer_time
	else:
		_buffer = maxf(_buffer - delta, 0.0)

	# Горизонталь: быстрый разгон и торможение, в воздухе чуть мягче.
	var target := axis * max_speed
	var accel: float
	if is_on_floor():
		accel = ground_accel if absf(target) > 0.01 else ground_decel
	else:
		accel = air_accel if absf(target) > 0.01 else air_decel
	# Разворот на месте не должен «буксовать»: тормозим с полной силой.
	if signf(target) != 0.0 and signf(target) != signf(velocity.x):
		accel = maxf(accel, ground_decel)
	if _knock_time > 0.0:
		# Отброшен взрывом: летим, почти не управляя.
		_knock_time -= delta
		accel = air_decel * 0.25
	velocity.x = move_toward(velocity.x, target, accel * delta)
	if axis != 0.0:
		facing = 1 if axis > 0.0 else -1

	# Прыжок: сработает, если есть нажатие в буфере и мы на земле (или в койоте).
	if _buffer > 0.0 and _coyote > 0.0:
		velocity.y = jump_velocity
		_buffer = 0.0
		_coyote = 0.0
		_is_jumping = true
		jumped.emit()

	# Переменная высота: отпустил кнопку на подъёме — подъём обрывается.
	if _is_jumping and not jump_held and velocity.y < 0.0:
		velocity.y *= jump_cut
		_is_jumping = false

	# Гравитация: на подъёме обычная, при падении сильнее.
	if not is_on_floor():
		var g := gravity_up if velocity.y < 0.0 else gravity_up * fall_gravity_mult
		velocity.y = minf(velocity.y + g * delta, max_fall_speed)

	var was_on_floor := is_on_floor()
	move_and_slide()

	# Ударился головой — сразу начинаем падать.
	if is_on_ceiling() and velocity.y < 0.0:
		velocity.y = 0.0
		_is_jumping = false

	if is_on_floor():
		if not was_on_floor and _air_time > 0.15:
			_land_timer = 0.16
			landed.emit()
		_air_time = 0.0
	else:
		_air_time += delta
	_land_timer = maxf(_land_timer - delta, 0.0)
	_action_time = maxf(_action_time - delta, 0.0)
	if control == Ctrl.PLAYER:
		_use_tools(delta)
	_update_animation()

# --- Лестницы (этап 6) -----------------------------------------------------------
# Прыжок (W / ↑) на лестнице — лезть вверх, «вниз» — вниз, влево/вправо — сойти.
# Пока лезем, «полки» (мосты и верх лестниц, слой Supports.LAYER_BIT) не мешают.

func _down_held() -> bool:
	if control != Ctrl.PLAYER:
		return false
	if Input.is_action_pressed(input_prefix + "_down"):
		return true
	return alt_prefix != "" and Input.is_action_pressed(alt_prefix + "_down")

func _ladder_at(p: Vector2) -> bool:
	return supports != null and level != null and supports.is_ladder(level.world_to_cell(p))

## Герой в столбце лестницы (ноги или пояс на лестнице).
func on_ladder() -> bool:
	return _ladder_at(global_position + Vector2(0, -2)) or _ladder_at(global_position + Vector2(0, -30))

## Прямо под ногами лестница (стоим на её верхушке).
func ladder_below() -> bool:
	return _ladder_at(global_position + Vector2(0, 4))

## Возвращает true, если в этом кадре герой лез по лестнице (обычная физика пропускается).
func _ladder_step(axis: float, jump_held: bool, down_held: bool, delta: float) -> bool:
	if supports == null:
		return false
	if not climbing:
		if (jump_held and on_ladder()) or (down_held and ladder_below()):
			climbing = true
			_is_jumping = false
			_coyote = 0.0
			_buffer = 0.0
		else:
			collision_mask |= Supports.LAYER_BIT
			return false
	collision_mask &= ~Supports.LAYER_BIT
	var vy := 0.0
	if jump_held:
		vy = -climb_speed
	elif down_held:
		vy = climb_speed
	velocity = Vector2(axis * max_speed * 0.5, vy)
	if axis != 0.0:
		facing = 1 if axis > 0.0 else -1
	move_and_slide()
	if not on_ladder() and not ladder_below():
		# Сошли с лестницы вбок или упали с неё.
		climbing = false
		collision_mask |= Supports.LAYER_BIT
	elif not on_ladder() and vy < 0.0:
		# Долезли до верха: встаём на верхушку лестницы.
		var top := level.world_to_cell(global_position + Vector2(0, 4))
		global_position.y = top.y * Palette.TILE
		velocity = Vector2.ZERO
		climbing = false
		collision_mask |= Supports.LAYER_BIT
	elif is_on_floor() and vy >= 0.0 and not jump_held:
		# Спустились до пола.
		climbing = false
		collision_mask |= Supports.LAYER_BIT
	_action_time = maxf(_action_time - delta, 0.0)
	if control == Ctrl.PLAYER:
		_use_tools(delta)
	if visual != null:
		visual.set_facing(facing)
		visual.play("jump" if vy < 0.0 else ("fall" if vy > 0.0 else "idle"))
	return true

## Инструменты героя (кирка, динамит...). Переопределяют наследники.
func _use_tools(_delta: float) -> void:
	pass

## Кнопка инструмента (например, "dig" → p1_dig) зажата игроком.
func tool_held(action: String) -> bool:
	if control != Ctrl.PLAYER:
		return false
	if Input.is_action_pressed(input_prefix + "_" + action):
		return true
	return alt_prefix != "" and InputMap.has_action(alt_prefix + "_" + action) \
		and Input.is_action_pressed(alt_prefix + "_" + action)

## Кнопку инструмента только что нажали.
func tool_pressed(action: String) -> bool:
	var held := tool_held(action)
	var was: bool = _tool_prev.get(action, false)
	_tool_prev[action] = held
	return held and not was

## Показать анимацию действия на seconds секунд (ходить при этом можно).
func play_action(anim: String, seconds: float, speed: float = 1.0) -> void:
	_action_anim = anim
	_action_time = seconds
	if visual != null:
		visual.play(anim, true)  # перезапустить, даже если та же анимация
		visual.set_speed_scale(speed)

## Отбросить героя (взрыв).
func knockback(v: Vector2) -> void:
	if fired:
		return
	climbing = false
	velocity = v
	_knock_time = 0.35
	_is_jumping = false
	_coyote = 0.0
	knocked.emit(v)
	play_action("hurt", 0.4, 2.0)
	if has_node("Badge"):
		get_node("Badge").exclaim()

func _update_animation() -> void:
	if visual == null:
		return
	visual.set_facing(facing)
	if _action_time > 0.0:
		visual.play(_action_anim)
		return
	visual.set_speed_scale(1.0)
	var speed := absf(velocity.x)
	if not is_on_floor():
		visual.play("jump" if velocity.y < 0.0 else "fall")
	elif _land_timer > 0.0 and speed < 20.0:
		visual.play("land")
	elif speed < 10.0:
		visual.play("idle")
	elif speed < max_speed * walk_anim_threshold:
		visual.play("walk")
	else:
		visual.play("run")

## Переносит героя в точку (ноги) и обнуляет скорость.
func teleport(feet_pos: Vector2) -> void:
	global_position = feet_pos
	velocity = Vector2.ZERO
	_coyote = 0.0
	_buffer = 0.0
	_is_jumping = false
	_air_time = 0.0
	_knock_time = 0.0
	_action_time = 0.0
	climbing = false
	collision_mask |= Supports.LAYER_BIT
