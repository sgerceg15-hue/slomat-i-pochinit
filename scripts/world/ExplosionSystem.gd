## Взрывы (docs/GDD.md, раздел 4).
## - Блоки в радиусе получают урон Blocks.EXPLOSION_DAMAGE: земля и дерево
##   ломаются, камень выдерживает один взрыв, коренная порода не ломается.
## - Героев, обломки и шашки толкает импульсом: чем ближе, тем сильнее.
## - Шашки в радиусе поджигаются через 0,15 с (цепочка).
## - Вспышка, огненное кольцо, пыль, тряска камеры, звук.
## Этап 8: всё, что взрывается (шашки, бочки, ящики с динамитом, газ), лежит в
## группе "chainable" и умеет ignite_soon(задержка, номер цепочки), can_chain(),
## is_lit(). Взрыв поджигает соседей через 0,15 с и передаёт им номер своей
## цепочки; каждое звено — сигнал chain_link. «Пик» цепочки — звено, после
## которого не осталось ни одного подожжённого звена этой цепочки (последний взрыв).
class_name ExplosionSystem
extends Node2D

signal exploded(at: Vector2, radius: float)
## Этап 6в: то же, плюс кто устроил взрыв (герой, бросивший шашку, или null).
signal blasted(at: Vector2, radius: float, by: Node)
## Этап 8: звено цепочки. id — номер цепочки, count — какое по счёту звено,
## peak — это последнее звено (дальше гореть нечему).
signal chain_link(id: int, count: int, at: Vector2, peak: bool)

const CHAIN_DELAY := 0.15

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
## Этап 8: цепочки. id → {count, at}.
var chains := {}
var _next_chain := 1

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

## Этап 12б: насколько текущий взрыв бьёт по морали (1 — как обычно). Читает
## Morale в обработчике сигнала exploded; хлопок спор — «пф», он слабее.
var hurt_scale := 1.0

## damage — урон блокам (газ слабее: 2), push_scale — сила толчка,
## hurt — во сколько раз слабее (или сильнее) взрыв бьёт по морали.
func explode(at: Vector2, radius: float, source: Node = null, damage: int = Blocks.EXPLOSION_DAMAGE,
		push_scale: float = 1.0, hurt: float = 1.0) -> void:
	var cid := 0
	if source != null and source.get("chain_id") != null:
		cid = int(source.chain_id)
	if cid == 0:
		cid = _next_chain
		_next_chain += 1
	# Кто устроил взрыв: герой, бросивший шашку (или поджёгший бочку), иначе сам источник.
	var by = null
	if source != null:
		by = source.get("owner_hero") if "owner_hero" in source else source
	if not is_instance_valid(by):
		by = null
	_damage_blocks(at, radius, damage)
	# Сначала поджигаем соседей, потом толкаем: подожжённые бочки и ящики толчок
	# не сдвигает, иначе цепочка «съезжает» и звенья срабатывают разом.
	_chain(at, radius, source, cid, by)
	_push(at, radius, source, push_scale)
	ExplosionFx.spawn(self, at, radius)
	_sfx.play("boom", randf_range(0.85, 1.05) * (1.25 if damage < Blocks.EXPLOSION_DAMAGE else 1.0))
	hurt_scale = hurt
	exploded.emit(at, radius)
	hurt_scale = 1.0
	blasted.emit(at, radius, by)
	var ch: Dictionary = chains.get(cid, {"count": 0})
	ch.count += 1
	ch.at = at
	chains[cid] = ch
	var peak := not chain_pending(cid)
	if peak:
		chains.erase(cid)
	chain_link.emit(cid, ch.count, at, peak)

## Горит ли ещё хоть одно звено цепочки cid.
func chain_pending(cid: int) -> bool:
	for n in get_tree().get_nodes_in_group("chainable"):
		if int(n.chain_id) == cid and n.is_lit() and not n.is_queued_for_deletion():
			return true
	return false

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

func _damage_blocks(at: Vector2, radius: float, damage: int = Blocks.EXPLOSION_DAMAGE) -> void:
	if level == null:
		return
	for c in cells_in_radius(at, radius):
		var t := level.block_type(c)
		if t == "" or not Blocks.is_breakable(t) or level.is_protected(c):
			continue
		var hp := level.block_hp(c) - damage
		if hp > 0:
			# Без вспышки и звука на каждый блок: трещины перерисуем один раз.
			level.damage_hp[c] = hp
		else:
			level.remove_cell(c)
			level.block_broken.emit(c, t, "explosion", at)
	if block_fx != null:
		block_fx.refresh()

func _push(at: Vector2, radius: float, source: Node, scale: float = 1.0) -> void:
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
		h.knockback(dir * hero_push * scale * (0.35 + 0.65 * k))
	for b in get_tree().get_nodes_in_group("pushable"):
		if b == source or not (b is RigidBody2D):
			continue
		if b is ExplosiveBody and b.is_lit():
			continue
		var d: Vector2 = b.global_position - at
		var dist := d.length()
		if dist > reach:
			continue
		var k := 1.0 - dist / reach
		var dir := (d.normalized() if dist > 1.0 else Vector2.UP) + Vector2(0, -0.4)
		b.sleeping = false
		# Бочки и ящики тяжелее на подъём: «push_factor» (иначе цепочку разносит).
		var f: float = b.get("push_factor") if b.get("push_factor") != null else 1.0
		b.apply_central_impulse(dir.normalized() * body_push * scale * k * f * b.mass)

func _chain(at: Vector2, radius: float, source: Node, cid: int = 0, by = null) -> void:
	for n in get_tree().get_nodes_in_group("chainable"):
		if n == source or not n.can_chain() or n.is_queued_for_deletion():
			continue
		if n.global_position.distance_to(at) <= radius + float(n.chain_margin):
			if by != null and n.get("owner_hero") == null:
				n.owner_hero = by
			n.ignite_soon(CHAIN_DELAY, cid)
