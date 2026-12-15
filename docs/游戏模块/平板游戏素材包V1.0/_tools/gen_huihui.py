# -*- coding: utf-8 -*-
"""灰灰（原创灰猫）八套序列帧生成脚本
规格：PNG-24透明背景，画布960x960(@2x)，12fps，帧数见表9
  huihui_idle 2 / walk 8 / happy 8 / encourage 6 / clap 6 / eat 10 / sleepy 8 / dance 12
命名：huihui/{动画ID}/{动画ID}_0001.png（四位帧号）
"""
import math, os
from PIL import Image, ImageDraw

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "common", "huihui")
S = 2            # 2x超采样
CANVAS = 960 * S  # 内部1920，输出缩小回960

# 配色（全动画统一）
FUR      = (168, 172, 180, 255)   # 主毛色 灰
FUR_DK   = (137, 141, 150, 255)   # 深灰条纹
CREAM    = (249, 242, 231, 255)   # 肚皮/口鼻
PINK     = (245, 184, 196, 255)   # 耳内/鼻
BLUSH    = (247, 168, 176, 130)   # 腮红(半透明)
EYE      = (58, 58, 64, 255)      # 眼
OUTC     = (85, 85, 92, 255)      # 描边
WHITE    = (255, 255, 255, 255)
YELLOW   = (255, 209, 102, 255)
BLUE     = (126, 178, 228, 255)
OW = 14 * S // 2 * 2              # 描边宽(超采样像素)


def capsule(d, p1, p2, r, fill, outline=OUTC):
    """带描边的胶囊（圆头矩形）"""
    (x1, y1), (x2, y2) = p1, p2
    dx, dy = x2 - x1, y2 - y1
    L = math.hypot(dx, dy) or 1.0
    nx, ny = -dy / L, dx / L
    if outline:
        for px, py in (p1, p2):
            d.ellipse([px - r - 7, py - r - 7, px + r + 7, py + r + 7], fill=outline)
        d.polygon([(x1 + nx * (r + 7), y1 + ny * (r + 7)), (x2 + nx * (r + 7), y2 + ny * (r + 7)),
                   (x2 - nx * (r + 7), y2 - ny * (r + 7)), (x1 - nx * (r + 7), y1 - ny * (r + 7))], fill=outline)
    for px, py in (p1, p2):
        d.ellipse([px - r, py - r, px + r, py + r], fill=fill)
    d.polygon([(x1 + nx * r, y1 + ny * r), (x2 + nx * r, y2 + ny * r),
               (x2 - nx * r, y2 - ny * r), (x1 - nx * r, y1 - ny * r)], fill=fill)


def blob(d, cx, cy, rx, ry, fill, outline=OUTC, ow=None):
    if outline:
        w = ow if ow else 7
        d.ellipse([cx - rx - w, cy - ry - w, cx + rx + w, cy + ry + w], fill=outline)
    d.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=fill)


def star(d, cx, cy, R, fill=YELLOW):
    pts = []
    for k in range(10):
        r = R if k % 2 == 0 else R * 0.45
        a = math.pi / 2 * 0 - k * math.pi / 5 + math.pi / 2
        pts.append((cx + r * math.sin(a), cy - r * math.cos(a)))
    d.polygon(pts, fill=fill)


def note(d, cx, cy, sc=1.0, fill=(90, 100, 160, 255)):
    r = 26 * sc
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=fill)
    d.line([cx + r - 3 * sc, cy, cx + r - 3 * sc, cy - 90 * sc], fill=fill, width=int(10 * sc))
    d.polygon([(cx + r - 3 * sc, cy - 90 * sc), (cx + r + 40 * sc, cy - 70 * sc),
               (cx + r - 3 * sc, cy - 52 * sc)], fill=fill)


def zzz(d, cx, cy, sc=1.0, fill=BLUE):
    w = int(12 * sc)
    s = 34 * sc
    d.line([cx - s, cy - s, cx + s, cy - s], fill=fill, width=w)
    d.line([cx + s, cy - s, cx - s, cy + s], fill=fill, width=w)
    d.line([cx - s, cy + s, cx + s, cy + s], fill=fill, width=w)


def heart(d, cx, cy, R, fill=(247, 130, 150, 255)):
    d.ellipse([cx - R, cy - R * 0.9, cx, cy + R * 0.1], fill=fill)
    d.ellipse([cx, cy - R * 0.9, cx + R, cy + R * 0.1], fill=fill)
    d.polygon([(cx - R * 0.98, cy - R * 0.18), (cx + R * 0.98, cy - R * 0.18), (cx, cy + R)], fill=fill)


def draw_frame(p):
    """p: 参数字典"""
    im = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    cx = CANVAS // 2
    sq   = p.get("squash", 1.0)          # 身体纵向缩放
    bob  = p.get("bob", 0) * S           # 身体整体上下偏移
    tilt = p.get("tilt", 0)              # 头部倾斜角度
    mL   = p.get("armL", 10)             # 左臂抬起角 0垂下 90平举 150举起
    mR   = p.get("armR", 10)
    dx_  = p.get("shift", 0) * S         # 身体左右偏移
    mO   = p.get("mouth", 0.0)           # 嘴巴开合0-1
    eyes = p.get("eyes", "open")         # open/happy/closed/half
    extras = p.get("extras", [])
    pose = p.get("pose", "front")
    legs = p.get("legs", 0.0)            # 走路相位(弧度)
    tailw = p.get("tail", 0.0)           # 尾巴摆动

    # ---- 尾巴 ----
    tx0, ty0 = cx + dx_ + 195 * S, 700 * S + bob
    txm, tym = cx + dx_ + (330 + 30 * math.sin(tailw)) * S, (585 - 60 * math.sin(tailw)) * S + bob
    tx1, ty1 = cx + dx_ + (355 + 55 * math.sin(tailw)) * S, (395 - 40 * math.sin(tailw)) * S + bob
    n_seg = 14
    pts = []
    for k in range(n_seg + 1):
        t = k / n_seg
        x = (1 - t) ** 2 * tx0 + 2 * (1 - t) * t * txm + t ** 2 * tx1
        y = (1 - t) ** 2 * ty0 + 2 * (1 - t) * t * tym + t ** 2 * ty1
        pts.append((x, y))
    for k in range(n_seg + 1):
        r = (48 - 20 * k / n_seg) * S
        col = FUR_DK if k % 4 >= 2 else FUR
        x, y = pts[k]
        d.ellipse([x - r - 7, y - r - 7, x + r + 7, y + r + 7], fill=OUTC)
    for k in range(n_seg + 1):
        r = (48 - 20 * k / n_seg) * S
        col = FUR_DK if k % 4 >= 2 else FUR
        x, y = pts[k]
        d.ellipse([x - r, y - r, x + r, y + r], fill=col)

    # ---- 后腿/脚 ----
    ph = legs
    f1y = 12 * S * math.sin(ph)
    f2y = 12 * S * math.sin(ph + math.pi)
    bobF = bob + 14 * S
    blob(d, cx + dx_ - 105 * S, 805 * S + bobF + f1y, 62 * S, 44 * S, FUR)
    blob(d, cx + dx_ + 105 * S, 805 * S + bobF + f2y, 62 * S, 44 * S, FUR)

    # ---- 身体 ----
    bry = 175 * S * sq
    body_cy = 655 * S + bob
    blob(d, cx + dx_, body_cy, 205 * S, bry, FUR)
    # 肚皮
    blob(d, cx + dx_, body_cy + 45 * S * sq, 122 * S, 108 * S * sq, CREAM, outline=None)

    # ---- 手臂 ----
    shL = (cx + dx_ - 165 * S, body_cy - 70 * S * sq)
    shR = (cx + dx_ + 165 * S, body_cy - 70 * S * sq)
    al = math.radians(mL); ar = math.radians(mR)
    # 左臂（画面左侧）：角度0=下垂，向左抬起
    eL = (shL[0] - math.sin(al) * 150 * S, shL[1] + math.cos(al) * 150 * S)
    eR = (shR[0] + math.sin(ar) * 150 * S, shR[1] + math.cos(ar) * 150 * S)
    paw_r = 42 * S
    if not p.get("arms_front"):
        capsule(d, shL, eL, 40 * S, FUR)
        capsule(d, shR, eR, 40 * S, FUR)
    pawL, pawR = eL, eR

    # ---- 头 ----
    hy = 400 * S + bob + p.get("head_dy", 0) * S
    hx = cx + dx_
    head_r = 235 * S
    head = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    hd = ImageDraw.Draw(head)
    # 耳朵
    for sgn in (-1, 1):
        bx = hx + sgn * 150 * S
        tipx, tipy = hx + sgn * 205 * S, hy - head_r - 85 * S
        b2x = hx + sgn * 60 * S
        hd.polygon([(bx - sgn * 45 * S, hy - head_r + 60 * S), (bx + sgn * 25 * S, hy - head_r + 15 * S),
                    (tipx, tipy)], fill=OUTC)
        hd.polygon([(bx - sgn * 38 * S, hy - head_r + 60 * S), (bx + sgn * 18 * S, hy - head_r + 22 * S),
                    (tipx + sgn * 6 * S, tipy + 14 * S)], fill=FUR)
        hd.polygon([(bx - sgn * 12 * S, hy - head_r + 52 * S), (bx + sgn * 8 * S, hy - head_r + 36 * S),
                    (tipx - sgn * 2 * S, tipy + 38 * S)], fill=PINK)
    # 头圆
    blob(hd, hx, hy, head_r, head_r, FUR)
    # 头顶条纹
    for sgn in (-1, 1):
        stx = hx + sgn * 78 * S
        hd.rounded_rectangle([stx - 16 * S, hy - head_r + 10 * S, stx + 16 * S, hy - head_r + 110 * S],
                             radius=16 * S, fill=FUR_DK)
    # 脸（仅正面/侧面）
    if pose != "back":
        # 口鼻区
        blob(hd, hx, hy + 88 * S, 128 * S, 82 * S, CREAM, outline=None)
        # 眼睛
        eyd = p.get("eye_dy", 0) * S
        for sgn in (-1, 1):
            ex = hx + sgn * 82 * S
            ey = hy - 22 * S + eyd
            if eyes == "open":
                blob(hd, ex, ey, 36 * S, 40 * S, EYE, outline=None)
                blob(hd, ex + 12 * S, ey - 14 * S, 11 * S, 11 * S, WHITE, outline=None)
                blob(hd, ex - 10 * S, ey + 12 * S, 6 * S, 6 * S, (255, 255, 255, 200), outline=None)
            elif eyes == "happy":
                hd.arc([ex - 40 * S, ey - 30 * S, ex + 40 * S, ey + 40 * S], 200, 340, fill=EYE, width=int(13 * S))
            elif eyes == "closed":
                hd.arc([ex - 40 * S, ey - 40 * S, ex + 40 * S, ey + 30 * S], 20, 160, fill=EYE, width=int(13 * S))
            elif eyes == "half":
                blob(hd, ex, ey, 36 * S, 26 * S, EYE, outline=None)
        # 腮红
        for sgn in (-1, 1):
            hd.ellipse([hx + sgn * 165 * S - 34 * S, hy + 60 * S - 20 * S,
                        hx + sgn * 165 * S + 34 * S, hy + 60 * S + 20 * S], fill=BLUSH)
        # 鼻子+嘴
        nose_y = hy + 62 * S
        blob(hd, hx, nose_y, 16 * S, 12 * S, PINK, outline=None)
        mw = 46 * S
        if mO > 0.05:
            mo = 12 + 46 * mO
            blob(hd, hx, nose_y + 12 * S + mo * S * 0.55, 34 * S * (0.7 + 0.4 * mO), mo * S * 0.75, (92, 74, 80, 255), outline=None)
            hd.arc([hx - 40 * S, nose_y - 4 * S, hx, nose_y + 30 * S], 0, 110, fill=EYE, width=int(9 * S))
            hd.arc([hx, nose_y - 4 * S, hx + 40 * S, nose_y + 30 * S], 30, 180, fill=EYE, width=int(9 * S))
        else:
            hd.arc([hx - mw, nose_y - 2 * S, hx, nose_y + 34 * S], 15, 150, fill=EYE, width=int(9 * S))
            hd.arc([hx, nose_y - 2 * S, hx + mw, nose_y + 34 * S], 30, 165, fill=EYE, width=int(9 * S))
        # 胡须
        for sgn in (-1, 1):
            for wy, wa in ((70, -10), (95, 0), (120, 10)):
                x1 = hx + sgn * 150 * S
                x2 = hx + sgn * 225 * S
                y1 = hy + wy * S
                y2 = y1 + wa * S
                hd.line([x1, y1, x2, y2], fill=(120, 124, 132, 255), width=int(7 * S))

    head = head.rotate(tilt, resample=Image.BICUBIC, center=(hx, hy))
    im.alpha_composite(head)

    # ---- 前置手臂（举起/拍手/拿勺）----
    if p.get("arms_front"):
        capsule(d, shL, eL, 40 * S, FUR)
        capsule(d, shR, eR, 40 * S, FUR)
    if p.get("spoon"):
        # 右手勺子伸向嘴边
        sx, sy = pawR
        capsule(d, (sx, sy), (sx + 26 * S, sy - 120 * S), 12 * S, (196, 148, 100, 255), outline=None)
        blob(d, sx + 30 * S, sy - 150 * S, 44 * S, 34 * S, (222, 184, 135, 255))
    for px, py in (pawL, pawR):
        d.ellipse([px - paw_r, py - paw_r, px + paw_r, py + paw_r], fill=FUR)
        for k in range(3):
            d.ellipse([px - 20 * S + k * 20 * S - 7 * S, py - paw_r + 2 * S,
                       px - 20 * S + k * 20 * S + 7 * S, py - paw_r + 16 * S], fill=FUR_DK)

    # ---- 附加元素 ----
    for e in extras:
        if e == "stars":
            star(d, hx - 300 * S, hy - 180 * S, 40 * S)
            star(d, hx + 310 * S, hy - 120 * S, 30 * S)
            star(d, hx + 260 * S, hy - 250 * S, 22 * S)
        elif e == "zzz":
            zzz(d, hx + 300 * S, hy - 220 * S, 1.2)
            zzz(d, hx + 370 * S, hy - 320 * S, 0.9)
        elif e == "notes":
            note(d, hx - 320 * S, hy - 160 * S, 1.0)
            note(d, hx + 330 * S, hy - 240 * S, 0.8)
            note(d, hx + 300 * S, hy - 60 * S, 0.7)
        elif e == "hearts":
            heart(d, hx - 290 * S, hy - 170 * S, 34 * S)
            heart(d, hx + 300 * S, hy - 230 * S, 26 * S)
        elif e == "sparkle":
            for sgn in (-1, 1):
                xx = hx + sgn * 250 * S
                yy = hy - 200 * S
                d.line([xx - 30 * S, yy, xx + 30 * S, yy], fill=YELLOW, width=int(10 * S))
                d.line([xx, yy - 30 * S, xx, yy + 30 * S], fill=YELLOW, width=int(10 * S))
        elif e == "flash":
            d.polygon([(hx - 20 * S, 620 * S + bob), (hx + 20 * S, 620 * S + bob),
                       (hx + 8 * S, 660 * S + bob), (hx + 34 * S, 655 * S + bob),
                       (hx - 6 * S, 700 * S + bob), (hx - 18 * S, 672 * S + bob),
                       (hx - 44 * S, 690 * S + bob), (hx - 26 * S, 640 * S + bob)], fill=YELLOW)

    return im.resize((960, 960), Image.LANCZOS)


def save(anim, i, p):
    img = draw_frame(p)
    path = os.path.join(OUT, anim, "%s_%04d.png" % (anim, i + 1))
    img.save(path)


def main():
    # 1) idle 呼吸2帧
    for i, sq in enumerate((1.0, 0.975)):
        save("huihui_idle", i, dict(squash=sq))

    # 2) walk 8帧 走路循环
    for i in range(8):
        ph = i / 8 * 2 * math.pi
        save("huihui_walk", i, dict(legs=ph, bob=6 * math.sin(2 * ph), tail=0.5 * math.sin(ph),
                                    squash=1.0 + 0.02 * math.sin(2 * ph)))

    # 3) happy 8帧 跳跃+星星眼
    for i in range(8):
        t = i / 7
        jump = math.sin(t * math.pi) * 70
        save("huihui_happy", i, dict(bob=-jump, armL=150, armR=150, eyes="happy", mouth=0.7 * math.sin(t * math.pi),
                                     extras=(["stars"] if 2 <= i <= 6 else []), head_dy=-0.4 * jump))

    # 4) encourage 6帧 歪头挥手鼓励
    for i in range(6):
        ph = i / 6 * 2 * math.pi
        save("huihui_encourage", i, dict(tilt=7, armR=110 + 20 * math.sin(ph), eyes="open",
                                         mouth=0.15 + 0.1 * math.sin(ph), extras=(["sparkle"] if i % 2 == 0 else [])))

    # 5) clap 6帧 拍手3次
    for i in range(6):
        meet = (i % 2 == 0)
        if meet:
            p = dict(armL=95, armR=95, eyes="happy", mouth=0.4, extras=(["flash"] if i in (0, 4) else []))
            # 手到胸前中间：用短臂近似——直接把肩点内移
            p["_meet"] = True
            img = draw_frame(dict(armL=95, armR=95, eyes="happy", mouth=0.4, extras=(["flash"] if i in (0, 4) else [])))
            # 在胸前补两只相碰的手
            dd = ImageDraw.Draw(img)
            hx, bob = 960 // 2, 0
            for sgn in (-1, 1):
                dd.ellipse([hx + sgn * 26 * S - 40 * S, 640 * S - 40 * S, hx + sgn * 26 * S + 40 * S, 640 * S + 40 * S], fill=FUR)
            img.save(os.path.join(OUT, "huihui_clap", "huihui_clap_%04d.png" % (i + 1)))
        else:
            save("huihui_clap", i, dict(armL=115, armR=115, eyes="happy", mouth=0.4))

    # 6) eat 10帧 勺子喂食咀嚼
    for i in range(10):
        near = (i % 2 == 0)
        p = dict(armR=90 if near else 60, armL=10, mouth=0.8 if near else 0.15,
                 spoon=near, eyes="happy" if near else "open")
        if near:
            img = draw_frame(p)
            dd = ImageDraw.Draw(img)
            img.save(os.path.join(OUT, "huihui_eat", "huihui_eat_%04d.png" % (i + 1)))
        else:
            save("huihui_eat", i, p)

    # 7) sleepy 8帧 打哈欠→睡着
    for i in range(8):
        if i < 4:
            p = dict(mouth=0.4 + 0.6 * (i / 3), eyes="closed" if i >= 2 else "half",
                     squash=1.03, head_dy=6 * i)
        else:
            p = dict(mouth=0.0, eyes="closed", head_dy=26, tilt=-6, squash=0.94,
                     extras=(["zzz"] if i >= 5 else []))
        save("huihui_sleepy", i, p)

    # 8) dance 12帧 左右摇摆跳舞
    for i in range(12):
        ph = i / 12 * 2 * math.pi
        up_l = math.sin(ph) > 0
        save("huihui_dance", i, dict(shift=42 * math.sin(ph), tilt=9 * math.sin(ph),
                                     armL=140 if up_l else 25, armR=25 if up_l else 140,
                                     legs=ph * 2, tail=math.sin(ph) * 0.8,
                                     mouth=0.3 + 0.25 * math.sin(ph * 2), eyes="happy",
                                     extras=(["notes"] if i % 3 == 0 else [])))

    print("frames done")


if __name__ == "__main__":
    main()
