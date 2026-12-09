"""Собирает атласы для игры и Tiled.
python3 build.py <стиль> <папка_вывода>
  blocks_base.png   13 материалов по 256×256 в ряд (клетка берёт кусок по x mod 8, y mod 8)
  blocks_edges.png  16 масок × 13 материалов (32×32), строка 13 — форма (срезанные углы)
  blocks.png        13 значков 32×32 для Tiled (тот же порядок, что id в blocks.tsj)
"""
import sys
import numpy as np
from PIL import Image
sys.path.insert(0, __file__.rsplit('/', 1)[0])
import gen
from gen import T, P, ORDER


def build(style_key, out):
    style = gen.STYLES[style_key]
    n = len(ORDER)
    base = np.zeros((P, P * n, 4), np.uint8)
    edges = np.zeros(((n + 1) * T, 16 * T, 4), np.uint8)
    icons = np.zeros((T, T * n, 4), np.uint8)
    for i, m in enumerate(ORDER):
        if m == "tape":
            tile = gen.tape_tile(style)
            tex = np.tile(tile, (P // T, P // T, 1))
        else:
            rgb = gen.MATS[m](style)
            tex = np.dstack([rgb, np.full((P, P), 255, np.uint8)])
        base[:, i * P:(i + 1) * P] = tex
        for mask in range(16):
            if m in gen.NO_EDGES:
                continue
            ov, shape = gen.edge_overlay(style, m, mask)
            edges[i * T:(i + 1) * T, mask * T:(mask + 1) * T] = ov
            if i == 0:
                edges[n * T:(n + 1) * T, mask * T:(mask + 1) * T, :3] = 255
                edges[n * T:(n + 1) * T, mask * T:(mask + 1) * T, 3] = shape
        # значок: клетка (1,1) текстуры со всеми кромками
        t = tex[T:2 * T, T:2 * T].copy()
        if m not in gen.NO_EDGES:
            ov, shape = gen.edge_overlay(style, m, 15)
            a = ov[..., 3:4] / 255.0
            t[..., :3] = (t[..., :3] * (1 - a) + ov[..., :3] * a).astype(np.uint8)
            t[..., 3] = np.minimum(t[..., 3], shape)
        icons[:, i * T:(i + 1) * T] = t
    Image.fromarray(base).save(f"{out}/blocks_base.png", optimize=True)
    Image.fromarray(edges).save(f"{out}/blocks_edges.png", optimize=True)
    Image.fromarray(icons).save(f"{out}/blocks.png", optimize=True)


if __name__ == "__main__":
    build(sys.argv[1], sys.argv[2])
