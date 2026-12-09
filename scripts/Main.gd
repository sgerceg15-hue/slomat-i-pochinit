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
## Этап 8б: прототип из трёх комнат зоны 1 — «Завал», «Гнилой мост», «Бочковая
## развязка» (levels/z1_r02..z1_r04). Чекпоинты «C» и выход «E» (RoomFlow):
## вошли в выход — короткий отчёт и следующая комната, запас переносится с собой.
## Гнилой мост «~» (Supports), люк-ловушка «_» (Hatches).
## Этап 9: «Моральное состояние» (Morale): взрывы, обрушение и падения снижают
## мораль, на нуле герой «увольняется» (анимация из data/firing.json) и через 3 с
## «принимается на работу» у последнего флажка. Две шкалы морали с лицами в HUD.
## Комната-витрина «Пункт охраны труда» (levels/test_r06) открывается первой.
## Этап 10: комнаты — карты Tiled (levels/*.tmj, docs/TILED.md). Зона 1 начинается
## с новой комнаты 1 «Вводный инструктаж» (levels/z1_r01), за ней «Завал» и дальше.
## Знаки-пиктограммы, реагирующие на события (Props), секреты (Secrets) и
## параллакс-фон верхних штолен (Background).
## Этап 11: враги (Enemies) — крот-прораб «K» штрафует за взрывы и обрушения,
## летучий аудитор «A» считает разрушения, ломает счёты и падает на голову.
## Комната-витрина «Бухгалтерия» (levels/test_r07) открывается первой.
## Этап 12: «Форма 27-Б», лифт «на согласовании», конвейер (Machines), комната 5.
## Этап 12б: зона 2 «Грибные пещеры» (Caves: споры, вода и грибные мосты, бикфордов
## шнур, обвал туннеля; правила — scripts/logic/). Порядок комнат — data/campaign.json.
## Этап 15: игра начинается с главного меню (scenes/menu.tscn), между комнатами —
## экран загрузки (LoadingScreen). Esc / Start — пауза (PauseMenu: продолжить,
## заново, настройки, в меню). «Индекс Обрушения» — CollapseIndexLogic + шкала в HUD.
## F3 — начать комнату заново, F4 — следующая комната (все, включая тестовые),
## F5 — «уволить» активного героя (посмотреть анимации увольнения).
extends Node2D

## Этап 8б: прототип из трёх комнат (комнаты 2–4 зоны 1).
const PROTOTYPE := ["res://levels/z1_r02.tmj", "res://levels/z1_r03.tmj", "res://levels/z1_r04.tmj"]
## Этап 12б: порядок комнат — data/campaign.json (зоны по порядку). Игра начинается
## с витрины first_showcase, её выход ведёт в первую комнату кампании; выход каждой
## комнаты — в следующую; после последней — солнце, сумма звёзд и снова первая.
const CAMPAIGN_FILE := "res://data/campaign.json"
static var _campaign: Dictionary = DataFile.read(CAMPAIGN_FILE)
## Комнаты зоны 1 по порядку (этап 10: «Вводный инструктаж», прототип, этап 12: «Сломанный лифт»).
static var ZONE1: Array = zone_rooms(1)
## Все комнаты кампании по порядку (все зоны подряд).
static var CAMPAIGN: Array = _campaign_rooms()
## Витрина, которой открывается игра (этап 11: «Бухгалтерия»).
static var SHOWCASE: String = String(_campaign.get("first_showcase", ""))
## Все комнаты по кнопке F4: витрина, кампания, остальные витрины.
static var ROOMS: Array = [SHOWCASE] + CAMPAIGN + Array(_campaign.get("showcases", []))

static func zone_rooms(zone_id: int) -> Array:
	for z in _campaign.get("zones", []):
		if int(z.get("id", 0)) == zone_id:
			return Array(z.get("rooms", []))
	return []

## Имя зоны комнаты (upper_adits, mushroom_caves, offices) или "", если комната не из кампании.
## Экран загрузки рисует по нему фон зоны, в которую идут герои.
static func zone_of(path: String) -> String:
	for z in _campaign.get("zones", []):
		if Array(z.get("rooms", [])).has(path):
			return String(z.get("name", ""))
	return ""

## Номер зоны (1, 2, 3…) по имени или 0.
static func zone_index(zone_name: String) -> int:
	for z in _campaign.get("zones", []):
		if String(z.get("name", "")) == zone_name:
			return int(z.get("id", 0))
	return 0

static func _campaign_rooms() -> Array:
	var out: Array = []
	for z in _campaign.get("zones", []):
		out.append_array(z.get("rooms", []))
	return out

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
## Сцена вот-вот перезагрузится с комнатой room_override (выход, F3, F4).
signal room_change_requested

## Этап 8б: звёзды за пройденные комнаты прототипа в этом забеге.
static var run_stars: Array = []

const MENU_SCENE := "res://scenes/menu.tscn"
## Этап 15: пауза и «Индекс Обрушения».
var pause_menu: PauseMenu
var collapse_index: CollapseIndexLogic
## Этап 16: «лифтовая» музыка, которая ломается при обрушении.
var music: Music

## Этап 15: новая смена из главного меню — кампания с первой комнаты, всё с нуля.
static func new_run() -> void:
	room_override = CAMPAIGN[0] if not CAMPAIGN.is_empty() else ""
	carry_stock = {}
	entry_path = ""
	entry_stock = {}
	restarting = false
	run_stars = []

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
@onready var hatches: Hatches = $Hatches
@onready var flow: RoomFlow = $Flow
@onready var morale: Morale = $Morale
@onready var background: Background = $Background
@onready var secrets: Secrets = $Secrets
@onready var enemies: Enemies = $Enemies
@onready var machines: Machines = $Machines
@onready var caves: Caves = $Caves
@onready var offices: Offices = $Offices
@onready var boss: Boss = $Boss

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
	# Комната мягко проявляется из темноты (после экрана загрузки или перезапуска).
	ScreenFade.reveal(self)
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
	# Этап 12б: обвал по таймеру в туннеле (и потолок, обрушенный боссом) — не вина героев.
	stability.collapsed.connect(func(_c, _t):
		if stability.collapse_cause == "":
			budget.fine("collapse"))
	supports.broken.connect(func(kind, _cells):
		if kind != "fragile" and kind != "rotten" and kind != "mushroom":
			budget.fine("property"))
	# Этап 8б: гнилой мост, люк-ловушка, чекпоинты и выход.
	supports.heroes = heroes
	supports.broken.connect(func(kind, cells):
		if kind == "rotten":
			for c in cells:
				for i in 3:
					debris.spawn("wood", level.cell_center(c) + Vector2(randf_range(-10, 10), -8),
						Vector2(randi_range(8, 14), 4), Vector2(randf_range(-40, 40), randf_range(-60, 0))))
	hatches.setup(level, heroes)
	crates.minimum_fn = effective_minimum
	flow.setup(level, party, budget)
	party.respawn_fn = flow.respawn_point
	party.trapped_fn = rescue.is_trapped
	flow.exit_entered.connect(_on_exit_entered)
	flow.finished.connect(_on_room_finished)
	# Этап 9: мораль, «увольнение» и «приём на работу» у последнего флажка.
	morale.setup([bahlan, gvozdev] as Array[Player], party, explosions, stability)
	morale.respawn_fn = flow.respawn_point
	morale.rehired.connect(func(h): rescue.reset_hero(h))
	morale.fired.connect(func(_h, _v): budget.fine("fired"))
	flow.checkpoint_reached.connect(func(_i, h): morale.restore(h))
	flow.exit_entered.connect(func(): morale.enabled = false)
	$Hud.setup_morale(morale)
	gags.watch_morale(morale)
	# Этап 10: фон, секреты, знаки.
	background.setup(level.pixel_rect().size, String(level.meta.get("background", "upper_adits")), explosions)
	props.supports = supports
	secrets.setup(level, heroes, debris, props)
	secrets.found.connect(func(_i, h): gags.fire("secret", h.global_position, h))
	flow.secrets = secrets
	$Hud.setup_secrets(secrets)
	# Этап 11: враги. Штрафы — только в рейтинг, падение аудитора — по морали.
	enemies.setup(level, heroes, explosions, stability, supports, budget, morale, gags)
	flow.exit_entered.connect(func(): enemies.enabled = false)
	# Этап 12: «Форма 27-Б», ограждающая лента, лифт «на согласовании», лебёдка
	# с шестерёнкой и конвейер «оптимизации».
	machines.setup(level, heroes, party, explosions, budget, morale, gags, enemies, supports)
	flow.exit_entered.connect(func(): machines.enabled = false)
	# Этап 12б: зона 2 — споры, вода и грибные мосты, бикфордов шнур, обвал туннеля.
	caves.setup(level, heroes, explosions, stability, supports, gags)
	caves.cave_in_started.connect(func(_f): camera.shake(2.0))
	flow.exit_entered.connect(func(): caves.enabled = false)
	# Этап 12в: зона 3 — перегородки, двери, кресла, трон начальника и капканы.
	offices.setup(level, heroes, explosions, budget, enemies, morale, gags)
	flow.exit_entered.connect(func(): offices.enabled = false)
	# Этап 13: босс Крот-Прораб на «Проходной» (только в комнате с «*»).
	boss.setup(level, heroes, party, explosions, supports, offices, morale, budget, gags)
	boss.shake_requested.connect(func(a): camera.shake(a))
	flow.exit_entered.connect(func(): boss.enabled = false)
	_setup_ui()

## Этап 15: пауза и «Индекс Обрушения» (растёт от взрывов, звеньев цепочки,
## обрушений и тряски потолка; на максимуме — «внеплановое обрушение»: тряска,
## пыль с потолка и гэг; блоки при этом не рушатся, чтобы не было тупика).
func _setup_ui() -> void:
	pause_menu = PauseMenu.new()
	pause_menu.name = "Pause"
	add_child(pause_menu)
	pause_menu.restart_requested.connect(restart_room)
	pause_menu.menu_requested.connect(go_to_menu)
	collapse_index = CollapseIndexLogic.new().configure(DataFile.section(Settings.UI_FILE, "collapse_index"))
	$Hud.setup_index(collapse_index)
	explosions.exploded.connect(func(_at, _r): collapse_index.add("explosion"))
	explosions.chain_link.connect(func(_id, _n, _at, _peak): collapse_index.add("chain_link"))
	stability.collapsed.connect(func(_c, _t): collapse_index.add("collapse"))
	stability.shaking_started.connect(func(cells): collapse_index.add("shaking", mini(cells.size(), 5)))
	# Этап 16: музыка фальшивит от взрывов и обрушений, чинится постройками и ремонтом.
	music = Music.new()
	music.name = "Music"
	add_child(music)
	explosions.exploded.connect(func(_at, _r): music.on("explosion"))
	explosions.chain_link.connect(func(_id, _n, _at, _peak): music.on("chain"))
	stability.collapsed.connect(func(_c, _t): music.on("collapse"))
	supports.built.connect(func(_k, _c): music.on("built"))
	machines.repaired.connect(func(_w, _h): music.on("repaired"))

func _process(delta: float) -> void:
	if collapse_index == null:
		return
	for ev in collapse_index.tick(delta):
		if ev.type == "max":
			_unplanned_collapse()

func _unplanned_collapse() -> void:
	camera.shake(3.0)
	music.on("index_max")
	$Hud.gauge.fly_off()
	var a := party.active_hero()
	var top := camera.get_screen_center_position() + Vector2(0, -170)
	gags.fire("index_max", top, a)

## Этап 15: в главное меню (из паузы).
func go_to_menu() -> void:
	room_change_requested.emit()
	room_override = ""
	if get_tree().current_scene == self:
		get_tree().paused = false
		get_tree().change_scene_to_file(MENU_SCENE)

## Минимум материалов для основного маршрута комнаты ("required_budget" в .json).
func required_budget() -> Dictionary:
	return level.meta.get("required_budget", {})

## Этап 8б. Минимум, до которого пополняют запас вход в комнату и аварийный ящик.
## Ресурсы из "earn_first" (например, дерево в «Гнилом мосту») комната велит добыть
## самим: ящик выдаёт их, только если в комнате уже не осталось столько,
## сколько нужно (целых блоков, из которых они выпадают, и лежащих ресурсов).
## Так урок «обломки → дерево → мост» не пропадает, а тупика всё равно нет.
func effective_minimum() -> Dictionary:
	var need := required_budget().duplicate()
	for kind in level.meta.get("earn_first", []):
		if not need.has(kind):
			continue
		need[kind] = maxi(int(need[kind]) - room_reserve(kind), 0)
	return need

## Сколько ресурса kind ещё можно добыть в комнате: целые нарисованные блоки
## (поставленные героями ресурсов не дают) плюс ресурсы, лежащие на земле.
func room_reserve(kind: String) -> int:
	var n := 0
	for cell in level.cells:
		var y: Dictionary = ResourceDrops.YIELD.get(level.cells[cell], {})
		if y.has(kind) and not level.built.has(cell) and not level.is_protected(cell):
			n += int(y[kind])
	if drops != null:
		n += drops.count(kind)
	return n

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
		stock.top_up(effective_minimum())
		entry_path = path
		entry_stock = stock.snapshot()
	restarting = false
	carry_stock = {}

## F3: комната целиком возвращается в начальное состояние, запас — как при входе,
## штрафы и монеты комнаты обнуляются.
func restart_room() -> void:
	restarting = true
	_reload()

## F4 (позже — выход «E»): следующая комната, запас переносится с собой.
func next_room() -> void:
	var cur := room_override if room_override != "" else level.level_path
	room_override = ROOMS[(ROOMS.find(cur) + 1) % ROOMS.size()]
	carry_stock = stock.snapshot()
	restarting = false
	_reload()

## Этап 8б: вошли в выход — звёзды комнаты в копилку забега.
func _on_exit_entered() -> void:
	var in_campaign := CAMPAIGN.has(level.level_path)
	if in_campaign:
		run_stars.append(flow.stars)
	flow.set_run(run_stars, in_campaign and level.level_path == CAMPAIGN[-1])

## Отчёт показан: следующая комната кампании (запас с собой). После последней —
## всё сначала. Из тестовой комнаты выход ведёт, как F4.
func _on_room_finished() -> void:
	var path := level.level_path
	var i := CAMPAIGN.find(path)
	if i == CAMPAIGN.size() - 1:
		room_override = CAMPAIGN[0]
		carry_stock = {}
		run_stars = []
		entry_path = ""
	elif i >= 0:
		room_override = CAMPAIGN[i + 1]
		carry_stock = stock.snapshot()
	else:
		room_override = ROOMS[(ROOMS.find(path) + 1) % ROOMS.size()]
		carry_stock = stock.snapshot()
	restarting = false
	_reload()

## Перезагрузка сцены с новой комнатой. В автотестах главная сцена — сам тест:
## тогда сцену не трогаем, только сообщаем (room_override уже выставлен).
func _reload() -> void:
	room_change_requested.emit()
	if get_tree().current_scene == self:
		# Этап 15: между комнатами — экран загрузки с кротом (перезапуск — сразу).
		if restarting:
			get_tree().reload_current_scene()
		else:
			var cfg := DataFile.section(Settings.UI_FILE, "loading")
			LoadingScreen.go(get_tree(), scene_file_path, float(cfg.get("room_min_time", 0.6)))

func _physics_process(_delta: float) -> void:
	if flow.state != "play":
		return
	if Input.is_action_just_pressed("pause") and pause_menu != null:
		pause_menu.open()
	elif Input.is_action_just_pressed("restart_room"):
		restart_room()
	elif Input.is_action_just_pressed("next_room"):
		next_room()
	elif Input.is_action_just_pressed("debug_fire"):
		morale.fire_hero(party.active_hero())
