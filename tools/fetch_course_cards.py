#!/usr/bin/env python3
"""课程图卡抓取与兜底（规格 2026-12-19-practice-courses-design §7）。

用法（项目根目录）：
    python tools/fetch_course_cards.py            # 只补缺失文件（幂等）
    python tools/fetch_course_cards.py --only veg_baicai
    python tools/fetch_course_cards.py --force    # 全量重抓
    python tools/fetch_course_cards.py --sheet C:\\Users\\...\\sheet_dir

来源优先级：
  1. EMOJI_FALLBACK：Segoe UI Emoji 字体渲染 500×500 白底图；
  2. CUSTOM_DRAWINGS：PIL 自绘（莲藕、苦瓜、丝瓜、紫甘蓝、福字、春联）；
  3. PINNED：直接按 ARASAAC pictogram id 下载；
  4. SEARCH_TERMS（缺省 [("zh", 词名)]）+ 内置英文兜底词表：按关键词匹配度选首条结果。

产物：assets/content/cards/<wordId>.png（500×500 白底 PNG，ARASAAC CC BY-NC-SA 4.0
或项目自绘 / 系统 emoji 渲染）。

注意（2026-12-20）：EMOJI_FALLBACK（24 词）与 CUSTOM_DRAWINGS（10 词）对应的 34 张图卡
已全部改为本机模型重绘（见 tools/redraw_course_cards.py 与 ATTRIBUTION.md「课程图卡重绘」），
请勿再对这些词执行 --force 重抓，否则会覆盖为重绘前的旧风格。
"""
import argparse
import concurrent.futures
import json
import math
import sys
import threading
import time
import urllib.parse
from pathlib import Path

import requests
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
WORDS_JSON = ROOT / "assets" / "content" / "courses" / "words.json"
OUT_DIR = ROOT / "assets" / "content" / "cards"
EMOJI_FONT = Path(r"C:\Windows\Fonts\seguiemj.ttf")
CJK_FONT = Path(r"C:\Windows\Fonts\msyhbd.ttc")
USER_AGENT = "ai4asd-asset-fetcher/1.0"
SEARCH_URL = "https://api.arasaac.org/v1/pictograms/{lang}/search/{term}"
IMAGE_URL = "https://static.arasaac.org/pictograms/{id}/{id}_500.png"

# 中文检索无结果或结果不符时，按顺序尝试的检索词。
SEARCH_TERMS = {
    "veg_baicai": [("zh", "白菜"), ("en", "lettuce")],
    "veg_xilanhua": [("en", "broccoli")],
    "veg_shengjiang": [("en", "ginger")],
    "veg_bailuobo": [("en", "radish")],
    "veg_dasuan": [("en", "garlic")],
    "veg_shanghaiqing": [("en", "lettuce")],
    "veg_changdoujiao": [("en", "green bean")],
    "veg_zhusun": [("zh", "竹子")],
    "veg_shanyao": [("en", "yam")],
    "veg_maodou": [("zh", "毛豆"), ("en", "soybean")],
    "fruit_ningmeng": [("zh", "柠檬")],
    "person_gege": [("en", "brother")],
    "person_jiejie": [("en", "sister")],
    "person_baobao": [("en", "baby")],
    "drink_cha": [("en", "tea")],
    "color_fense": [("en", "pink")],
    "shape_zhengfangxing": [("en", "square")],
    "playground_yaoyaoma": [("en", "rocking horse")],
    "appliance_dianfengshan": [("en", "fan")],
    "weather_qingtian": [("en", "sunny")],
    "weather_guafeng": [("zh", "有风")],
    "stationery_benzi": [("en", "notebook")],
    "emotion_kaixin": [("zh", "开心的")],
    "emotion_shangxin": [("en", "sad")],
    "emotion_jingya": [("zh", "惊奇")],
    "emotion_lei": [("en", "tired")],
    "time_shizhong": [("en", "clock")],
    "time_zaoshang": [("zh", "早上好")],
    "money_yinhangka": [("en", "credit card")],
    "money_gouwudai": [("en", "shopping bag")],
    "nature_nitu": [("en", "ground")],
    "nature_songguo": [("en", "pinecone")],
    "build_shandong": [("en", "cave")],
    "safety_honglvdeng": [("zh", "信号灯")],
    "safety_anquanchukou": [("en", "emergency exit")],
    "safety_xiaoxindihua": [("zh", "滑倒")],
    "safety_dangxinchudian": [("zh", "高压")],
    "safety_jinzhichumo": [("es", "no tocar")],
    "safety_jinggao": [("en", "warning")],
    "direction_zuo": [("en", "left")],
    "direction_you": [("en", "right")],
    "direction_qian": [("en", "front")],
    "direction_hou": [("en", "back")],
    "direction_zhizou": [("en", "straight")],
    "direction_zhuanwan": [("en", "turn")],
    "job_xiaofangyuan": [("en", "firefighter")],
    "space_limian": [("en", "inside")],
    "space_waimian": [("en", "outside")],
    "letter_a": [("en", "A")],
    "letter_b": [("en", "B")],
    "letter_c": [("en", "C")],
    "letter_d": [("en", "D")],
    "letter_e": [("en", "E")],
    "letter_f": [("en", "F")],
    "letter_g": [("en", "G")],
    "letter_h": [("en", "H")],
    "scenery_shatan": [("en", "beach")],
    "scenery_tiankong": [("zh", "天空")],
    "festival_yanhua": [("zh", "烟花")],
    "festival_bianpao": [("zh", "鞭炮")],
    "tool_shoudiantong": [("zh", "手电筒")],
    "tool_yaoshi": [("zh", "钥匙")],
    "tool_suo": [("zh", "锁")],
    "tool_yusan": [("zh", "雨伞")],
    "tool_dianchi": [("zh", "电池")],
    "tool_chuizi": [("zh", "锤子")],
    "money_cunqianguan": [("zh", "存钱罐")],
}

# 关键词打分仍选不到合适图时，直接置顶 ARASAAC pictogram id。
PINNED = {
    "shape_xingxing": 4644,
    "shape_yuanxing": 4603,
    "veg_yumi": 36287,
    "stationery_benzi": 7142,
    "emotion_shangxin": 2606,
    "emotion_lei": 2314,
    "time_shizhong": 7230,
    "weather_guafeng": 10736,
    "scenery_tiankong": 38270,
    "animal_shizi": 2449,
    "emotion_kaixin": 36481,
    "drink_shui": 2248,
    "tool_chuizi": 2922,
    "direction_you": 9202,
    "direction_qian": 5438,
    "direction_zhizou": 21395,
    "home_shufang": 37534,
    "src_ji": 2403,
    "src_shuidao": 6921,
    "src_yang": 2489,
}

# ARASAAC 无合适图或检索成本高的词用 emoji 兜底。
EMOJI_FALLBACK = {
    "veg_baicai": "🥬",
    "veg_maodou": "🫛",
    "veg_donggua": "🍈",
    "person_gege": "👦",
    "person_jiejie": "👧",
    "person_didi": "🧒",
    "person_meimei": "👶",
    "weather_dalei": "🌩️",
    "place_yiyuan": "🏥",
    "season_chuntian": "🌸",
    "season_xiatian": "☀️",
    "season_qiutian": "🍂",
    "season_dongtian": "❄️",
    "festive_jiaozi": "🥟",
    "festive_zongzi": "🍙",
    "festive_tangyuan": "🍡",
    "festive_yuebing": "🥮",
    "festive_niangao": "🍘",
    "festive_chunjuan": "🌯",
    "festival_denglong": "🏮",
    "festival_yanhua": "🎆",
    "festival_bianpao": "🧨",
    "festival_hongbao": "🧧",
    "nature_mutou": "🪵",
}


# ---------- 自绘兜底（500×500 白底） ----------

def _canvas():
    img = Image.new("RGBA", (500, 500), (255, 255, 255, 255))
    return img, ImageDraw.Draw(img)


def draw_bitter_melon(path):
    """苦瓜：绿色带疙瘩的弯曲长瓜。"""
    img, d = _canvas()
    body = Image.new("RGBA", (360, 440), (0, 0, 0, 0))
    bd = ImageDraw.Draw(body)
    bd.rounded_rectangle((115, 30, 245, 410), radius=63, fill=(124, 179, 66, 255),
                         outline=(76, 120, 40, 255), width=8)
    for y in range(70, 390, 44):
        bd.ellipse((120, y, 186, y + 38), fill=(168, 208, 110, 255))
        bd.ellipse((174, y + 18, 240, y + 56), fill=(98, 148, 52, 255))
    for cx, cy in ((130, 80), (230, 120), (135, 180), (228, 220), (130, 280),
                   (232, 320), (140, 360)):
        bd.ellipse((cx - 10, cy - 10, cx + 10, cy + 10), fill=(76, 120, 40, 255))
    bd.rounded_rectangle((166, 6, 194, 44), radius=8, fill=(96, 125, 45, 255))
    body = body.rotate(-18, resample=Image.BICUBIC, expand=False)
    img.alpha_composite(body, (70, 30))
    img.save(path)


def draw_luffa(path):
    """丝瓜：浅绿色细长带纵棱的瓜。"""
    img, d = _canvas()
    layer = Image.new("RGBA", (500, 500), (0, 0, 0, 0))
    ld = ImageDraw.Draw(layer)
    ld.rounded_rectangle((185, 35, 315, 455), radius=65, fill=(154, 205, 100, 255),
                         outline=(92, 140, 50, 255), width=8)
    for x in (215, 250, 285):
        ld.line((x, 70, x, 420), fill=(118, 168, 72, 255), width=5)
    ld.rounded_rectangle((232, 10, 268, 50), radius=8, fill=(96, 125, 45, 255))
    layer = layer.rotate(24, resample=Image.BICUBIC)
    img.alpha_composite(layer)
    img.save(path)


def draw_purple_cabbage(path):
    """紫甘蓝：紫色圆球带层叠叶脉。"""
    img, d = _canvas()
    d.ellipse((70, 70, 430, 430), fill=(126, 63, 160, 255),
              outline=(74, 34, 100, 255), width=10)
    for r, color in ((130, (156, 92, 190, 255)), (92, (112, 52, 146, 255)),
                     (56, (172, 112, 202, 255))):
        d.ellipse((250 - r, 250 - r, 250 + r, 250 + r), outline=color, width=14)
    d.pieslice((120, 300, 380, 470), 200, 340, fill=(96, 150, 70, 255))
    d.line((170, 250, 250, 320), fill=(90, 40, 120, 255), width=6)
    d.line((330, 250, 250, 320), fill=(90, 40, 120, 255), width=6)
    img.save(path)


def draw_lotus_root(path):
    """莲藕：米白色藕片 + 藕孔。"""
    img, d = _canvas()
    d.ellipse((75, 95, 425, 405), fill=(196, 150, 104, 255),
              outline=(140, 100, 62, 255), width=8)
    d.ellipse((105, 125, 395, 375), fill=(246, 232, 208, 255))
    holes = [(250, 170), (190, 205), (310, 205), (165, 270), (335, 270),
             (205, 330), (295, 330)]
    for cx, cy in holes:
        d.ellipse((cx - 26, cy - 20, cx + 26, cy + 20), fill=(186, 142, 94, 255),
                  outline=(140, 100, 62, 255), width=4)
    d.ellipse((232, 236, 268, 264), fill=(186, 142, 94, 255),
              outline=(140, 100, 62, 255), width=4)
    img.save(path)


def _cjk_font(size):
    if not CJK_FONT.exists():
        raise RuntimeError(f"缺少中文字体：{CJK_FONT}")
    return ImageFont.truetype(str(CJK_FONT), size)


def draw_fuzi(path):
    """福字：红底金色菱形 + 金色「福」。"""
    img, d = _canvas()
    diamond = [(250, 45), (455, 250), (250, 455), (45, 250)]
    d.polygon(diamond, fill=(196, 38, 34, 255), outline=(240, 198, 96, 255))
    d.line(diamond + [diamond[0]], fill=(240, 198, 96, 255), width=10)
    font = _cjk_font(190)
    bbox = d.textbbox((0, 0), "福", font=font)
    w, h = bbox[2] - bbox[0], bbox[3] - bbox[1]
    d.text((250 - w / 2 - bbox[0], 250 - h / 2 - bbox[1]), "福",
           font=font, fill=(250, 222, 130, 255))
    img.save(path)


def draw_chunlian(path):
    """春联：红底金色竖排「春」「联」。"""
    img, d = _canvas()
    d.rounded_rectangle((120, 35, 380, 465), radius=14,
                        fill=(196, 38, 34, 255), outline=(240, 198, 96, 255), width=10)
    font = _cjk_font(190)
    for i, ch in enumerate("春联"):
        bbox = d.textbbox((0, 0), ch, font=font)
        w = bbox[2] - bbox[0]
        y = 75 + i * 200
        d.text((250 - w / 2 - bbox[0], y - bbox[1]), ch,
               font=font, fill=(250, 222, 130, 255))
    img.save(path)


def draw_white_radish(path):
    """白萝卜：白色长圆锥根 + 顶部绿叶。"""
    img, d = _canvas()
    # 叶子
    for dx, dy in ((-60, -10), (0, -35), (60, -10)):
        d.ellipse((230 + dx - 42, 70 + dy - 20, 230 + dx + 42, 70 + dy + 70),
                  fill=(104, 168, 72, 255), outline=(62, 112, 42, 255), width=6)
    # 萝卜身
    d.ellipse((150, 105, 350, 415), fill=(248, 246, 238, 255),
              outline=(120, 104, 88, 255), width=8)
    d.polygon([(210, 395), (290, 395), (252, 470)], fill=(248, 246, 238, 255),
              outline=(120, 104, 88, 255))
    d.line((252, 395, 252, 462), fill=(120, 104, 88, 255), width=7)
    for x in (205, 250, 295):
        d.arc((x - 26, 150, x + 26, 360), 250, 290, fill=(206, 198, 184, 255), width=5)
    img.save(path)


def draw_long_beans(path):
    """长豆角：三根细长绿色豆荚。"""
    img, d = _canvas()
    for i, (cx, tilt) in enumerate(((170, -12), (250, 0), (330, 12))):
        layer = Image.new("RGBA", (140, 460), (0, 0, 0, 0))
        ld = ImageDraw.Draw(layer)
        ld.rounded_rectangle((42, 20, 98, 440), radius=28, fill=(118, 168, 64, 255),
                             outline=(66, 108, 36, 255), width=7)
        for y in range(60, 410, 58):
            ld.ellipse((56, y, 84, y + 36), fill=(150, 196, 92, 255))
        ld.rounded_rectangle((58, 4, 82, 32), radius=6, fill=(92, 128, 48, 255))
        layer = layer.rotate(tilt, resample=Image.BICUBIC)
        img.alpha_composite(layer, (cx - 70, 20))
    img.save(path)


def draw_green_beans(path):
    """四季豆：几段切好的绿色豆荚。"""
    img, d = _canvas()
    segments = [((90, 110), 25), ((260, 90), -18), ((150, 250), -35),
                ((330, 230), 30), ((120, 390), 12), ((300, 380), -22)]
    for (cx, cy), angle in segments:
        layer = Image.new("RGBA", (170, 80), (0, 0, 0, 0))
        ld = ImageDraw.Draw(layer)
        ld.rounded_rectangle((8, 18, 162, 62), radius=22, fill=(124, 176, 70, 255),
                             outline=(66, 108, 36, 255), width=7)
        ld.line((30, 34, 140, 34), fill=(168, 210, 110, 255), width=6)
        layer = layer.rotate(angle, resample=Image.BICUBIC, expand=True)
        img.alpha_composite(layer, (cx - layer.width // 2, cy - layer.height // 2))
    img.save(path)


def draw_river(path):
    """河：绿色河岸间的蓝色弯曲河流。"""
    img, d = _canvas()
    d.rectangle((0, 0, 500, 500), fill=(170, 210, 132, 255))
    left_bank = [(110, 0), (210, 0), (150, 130), (230, 250), (150, 370), (220, 500), (90, 500), (40, 370), (110, 250), (50, 130)]
    right_bank = [(290, 0), (410, 0), (450, 130), (380, 250), (460, 370), (400, 500), (280, 500), (350, 370), (270, 250), (350, 130)]
    d.polygon(left_bank + right_bank[::-1], fill=(86, 160, 214, 255))
    d.line([(160, 0), (120, 130), (190, 250), (120, 370), (180, 500)], fill=(150, 205, 240, 255), width=14)
    d.line([(340, 0), (400, 130), (330, 250), (410, 370), (340, 500)], fill=(150, 205, 240, 255), width=14)
    for cx, cy in ((90, 70), (420, 90), (80, 300), (430, 320), (100, 450), (410, 450)):
        d.ellipse((cx - 34, cy - 22, cx + 34, cy + 22), fill=(116, 172, 76, 255),
                  outline=(78, 128, 52, 255), width=5)
    img.save(path)


CUSTOM_DRAWINGS = {
    "veg_kugua": draw_bitter_melon,
    "veg_sigua": draw_luffa,
    "veg_ziganlan": draw_purple_cabbage,
    "veg_lianou": draw_lotus_root,
    "veg_bailuobo": draw_white_radish,
    "veg_changdoujiao": draw_long_beans,
    "veg_sijidou": draw_green_beans,
    "scenery_he": draw_river,
    "festival_fuzi": draw_fuzi,
    "festival_chunlian": draw_chunlian,
}


# ---------- 绘制与下载 ----------

def render_emoji(emoji, path):
    if not EMOJI_FONT.exists():
        raise RuntimeError(f"缺少 emoji 字体：{EMOJI_FONT}")
    font = ImageFont.truetype(str(EMOJI_FONT), 360)
    tmp = Image.new("RGBA", (700, 700), (0, 0, 0, 0))
    ImageDraw.Draw(tmp).text((120, 120), emoji, font=font, embedded_color=True)
    bbox = tmp.getbbox()
    if bbox is None:
        raise RuntimeError(f"emoji 渲染失败：{emoji!r}")
    glyph = tmp.crop(bbox)
    glyph.thumbnail((430, 430), Image.LANCZOS)
    img, _d = _canvas()
    img.alpha_composite(glyph, ((500 - glyph.width) // 2, (500 - glyph.height) // 2))
    img.save(path)


_local = threading.local()


def _session():
    session = getattr(_local, "session", None)
    if session is None:
        session = requests.Session()
        session.headers.update({"User-Agent": USER_AGENT})
        _local.session = session
    return session


def http_json(url, timeout=12, retries=2):
    last = None
    for _ in range(retries):
        try:
            resp = _session().get(url, timeout=timeout)
            if resp.status_code == 404:
                return None
            resp.raise_for_status()
            return resp.json()
        except Exception as exc:  # noqa: BLE001
            last = exc
            time.sleep(0.4)
    raise last


def http_bytes(url, timeout=15, retries=2):
    last = None
    for _ in range(retries):
        try:
            resp = _session().get(url, timeout=timeout)
            if resp.status_code == 404:
                raise RuntimeError(f"404: {url}")
            resp.raise_for_status()
            data = resp.content
            if data:
                return data
            last = RuntimeError("空响应")
        except Exception as exc:  # noqa: BLE001
            last = exc
            time.sleep(0.4)
    raise last


def keyword_score(term, item):
    keywords = [
        str(k.get("keyword", "")).strip()
        for k in item.get("keywords", [])
        if isinstance(k, dict)
    ]
    term_l = term.strip().lower()
    best = 0
    for kw in keywords:
        kw_l = kw.lower()
        if kw_l == term_l:
            best = max(best, 100 + (10 if kw == term else 0))
        elif kw_l.startswith(term_l) or kw_l.endswith(term_l):
            best = max(best, 60)
        elif term_l in kw_l or (len(kw_l) >= 2 and kw_l in term_l):
            best = max(best, 40)
    return best


def search_pictogram(lang, term):
    url = SEARCH_URL.format(lang=lang, term=urllib.parse.quote(term))
    try:
        results = http_json(url)
    except Exception:  # noqa: BLE001 - 404 等视为无结果
        return None
    if not isinstance(results, list) or not results:
        return None
    best_id, best_score = None, 0
    for item in results[:25]:
        if not isinstance(item, dict):
            continue
        score = keyword_score(term, item)
        if score > best_score:
            best_score, best_id = score, item.get("_id")
    if best_id is None or best_score < 40:
        return None
    return int(best_id)


def fetch_one(word, force, only):
    word_id = word["wordId"]
    name = word["name"]
    if only and word_id != only:
        return None
    target = OUT_DIR / f"{word_id}.png"
    if target.exists() and target.stat().st_size > 0 and not force:
        return ("skip", word_id, "")
    if word_id in EMOJI_FALLBACK:
        render_emoji(EMOJI_FALLBACK[word_id], target)
        return ("emoji", word_id, EMOJI_FALLBACK[word_id])
    if word_id in CUSTOM_DRAWINGS:
        CUSTOM_DRAWINGS[word_id](target)
        return ("custom", word_id, "自绘")
    if word_id in PINNED:
        data = http_bytes(IMAGE_URL.format(id=PINNED[word_id]))
        target.write_bytes(data)
        return ("pinned", word_id, str(PINNED[word_id]))
    terms = SEARCH_TERMS.get(word_id, [("zh", name)])
    for lang, term in terms:
        pic_id = search_pictogram(lang, term)
        if pic_id is None:
            continue
        data = http_bytes(IMAGE_URL.format(id=pic_id))
        target.write_bytes(data)
        return ("search", word_id, f"{lang}:{term}→{pic_id}")
    return ("missing", word_id, name)


def make_sheets(word_ids, out_dir):
    out_dir.mkdir(parents=True, exist_ok=True)
    cells = [w for w in word_ids if (OUT_DIR / f"{w}.png").exists()]
    per_sheet = 60
    cols, cell, label_h = 10, 150, 18
    for page in range(0, len(cells), per_sheet):
        chunk = cells[page:page + per_sheet]
        rows = math.ceil(len(chunk) / cols)
        sheet = Image.new("RGB", (cols * cell, rows * (cell + label_h)), (238, 238, 238))
        draw = ImageDraw.Draw(sheet)
        for i, word_id in enumerate(chunk):
            im = Image.open(OUT_DIR / f"{word_id}.png").convert("RGBA")
            im.thumbnail((cell - 8, cell - 8))
            bg = Image.new("RGBA", (cell - 8, cell - 8), (255, 255, 255, 255))
            bg.alpha_composite(im, ((cell - 8 - im.width) // 2, (cell - 8 - im.height) // 2))
            x = (i % cols) * cell
            y = (i // cols) * (cell + label_h)
            sheet.paste(bg.convert("RGB"), (x + 4, y + 4))
            draw.text((x + 4, y + cell - 2), word_id, fill=(0, 0, 0))
        path = out_dir / f"sheet_{page // per_sheet}.png"
        sheet.save(path)
        print(f"联系表：{path}")
        del chunk, rows


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--only", default="")
    parser.add_argument("--force", action="store_true")
    parser.add_argument("--workers", type=int, default=12)
    parser.add_argument("--sheet", default="")
    args = parser.parse_args()

    words = json.loads(WORDS_JSON.read_text(encoding="utf-8"))["words"]
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    results = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, args.workers)) as pool:
        futures = [pool.submit(fetch_one, w, args.force, args.only) for w in words]
        for fut in concurrent.futures.as_completed(futures):
            try:
                res = fut.result()
            except Exception as exc:  # noqa: BLE001
                results.append(("error", "?", str(exc)))
                continue
            if res is not None:
                results.append(res)

    counts = {}
    missing = []
    for kind, word_id, detail in sorted(results, key=lambda r: r[1]):
        counts[kind] = counts.get(kind, 0) + 1
        if kind in ("missing", "error"):
            missing.append((word_id, detail))
        if kind in ("emoji", "custom", "pinned"):
            print(f"[{kind}] {word_id} {detail}")
    print("汇总：" + "，".join(f"{k}={v}" for k, v in sorted(counts.items())))
    if args.sheet:
        make_sheets([w["wordId"] for w in words], Path(args.sheet))
    if missing:
        print("未取到图卡：", file=sys.stderr)
        for word_id, detail in missing:
            print(f"  {word_id}: {detail}", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
