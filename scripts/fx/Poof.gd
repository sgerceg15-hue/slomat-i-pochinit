## Облачко пыли «пуф»: расходится кружками и исчезает (телепорт напарника).
class_name Poof
extends Node2D

const LIFE := 0.45
var _t := 0.0

static func spawn(parent: Node, at: Vector2) -> Poof:
	var p := Poof.new()
	p.global_position = at
	p.z_index = 5
	parent.add_child(p)
	p.global_position = at
	return p

func _process(delta: float) -> void:
	_t += delta
	if _t >= LIFE:
		queue_free()
	queue_redraw()

func _draw() -> void:
	var k := _t / LIFE
	var c := Palette.DUST
	c.a = 1.0 - k
	for i in 6:
		var ang := TAU * i / 6.0 + 0.4
		var r := 6.0 + 22.0 * k
		draw_circle(Vector2(cos(ang), sin(ang) * 0.7) * r + Vector2(0, -24), 7.0 * (1.0 - k * 0.6), c)
