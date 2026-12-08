## ЧИСТАЯ ЛОГИКА (scripts/logic/, см. docs/PORTING.md): без узлов Godot, рисования и ввода.
##
## Этап 15. Меню из кнопок, которые убегают от курсора (GDD 7J3: «кнопки убегают от курсора,
## кнопка «Выйти» убегает дальше всех», «Начать смену» поднимается как шлагбаум).
## Тот же класс ведёт и меню паузы (там кнопки не убегают: flee = 0).
##
## Правила, чтобы меню оставалось смешным, но не мешало:
##   - кнопка убегает, только пока у неё есть «силы» (stamina, секунды бега);
##     выдохлась — устаёт на rest секунд и стоит (её можно нажать), потом силы возвращаются;
##   - упёрлась в край экрана — скользит вдоль края, а не застревает;
##   - курсор ушёл — кнопка не спеша возвращается домой;
##   - с клавиатуры и геймпада (выбор стрелками и подтверждение) кнопки не убегают вовсе.
## Позиции — пиксели экрана (центр кнопки). Курсор передаётся в tick; Vector2.INF — мыши нет.
##
## События (список из tick / press / confirm / click):
##   {"type": "pressed", "id"}  — нажали кнопку (для звука и анимации);
##   {"type": "action", "id"}   — пора выполнить действие кнопки (у «шлагбаума» — после подъёма);
##   {"type": "tired", "id"}    — кнопка выдохлась (для значка-капли пота).
class_name MenuLogic
extends RefCounted

var cfg := {
	"screen": Vector2(640, 360),
	"margin": 10.0,
	"rest": 1.5,          # сколько секунд уставшая кнопка стоит
	"return_speed": 0.5,  # скорость возврата домой (доля от скорости бега)
	"barrier_time": 0.7,  # сколько поднимается «шлагбаум»
}
## Кнопки: {id, label, icon, home, pos, size, flee (радиус испуга, 0 — не убегает), speed,
##          stamina (секунды бега), left (осталось сил), tired (секунд отдыха), style, lift (0..1)}.
var buttons: Array[Dictionary] = []
## Выбранная с клавиатуры кнопка (индекс), -1 — ни одна.
var focus := 0
## Нажатая кнопка-шлагбаум, которая сейчас поднимается ("" — нет).
var lifting := ""

func configure(d: Dictionary) -> MenuLogic:
	for k in d:
		if k == "buttons":
			continue
		var v = d[k]
		if v is Array and v.size() == 2 and cfg.get(k) is Vector2:
			v = Vector2(v[0], v[1])
		cfg[k] = v
	for b in d.get("buttons", []):
		add_button(b)
	return self

## Кнопка из словаря данных (data/ui.json): pos и size — массивы [x, y].
func add_button(b: Dictionary) -> Dictionary:
	var home := _vec(b.get("pos", [0, 0]))
	var btn := {
		"id": String(b.get("id", "b%d" % buttons.size())),
		"label": String(b.get("label", "")),
		"icon": String(b.get("icon", "")),
		"style": String(b.get("style", "")),
		"home": home, "pos": home,
		"size": _vec(b.get("size", [120, 28])),
		"flee": float(b.get("flee", 0.0)),
		"speed": float(b.get("speed", 0.0)),
		"stamina": float(b.get("stamina", 0.0)),
		"left": float(b.get("stamina", 0.0)),
		"tired": 0.0, "lift": 0.0, "fleeing": false,
	}
	buttons.append(btn)
	return btn

func _vec(a) -> Vector2:
	if a is Vector2:
		return a
	return Vector2(float(a[0]), float(a[1]))

func by_id(id: String) -> Dictionary:
	for b in buttons:
		if b.id == id:
			return b
	return {}

func rect_of(b: Dictionary) -> Rect2:
	return Rect2(b.pos - b.size / 2.0, b.size)

## Кнопка под курсором ("" — пусто).
func hit(cursor: Vector2) -> String:
	for b in buttons:
		if rect_of(b).has_point(cursor):
			return b.id
	return ""

func tick(delta: float, cursor: Vector2 = Vector2.INF) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for b in buttons:
		b.fleeing = false
		if b.tired > 0.0:
			b.tired = maxf(b.tired - delta, 0.0)
			if b.tired == 0.0:
				b.left = b.stamina
			continue
		var scared := false
		if b.flee > 0.0 and cursor != Vector2.INF and lifting == "":
			var reach: float = b.flee + maxf(b.size.x, b.size.y) / 2.0
			scared = cursor.distance_to(b.pos) < reach and b.left > 0.0
		if scared:
			b.fleeing = true
			_run_from(b, cursor, delta)
			b.left -= delta
			if b.left <= 0.0:
				b.left = 0.0
				b.tired = float(cfg.rest)
				out.append({"type": "tired", "id": b.id})
		else:
			# Отдыхает: силы копятся, кнопка не спеша идёт домой.
			if b.stamina > 0.0:
				b.left = minf(b.left + delta * 0.5, b.stamina)
			var to_home: Vector2 = b.home - b.pos
			var step: float = b.speed * float(cfg.return_speed) * delta
			b.pos = b.home if to_home.length() <= step else b.pos + to_home.normalized() * step
	if lifting != "":
		var b := by_id(lifting)
		b.lift = minf(b.lift + delta / float(cfg.barrier_time), 1.0)
		if b.lift >= 1.0:
			lifting = ""
			out.append({"type": "action", "id": b.id})
	return out

## Бежать от курсора; упёрлась в край — скользить вдоль него.
func _run_from(b: Dictionary, cursor: Vector2, delta: float) -> void:
	var away: Vector2 = b.pos - cursor
	if away.length() < 0.01:
		away = Vector2(1, -1)
	var step: Vector2 = away.normalized() * b.speed * delta
	var np := _clamp(b, b.pos + step)
	if np.distance_to(b.pos) < step.length() * 0.3:
		# Край экрана: по одной из осей бежать некуда — бежим по другой.
		var side := Vector2(-step.y, step.x)
		if (b.pos + side - cursor).length() < (b.pos - side - cursor).length():
			side = -side
		np = _clamp(b, b.pos + side)
	b.pos = np

func _clamp(b: Dictionary, p: Vector2) -> Vector2:
	var half: Vector2 = b.size / 2.0 + Vector2.ONE * float(cfg.margin)
	var scr: Vector2 = cfg.screen
	return Vector2(clampf(p.x, half.x, scr.x - half.x), clampf(p.y, half.y, scr.y - half.y))

## Нажать кнопку. Кнопка со стилем "barrier" сначала поднимается, действие — потом (в tick).
func press(id: String) -> Array[Dictionary]:
	var b := by_id(id)
	if b.is_empty() or lifting != "":
		return []
	var out: Array[Dictionary] = [{"type": "pressed", "id": id}]
	if b.style == "barrier":
		lifting = id
		b.lift = 0.0
	else:
		out.append({"type": "action", "id": id})
	return out

## Щелчок мышью: нажимается кнопка под курсором.
func click(cursor: Vector2) -> Array[Dictionary]:
	var id := hit(cursor)
	if id == "":
		return []
	focus = buttons.find(by_id(id))
	return press(id)

func move_focus(dir: int) -> void:
	if buttons.is_empty():
		return
	focus = posmod(focus + dir, buttons.size())

func confirm() -> Array[Dictionary]:
	if focus < 0 or focus >= buttons.size():
		return []
	return press(buttons[focus].id)

func focused_id() -> String:
	return buttons[focus].id if focus >= 0 and focus < buttons.size() else ""
