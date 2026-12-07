## Значки над головой героя (без текста):
## цветной треугольник — этим героем управляет игрок (оранжевый — игрок 1, голубой — игрок 2);
## красный «стоп» — напарник ждёт на месте; «!» — короткая реакция (например, после телепорта).
class_name HeroBadge
extends Node2D

var player_color := Color.TRANSPARENT
var staying := false
var _emote_time := 0.0
var _bob := 0.0

func _ready() -> void:
	position = Vector2(0, -78)
	z_index = 10

func set_player(c: Color) -> void:
	player_color = c
	queue_redraw()

func set_staying(v: bool) -> void:
	staying = v
	queue_redraw()

## Показать «!» на секунду.
func exclaim() -> void:
	_emote_time = 1.0

func _process(delta: float) -> void:
	_bob += delta
	_emote_time = maxf(_emote_time - delta, 0.0)
	queue_redraw()

func _draw() -> void:
	var y := sin(_bob * 4.0) * 1.5
	if player_color.a > 0.0:
		var tri := PackedVector2Array([Vector2(-5, y - 6), Vector2(5, y - 6), Vector2(0, y + 1)])
		draw_colored_polygon(tri, Palette.OUTLINE)
		var inner := PackedVector2Array([Vector2(-3.5, y - 5), Vector2(3.5, y - 5), Vector2(0, y - 0.5)])
		draw_colored_polygon(inner, player_color)
	if staying:
		draw_circle(Vector2(0, -12), 7.0, Palette.OUTLINE)
		draw_circle(Vector2(0, -12), 6.0, Palette.STAY_MARK)
		draw_rect(Rect2(-4, -13, 8, 2), Palette.WHITE)
	if _emote_time > 0.0:
		var ex := Vector2(12, -18)
		draw_rect(Rect2(ex + Vector2(-2, -10), Vector2(4, 9)), Palette.WHITE)
		draw_rect(Rect2(ex + Vector2(-2, 1), Vector2(4, 3)), Palette.WHITE)
