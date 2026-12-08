## ЧИСТАЯ ЛОГИКА (scripts/logic/, см. docs/PORTING.md): без узлов Godot, рисования и ввода.
##
## Двери кабинетов (этап 12в; GDD, раздел 5, комната 9 «Кабинеты»; 7J2 и 7K №14
## «дверь открывается наружу и бьёт стоящего по лбу»). Дверь — проём в перегородке
## (сквозь неё можно пройти). Герой входит в проём — дверь распахивается в ту сторону,
## куда он идёт. Если с той стороны вплотную стоит другой герой — получает дверью
## по лбу (событие smack). Когда в проёме никого нет open_time секунд — закрывается.
## Позиции в пикселях: cell — клетка двери (нижняя), клетка — cfg.tile пикселей.
## Герои передаются в tick списком {id, pos (ноги), vel}.
##
## События: {"type": "open", "door", "hero", "dir"}, {"type": "smack", "door", "hero", "dir"},
##   {"type": "close", "door"}.
class_name DoorLogic
extends RefCounted

var cfg := {
	"tile": 32.0,
	"open_time": 1.2,   # через сколько секунд пустой проём закрывается
	"smack_reach": 1.4, # на сколько клеток за дверью достаёт удар
}
## Двери: {id, cell, state: "closed" | "open", dir (куда открыта: -1/1), t, smacks}.
var doors: Array[Dictionary] = []

func configure(d: Dictionary) -> DoorLogic:
	cfg.merge(d, true)
	return self

func add_door(cell: Vector2i) -> int:
	doors.append({"id": doors.size(), "cell": cell, "state": "closed", "dir": 1, "t": 0.0, "smacks": 0})
	return doors.size() - 1

func _center_x(d: Dictionary) -> float:
	return (d.cell.x + 0.5) * float(cfg.tile)

func _in_doorway(d: Dictionary, h: Dictionary) -> bool:
	var t: float = cfg.tile
	return absf(h.pos.x - _center_x(d)) < t * 0.45 and h.pos.y > d.cell.y * t and h.pos.y <= (d.cell.y + 1) * t + 2.0

func tick(delta: float, heroes: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var t: float = cfg.tile
	for d in doors:
		var someone := false
		for h in heroes:
			if _in_doorway(d, h):
				someone = true
				if d.state == "closed":
					var dir := signf(h.vel.x)
					if dir == 0.0:
						dir = signf(_center_x(d) - h.pos.x)
					if dir == 0.0:
						dir = 1.0
					d.state = "open"
					d.dir = int(dir)
					d.t = 0.0
					out.append({"type": "open", "door": d.id, "hero": h.id, "dir": d.dir})
					# Кто стоит прямо за дверью — получает по лбу.
					for o in heroes:
						if o.id == h.id:
							continue
						var off: float = (o.pos.x - _center_x(d)) * d.dir
						if off > t * 0.3 and off <= t * float(cfg.smack_reach) and absf(o.pos.y - h.pos.y) < t:
							d.smacks += 1
							out.append({"type": "smack", "door": d.id, "hero": o.id, "dir": d.dir})
		if d.state == "open":
			if someone:
				d.t = 0.0
			else:
				d.t += delta
				if d.t >= float(cfg.open_time):
					d.state = "closed"
					out.append({"type": "close", "door": d.id})
	return out
