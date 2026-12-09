## ЧИСТАЯ ЛОГИКА (scripts/logic/, см. docs/PORTING.md): без узлов Godot, рисования и ввода.
##
## Босс: Крот-Прораб на «Проходной» (этап 13; GDD, раздел 5 «Босс»). Три фазы, в каждой
## совместные действия идут ПО ОЧЕРЕДИ (ловушка → уязвимость → удар), так что босс
## проходится одним игроком с переключением героев:
##   Фаза 1. Крот рыщет, кидает бланки «оформить акт», разбегается и бросается на героя
##     (таран). Не поймали — врезается в стену/турникет и трясёт головой. На таране
##     наступил на капкан Гвоздева — застрял (trapped): удар киркой Бахлана или взрыв —
##     попадание. Когда просто рыщет, капканы переступает (cfg.catch_states).
##   Фаза 2. То же, но перед тараном крот ныряет под пол и роет ямы под героями
##     (pits_per_cycle штук), потом выныривает. Ямы обходят по мостам Гвоздева.
##   Фаза 3. Крот топает — над героем начинает трястись глыба в потолке и через
##     warn секунд падает (бьёт по морали). Под крепью глыба не падает — держится.
##     Застрявшего в капкане крота бьёт только глыба: взрыв рядом с глыбой роняет её,
##     а взрыв у самого застрявшего крота роняет глыбу прямо над ним.
## Капкан можно ставить и на дне ямы — крот проваливается к нему (этап 13, исправление).
##     Упавшая глыба через regrow секунд «нарастает» снова — тупика нет.
## После третьего попадания — defeated (бланки сыплются, турникет открыт).
## Из кармана при каждом попадании сыплются бланки (событие spill).
##
## Координаты — пиксели (pos — середина низа крота), клетка — cfg.tile.
## Арена — отрезок [x_min, x_max] по горизонтали на полу floor_y (верх клетки пола).
## Мир логика спрашивает через объект world:
##   world.is_solid(cell) -> bool
##   world.catch_boss(cell) -> bool — в клетке взведённый капкан: он захлопнулся;
##   world.can_dig(cell) -> bool — клетку пола можно вырыть (земля);
##   world.is_held(cell) -> bool — клетку потолка держит крепь.
## Герои передаются в tick списком {id, pos (ноги), vel, active (им управляет игрок)}.
##
## События (поле type): wake, roar, form_throw {pos, vel}, form_hit {hero}, windup {dir},
##   charge {dir}, ram {hero, dir}, wall {x}, caught {cell}, escape, hit {by}, clang,
##   spill {pos, count}, phase {phase}, dig, pit {cells}, emerge, stomp, shake {boulder},
##   held {boulder}, fall {boulder}, landed {boulder, cell, on_boss}, crush {hero},
##   regrow {boulder}, defeated.
class_name BossLogic
extends RefCounted

var cfg := {
	"tile": 32.0,
	"hp": 3,               # попаданий до победы (= число фаз)
	"half": 22.0,          # полуширина крота
	"height": 50.0,
	"wake_reach": 2.0,     # герой зашёл на арену дальше x_min на столько клеток — бой начался
	"intro": 1.2,          # рёв перед боем
	"walk": 70.0,          # скорость, когда рыщет (px/с)
	"prowl": [2.2, 3.4],   # сколько рыщет перед тараном (с, мин и макс по фазам 1..3 — линейно)
	"form_every": 1.6,     # как часто кидает бланк, когда рыщет
	"form_speed": 260.0,
	"form_gravity": 600.0,
	"form_reach": 16.0,    # бланк попал, если ближе к середине героя
	"windup": 0.9,         # разбег перед тараном
	"charge": 330.0,       # скорость тарана
	"charge_max": 2.6,     # таран дольше — выдохся
	"dizzy": 1.6,          # трясёт головой после стены
	"trap_time": 6.0,      # сколько сидит в капкане
	"hurt": 1.4,           # «ой» после попадания
	"hit_reach": 46.0,     # удар киркой достаёт (px от середины крота)
	"blast_reach": 1.3,    # взрыв задевает крота в радиусе × столько
	"dig": 0.8,            # нырок под пол
	"tunnel": 150.0,       # скорость под землёй
	"pit_gap": 0.7,        # пауза между ямами
	"pits_per_cycle": 2,
	"pit_width": 3,
	"pit_depth": 2,
	"emerge": 0.7,
	"stomp_every": 2.2,    # фаза 3: как часто топает (трясёт глыбу над героем)
	"warn": 1.5,           # глыба трясётся перед падением
	"fall_gravity": 1400.0,
	"boulder_half": 22.0,
	"boulder_blast_k": 2.3, # взрыв роняет глыбу в радиусе × столько
	"regrow": 3.0,
	"escape_grace": 1.2,   # после побега из капкана не ловится
	"catch_states": ["charge"],  # в каких состояниях капкан его ловит (рыщет — переступает)
}

var x_min := 0.0
var x_max := 1000.0
var floor_y := 0.0
## Крот: состояние и всё о нём.
var boss := {
	"pos": Vector2.ZERO, "state": "wait", "t": 0.0, "phase": 1, "hp": 3, "dir": -1,
	"target": -1, "form_t": 0.0, "rammed": [], "pits": 0, "grace": 0.0, "prowl_for": 3.0,
	"stomp_t": 0.0,
}
## Летящие бланки: {pos, vel}.
var forms: Array[Dictionary] = []
## Глыбы в потолке: {id, cell, x, y (низ), state: idle|shake|held|fall|landed, t, vy}.
var boulders: Array[Dictionary] = []

func configure(d: Dictionary) -> BossLogic:
	cfg.merge(d, true)
	return self

func setup(spawn: Vector2, arena_min_x: float, arena_max_x: float) -> BossLogic:
	x_min = arena_min_x
	x_max = arena_max_x
	floor_y = spawn.y
	boss.pos = spawn
	boss.hp = int(cfg.hp)
	return self

## Глыба в клетке потолка cell (падает из-под неё).
func add_boulder(cell: Vector2i) -> int:
	var t: float = cfg.tile
	boulders.append({"id": boulders.size(), "cell": cell, "x": (cell.x + 0.5) * t, "y": (cell.y + 1) * t,
		"state": "idle", "t": 0.0, "vy": 0.0, "top": (cell.y + 1) * t})
	return boulders.size() - 1

func state() -> String:
	return boss.state

func phase() -> int:
	return boss.phase

func is_hidden() -> bool:
	return boss.state in ["tunnel", "wait"]

func is_vulnerable() -> bool:
	return boss.state == "trapped"

func _cell(p: Vector2) -> Vector2i:
	var t: float = cfg.tile
	return Vector2i(floori(p.x / t), floori(p.y / t))

## Клетка, на которой стоит крот (над полом).
func feet_cell() -> Vector2i:
	return _cell(boss.pos + Vector2(0, -4))

func _set_state(s: String) -> void:
	boss.state = s
	boss.t = 0.0

func _target(heroes: Array) -> Dictionary:
	# Цель — герой под управлением игрока; если такого нет — ближайший.
	var best: Dictionary = {}
	var bd := INF
	for h in heroes:
		if h.get("active", false):
			return h
		var d: float = absf(h.pos.x - boss.pos.x)
		if d < bd:
			bd = d
			best = h
	return best

func _prowl_time() -> float:
	var r: Array = cfg.prowl
	var k := clampf((int(boss.phase) - 1) / 2.0, 0.0, 1.0)
	# Чем дальше фаза, тем быстрее срывается в таран.
	return lerpf(float(r[1]), float(r[0]), k)

# --- Внешние воздействия -----------------------------------------------------------------

## Удар киркой героем by из точки at (середина героя), facing — куда смотрит.
func hit(by: int, at: Vector2, facing: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var c: Vector2 = boss.pos + Vector2(0, -float(cfg.height) * 0.5)
	var d := c - at
	# Сидит в яме — достаём и сверху, с края ямы (кирка тянется на клетку дальше).
	var dip := maxf(float(boss.pos.y) - floor_y, 0.0)
	var reach_x: float = float(cfg.hit_reach) + (float(cfg.tile) if dip > 0.0 else 0.0)
	if absf(d.x) > reach_x or absf(d.y) > float(cfg.tile) * 1.2 + dip:
		return out
	if signf(d.x) != float(facing) and absf(d.x) > 8.0:
		return out
	if boss.state != "trapped":
		if not is_hidden():
			out.append({"type": "clang"})
		return out
	if int(boss.phase) >= 3:
		# В третьей фазе его берёт только глыба.
		out.append({"type": "clang"})
		return out
	out.append_array(_take_hit("pickaxe", by))
	return out

## Взрыв в точке at радиусом radius.
func blast(at: Vector2, radius: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	# Глыбы в третьей фазе: взрыв рядом роняет.
	if int(boss.phase) >= 3:
		for b in boulders:
			if b.state in ["idle", "shake", "held"]:
				var bc := Vector2(b.x, b.y - float(cfg.boulder_half))
				if bc.distance_to(at) <= radius * float(cfg.boulder_blast_k):
					_drop(b, out)
	if is_hidden() or boss.state in ["hurt", "defeated"]:
		return out
	var c: Vector2 = boss.pos + Vector2(0, -float(cfg.height) * 0.5)
	if c.distance_to(at) > radius * float(cfg.blast_reach):
		return out
	if boss.state == "trapped" and int(boss.phase) < 3:
		out.append_array(_take_hit("blast", -1))
	else:
		if boss.state == "trapped":
			# Фаза 3: взрыв у застрявшего крота трясёт потолок — глыба над ним падает,
			# даже если шашка легла далеко от самой глыбы (потолок высоко).
			var b := _boulder_near(float(boss.pos.x), float(cfg.half) + float(cfg.boulder_half) - 4.0)
			if not b.is_empty():
				_drop(b, out)
		out.append({"type": "clang"})
	return out

## Целая (или трясущаяся/подпёртая) глыба ближе всех к x, не дальше reach по горизонтали.
func _boulder_near(x: float, reach: float) -> Dictionary:
	var best: Dictionary = {}
	var bd := reach
	for b in boulders:
		if b.state in ["idle", "shake", "held"] and absf(b.x - x) <= bd:
			bd = absf(b.x - x)
			best = b
	return best

func _take_hit(how: String, by: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	boss.hp = int(boss.hp) - 1
	out.append({"type": "hit", "by": by, "how": how, "hp": boss.hp})
	out.append({"type": "spill", "pos": boss.pos + Vector2(0, -30), "count": 8})
	_set_state("hurt")
	return out

func _drop(b: Dictionary, out: Array[Dictionary]) -> void:
	b.state = "fall"
	b.t = 0.0
	b.vy = 0.0
	out.append({"type": "fall", "boulder": b.id})

# --- Ход ---------------------------------------------------------------------------------

func tick(delta: float, world, heroes: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	boss.t += delta
	boss.grace = maxf(float(boss.grace) - delta, 0.0)
	var tg := _target(heroes)
	if not tg.is_empty():
		boss.target = tg.id
	# Фаза 3: топает (на ходу, после стены и перед тараном) — трясётся глыба над целью.
	if int(boss.phase) >= 3 and boss.state in ["prowl", "dizzy", "windup"] and not tg.is_empty():
		boss.stomp_t += delta
		if boss.stomp_t >= float(cfg.stomp_every):
			boss.stomp_t = 0.0
			out.append({"type": "stomp"})
			var b := _boulder_over(tg.pos.x)
			if not b.is_empty():
				b.state = "shake"
				b.t = 0.0
				out.append({"type": "shake", "boulder": b.id})
	match String(boss.state):
		"wait":
			for h in heroes:
				if h.pos.x > x_min + float(cfg.wake_reach) * float(cfg.tile):
					_set_state("intro")
					out.append({"type": "wake"})
					out.append({"type": "roar"})
					break
		"intro":
			if boss.t >= float(cfg.intro):
				_start_prowl()
		"prowl":
			if not tg.is_empty():
				var dx: float = tg.pos.x - boss.pos.x
				if absf(dx) > 8.0:
					boss.dir = int(signf(dx))
					_move(float(boss.dir) * float(cfg.walk) * delta)
				boss.form_t += delta
				if boss.form_t >= float(cfg.form_every):
					boss.form_t = 0.0
					out.append(_throw_form(tg))
			_try_catch(world, out)
			if boss.state == "prowl" and boss.t >= float(boss.prowl_for):
				if int(boss.phase) == 2:
					_set_state("dig")
					boss.pits = 0
					out.append({"type": "dig"})
				else:
					_start_windup(tg, out)
		"windup":
			if boss.t >= float(cfg.windup):
				_set_state("charge")
				boss.rammed = []
				out.append({"type": "charge", "dir": boss.dir})
		"charge":
			var step: float = float(boss.dir) * float(cfg.charge) * delta
			var blocked := _move(step)
			for h in heroes:
				if boss.rammed.has(h.id):
					continue
				if absf(h.pos.x - boss.pos.x) < float(cfg.half) + 10.0 and absf(h.pos.y - boss.pos.y) < float(cfg.tile) * 1.5:
					boss.rammed.append(h.id)
					out.append({"type": "ram", "hero": h.id, "dir": boss.dir})
			_try_catch(world, out)
			if boss.state == "charge":
				var front := Vector2(boss.pos.x + float(boss.dir) * (float(cfg.half) + 2.0), boss.pos.y - 10.0)
				if blocked or world.is_solid(_cell(front)):
					_set_state("dizzy")
					out.append({"type": "wall", "x": boss.pos.x})
				elif boss.t >= float(cfg.charge_max):
					_start_prowl()
		"dizzy":
			_try_catch(world, out)
			if boss.state == "dizzy" and boss.t >= float(cfg.dizzy):
				_start_prowl()
		"trapped":
			if boss.t >= float(cfg.trap_time):
				boss.grace = float(cfg.escape_grace)
				out.append({"type": "escape"})
				_start_prowl()
		"hurt":
			if boss.t >= float(cfg.hurt):
				if int(boss.hp) <= 0:
					_set_state("defeated")
					out.append({"type": "defeated"})
					out.append({"type": "spill", "pos": boss.pos + Vector2(0, -30), "count": 30})
				else:
					boss.phase = int(boss.phase) + 1
					boss.stomp_t = float(cfg.stomp_every) * 0.7   # третья фаза начинается с топота
					out.append({"type": "phase", "phase": boss.phase})
					out.append({"type": "roar"})
					boss.grace = float(cfg.escape_grace)
					_start_prowl()
		"dig":
			if boss.t >= float(cfg.dig):
				_set_state("tunnel")
		"tunnel":
			if not tg.is_empty():
				var dx: float = tg.pos.x - boss.pos.x
				if absf(dx) > 6.0:
					_move(signf(dx) * minf(absf(dx), float(cfg.tunnel) * delta))
				if (absf(dx) <= 6.0 and boss.t >= float(cfg.pit_gap)) or boss.t >= 3.5:
					var cells := _dig_pit(world, tg.pos.x)
					if not cells.is_empty():
						out.append({"type": "pit", "cells": cells})
					boss.pits = int(boss.pits) + 1
					boss.t = 0.0
					if int(boss.pits) >= int(cfg.pits_per_cycle):
						# Выныриваем в стороне от ямы.
						var side := -1.0 if tg.pos.x > (x_min + x_max) * 0.5 else 1.0
						_move(side * float(cfg.tile) * 3.0)
						_set_state("emerge")
						out.append({"type": "emerge"})
		"emerge":
			if boss.t >= float(cfg.emerge):
				_start_windup(tg, out)
		"defeated":
			pass
	out.append_array(_tick_forms(delta, world, heroes))
	out.append_array(_tick_boulders(delta, world, heroes))
	return out

func _start_prowl() -> void:
	boss.pos.y = floor_y   # вылез из ямы с капканом (если там сидел)
	_set_state("prowl")
	boss.prowl_for = _prowl_time()
	boss.form_t = 0.0

func _start_windup(tg: Dictionary, out: Array[Dictionary]) -> void:
	if not tg.is_empty() and absf(tg.pos.x - boss.pos.x) > 4.0:
		boss.dir = int(signf(tg.pos.x - boss.pos.x))
	_set_state("windup")
	out.append({"type": "windup", "dir": boss.dir})

## Сдвиг по горизонтали в пределах арены. true — упёрся в край.
func _move(dx: float) -> bool:
	var lo: float = x_min + float(cfg.half)
	var hi: float = x_max - float(cfg.half)
	var nx: float = boss.pos.x + dx
	boss.pos.x = clampf(nx, lo, hi)
	return nx < lo or nx > hi

func _try_catch(world, out: Array[Dictionary]) -> void:
	if boss.grace > 0.0 or not (cfg.catch_states as Array).has(boss.state):
		return
	var c := feet_cell()
	# Проверяем клетку под серединой и под передним краем (на тарану крот быстрый).
	# Капкан мог стоять на дне ямы (вторая фаза роет пол): смотрим и вниз, пока пусто —
	# крот проваливается в яму к капкану. Иначе капкан в яме никогда бы не сработал.
	for cx in [c.x, _cell(boss.pos + Vector2(float(boss.dir) * float(cfg.half) * 0.6, -4)).x]:
		for dy in int(cfg.pit_depth) + 1:
			var cell := Vector2i(cx, c.y + dy)
			if dy > 0 and world.is_solid(cell):
				break
			if world.catch_boss(cell):
				boss.pos.x = (cell.x + 0.5) * float(cfg.tile)
				boss.pos.y = (cell.y + 1) * float(cfg.tile)
				_set_state("trapped")
				out.append({"type": "caught", "cell": cell})
				return

func _throw_form(tg: Dictionary) -> Dictionary:
	var from: Vector2 = boss.pos + Vector2(float(boss.dir) * 14.0, -40.0)
	var to: Vector2 = tg.pos + Vector2(0, -27)
	var dx := to.x - from.x
	var speed: float = cfg.form_speed
	var tt := clampf(absf(dx) / speed, 0.25, 1.4)
	var vel := Vector2(dx / tt, (to.y - from.y) / tt - 0.5 * float(cfg.form_gravity) * tt)
	forms.append({"pos": from, "vel": vel, "life": tt + 0.6})
	return {"type": "form_throw", "pos": from, "vel": vel}

func _tick_forms(delta: float, world, heroes: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for f in forms.duplicate():
		f.vel.y += float(cfg.form_gravity) * delta
		f.pos += f.vel * delta
		f.life -= delta
		var done: bool = f.life <= 0.0 or world.is_solid(_cell(f.pos))
		for h in heroes:
			if not done and (h.pos + Vector2(0, -27)).distance_to(f.pos) < float(cfg.form_reach) + 10.0:
				out.append({"type": "form_hit", "hero": h.id})
				done = true
		if done:
			forms.erase(f)
	return out

## Целая глыба ближе всех к x (по горизонтали), не дальше 3 клеток.
func _boulder_over(x: float) -> Dictionary:
	var best: Dictionary = {}
	var bd: float = float(cfg.tile) * 3.0
	for b in boulders:
		if b.state != "idle":
			continue
		var d: float = absf(b.x - x)
		if d <= bd:
			bd = d
			best = b
	return best

func _tick_boulders(delta: float, world, heroes: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var t: float = cfg.tile
	for b in boulders:
		b.t += delta
		match String(b.state):
			"shake":
				if b.t >= float(cfg.warn):
					if world.is_held(b.cell):
						b.state = "held"
						out.append({"type": "held", "boulder": b.id})
					else:
						_drop(b, out)
			"held":
				# Крепь убрали (сломали) — падает.
				if not world.is_held(b.cell):
					_drop(b, out)
			"fall":
				b.vy += float(cfg.fall_gravity) * delta
				b.y += b.vy * delta
				var under := _cell(Vector2(b.x, b.y + 1.0))
				if world.is_solid(under) or b.y >= floor_y + t * 3.0:
					b.y = under.y * t if world.is_solid(under) else b.y
					b.state = "landed"
					b.t = 0.0
					var on_boss: bool = not is_hidden() and absf(boss.pos.x - b.x) < float(cfg.half) + float(cfg.boulder_half) \
						and boss.state not in ["hurt", "defeated"]
					out.append({"type": "landed", "boulder": b.id, "cell": under, "on_boss": on_boss})
					if on_boss:
						out.append_array(_take_hit("boulder", -1))
					for h in heroes:
						if absf(h.pos.x - b.x) < float(cfg.boulder_half) + 10.0 and absf(h.pos.y - b.y) < t * 1.5:
							out.append({"type": "crush", "hero": h.id})
			"landed":
				if b.t >= float(cfg.regrow):
					b.state = "idle"
					b.t = 0.0
					b.vy = 0.0
					b.y = b.top
					out.append({"type": "regrow", "boulder": b.id})
	return out

## Яма под точкой x: pit_width столбцов, pit_depth клеток вниз от пола (только земля).
func _dig_pit(world, x: float) -> Array:
	var t: float = cfg.tile
	var col := floori(x / t)
	var row := floori(floor_y / t)
	var cells: Array = []
	var w := int(cfg.pit_width)
	for dx in range(-(w / 2), w - w / 2):
		for dy in int(cfg.pit_depth):
			var c := Vector2i(col + dx, row + dy)
			if (c.x + 0.5) * t <= x_min or (c.x + 0.5) * t >= x_max:
				continue
			if world.can_dig(c):
				cells.append(c)
	return cells
