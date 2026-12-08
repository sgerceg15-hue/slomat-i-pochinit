"""Переводит текстовые уровни (levels/*.txt + .json) в карты Tiled (levels/*.tmj).

Запуск из корня проекта:  python tools/tiled/ascii_to_tiled.py levels/z1_r02.txt [ещё файлы...]
Блоки идут на слой «Блоки», крепи/мосты/лестницы — на слой «Постройки», всё
остальное — тайл-объектами на слой «Объекты». Комментарии из шапки .txt
переносятся в свойство карты notes, метаданные .json — в свойства карты:
name, zone, start_dynamite/start_wood/start_stone, need_dynamite/need_wood/need_stone,
earn_first (через запятую) и прочие как есть.

Этап 12б: в .json можно задать и объекты, которые в ASCII не помещаются:
  "_props": {"x,y": {"length": 7, "dir": "right"}} — свойства объекта в клетке x,y;
  "_extra": [{"sym": "s", "x": 34, "y": 8}, {"sym": "j", "x": 3, "y": 13, "w": 30, "h": 1}, ...]
    — дополнительные объекты (поверх блоков или вторым объектом в клетке); с w и h —
    прямоугольник на несколько клеток (класс — как у тайла, например fuse);
    "props": {...} — свойства этого объекта.
"""
import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from symbols import BY_SYMBOL, SETS, SYMBOLS  # noqa: E402

T = 32
# Промежутки между firstgid: наборы можно пополнять (дописывать в конец), не ломая карты.
FIRSTGID = {"blocks": 1, "build": 101, "objects": 201}
LOCAL_ID = {}
for s in SETS:
    rows = [r for r in SYMBOLS if r[2] == s]
    for i, r in enumerate(rows):
        LOCAL_ID[r[0]] = i


def gid(sym):
    return FIRSTGID[BY_SYMBOL[sym][2]] + LOCAL_ID[sym]


def meta_props(meta, notes):
    props = []

    def add(name, value):
        t = "int" if isinstance(value, int) and not isinstance(value, bool) else (
            "bool" if isinstance(value, bool) else ("float" if isinstance(value, float) else "string"))
        props.append({"name": name, "type": t, "value": value})

    for k, v in meta.items():
        if k.startswith("_"):
            continue
        if k in ("start_resources", "required_budget") and isinstance(v, dict):
            pre = "start_" if k == "start_resources" else "need_"
            for kind, n in v.items():
                add(pre + kind, int(n))
        elif k == "earn_first" and isinstance(v, list):
            add("earn_first", ",".join(v))
        elif isinstance(v, (dict, list)):
            add(k, json.dumps(v, ensure_ascii=False))
        else:
            add(k, v)
    if notes:
        add("notes", notes)
    return props


def typed_props(d):
    out = []
    for name, value in d.items():
        t = "int" if isinstance(value, int) and not isinstance(value, bool) else (
            "bool" if isinstance(value, bool) else ("float" if isinstance(value, float) else "string"))
        out.append({"name": name, "type": t, "value": value})
    return out


def convert(txt_path, out_path=None):
    with open(txt_path, encoding="utf-8") as fh:
        lines = fh.read().split("\n")
    notes = [ln[1:].strip() for ln in lines if ln.startswith(";")]
    rows = [ln.rstrip() for ln in lines if not ln.startswith(";")]
    while rows and rows[0] == "":
        rows.pop(0)
    while rows and rows[-1] == "":
        rows.pop()
    w = max(len(r) for r in rows)
    h = len(rows)
    meta = {}
    jpath = os.path.splitext(txt_path)[0] + ".json"
    if os.path.exists(jpath):
        with open(jpath, encoding="utf-8") as fh:
            meta = json.load(fh)
    blocks = [0] * (w * h)
    build = [0] * (w * h)
    objects = []
    oid = 1
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if ch in ". ":
                continue
            if ch not in BY_SYMBOL:
                print("  неизвестный символ", repr(ch), "в", txt_path, (x, y))
                continue
            kind = BY_SYMBOL[ch][2]
            if kind == "blocks":
                blocks[y * w + x] = gid(ch)
            elif kind == "build":
                build[y * w + x] = gid(ch)
            else:
                obj = {"id": oid, "gid": gid(ch), "name": "", "type": BY_SYMBOL[ch][1],
                       "x": x * T, "y": (y + 1) * T, "width": T, "height": T,
                       "rotation": 0, "visible": True}
                cell_props = meta.get("_props", {}).get("%d,%d" % (x, y))
                if cell_props:
                    obj["properties"] = typed_props(cell_props)
                objects.append(obj)
                oid += 1
    for ex in meta.get("_extra", []):
        sym = ex["sym"]
        if "w" in ex:
            obj = {"id": oid, "name": "", "type": BY_SYMBOL[sym][1], "x": ex["x"] * T, "y": ex["y"] * T,
                   "width": ex["w"] * T, "height": ex.get("h", 1) * T, "rotation": 0, "visible": True}
        else:
            obj = {"id": oid, "gid": gid(sym), "name": "", "type": BY_SYMBOL[sym][1],
                   "x": ex["x"] * T, "y": (ex["y"] + 1) * T, "width": T, "height": T,
                   "rotation": 0, "visible": True}
        if ex.get("props"):
            obj["properties"] = typed_props(ex["props"])
        objects.append(obj)
        oid += 1
    tmj = {
        "type": "map", "version": "1.10", "tiledversion": "1.11.0",
        "orientation": "orthogonal", "renderorder": "right-down", "infinite": False,
        "width": w, "height": h, "tilewidth": T, "tileheight": T,
        "backgroundcolor": "#17121a",
        "nextlayerid": 4, "nextobjectid": oid, "compressionlevel": -1,
        "properties": meta_props(meta, "\n".join(notes)),
        "tilesets": [{"firstgid": FIRSTGID[s], "source": "tilesets/%s.tsj" % s} for s in SETS],
        "layers": [
            {"id": 1, "name": "Блоки", "type": "tilelayer", "width": w, "height": h, "x": 0, "y": 0,
             "opacity": 1, "visible": True, "data": blocks},
            {"id": 2, "name": "Постройки", "type": "tilelayer", "width": w, "height": h, "x": 0, "y": 0,
             "opacity": 1, "visible": True, "data": build},
            {"id": 3, "name": "Объекты", "type": "objectgroup", "draworder": "topdown", "x": 0, "y": 0,
             "opacity": 1, "visible": True, "objects": objects},
        ],
    }
    out_path = out_path or os.path.splitext(txt_path)[0] + ".tmj"
    text = json.dumps(tmj, ensure_ascii=False, indent=1)
    # Данные слоёв — строками по ширине карты (как пишет сам Tiled), а не по числу на строку.
    def rows_of(m):
        nums = m.group(1).split(",")
        nums = [n.strip() for n in nums]
        lines = [",".join(nums[i:i + w]) for i in range(0, len(nums), w)]
        return '"data": [' + ",\n  ".join(lines) + "]"
    text = re.sub(r'"data": \[([\d,\s]*)\]', rows_of, text)
    with open(out_path, "w", encoding="utf-8") as fh:
        fh.write(text)
    print("готово:", out_path)


if __name__ == "__main__":
    for p in sys.argv[1:]:
        convert(p)
