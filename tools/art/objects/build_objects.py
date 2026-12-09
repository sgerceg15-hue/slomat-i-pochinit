"""Собирает спрайты предметов из сырых картинок PixelLab.

Запуск из корня проекта:  python tools/art/objects/build_objects.py
Вход:  art/pixellab/objects/raw/*.png, calib/*_a.png, anim/<имя>/frame_*.png
Выход: art/objects/<имя>.png (обрезано по содержимому, без одиночных «пылинок»),
       data/object_sprites.json (точки привязки), значки Tiled levels/tilesets/objects.png и build.png.
Какой спрайт из какого файла и как привязан — таблица SPRITES ниже.
"""
import json
import os
import sys

from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
PL = os.path.join(ROOT, "art", "pixellab", "objects")
OUT = os.path.join(ROOT, "art", "objects")
T = 32


def src(path):
    p = os.path.join(PL, path)
    return Image.open(p).convert("RGBA") if os.path.exists(p) else None


def clean(im, max_speck=3):
    """Убрать одиночные пятнышки до max_speck пикселей, не связанные с фигурой."""
    w, h = im.size
    px = im.load()
    seen = set()
    for y in range(h):
        for x in range(w):
            if px[x, y][3] < 128 or (x, y) in seen:
                continue
            comp, stack = [], [(x, y)]
            seen.add((x, y))
            while stack:
                cx, cy = stack.pop()
                comp.append((cx, cy))
                for dx in (-1, 0, 1):
                    for dy in (-1, 0, 1):
                        nx, ny = cx + dx, cy + dy
                        if 0 <= nx < w and 0 <= ny < h and (nx, ny) not in seen and px[nx, ny][3] >= 128:
                            seen.add((nx, ny))
                            stack.append((nx, ny))
            if len(comp) <= max_speck:
                for cx, cy in comp:
                    px[cx, cy] = (0, 0, 0, 0)
    # Полупрозрачные пиксели — либо целиком, либо никак (ровные края).
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            px[x, y] = (r, g, b, 255) if a >= 128 else (0, 0, 0, 0)
    return im


def trim(im):
    bb = im.getbbox()
    return im.crop(bb) if bb else im


def colors(im):
    return len({p for p in im.getdata() if p[3] > 0})


def shrink(im, k):
    """Уменьшить пиксель-арт в k раз (k < 1): усреднение, затем цвета — только из исходника."""
    if k >= 1.0:
        return im
    w, h = im.size
    nw, nh = max(1, round(w * k)), max(1, round(h * k))
    # Премультипликация, чтобы прозрачный фон не «пачкал» края.
    pre = Image.new("RGBA", im.size)
    px, pp = im.load(), pre.load()
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            pp[x, y] = (r * a // 255, g * a // 255, b * a // 255, a)
    small = pre.resize((nw, nh), Image.BOX)
    pal = sorted({c[:3] for c in im.getdata() if c[3] > 0})
    sp = small.load()
    out = Image.new("RGBA", (nw, nh))
    op = out.load()
    for y in range(nh):
        for x in range(nw):
            r, g, b, a = sp[x, y]
            if a < 110:
                continue
            r, g, b = r * 255 // a, g * 255 // a, b * 255 // a
            best = min(pal, key=lambda c: (c[0] - r) ** 2 + (c[1] - g) ** 2 + (c[2] - b) ** 2)
            op[x, y] = best + (255,)
    return out


def limit_colors(im, n=32):
    if colors(im) <= n:
        return im
    a = im.getchannel("A")
    q = im.convert("RGB").quantize(n, method=Image.MEDIANCUT, dither=Image.NONE).convert("RGBA")
    q.putalpha(a)
    return q


def crop_top_until_wide(im, min_w=3):
    """Срезать сверху тонкий «провод» (строки уже min_w пикселей)."""
    w, h = im.size
    for y in range(h):
        row = [im.getpixel((x, y))[3] for x in range(w)]
        if sum(1 for a in row if a > 0) >= min_w:
            return im.crop((0, y, w, h))
    return im


def recolor(im, fn):
    im = im.copy()
    px = im.load()
    for y in range(im.size[1]):
        for x in range(im.size[0]):
            p = px[x, y]
            if p[3]:
                px[x, y] = fn(p)
    return im


def lum(p):
    return 0.3 * p[0] + 0.59 * p[1] + 0.11 * p[2]


def is_glow(p):
    r, g, b = p[:3]
    return r > 170 and g > 120 and b < 140 and r - b > 80


def bulb_off(p):
    if is_glow(p):
        v = int(lum(p) * 0.35)
        return (v + 20, v + 18, v + 10, 255)
    return p


def grey(p, k=0.55):
    v = int(lum(p) * k)
    return (v, v, int(v * 1.05), 255)


def flag_grey(p):
    r, g, b = p[:3]
    if r > 200 and g > 200 and b > 200:   # белый крест прячем
        p = (90, 150, 90, 255)
    v = int(lum(p) * 0.8)
    return (v, v, v + 6, 255)


def tile_vertical(im, w=T, h=T):
    """Вертикальная клетка для лестницы: середина по центру клетки, высота ровно h."""
    im = trim(im)
    cell = Image.new("RGBA", (w, h))
    y0 = max(0, (im.size[1] - h) // 2)
    part = im.crop((0, y0, im.size[0], y0 + h))
    cell.paste(part, ((w - im.size[0]) // 2, 0), part)
    return cell


def top_tile(im, w=T, h=T):
    """Клетка-площадка: содержимое прижато к верху клетки, по ширине на всю клетку."""
    im = trim(im)
    if im.size[0] != w:
        im = im.resize((w, max(1, round(im.size[1] * w / im.size[0]))), Image.NEAREST)
    cell = Image.new("RGBA", (w, h))
    part = im.crop((0, 0, w, min(h, im.size[1])))
    cell.paste(part, (0, 0), part)
    return cell


# имя → (источник, привязка, масштаб, обработка)
SPRITES = {
    "barrel": ("calib/barrel_a.png", "bottom", 1.0, None),
    "dynamite_crate": ("calib/dynamite_crate_a.png", "bottom", 1.0, None),
    "winch": ("calib/winch_a.png", "bottom", 1.0, None),
    "lamp": ("calib/lamp_a.png", "top", 1.0, "lamp"),
    "lamp_off": ("calib/lamp_a.png", "top", 1.0, "lamp_off"),
    "lamp_broken": ("calib/lamp_a.png", "top", 1.0, "lamp_broken"),
    "supply_crate": ("raw/supply_crate.png", "bottom", 1.0, "crate_body"),
    "supply_crate_lid": ("raw/supply_crate.png", "center", 1.0, "crate_lid"),
    "cactus": ("raw/cactus.png", "bottom", 1.0, None),
    "sign_falling": ("raw/sign_falling.png", "center", 0.85, None),
    "sign_no_blast": ("raw/sign_no_blast.png", "center", 1.0, None),
    "sign_exit": ("raw/sign_exit.png", "center", 1.0, None),
    "sign_smoke": ("raw/sign_smoke.png", "center", 1.0, None),
    "sign_no_open": ("raw/sign_no_open.png", "center", 1.0, None),
    "sign_post": ("raw/sign_post.png", "bottom", 1.0, "post"),
    "poster": ("raw/poster.png", "center", 1.0, None),
    "poster_crumbled": ("raw/poster_crumbled.png", "center", 1.0, None),
    "poster_safety": ("raw/poster_safety.png", "center", 1.0, None),
    "helmet": ("raw/helmet.png", "bottom", 0.75, None),
    "helmet_yellow": ("raw/helmet_yellow.png", "bottom", 0.5, None),
    "bat_sleep": ("raw/bat_sleep.png", "top", 0.6, None),
    "bat_fly": ("anim/bat_fly", "center", 0.7, "strip:1,3,5,7"),
    "mole_peek": ("raw/mole_peek.png", "bottom", 0.55, None),
    "mole_hole": ("raw/mole_hole.png", "bottom", 0.66, None),
    "sleeping_mole": ("raw/sleeping_mole.png", "bottom", 1.0, None),
    "gnome": ("raw/gnome.png", "bottom", 0.6, None),
    "coffee_machine": ("raw/coffee_machine.png", "bottom", 1.0, None),
    "checkpoint_pole": ("raw/checkpoint_pole.png", "bottom", 1.0, None),
    "flag_up": ("raw/flag_up.png", [0, 0], 0.7, "flag"),
    "flag_down": ("raw/flag_up.png", [0, 0], 0.7, "flag_down"),
    "exit_door": ("raw/exit_door.png", "bottom", 1.0, None),
    "coin": ("raw/coin.png", "center", 1.0, None),
    "res_wood": ("raw/res_wood.png", "center", 0.5, None),
    "res_stone": ("raw/res_stone.png", "center", 0.5, None),
    "res_dynamite": ("raw/res_dynamite.png", "center", 0.6, None),
    "dynamite": ("raw/dynamite.png", "center", 0.66, None),
    "gear": ("raw/gear.png", "center", 0.6, None),
    "form_desk": ("raw/form_desk.png", "bottom", 1.0, None),
    "plunger": ("raw/plunger.png", "bottom", 1.0, None),
    "plunger_down": ("raw/plunger_down.png", "bottom", 1.0, None),
    "lever": ("anim/lever/frame_000.png", "bottom", 1.0, None),
    "lever_off": ("anim/lever/frame_004.png", "bottom", 1.0, None),
    "spores": ("raw/spores.png", "center", 1.0, None),
    "sprout_dry": ("raw/sprout_dry.png", "bottom", 1.0, None),
    "sprout_wet": ("raw/sprout_wet.png", "bottom", 1.0, None),
    "trap": ("raw/trap.png", "bottom", 1.0, None),
    "trap_snapped": ("raw/trap_snapped.png", "bottom", 1.0, None),
    "lift": ("raw/lift.png", "bottom", 1.0, "lift"),
    "office_door": ("raw/office_door.png", "bottom", 1.0, None),
    "throne": ("raw/throne.png", "bottom", 1.0, None),
    "office_chair": ("raw/office_chair.png", "bottom", 1.0, None),
    "boulder": ("raw/boulder.png", "center", 1.0, None),
    "secret_chest": ("raw/secret_chest.png", "bottom", 0.6, None),
    "secret_chest_dim": ("raw/secret_chest.png", "bottom", 0.6, "dim"),
    "prop_beam": ("raw/bridge.png", "top", 1.0, "beam"),
    "poster_safety_empty": ("raw/poster_safety.png", "center", 1.0, "no_helmet"),
    "prop_post": ("raw/support_post.png", "bottom", 1.0, "post_mid"),
    "prop_foot": ("raw/support.png", "bottom", 1.0, "support_foot"),
}
# Только значки Tiled (в игре рисуются кодом): газ, шнур, обвал, ящик P.
ICONS_ONLY = {"gas": "raw/gas.png", "fuse": "raw/fuse.png", "cave_in": "raw/cave_in.png", "supply_box": "raw/supply_box.png"}


def load_src(path):
    if path.startswith("anim/") and not path.endswith(".png"):
        return None
    return src(path)


def make(name, spec):
    path, anchor, k, op = spec
    if op and op.startswith("strip:"):
        idx = [int(i) for i in op[6:].split(",")]
        frames = [clean(src("%s/frame_%03d.png" % (path, i))) for i in idx]
        frames = [shrink(f, k) for f in frames]
        bb = None
        for f in frames:
            b = f.getbbox()
            bb = b if bb is None else (min(bb[0], b[0]), min(bb[1], b[1]), max(bb[2], b[2]), max(bb[3], b[3]))
        frames = [f.crop(bb) for f in frames]
        fw, fh = frames[0].size
        out = Image.new("RGBA", (fw * len(frames), fh))
        for i, f in enumerate(frames):
            out.paste(f, (i * fw, 0))
        return out, anchor
    im = load_src(path)
    if im is None:
        return None, anchor
    im = clean(im)
    if op in ("lamp", "lamp_off", "lamp_broken"):
        im = crop_top_until_wide(trim(im))
        if op == "lamp_off":
            im = recolor(im, bulb_off)
        elif op == "lamp_broken":
            im = recolor(im, bulb_off)
            px = im.load()
            w, h = im.size
            for y in range(h - h // 3, h):
                for x in range(w):
                    px[x, y] = (0, 0, 0, 0)
    elif op in ("crate_body", "crate_lid"):
        im = trim(im)
        cut = 5   # верхние 5 строк — крышка
        im = im.crop((0, cut, im.size[0], im.size[1])) if op == "crate_body" else im.crop((0, 0, im.size[0], cut + 1))
    elif op == "flag":
        im = trim(im).rotate(90, expand=True)
    elif op == "flag_down":
        im = recolor(trim(im).rotate(90, expand=True), flag_grey)
    elif op == "dim":
        im = recolor(im, grey)
    elif op == "post":
        im = trim(im)
    elif op == "post_mid":
        im = trim(im)
        w, h = im.size
        im = im.crop((0, h // 3, w, h // 3 + 16))
        return im, anchor
    elif op == "support_foot":
        im = trim(im)
        w, h = im.size
        im = im.crop((0, h - 8, w, h))
    elif op == "beam":
        im = trim(im)
        im = im.crop((0, 0, im.size[0], min(8, im.size[1])))
    elif op == "no_helmet":
        im = trim(im)
        from collections import Counter
        paper = Counter(p for p in im.getdata() if p[3] and lum(p) > 170).most_common(1)[0][0]
        im = recolor(im, lambda p: paper if (p[0] > 170 and p[1] > 120 and p[2] < 90) else p)
    elif op == "lift":
        im = trim(im)
    im = trim(shrink(trim(im), k))
    return limit_colors(im), anchor


def build_tiles():
    """Полоса построек 6×32: мост, лестница, верх лестницы, хрупкая доска, гнилой мост, гриб."""
    out = Image.new("RGBA", (T * 6, T))
    parts = {}
    b = src("raw/bridge.png")
    if b:
        parts[0] = top_tile(clean(b))
        parts[3] = recolor(parts[0], lambda p: (min(255, p[0] + 28), min(255, p[1] + 24), min(255, p[2] + 14), 255))
    lad = src("raw/ladder.png")
    if lad:
        parts[1] = tile_vertical(clean(lad))
        parts[2] = parts[1]
    r = src("raw/rotten_bridge.png")
    if r:
        parts[4] = top_tile(clean(r))
    # Гриб-мост (5): кусок широкой шляпки (tools/art/fix/apply_fix.py), края стыкуются.
    m = src("raw/mushroom_tile.png")
    if m:
        parts[5] = top_tile(clean(m))
    for i, im in parts.items():
        out.paste(im, (i * T, 0), im)
    return out, len(parts)


def icon(im, size=T):
    """Значок 32×32 для Tiled: как в игре; если больше клетки — уменьшить целиком."""
    im = trim(im)
    w, h = im.size
    if w > size or h > size:
        im = shrink(im, min(size / w, size / h))
    cell = Image.new("RGBA", (size, size))
    cell.paste(im, ((size - im.size[0]) // 2, size - im.size[1]), im)
    return cell


# Враги: art/pixellab/enemies/<враг>/<анимация>/frame_*.png → полосы кадров art/enemies/<враг>/<анимация>.png.
# Зацикленные анимации играют кадры 1–8 (кадр 0 — стартовая поза PixelLab), разовые — все.
ENEMIES = {
    "foreman": {"anchor": "bottom", "loop": ["idle", "run", "dazed"], "once": ["serve", "dig"]},
    "boss": {"anchor": "bottom", "loop": ["idle", "walk", "charge", "windup", "dizzy"], "once": ["hurt", "stomp", "dig"]},
    "auditor": {"anchor": "center", "loop": ["fly", "count"], "once": ["fall"],
                # В кадрах 6–8 падения счёты выпадают из лап — их не берём (предмет в руках всегда).
                "max": {"fall": 6}},
}
# Скорость кадров, если не 12,5: подкоп должен успеть целиком за время нырка в игре
# (прораб — Enemies.DIG_TIME 0,45 с, босс — BossLogic cfg.dig 0,8 с).
EN_FPS = {"foreman_dig": 20.0, "boss_dig": 11.5}
EN_SRC = os.path.join(ROOT, "art", "pixellab", "enemies")
EN_OUT = os.path.join(ROOT, "art", "enemies")


def build_enemies(data):
    for en, cfg in ENEMIES.items():
        anims = {}
        for a in cfg["loop"] + cfg["once"]:
            d = os.path.join(EN_SRC, en, a)
            if a == "fly" and not os.path.isdir(d):
                d = os.path.join(ROOT, "art", "pixellab", "enemies_trial", "auditor_fly_anim")
            if not os.path.isdir(d):
                continue
            files = sorted(f for f in os.listdir(d) if f.startswith("frame_") and f.endswith(".png"))
            if a in cfg["loop"] and len(files) > 2:
                files = files[1:]
            files = files[:cfg.get("max", {}).get(a, len(files))]
            anims[a] = [clean(Image.open(os.path.join(d, f)).convert("RGBA")) for f in files]
        if not anims:
            continue
        bb = None
        for fr in anims.values():
            for im in fr:
                b = im.getbbox()
                if b:
                    bb = b if bb is None else (min(bb[0], b[0]), min(bb[1], b[1]), max(bb[2], b[2]), max(bb[3], b[3]))
        # Ноги — середина холста по x (как у героев), низ — самый низкий пиксель.
        w0 = anims[next(iter(anims))][0].size[0]
        half = max(w0 // 2 - bb[0], bb[2] - w0 // 2)
        box = (w0 // 2 - half, bb[1], w0 // 2 + half, bb[3])
        os.makedirs(os.path.join(EN_OUT, en), exist_ok=True)
        for a, fr in anims.items():
            fr = [f.crop(box) for f in fr]
            fw, fh = fr[0].size
            strip = Image.new("RGBA", (fw * len(fr), fh))
            for i, f in enumerate(fr):
                strip.paste(f, (i * fw, 0))
            strip = limit_colors(strip)
            strip.save(os.path.join(EN_OUT, en, a + ".png"))
            data[en + "_" + a] = {"file": "res://art/enemies/%s/%s.png" % (en, a), "anchor": cfg["anchor"],
                                  "frames": len(fr), "fps": EN_FPS.get(en + "_" + a, 12.5), "loop": a in cfg["loop"]}
            print("%-16s %d кадров %dx%d %d цв." % (en + "_" + a, len(fr), fw, fh, colors(strip)))
        first = anims.get("idle", anims.get("fly"))[0].crop(box)
        first.save(os.path.join(EN_OUT, en, "icon.png"))


def main():
    os.makedirs(OUT, exist_ok=True)
    data = {"_comment": "Спрайты предметов (арт PixelLab, собирает tools/art/objects/build_objects.py). "
            "anchor: bottom — середина низа, top — середина верха, center — центр, [x, y] — свой пиксель.",
            "_folder": "res://art/objects/"}
    made = {}
    for name, spec in SPRITES.items():
        im, anchor = make(name, spec)
        if im is None:
            print("нет исходника:", name)
            continue
        im.save(os.path.join(OUT, name + ".png"))
        made[name] = im
        data[name] = {"file": name + ".png", "anchor": anchor}
        print("%-18s %3dx%-3d %2d цв." % (name, im.size[0], im.size[1], colors(im)))
    build_enemies(data)
    data["bat_fly"]["frames"] = 4
    tiles, n = build_tiles()
    if n:
        tiles.save(os.path.join(OUT, "build_tiles.png"))
        made["_build"] = tiles
    with open(os.path.join(ROOT, "data", "object_sprites.json"), "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent="\t")
        f.write("\n")
    for k, p in ICONS_ONLY.items():
        im = src(p)
        if im is not None:
            made["_icon_" + k] = trim(clean(im))
    return made


if __name__ == "__main__":
    main()
