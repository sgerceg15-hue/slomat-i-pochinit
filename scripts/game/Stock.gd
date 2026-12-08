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

## Пополнить запас до минимума minimum (по каждому ресурсу), но не выше:
## чего и так хватает — не трогаем. Возвращает, сколько чего добавлено.
## Так работают вход в комнату (required_budget) и аварийный ящик «R».
func top_up(minimum: Dictionary) -> Dictionary:
	var added := {}
	for k in KINDS:
		var need := int(minimum.get(k, 0)) - count(k)
		if need > 0:
			add(k, need)
			added[k] = need
	return added

## Не хватает ли чего-нибудь до минимума.
func below(minimum: Dictionary) -> bool:
	for k in KINDS:
		if count(k) < int(minimum.get(k, 0)):
			return true
	return false

## Копия запаса (для перехода между комнатами и перезапуска).
func snapshot() -> Dictionary:
	return amounts.duplicate()

func total() -> int:
	var n := 0
	for k in KINDS:
		n += count(k)
	return n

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
