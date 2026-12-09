## Этап 15. Главное меню (GDD, раздел 9 и 7J3): «Начать смену», «Настройки»,
## «Выйти по собственному желанию». Кнопки — деревянные таблички; «Настройки»
## и особенно «Выйти» убегают от курсора мыши (выдыхаются и устают — тогда их
## можно поймать), «Начать смену» — шлагбаум, который поднимается при нажатии.
## С клавиатуры и геймпада (стрелки / крестовина, Enter / A) кнопки не убегают.
## Правила кнопок — scripts/logic/MenuLogic.gd, расположение и числа — data/ui.json.
## Здесь только ввод, рисунок и переходы между сценами.
## Графика (PixelLab, art/screens/): фон — вход в шахту на склоне в сумерках
## (title_bg, растянут в 2 раза), вывеска с названием (title_sign), кнопки —
## деревянные доски (plank), шлагбаум (barrier). Герои — их настоящие анимации
## покоя (HeroVisual). Если картинки нет — прежняя заглушка кодом.
class_name MainMenu
extends Control

const GAME_SCENE := "res://scenes/main.tscn"

var logic: MenuLogic
var settings: SettingsPanel
var _cursor := Vector2.INF
var _time := 0.0
var _sfx: SfxBank
## Последние события логики (для автотестов).
var last_events: Array = []

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	Settings.ensure()
	var cfg := DataFile.section(Settings.UI_FILE, "menu")
	cfg["screen"] = [640, 360]
	logic = MenuLogic.new().configure(cfg)
	_sfx = SfxBank.new().setup(["click", "creak", "squeak", "whoosh", "ding"], -6.0)
	add_child(_sfx)
	settings = SettingsPanel.new()
	add_child(settings)
	settings.closed.connect(func(): _sfx.play("click"))
	# Этап 16: в меню — та же «лифтовая» музыка, пока ещё целая.
	var music := Music.new()
	music.name = "Music"
	add_child(music)
	_add_heroes()
	ScreenFade.reveal(self)

var _heroes: Array[HeroVisual] = []

## Бахлан и Гвоздев у входа в шахту (их анимация покоя из принятого арта).
func _add_heroes() -> void:
	var spots: Array = DataFile.section(Settings.UI_FILE, "menu").get("heroes", [])
	var ids := ["bahlan", "gvozdev"]
	for i in ids.size():
		var hv := HeroVisual.new()
		hv.hero_id = ids[i]
		if i == 1:
			hv.placeholder_body = Palette.BUILDER_BODY
			hv.placeholder_helmet = Palette.BUILDER_HELMET
			hv.placeholder_prop = "hammer"
		else:
			hv.placeholder_prop = "pickaxe"
		var at: Array = spots[i] if i < spots.size() else [90 + i * 460, 342, 1]
		hv.position = Vector2(float(at[0]), float(at[1]))
		add_child(hv)
		hv.set_facing(int(at[2]) if at.size() > 2 else 1)
		hv.play("idle", true)
		_heroes.append(hv)

func _process(delta: float) -> void:
	_time += delta
	if not settings.visible:
		var size := get_viewport_rect().size
		logic.cfg.screen = size
		_handle(logic.tick(delta, _cursor))
	queue_redraw()

func _gui_input(e: InputEvent) -> void:
	if settings.visible:
		return
	if e is InputEventMouseMotion:
		_cursor = e.position
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		_cursor = e.position
		_handle(logic.click(e.position))

func _unhandled_input(e: InputEvent) -> void:
	if settings.visible:
		return
	if e.is_action_pressed("ui_down") or e.is_action_pressed("ui_right"):
		logic.move_focus(1)
		_sfx.play("click", 1.3)
	elif e.is_action_pressed("ui_up") or e.is_action_pressed("ui_left"):
		logic.move_focus(-1)
		_sfx.play("click", 1.3)
	elif e.is_action_pressed("ui_accept") or e.is_action_pressed("p1_jump"):
		_handle(logic.confirm())
	else:
		return
	get_viewport().set_input_as_handled()

## События логики → звук и действия.
func _handle(events: Array) -> void:
	for ev in events:
		last_events.append(ev)
		match ev.type:
			"pressed":
				_sfx.play("creak" if ev.id == "start" else "click", 0.9)
			"tired":
				_sfx.play("squeak", 1.4)
			"action":
				do_action(ev.id)

func do_action(id: String) -> void:
	match id:
		"start":
			start_game()
		"settings":
			settings.open()
		"quit":
			get_tree().quit()

## Новая смена: кампания с первой комнаты, копилка звёзд пустая.
func start_game() -> void:
	var main_script := load("res://scripts/Main.gd")
	main_script.new_run()
	if _leaving:
		return
	_leaving = true
	ScreenFade.cover(self, func(): LoadingScreen.go(get_tree(), GAME_SCENE))

var _leaving := false

# --- Рисунок ----------------------------------------------------------------------------

func _draw() -> void:
	var size := get_viewport_rect().size
	if ScreenArt.has("title_bg"):
		_draw_title_art(size)
	else:
		_draw_title_placeholder(size)
	for i in logic.buttons.size():
		_draw_button(logic.buttons[i], i == logic.focus)

## Фон-картинка, мягкое затемнение снизу (под героями и кнопками) и вывеска.
func _draw_title_art(size: Vector2) -> void:
	ScreenArt.cover(self, "title_bg", size, 2.0)
	ScreenArt.gradient(self, Rect2(Vector2(0, size.y * 0.55), Vector2(size.x, size.y * 0.45)),
		Color(ScreenArt.SHADE, 0.0), Color(ScreenArt.SHADE, 0.45))
	var cfg := DataFile.section(Settings.UI_FILE, "menu")
	var sp: Array = cfg.get("sign", [210, 62])
	var sign_c := Vector2(float(sp[0]), float(sp[1]) + sin(_time * 1.1) * 1.5)
	var t := ScreenArt.tex("title_sign")
	var k := 2.0
	var ss := Vector2(t.get_size()) * k
	var tl := (sign_c - ss / 2.0).round()
	# Верёвки, на которых висит вывеска.
	for x in [0.22, 0.78]:
		draw_line(Vector2(tl.x + ss.x * x, -2), Vector2(tl.x + ss.x * x, tl.y + 10), Palette.ROPE.darkened(0.25), 2.0)
	ScreenArt.blit(self, "title_sign", tl, k)
	# Название — по середине доски (без инструментов по краям).
	var title := Strings.get_text("game_title")
	if title == "game_title":
		title = ProjectSettings.get_setting("application/config/name", "")
	var font := ThemeDB.fallback_font
	var fs := 22
	var w := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var p := Vector2(tl.x + ss.x * 0.53 - w / 2.0, tl.y + ss.y * 0.62)
	draw_string(font, p + Vector2(0, 2), title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(Palette.OUTLINE, 0.25))
	draw_string(font, p, title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("4a2f22"))

func _draw_title_placeholder(size: Vector2) -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Palette.BACKGROUND)
	# Штольня: крепь по краям, лампа качается.
	for x in [40.0, size.x - 40.0]:
		draw_rect(Rect2(Vector2(x - 6, 0), Vector2(12, size.y)), Palette.BG_MID_WOOD)
	draw_rect(Rect2(Vector2(0, 0), Vector2(size.x, 14)), Palette.BG_MID_WOOD)
	var lamp := Vector2(size.x / 2.0 + sin(_time * 1.3) * 10.0, 60)
	draw_line(Vector2(size.x / 2.0, 14), lamp, Palette.LAMP_WIRE, 1.0)
	draw_circle(lamp, 22.0, Color(Palette.LAMP_GLOW, 0.08))
	draw_circle(lamp, 5.0, Palette.LAMP_GLOW)
	var floor_y := size.y - 18.0
	draw_rect(Rect2(Vector2(0, floor_y), Vector2(size.x, 18)), Palette.DIRT_DARK)

func _draw_button(b: Dictionary, focus: bool) -> void:
	var r := logic.rect_of(b)
	var label := Strings.get_text(b.label) if b.label != "" else ""
	if b.style == "barrier":
		_draw_barrier(b, r, focus, label)
		return
	# Убегает — под табличкой мелькают ножки; устала — капля пота.
	if b.fleeing:
		for i in 2:
			var lx := r.position.x + r.size.x * (0.3 + 0.4 * i)
			var leg := sin(_time * 30.0 + i * PI) * 5.0
			draw_line(Vector2(lx, r.end.y), Vector2(lx + leg, r.end.y + 7), Palette.OUTLINE, 2.0)
	if not _plank(r, focus):
		UiDraw.board(self, r, focus)
	UiDraw.icon(self, b.icon, Vector2(r.position.x + 16, r.get_center().y), 0.8, _time)
	UiDraw.text(self, r.get_center() + Vector2(8, 0), label, 12)
	if b.tired > 0.0:
		var d := r.position + Vector2(r.size.x - 4, -4 + fmod(_time * 2.0, 1.0) * 6.0)
		draw_circle(d, 3.0, Palette.WATER_LIGHT)

## «Начать смену» — шлагбаум: полосатая стрела на столбике, поднимается на 80°.
func _draw_barrier(b: Dictionary, r: Rect2, focus: bool, label: String) -> void:
	var pivot := Vector2(r.position.x, r.get_center().y)
	draw_rect(Rect2(pivot + Vector2(-8, -6), Vector2(10, r.size.y / 2.0 + 26)), Palette.STONE_DARK)
	var ang: float = -b.lift * deg_to_rad(80.0)
	draw_set_transform(pivot, ang)
	var arm := Rect2(Vector2(0, -r.size.y / 2.0), r.size)
	var bt := ScreenArt.tex("barrier")
	if bt != null:
		# Стрела из PixelLab: ступица слева, растянута по длине кнопки.
		var h := r.size.y
		draw_texture_rect(bt, Rect2(Vector2(-h * 0.25, -h / 2.0), Vector2(r.size.x + h * 0.25, h)), false)
	else:
		draw_rect(arm.grow(2), Palette.OUTLINE)
		for i in int(r.size.x / 20.0) + 1:
			var seg := Rect2(Vector2(i * 20.0, arm.position.y), Vector2(minf(20.0, r.size.x - i * 20.0), r.size.y))
			draw_rect(seg, Color("b0553f") if i % 2 == 0 else Color("efe6d2"))
	if focus:
		draw_rect(arm.grow(4), Palette.COIN, false, 2.0)
	UiDraw.icon(self, b.icon, Vector2(18, 0), 0.9, _time)
	UiDraw.text(self, Vector2(r.size.x / 2.0 + 10, 0), label, 13)
	draw_set_transform(Vector2.ZERO)
	draw_circle(pivot, 5.0, Palette.OUTLINE)

## Доска-кнопка из картинки plank: края как есть, середина растянута по ширине.
func _plank(r: Rect2, focus: bool) -> bool:
	var t := ScreenArt.tex("plank")
	if t == null:
		return false
	var ts := Vector2(t.get_size())
	var cap := 14.0
	var mod := Color(1.15, 1.1, 1.0) if focus else Color.WHITE
	var y := r.position.y
	var h := r.size.y
	draw_texture_rect_region(t, Rect2(r.position, Vector2(cap, h)), Rect2(Vector2.ZERO, Vector2(cap, ts.y)), mod)
	draw_texture_rect_region(t, Rect2(Vector2(r.position.x + cap, y), Vector2(r.size.x - cap * 2.0, h)),
		Rect2(Vector2(cap, 0), Vector2(ts.x - cap * 2.0, ts.y)), mod)
	draw_texture_rect_region(t, Rect2(Vector2(r.end.x - cap, y), Vector2(cap, h)), Rect2(Vector2(ts.x - cap, 0), Vector2(cap, ts.y)), mod)
	if focus:
		draw_rect(r.grow(3), Color(Palette.COIN, 0.9), false, 2.0)
	return true
