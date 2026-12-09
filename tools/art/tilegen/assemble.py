"""Собирает итоговый тайлсет блоков из лучших клеток (PixelLab v1/v2 и генератора).

python3 tools/art/tilegen/assemble.py <мои_значки.png> <папка art/pixellab/tiles> <вывод art/tiles>

Выбор по каждому блоку — в PICKS. Кромки (blocks_edges.png) строятся из цветов самой
клетки: контур — темнее самого тёмного, верхний блик — самый светлый цвет клетки.
"""
import sys, os, colorsys
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
os.environ.setdefault("TILE_PERIOD", "32")
import gen

T = 32
# id блока -> (источник, номер клетки); "mine" — клетка из blocks.png генератора (стиль N2)
PICKS = {
    0: ("v2", 13),   # земля: запасная клетка v2 — ровная, без швов
    1: ("v2", 1),    # камень: булыжник v2
    2: ("v2", 2),    # дерево: доски v2
    3: ("v2", 3),    # коренная порода v2
    4: ("v2", 4),    # механизм: стальные плиты с заклёпками v2
    5: ("v1", 5),    # люк: доски с железными полосами v1
    6: ("v2", 6),    # трещиноватая стена v2 (тот же камень, что у 1)
    7: ("derive_door", 3),   # дверь тайника = коренная порода v2, чуть светлее
    8: ("mine", 8),  # лента: прозрачный фон есть только у моей
    9: ("mine", 9),  # корпус конвейера: окна под ролики совпадают с кодом Machines.gd
    10: ("derive_water", 1),  # водяной карман = камень v2 в мокрых сине-зелёных тонах + капли
    11: ("mine", 11),  # перегородка: гипсокартон в алюминиевой рамке
    12: ("v2", 12),  # стол: полированное красное дерево v2
}


def load(path):
    return np.array(Image.open(path).convert("RGBA"))


def luma(c):
    return 0.299 * c[0] + 0.587 * c[1] + 0.114 * c[2]


def recolor(tile, fn):
    out = tile.copy()
    cols = {tuple(c) for c in tile[tile[..., 3] > 0][:, :3]}
    for c in cols:
        m = (tile[..., :3] == c).all(-1)
        out[m, :3] = fn(np.array(c))
    return out


def lighten_door(c):
    h, l, s = colorsys.rgb_to_hls(*(c / 255.0))
    return np.array(colorsys.hls_to_rgb(h, min(1, l * 1.12 + 0.015), s)) * 255


def wet(c):
    h, l, s = colorsys.rgb_to_hls(*(c / 255.0))
    return np.array(colorsys.hls_to_rgb(0.53, l * 0.9, min(1, s + 0.28))) * 255


def ramp_from(tile):
    """8 цветов для кромки из цветов самой клетки (по яркости)."""
    px = tile[tile[..., 3] > 0][:, :3]
    cols = sorted({tuple(c) for c in px}, key=luma)
    q = lambda f: np.array(cols[min(len(cols) - 1, int(f * (len(cols) - 1) + 0.5))])
    dark = np.array(cols[0], float)
    outline = (dark * 0.55).astype(int)
    r = [outline, q(0.0), q(0.15), q(0.35), q(0.5), q(0.7), q(0.9), q(1.0)]
    return ["%02x%02x%02x" % tuple(int(v) for v in c) for c in r]


def main(mine_png, pl_dir, out_dir):
    mine = load(mine_png)
    style = dict(gen.STYLES["N2"])
    n = len(gen.ORDER)
    base = np.zeros((T, T * n, 4), np.uint8)
    edges = np.zeros(((n + 1) * T, 16 * T, 4), np.uint8)
    for i, m in enumerate(gen.ORDER):
        src, k = PICKS[i]
        if src == "mine":
            tile = mine[:, k * T:(k + 1) * T]
        elif src == "derive_door":
            tile = recolor(load(f"{pl_dir}/v2/raw/tile_{k}.png"), lighten_door)
        elif src == "derive_water":
            tile = recolor(load(f"{pl_dir}/v2/raw/tile_{k}.png"), wet)
            rng = np.random.default_rng(7)
            hi = np.array(sorted({tuple(c) for c in tile[..., :3].reshape(-1, 3)}, key=luma)[-1])
            for _ in range(7):  # капли-блики
                x, y = rng.integers(2, 30, 2)
                tile[y, x, :3] = np.minimum(hi + 40, 255)
        else:
            tile = load(f"{pl_dir}/{src}/raw/tile_{k}.png")
        tile = tile.copy()
        if m != "tape":
            tile[..., 3] = 255
        base[:, i * T:(i + 1) * T] = tile
        if m in gen.NO_EDGES:
            continue
        st = dict(style)
        st["extra"] = {"_t": ramp_from(tile)}
        gen.EDGE_RAMP[m] = "_t"
        st["ramps"] = dict(style["ramps"])
        st["ramps"].pop(m, None)
        for mask in range(16):
            ov, shape = gen.edge_overlay(st, m, mask)
            edges[i * T:(i + 1) * T, mask * T:(mask + 1) * T] = ov
            if i == 0:
                edges[n * T:(n + 1) * T, mask * T:(mask + 1) * T, :3] = 255
                edges[n * T:(n + 1) * T, mask * T:(mask + 1) * T, 3] = shape
    Image.fromarray(base).save(f"{out_dir}/blocks_base.png", optimize=True)
    Image.fromarray(edges).save(f"{out_dir}/blocks_edges.png", optimize=True)
    Image.fromarray(base).save(f"{out_dir}/blocks.png", optimize=True)
    for i, m in enumerate(gen.ORDER):
        t = base[:, i * T:(i + 1) * T]
        e = edges[i * T:(i + 1) * T].reshape(-1, 4)
        cols = {tuple(c) for c in t[t[..., 3] > 0][:, :3]} | {tuple(c) for c in e[e[:, 3] > 0][:, :3]}
        print(f"{i:2} {m:13} {PICKS[i][0]:13} цветов с кромкой: {len(cols)}")


if __name__ == "__main__":
    main(*sys.argv[1:4])
