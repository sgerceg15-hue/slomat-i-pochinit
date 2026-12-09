import sys, json, numpy as np
from PIL import Image, ImageDraw, ImageFont
import os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen
from gen import T, P

REPO = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', '..'))
SYM = {1: 'dirt', 2: 'stone', 3: 'wood', 4: 'bedrock'}


def compose(grid, style, cache, snap_to=None):
    h, w = len(grid), len(grid[0])
    out = np.zeros((h * T, w * T, 4), np.uint8)
    for y in range(h):
        for x in range(w):
            m = grid[y][x]
            if not m:
                continue
            if m not in cache:
                if m == 'tape':
                    cache[m] = np.tile(gen.tape_tile(style), (P // T, P // T, 1))
                else:
                    cache[m] = np.dstack([gen.MATS[m](style), np.full((P, P), 255, np.uint8)])
            tex = cache[m]
            vx, vy = (x % (P // T)) * T, (y % (P // T)) * T
            base = tex[vy:vy + T, vx:vx + T]
            mask = 0
            def air(yy, xx):
                if yy < 0 or yy >= h or xx < 0 or xx >= w:
                    return False
                return grid[yy][xx] in (None, 'tape')
            if m != 'tape':
                if air(y - 1, x): mask |= 1
                if air(y, x + 1): mask |= 2
                if air(y + 1, x): mask |= 4
                if air(y, x - 1): mask |= 8
            key = ('edge', m, mask)
            if key not in cache:
                cache[key] = gen.edge_overlay(style, m, mask)
            ov, shape = cache[key]
            tile = base.copy()
            tile[..., 3] = np.minimum(base[..., 3], shape)
            a = ov[..., 3:4] / 255.0
            tile[..., :3] = (tile[..., :3] * (1 - a) + ov[..., :3] * a).astype(np.uint8)
            out[y * T:(y + 1) * T, x * T:(x + 1) * T] = tile
    if snap_to:
        import palettes
        out = palettes.snap(out, snap_to)
    return out


def bg(hpx, wpx):
    yy = np.linspace(0, 1, hpx)[:, None]
    top = np.array([0x1c, 0x17, 0x22]); bot = np.array([0x12, 0x0e, 0x16])
    img = (top * (1 - yy) + bot * yy)[:, None, :].repeat(wpx, 1)[:, :, 0, :] if False else None
    a = np.zeros((hpx, wpx, 3))
    a[:] = top * (1 - yy[..., None][:, 0]) + bot * yy[..., None][:, 0] if False else 0
    for c in range(3):
        a[..., c] = top[c] * (1 - yy) + bot[c] * yy
    return a.astype(np.uint8)


def over(dst, src, ox, oy):
    h, w = src.shape[:2]
    a = src[..., 3:4] / 255.0
    region = dst[oy:oy + h, ox:ox + w]
    region[:] = (region * (1 - a) + src[..., :3] * a).astype(np.uint8)


def load_room(name):
    m = json.load(open(f'{REPO}/levels/{name}.tmj'))
    w, h = m['width'], m['height']
    grid = [[None] * w for _ in range(h)]
    for L in m['layers']:
        if L['type'] == 'tilelayer' and L['name'] == 'Блоки':
            for i, g in enumerate(L['data']):
                if g in SYM:
                    grid[i // w][i % w] = SYM[g]
    return grid


def render(style_key, out_path, snap=None):
    style = gen.STYLES[style_key]
    cache = {}
    grid = load_room('z1_r04')
    # добавим немного дерева (балки) — в этой комнате его нет
    for x in range(12, 17):
        grid[6][x] = 'wood'
    for x in range(36, 41):
        grid[7][x] = 'stone'
    for x in range(37, 40):
        grid[8][x] = 'stone'
    room = compose(grid, style, cache, snap)
    H, W = room.shape[:2]
    # образцы материалов 6x3 для проверки шва
    sw = []
    for m in gen.ORDER:
        g = [[None] * 6] + [[None] + [m] * 4 + [None] for _ in range(3)] + [[None] * 6]
        sw.append(compose(g, style, cache, snap))
    sw_w, sw_h = sw[0].shape[1], sw[0].shape[0]
    per_row = W // sw_w
    rows = (len(sw) + per_row - 1) // per_row
    canvas = bg(H + rows * sw_h + 8, W)
    over(canvas, room, 0, 0)
    for i, s_ in enumerate(sw):
        over(canvas, s_, (i % per_row) * sw_w, H + 4 + (i // per_row) * sw_h)
    hero = np.array(Image.open(f'{REPO}/art/pixellab/bahlan/v3/east.png').convert('RGBA'))
    over(canvas, hero, 3 * T - 16, 11 * T - 64)
    over(canvas, hero[:, ::-1], 26 * T, 11 * T - 64)
    im = Image.fromarray(canvas)
    im = im.resize((im.width * 2 // 2, im.height * 2 // 2), Image.NEAREST)
    im.save(out_path)
    return im


if __name__ == '__main__':
    snaps = {'AAP': 'aap64', 'RES': 'resurrect64'}
    for k in sys.argv[1:]:
        render(k, f'/tmp/prev_{k}.png', snaps.get(k))
