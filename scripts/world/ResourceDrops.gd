## Ресурсы из обломков (docs/GDD.md, раздел 4, п. 4): разрушенный блок
## (киркой, взрывом или обрушением) роняет ресурс — дерево из деревянных
## блоков, камень из каменных. Земля ресурсов не даёт. Ресурс падает, ложится
## на пол, мост или верх лестницы, и его подбирает любой герой, подойдя близко.
## Подобранное идёт в общий запас (scripts/game/Stock.gd).
class_name ResourceDrops
extends Node2D

signal dropped(kind: String, at: Vector2)
signal collected(kind: String, hero: Node)

## Что выпадает из блока какого типа.
## Этап 12в: стол переговоров «-» — тоже дерево.
const YIELD := {"wood": {"wood": 1}, "stone": {"stone": 1}, "table": {"wood": 1}}
const PICK_RADIUS := 26.0
## Только что выпавший ресурс нельзя подобрать (чтобы было видно, что выпало).
const PICK_DELAY := 0.25
const GRAVITY := 1400.0

var level: LevelLoader
var supports: Supports
var stock: Stock
var heroes: Array = []
## Лежащие и падающие ресурсы: {kind, pos (низ), vel, age}.
var items: Array[Dictionary] = []
## Всплывающие «+1»: {kind, pos, t}.
var _popups: Array[Dictionary] = []
var _time := 0.0
var _sfx: SfxBank

func setup(lvl: LevelLoader, sup: Supports, st: Stock, hero_list: Array) -> void:
	level = lvl
	supports = sup
	stock = st
	heroes = hero_list
	z_index = 3
	_sfx = SfxBank.new().setup(["pickup"], -8.0)
	add_child(_sfx)
	level.block_broken.connect(func(cell, t, _cause, _from):
		if level.yields_on_break(cell):
			drop(t, level.cell_center(cell)))

## Блок типа type_name разрушен в точке at: выбросить его ресурсы.
func drop(type_name: String, at: Vector2) -> void:
	var y: Dictionary = YIELD.get(type_name, {})
	for kind in y:
		for i in int(y[kind]):
			items.append({"kind": kind, "pos": at, "vel": Vector2(randf_range(-50, 50), -170.0), "age": 0.0})
			dropped.emit(kind, at)

func count(kind: String = "") -> int:
	var n := 0
	for it in items:
		if kind == "" or it.kind == kind:
			n += 1
	return n

func _physics_process(delta: float) -> void:
	if level == null:
		return
	_time += delta
	for it in items.duplicate():
		it.age += delta
		_move(it, delta)
		if it.age >= PICK_DELAY and _try_collect(it):
			items.erase(it)
		elif it.pos.y > level.pixel_rect().end.y + 64:
			items.erase(it)
	for p in _popups.duplicate():
		p.t += delta
		if p.t > 0.8:
			_popups.erase(p)
	queue_redraw()

func _move(it: Dictionary, delta: float) -> void:
	var T := float(Palette.TILE)
	it.vel.y = minf(it.vel.y + GRAVITY * delta, 600.0)
	it.vel.x = move_toward(it.vel.x, 0.0, 200.0 * delta)
	var nx: float = it.pos.x + it.vel.x * delta
	if level.is_solid(level.world_to_cell(Vector2(nx, it.pos.y - 4))):
		it.vel.x = 0.0
		nx = it.pos.x
	it.pos.x = nx
	var old_y: float = it.pos.y
	var ny: float = old_y + it.vel.y * delta
	if it.vel.y >= 0.0:
		var c := level.world_to_cell(Vector2(it.pos.x, ny))
		var top := c.y * T
		var stands: bool = level.is_solid(c) or (supports != null and supports.is_platform(c) and old_y <= top + 0.5)
		if stands:
			ny = top
			it.vel = Vector2.ZERO
	elif level.is_solid(level.world_to_cell(Vector2(it.pos.x, ny - 8))):
		it.vel.y = 0.0
		ny = old_y
	it.pos.y = ny

func _try_collect(it: Dictionary) -> bool:
	for h in heroes:
		if not is_instance_valid(h):
			continue
		if (h.global_position + Vector2(0, -20)).distance_to(it.pos + Vector2(0, -5)) <= PICK_RADIUS:
			if stock != null:
				stock.add(it.kind)
			_popups.append({"kind": it.kind, "pos": it.pos + Vector2(0, -12), "t": 0.0})
			_sfx.play("pickup", randf_range(0.95, 1.15))
			collected.emit(it.kind, h)
			return true
	return false

func _draw() -> void:
	for it in items:
		var bob := sin(_time * 4.0 + it.pos.x) * 1.5 if it.vel == Vector2.ZERO else 0.0
		draw_icon(self, it.kind, it.pos + Vector2(0, -6 + bob))
	for p in _popups:
		var a: float = 1.0 - p.t / 0.8
		var pos: Vector2 = p.pos + Vector2(0, -24.0 * p.t)
		draw_string(ThemeDB.fallback_font, pos + Vector2(-8, 0), "+1", HORIZONTAL_ALIGNMENT_LEFT, -1, 10,
			Color(Palette.WHITE, a))

## Значок ресурса (его же рисует HUD): бревно, камень или шашка.
static func draw_icon(ci: CanvasItem, kind: String, at: Vector2, s: float = 1.0) -> void:
	if ObjectArt.draw(ci, "res_" + kind, at, 0.0, false, Color.WHITE, s):
		return
	match kind:
		"wood":
			var r := Rect2(at + Vector2(-7, -4) * s, Vector2(14, 8) * s)
			ci.draw_rect(r.grow(1), Palette.OUTLINE)
			ci.draw_rect(r, Palette.WOOD)
			ci.draw_rect(Rect2(r.position + Vector2(0, r.size.y * 0.6), Vector2(r.size.x, r.size.y * 0.4)), Palette.WOOD_DARK)
			ci.draw_circle(at + Vector2(7, 0) * s, 4.0 * s, Palette.WOOD.lightened(0.3))
			ci.draw_circle(at + Vector2(7, 0) * s, 1.5 * s, Palette.WOOD_DARK)
		"stone":
			var pts := PackedVector2Array()
			for i in 7:
				var ang := TAU * i / 7.0
				pts.append(at + Vector2(cos(ang) * 7.0, sin(ang) * 5.5) * s * (0.85 + 0.15 * (i % 2)))
			ci.draw_colored_polygon(pts, Palette.STONE)
			pts.append(pts[0])
			ci.draw_polyline(pts, Palette.OUTLINE, 1.0)
			ci.draw_rect(Rect2(at + Vector2(-3, -3) * s, Vector2(3, 2) * s), Palette.STONE.lightened(0.3))
		"dynamite":
			var r := Rect2(at + Vector2(-3, -7) * s, Vector2(6, 13) * s)
			ci.draw_rect(r.grow(1), Palette.OUTLINE)
			ci.draw_rect(r, Color("d23c32"))
			ci.draw_line(at + Vector2(0, -7) * s, at + Vector2(3, -11) * s, Palette.WHITE, 1.0)
