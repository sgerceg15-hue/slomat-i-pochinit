## Тестовая сцена: загружает уровень, ставит двух героев на старты «@» и «&»,
## подключает команду (Party: переключение, напарник, кооператив) и общую камеру.
## Этап 4: трещины блоков, обломки, взрывы; кирка и динамит.
## Этап 6: общий запас (Stock), крепи/мосты/лестницы (Supports), устойчивость
## и обрушение (StabilitySystem), ресурсы из обломков (ResourceDrops).
## Этап 6б: защита от блокировки и экономика — гарантированный запас комнаты
## (required_budget), аварийные ящики «R», монеты и штрафы (Budget), верёвка
## из ямы и спасение напарника (Rescue). Правила сохранения — docs/decisions.md.
## Этап 6в: смешные реакции и гэги — предметы-реакции (Props), матрица гэгов
## (GagSystem + data/gags.json), позы, эмоции и idle-сценки героев (HeroActs).
## Этап 8: бочки, ящики с динамитом и газ (Explosives), красота цепной реакции
## (ChainReaction: номера звеньев, тряска, замедление на пике, конфетти от 5 звеньев).
## F3 — начать комнату заново, F4 — следующая тестовая комната.
extends Node2D

## Тестовые комнаты по кнопке F4 (первая открывается при запуске).
const ROOMS := ["res://levels/test_r05.txt", "res://levels/test_r04.txt", "res://levels/test_r03.txt", "res://levels/test_r02.txt", "res://levels/test_r01.txt", "res://levels/test_r00.txt"]
## Комната, выбранная кнопкой F4 (переживает перезапуск сцены).
static var room_override := ""
## Этап 6б. Запас, с которым команда пришла в следующую комнату (F4 / выход);
## пусто — запаса нет, берётся стартовый запас комнаты.
static var carry_stock := {}
## Запас на момент входа в комнату: перезапуск (F3) возвращает именно его.
static var entry_path := ""
static var entry_stock := {}
## Следующая загрузка сцены — перезапуск той же комнаты.
static var restarting := false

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
@onready var budget: Budget = $Budget
@onready var crates: SupplyCrates = $Crates
@onready var rescue: Rescue = $Rescue
@onready var props: Props = $Props
@onready var gags: GagSystem = $Gags
@onready var explosives: Explosives = $Explosives
@onready var chain_fx: ChainReaction = $ChainFx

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
	_enter_room()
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
	# Этап 6б.
	budget.setup(level, heroes)
	$Hud.setup_budget(budget)
	crates.setup(level, stock, budget, heroes, required_budget())
	rescue.setup(level, supports, stability, [bahlan, gvozdev] as Array[Player])
	for h in heroes:
		if h is Miner:
			h.rescue = rescue
	# Этап 8: бочки, ящики с динамитом, газ и цепные реакции.
	explosives.setup(level, explosions, heroes, stability)
	chain_fx.setup(explosions, camera)
	# Этап 6в: предметы-реакции и гэги. Подключаются последними: слушают все системы.
	props.setup(level, heroes)
	gags.setup(level, heroes, party, props, {"explosions": explosions, "stability": stability,
		"supports": supports, "drops": drops, "budget": budget, "crates": crates, "rescue": rescue,
		"explosives": explosives, "chain": chain_fx})
	# Штрафы — только для рейтинга: обрушение и порча построенного.
	stability.collapsed.connect(func(_c, _t): budget.fine("collapse"))
	supports.broken.connect(func(kind, _cells):
		if kind != "fragile":
			budget.fine("property"))

## Минимум материалов для основного маршрута комнаты ("required_budget" в .json).
func required_budget() -> Dictionary:
	return level.meta.get("required_budget", {})

## Запас при входе в комнату (docs/decisions.md, этап 6б):
##   перезапуск (F3) — ровно тот запас, с которым вошли в комнату;
##   переход из другой комнаты — принесённый запас;
##   первая комната — стартовый запас комнаты ("start_resources").
## Затем запас пополняется до required_budget (но не выше).
func _enter_room() -> void:
	var path := level.level_path
	if restarting and entry_path == path:
		stock.reset(entry_stock)
	else:
		if carry_stock.is_empty():
			stock.reset(level.meta.get("start_resources", {}))
		else:
			stock.reset(carry_stock)
		stock.top_up(required_budget())
		entry_path = path
		entry_stock = stock.snapshot()
	restarting = false
	carry_stock = {}

## F3: комната целиком возвращается в начальное состояние, запас — как при входе,
## штрафы и монеты комнаты обнуляются.
func restart_room() -> void:
	restarting = true
	get_tree().reload_current_scene()

## F4 (позже — выход «E»): следующая комната, запас переносится с собой.
func next_room() -> void:
	var cur := room_override if room_override != "" else level.level_path
	room_override = ROOMS[(ROOMS.find(cur) + 1) % ROOMS.size()]
	carry_stock = stock.snapshot()
	restarting = false
	get_tree().reload_current_scene()

func _physics_process(_delta: float) -> void:
	if Input.is_action_just_pressed("restart_room"):
		restart_room()
	elif Input.is_action_just_pressed("next_room"):
		next_room()
