## Тестовая сцена этапа 1: загружает уровень, ставит героя на старт,
## настраивает камеру и возвращает героя, если он упал за пределы уровня.
extends Node2D

@onready var level: LevelLoader = $Level
@onready var hero: Player = $Bahlan
@onready var camera: Camera2D = $Bahlan/Camera

func _ready() -> void:
	RenderingServer.set_default_clear_color(Palette.BACKGROUND)
	hero.teleport(level.get_spawn("@"))
	var r := level.pixel_rect()
	camera.limit_left = int(r.position.x)
	camera.limit_top = int(r.position.y)
	camera.limit_right = int(r.end.x)
	camera.limit_bottom = int(r.end.y)
	camera.reset_smoothing()

func _physics_process(_delta: float) -> void:
	# Упал в пропасть — возвращаем на старт (позже здесь будет чекпоинт и гэг).
	if hero.global_position.y > level.pixel_rect().end.y + Palette.TILE * 4:
		hero.teleport(level.get_spawn("@"))
		camera.reset_smoothing()
