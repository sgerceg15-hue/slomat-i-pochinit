## Этап 6в. Одноразовые эффекты гэгов (рисуются кодом, без слов):
##   confetti  — конфетти (аплодисменты цепочке взрывов);
##   sneeze    — земля «чихает» облачком вбок, когда рухнула;
##   sigh      — камень тяжело «вздыхает» облачком вверх;
##   glove     — из аварийного ящика выпрыгивает пружинная перчатка;
##   stars     — звёздочки разлетаются кольцом;
##   mouse_run — мышь в каске пробегает по полу (оживляет тихие моменты);
##   gnawer    — этап 14 (GDD 7K-3): у новой крепи вылезает кротик и грызёт её
##               (щепки летят), потом убегает — крепь цела, это только шутка;
##   dust_rain — этап 15: «внеплановое обрушение» (Индекс Обрушения на максимуме):
##               с потолка сыплются пыль и камешки по ширине экрана (не ранят);
##   rivals    — этап 14 (GDD 7K-15): между двумя горящими бочками сверкает
##               «молния соперничества» — кто взорвётся первой.
class_name GagFx
extends Node2D

const KINDS := ["confetti", "sneeze", "sigh", "glove", "stars", "mouse_run", "gnawer", "rivals", "dust_rain"]
const LIFE := {"confetti": 1.8, "sneeze": 0.7, "sigh": 1.1, "glove": 1.4, "stars": 0.6, "mouse_run": 3.2,
	"gnawer": 3.0, "rivals": 1.3, "dust_rain": 1.8}

var kind := ""
var dir := 1.0
var level: LevelLoader
var _t := 0.0
var _parts: Array = []
var _sfx: SfxBank

static func spawn(parent: Node, k: String, at: Vector2, d: float = 1.0, lvl: LevelLoader = null) -> GagFx:
	var fx := GagFx.new()
	fx.kind = k
	fx.dir = d if d != 0.0 else 1.0
	fx.level = lvl
	fx.z_index = 7
	parent.add_child(fx)
	fx.global_position = at
	fx._init_parts()
	return fx

func _init_parts() -> void:
	match kind:
		"confetti":
			for i in 40:
				_parts.append({"p": Vector2(randf_range(-8, 8), 0), "v": Vector2(randf_range(-160, 160), randf_range(-420, -200)),
					"c": Palette.CONFETTI[i % Palette.CONFETTI.size()], "r": randf() * TAU})
		"stars":
			for i in 6:
				var a := TAU * i / 6.0
				_parts.append({"p": Vector2.ZERO, "v": Vector2(cos(a), sin(a)) * 90.0, "c": Palette.COIN, "r": 0.0})
		"dust_rain":
			for i in 60:
				_parts.append({"p": Vector2(randf_range(-330, 330), randf_range(-60, 0)), "v": Vector2(randf_range(-10, 10), randf_range(60, 200)),
					"c": Palette.DUST if i % 3 != 0 else Palette.STONE, "r": randf() * TAU})
		"glove":
			_sfx = SfxBank.new().setup(["boing"], -8.0)
			add_child(_sfx)
			_sfx.play("boing", 1.3)
		"mouse_run", "gnawer":
			if kind == "gnawer":
				global_position.x += dir * 14.0   # сбоку от крепи, мордой к ней
			_snap_to_floor()
			if kind == "gnawer":
				_sfx = SfxBank.new().setup(["squeak", "click"], -10.0)
				add_child(_sfx)

## Мышь бежит по ближайшему полу под точкой появления.
func _snap_to_floor() -> void:
	if level == null:
		return
	var c := level.world_to_cell(global_position)
	for i in 8:
		if level.is_solid(c + Vector2i(0, i + 1)) and not level.is_solid(c + Vector2i(0, i)):
			global_position.y = (c.y + i + 1) * Palette.TILE
			return

func _process(delta: float) -> void:
	_t += delta
	if _t >= float(LIFE.get(kind, 1.0)):
		queue_free()
		return
	for p in _parts:
		p.v.y += (500.0 if kind == "confetti" or kind == "dust_rain" else 0.0) * delta
		p.v.x *= pow(0.4, delta)
		p.p += p.v * delta
		p.r += delta * 8.0
	if kind == "mouse_run":
		_run(delta)
	elif kind == "gnawer":
		_gnaw(delta)
	queue_redraw()

## Кротик грызёт крепь 2 с (щепки), потом пугается и убегает.
func _gnaw(delta: float) -> void:
	if _t < 2.0:
		if fmod(_t, 0.18) < delta:
			_parts.append({"p": Vector2(dir * -6, -10), "v": Vector2(dir * -randf_range(30, 80), randf_range(-90, -40)),
				"c": Palette.WOOD, "r": 0.0})
			if _sfx != null and fmod(_t, 0.36) < delta:
				_sfx.play("click", randf_range(1.6, 1.9))
	elif _t - delta < 2.0 and _sfx != null:
		_sfx.play("squeak", 1.6)
	else:
		_run(delta)
	for p in _parts:
		p.v.y += 400.0 * delta

func _run(delta: float) -> void:
	var step := dir * 150.0 * delta
	var nx := global_position.x + step
	if level != null:
		var front := level.world_to_cell(Vector2(nx + dir * 6.0, global_position.y - 4.0))
		var ground := level.world_to_cell(Vector2(nx + dir * 6.0, global_position.y + 4.0))
		if level.is_solid(front) or not level.is_solid(ground):
			dir = -dir   # стенка или обрыв — разворот
			return
	global_position.x = nx

func _draw() -> void:
	var k: float = _t / float(LIFE.get(kind, 1.0))
	match kind:
		"confetti":
			for p in _parts:
				var c: Color = p.c
				c.a = 1.0 - maxf(k - 0.7, 0.0) / 0.3
				draw_set_transform(p.p, p.r)
				draw_rect(Rect2(-2, -1, 4, 2), c)
			draw_set_transform(Vector2.ZERO)
		"sneeze":
			var c := Palette.DUST
			c.a = 1.0 - k
			for i in 5:
				draw_circle(Vector2(dir * (6 + k * 40 + i * 5), -6 + (i - 2) * 4.0 * k), 4.0 + k * 6.0, c)
			for i in 3:
				var y := -12.0 + i * 6.0
				draw_line(Vector2(dir * (k * 30), y), Vector2(dir * (k * 30 + 10), y), Color(Palette.WHITE, 1.0 - k), 1.0)
		"sigh":
			var c := Palette.STONE.lightened(0.4)
			c.a = (1.0 - k) * 0.9
			draw_circle(Vector2(sin(k * 6.0) * 4.0, -8 - k * 30.0), 5.0 + k * 7.0, c)
			draw_arc(Vector2(sin(k * 6.0) * 4.0, -8 - k * 30.0), 2.0 + k * 3.0, 0, TAU, 12, Color(Palette.OUTLINE, c.a * 0.6), 1.0)
		"stars":
			for p in _parts:
				_star(p.p, 4.0 * (1.0 - k), Palette.COIN)
		"glove":
			# Пружина «выстреливает» вверх, перчатка качается и уезжает обратно.
			var ext := 0.0
			if k < 0.15:
				ext = k / 0.15
			elif k < 0.75:
				ext = 1.0 + sin((k - 0.15) * 30.0) * 0.12 * (0.75 - k)
			else:
				ext = 1.0 - (k - 0.75) / 0.25
			var top := Vector2(0, -44.0 * ext)
			var prev := Vector2.ZERO
			for i in 9:
				var q := float(i + 1) / 9.0
				var pt := Vector2((5.0 if i % 2 == 0 else -5.0) * (1.0 if i < 8 else 0.0), top.y * q)
				draw_line(prev, pt, Palette.STONE.lightened(0.3), 1.5)
				prev = pt
			draw_circle(top + Vector2(0, -6), 8.0, Palette.OUTLINE)
			draw_circle(top + Vector2(0, -6), 7.0, Palette.CRATE)
			draw_circle(top + Vector2(-6, -3), 3.5, Palette.CRATE)
			draw_rect(Rect2(top + Vector2(-5, 0), Vector2(10, 3)), Palette.WHITE)
		"mouse_run":
			var bob := absf(sin(_t * 30.0)) * 1.5
			var f := dir
			draw_set_transform(Vector2(0, -bob), 0.0, Vector2(f, 1.0))
			draw_circle(Vector2(0, -5), 5.5, Palette.OUTLINE)
			draw_circle(Vector2(0, -5), 4.5, Palette.MOUSE)
			draw_circle(Vector2(5, -6), 3.5, Palette.MOUSE)
			draw_circle(Vector2(1, -10), 2.5, Palette.RUBBER_BAND)       # ухо
			draw_circle(Vector2(6.5, -7), 0.9, Palette.OUTLINE)          # глаз
			draw_rect(Rect2(1, -13, 8, 3), Palette.BUILDER_HELMET)     # каска
			draw_line(Vector2(-5, -4), Vector2(-11, -6 + sin(_t * 20.0) * 2.0), Palette.RUBBER_BAND, 1.0)   # хвост
			for i in 2:
				var leg := sin(_t * 30.0 + i * PI) * 2.0
				draw_line(Vector2(-2 + i * 5, -1), Vector2(-2 + i * 5 + leg, 0), Palette.OUTLINE, 1.0)
			draw_set_transform(Vector2.ZERO)

		"gnawer":
			var bob := absf(sin(_t * 30.0)) * 1.0
			var f := -dir if _t < 2.0 else dir   # грызёт лицом к крепи, убегает от неё
			draw_set_transform(Vector2(0, -bob), 0.0, Vector2(f, 1.0))
			draw_circle(Vector2(0, -6), 6.5, Palette.OUTLINE)
			draw_circle(Vector2(0, -6), 5.5, Palette.MOLE)
			draw_circle(Vector2(6, -7), 2.5, Palette.BOSS_NOSE)                 # нос
			draw_rect(Rect2(-5, -15, 10, 4), Palette.BUILDER_HELMET)            # каска
			if _t < 2.0 and fmod(_t * 8.0, 1.0) < 0.5:
				draw_rect(Rect2(6, -4, 2, 3), Palette.WHITE)                    # зубы
			draw_set_transform(Vector2.ZERO)
			for p in _parts:
				draw_rect(Rect2(p.p, Vector2(3, 2)), p.c)
		"dust_rain":
			for p in _parts:
				var c: Color = p.c
				c.a = 1.0 - maxf(k - 0.6, 0.0) / 0.4
				draw_rect(Rect2(p.p, Vector2(3, 3)), c)
		"rivals":
			# Молния «соперничества» и два «!» по бокам.
			var a := 1.0 - k
			var y := -40.0
			var pts := PackedVector2Array([Vector2(-26, y), Vector2(-8, y - 6), Vector2(-4, y + 4), Vector2(8, y - 4), Vector2(4, y + 6), Vector2(26, y)])
			draw_polyline(pts, Color(Palette.OUTLINE, a), 5.0)
			draw_polyline(pts, Color(Palette.LAMP_GLOW, a), 3.0)
			for sx in [-1.0, 1.0]:
				var p := Vector2(sx * 34.0, y - 10.0 - absf(sin(_t * 12.0)) * 4.0)
				draw_rect(Rect2(p + Vector2(-2, -10), Vector2(4, 10)), Color(Palette.NO_BLAST, a))
				draw_circle(p + Vector2(0, 4), 2.2, Color(Palette.NO_BLAST, a))

func _star(p: Vector2, r: float, c: Color) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var a := -PI / 2.0 + PI * i / 5.0
		pts.append(p + Vector2(cos(a), sin(a)) * (r if i % 2 == 0 else r * 0.45))
	if r > 0.5:
		draw_colored_polygon(pts, c)
