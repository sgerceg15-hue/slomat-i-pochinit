## Этап 15. Экран загрузки (GDD 7J3): крот в каске медленно тащит огромную папку
## по бесконечной ленте конвейера — идёт изо всех сил, а лента везёт его назад,
## поэтому он почти не продвигается. Без слов.
## LoadingScreen.go(tree, путь сцены) показывает экран, загружает сцену в фоне
## и переключается на неё не раньше min_time секунд (data/ui.json, раздел loading).
class_name LoadingScreen
extends Control

const SCENE := "res://scenes/loading.tscn"

## Какую сцену грузить и сколько минимум показывать экран (ставит go).
static var target := ""
static var min_time := 1.0

var cfg := {"belt_speed": 46.0, "mole_speed": 7.0}
var _t := 0.0
var _requested := false
var _done := false

## Показать экран загрузки и перейти на сцену path.
static func go(tree: SceneTree, path: String, min_seconds: float = -1.0) -> void:
	target = path
	var cfg := DataFile.section(Settings.UI_FILE, "loading")
	min_time = min_seconds if min_seconds >= 0.0 else float(cfg.get("min_time", 1.0))
	tree.paused = false
	tree.change_scene_to_file(SCENE)

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	cfg.merge(DataFile.section(Settings.UI_FILE, "loading"), true)
	if target != "":
		ResourceLoader.load_threaded_request(target)
		_requested = true

func _process(delta: float) -> void:
	_t += delta
	queue_redraw()
	if _done or not _requested:
		return
	var st := ResourceLoader.load_threaded_get_status(target)
	if st == ResourceLoader.THREAD_LOAD_LOADED and _t >= min_time:
		_done = true
		var packed: PackedScene = ResourceLoader.load_threaded_get(target)
		get_tree().change_scene_to_packed(packed)
	elif st == ResourceLoader.THREAD_LOAD_FAILED or st == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		_done = true
		push_error("Не загрузилась сцена %s" % target)
		get_tree().change_scene_to_file(target)

## Сколько «прошёл» крот (0..1) — от времени, для рисунка.
func progress() -> float:
	return clampf(_t / maxf(min_time, 0.01), 0.0, 1.0)

func _draw() -> void:
	var size := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, size), Palette.BACKGROUND)
	var belt_y := size.y * 0.68
	# Лента: ролики и бегущие полоски (лента едет влево).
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
	# Крот почти не продвигается: еле-еле ползёт вправо.
	var mx := size.x * 0.35 + progress() * float(cfg.mole_speed) * 10.0
	var step := sin(_t * 12.0)
	var feet := Vector2(mx, belt_y)
	# Огромная папка за спиной (тащит за верёвку).
	var folder := Rect2(feet + Vector2(-110, -64), Vector2(80, 64))
	draw_rect(folder.grow(2), Palette.OUTLINE)
	draw_rect(folder, Palette.FOLDER)
	draw_rect(Rect2(folder.position + Vector2(6, -8), Vector2(30, 10)), Palette.FOLDER)
	draw_rect(Rect2(folder.position + Vector2(8, 10), Vector2(64, 44)), Palette.PAPER)
	for i in 5:
		draw_line(folder.position + Vector2(14, 18 + i * 8), folder.position + Vector2(64, 18 + i * 8), Palette.OUTLINE.lightened(0.3), 1.0)
	draw_line(folder.position + Vector2(80, 20), feet + Vector2(-6, -20), Palette.ROPE, 2.0)
	# Крот: наклонился вперёд, ножки мелькают, пот.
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
	var drop := fmod(_t * 1.5, 1.0)
	draw_circle(feet + Vector2(-8, -40 + drop * 12), 2.5, Color(Palette.WATER_LIGHT, 1.0 - drop))
	# «Песочные часы» в углу — что-то ещё грузится.
	var hg := Vector2(size.x - 30, size.y - 30)
	var k := fmod(_t * 0.7, 1.0)
	draw_colored_polygon(PackedVector2Array([hg + Vector2(-7, -9), hg + Vector2(7, -9), hg]), Palette.WARNING.darkened(k * 0.5))
	draw_colored_polygon(PackedVector2Array([hg + Vector2(-7, 9), hg + Vector2(7, 9), hg]), Palette.WARNING.darkened(0.5 - k * 0.5))
