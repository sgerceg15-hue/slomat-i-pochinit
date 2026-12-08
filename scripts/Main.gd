## Тестовая сцена: загружает уровень, ставит двух героев на старты «@» и «&»,
## подключает команду (Party: переключение, напарник, кооператив) и общую камеру.
## Этап 4: трещины блоков, обломки, взрывы; кирка и динамит.
## Этап 6: общий запас (Stock), крепи/мосты/лестницы (Supports), устойчивость
## и обрушение (StabilitySystem), ресурсы из обломков (ResourceDrops).
## F3 — начать комнату заново, F4 — следующая тестовая комната.
extends Node2D

## Тестовые комнаты по кнопке F4 (первая открывается при запуске).
const ROOMS := ["res://levels/test_r02.txt", "res://levels/test_r01.txt", "res://levels/test_r00.txt"]
## Комната, выбранная кнопкой F4 (переживает перезапуск сцены).
static var room_override := ""

@onready var level: LevelLoader = $Level
@onready var bahlan: Player = $Bahlan
@onready var gvozdev: Player = $Gvozdev
@onready var party: Party = $Party
@onready var camera: SharedCamera = $Camera
@onready var band: RubberBand = $RubberBand
@onready var block_fx: BlockFx = $BlockFx
@onready var debris: DebrisSystem = $Debris
@onready var explosions: ExplosionSystem = $Explosions
@onready var stock: Stock = $Stock
@onready var supports: Supports = $Supports
@onready var stability: StabilitySystem = $Stability
@onready var drops: ResourceDrops = $Drops

func _ready() -> void:
	RenderingServer.set_default_clear_color(Palette.BACKGROUND)
	if room_override != "":
		level.load_from_file(room_override)
	bahlan.teleport(level.get_spawn("@"))
	gvozdev.teleport(level.get_spawn("&"))
	party.setup([bahlan, gvozdev] as Array[Player], level)
	camera.party = party
	band.party = party
	camera.set_level_rect(level.pixel_rect())
	camera.snap()
	stock.reset(level.meta.get("start_resources", {}))
	$Hud.setup(party)
	$Hud.setup_stock(stock)
	block_fx.setup(level)
	debris.setup(level)
	supports.setup(level)
	var heroes := [bahlan, gvozdev]
	drops.setup(level, supports, stock, heroes)
	stability.setup(level, supports, debris, drops, heroes)
	explosions.setup(level, heroes, block_fx)
	explosions.exploded.connect(func(_at, r): camera.shake(r / 10.0))
	explosions.exploded.connect(func(at, r): supports.break_in_radius(at, r))
	stability.collapsed.connect(func(_c, _t): camera.shake(1.5))
	for h in heroes:
		if h is Miner:
			h.setup_tools(level, explosions, stock, supports)

func _physics_process(_delta: float) -> void:
	if Input.is_action_just_pressed("restart_room"):
		get_tree().reload_current_scene()
	elif Input.is_action_just_pressed("next_room"):
		var cur := room_override if room_override != "" else level.level_path
		room_override = ROOMS[(ROOMS.find(cur) + 1) % ROOMS.size()]
		get_tree().reload_current_scene()
