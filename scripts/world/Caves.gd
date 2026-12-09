## Этап 12б (docs/GDD.md, раздел 5, комнаты 6–8, зона 2 «Грибные пещеры»).
## АДАПТЕР: связывает чистую логику (scripts/logic/SporeLogic, WaterLogic, FuseLogic,
## CaveInLogic) с игрой на Godot: читает объекты комнаты из LevelLoader, передаёт
## логике события мира (взрывы, удары кирки, сломанные блоки), исполняет то, что
## логика вернула (взрыв, грибная шляпка, обвал), и рисует заглушки. Правил игры
## здесь нет — они в scripts/logic/ (см. docs/PORTING.md). Числа — data/caves.json.
##
##   s — грибные споры: от тепла раздуваются и хлопают (взрыв подбрасывает героев,
##       цепочкой поджигает соседние споры, бочки, газ); через regrow секунд вырастают.
##   o — водяной карман (блок): сломали — льётся вода. f — грибница: намокла —
##       растит грибной мост (dir, length).
##   j — бикфордов шнур, x — взрывная машинка («строить» рядом). Кирка рубит шнур.
##   Q — начало обвала: герой прошёл — потолок туннеля рушится следом (speed...).
class_name Caves
extends Node2D

signal spore_popped(cell: Vector2i)
signal water_started(cell: Vector2i)
signal mushroom_grown(sprout: int)
signal fuse_cut(cell: Vector2i, hero: Node)
signal plunger_pressed(hero: Node)
signal cave_in_started(front: int)
signal cave_in_finished(front: int)

const DATA := "res://data/caves.json"
const T := Palette.TILE
## На каком расстоянии от взрывной машинки можно нажать ручку (пиксели).
const PLUNGER_REACH := 40.0

var level: LevelLoader
var heroes: Array = []
var explosions: ExplosionSystem
var stability: StabilitySystem
var supports: Supports
var gags: GagSystem

var enabled := true
var cfg := {}
var spores := SporeLogic.new()
var water := WaterLogic.new()
var fuse := FuseLogic.new()
var cave := CaveInLogic.new()
## Звенья цепочки для спор: id грозди → ChainProxy.
var proxies := {}
## Кто нажал машинку (ему «спасибо» за цепочку и штрафы).
var fuse_by: Node = null
## Брызги и пыль: {pos, vel, life, kind}.
var bits: Array[Dictionary] = []

var _time := 0.0
var _sfx: SfxBank

func setup(lvl: LevelLoader, hero_list: Array, ex: ExplosionSystem, stab: StabilitySystem,
		sup: Supports, gag: GagSystem) -> void:
	level = lvl
	heroes = hero_list
	explosions = ex
	stability = stab
	supports = sup
	gags = gag
	z_index = 2
	cfg = DataFile.read(DATA)
	spores.configure(cfg.get("spores", {}))
	water.configure(cfg.get("water", {}))
	fuse.configure(cfg.get("fuse", {}))
	cave.configure(cfg.get("cave_in", {}))
	_sfx = SfxBank.new().setup(["pop", "fizz", "click", "creak", "crumble", "slide", "ding", "boing"], -6.0)
	add_child(_sfx)
	var margin := float(spores.cfg.get("chain_margin", 0.5)) * T
	for cell in level.markers.get("s", []):
		var pr: Dictionary = level.object_props.get(cell, {})
		var id := spores.add_pod(cell, float(pr.get("regrow", -1.0)))
		var proxy := ChainProxy.create(level.cell_center(cell), margin,
			func(): return spores.can_heat(id), func(): return spores.is_lit(id),
			func(delay): _run(spores.heat(id, delay)))
		proxies[id] = proxy
		add_child(proxy)
	for cell in level.cells.keys():
		if level.block_type(cell) == "water_pocket":
			water.add_source(cell)
	for cell in level.markers.get("f", []):
		var pr: Dictionary = level.object_props.get(cell, {})
		water.add_sprout(cell, -1 if String(pr.get("dir", "right")) == "left" else 1, int(pr.get("length", 4)))
	for cell in level.markers.get("j", []):
		fuse.add_cell(cell)
	for cell in level.markers.get("x", []):
		fuse.add_plunger(cell)
	for cell in level.markers.get("Q", []):
		cave.add_front(cell, level.object_props.get(cell, {}))
	level.block_broken.connect(_on_block_broken)
	if explosions != null:
		explosions.exploded.connect(_on_exploded)
	if supports != null:
		supports.broken.connect(func(kind, cells):
			if kind == "mushroom":
				for c in cells:
					water.cap_lost(c))
	for h in heroes:
		if h is Miner:
			h.pickaxe_hit.connect(func(c, hit): _on_pick(h, c, hit))
			# Кнопка «строить» у взрывной машинки. Предыдущий обработчик (окошко,
			# лебёдка — Machines) спрашиваем следующим.
			var prev: Callable = h.interact_fn
			h.interact_fn = func(hero): return try_interact(hero) or (prev.is_valid() and prev.call(hero))

## Есть ли в комнате что-то из зоны 2 (иначе адаптер просто спит).
func is_active() -> bool:
	return not (spores.pods.is_empty() and water.sources.is_empty() and water.sprouts.is_empty()
		and fuse.cells.is_empty() and fuse.plungers.is_empty() and cave.fronts.is_empty())

# --- Мир для логики (утиная типизация, docs/PORTING.md) ------------------------------

func blocks_water(c: Vector2i) -> bool:
	return level.is_solid(c) or supports.is_platform(c)

func can_grow(c: Vector2i) -> bool:
	return supports.is_free(c)

func is_solid(c: Vector2i) -> bool:
	return level.is_solid(c)

func is_breakable(c: Vector2i) -> bool:
	return Blocks.is_breakable(level.block_type(c)) and not level.is_protected(c)

## Клетку подпирает крепь (она в зоне какой-нибудь крепи).
func is_held(c: Vector2i) -> bool:
	for p in supports.props:
		if supports.prop_zone(p).has(c):
			return true
	return false

# --- События мира → логика ----------------------------------------------------------

func _on_block_broken(cell: Vector2i, type_name: String, _cause: String, _from: Vector2) -> void:
	if type_name == "water_pocket":
		water.open_source_at(cell)

func _on_exploded(at: Vector2, radius: float) -> void:
	if not enabled:
		return
	for c in fuse.cells.keys():
		if level.cell_center(c).distance_to(at) <= radius + 8.0:
			_run(fuse.ignite(c))

## Удар киркой: перерубает шнур перед героем (у ног или на уровне головы), под ним
## или — с «вниз» — под ногами. Искра кирки по камню поджигает споры рядом.
func _on_pick(h: Miner, cell: Vector2i, hit: bool) -> void:
	if not enabled:
		return
	if hit and h.last_hit_type in ["stone", "bedrock", "mechanism"]:
		var at := level.cell_center(cell)
		var r := float(spores.cfg.get("spark_radius", 1.6)) * T
		for p in spores.pods:
			if spores.can_heat(p.id) and level.cell_center(p.cell).distance_to(at) <= r:
				proxies[p.id].owner_hero = h
				_run(spores.heat(p.id, 0.0), h)
	if fuse.cells.is_empty():
		return
	var fr := h.feet_row()
	var own := floori(h.global_position.x / T)
	var front := h.front_col(h.reach)
	var near := h.front_col()
	var spots: Array[Vector2i] = []
	if h.tool_held("down"):
		spots.append_array([Vector2i(own, fr + 1), Vector2i(near, fr + 1), Vector2i(own, fr + 2)])
	spots.append_array([Vector2i(front, fr), Vector2i(near, fr), Vector2i(front, fr - 1), Vector2i(own, fr)])
	for c in spots:
		var ev := fuse.cut(c)
		if not ev.is_empty():
			_run(ev, h)
			return

## «Строить» у взрывной машинки. true — нажатие занято.
func try_interact(h: Player) -> bool:
	if not enabled or h.fired:
		return false
	for p in fuse.plungers:
		var at := Vector2((p.cell.x + 0.5) * T, (p.cell.y + 1) * T)
		if absf(h.global_position.x - at.x) > PLUNGER_REACH or absf(h.global_position.y - at.y) > T:
			continue
		if p.pressed:
			if h.has_node("Badge"):
				h.get_node("Badge").exclaim()
			return true
		fuse_by = h
		_run(fuse.press(p.id), h)
		return true
	return false

# --- Ход логики ---------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not enabled or level == null:
		return
	_time += delta
	_heat_from_sticks()
	_run(spores.tick(delta))
	_run(water.tick(delta, self))
	_run(fuse.tick(delta))
	var feet: Array = []
	for h in heroes:
		if is_instance_valid(h) and not h.fired:
			feet.append(level.world_to_cell(h.global_position + Vector2(0, -4)))
	_run(cave.tick(delta, feet, self))
	_tick_bits(delta)

## Искрящий фитиль шашки рядом с грибом — тоже тепло.
func _heat_from_sticks() -> void:
	if spores.pods.is_empty() or explosions == null:
		return
	var r := float(spores.cfg.get("heat_radius", 1.3)) * T
	for n in explosions.get_children():
		if not (n is Dynamite) or not n.is_lit():
			continue
		for p in spores.pods:
			if spores.can_heat(p.id) and level.cell_center(p.cell).distance_to(n.global_position) <= r:
				proxies[p.id].owner_hero = n.owner_hero
				_run(spores.heat(p.id, 0.0))

## Исполнить события логики. by — герой, который их вызвал (если известен).
func _run(events: Array, by: Node = null) -> void:
	for e in events:
		match String(e.type):
			"swell":
				_sfx.play("fizz", 1.6)
			"pop":
				_pop(int(e.id))
			"regrow":
				proxies[int(e.id)].reset()
				_sfx.play("pop", 0.7)
			"water_on":
				_sfx.play("slide", 0.6)
				water_started.emit(e.cell)
				_gag("water", level.cell_center(e.cell), by)
			"sprout_wet":
				_gag("mushroom", level.cell_center(e.cell), null)
			"grow":
				if supports.add_mushroom(e.cell):
					_sfx.play("boing", 1.3 + randf() * 0.3)
			"grown":
				mushroom_grown.emit(int(e.sprout))
			"burn":
				_sfx.play("fizz", 1.2)
				_ignite_near(level.cell_center(e.cell))
			"cut":
				_sfx.play("click", 1.4)
				for i in 4:
					bits.append({"kind": "rope", "pos": level.cell_center(e.cell) + Vector2(0, 12),
						"vel": Vector2(randf_range(-60, 60), randf_range(-120, -60)), "life": 0.6})
				fuse_cut.emit(e.cell, by)
				_gag("fuse_cut", level.cell_center(e.cell), by)
			"press":
				_sfx.play("click", 0.8)
				plunger_pressed.emit(by)
				_gag("plunger", level.cell_center(e.cell), by)
			"rumble":
				_sfx.play("creak", 0.5)
				_gag("cave_in", level.cell_center(e.cell), null)
			"start":
				cave_in_started.emit(int(e.front))
			"collapse":
				for c in e.cells:
					stability.collapse(c, "cave_in")
			"held":
				_held_dust(int(e.col), int(e.front))
			"done":
				cave_in_finished.emit(int(e.front))

func _pop(id: int) -> void:
	var p := spores.pod(id)
	var at := level.cell_center(p.cell)
	var proxy: ChainProxy = proxies[id]
	var sc: Dictionary = spores.cfg
	spore_popped.emit(p.cell)
	for i in 8:
		bits.append({"kind": "spore", "pos": at, "vel": Vector2.from_angle(randf() * TAU) * randf_range(40, 120), "life": 1.2})
	if explosions != null:
		explosions.explode(at, float(sc.get("blast_radius", 1.4)) * T, proxy,
			int(sc.get("blast_damage", 2)), float(sc.get("push", 1.3)), float(sc.get("hurt", 0.3)))
	_gag("spores", at, proxy.owner_hero)

## Горящая клетка шнура поджигает всё взрывчатое рядом (бочки, ящики, газ, споры).
func _ignite_near(at: Vector2) -> void:
	var reach := float(fuse.cfg.get("ignite_reach", 0.9)) * T
	for n in get_tree().get_nodes_in_group("chainable"):
		if n.is_queued_for_deletion() or not n.can_chain():
			continue
		if n.global_position.distance_to(at) <= reach + float(n.chain_margin):
			if fuse_by != null and n.get("owner_hero") == null:
				n.owner_hero = fuse_by
			n.ignite_soon(0.05, 0)

func _held_dust(col: int, front: int) -> void:
	var f: Dictionary = cave.fronts[front]
	var y: int = f.origin.y
	while y > f.origin.y - 8 and not level.is_solid(Vector2i(col, y)):
		y -= 1
	for i in 3:
		bits.append({"kind": "dust", "pos": Vector2((col + randf()) * T, (y + 1) * T),
			"vel": Vector2(randf_range(-20, 20), randf_range(10, 40)), "life": 0.9})
	_gag("cave_in_held", Vector2((col + 0.5) * T, (y + 2) * T), null)

func _gag(event: String, at: Vector2, actor: Node) -> void:
	if gags == null:
		return
	if actor == null or not (actor is Player):
		actor = gags.nearest_hero(at)
	gags.fire(event, at, actor)

func _tick_bits(delta: float) -> void:
	for b in bits.duplicate():
		b.life -= delta
		b.vel.y += 300.0 * delta * (0.25 if b.kind == "spore" else 1.0)
		b.pos += b.vel * delta
		if b.life <= 0.0:
			bits.erase(b)
	# Пыль с трясущегося потолка перед фронтом обвала.
	for f in cave.fronts:
		for col in cave.warn_columns(f):
			if randf() < 0.25:
				var y: int = f.origin.y
				while y > f.origin.y - 8 and not level.is_solid(Vector2i(col, y)):
					y -= 1
				bits.append({"kind": "dust", "pos": Vector2((col + randf()) * T, (y + 1) * T),
					"vel": Vector2(randf_range(-10, 10), randf_range(20, 60)), "life": 0.7})

func _process(_delta: float) -> void:
	if is_active() or not bits.is_empty():
		queue_redraw()

# --- Рисунок (заглушки кодом) ----------------------------------------------------

func _draw() -> void:
	for c in level.cells:
		if level.cells[c] == "water_pocket":
			_draw_pocket(c)
	for s in water.streams:
		_draw_stream(s)
	for sp in water.sprouts:
		_draw_sprout(sp)
	_draw_fuse()
	for p in fuse.plungers:
		_draw_plunger(p)
	for p in spores.pods:
		_draw_pod(p)
	for f in cave.fronts:
		for col in cave.warn_columns(f):
			_draw_warn(col, f)
	for b in bits:
		var a := clampf(b.life * 2.0, 0.0, 1.0)
		match String(b.kind):
			"spore":
				draw_circle(b.pos, 2.0, Color(Palette.SPORE, a))
			"rope":
				draw_line(b.pos, b.pos + Vector2(4, -2), Color(Palette.FUSE, a), 2.0)
			"drop":
				draw_circle(b.pos, 1.5, Color(Palette.WATER_LIGHT, a))
			_:
				draw_rect(Rect2(b.pos, Vector2(2, 2)), Color(Palette.DIRT.lightened(0.2), a))

## Водяной карман: блестит и капает снизу.
func _draw_pocket(c: Vector2i) -> void:
	var o := Vector2(c) * T
	draw_rect(Rect2(o + Vector2(6, 6), Vector2(8, 3)), Color(Palette.WATER_LIGHT, 0.5))
	draw_rect(Rect2(o + Vector2(18, 16), Vector2(6, 2)), Color(Palette.WATER_LIGHT, 0.4))
	if not level.is_solid(c + Vector2i.DOWN):
		var ph := fmod(_time * 0.9 + c.x * 0.37, 1.0)
		draw_circle(o + Vector2(16, T + ph * 18.0), 2.0, Color(Palette.WATER, 1.0 - ph))

func _draw_stream(s: Dictionary) -> void:
	var cells: Array = s.cells
	if cells.is_empty():
		return
	var top: Vector2i = cells[0]
	var bottom: Vector2i = cells[-1]
	var x := (top.x + 0.5) * T
	var y0 := float(top.y) * T
	var y1 := float(bottom.y + 1) * T
	draw_rect(Rect2(x - 5, y0, 10, y1 - y0), Color(Palette.WATER, 0.75))
	# Бегущие блики: видно, что вода течёт вниз.
	var step := 14.0
	var off := fmod(_time * 160.0, step)
	var y := y0 + off
	while y < y1 - 2:
		draw_rect(Rect2(x - 2, y, 2, 5), Palette.WATER_LIGHT)
		y += step
	for pc in s.puddle:
		var r := Rect2(Vector2(pc) * T + Vector2(0, T - 5), Vector2(T, 5))
		draw_rect(r, Color(Palette.WATER, 0.8))
		draw_rect(Rect2(r.position + Vector2(4 + 3 * sin(_time * 3.0 + pc.x), 0), Vector2(10, 1)), Palette.WATER_LIGHT)
	if randf() < 0.3:
		bits.append({"kind": "drop", "pos": Vector2(x, y1 - 3), "vel": Vector2(randf_range(-70, 70), randf_range(-110, -50)), "life": 0.4})

## Грибница: сухая — пара вялых грибочков; мокрая — стоят торчком и светятся;
## под каждой шляпкой моста — тонкая ножка.
func _draw_sprout(sp: Dictionary) -> void:
	var base := Vector2((sp.cell.x + 0.5) * T, (sp.cell.y + 1) * T)
	var wet: bool = sp.state != "dry"
	if ObjectArt.draw(self, "sprout_wet" if wet else "sprout_dry", base, 0.0, int(sp.get("dir", 1)) < 0):
		if wet:
			draw_circle(base + Vector2(0, -14), 14.0, Color(Palette.BG_GLOW, 0.10))
		for c in sp.caps:
			var cx: float = (c.x + 0.5) * T
			draw_line(Vector2(cx, c.y * T + 8), Vector2(cx - sp.dir * 3, c.y * T + 22), Palette.MUSHROOM_STEM, 3.0)
		return
	var lean := 0.0 if wet else 5.0
	for k in [-8, 0, 7]:
		var h := (10.0 if k == 0 else 7.0) + (6.0 if wet else 0.0) + sin(_time * 2.0 + k) * 0.8
		var top := base + Vector2(k + lean * signf(k + 0.5), -h)
		draw_line(base + Vector2(k, 0), top, Palette.MUSHROOM_STEM, 3.0)
		draw_circle(top, 5.0 if k == 0 else 4.0, Palette.MUSHROOM_CAP if wet else Palette.MUSHROOM_CAP.darkened(0.4))
		if wet:
			draw_circle(top, 9.0, Color(Palette.BG_GLOW, 0.12))
	for c in sp.caps:
		var cx: float = (c.x + 0.5) * T
		draw_line(Vector2(cx, c.y * T + 8), Vector2(cx - sp.dir * 3, c.y * T + 22), Palette.MUSHROOM_STEM, 3.0)

func _draw_pod(p: Dictionary) -> void:
	var at := level.cell_center(p.cell)
	match String(p.state):
		"gone":
			draw_circle(at + Vector2(0, 6), 3.0, Palette.SPORE.darkened(0.5))
			return
	var k := spores.swell_k(p.id)
	var breathe := 1.0 + 0.06 * sin(_time * 2.5 + p.cell.x)
	var s := breathe * (1.0 + 0.7 * k)
	var col := Palette.SPORE.lerp(Palette.SPORE_HOT, k)
	var shake := Vector2(sin(_time * 60.0), cos(_time * 50.0)) * 2.0 * k
	if ObjectArt.has("spores"):
		var hot := Color.WHITE.lerp(Color(1.5, 0.9, 0.7), k)
		ObjectArt.draw(self, "spores", at + shake, 0.0, false, hot, s)
		draw_circle(at + shake, 12.0 * s, Color(col, 0.10))
		return
	for o in [Vector2(-6, 2), Vector2(6, 3), Vector2(0, -5), Vector2(-3, 8), Vector2(5, -1)]:
		draw_circle(at + o * s + shake, 5.0 * s, col.darkened(0.25))
		draw_circle(at + o * s + shake + Vector2(-1, -1), 3.5 * s, col)
	draw_circle(at + shake, 12.0 * s, Color(col, 0.12))

## Шнур: верёвочка по низу клеток (по стене — по середине), огонёк на горящих.
func _draw_fuse() -> void:
	for c in fuse.cells:
		var st: String = fuse.cells[c].state
		var col := Palette.FUSE_BURNT if st == "burnt" else Palette.FUSE
		var a := _fuse_anchor(c)
		var linked := false
		for n in FuseLogic.NEIGHBOURS:
			var nc: Vector2i = c + n
			if fuse.cells.has(nc):
				linked = true
				if n == Vector2i.RIGHT or n == Vector2i.DOWN:
					draw_line(a, _fuse_anchor(nc), col, 3.0)
		if not linked:
			draw_line(a + Vector2(-8, 0), a + Vector2(8, 0), col, 3.0)
		if st == "burning":
			var fl := 0.6 + 0.4 * sin(_time * 40.0 + c.x)
			draw_circle(a, 6.0 * fl, Color(Palette.SPARK, 0.5))
			draw_circle(a, 3.0, Palette.SPARK)

func _fuse_anchor(c: Vector2i) -> Vector2:
	var below := level.is_solid(c + Vector2i.DOWN) or fuse.cells.has(c + Vector2i.LEFT) or fuse.cells.has(c + Vector2i.RIGHT)
	return Vector2((c.x + 0.5) * T, (c.y + 1) * T - 4.0) if below else level.cell_center(c)

func _draw_plunger(p: Dictionary) -> void:
	var b := Vector2((p.cell.x + 0.5) * T, (p.cell.y + 1) * T)
	if p.pressed and ObjectArt.draw(self, "plunger_down", b):
		return
	if ObjectArt.has("plunger"):
		# Нажали, а своей картинки нет — ручка «уходит вниз»: картинка чуть сплющивается.
		ObjectArt.draw_scaled(self, "plunger", b, Vector2(1.0, 0.8 if p.pressed else 1.0))
		return
	draw_rect(Rect2(b + Vector2(-11, -14), Vector2(22, 14)).grow(1), Palette.OUTLINE)
	draw_rect(Rect2(b + Vector2(-11, -14), Vector2(22, 14)), Palette.PLUNGER)
	draw_rect(Rect2(b + Vector2(-11, -14), Vector2(22, 3)), Palette.PLUNGER.lightened(0.25))
	var hy := -18.0 if p.pressed else -30.0
	draw_rect(Rect2(b + Vector2(-2, hy), Vector2(4, -14 - hy)), Palette.LEVER)
	draw_rect(Rect2(b + Vector2(-9, hy - 3), Vector2(18, 4)), Palette.OUTLINE)

## Трясущийся потолок перед фронтом обвала: трещинки и тень.
func _draw_warn(col: int, f: Dictionary) -> void:
	var y: int = f.origin.y
	while y > f.origin.y - 8 and not level.is_solid(Vector2i(col, y)):
		y -= 1
	var o := Vector2(col * T + sin(_time * 50.0 + col) * 1.5, (y + 1) * T)
	draw_rect(Rect2(o + Vector2(0, -6), Vector2(T, 6)), Color(0, 0, 0, 0.35))
	draw_line(o + Vector2(6, -1), o + Vector2(14, -8), Palette.CRACK_LINE, 1.0)
	draw_line(o + Vector2(20, -1), o + Vector2(25, -10), Palette.CRACK_LINE, 1.0)
