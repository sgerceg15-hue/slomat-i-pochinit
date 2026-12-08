## Этап 15. Общие рисунки интерфейса (заглушки кодом до арта): подписи с обводкой
## и пиктограммы кнопок. Все функции статические и рисуют на любом CanvasItem,
## поэтому их используют и меню, и пауза, и настройки, и экран загрузки.
## Когда придёт арт, пиктограммы заменяются картинками с теми же именами.
class_name UiDraw
extends RefCounted

const ICONS := ["helmet", "gear", "door", "play", "restart", "home", "speaker", "notes", "bang",
	"screen", "back", "pickaxe", "dynamite", "build", "jump", "switch", "stay", "coop"]

## Надпись с обводкой (GDD 9: «экранные надписи с обводкой»), центр — at.
static func text(ci: CanvasItem, at: Vector2, s: String, size: int = 12, col: Color = Palette.WHITE, outline: bool = true) -> void:
	var font := ThemeDB.fallback_font
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var p := at + Vector2(-w / 2.0, size * 0.35)
	if outline:
		ci.draw_string_outline(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, Palette.OUTLINE)
	ci.draw_string(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)

## Доска-кнопка: деревянная табличка с тёмной каймой; focus — подсвечена.
static func board(ci: CanvasItem, r: Rect2, focus: bool, col: Color = Palette.WOOD) -> void:
	ci.draw_rect(r.grow(2), Palette.OUTLINE)
	ci.draw_rect(r, col.lightened(0.15) if focus else col)
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x, 3)), col.lightened(0.3))
	for i in 2:
		var y := r.position.y + r.size.y * (0.35 + 0.3 * i)
		ci.draw_line(Vector2(r.position.x + 6, y), Vector2(r.end.x - 6, y), col.darkened(0.2), 1.0)
	if focus:
		ci.draw_rect(r.grow(4), Palette.COIN, false, 2.0)

## Пиктограмма kind в точке at размера s (s = 1 — около 16 пикселей).
static func icon(ci: CanvasItem, kind: String, at: Vector2, s: float = 1.0, t: float = 0.0, col: Color = Palette.WHITE) -> void:
	match kind:
		"helmet":
			ci.draw_circle(at + Vector2(0, 2) * s, 8.5 * s, Palette.OUTLINE)
			ci.draw_circle(at + Vector2(0, 2) * s, 7.5 * s, Palette.BUILDER_HELMET)
			ci.draw_rect(Rect2(at + Vector2(-11, 2) * s, Vector2(22, 4) * s), Palette.BUILDER_HELMET.darkened(0.2))
			ci.draw_circle(at + Vector2(0, -3) * s, 2.5 * s, Palette.LAMP_GLOW)
		"gear":
			for i in 8:
				var a := TAU * i / 8.0 + t
				ci.draw_rect(Rect2(at + Vector2(cos(a), sin(a)) * 7.0 * s - Vector2(2.5, 2.5) * s, Vector2(5, 5) * s), col)
			ci.draw_circle(at, 6.5 * s, col)
			ci.draw_circle(at, 2.5 * s, Palette.OUTLINE)
		"door":
			ci.draw_rect(Rect2(at + Vector2(-6, -9) * s, Vector2(12, 18) * s), Palette.OUTLINE)
			ci.draw_rect(Rect2(at + Vector2(-5, -8) * s, Vector2(10, 17) * s), Palette.DOOR)
			ci.draw_circle(at + Vector2(3, 1) * s, 1.3 * s, Palette.COIN)
			# Стрелка «наружу».
			ci.draw_line(at + Vector2(7, 0) * s, at + Vector2(13, 0) * s, col, 2.0 * s)
			ci.draw_colored_polygon(PackedVector2Array([at + Vector2(15, 0) * s, at + Vector2(11, -3) * s, at + Vector2(11, 3) * s]), col)
		"play":
			ci.draw_colored_polygon(PackedVector2Array([at + Vector2(-5, -8) * s, at + Vector2(8, 0) * s, at + Vector2(-5, 8) * s]), col)
		"restart":
			ci.draw_arc(at, 7.0 * s, 0.6, TAU - 0.2, 20, col, 2.5 * s)
			var tip := at + Vector2(cos(0.6), sin(0.6)) * 7.0 * s
			ci.draw_colored_polygon(PackedVector2Array([tip + Vector2(-4, -3) * s, tip + Vector2(4, -3) * s, tip + Vector2(0, 3) * s]), col)
		"home":
			ci.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -9) * s, at + Vector2(9, -1) * s, at + Vector2(-9, -1) * s]), col)
			ci.draw_rect(Rect2(at + Vector2(-6, -1) * s, Vector2(12, 9) * s), col)
			ci.draw_rect(Rect2(at + Vector2(-2, 3) * s, Vector2(4, 5) * s), Palette.OUTLINE)
		"speaker", "notes", "bang":
			if kind == "speaker":
				ci.draw_rect(Rect2(at + Vector2(-8, -3) * s, Vector2(5, 6) * s), col)
				ci.draw_colored_polygon(PackedVector2Array([at + Vector2(-3, -3) * s, at + Vector2(3, -8) * s, at + Vector2(3, 8) * s, at + Vector2(-3, 3) * s]), col)
				for i in 2:
					ci.draw_arc(at + Vector2(3, 0) * s, (5.0 + 4.0 * i) * s, -0.8, 0.8, 8, col, 1.5 * s)
			elif kind == "notes":
				for i in 2:
					var p := at + Vector2(-5 + i * 9, 5 - i * 2) * s
					ci.draw_circle(p, 3.0 * s, col)
					ci.draw_line(p + Vector2(2.5, 0) * s, p + Vector2(2.5, -11) * s, col, 1.5 * s)
				ci.draw_line(at + Vector2(-2.5, -6) * s, at + Vector2(6.5, -8) * s, col, 2.0 * s)
			else:
				# «Бах»: звёздочка-взрыв.
				var pts := PackedVector2Array()
				for i in 16:
					var a := TAU * i / 16.0
					pts.append(at + Vector2(cos(a), sin(a)) * (9.0 if i % 2 == 0 else 4.5) * s)
				ci.draw_colored_polygon(pts, Palette.LAMP_GLOW)
				ci.draw_circle(at, 3.0 * s, Palette.SPARK)
		"screen":
			ci.draw_rect(Rect2(at + Vector2(-9, -7) * s, Vector2(18, 13) * s), col, false, 2.0 * s)
			for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
				var p: Vector2 = at + Vector2(c.x * 6, c.y * 4 - 0.5) * s
				ci.draw_line(p, p + Vector2(c.x * 3, 0) * s, col, 1.5 * s)
				ci.draw_line(p, p + Vector2(0, c.y * 3) * s, col, 1.5 * s)
		"back":
			ci.draw_line(at + Vector2(-7, 0) * s, at + Vector2(8, 0) * s, col, 2.5 * s)
			ci.draw_colored_polygon(PackedVector2Array([at + Vector2(-9, 0) * s, at + Vector2(-3, -6) * s, at + Vector2(-3, 6) * s]), col)
		"pickaxe":
			ci.draw_line(at + Vector2(-6, 7) * s, at + Vector2(4, -3) * s, Palette.WOOD, 2.5 * s)
			ci.draw_arc(at + Vector2(6, 2) * s, 8.0 * s, -2.6, -0.6, 8, Palette.STONE.lightened(0.4), 2.5 * s)
		"dynamite":
			ci.draw_rect(Rect2(at + Vector2(-7, -3) * s, Vector2(14, 7) * s), Palette.DYNAMITE)
			ci.draw_line(at + Vector2(7, 0) * s, at + Vector2(10, -5) * s, Palette.ROPE, 1.5 * s)
			ci.draw_circle(at + Vector2(10, -6) * s, 2.0 * s, Palette.LAMP_GLOW if fmod(t * 6.0, 1.0) < 0.6 else Palette.SPARK)
		"build":
			ci.draw_rect(Rect2(at + Vector2(-2, -8) * s, Vector2(4, 16) * s), Palette.WOOD)
			ci.draw_rect(Rect2(at + Vector2(-8, -9) * s, Vector2(16, 4) * s), Palette.WOOD_DARK)
			ci.draw_circle(at + Vector2(0, -11) * s, 4.0 * s, Palette.BUILDER_HELMET)
		"jump":
			ci.draw_line(at + Vector2(0, 8) * s, at + Vector2(0, -6) * s, col, 2.5 * s)
			ci.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -10) * s, at + Vector2(-5, -4) * s, at + Vector2(5, -4) * s]), col)
		"switch":
			ci.draw_arc(at, 7.0 * s, -PI * 0.9, -PI * 0.1, 10, col, 2.0 * s)
			ci.draw_arc(at, 7.0 * s, PI * 0.1, PI * 0.9, 10, col, 2.0 * s)
			ci.draw_colored_polygon(PackedVector2Array([at + Vector2(7, -1) * s, at + Vector2(3, -5) * s, at + Vector2(10, -5) * s]), col)
			ci.draw_colored_polygon(PackedVector2Array([at + Vector2(-7, 1) * s, at + Vector2(-3, 5) * s, at + Vector2(-10, 5) * s]), col)
		"stay":
			ci.draw_rect(Rect2(at + Vector2(-6, -7) * s, Vector2(12, 14) * s), col, false, 2.0 * s)
			ci.draw_rect(Rect2(at + Vector2(-2, -4) * s, Vector2(4, 8) * s), col)
		"coop":
			for i in 2:
				var p := at + Vector2(-5 + i * 10, 0) * s
				ci.draw_circle(p + Vector2(0, -4) * s, 3.5 * s, Palette.SKIN)
				ci.draw_rect(Rect2(p + Vector2(-3.5, 0) * s, Vector2(7, 8) * s), Palette.DEMOLISHER_BODY if i == 0 else Palette.BUILDER_BODY)

## Клавиша-колпачок с буквой (для схемы управления в паузе).
static func keycap(ci: CanvasItem, at: Vector2, label: String, w: float = 18.0) -> void:
	var r := Rect2(at - Vector2(w / 2.0, 9), Vector2(w, 18))
	ci.draw_rect(r.grow(1), Palette.OUTLINE)
	ci.draw_rect(r, Palette.PAPER)
	ci.draw_rect(Rect2(r.position + Vector2(0, r.size.y - 3), Vector2(r.size.x, 3)), Palette.PAPER.darkened(0.25))
	if label == "up":   # стрелка вверх рисуется, а не буквой (не во всех шрифтах есть «↑»)
		ci.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -6), at + Vector2(-5, 2), at + Vector2(5, 2)]), Palette.OUTLINE)
		return
	text(ci, at + Vector2(0, -1), label, 9, Palette.OUTLINE, false)

## Простой «человечек»-герой (заглушка) в точке ног at: body — цвет одежды, helmet — каски.
static func hero(ci: CanvasItem, at: Vector2, body: Color, helmet: Color, s: float = 1.0, sit: bool = false) -> void:
	var h := 0.0 if not sit else 8.0
	ci.draw_rect(Rect2(at + Vector2(-6, -22 + h) * s, Vector2(12, 16 - h * 0.5) * s), body)
	if not sit:
		ci.draw_rect(Rect2(at + Vector2(-5, -6) * s, Vector2(4, 6) * s), Palette.OUTLINE)
		ci.draw_rect(Rect2(at + Vector2(1, -6) * s, Vector2(4, 6) * s), Palette.OUTLINE)
	else:
		ci.draw_rect(Rect2(at + Vector2(-6, -4) * s, Vector2(14, 4) * s), Palette.OUTLINE)
	ci.draw_circle(at + Vector2(0, -28 + h) * s, 6.5 * s, Palette.SKIN)
	ci.draw_circle(at + Vector2(0, -32 + h) * s, 6.5 * s, helmet)
	ci.draw_rect(Rect2(at + Vector2(-8, -32 + h) * s, Vector2(16, 3) * s), helmet.darkened(0.2))
	ci.draw_circle(at + Vector2(2.5, -27 + h) * s, 1.0 * s, Palette.OUTLINE)
