# Сломать и починить (Break & Fix)

Кооперативный 2D-платформер на Godot 4.

- Дизайн-документ: [docs/GDD.md](docs/GDD.md)
- Этапы разработки: [docs/STAGES.md](docs/STAGES.md)
- Требования к арту: [art/ART_SPEC.md](art/ART_SPEC.md)
- Передача арта: [art/HANDOFF.md](art/HANDOFF.md)

## Как запустить (Windows)

1. Скачайте Godot 4.5 или новее (обычная версия, не .NET): https://godotengine.org/download/windows/ — распакуйте архив, установка не нужна.
2. Скачайте проект: на GitHub зелёная кнопка **Code → Download ZIP**, распакуйте (или `git clone`).
3. Запустите Godot → **Импорт** → выберите файл `project.godot` в папке проекта → **Импорт и редактировать**.
4. Нажмите **F5** (или треугольник «Запустить» справа вверху).

Управление: [docs/CONTROLS.md](docs/CONTROLS.md).

## Проверка без окна (автотест)

```
godot --headless --path . --import
godot --headless --path . res://tests/test_stage1.tscn
godot --headless --path . res://tests/test_stage2.tscn
```
В конце должно быть «ЭТАП 1: ВСЕ ПРОВЕРКИ ПРОЙДЕНЫ» и «ЭТАП 2: ВСЕ ПРОВЕРКИ ПРОЙДЕНЫ».

## Что где лежит
- `scenes/main.tscn` — тестовая сцена, `scenes/bahlan.tscn` и `scenes/gvozdev.tscn` — герои.
- `scripts/game/Party.gd` — команда: переключение героя, кооператив, «резинка»; `CompanionBrain.gd` — напарник-«хвост»; `SharedCamera.gd` — общая камера.
- `levels/*.txt` — уровни в виде текста (легенда в docs/GDD.md, раздел 8), рядом `.json` с метаданными.
- `scripts/world/LevelLoader.gd` — загрузчик уровней, `scripts/actors/Player.gd` — управление героем.
- `art/palette.gd` — цвета заглушек, `data/hero_sprites.json` — какие кадры у какой анимации героя.
