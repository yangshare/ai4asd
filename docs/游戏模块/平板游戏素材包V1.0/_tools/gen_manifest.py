# -*- coding: utf-8 -*-
"""生成 assets_manifest.csv（全量素材清单核对表）+ 规格统计"""
import csv, os, wave

HERE = os.path.dirname(os.path.abspath(__file__))
BASE = os.path.join(HERE, "..", "assets")

rows = []
for root, dirs, files in os.walk(BASE):
    for f in sorted(files):
        p = os.path.join(root, f)
        rel = os.path.relpath(p, BASE).replace("\\", "/")
        size_kb = os.path.getsize(p) / 1024
        if f.lower().endswith((".png", ".jpg", ".jpeg")):
            from PIL import Image
            with Image.open(p) as im:
                dims = "%dx%d" % im.size
                kind = "image"
        elif f.lower().endswith(".wav"):
            with wave.open(p) as w:
                dims = "%.1fs %dHz %dbit %dch" % (w.getnframes() / w.getframerate(), w.getframerate(),
                                                  w.getsampwidth() * 8, w.getnchannels())
            kind = "audio"
        elif f.lower().endswith(".json"):
            dims = "-"
            kind = "config"
        else:
            dims = "-"
            kind = "other"
        rows.append([rel, kind, dims, "%.0f KB" % size_kb])

rows.sort(key=lambda r: r[0])
with open(os.path.join(HERE, "..", "assets_manifest.csv"), "w", newline="", encoding="utf-8-sig") as f:
    w = csv.writer(f)
    w.writerow(["路径(相对assets)", "类型", "尺寸/时长/格式", "大小"])
    w.writerows(rows)
print("total files:", len(rows))
for r in rows:
    print(r[0], "|", r[2])
