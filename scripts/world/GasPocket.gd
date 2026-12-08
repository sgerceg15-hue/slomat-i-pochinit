## Этап 8 (docs/GDD.md, раздел 4). Газовый карман (символ G): облачко рудничного
## газа в пустой клетке. Сквозь газ можно ходить. Загорается от взрыва рядом или от
## искры кирки по камню (стоит ударить киркой по камню у газа). Горит хлопком
## радиусом 1,6 тайла: толкает, ломает землю (урон 2), дерево и камень только трескает.
## Несколько клеток газа подряд горят по очереди, как бикфордов шнур (0,15 с на клетку).
class_name GasPocket
extends Node2D

const RADIUS_TILES := 1.6
const DAMAGE := 2
const PUSH := 0.7

var system: ExplosionSystem
var cell := Vector2i.ZERO
var owner_hero: Node = null
var chain_id := 0
## Меньше шага между клетками газа (32 px): клетка поджигает только соседнюю.
var chain_margin := 8.0
var radius := RADIUS_TILES * Palette.TILE
var fuse_left := -1.0
var _done := false
var _t := 0.0
var _blobs: Array[Vector3] = []

static func create(c: Vector2i, center: Vector2, sys: ExplosionSystem) -> GasPocket:
	var g := GasPocket.new()
	g.cell = c
	g.system = sys
	g.position = center
	g.z_index = 2
	g.add_to_group("chainable")
	g.add_to_group("gas")
	for i in 5:
		g._blobs.append(Vector3(randf_range(-9, 9), randf_range(-7, 9), randf_range(6, 10)))
	g._t = randf() * 10.0
	return g

func can_chain() -> bool:
	return not _done

func is_lit() -> bool:
	return fuse_left >= 0.0 and not _done

func ignite_soon(delay: float = ExplosionSystem.CHAIN_DELAY, cid: int = 0) -> void:
	if _done:
		return
	if fuse_left < 0.0 or delay < fuse_left:
		fuse_left = delay
	if cid != 0:
		chain_id = cid

func _process(delta: float) -> void:
	_t += delta
	queue_redraw()

func _physics_process(delta: float) -> void:
	if _done or fuse_left < 0.0:
		return
	fuse_left -= delta
	if fuse_left <= 0.0:
		_done = true
		fuse_left = -1.0
		if system != null:
			system.explode(global_position, radius, self, DAMAGE, PUSH)
		queue_free()

func _draw() -> void:
	var lit := is_lit()
	for b in _blobs:
		var p := Vector2(b.x + sin(_t * 1.3 + b.z) * 2.5, b.y + cos(_t * 0.9 + b.x) * 2.0)
		var c := Palette.GAS
		c.a = 0.28 + 0.08 * sin(_t * 2.0 + b.z)
		if lit:
			c = Color(1.0, 0.6, 0.2, 0.7)
		draw_circle(p, b.z * (1.2 if lit else 1.0), c)
	# Пузырёк поднимается — видно, что газ «живой».
	var by := 10.0 - fmod(_t * 14.0, 22.0)
	draw_arc(Vector2(sin(_t * 3.0) * 4.0, by), 2.0, 0.0, TAU, 8, Color(0.75, 1.0, 0.6, 0.6), 1.0)
