## «Корпоративная резинка» между героями в кооперативе: видна, только когда
## герои разошлись почти до предела, и краснеет от натяжения.
class_name RubberBand
extends Node2D

var party: Party

func _ready() -> void:
	z_index = 4

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	if party == null:
		return
	var t := party.band_tension()
	if t <= 0.0:
		return
	var a := party.heroes[0].global_position + Vector2(0, -30)
	var b := party.heroes[1].global_position + Vector2(0, -30)
	# Провисает, пока не натянута, и выпрямляется на пределе.
	var sag := 24.0 * (1.0 - t)
	var pts := PackedVector2Array()
	for i in 17:
		var k := i / 16.0
		pts.append(a.lerp(b, k) + Vector2(0, sin(k * PI) * sag) - global_position)
	var c := Palette.RUBBER_BAND.lerp(Palette.STAY_MARK, t)
	c.a = 0.35 + 0.65 * t
	draw_polyline(pts, c, 2.0)
