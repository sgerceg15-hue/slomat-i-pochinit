## Этап 12в (docs/GDD.md, раздел 5, комнаты 9–10, зона 3 «Подземные офисы»).
## АДАПТЕР: связывает чистую логику (scripts/logic/DoorLogic, ChairLogic, ThroneLogic,
## TrapLogic) с игрой на Godot: читает объекты комнаты, передаёт логике героев
## и события мира, исполняет её события (штраф, толчок героя, «премия»), рисует
## заглушки. Правила — в scripts/logic/ (docs/PORTING.md), числа — data/offices.json.
##
##   I — перегородка (блок): ломается с одного удара, штраф «перепланировка».
##   - — стол переговоров (блок, как дерево).
##   N — дверь кабинета: распахивается, бьёт стоящего за ней по лбу.
##   U — унитаз-трон начальника: сел — смыв, фонтан, премия (первый раз).
##   J — кресло на колёсиках: пинки, взрывы, кегли; близкий взрыв ломает (штраф).
##   % — заготовка капкана: Гвоздев подбирает и ставит «строить»; капкан ловит
##       прораба (Enemies.trap) и босса (этап 13: scripts/world/Boss.gd).
class_name Offices
extends Node2D

signal partition_broken(cell: Vector2i)
signal door_smacked(hero: Player)
signal chair_broken(pos: Vector2)
signal flushed(hero: Player, coins: int)
signal trap_set(cell: Vector2i)
## Капкан поймал цель (target — словарь врага или "boss").
signal caught(target, cell: Vector2i)

const DATA := "res://data/offices.json"
const T := Palette.TILE

var level: LevelLoader
var heroes: Array = []
var explosions: ExplosionSystem
var budget: Budget
var enemies: Enemies
var morale: Morale
var gags: GagSystem

var enabled := true
var cfg := {}
var doors := DoorLogic.new()
var chairs := ChairLogic.new()
var thrones := ThroneLogic.new()
var traps := TrapLogic.new()
## Брызги, щепки, колёсики: {kind, pos, vel, life, rot}.
var bits: Array[Dictionary] = []
## Кто сейчас сидит на троне (герой → трон): героя держим на месте.
var _sitting := {}
var _time := 0.0
var _sfx: SfxBank

func setup(lvl: LevelLoader, hero_list: Array, ex: ExplosionSystem, bud: Budget, en: Enemies,
		mor: Morale, gag: GagSystem) -> void:
	level = lvl
	heroes = hero_list
	explosions = ex
	budget = bud
	enemies = en
	morale = mor
	gags = gag
	z_index = 2
	cfg = DataFile.read(DATA)
	doors.configure(cfg.get("doors", {}))
	chairs.configure(cfg.get("chairs", {}))
	thrones.configure(cfg.get("thrones", {}))
	traps.configure(cfg.get("traps", {}))
	doors.cfg.tile = float(T)
	chairs.cfg.tile = float(T)
	_sfx = SfxBank.new().setup(["knock", "thud", "squeak", "whoosh", "clink", "click", "pop", "ding", "boing", "slide"], -6.0)
	add_child(_sfx)
	for cell in level.markers.get("N", []):
		doors.add_door(cell)
	for cell in level.markers.get("J", []):
		chairs.add_chair(Vector2((cell.x + 0.5) * T, (cell.y + 1) * T))
	for cell in level.markers.get("U", []):
		thrones.add_throne(cell)
	for cell in level.markers.get("%", []):
		traps.add_kit(cell)
	level.block_broken.connect(_on_block_broken)
	if explosions != null:
		explosions.exploded.connect(_on_exploded)
	for h in heroes:
		if h is Miner:
			h.pickaxe_hit.connect(func(_c, _hit): _on_pick(h))
			var prev: Callable = h.interact_fn
			h.interact_fn = func(hero): return try_interact(hero) or (prev.is_valid() and prev.call(hero))

func is_active() -> bool:
	return not (doors.doors.is_empty() and chairs.chairs.is_empty() and thrones.thrones.is_empty() and traps.kits.is_empty())

# --- Мир для логики ------------------------------------------------------------------

func is_solid(c: Vector2i) -> bool:
	return level.is_solid(c)

## Капкан можно поставить: клетка пустая, под ней пол.
func can_trap(c: Vector2i) -> bool:
	return not level.is_solid(c) and level.is_solid(c + Vector2i.DOWN)

func _hero_list() -> Array:
	var out: Array = []
	for i in heroes.size():
		var h = heroes[i]
		if is_instance_valid(h) and not h.fired:
			out.append({"id": i, "pos": h.global_position, "vel": h.velocity})
	return out

# --- События мира → логика ------------------------------------------------------

func _on_block_broken(cell: Vector2i, type_name: String, _cause: String, _from: Vector2) -> void:
	if type_name != "partition" or not enabled:
		return
	budget.fine("remodel")
	partition_broken.emit(cell)
	for i in 5:
		bits.append({"kind": "chip", "pos": level.cell_center(cell), "life": 0.8, "rot": randf() * TAU,
			"vel": Vector2(randf_range(-120, 120), randf_range(-200, -60))})
	_gag("remodel", level.cell_center(cell), null)

func _on_exploded(at: Vector2, radius: float) -> void:
	if not enabled:
		return
	_run(chairs.blast(at, radius))

## Удар киркой по пойманному прорабу — бумаги разлетаются.
func _on_pick(h: Miner) -> void:
	if not enabled or enemies == null:
		return
	var reach := float(traps.cfg.get("whack_reach", 44.0))
	for e in enemies.of_kind("foreman"):
		if not enemies.is_trapped(e):
			continue
		var d: Vector2 = e.pos - h.global_position
		if absf(d.x) <= reach and absf(d.y) <= T and signf(d.x) in [float(h.facing), 0.0]:
			_run(traps.release(e))
			enemies.whack(e, h)
			_gag("trap_whack", e.pos, h)
			return

## «Строить» с заготовкой капкана в руках — капкан на пол перед собой.
func try_interact(h: Player) -> bool:
	if not enabled or h.fired:
		return false
	var i := heroes.find(h)
	if traps.carried_by(i).is_empty():
		return false
	var m := h as Miner
	var fr: int = m.feet_row()
	var cell := Vector2i(m.front_col(), fr)
	var ev := traps.place(i, cell, self)
	if ev.size() == 1 and ev[0].type == "fail":
		# Перед носом стена — ставим себе под ноги.
		ev = traps.place(i, Vector2i(floori(h.global_position.x / T), fr), self)
	_run(ev, h)
	return true

# --- Ход логики --------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not enabled or level == null:
		return
	_time += delta
	var hl := _hero_list()
	_run(doors.tick(delta, hl))
	_run(chairs.tick(delta, self, hl))
	_run(thrones.tick(delta))
	_run(traps.tick(delta))
	_touch_things(hl)
	_catch_enemies()
	# Сидящий на троне не двигается.
	for h in _sitting:
		if is_instance_valid(h):
			h.velocity = Vector2.ZERO
			h.global_position.x = move_toward(h.global_position.x, _sitting[h], 4.0)
	_tick_bits(delta)

## Касания: трон и заготовки капканов.
func _touch_things(hl: Array) -> void:
	for d in hl:
		var h: Player = heroes[d.id]
		var cell := level.world_to_cell(d.pos + Vector2(0, -4))
		for th in thrones.thrones:
			if th.state == "idle" and absf(d.pos.x - (th.cell.x + 0.5) * T) < 14.0 and cell.y == th.cell.y and h.is_on_floor():
				_run(thrones.touch(th.id, d.id), h)
		var ev := traps.touch(d.id, cell, h is Builder)
		if ev.is_empty() and not (h is Builder):
			for k in traps.kits:
				if k.state == "ready" and k.cell == cell and h.has_node("Badge") and fmod(_time, 1.5) < get_physics_process_delta_time():
					h.get_node("Badge").exclaim()   # «капкан — это к Гвоздеву»
		_run(ev, h)

## Прораб наступил на взведённый капкан — попался.
func _catch_enemies() -> void:
	if enemies == null or traps.traps.is_empty():
		return
	for e in enemies.of_kind("foreman"):
		if e.state in ["trapped", "blasted", "dazed", "dig", "tunnel"]:
			continue
		var cell := level.world_to_cell(e.pos + Vector2(0, -4))
		var ev := traps.step(e, cell)
		if not ev.is_empty():
			enemies.trap(e, float(traps.cfg.hold))
			_run(ev)

func catch_at(target, cell: Vector2i) -> bool:
	var ev := traps.step(target, cell)
	_run(ev)
	return not ev.is_empty()

func _run(events: Array, by: Node = null) -> void:
	for e in events:
		match String(e.type):
			"open":
				_sfx.play("squeak", 0.8)
			"smack":
				var h: Player = heroes[int(e.hero)]
				h.knockback(Vector2(float(e.dir) * 220.0, -150.0))
				if morale != null:
					morale.damage(h, float(doors.cfg.get("smack_morale", 5.0)), "door")
				_sfx.play("knock", 0.7)
				door_smacked.emit(h)
				_gag("door_smack", h.global_position, h)
			"kick":
				_sfx.play("squeak", 1.4)
			"bowl":
				var h: Player = heroes[int(e.hero)]
				h.knockback(Vector2(float(e.dir) * 260.0, -200.0))
				if morale != null:
					morale.damage(h, float(chairs.cfg.get("bowl_morale", 6.0)), "chair")
				_sfx.play("thud", 1.3)
				_gag("chair_bowl", h.global_position, h)
			"clack":
				_sfx.play("clink", 1.5)
			"bump":
				_sfx.play("thud", 1.6)
			"broken":
				budget.fine("property")
				chair_broken.emit(e.pos)
				for i in 6:
					bits.append({"kind": "wheel" if i < 3 else "foam", "pos": e.pos + Vector2(0, -12), "life": 1.4,
						"rot": 0.0, "vel": Vector2(randf_range(-220, 220), randf_range(-320, -120))})
				_gag("chair_broken", e.pos, null)
			"sit":
				var h: Player = heroes[int(e.hero)]
				_sitting[h] = (thrones.thrones[int(e.throne)].cell.x + 0.5) * T
				_sfx.play("slide", 0.7)
			"flush":
				var h: Player = heroes[int(e.hero)]
				_sitting.erase(h)
				var at := level.cell_center(thrones.thrones[int(e.throne)].cell)
				_sfx.play("whoosh", 0.6)
				for i in 14:
					bits.append({"kind": "drop", "pos": at, "life": 1.0, "rot": 0.0,
						"vel": Vector2(randf_range(-90, 90), randf_range(-420, -220))})
				h.knockback(Vector2(randf_range(-40, 40), -420.0))
				if int(e.coins) > 0:
					budget.add_coins(int(e.coins))
					_sfx.play("ding", 1.2)
				flushed.emit(h, int(e.coins))
				_gag("throne", at, h)
			"kit_taken":
				_sfx.play("click", 1.1)
				_gag("trap_kit", heroes[int(e.hero)].global_position, heroes[int(e.hero)])
			"set":
				_sfx.play("clink", 0.8)
				trap_set.emit(e.cell)
				_gag("trap_set", level.cell_center(e.cell), heroes[int(e.hero)])
			"fail":
				var h: Player = heroes[int(e.hero)]
				if h.has_node("Badge"):
					h.get_node("Badge").exclaim()
			"caught":
				_sfx.play("clink", 0.5)
				_sfx.play("thud", 0.8)
				caught.emit(e.target, e.cell)
				_gag("trap_caught", level.cell_center(e.cell), null)
			"released", "kit_back", "close":
				pass

func _gag(event: String, at: Vector2, actor: Node) -> void:
	if gags == null:
		return
	if actor == null or not (actor is Player):
		actor = gags.nearest_hero(at)
	gags.fire(event, at, actor)

func _tick_bits(delta: float) -> void:
	for b in bits.duplicate():
		b.life -= delta
		b.vel.y += 900.0 * delta
		b.pos += b.vel * delta
		b.rot += delta * 8.0
		if b.life <= 0.0:
			bits.erase(b)

func _process(_delta: float) -> void:
	if is_active() or not bits.is_empty():
		queue_redraw()

# --- Рисунок (заглушки кодом) ----------------------------------------------------

func _draw() -> void:
	for c in level.cells:
		match String(level.cells[c]):
			"partition":
				_draw_partition(c)
			"table":
				_draw_table(c)
	for d in doors.doors:
		_draw_door(d)
	for th in thrones.thrones:
		_draw_throne(th)
	for c in chairs.chairs:
		if c.state == "ok":
			_draw_chair(c)
	for k in traps.kits:
		if k.state == "ready":
			_draw_trap(Vector2((k.cell.x + 0.5) * T, (k.cell.y + 1) * T), false, 0.8)
		elif k.state == "carried":
			var h: Player = heroes[int(k.hero)]
			_draw_trap(h.global_position + Vector2(0, -62), false, 0.7)
	for t in traps.traps:
		if t.state != "gone":
			_draw_trap(Vector2((t.cell.x + 0.5) * T, (t.cell.y + 1) * T), t.state == "snapped", 1.0)
	for b in bits:
		var a := clampf(b.life * 2.0, 0.0, 1.0)
		match String(b.kind):
			"wheel":
				draw_circle(b.pos, 3.0, Color(Palette.OUTLINE, a))
			"foam":
				draw_rect(Rect2(b.pos, Vector2(4, 3)), Color(Palette.CHAIR_SEAT, a))
			"drop":
				draw_circle(b.pos, 2.0, Color(Palette.WATER, a))
			_:
				draw_rect(Rect2(b.pos, Vector2(5, 3)), Color(Palette.PARTITION, a))

## Перегородка: светлая панель с рамкой и полоской-стыком.
func _draw_partition(c: Vector2i) -> void:
	var o := Vector2(c) * T
	draw_rect(Rect2(o + Vector2(3, 0), Vector2(2, T)), Palette.PARTITION_DARK)
	draw_rect(Rect2(o + Vector2(T - 5, 0), Vector2(2, T)), Palette.PARTITION_DARK)
	if not level.is_solid(c + Vector2i.UP):
		draw_rect(Rect2(o, Vector2(T, 3)), Palette.PARTITION.lightened(0.2))

## Стол: блестящая столешница, если сверху пусто.
func _draw_table(c: Vector2i) -> void:
	var o := Vector2(c) * T
	if not level.is_solid(c + Vector2i.UP):
		draw_rect(Rect2(o, Vector2(T, 5)), Palette.TABLE.lightened(0.25))
		draw_rect(Rect2(o + Vector2(6, 1), Vector2(8, 1)), Palette.WHITE)

func _draw_door(d: Dictionary) -> void:
	var x: float = (d.cell.x + 0.5) * T
	var y1: float = (d.cell.y + 1) * T
	var y0: float = y1 - T * 2 + 4
	if d.state == "closed" and ObjectArt.draw(self, "office_door", Vector2(x, y1)):
		return
	if d.state != "closed" and ObjectArt.draw(self, "office_door_open", Vector2(x + float(d.dir) * 12.0, y1), 0.0, float(d.dir) < 0.0):
		return
	if d.state == "closed":
		draw_rect(Rect2(x - 12, y0, 24, y1 - y0).grow(1), Palette.OUTLINE)
		draw_rect(Rect2(x - 12, y0, 24, y1 - y0), Palette.DOOR)
		draw_rect(Rect2(x - 8, y0 + 6, 16, 12), Palette.DOOR.lightened(0.15))
		draw_circle(Vector2(x + 7, y0 + 30), 2.0, Palette.GOLD)
	else:
		# Открытая дверь — узкая полоска, распахнутая в сторону dir.
		var ox: float = x + float(d.dir) * 12.0
		draw_rect(Rect2(ox - 3, y0, 6, y1 - y0).grow(1), Palette.OUTLINE)
		draw_rect(Rect2(ox - 3, y0, 6, y1 - y0), Palette.DOOR.darkened(0.2))

func _draw_throne(th: Dictionary) -> void:
	var b := Vector2((th.cell.x + 0.5) * T, (th.cell.y + 1) * T)
	var shake := sin(_time * 50.0) * 1.5 if th.state == "sitting" else 0.0
	if ObjectArt.draw(self, "throne", b + Vector2(shake, 0)):
		return
	# Бачок с короной, чаша, золотой пьедестал.
	draw_rect(Rect2(b + Vector2(-16, -10), Vector2(32, 10)), Palette.GOLD)
	draw_rect(Rect2(b + Vector2(-12 + shake, -26), Vector2(24, 16)).grow(1), Palette.OUTLINE)
	draw_rect(Rect2(b + Vector2(-12 + shake, -26), Vector2(24, 16)), Palette.PORCELAIN)
	draw_rect(Rect2(b + Vector2(4 + shake, -52), Vector2(14, 26)).grow(1), Palette.OUTLINE)
	draw_rect(Rect2(b + Vector2(4 + shake, -52), Vector2(14, 26)), Palette.PORCELAIN)
	for k in 3:
		draw_rect(Rect2(b + Vector2(5 + k * 5 + shake, -58), Vector2(3, 6)), Palette.GOLD)
	# Цепочка смыва.
	draw_line(b + Vector2(18, -50), b + Vector2(22, -30), Palette.LEVER, 1.0)
	draw_circle(b + Vector2(22, -29), 2.0, Palette.GOLD)

func _draw_chair(c: Dictionary) -> void:
	var p: Vector2 = c.pos
	var lean := clampf(c.vel.x / 400.0, -0.4, 0.4)
	if ObjectArt.draw(self, "office_chair", p, -lean * 0.4, c.vel.x < -1.0):
		return
	# Колёсики крутятся, спинка наклоняется по ходу.
	for k in [-7, 7]:
		draw_circle(p + Vector2(k, -3), 3.0, Palette.OUTLINE)
		draw_line(p + Vector2(k, -3), p + Vector2(k, -3) + Vector2.from_angle(c.spin) * 3.0, Palette.CHAIR_SEAT, 1.0)
	draw_line(p + Vector2(0, -5), p + Vector2(0, -12), Palette.OUTLINE, 2.0)
	draw_rect(Rect2(p + Vector2(-10, -16), Vector2(20, 5)).grow(1), Palette.OUTLINE)
	draw_rect(Rect2(p + Vector2(-10, -16), Vector2(20, 5)), Palette.CHAIR_SEAT)
	var back := p + Vector2(-8 - lean * 10.0, -16)
	draw_colored_polygon(PackedVector2Array([back, back + Vector2(5, 0), back + Vector2(5 - lean * 6.0, -14), back + Vector2(-lean * 6.0, -14)]), Palette.CHAIR)

## Капкан: железные челюсти на пружине. Захлопнутый — зубья сомкнуты.
func _draw_trap(b: Vector2, snapped: bool, s: float) -> void:
	if snapped and ObjectArt.has("trap_snapped"):
		ObjectArt.draw_scaled(self, "trap_snapped", b, Vector2(s, s))
		return
	if ObjectArt.has("trap"):
		# Захлопнулся, а своей картинки нет — челюсти сошлись: та же картинка, сжатая по ширине.
		ObjectArt.draw_scaled(self, "trap", b, Vector2(s * (0.55 if snapped else 1.0), s * (1.15 if snapped else 1.0)))
		return
	draw_rect(Rect2(b + Vector2(-12, -4) * s, Vector2(24, 4) * s), Palette.TRAP_DARK)
	if snapped:
		for k in 5:
			var x := (-10.0 + k * 5.0) * s
			draw_line(b + Vector2(x, -4 * s), b + Vector2(x + 2.0 * s, -12 * s), Palette.TRAP, 2.0)
	else:
		for side in [-1.0, 1.0]:
			for k in 3:
				var x: float = side * (4.0 + k * 4.0) * s
				draw_line(b + Vector2(x, -4 * s), b + Vector2(x + side * 3.0 * s, -10 * s), Palette.TRAP, 2.0)
		draw_circle(b + Vector2(0, -5) * s, 3.0 * s, Palette.DYNAMITE)
