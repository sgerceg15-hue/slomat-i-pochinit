## ЧИСТАЯ ЛОГИКА (scripts/logic/, см. docs/PORTING.md): не знает про узлы Godot,
## рисование, звук и ввод. Только числа, клетки и словари; всё, что происходит,
## возвращается списком событий, а исполняет их адаптер (scripts/world/Caves.gd).
##
## Грибные споры (этап 12б; GDD, раздел 5, комната 6 «Споровый зал»; 7K №10).
## Гроздь спор висит в клетке. От тепла (взрыв рядом, горящий шнур, искрящий фитиль
## шашки) она swell_time секунд раздувается и хлопает: маленький взрыв, который
## подбрасывает героев и поджигает соседние грозди (цепочка). Через regrow секунд
## (если больше 0) на том же месте вырастает новая гроздь — поэтому ошибиться
## не страшно: споры, нужные для прохода, вернутся.
##
## События tick() / heat():
##   {"type": "swell", "id"}  — гроздь начала раздуваться;
##   {"type": "pop", "id", "cell"} — хлопнула (адаптер устраивает взрыв);
##   {"type": "regrow", "id", "cell"} — выросла заново.
class_name SporeLogic
extends RefCounted

## Настройки по умолчанию (перекрываются разделом "spores" в data/caves.json).
var cfg := {
	"swell_time": 0.45,   # сколько секунд раздувается перед хлопком
	"regrow": 12.0,       # через сколько секунд вырастает новая гроздь (0 — никогда)
}
## Грозди: {id, cell, state: "idle" | "swell" | "gone", t (таймер состояния), delay, regrow}.
var pods: Array[Dictionary] = []

func configure(d: Dictionary) -> SporeLogic:
	cfg.merge(d, true)
	return self

## Добавить гроздь в клетку. regrow < 0 — взять из настроек.
func add_pod(cell: Vector2i, regrow: float = -1.0) -> int:
	var id := pods.size()
	pods.append({"id": id, "cell": cell, "state": "idle", "t": 0.0, "delay": 0.0,
		"regrow": float(cfg.regrow) if regrow < 0.0 else regrow})
	return id

func pod(id: int) -> Dictionary:
	return pods[id] if id >= 0 and id < pods.size() else {}

## Гроздь можно поджечь (она на месте и ещё не раздувается).
func can_heat(id: int) -> bool:
	return pod(id).get("state", "") == "idle"

## Гроздь раздувается или вот-вот начнёт (для цепочек: «звено ещё горит»).
func is_lit(id: int) -> bool:
	return pod(id).get("state", "") == "swell"

## Тепло дошло до грозди: через delay секунд она начнёт раздуваться.
## Возвращает события (пустой список, если гроздь уже занята или её нет).
func heat(id: int, delay: float = 0.0) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var p := pod(id)
	if p.is_empty():
		return out
	if p.state == "swell":
		# Уже горит: более раннее тепло может только ускорить хлопок.
		p.delay = minf(p.delay, delay)
		return out
	if p.state != "idle":
		return out
	p.state = "swell"
	p.delay = maxf(delay, 0.0)
	p.t = 0.0
	out.append({"type": "swell", "id": id, "cell": p.cell})
	return out

## Время раздувания 0..1 (для рисования: насколько раздулась).
func swell_k(id: int) -> float:
	var p := pod(id)
	if p.get("state", "") != "swell" or p.delay > 0.0:
		return 0.0
	return clampf(p.t / maxf(float(cfg.swell_time), 0.01), 0.0, 1.0)

func tick(delta: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p in pods:
		match String(p.state):
			"swell":
				if p.delay > 0.0:
					p.delay -= delta
					if p.delay > 0.0001:
						continue
					# Остаток кадра уже идёт на раздувание.
					p.t -= p.delay
					p.delay = 0.0
				else:
					p.t += delta
				if p.t >= float(cfg.swell_time):
					p.state = "gone"
					p.t = 0.0
					out.append({"type": "pop", "id": p.id, "cell": p.cell})
			"gone":
				if p.regrow > 0.0:
					p.t += delta
					if p.t >= p.regrow:
						p.state = "idle"
						p.t = 0.0
						out.append({"type": "regrow", "id": p.id, "cell": p.cell})
	return out
