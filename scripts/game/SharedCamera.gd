## Общая камера (docs/GDD.md, раздел 2).
## Один игрок: следит за активным героем (с «мёртвой зоной», как на этапе 1).
## Кооператив: смотрит в середину между героями и отдаляется, когда они
## расходятся, но не дальше min_zoom (дальше не пускает резинка в Party).
class_name SharedCamera
extends Camera2D

## Самое дальнее отдаление: 0,75 значит, что в кадр влезает в 1⅓ раза больше.
@export var min_zoom := 0.75
## Запас вокруг героев в кадре, пиксели.
@export var margin := Vector2(80, 72)
@export var zoom_speed := 3.0
## Камера смотрит чуть выше ног героя.
@export var look_offset := Vector2(0, -32)

var party: Party
## Тряска (этап 4, взрывы): сила в пикселях, быстро затухает.
var _shake := 0.0

func _ready() -> void:
	position_smoothing_enabled = true
	position_smoothing_speed = 7.0
	_set_drag(true)

func set_level_rect(r: Rect2) -> void:
	limit_left = int(r.position.x)
	limit_top = int(r.position.y)
	limit_right = int(r.end.x)
	limit_bottom = int(r.end.y)

## Сразу (без плавности) поставить камеру на место.
func snap() -> void:
	global_position = _target()
	zoom = Vector2.ONE * _wanted_zoom()
	reset_smoothing()

func _set_drag(on: bool) -> void:
	drag_horizontal_enabled = on
	drag_vertical_enabled = on
	drag_left_margin = 0.1
	drag_right_margin = 0.1
	drag_top_margin = 0.25
	drag_bottom_margin = 0.1

func _physics_process(delta: float) -> void:
	if party == null or party.heroes.size() < 2:
		return
	var coop := party.is_coop()
	if drag_horizontal_enabled == coop:
		_set_drag(not coop)
	global_position = _target()
	if _shake > 0.1:
		offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake
		_shake = move_toward(_shake, 0.0, delta * 40.0) * exp(-6.0 * delta)
	elif offset != Vector2.ZERO:
		offset = Vector2.ZERO
		_shake = 0.0
	var z := lerpf(zoom.x, _wanted_zoom(), 1.0 - exp(-zoom_speed * delta))
	zoom = Vector2(z, z)

func _target() -> Vector2:
	if party.is_coop():
		var a := party.heroes[0].global_position
		var b := party.heroes[1].global_position
		return (a + b) / 2.0 + look_offset
	return party.active_hero().global_position + look_offset

func _wanted_zoom() -> float:
	if not party.is_coop():
		return 1.0
	var view := get_viewport_rect().size
	var d := (party.heroes[0].global_position - party.heroes[1].global_position).abs()
	var need := d + margin * 2.0 + Vector2(0, 64)
	return clampf(minf(view.x / need.x, view.y / need.y), min_zoom, 1.0)

## Тряхнуть камеру (сила складывается, но не больше 12 px).
func shake(amount: float) -> void:
	_shake = minf(_shake + amount, 12.0)

## Прямоугольник мира, который сейчас видно (для проверок).
func visible_rect() -> Rect2:
	var size := get_viewport_rect().size / zoom
	return Rect2(get_screen_center_position() - size / 2.0, size)
