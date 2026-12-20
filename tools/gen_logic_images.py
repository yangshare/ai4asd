#!/usr/bin/env python3
"""生成领域 2 逻辑思维素材（规格 2026-12-19-practice-logic-courses-design §6.4）。

用法（项目根目录）：
    python tools/gen_logic_images.py                 # 只补缺失文件（幂等）
    python tools/gen_logic_images.py --force         # 全量重生成
    python tools/gen_logic_images.py --sheet <dir>   # 另输出抽查用 contact sheet

产物（均为 500×500 PNG，放 assets/content/cards/）：
- sil_<wordId>.png：剪影，词池 = 动物 13 + 交通工具 8 = 21 词；
- answer_yes.png / answer_no.png：是 / 否选项图；
- scene_fangwei_1..10.png：10 张方位合成场景（猫在桌上/桌下、苹果在碗里/碗外、
  狗在房前/房后、猫在狗旁、球在中间、猫在狗左/右）；
- fangwei_bowl_front.png：碗前沿遮挡层（由 daily_wan.png 裁出碗口前沿以下像素，
  用于 logicPlace 碗里/碗外玩法「苹果在碗里」遮挡）。

输入卡图来自 assets/content/words/*.json 与 assets/content/courses/words.json。
"""
import argparse
import json
import math
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageOps

ROOT = Path(__file__).resolve().parent.parent
CARD_DIR = ROOT / "assets" / "content" / "cards"
WORDS_JSON = ROOT / "assets" / "content" / "courses" / "words.json"

SIZE = (500, 500)
WHITE = (255, 255, 255)
SILHOUETTE_COLOR = (55, 71, 79)  # #37474F
ANSWER_YES_COLOR = (67, 160, 71)  # 绿 #43A047
ANSWER_NO_COLOR = (229, 57, 53)  # 红 #E53935

SILHOUETTE_PREFIXES = ("animal_", "vehicle_")
EXPECTED_SILHOUETTES = 21

# 场景素材固定引用（简报与规格 §6.4 逐字指定；标签用英文避免默认字体缺字）。
SCENES = (
    ("scene_fangwei_1.png", "cat above table"),
    ("scene_fangwei_2.png", "cat under table"),
    ("scene_fangwei_3.png", "apple inside bowl"),
    ("scene_fangwei_4.png", "apple outside bowl"),
    ("scene_fangwei_5.png", "dog in front of house"),
    ("scene_fangwei_6.png", "dog behind house"),
    ("scene_fangwei_7.png", "cat beside dog"),
    ("scene_fangwei_8.png", "ball in middle"),
    ("scene_fangwei_9.png", "cat left of dog"),
    ("scene_fangwei_10.png", "cat right of dog"),
)


def load_words():
    """合并 8 类词库与课程词表：wordId → {name, image, ...}。"""
    words = {}
    for path in sorted((ROOT / "assets" / "content" / "words").glob("*.json")):
        if path.name == "index.json":
            continue
        data = json.loads(path.read_text(encoding="utf-8"))
        for word in data.get("words", []):
            words.setdefault(word["wordId"], word)
    data = json.loads(WORDS_JSON.read_text(encoding="utf-8"))
    for word in data.get("words", []):
        words.setdefault(word["wordId"], word)
    return words


def card_path(word_id, words):
    word = words.get(word_id)
    if word is None:
        raise KeyError(f"词表缺少 {word_id}")
    path = ROOT / word["image"]
    if not path.is_file():
        raise FileNotFoundError(f"卡片图不存在：{path}")
    return path


# ---------- 剪影 ----------


def silhouette_mask(im):
    """前景掩码：透明底图按 alpha；无透明通道（白底兜底卡）按非白像素。"""
    rgba = im.convert("RGBA")
    alpha = rgba.getchannel("A")
    if alpha.getextrema()[0] < 250:
        return alpha.point(lambda a: 255 if a > 128 else 0)
    r, g, b = rgba.convert("RGB").split()
    darkest = ImageChops.darker(ImageChops.darker(r, g), b)
    return darkest.point(lambda v: 255 if v < 245 else 0)


def make_silhouette(src, dst):
    im = Image.open(src)
    mask = silhouette_mask(im)
    if mask.size != SIZE:
        mask = mask.resize(SIZE, Image.LANCZOS).point(lambda v: 255 if v > 128 else 0)
    out = Image.new("RGB", SIZE, WHITE)
    out.paste(SILHOUETTE_COLOR, mask=mask)
    out.save(dst)


# ---------- 是 / 否选项图 ----------


def make_answer(dst, symbol, color):
    """4 倍超采样画圆 + ✓/✗ 折线，缩回 500×500 白底。"""
    scale = 4
    side = SIZE[0] * scale
    canvas = Image.new("RGB", (side, side), WHITE)
    draw = ImageDraw.Draw(canvas)
    center = side // 2
    radius = 190 * scale
    draw.ellipse(
        [center - radius, center - radius, center + radius, center + radius],
        fill=color,
    )
    width = 34 * scale

    def round_line(points):
        draw.line(points, fill=WHITE, width=width, joint="curve")
        for x, y in points:
            draw.ellipse(
                [x - width // 2, y - width // 2, x + width // 2, y + width // 2],
                fill=WHITE,
            )

    if symbol == "yes":
        round_line(
            [
                (center - 95 * scale, center + 5 * scale),
                (center - 30 * scale, center + 70 * scale),
                (center + 100 * scale, center - 72 * scale),
            ]
        )
    else:
        offset = 78 * scale
        round_line(
            [
                (center - offset, center - offset),
                (center + offset, center + offset),
            ]
        )
        round_line(
            [
                (center + offset, center - offset),
                (center - offset, center + offset),
            ]
        )
    canvas.resize(SIZE, Image.LANCZOS).save(dst)


# ---------- 方位场景 ----------


def trimmed_card(word_id, words):
    """读卡图并裁掉透明留白，返回 RGBA 内容图。"""
    im = Image.open(card_path(word_id, words)).convert("RGBA")
    bbox = im.getchannel("A").point(lambda v: 255 if v > 32 else 0).getbbox()
    return im.crop(bbox) if bbox else im


def sized(word_id, words, width):
    im = trimmed_card(word_id, words)
    height = round(im.height * width / im.width)
    return im.resize((width, height), Image.LANCZOS)


def put(canvas, im, x=None, y=None, *, center_x=None, bottom=None, mirror=False):
    if mirror:
        im = ImageOps.mirror(im)
    if center_x is not None:
        x = round(center_x - im.width / 2)
    if bottom is not None:
        y = bottom - im.height
    canvas.alpha_composite(im, (int(x), int(y)))


def new_canvas():
    return Image.new("RGBA", SIZE, WHITE + (255,))


def scene_1(words):
    """猫在桌子上面。"""
    canvas = new_canvas()
    table = sized("furniture_zhuozi", words, 420)
    table_x, table_bottom = 40, 480
    put(canvas, table, table_x, bottom=table_bottom)
    top_y = table_bottom - table.height  # 桌面顶 = 174
    cat = sized("animal_mao", words, 200)
    put(canvas, cat, center_x=250, bottom=top_y + 14)
    return canvas


def scene_2(words):
    """猫在桌子下面。"""
    canvas = new_canvas()
    table = sized("furniture_zhuozi", words, 420)
    table_x, table_bottom = 40, 480
    put(canvas, table, table_x, bottom=table_bottom)
    top_y = table_bottom - table.height
    tabletop_bottom = top_y + round((137 - 70) * 420 / 494)  # 桌面厚度下沿
    cat = sized("animal_mao", words, 190)
    put(canvas, cat, center_x=250, y=tabletop_bottom + 12)
    return canvas


def scene_3(words):
    """苹果在碗里面（苹果底部被碗前壁遮住）。"""
    canvas = new_canvas()
    bowl = sized("daily_wan", words, 360)
    bowl_x, bowl_bottom = 70, 460
    bowl_y = bowl_bottom - bowl.height
    put(canvas, bowl, bowl_x, bowl_y)

    # 碗口椭圆（按裁剪后像素比例换算）与前壁遮罩。
    sx = bowl.width / 454
    sy = bowl.height / 316
    cx = (250 - 23) * sx
    cy = (192 - 92) * sy
    rx = 226 * sx
    ry = 96 * sy
    front_mask = Image.new("L", bowl.size, 0)
    mask_px = front_mask.load()
    bowl_px = bowl.load()
    for py in range(bowl.height):
        for px in range(bowl.width):
            if bowl_px[px, py][3] == 0:
                continue
            t = (px - cx) / rx
            if abs(t) >= 1:
                front = py > cy
            else:
                front = py >= cy + ry * math.sqrt(1 - t * t)
            if front:
                mask_px[px, py] = 255

    apple = sized("fruit_pingguo", words, 150)
    put(canvas, apple, center_x=250, bottom=bowl_y + round(cy + ry) - 2)
    # 前壁盖回苹果下缘，形成「在碗里」的遮挡关系。
    front = bowl.copy()
    front.putalpha(ImageChops.darker(bowl.getchannel("A"), front_mask))
    put(canvas, front, bowl_x, bowl_y)
    return canvas


def scene_4(words):
    """苹果在碗外面（碗左、苹果右，彼此分开）。"""
    canvas = new_canvas()
    bowl = sized("daily_wan", words, 300)
    put(canvas, bowl, x=12, bottom=460)
    apple = sized("fruit_pingguo", words, 150)
    put(canvas, apple, center_x=410, bottom=445)
    return canvas


def scene_5(words):
    """狗在房子前面（狗在前景、更大，遮挡房子下部）。"""
    canvas = new_canvas()
    house = sized("build_fangzi", words, 230)
    put(canvas, house, x=170, y=45)
    dog = sized("animal_gou", words, 240)
    put(canvas, dog, center_x=210, bottom=478)
    return canvas


def scene_6(words):
    """狗在房子后面（先画狗，房子画在前面遮住狗身，只露头/前腿）。"""
    canvas = new_canvas()
    dog = sized("animal_gou", words, 250)
    put(canvas, dog, x=215, y=170)
    house = sized("build_fangzi", words, 245)
    put(canvas, house, x=90, y=85)
    return canvas


def scene_7(words):
    """猫在狗旁边（并排同基线）。"""
    canvas = new_canvas()
    cat = sized("animal_mao", words, 190)
    put(canvas, cat, center_x=120, bottom=410)
    dog = sized("animal_gou", words, 235)
    put(canvas, dog, center_x=372, bottom=410)
    return canvas


def scene_8(words):
    """球在中间（左右各一块积木）。"""
    canvas = new_canvas()
    block = sized("toy_jimu", words, 140)
    put(canvas, block, center_x=85, bottom=430)
    put(canvas, block, center_x=415, bottom=430, mirror=True)
    ball = sized("daily_qiu", words, 170)
    put(canvas, ball, center_x=250, bottom=430)
    return canvas


def scene_9(words):
    """猫在狗的左边（猫左狗右，并排同基线）。"""
    canvas = new_canvas()
    cat = sized("animal_mao", words, 170)
    put(canvas, cat, center_x=130, bottom=430)
    dog = sized("animal_gou", words, 210)
    put(canvas, dog, center_x=372, bottom=430)
    return canvas


def scene_10(words):
    """猫在狗的右边（狗左猫右，并排同基线）。"""
    canvas = new_canvas()
    dog = sized("animal_gou", words, 210)
    put(canvas, dog, center_x=130, bottom=430)
    cat = sized("animal_mao", words, 170)
    put(canvas, cat, center_x=372, bottom=430)
    return canvas


SCENE_BUILDERS = (
    scene_1,
    scene_2,
    scene_3,
    scene_4,
    scene_5,
    scene_6,
    scene_7,
    scene_8,
    scene_9,
    scene_10,
)


def make_bowl_front(words, dst):
    """碗前沿遮挡层：daily_wan 原图 500×500 中碗口前沿以下的像素，其余透明。"""
    im = Image.open(card_path("daily_wan", words)).convert("RGBA")
    out = Image.new("RGBA", SIZE, (0, 0, 0, 0))
    src = im.load(); dst_px = out.load()
    cx, cy, rx, ry = 250, 192, 226, 96
    for y in range(SIZE[1]):
        for x in range(SIZE[0]):
            if src[x, y][3] == 0:
                continue
            t = (x - cx) / rx
            front = y > cy if abs(t) >= 1 else y >= cy + ry * math.sqrt(1 - t * t)
            if front:
                dst_px[x, y] = src[x, y]
    out.save(dst)


# ---------- contact sheet ----------


def make_sheet(entries, dst, cols, cell, label_height=20, pad=8):
    """entries: [(图片路径, 标签)] → 灰底网格抽查图。"""
    rows = math.ceil(len(entries) / cols)
    sheet = Image.new("RGB", (cols * cell, rows * (cell + label_height)), (225, 225, 225))
    draw = ImageDraw.Draw(sheet)
    for index, (path, label) in enumerate(entries):
        col, row = index % cols, index // cols
        x0, y0 = col * cell, row * (cell + label_height)
        draw.rectangle([x0, y0, x0 + cell - 1, y0 + cell - 1], fill=(250, 250, 250))
        im = Image.open(path).convert("RGB")
        im.thumbnail((cell - 2 * pad, cell - 2 * pad), Image.LANCZOS)
        sheet.paste(im, (x0 + (cell - im.width) // 2, y0 + (cell - im.height) // 2))
        draw.text((x0 + 4, y0 + cell + 4), label, fill=(0, 0, 0))
    sheet.save(dst)


def write_sheets(sheet_dir, silhouette_ids):
    sheet_dir = Path(sheet_dir)
    sheet_dir.mkdir(parents=True, exist_ok=True)
    scenes = [
        (CARD_DIR / name, f"{Path(name).stem}  {desc}")
        for name, desc in SCENES
    ]
    make_sheet(scenes, sheet_dir / "logic_scenes_sheet.png", cols=4, cell=260)
    silhouettes = [
        (CARD_DIR / f"sil_{word_id}.png", word_id) for word_id in silhouette_ids
    ]
    make_sheet(
        silhouettes, sheet_dir / "logic_silhouettes_sheet.png", cols=7, cell=160
    )
    return sheet_dir


# ---------- main ----------


def main():
    parser = argparse.ArgumentParser(description="生成领域 2 逻辑思维素材")
    parser.add_argument("--force", action="store_true", help="全量重生成")
    parser.add_argument("--sheet", metavar="DIR", default="", help="输出 contact sheet 目录")
    args = parser.parse_args()

    words = load_words()
    silhouette_ids = [
        word_id
        for word_id in words
        if word_id.startswith(SILHOUETTE_PREFIXES)
    ]
    if len(silhouette_ids) != EXPECTED_SILHOUETTES:
        raise SystemExit(
            f"剪影词池应为 {EXPECTED_SILHOUETTES} 词，实际 {len(silhouette_ids)}: "
            f"{silhouette_ids}"
        )

    jobs = []
    for word_id in silhouette_ids:
        src = card_path(word_id, words)
        dst = CARD_DIR / f"sil_{word_id}.png"
        jobs.append((dst, lambda src=src, dst=dst: make_silhouette(src, dst)))
    jobs.append(
        (
            CARD_DIR / "answer_yes.png",
            lambda: make_answer(CARD_DIR / "answer_yes.png", "yes", ANSWER_YES_COLOR),
        )
    )
    jobs.append(
        (
            CARD_DIR / "answer_no.png",
            lambda: make_answer(CARD_DIR / "answer_no.png", "no", ANSWER_NO_COLOR),
        )
    )
    for (name, _desc), builder in zip(SCENES, SCENE_BUILDERS):
        dst = CARD_DIR / name
        jobs.append((dst, lambda builder=builder, dst=dst: builder(words).convert("RGB").save(dst)))
    jobs.append(
        (
            CARD_DIR / "fangwei_bowl_front.png",
            lambda: make_bowl_front(words, CARD_DIR / "fangwei_bowl_front.png"),
        )
    )

    generated = skipped = 0
    for dst, make in jobs:
        if dst.exists() and dst.stat().st_size > 0 and not args.force:
            skipped += 1
            continue
        make()
        generated += 1
        print(f"已生成 {dst.relative_to(ROOT)}")

    print(
        f"已生成 {generated} 张；跳过 {skipped} 张；剪影词池 {len(silhouette_ids)} 词"
    )
    if args.sheet:
        out = write_sheets(args.sheet, silhouette_ids)
        print(f"contact sheet 已输出到 {out}")


if __name__ == "__main__":
    main()
