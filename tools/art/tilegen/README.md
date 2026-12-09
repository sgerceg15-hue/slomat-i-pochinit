# Генератор тайлсета блоков

Рисует все 13 блоков из `levels/tilesets/blocks.tsj` пиксель-артом, бесшовно.

```
python3 tools/art/tilegen/build.py N2  art/tiles      # без дизеринга, до 32 цветов на блок (в игре сейчас)
python3 tools/art/tilegen/build.py N   art/tiles      # без дизеринга, 7–12 цветов
python3 tools/art/tilegen/build.py A   art/tiles      # стиль A (с дизерингом)
python3 tools/art/tilegen/build.py AAP art/tiles      # палитра AAP-64
python3 tools/art/tilegen/build.py RES art/tiles      # палитра Resurrect-64
cp art/tiles/blocks.png levels/tilesets/blocks.png    # значки для Tiled
```

Что получается:
- `art/tiles/blocks_base.png` — по одной клетке 32×32 на тип блока, бесшовной самой с собой.
  Это те же клетки, что в Tiled (`levels/tilesets/blocks.png`), поэтому игра выглядит как карта.
  (С `TILE_PERIOD=256` получится текстура на 8×8 клеток с вариантами по положению — Tiled её не покажет.)
- `art/tiles/blocks_edges.png` — кромки к пустоте, 16 масок (верх=1, право=2, низ=4, лево=8) на материал;
  последняя строка — форма клетки со скруглёнными углами.
- `blocks.png` — 13 значков 32×32 для Tiled (id и порядок как раньше, карты менять не нужно).

В игре склейкой занимается `scripts/world/BlockArt.gd`. Если атласов нет, игра рисует старые заглушки.
Нужны Python 3, numpy, Pillow.
