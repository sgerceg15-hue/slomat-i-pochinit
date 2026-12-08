## ЧИСТАЯ ЛОГИКА (scripts/logic/, см. docs/PORTING.md): без узлов Godot, рисования и ввода.
##
## Бикфордов шнур и взрывная машинка (этап 12б; GDD, раздел 5, комната 7
## «Склад взрывчатки»: запустить цепную реакцию так, чтобы безопасный маршрут
## остался целым).
##   Шнур «j» лежит по клеткам (в Tiled удобно рисовать прямоугольниками). Подожгли
##     клетку — огонёк бежит по шнуру во все стороны (соседи по горизонтали
##     и вертикали), burn_time секунд на клетку, и поджигает всё взрывчатое рядом
##     с горящей клеткой (это делает адаптер). Сгоревший шнур не горит снова.
##   Кирка перерубает шнур (даже горящий): клетка пропадает, огонёк дальше не пройдёт.
##     Так отрезают ветки, которые ведут к бочкам под мостком.
##   Взрывная машинка «x»: «строить» рядом — ручка вниз, загораются клетки шнура
##     вокруг машинки (в соседних клетках, включая диагональ).
##   Взрыв, задевший клетку шнура, тоже его поджигает.
##
## События tick() / ignite() / press():
##   {"type": "burn", "cell"} — клетка загорелась (адаптер поджигает соседние бочки);
##   {"type": "burnt", "cell"} — догорела;
##   {"type": "cut", "cell"} — перерублена;
##   {"type": "press", "plunger"} — ручку машинки опустили.
class_name FuseLogic
extends RefCounted

var cfg := {
	"burn_time": 0.3,   # секунд горит одна клетка, прежде чем огонёк перейдёт дальше
}
## Клетки шнура: Vector2i → {"state": "rope" | "burning" | "burnt", "t": float}.
var cells := {}
## Машинки: {id, cell, pressed: bool}.
var plungers: Array[Dictionary] = []

const NEIGHBOURS := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]

func configure(d: Dictionary) -> FuseLogic:
	cfg.merge(d, true)
	return self

func add_cell(c: Vector2i) -> void:
	cells[c] = {"state": "rope", "t": 0.0}

func add_plunger(c: Vector2i) -> int:
	plungers.append({"id": plungers.size(), "cell": c, "pressed": false})
	return plungers.size() - 1

func state(c: Vector2i) -> String:
	return String(cells.get(c, {}).get("state", ""))

func is_burning() -> bool:
	for c in cells:
		if cells[c].state == "burning":
			return true
	return false

func burning_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c in cells:
		if cells[c].state == "burning":
			out.append(c)
	return out

func ignite(c: Vector2i) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if state(c) == "rope":
		cells[c] = {"state": "burning", "t": 0.0}
		out.append({"type": "burn", "cell": c})
	return out

## Кирка по клетке шнура (целой или даже горящей — огонёк дальше не пройдёт).
func cut(c: Vector2i) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if state(c) == "rope" or state(c) == "burning":
		cells.erase(c)
		out.append({"type": "cut", "cell": c})
	return out

## Ручка машинки вниз: поджигает шнур вокруг. Повторно — ничего (ручка уже внизу).
func press(id: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if id < 0 or id >= plungers.size() or plungers[id].pressed:
		return out
	var p: Dictionary = plungers[id]
	p.pressed = true
	out.append({"type": "press", "plunger": id, "cell": p.cell})
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			out.append_array(ignite(p.cell + Vector2i(dx, dy)))
	return out

func tick(delta: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var done: Array[Vector2i] = []
	for c in cells:
		var s: Dictionary = cells[c]
		if s.state != "burning":
			continue
		s.t += delta
		if s.t >= float(cfg.burn_time):
			done.append(c)
	for c in done:
		cells[c].state = "burnt"
		out.append({"type": "burnt", "cell": c})
		for n in NEIGHBOURS:
			out.append_array(ignite(c + n))
	return out
