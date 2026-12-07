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
## Запасной набор кнопок (в игре одному активным героем можно управлять
## и WASD, и стрелками: alt_prefix = "p2"). Пусто — запасного нет.
var alt_prefix := ""

## Кто управляет героем: игрок (кнопки InputMap с input_prefix)
## или «мозг» напарника-хвоста (CompanionBrain), который только ходит и прыгает.
enum Ctrl { PLAYER, COMPANION, NONE }
var control := Ctrl.PLAYER
## «Мозг» напарника: объект с методом think(hero, delta) -> [ось, прыжок зажат].
var brain: Object = null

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
