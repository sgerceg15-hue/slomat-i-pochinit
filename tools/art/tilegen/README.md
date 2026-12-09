# Генератор тайлсета блоков

Рисует все 13 блоков из `levels/tilesets/blocks.tsj` пиксель-артом, бесшовно.

```
python3 tools/art/tilegen/build.py A   art/tiles      # стиль A (свои цвета)
python3 tools/art/tilegen/build.py AAP art/tiles      # палитра AAP-64
python3 tools/art/tilegen/build.py RES art/tiles      # палитра Resurrect-64
cp art/tiles/blocks.png levels/tilesets/blocks.png    # значки для Tiled
```

Что получается:
- `art/tiles/blocks_base.png` — у каждого материала текстура 256×256 (8×8 клеток), зацикленная
  по краям. Клетка (x, y) в игре берёт кусок (x mod 8, y mod 8): швов нет, повтор виден только через 8 клеток.
- `art/tiles/blocks_edges.png` — кромки к пустоте, 16 масок (верх=1, право=2, низ=4, лево=8) на материал;
  последняя строка — форма клетки со скруглёнными углами.
- `blocks.png` — 13 значков 32×32 для Tiled (id и порядок как раньше, карты менять не нужно).

В игре склейкой занимается `scripts/world/BlockArt.gd`. Если атласов нет, игра рисует старые заглушки.
Нужны Python 3, numpy, Pillow.
