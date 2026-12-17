# -*- coding: utf-8 -*-
"""模式卡片图生成：18 张 640x640 透明底 PNG（common/ui/ui_mode_<gameId>_<modeId>@2x.png）
复用现有素材拼图，气泡/箭头/喇叭/问号/数字由脚本绘制，供游戏模式选择页使用
"""
import json, os
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
BASE = os.path.join(HERE, "..", "assets")
UI = os.path.join(BASE, "common", "ui")
SIZE = 640

FONT_BOLD = "C:/Windows/Fonts/arialbd.ttf"
FONT_BLACK = "C:/Windows/Fonts/ariblk.ttf"
ORANGE = (255, 150, 60, 255)
BUBBLE_OUTLINE = (105, 175, 225, 255)
BUBBLE_DOT = (120, 180, 235, 255)
TEXT_DARK = (85, 85, 92, 255)

FLOW_ICONS = ["select", "cut", "cook", "blow", "feed"]


def new_canvas():
    return Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))


def sized(rel, size, fit="square"):
    """读取素材并缩放；fit: square=直接缩成正方形，h=按高，w=按宽"""
    im = Image.open(os.path.join(BASE, rel)).convert("RGBA")
    if fit == "h":
        return im.resize((round(im.width * size / im.height), size), Image.LANCZOS)
    if fit == "w":
        return im.resize((size, round(im.height * size / im.width)), Image.LANCZOS)
    return im.resize((size, size), Image.LANCZOS)


def put(canvas, im, cx, cy):
    canvas.alpha_composite(im, (round(cx - im.width / 2), round(cy - im.height / 2)))


def row(canvas, rels, size, spacing=0, cy=SIZE / 2):
    """横排若干素材，整体水平居中"""
    ims = [sized(rel, size) for rel in rels]
    total = sum(im.width for im in ims) + spacing * (len(ims) - 1)
    x = (SIZE - total) / 2
    for im in ims:
        put(canvas, im, x + im.width / 2, cy)
        x += im.width + spacing


def grid(canvas, rels, size, spacing=16):
    """2x2 宫格，整体居中"""
    total = size * 2 + spacing
    x0 = (SIZE - total) / 2 + size / 2
    y0 = (SIZE - total) / 2 + size / 2
    for i, rel in enumerate(rels):
        cx = x0 + (i % 2) * (size + spacing)
        cy = y0 + (i // 2) * (size + spacing)
        put(canvas, sized(rel, size), cx, cy)


def hourglass_rel():
    """从 g1.json 的 levels/modes 中取第一个非空 hourglass 素材"""
    with open(os.path.join(BASE, "config", "g1.json"), encoding="utf-8") as f:
        cfg = json.load(f)
    for key in ("levels", "modes"):
        for item in cfg.get(key, []):
            h = item.get("hourglass")
            if h:
                if os.path.exists(os.path.join(BASE, h)):
                    return h
                return os.path.join("common", "ui", h)
    raise RuntimeError("g1.json 未找到 hourglass 素材")


def with_alpha(im, alpha):
    """整体降低透明度（0-255）"""
    a = im.getchannel("A").point(lambda v: v * alpha // 255)
    im.putalpha(a)
    return im


def speech_bubble(im):
    """右上角白色对话气泡：圆角矩形 + 尾巴 + 三个圆点"""
    d = ImageDraw.Draw(im)
    box = (370, 60, 600, 230)
    tail = [(410, 222), (360, 310), (470, 222)]
    d.polygon(tail, fill=(255, 255, 255, 255), outline=BUBBLE_OUTLINE, width=8)
    d.rounded_rectangle(box, radius=42, fill=(255, 255, 255, 255),
                        outline=BUBBLE_OUTLINE, width=8)
    for cx in (425, 485, 545):
        d.ellipse([cx - 14, 131, cx + 14, 159], fill=BUBBLE_DOT)


def arrow(im, cx, cy, length=120, color=ORANGE):
    """橙色向右箭头「→」"""
    d = ImageDraw.Draw(im)
    head_w, head_h, shaft_h = 42, 72, 24
    x0, x1 = cx - length // 2, cx + length // 2
    d.rectangle([x0, cy - shaft_h // 2, x1 - head_w + 6, cy + shaft_h // 2], fill=color)
    d.polygon([(x1 - head_w, cy - head_h // 2), (x1, cy), (x1 - head_w, cy + head_h // 2)],
              fill=color)


def speaker(im, cx=505, cy=185, color=ORANGE):
    """喇叭符号：矩形箱体 + 三角形喇叭口 + 两条声波弧"""
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([cx - 85, cy - 35, cx - 40, cy + 35], radius=10, fill=color)
    d.polygon([(cx - 42, cy - 60), (cx + 25, cy - 110), (cx + 25, cy + 110), (cx - 42, cy + 60)],
              fill=color)
    for r in (40, 78):
        d.arc([cx + 30 - r, cy - r, cx + 30 + r, cy + r], start=-42, end=42,
              fill=color, width=16)


def bold_font(size, path=FONT_BOLD):
    try:
        return ImageFont.truetype(path, size)
    except OSError:
        return ImageFont.load_default()


# ---------------- g1 我想要 ----------------
def card_g1_pick():
    im = new_canvas()
    row(im, ["g1/items/g1_item_bubble_normal@2x.png",
             "g1/items/g1_item_yogurt_normal@2x.png",
             "g1/items/g1_item_cookie_normal@2x.png"], 170, spacing=16)
    return im


def card_g1_say():
    im = new_canvas()
    put(im, sized("g1/items/g1_item_yogurt_normal@2x.png", 320), 230, 380)
    speech_bubble(im)
    return im


def card_g1_wait():
    """g1 等一等：大数字「5」，与等待时的数字倒计时一致"""
    im = new_canvas()
    d = ImageDraw.Draw(im)
    d.text((SIZE / 2, SIZE / 2), "5", font=bold_font(490, FONT_BLACK),
           fill=ORANGE, anchor="mm")
    return im


def card_wait():
    im = new_canvas()
    put(im, sized(hourglass_rel(), 520, fit="h"), 320, 320)
    return im


def card_g1_no():
    im = new_canvas()
    put(im, sized("g1/items/g1_item_no_normal@2x.png", 480), 320, 320)
    return im


# ---------------- g2 听指令小管家 ----------------
def card_g2_tap():
    im = new_canvas()
    put(im, sized("g2/items/g2_item_apple_red_normal@2x.png", 440), 320, 320)
    return im


def card_g2_putin():
    im = new_canvas()
    put(im, sized("g2/containers/g2_container_basket@2x.png", 460, fit="w"), 320, 380)
    put(im, sized("g2/items/g2_item_apple_red_normal@2x.png", 150), 320, 240)
    return im


def card_g2_color():
    im = new_canvas()
    row(im, ["g2/items/g2_item_apple_red_normal@2x.png",
             "g2/items/g2_item_apple_green_normal@2x.png"], 240, spacing=24)
    return im


def card_g2_seq():
    im = new_canvas()
    put(im, sized("g2/items/g2_item_apple_red_normal@2x.png", 200), 140, 320)
    arrow(im, 320, 320)
    put(im, sized("g2/items/g2_item_banana_yellow_normal@2x.png", 200), 500, 320)
    return im


def card_g2_category():
    im = new_canvas()
    grid(im, ["g2/items/g2_item_apple_red_normal@2x.png",
              "g2/items/g2_item_banana_yellow_normal@2x.png",
              "g2/items/g2_item_car_blue_normal@2x.png",
              "g2/items/g2_item_ball_red_normal@2x.png"], 230)
    return im


# ---------------- g3 泡泡轮流站 ----------------
def card_g3_turn():
    im = new_canvas()
    put(im, sized("g3/bubbles/g3_bubble_full@2x.png", 440), 300, 290)
    put(im, sized("g3/avatars/g3_avatar_mama_normal@2x.png", 170), 485, 465)
    return im


def card_g3_three():
    im = new_canvas()
    row(im, ["g3/avatars/g3_avatar_mama_normal@2x.png",
             "g3/avatars/g3_avatar_baba_normal@2x.png",
             "g3/avatars/g3_avatar_nainai_normal@2x.png"], 190, spacing=16)
    return im


# ---------------- g4 照顾年糕 ----------------
def flow_rel(k):
    return "common/ui/ui_flow_%s@2x.png" % k


def card_g4_click():
    im = new_canvas()
    put(im, sized(flow_rel("select"), 440), 320, 320)
    return im


def card_g4_full():
    im = new_canvas()
    row(im, [flow_rel(k) for k in FLOW_ICONS], 112, spacing=8)
    return im


def card_g4_listen():
    im = new_canvas()
    put(im, sized("g4/foods/g4_food_fish_normal@2x.png", 320), 250, 370)
    speaker(im)
    return im


def card_g4_flow():
    im = new_canvas()
    size, spacing = 112, 8
    x = (SIZE - (size * 5 + spacing * 4)) / 2 + size / 2
    for i, k in enumerate(FLOW_ICONS):
        ic = sized(flow_rel(k), size)
        if i >= 2:
            with_alpha(ic, 70)
        put(im, ic, x + i * (size + spacing), SIZE / 2)
    d = ImageDraw.Draw(im)
    f = bold_font(96)
    for i in range(2, 5):
        d.text((x + i * (size + spacing), SIZE / 2), "?", font=f,
               fill=TEXT_DARK, anchor="mm")
    return im


# ---------------- g5 年糕音乐会 ----------------
def card_g5_animals():
    im = new_canvas()
    grid(im, ["g5/animals/g5_animal_cat_normal@2x.png",
              "g5/animals/g5_animal_dog_normal@2x.png",
              "g5/animals/g5_animal_duck_normal@2x.png",
              "g5/animals/g5_animal_sheep_normal@2x.png"], 260)
    return im


def card_g5_song():
    im = new_canvas()
    put(im, sized("g5/hints/g5_hint_star@2x.png", 480), 320, 320)
    return im


def save(im, name):
    os.makedirs(UI, exist_ok=True)
    im.save(os.path.join(UI, "ui_mode_%s@2x.png" % name))
    print("ui_mode_%s@2x.png" % name)


def main():
    cards = [
        ("g1_pick", card_g1_pick),
        ("g1_say", card_g1_say),
        ("g1_wait", card_g1_wait),
        ("g1_no", card_g1_no),
        ("g2_tap", card_g2_tap),
        ("g2_putin", card_g2_putin),
        ("g2_color", card_g2_color),
        ("g2_seq", card_g2_seq),
        ("g2_category", card_g2_category),
        ("g3_turn", card_g3_turn),
        ("g3_wait", card_wait),
        ("g3_three", card_g3_three),
        ("g4_click", card_g4_click),
        ("g4_full", card_g4_full),
        ("g4_listen", card_g4_listen),
        ("g4_flow", card_g4_flow),
        ("g5_animals", card_g5_animals),
        ("g5_song", card_g5_song),
    ]
    for name, fn in cards:
        save(fn(), name)
    print("生成 %d 张模式卡片图" % len(cards))


if __name__ == "__main__":
    main()
