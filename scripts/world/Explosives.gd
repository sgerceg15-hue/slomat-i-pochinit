## Этап 8 (docs/GDD.md, разделы 4, 7E, 7K). Бочки, ящики с динамитом и газ в комнате:
## расставляет их по символам уровня (B — бочка, D — ящик с динамитом, G — газ)
## и отвечает за их поведение вне самого взрыва:
##   - герой, идущий в бочку или ящик, толкает их перед собой (отдельной кнопки
##     «пинок» нет: все кнопки уже заняты);
##   - кирка по бочке — искра, фитиль, бочка бежит к герою; кирка по ящику — «дзинь»;
##   - кирка по камню рядом с газом — газ вспыхивает;
##   - бочка, увидевшая горящий фитиль ближе 3 тайлов, дрожит и отпрыгивает (гэг 7K-5);
##   - рухнувший блок, упавший на бочку, ящик или газ, поджигает их.
## Сам взрыв и цепочку считает ExplosionSystem, красоту цепочки — ChainReaction.
class_name Explosives
extends Node2D

## Что-то загорелось: kind — "barrel", "crate" или "gas"; by — кто поджёг (или null).
signal lit(kind: String, at: Vector2, by: Node)
## Бочка испугалась огня.
signal scared(at: Vector2)
## Этап 14 (GDD 7K-15): подожгли бочку, а рядом уже бежит другая горящая — «гонка»,
## кто взорвётся первой. at — середина между бочками, by — кто поджёг вторую.
signal race(at: Vector2, by: Node)
## Насколько близко (в клетках) должна быть другая горящая бочка, чтобы начать «гонку».
const RACE_REACH := 6.0

const SYMBOLS := {"B": "barrel", "D": "crate"}
## Как далеко бочка замечает горящий фитиль.
const SCARE_DIST := 3.0 * Palette.TILE
## Насколько близко к удару кирки должен быть газ, чтобы искра его зажгла.
const SPARK_DIST := 1.6 * Palette.TILE
## С какой скоростью герой толкает бочку (доля его скорости) и ящик.
const PUSH_BARREL := 0.9
const PUSH_CRATE := 0.5

var level: LevelLoader
var explosions: ExplosionSystem
var heroes: Array = []
var bodies: Array = []
var gas: Array = []
var _sfx: SfxBank
## Какие фитили уже пугали какую бочку: "бочка:фитиль" → true.
var _seen := {}

func setup(lvl: LevelLoader, ex: ExplosionSystem, hero_list: Array, stability: StabilitySystem = null) -> void:
	level = lvl
	explosions = ex
	heroes = hero_list
	_sfx = SfxBank.new().setup(["fizz", "clink", "squeak", "whoosh"], -8.0)
	add_child(_sfx)
	var T := float(Palette.TILE)
	for sym in SYMBOLS:
		for cell in level.markers.get(sym, []):
			add_body(SYMBOLS[sym], Vector2((cell.x + 0.5) * T, (cell.y + 1) * T))
	for cell in level.markers.get("G", []):
		add_gas(cell)
	for h in heroes:
		if h is Miner:
			h.pickaxe_hit.connect(func(c, hit): _on_pick(h, c, hit))
	if stability != null:
		stability.landed.connect(_on_block_landed)

func add_body(kind: String, cell_bottom: Vector2) -> ExplosiveBody:
	var b := ExplosiveBody.create(kind, cell_bottom, explosions, heroes)
	add_child(b)
	bodies.append(b)
	return b

func add_gas(cell: Vector2i) -> GasPocket:
	var g := GasPocket.create(cell, level.cell_center(cell), explosions)
	add_child(g)
	gas.append(g)
	return g

## Ещё не взорвавшиеся бочки и ящики.
func alive_bodies(kind: String = "") -> Array:
	return bodies.filter(func(b): return is_instance_valid(b) and not b.is_queued_for_deletion() \
		and (kind == "" or b.kind == kind))

func alive_gas() -> Array:
	return gas.filter(func(g): return is_instance_valid(g) and not g.is_queued_for_deletion())

func _physics_process(_delta: float) -> void:
	_push_by_heroes()
	_scare_barrels()

## Герой идёт в бочку — бочка катится перед ним.
func _push_by_heroes() -> void:
	for h in heroes:
		if not is_instance_valid(h) or absf(h.velocity.x) < 10.0:
			continue
		var feet: Vector2 = h.global_position
		for b in alive_bodies():
			var d: Vector2 = b.global_position - feet
			var half: Vector2 = b.size / 2.0
			# Касается сбоку (по высоте перекрываются) и герой идёт в её сторону.
			if absf(d.x) > half.x + 12.0 or d.y > 4.0 or d.y < -54.0 - half.y:
				continue
			if signf(d.x) != signf(h.velocity.x):
				continue
			var k := PUSH_BARREL if b.kind == "barrel" else PUSH_CRATE
			var want: float = h.velocity.x * k
			if absf(b.linear_velocity.x) < absf(want):
				b.sleeping = false
				b.linear_velocity.x = want

## Бочка видит горящий фитиль (шашку или подожжённую бочку) — пугается.
func _scare_barrels() -> void:
	var fires: Array = []
	for n in get_tree().get_nodes_in_group("chainable"):
		if n is GasPocket or not n.is_lit():
			continue
		fires.append(n)
	if fires.is_empty():
		return
	for b in alive_bodies("barrel"):
		if b.is_lit():
			continue
		for f in fires:
			if f == b:
				continue
			var key := "%d:%d" % [b.get_instance_id(), f.get_instance_id()]
			if _seen.has(key) or f.global_position.distance_to(b.global_position) > SCARE_DIST:
				continue
			_seen[key] = true
			if b.scare(f.global_position):
				_sfx.play("squeak", randf_range(1.2, 1.4))
				scared.emit(b.global_position)
			break

## Этап 14: вторая горящая бочка рядом с первой — «гонка». Обе бегут к героям,
## а фитиль у новой чуть короче, чтобы было неясно, какая успеет первой.
func _check_race(b: ExplosiveBody, by: Node) -> void:
	for o in alive_bodies("barrel"):
		if o == b or not o.is_lit() or not o.running:
			continue
		if o.global_position.distance_to(b.global_position) > RACE_REACH * Palette.TILE:
			continue
		b.fuse_left = minf(b.fuse_left, o.fuse_left + 0.3)
		race.emit((o.global_position + b.global_position) / 2.0, by)
		return

## Удар киркой: по бочке — искра и фитиль, по ящику — «дзинь», по камню у газа — вспышка.
func _on_pick(h: Miner, c: Vector2i, hit: bool) -> void:
	var tip: Vector2 = h.global_position + Vector2(h.facing * (Miner.HALF_WIDTH + 12.0), -18.0)
	if h.tool_held("down"):
		tip = h.global_position + Vector2(0, 4)
	for b in alive_bodies():
		var d: Vector2 = (b.global_position - tip).abs()
		if d.x > b.size.x / 2.0 + 8.0 or d.y > b.size.y / 2.0 + 14.0:
			continue
		if b.kind == "barrel" and b.light(h):
			_sfx.play("fizz", 1.2)
			lit.emit("barrel", b.global_position, h)
			_check_race(b, h)
		else:
			_sfx.play("clink", randf_range(0.9, 1.1))
			b.linear_velocity.x += h.facing * 40.0
		return
	if not hit:
		return
	var t := level.block_type(c)
	if not (t == "stone" or t == "bedrock" or t == "mechanism"):
		return
	# Искра от камня: зажигает газ рядом с местом удара.
	var at := level.cell_center(c)
	var first: GasPocket = null
	for g in alive_gas():
		if not g.is_lit() and g.global_position.distance_to(at) <= SPARK_DIST:
			if first == null or g.global_position.distance_to(at) < first.global_position.distance_to(at):
				first = g
	if first != null:
		first.owner_hero = h
		first.ignite_soon(0.05)
		_sfx.play("whoosh", 0.7)
		lit.emit("gas", first.global_position, h)

## Рухнувший блок упал на бочку, ящик или газ — поджигает.
func _on_block_landed(cell: Vector2i, _type: String) -> void:
	var at := level.cell_center(cell)
	for n in get_tree().get_nodes_in_group("chainable"):
		if n is Dynamite or not n.can_chain():
			continue
		if n.global_position.distance_to(at) <= Palette.TILE * 1.1:
			n.ignite_soon(ExplosionSystem.CHAIN_DELAY)
			lit.emit("gas" if n is GasPocket else n.kind, n.global_position, null)
