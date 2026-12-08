## Обломки (docs/GDD.md, раздел 4): при разрушении блока из него вылетают
## куски. Одновременно активных физических обломков не больше max_active (150);
## лишние (самые старые) и давно улёгшиеся «запекаются» в неподвижную россыпь —
## она только рисуется и не нагружает физику. Если блок под россыпью
## разрушили, россыпь снова становится физическими обломками и падает.
## На этапе 6 из обломков будут выпадать ресурсы (дерево, камень).
class_name DebrisSystem
extends Node2D

signal baked(count: int)

@export var max_active := 150
## Обломок, который лежит неподвижно дольше этого, запекается.
@export var settle_time := 4.0
## Сколько запечённых кусков храним (старые исчезают, их никто не заметит).
@export var max_rubble := 1500

var level: LevelLoader
var active: Array[Debris] = []
## Запечённые обломки: [{pos, size, rot, type}].
var rubble: Array[Dictionary] = []

var _rubble_layer: Node2D

func setup(lvl: LevelLoader) -> void:
	level = lvl
	_rubble_layer = Node2D.new()
	_rubble_layer.name = "Rubble"
	_rubble_layer.draw.connect(_draw_rubble)
	add_child(_rubble_layer)
	level.block_broken.connect(_on_block_broken)

func active_count() -> int:
	return active.size()

func _on_block_broken(cell: Vector2i, type_name: String, cause: String, from: Vector2) -> void:
	var n := int(Blocks.def(type_name).get("debris", 0))
	var center := level.cell_center(cell)
	var away := (center - from)
	away = away.normalized() if away.length() > 1.0 else Vector2.UP
	var push := 260.0 if cause == "explosion" else 90.0
	for i in n:
		var sz := Vector2(randi_range(6, 11), randi_range(5, 9))
		var offset := Vector2(randf_range(-9, 9), randf_range(-9, 9))
		var v := away * push * randf_range(0.6, 1.2) + Vector2(randf_range(-60, 60), randf_range(-120, -40))
		spawn(type_name, center + offset, sz, v)
	_release_rubble_above(cell)
	_wake_near(center)

## Создаёт физический обломок. Если их уже max_active, старейший запекается.
func spawn(type_name: String, at: Vector2, sz: Vector2, vel: Vector2) -> Debris:
	while active.size() >= max_active:
		_bake(active[0])
	var d := Debris.create(type_name, sz)
	d.position = at
	d.linear_velocity = vel
	d.angular_velocity = randf_range(-8.0, 8.0)
	add_child(d)
	active.append(d)
	d.tree_exited.connect(func(): active.erase(d))
	return d

func _physics_process(_delta: float) -> void:
	# Давно лежащие обломки превращаем в россыпь (не больше 10 за кадр).
	var n := 0
	for d in active.duplicate():
		if n >= 10:
			break
		if d.age > settle_time and (d.sleeping or d.linear_velocity.length() < 2.0):
			_bake(d)
			n += 1
	if n > 0:
		baked.emit(n)

func _bake(d: Debris) -> void:
	active.erase(d)
	# Если обломок висит в воздухе (его вытеснили по лимиту), кладём его как есть:
	# под ним проверка _release_rubble_above всё равно уронит его при следующем разрушении.
	rubble.append({"pos": d.global_position, "size": d.size, "rot": d.rotation, "type": d.type_name})
	if rubble.size() > max_rubble:
		rubble.pop_front()
	d.queue_free()
	_rubble_layer.queue_redraw()

## Россыпь над клеткой снова падает (клетку обрушили или убрали).
func release_above(cell: Vector2i) -> void:
	_release_rubble_above(cell)
	_wake_near(level.cell_center(cell))

## Россыпь, лежавшая на разрушенной клетке, снова падает.
func _release_rubble_above(cell: Vector2i) -> void:
	var r := Rect2(Vector2(cell) * Palette.TILE - Vector2(0, 14), Vector2(Palette.TILE, 16))
	var keep: Array[Dictionary] = []
	var fall: Array[Dictionary] = []
	for piece in rubble:
		if r.has_point(piece.pos):
			fall.append(piece)
		else:
			keep.append(piece)
	if fall.is_empty():
		return
	rubble = keep
	for piece in fall:
		var d := spawn(piece.type, piece.pos, piece.size, Vector2.ZERO)
		d.rotation = piece.rot
	_rubble_layer.queue_redraw()

## Разбудить уснувшие рядом обломки, иначе они повиснут над пустотой.
func _wake_near(p: Vector2) -> void:
	for d in active:
		if d.sleeping and d.global_position.distance_to(p) < Palette.TILE * 1.6:
			d.sleeping = false

func _draw_rubble() -> void:
	for piece in rubble:
		var def := Blocks.def(piece.type)
		_rubble_layer.draw_set_transform(piece.pos, piece.rot)
		var r := Rect2(-piece.size / 2.0, piece.size)
		_rubble_layer.draw_rect(r.grow(1), Palette.OUTLINE)
		_rubble_layer.draw_rect(r, def.get("color", Palette.DIRT))
	_rubble_layer.draw_set_transform(Vector2.ZERO)
