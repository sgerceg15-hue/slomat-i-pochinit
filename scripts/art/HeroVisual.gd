## Внешний вид героя. Если есть принятый арт (data/hero_sprites.json),
## показывает анимации из файлов; если нет — рисует заглушку цветами из Palette.
## Точка (0, 0) этого узла — ноги героя.
class_name HeroVisual
extends Node2D

const SPRITES_JSON := "res://data/hero_sprites.json"

## Ключ героя в data/hero_sprites.json (например, "bahlan").
@export var hero_id := "bahlan"
@export var placeholder_body := Palette.DEMOLISHER_BODY
@export var placeholder_helmet := Palette.DEMOLISHER_HELMET
@export var placeholder_size := Vector2(22, 56)
## Насколько каска шире тела с каждой стороны (у Гвоздева каска «не по размеру»).
@export var placeholder_helmet_overhang := 2.0
@export var placeholder_helmet_height := 10.0
## Что держит заглушка: "" ничего, "pickaxe" кирка, "hammer" молоток и чертёж.
@export var placeholder_prop := ""

var facing := 1
var current := ""
var using_art := false

var _sprite: AnimatedSprite2D
var _anim_canvas := {}   # имя анимации → {feet, scale}
var _squash := 1.0       # сплющивание заглушки при приземлении
var _action_t := 0.0     # сколько идёт текущая анимация (для взмаха кирки у заглушки)
## Этап 6в: каска сползла на глаза (0 — на месте, 1 — на глазах). Только у заглушки.
var helmet_shift := 0.0

func set_helmet_shift(v: float) -> void:
	if v != helmet_shift:
		helmet_shift = v
		queue_redraw()

func _ready() -> void:
	using_art = _build_sprite()

## Включает анимацию по имени (idle, walk, run, jump, fall, land, hurt...).
func play(anim: String, restart: bool = false) -> void:
	if anim == current and not restart:
		return
	current = anim
	_action_t = 0.0
	if using_art and _sprite.sprite_frames.has_animation(anim):
		if restart:
			_sprite.stop()
		_sprite.play(anim)
		_apply_transform()
	elif anim == "land":
		_squash = 0.8
	queue_redraw()

func is_playing_one_shot() -> bool:
	return using_art and _sprite.is_playing() and not _sprite.sprite_frames.get_animation_loop(current)

func set_facing(dir: int) -> void:
	if dir == 0 or dir == facing:
		return
	facing = dir
	_apply_transform()
	queue_redraw()

func set_speed_scale(s: float) -> void:
	if using_art:
		_sprite.speed_scale = s

func _process(delta: float) -> void:
	_action_t += delta
	if not using_art and (current == "pickaxe" or current == "throw"):
		queue_redraw()
	if not using_art and _squash != 1.0:
		_squash = move_toward(_squash, 1.0, delta * 2.0)
		queue_redraw()

# Исходники смотрят вправо; влево отражаем масштабом -1 по X.
func _apply_transform() -> void:
	if not using_art or not _anim_canvas.has(current):
		return
	var c: Dictionary = _anim_canvas[current]
	_sprite.offset = -c.feet
	_sprite.scale = Vector2(c.scale * facing, c.scale)

func _build_sprite() -> bool:
	if not FileAccess.file_exists(SPRITES_JSON):
		return false
	var all = JSON.parse_string(FileAccess.get_file_as_string(SPRITES_JSON))
	if not (all is Dictionary) or not all.has(hero_id):
		return false
	var cfg: Dictionary = all[hero_id]
	var frames := SpriteFrames.new()
	frames.remove_animation("default")
	for anim_name in cfg.anims:
		var a: Dictionary = cfg.anims[anim_name]
		var indices: Array = a.get("pick", range(int(a.get("frames", 0))))
		var textures: Array[Texture2D] = []
		for i in indices:
			var path := "%s%s/east/frame_%03d.png" % [cfg.folder, a.src, int(i)]
			if not ResourceLoader.exists(path):
				textures.clear()
				break
			textures.append(load(path))
		if textures.is_empty():
			continue  # этой анимации нет — герой обойдётся без неё
		frames.add_animation(anim_name)
		frames.set_animation_speed(anim_name, float(cfg.get("fps", 12.5)))
		frames.set_animation_loop(anim_name, bool(a.get("loop", true)))
		for t in textures:
			frames.add_frame(anim_name, t)
		var cv: Dictionary = cfg.canvases[a.canvas]
		_anim_canvas[anim_name] = {
			"feet": Vector2(cv.feet[0], cv.feet[1]),
			"scale": float(cv.scale),
		}
	# Без покоя и бега показывать нечего — остаёмся на заглушке.
	if not frames.has_animation("idle") or not frames.has_animation("run"):
		return false
	_sprite = AnimatedSprite2D.new()
	_sprite.name = "Sprite"
	_sprite.centered = false
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.sprite_frames = frames
	add_child(_sprite)
	play("idle")
	return true

# Заглушка: тело-прямоугольник, каска и «глаз», который смотрит по направлению.
func _draw() -> void:
	if using_art:
		return
	var w := placeholder_size.x * (2.0 - _squash)
	var h := placeholder_size.y * _squash
	var body := Rect2(-w / 2.0, -h, w, h)
	draw_rect(body.grow(1), Palette.OUTLINE)
	draw_rect(body, placeholder_body)
	var o := placeholder_helmet_overhang
	var hh := placeholder_helmet_height
	var slip := helmet_shift * 9.0
	var helmet := Rect2(-w / 2.0 - o, -h - 2 + slip, w + o * 2.0, hh)
	draw_rect(Rect2(facing * (w / 4.0) - 2, -h + hh + 2, 4, 4), Palette.OUTLINE)
	draw_rect(helmet.grow(1), Palette.OUTLINE)
	draw_rect(helmet, placeholder_helmet)
	# Козырёк каски смотрит вперёд.
	draw_rect(Rect2(facing * (w / 2.0 + o) - (4 if facing < 0 else 0), -h + hh - 4 + slip, 4, 2), placeholder_helmet.darkened(0.3))
	_draw_prop(w, h)

# Предмет в руке заглушки, чтобы героев было легко различить по силуэту.
func _draw_prop(w: float, h: float) -> void:
	var hand := Vector2(facing * (w / 2.0 + 2), -h * 0.45)
	match placeholder_prop:
		"pickaxe":
			# Рукоять и железный клюв; при ударе кирка поворачивается вперёд-вниз.
			var swing := 0.0
			if current == "pickaxe":
				swing = sin(clampf(_action_t / 0.3, 0.0, 1.0) * PI) * 1.4 * facing
			draw_set_transform(hand, swing)
			draw_line(Vector2(0, 8), Vector2(facing * 6, -14), Palette.WOOD_DARK, 3)
			draw_line(Vector2(facing * 0, -16), Vector2(facing * 12, -12), Palette.STONE, 3)
			draw_set_transform(Vector2.ZERO)
		"hammer":
			# Молоток вперёд, свёрнутый чертёж за спиной.
			draw_line(hand + Vector2(0, 6), hand + Vector2(facing * 8, -8), Palette.WOOD_DARK, 2)
			draw_rect(Rect2(hand + Vector2(facing * 8 - 4, -12), Vector2(8, 5)), Palette.STONE)
			var back := Vector2(-facing * (w / 2.0 + 3), -h * 0.6)
			draw_rect(Rect2(back - Vector2(3, 8), Vector2(6, 16)).grow(1), Palette.OUTLINE)
			draw_rect(Rect2(back - Vector2(3, 8), Vector2(6, 16)), Palette.BLUEPRINT)
