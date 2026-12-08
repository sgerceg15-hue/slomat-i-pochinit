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
## Какие реакции когда играть, решает GagSystem по data/gags.json: этот файл
## только умеет их показывать (react) и сообщает о касаниях героев (touched).
class_name Props
extends Node2D

## Герой коснулся предмета (подошёл вплотную) или встал под табличкой («under»),
## или предмет ударил героя по голове («bonk»).
signal touched(event: String, item: Dictionary, hero: Player)

## Символ уровня → вид предмета.
const SYMBOLS := {"L": "lamp", "T": "sign", "p": "poster", "h": "helmet", "c": "cactus", "b": "bat", "m": "mole"}
const HANGING := ["lamp", "sign", "bat"]
const STANDING := ["helmet", "cactus"]
## Что умеет каждый вид (проверяется и в GagSystem.validate).
const REACTIONS := {
	"lamp": ["swing", "flicker", "pop", "spider"],
	"sign": ["fall", "swing"],
	"poster": ["crumble", "tilt"],
	"helmet": ["bounce", "vanish"],
	"cactus": ["wobble", "fly", "bloom"],
	"bat": ["wake"],
	"mole": ["peek", "hide", "faint"],
}
const TOUCH_DIST := Vector2(16, 40)

var level: LevelLoader
var heroes: Array = []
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
	_sfx = SfxBank.new().setup(["pop", "ding", "squeak", "slide", "thud", "creak"], -9.0)
	add_child(_sfx)
	items.clear()
	for sym in SYMBOLS:
		for cell in level.markers.get(sym, []):
			add_item(SYMBOLS[sym], cell)
	_rev = level.revision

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
	if kind == "lamp":
		it.state = "on"
	elif kind == "sign":
		it.state = "hang"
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
	return true

## Показать реакцию предмета. dir — откуда пришёл толчок (-1 слева, 1 справа).
func react(it: Dictionary, action: String, dir: float = 0.0) -> bool:
	if not can_react(it, action):
		return false
	match action:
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
	_tick_shards(delta)
	queue_redraw()

# Опору (потолок над лампой, пол под кактусом) выбили — предмет падает.
func _check_anchors() -> void:
	for it in items:
		if it.state == "gone" or it.anchor == null or level.is_solid(it.anchor):
			continue
		match it.kind:
			"lamp", "sign", "helmet", "cactus":
				if it.state != "falling":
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
	# Качание: затухающая пружинка.
	if it.kind != "poster":
		it.angv += -it.ang * 40.0 * delta
		it.angv *= pow(0.25, delta)
		it.ang += it.angv * delta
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

func _fall(it: Dictionary, delta: float) -> void:
	it.v.y = minf(it.v.y + 900.0 * delta, 600.0)
	it.pos += it.v * delta
	it.ang += it.v.x * delta * 0.02
	# Табличка бьёт по голове того, кто под ней (один раз), и отскакивает вбок.
	# Как в мультфильме, она «догоняет» того, кто под неё встал.
	var target = it.get("target")
	if it.kind == "sign" and not it.get("bonked", false) and is_instance_valid(target):
		it.pos.x = move_toward(it.pos.x, target.global_position.x, 420.0 * delta)
	if it.kind == "sign" and not it.get("bonked", false):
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
			"sign":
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
				hit = (it.state == "idle" or it.state == "bloom") and d.x < TOUCH_DIST.x and d.y < 12.0
			if hit and not it.near.has(key):
				it.near[key] = true
				if ev == "under":
					it.target = h
				touched.emit(ev, it, h)
			elif not hit:
				it.near.erase(key)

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
	draw_rect(Rect2(bulb + Vector2(-7, -3), Vector2(14, 5)).grow(1), Palette.OUTLINE)
	draw_rect(Rect2(bulb + Vector2(-7, -3), Vector2(14, 5)), Palette.LAMP_WIRE.lightened(0.2))
	if it.state != "broken" and not (it.state == "spider" and it.t < 1.6):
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
	draw_set_transform(base, it.ang)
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
	if it.state == "bloom":
		var s := minf(it.t * 4.0, 1.0)
		for i in 5:
			var a := TAU * i / 5.0 + _time
			draw_circle(Vector2(0, -27) + Vector2(cos(a), sin(a)) * 3.0 * s, 2.2 * s, Palette.RUBBER_BAND)
		draw_circle(Vector2(0, -27), 1.6 * s, Palette.COIN)
	draw_set_transform(Vector2.ZERO)

func _draw_bat(it: Dictionary) -> void:
	var p: Vector2 = it.pos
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
	draw_rect(Rect2(p + Vector2(-9, 0), Vector2(18, 4)), Palette.OUTLINE)
	if it.state != "up":
		return
	var k: float = it.t / (1.4 if it.get("faint", false) else 1.6)
	var rise := sin(minf(k * 4.0, 1.0) * PI * 0.5) * (1.0 - maxf(k - 0.8, 0.0) / 0.2)
	var head := p + Vector2(0, 2 - 12.0 * rise)
	var tilt := 0.0
	if it.get("faint", false) and k > 0.4:
		tilt = 0.6 * minf((k - 0.4) * 4.0, 1.0)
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
