## Один кусок-обломок разрушенного блока: маленькое физическое тело
## цвета своего материала. Сталкивается только с миром (не с героями),
## его толкают взрывы. Лишние и давно лежащие обломки DebrisSystem
## «запекает» в неподвижную россыпь, чтобы не тратить физику.
class_name Debris
extends RigidBody2D

const LAYER := 4   # слой 3 «обломки» (битовая маска 4)

var type_name := ""
var color := Palette.DIRT
var dark := Palette.DIRT_DARK
var size := Vector2(8, 8)
var age := 0.0

static func create(t: String, sz: Vector2) -> Debris:
	var d := Debris.new()
	d.type_name = t
	d.color = Blocks.def(t).get("color", Palette.DIRT)
	d.dark = Blocks.def(t).get("dark", Palette.DIRT_DARK)
	d.size = sz
	d.collision_layer = LAYER
	d.collision_mask = 1
	d.mass = 0.2 * sz.x * sz.y / 64.0
	d.gravity_scale = 1.0
	var mat := PhysicsMaterial.new()
	mat.bounce = 0.15
	mat.friction = 0.9
	d.physics_material_override = mat
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = sz
	shape.shape = rect
	d.add_child(shape)
	d.add_to_group("debris")
	d.add_to_group("pushable")
	return d

func _physics_process(delta: float) -> void:
	age += delta

func _draw() -> void:
	var r := Rect2(-size / 2.0, size)
	draw_rect(r.grow(1), Palette.OUTLINE)
	draw_rect(r, color)
	draw_rect(Rect2(r.position + Vector2(0, r.size.y - 2), Vector2(r.size.x, 2)), dark)
