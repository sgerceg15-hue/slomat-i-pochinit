"""Слои параллакс-фона из картинок PixelLab (art/pixellab/backgrounds/<зона>/<слой>_1.png).

Запуск из корня проекта:  python tools/art/backgrounds/build_bg.py
Что делает: срезает тёмную рамку по краям, делает слой бесшовным по горизонтали
(края плавно перетекают друг в друга), для дальнего слоя выравнивает яркость (тёмный
фон, чтобы герои читались), оставляет не больше 32 цветов. Пишет art/backgrounds/<зона>/layer_<слой>.png.
"""
import os

from PIL import Image, ImageStat

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
SRC = os.path.join(ROOT, "art", "pixellab", "backgrounds")
OUT = os.path.join(ROOT, "art", "backgrounds")
ZONES = ["upper_adits", "mushroom_caves", "offices"]
# Обрезка рамки (пикселей с каждого края) и целевая средняя яркость дальнего слоя.
BORDER = {"far": 8, "mid": 2, "near": 2}
FAR_LUM = 34.0
BLEND = 48


def seamless(im, n=BLEND):
    """Правый край перетекает в левый: последние n столбцов смешиваются с первыми."""
    w, h = im.size
    src = im.copy()
    a, b = src.load(), im.load()
    for x in range(n):
        t = (x + 1) / (n + 1)          # 0 у начала полосы → 1 у правого края
        xr = w - n + x
        for y in range(h):
            p, q = a[xr, y], a[x, y]
            b[xr, y] = tuple(round(p[i] * (1 - t) + q[i] * t) for i in range(4))
    return im


def flatten_alpha(im):
    px = im.load()
    for y in range(im.size[1]):
        for x in range(im.size[0]):
            r, g, bl, al = px[x, y]
            px[x, y] = (r, g, bl, 255) if al >= 128 else (0, 0, 0, 0)
    return im


def limit(im, n=32):
    alpha = im.getchannel("A")
    q = im.convert("RGB").quantize(n, method=Image.MEDIANCUT, dither=Image.NONE).convert("RGBA")
    q.putalpha(alpha)
    return q


def main():
    for z in ZONES:
        os.makedirs(os.path.join(OUT, z), exist_ok=True)
        for layer in ["far", "mid", "near"]:
            p = os.path.join(SRC, z, layer + "_1.png")
            if not os.path.exists(p):
                print("нет", p)
                continue
            im = Image.open(p).convert("RGBA")
            b = BORDER[layer]
            w, h = im.size
            im = im.crop((b, b, w - b, h - b)) if layer == "far" else im.crop((b, 0, w - b, h))
            if layer == "far":
                im = im.convert("RGB")
                k = FAR_LUM / max(ImageStat.Stat(im.convert("L")).mean[0], 1.0)
                if k < 1.0:
                    im = im.point(lambda v: round(v * k))
                im = im.convert("RGBA")
            im = seamless(im)
            if layer != "far":
                im = flatten_alpha(im)
            im = limit(im)
            out = os.path.join(OUT, z, "layer_%s.png" % layer)
            im.save(out)
            print(z, layer, im.size)


if __name__ == "__main__":
    main()
