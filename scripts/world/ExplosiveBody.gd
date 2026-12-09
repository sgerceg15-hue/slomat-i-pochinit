## Этап 8 (docs/GDD.md, разделы 4 и 7E). Взрывчатый предмет с физикой:
##   "barrel" — бочка «Не взрывать» (символ B): взрыв 2,5 тайла, как шашка Бахлана.
##              Боится огня: при виде горящего фитиля дрожит и отпрыгивает подальше
##              (часто — за соседнюю бочку), но от взрыва рядом всё равно взрывается.
##              Ударили киркой — от искры загорается фитиль (2,5 с), и бочка бежит
##              на коротких ножках к ближайшему герою.
##   "crate"  — ящик с динамитом (символ D): тяжёлый, взрыв 3,5 тайла. Кирка его
##              не поджигает (только «дзинь»), а взрыв рядом — да.
## В цепочке звено срабатывает через 0,15 с после взрыва соседа (ExplosionSystem).
## Рисуется кодом (заглушка до арта этапа 8).
class_name ExplosiveBody
extends RigidBody2D

const LAYER := 32   # слой 6 «бочки и ящики» (битовая маска 32)
## Что бывает: размер тела, масса, радиус взрыва в тайлах, сопротивление толчку.
const KINDS := {
	"barrel": {"size": Vector2(22, 28), "mass": 2.0, "radius": 2.5, "push": 0.15},
	"crate": {"size": Vector2(30, 22), "mass": 4.0, "radius": 3.5, "push": 0.1},
}
## Фитиль от искры кирки.
const PICK_FUSE := 2.5
## Скорость бегущей подожжённой бочки (герой быстрее: 155–190).
const RUN_SPEED := 85.0
const SCARE_TIME := 1.2

var kind := "barrel"
var system: ExplosionSystem
var heroes: Array = []
var owner_hero: Node = null
var chain_id := 0
var chain_margin := 12.0
## Во сколько раз взрыв толкает слабее (ExplosionSystem._push).
var push_factor := 1.0
var radius := 80.0
var size := Vector2(22, 28)
## Сколько осталось фитилю (меньше нуля — не горит).
var fuse_left := -1.0
var fuse_total := 1.0
## Бежит к герою (подожгли киркой).
var running := false
## Сколько ещё дрожит от страха.
var scared_left := 0.0
## Сколько раз пугалась (для автотестов).
var scares := 0
var _done := false
var _t := 0.0

static func create(k: String, at_cell_bottom: Vector2, sys: ExplosionSystem, hero_list: Array) -> ExplosiveBody:
	var b := ExplosiveBody.new()
	var def: Dictionary = KINDS[k]
	b.kind = k
	b.system = sys
	b.heroes = hero_list
	b.size = def.size
	b.mass = def.mass
	b.radius = float(def.radius) * Palette.TILE
	b.push_factor = def.push
	b.lock_rotation = true
	b.collision_layer = LAYER
	# Стоит на блоках, мостах и других бочках; героям не мешает.
	b.collision_mask = 1 | Supports.LAYER_BIT | LAYER
	b.can_sleep = true
	var mat := PhysicsMaterial.new()
	mat.friction = 0.9
	mat.bounce = 0.1
	b.physics_material_override = mat
	b.linear_damp = 0.4
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = b.size
	shape.shape = rect
	b.add_child(shape)
	b.add_to_group("chainable")
	b.add_to_group("pushable")
	b.add_to_group("explosive")
	b.z_index = 3
	b.position = at_cell_bottom - Vector2(0, b.size.y / 2.0)
	return b

# --- Общий порядок звеньев цепочки (ExplosionSystem) --------------------------

func can_chain() -> bool:
	return not _done

func is_lit() -> bool:
	return fuse_left >= 0.0 and not _done

## Поджечь по цепочке: фитиль только укорачивается.
func ignite_soon(delay: float = ExplosionSystem.CHAIN_DELAY, cid: int = 0) -> void:
	if _done:
		return
	if fuse_left < 0.0 or delay < fuse_left:
		fuse_left = delay
		fuse_total = maxf(delay, 0.01)
	if cid != 0:
		chain_id = cid
	sleeping = false

## Искра от кирки: бочка загорается и бежит к ближайшему герою.
func light(by: Node) -> bool:
	if _done or is_lit() or kind != "barrel":
		return false
	owner_hero = by
	fuse_left = PICK_FUSE
	fuse_total = PICK_FUSE
	running = true
	sleeping = false
	return true

## Увидела огонь (from — где горит фитиль): дрожит и отпрыгивает в другую сторону.
func scare(from: Vector2) -> bool:
	if _done or is_lit() or kind != "barrel" or scared_left > 0.0:
		return false
	scared_left = SCARE_TIME
	scares += 1
	sleeping = false
	var away := signf(global_position.x - from.x)
	if away == 0.0:
		away = 1.0
	linear_velocity = Vector2(away * 120.0, -190.0)
	return true

func _physics_process(delta: float) -> void:
	if _done:
		return
	_t += delta
	scared_left = maxf(scared_left - delta, 0.0)
	if running:
		var h := _nearest_hero()
		if h != null and is_on_floor_ish():
			var dx: float = h.global_position.x - global_position.x
			# Скорость задаём прямо: трение о пол иначе не даст разогнаться.
			linear_velocity.x = 0.0 if absf(dx) < 16.0 else signf(dx) * RUN_SPEED
	if fuse_left >= 0.0:
		fuse_left -= delta
		if fuse_left <= 0.0:
			_explode()
			return
	if fuse_left >= 0.0 or scared_left > 0.0 or running:
		queue_redraw()

## Стоит ли на чём-то (без лишних запросов к физике: почти не движется по вертикали).
func is_on_floor_ish() -> bool:
	return absf(linear_velocity.y) < 30.0

func _nearest_hero() -> Node2D:
	var best: Node2D = null
	var bd := INF
	for h in heroes:
		if is_instance_valid(h):
			var d: float = h.global_position.distance_to(global_position)
			if d < bd:
				bd = d
				best = h
	return best

func _explode() -> void:
	_done = true
	fuse_left = -1.0
	var at := global_position
	if system != null:
		system.explode(at, radius, self)
	queue_free()

# --- Рисование (заглушка) ------------------------------------------------------

func _draw() -> void:
	var lit := is_lit()
	var k := 0.0
	if lit:
		k = clampf(1.0 - fuse_left / fuse_total, 0.0, 1.0)
		# Круг предупреждения — радиус будущего взрыва.
		var ring := Color(1.0, 0.35, 0.2, 0.2 + 0.4 * k)
		draw_circle(Vector2.ZERO, radius, Color(1.0, 0.3, 0.15, 0.04 + 0.06 * k))
		for i in 24:
			if i % 2 == 0:
				var a0 := TAU * i / 24.0 + _t * 0.6
				draw_arc(Vector2.ZERO, radius, a0, a0 + TAU / 24.0, 4, ring, 2.0)
	# Дрожь: от страха и перед взрывом.
	var shake := Vector2.ZERO
	if scared_left > 0.0 or lit:
		var amp := 1.2 if not lit else 0.8 + 1.8 * k
		shake = Vector2(randf_range(-amp, amp), randf_range(-amp * 0.4, amp * 0.4))
	if _draw_art(shake, lit, k):
		return
	draw_set_transform(shake, 0.0)
	if kind == "barrel":
		_draw_barrel(lit, k)
	else:
		_draw_crate(lit, k)
	draw_set_transform(Vector2.ZERO, 0.0)

## Арт PixelLab (art/objects/barrel*.png, dynamite_crate.png); false — нет картинки.
func _draw_art(shake: Vector2, lit: bool, k: float) -> bool:
	var h := size / 2.0
	var name := "barrel" if kind == "barrel" else "dynamite_crate"
	var scared := scared_left > 0.0 or lit
	if kind == "barrel" and scared and ObjectArt.has("barrel_scared"):
		name = "barrel_scared"
	if not ObjectArt.has(name):
		return false
	var mod := Color.WHITE
	if lit and sin(_t * lerpf(8.0, 30.0, k)) > 0.3:
		mod = Color(1.6, 1.6, 1.6)   # мигает белым перед взрывом
	var foot := Vector2(0, h.y) + shake
	if running:
		# Ножки бегущей бочки.
		var step := sin(_t * 22.0) * 4.0
		for s in [-1.0, 1.0]:
			var x: float = s * 5.0
			draw_line(Vector2(x, h.y - 2) + shake, Vector2(x + step * s, h.y + 5) + shake, Palette.OUTLINE, 2.0)
			draw_rect(Rect2(x + step * s - 2 + shake.x, h.y + 4 + shake.y, 5, 2), Palette.OUTLINE)
	ObjectArt.draw(self, name, foot, 0.0, false, mod)
	if kind == "barrel" and scared_left > 0.0 and not lit:
		draw_circle(Vector2(h.x + 3, -h.y + 4 + fmod(_t * 20.0, 6.0)), 1.8, Color("7ec8f0"))
	if lit:
		var top := Vector2(0, -ObjectArt.size_of(name).y + h.y) + shake
		_draw_fuse(top + Vector2(2, 1), k)
	return true

func _draw_barrel(lit: bool, k: float) -> void:
	var h := size / 2.0
	var r := Rect2(-h, size)
	# Ножки бегущей бочки.
	if running:
		var step := sin(_t * 22.0) * 4.0
		for s in [-1.0, 1.0]:
			var x: float = s * 5.0
			draw_line(Vector2(x, h.y - 2), Vector2(x + step * s, h.y + 5), Palette.OUTLINE, 2.0)
			draw_rect(Rect2(x + step * s - 2, h.y + 4, 5, 2), Palette.OUTLINE)
	draw_rect(r.grow(1.0), Palette.OUTLINE)
	var body := Palette.BARREL
	if lit and sin(_t * lerpf(8.0, 30.0, k)) > 0.3:
		body = body.lerp(Palette.WHITE, 0.55)
	draw_rect(r, body)
	draw_rect(Rect2(-h.x, -h.y, 4, size.y), Palette.BARREL_DARK)
	draw_rect(Rect2(h.x - 4, -h.y, 4, size.y), Palette.BARREL_DARK)
	for y in [-h.y + 4, h.y - 6]:
		draw_rect(Rect2(-h.x, y, size.x, 2), Palette.BARREL_RING)
	# Пиктограмма: жёлтый треугольник с «!» (без слов).
	var tri := PackedVector2Array([Vector2(0, -7), Vector2(7, 5), Vector2(-7, 5)])
	draw_colored_polygon(tri, Palette.WARNING)
	draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), Palette.OUTLINE, 1.0)
	draw_rect(Rect2(-0.5, -3, 1.5, 4), Palette.OUTLINE)
	draw_rect(Rect2(-0.5, 2.5, 1.5, 1.5), Palette.OUTLINE)
	# Глазки: испуганные, когда страшно.
	var scared := scared_left > 0.0 or lit
	for s in [-1.0, 1.0]:
		var e := Vector2(s * 4.0, -h.y + 9)
		draw_circle(e, 2.6 if scared else 1.8, Palette.WHITE)
		draw_circle(e + Vector2(0, 0.5), 1.0, Palette.OUTLINE)
	if scared_left > 0.0 and not lit:
		draw_circle(Vector2(h.x + 3, -h.y + 4 + fmod(_t * 20.0, 6.0)), 1.8, Color("7ec8f0"))
	if lit:
		_draw_fuse(Vector2(0, -h.y), k)

func _draw_crate(lit: bool, k: float) -> void:
	var h := size / 2.0
	var r := Rect2(-h, size)
	draw_rect(r.grow(1.0), Palette.OUTLINE)
	var c := Palette.DYN_CRATE
	if lit and sin(_t * lerpf(8.0, 30.0, k)) > 0.3:
		c = c.lerp(Palette.WHITE, 0.5)
	draw_rect(r, c)
	draw_rect(Rect2(-h.x, -h.y, size.x, 3), Palette.DYN_CRATE_DARK)
	draw_rect(Rect2(-h.x, h.y - 3, size.x, 3), Palette.DYN_CRATE_DARK)
	draw_line(Vector2(-h.x, -h.y), Vector2(h.x, h.y), Palette.DYN_CRATE_DARK, 2.0)
	# Торчащие шашки — понятно без слов, что внутри.
	for i in 3:
		var x := -9.0 + i * 7.0
		draw_rect(Rect2(x - 2.5, -h.y - 7, 5, 9), Palette.OUTLINE)
		draw_rect(Rect2(x - 1.5, -h.y - 6, 3, 8), Palette.DYNAMITE)
		draw_line(Vector2(x, -h.y - 7), Vector2(x + 1, -h.y - 10), Palette.OUTLINE, 1.0)
	if lit:
		_draw_fuse(Vector2(0, -h.y - 10), k)

func _draw_fuse(top: Vector2, k: float) -> void:
	draw_line(top, top + Vector2(3, -5), Palette.OUTLINE, 1.5)
	var spark := top + Vector2(3, -5) + Vector2(randf_range(-1.5, 1.5), randf_range(-1.5, 1.5))
	draw_circle(spark, 2.0 + 1.5 * k, Color("ffd66b"))
	draw_circle(spark, 1.0, Palette.WHITE)
