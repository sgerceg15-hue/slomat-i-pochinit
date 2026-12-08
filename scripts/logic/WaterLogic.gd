## ЧИСТАЯ ЛОГИКА (scripts/logic/, см. docs/PORTING.md): без узлов Godot, рисования и ввода.
##
## Вода и грибные мосты (этап 12б; GDD, раздел 5, комната 6 «Споровый зал»:
## «грибные мосты растут от воды»).
##   Водяной карман — блок «o». Сломали его (кирка или взрыв) — из клетки бьёт вода
##     и льётся вниз, пока не упрётся в блок или площадку (мост, гриб); внизу
##     растекается лужей на spread клеток в стороны (по полу). Вода льётся всегда:
##     карман не пересыхает.
##   Грибница — объект «f» у края пропасти. Стоит воде намочить её клетку (или
##     соседнюю по ряду), из неё вырастает грибной мост: шляпка за шляпкой
##     (каждая через grow_step секунд) в сторону dir, не больше length клеток,
##     пока не упрётся в блок. Мост стоит на уровне пола грибницы.
##   Шляпку сломали (взрыв, упавший блок) — пока грибница мокрая, через
##     regrow_after секунд мост дорастает снова. Тупика нет.
##
## Мир логика спрашивает через объект world (утиная типизация, см. docs/PORTING.md):
##   world.blocks_water(cell) -> bool — вода здесь останавливается (блок или площадка);
##   world.can_grow(cell) -> bool     — клетка свободна: ни блока, ни постройки.
##
## События tick():
##   {"type": "water_on", "source"} — вода потекла (для звука и гэгов);
##   {"type": "sprout_wet", "sprout"} — грибница намокла (начнёт расти);
##   {"type": "grow", "sprout", "cell"} — выросла шляпка (адаптер ставит площадку);
##   {"type": "grown", "sprout"} — мост дорос до конца.
class_name WaterLogic
extends RefCounted

var cfg := {
	"spread": 1,          # на сколько клеток лужа растекается в стороны
	"grow_step": 0.18,    # секунд на одну шляпку
	"regrow_after": 3.0,  # через сколько секунд мост дорастает, если шляпку сломали
	"max_fall": 40,       # дальше этого вода не считается (клеток вниз)
}
## Источники: {id, cell, on: bool}.
var sources: Array[Dictionary] = []
## Грибницы: {id, cell, dir (-1/1), length, state: "dry" | "growing" | "grown",
##   t, caps: Array[Vector2i] (выросшие шляпки), wait (пауза перед отрастанием)}.
var sprouts: Array[Dictionary] = []
## Мокрые клетки (струи и лужи): Vector2i → true. Пересчитывается каждый tick.
var wet := {}
## Струи для рисования: {source, cells (сверху вниз), puddle: Array[Vector2i]}.
var streams: Array[Dictionary] = []
var _pending: Array[Dictionary] = []

func configure(d: Dictionary) -> WaterLogic:
	cfg.merge(d, true)
	return self

func add_source(cell: Vector2i, on: bool = false) -> int:
	var id := sources.size()
	sources.append({"id": id, "cell": cell, "on": on})
	return id

## Водяной карман в клетке cell сломан — вода пошла.
func open_source_at(cell: Vector2i) -> bool:
	for s in sources:
		if s.cell == cell and not s.on:
			s.on = true
			_pending.append({"type": "water_on", "source": s.id, "cell": cell})
			return true
	return false

func add_sprout(cell: Vector2i, dir: int, length: int) -> int:
	var id := sprouts.size()
	sprouts.append({"id": id, "cell": cell, "dir": 1 if dir >= 0 else -1, "length": maxi(length, 1),
		"state": "dry", "t": 0.0, "caps": [] as Array[Vector2i], "wait": 0.0})
	return id

## Клетка, где вырастет следующая шляпка грибницы sp (на уровне её пола).
func next_cap_cell(sp: Dictionary) -> Vector2i:
	return sp.cell + Vector2i(sp.dir * (sp.caps.size() + 1), 1)

## Шляпку в клетке cell сломали: грибница дорастит мост, если ещё мокрая.
func cap_lost(cell: Vector2i) -> void:
	for sp in sprouts:
		var i: int = sp.caps.find(cell)
		if i < 0:
			continue
		# Всё, что дальше сломанной шляпки, держалось на ней — тоже пропадает.
		sp.caps = sp.caps.slice(0, i)
		sp.state = "growing"
		sp.wait = float(cfg.regrow_after)
		sp.t = 0.0

func is_wet(cell: Vector2i) -> bool:
	return wet.has(cell)

## Пересчитать, куда течёт вода (при любом изменении мира — дёшево, клеток мало).
func flow(world) -> void:
	wet.clear()
	streams.clear()
	for s in sources:
		if not s.on:
			continue
		var cells: Array[Vector2i] = []
		var c: Vector2i = s.cell
		var landed := false
		for i in int(cfg.max_fall):
			if world.blocks_water(c):
				landed = true
				break
			cells.append(c)
			wet[c] = true
			c += Vector2i.DOWN
		var puddle: Array[Vector2i] = []
		if landed and cells.size() > 0:
			var bottom: Vector2i = cells[-1]
			for dir in [-1, 1]:
				for k in range(1, int(cfg.spread) + 1):
					var pc: Vector2i = bottom + Vector2i(dir * k, 0)
					# Лужа течёт по полу: клетка пустая, а под ней есть на что лечь.
					if world.blocks_water(pc) or not world.blocks_water(pc + Vector2i.DOWN):
						break
					puddle.append(pc)
					wet[pc] = true
			puddle.append(bottom)
		streams.append({"source": s.id, "cells": cells, "puddle": puddle})

func tick(delta: float, world) -> Array[Dictionary]:
	var out: Array[Dictionary] = _pending.duplicate()
	_pending.clear()
	flow(world)
	for sp in sprouts:
		var watered := wet.has(sp.cell) or wet.has(sp.cell + Vector2i.LEFT) or wet.has(sp.cell + Vector2i.RIGHT)
		match String(sp.state):
			"dry":
				if watered:
					sp.state = "growing"
					sp.t = 0.0
					out.append({"type": "sprout_wet", "sprout": sp.id, "cell": sp.cell})
			"growing":
				if not watered:
					continue   # вода ушла (например, лужу перекрыли) — рост замер
				if sp.wait > 0.0:
					sp.wait -= delta
					continue
				sp.t += delta
				if sp.t < float(cfg.grow_step):
					continue
				sp.t = 0.0
				var c := next_cap_cell(sp)
				if sp.caps.size() >= int(sp.length) or not world.can_grow(c):
					sp.state = "grown"
					out.append({"type": "grown", "sprout": sp.id})
					continue
				sp.caps.append(c)
				out.append({"type": "grow", "sprout": sp.id, "cell": c})
	return out
