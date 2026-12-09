## Аварийные ящики снабжения «R» (docs/GDD.md, раздел 4, «Защита от блокировки»).
## Ящик стоит у старта комнаты (и позже — у каждого чекпоинта). Если у команды
## не хватает материалов до минимума комнаты (required_budget), герою достаточно
## подойти к ящику: крышка отлетает, из ящика вылетают недостающие шашки, дерево
## и камень, и запас пополняется ДО минимума (не выше). Бесплатно, без штрафа:
## ящик нужен, чтобы из комнаты всегда можно было выйти, даже потратив всё.
## Если всего хватает, ящик только сонно покачивается.
## Пол под ящиком не ломается (LevelLoader.protected), так что ящик не пропадёт.
class_name SupplyCrates
extends Node2D

signal refilled(crate_index: int, added: Dictionary)

## Подойти ближе этого (по горизонтали, в пикселях) — и ящик сработает.
const USE_DIST_X := 40.0
const USE_DIST_Y := 40.0
## После выдачи ящик «перезаряжается» столько секунд (анимация).
const COOLDOWN := 1.2

var level: LevelLoader
var stock: Stock
var budget: Budget
var heroes: Array = []
## Минимум комнаты: {"dynamite": n, "wood": n, "stone": n}.
var minimum := {}
## Этап 8б: если задано, минимум пересчитывается каждый кадр (Main.effective_minimum:
## ресурсы, которые комната велит добыть самим, ящик выдаёт, только когда
## их в комнате уже не осталось).
var minimum_fn: Callable
## Ящики: {cell, pos (низ, середина), anim, flying: [{kind, p, v}]}.
var crates: Array[Dictionary] = []
var _time := 0.0
var _sfx: SfxBank

func setup(lvl: LevelLoader, st: Stock, bud: Budget, hero_list: Array, min_budget: Dictionary) -> void:
	level = lvl
	stock = st
	budget = bud
	heroes = hero_list
	minimum = min_budget
	z_index = 2
	for cell in level.markers.get("R", []):
		crates.append({"cell": cell, "pos": Vector2((cell.x + 0.5) * Palette.TILE, (cell.y + 1) * Palette.TILE),
			"anim": 0.0, "flying": []})
	_sfx = SfxBank.new().setup(["pickup"], -6.0)
	add_child(_sfx)
	var boing := AudioStreamPlayer.new()
	boing.name = "Boing"
	boing.stream = Synth.boing()
	boing.volume_db = -8.0
	boing.bus = &"Sfx"
	add_child(boing)

## Ближайший ящик к точке (индекс) или -1.
func crate_near(p: Vector2) -> int:
	for i in crates.size():
		var d: Vector2 = p - crates[i].pos
		if absf(d.x) <= USE_DIST_X and absf(d.y) <= USE_DIST_Y:
			return i
	return -1

## Открыть ящик i: пополнить запас до минимума. Возвращает, что добавлено.
func use_crate(i: int) -> Dictionary:
	var c: Dictionary = crates[i]
	if c.anim > 0.0 or stock == null or not stock.below(minimum):
		return {}
	var added := stock.top_up(minimum)
	c.anim = COOLDOWN
	for kind in added:
		for n in mini(int(added[kind]), 6):
			c.flying.append({"kind": kind, "p": c.pos + Vector2(0, -20),
				"v": Vector2(randf_range(-90, 90), randf_range(-330, -230)), "t": 0.0})
	if budget != null:
		budget.crate_uses += 1
	get_node("Boing").play()
	_sfx.play("pickup", 0.8)
	refilled.emit(i, added)
	return added

func _physics_process(delta: float) -> void:
	_time += delta
	if minimum_fn.is_valid():
		minimum = minimum_fn.call()
	for i in crates.size():
		var c: Dictionary = crates[i]
		c.anim = maxf(c.anim - delta, 0.0)
		for f in c.flying.duplicate():
			f.t += delta
			f.v.y += 900.0 * delta
			f.p += f.v * delta
			if f.t > 0.9:
				c.flying.erase(f)
		if c.anim <= 0.0:
			for h in heroes:
				if is_instance_valid(h) and crate_near(h.global_position) == i:
					use_crate(i)
					break
	queue_redraw()

func _draw() -> void:
	for c in crates:
		_draw_crate(c)

## Арт PixelLab: ящик без крышки + крышка отдельно (улетает, кувыркаясь).
func _draw_crate_art(c: Dictionary, foot: Vector2, k: float, needs: bool) -> void:
	ObjectArt.draw(self, "supply_crate", foot)
	var top := foot + Vector2(0, -ObjectArt.size_of("supply_crate").y)
	var lid_rot := 0.0
	var lid := top
	if k > 0.0:
		var t := 1.0 - k
		lid += Vector2(14.0 * t, -60.0 * sin(t * PI))
		lid_rot = t * TAU
	ObjectArt.draw(self, "supply_crate_lid", lid + Vector2(0, 2), lid_rot)
	if not needs and k <= 0.0:
		var zp := foot + Vector2(10, -32 - fmod(_time * 8.0, 10.0))
		draw_string(ThemeDB.fallback_font, zp, "z", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(Palette.WHITE, 0.6))
	for f in c.flying:
		ResourceDrops.draw_icon(self, f.kind, f.p, 0.8)

func _draw_crate(c: Dictionary) -> void:
	var base: Vector2 = c.pos
	var k: float = c.anim / COOLDOWN          # 1 → только что открыли, 0 → спокоен
	var needs := stock != null and stock.below(minimum)
	# Спокойный ящик сонно покачивается; если чего-то не хватает — подпрыгивает, зовёт.
	var hop := 0.0
	if k > 0.0:
		hop = -sin(k * PI) * 6.0
	elif needs:
		hop = -absf(sin(_time * 5.0)) * 3.0
	var body := Rect2(base + Vector2(-13, -22 + hop), Vector2(26, 22))
	if ObjectArt.has("supply_crate"):
		_draw_crate_art(c, base + Vector2(0, hop), k, needs)
		return
	draw_rect(body.grow(1), Palette.OUTLINE)
	draw_rect(body, Palette.CRATE)
	draw_rect(Rect2(body.position + Vector2(0, 15), Vector2(26, 7)), Palette.CRATE_DARK)
	# Белый крест — «аптечка» для бюджета.
	var mid := body.get_center()
	draw_rect(Rect2(mid + Vector2(-2, -6), Vector2(4, 12)), Palette.WHITE)
	draw_rect(Rect2(mid + Vector2(-6, -2), Vector2(12, 4)), Palette.WHITE)
	# Крышка: при открытии улетает вверх и кувыркается.
	var lid_pos := body.position + Vector2(-2, -4)
	var lid_rot := 0.0
	if k > 0.0:
		var t := 1.0 - k
		lid_pos += Vector2(14.0 * t, -60.0 * sin(t * PI))
		lid_rot = t * TAU
	draw_set_transform(lid_pos + Vector2(15, 2), lid_rot)
	draw_rect(Rect2(Vector2(-15, -2), Vector2(30, 5)).grow(1), Palette.OUTLINE)
	draw_rect(Rect2(Vector2(-15, -2), Vector2(30, 5)), Palette.CRATE.lightened(0.15))
	draw_set_transform(Vector2.ZERO)
	# Пока всего хватает — над ящиком «z».
	if not needs and k <= 0.0:
		var zp := base + Vector2(10, -32 - fmod(_time * 8.0, 10.0))
		draw_string(ThemeDB.fallback_font, zp, "z", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(Palette.WHITE, 0.6))
	for f in c.flying:
		ResourceDrops.draw_icon(self, f.kind, f.p, 0.8)
