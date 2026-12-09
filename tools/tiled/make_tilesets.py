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


# Значки из арта (art/objects/, art/enemies/): в Tiled объект выглядит как в игре.
# Класс → картинка (или список картинок, которые кладутся друг на друга).
ART = os.path.join(ROOT, "art")
CLASS_ART = {
    "hero_bahlan": "pixellab/bahlan/v5/east.png", "hero_gvozdev": "pixellab/gvozdev/v5/east.png",
    "checkpoint": ["objects/checkpoint_pole.png", ("objects/flag_up.png", 5, -30)],
    "exit": "objects/exit_door.png", "supply_crate": "objects/supply_crate.png", "coin": "objects/coin.png",
    "lamp": "objects/lamp.png", "sign_falling": "objects/sign_falling.png", "sign_no_blast": "objects/sign_no_blast.png",
    "sign_exit": "objects/sign_exit.png", "sign_smoke": "objects/sign_smoke.png",
    "lever": "objects/lever.png", "poster_safety": "objects/poster_safety.png", "poster": "objects/poster.png",
    "helmet": "objects/helmet.png", "cactus": "objects/cactus.png", "bat": "objects/bat_sleep.png",
    "mole_hole": ["objects/mole_hole.png", ("objects/mole_peek.png", 0, -6)], "sleeping_mole": "objects/sleeping_mole.png",
    "secret": "objects/secret_chest.png", "barrel": "objects/barrel.png", "dynamite_crate": "objects/dynamite_crate.png",
    "gas": "pixellab/objects/raw/gas.png", "mole_foreman": "enemies/foreman/icon.png", "auditor": "enemies/auditor/icon.png",
    "supply_box": "pixellab/objects/raw/supply_box.png", "form_desk": "objects/form_desk.png", "lift": "objects/lift.png",
    "winch": "objects/winch.png", "gear": "objects/gear.png", "spores": "objects/spores.png",
    "mushroom_sprout": "objects/sprout_dry.png", "fuse": "pixellab/objects/raw/fuse.png", "plunger": "objects/plunger.png",
    "cave_in": "pixellab/objects/raw/cave_in.png", "office_door": "objects/office_door.png", "throne": "objects/throne.png",
    "office_chair": "objects/office_chair.png", "trap_kit": "objects/trap.png", "boss": "enemies/boss/icon.png",
    "boulder": "objects/boulder.png", "coffee_machine": "objects/coffee_machine.png",
}
BUILD_ART = {"bridge": 0, "ladder": 1, "rotten_bridge": 4}


def _fit(im):
    """Обрезать по содержимому; если больше клетки — уменьшить (усреднение + цвета исходника)."""
    bb = im.getbbox()
    if bb:
        im = im.crop(bb)
    w, h = im.size
    if w > T or h > T:
        k = min(T / w, T / h)
        nw, nh = max(1, round(w * k)), max(1, round(h * k))
        pal = sorted({c[:3] for c in im.getdata() if c[3] > 0})
        small = im.resize((nw, nh), Image.BOX)
        out = Image.new("RGBA", (nw, nh))
        sp, op = small.load(), out.load()
        for y in range(nh):
            for x in range(nw):
                r, g, b, a = sp[x, y]
                if a >= 110:
                    op[x, y] = min(pal, key=lambda c: (c[0] - r) ** 2 + (c[1] - g) ** 2 + (c[2] - b) ** 2) + (255,)
        im = out
    return im


def art_icon(cls):
    spec = CLASS_ART.get(cls)
    if not spec:
        return None
    layers = spec if isinstance(spec, list) else [spec]
    base = None
    cell = Image.new("RGBA", (T, T))
    for i, l in enumerate(layers):
        path, dx, dy = (l, 0, 0) if isinstance(l, str) else l
        p = os.path.join(ART, path)
        if not os.path.exists(p):
            return None
        im = Image.open(p).convert("RGBA")
        if i == 0:
            im = _fit(im)
            base = ((T - im.size[0]) // 2, T - im.size[1])
            cell.paste(im, base, im)
        else:
            bb = im.getbbox()
            im = im.crop(bb) if bb else im
            cx = T // 2 + dx
            cell.alpha_composite(im, (max(0, min(T - im.size[0], cx)), max(0, T + dy - im.size[1])))
    return cell


def art_block(i):
    p = os.path.join(ART, "tiles", "blocks_base.png")
    if not os.path.exists(p):
        return None
    im = Image.open(p).convert("RGBA")
    if im.size[0] < (i + 1) * T:
        return None
    return im.crop((i * T, 0, (i + 1) * T, T))


def art_build(cls):
    p = os.path.join(ART, "objects", "build_tiles.png")
    if cls == "prop":
        post = os.path.join(ART, "objects", "prop_post.png")
        beam = os.path.join(ART, "objects", "prop_beam.png")
        if not (os.path.exists(post) and os.path.exists(beam)):
            return None
        cell = Image.new("RGBA", (T, T))
        pi, bi = Image.open(post).convert("RGBA"), Image.open(beam).convert("RGBA")
        for y in range(0, T, pi.size[1]):
            cell.alpha_composite(pi, ((T - pi.size[0]) // 2, y))
        cell.alpha_composite(bi, ((T - bi.size[0]) // 2, 0))
        return cell
    if cls not in BUILD_ART or not os.path.exists(p):
        return None
    im = Image.open(p).convert("RGBA")
    i = BUILD_ART[cls]
    cell = im.crop((i * T, 0, (i + 1) * T, T))
    return cell if cell.getbbox() else None


def main():
    os.makedirs(OUT, exist_ok=True)
    for s in SETS:
        rows = [r for r in SYMBOLS if r[2] == s]
        img = Image.new("RGBA", (T * len(rows), T), (0, 0, 0, 0))
        tiles = []
        for i, row in enumerate(rows):
            sym, cls, _set, color, label, desc = row[:6]
            if s == "blocks":
                tile = art_block(i) or block_tile(color, 1000 + i, cls)
            elif s == "build":
                tile = art_build(cls) or icon_tile(color, label)
            else:
                tile = art_icon(cls) or icon_tile(color, label)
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
