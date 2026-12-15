# -*- coding: utf-8 -*-
"""通用UI与占位素材生成
按钮/卡片框/沙漏/泡泡/头像框/流程图标/容器/进度条/礼花/Home图标/不要卡/兑现人与头像占位/提示小图
全部PNG-24透明背景，尺寸按表22交付(@2x)
"""
import math, os
from PIL import Image, ImageDraw

BASE = os.path.join(os.path.dirname(__file__), "..", "assets")
UI = os.path.join(BASE, "common", "ui")

OUTC = (85, 85, 92, 255)
GREY = (168, 172, 180, 255)
CREAM = (249, 242, 231, 255)
ORANGE = (255, 170, 74, 255)
ORANGE_D = (240, 140, 50, 255)
BLUE = (120, 180, 235, 255)
BLUE_L = (170, 215, 245, 255)
PINK = (247, 168, 190, 255)
YELLOW = (255, 209, 102, 255)
BROWN = (196, 148, 100, 255)
BROWN_D = (170, 122, 78, 255)
RED_S = (240, 120, 110, 255)
WHITE = (255, 255, 255, 255)
TRACK = (226, 228, 234, 255)


def canvas(w, h):
    S = 2
    return Image.new("RGBA", (w * S, h * S), (0, 0, 0, 0)), S


def save(im, folder, name, w, h):
    os.makedirs(folder, exist_ok=True)
    im.resize((w, h), Image.LANCZOS).save(os.path.join(folder, name))
    print(name)


def blob(d, cx, cy, rx, ry, fill, outline=OUTC, ow=7):
    if outline:
        d.ellipse([cx - rx - ow, cy - ry - ow, cx + rx + ow, cy + ry + ow], fill=outline)
    d.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=fill)


def rrect(d, box, rad, fill, outline=OUTC, ow=7):
    if outline:
        d.rounded_rectangle([box[0] - ow, box[1] - ow, box[2] + ow, box[3] + ow], radius=rad + ow, fill=outline)
    d.rounded_rectangle(box, radius=rad, fill=fill)


def star(d, cx, cy, R, fill=YELLOW):
    pts = []
    for k in range(10):
        r = R if k % 2 == 0 else R * 0.45
        a = -k * math.pi / 5 + math.pi / 2
        pts.append((cx + r * math.sin(a), cy - r * math.cos(a)))
    d.polygon(pts, fill=fill)


def paw(d, cx, cy, R, fill=WHITE):
    blob(d, cx, cy, R, R * 0.9, fill, outline=None)
    for k in range(3):
        a = math.pi * (1.15 + 0.35 * k)
        blob(d, cx + R * 0.95 * math.cos(a), cy - R * 0.55 + R * 0.5 * math.sin(a) * -1 + R * 0.15,
             R * 0.28, R * 0.3, fill, outline=None)


# ---------------- 1. 主按钮 两态 ----------------
def btn(state):
    im, S = canvas(960, 320)
    d = ImageDraw.Draw(im)
    if state == "normal":
        body, edge = ORANGE, ORANGE_D
    else:
        body, edge = (235, 150, 60, 255), (215, 125, 40, 255)
    rrect(d, [60 * S, 40 * S, 900 * S, 280 * S], 120 * S, body, outline=edge, ow=9)
    # 高光（先画，避免盖住图标）
    d.rounded_rectangle([100 * S, 58 * S, 860 * S, 118 * S], radius=30 * S, fill=(255, 255, 255, 60))
    paw(d, 170 * S, 175 * S, 52 * S, (255, 255, 255, 230))
    star(d, 810 * S, 175 * S, 42 * S, (255, 255, 255, 220))
    save(im, UI, "ui_btn_main_%s@2x.png" % state, 960, 320)


# ---------------- 2. 选项卡片框 ----------------
def card_frame():
    im, S = canvas(1120, 1120)
    d = ImageDraw.Draw(im)
    rrect(d, [40 * S, 40 * S, 1080 * S, 1080 * S], 80 * S, WHITE, outline=BLUE, ow=12)
    rrect(d, [110 * S, 110 * S, 1010 * S, 1010 * S], 48 * S, (243, 246, 250, 255), outline=(205, 218, 232, 255), ow=6)
    star(d, 130 * S, 130 * S, 44 * S)
    save(im, UI, "ui_card_frame@2x.png", 1120, 1120)


# ---------------- 3. 泡泡 完整/爆裂 ----------------
def bubble_full():
    im, S = canvas(640, 640)
    d = ImageDraw.Draw(im)
    cx, cy, R = 320 * S, 320 * S, 250 * S
    d.ellipse([cx - R, cy - R, cx + R, cy + R], fill=(150, 205, 245, 120), outline=(105, 175, 225, 230), width=int(9 * S))
    d.ellipse([cx - R * 0.62, cy - R * 0.75, cx - R * 0.1, cy - R * 0.35], fill=(255, 255, 255, 170))
    d.ellipse([cx - R * 0.05, cy + R * 0.3, cx + R * 0.2, cy + R * 0.45], fill=(255, 255, 255, 110))
    save(im, os.path.join(BASE, "g3", "bubbles"), "g3_bubble_full@2x.png", 640, 640)


def bubble_pop():
    im, S = canvas(640, 640)
    d = ImageDraw.Draw(im)
    cx, cy = 320 * S, 320 * S
    for k in range(8):
        a = k / 8 * 2 * math.pi
        r0, r1 = 120 * S, (210 + (k % 2) * 40) * S
        w = 26 * S
        x0, y0 = cx + r0 * math.cos(a), cy + r0 * math.sin(a)
        x1, y1 = cx + r1 * math.cos(a), cy + r1 * math.sin(a)
        d.line([x0, y0, x1, y1], fill=(120, 190, 235, 220), width=int(w))
        blob(d, x1, y1, 20 * S, 20 * S, (160, 210, 245, 220), outline=None)
    for k in range(6):
        a = k / 6 * 2 * math.pi + 0.4
        blob(d, cx + 90 * S * math.cos(a), cy + 90 * S * math.sin(a), 13 * S, 13 * S, (200, 235, 250, 200), outline=None)
    save(im, os.path.join(BASE, "g3", "bubbles"), "g3_bubble_pop@2x.png", 640, 640)


# ---------------- 4. 沙漏 ----------------
def hourglass():
    im, S = canvas(480, 720)
    d = ImageDraw.Draw(im)
    # 木框
    rrect(d, [50 * S, 40 * S, 430 * S, 110 * S], 30 * S, BROWN)
    rrect(d, [50 * S, 610 * S, 430 * S, 680 * S], 30 * S, BROWN)
    # 玻璃：上下两个三角瓶
    d.polygon([(95 * S, 110 * S), (385 * S, 110 * S), (255 * S, 350 * S), (255 * S, 368 * S), (225 * S, 368 * S), (225 * S, 350 * S)],
              fill=(214, 236, 250, 200), outline=OUTC)
    d.polygon([(95 * S, 610 * S), (385 * S, 610 * S), (255 * S, 370 * S), (255 * S, 352 * S), (225 * S, 352 * S), (225 * S, 370 * S)],
              fill=(214, 236, 250, 200), outline=OUTC)
    # 沙
    d.polygon([(150 * S, 122 * S), (330 * S, 122 * S), (262 * S, 340 * S), (238 * S, 340 * S)], fill=YELLOW, outline=None)
    d.polygon([(150 * S, 598 * S), (330 * S, 598 * S), (240 * S, 470 * S)], fill=YELLOW, outline=None)
    d.line([250 * S, 356 * S, 250 * S, 470 * S], fill=YELLOW, width=int(12 * S))
    # 立柱
    rrect(d, [70 * S, 100 * S, 100 * S, 620 * S], 12 * S, BROWN_D)
    rrect(d, [380 * S, 100 * S, 410 * S, 620 * S], 12 * S, BROWN_D)
    save(im, UI, "ui_hourglass@2x.png", 480, 720)


# ---------------- 5. 头像框 ----------------
def avatar_frame():
    im, S = canvas(480, 480)
    d = ImageDraw.Draw(im)
    cx = cy = 240 * S
    R = 210 * S
    d.ellipse([cx - R - 24 * S, cy - R - 24 * S, cx + R + 24 * S, cy + R + 24 * S], fill=BLUE)
    d.ellipse([cx - R, cy - R, cx + R, cy + R], fill=(0, 0, 0, 0))
    # 内圈白描边
    d.ellipse([cx - R, cy - R, cx + R, cy + R], outline=WHITE, width=int(16 * S))
    star(d, cx, cy - R - 40 * S, 42 * S)
    save(im, os.path.join(BASE, "g3", "avatars"), "g3_avatar_frame@2x.png", 480, 480)


# ---------------- 6. 游戏四流程图标 x5 ----------------
def flow_icon(kind):
    im, S = canvas(240, 240)
    d = ImageDraw.Draw(im)
    cx, cy = 120 * S, 120 * S
    rrect(d, [14 * S, 14 * S, 226 * S, 226 * S], 52 * S, (255, 244, 224, 255), outline=ORANGE_D, ow=8)
    if kind == "select":       # 选食物：苹果
        blob(d, cx, cy + 12 * S, 56 * S, 52 * S, (235, 87, 87, 255))
        d.line([cx, cy - 34 * S, cx, cy - 48 * S], fill=BROWN_D, width=int(10 * S))
        blob(d, cx + 26 * S, cy - 44 * S, 20 * S, 12 * S, (126, 190, 110, 255), outline=None)
    elif kind == "cut":        # 切食物：刀（竖放，刃朝下）
        d.polygon([(88 * S, 48 * S), (132 * S, 48 * S), (132 * S, 118 * S), (110 * S, 152 * S), (88 * S, 118 * S)],
                  fill=(226, 232, 240, 255), outline=OUTC)
        d.line([110 * S, 152 * S, 110 * S, 156 * S], fill=OUTC, width=int(6 * S))
        rrect(d, [88 * S, 140 * S, 132 * S, 196 * S], 14 * S, BROWN)
    elif kind == "cook":       # 煮一煮：锅+蒸汽
        rrect(d, [56 * S, 120 * S, 184 * S, 186 * S], 26 * S, GREY)
        rrect(d, [48 * S, 108 * S, 192 * S, 126 * S], 9 * S, (137, 141, 150, 255))
        for k in range(3):
            x = cx + (k - 1) * 36 * S
            d.arc([x - 14 * S, 58 * S, x + 14 * S, 92 * S], 300, 180, fill=BLUE_L, width=int(9 * S))
    elif kind == "blow":       # 吹一吹：嘴+气流
        # 嘴唇
        blob(d, 62 * S, 120 * S, 26 * S, 20 * S, (235, 120, 120, 255), outline=OUTC, ow=5)
        blob(d, 62 * S, 120 * S, 12 * S, 8 * S, (200, 80, 90, 255), outline=None)
        # 三道向右的气流弧
        for k, rr in enumerate((52, 88, 124)):
            d.arc([(62 + rr - 40) * S, (120 - rr) * S, (62 + rr + 40) * S, (120 + rr) * S],
                  290, 70, fill=BLUE, width=int(13 - 2 * k) if k < 2 else int(9))
    elif kind == "feed":       # 喂灰灰：勺子+爱心
        d.line([92 * S, 170 * S, 140 * S, 92 * S], fill=BROWN, width=int(14 * S))
        blob(d, 148 * S, 82 * S, 30 * S, 24 * S, (222, 184, 135, 255))
        r_, g_, b_ = 247, 130, 150
        heart_fill = (r_, g_, b_, 255)
        hx, hy, R = 176 * S, 60 * S, 16 * S
        d.ellipse([hx - R, hy - R * 0.9, hx, hy + R * 0.1], fill=heart_fill)
        d.ellipse([hx, hy - R * 0.9, hx + R, hy + R * 0.1], fill=heart_fill)
        d.polygon([(hx - R * 0.98, hy - R * 0.18), (hx + R * 0.98, hy - R * 0.18), (hx, hy + R)], fill=heart_fill)
    save(im, UI, "ui_flow_%s@2x.png" % kind, 240, 240)


# ---------------- 7. 容器：篮/锅/灶 ----------------
def container_basket():
    im, S = canvas(960, 840)
    d = ImageDraw.Draw(im)
    # 篮身梯形
    d.polygon([(150 * S, 300 * S), (810 * S, 300 * S), (720 * S, 700 * S), (240 * S, 700 * S)],
              fill=BROWN, outline=OUTC)
    # 编织纹
    for k in range(1, 5):
        y = 300 + k * 80
        w = 300 - k * 0
        x_l = 150 + (y - 300) * (240 - 150) / 400
        x_r = 810 - (y - 300) * (810 - 720) / 400
        d.line([x_l * S, y * S, x_r * S, y * S], fill=BROWN_D, width=int(12 * S))
    for k in range(1, 8):
        x = 180 + k * 80
        d.line([x * S, 310 * S, (150 + (x - 150) * 0.8) * S, 690 * S], fill=BROWN_D, width=int(10 * S))
    # 篮口沿
    rrect(d, [120 * S, 250 * S, 840 * S, 330 * S], 40 * S, BROWN_D)
    # 提手
    d.arc([300 * S, 60 * S, 660 * S, 400 * S], 180, 360, fill=BROWN_D, width=int(24 * S))
    save(im, os.path.join(BASE, "g2", "containers"), "g2_container_basket@2x.png", 960, 840)


def container_pot():
    im, S = canvas(960, 840)
    d = ImageDraw.Draw(im)
    # 锅体
    rrect(d, [180 * S, 330 * S, 780 * S, 700 * S], 90 * S, RED_S)
    rrect(d, [140 * S, 280 * S, 820 * S, 380 * S], 44 * S, (215, 95, 90, 255))
    # 双耳
    blob(d, 120 * S, 350 * S, 42 * S, 30 * S, (215, 95, 90, 255))
    blob(d, 840 * S, 350 * S, 42 * S, 30 * S, (215, 95, 90, 255))
    # 高光
    d.rounded_rectangle([250 * S, 400 * S, 320 * S, 640 * S], radius=34 * S, fill=(255, 255, 255, 70))
    save(im, os.path.join(BASE, "g4", "tools"), "g4_tool_pot@2x.png", 960, 840)


def container_stove():
    im, S = canvas(960, 840)
    d = ImageDraw.Draw(im)
    rrect(d, [100 * S, 240 * S, 860 * S, 720 * S], 50 * S, (137, 141, 150, 255))
    rrect(d, [100 * S, 240 * S, 860 * S, 330 * S], 44 * S, (110, 114, 124, 255))
    # 灶眼
    d.ellipse([380 * S, 250 * S, 580 * S, 320 * S], fill=(60, 62, 70, 255), outline=OUTC)
    for k in range(8):
        a = k / 8 * 2 * math.pi
        d.line([480 * S + 40 * S * math.cos(a), 285 * S + 26 * S * math.sin(a),
                480 * S + 80 * S * math.cos(a), 285 * S + 46 * S * math.sin(a)], fill=(96, 98, 108, 255), width=int(10 * S))
    # 旋钮
    blob(d, 240 * S, 560 * S, 52 * S, 52 * S, (226, 232, 240, 255))
    blob(d, 720 * S, 560 * S, 52 * S, 52 * S, (226, 232, 240, 255))
    d.line([240 * S, 560 * S, 240 * S, 520 * S], fill=OUTC, width=int(12 * S))
    d.line([720 * S, 560 * S, 720 * S, 520 * S], fill=OUTC, width=int(12 * S))
    save(im, os.path.join(BASE, "g4", "tools"), "g4_tool_stove@2x.png", 960, 840)


# ---------------- 8. 进度条/进度环 ----------------
def progress():
    im, S = canvas(960, 96)
    d = ImageDraw.Draw(im)
    rrect(d, [8 * S, 8 * S, 952 * S, 88 * S], 40 * S, TRACK, outline=(205, 208, 216, 255), ow=5)
    save(im, UI, "ui_progress_track@2x.png", 960, 96)
    im2, S = canvas(960, 96)
    d2 = ImageDraw.Draw(im2)
    rrect(d2, [8 * S, 8 * S, 952 * S, 88 * S], 40 * S, ORANGE, outline=None)
    save(im2, UI, "ui_progress_fill@2x.png", 960, 96)

    im, S = canvas(480, 480)
    d = ImageDraw.Draw(im)
    d.arc([40 * S, 40 * S, 440 * S, 440 * S], 0, 360, fill=TRACK, width=int(48 * S))
    save(im, UI, "ui_progress_ring_track@2x.png", 480, 480)
    im2, S = canvas(480, 480)
    d2 = ImageDraw.Draw(im2)
    d2.arc([40 * S, 40 * S, 440 * S, 440 * S], -90, 270, fill=ORANGE, width=int(48 * S))
    save(im2, UI, "ui_progress_ring_fill@2x.png", 480, 480)


# ---------------- 9. 礼花贴图 ----------------
def confetti():
    import random
    random.seed(7)
    im, S = canvas(1024, 1024)
    d = ImageDraw.Draw(im)
    cols = [(240, 98, 110, 255), (255, 190, 80, 255), (110, 200, 160, 255), (110, 170, 235, 255), (186, 140, 230, 255)]
    for k in range(70):
        x, y = random.uniform(60, 964) * S, random.uniform(60, 964) * S
        c = random.choice(cols)
        t = random.random()
        if t < 0.4:
            d.rectangle([x - 14 * S, y - 22 * S, x + 14 * S, y + 22 * S], fill=c)
        elif t < 0.7:
            d.ellipse([x - 13 * S, y - 13 * S, x + 13 * S, y + 13 * S], fill=c)
        else:
            d.polygon([(x, y - 16 * S), (x + 15 * S, y + 12 * S), (x - 15 * S, y + 12 * S)], fill=c)
    save(im, UI, "ui_confetti@2x.png", 1024, 1024)


# ---------------- 10. Home入口图标 x5 ----------------
def home_icon(gid):
    im, S = canvas(480, 480)
    d = ImageDraw.Draw(im)
    cx, cy = 240 * S, 240 * S
    bgc = {"g1": (255, 170, 74, 255), "g2": (110, 200, 160, 255), "g3": (110, 170, 235, 255),
           "g4": (240, 130, 120, 255), "g5": (186, 140, 230, 255)}[gid]
    blob(d, cx, cy, 210 * S, 210 * S, (255, 255, 255, 235), outline=bgc, ow=18)
    if gid == "g1":   # 我想要：气泡+爱心
        blob(d, cx, cy - 20 * S, 120 * S, 95 * S, bgc, outline=None)
        d.polygon([(cx - 30 * S, cy + 60 * S), (cx + 40 * S, cy + 60 * S), (cx - 5 * S, cy + 110 * S)], fill=bgc)
        hx, hy, R = cx, cy - 25 * S, 42 * S
        d.ellipse([hx - R, hy - R * 0.9, hx, hy + R * 0.1], fill=WHITE)
        d.ellipse([hx, hy - R * 0.9, hx + R, hy + R * 0.1], fill=WHITE)
        d.polygon([(hx - R * 0.98, hy - R * 0.18), (hx + R * 0.98, hy - R * 0.18), (hx, hy + R)], fill=WHITE)
    elif gid == "g2":  # 听指令：篮子+对勾
        d.polygon([(cx - 100 * S, cy - 30 * S), (cx + 100 * S, cy - 30 * S), (cx + 62 * S, cy + 90 * S), (cx - 62 * S, cy + 90 * S)], fill=bgc)
        rrect(d, [cx - 115 * S, cy - 62 * S, cx + 115 * S, cy - 10 * S], 20 * S, (86, 160, 126, 255))
        d.line([cx - 30 * S, cy + 10 * S, cx - 6 * S, cy + 40 * S], fill=WHITE, width=int(16 * S))
        d.line([cx - 6 * S, cy + 40 * S, cx + 36 * S, cy - 14 * S], fill=WHITE, width=int(16 * S))
    elif gid == "g3":  # 泡泡轮流：两个泡泡
        blob(d, cx - 55 * S, cy + 10 * S, 78 * S, 78 * S, bgc, outline=None)
        blob(d, cx + 60 * S, cy - 40 * S, 56 * S, 56 * S, (160, 200, 245, 255), outline=None)
        d.ellipse([cx - 95 * S, cy - 35 * S, cx - 60 * S, cy - 5 * S], fill=(255, 255, 255, 180))
        d.ellipse([cx + 40 * S, cy - 75 * S, cx + 62 * S, cy - 58 * S], fill=(255, 255, 255, 180))
    elif gid == "g4":  # 照顾灰灰：猫脸碗
        blob(d, cx, cy + 10 * S, 110 * S, 70 * S, bgc, outline=None)
        d.polygon([(cx - 70 * S, cy - 30 * S), (cx - 40 * S, cy - 62 * S), (cx - 28 * S, cy - 24 * S)], fill=bgc)
        d.polygon([(cx + 70 * S, cy - 30 * S), (cx + 40 * S, cy - 62 * S), (cx + 28 * S, cy - 24 * S)], fill=bgc)
        for sgn in (-1, 1):
            blob(d, cx + sgn * 36 * S, cy - 6 * S, 11 * S, 13 * S, OUTC, outline=None)
        blob(d, cx, cy + 12 * S, 10 * S, 8 * S, PINK, outline=None)
    elif gid == "g5":  # 音乐会：音符
        r = 40 * S
        d.ellipse([cx - 80 * S - r, cy + 60 * S - r, cx - 80 * S + r, cy + 60 * S + r], fill=bgc)
        d.line([cx - 80 * S + r - 6 * S, cy + 60 * S, cx - 80 * S + r - 6 * S, cy - 70 * S], fill=bgc, width=int(18 * S))
        d.polygon([(cx - 80 * S + r - 6 * S, cy - 70 * S), (cx + 40 * S, cy - 40 * S), (cx - 80 * S + r - 6 * S, cy - 22 * S)], fill=bgc)
        r2 = 30 * S
        d.ellipse([cx + 60 * S - r2, cy - 10 * S - r2, cx + 60 * S + r2, cy - 10 * S + r2], fill=bgc)
        d.line([cx + 60 * S + r2 - 5 * S, cy - 10 * S, cx + 60 * S + r2 - 5 * S, cy - 90 * S], fill=bgc, width=int(14 * S))
    save(im, UI, "ui_home_icon_%s@2x.png" % gid, 480, 480)


# ---------------- 11. 不要卡 ----------------
def no_card():
    im, S = canvas(720, 720)
    d = ImageDraw.Draw(im)
    # 张开手掌
    blob(d, 360 * S, 440 * S, 135 * S, 105 * S, (255, 224, 196, 255))
    for k in range(4):
        x = 262 + k * 62
        rrect(d, [x * S - 22 * S, 250 * S, x * S + 22 * S, 410 * S], 22 * S, (255, 224, 196, 255), outline=OUTC, ow=6)
    # 拇指（从左侧斜伸）
    thumb = Image.new("RGBA", im.size, (0, 0, 0, 0))
    td = ImageDraw.Draw(thumb)
    td.rounded_rectangle([170 * S - 24 * S, 380 * S, 400 * S, 380 * S + 48 * S], radius=24 * S,
                         fill=(255, 224, 196, 255), outline=OUTC, width=int(6 * S))
    im.alpha_composite(thumb.rotate(28, resample=Image.BICUBIC, center=(170 * S, 404 * S)))
    # 禁止符号
    cx, cy, R = 360 * S, 360 * S, 240 * S
    d.ellipse([cx - R, cy - R, cx + R, cy + R], outline=(235, 80, 80, 255), width=int(46 * S))
    d.line([cx - R * 0.72, cy + R * 0.72, cx + R * 0.72, cy - R * 0.72], fill=(235, 80, 80, 255), width=int(46 * S))
    save(im, os.path.join(BASE, "g1", "items"), "g1_item_no_normal@2x.png", 720, 720)


# ---------------- 12. 兑现人/头像 占位（卡通半身）----------------
def person(folder, name, style):
    im, S = canvas(720, 720)
    d = ImageDraw.Draw(im)
    skin = (255, 224, 196, 255)
    # 肩身
    if style in ("mama", "nainai"):
        rrect(d, [150 * S, 520 * S, 570 * S, 760 * S], 90 * S, PINK if style == "mama" else (176, 190, 220, 255), outline=OUTC, ow=7)
    else:
        rrect(d, [150 * S, 520 * S, 570 * S, 760 * S], 90 * S, (110, 170, 235, 255), outline=OUTC, ow=7)
    # 头
    blob(d, 360 * S, 330 * S, 165 * S, 175 * S, skin)
    # 头发
    if style == "mama":
        blob(d, 360 * S, 260 * S, 172 * S, 120 * S, (110, 80, 60, 255), outline=None)
        blob(d, 360 * S, 120 * S, 78 * S, 70 * S, (110, 80, 60, 255))
    elif style == "baba":
        blob(d, 360 * S, 250 * S, 170 * S, 105 * S, (60, 52, 50, 255), outline=None)
    else:
        blob(d, 360 * S, 262 * S, 172 * S, 112 * S, (210, 210, 214, 255), outline=None)
        blob(d, 360 * S, 128 * S, 74 * S, 66 * S, (210, 210, 214, 255))
    # 五官
    for sgn in (-1, 1):
        blob(d, 360 * S + sgn * 58 * S, 340 * S, 14 * S, 16 * S, OUTC, outline=None)
    if style == "nainai":
        for sgn in (-1, 1):
            d.ellipse([360 * S + sgn * 58 * S - 44 * S, 340 * S - 34 * S, 360 * S + sgn * 58 * S + 44 * S, 340 * S + 34 * S],
                      outline=OUTC, width=int(8 * S))
    d.arc([320 * S, 380 * S, 400 * S, 430 * S], 20, 160, fill=OUTC, width=int(10 * S))
    for sgn in (-1, 1):
        d.ellipse([360 * S + sgn * 110 * S - 26 * S, 385 * S - 15 * S, 360 * S + sgn * 110 * S + 26 * S, 385 * S + 15 * S],
                  fill=(247, 168, 176, 130))
    save(im, folder, name, 720, 720)


# ---------------- 13. 提示小图 hints ----------------
def hint_star():
    im, S = canvas(512, 512)
    d = ImageDraw.Draw(im)
    star(d, 256 * S, 266 * S, 190 * S)
    blob(d, 200 * S, 210 * S, 30 * S, 22 * S, (255, 255, 255, 160), outline=None)
    save(im, os.path.join(BASE, "g5", "hints"), "g5_hint_star@2x.png", 512, 512)


def hint_sun():
    im, S = canvas(512, 512)
    d = ImageDraw.Draw(im)
    blob(d, 256 * S, 256 * S, 120 * S, 120 * S, (255, 190, 80, 255))
    for k in range(10):
        a = k / 10 * 2 * math.pi
        d.line([256 * S + 145 * S * math.cos(a), 256 * S + 145 * S * math.sin(a),
                256 * S + 215 * S * math.cos(a), 256 * S + 215 * S * math.sin(a)],
               fill=(255, 190, 80, 255), width=int(26 * S))
    save(im, os.path.join(BASE, "g5", "hints"), "g5_hint_sun@2x.png", 512, 512)


def hint_eye():
    im, S = canvas(512, 512)
    d = ImageDraw.Draw(im)
    d.polygon([(70 * S, 256 * S), (256 * S, 140 * S), (442 * S, 256 * S), (256 * S, 372 * S)], fill=WHITE, outline=OUTC)
    blob(d, 256 * S, 256 * S, 78 * S, 78 * S, (110, 170, 235, 255))
    blob(d, 256 * S, 256 * S, 40 * S, 40 * S, OUTC, outline=None)
    blob(d, 276 * S, 234 * S, 14 * S, 14 * S, WHITE, outline=None)
    save(im, os.path.join(BASE, "g5", "hints"), "g5_hint_eye@2x.png", 512, 512)


def main():
    btn("normal"); btn("pressed")
    card_frame()
    bubble_full(); bubble_pop()
    hourglass()
    avatar_frame()
    for k in ("select", "cut", "cook", "blow", "feed"):
        flow_icon(k)
    container_basket(); container_pot(); container_stove()
    progress()
    confetti()
    for g in ("g1", "g2", "g3", "g4", "g5"):
        home_icon(g)
    no_card()
    g1dir = os.path.join(BASE, "g1", "givers")
    person(g1dir, "g1_giver_mama_normal@2x.png", "mama")
    person(g1dir, "g1_giver_baba_normal@2x.png", "baba")
    person(g1dir, "g1_giver_nainai_normal@2x.png", "nainai")
    a3dir = os.path.join(BASE, "g3", "avatars")
    person(a3dir, "g3_avatar_mama_normal@2x.png", "mama")
    person(a3dir, "g3_avatar_baba_normal@2x.png", "baba")
    person(a3dir, "g3_avatar_nainai_normal@2x.png", "nainai")
    hint_star(); hint_sun(); hint_eye()
    print("ui done")


if __name__ == "__main__":
    main()
