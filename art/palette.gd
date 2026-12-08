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
const HATCH := Color("8f6331")        # _: крышка люка-ловушки (этап 8б)
const BEDROCK := Color("2e2a33")     # X: коренная порода (не ломается)
const BEDROCK_DARK := Color("1f1c23")
const EXIT := Color("e8c547")        # E: выход из комнаты (пока просто метка)
const MECHANISM := Color("4f6f86")   # M: неразрушимый ключевой механизм (сталь с заклёпками)
const MECHANISM_DARK := Color("33495a")
const CRATE := Color("c0392b")       # R: аварийный ящик снабжения (красный с белым крестом)
const CRATE_DARK := Color("7e241b")
const COIN := Color("f2c14e")        # отчётная монета
const FINE := Color("d94a8c")        # штраф (печать-штамп)
const ROPE := Color("d8c08a")        # верёвка «выход из ямы»

# Герои-заглушки
const DEMOLISHER_BODY := Color("8a4fb3")    # Подрывник: фиолетовая жилетка
const DEMOLISHER_HELMET := Color("d23c32")  # красная каска
const BUILDER_BODY := Color("3f8fd0")       # Строитель: синий комбинезон
const BUILDER_HELMET := Color("f0c419")
const BLUEPRINT := Color("cfe3f5")          # чертёж Гвоздева

# Метки над героями (этап 2): цвет игрока 1 и игрока 2, знак «стой».
const PLAYER1_MARK := Color("ff7a45")
const PLAYER2_MARK := Color("45c8ff")
const STAY_MARK := Color("e0463c")
const WHITE := Color("f4efe6")
const RUBBER_BAND := Color("e86a9a")        # «корпоративная резинка» между героями
const DUST := Color("c9b79c")
const OUTLINE := Color("0d0b0f")

# Этап 6в: гэги и предметы-реакции (заглушки кодом).
const SKIN := Color("e8b48a")               # руки героев в позах-реакциях
const LAMP_GLOW := Color("ffe08a")          # лампа «L»
const LAMP_WIRE := Color("3a3540")
const SIGN := Color("f2c230")               # табличка «осторожно, падает» «T»
const POSTER := Color("d9cfb8")             # плакат «человечек на вершине» «p»
const CACTUS := Color("4f9a4a")             # кактус в горшке «c»
const POT := Color("b5603a")
const BAT := Color("4a3b5c")                # летучая мышь «b»
const MOLE := Color("8a6a55")               # крот в норке «m»
const MOUSE := Color("9a9aa6")              # мышь в каске (пробегает в тишине)
const SANDWICH := Color("e8c27a")
const CONFETTI := [Color("e8c547"), Color("e86a9a"), Color("45c8ff"), Color("7bd46a"), Color("ff7a45")]

# Этап 8: бочки, газ, ящики с динамитом (заглушки кодом).
const BARREL := Color("b8452e")             # бочка «Не взрывать» «B»
const BARREL_DARK := Color("7a2a1c")
const BARREL_RING := Color("3a3540")
const WARNING := Color("f2c230")            # жёлтый треугольник-пиктограмма
const GAS := Color("8fd16a")                # газовый карман «G»
const DYN_CRATE := Color("9a6b3a")          # ящик с динамитом «D»
const DYN_CRATE_DARK := Color("63421f")
const DYNAMITE := Color("c8342b")

# Этап 9: мораль, «увольнение» и «приём на работу».
const MORALE_GOOD := Color("7bd46a")         # шкала морали: всё хорошо
const MORALE_MID := Color("f2c230")
const MORALE_LOW := Color("e0463c")
const FACE := Color("f2d27a")                # лицо-значок морали
const TEAR := Color("6cc3ff")                # слёзы и лужица у шкалы
const CARDBOARD := Color("b98b56")           # коробка с кактусом
const CARDBOARD_DARK := Color("8a6438")
const STAMP_RED := Color("c8342b")           # печать-штамп «уволен» (крест)
const STAMP_HANDLE := Color("6b4a2f")
const PAPER := Color("f4efe6")               # бумажный самолётик
const FOLDER := Color("e0b04a")              # папка «личное дело» (приём на работу)
const FOLDER_DARK := Color("a87a24")

# Этап 10: секреты, знаки-пиктограммы и фон.
const CRACKED := Color("857a6e")             # q: трещиноватая стена (секрет)
const CRACKED_DARK := Color("5e554c")
const SECRET_DOOR := Color("343039")         # O: дверь тайника (чуть светлее коренной породы)
const CRACK_LINE := Color("1d181f")          # подсказка: трещины
const SECRET_GLINT := Color("e86a9a")        # блик-подсказка и значок «секрет найден»
const NO_BLAST := Color("e0463c")            # знак «не взрывать»: красный круг
const EXIT_SIGN := Color("4caf50")           # знак «выход»: зелёный
const SMOKE_SIGN := Color("6cc3ff")          # знак «перекур»
const GNOME := Color("6f9a5a")               # гномы-статисты
const GNOME_HAT := Color("d23c32")
const MUG := Color("f4efe6")
const LEVER := Color("9aa3ad")
const SAFETY := Color("3f8fd0")              # плакат «охрана труда»
const PILLOW := Color("cfd8e3")              # подушка спящего крота
# Этап 12: ограждающая лента «t» и конвейер «оптимизации» «Z».
const TAPE := Color("5a3a3a")
const TAPE_DARK := Color("3a2626")
const CONVEYOR := Color("4a4652")
const CONVEYOR_DARK := Color("2f2c36")
# Параллакс-фон верхних штолен (тёмные и приглушённые, чтобы герои не сливались).
const BG_FAR := Color("1c1720")
const BG_FAR_ROCK := Color("231d28")
const BG_MID := Color("2a222c")
const BG_MID_WOOD := Color("3a2c26")
const BG_NEAR := Color("15111a")
const BG_LAMP := Color("8a6a3a")

# --- Этап 12в: зона 3 «Подземные офисы» (scripts/world/Offices.gd) ---
const PARTITION := Color("a8a294")           # I: офисная перегородка (гипсокартон)
const PARTITION_DARK := Color("7d786c")
const TABLE := Color("5b3a26")               # -: стол переговоров (полированное дерево)
const TABLE_DARK := Color("3b2418")
const DOOR := Color("8a6a4a")                # дверь кабинета
const CHAIR := Color("2f3542")               # кресло на колёсиках
const CHAIR_SEAT := Color("4b5568")
const PORCELAIN := Color("eef2f5")           # унитаз-трон
const GOLD := Color("f2c14e")
const TRAP := Color("8d939c")                # капкан Гвоздева
const TRAP_DARK := Color("5a5f68")
const BG_OFFICE := Color("1d1c24")           # фон офисов
const BG_OFFICE_WALL := Color("26252f")
const BG_OFFICE_LIGHT := Color("4a4a3a")

# --- Этап 12б: зона 2 «Грибные пещеры» (scripts/world/Caves.gd) ---
const WATER_POCKET := Color("3c5f78")        # o: водяной карман (мокрая порода)
const WATER_POCKET_DARK := Color("27405a")
const WATER := Color("5fb4e8")               # струя и лужа
const WATER_LIGHT := Color("bfe6ff")
const MUSHROOM_CAP := Color("3fb7a6")        # грибной мост: шляпка
const MUSHROOM_GILLS := Color("e8dcc0")      # пластинки под шляпкой
const MUSHROOM_SPOT := Color("eafff8")
const MUSHROOM_STEM := Color("d9cfb4")
const SPORE := Color("c9a3e8")               # гроздь спор
const SPORE_HOT := Color("ff8a3c")           # раздулась от тепла
const FUSE := Color("8a6a3a")                # бикфордов шнур
const FUSE_BURNT := Color("2a2226")
const SPARK := Color("ffe08a")
const PLUNGER := Color("b8452e")             # взрывная машинка
const BG_CAVE := Color("17141f")             # фон пещер
const BG_CAVE_ROCK := Color("1f1a2a")
const BG_GLOW := Color("3fb7a6")             # светящиеся грибы на фоне
# Этап 13: босс Крот-Прораб.
const BOSS_FUR := Color("7a5a44")
const BOSS_NOSE := Color("e48aa0")
const BOSS_HELMET := Color("e8a33a")
const BOSS_CLIPBOARD := Color("8a6a3a")
const COFFEE := Color("6b4226")              # этап 14: кофе (кофемашина «y»)
