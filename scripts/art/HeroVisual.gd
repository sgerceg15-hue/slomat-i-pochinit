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

var facing := 1
var current := ""
var using_art := false

var _sprite: AnimatedSprite2D
var _anim_canvas := {}   # имя анимации → {feet, scale}
var _squash := 1.0       # сплющивание заглушки при приземлении

func _ready() -> void:
	using_art = _build_sprite()

## Включает анимацию по имени (idle, walk, run, jump, fall, land, hurt...).
func play(anim: String) -> void:
	if anim == current:
		return
	current = anim
	if using_art and _sprite.sprite_frames.has_animation(anim):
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
	var helmet := Rect2(-w / 2.0 - 2, -h - 2, w + 4, 10)
	draw_rect(helmet, placeholder_helmet)
	draw_rect(Rect2(facing * (w / 4.0) - 2, -h + 12, 4, 4), Palette.OUTLINE)
