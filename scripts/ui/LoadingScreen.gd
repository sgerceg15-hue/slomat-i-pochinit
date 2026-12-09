## Этап 15. Экран загрузки (GDD 7J3): крот в каске медленно тащит огромную папку
## по бесконечной ленте конвейера — идёт изо всех сил, а лента везёт его назад,
## поэтому он почти не продвигается. Без слов.
## LoadingScreen.go(tree, путь сцены) показывает экран, загружает сцену в фоне
## и переключается на неё не раньше min_time секунд (data/ui.json, раздел loading).
## Графика: за лентой — фон зоны, в которую идут герои (те же слои, что в комнате,
## медленно плывут), крот — прораб из PixelLab (бег), папка — art/screens/folder.png.
## Новая зона — сверху табличка с её значком и номером (точки). Экран мягко
## проявляется из темноты и так же уходит в темноту перед комнатой (ScreenFade).
class_name LoadingScreen
extends Control

const SCENE := "res://scenes/loading.tscn"

## Какую сцену грузить и сколько минимум показывать экран (ставит go).
static var target := ""
static var min_time := 1.0

## Фон какой зоны рисовать и сменилась ли зона (ставит go по комнате Main.room_override).
static var zone := ""
static var new_zone := false
static var _last_zone := ""

var cfg := {"belt_speed": 46.0, "mole_speed": 7.0}
var _t := 0.0
var _requested := false
var _done := false

## Показать экран загрузки и перейти на сцену path.
static func go(tree: SceneTree, path: String, min_seconds: float = -1.0) -> void:
	target = path
	var cfg := DataFile.section(Settings.UI_FILE, "loading")
	min_time = min_seconds if min_seconds >= 0.0 else float(cfg.get("min_time", 1.0))
	var main_script = load("res://scripts/Main.gd")
	zone = main_script.zone_of(main_script.room_override)
	new_zone = zone != "" and zone != _last_zone
	if new_zone:
		min_time = maxf(min_time, float(cfg.get("zone_min_time", 1.6)))
	if zone != "":
		_last_zone = zone
	tree.paused = false
	tree.change_scene_to_file(SCENE)

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	cfg.merge(DataFile.section(Settings.UI_FILE, "loading"), true)
	if target != "":
		ResourceLoader.load_threaded_request(target)
		_requested = true
	ScreenFade.reveal(self)

func _process(delta: float) -> void:
	_t += delta
	queue_redraw()
	if _done or not _requested:
		return
	var st := ResourceLoader.load_threaded_get_status(target)
	if st == ResourceLoader.THREAD_LOAD_LOADED and _t >= min_time:
		_done = true
		var packed: PackedScene = ResourceLoader.load_threaded_get(target)
		ScreenFade.cover(self, func(): get_tree().change_scene_to_packed(packed))
	elif st == ResourceLoader.THREAD_LOAD_FAILED or st == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		_done = true
		push_error("Не загрузилась сцена %s" % target)
		get_tree().change_scene_to_file(target)

## Сколько «прошёл» крот (0..1) — от времени, для рисунка.
func progress() -> float:
	return clampf(_t / maxf(min_time, 0.01), 0.0, 1.0)

func _draw() -> void:
	var size := get_viewport_rect().size
	if not ScreenArt.zone_backdrop(self, zone if zone != "" else "upper_adits", size, _t * 6.0, 0.25):
		draw_rect(Rect2(Vector2.ZERO, size), Palette.BACKGROUND)
	else:
		ScreenArt.vignette(self, size, 0.7)
	var belt_y := size.y * 0.68
	# Лента едет влево: картинка belt (PixelLab) повторяется и сдвигается.
	var bt := ScreenArt.tex("belt")
	if bt != null:
		var bw := float(bt.get_width())
		var bx := -fposmod(_t * float(cfg.belt_speed), bw)
		while bx < size.x:
			draw_texture(bt, Vector2(roundf(bx), belt_y - 3))
			bx += bw
	else:
		_draw_belt_placeholder(size, belt_y)
	# Крот почти не продвигается: еле-еле ползёт вправо.
	var mx := size.x * 0.35 + progress() * float(cfg.mole_speed) * 10.0
	_draw_mole(size, belt_y, mx)

func _draw_belt_placeholder(size: Vector2, belt_y: float) -> void:
	var belt := Rect2(Vector2(-10, belt_y), Vector2(size.x + 20, 14))
	draw_rect(belt.grow(1), Palette.OUTLINE)
	draw_rect(belt, Palette.CONVEYOR)
	var shift := fmod(_t * float(cfg.belt_speed), 24.0)
	var x := -shift
	while x < size.x + 24.0:
		draw_line(Vector2(x, belt_y + 2), Vector2(x + 8, belt_y + 12), Palette.CONVEYOR_DARK, 3.0)
		x += 24.0
	for i in int(size.x / 40.0) + 2:
		var c := Vector2(i * 40.0 - fmod(_t * float(cfg.belt_speed), 40.0), belt_y + 20)
		draw_circle(c, 6.0, Palette.OUTLINE)
		draw_circle(c, 5.0, Palette.STONE)
		draw_line(c, c + Vector2(cos(-_t * 8.0), sin(-_t * 8.0)) * 4.0, Palette.OUTLINE, 1.0)

func _draw_mole(size: Vector2, belt_y: float, mx: float) -> void:
	var step := sin(_t * 12.0)
	var feet := Vector2(mx, belt_y)
	# Огромная папка за спиной (тащит за верёвку).
	if ScreenArt.has("folder"):
		var ft := ScreenArt.tex("folder")
		var fs := Vector2(ft.get_size()) * 2.0
		var fp := feet + Vector2(-34 - fs.x, -fs.y + 2)
		ScreenArt.blit(self, "folder", fp, 2.0)
		draw_line(fp + Vector2(fs.x - 4, fs.y * 0.4), feet + Vector2(-8, -22), Palette.ROPE, 2.0)
	else:
		_draw_folder_placeholder(feet)
	# Крот-прораб: бежит изо всех сил, лента везёт назад; капли пота.
	if ObjectArt.has("foreman_run"):
		var n := ObjectArt.frame_count("foreman_run")
		ObjectArt.draw_frame(self, "foreman_run", int(_t * 12.5), n, feet + Vector2(0, 1))
	else:
		_draw_mole_placeholder(feet, step)
	var drop := fmod(_t * 1.5, 1.0)
	draw_circle(feet + Vector2(-8, -44 + drop * 12), 2.0, Color(Palette.WATER_LIGHT, 1.0 - drop))
	if new_zone:
		_draw_zone_sign(size)
	# «Песочные часы» в углу — что-то ещё грузится.
	var hg := Vector2(size.x - 30, size.y - 30)
	var k := fmod(_t * 0.7, 1.0)
	draw_colored_polygon(PackedVector2Array([hg + Vector2(-7, -9), hg + Vector2(7, -9), hg]), Palette.WARNING.darkened(k * 0.5))
	draw_colored_polygon(PackedVector2Array([hg + Vector2(-7, 9), hg + Vector2(7, 9), hg]), Palette.WARNING.darkened(0.5 - k * 0.5))

## Табличка новой зоны сверху: значок зоны и номер точками. Плавно опускается.
func _draw_zone_sign(size: Vector2) -> void:
	var main_script = load("res://scripts/Main.gd")
	var idx: int = main_script.zone_index(zone)
	var k := clampf(_t / 0.6, 0.0, 1.0)
	k = 1.0 - pow(1.0 - k, 3.0)
	var c := Vector2(size.x / 2.0, lerpf(-40.0, 70.0, k))
	var pw := ScreenArt.tex("plank_wide")
	var half := Vector2(pw.get_size()) / 2.0 if pw != null else Vector2(70, 26)
	var r := Rect2((c - half).round(), half * 2.0)
	draw_line(Vector2(r.position.x + 20, 0), r.position + Vector2(20, 2), Palette.ROPE, 2.0)
	draw_line(Vector2(r.end.x - 20, 0), Vector2(r.end.x - 20, r.position.y + 2), Palette.ROPE, 2.0)
	if not ScreenArt.blit(self, "plank_wide", r.position, 1.0):
		UiDraw.board(self, r, false)
	var icon: String = {"upper_adits": "dynamite_crate", "mushroom_caves": "sprout_wet", "offices": "coffee_machine"}.get(zone, "helmet")
	var it := ObjectArt.texture(icon)
	if it != null:
		var isz := Vector2(it.get_size())
		var ik := 1.0 if isz.y <= 32.0 else 32.0 / isz.y
		draw_texture_rect(it, Rect2((c + Vector2(-24, 0) - isz * ik / 2.0).round(), isz * ik), false)
	for i in idx:
		var d := c + Vector2(2 + i * 13, 0)
		draw_circle(d, 5.0, Palette.OUTLINE)
		draw_circle(d, 4.0, Palette.COIN)

func _draw_folder_placeholder(feet: Vector2) -> void:
	var folder := Rect2(feet + Vector2(-110, -64), Vector2(80, 64))
	draw_rect(folder.grow(2), Palette.OUTLINE)
	draw_rect(folder, Palette.FOLDER)
	draw_rect(Rect2(folder.position + Vector2(6, -8), Vector2(30, 10)), Palette.FOLDER)
	draw_rect(Rect2(folder.position + Vector2(8, 10), Vector2(64, 44)), Palette.PAPER)
	for i in 5:
		draw_line(folder.position + Vector2(14, 18 + i * 8), folder.position + Vector2(64, 18 + i * 8), Palette.OUTLINE.lightened(0.3), 1.0)
	draw_line(folder.position + Vector2(80, 20), feet + Vector2(-6, -20), Palette.ROPE, 2.0)

func _draw_mole_placeholder(feet: Vector2, step: float) -> void:
	draw_set_transform(feet, 0.25)
	draw_circle(Vector2(0, -14), 12.0, Palette.OUTLINE)
	draw_circle(Vector2(0, -14), 11.0, Palette.MOLE)
	draw_circle(Vector2(12, -16), 4.0, Palette.BOSS_NOSE)
	draw_rect(Rect2(-10, -30, 20, 6), Palette.BUILDER_HELMET)
	draw_circle(Vector2(5, -19), 1.5, Palette.OUTLINE)
	for i in 2:
		var leg := step * (6.0 if i == 0 else -6.0)
		draw_line(Vector2(-4 + i * 8, -3), Vector2(-4 + i * 8 + leg, 3), Palette.OUTLINE, 3.0)
	draw_set_transform(Vector2.ZERO)
