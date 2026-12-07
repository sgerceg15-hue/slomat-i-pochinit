## Искры и крошки: короткие чёрточки разлетаются из точки и гаснут.
## Используется для удара киркой (искры по камню, крошки по земле).
class_name Sparks
extends Node2D

const LIFE := 0.3
var color := Palette.WHITE
var _t := 0.0
var _dirs: Array[Vector2] = []

static func spawn(parent: Node, at: Vector2, c: Color, dir: Vector2 = Vector2.ZERO, count: int = 6) -> Sparks:
	var s := Sparks.new()
	s.color = c
	s.z_index = 6
	for i in count:
		var ang := randf() * TAU
		var v := Vector2(cos(ang), sin(ang)) * randf_range(20.0, 60.0) + dir * 40.0
		s._dirs.append(v)
	parent.add_child(s)
	s.global_position = at
	return s

func _process(delta: float) -> void:
	_t += delta
	if _t >= LIFE:
		queue_free()
	queue_redraw()

func _draw() -> void:
	var k := _t / LIFE
	var c := color
	c.a = 1.0 - k
	for v in _dirs:
		var p: Vector2 = v * _t + Vector2(0, 120.0 * _t * _t)
		draw_line(p, p - v.normalized() * 3.0, c, 2.0)
