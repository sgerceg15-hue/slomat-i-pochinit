## Палитра заглушек. Пока нет готового арта, всё рисуется этими цветами.
## Меняйте цвета здесь, и они поменяются во всей игре.
class_name Palette
extends RefCounted

const TILE := 32

# Фон и мир
const BACKGROUND := Color("17121a")
const DIRT := Color("7a4e2d")        # d: земля (мягко)
const DIRT_DARK := Color("5a3820")
const STONE := Color("6d6f78")       # #: камень (прочный)
const STONE_DARK := Color("4b4d55")
const WOOD := Color("a8743a")        # w: дерево
const WOOD_DARK := Color("7d5427")
const BEDROCK := Color("2e2a33")     # X: коренная порода (не ломается)
const BEDROCK_DARK := Color("1f1c23")
const EXIT := Color("e8c547")        # E: выход из комнаты (пока просто метка)

# Герои-заглушки
const DEMOLISHER_BODY := Color("8a4fb3")    # Подрывник: фиолетовая жилетка
const DEMOLISHER_HELMET := Color("d23c32")  # красная каска
const BUILDER_BODY := Color("3f8fd0")       # Строитель (этап 2)
const BUILDER_HELMET := Color("f0c419")
const OUTLINE := Color("0d0b0f")
