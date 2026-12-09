## Динамитная шашка (docs/GDD.md, раздел 3–4): летит по дуге, отскакивает
## от стен, фитиль горит fuse_time секунд (2 с), вокруг виден круг
## предупреждения — радиус будущего взрыва. Круг мигает всё чаще.
## Взрыв соседней шашки поджигает эту через 0,15 с (цепочка видна глазом).
class_name Dynamite
extends RigidBody2D

signal exploded(at: Vector2)

const LAYER := 8   # слой 4 «динамит» (битовая маска 8)
const CHAIN_DELAY := 0.15

@export var fuse_time := 2.0
@export var radius := 2.5 * Palette.TILE

var fuse_left := 0.0
var system: ExplosionSystem
var owner_hero: Node = null
## Этап 8: номер цепочки, в которую попала шашка (0 — ни в какую).
var chain_id := 0
## Насколько дальше радиуса взрыва соседа шашку ещё задевает (цепочка).
var chain_margin := 0.0
var _blink := 0.0
var _done := false

static func create(sys: ExplosionSystem, at: Vector2, vel: Vector2, by: Node = null) -> Dynamite:
	var d := Dynamite.new()
	d.system = sys
	d.owner_hero = by
	d.fuse_left = d.fuse_time
	d.collision_layer = LAYER
	d.collision_mask = 1
	d.mass = 0.3
	d.continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
	var mat := PhysicsMaterial.new()
	mat.bounce = 0.25
	mat.friction = 1.0
	d.physics_material_override = mat
	d.linear_damp = 0.3
	d.angular_damp = 2.0
	var shape := CollisionShape2D.new()
	var cap := CapsuleShape2D.new()
	cap.radius = 3.5
	cap.height = 14.0
	shape.shape = cap
	shape.rotation = PI / 2.0
	d.add_child(shape)
	d.add_to_group("dynamite")
	d.add_to_group("pushable")
	d.add_to_group("chainable")
	d.z_index = 4
	d.position = at
	d.linear_velocity = vel
	d.angular_velocity = signf(vel.x) * 6.0
	return d

## Поджечь быстрее (цепная реакция). Фитиль только укорачивается.
## cid — номер цепочки (этап 8), чтобы взрывы считались звеньями одной цепочки.
func ignite_soon(delay: float = CHAIN_DELAY, cid: int = 0) -> void:
	fuse_left = minf(fuse_left, delay)
	if cid != 0:
		chain_id = cid

## Этап 8 (общий порядок для всего, что взрывается по цепочке): можно ли ещё
## поджечь и горит ли фитиль прямо сейчас.
func can_chain() -> bool:
	return not _done

func is_lit() -> bool:
	return not _done

func _physics_process(delta: float) -> void:
	if _done:
		return
	fuse_left -= delta
	_blink += delta * lerpf(3.0, 14.0, 1.0 - fuse_left / fuse_time)
	queue_redraw()
	if fuse_left <= 0.0:
		_done = true
		var at := global_position
		exploded.emit(at)
		if system != null:
			system.explode(at, radius, self)
		queue_free()

func _draw() -> void:
	# Круг предупреждения: рисуем без поворота шашки.
	draw_set_transform(Vector2.ZERO, -rotation)
	var k := clampf(1.0 - fuse_left / fuse_time, 0.0, 1.0)
	var on := sin(_blink * TAU) > -0.2
	var ring := Color(1.0, 0.35, 0.2, 0.25 + 0.45 * k if on else 0.12)
	draw_circle(Vector2.ZERO, radius, Color(1.0, 0.3, 0.15, 0.05 + 0.08 * k))
	_draw_dashed_circle(radius, ring, 2.0)
	# Сжимающийся внутренний круг — сколько осталось фитилю.
	draw_arc(Vector2.ZERO, radius * (1.0 - k), 0.0, TAU, 40, Color(1.0, 0.8, 0.3, 0.35), 1.0)
	# Сама шашка: красная палочка с фитилём.
	draw_set_transform(Vector2.ZERO, 0.0)
	if ObjectArt.draw(self, "dynamite", Vector2.ZERO):
		var tip := Vector2(ObjectArt.size_of("dynamite").x / 2.0 - 1.0, -ObjectArt.size_of("dynamite").y / 2.0 + 1.0)
		draw_circle(tip + Vector2(randf_range(-1, 1), randf_range(-1, 1)), 2.0 if on else 1.3, Color("ffd66b"))
		return
	draw_rect(Rect2(-8, -4, 16, 8), Palette.OUTLINE)
	draw_rect(Rect2(-7, -3, 14, 6), Color("c8342b"))
	draw_rect(Rect2(-7, -3, 14, 2), Color("e85a4a"))
	draw_line(Vector2(7, 0), Vector2(11, -3), Palette.OUTLINE, 1.0)
	# Искра на кончике фитиля.
	var spark := Vector2(11, -3) + Vector2(randf_range(-1, 1), randf_range(-1, 1))
	draw_circle(spark, 2.0 if on else 1.3, Color("ffd66b"))

func _draw_dashed_circle(r: float, c: Color, w: float) -> void:
	var n := 24
	for i in n:
		if i % 2 == 0:
			var a0 := TAU * i / n + _blink * 0.2
			draw_arc(Vector2.ZERO, r, a0, a0 + TAU / n, 4, c, w)
