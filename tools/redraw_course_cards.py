#!/usr/bin/env python3
"""重绘课程图卡中 ARASAAC 无合适图的 34 张里仍由模型生成的 20 张（2026-12-20）。

管线（脚本仅用于复现与局部重画，提示词与种子与实际出图一致）：
  1. 用本机 LocModel 画图引擎（stable-diffusion.cpp sd-server，A1111 兼容接口
     `/sdapi/v1/txt2img`，默认 http://127.0.0.1:8790/sdapi/v1/txt2img，
     环境变量 LOCMODEL_TXT2IMG_URL 可改）按英文提示词文生图，1024×1024 白底；
  2. 白底抠成透明（边缘连通的近白像素 → alpha 0，边缘亮像素按亮度还原半透明），
     裁到内容外接框后等比缩放居中到 500×500 透明 PNG，覆盖写回
     assets/content/cards/<wordId>.png；
  3. 福字 / 春联 两张的汉字模型画不对：改为出无字底图，再用系统楷体
     （C:\\Windows\\Fonts\\simkai.ttf）叠金字。

提示词用英文：经 locmodel-image MCP 调用时其 stdin 按系统代码页解码，
中文提示词会变乱码并导致 sd-server 崩溃（2026-12-20 实测），故统一英文。

沿革（2026-12-20）：
  - 第一版 34 张全部为扁平卡通图标风（STYLE_SUFFIX）模型重绘；
  - 第二版 19 张蔬菜/节日食物等改写实绘本风（REAL_SUFFIX）重绘；
  - 第三版其中 14 张（白菜、毛豆、冬瓜、饺子、年糕、春卷、鞭炮、红包、丝瓜、
    紫甘蓝、莲藕、白萝卜、长豆角、四季豆）改用 Wikimedia Commons 开源照片，
    见 tools/fetch_commons_cards.py 与 ATTRIBUTION.md；本脚本现只管其余 20 张
    （人物/天气/场所/季节/粽子/汤圆/月饼/灯笼/烟花/木头/苦瓜/河/福字/春联）。

用法（项目根目录）：
    python tools/redraw_course_cards.py                 # raw 缺失的先调引擎生成，再处理并写回
    python tools/redraw_course_cards.py --only person_gege --force
    python tools/redraw_course_cards.py --process-only  # 仅用已有 raw 重新抠图缩放

raw 目录默认 %TEMP%/ai4asd_redraw_raw（--raw-dir 可改），每张存为 <wordId>.png。
"""
import argparse
import base64
import json
import os
import tempfile
import time
import urllib.request
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage

ROOT = Path(__file__).resolve().parent.parent
CARD_DIR = ROOT / "assets" / "content" / "cards"
API = os.environ.get("LOCMODEL_TXT2IMG_URL", "http://127.0.0.1:8790/sdapi/v1/txt2img")
KAI_FONT = Path(r"C:\Windows\Fonts\simkai.ttf")
GOLD = (255, 210, 90)
SIZE = 500
FIT_MAX = 470
STYLE_SUFFIX = (
    ", flat cartoon pictogram, thick black outline, flat solid colors, "
    "pure white background, single subject centered, simple clean composition, "
    "no text, no watermark"
)
REAL_SUFFIX = (
    ", realistic natural shape, detailed hand-drawn clip art, black ink outline, "
    "soft shading and highlights, pure white background, single subject centered, "
    "no text, no watermark"
)

# (wordId, 提示词, 随机种子)。种子来自 2026-12-20 实际出图（同种子+同提示词可复现）。
# 福字 / 春联 为无字底图提示词，汉字另叠。
CARDS = [
    ("person_gege", "children's picture card illustration of a smiling boy with short black hair, wearing a blue t-shirt and brown trousers, standing full body facing viewer" + STYLE_SUFFIX, 5770834747340383348),
    ("person_jiejie", "children's picture card illustration of a smiling girl with a long black ponytail, wearing a pink dress, standing full body facing viewer" + STYLE_SUFFIX, 9178839071704689960),
    ("person_didi", "children's picture card illustration of a small smiling little boy with short black hair, wearing a yellow t-shirt and blue shorts, standing full body facing viewer" + STYLE_SUFFIX, 4895836681056223952),
    ("person_meimei", "children's picture card illustration of a small smiling little girl with two black hair buns, wearing a red dress, standing full body facing viewer" + STYLE_SUFFIX, 4353927081075639419),
    ("weather_dalei", "children's picture card illustration of a thunderstorm, dark grey cloud with a bright yellow lightning bolt and raindrops falling" + STYLE_SUFFIX, 3023251458291179102),
    ("place_yiyuan", "children's picture card illustration of a hospital building with a red cross sign on it, white building with windows and entrance" + STYLE_SUFFIX, 4807666552220107051),
    ("season_chuntian", "children's picture card illustration of a blooming pink peach blossom branch with green leaves" + STYLE_SUFFIX, 7653192557419325670),
    ("season_xiatian", "children's picture card illustration of a bright hot sun with orange and yellow rays shining" + STYLE_SUFFIX, 3599517415748087681),
    ("season_qiutian", "children's picture card illustration of an autumn maple leaf, orange and red leaf with a brown stem" + STYLE_SUFFIX, 5531459971366692909),
    ("season_dongtian", "children's picture card illustration of a snowman with a carrot nose, black hat and red scarf, with a few snowflakes" + STYLE_SUFFIX, 3730882330548394683),
    ("festive_zongzi", "children's educational flashcard illustration of zongzi, a pyramid-shaped Chinese sticky rice dumpling wrapped in real green bamboo leaves with leaf veins, tied with white string" + REAL_SUFFIX, 1991013622553472280),
    ("festive_tangyuan", "children's educational flashcard illustration of a bowl of tangyuan, glossy white round glutinous rice balls floating in sweet clear soup with a porcelain spoon" + REAL_SUFFIX, 2387379111567652439),
    ("festive_yuebing", "children's educational flashcard illustration of a traditional Cantonese mooncake, round golden brown baked pastry with embossed decorative pattern on top and scalloped edge" + REAL_SUFFIX, 3517798557723924815),
    ("festival_denglong", "children's picture card illustration of a traditional red Chinese lantern with gold caps and a red tassel hanging below" + STYLE_SUFFIX, 4095666047681103518),
    ("festival_yanhua", "children's picture card illustration of colorful fireworks bursting with bright stars and sparks, flat cartoon pictogram, thick black outline, flat solid colors, pure white background, centered, simple clean composition, no text, no watermark", 2144075771775991178),
    ("nature_mutou", "children's educational flashcard illustration of a cut wooden log, brown bark with rough texture and growth rings on the cut end" + REAL_SUFFIX, 2834688290534588354),
    ("veg_kugua", "children's educational flashcard illustration of a bitter melon, elongated green gourd with bumpy warty ridged skin and a small stem, realistic natural shape, detailed hand-drawn clip art, black ink outline, soft shading and highlights, texture details, pure white background, single subject centered, no text, no watermark", 1721001895077128200),
    ("scenery_he", "children's picture card illustration of a landscape, a blue river flowing between green grassy banks with small bushes and a light blue sky, flat cartoon pictogram, thick black outline, flat solid colors, white background, simple clean composition, no text, no watermark", 6978904296162834530),
    ("festival_fuzi", "children's picture card illustration of a red diamond shaped Chinese New Year paper decoration with a golden border, empty red center with no text, flat cartoon pictogram, thick black outline, flat solid colors, pure white background, centered, simple clean composition, no text, no watermark", 2250399188812200029),
    ("festival_chunlian", "children's picture card illustration of a pair of blank red Chinese New Year couplet banners with golden borders, vertical red paper strips hanging side by side, empty with no text, flat cartoon pictogram, thick black outline, flat solid colors, pure white background, centered, simple clean composition, no text, no watermark", 8160562682486195534),
]


def generate_one(prompt, seed, out_path):
    payload = {
        "prompt": prompt, "width": 1024, "height": 1024,
        "steps": 4, "cfg_scale": 1.0, "seed": seed,
    }
    req = urllib.request.Request(
        API, data=json.dumps(payload).encode("utf-8"),
        headers={"Content-Type": "application/json"})
    t0 = time.time()
    with urllib.request.urlopen(req, timeout=600) as r:
        data = json.loads(r.read().decode("utf-8"))
    out_path.write_bytes(base64.b64decode(data["images"][0]))
    print("%.1fs -> %s" % (time.time() - t0, out_path))


def overlay_text(word_id, img):
    """福字 / 春联 的汉字：用系统楷体叠在无字底图上。"""
    d = ImageDraw.Draw(img)
    if word_id == "festival_fuzi":
        font = ImageFont.truetype(str(KAI_FONT), 390)
        d.text((516, 511), "福", font=font, fill=GOLD, anchor="mm")
    elif word_id == "festival_chunlian":
        font = ImageFont.truetype(str(KAI_FONT), 168)
        # 上联在右、下联在左
        for chars, cx in (("春回大地", 719), ("福满人间", 314)):
            for i, ch in enumerate(chars):
                cy = 142 + 767 * (i + 0.5) / 4
                d.text((cx, cy), ch, font=font, fill=GOLD, anchor="mm")
    return img


def matte(img):
    """白底 → 透明：边缘连通的近白像素置 alpha 0，边缘亮像素按亮度还原半透明。"""
    a = np.asarray(img.convert("RGB")).astype(np.int16)
    minc = a.min(axis=2)
    maxc = a.max(axis=2)
    near_white = (minc >= 236) & ((maxc - minc) <= 22)
    lab, _ = ndimage.label(near_white)
    border = set(lab[0, :].tolist()) | set(lab[-1, :].tolist()) | set(lab[:, 0].tolist()) | set(lab[:, -1].tolist())
    border.discard(0)
    bg = np.isin(lab, list(border))
    alpha = np.where(bg, 0, 255).astype(np.uint8)
    bd = (~bg) & ndimage.binary_dilation(bg, structure=np.ones((3, 3), bool))
    light = bd & (minc > 185)
    alpha[light] = np.clip((255 - minc[light]) * 255 // 70, 0, 255).astype(np.uint8)
    return Image.fromarray(np.dstack([a.astype(np.uint8), alpha]), "RGBA")


def fit500(rgba):
    alpha = np.asarray(rgba.getchannel("A"))
    ys, xs = np.where(alpha > 16)
    if len(xs) == 0:
        raise RuntimeError("empty matte")
    crop = rgba.crop((xs.min(), ys.min(), xs.max() + 1, ys.max() + 1))
    w, h = crop.size
    s = FIT_MAX / max(w, h)
    nw, nh = max(1, round(w * s)), max(1, round(h * s))
    crop = crop.resize((nw, nh), Image.LANCZOS)
    canvas = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    canvas.paste(crop, ((SIZE - nw) // 2, (SIZE - nh) // 2), crop)
    return canvas


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--raw-dir", default=str(Path(tempfile.gettempdir()) / "ai4asd_redraw_raw"))
    ap.add_argument("--process-only", action="store_true", help="只用已有 raw 图，不调引擎")
    ap.add_argument("--only", help="只处理指定 wordId")
    ap.add_argument("--force", action="store_true", help="raw 已存在也重新生成")
    args = ap.parse_args()
    raw_dir = Path(args.raw_dir)
    raw_dir.mkdir(parents=True, exist_ok=True)
    cards = [c for c in CARDS if not args.only or c[0] == args.only]
    if args.only and not cards:
        raise SystemExit("unknown wordId: %s" % args.only)
    for word_id, prompt, seed in cards:
        raw = raw_dir / (word_id + ".png")
        if not args.process_only and (args.force or not raw.exists()):
            generate_one(prompt, seed, raw)
        if not raw.exists():
            raise SystemExit("missing raw image: %s" % raw)
        img = Image.open(raw).convert("RGB")
        if word_id in ("festival_fuzi", "festival_chunlian"):
            img = overlay_text(word_id, img)
        out = CARD_DIR / (word_id + ".png")
        fit500(matte(img)).save(out)
        print("wrote", out)
    print("done", len(cards))


if __name__ == "__main__":
    main()
