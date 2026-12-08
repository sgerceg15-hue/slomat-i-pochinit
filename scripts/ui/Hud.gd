## Подсказка внизу экрана: в каком режиме игра и какие кнопки нажимать,
## плюс короткое сообщение посередине, когда режим меняется.
## Этап 6: слева вверху общий запас — шашки, дерево, камень (значки и цифры,
## без слов). Число мигает, когда меняется.
## Этап 10: справа под монетами — секреты комнаты (сундучок и точки).
## Этап 9: под запасом — «Моральное состояние» обоих героев: лицо (4 настроения:
## улыбка до ушей, улыбка, тревога с каплей пота, слёзы), полоска цвета каски героя.
## При низкой морали лицо плачет, а под шкалой растёт лужица. «Уволенный» герой —
## лицо с крестиками и часики до «приёма на работу». Только значки, без слов.
class_name Hud
extends CanvasLayer

const TOAST_TIME := 2.0

var party: Party
var _hint: Label
var _toast: Label
var _toast_time := 0.0
var stock: Stock
var _stock_bar: Control
var _blink := {}
var budget: Budget
var _budget_bar: Control
var morale: Morale
var _morale_bar: Control
var _shake := {}
var _puddle := 0.0
## Этап 10: секреты комнаты — значок-сундучок и точки (найдено / всего).
var secrets: Secrets
var _secret_bar: Control
var _time := 0.0

func _ready() -> void:
	layer = 10
	_hint = _make_label(10)
	_hint.anchor_left = 0.0
	_hint.anchor_right = 1.0
	_hint.anchor_top = 1.0
	_hint.anchor_bottom = 1.0
	_hint.offset_top = -17
	_hint.offset_bottom = -2
	_hint.modulate.a = 0.85
	_toast = _make_label(16)
	_toast.anchor_left = 0.0
	_toast.anchor_right = 1.0
	_toast.offset_top = 40
	_toast.offset_bottom = 64
	_toast.visible = false

func _make_label(size: int) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Palette.WHITE)
	l.add_theme_color_override("font_outline_color", Palette.OUTLINE)
	l.add_theme_constant_override("outline_size", 3)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l

func setup(p: Party) -> void:
	party = p
	party.mode_changed.connect(func(coop): toast("toast_coop" if coop else "toast_solo"))
	party.stay_changed.connect(func(staying): toast("toast_stay" if staying else "toast_follow"))
	_refresh()

## Показать сообщение посередине на пару секунд.
func toast(key: String) -> void:
	_toast.text = Strings.get_text(key)
	_toast.visible = true
	_toast_time = TOAST_TIME
	_refresh()

## Показать общий запас (значки рисует ResourceDrops.draw_icon).
func setup_stock(st: Stock) -> void:
	stock = st
	_stock_bar = Control.new()
	_stock_bar.position = Vector2(6, 6)
	_stock_bar.size = Vector2(200, 20)
	_stock_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stock_bar.draw.connect(_draw_stock)
	add_child(_stock_bar)
	stock.changed.connect(func(kind, _n):
		_blink[kind] = 0.6
		_stock_bar.queue_redraw())

## Этап 6б: справа вверху «Бюджет» — отчётные монеты и штрафы (значки и цифры).
func setup_budget(b: Budget) -> void:
	budget = b
	_budget_bar = Control.new()
	_budget_bar.anchor_left = 1.0
	_budget_bar.anchor_right = 1.0
	_budget_bar.offset_left = -102
	_budget_bar.offset_right = -6
	_budget_bar.offset_top = 6
	_budget_bar.offset_bottom = 26
	_budget_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_budget_bar.draw.connect(_draw_budget)
	add_child(_budget_bar)
	budget.coins_changed.connect(func(_n):
		_blink["coins"] = 0.6
		_budget_bar.queue_redraw())
	budget.fined.connect(func(_r, _a, _t):
		_blink["fines"] = 0.6
		_budget_bar.queue_redraw())

## Этап 9: шкалы морали под запасом (слева вверху).
func setup_morale(m: Morale) -> void:
	morale = m
	_morale_bar = Control.new()
	_morale_bar.position = Vector2(6, 30)
	_morale_bar.size = Vector2(120, 52)
	_morale_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_morale_bar.draw.connect(_draw_morale)
	add_child(_morale_bar)
	morale.hurt.connect(func(h, _a, _c): _shake[h] = 0.35)
	morale.shielded.connect(func(h, _c): _shake[h] = 0.2)

## Этап 10: справа вверху под «Бюджетом» — секреты: сундучок и по точке на каждый
## тайник комнаты (найденный загорается). Нет секретов — ничего не показываем.
func setup_secrets(s: Secrets) -> void:
	secrets = s
	_secret_bar = Control.new()
	_secret_bar.anchor_left = 1.0
	_secret_bar.anchor_right = 1.0
	_secret_bar.offset_left = -102
	_secret_bar.offset_right = -6
	_secret_bar.offset_top = 30
	_secret_bar.offset_bottom = 50
	_secret_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_secret_bar.draw.connect(_draw_secrets)
	add_child(_secret_bar)
	secrets.found.connect(func(_i, _h): _blink["secrets"] = 1.2)

## Найдено секретов и всего (для автотестов): "1/2"; пусто, если секретов нет.
func secrets_text() -> String:
	if secrets == null or secrets.total() == 0:
		return ""
	return "%d/%d" % [secrets.found_count(), secrets.total()]

func _draw_secrets() -> void:
	if secrets == null or secrets.total() == 0:
		return
	var n := secrets.total()
	var w := 26.0 + n * 10.0
	var x0 := 96.0 - w
	_secret_bar.draw_rect(Rect2(x0, 0, w, 20), Color(Palette.OUTLINE, 0.55))
	var blink: bool = _blink.get("secrets", 0.0) > 0.0 and fmod(_blink["secrets"], 0.2) < 0.1
	Secrets.draw_icon(_secret_bar, Vector2(x0 + 12, 13), 1.0, secrets.found_count() > 0 and not blink, _time)
	for i in n:
		var lit := i < secrets.found_count()
		var c := Vector2(x0 + 26 + i * 10, 10)
		_secret_bar.draw_circle(c, 4.0, Palette.OUTLINE)
		_secret_bar.draw_circle(c, 3.0, Palette.SECRET_GLINT if lit else Color(0.3, 0.3, 0.35))

## Настроение по шкале: "grin" > 75, "smile" > 50, "worried" > 25, "cry" > 0, "fired".
static func mood(value: float, is_fired: bool = false) -> String:
	if is_fired or value <= 0.0:
		return "fired"
	if value > 75.0:
		return "grin"
	if value > 50.0:
		return "smile"
	if value > 25.0:
		return "worried"
	return "cry"

## Настроения обоих героев (для автотестов).
func morale_moods() -> Array:
	var out := []
	if morale != null:
		for h in morale.heroes:
			out.append(mood(morale.value(h), morale.is_fired(h)))
	return out

## Глубина лужицы под шкалой (0 — нет).
func puddle_level() -> float:
	return _puddle

func _draw_morale() -> void:
	if morale == null:
		return
	var y := 0.0
	for h in morale.heroes:
		var v := morale.value(h)
		var fired := morale.is_fired(h)
		var m := mood(v, fired)
		var sh: float = _shake.get(h, 0.0)
		var jig := Vector2(sin(_time * 70.0) * 2.0 * sh / 0.35, 0) if sh > 0.0 else Vector2.ZERO
		_morale_bar.draw_rect(Rect2(0, y, 104, 22), Color(Palette.OUTLINE, 0.55))
		# Чей это герой: полоска цвета его каски слева.
		var helmet := Palette.DEMOLISHER_HELMET if h is Demolisher else Palette.BUILDER_HELMET
		if h.visual != null and "placeholder_helmet" in h.visual:
			helmet = h.visual.placeholder_helmet
		_morale_bar.draw_rect(Rect2(1, y + 1, 3, 20), helmet)
		draw_face(_morale_bar, Vector2(15, y + 11) + jig, 8.0, m, _time)
		# Полоска морали.
		var bar := Rect2(27, y + 7, 72, 8)
		_morale_bar.draw_rect(bar.grow(1), Palette.OUTLINE)
		_morale_bar.draw_rect(bar, Color(0.2, 0.18, 0.22))
		if fired:
			# Часики: сколько осталось до «приёма на работу».
			var k := 1.0 - morale.respawn_left(h) / Morale.RESPAWN_TIME
			var c := Vector2(bar.position.x + bar.size.x / 2.0, y + 11)
			_morale_bar.draw_circle(c, 7.0, Palette.OUTLINE)
			_morale_bar.draw_circle(c, 6.0, Palette.WHITE)
			_morale_bar.draw_arc(c, 3.0, -PI / 2.0, -PI / 2.0 + TAU * k, 16, Palette.FOLDER_DARK, 6.0)
		else:
			var col := Palette.MORALE_GOOD if v > 50.0 else (Palette.MORALE_MID if v > 25.0 else Palette.MORALE_LOW)
			if sh > 0.0 and fmod(sh, 0.1) < 0.05:
				col = Palette.WHITE
			_morale_bar.draw_rect(Rect2(bar.position, Vector2(bar.size.x * v / Morale.MAX, bar.size.y)), col)
		y += 26.0
	# Лужица слёз под шкалой.
	if _puddle > 0.02:
		var p := Vector2(16, y + 2)
		_morale_bar.draw_set_transform(p, 0.0, Vector2(1.0, 0.3))
		_morale_bar.draw_circle(Vector2.ZERO, 14.0 * _puddle, Color(Palette.TEAR, 0.75))
		_morale_bar.draw_circle(Vector2(-3, -2), 5.0 * _puddle, Color(1, 1, 1, 0.35))
		_morale_bar.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

## Лицо-значок морали (рисуется и в HUD, и где понадобится ещё).
static func draw_face(ci: CanvasItem, at: Vector2, r: float, m: String, time: float) -> void:
	ci.draw_circle(at, r + 1.0, Palette.OUTLINE)
	ci.draw_circle(at, r, Palette.FACE if m != "fired" else Palette.DUST)
	var e := r * 0.38
	match m:
		"fired":
			for s in [-1.0, 1.0]:
				var c := at + Vector2(s * e, -r * 0.2)
				ci.draw_line(c + Vector2(-2, -2), c + Vector2(2, 2), Palette.OUTLINE, 1.5)
				ci.draw_line(c + Vector2(-2, 2), c + Vector2(2, -2), Palette.OUTLINE, 1.5)
			ci.draw_line(at + Vector2(-r * 0.35, r * 0.45), at + Vector2(r * 0.35, r * 0.45), Palette.OUTLINE, 1.5)
		_:
			for s in [-1.0, 1.0]:
				ci.draw_rect(Rect2(at + Vector2(s * e - 1.0, -r * 0.35), Vector2(2, 2.5)), Palette.OUTLINE)
			match m:
				"grin":
					ci.draw_arc(at + Vector2(0, r * 0.05), r * 0.55, 0.15, PI - 0.15, 10, Palette.OUTLINE, 1.8)
					ci.draw_line(at + Vector2(-r * 0.5, r * 0.2), at + Vector2(r * 0.5, r * 0.2), Palette.OUTLINE, 1.2)
				"smile":
					ci.draw_arc(at + Vector2(0, r * 0.1), r * 0.4, 0.4, PI - 0.4, 8, Palette.OUTLINE, 1.5)
				"worried":
					ci.draw_line(at + Vector2(-r * 0.35, r * 0.45), at + Vector2(r * 0.35, r * 0.35), Palette.OUTLINE, 1.5)
					# Капля пота.
					var d := at + Vector2(r * 0.85, -r * 0.6 + fmod(time * 6.0, 4.0))
					ci.draw_circle(d, 2.0, Palette.TEAR)
				"cry":
					ci.draw_arc(at + Vector2(0, r * 0.75), r * 0.38, PI + 0.4, TAU - 0.4, 8, Palette.OUTLINE, 1.5)
					# Слёзы капают.
					for s in [-1.0, 1.0]:
						var drop := fmod(time * 1.8 + (0.5 if s > 0 else 0.0), 1.0)
						ci.draw_circle(at + Vector2(s * e, -r * 0.1 + drop * r * 1.4), 1.6, Palette.TEAR)

func budget_text() -> String:
	if budget == null:
		return ""
	return "%d %d" % [budget.coins, budget.fines]

func _draw_budget() -> void:
	var font := ThemeDB.fallback_font
	var x := 0.0
	for key in ["coins", "fines"]:
		_budget_bar.draw_rect(Rect2(x, 0, 44, 20), Color(Palette.OUTLINE, 0.55))
		if key == "coins":
			Budget.draw_coin(_budget_bar, Vector2(x + 11, 10))
		else:
			Budget.draw_fine(_budget_bar, Vector2(x + 11, 11))
		var n: int = budget.coins if key == "coins" else budget.fines
		var col := Palette.WHITE
		if _blink.get(key, 0.0) > 0.0 and fmod(_blink[key], 0.2) < 0.1:
			col = Palette.FINE if key == "fines" else Palette.EXIT
		_budget_bar.draw_string_outline(font, Vector2(x + 22, 15), str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 3, Palette.OUTLINE)
		_budget_bar.draw_string(font, Vector2(x + 22, 15), str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
		x += 48.0

func stock_text() -> String:
	if stock == null:
		return ""
	return "%d %d %d" % [stock.count("dynamite"), stock.count("wood"), stock.count("stone")]

func _draw_stock() -> void:
	var x := 0.0
	var font := ThemeDB.fallback_font
	for kind in Stock.KINDS:
		_stock_bar.draw_rect(Rect2(x, 0, 44, 20), Color(Palette.OUTLINE, 0.55))
		ResourceDrops.draw_icon(_stock_bar, kind, Vector2(x + 11, 10), 1.0)
		var col := Palette.WHITE
		if _blink.get(kind, 0.0) > 0.0 and fmod(_blink[kind], 0.2) < 0.1:
			col = Palette.EXIT
		_stock_bar.draw_string_outline(font, Vector2(x + 22, 15), str(stock.count(kind)), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 3, Palette.OUTLINE)
		_stock_bar.draw_string(font, Vector2(x + 22, 15), str(stock.count(kind)), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
		x += 48.0

func _process(delta: float) -> void:
	_time += delta
	if _morale_bar != null:
		for k in _shake.keys():
			_shake[k] -= delta
			if _shake[k] <= 0.0:
				_shake.erase(k)
		# Лужица растёт, пока кто-то плачет (мораль 25 и ниже), и высыхает потом.
		var crying := false
		for h in morale.heroes:
			if mood(morale.value(h), morale.is_fired(h)) == "cry":
				crying = true
		_puddle = clampf(_puddle + delta * (0.25 if crying else -0.15), 0.0, 1.0)
		_morale_bar.queue_redraw()
	if not _blink.is_empty() and _stock_bar != null:
		for k in _blink.keys():
			_blink[k] -= delta
			if _blink[k] <= 0.0:
				_blink.erase(k)
		_stock_bar.queue_redraw()
		if _budget_bar != null:
			_budget_bar.queue_redraw()
		if _secret_bar != null:
			_secret_bar.queue_redraw()
	if _toast_time > 0.0:
		_toast_time -= delta
		_toast.modulate.a = clampf(_toast_time / 0.5, 0.0, 1.0)
		if _toast_time <= 0.0:
			_toast.visible = false

func _refresh() -> void:
	if party != null:
		_hint.text = Strings.get_text("hud_coop" if party.is_coop() else "hud_solo")

func hint_text() -> String:
	return _hint.text

## Этап 15: шкала «Индекс Обрушения» вверху посередине.
var gauge: CollapseGauge

func setup_index(l: CollapseIndexLogic) -> void:
	gauge = CollapseGauge.new()
	gauge.setup(l)
	gauge.anchor_left = 0.5
	gauge.anchor_right = 0.5
	gauge.offset_left = -32
	gauge.offset_right = 32
	gauge.offset_top = 2
	gauge.offset_bottom = 38
	add_child(gauge)

