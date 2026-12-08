## ЧИСТАЯ ЛОГИКА (scripts/logic/, см. docs/PORTING.md): без узлов Godot, рисования и ввода.
##
## Механический капкан Гвоздева (этап 12в; GDD, раздел 3: «Ловушки: Строитель —
## механические», раздел 5: босс). Заготовки капканов «%» лежат в комнате. Подобрать
## может только Строитель (касанием), поставить — кнопкой «строить»: капкан встаёт
## на пол перед ним и взводится. Тяжёлый враг (крот-прораб, босс), наступивший на
## взведённый капкан, застревает на hold секунд — его можно ударить. Герои капкан
## не задевают (лёгкие). Заготовка возвращается на место через respawn секунд
## после установки — капканов хватит всегда, тупика нет. Взведённых — не больше max.
##
## Мир логика спрашивает через объект world (см. docs/PORTING.md):
##   world.can_trap(cell) -> bool — клетка пустая, под ней пол.
##
## События: {"type": "kit_taken", "kit", "hero"}, {"type": "set", "trap", "cell", "hero"},
##   {"type": "fail", "hero"}, {"type": "caught", "trap", "target"}, {"type": "released", "trap"},
##   {"type": "kit_back", "kit"}.
class_name TrapLogic
extends RefCounted

var cfg := {
	"hold": 6.0,       # сколько секунд держит пойманного
	"respawn": 4.0,    # через сколько секунд заготовка снова на месте
	"max": 2,          # сколько капканов может стоять одновременно
	"reach": 1,        # с какого расстояния (клеток) можно подобрать заготовку
}
## Заготовки: {id, cell, state: "ready" | "carried" | "away", t, hero}.
var kits: Array[Dictionary] = []
## Капканы: {id, cell, state: "armed" | "snapped" | "gone", t, target}.
var traps: Array[Dictionary] = []

func configure(d: Dictionary) -> TrapLogic:
	cfg.merge(d, true)
	return self

func add_kit(cell: Vector2i) -> int:
	kits.append({"id": kits.size(), "cell": cell, "state": "ready", "t": 0.0, "hero": -1})
	return kits.size() - 1

## Несёт ли герой hero заготовку.
func carried_by(hero: int) -> Dictionary:
	for k in kits:
		if k.state == "carried" and k.hero == hero:
			return k
	return {}

## Герой hero стоит в клетке cell. can_carry — умеет ли он ставить капканы.
func touch(hero: int, cell: Vector2i, can_carry: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not can_carry or not carried_by(hero).is_empty():
		return out
	for k in kits:
		if k.state == "ready" and absi(k.cell.x - cell.x) <= int(cfg.reach) and absi(k.cell.y - cell.y) <= 1:
			k.state = "carried"
			k.hero = hero
			out.append({"type": "kit_taken", "kit": k.id, "hero": hero})
			break
	return out

func armed_count() -> int:
	return traps.filter(func(t): return t.state != "gone").size()

## Поставить капкан в клетку cell (перед героем).
func place(hero: int, cell: Vector2i, world) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var k := carried_by(hero)
	if k.is_empty():
		return out
	if not world.can_trap(cell) or trap_at(cell) >= 0:
		out.append({"type": "fail", "hero": hero})
		return out
	# Лишний капкан: самый старый «уходит в утиль».
	if armed_count() >= int(cfg.max):
		for t in traps:
			if t.state == "armed":
				t.state = "gone"
				out.append({"type": "released", "trap": t.id, "cell": t.cell})
				break
	var id := traps.size()
	traps.append({"id": id, "cell": cell, "state": "armed", "t": 0.0, "target": null})
	k.state = "away"
	k.t = 0.0
	k.hero = -1
	out.append({"type": "set", "trap": id, "cell": cell, "hero": hero})
	return out

## Взведённый капкан в клетке (id или -1).
func trap_at(cell: Vector2i) -> int:
	for t in traps:
		if t.state == "armed" and t.cell == cell:
			return t.id
	return -1

## Враг target наступил в клетку cell: попался?
func step(target, cell: Vector2i) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var id := trap_at(cell)
	if id < 0:
		return out
	var t: Dictionary = traps[id]
	t.state = "snapped"
	t.t = 0.0
	t.target = target
	out.append({"type": "caught", "trap": id, "target": target, "cell": cell})
	return out

## Пойманного ударили или он вырвался: капкан разломан.
func release(target) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for t in traps:
		if t.state == "snapped" and t.target == target:
			t.state = "gone"
			out.append({"type": "released", "trap": t.id, "cell": t.cell})
	return out

func holding(target) -> bool:
	for t in traps:
		if t.state == "snapped" and t.target == target:
			return true
	return false

func tick(delta: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for t in traps:
		if t.state == "snapped":
			t.t += delta
			if t.t >= float(cfg.hold):
				t.state = "gone"
				out.append({"type": "released", "trap": t.id, "cell": t.cell, "target": t.target})
	for k in kits:
		if k.state == "away":
			k.t += delta
			if k.t >= float(cfg.respawn):
				k.state = "ready"
				out.append({"type": "kit_back", "kit": k.id})
	return out
