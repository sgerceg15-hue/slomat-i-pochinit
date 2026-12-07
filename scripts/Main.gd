## Тестовая сцена: загружает уровень, ставит двух героев на старты «@» и «&»,
## подключает команду (Party: переключение, напарник, кооператив) и общую камеру.
extends Node2D

@onready var level: LevelLoader = $Level
@onready var bahlan: Player = $Bahlan
@onready var gvozdev: Player = $Gvozdev
@onready var party: Party = $Party
@onready var camera: SharedCamera = $Camera
@onready var band: RubberBand = $RubberBand

func _ready() -> void:
	RenderingServer.set_default_clear_color(Palette.BACKGROUND)
	bahlan.teleport(level.get_spawn("@"))
	gvozdev.teleport(level.get_spawn("&"))
	party.setup([bahlan, gvozdev] as Array[Player], level)
	camera.party = party
	band.party = party
	camera.set_level_rect(level.pixel_rect())
	camera.snap()
