"""Ставит выбранные пробы PixelLab из art/pixellab/fix/ на места исходников (раунд «слабые места»).

Запуск из корня проекта:  python tools/art/fix/apply_fix.py
Старые кадры остаются в истории git (коммит до этого раунда) и в art/pixellab/fix/ нет — смотрите git log.
Потом:  python tools/art/objects/build_objects.py  (полосы врагов, предметы, значки Tiled).
"""
import glob
import os
import shutil
import sys

from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools", "art", "objects"))
from build_objects import clean  # noqa: E402

FIX = os.path.join(ROOT, "art", "pixellab", "fix")
PL = os.path.join(ROOT, "art", "pixellab")

# Анимации: (проба, папка исходника, холст, сдвиг x y, убрать «пылинки» до N пикселей)
ANIMS = [
    ("gvozdev_walk/try1", "gvozdev/v5/animations/walk/east", (84, 84), (11, 0), 3),
    ("gvozdev_run2/skel", "gvozdev/v5/animations/run/east", (84, 84), (-12, -6), 3),
    ("gvozdev_throw/try2", "gvozdev/v5/animations/throw/east", (84, 84), (-3, -4), 40),
    ("bahlan_throw/try2", "bahlan/v5/animations/throw/east", (84, 88), (3, 0), 40),
    ("foreman_run2/skel", "enemies/foreman/run", (60, 60), (-4, -2), 3),
    ("foreman_dig/try2", "enemies/foreman/dig", (60, 60), (0, 0), 3),
    ("boss_dig/try1", "enemies/boss/dig", (120, 120), (0, 0), 3),
]

# Предметы: (проба, куда в art/pixellab/objects/raw/)
OBJECTS = [
    ("lift/pixflux_3.png", "lift.png"),
    ("plunger_down_edit.png", "plunger_down.png"),
    ("trap_snap/try2/frame_006.png", "trap_snapped.png"),
]


def put_anim(src, dst, canvas, off, speck):
    d = os.path.join(PL, dst)
    for f in glob.glob(os.path.join(d, "frame_*.png")):
        os.remove(f)
    files = sorted(glob.glob(os.path.join(FIX, src, "frame_*.png")))
    # skeleton-v3 (готовый бег) отдаёт 8 кадров без стартовой позы: кадр 0 у нас — стартовая поза,
    # её игра не показывает, поэтому ставим туда копию последнего кадра, а цикл — в кадры 1–8.
    if src.endswith("/skel"):
        files = [files[-1]] + files
    for i, f in enumerate(files):
        im = clean(Image.open(f).convert("RGBA"), speck)
        out = Image.new("RGBA", canvas)
        out.paste(im, off, im)
        out.save(os.path.join(d, "frame_%03d.png" % i))
    print("%-22s -> %s" % (src, dst))


def mushroom_tile():
    """Клетка гриб-моста 32×32 из широкой шляпки: кусок, у которого левый и правый края почти совпадают."""
    im = Image.open(os.path.join(FIX, "mushroom", "pixflux_1.png")).convert("RGBA")
    t = clean(im.crop((20, 0, 52, 32)), 3)
    t.save(os.path.join(PL, "objects", "raw", "mushroom_tile.png"))
    print("mushroom_tile")


if __name__ == "__main__":
    for a in ANIMS:
        put_anim(*a)
    raw = os.path.join(PL, "objects", "raw")
    for s, d in OBJECTS:
        p = os.path.join(raw, d)
        keep = p.replace(".png", "_old.png")
        if os.path.exists(p) and not os.path.exists(keep):
            shutil.copy(p, keep)
        Image.open(os.path.join(FIX, s)).convert("RGBA").save(p)
        print("%-22s -> raw/%s" % (s, d))
    mushroom_tile()
