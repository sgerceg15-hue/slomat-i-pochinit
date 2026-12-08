"""Делает наборы тайлов для Tiled: levels/tilesets/{blocks,build,objects}.png и .tsj.

Запуск из корня проекта:  python tools/tiled/make_tilesets.py
Нужен Pillow (pip install pillow). Картинки — только значки для редактора,
в игре блоки и предметы рисуются по-своему (заглушки или принятый арт).
"""
import json
import os
import random
import sys

from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from symbols import SETS, SYMBOLS  # noqa: E402

T = 32
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "levels", "tilesets")
NAMES = {"blocks": "Блоки", "build": "Постройки", "objects": "Объекты"}


def rgb(h):
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def font(size):
    for f in ["DejaVuSans-Bold.ttf", "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", "arialbd.ttf"]:
        try:
            return ImageFont.truetype(f, size)
        except OSError:
            pass
    return ImageFont.load_default()


def block_tile(color, seed, cls):
    rnd = random.Random(seed)
    c = rgb(color)
    dark = tuple(max(0, int(v * 0.7)) for v in c)
    img = Image.new("RGBA", (T, T), c + (255,))
    d = ImageDraw.Draw(img)
    for _ in range(14):
        x, y = rnd.randrange(2, T - 4), rnd.randrange(2, T - 4)
        d.rectangle([x, y, x + 2, y + 1], fill=dark + (255,))
    d.rectangle([0, 0, T - 1, T - 1], outline=dark + (255,))
    if cls == "cracked":
        d.line([(6, 4), (14, 14), (11, 22), (18, 28)], fill=(30, 26, 30, 255), width=2)
        d.line([(14, 14), (24, 10)], fill=(30, 26, 30, 255), width=1)
    if cls == "secret_door":
        d.rectangle([5, 3, T - 6, T - 1], outline=(80, 72, 88, 255))
        d.point([(T - 10, 17)], fill=(140, 120, 90, 255))
    if cls in ("mechanism",):
        for k in [(4, 4), (T - 7, 4), (4, T - 7), (T - 7, T - 7)]:
            d.rectangle([k[0], k[1], k[0] + 2, k[1] + 2], fill=(150, 175, 195, 255))
    return img


def icon_tile(color, label):
    img = Image.new("RGBA", (T, T), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([1, 1, T - 2, T - 2], radius=6, fill=rgb(color) + (230,), outline=(13, 11, 15, 255), width=2)
    f = font(18)
    box = d.textbbox((0, 0), label, font=f)
    w, h = box[2] - box[0], box[3] - box[1]
    pos = ((T - w) / 2 - box[0], (T - h) / 2 - box[1])
    d.text((pos[0] + 1, pos[1] + 1), label, font=f, fill=(13, 11, 15, 255))
    d.text(pos, label, font=f, fill=(255, 255, 255, 255))
    return img


def main():
    os.makedirs(OUT, exist_ok=True)
    for s in SETS:
        rows = [r for r in SYMBOLS if r[2] == s]
        img = Image.new("RGBA", (T * len(rows), T), (0, 0, 0, 0))
        tiles = []
        for i, row in enumerate(rows):
            sym, cls, _set, color, label, desc = row[:6]
            tile = block_tile(color, 1000 + i, cls) if s == "blocks" else icon_tile(color, label)
            img.paste(tile, (i * T, 0))
            props = [
                {"name": "symbol", "type": "string", "value": sym},
                {"name": "description", "type": "string", "value": desc},
            ]
            # Этап 11: настройки по умолчанию (например, у врагов) — тоже свойства тайла.
            for name, typ, value in (row[6] if len(row) > 6 else []):
                props.append({"name": name, "type": typ, "value": value})
            tiles.append({"id": i, "type": cls, "properties": props})
        img.save(os.path.join(OUT, s + ".png"))
        tsj = {
            "type": "tileset", "version": "1.10", "tiledversion": "1.11.0",
            "name": NAMES[s], "image": s + ".png",
            "imagewidth": T * len(rows), "imageheight": T,
            "tilewidth": T, "tileheight": T, "tilecount": len(rows), "columns": len(rows),
            "margin": 0, "spacing": 0, "tiles": tiles,
        }
        with open(os.path.join(OUT, s + ".tsj"), "w", encoding="utf-8") as fh:
            json.dump(tsj, fh, ensure_ascii=False, indent=1)
        print("готово:", s, len(rows), "тайлов")


if __name__ == "__main__":
    main()
