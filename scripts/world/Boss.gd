## Этап 13 (docs/GDD.md, раздел 5 «Босс»). АДАПТЕР босса Крот-Прораба: связывает чистую
## логику scripts/logic/BossLogic.gd с игрой на Godot — передаёт ей героев, взрывы и удары
## киркой, исполняет её события (толчки, мораль, ямы в полу, падающие глыбы, победа) и
## рисует заглушки кодом. Правила — в BossLogic, числа — data/boss.json.
##
##   * — крот-прораб (ставить на пол арены). Арена — от стены до стены по ряду его ног:
##       слева обычно турникет (блок «M» высотой 1 клетка), справа — лента «t» перед выходом.
##   0 — глыба в потолке (ставить в клетку потолка над ареной), падает в фазе 3.
##   Капканы — заготовки «%» (scripts/world/Offices.gd ловит босса через catch_at).
## Победа — лента «t» исчезает, выход открыт.
class_name Boss
extends Node2D

signal phase_changed(phase: int)
signal boss_hit(how: String, hp: int)
signal defeated
## Камере: тряхнуть с силой amount.
signal shake_requested(amount: float)

const DATA := "res://data/boss.json"
const T := Palette.TILE

var level: LevelLoader
var heroes: Array = []
var party: Party
var explosions: ExplosionSystem
var supports: Supports
var offices: Offices
var morale: Morale
var budget: Budget
var gags: GagSystem

var enabled := true
var logic := BossLogic.new()
var acfg := {}
## Бумажки и камешки: {kind, pos, vel, life, rot}.
var bits: Array[Dictionary] = []
var _time := 0.0
var _flash := 0.0
var _sfx: SfxBank

func setup(lvl: LevelLoader, hero_list: Array, pty: Party, ex: ExplosionSystem, sup: Supports,
		off: Offices, mor: Morale, bud: Budget, gag: GagSystem) -> void:
	level = lvl
	heroes = hero_list
	party = pty
	explosions = ex
	supports = sup
	offices = off
	morale = mor
	budget = bud
	gags = gag
	z_index = 3
	var spawns: Array = level.markers.get("*", [])
	if spawns.is_empty():
		enabled = false
		return
	var d := DataFile.read(DATA)
	acfg = d.get("adapter", {})
	logic.configure(d.get("boss", {}))
	logic.cfg.tile = float(T)
	var cell: Vector2i = spawns[0]
	var lo := cell.x
	while lo > 0 and not level.is_solid(Vector2i(lo - 1, cell.y)):
		lo -= 1
	var hi := cell.x
	while hi < 1000 and not level.is_solid(Vector2i(hi + 1, cell.y)):
		hi += 1
	logic.setup(Vector2((cell.x + 0.5) * T, (cell.y + 1) * T), lo * T, (hi + 1) * T)
	for c in level.markers.get("0", []):
		logic.add_boulder(c)
	_sfx = SfxBank.new().setup(["boom", "thud", "whoosh", "clink", "crumble", "creak", "fanfare", "pop", "ding", "boing"], -5.0)
	add_child(_sfx)
	if explosions != null:
		explosions.exploded.connect(func(at, radius):
			if enabled:
				_run(logic.blast(at, radius)))
	for h in heroes:
		if h is Demolisher:
			h.pickaxe_hit.connect(func(_c, _hit): _on_pick(h))

func is_active() -> bool:
	return enabled and logic.state() != "wait"

# --- Мир для логики ------------------------------------------------------------------

func is_solid(c: Vector2i) -> bool:
	return level.is_solid(c)

func catch_boss(c: Vector2i) -> bool:
	return offices != null and offices.catch_at("boss", c)

func can_dig(c: Vector2i) -> bool:
	return level.block_type(c) == "dirt"

func is_held(c: Vector2i) -> bool:
	if supports == null:
		return false
	for p in supports.props:
		if supports.prop_zone(p).has(c):
			return true
	return false

func _hero_list() -> Array:
	var out: Array = []
	var act: Player = party.active_hero() if party != null else null
	for i in heroes.size():
		var h = heroes[i]
		if is_instance_valid(h) and not h.fired:
			out.append({"id": i, "pos": h.global_position, "vel": h.velocity, "active": h == act})
	return out

## Удар киркой Бахлана по застрявшему кроту.
func _on_pick(h: Miner) -> void:
	if not enabled:
		return
	_run(logic.hit(heroes.find(h), h.global_position + Vector2(0, -27), h.facing), h)

func _physics_process(delta: float) -> void:
	if not enabled or level == null:
		return
	_time += delta
	_flash = maxf(_flash - delta, 0.0)
	_run(logic.tick(delta, self, _hero_list()))
	_tick_bits(delta)

func _hero(i) -> Player:
	return heroes[int(i)]

func _run(events: Array, by: Node = null) -> void:
	var at: Vector2 = logic.boss.pos + Vector2(0, -30)
	for e in events:
		match String(e.type):
			"wake", "roar":
				if e.type == "roar":
					_sfx.play("boom", 0.5)
					shake_requested.emit(1.5)
					_gag("boss_roar", at, null)
			"form_throw":
				_sfx.play("whoosh", 1.6)
			"form_hit":
				var h := _hero(e.hero)
				h.knockback(Vector2(signf(h.global_position.x - at.x) * 120.0, -100.0))
				if morale != null:
					morale.damage(h, float(acfg.get("form_morale", 2)), "boss")
				_sfx.play("pop", 1.4)
				_gag("boss_form", h.global_position, h)
			"windup":
				_sfx.play("creak", 1.4)
			"charge":
				_sfx.play("whoosh", 0.7)
			"ram":
				var h := _hero(e.hero)
				h.knockback(Vector2(float(e.dir) * float(acfg.get("ram_push", 320.0)), -220.0))
				if morale != null:
					morale.damage(h, float(acfg.get("ram_morale", 8)), "boss")
				_sfx.play("thud", 0.8)
				_gag("boss_ram", h.global_position, h)
			"wall":
				_sfx.play("thud", 0.5)
				shake_requested.emit(2.0)
				_burst("dust", at + Vector2(float(logic.boss.dir) * 20.0, 0), 8)
				_gag("boss_wall", at, null)
			"caught":
				_sfx.play("clink", 0.6)
				shake_requested.emit(0.8)
			"escape":
				if offices != null:
					offices.traps.release("boss")
				_sfx.play("boing", 0.7)
			"hit":
				if offices != null:
					offices.traps.release("boss")
				_flash = 0.5
				_sfx.play("boom" if e.how != "pickaxe" else "clink", 0.9)
				shake_requested.emit(2.5)
				boss_hit.emit(String(e.how), int(e.hp))
				var actor: Node = by if by is Player else null
				_gag("boss_hit", at, actor)
			"clang":
				_sfx.play("clink", 1.6)
			"spill":
				_burst("paper", e.pos, int(e.count))
			"phase":
				phase_changed.emit(int(e.phase))
			"dig":
				_sfx.play("crumble", 0.8)
				_burst("dirt", logic.boss.pos, 10)
			"pit":
				for c in e.cells:
					level.remove_cell(c)
					_burst("dirt", level.cell_center(c), 3)
				_sfx.play("crumble", 0.6)
				shake_requested.emit(1.0)
			"emerge":
				_sfx.play("pop", 0.6)
				_burst("dirt", logic.boss.pos, 12)
			"stomp":
				_sfx.play("thud", 0.4)
				shake_requested.emit(1.2)
			"shake":
				_sfx.play("creak", 0.6)
			"held":
				_sfx.play("creak", 1.0)
			"fall":
				_sfx.play("whoosh", 0.5)
			"landed":
				var b: Dictionary = logic.boulders[int(e.boulder)]
				_sfx.play("crumble", 0.5)
				shake_requested.emit(2.0)
				_burst("rock", Vector2(b.x, b.y), 10)
			"crush":
				var h := _hero(e.hero)
				h.knockback(Vector2(signf(h.global_position.x - at.x) * 160.0, -160.0))
				if morale != null:
					morale.damage(h, float(acfg.get("crush_morale", 10)), "block")
				if gags != null:
					gags.fire("bonk", h.global_position, h, {"by": "block"})
			"defeated":
				_open_exit()
				if budget != null:
					budget.add_coins(int(acfg.get("reward_coins", 10)))
				_sfx.play("fanfare", 1.0)
				defeated.emit()
				_gag("boss_defeated", at, null)

## Победа: ограждающая лента «t» исчезает — выход открыт.
func _open_exit() -> void:
	for c in level.cells.keys():
		if level.cells[c] == "tape":
			level.remove_cell(c)
			_burst("paper", level.cell_center(c), 3)

func _gag(event: String, at: Vector2, actor: Node) -> void:
	if gags == null:
		return
	if actor == null or not (actor is Player):
		actor = gags.nearest_hero(at)
	gags.fire(event, at, actor)

func _burst(kind: String, at: Vector2, n: int) -> void:
	for i in n:
		bits.append({"kind": kind, "pos": at, "rot": randf() * TAU, "life": 2.5 if kind == "paper" else 0.9,
			"vel": Vector2(randf_range(-200, 200), randf_range(-320, -80))})

func _tick_bits(delta: float) -> void:
	for b in bits.duplicate():
		b.life -= delta
		var g := 260.0 if b.kind == "paper" else 900.0
		b.vel.y += g * delta
		if b.kind == "paper":
			b.vel.x = move_toward(b.vel.x, 0.0, 120.0 * delta)
		b.pos += b.vel * delta
		b.rot += delta * 6.0
		if b.life <= 0.0:
			bits.erase(b)

func _process(_delta: float) -> void:
	if enabled and (is_active() or not bits.is_empty() or not logic.boulders.is_empty()):
		queue_redraw()

# --- Рисунок (заглушки кодом) ----------------------------------------------------

func _draw() -> void:
	if not enabled:
		return
	for b in logic.boulders:
		_draw_boulder(b)
	for f in logic.forms:
		_draw_paper(f.pos, f.vel.x * 0.01, 1.0)
	_draw_boss()
	for b in bits:
		var a := clampf(b.life * 2.0, 0.0, 1.0)
		match String(b.kind):
			"paper":
				_draw_paper(b.pos, b.rot, a)
			"rock":
				draw_rect(Rect2(b.pos, Vector2(6, 5)), Color(Palette.BG_FAR_ROCK.lightened(0.2), a))
			_:
				draw_rect(Rect2(b.pos, Vector2(4, 4)), Color(Palette.DUST, a))

func _draw_paper(p: Vector2, rot: float, a: float) -> void:
	draw_set_transform(p, rot)
	draw_rect(Rect2(-5, -4, 10, 8), Color(Palette.WHITE, a))
	draw_line(Vector2(-3, -1), Vector2(3, -1), Color(Palette.OUTLINE, a * 0.6), 1.0)
	draw_line(Vector2(-3, 2), Vector2(2, 2), Color(Palette.OUTLINE, a * 0.6), 1.0)
	draw_set_transform(Vector2.ZERO, 0.0)

func _draw_boulder(b: Dictionary) -> void:
	var hw: float = logic.cfg.boulder_half
	var top := Vector2(b.x, b.top)
	match String(b.state):
		"idle", "landed":
			# Трещина в потолке: где висит (или нарастает) глыба.
			draw_arc(top + Vector2(0, -6), hw * 0.8, 0.2, PI - 0.2, 8, Palette.OUTLINE, 2.0)
			if b.state == "idle":
				_rock(top + Vector2(0, -hw * 0.5), hw * 0.8, Palette.STONE)
		"shake", "held", "fall":
			var j := sin(_time * 60.0) * 2.0 if b.state == "shake" else 0.0
			var y: float = b.y if b.state == "fall" else b.top + hw * 0.3
			_rock(Vector2(b.x + j, y - hw), hw, Palette.STONE.lightened(0.05))
	if b.state == "landed" and b.t < 1.2:
		_rock(Vector2(b.x, b.y - hw * 0.6), hw * 0.9, Palette.STONE.darkened(0.1))

func _rock(c: Vector2, r: float, col: Color) -> void:
	var sz := ObjectArt.size_of("boulder")
	if sz != Vector2.ZERO:
		var k := r * 2.0 / maxf(sz.x, 1.0)
		ObjectArt.draw(self, "boulder", c, 0.0, false, Color.WHITE.lerp(col, 0.0), k)
		return
	var pts := PackedVector2Array()
	for k in 8:
		var a := TAU * k / 8.0
		pts.append(c + Vector2(cos(a), sin(a) * 0.8) * r * (0.85 + 0.15 * ((k * 7) % 3)))
	draw_colored_polygon(pts, Palette.OUTLINE)
	var inner := PackedVector2Array()
	for p in pts:
		inner.append(c + (p - c) * 0.88)
	draw_colored_polygon(inner, col)

## Крот-прораб: бурое тело, каска, нос, планшет с бланком; жизни — каски над головой.
func _draw_boss() -> void:
	var st := logic.state()
	var p: Vector2 = logic.boss.pos
	if st == "wait":
		_draw_body(p, 1.0, false)
		return
	if st == "tunnel":
		# Под землёй: бугорок бежит по полу.
		var hump := PackedVector2Array([p + Vector2(-20, 0), p + Vector2(-10, -8), p + Vector2(10, -8), p + Vector2(20, 0)])
		draw_colored_polygon(hump, Palette.DIRT)
		return
	var sink := 0.0
	if ObjectArt.has("boss_dig"):
		pass   # нырок в ямку нарисован в самой анимации
	elif st == "dig":
		sink = clampf(logic.boss.t / float(logic.cfg.dig), 0.0, 1.0)
	elif st == "emerge":
		sink = 1.0 - clampf(logic.boss.t / float(logic.cfg.emerge), 0.0, 1.0)
	var shake := sin(_time * 40.0) * 2.0 if st == "windup" else 0.0
	_draw_body(p + Vector2(shake, sink * 44.0), 1.0, st == "dizzy" or st == "trapped")
	# Жизни.
	var head_y := -78.0
	if ObjectArt.has("boss_idle"):
		head_y = -ObjectArt.size_of("boss_idle").y - 6.0
	for i in int(logic.cfg.hp):
		var hp_col := Palette.BOSS_HELMET if i < int(logic.boss.hp) else Palette.BG_MID
		draw_rect(Rect2(p + Vector2(-16 + i * 12, head_y), Vector2(9, 5)), hp_col)
	if st == "dizzy" or st == "trapped":
		for k in 3:
			var a := _time * 5.0 + k * TAU / 3.0
			draw_circle(p + Vector2(cos(a) * 14.0, -64 + sin(a) * 4.0), 2.5, Palette.GOLD)
	if st == "defeated":
		# Белый флаг.
		draw_line(p + Vector2(18, -20), p + Vector2(18, -70), Palette.OUTLINE, 2.0)
		draw_rect(Rect2(p + Vector2(19, -70), Vector2(18, 12)), Palette.WHITE)

func _draw_body(p: Vector2, s: float, dazed: bool) -> void:
	var dir := float(logic.boss.dir)
	if ObjectArt.has("boss_idle"):
		_draw_body_art(p, dir, dazed)
		return
	var col := Palette.WHITE if _flash > 0.0 and fmod(_time, 0.1) < 0.05 else Palette.BOSS_FUR
	var body := PackedVector2Array()
	for k in 16:
		var a := TAU * k / 16.0
		body.append(p + Vector2(cos(a) * 24.0, -24.0 + sin(a) * 24.0) * s)
	draw_colored_polygon(body, Palette.OUTLINE)
	var inner := PackedVector2Array()
	for q in body:
		inner.append(p + Vector2(0, -24) + (q - p - Vector2(0, -24)) * 0.9)
	draw_colored_polygon(inner, col)
	# Нос и глаза (у оглушённого — крестики).
	draw_circle(p + Vector2(dir * 24.0, -26.0), 5.0, Palette.BOSS_NOSE)
	var eye := p + Vector2(dir * 12.0, -34.0)
	if dazed:
		draw_line(eye + Vector2(-3, -3), eye + Vector2(3, 3), Palette.OUTLINE, 2.0)
		draw_line(eye + Vector2(-3, 3), eye + Vector2(3, -3), Palette.OUTLINE, 2.0)
	else:
		draw_circle(eye, 2.5, Palette.OUTLINE)
	# Каска прораба.
	draw_rect(Rect2(p + Vector2(-20, -54), Vector2(40, 10)), Palette.BOSS_HELMET)
	draw_rect(Rect2(p + Vector2(-24, -46), Vector2(48, 3)), Palette.BOSS_HELMET.darkened(0.2))
	# Планшет с бланком.
	var cb := p + Vector2(-dir * 18.0 - 7.0, -30.0)
	draw_rect(Rect2(cb, Vector2(14, 18)), Palette.BOSS_CLIPBOARD)
	draw_rect(Rect2(cb + Vector2(2, 3), Vector2(10, 13)), Palette.WHITE)

## Арт PixelLab: анимация по состоянию боя. Вспышка от удара — белым.
func _draw_body_art(p: Vector2, dir: float, dazed: bool) -> void:
	var st := logic.state()
	var anim := "boss_idle"
	var once := false
	match st:
		"prowl", "walk", "intro":
			anim = "boss_walk"
		"charge", "escape":
			anim = "boss_charge"
		"windup":
			anim = "boss_windup"
		"dizzy", "trapped":
			anim = "boss_dizzy"
		"hurt":
			anim = "boss_hurt"
			once = true
		"dig", "emerge":
			anim = "boss_dig"
			once = true
		"stomp":
			anim = "boss_stomp"
			once = true
	if dazed and ObjectArt.has("boss_dizzy"):
		anim = "boss_dizzy"
	if not ObjectArt.has(anim):
		anim = "boss_idle"
	var t: float = float(logic.boss.t) if once else _time
	if st == "emerge":
		# Вылезает: нырок задом наперёд.
		t = (1.0 - clampf(float(logic.boss.t) / float(logic.cfg.emerge), 0.0, 1.0)) * ObjectArt.duration(anim) * 0.999
	var mod := Color(3, 3, 3) if _flash > 0.0 and fmod(_time, 0.1) < 0.05 else Color.WHITE
	ObjectArt.draw_anim(self, anim, t, p, 0.0, dir < 0.0, mod)
