## Общий запас команды (docs/GDD.md, разделы 4 и 6): дерево, камень, шашки.
## Ресурсы подбирают оба героя, тратят тоже из общего запаса:
##   Строитель — дерево на крепи, мосты и лестницы;
##   Подрывник — шашки; если шашек нет, делает новую из камня.
## Стартовый запас комнаты берётся из её .json ("start_resources").
class_name Stock
extends Node

signal changed(kind: String, amount: int)

const KINDS := ["dynamite", "wood", "stone"]
## Если у комнаты нет "start_resources" (например, старые тестовые комнаты).
const DEFAULT_START := {"dynamite": 10, "wood": 4, "stone": 0}
## Сколько камня уходит на одну шашку.
const STONE_PER_STICK := 2

var amounts := {"dynamite": 0, "wood": 0, "stone": 0}

func reset(start: Dictionary = {}) -> void:
	for k in KINDS:
		amounts[k] = int(start.get(k, DEFAULT_START[k]))
		changed.emit(k, amounts[k])

func count(kind: String) -> int:
	return int(amounts.get(kind, 0))

func add(kind: String, n: int = 1) -> void:
	amounts[kind] = count(kind) + n
	changed.emit(kind, amounts[kind])

func has(kind: String, n: int = 1) -> bool:
	return count(kind) >= n

## Потратить n единиц. Не хватает — ничего не тратит и возвращает false.
func spend(kind: String, n: int = 1) -> bool:
	if not has(kind, n):
		return false
	add(kind, -n)
	return true

## Взять одну шашку: из запаса или собрать из камня.
func take_stick() -> bool:
	if spend("dynamite"):
		return true
	return spend("stone", STONE_PER_STICK)

func can_take_stick() -> bool:
	return has("dynamite") or has("stone", STONE_PER_STICK)
