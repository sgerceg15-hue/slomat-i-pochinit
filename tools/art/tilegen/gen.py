"""Генератор пиксельного тайлсета блоков «Сломать и починить».

Каждый материал = бесшовная текстура 128x128 (4x4 клетки, зацикливается по краям),
клетка берёт кусок по (x mod 4, y mod 4) -> повторов не видно, швов нет.
Поверх — слой кромок (16 масок: какие из 4 сторон смотрят в пустоту).
"""
import numpy as np
from PIL import Image

T = 32
import os
# Период текстуры: 32 = каждый тип блока — одна одинаковая клетка, бесшовная сама с собой
# (как в Tiled). 256 = текстура на 8×8 клеток (вариант по положению клетки).
P = int(os.environ.get("TILE_PERIOD", "32"))
A_ = (P * P) / 65536.0


def cnt(n, lo=1):
    return max(lo, int(round(n * A_)))

BAYER4 = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16.0 - 0.5


def hexc(h):
    h = h.lstrip('#')
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], dtype=np.uint8)


# ---------- периодический шум ----------
def value_noise(rng, cells, size=P):
    g = rng.random((cells, cells))
    xs = np.arange(size) * cells / size
    i0 = np.floor(xs).astype(int)
    f = xs - i0
    f = f * f * (3 - 2 * f)
    i1 = (i0 + 1) % cells
    i0 = i0 % cells
    a = g[np.ix_(i0, i0)]
    b = g[np.ix_(i0, i1)]
    c = g[np.ix_(i1, i0)]
    d = g[np.ix_(i1, i1)]
    fy = f[:, None]
    fx = f[None, :]
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy


def fbm(rng, base=4, octaves=4, size=P):
    out = np.zeros((size, size))
    amp, tot = 1.0, 0.0
    cells = base
    for _ in range(octaves):
        out += amp * value_noise(rng, cells, size)
        tot += amp
        amp *= 0.5
        cells *= 2
    return out / tot


def voronoi(rng, n, sx=1.0, sy=1.0, size=P, jitter_grid=True):
    """Периодический Вороной. sx/sy растягивают клетки (sx<1 -> шире по x)."""
    if jitter_grid:
        k = int(np.ceil(np.sqrt(n)))
        pts = []
        for gy in range(k):
            for gx in range(k):
                pts.append(((gx + 0.15 + 0.7 * rng.random()) / k * size,
                            (gy + 0.15 + 0.7 * rng.random()) / k * size))
        pts = np.array(pts)
    else:
        pts = rng.random((n, 2)) * size
    yy, xx = np.mgrid[0:size, 0:size].astype(float)
    best = np.full((size, size), 1e9)
    second = np.full((size, size), 1e9)
    idx = np.zeros((size, size), int)
    vx = np.zeros((size, size))
    vy = np.zeros((size, size))
    for i, (px, py) in enumerate(pts):
        dx = xx - px
        dy = yy - py
        dx = (dx + size / 2) % size - size / 2
        dy = (dy + size / 2) % size - size / 2
        d = np.sqrt((dx * sx) ** 2 + (dy * sy) ** 2)
        closer = d < best
        second = np.where(closer, best, np.minimum(second, d))
        best = np.where(closer, d, best)
        idx = np.where(closer, i, idx)
        vx = np.where(closer, dx, vx)
        vy = np.where(closer, dy, vy)
    return idx, best, second - best, vx, vy, len(pts)


_YY, _XX = np.mgrid[0:P, 0:P].astype(float)


def wrap_ellipse(mask_fn, cx, cy, rx, ry, size=P):
    yy, xx = _YY, _XX
    dx = (xx - cx + size / 2) % size - size / 2
    dy = (yy - cy + size / 2) % size - size / 2
    return dx, dy, (dx / rx) ** 2 + (dy / ry) ** 2


# ---------- стили ----------
# Рампа: [контур, тень2, тень1, база-, база, база+, свет, блик]
STYLES = {
    "A": {
        "name": "Сочный пиксель",
        "dither": 0.45, "outline": 1, "lip": 2, "detail": 1.0, "levels": None,
        "ramps": {
            "dirt":    ["1a0d14", "35191a", "552c20", "70402a", "8a5432", "a66b3e", "c88a52", "e4b06e"],
            "stone":   ["12111c", "262536", "3c3c50", "535468", "6a6d82", "868b9e", "a6adbd", "d0d7df"],
            "bedrock": ["0c0a10", "1b1621", "261f2e", "302838", "3b3245", "483e54", "5a4e69", "71658a"],
            "wood":    ["170b0b", "3a1d14", "5e3218", "7f4a22", "9d602c", "bb7c3c", "d89c56", "eec27e"],
            "pebble":  ["12111c", "3c3c50", "6a6d82", "a6adbd"],
        },
    },
    "B": {
        "name": "Глубокая шахта",
        "dither": 0.8, "outline": 1, "lip": 1, "detail": 1.3, "levels": None,
        "ramps": {
            "dirt":    ["0f0a0c", "211514", "33211b", "432c22", "523729", "634431", "7d5a3f", "a07a55"],
            "stone":   ["0c0c10", "1c1d24", "2b2d36", "393c46", "474b56", "585d68", "737985", "9aa0a8"],
            "bedrock": ["08070a", "111015", "18161d", "1f1c24", "26222c", "2e2934", "3a3441", "4c4554"],
            "wood":    ["0e0807", "24150f", "3a2216", "4e2f1c", "613c22", "754b2b", "906239", "b4854f"],
            "pebble":  ["0c0c10", "2b2d36", "4b4f5a", "7a808b"],
        },
    },
    "C": {
        "name": "Мультяшный",
        "dither": 0.0, "outline": 2, "lip": 3, "detail": 0.5, "levels": [2, 3, 5, 6],
        "ramps": {
            "dirt":    ["1c0f12", "3d1f1a", "5e3222", "7a4428", "93552f", "ad6a39", "cf8d4e", "efb877"],
            "stone":   ["131222", "2a2a3f", "414359", "585b73", "70748c", "8d92a8", "b0b6c8", "dde2ea"],
            "bedrock": ["0d0b12", "1a1622", "251f2e", "2f2839", "3a3245", "473e54", "5a4f69", "726683"],
            "wood":    ["190c0c", "3f1f15", "65361a", "884f24", "a6652e", "c4823f", "e0a35b", "f5c987"],
            "pebble":  ["131222", "414359", "70748c", "b0b6c8"],
        },
    },
}


def quantize(v, style, lo=1, hi=6):
    """v в [0,1] -> индекс рампы lo..hi с упорядоченным дизерингом."""
    yy, xx = np.mgrid[0:v.shape[0], 0:v.shape[1]]
    d = BAYER4[yy % 4, xx % 4] * style["dither"]
    idx = np.clip(np.floor(v * (hi - lo + 1) + d + lo), lo, hi).astype(int)
    if style["levels"]:
        lv = np.array(style["levels"])
        # к ближайшему разрешённому уровню
        idx = lv[np.abs(idx[..., None] - lv[None, None, :]).argmin(-1)]
    return idx


def ramp_img(idx, ramp):
    pal = np.stack([hexc(c) for c in ramp])
    return pal[idx]


# ---------- материалы ----------
def emboss(n, k=1):
    return n - np.roll(np.roll(n, k, 0), k, 1)


def _win(cx, cy, r):
    ys = np.arange(int(cy - r - 3), int(cy + r + 4))
    xs = np.arange(int(cx - r - 3), int(cx + r + 4))
    yy, xx = np.meshgrid(ys, xs, indexing="ij")
    return ys % P, xs % P, (xx - cx).astype(float), (yy - cy).astype(float)


def lumps(rng, q, count, rmin, rmax, tones, squash=(0.55, 0.9), hl=2, sh=1):
    """Рисует комки (в индексах рампы) поверх q: свет сверху-слева, тень снизу-справа."""
    items = sorted([(rng.random() * P, rng.random() * P, rmin + rng.random() * (rmax - rmin),
                     tones[rng.integers(0, len(tones))]) for _ in range(count)], key=lambda t: t[1])
    for cx, cy, r, tone in items:
        rx, ry = r, r * (squash[0] + rng.random() * (squash[1] - squash[0]))
        ys, xs, dx, dy = _win(cx, cy, r)
        sub = q[np.ix_(ys, xs)]
        e = (dx / rx) ** 2 + (dy / ry) ** 2
        es = ((dx - 1) / rx) ** 2 + ((dy - 1) / ry) ** 2
        shadow = (es <= 1.0) & (e > 1.0)
        sub[shadow] = np.minimum(sub[shadow], sh)
        inner = e <= 1.0
        sub[inner] = tone
        rim = inner & (es > 1.0)
        sub[rim] = np.minimum(tone + hl, 7)
        low = inner & ((dx / rx) * 0.4 + (dy / ry) > 0.55)
        sub[low] = np.maximum(tone - 1, 1)
        q[np.ix_(ys, xs)] = sub
    return q


def mat_dirt(style, seed=11):
    rng = np.random.default_rng(seed)
    det = style["detail"]
    dr = style["ramps"]["dirt"]
    n1 = fbm(rng, 8, 3)
    if P < 128:
        n1 = fbm(rng, 16, 2)
    v = 0.33 + (n1 - 0.5) * (0.6 if P >= 128 else 0.35)
    q = quantize(np.clip(v, 0, 0.999), style, 1, 6)
    q = np.clip(q, 2, 4)
    if P >= 128:
        q = lumps(rng, q, cnt(680, 16), 2.5, 6.5, [3, 3, 4, 4, 5], hl=1, sh=2)
        q = lumps(rng, q, cnt(280 * det, 8), 1.2, 2.8, [4, 5, 5], hl=1, sh=2)
    else:
        # одна клетка повторяется: мелкие ровные комочки без «приметных» пятен
        q = lumps(rng, q, 26, 1.8, 3.6, [3, 3, 4, 4], hl=1, sh=2)
        q = lumps(rng, q, 12, 1.0, 1.8, [4, 4, 5], hl=1, sh=2)
    if style["levels"]:
        lv = np.array([0, 1] + style["levels"] + [7])
        q = lv[np.abs(q[..., None] - lv[None, None, :]).argmin(-1)]
    img = ramp_img(q, dr)
    if style.get("tints") and P >= 128:
        zone = fbm(rng, 4, 2)
        reg = np.where(zone > 0.58, 1, np.where(zone < 0.40, 2, 0))
        img = apply_tints(img, dr, reg, style["tints"])
    # корешки
    for _ in range(cnt(12 * det, 0)):
        x, y = rng.random() * P, rng.random() * P
        ang = rng.random() * np.pi
        for s in range(int(8 + rng.random() * 12)):
            ang += (rng.random() - 0.5) * 0.8
            x = (x + np.cos(ang)) % P
            y = (y + abs(np.sin(ang)) * 0.8 + 0.2) % P
            img[int(y), int(x)] = hexc(dr[2])
            img[(int(y) - 1) % P, int(x)] = hexc(dr[5]) if rng.random() < 0.25 else img[(int(y) - 1) % P, int(x)]
    # камушки
    pr = style["ramps"]["pebble"]
    for _ in range(cnt(60 * det, 0) if P >= 128 else 0):
        cx, cy = rng.random() * P, rng.random() * P
        rx = (1.3 + rng.random() * 2.2) if P >= 128 else 1.2 + rng.random() * 0.6
        ry = rx * (0.6 + rng.random() * 0.35)
        ys, xs, dx, dy = _win(cx, cy, rx)
        sub = img[np.ix_(ys, xs)]
        ee = (dx / rx) ** 2 + (dy / ry) ** 2
        inner = ee <= 1.0
        rim = (ee > 1.0) & (ee <= 2.0)
        sub[rim & (dy > 0)] = hexc(dr[1])
        sub[rim & (dy <= 0) & (dx < 0)] = hexc(dr[5])
        sub[inner] = hexc(pr[2])
        sub[inner & ((dx + dy) > rx * 0.3)] = hexc(pr[1])
        sub[inner & ((dx + dy) < -rx * 0.6)] = hexc(pr[3])
        img[np.ix_(ys, xs)] = sub
    # крупинки
    for _ in range(cnt(200 * det, 5)):
        x, y = rng.integers(0, P, 2)
        img[y, x] = hexc(dr[6])
        img[(y + 1) % P, x] = hexc(dr[2])
    return img


def rock_like(style, rampname, seed, n, sx, sy, contrast, crack, base):
    rng = np.random.default_rng(seed)
    det = style["detail"]
    idx, f1, edge, vx, vy, k = voronoi(rng, n, sx, sy)
    tone = rng.random(k)[idx]
    nz = fbm(rng, 8, 3)
    L = np.array([-0.62, -0.78])
    # нормаль «подушки»: к краю камня поверхность наклоняется
    r = np.sqrt(vx ** 2 + vy ** 2) + 1e-6
    tilt = np.clip(1.0 - edge / 6.0, 0, 1)  # 1 у края, 0 в центре
    lam = (vx / r * L[0] + vy / r * L[1]) * tilt
    v = base + 0.16 * tone + 0.18 * (nz - 0.5) * det + contrast * lam
    v = np.clip(v, 0, 0.999)
    q = quantize(v, style, 2, 6)
    # швы
    q = np.where(edge < crack, 1, q)
    q = np.where((edge >= crack) & (edge < crack + 0.9) & (lam < -0.05), 2, q)
    q = np.where((edge >= crack) & (edge < crack + 1.0) & (lam > 0.25), np.minimum(q + 1, 7), q)
    img = ramp_img(q, style["ramps"][rampname])
    if style.get("tints"):
        reg = (rng.random(k) * 3).astype(int)[idx]
        img = apply_tints(img, style["ramps"][rampname], reg, style["tints"])
    # мелкие сколы-блики
    rr = style["ramps"][rampname]
    for _ in range(cnt(160 * det, 4)):
        x, y = rng.integers(0, P, 2)
        if edge[y, x] > 3:
            img[y, x] = hexc(rr[6])
            img[(y + 1) % P, x] = hexc(rr[3])
    return img


def mat_stone(style):
    return rock_like(style, "stone", 23, cnt(80, 5), 1.0, 1.0, 0.33, 1.0, 0.42)


def mat_bedrock(style):
    img = rock_like(style, "bedrock", 37, cnt(48, 5), 0.75, 1.1, 0.22, 1.0, 0.40)
    # горизонтальные пласты
    rng = np.random.default_rng(5)
    rr = style["ramps"]["bedrock"]
    off = (value_noise(rng, 4, P)[0] * 6).astype(int)
    for band in ((20, 61, 101, 150, 197, 236) if P >= 128 else ()):
        for x in range(P):
            y = (band + off[x]) % P
            if rng.random() < 0.85:
                img[y, x] = hexc(rr[1])
                img[(y + 1) % P, x] = hexc(rr[4])
    return img


def mat_wood(style):
    rng = np.random.default_rng(51)
    det = style["detail"]
    rr = style["ramps"]["wood"]
    H = 8
    out = np.zeros((P, P), int)
    img = np.zeros((P, P, 3), np.uint8)
    grain = fbm(rng, 4, 3)
    for row in range(P // H):
        y0 = row * H
        offset = (row * 13 + rng.integers(0, 32)) % P
        lengths = []
        tot = 0
        while tot < P:
            l = int(rng.choice([32, 48, 64]))
            l = min(l, P - tot)
            lengths.append(l)
            tot += l
        x = offset
        for l in lengths:
            tone = rng.random() * 0.12
            ph = rng.random() * 6
            for i in range(l):
                xx = (x + i) % P
                for j in range(H):
                    yy = y0 + j
                    g = np.sin((i * 0.18 + j * 1.3 + ph) + grain[yy, xx] * 6) * 0.5 + 0.5
                    v = 0.38 + tone + 0.18 * (g - 0.5) * det + (0.06 if j < 3 else -0.03)
                    lvl = quantize(np.array([[v]]), style, 2, 6)[0, 0] if False else None
                    out[yy, xx] = 0
                    img[yy, xx] = 0
                    out[yy, xx] = int(np.clip(np.floor(v * 5 + 2 + BAYER4[yy % 4, xx % 4] * style["dither"]), 2, 6))
                # верх/низ доски
                out[y0, xx] = 6 if out[y0, xx] < 6 else 7
                out[y0 + H - 1, xx] = 1
                out[y0 + H - 2, xx] = min(out[y0 + H - 2, xx], 3)
            # торцы
            for j in range(H):
                out[y0 + j, x % P] = 1
                out[y0 + j, (x + 1) % P] = min(out[y0 + j, (x + 1) % P] + 1, 7) if j < H - 1 else 1
            # гвозди
            for nx in (x + 3, x + l - 3):
                out[y0 + 3, nx % P] = 0
                out[y0 + 2, nx % P] = 7
            # сучок
            if rng.random() < 0.5 * det and l >= 32:
                kx = (x + 8 + rng.integers(0, l - 16)) % P
                out[y0 + 3, kx] = 1
                out[y0 + 4, kx] = 2
                out[y0 + 3, (kx + 1) % P] = 2
            x += l
    if style["levels"]:
        lv = np.array([0, 1] + style["levels"] + [7])
        out = lv[np.abs(out[..., None] - lv[None, None, :]).argmin(-1)]
    return ramp_img(out, rr)


MATS = {"dirt": mat_dirt, "stone": mat_stone, "bedrock": mat_bedrock, "wood": mat_wood}


# ---------- кромки ----------
UP, RIGHT, DOWN, LEFT = 1, 2, 4, 8


def edge_overlay(style, mat, mask, seed=0):
    """RGBA 32x32 поверх клетки + форма (альфа клетки): кромка там, где сосед — пустота."""
    rr = [hexc(c) for c in ramp(style, EDGE_RAMP.get(mat, mat))]
    o = np.zeros((T, T, 4), np.uint8)
    shape = np.full((T, T), 255, np.uint8)
    ow = style["outline"]
    lip = style["lip"]
    xs = np.arange(T)
    # неровность кромки с периодом 32 -> стыкуется с соседями
    wob = np.round(1.0 + 0.9 * np.sin(xs * 2 * np.pi / 32 * 3 + 0.7)
                   + 0.7 * np.sin(xs * 2 * np.pi / 32 * 5 + 2.1)).astype(int)
    wob = np.clip(wob, 0, 2)
    black = np.array([8, 5, 10], np.uint8)

    def put(y, x, c, a=255):
        if 0 <= y < T and 0 <= x < T:
            if a < 255 and o[y, x, 3] == 255:
                return
            if a < 255 and style.get("solid_ao"):
                # тень сплошной полосой из цвета рампы (без новых цветов)
                if a >= 90:
                    o[y, x, :3] = rr[1]
                    o[y, x, 3] = 255
                return
            if a < 255 and style.get("dither_ao"):
                # тень дизерингом из цвета палитры (без полупрозрачности)
                if BAYER4[y % 4, x % 4] + 0.5 < a / 160.0:
                    o[y, x, :3] = rr[1]
                    o[y, x, 3] = 255
                return
            o[y, x, :3] = c
            o[y, x, 3] = a

    # тени (AO) — сначала, полупрозрачные
    ao = [110, 60, 28]
    if mask & DOWN:
        for x in xs:
            for j, a in enumerate(ao):
                put(T - 1 - ow - j, x, black, a)
    if mask & RIGHT:
        for y in xs:
            for j, a in enumerate(ao[:2]):
                put(y, T - 1 - ow - j, black, a - 20)
    # сплошные кромки
    if mask & UP:
        for x in xs:
            for j in range(ow):
                put(j, x, rr[0])
            extra = wob[x] if mat == "dirt" else 0
            for j in range(lip + extra):
                c = rr[7] if j == 0 else (rr[6] if j < lip else rr[5])
                o[ow + j, x, :3] = c
                o[ow + j, x, 3] = 255
            if mat == "dirt":
                o[ow + lip + extra, x, :3] = rr[2]
                o[ow + lip + extra, x, 3] = 255
    if mask & DOWN:
        for x in xs:
            for j in range(ow):
                o[T - 1 - j, x, :3] = rr[0]; o[T - 1 - j, x, 3] = 255
            if mat == "dirt" and (x * 11) % 9 == 0:  # корешки свисают
                o[T - 2 - ow, x, :3] = rr[1]; o[T - 2 - ow, x, 3] = 255
    if mask & LEFT:
        for y in xs:
            for j in range(ow):
                o[y, j, :3] = rr[0]; o[y, j, 3] = 255
            if not (mask & UP and y < ow + lip) and not (mask & DOWN and y >= T - ow - 1):
                if o[y, ow, 3] < 255:
                    o[y, ow, :3] = rr[5]; o[y, ow, 3] = 255 if (style.get("dither_ao") or style.get("solid_ao")) else 200
    if mask & RIGHT:
        for y in xs:
            for j in range(ow):
                o[y, T - 1 - j, :3] = rr[0]; o[y, T - 1 - j, 3] = 255
    # скруглённые наружные углы
    corner = [(0, 0), (0, 1), (1, 0)] if ow == 1 else [(0, 0), (0, 1), (0, 2), (1, 0), (2, 0), (1, 1)]
    inner = [(1, 1)] if ow == 1 else [(2, 1), (1, 2), (2, 2)]
    for (cy, cx, need) in ((0, 0, UP | LEFT), (0, 1, UP | RIGHT), (1, 0, DOWN | LEFT), (1, 1, DOWN | RIGHT)):
        if mask & need == need:
            for (a, b) in corner:
                y = a if cy == 0 else T - 1 - a
                x = b if cx == 0 else T - 1 - b
                o[y, x] = 0
                shape[y, x] = 0
            for (a, b) in inner:
                y = a if cy == 0 else T - 1 - a
                x = b if cx == 0 else T - 1 - b
                o[y, x, :3] = rr[0]; o[y, x, 3] = 255
    return o, shape


# ================= остальные блоки =================
EXTRA_RAMPS = {
    "mechanism": ["0b0f15", "1c2833", "2b3e4d", "3a5366", "4a6880", "62849c", "88a7bc", "c2d6e3"],
    "iron":      ["0e0c12", "201e28", "32303c", "464452", "5c5a69", "767484", "9896a4", "c4c2cc"],
    "cracked":   ["120f10", "2a2324", "3e3433", "554843", "6b5d55", "82756a", "a09484", "c7bca8"],
    "secret_door": ["0e0b12", "1f1925", "2b2433", "352d3e", "40374a", "4c4257", "5e536b", "766a86"],
    "water_pocket": ["0a1018", "15233a", "1f3450", "2a4664", "385b78", "4a7590", "6c9fb4", "b0e2ec"],
    "partition": ["1c1b20", "4a4844", "6a675f", "858175", "a09b8c", "b7b2a3", "cfcabd", "ece8dc"],
    "table":     ["110806", "2b170f", "412516", "573822", "6c482d", "85603d", "a77f55", "d4ad80"],
    "hatch":     ["170b0b", "36190f", "552d15", "73421e", "8f5627", "ac7035", "cb8f4c", "e6b676"],
    "tape":      ["0e0c12", "e0463c", "a82e28", "f4efe6", "c9c2b4", "f2c230", "201e28", "4a4856"],
}


def ramp(style, name):
    r = style["ramps"].get(name) or style.get("extra", {}).get(name) or EXTRA_RAMPS[name]
    if name not in style["ramps"] and name not in style.get("extra", {}) and style.get("shade"):
        r = [shade_hex(c, *style["shade"]) for c in r]
    return r


def shade_hex(h, dark, desat):
    c = hexc(h).astype(float)
    g = c.mean()
    c = (c * (1 - desat) + g * desat) * (1 - dark)
    return "%02x%02x%02x" % tuple(np.clip(c, 0, 255).astype(int))


STYLES["B"]["shade"] = (0.28, 0.3)


def tiled(make, nvar, seed):
    """Собирает текстуру P×P из клеток 32×32 (nvar вариантов, выбор по хешу клетки)."""
    rng = np.random.default_rng(seed)
    tiles = [make(rng, i) for i in range(nvar)]
    img = np.zeros((P, P, 3), np.uint8)
    for ty in range(P // T):
        for tx in range(P // T):
            k = (tx * 7 + ty * 13 + tx * ty) % nvar
            img[ty * T:(ty + 1) * T, tx * T:(tx + 1) * T] = tiles[k]
    return img


def bevel_panel(q, x0, y0, w, h, light=6, dark=2, edge=0):
    q[y0, x0:x0 + w] = light
    q[y0:y0 + h, x0] = light
    q[y0 + h - 1, x0:x0 + w] = dark
    q[y0:y0 + h, x0 + w - 1] = dark
    if edge is not None:
        pass


def rivet(q, x, y):
    q[y, x] = 7
    q[y, x + 1] = 5
    q[y + 1, x] = 5
    q[y + 1, x + 1] = 1


def mat_mechanism(style):
    def make(rng, i):
        q = np.full((T, T), 4)
        # шлифовка: редкие светлые горизонтальные штрихи
        for _ in range(10):
            x, y = rng.integers(3, 24), rng.integers(3, 29)
            q[y, x:x + rng.integers(3, 8)] = 5 if rng.random() < 0.7 else 3
        # царапины
        for _ in range(3):
            x, y = rng.integers(4, 26, 2)
            l = rng.integers(3, 8)
            for k in range(l):
                if y + k // 3 < T - 3 and x + k < T - 3:
                    q[y + k // 3, x + k] = 6
        bevel_panel(q, 0, 0, T, T, 6, 2)
        q[1, 1:T - 1] = 5
        q[T - 2, 1:T - 1] = 3
        for (x, y) in ((3, 3), (T - 5, 3), (3, T - 5), (T - 5, T - 5)):
            rivet(q, x, y)
        # шов-полоса посередине
        if i % 2 == 0:
            q[15, 4:T - 4] = 2
            q[16, 4:T - 4] = 5
        else:
            q[4:T - 4, 15] = 2
            q[4:T - 4, 16] = 5
        return ramp_img(q, ramp(style, "mechanism"))
    return tiled(make, 2, 61)


def mat_hatch(style):
    wr = ramp(style, "hatch")
    ir = ramp(style, "iron")

    def make(rng, i):
        q = np.zeros((T, T), int)
        for row in range(4):
            y0 = row * 8
            for y in range(8):
                for x in range(T):
                    g = np.sin(x * 0.25 + y * 1.1 + row * 2 + i) * 0.5 + 0.5
                    q[y0 + y, x] = 3 + int(g * 2.2 + BAYER4[y % 4, x % 4] * 0.4 * min(style["dither"] * 2, 1))
            q[y0, :] = 6
            q[y0 + 7, :] = 1
        img = ramp_img(np.clip(q, 0, 7), wr)
        # железные полосы с заклёпками
        for x0 in (5, 24):
            img[:, x0:x0 + 3] = hexc(ir[3])
            img[:, x0] = hexc(ir[5])
            img[:, x0 + 2] = hexc(ir[1])
            for y in (3, 11, 19, 27):
                img[y, x0 + 1] = hexc(ir[7])
                img[y + 1, x0 + 1] = hexc(ir[0])
        return img
    return tiled(make, 2, 71)


def mat_cracked(style):
    s2 = dict(style)
    s2["ramps"] = dict(style["ramps"])
    s2["ramps"]["cracked"] = ramp(style, "cracked")
    img = rock_like(s2, "cracked", 83, cnt(140, 6), 1.0, 1.0, 0.3, 1.0, 0.45)
    # сеть трещин поверх
    rng = np.random.default_rng(84)
    rr = s2["ramps"]["cracked"]
    for _ in range(cnt(90, 2)):
        x, y = rng.random() * P, rng.random() * P
        ang = rng.random() * 2 * np.pi
        for s in range(int(8 + rng.random() * 14)):
            ang += (rng.random() - 0.5) * 1.2
            x = (x + np.cos(ang)) % P
            y = (y + np.sin(ang)) % P
            img[int(y), int(x)] = hexc(rr[0])
            img[int(y), (int(x) + 1) % P] = hexc(rr[2])
            img[(int(y) - 1) % P, int(x)] = hexc(rr[6]) if rng.random() < 0.3 else img[(int(y) - 1) % P, int(x)]
    return img


def mat_secret_door(style):
    s2 = dict(style)
    s2["ramps"] = dict(style["ramps"])
    s2["ramps"]["secret_door"] = ramp(style, "secret_door")
    return rock_like(s2, "secret_door", 37, cnt(48, 5), 0.75, 1.1, 0.22, 1.0, 0.42)


def mat_water_pocket(style):
    s2 = dict(style)
    s2["ramps"] = dict(style["ramps"])
    rr = ramp(style, "water_pocket")
    s2["ramps"]["water_pocket"] = rr
    img = rock_like(s2, "water_pocket", 91, cnt(110, 5), 1.0, 1.0, 0.3, 1.0, 0.40)
    rng = np.random.default_rng(92)
    # мокрые блики и капли
    for _ in range(cnt(140, 4)):
        x, y = rng.integers(0, P, 2)
        img[y, x] = hexc(rr[7])
        img[(y + 1) % P, x] = hexc(rr[5])
    for _ in range(cnt(40, 1)):
        x, y = rng.integers(0, P, 2)
        for k in range(rng.integers(2, 6)):
            img[(y + k) % P, x] = hexc(rr[6] if k == 0 else rr[4])
    return img


def mat_partition(style):
    pr = ramp(style, "partition")
    ir = ramp(style, "iron")

    def make(rng, i):
        q = np.full((T, T), 5)
        for _ in range(14):
            x, y = rng.integers(4, 28, 2)
            q[y, x] = 4 if rng.random() < 0.6 else 6
        q[T - 1, :] = 2       # горизонтальный шов между листами
        q[T - 2, :] = 4
        q[0, :] = 6
        # дырочки от шурупов
        for y in (6, 16, 26):
            q[y, 6] = 2
            q[y, T - 7] = 2
        img = ramp_img(q, pr)
        # алюминиевые стойки по бокам
        img[:, 0:3] = hexc(ir[5])
        img[:, 0] = hexc(ir[6])
        img[:, 2] = hexc(ir[3])
        img[:, T - 3:T] = hexc(ir[4])
        img[:, T - 1] = hexc(ir[2])
        return img
    return tiled(make, 3, 101)


def _brighter(px, rr):
    cols = [hexc(c) for c in rr]
    for i, c in enumerate(cols):
        if (px == c).all():
            return cols[min(i + 1, 7)]
    return px


def mat_table(style):
    s2 = dict(style)
    s2["ramps"] = dict(style["ramps"])
    s2["ramps"]["wood"] = ramp(style, "table")
    img = mat_wood(s2)
    # полировка: диагональные блики
    rr = s2["ramps"]["wood"]
    for d in range(0, P * 2, 37):
        for k in range(P):
            x, y = (d - k) % P, k
            if (k // 3) % 5 == 0:
                img[y, x] = _brighter(img[y, x], rr)
    return img


def tape_tile(style):
    """Ограждение: два столбика и полосатая лента, остальное прозрачно (RGBA 32×32)."""
    tr = [hexc(c) for c in ramp(style, "tape")]
    o = np.zeros((T, T, 4), np.uint8)
    for x0 in (2, T - 7):
        o[1:T, x0:x0 + 5, :3] = tr[7]
        o[1:T, x0, :3] = tr[0]
        o[1:T, x0 + 4, :3] = tr[0]
        o[1:T, x0 + 1, :3] = tr[4]
        o[1:T, x0:x0 + 5, 3] = 255
        o[0, x0 + 1:x0 + 4, :3] = tr[5]
        o[0, x0 + 1:x0 + 4, 3] = 255
        o[T - 3:T, x0 - 1:x0 + 6, :3] = tr[6]
        o[T - 3:T, x0 - 1:x0 + 6, 3] = 255
    for row in (7, 19):
        for x in range(1, T - 1):
            stripe = ((x + row) // 4) % 2 == 0
            for j in range(6):
                c = tr[1] if stripe else tr[3]
                if j == 0:
                    c = tr[0]
                elif j == 5:
                    c = tr[2] if stripe else tr[4]
                o[row + j, x, :3] = c
                o[row + j, x, 3] = 255
    return o


def mat_conveyor(style):
    ir = ramp(style, "iron")

    def make(rng, i):
        q = np.full((T, T), 3)
        n = fbm(rng, 2, 2, T)
        q[n > 0.6] = 4
        q[:8, :] = 1  # место под ленту (лента рисуется кодом)
        q[8, :] = 6
        q[T - 1, :] = 1
        q[T - 2, :] = 2
        # окна под ролики
        for cx in (6, T - 6):
            yy, xx = np.mgrid[0:T, 0:T]
            d = (xx - cx) ** 2 + (yy - 16) ** 2
            q[d <= 36] = 1
            q[(d <= 36) & (d > 25) & (yy < 16)] = 0
        # заклёпки и рёбра
        for x in (12, 19):
            q[12:28, x] = 5
            q[12:28, x + 1] = 2
        rivet(q, 15, 26)
        rivet(q, 15, 11)
        return ramp_img(q, ir)
    return tiled(make, 1, 111)


MATS.update({
    "mechanism": mat_mechanism, "hatch": mat_hatch, "cracked": mat_cracked,
    "secret_door": mat_secret_door, "water_pocket": mat_water_pocket,
    "partition": mat_partition, "table": mat_table, "conveyor": mat_conveyor,
})

# порядок как в blocks.tsj (id 0..12)
ORDER = ["dirt", "stone", "wood", "bedrock", "mechanism", "hatch", "cracked",
         "secret_door", "tape", "conveyor", "water_pocket", "partition", "table"]
# кромки: у каких блоков рисовать контур к пустоте
EDGE_RAMP = {"hatch": "hatch", "table": "table", "partition": "partition", "mechanism": "mechanism",
             "cracked": "cracked", "secret_door": "secret_door", "water_pocket": "water_pocket",
             "conveyor": "iron"}
NO_EDGES = {"tape"}


# ================= стили на палитрах Lospec =================
def _palette_style(name, ramps, extra):
    s = dict(STYLES["A"])
    s["name"] = name
    s["ramps"] = ramps
    s["extra"] = extra
    s["dither_ao"] = True
    return s


STYLES["AAP"] = _palette_style("AAP-64", {
    "dirt":    ["141013", "221c1a", "322b28", "71413b", "8e5252", "bb7547", "dba463", "f4d29c"],
    "stone":   ["060608", "242234", "333941", "4a5462", "6d758d", "8b93af", "b3b9d1", "dae0ea"],
    "bedrock": ["060608", "141013", "242234", "242234", "403353", "403353", "4a5462", "6d758d"],
    "wood":    ["141013", "322b28", "5b3138", "71413b", "bb7547", "dba463", "f4d29c", "fef3c0"],
    "pebble":  ["060608", "4a5462", "8b93af", "dae0ea"],
}, {
    "mechanism": ["060608", "242234", "4a5462", "477d85", "588dbe", "849be4", "b9bffb", "e3e6ff"],
    "iron":      ["060608", "141013", "242234", "333941", "4a5462", "6d758d", "8b93af", "b3b9d1"],
    "cracked":   ["141013", "221c1a", "423934", "5a4e44", "796755", "a08662", "c7b08b", "e4d2aa"],
    "secret_door": ["060608", "141013", "242234", "403353", "403353", "4a5462", "6d758d", "8b93af"],
    "water_pocket": ["060608", "122020", "143464", "477d85", "588dbe", "249fde", "a6fcdb", "ffffff"],
    "partition": ["242234", "5a4e44", "796755", "a08662", "c7b08b", "e4d2aa", "f4d29c", "fef3c0"],
    "table":     ["141013", "221c1a", "3b1725", "5b3138", "71413b", "8e5252", "ba756a", "e9b5a3"],
    "hatch":     ["141013", "322b28", "5b3138", "71413b", "bb7547", "bb7547", "dba463", "f4d29c"],
    "tape":      ["060608", "df3e23", "b4202a", "ffffff", "dae0ea", "ffd541", "242234", "4a5462"],
})

STYLES["RES"] = _palette_style("Resurrect-64", {
    "dirt":    ["2e222f", "45293f", "6e2727", "7a3045", "9e4539", "966c6c", "ab947a", "e6904e"],
    "stone":   ["2e222f", "313638", "3e3546", "625565", "7f708a", "9babb2", "c7dcd0", "ffffff"],
    "bedrock": ["2e222f", "2e222f", "3e3546", "45293f", "625565", "694f62", "7f708a", "9babb2"],
    "wood":    ["2e222f", "4c3e24", "9e4539", "cd683d", "e6904e", "fbb954", "f9c22b", "fbff86"],
    "pebble":  ["2e222f", "625565", "9babb2", "c7dcd0"],
}, {
    "mechanism": ["2e222f", "323353", "484a77", "625565", "7f708a", "9babb2", "c7dcd0", "ffffff"],
    "iron":      ["2e222f", "313638", "3e3546", "625565", "7f708a", "9babb2", "c7dcd0", "ffffff"],
    "cracked":   ["2e222f", "3e3546", "694f62", "966c6c", "ab947a", "ab947a", "c7dcd0", "ffffff"],
    "secret_door": ["2e222f", "2e222f", "3e3546", "45293f", "625565", "694f62", "7f708a", "9babb2"],
    "water_pocket": ["2e222f", "323353", "0b5e65", "0b8a8f", "0eaf9b", "4d9be6", "8fd3ff", "ffffff"],
    "partition": ["3e3546", "7f708a", "9babb2", "b2ba90", "c7dcd0", "c7dcd0", "ffffff", "ffffff"],
    "table":     ["2e222f", "45293f", "6e2727", "7a3045", "9e4539", "966c6c", "cd683d", "e6904e"],
    "hatch":     ["2e222f", "4c3e24", "9e4539", "cd683d", "e6904e", "e6904e", "fbb954", "f9c22b"],
    "tape":      ["2e222f", "e83b3b", "ae2334", "ffffff", "c7dcd0", "f9c22b", "3e3546", "625565"],
})


# Без палитры: до 32 цветов на блок, без дизеринга, тени сплошные.
STYLES["N"] = dict(STYLES["A"], name="Без дизеринга", dither=0.0, solid_ao=True, detail=0.8)



# ---------- оттенки по областям (больше цветов без дизеринга) ----------
def tint_hex(h, shift):
    c = hexc(h).astype(int) + np.array(shift)
    return "%02x%02x%02x" % tuple(np.clip(c, 0, 255))


def apply_tints(img, rr, region, tints):
    """region: карта 0..n; область k>0 перекрашивается рампой rr со сдвигом tints[k-1]."""
    out = img.copy()
    base = [hexc(c) for c in rr]
    for k, shift in enumerate(tints, start=1):
        sel = region == k
        for c in base:
            m = sel & (img == c).all(-1)
            out[m] = hexc(tint_hex("%02x%02x%02x" % tuple(c), shift))
    return out

STYLES["N2"] = dict(STYLES["N"], name="Без дизеринга, больше оттенков", tints=[(10, -2, -10), (-8, -2, 8)])
