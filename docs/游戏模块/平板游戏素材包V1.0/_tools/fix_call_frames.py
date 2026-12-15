# -*- coding: utf-8 -*-
"""动物叫声帧：在常态帧(800x800透明PNG)上程序化叠加张嘴/张嘴喙
锚点自动检测：猫=粉鼻 狗=深色鼻 鸭=橙喙(整体换张开喙) 羊=面部下缘深色簇
"""
import os
import numpy as np
from PIL import Image, ImageDraw

BASE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "g5", "animals")
OUTC = (85, 85, 92, 255)
MOUTH = (110, 66, 78, 255)
TONGUE = (240, 130, 145, 255)
ORANGE = (245, 165, 70, 255)


def anchor(img, test, x0, x1, y0, y1, lowest=False):
    """在归一化窗口内找满足test(RGB数组)->bool的像素质心，返回(图像坐标x,y)"""
    a = np.asarray(img.convert("RGB"), dtype=np.int16)
    h, w = a.shape[:2]
    win = a[int(y0 * h):int(y1 * h), int(x0 * w):int(x1 * w)]
    R, G, B = win[..., 0], win[..., 1], win[..., 2]
    m = test(R, G, B)
    ys, xs = np.nonzero(m)
    if len(ys) == 0:
        return None
    if lowest:
        keep = ys > np.quantile(ys, 0.7)
        ys, xs = ys[keep], xs[keep]
    return ((x0 * w + xs.mean()), (y0 * h + ys.mean()))


def open_mouth(d, cx, cy, rx, ry):
    d.ellipse([cx - rx - 6, cy - ry - 6, cx + rx + 6, cy + ry + 6], fill=OUTC)
    d.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=MOUTH)
    d.ellipse([cx - rx * 0.62, cy + ry * 0.12, cx + rx * 0.62, cy + ry * 0.72], fill=TONGUE)


def process(animal, test, win, lowest=False, duck=False):
    src = os.path.join(BASE, "g5_animal_%s_normal@2x.png" % animal)
    im = Image.open(src).convert("RGBA")
    pos = anchor(im, test, *win, lowest=lowest)
    S = im.width / 800  # 坐标均按800设计
    d = ImageDraw.Draw(im)
    if duck:
        assert pos, "beak not found"
        bx, by = pos
        a = np.asarray(im.convert("RGB"), dtype=np.int16)
        h, w = a.shape[:2]
        x0, x1, y0, y1 = [v * w if i % 2 == 0 else v * h for i, v in enumerate(win)]
        R, G, B = a[..., 0], a[..., 1], a[..., 2]
        m = test(R, G, B)
        m[: int(y0)] = False; m[int(y1):] = False
        m[:, : int(x0)] = False; m[:, int(x1):] = False
        ys, xs = np.nonzero(m)
        ty1 = ys.max()
        # 喙保持不动，喙下方画张开的唱歌小嘴
        open_mouth(d, bx, ty1 + 55, 38, 46)
    else:
        assert pos, "anchor not found: " + animal
        nx, ny = pos
        open_mouth(d, nx, ny + 52 * S, 46 * S, 56 * S)
    dst = os.path.join(BASE, "g5_animal_%s_call@2x.png" % animal)
    im.save(dst)
    print("saved", os.path.basename(dst), "anchor=", [round(v) for v in pos])


def main():
    pink_nose = lambda R, G, B: (R > 225) & (G > 140) & (G < 215) & (B > 160) & (B < 225)
    dark_nose = lambda R, G, B: (R + G + B) < 300
    orange = lambda R, G, B: (R > 225) & (G > 130) & (G < 205) & (B < 120)
    process("cat", pink_nose, (0.455, 0.545, 0.30, 0.44))
    process("dog", dark_nose, (0.40, 0.60, 0.25, 0.55), lowest=True)
    process("duck", orange, (0.35, 0.65, 0.30, 0.62), duck=True)
    process("sheep", dark_nose, (0.42, 0.58, 0.30, 0.58), lowest=True)


if __name__ == "__main__":
    main()
