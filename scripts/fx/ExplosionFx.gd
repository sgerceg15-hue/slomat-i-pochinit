## Картинка взрыва (заглушка до арта этапа 8): белая вспышка, огненное
## кольцо до радиуса взрыва, оранжевое ядро и клубы пыли, которые расходятся.
class_name ExplosionFx
extends Node2D

const LIFE := 0.7
var radius := 80.0
var _t := 0.0
var _puffs: Array[Vector3] = []   # x, y — направление, z — размер

static func spawn(parent: Node, at: Vector2, r: float) -> ExplosionFx:
	var fx := ExplosionFx.new()
	fx.radius = r
	fx.z_index = 8
	for i in 10:
		var ang := TAU * i / 10.0 + randf_range(-0.3, 0.3)
		fx._puffs.append(Vector3(cos(ang), sin(ang), randf_range(8.0, 16.0)))
	parent.add_child(fx)
	fx.global_position = at
	return fx

func _process(delta: float) -> void:
	_t += delta
	if _t >= LIFE:
		queue_free()
	queue_redraw()

func _draw() -> void:
	var k := _t / LIFE
	# Вспышка на весь радиус в первые доли секунды.
	if _t < 0.08:
		draw_circle(Vector2.ZERO, radius * 1.1, Color(1, 1, 0.9, 0.85))
	# Огненное ядро сжимается и темнеет.
	var core := radius * 0.7 * (1.0 - k)
	if core > 1.0:
		draw_circle(Vector2.ZERO, core, Color(1.0, 0.55 + 0.3 * (1.0 - k), 0.15, 0.9 * (1.0 - k)))
	# Ударная волна до радиуса взрыва.
	var ring := radius * minf(1.0, k * 3.0)
	draw_arc(Vector2.ZERO, ring, 0.0, TAU, 48, Color(1.0, 0.9, 0.6, 1.0 - minf(1.0, k * 2.5)), 3.0)
	# Пыль расползается и тает.
	var dust := Palette.DUST
	dust.a = 0.8 * (1.0 - k)
	for p in _puffs:
		var pos := Vector2(p.x, p.y) * radius * (0.3 + 0.8 * sqrt(k)) + Vector2(0, -12.0 * k)
		draw_circle(pos, p.z * (0.6 + k), dust)
