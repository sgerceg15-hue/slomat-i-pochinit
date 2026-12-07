## Подрывник (Бахлан): быстрее и прыгает выше Строителя (docs/GDD.md, раздел 3).
## Этап 4: кирка и динамит.
##   Кирка (E / X на геймпаде, держать — бьёт без остановки): бьёт блок перед
##   собой — сначала нижний, потом верхний; если впереди пусто — над головой.
##   С зажатым «вниз» бьёт под ноги.
##   Динамит (Q / B на геймпаде): бросает шашку по дуге вперёд; с зажатым
##   «вниз» кладёт её под ноги. Одновременно горят не больше max_sticks шашек.
## Пинок появится вместе с бочками и ящиками (этап 8).
class_name Demolisher
extends Player

signal pickaxe_hit(cell: Vector2i, hit: bool)
signal dynamite_thrown(stick: Dynamite)

@export_group("Кирка")
## Время одного взмаха (держишь кнопку — взмахи идут подряд).
@export var swing_time := 0.3
## Через сколько секунд после начала взмаха кирка попадает в блок.
@export var hit_delay := 0.12
## Насколько кирка достаёт дальше края тела, пиксели.
@export var reach := 12.0

@export_group("Динамит")
@export var max_sticks := 3
@export var throw_speed := Vector2(220, -320)
## Какую часть своей скорости герой передаёт шашке.
@export var inherit_velocity := 0.5
@export var throw_delay := 0.08

var level: LevelLoader
var explosions: ExplosionSystem
var sticks: Array[Dynamite] = []

var _swing_cd := 0.0
var _hit_pending := -1.0
var _throw_pending := -1.0
var _throw_down := false
var _sfx: SfxBank

const HALF_WIDTH := 10.0   # половина ширины столкновения героя (20 px)

func setup_tools(lvl: LevelLoader, ex: ExplosionSystem) -> void:
	level = lvl
	explosions = ex
	if _sfx == null:
		_sfx = SfxBank.new().setup(["whoosh"], -10.0)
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

	if tool_held("dig") and _swing_cd <= 0.0:
		_swing_cd = swing_time
		_hit_pending = hit_delay
		# Анимация удара 9 кадров при 12,5 к/с ≈ 0,72 с; ускоряем под взмах.
		play_action("pickaxe", swing_time, 0.72 / swing_time)
		if _sfx:
			_sfx.play("whoosh", randf_range(0.9, 1.2))

	if tool_pressed("throw") and _throw_pending < 0.0:
		_prune_sticks()
		if sticks.size() < max_sticks and explosions != null:
			_throw_down = tool_held("down")
			_throw_pending = throw_delay
			play_action("throw", 0.35, 0.72 / 0.35)
		elif has_node("Badge"):
			get_node("Badge").exclaim()  # шашки кончились: «!»

## Клетка, по которой сейчас попадёт кирка (или Vector2i(-9999, -9999), если не во что).
func pick_target() -> Vector2i:
	var none := Vector2i(-9999, -9999)
	if level == null:
		return none
	var T := float(Palette.TILE)
	var p := global_position
	var feet_row := floori((p.y - 1.0) / T)
	var head_row := feet_row - 1
	var col := floori(p.x / T)
	if tool_held("down"):
		var below := Vector2i(col, feet_row + 1)
		# Стоим на стыке двух блоков — бьём тот, что под центром, иначе соседний.
		if level.is_solid(below):
			return below
		var side := Vector2i(floori((p.x + facing * (HALF_WIDTH - 1.0)) / T), feet_row + 1)
		return side if level.is_solid(side) else none
	var front_col := floori((p.x + facing * (HALF_WIDTH + reach)) / T)
	for c in [Vector2i(front_col, feet_row), Vector2i(front_col, head_row)]:
		if level.is_solid(c):
			return c
	var above := Vector2i(col, head_row - 1)
	if level.is_solid(above):
		return above
	return none

## Удар киркой (вызывается в момент попадания взмаха).
func strike() -> void:
	var c := pick_target()
	var hit := c != Vector2i(-9999, -9999)
	if hit:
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
	sticks.append(d)
	dynamite_thrown.emit(d)

func _prune_sticks() -> void:
	var alive: Array[Dynamite] = []
	for s in sticks:
		if is_instance_valid(s) and not s.is_queued_for_deletion():
			alive.append(s)
	sticks = alive
