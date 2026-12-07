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
