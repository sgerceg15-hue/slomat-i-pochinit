# Сломать и починить (Break & Fix)

Кооперативный 2D-платформер на Godot 4.

- Дизайн-документ: [docs/GDD.md](docs/GDD.md)
- Этапы разработки: [docs/STAGES.md](docs/STAGES.md)
- Требования к арту: [art/ART_SPEC.md](art/ART_SPEC.md)
- Передача арта: [art/HANDOFF.md](art/HANDOFF.md)

## Как запустить (Windows)

1. Скачайте Godot 4.5 или новее (обычная версия, не .NET; проверено на 4.5 и 4.7.2): https://godotengine.org/download/windows/ — распакуйте архив, установка не нужна.
2. Скачайте проект: на GitHub зелёная кнопка **Code → Download ZIP**, распакуйте (или `git clone`).
3. Запустите Godot → **Импорт** → выберите файл `project.godot` в папке проекта → **Импорт и редактировать**.
4. Нажмите **F5** (или треугольник «Запустить» справа вверху).

Управление: [docs/CONTROLS.md](docs/CONTROLS.md).

## Сборка для Windows (этап 8б)

Готовый файл игры без Godot: в Godot 4.7.2 **Проект → Экспорт → Windows Desktop → Экспорт проекта** (шаблоны экспорта ставятся один раз: Редактор → Управление шаблонами экспорта → Загрузить). Или командой:
```
godot --headless --path . --export-release "Windows Desktop" builds/windows/slomat-i-pochinit.exe
```
Получится один файл `slomat-i-pochinit.exe` — его можно отдать друзьям для проверки прототипа.

## Проверка без окна (автотест)

```
godot --headless --path . --import
godot --headless --path . res://tests/test_stage1.tscn
godot --headless --path . res://tests/test_stage2.tscn
godot --headless --path . res://tests/test_stage4.tscn
godot --headless --path . res://tests/test_stage6.tscn
godot --headless --path . res://tests/test_stage6b.tscn
godot --headless --path . res://tests/test_stage6c.tscn
godot --headless --path . res://tests/test_stage8.tscn
godot --headless --path . res://tests/test_stage8b.tscn
godot --headless --path . res://tests/test_stage9.tscn
godot --headless --path . res://tests/test_stage10.tscn
godot --headless --path . res://tests/test_stage11.tscn
godot --headless --path . res://tests/test_stage12.tscn
godot --headless --path . res://tests/test_stage12b.tscn
```
В конце каждого должно быть «ЭТАП N: ВСЕ ПРОВЕРКИ ПРОЙДЕНЫ» (тесты этапов 4, 6, 6б, 6в, 8, 8б, 9, 10, 11, 12, 12б и 12в идут по паре минут: они сами копают, взрывают, обрушивают потолки и ждут, пока герои заскучают).

## Что где лежит
- `scenes/main.tscn` — тестовая сцена, `scenes/bahlan.tscn` и `scenes/gvozdev.tscn` — герои.
- `scripts/game/Party.gd` — команда: переключение героя, кооператив, «резинка»; `CompanionBrain.gd` — напарник-«хвост»; `SharedCamera.gd` — общая камера.
- `levels/*.tmj` — комнаты в формате **Tiled** (этап 10): открывайте и правьте в Tiled, инструкция — [docs/TILED.md](docs/TILED.md). Наборы тайлов — `levels/tilesets/`, инструменты — `tools/tiled/` (наборы тайлов и перевод старых текстовых уровней).
- `scripts/world/LevelLoader.gd` — загрузчик уровней, `scripts/actors/Player.gd` — управление героем.
- Этап 4: `scripts/world/Blocks.gd` — прочность и вес блоков; `BlockFx.gd` — трещины, искры, звуки ударов; `DebrisSystem.gd` и `Debris.gd` — обломки (не больше 150); `Dynamite.gd` — шашка; `ExplosionSystem.gd` — взрывы; `scripts/actors/Demolisher.gd` — кирка и динамит Бахлана.
- Этап 6: `scripts/world/StabilitySystem.gd` — устойчивость и обрушение; `Supports.gd` — крепи, мосты, лестницы, хрупкая доска; `ResourceDrops.gd` — ресурсы из обломков; `scripts/game/Stock.gd` — общий запас; `scripts/actors/Miner.gd` — кирка, динамит и кнопка «строить» обоих героев, `Builder.gd` — стройка Гвоздева. Комната «Подпорки» — `levels/test_r02.txt` (её открывает игра; F4 — другие комнаты).
- `art/palette.gd` — цвета заглушек, `data/hero_sprites.json` — какие кадры у какой анимации героя.
- Этап 6б: `scripts/world/SupplyCrates.gd` — аварийные ящики «R»; `scripts/game/Budget.gd` — отчётные монеты «$» и штрафы (только рейтинг); `scripts/game/Rescue.gd` — верёвка из ямы и спасение застрявшего напарника. Минимум материалов комнаты — "required_budget" в её .json; правила сохранения — docs/decisions.md.
- Этап 6в: `data/gags.json` — все гэги таблицей «кто × событие → реакция» (новая запись — новый гэг, код не трогать); `scripts/game/GagSystem.gd` — читает таблицу и следит, чтобы гэги не накладывались и не было пауз; `scripts/art/HeroActs.gd` — позы-реакции, эмоции и idle-сценки героев; `scripts/world/Props.gd` — предметы-реакции (лампа, табличка, плакат, каска, кактус, летучая мышь, крот); `scripts/fx/GagFx.gd` — конфетти, «чих», пружинная перчатка, мышь в каске. Комната-витрина «Курилка» — `levels/test_r04.txt` (открывается первой); свои придуманные гэги — docs/humor_notes.md.
- Этап 8: `scripts/world/Explosives.gd` — бочки «B», ящики с динамитом «D» и газ «G» в комнате (толкание, кирка, испуг, обвал); `ExplosiveBody.gd` — сама бочка или ящик; `GasPocket.gd` — клетка газа; `scripts/world/ExplosionSystem.gd` считает цепочки (звенья через 0,15 с, пик); `scripts/fx/ChainReaction.gd` — номера звеньев, тряска, замедление на пике, вспышка, пыль, конфетти и фанфары от 5 звеньев. Комната-витрина «Склад "Не взрывать"» — `levels/test_r05.txt` (открывается первой).
- Этап 8б (контрольная точка): прототип из трёх комнат — `levels/z1_r02.txt` «Завал», `z1_r03.txt` «Гнилой мост», `z1_r04.txt` «Бочковая развязка» (игра начинается с «Завала»). `scripts/game/RoomFlow.gd` — флажки-чекпоинты «C», выход «E» и отчёт между комнатами; `scripts/world/Hatches.gd` — люк-ловушка «_»; гнилой мост «~» — в `Supports.gd`. "earn_first" в .json комнаты — что добывать самим (ящик не выдаёт, пока есть в комнате).
- Этап 9: `scripts/game/Morale.gd` — «моральное состояние», «увольнение» и «приём на работу» у флажка; `data/firing.json` — реестр анимаций увольнения (сюда подключается принятый арт); `scripts/fx/FiringFx.gd` — сами анимации (заглушки кодом); шкалы с лицами — в `scripts/ui/Hud.gd`. Комната-витрина «Пункт охраны труда» — `levels/test_r06.txt` (открывается первой, выход ведёт в прототип). F5 — «уволить» активного героя.
- Этап 10: комнаты — карты Tiled (`levels/*.tmj`, [docs/TILED.md](docs/TILED.md)); загрузчик — `scripts/world/LevelLoader.gd`. Новая комната 1 «Вводный инструктаж» — `levels/z1_r01.tmj` (игра начинается с неё, дальше «Завал» и остальные комнаты зоны 1). Знаки-пиктограммы, реагирующие на события («не взрывать», «выход», «перекур» с гномами, рычаг «не вскрывать», плакат «охрана труда», спящий крот) — в `scripts/world/Props.gd`, реакции — в `data/gags.json`; секреты (трещиноватая стена, дверь тайника, «S») — `scripts/world/Secrets.gd`; параллакс-фон — `scripts/world/Background.gd` и `data/backgrounds.json` (туда подключается принятый арт фона).
- Этап 11: враги — `scripts/world/Enemies.gd`: крот-прораб «K» (за взрыв, обрушение или сломанную постройку прибегает к виновнику и штрафует; не добежать — роет ход под землёй; взрыв по нему — бланки разлетаются, штраф отменён) и летучий аудитор «A» (пересчитывает разрушения всё быстрее, ломает счёты — штраф, падает на голову ближайшему). Ставятся и настраиваются в Tiled (свойства `range`, `fine`, `rest`, `speed`, `break_at`, `bonk` — [docs/TILED.md](docs/TILED.md)). Реакции героев — в `data/gags.json`. Комната-витрина «Бухгалтерия» — `levels/test_r07.tmj` (открывается первой, выход ведёт в комнату 1).
- Этап 12: бюрократия и механизмы — `scripts/world/Machines.gd`: окошко «Форма 27-Б» «F» (у окошка «строить» — бланк, ещё раз — штамп в зелёную зону: лента «t» убрана, прораб не штрафует за взрывы, лифт согласован), лифт «на согласовании» «Y» с лебёдкой «W» и шестерёнкой «g» (деталь приносит любой, закрепляет Гвоздев; потом бланк — лифт едет сначала «не туда», или взорвать тормоз — выстрелит вверх), конвейер «оптимизации» «Z» (по свистку меняет направление). Новая комната 5 «Сломанный лифт» — `levels/z1_r05.tmj` (последняя в зоне 1); в «Бочковой развязке» — окошко, прораб и аудитор, в «Гнилом мосту» — аудитор.
- Этап 12б: зона 2 «Грибные пещеры» — комнаты 6 «Споровый зал» (`levels/z2_r06.tmj`: водяной карман «o» → вода → грибница «f» растит грибной мост; споры «s» хлопают от тепла цепочкой и рушат каменную стену), 7 «Склад взрывчатки» (`z2_r07.tmj`: взрывная машинка «x» и бикфордов шнур «j» к штабелю у стены; ветки к бочкам под мостками рубят киркой, чтобы мостки уцелели) и 8 «Обрушивающийся туннель» (`z2_r08.tmj`: «Q» — потолок рушится следом за героями, крепь держит свой столбец). **Новая схема кода** ([docs/PORTING.md](docs/PORTING.md)): правила — чистая логика в `scripts/logic/` (`SporeLogic`, `WaterLogic`, `FuseLogic`, `CaveInLogic`, без Godot), связь с игрой и рисунок — адаптер `scripts/world/Caves.gd`, числа — `data/caves.json`. Порядок комнат — `data/campaign.json`. Общие помощники новых тестов — `tests/TestBase.gd`.
- Этап 12в: зона 3 «Подземные офисы» — комнаты 9 «Кабинеты» (`levels/z3_r09.tmj`: офисные перегородки «I» ломаются с одного удара, но каждая — штраф «перепланировка»; двери «N» бьют стоящего за ними по лбу; лифт «на согласовании» по бланку; за рычагом — тайник с унитазом-троном начальника «U») и 10 «Совещание» (`z3_r10.tmj`: стол переговоров «-», кресла на колёсиках «J» катаются, как кегли, близкий взрыв их ломает; заготовки капканов «%» — Гвоздев ставит капкан, прораб в нём застревает, удар киркой отменяет штраф). Логика — `scripts/logic/` (`DoorLogic`, `ChairLogic`, `ThroneLogic`, `TrapLogic`), адаптер — `scripts/world/Offices.gd`, числа — `data/offices.json`.
