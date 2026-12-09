## Этап 15. Рисунок отчёта об эффективности (GDD 7D) — по состоянию из
## scripts/logic/ReportLogic.gd. Только пиктограммы и цифры:
##   слева — столбик «обрушено» (под ним рухнувший блок) и линия «план» с флажком;
##   справа — звёзды (лишние осыпаются), монеты, штрафы, секреты;
##   в углу — Подрывник раздувается от гордости, Строитель закрывает лицо;
##   в конце — печать «палец вверх» (при одной звезде палец ломается).
## Рисует на любом CanvasItem (RoomFlow передаёт свой экранный слой).
class_name ReportCard
extends RefCounted

static func draw(ci: CanvasItem, size: Vector2, rep: ReportLogic, t: float, time: float, secrets: Secrets = null) -> void:
	var s := rep.state_at(t)
	var stats := rep.stats
	var c := size / 2.0
	var pop := clampf(t / 0.25, 0.0, 1.0)
	# Документ.
	var doc := Rect2(c - Vector2(150, 92) * pop, Vector2(300, 184) * pop)
	if pop < 1.0:
		ci.draw_rect(doc, Palette.PAPER)
		return
	# Лист на планшете (PixelLab, art/screens/report_board.png); без картинки — простой лист.
	if not ScreenArt.stretch(ci, "report_board", doc.grow_individual(14, 30, 14, 14)):
		ci.draw_rect(doc.grow(2), Palette.OUTLINE)
		ci.draw_rect(doc, Palette.PAPER)
	for i in 3:
		ci.draw_line(doc.position + Vector2(160, 30 + i * 8), doc.position + Vector2(286, 30 + i * 8), Palette.PAPER.darkened(0.15), 1.0)
	# --- Столбик «обрушено» против линии «план».
	var base := doc.position + Vector2(70, 160)
	var plan_h := 100.0
	var plan_y := base.y - plan_h
	ci.draw_line(base + Vector2(-40, 0), base + Vector2(60, 0), Palette.OUTLINE, 2.0)
	_dashed(ci, Vector2(base.x - 40, plan_y), Vector2(base.x + 60, plan_y), Palette.NO_BLAST)
	_flag(ci, Vector2(base.x + 52, plan_y), time)
	var h: float = s.bar * plan_h
	var bar := Rect2(Vector2(base.x - 14, base.y - h), Vector2(28, h))
	if s.escape > 0.0:
		# Пробил линию плана и улетает за рамку.
		var fly: float = s.escape * s.escape * 260.0
		bar.position.y -= fly
		ci.draw_line(Vector2(base.x - 16, plan_y), Vector2(base.x - 6, plan_y - 6), Palette.OUTLINE, 2.0)
		ci.draw_line(Vector2(base.x + 16, plan_y), Vector2(base.x + 6, plan_y - 5), Palette.OUTLINE, 2.0)
		for i in 5:
			var q := fmod(s.escape + i * 0.2, 1.0)
			ci.draw_circle(Vector2(base.x + (i - 2) * 6, plan_y + 4 + q * 10), 2.0 + q * 2.0, Color(Palette.DUST, 1.0 - q))
	if bar.size.y > 0.5 and bar.end.y > doc.position.y - 200:
		ci.draw_rect(bar.grow(1.5), Palette.OUTLINE)
		ci.draw_rect(bar, Palette.STONE)
		ci.draw_rect(Rect2(bar.position, Vector2(6, bar.size.y)), Palette.STONE.lightened(0.25))
	# Под столбиком — рухнувший блок, цифра обрушенного.
	_rubble(ci, base + Vector2(0, 12))
	UiDraw.text(ci, base + Vector2(-34, -10), str(int(stats.get("destroyed", 0))), 11, Palette.OUTLINE, false)
	# --- Звёзды.
	var star_c := doc.position + Vector2(222, 64)
	for i in 3:
		var p := star_c + Vector2((i - 1) * 32.0, 0)
		var lit: bool = i < s.stars_lit
		if i == s.stars_lit and s.crumbling > 0.0:
			# Эта звезда осыпается: падает, крутится, бледнеет.
			var k: float = s.crumbling
			_star(ci, p + Vector2(k * 10.0, k * k * 90.0), 12.0 * (1.0 - k * 0.5), true, k * 4.0, 1.0 - k)
			continue
		_star(ci, p, 12.0, lit, 0.0, 1.0)
	# --- Монеты, штрафы, секреты.
	var row := doc.position + Vector2(180, 104)
	Budget.draw_coin(ci, row, 1.3, time)
	UiDraw.text(ci, row + Vector2(20, 0), str(int(stats.get("coins", 0))), 13, Palette.OUTLINE, false)
	Budget.draw_fine(ci, row + Vector2(64, 0), 1.3)
	UiDraw.text(ci, row + Vector2(84, 0), str(int(stats.get("fines", 0))), 13, Palette.OUTLINE, false)
	var total := int(stats.get("secrets_total", 0))
	if total > 0:
		var sp := doc.position + Vector2(180, 134)
		Secrets.draw_icon(ci, sp, 1.1, int(stats.get("secrets_found", 0)) > 0, time)
		for i in total:
			var d := sp + Vector2(20 + i * 14, -4)
			ci.draw_circle(d, 5.0, Palette.OUTLINE)
			ci.draw_circle(d, 4.0, Palette.SECRET_GLINT if i < int(stats.get("secrets_found", 0)) else Color(0.6, 0.6, 0.65))
	# --- Герои в углу документа.
	var corner := doc.position + Vector2(doc.size.x + 28, doc.size.y)
	var g := corner + Vector2(-4, 46)
	# С артом герои стоят рядом справа от листа: Бахлан раздувается, Гвоздев хватается за голову.
	var feet := doc.end + Vector2(44, 6)
	if ScreenArt.hero(ci, "bahlan", "idle", int(time * 12.5), feet, -1, 1.0 + s.puff * 0.3):
		ScreenArt.hero(ci, "gvozdev", "hurt" if s.facepalm else "idle", 3 if s.facepalm else int(time * 12.5), feet + Vector2(52, 0), -1)
		_stamp(ci, doc, s, t, rep)
		return
	ci.draw_set_transform(corner + Vector2(0, 0), 0.0, Vector2.ONE * (1.0 + s.puff * 0.45))
	UiDraw.hero(ci, Vector2.ZERO, Palette.DEMOLISHER_BODY, Palette.DEMOLISHER_HELMET, 1.0)
	ci.draw_set_transform(Vector2.ZERO)
	UiDraw.hero(ci, g, Palette.BUILDER_BODY, Palette.BUILDER_HELMET, 1.0)
	if s.facepalm:
		ci.draw_circle(g + Vector2(-3, -28), 3.0, Palette.SKIN)
		ci.draw_circle(g + Vector2(3, -28), 3.0, Palette.SKIN)
	_stamp(ci, doc, s, t, rep)

## Печать «палец вверх».
static func _stamp(ci: CanvasItem, doc: Rect2, s: Dictionary, t: float, rep: ReportLogic) -> void:
	if s.stamp > 0.0:
		var land := doc.position + Vector2(232, 150)
		var p: Vector2 = land + Vector2(0, -(1.0 - s.stamp) * 160.0)
		_thumb(ci, p, s.thumb_broken, t - rep.cfg.stamp_at - rep.cfg.break_after)

static func _dashed(ci: CanvasItem, a: Vector2, b: Vector2, col: Color) -> void:
	var n := int(a.distance_to(b) / 8.0)
	for i in n:
		if i % 2 == 0:
			ci.draw_line(a.lerp(b, float(i) / n), a.lerp(b, float(i + 1) / n), col, 2.0)

static func _flag(ci: CanvasItem, at: Vector2, time: float) -> void:
	ci.draw_line(at, at + Vector2(0, -16), Palette.OUTLINE, 1.5)
	var w := sin(time * 6.0) * 2.0
	ci.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -16), at + Vector2(11, -13 + w), at + Vector2(0, -9)]), Palette.NO_BLAST)

static func _rubble(ci: CanvasItem, at: Vector2) -> void:
	for p in [Vector2(-8, 0), Vector2(2, -2), Vector2(9, 1), Vector2(-2, 4)]:
		ci.draw_rect(Rect2(at + p - Vector2(4, 3), Vector2(8, 6)), Palette.STONE_DARK)

static func _star(ci: CanvasItem, at: Vector2, r: float, lit: bool, rot: float, alpha: float) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var a := -PI / 2.0 + TAU * i / 10.0 + rot
		pts.append(at + Vector2(cos(a), sin(a)) * (r if i % 2 == 0 else r * 0.45))
	var col := Palette.COIN if lit else Color(0.55, 0.55, 0.6)
	ci.draw_colored_polygon(pts, Color(col, alpha))
	pts.append(pts[0])
	ci.draw_polyline(pts, Color(Palette.OUTLINE, alpha), 1.5)

## Печать: красная колодка-оттиск с «пальцем вверх». Сломанный палец отваливается и падает.
static func _thumb(ci: CanvasItem, at: Vector2, broken: bool, since_break: float) -> void:
	ci.draw_rect(Rect2(at + Vector2(-20, -18), Vector2(40, 30)), Color(Palette.STAMP_RED, 0.85), false, 3.0)
	ci.draw_rect(Rect2(at + Vector2(-9, -2), Vector2(16, 12)), Palette.STAMP_RED)   # кулак
	var thumb := Rect2(at + Vector2(-7, -14), Vector2(6, 13))
	if not broken:
		ci.draw_rect(thumb, Palette.STAMP_RED)
	else:
		var k := clampf(since_break, 0.0, 1.0)
		var fall := Vector2(6 * k, 70 * k * k)
		ci.draw_set_transform(thumb.get_center() + fall, k * 2.5)
		ci.draw_rect(Rect2(-thumb.size / 2.0, thumb.size), Color(Palette.STAMP_RED, 1.0 - k))
		ci.draw_set_transform(Vector2.ZERO)
