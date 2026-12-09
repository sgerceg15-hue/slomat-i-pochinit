"""Собрать картинки экранов (art/screens/) из сырых результатов PixelLab.

Титульный экран — art/pixellab/title/, переходы и финал — art/pixellab/screens/.
Прозрачные картинки обрезаются по содержимому, фоны сохраняются без прозрачности.
Запуск из корня репозитория: python tools/art/screens/build_screens.py
"""
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / "art" / "screens"

# (сырой файл, имя в игре, обрезать по содержимому)
ITEMS = [
    ("art/pixellab/title/bg_title_entrance_1.png", "title_bg", False),
    ("art/pixellab/title/sign_2.png", "title_sign", True),
    ("art/pixellab/title/plank.png", "plank", True),
    ("art/pixellab/screens/barrier_1.png", "barrier", True),
    ("art/pixellab/screens/zone_sign_1.png", "plank_wide", True),
    ("art/pixellab/screens/report_board_1.png", "report_board", True),
    ("art/pixellab/screens/belt_2.png", "belt", True),
    ("art/pixellab/screens/folder_2.png", "folder", True),
    ("art/pixellab/screens/final_sunrise_1.png", "final_bg", False),
]

OUT.mkdir(parents=True, exist_ok=True)
for src, name, crop in ITEMS:
    im = Image.open(ROOT / src)
    im = im.crop(im.getbbox()) if crop else im.convert("RGB")
    im.save(OUT / f"{name}.png")
    print(f"{name}.png {im.size}")
