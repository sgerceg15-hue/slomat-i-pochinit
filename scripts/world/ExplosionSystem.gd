## Взрывы (docs/GDD.md, раздел 4).
## - Блоки в радиусе получают урон Blocks.EXPLOSION_DAMAGE: земля и дерево
##   ломаются, камень выдерживает один взрыв, коренная порода не ломается.
## - Героев, обломки и шашки толкает импульсом: чем ближе, тем сильнее.
## - Шашки в радиусе поджигаются через 0,15 с (цепочка).
## - Вспышка, огненное кольцо, пыль, тряска камеры, звук.
class_name ExplosionSystem
extends Node2D

signal exploded(at: Vector2, radius: float)
## Этап 6в: то же, плюс кто устроил взрыв (герой, бросивший шашку, или null).
signal blasted(at: Vector2, radius: float, by: Node)

## Во сколько раз дальше радиуса разрушения достаёт толчок.
@export var push_reach := 1.7
## Скорость, которую получает герой в самом центре взрыва (пиксели/сек).
@export var hero_push := 560.0
## Импульс для обломков и шашек в центре.
@export var body_push := 340.0

var level: LevelLoader
var heroes: Array = []
var block_fx: BlockFx
var _sfx: SfxBank

func setup(lvl: LevelLoader, hero_list: Array, fx: BlockFx = null) -> void:
	level = lvl
	heroes = hero_list
	block_fx = fx
	_sfx = SfxBank.new().setup(["boom", "fizz"], -4.0)
	add_child(_sfx)

## Бросить шашку (её создаёт Подрывник).
func throw_dynamite(at: Vector2, vel: Vector2, by: Node = null) -> Dynamite:
	var d := Dynamite.create(self, at, vel, by)
	add_child(d)
	_sfx.play("fizz", randf_range(0.95, 1.1))
	return d

func explode(at: Vector2, radius: float, source: Node = null) -> void:
	_damage_blocks(at, radius)
	_push(at, radius, source)
	_chain(at, radius, source)
	ExplosionFx.spawn(self, at, radius)
	_sfx.play("boom", randf_range(0.85, 1.05))
	exploded.emit(at, radius)
	var by: Node = source.owner_hero if source is Dynamite else source
	blasted.emit(at, radius, by if is_instance_valid(by) else null)

## Клетки, центр которых попал в круг взрыва.
func cells_in_radius(at: Vector2, radius: float) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var lo := level.world_to_cell(at - Vector2(radius, radius))
	var hi := level.world_to_cell(at + Vector2(radius, radius))
	for y in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			var c := Vector2i(x, y)
			if level.cell_center(c).distance_to(at) <= radius:
				out.append(c)
	return out

func _damage_blocks(at: Vector2, radius: float) -> void:
	if level == null:
		return
	for c in cells_in_radius(at, radius):
		var t := level.block_type(c)
		if t == "" or not Blocks.is_breakable(t) or level.is_protected(c):
			continue
		var hp := level.block_hp(c) - Blocks.EXPLOSION_DAMAGE
		if hp > 0:
			# Без вспышки и звука на каждый блок: трещины перерисуем один раз.
			level.damage_hp[c] = hp
		else:
			level.remove_cell(c)
			level.block_broken.emit(c, t, "explosion", at)
	if block_fx != null:
		block_fx.refresh()

func _push(at: Vector2, radius: float, source: Node) -> void:
	var reach := radius * push_reach
	for h in heroes:
		if not is_instance_valid(h):
			continue
		var center: Vector2 = h.global_position + Vector2(0, -27)
		var d := center - at
		var dist := d.length()
		if dist > reach:
			continue
		var k := 1.0 - dist / reach
		var dir := (d.normalized() if dist > 1.0 else Vector2.UP)
		# Немного вверх, чтобы героя подбрасывало, а не вдавливало в пол.
		dir = (dir + Vector2(0, -0.6)).normalized()
		h.knockback(dir * hero_push * (0.35 + 0.65 * k))
	for b in get_tree().get_nodes_in_group("pushable"):
		if b == source or not (b is RigidBody2D):
			continue
		var d: Vector2 = b.global_position - at
		var dist := d.length()
		if dist > reach:
			continue
		var k := 1.0 - dist / reach
		var dir := (d.normalized() if dist > 1.0 else Vector2.UP) + Vector2(0, -0.4)
		b.sleeping = false
		b.apply_central_impulse(dir.normalized() * body_push * k * b.mass)

func _chain(at: Vector2, radius: float, source: Node) -> void:
	for d in get_tree().get_nodes_in_group("dynamite"):
		if d != source and d.global_position.distance_to(at) <= radius:
			d.ignite_soon()
