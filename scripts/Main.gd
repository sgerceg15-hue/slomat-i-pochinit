## Тестовая сцена: загружает уровень, ставит двух героев на старты «@» и «&»,
## подключает команду (Party: переключение, напарник, кооператив) и общую камеру.
## Этап 4: трещины блоков, обломки, взрывы; кирка и динамит у Бахлана.
extends Node2D

@onready var level: LevelLoader = $Level
@onready var bahlan: Player = $Bahlan
@onready var gvozdev: Player = $Gvozdev
@onready var party: Party = $Party
@onready var camera: SharedCamera = $Camera
@onready var band: RubberBand = $RubberBand
@onready var block_fx: BlockFx = $BlockFx
@onready var debris: DebrisSystem = $Debris
@onready var explosions: ExplosionSystem = $Explosions

func _ready() -> void:
	RenderingServer.set_default_clear_color(Palette.BACKGROUND)
	bahlan.teleport(level.get_spawn("@"))
	gvozdev.teleport(level.get_spawn("&"))
	party.setup([bahlan, gvozdev] as Array[Player], level)
	camera.party = party
	band.party = party
	camera.set_level_rect(level.pixel_rect())
	camera.snap()
	$Hud.setup(party)
	block_fx.setup(level)
	debris.setup(level)
	explosions.setup(level, [bahlan, gvozdev], block_fx)
	explosions.exploded.connect(func(_at, r): camera.shake(r / 10.0))
	if bahlan is Demolisher:
		bahlan.setup_tools(level, explosions)
