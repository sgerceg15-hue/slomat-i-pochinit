## ЧИСТАЯ ЛОГИКА (scripts/logic/, см. docs/PORTING.md): без узлов Godot, рисования и ввода.
##
## Унитаз-трон начальника (этап 12в; GDD, раздел 5, комната 9: «секретная комната
## с туалетом начальника», 7K №4). Герой подходит и садится (касанием); посидев
## sit_time секунд, дёргает цепочку: смыв, фонтан подбрасывает героя. Первый раз —
## «премия начальника» (монеты coins). Потом трон отдыхает cooldown секунд.
##
## События: {"type": "sit", "throne", "hero"}, {"type": "flush", "throne", "hero", "coins"}.
class_name ThroneLogic
extends RefCounted

var cfg := {
	"sit_time": 1.2,
	"cooldown": 2.5,
	"coins": 3,
}
## Троны: {id, cell, state: "idle" | "sitting" | "rest", t, hero, uses}.
var thrones: Array[Dictionary] = []

func configure(d: Dictionary) -> ThroneLogic:
	cfg.merge(d, true)
	return self

func add_throne(cell: Vector2i) -> int:
	thrones.append({"id": thrones.size(), "cell": cell, "state": "idle", "t": 0.0, "hero": -1, "uses": 0})
	return thrones.size() - 1

## Герой hero коснулся трона id.
func touch(id: int, hero: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var th: Dictionary = thrones[id]
	if th.state != "idle":
		return out
	th.state = "sitting"
	th.t = 0.0
	th.hero = hero
	out.append({"type": "sit", "throne": id, "hero": hero})
	return out

func tick(delta: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for th in thrones:
		match String(th.state):
			"sitting":
				th.t += delta
				if th.t >= float(cfg.sit_time):
					var coins: int = int(cfg.coins) if th.uses == 0 else 0
					th.uses += 1
					th.state = "rest"
					th.t = 0.0
					out.append({"type": "flush", "throne": th.id, "hero": th.hero, "coins": coins})
			"rest":
				th.t += delta
				if th.t >= float(cfg.cooldown):
					th.state = "idle"
					th.hero = -1
	return out
