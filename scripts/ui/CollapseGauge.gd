## Этап 15. Шкала «Индекс Обрушения» в HUD (GDD, раздел 9 и 7J3): полукруглый
## циферблат вверху посередине, зелёный → жёлтый → красный. Стрелка — палочка
## с каской на конце: при росте подпрыгивает и трясётся, на максимуме каска
## улетает вверх и через секунду, кувыркаясь, возвращается на место.
## Число и правила — scripts/logic/CollapseIndexLogic.gd (адаптер в Main.gd).
class_name CollapseGauge
extends Control

const RADIUS := 22.0
const FLY_TIME := 1.2

var logic: CollapseIndexLogic
var _shown := 0.0
var _fly := 0.0
var _time := 0.0

func setup(l: CollapseIndexLogic) -> void:
	logic = l
	mouse_filter = Control.MOUSE_FILTER_IGNORE

## Каска улетает (индекс дошёл до максимума).
func fly_off() -> void:
	_fly = FLY_TIME

func _process(delta: float) -> void:
	if logic == null:
		return
	_time += delta
	_fly = maxf(_fly - delta, 0.0)
	# Стрелка догоняет значение с небольшой «пружиной».
	_shown = lerpf(_shown, logic.fraction(), minf(delta * 6.0, 1.0))
	queue_redraw()

func _draw() -> void:
	if logic == null:
		return
	var c := Vector2(size.x / 2.0, RADIUS + 6.0)
	# Циферблат: три сектора.
	var cols := [Palette.MORALE_GOOD, Palette.MORALE_MID, Palette.MORALE_LOW]
	draw_circle(c, RADIUS + 3.0, Palette.OUTLINE)
	for i in 3:
		var a0 := PI + PI * i / 3.0
		var pts := PackedVector2Array([c])
		for j in 7:
			var a := a0 + PI / 3.0 * j / 6.0
			pts.append(c + Vector2(cos(a), sin(a)) * RADIUS)
		draw_colored_polygon(pts, cols[i])
	draw_rect(Rect2(c + Vector2(-RADIUS - 4, 1), Vector2(RADIUS * 2 + 8, 4)), Palette.OUTLINE)
	# Стрелка: дрожит, пока «кикнули».
	var jitter := sin(_time * 60.0) * 0.08 * (logic.kick / 0.35) if logic.kick > 0.0 else 0.0
	var ang := PI + PI * clampf(_shown, 0.0, 1.0) + jitter
	var tip := c + Vector2(cos(ang), sin(ang)) * (RADIUS - 4.0)
	draw_line(c, tip, Palette.OUTLINE, 3.0)
	draw_line(c, tip, Palette.WHITE, 1.5)
	draw_circle(c, 3.0, Palette.OUTLINE)
	# Каска на конце стрелки: подпрыгивает при росте; на максимуме улетает.
	var hop := absf(sin(_time * 20.0)) * 3.0 if logic.kick > 0.0 else 0.0
	var hp := tip + Vector2(0, -4 - hop)
	var rot := 0.0
	if _fly > 0.0:
		var k := 1.0 - _fly / FLY_TIME
		hp += Vector2(sin(k * 9.0) * 10.0, -sin(k * PI) * 60.0)
		rot = k * TAU * 2.0
	draw_set_transform(hp, rot)
	draw_circle(Vector2.ZERO, 6.0, Palette.OUTLINE)
	draw_circle(Vector2.ZERO, 5.0, Palette.BUILDER_HELMET)
	draw_rect(Rect2(-8, 0, 16, 3), Palette.BUILDER_HELMET.darkened(0.2))
	draw_set_transform(Vector2.ZERO)
