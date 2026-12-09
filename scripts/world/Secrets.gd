## Этап 10. Секреты (docs/GDD.md, раздел 5 «Секреты» и 7 J5): необязательные
## тайники-гэги, подсказанные картинкой, без слов.
##   S — место секрета (в Tiled можно прямоугольником на весь тайник). Герой
##       зашёл туда — секрет найден: блёстки, фанфары, герой гордится, напарник
##       хлопает (gags.json, событие "secret"), значок в HUD и в отчёте комнаты.
##   q — трещиноватая стена: по ней видны трещины и иногда пробегает блик;
##       ломается с одного удара кирки (и у Гвоздева тоже).
##   O — дверь тайника: не ломается ничем; на ней еле видный шов и замочная
##       скважина. Открывает её рычаг «не вскрывать» «v» (Props.lever_pulled):
##       дверь, ближайшая к рычагу, рассыпается.
## Пока тайник закрыт со всех сторон, его не видно: он закрашен «скалой».
## Пробили стену (трещину, дверь, взрывом) или вошли — скала тает.
class_name Secrets
extends Node2D

signal found(index: int, hero: Player)
signal door_opened(cells: Array)

const T := Palette.TILE

var level: LevelLoader
var heroes: Array = []
var debris: DebrisSystem
## Тайники: {cells: Array[Vector2i], center: Vector2, found: bool,
##   room: пустые клетки тайника, walls: блоки вокруг, cover: 1 — закрыт, 0 — виден}.
var secrets: Array[Dictionary] = []
var _time := 0.0
var _sparkles: Array = []
var _sfx: SfxBank
var _cover: Node2D
## Тайник больше стольких клеток не закрашиваем (значит, он не замкнут).
const ROOM_MAX := 120

## Пустые клетки тайника (заливка от клеток «S» до стен). Если заливка не
## замкнулась — тайник открытый, его не прячем.
func _find_room(sec: Dictionary) -> void:
	var seen := {}
	var walls := {}
	var stack: Array = sec.cells.duplicate()
	for c in stack:
		seen[c] = true
	while not stack.is_empty():
		var c: Vector2i = stack.pop_back()
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n: Vector2i = c + d
			if seen.has(n) or walls.has(n):
				continue
			if level.is_solid(n):
				walls[n] = true
				continue
			if n.x < 0 or n.y < 0 or n.x >= level.size_tiles.x or n.y >= level.size_tiles.y or seen.size() >= ROOM_MAX:
				return
			seen[n] = true
			stack.append(n)
	sec.room = seen.keys()
	sec.walls = walls.keys()
	sec.cover = 1.0

## Закрыт ли тайник со всех сторон (его ещё не нашли и не вскрыли).
func is_hidden(i: int) -> bool:
	return secrets[i].cover > 0.99

func setup(lvl: LevelLoader, hero_list: Array, deb: DebrisSystem = null, props: Props = null) -> void:
	level = lvl
	heroes = hero_list
	debris = deb
	z_index = 1
	_sfx = SfxBank.new().setup(["ding", "crumble", "whoosh"], -6.0)
	add_child(_sfx)
	secrets.clear()
	for group in _groups(level.markers.get("S", [])):
		var c := Vector2.ZERO
		for cell in group:
			c += level.cell_center(cell)
		var sec := {"cells": group, "center": c / group.size(), "found": false, "cover": 0.0, "room": [], "walls": []}
		_find_room(sec)
		secrets.append(sec)
	_cover = _Cover.new()
	_cover.secrets = self
	_cover.z_index = 5
	add_child(_cover)
	if props != null:
		props.lever_pulled.connect(func(it): open_door(it.pos))

func total() -> int:
	return secrets.size()

func found_count() -> int:
	var n := 0
	for s in secrets:
		if s.found:
			n += 1
	return n

## Соседние клетки (по сторонам) — один тайник.
static func _groups(cells: Array) -> Array:
	var left := {}
	for c in cells:
		left[c] = true
	var out: Array = []
	for start in cells:
		if not left.has(start):
			continue
		var group: Array = []
		var stack: Array = [start]
		left.erase(start)
		while not stack.is_empty():
			var c: Vector2i = stack.pop_back()
			group.append(c)
			for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				if left.has(c + d):
					left.erase(c + d)
					stack.append(c + d)
		out.append(group)
	return out

## Открыть дверь тайника «O», ближайшую к точке (рычаг).
func open_door(near: Vector2) -> Array:
	var doors: Array = []
	for c in level.cells:
		if level.cells[c] == "secret_door":
			doors.append(c)
	if doors.is_empty():
		return []
	var best: Array = []
	var bd := INF
	for g in _groups(doors):
		for c in g:
			var d := level.cell_center(c).distance_to(near)
			if d < bd:
				bd = d
				best = g
	for c in best:
		level.remove_cell(c)
		if debris != null:
			for i in 3:
				debris.spawn("secret_door", level.cell_center(c) + Vector2(randf_range(-10, 10), randf_range(-8, 8)),
					Vector2(randi_range(6, 12), randi_range(5, 9)), Vector2(randf_range(-70, 70), randf_range(-140, -20)))
		_burst(level.cell_center(c), Palette.DUST, 6)
	_sfx.play("crumble", 0.8)
	door_opened.emit(best)
	return best

func _physics_process(delta: float) -> void:
	_time += delta
	if level == null:
		return
	for i in secrets.size():
		var s: Dictionary = secrets[i]
		if s.found:
			continue
		for h in heroes:
			if not is_instance_valid(h) or h.fired:
				continue
			var feet := level.world_to_cell(h.global_position + Vector2(0, -8))
			var head := level.world_to_cell(h.global_position + Vector2(0, -40))
			if s.cells.has(feet) or s.cells.has(head):
				s.found = true
				_burst(s.center, Palette.SECRET_GLINT, 18)
				_burst(s.center, Palette.COIN, 12)
				_sfx.play("ding", 1.5)
				found.emit(i, h)
				break
	for sec in secrets:
		if sec.cover > 0.0:
			var open: bool = sec.found
			for w in sec.walls:
				if not level.is_solid(w):
					open = true
					break
			if open:
				sec.cover = move_toward(sec.cover, 0.0, delta * 2.0)
	_cover.queue_redraw()
	var keep: Array = []
	for p in _sparkles:
		p.t += delta
		p.v.y += 260.0 * delta
		p.p += p.v * delta
		if p.t < 1.0:
			keep.append(p)
	_sparkles = keep
	queue_redraw()

func _burst(at: Vector2, c: Color, n: int) -> void:
	for i in n:
		var a := randf() * TAU
		_sparkles.append({"p": at, "v": Vector2(cos(a), sin(a)) * randf_range(60, 160) + Vector2(0, -60), "t": 0.0, "c": c})

func _draw() -> void:
	var glint := fmod(_time, 3.5)
	for c in level.cells:
		match level.cells[c]:
			"cracked":
				_draw_cracks(c, glint)
			"secret_door":
				_draw_door(c, glint)
	for p in _sparkles:
		var col: Color = p.c
		col.a = 1.0 - p.t
		draw_rect(Rect2(p.p - Vector2(1.5, 1.5), Vector2(3, 3)), col)

# Трещины — подсказка: «тут что-то есть». Иногда по ним пробегает блик.
func _draw_cracks(c: Vector2i, glint: float) -> void:
	var o := Vector2(c) * T
	var h := (c.x * 7 + c.y * 13) % 3
	var pts := [Vector2(6, 2), Vector2(13, 11), Vector2(10, 19), Vector2(18, 26), Vector2(16, 31)]
	if h == 1:
		pts = [Vector2(26, 1), Vector2(19, 9), Vector2(22, 17), Vector2(12, 24), Vector2(9, 31)]
	elif h == 2:
		pts = [Vector2(1, 14), Vector2(10, 16), Vector2(16, 11), Vector2(24, 18), Vector2(31, 15)]
	for i in pts.size() - 1:
		draw_line(o + pts[i], o + pts[i + 1], Palette.CRACK_LINE, 2.0)
	draw_line(o + pts[1], o + pts[1] + Vector2(7, -3), Palette.CRACK_LINE, 1.0)
	if glint < 0.4:
		var k := glint / 0.4
		var p: Vector2 = o + (pts[0] as Vector2).lerp(pts[-1], k)
		draw_circle(p, 2.0, Color(Palette.WHITE, 1.0 - k))

# Дверь тайника: еле видный шов и замочная скважина, иногда сыплется пыль.
func _draw_door(c: Vector2i, glint: float) -> void:
	var o := Vector2(c) * T
	draw_rect(Rect2(o + Vector2(3, 3), Vector2(T - 6, T - 6)), Palette.BEDROCK.lightened(0.12), false, 1.0)
	if level.cells.get(c + Vector2i(1, 0), "") != "secret_door" and level.cells.get(c + Vector2i(-1, 0), "") == "secret_door":
		draw_circle(o + Vector2(T - 9, T * 0.5 - 2), 2.0, Palette.OUTLINE)
		draw_rect(Rect2(o + Vector2(T - 10, T * 0.5 - 1), Vector2(2, 5)), Palette.OUTLINE)
	elif level.cells.get(c + Vector2i(1, 0), "") != "secret_door" and level.cells.get(c + Vector2i(-1, 0), "") != "secret_door":
		draw_circle(o + Vector2(T * 0.5, T * 0.5 - 2), 2.0, Palette.OUTLINE)
		draw_rect(Rect2(o + Vector2(T * 0.5 - 1, T * 0.5 - 1), Vector2(2, 5)), Palette.OUTLINE)
	if glint > 1.7 and glint < 2.2:
		var k := (glint - 1.7) / 0.5
		draw_rect(Rect2(o + Vector2(8 + (c.x % 3) * 6, -2 + k * 10), Vector2(2, 2)), Color(Palette.DUST, 1.0 - k))

## Значок «секрет» (сундучок с блеском) — для HUD и отчёта. lit — найден.
static func draw_icon(ci: CanvasItem, at: Vector2, s: float, lit: bool, t: float = 0.0) -> void:
	if ObjectArt.draw(ci, "secret_chest" if lit else "secret_chest_dim", at + Vector2(0, 6) * s, 0.0, false, Color.WHITE, s):
		if lit and fmod(t, 2.0) < 0.3:
			ci.draw_line(at + Vector2(5, -10) * s, at + Vector2(9, -14) * s, Palette.WHITE, 1.0)
		return
	var col := Palette.SECRET_GLINT if lit else Color(0.3, 0.3, 0.35)
	var body := Rect2(at + Vector2(-7, -3) * s, Vector2(14, 9) * s)
	ci.draw_rect(body.grow(1), Palette.OUTLINE)
	ci.draw_rect(body, col.darkened(0.25))
	var lid := Rect2(at + Vector2(-7, -7) * s, Vector2(14, 4) * s)
	ci.draw_rect(lid.grow(1), Palette.OUTLINE)
	ci.draw_rect(lid, col)
	ci.draw_rect(Rect2(at + Vector2(-1.5, -4) * s, Vector2(3, 4) * s), Palette.COIN if lit else Palette.OUTLINE)
	if lit and fmod(t, 2.0) < 0.3:
		ci.draw_line(at + Vector2(5, -10) * s, at + Vector2(9, -14) * s, Palette.WHITE, 1.0)

## Скала поверх закрытого тайника (рисуется выше предметов внутри него).
class _Cover extends Node2D:
	var secrets: Secrets

	func _draw() -> void:
		var t := float(Palette.TILE)
		for sec in secrets.secrets:
			if sec.cover <= 0.0:
				continue
			var a: float = sec.cover
			for c in sec.room:
				var o := Vector2(c) * t
				draw_rect(Rect2(o, Vector2(t, t)), Color(Palette.BEDROCK, a))
				var h: int = (c.x * 31 + c.y * 17) % 7
				draw_rect(Rect2(o + Vector2(4 + h * 3, 6 + h * 2), Vector2(3, 2)), Color(Palette.BEDROCK_DARK, a))
				draw_rect(Rect2(o + Vector2(20 - h, 22 - h), Vector2(3, 2)), Color(Palette.BEDROCK_DARK, a))
