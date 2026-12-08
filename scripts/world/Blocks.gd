## Типы блоков (docs/GDD.md, раздел 4): прочность, «вес» и как блок ведёт себя
## при ударе киркой и взрыве. Меняйте числа здесь — поменяется вся игра.
##   hp      — прочность: сколько урона выдержит блок (удар киркой = 1).
##   weight  — «вес» блока; понадобится на этапе 6 (устойчивость, нагрузка на крепь).
##   debris  — сколько кусков-обломков вылетает при разрушении.
##   sound   — звук удара: "thud" глухой (земля), "knock" дерево, "clink" камень.
## Коренная порода (bedrock) не ломается ничем.
class_name Blocks
extends RefCounted

const DEFS := {
	"dirt":    {"symbol": "d", "hp": 2, "weight": 1.0, "debris": 3, "sound": "thud",
				"color": Palette.DIRT, "dark": Palette.DIRT_DARK},
	"wood":    {"symbol": "w", "hp": 3, "weight": 0.6, "debris": 3, "sound": "knock",
				"color": Palette.WOOD, "dark": Palette.WOOD_DARK},
	"stone":   {"symbol": "#", "hp": 5, "weight": 2.0, "debris": 4, "sound": "clink",
				"color": Palette.STONE, "dark": Palette.STONE_DARK},
	"bedrock": {"symbol": "X", "hp": -1, "weight": 3.0, "debris": 0, "sound": "clink",
				"color": Palette.BEDROCK, "dark": Palette.BEDROCK_DARK},
	# Этап 6б: неразрушимый ключевой механизм «M» (лифт, дверь выхода, рычаг основного
	# маршрута). Не ломается ничем и, как коренная порода, служит опорой.
	"mechanism": {"symbol": "M", "hp": -1, "weight": 3.0, "debris": 0, "sound": "clink",
				"color": Palette.MECHANISM, "dark": Palette.MECHANISM_DARK},
	# Этап 8б: крышка люка-ловушки «_» (scripts/world/Hatches.gd). Не ломается,
	# служит опорой; люк сам открывается под героем и захлопывается.
	"hatch": {"symbol": "_", "hp": -1, "weight": 1.0, "debris": 0, "sound": "knock",
				"color": Palette.HATCH, "dark": Palette.WOOD_DARK},
	# Этап 10, секреты (scripts/world/Secrets.gd). Трещиноватая стена «q» ломается
	# с одного удара кирки (и Гвоздева тоже), ресурсов не даёт. Дверь тайника «O»
	# не ломается ничем и служит опорой; открывает её рычаг «не вскрывать» «v».
	"cracked": {"symbol": "q", "hp": 1, "weight": 1.0, "debris": 3, "sound": "thud",
				"color": Palette.CRACKED, "dark": Palette.CRACKED_DARK},
	"secret_door": {"symbol": "O", "hp": -1, "weight": 3.0, "debris": 0, "sound": "clink",
				"color": Palette.SECRET_DOOR, "dark": Palette.BEDROCK_DARK},
	# Этап 12 (scripts/world/Machines.gd): ограждающая лента «t» и конвейер «Z».
	# Не ломаются ничем и служат опорой; ленту убирает принятая «Форма 27-Б».
	"tape": {"symbol": "t", "hp": -1, "weight": 0.2, "debris": 0, "sound": "thud",
				"color": Palette.TAPE, "dark": Palette.TAPE_DARK},
	"conveyor": {"symbol": "Z", "hp": -1, "weight": 3.0, "debris": 0, "sound": "clink",
				"color": Palette.CONVEYOR, "dark": Palette.CONVEYOR_DARK},
	# Этап 12б (scripts/world/Caves.gd): водяной карман «o» — мягкая мокрая порода.
	# Ломается как земля; сломали — из клетки льётся вода (грибы растут от воды).
	# Ресурсов не даёт.
	"water_pocket": {"symbol": "o", "hp": 2, "weight": 1.0, "debris": 2, "sound": "thud",
				"color": Palette.WATER_POCKET, "dark": Palette.WATER_POCKET_DARK},
	# Этап 12в (scripts/world/Offices.gd): офисная перегородка «I» — гипсокартон, ломается
	# с одного удара любым героем, ресурсов не даёт; каждая сломанная — штраф
	# «перепланировка» (только рейтинг). Стол переговоров «-» — полированное дерево:
	# как дерево, даёт дерево.
	"partition": {"symbol": "I", "hp": 1, "weight": 0.3, "debris": 2, "sound": "knock",
				"color": Palette.PARTITION, "dark": Palette.PARTITION_DARK},
	"table": {"symbol": "-", "hp": 3, "weight": 0.6, "debris": 3, "sound": "knock",
				"color": Palette.TABLE, "dark": Palette.TABLE_DARK},
}

## Урон одного удара кирки Бахлана.
const PICKAXE_DAMAGE := 1
## Урон взрыва динамита: земля (2) и дерево (3) ломаются сразу,
## камень (5) выдерживает один взрыв и ломается вторым (или киркой).
const EXPLOSION_DAMAGE := 4

static func def(type_name: String) -> Dictionary:
	return DEFS.get(type_name, {})

static func max_hp(type_name: String) -> int:
	return int(def(type_name).get("hp", -1))

static func is_breakable(type_name: String) -> bool:
	return max_hp(type_name) > 0

## Опора для устойчивости: коренная порода, ключевые механизмы, крышка люка,
## дверь тайника, лента и конвейер (этап 12).
static func is_anchor(type_name: String) -> bool:
	return type_name in ["bedrock", "mechanism", "hatch", "secret_door", "tape", "conveyor"]
