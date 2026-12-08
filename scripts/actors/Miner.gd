## Общие инструменты обоих героев (docs/GDD.md, раздел 3, таблица способностей):
## кирка, динамит и кнопка «строить». Параметры у героев разные:
##   Бахлан — быстрая кирка, ломает камень, полноценный динамит;
##   Гвоздев — медленная кирка, камень не берёт, слабый динамит (малый радиус,
##   одна шашка за раз).
##   Кирка (E / X на геймпаде, держать — бьёт без остановки): бьёт блок перед
##   собой — сначала нижний, потом верхний; если впереди пусто — над головой.
##   С зажатым «вниз» бьёт под ноги.
##   Динамит (Q / B на геймпаде): бросает шашку по дуге вперёд; с зажатым
##   «вниз» кладёт её под ноги. Шашка берётся из общего запаса (Stock).
##   Строить (Shift / RB): что именно — решают наследники (_build).
class_name Miner
extends Player

signal pickaxe_hit(cell: Vector2i, hit: bool)
signal dynamite_thrown(stick: Dynamite)
signal built_something(kind: String)
signal build_failed

@export_group("Кирка")
## Время одного взмаха (держишь кнопку — взмахи идут подряд).
@export var swing_time := 0.3
## Через сколько секунд после начала взмаха кирка попадает в блок.
@export var hit_delay := 0.12
## Насколько кирка достаёт дальше края тела, пиксели.
@export var reach := 12.0
## Ломает ли кирка камень (у Гвоздева нет: только искры).
@export var pick_breaks_stone := true

@export_group("Динамит")
@export var max_sticks := 3
@export var throw_speed := Vector2(220, -320)
## Какую часть своей скорости герой передаёт шашке.
@export var inherit_velocity := 0.5
@export var throw_delay := 0.08
## Радиус взрыва шашки в тайлах.
@export var stick_radius_tiles := 2.5

var explosions: ExplosionSystem
var stock: Stock
## Этап 6б: если рядом застрял напарник, «строить» означает «тянуть его» (Rescue.gd).
var rescue: Rescue
## Этап 12: «строить» у окошка «Форма 27-Б» или у лебёдки лифта (Machines.try_interact).
## Возвращает true, если нажатие занято (тогда крепь не ставится).
var interact_fn: Callable
var sticks: Array[Dynamite] = []
## Этап 6в: материал, по которому только что ударила кирка ("" — мимо). Для гэгов.
var last_hit_type := ""

var _swing_cd := 0.0
var _hit_pending := -1.0
var _throw_pending := -1.0
var _throw_down := false
var _sfx: SfxBank

const HALF_WIDTH := 10.0   # половина ширины столкновения героя (20 px)
const NO_CELL := Vector2i(-9999, -9999)

func setup_tools(lvl: LevelLoader, ex: ExplosionSystem, st: Stock = null, sup: Supports = null) -> void:
	level = lvl
	explosions = ex
	stock = st
	supports = sup
	if _sfx == null:
		_sfx = SfxBank.new().setup(["whoosh", "knock", "click"], -10.0)
		add_child(_sfx)

func _use_tools(delta: float) -> void:
	if level == null:
		return
	_swing_cd = maxf(_swing_cd - delta, 0.0)
	if _hit_pending >= 0.0:
		_hit_pending -= delta
		if _hit_pending < 0.0:
			strike()
	if _throw_pending >= 0.0:
		_throw_pending -= delta
		if _throw_pending < 0.0:
			_release_stick()

	if tool_held("dig") and _swing_cd <= 0.0 and not climbing:
		_swing_cd = swing_time
		_hit_pending = hit_delay
		# Анимация удара 9 кадров при 12,5 к/с ≈ 0,72 с; ускоряем под взмах.
		play_action("pickaxe", swing_time, 0.72 / swing_time)
		if _sfx:
			_sfx.play("whoosh", randf_range(0.9, 1.2))

	if tool_pressed("throw") and _throw_pending < 0.0:
		_prune_sticks()
		var have := stock == null or stock.can_take_stick()
		if sticks.size() < max_sticks and explosions != null and have:
			if stock != null:
				stock.take_stick()
			_throw_down = tool_held("down")
			_throw_pending = throw_delay
			play_action("throw", 0.35, 0.72 / 0.35)
		else:
			_fail()  # шашки кончились: «!»

	if tool_pressed("build") and supports != null:
		if rescue == null or rescue.rescue_target(self) == null:
			if not (interact_fn.is_valid() and interact_fn.call(self)):
				_build()

## Что строит герой по кнопке «строить». Переопределяют наследники.
func _build() -> void:
	pass

func _fail() -> void:
	if has_node("Badge"):
		get_node("Badge").exclaim()
	build_failed.emit()

## Потратить дерево на постройку (нет запаса — значит, бесплатно).
func _pay_wood(n: int) -> bool:
	return stock == null or stock.spend("wood", n)

func _built(kind: String) -> void:
	if _sfx:
		_sfx.play("knock", 1.3)
	built_something.emit(kind)

## Ряд, в котором стоят ноги героя.
func feet_row() -> int:
	return floori((global_position.y - 1.0) / Palette.TILE)

## Столбец перед героем (соседний, если герой стоит посередине клетки).
func front_col(extra: float = 14.0) -> int:
	return floori((global_position.x + facing * (HALF_WIDTH + extra)) / Palette.TILE)

## Клетка, по которой сейчас попадёт кирка (или NO_CELL, если не во что).
func pick_target() -> Vector2i:
	if level == null:
		return NO_CELL
	var T := float(Palette.TILE)
	var p := global_position
	var fr := feet_row()
	var head_row := fr - 1
	var col := floori(p.x / T)
	if tool_held("down"):
		var below := Vector2i(col, fr + 1)
		# Стоим на стыке двух блоков — бьём тот, что под центром, иначе соседний.
		if level.is_solid(below):
			return below
		var side := Vector2i(floori((p.x + facing * (HALF_WIDTH - 1.0)) / T), fr + 1)
		return side if level.is_solid(side) else NO_CELL
	var fc := front_col(reach)
	for c in [Vector2i(fc, fr), Vector2i(fc, head_row)]:
		if level.is_solid(c):
			return c
	var above := Vector2i(col, head_row - 1)
	if level.is_solid(above):
		return above
	return NO_CELL

## Удар киркой (вызывается в момент попадания взмаха).
func strike() -> void:
	var c := pick_target()
	var hit := c != NO_CELL
	last_hit_type = level.block_type(c) if hit else ""
	if hit:
		var t := level.block_type(c)
		if t == "stone" and not pick_breaks_stone:
			level.block_resisted.emit(c, t)   # только искры
		else:
			level.damage_cell(c, Blocks.PICKAXE_DAMAGE, "pickaxe", global_position + Vector2(0, -27))
	pickaxe_hit.emit(c, hit)

func _release_stick() -> void:
	var start := global_position + Vector2(facing * 12.0, -40.0)
	var vel: Vector2
	if _throw_down:
		start = global_position + Vector2(facing * 6.0, -12.0)
		vel = Vector2(facing * 40.0, -40.0)
	else:
		vel = Vector2(facing * throw_speed.x, throw_speed.y) + velocity * inherit_velocity
	# Не выпускаем шашку внутри стены: если перед лицом блок, кладём у ног.
	if level.is_solid(level.world_to_cell(start)):
		start = global_position + Vector2(0, -16.0)
		vel = Vector2(0, -60.0)
	var d := explosions.throw_dynamite(start, vel, self)
	d.radius = stick_radius_tiles * Palette.TILE
	sticks.append(d)
	dynamite_thrown.emit(d)

func _prune_sticks() -> void:
	var alive: Array[Dynamite] = []
	for s in sticks:
		if is_instance_valid(s) and not s.is_queued_for_deletion():
			alive.append(s)
	sticks = alive
