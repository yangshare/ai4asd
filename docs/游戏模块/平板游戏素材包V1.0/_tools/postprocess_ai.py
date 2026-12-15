# -*- coding: utf-8 -*-
"""AI原图后处理：
1) 白底转透明（floodfill四角+边中点，阈值自适应，边缘羽化）
2) 裁内容bbox、留边、居中方画布
3) 按表22交付尺寸输出并按9.2命名
4) g4食物生成切开两半的cut态；背景输出1倍JPG
"""
import os
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
RAW = os.path.join(HERE, "ai_raw")
BASE = os.path.join(HERE, "..", "assets")
MARK = (255, 0, 255, 255)


def remove_white(im):
    """白底->透明。返回去除像素比例"""
    rgb = im.convert("RGB")
    w, h = rgb.size
    seeds = [(0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1),
             (w // 2, 0), (w // 2, h - 1), (0, h // 2), (w - 1, h // 2)]
    removed_total = 0
    for th in (40, 70, 100):
        work = rgb.copy()
        cnt = 0
        for s in seeds:
            px = work.getpixel(s)
            if px != MARK[:3] and sum(px) > 660:  # 只从近白种子开始
                ImageDraw.floodfill(work, s, MARK[:3], thresh=th)
        mask = Image.new("L", work.size, 255)
        mpx = mask.load()
        wpx = work.load()
        for y in range(h):
            for x in range(w):
                if wpx[x, y] == MARK[:3]:
                    mpx[x, y] = 0
                    cnt += 1
        removed_total = cnt
        if cnt / (w * h) >= 0.12:
            break
    frac = removed_total / (w * h)
    out = im.convert("RGBA")
    if frac < 0.05:
        # 兜底：全局近白直接透明（可能留碎点，后续人工看预览）
        px = out.load()
        for y in range(h):
            for x in range(w):
                r, g, b, a = px[x, y]
                if r > 235 and g > 235 and b > 235:
                    px[x, y] = (r, g, b, 0)
        frac = 0.05
    else:
        alpha = out.getchannel("A")
        alpha = Image.composite(alpha, Image.new("L", work.size, 0), mask)
        out.putalpha(alpha)
    # 羽化边缘
    a = out.getchannel("A").filter(ImageFilter.GaussianBlur(1.2))
    out.putalpha(a)
    return out, frac


def square_crop(im, margin=0.06):
    bbox = im.getbbox()
    if not bbox:
        return im
    im2 = im.crop(bbox)
    w, h = im2.size
    side = int(max(w, h) * (1 + margin * 2))
    canvas = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    canvas.alpha_composite(im2, ((side - w) // 2, (side - h) // 2))
    return canvas


TARGET = {
    "g1_item_bubble":    ("g1/items/g1_item_bubble_normal@2x.png", 720),
    "g1_item_yogurt":    ("g1/items/g1_item_yogurt_normal@2x.png", 720),
    "g1_item_cookie":    ("g1/items/g1_item_cookie_normal@2x.png", 720),
    "g2_item_apple_red":     ("g2/items/g2_item_apple_red_normal@2x.png", 720),
    "g2_item_apple_green":   ("g2/items/g2_item_apple_green_normal@2x.png", 720),
    "g2_item_banana_yellow": ("g2/items/g2_item_banana_yellow_normal@2x.png", 720),
    "g2_item_car_blue":      ("g2/items/g2_item_car_blue_normal@2x.png", 720),
    "g2_item_ball_red":      ("g2/items/g2_item_ball_red_normal@2x.png", 720),
    "g2_item_block_colorful":("g2/items/g2_item_block_colorful_normal@2x.png", 720),
    "g4_food_fish":       ("g4/foods/g4_food_fish_normal@2x.png", 720),
    "g4_food_carrot":     ("g4/foods/g4_food_carrot_normal@2x.png", 720),
    "g4_food_strawberry": ("g4/foods/g4_food_strawberry_normal@2x.png", 720),
    "g4_food_corn":       ("g4/foods/g4_food_corn_normal@2x.png", 720),
    "g5_animal_cat":   ("g5/animals/g5_animal_cat_normal@2x.png", 800),
    "g5_animal_dog":   ("g5/animals/g5_animal_dog_normal@2x.png", 800),
    "g5_animal_duck":  ("g5/animals/g5_animal_duck_normal@2x.png", 800),
    "g5_animal_sheep": ("g5/animals/g5_animal_sheep_normal@2x.png", 800),
    "g5_animal_cat_call":   ("g5/animals/g5_animal_cat_call@2x.png", 800),
    "g5_animal_dog_call":   ("g5/animals/g5_animal_dog_call@2x.png", 800),
    "g5_animal_duck_call":  ("g5/animals/g5_animal_duck_call@2x.png", 800),
    "g5_animal_sheep_call": ("g5/animals/g5_animal_sheep_call@2x.png", 800),
}
BGS = {
    "g1_bg_home":   "g1/bg/g1_bg_home.jpg",
    "g2_bg_room":   "g2/bg/g2_bg_room.jpg",
    "g3_bg_sky":    None,  # g3无bg目录（泡泡场景可直接用纯色天空图？见README）——仍输出备用
    "g4_bg_kitchen":"g4/bg/g4_bg_kitchen.jpg",
    "g5_bg_stage":  "g5/bg/g5_bg_stage.jpg",
}

def save_cut(im, dest, size):
    """切开两半（中间留缝），输出{食物}_cut"""
    s = size * 4  # 高分辨率切再缩
    big = im.resize((s, s), Image.LANCZOS)
    gap = s // 14
    left = big.crop((0, 0, s // 2 - gap // 2, s))
    right = big.crop((s // 2 + gap // 2, 0, s, s))
    canvas = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    canvas.alpha_composite(left, (-gap // 4, 0))
    canvas.alpha_composite(right, (s // 2 + gap // 2 + gap // 4, 0))
    canvas = square_crop(canvas, 0.02)
    canvas.resize((size, size), Image.LANCZOS).save(dest)

def main():
    report = []
    for name, (dest, size) in TARGET.items():
        src = os.path.join(RAW, name + ".png")
        im = Image.open(src).convert("RGBA")
        im2, frac = remove_white(im)
        im2 = square_crop(im2)
        out = os.path.join(BASE, dest)
        os.makedirs(os.path.dirname(out), exist_ok=True)
        im2.resize((size, size), Image.LANCZOS).save(out)
        report.append("%s  remove=%.0f%%" % (dest, frac * 100))
        if name.startswith("g4_food"):
            cut_dest = os.path.join(BASE, dest.replace("_normal@2x.png", "_cut@2x.png"))
            save_cut(im2, cut_dest, size)
            report.append(os.path.basename(cut_dest))
    for name, dest in BGS.items():
        src = os.path.join(RAW, name + ".png")
        if not os.path.exists(src):
            continue
        im = Image.open(src).convert("RGB")
        if im.size != (1920, 1200):
            im = im.resize((1920, 1200), Image.LANCZOS)
        if dest is None:
            dest = "g3/bg_fallback_sky.jpg"
            os.makedirs(os.path.join(BASE, "g3"), exist_ok=True)
            os.makedirs(os.path.join(BASE, "g3"), exist_ok=True)
        out = os.path.join(BASE, dest)
        os.makedirs(os.path.dirname(out), exist_ok=True)
        im.save(out, quality=90)
        report.append(dest)
    print("\n".join(report))

if __name__ == "__main__":
    main()
