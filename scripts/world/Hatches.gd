## Люк-ловушка «_» (этап 8б, комната «Гнилой мост»): повод для спасения напарника.
## Крышка люка — неразрушимый блок пола (тип "hatch"). Если герой постоит на ней
## OPEN_AFTER секунды, крышка распахивается, герой проваливается в тесный погреб
## из коренной породы, а через OPEN_TIME секунды крышка захлопывается.
## В погребе герой «застрял» (scripts/game/Rescue.gd): второй герой подходит
## к люку и держит «строить» — вытаскивает напарника. Никто не помог — через
## 5 секунд застрявший сам «пуф» появляется рядом с напарником.
## Пока внутри кто-то сидит, крышка заперта: спасатель на неё не провалится.
## Напарника-«хвоста» люк не ловит (он только повторяет путь игрока).
class_name Hatches
extends Node2D

signal opened(cell: Vector2i, hero: Player)
signal closed(cell: Vector2i)

const T := Palette.TILE
const OPEN_AFTER := 0.12
const OPEN_TIME := 0.8

var level: LevelLoader
var heroes: Array = []
## Люки: {cell, state: "closed"/"open", t, stand, swing}.
var hatches: Array[Dictionary] = []
var _sfx: SfxBank

func setup(lvl: LevelLoader, hero_list: Array) -> void:
	level = lvl
	heroes = hero_list
	z_index = 1
	for cell in level.cells.keys():
		if level.block_type(cell) == "hatch":
			hatches.append({"cell": cell, "state": "closed", "t": 0.0, "stand": 0.0, "swing": 0.0})
	_sfx = SfxBank.new().setup(["creak", "knock", "slide"], -4.0)
	add_child(_sfx)

## Погреб под люком: пустые клетки ниже крышки до дна.
func pit_cells(h: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var c: Vector2i = h.cell + Vector2i.DOWN
	while not level.is_solid(c) and out.size() < 6:
		out.append(c)
		c += Vector2i.DOWN
	return out

## Кто-то из героев сидит в погребе этого люка.
func occupied(h: Dictionary) -> bool:
	var pit := pit_cells(h)
	for hero in heroes:
		if is_instance_valid(hero) and pit.has(level.world_to_cell(hero.global_position + Vector2(0, -8))):
			return true
	return false

func _physics_process(delta: float) -> void:
	if level == null:
		return
	for h in hatches:
		h.swing = maxf(h.swing - delta, 0.0)
		if h.state == "closed":
			_tick_closed(h, delta)
		else:
			h.t += delta
			if h.t >= OPEN_TIME and not _blocked(h):
				_close(h)
	queue_redraw()

func _tick_closed(h: Dictionary, delta: float) -> void:
	var who: Player = null
	for hero in heroes:
		if not is_instance_valid(hero) or hero.frozen or hero.control == Player.Ctrl.COMPANION:
			continue
		if hero.is_on_floor() and level.world_to_cell(hero.global_position + Vector2(0, 2)) == h.cell:
			who = hero
	if who == null or occupied(h):
		h.stand = 0.0
		return
	h.stand += delta
	if h.stand >= OPEN_AFTER:
		_open(h, who)

func _open(h: Dictionary, who: Player) -> void:
	h.state = "open"
	h.t = 0.0
	h.stand = 0.0
	h.swing = 0.35
	level.remove_cell(h.cell)
	_sfx.play("slide", 1.2)
	_sfx.play("creak")
	if who.has_node("Badge"):
		who.get_node("Badge").exclaim()
	opened.emit(h.cell, who)

## Крышку нельзя захлопнуть, пока в проёме чьё-то тело.
func _blocked(h: Dictionary) -> bool:
	var r := Rect2(Vector2(h.cell) * T, Vector2(T, T))
	for hero in heroes:
		if not is_instance_valid(hero):
			continue
		var body := Rect2(hero.global_position + Vector2(-10, -54), Vector2(20, 54))
		if body.intersects(r):
			return true
	return false

func _close(h: Dictionary) -> void:
	h.state = "closed"
	h.t = 0.0
	h.swing = 0.35
	level.set_block(h.cell, "hatch")
	_sfx.play("knock", 0.7)
	closed.emit(h.cell)

func _draw() -> void:
	for h in hatches:
		var o := Vector2(h.cell) * T
		if h.state == "closed":
			# Петли и «ручка» на крышке; захлопнулась — подпрыгивает.
			var j := -sin(h.swing / 0.35 * PI) * 2.0 if h.swing > 0.0 else 0.0
			for x in [5, T - 9]:
				draw_rect(Rect2(o + Vector2(x, 3 + j), Vector2(4, 3)), Palette.OUTLINE)
			draw_rect(Rect2(o + Vector2(T / 2.0 - 4, 12 + j), Vector2(8, 3)), Palette.MECHANISM.lightened(0.3))
			draw_line(o + Vector2(2, 9 + j), o + Vector2(T - 2, 9 + j), Palette.WOOD_DARK, 1.0)
			draw_line(o + Vector2(2, 20 + j), o + Vector2(T - 2, 20 + j), Palette.WOOD_DARK, 1.0)
		else:
			# Открытая крышка висит на петле вниз.
			var r := Rect2(o + Vector2(0, 2), Vector2(6, T - 4))
			draw_rect(r.grow(1), Palette.OUTLINE)
			draw_rect(r, Palette.WOOD.darkened(0.15))
