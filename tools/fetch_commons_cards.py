#!/usr/bin/env python3
"""课程/词库图卡：从 Wikimedia Commons 抓取 15 张开源授权照片素材（2026-12-20）。

背景：白菜/毛豆/冬瓜/饺子/年糕/春卷/鞭炮/红包/丝瓜/紫甘蓝/莲藕/白萝卜/长豆角/四季豆
这 14 张先后经 emoji 字体渲染、PIL 自绘、本机 LocModel 文生图两版，用户仍嫌不够逼真，
2026-12-20 最终改用 Wikimedia Commons 上的开源授权照片（作者与许可见下表及
assets/content/cards/ATTRIBUTION.md）。

2026-12-21 追加词库图卡 fruit_tao（桃）：原 ARASAAC 图卡画得像杏子、容易误导孩子，
同样换用 Commons 照片（File:White-Peaches-Bunch.jpg，Evan-Amos，CC0）。

流程：下载表内 500px 缩略图（Wikimedia 对匿名原图下载限流，500px 缩略图足够做 500×500
卡片）→ EXIF 转正 → 可选裁切 → 等比缩到最长边 470 居中贴到 500×500 白底
→ 覆盖 assets/content/cards/<wordId>.png。

用法（项目根目录）：
    python tools/fetch_commons_cards.py                 # 缺图才下载/处理
    python tools/fetch_commons_cards.py --only veg_baicai --force
"""
import argparse
import tempfile
import time
import urllib.request
from pathlib import Path

from PIL import Image, ImageOps

ROOT = Path(__file__).resolve().parent.parent
CARD_DIR = ROOT / "assets" / "content" / "cards"
SIZE = 500
FIT_MAX = 470
UA = {"User-Agent": "ai4asd-asset-fetcher/1.0 (personal education project)"}
THUMB_BASE = "https://thumb.wikimedia.org/wikipedia/commons/thumb/"

# (wordId, 中文名, Commons 文件, 作者, 许可, 来源页面, 缩略图路径, 裁切框 x0,y0,x1,y1 或 None)
CARDS = [
    ("veg_baicai", "白菜", "File:Napa Cabbage.jpg", "SarKaLay စာကလေး", "CC BY-SA 4.0",
     "https://commons.wikimedia.org/wiki/File:Napa_Cabbage.jpg",
     "2/24/Napa_Cabbage.jpg/500px-Napa_Cabbage.jpg", None),
    ("veg_maodou", "毛豆", "File:Edamame by Augapfel.jpg", "Augapfel", "CC BY 2.0",
     "https://commons.wikimedia.org/wiki/File:Edamame_by_Augapfel.jpg",
     "b/b1/Edamame_by_Augapfel.jpg/500px-Edamame_by_Augapfel.jpg", None),
    ("veg_donggua", "冬瓜", "File:A winter melon.jpg", "GTSPACE", "CC0",
     "https://commons.wikimedia.org/wiki/File:A_winter_melon.jpg",
     "4/4b/A_winter_melon.jpg/500px-A_winter_melon.jpg", None),
    ("festive_jiaozi", "饺子", "File:Mulmandu (boiled dumplings).jpg", "국립국어원", "CC BY-SA 2.0 kr",
     "https://commons.wikimedia.org/wiki/File:Mulmandu_(boiled_dumplings).jpg",
     "b/bd/Mulmandu_%28boiled_dumplings%29.jpg/500px-Mulmandu_%28boiled_dumplings%29.jpg", None),
    ("festive_niangao", "年糕", "File:Fired Nian Gao from Tai Wing Wah.jpg", "Peachyeung316", "CC BY-SA 4.0",
     "https://commons.wikimedia.org/wiki/File:Fired_Nian_Gao_from_Tai_Wing_Wah.jpg",
     "0/0e/Fired_Nian_Gao_from_Tai_Wing_Wah.jpg/500px-Fired_Nian_Gao_from_Tai_Wing_Wah.jpg",
     (0.0, 0.16, 1.0, 1.0)),
    ("festive_chunjuan", "春卷", "File:Golden Vegetable Spring Rolls Served with Dipping Sauce.jpg", "Srujanabotcha", "CC BY-SA 4.0",
     "https://commons.wikimedia.org/wiki/File:Golden_Vegetable_Spring_Rolls_Served_with_Dipping_Sauce.jpg",
     "4/4e/Golden_Vegetable_Spring_Rolls_Served_with_Dipping_Sauce.jpg/500px-Golden_Vegetable_Spring_Rolls_Served_with_Dipping_Sauce.jpg", None),
    ("festival_bianpao", "鞭炮", "File:Firecracker String.jpg", "Tom Harpel (Seattle, Washington, United States)", "CC BY 2.0",
     "https://commons.wikimedia.org/wiki/File:Firecracker_String.jpg",
     "3/34/Firecracker_String.jpg/500px-Firecracker_String.jpg", None),
    ("festival_hongbao", "红包", "File:The Lucky Red Envelopes or Packets in Lunar New Year.jpg", "AH-LOD", "CC BY-SA 4.0",
     "https://commons.wikimedia.org/wiki/File:The_Lucky_Red_Envelopes_or_Packets_in_Lunar_New_Year.jpg",
     "7/7b/The_Lucky_Red_Envelopes_or_Packets_in_Lunar_New_Year.jpg/500px-The_Lucky_Red_Envelopes_or_Packets_in_Lunar_New_Year.jpg", None),
    ("veg_sigua", "丝瓜", "File:Beerakaayalu 1.JPG", "Bhaskaranaidu", "CC BY-SA 3.0",
     "https://commons.wikimedia.org/wiki/File:Beerakaayalu_1.JPG",
     "f/f9/Beerakaayalu_1.JPG/500px-Beerakaayalu_1.JPG", None),
    ("veg_ziganlan", "紫甘蓝", "File:Chou cabus rouge 01.jpg", "Coyau", "CC BY-SA 3.0",
     "https://commons.wikimedia.org/wiki/File:Chou_cabus_rouge_01.jpg",
     "3/34/Chou_cabus_rouge_01.jpg/500px-Chou_cabus_rouge_01.jpg", None),
    ("veg_lianou", "莲藕", "File:Lotus root.jpg", "FotoosRobin", "CC BY-SA 2.0",
     "https://commons.wikimedia.org/wiki/File:Lotus_root.jpg",
     "2/27/Lotus_root.jpg/500px-Lotus_root.jpg", None),
    ("veg_bailuobo", "白萝卜", "File:Daikon radish - Minowase.jpg", "Eric Polk", "CC BY-SA 4.0",
     "https://commons.wikimedia.org/wiki/File:Daikon_radish_-_Minowase.jpg",
     "3/3d/Daikon_radish_-_Minowase.jpg/500px-Daikon_radish_-_Minowase.jpg", None),
    ("veg_changdoujiao", "长豆角", "File:Achinga.jpg", "Vis M", "CC BY-SA 4.0",
     "https://commons.wikimedia.org/wiki/File:Achinga.jpg",
     "1/1e/Achinga.jpg/500px-Achinga.jpg", None),
    ("veg_sijidou", "四季豆", "File:Macro of Fresh Green Beans Buncis.jpg", "Undeka 11", "CC BY-SA 4.0",
     "https://commons.wikimedia.org/wiki/File:Macro_of_Fresh_Green_Beans_Buncis.jpg",
     "8/83/Macro_of_Fresh_Green_Beans_Buncis.jpg/500px-Macro_of_Fresh_Green_Beans_Buncis.jpg", None),
    ("fruit_tao", "桃", "File:White-Peaches-Bunch.jpg", "Evan-Amos", "CC0",
     "https://commons.wikimedia.org/wiki/File:White-Peaches-Bunch.jpg",
     "c/c2/White-Peaches-Bunch.jpg/500px-White-Peaches-Bunch.jpg", None),
]


def download(path, out_path):
    url = THUMB_BASE + path
    for attempt in range(4):
        try:
            req = urllib.request.Request(url, headers=UA)
            with urllib.request.urlopen(req, timeout=90) as r:
                out_path.write_bytes(r.read())
            return
        except Exception as e:
            if attempt < 3:
                time.sleep(10 * (attempt + 1))
                continue
            raise SystemExit("download failed %s: %s" % (url, e))


def process(src, crop):
    im = ImageOps.exif_transpose(Image.open(src)).convert("RGB")
    if crop:
        w, h = im.size
        im = im.crop((round(crop[0] * w), round(crop[1] * h), round(crop[2] * w), round(crop[3] * h)))
    w, h = im.size
    s = FIT_MAX / max(w, h)
    im = im.resize((max(1, round(w * s)), max(1, round(h * s))), Image.LANCZOS)
    canvas = Image.new("RGB", (SIZE, SIZE), (255, 255, 255))
    canvas.paste(im, ((SIZE - im.width) // 2, (SIZE - im.height) // 2))
    return canvas


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--raw-dir", default=str(Path(tempfile.gettempdir()) / "ai4asd_commons_raw"))
    ap.add_argument("--only")
    ap.add_argument("--force", action="store_true")
    args = ap.parse_args()
    raw_dir = Path(args.raw_dir)
    raw_dir.mkdir(parents=True, exist_ok=True)
    cards = [c for c in CARDS if not args.only or c[0] == args.only]
    if args.only and not cards:
        raise SystemExit("unknown wordId: %s" % args.only)
    for word_id, _name, _title, _author, _lic, _page, thumb_path, crop in cards:
        raw = raw_dir / (word_id + ".jpg")
        out = CARD_DIR / (word_id + ".png")
        if args.force or not raw.exists():
            download(thumb_path, raw)
            print("downloaded", raw)
        if args.force or not out.exists():
            process(raw, crop).save(out, optimize=True)
            print("wrote", out)
    print("done", len(cards))


if __name__ == "__main__":
    main()
