## ЧИСТАЯ ЛОГИКА (scripts/logic/, см. docs/PORTING.md): без узлов Godot, рисования и ввода.
##
## Обрушивающийся туннель (этап 12б; GDD, раздел 5, комната 8: «потолок сыплется по
## таймеру, нужно успеть пробиться и подпереть. Давление времени, а не головоломка»).
## Объект «Q» — начало обвала. Когда герой проходит его столбец (в сторону dir),
## через delay секунд потолок туннеля начинает рушиться столбец за столбцом
## со скоростью speed клеток в секунду, на length клеток. В каждом столбце
## рушатся depth нижних клеток потолка над туннелем (только разрушаемые блоки).
## Столбец, который держит крепь, не рушится: под крепью — безопасный «карман».
## За warn клеток до фронта потолок трясётся (видно, куда идёт обвал).
## Пробка (блок в ряду пола туннеля, где стоит «Q») — столбец пропускается.
##
## Мир логика спрашивает через объект world (см. docs/PORTING.md):
##   world.is_solid(cell) -> bool, world.is_breakable(cell) -> bool,
##   world.is_held(cell) -> bool (клетку подпирает крепь).
##
## События tick():
##   {"type": "rumble", "front"} — герой прошёл начало, скоро обвал;
##   {"type": "start", "front"}  — обвал пошёл;
##   {"type": "collapse", "front", "cells"} — эти клетки потолка рушатся (адаптер роняет);
##   {"type": "held", "front", "col"} — столбец устоял благодаря крепи;
##   {"type": "done", "front"} — обвал закончился.
class_name CaveInLogic
extends RefCounted

var cfg := {
	"speed": 1.4,    # клеток в секунду
	"delay": 1.0,    # секунд от «гула» до первого столбца
	"length": 30,    # на сколько столбцов идёт обвал
	"depth": 2,      # сколько клеток потолка рушится в столбце
	"warn": 2,       # за сколько столбцов до фронта трясётся потолок
	"look_up": 8,    # как высоко искать потолок над полом туннеля
}
## Фронты: {id, origin: Vector2i, dir, speed, delay, length, depth,
##   state: "wait" | "armed" | "run" | "done", t, pos (столбец фронта, дробный), next}.
var fronts: Array[Dictionary] = []

func configure(d: Dictionary) -> CaveInLogic:
	cfg.merge(d, true)
	return self

## Добавить начало обвала. props — свойства объекта из Tiled (speed, delay...).
func add_front(origin: Vector2i, props: Dictionary = {}) -> int:
	var f := {"id": fronts.size(), "origin": origin, "state": "wait", "t": 0.0}
	for k in ["speed", "delay", "length", "depth"]:
		f[k] = float(props.get(k, cfg[k]))
	f.dir = -1 if String(props.get("dir", "right")) == "left" else 1
	f.pos = float(origin.x)
	f.next = origin.x
	fronts.append(f)
	return f.id

## Столбцы, где потолок сейчас трясётся (для рисования и звука).
func warn_columns(f: Dictionary) -> Array[int]:
	var out: Array[int] = []
	if f.state != "run" and f.state != "armed":
		return out
	for k in range(0, int(cfg.warn) + 1):
		var col: int = int(f.next) + int(f.dir) * k
		if absi(col - int(f.origin.x)) < int(f.length):
			out.append(col)
	return out

## Клетки потолка над туннелем в столбце col (пол туннеля — ряд row).
func ceiling_cells(col: int, row: int, depth: int, world) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if world.is_solid(Vector2i(col, row)):
		return out   # пробка или стена: этот столбец не трогаем
	var y := row - 1
	var top := row - int(cfg.look_up)
	while y > top and not world.is_solid(Vector2i(col, y)):
		y -= 1
	if y <= top:
		return out
	for k in depth:
		var c := Vector2i(col, y - k)
		if not world.is_solid(c) or not world.is_breakable(c):
			break
		out.append(c)
	return out

## hero_cells — клетки, где стоят ноги героев.
func tick(delta: float, hero_cells: Array, world) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for f in fronts:
		match String(f.state):
			"wait":
				for hc in hero_cells:
					var c: Vector2i = hc
					if (c.x - f.origin.x) * f.dir >= 0 and absi(c.y - f.origin.y) <= 3:
						f.state = "armed"
						f.t = f.delay
						out.append({"type": "rumble", "front": f.id, "cell": f.origin})
						break
			"armed":
				f.t -= delta
				if f.t <= 0.0:
					f.state = "run"
					out.append({"type": "start", "front": f.id})
			"run":
				f.pos += f.speed * delta * f.dir
				# Все столбцы, которые фронт уже прошёл.
				while (f.pos - float(f.next)) * f.dir >= 0.0:
					if absi(int(f.next) - f.origin.x) >= int(f.length):
						f.state = "done"
						out.append({"type": "done", "front": f.id})
						break
					var col := int(f.next)
					var ceil := ceiling_cells(col, f.origin.y, int(f.depth), world)
					var held := false
					for c in ceil:
						if world.is_held(c):
							held = true
							break
					if held:
						out.append({"type": "held", "front": f.id, "col": col})
					elif ceil.size() > 0:
						out.append({"type": "collapse", "front": f.id, "cells": ceil})
					f.next = col + int(f.dir)
	return out
