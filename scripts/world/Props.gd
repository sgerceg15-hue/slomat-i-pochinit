## Этап 6в. Предметы-реакции (docs/GDD.md, разделы 7B, 7J2): у каждого предмета
## есть хотя бы одна реакция на удар, взрыв или касание героя. Предметы не мешают
## ходить и не держат блоки: это «жители» комнаты. Рисуются кодом (заглушки).
## Символы в уровне:
##   L — лампа на проводе (качается, мигает, лопается; паучок-электрик чинит);
##   T — табличка «осторожно, падает» (падает на того, кто встал под ней);
##   p — плакат «человечек на вершине» (вершина крошится от взрыва);
##   h — лишняя каска на полу (подобрал — надел поверх своей);
##   c — кактус в горшке (колется, от взрыва летит и приземляется стоя);
##   b — летучая мышь (спит под потолком, просыпается от шума);
##   m — норка крота в полу (крот выглядывает в тишине, прячется от шума).
## Этап 10, знаки-пиктограммы (GDD, раздел 7B), тоже без слов:
##   n — «не взрывать» над бочкой: бочка зашипела — знак дёргается и падает
##       на голову ближайшему герою;
##   e — «выход» со стрелкой на столбике: стрелка показывает на стену (или куда
##       велит свойство dir в Tiled). Стену сломали — стрелка разворачивается
##       и знак обиженно уходит на ножках за кадр;
##   k — «перекур» с кружкой: рядом сидят два гнома-статиста с кружками, от
##       грохота разбегаются и потом возвращаются, в тишине чокаются;
##   v — рычаг «не вскрывать»: ударь по нему киркой — рычаг застревает, герой
##       дёргает, рычаг отрывается, и открывается дверь тайника «O» (Secrets);
##   u — плакат «охрана труда» с крепью в каске: поставили крепь рядом — каска
##       спрыгивает с плаката на крепь (на плакате вырастает новая);
##   z — спящий крот на подушке (гэг тайника): тронешь — ворчит и переворачивается.
## Этап 14 (GDD 7K-17):
##   y — кофемашина: подошёл — наливает кружку (пар, сердечко); взрыв рядом —
##       бьёт кофейным фонтаном, потом 10 с «на ремонте» (табличка-гаечный ключ).
## Какие реакции когда играть, решает GagSystem по data/gags.json: этот файл
## только умеет их показывать (react) и сообщает о касаниях героев (touched).
class_name Props
extends Node2D

## Герой коснулся предмета (подошёл вплотную) или встал под табличкой («under»),
## или предмет ударил героя по голове («bonk»).
signal touched(event: String, item: Dictionary, hero: Player)
## Этап 10: рычаг «не вскрывать» оторвался — пора открыть тайник (Secrets.open_door).
signal lever_pulled(item: Dictionary)

## Символ уровня → вид предмета.
const SYMBOLS := {"L": "lamp", "T": "sign", "p": "poster", "h": "helmet", "c": "cactus", "b": "bat", "m": "mole",
	"n": "noblast", "e": "exitsign", "k": "smoke", "v": "lever", "u": "safety", "z": "sleeper",
	"y": "coffee"}
const HANGING := ["lamp", "sign", "bat", "noblast"]
const STANDING := ["helmet", "cactus", "sleeper", "coffee"]
## Кофемашина «на ремонте» после фонтана столько секунд.
const COFFEE_REPAIR := 10.0
## Что умеет каждый вид (проверяется и в GagSystem.validate).
const REACTIONS := {
	"lamp": ["swing", "flicker", "pop", "spider"],
	"sign": ["fall", "swing"],
	"poster": ["crumble", "tilt"],
	"helmet": ["bounce", "vanish"],
	"cactus": ["wobble", "fly", "bloom"],
	"bat": ["wake"],
	"mole": ["peek", "hide", "faint"],
	"noblast": ["twitch", "fall"],
	"exitsign": ["sulk", "wiggle"],
	"smoke": ["scatter", "clink"],
	"lever": ["pull", "jiggle"],
	"safety": ["gift"],
	"sleeper": ["grumble", "snore"],
	"coffee": ["brew", "fountain"],
}
## Знак «выход» ищет стену, на которую показывает, не дальше стольких клеток.
const EXIT_WALL_REACH := 6
## Гномы «перекура» возвращаются через столько секунд.
const GNOMES_BACK := 6.0
const TOUCH_DIST := Vector2(16, 40)

var level: LevelLoader
var heroes: Array = []
## Этап 10: крепи (для касок с плаката «охрана труда»); ставит Main.
var supports: Supports
## Каски на крепях: [{cell (низ крепи), pos}].
var hats: Array = []
## Предметы: {kind, cell, pos, state, t, ang, angv, v, anchor, near (кого касается)}.
var items: Array[Dictionary] = []
var _rev := -1
var _time := 0.0
var _shards: Array = []
var _sfx: SfxBank

func setup(lvl: LevelLoader, hero_list: Array) -> void:
	level = lvl
	heroes = hero_list
	z_index = 1
	_sfx = SfxBank.new().setup(["pop", "ding", "squeak", "slide", "thud", "creak", "boing"], -9.0)
	add_child(_sfx)
	items.clear()
	for sym in SYMBOLS:
		for cell in level.markers.get(sym, []):
			add_item(SYMBOLS[sym], cell)
	_rev = level.revision
	# Этап 10: рычаг «не вскрывать» дёргают киркой.
	for h in heroes:
		if h is Miner:
			h.pickaxe_hit.connect(func(_c, _hit): _on_swing(h))

## Поставить предмет в клетку (так же делает загрузчик уровня).
func add_item(kind: String, cell: Vector2i) -> Dictionary:
	var it := {"kind": kind, "cell": cell, "state": "idle", "t": 0.0, "ang": 0.0, "angv": 0.0,
		"v": Vector2.ZERO, "near": {}, "busy": 0.0}
	var T := float(Palette.TILE)
	match kind:
		"lamp", "sign", "bat":
			it.anchor = _find_solid(cell, -1)
			it.pos = Vector2((cell.x + 0.5) * T, cell.y * T + (6.0 if kind == "bat" else 12.0))
		"helmet", "cactus":
			it.anchor = _find_solid(cell, 1)
			it.pos = Vector2((cell.x + 0.5) * T, (cell.y + 1) * T)
		"mole":
			it.anchor = cell + Vector2i(0, 1)
			it.pos = Vector2((cell.x + 0.5) * T, (cell.y + 1) * T)
			it.state = "hidden"
		_:
			it.anchor = null
			it.pos = level.cell_center(cell)
	match kind:
		"noblast":
			it.anchor = _find_solid(cell, -1)
			it.pos = Vector2((cell.x + 0.5) * T, cell.y * T + 12.0)
		"exitsign", "smoke", "lever":
			it.anchor = _find_solid(cell, 1)
			it.pos = Vector2((cell.x + 0.5) * T, (cell.y + 1) * T)
		"sleeper", "coffee":
			it.anchor = cell + Vector2i(0, 1)
			it.pos = Vector2((cell.x + 0.5) * T, (cell.y + 1) * T)
	if kind == "lamp":
		it.state = "on"
	elif kind == "sign" or kind == "noblast":
		it.state = "hang"
	elif kind == "exitsign":
		_setup_exit_sign(it)
	elif kind == "smoke":
		it.state = "sit"
	elif kind == "safety":
		it.state = "full"
	elif kind == "sleeper":
		it.state = "sleep"
	elif kind == "bat":
		it.state = "sleep"
	items.append(it)
	return it

func _find_solid(cell: Vector2i, dir: int) -> Variant:
	for i in range(1, 12):
		var c := cell + Vector2i(0, dir * i)
		if level.is_solid(c):
			return c
	return null

## Предметы вида kind (или любые, если kind пустой) ближе r к точке.
func in_radius(kind: String, at: Vector2, r: float) -> Array:
	var out: Array = []
	for it in items:
		if (kind == "" or it.kind == kind) and it.state != "gone" and it.pos.distance_to(at) <= r:
			out.append(it)
	return out

func can_react(it: Dictionary, action: String) -> bool:
	if not REACTIONS.get(it.kind, []).has(action):
		return false
	match it.kind:
		"lamp":
			return it.state == "on" or (action == "swing" and it.state != "falling")
		"sign":
			return it.state == "hang"
		"poster":
			return action == "tilt" or it.state != "crumbled"
		"helmet", "cactus":
			return it.state == "idle" or it.state == "bloom"
		"bat":
			return it.state == "sleep"
		"mole":
			if action == "peek" or action == "faint":
				return it.state == "hidden"
			return it.state == "up"
		"noblast":
			return it.state == "hang"
		"exitsign":
			return it.state == "point"
		"smoke":
			return it.state == "sit"
		"lever":
			return it.state == "idle"
		"safety":
			return it.state == "full"
		"sleeper":
			return it.state == "sleep"
		"coffee":
			return it.state == "idle"
	return true

## Показать реакцию предмета. dir — откуда пришёл толчок (-1 слева, 1 справа),
## at — где случилось событие (для каски с плаката — где поставили крепь).
func react(it: Dictionary, action: String, dir: float = 0.0, at: Vector2 = Vector2.INF) -> bool:
	if not can_react(it, action):
		return false
	match action:
		"twitch":
			it.angv += (dir if dir != 0.0 else 1.0) * 9.0
			it.hop = 0.25
			_sfx.play("creak", 1.4)
		"sulk":
			it.state = "sulk"
			it.t = 0.0
			_sfx.play("squeak", 0.8)
		"wiggle", "jiggle":
			it.angv += (1.0 if randf() < 0.5 else -1.0) * 5.0
		"scatter":
			it.state = "scatter"
			it.t = 0.0
			_sfx.play("squeak", 1.5)
		"clink":
			it.clink = 0.0
			_sfx.play("ding", 1.6)
		"pull":
			it.state = "stuck"
			it.t = 0.0
			_sfx.play("creak", 0.8)
		"gift":
			return _gift_helmet(it, at)
		"grumble":
			it.state = "grumble"
			it.t = 0.0
			_sfx.play("squeak", 0.6)
		"snore":
			it.snore = 0.0
		"swing", "wobble":
			it.angv += (dir if dir != 0.0 else (1.0 if randf() < 0.5 else -1.0)) * 4.5
		"tilt":
			it.ang = clampf(it.ang + (dir if dir != 0.0 else 1.0) * 0.18, -0.4, 0.4)
		"flicker":
			it.state = "flicker"
			it.t = 0.0
		"pop":
			it.state = "broken"
			it.t = 0.0
			_spawn_shards(it.pos + Vector2(0, 4), Palette.LAMP_GLOW)
			_sfx.play("pop")
		"spider":
			it.state = "spider"
			it.t = 0.0
		"fall":
			it.state = "falling"
			it.v = Vector2(0, 120)
			if it.kind == "noblast" and not is_instance_valid(it.get("target")):
				it.target = _nearest_hero(it.pos, 260.0)
			_sfx.play("slide")
		"crumble":
			it.state = "crumbled"
			_spawn_shards(it.pos + Vector2(0, -8), Palette.STONE)
		"bounce":
			it.state = "bounce"
			it.v = Vector2(dir * 60.0, -260.0)
			_sfx.play("ding", 1.3)
		"vanish":
			it.state = "gone"
		"fly":
			it.state = "flying"
			it.v = Vector2(dir * 120.0 + randf_range(-40, 40), -380.0)
			it.angv = dir * 12.0
		"bloom":
			it.state = "bloom"
			it.t = 0.0
		"wake":
			it.state = "flying"
			it.t = 0.0
			it.home = it.pos
			_sfx.play("squeak")
		"peek", "faint":
			it.state = "up"
			it.t = 0.0
			it.faint = action == "faint"
			if action == "faint":
				_sfx.play("squeak", 0.7)
		"hide":
			it.state = "hidden"
			_sfx.play("squeak", 1.4)
		"brew":
			it.state = "brew"
			it.t = 0.0
			_sfx.play("pop", 1.2)
		"fountain":
			it.state = "fountain"
			it.t = 0.0
			_sfx.play("boing", 0.6)
	return true

func _physics_process(delta: float) -> void:
	_time += delta
	if level == null:
		return
	if level.revision != _rev:
		_rev = level.revision
		_check_anchors()
	for it in items:
		_tick(it, delta)
	_check_touch()
	_check_hats()
	_tick_shards(delta)
	queue_redraw()

# Опору (потолок над лампой, пол под кактусом) выбили — предмет падает.
func _check_anchors() -> void:
	for it in items:
		# Знак «выход»: стену, на которую он показывал, сломали — он обижается.
		if it.kind == "exitsign" and it.state == "point" and it.get("wall") != null and not level.is_solid(it.wall):
			it.wall = null
			touched.emit("wall_gone", it, _nearest_hero(it.pos, 1.0e9))
		if it.state == "gone" or it.anchor == null or level.is_solid(it.anchor):
			continue
		match it.kind:
			"lamp", "sign", "helmet", "cactus", "noblast", "coffee":
				if it.state != "falling" and it.state != "down":
					it.state = "falling"
					it.v = Vector2.ZERO
			"bat":
				if it.state == "sleep":
					react(it, "wake")
				it.anchor = null
			"mole":
				it.state = "gone"
				_sfx.play("squeak", 1.6)

func _tick(it: Dictionary, delta: float) -> void:
	it.t += delta
	if it.has("hop"):
		it.hop = maxf(float(it.hop) - delta, 0.0)
	if it.has("clink"):
		it.clink += delta
	if it.has("snore"):
		it.snore += delta
	if it.has("fly"):
		_tick_fly(it, delta)
	# Качание: затухающая пружинка.
	if it.kind != "poster":
		it.angv += -it.ang * 40.0 * delta
		it.angv *= pow(0.25, delta)
		it.ang += it.angv * delta
	if it.kind == "coffee":
		_tick_coffee(it, delta)
		return
	match it.state:
		"flicker":
			if it.t > 0.9:
				it.state = "on"
		"broken":
			if it.t > 6.0:   # спускается паучок-электрик и вкручивает лампочку
				it.state = "spider"
				it.t = 0.0
		"spider":
			if it.t > 2.6:
				it.state = "on"
		"falling":
			_fall(it, delta)
		"bounce":
			it.v.y += 900.0 * delta
			it.pos += it.v * delta
			if it.v.y > 0.0 and level.is_solid(level.world_to_cell(it.pos + Vector2(0, 1))):
				it.pos.y = floorf(it.pos.y / Palette.TILE) * Palette.TILE
				it.state = "idle"
		"flying":
			if it.kind == "bat":
				# Восьмёрка под потолком, потом обратно спать (или улетает, если потолка нет).
				var h: Vector2 = it.home
				it.pos = h + Vector2(sin(it.t * 3.0) * 70.0, sin(it.t * 6.0) * 18.0 + 20.0 * sin(minf(it.t / 2.6, 1.0) * PI))
				if it.t > 2.6:
					if it.anchor == null:
						it.state = "gone"
					else:
						it.pos = h
						it.state = "sleep"
			else:
				it.v.y += 900.0 * delta
				it.pos += it.v * delta
				if it.v.y > 0.0 and level.is_solid(level.world_to_cell(it.pos + Vector2(0, 1))):
					it.pos.y = floorf(it.pos.y / Palette.TILE) * Palette.TILE
					it.ang = 0.0
					it.angv = 6.0   # приземлился стоя и покачивается
					it.state = "idle"
					it.anchor = level.world_to_cell(it.pos + Vector2(0, 1))
					_sfx.play("thud", 1.3)
				elif it.pos.y > level.pixel_rect().end.y + 64.0:
					it.state = "gone"
		"bloom":
			if it.t > 5.0:
				it.state = "idle"
		"up":
			if it.t > (1.6 if not it.get("faint", false) else 1.4):
				it.state = "hidden"
		"sulk":
			# Стрелка разворачивается (0,6 с), знак вздыхает и уходит в другую сторону.
			if it.t > 0.9:
				it.dir = -it.dir
				it.state = "leaving"
				it.t = 0.0
		"leaving":
			it.pos.x += it.dir * 70.0 * delta
			if it.t > 5.0 or it.pos.x < -40.0 or it.pos.x > level.pixel_rect().end.x + 40.0:
				it.state = "gone"
		"scatter":
			if it.t > GNOMES_BACK:
				it.state = "back"
				it.t = 0.0
		"back":
			if it.t > 1.5:
				it.state = "sit"
		"stuck":
			# Рычаг застрял: дёргается всё сильнее и отрывается.
			it.ang = sin(it.t * 30.0) * 0.25 * minf(it.t, 1.0)
			if it.t > 1.2:
				it.state = "off"
				it.ang = 0.0
				_spawn_shards(it.pos + Vector2(0, -20), Palette.LEVER)
				_sfx.play("pop", 0.7)
				lever_pulled.emit(it)
		"grumble":
			if it.t > 1.6:
				it.state = "sleep"
		"empty":
			if it.t > 4.0:
				it.state = "full"

func _fall(it: Dictionary, delta: float) -> void:
	it.v.y = minf(it.v.y + 900.0 * delta, 600.0)
	it.pos += it.v * delta
	it.ang += it.v.x * delta * 0.02
	# Табличка бьёт по голове того, кто под ней (один раз), и отскакивает вбок.
	# Как в мультфильме, она «догоняет» того, кто под неё встал.
	var target = it.get("target")
	var falls_on_heads: bool = it.kind == "sign" or it.kind == "noblast"
	if falls_on_heads and not it.get("bonked", false) and is_instance_valid(target):
		it.pos.x = move_toward(it.pos.x, target.global_position.x, 420.0 * delta)
	if falls_on_heads and not it.get("bonked", false):
		for h in heroes:
			if is_instance_valid(h) and absf(h.global_position.x - it.pos.x) < 16.0 \
					and it.pos.y > h.global_position.y - 64.0 and it.pos.y < h.global_position.y - 20.0:
				it.bonked = true
				it.v = Vector2(signf(it.pos.x - h.global_position.x + 0.01) * 90.0, -150.0)
				_sfx.play("ding", 0.8)
				touched.emit("bonk", it, h)
				break
	if it.v.y > 0.0 and level.is_solid(level.world_to_cell(it.pos + Vector2(0, 2))):
		it.pos.y = floorf((it.pos.y + 2.0) / Palette.TILE) * Palette.TILE
		it.anchor = level.world_to_cell(it.pos + Vector2(0, 2))
		match it.kind:
			"lamp":
				it.state = "gone"
				_spawn_shards(it.pos, Palette.LAMP_GLOW)
				_sfx.play("pop")
			"sign", "noblast":
				it.state = "down"
				it.ang = 0.35
				_sfx.play("thud")
			_:
				it.state = "idle"
				_sfx.play("thud", 1.3)
	elif it.pos.y > level.pixel_rect().end.y + 64.0:
		it.state = "gone"

# Касание героя: предмет сообщает один раз, пока герой не отойдёт.
func _check_touch() -> void:
	for it in items:
		if it.state == "gone":
			continue
		for h in heroes:
			if not is_instance_valid(h):
				continue
			var key: int = h.get_instance_id()
			var hit := false
			var ev := "touch"
			if it.kind == "sign":
				ev = "under"
				var dy: float = h.global_position.y - it.pos.y
				hit = it.state == "hang"
				hit = hit and absf(h.global_position.x - it.pos.x) < 14.0 and dy > 40.0 and dy < 5.0 * Palette.TILE
			elif it.kind in STANDING:
				var d: Vector2 = (h.global_position - it.pos).abs()
				hit = (it.state == "idle" or it.state == "bloom" or it.state == "sleep") and d.x < TOUCH_DIST.x and d.y < 12.0
			if hit and not it.near.has(key):
				it.near[key] = true
				if ev == "under":
					it.target = h
				touched.emit(ev, it, h)
			elif not hit:
				it.near.erase(key)

## Кофемашина: кружка (1,6 с) или фонтан (2 с), потом «на ремонте».
func _tick_coffee(it: Dictionary, delta: float) -> void:
	match it.state:
		"falling":
			_fall(it, delta)
		"brew":
			if it.t > 1.6:
				it.state = "idle"
		"fountain":
			if fmod(it.t, 0.06) < delta:
				_shards.append({"p": it.pos + Vector2(0, -34), "v": Vector2(randf_range(-70, 70), randf_range(-420, -260)),
					"t": 0.0, "c": Palette.COFFEE})
			if it.t > 2.0:
				it.state = "repair"
				it.t = 0.0
		"repair":
			if it.t > COFFEE_REPAIR:
				it.state = "idle"

func _spawn_shards(at: Vector2, c: Color) -> void:
	for i in 8:
		_shards.append({"p": at, "v": Vector2(randf_range(-110, 110), randf_range(-200, -60)), "t": 0.0, "c": c})

func _tick_shards(delta: float) -> void:
	var keep: Array = []
	for s in _shards:
		s.t += delta
		s.v.y += 800.0 * delta
		s.p += s.v * delta
		if s.t < 0.8:
			keep.append(s)
	_shards = keep

# --- Рисование ---------------------------------------------------------------

func _draw() -> void:
	for it in items:
		if it.state == "gone":
			continue
		match it.kind:
			"lamp": _draw_lamp(it)
			"sign": _draw_sign(it)
			"poster": _draw_poster(it)
			"helmet": _draw_helmet(it)
			"cactus": _draw_cactus(it)
			"bat": _draw_bat(it)
			"mole": _draw_mole(it)
			"noblast": _draw_noblast(it)
			"exitsign": _draw_exitsign(it)
			"smoke": _draw_smoke(it)
			"lever": _draw_lever(it)
			"safety": _draw_safety(it)
			"sleeper": _draw_sleeper(it)
			"coffee": _draw_coffee(it)
	_draw_hats()
	for s in _shards:
		var c: Color = s.c
		c.a = 1.0 - s.t / 0.8
		draw_rect(Rect2(s.p - Vector2(1.5, 1.5), Vector2(3, 3)), c)

func _top_of(it: Dictionary) -> Vector2:
	if it.anchor != null and it.state != "falling":
		return Vector2(it.pos.x, (it.anchor.y + 1) * Palette.TILE)
	return it.pos + Vector2(0, -20)

func _draw_lamp(it: Dictionary) -> void:
	var top := _top_of(it)
	var bulb: Vector2 = it.pos
	if it.state != "falling":
		bulb = top + (it.pos - top).rotated(it.ang)
	draw_line(top, bulb, Palette.LAMP_WIRE, 1.5)
	var lit: bool = it.state == "on" or (it.state == "flicker" and fmod(it.t * 14.0, 1.0) < 0.4)
	if lit:
		var glow := Palette.LAMP_GLOW
		glow.a = 0.07
		draw_circle(bulb + Vector2(0, 6), 18.0, glow)
		draw_circle(bulb + Vector2(0, 6), 10.0, glow)
	var whole: bool = it.state != "broken" and not (it.state == "spider" and it.t < 1.6)
	var art := "lamp" if whole and lit else ("lamp_off" if whole else "lamp_broken")
	if ObjectArt.draw(self, art, bulb + Vector2(0, -4), it.ang if it.state != "falling" else 0.0):
		pass
	else:
		draw_rect(Rect2(bulb + Vector2(-7, -3), Vector2(14, 5)).grow(1), Palette.OUTLINE)
		draw_rect(Rect2(bulb + Vector2(-7, -3), Vector2(14, 5)), Palette.LAMP_WIRE.lightened(0.2))
	if ObjectArt.has(art):
		pass
	elif it.state != "broken" and not (it.state == "spider" and it.t < 1.6):
		draw_circle(bulb + Vector2(0, 5), 4.5, Palette.OUTLINE)
		draw_circle(bulb + Vector2(0, 5), 3.5, Palette.LAMP_GLOW if lit else Palette.LAMP_GLOW.darkened(0.6))
	else:
		draw_line(bulb + Vector2(-2, 2), bulb + Vector2(2, 6), Palette.LAMP_GLOW.darkened(0.4), 1.0)
	if it.state == "spider":
		# Паучок-электрик в каске спускается по проводу, крутит лампочку и уезжает вверх.
		var k: float = it.t / 2.6
		var y: float = lerpf(top.y, bulb.y - 6.0, sin(minf(k * 1.6, 1.0) * PI * 0.5) * (1.0 - maxf(k - 0.75, 0.0) / 0.25))
		var sp := Vector2(bulb.x + 6.0, y)
		draw_line(Vector2(sp.x, top.y), sp, Palette.WHITE.darkened(0.3), 1.0)
		draw_circle(sp, 4.0, Palette.OUTLINE)
		for i in 4:
			var a := 0.4 + i * 0.35 + sin(_time * 18.0 + i) * 0.15
			draw_line(sp, sp + Vector2(cos(a), sin(a)) * 7.0, Palette.OUTLINE, 1.0)
			draw_line(sp, sp + Vector2(-cos(a), sin(a)) * 7.0, Palette.OUTLINE, 1.0)
		draw_rect(Rect2(sp + Vector2(-3, -6), Vector2(6, 3)), Palette.BUILDER_HELMET)

func _draw_sign(it: Dictionary) -> void:
	var p: Vector2 = it.pos
	if it.state == "hang":
		var top := _top_of(it)
		p = top + (it.pos - top).rotated(it.ang)
		draw_line(top + Vector2(-6, 0), p + Vector2(-6, -9), Palette.LAMP_WIRE, 1.0)
		draw_line(top + Vector2(6, 0), p + Vector2(6, -9), Palette.LAMP_WIRE, 1.0)
	var ang: float = it.ang
	if it.state == "down":
		p += Vector2(0, -7)
	if ObjectArt.draw(self, "sign_falling", p, ang):
		return
	draw_set_transform(p, ang)
	# Жёлтый треугольник: на нём камень падает на человечка (пиктограмма, без слов).
	var tri := PackedVector2Array([Vector2(0, -12), Vector2(12, 9), Vector2(-12, 9)])
	draw_colored_polygon(tri, Palette.OUTLINE)
	draw_colored_polygon(PackedVector2Array([Vector2(0, -9), Vector2(9.5, 7.5), Vector2(-9.5, 7.5)]), Palette.SIGN)
	draw_rect(Rect2(-2, -4, 4, 3), Palette.OUTLINE)
	draw_line(Vector2(0, -0.5), Vector2(0, 1.5), Palette.OUTLINE, 1.0)
	draw_circle(Vector2(0, 3), 1.6, Palette.OUTLINE)
	draw_line(Vector2(0, 4), Vector2(0, 7), Palette.OUTLINE, 1.5)
	draw_set_transform(Vector2.ZERO)

func _draw_poster(it: Dictionary) -> void:
	var p: Vector2 = it.pos
	if ObjectArt.draw(self, "poster_crumbled" if it.state == "crumbled" else "poster", p, it.ang):
		return
	draw_set_transform(p, it.ang)
	var r := Rect2(-12, -14, 24, 28)
	draw_rect(r.grow(1), Palette.OUTLINE)
	draw_rect(r, Palette.POSTER)
	var crumbled: bool = it.state == "crumbled"
	# Гора: после взрыва вершины нет, человечек висит на краю.
	var peak := Vector2(0, -8) if not crumbled else Vector2(0, 0)
	draw_colored_polygon(PackedVector2Array([Vector2(-10, 12), Vector2(-3, 0) if crumbled else peak, Vector2(3, 0) if crumbled else peak, Vector2(10, 12)]), Palette.STONE)
	if not crumbled:
		draw_circle(Vector2(0, -12), 1.6, Palette.OUTLINE)
		draw_line(Vector2(0, -11), Vector2(0, -8.5), Palette.OUTLINE, 1.0)
		draw_line(Vector2(-2, -12.5), Vector2(2, -12.5), Palette.OUTLINE, 1.0)
		draw_line(Vector2(0, -13), Vector2(0, -17), Palette.STAY_MARK, 1.0)   # флажок
	else:
		var sway := sin(_time * 4.0) * 1.0
		draw_line(Vector2(3, 0), Vector2(5 + sway, 4), Palette.OUTLINE, 1.0)
		draw_circle(Vector2(5 + sway, 6), 1.6, Palette.OUTLINE)
		draw_line(Vector2(5 + sway, 7), Vector2(5 + sway, 10), Palette.OUTLINE, 1.0)
	draw_set_transform(Vector2.ZERO)

func _draw_helmet(it: Dictionary) -> void:
	var p: Vector2 = it.pos + Vector2(0, -1)
	if ObjectArt.draw(self, "helmet", it.pos):
		return
	var pts := PackedVector2Array()
	for i in 9:
		var a := PI + PI * i / 8.0
		pts.append(p + Vector2(cos(a) * 9.0, sin(a) * 7.0))
	draw_colored_polygon(pts, Palette.WHITE)
	pts.append(pts[0])
	draw_polyline(pts, Palette.OUTLINE, 1.0)
	draw_rect(Rect2(p + Vector2(-11, -1), Vector2(22, 2)), Palette.WHITE.darkened(0.25))
	if fmod(_time, 3.0) < 0.2:
		draw_line(p + Vector2(-4, -6), p + Vector2(-2, -4), Palette.WHITE, 1.0)   # блик

func _draw_cactus(it: Dictionary) -> void:
	var base: Vector2 = it.pos
	var art := ObjectArt.draw(self, "cactus", base, it.ang)
	draw_set_transform(base, it.ang)
	if art:
		pass
	else:
		_draw_cactus_body()
	if it.state == "bloom":
		var s := minf(it.t * 4.0, 1.0)
		var top := -ObjectArt.size_of("cactus").y - 2.0 if art else -27.0
		for i in 5:
			var a := TAU * i / 5.0 + _time
			draw_circle(Vector2(0, top) + Vector2(cos(a), sin(a)) * 3.0 * s, 2.2 * s, Palette.RUBBER_BAND)
		draw_circle(Vector2(0, top), 1.6 * s, Palette.COIN)
	draw_set_transform(Vector2.ZERO)

func _draw_cactus_body() -> void:
	draw_rect(Rect2(-7, -9, 14, 9).grow(1), Palette.OUTLINE)
	draw_rect(Rect2(-7, -9, 14, 9), Palette.POT)
	draw_rect(Rect2(-4, -25, 8, 17).grow(1), Palette.OUTLINE)
	draw_rect(Rect2(-4, -25, 8, 17), Palette.CACTUS)
	draw_rect(Rect2(-9, -20, 5, 3), Palette.CACTUS)
	draw_rect(Rect2(-9, -24, 3, 5), Palette.CACTUS)
	draw_rect(Rect2(4, -17, 5, 3), Palette.CACTUS)
	draw_rect(Rect2(6, -21, 3, 5), Palette.CACTUS)
	for y in [-22, -17, -12]:
		draw_line(Vector2(-5, y), Vector2(-7, y - 1), Palette.WHITE, 1.0)
		draw_line(Vector2(5, y + 2), Vector2(7, y + 1), Palette.WHITE, 1.0)

func _draw_bat(it: Dictionary) -> void:
	var p: Vector2 = it.pos
	if it.state == "sleep" and ObjectArt.draw(self, "bat_sleep", p + Vector2(0, -6)):
		var z0 := fmod(_time * 0.6, 1.0)
		draw_string(ThemeDB.fallback_font, p + Vector2(8 + z0 * 6, -2 - z0 * 8), "z", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(Palette.WHITE, 1.0 - z0))
		return
	if it.state != "sleep" and ObjectArt.draw_frame(self, "bat_fly", int(_time * 12.0), 2, p, 0.0, it.v.x < 0.0):
		return
	if it.state == "sleep":
		# Висит вниз головой, сложив крылья; рядом «z».
		draw_line(p + Vector2(0, -6), p + Vector2(0, -1), Palette.OUTLINE, 1.0)
		draw_circle(p + Vector2(0, 4), 5.0, Palette.OUTLINE)
		draw_circle(p + Vector2(0, 4), 4.0, Palette.BAT)
		draw_circle(p + Vector2(-2, 7), 1.0, Palette.WHITE)
		draw_circle(p + Vector2(2, 7), 1.0, Palette.WHITE)
		var z := fmod(_time * 0.6, 1.0)
		var c := Palette.WHITE
		c.a = 1.0 - z
		draw_string(ThemeDB.fallback_font, p + Vector2(8 + z * 6, -2 - z * 8), "z", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, c)
	else:
		var flap := sin(_time * 30.0) * 6.0
		draw_colored_polygon(PackedVector2Array([p, p + Vector2(-11, -flap), p + Vector2(-6, 2)]), Palette.BAT)
		draw_colored_polygon(PackedVector2Array([p, p + Vector2(11, -flap), p + Vector2(6, 2)]), Palette.BAT)
		draw_circle(p, 4.0, Palette.OUTLINE)
		draw_circle(p, 3.0, Palette.BAT)
		draw_circle(p + Vector2(-1.5, -0.5), 1.0, Palette.WHITE)
		draw_circle(p + Vector2(1.5, -0.5), 1.0, Palette.WHITE)

func _draw_mole(it: Dictionary) -> void:
	var p: Vector2 = it.pos
	# Норка — тёмная дырка в полу.
	if not ObjectArt.draw(self, "mole_hole", p + Vector2(0, 4)):
		draw_rect(Rect2(p + Vector2(-9, 0), Vector2(18, 4)), Palette.OUTLINE)
	if it.state != "up":
		return
	var k: float = it.t / (1.4 if it.get("faint", false) else 1.6)
	var rise := sin(minf(k * 4.0, 1.0) * PI * 0.5) * (1.0 - maxf(k - 0.8, 0.0) / 0.2)
	var head := p + Vector2(0, 2 - 12.0 * rise)
	var tilt := 0.0
	if it.get("faint", false) and k > 0.4:
		tilt = 0.6 * minf((k - 0.4) * 4.0, 1.0)
	if ObjectArt.has("mole_peek"):
		ObjectArt.draw(self, "mole_peek_faint" if it.get("faint", false) and ObjectArt.has("mole_peek_faint") else "mole_peek",
				head + Vector2(0, 7), tilt, sin(it.t * 5.0) < 0.0)
		draw_rect(Rect2(p + Vector2(-9, 2), Vector2(18, 6)), Palette.DIRT_DARK)
		return
	draw_set_transform(head, tilt)
	draw_circle(Vector2.ZERO, 7.0, Palette.OUTLINE)
	draw_circle(Vector2.ZERO, 6.0, Palette.MOLE)
	draw_circle(Vector2(0, 2), 2.0, Palette.RUBBER_BAND)   # нос
	if it.get("faint", false):
		for s in [-1.0, 1.0]:   # глаза-крестики
			var e := Vector2(s * 3.0, -2.0)
			draw_line(e + Vector2(-1.5, -1.5), e + Vector2(1.5, 1.5), Palette.OUTLINE, 1.0)
			draw_line(e + Vector2(-1.5, 1.5), e + Vector2(1.5, -1.5), Palette.OUTLINE, 1.0)
	else:
		var look := sin(it.t * 5.0) * 1.5   # оглядывается
		draw_circle(Vector2(-3 + look, -2), 1.2, Palette.OUTLINE)
		draw_circle(Vector2(3 + look, -2), 1.2, Palette.OUTLINE)
	draw_rect(Rect2(-6, -9, 12, 3), Palette.BUILDER_HELMET)   # каска крота
	draw_set_transform(Vector2.ZERO)
	# Пол поверх, чтобы крот «выглядывал» из норки.
	draw_rect(Rect2(p + Vector2(-9, 2), Vector2(18, 6)), Palette.DIRT_DARK)

# --- Этап 10: знаки-пиктограммы -------------------------------------------------

func _nearest_hero(at: Vector2, max_dist: float) -> Player:
	var best: Player = null
	var bd := max_dist
	for h in heroes:
		if is_instance_valid(h) and not h.fired:
			var d: float = h.global_position.distance_to(at)
			if d < bd:
				bd = d
				best = h
	return best

## Знак «выход»: куда смотрит стрелка (свойство dir из Tiled, иначе — к выходу «E»)
## и на какую стену она показывает (первый блок в ту сторону на уровне героя).
func _setup_exit_sign(it: Dictionary) -> void:
	it.state = "point"
	var cell: Vector2i = it.cell
	var dir := 0
	var p: Dictionary = level.object_props.get(cell, {})
	match String(p.get("dir", "")).to_lower():
		"left", "влево", "<":
			dir = -1
		"right", "вправо", ">":
			dir = 1
	if dir == 0:
		var exits: Array = level.markers.get("E", [])
		dir = 1 if exits.is_empty() or exits[0].x >= cell.x else -1
	it.dir = dir
	it.wall = null
	for i in range(1, EXIT_WALL_REACH + 1):
		for dy in [0, -1]:
			var c := cell + Vector2i(dir * i, dy)
			if level.is_solid(c) and Blocks.is_breakable(level.block_type(c)):
				it.wall = c
				return
		if level.is_solid(cell + Vector2i(dir * i, 0)):
			return   # неразрушимая стена: обижаться не на что

## Взмах кирки рядом с рычагом «не вскрывать» — это и есть «вскрыть».
func _on_swing(h: Player) -> void:
	for it in items:
		if it.kind != "lever" or it.state != "idle":
			continue
		var d: Vector2 = it.pos - h.global_position
		if absf(d.y) < 24.0 and absf(d.x) < 36.0 and (signf(d.x) == float(h.facing) or absf(d.x) < 8.0):
			touched.emit("lever_hit", it, h)
			return

## Каска с плаката «охрана труда» летит на только что поставленную крепь.
func _gift_helmet(it: Dictionary, at: Vector2) -> bool:
	if supports == null or at == Vector2.INF:
		return false
	var p := supports.prop_at(level.world_to_cell(at))
	if p.is_empty():
		for c in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(0, 2), Vector2i(0, -2)]:
			p = supports.prop_at(level.world_to_cell(at) + c)
			if not p.is_empty():
				break
	if p.is_empty():
		return false
	var bottom: Vector2i = p.cells[0]
	for h in hats:
		if h.cell == bottom:
			return false   # у этой крепи каска уже есть
	var to := Vector2((bottom.x + 0.5) * Palette.TILE, (bottom.y + 1) * Palette.TILE - minf(46.0, p.cells.size() * Palette.TILE - 10.0))
	it.state = "empty"
	it.t = 0.0
	it.fly = {"from": it.pos + Vector2(0, -6), "to": to, "t": 0.0, "cell": bottom}
	_sfx.play("boing", 1.2)
	return true

func _tick_fly(it: Dictionary, delta: float) -> void:
	var f: Dictionary = it.fly
	f.t += delta / 0.7
	if f.t >= 1.0:
		hats.append({"cell": f.cell, "pos": f.to, "t": 0.0})
		it.erase("fly")
		_sfx.play("ding", 1.4)

func _check_hats() -> void:
	if hats.is_empty() or supports == null:
		return
	var keep: Array = []
	for h in hats:
		h.t += get_physics_process_delta_time()
		if supports.kind(h.cell) == "prop":
			keep.append(h)
		else:
			_spawn_shards(h.pos, Palette.BUILDER_HELMET)
	hats = keep

func _draw_mini_helmet(at: Vector2, s: float = 1.0) -> void:
	if ObjectArt.draw(self, "helmet_yellow", at + Vector2(0, 1) * s, 0.0, false, Color.WHITE, s):
		return
	var pts := PackedVector2Array()
	for i in 9:
		var a := PI + PI * i / 8.0
		pts.append(at + Vector2(cos(a) * 6.0, sin(a) * 5.0) * s)
	draw_colored_polygon(pts, Palette.BUILDER_HELMET)
	pts.append(pts[0])
	draw_polyline(pts, Palette.OUTLINE, 1.0)
	draw_rect(Rect2(at + Vector2(-8, -1) * s, Vector2(16, 2) * s), Palette.BUILDER_HELMET.darkened(0.3))

func _draw_hats() -> void:
	for h in hats:
		# Крепь «потягивается»: каска чуть подпрыгивает первые полсекунды.
		var bounce := -absf(sin(minf(h.t, 0.6) * TAU * 1.6)) * 4.0 * (1.0 - minf(h.t / 0.6, 1.0))
		_draw_mini_helmet(h.pos + Vector2(0, bounce))
	for it in items:
		if it.has("fly"):
			var f: Dictionary = it.fly
			var k := clampf(f.t, 0.0, 1.0)
			var p: Vector2 = f.from.lerp(f.to, k) + Vector2(0, -sin(k * PI) * 50.0)
			draw_set_transform(p, k * TAU)
			_draw_mini_helmet(Vector2.ZERO)
			draw_set_transform(Vector2.ZERO)

func _board(r: Rect2, fill: Color) -> void:
	draw_rect(r.grow(1), Palette.OUTLINE)
	draw_rect(r, fill)

func _no_circle(c: Vector2, r: float) -> void:
	draw_arc(c, r, 0, TAU, 20, Palette.NO_BLAST, 2.0)
	draw_line(c + Vector2(-r, -r) * 0.7, c + Vector2(r, r) * 0.7, Palette.NO_BLAST, 2.0)

func _draw_noblast(it: Dictionary) -> void:
	var p: Vector2 = it.pos + Vector2(0, -6.0 * sin(float(it.get("hop", 0.0)) * 4.0 * PI))
	if it.state == "hang":
		var top := _top_of(it)
		p = top + (p - top).rotated(it.ang)
		draw_line(top + Vector2(-6, 0), p + Vector2(-6, -9), Palette.LAMP_WIRE, 1.0)
		draw_line(top + Vector2(6, 0), p + Vector2(6, -9), Palette.LAMP_WIRE, 1.0)
	elif it.state == "down":
		p += Vector2(0, -7)
	if ObjectArt.draw(self, "sign_no_blast", p, it.ang):
		return
	draw_set_transform(p, it.ang)
	# Белая табличка: бочка с искрой, перечёркнутая красным кругом.
	_board(Rect2(-12, -10, 24, 20), Palette.WHITE)
	draw_rect(Rect2(-4, -5, 8, 10), Palette.BARREL)
	draw_line(Vector2(-4, -1), Vector2(4, -1), Palette.BARREL_RING, 1.0)
	draw_line(Vector2(-4, 2), Vector2(4, 2), Palette.BARREL_RING, 1.0)
	draw_circle(Vector2(3, -7), 1.5, Palette.LAMP_GLOW)
	_no_circle(Vector2.ZERO, 8.5)
	draw_set_transform(Vector2.ZERO)

func _draw_post(base: Vector2, h: float) -> void:
	if ObjectArt.has("sign_post"):
		var sz := ObjectArt.size_of("sign_post")
		# Столбик из картинки: низ и столько верха, сколько нужно по высоте.
		var tex := ObjectArt.texture("sign_post")
		var hh := minf(h + 2.0, sz.y)
		draw_texture_rect_region(tex, Rect2((base + Vector2(-floorf(sz.x / 2.0), -hh)).round(), Vector2(sz.x, hh)),
				Rect2(Vector2(0, sz.y - hh), Vector2(sz.x, hh)))
		return
	draw_rect(Rect2(base + Vector2(-2, -h), Vector2(4, h)).grow(1), Palette.OUTLINE)
	draw_rect(Rect2(base + Vector2(-2, -h), Vector2(4, h)), Palette.WOOD_DARK)

func _draw_exitsign(it: Dictionary) -> void:
	var base: Vector2 = it.pos
	var dir: float = it.dir
	var walking: bool = it.state == "leaving"
	if walking:
		# Ножки: знак уходит, подпрыгивая.
		var step := sin(it.t * 14.0)
		base.y -= absf(step) * 3.0
		draw_line(base + Vector2(-1, -8), base + Vector2(-4 + step * 3.0, 0), Palette.OUTLINE, 2.0)
		draw_line(base + Vector2(1, -8), base + Vector2(4 - step * 3.0, 0), Palette.OUTLINE, 2.0)
		base.y -= 8.0
	_draw_post(base, 22.0)
	var c := base + Vector2(0, -30)
	var flip := dir
	if it.state == "sulk":
		flip = dir * cos(minf(it.t / 0.6, 1.0) * PI)   # стрелка поворачивается
	if ObjectArt.has("sign_exit"):
		ObjectArt.draw(self, "sign_exit", c, it.ang, flip < 0.0, Color.WHITE, 1.0)
		if it.state == "leaving" or it.state == "sulk":
			draw_set_transform(c, it.ang)
			draw_line(Vector2(-3, -10), Vector2(-1, -9), Palette.OUTLINE, 1.0)
			draw_line(Vector2(3, -10), Vector2(1, -9), Palette.OUTLINE, 1.0)
			draw_set_transform(Vector2.ZERO)
		return
	draw_set_transform(c, it.ang)
	_board(Rect2(-13, -8, 26, 16), Palette.EXIT_SIGN)
	# Бегущий человечек и стрелка.
	var sx := flip
	draw_circle(Vector2(-6 * sx, -3), 1.8, Palette.WHITE)
	draw_line(Vector2(-6 * sx, -1), Vector2(-7 * sx, 3), Palette.WHITE, 1.5)
	draw_line(Vector2(-7 * sx, 3), Vector2(-4 * sx, 6), Palette.WHITE, 1.0)
	draw_line(Vector2(-7 * sx, 3), Vector2(-10 * sx, 6), Palette.WHITE, 1.0)
	draw_line(Vector2(0, 0), Vector2(9 * sx, 0), Palette.WHITE, 2.0)
	draw_colored_polygon(PackedVector2Array([Vector2(11 * sx, 0), Vector2(6 * sx, -4), Vector2(6 * sx, 4)]), Palette.WHITE)
	if it.state == "leaving" or it.state == "sulk":
		# Обиженная мордочка: брови домиком.
		draw_line(Vector2(-3, -7), Vector2(-1, -6), Palette.OUTLINE, 1.0)
		draw_line(Vector2(3, -7), Vector2(1, -6), Palette.OUTLINE, 1.0)
	draw_set_transform(Vector2.ZERO)

func _draw_gnome(at: Vector2, face: float, mug_up: bool) -> void:
	if ObjectArt.draw(self, "gnome_cheers" if mug_up and ObjectArt.has("gnome_cheers") else "gnome", at, 0.0, face < 0.0):
		return
	draw_rect(Rect2(at + Vector2(-4, -10), Vector2(8, 10)).grow(1), Palette.OUTLINE)
	draw_rect(Rect2(at + Vector2(-4, -10), Vector2(8, 10)), Palette.GNOME)
	draw_circle(at + Vector2(0, -13), 3.5, Palette.SKIN)
	draw_colored_polygon(PackedVector2Array([at + Vector2(-4, -15), at + Vector2(4, -15), at + Vector2(face * 2.0, -24)]), Palette.GNOME_HAT)
	draw_rect(Rect2(at + Vector2(-3, -12), Vector2(6, 3)), Palette.WHITE)   # борода
	var m := at + Vector2(face * 6.0, -9.0 if mug_up else -5.0)
	draw_rect(Rect2(m + Vector2(-2, -2), Vector2(4, 4)), Palette.MUG)

func _draw_smoke(it: Dictionary) -> void:
	var base: Vector2 = it.pos
	_draw_post(base, 30.0)
	var c := base + Vector2(0, -38)
	var board_art := ObjectArt.draw(self, "sign_smoke", c)
	if not board_art:
		_board(Rect2(c + Vector2(-11, -9), Vector2(22, 18)), Palette.SMOKE_SIGN)
		# Кружка с паром.
		draw_rect(Rect2(c + Vector2(-5, -3), Vector2(8, 8)), Palette.MUG)
		draw_arc(c + Vector2(4, 1), 3.0, -PI / 2, PI / 2, 6, Palette.MUG, 1.5)
	for i in 2:
		var w := sin(_time * 3.0 + i) * 1.5
		draw_line(c + Vector2(-3 + i * 4 + w, -5), c + Vector2(-3 + i * 4 - w, -8), Palette.WHITE, 1.0)
	# Гномы: сидят по бокам; разбегаются и возвращаются.
	var spread := 0.0
	match it.state:
		"scatter":
			spread = minf(it.t * 140.0, 260.0)
		"back":
			spread = 260.0 * (1.0 - it.t / 1.5)
	var clink := float(it.get("clink", 9.0))
	var mug_up := clink < 0.6
	for s in [-1.0, 1.0]:
		var gx: float = s * (14.0 + spread)
		if spread >= 250.0:
			continue
		var face: float = -s if spread == 0.0 else s * (1.0 if it.state == "scatter" else -1.0)
		var bob := absf(sin(_time * 18.0)) * 3.0 if spread > 0.0 else 0.0
		_draw_gnome(base + Vector2(gx, -bob), face, mug_up)
	if mug_up:
		var k := clink / 0.6
		draw_circle(base + Vector2(0, -16 - k * 6.0), 2.0 * (1.0 - k), Palette.LAMP_GLOW)

func _draw_lever(it: Dictionary) -> void:
	var base: Vector2 = it.pos
	# Табличка «не вскрывать» на столбике: рука, перечёркнутая кругом.
	var sp := base + Vector2(-12, 0)
	_draw_post(sp, 26.0)
	var c := sp + Vector2(0, -32)
	if not ObjectArt.draw(self, "sign_no_open", c):
		_board(Rect2(c + Vector2(-10, -9), Vector2(20, 18)), Palette.WHITE)
		draw_rect(Rect2(c + Vector2(-3, -3), Vector2(6, 7)), Palette.SKIN)
		for i in 3:
			draw_rect(Rect2(c + Vector2(-3 + i * 2, -6), Vector2(1.5, 4)), Palette.SKIN)
		_no_circle(c, 8.0)
	# Сам рычаг: основание на полу и ручка (оторвалась — торчит обломок).
	var pivot := base + Vector2(4, -4)
	if ObjectArt.has("lever_handle"):
		# Ручка из картинки (низ ручки — на оси), поверх — основание.
		var a0: float = -0.5 + it.ang
		if it.state != "off":
			ObjectArt.draw(self, "lever_handle", pivot, a0)
		else:
			ObjectArt.draw(self, "lever_stub", pivot, a0)
		ObjectArt.draw(self, "lever_base", base + Vector2(4, 0))
		return
	draw_rect(Rect2(base + Vector2(-2, -6), Vector2(12, 6)).grow(1), Palette.OUTLINE)
	draw_rect(Rect2(base + Vector2(-2, -6), Vector2(12, 6)), Palette.MECHANISM)
	var length := 18.0 if it.state != "off" else 5.0
	var a: float = -0.5 + it.ang
	var tip := pivot + Vector2(sin(a), -cos(a)) * length
	draw_line(pivot, tip, Palette.OUTLINE, 4.0)
	draw_line(pivot, tip, Palette.LEVER, 2.0)
	if it.state != "off":
		draw_circle(tip, 3.5, Palette.OUTLINE)
		draw_circle(tip, 2.5, Palette.STAY_MARK)

func _draw_safety(it: Dictionary) -> void:
	var p: Vector2 = it.pos
	if ObjectArt.has("poster_safety"):
		var full: bool = it.state == "full" and not it.has("fly")
		ObjectArt.draw(self, "poster_safety" if full else "poster_safety_empty", p)
		return
	var r := Rect2(p + Vector2(-13, -15), Vector2(26, 30))
	draw_rect(r.grow(1), Palette.OUTLINE)
	draw_rect(r, Palette.POSTER)
	draw_rect(Rect2(r.position, Vector2(r.size.x, 4)), Palette.SAFETY)
	# Пиктограмма: потолок, под ним крепь в каске, человечек рядом доволен.
	draw_rect(Rect2(p + Vector2(-11, -9), Vector2(22, 3)), Palette.STONE)
	draw_rect(Rect2(p + Vector2(-3, -6), Vector2(4, 18)), Palette.WOOD)
	draw_rect(Rect2(p + Vector2(-6, -6), Vector2(10, 2)), Palette.WOOD_DARK)
	if it.state == "full" and not it.has("fly"):
		_draw_mini_helmet(p + Vector2(-1, 1), 0.7)
	else:
		draw_arc(p + Vector2(-1, 1), 4.0, PI, TAU, 6, Palette.OUTLINE, 1.0)
	draw_circle(p + Vector2(7, 3), 1.8, Palette.OUTLINE)
	draw_line(p + Vector2(7, 5), p + Vector2(7, 10), Palette.OUTLINE, 1.0)
	draw_line(p + Vector2(4, 6), p + Vector2(10, 6), Palette.OUTLINE, 1.0)

func _draw_sleeper(it: Dictionary) -> void:
	var p: Vector2 = it.pos
	var turn := 1.0
	if it.state == "grumble":
		turn = -1.0 if it.t > 0.8 else 1.0
	var awake: bool = it.state == "grumble" and it.t < 0.8
	if ObjectArt.draw(self, "sleeping_mole_awake" if awake and ObjectArt.has("sleeping_mole_awake") else "sleeping_mole", p, 0.0, turn < 0.0):
		_draw_snore(it, p)
		return
	draw_rect(Rect2(p + Vector2(-14, -5), Vector2(10, 5)).grow(1), Palette.OUTLINE)
	draw_rect(Rect2(p + Vector2(-14, -5), Vector2(10, 5)), Palette.PILLOW)
	# Тело — овал, голова на подушке.
	draw_circle(p + Vector2(2, -6), 7.0, Palette.OUTLINE)
	draw_circle(p + Vector2(2, -6), 6.0, Palette.MOLE)
	draw_circle(p + Vector2(-8, -8), 4.5, Palette.OUTLINE)
	draw_circle(p + Vector2(-8, -8), 3.8, Palette.MOLE)
	draw_circle(p + Vector2(-11.5, -8), 1.3, Palette.RUBBER_BAND)
	if it.state == "grumble" and it.t < 0.8:
		draw_circle(p + Vector2(-8, -9), 1.4, Palette.WHITE)   # приоткрыл глаз
		draw_line(p + Vector2(-10, -12), p + Vector2(-6, -11), Palette.OUTLINE, 1.0)
	else:
		draw_line(p + Vector2(-9.5, -9), p + Vector2(-7, -9), Palette.OUTLINE, 1.0)
	draw_rect(Rect2(p + Vector2(-5 * turn - 3, -14), Vector2(8, 3)), Palette.BUILDER_HELMET)   # каска набок
	_draw_snore(it, p)

func _draw_snore(it: Dictionary, p: Vector2) -> void:
	# «z» поднимаются (храп — большой пузырь).
	var z := fmod(_time * 0.5, 1.0)
	var col := Palette.WHITE
	col.a = 1.0 - z
	if it.state == "sleep":
		draw_string(ThemeDB.fallback_font, p + Vector2(-4 + z * 8, -16 - z * 14), "z", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, col)
	var sn := float(it.get("snore", 9.0))
	if sn < 2.0:
		var rr := 2.0 + sin(minf(sn / 2.0, 1.0) * PI) * 5.0
		draw_arc(p + Vector2(-14, -10), rr, 0, TAU, 12, Color(Palette.TEAR, 0.8), 1.0)

## Кофемашина (заглушка): корпус, окошко-индикатор, носик; кружка, пар, фонтан, ключ.
func _draw_coffee(it: Dictionary) -> void:
	var b: Vector2 = it.pos
	var shake := sin(_time * 50.0) * 1.5 if it.state == "fountain" else 0.0
	var body := Rect2(b + Vector2(-13 + shake, -38), Vector2(26, 38))
	if not ObjectArt.draw(self, "coffee_machine_repair" if it.state == "repair" and ObjectArt.has("coffee_machine_repair") else "coffee_machine", b + Vector2(shake, 0)):
		draw_rect(body.grow(1.5), Palette.OUTLINE)
		draw_rect(body, Palette.STONE.lightened(0.25))
		draw_rect(Rect2(body.position + Vector2(4, 4), Vector2(18, 8)), Palette.COFFEE if it.state != "repair" else Palette.NO_BLAST)
		draw_rect(Rect2(body.position + Vector2(10, 14), Vector2(6, 5)), Palette.OUTLINE)   # носик
	if it.state == "brew":
		var cup := b + Vector2(0, -8)
		draw_rect(Rect2(cup - Vector2(5, 4), Vector2(10, 8)).grow(1), Palette.OUTLINE)
		draw_rect(Rect2(cup - Vector2(5, 4), Vector2(10, 8)), Palette.MUG)
		var k := minf(it.t / 0.6, 1.0)
		draw_line(b + Vector2(0, -19), b + Vector2(0, -19 + 7 * k), Palette.COFFEE, 2.0)
		for i in 3:
			var q := fmod(it.t * 1.4 + i * 0.33, 1.0)
			draw_circle(cup + Vector2(sin(q * 8.0 + i) * 3.0, -8 - q * 18.0), 1.5 + q * 2.5, Color(Palette.WHITE, 0.6 * (1.0 - q)))
	elif it.state == "repair":
		# Гаечный ключ над машиной — «на ремонте».
		var w := b + Vector2(0, -50 - absf(sin(_time * 3.0)) * 2.0)
		draw_line(w + Vector2(-7, 7), w + Vector2(5, -5), Palette.OUTLINE, 5.0)
		draw_line(w + Vector2(-7, 7), w + Vector2(5, -5), Palette.STONE.lightened(0.4), 3.0)
		draw_circle(w + Vector2(6, -6), 4.0, Palette.STONE.lightened(0.4))
		draw_circle(w + Vector2(8, -8), 2.0, Palette.BACKGROUND)
