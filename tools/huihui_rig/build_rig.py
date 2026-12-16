# -*- coding: utf-8 -*-
"""把 tools/huihui_rig/raw/base.png（1024 白底中性定稿）切成 10 张 960×960 透明图层，
输出到 assets/games/common/huihui/rig/，并在 tools/huihui_rig/preview/ 生成预览。
可选 raw/face_happy.png、raw/face_sleepy.png：仅替换脸部区域合成表情头。
"""
import os
import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
RAW = os.path.join(HERE, "raw")
OUT = os.path.join(ROOT, "assets", "games", "common", "huihui", "rig")
PREVIEW = os.path.join(HERE, "preview")
SIZE = 960

# ---- 归一化区域（对应 960 画布，基于灰蓝英短坐姿定稿；换定稿时按预览微调）----
HEAD_BOTTOM = 0.435
# 坐姿前腿较长：arm 层取肘部以下的前臂+前爪，绕肘（约 y=0.68）旋转，避免举爪时越出 960 画布
ARM_LEFT_POLY = [(0.325, 0.655), (0.295, 0.70), (0.295, 0.78), (0.30, 0.86),
                 (0.305, 0.925), (0.33, 0.945), (0.40, 0.945), (0.445, 0.93),
                 (0.445, 0.86), (0.44, 0.78), (0.435, 0.70), (0.415, 0.655),
                 (0.37, 0.635)]
ARM_RIGHT_POLY = [(0.645, 0.655), (0.67, 0.70), (0.67, 0.78), (0.665, 0.86),
                  (0.66, 0.925), (0.635, 0.945), (0.57, 0.945), (0.52, 0.93),
                  (0.498, 0.89), (0.515, 0.85), (0.535, 0.80), (0.545, 0.73),
                  (0.565, 0.66), (0.61, 0.635)]
TAIL_POLY = [(0.66, 0.68), (0.74, 0.68), (0.80, 0.65), (0.88, 0.65),
             (0.93, 0.675), (0.93, 0.735), (0.88, 0.765), (0.80, 0.775),
             (0.75, 0.78), (0.68, 0.79), (0.66, 0.75)]
BODY_POLY = [(0.38, 0.44), (0.50, 0.42), (0.62, 0.44), (0.69, 0.50),
             (0.74, 0.60), (0.76, 0.70), (0.75, 0.79), (0.70, 0.84),
             (0.66, 0.86), (0.56, 0.86), (0.50, 0.84), (0.44, 0.86),
             (0.32, 0.86), (0.28, 0.83), (0.225, 0.79), (0.225, 0.72),
             (0.24, 0.60), (0.29, 0.50), (0.34, 0.45)]
NECK_STUB_POLY = [(0.36, 0.37), (0.63, 0.37), (0.67, 0.45), (0.32, 0.45)]
FOOT_LEFT_BOX = (0.215, 0.765, 0.325, 0.875)
FOOT_RIGHT_BOX = (0.655, 0.765, 0.755, 0.875)
EYE_CX, EYE_CY, EYE_RX, EYE_RY = 0.495, 0.272, 0.125, 0.048
MOUTH_CX, MOUTH_CY, MOUTH_RX, MOUTH_RY = 0.495, 0.385, 0.075, 0.045
SPOON_GRIP = (0.595, 0.89)
SPOON_BOWL = (0.428, 0.923)
MARK = (255, 0, 255, 255)


def poly_mask(pts):
    m = Image.new("L", (SIZE, SIZE), 0)
    ImageDraw.Draw(m).polygon(
        [(int(x * SIZE), int(y * SIZE)) for x, y in pts], fill=255)
    return m


def ellipse_mask(box):
    m = Image.new("L", (SIZE, SIZE), 0)
    x0, y0, x1, y1 = [int(v * SIZE) for v in box]
    ImageDraw.Draw(m).ellipse([x0, y0, x1, y1], fill=255)
    return m


def soft(mask_img, radius=2.0):
    return np.asarray(
        mask_img.filter(ImageFilter.GaussianBlur(radius))
    ).astype(np.float32) / 255.0


def soft_bool(bool_arr, radius=2.0):
    im = Image.fromarray((bool_arr * 255).astype(np.uint8), "L")
    return soft(im, radius)


def matte(im):
    """白/灰底 -> 透明：按「亮且近无色」从边缘连通识别背景，底部放宽以去掉地面阴影，
    再把边缘/透明像素的 RGB 替换为最近实心像素颜色以避免深色背景上的白边。"""
    rgb = np.asarray(im.convert("RGB")).astype(np.int16)
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    mn = rgb.min(axis=2)
    rb = r - b
    gb = g - b
    yy = np.mgrid[0:rgb.shape[0], 0:rgb.shape[1]][0]
    yn = (yy + 0.5) / rgb.shape[0]
    bg_cand = (mn > 226) & (rb < 12) & (gb < 12)
    bottom = yn > 0.80
    bg_cand |= bottom & (mn > 205) & (rb < 32) & (gb < 20)
    bg_cand |= bottom & (mn > 195) & (rb < 45) & (gb < 22)
    lab, _ = ndimage.label(bg_cand)
    border = set(np.unique(np.concatenate(
        [lab[0, :], lab[-1, :], lab[:, 0], lab[:, -1]])))
    border.discard(0)
    bg = np.isin(lab, list(border))
    # 底部地面阴影/腿间白块可能被脚掌围成封闭小区块：只清除面积较大的连通块，
    # 避免把脚掌绒毛里零星的亮像素误判成背景打出小洞。
    bottom_bg = bottom & bg_cand
    lab3, n3 = ndimage.label(bottom_bg)
    if n3:
        sizes3 = ndimage.sum(np.ones_like(lab3), lab3, range(1, int(n3) + 1))
        for i, s in enumerate(sizes3, start=1):
            if s > 120:
                bg |= (lab3 == i)
    fg = (~bg).astype(np.uint8) * 255
    # 去掉孤立小前景噪点
    lab2, _ = ndimage.label(fg > 0)
    sizes = ndimage.sum(np.ones_like(lab2), lab2, range(1, int(lab2.max()) + 1))
    keep = np.zeros_like(fg)
    for i, s in enumerate(sizes, start=1):
        if s > 60:
            keep[lab2 == i] = 255
    fg = keep
    # 形态学腐蚀 1px 作 solid，边缘拷贝最近 solid 像素颜色
    kernel = np.ones((3, 3), np.uint8)
    solid = cv2.erode(fg, kernel, iterations=2) > 0
    _, (iy, ix) = ndimage.distance_transform_edt(~solid, return_indices=True)
    src = np.asarray(im.convert("RGB"))
    out_rgb = src.copy()
    need = ~solid
    out_rgb[need] = src[iy[need], ix[need]]
    alpha = Image.fromarray(solid.astype(np.uint8) * 255, "L").filter(
        ImageFilter.GaussianBlur(1.0))
    out = Image.fromarray(out_rgb, "RGB").convert("RGBA")
    out.putalpha(alpha)
    return out


def fill_from(base, work, mask, dy, dx):
    """用 base 中偏移 (dy,dx) 的像素填补 work 的 mask 区域。"""
    out = work.copy()
    ys, xs = np.where(mask)
    sy = np.clip(ys + int(round(dy * SIZE)), 0, SIZE - 1)
    sx = np.clip(xs + int(round(dx * SIZE)), 0, SIZE - 1)
    out[ys, xs] = base[sy, sx]
    return out


def main():
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(PREVIEW, exist_ok=True)
    base = Image.open(os.path.join(RAW, "base.png")).convert("RGB")
    base = base.resize((SIZE, SIZE), Image.LANCZOS)
    full = matte(base)
    full_np = np.asarray(full)
    rgb = full_np[:, :, :3].astype(np.float32)
    full_alpha = full_np[:, :, 3].astype(np.float32) / 255.0

    yy, xx = np.mgrid[0:SIZE, 0:SIZE]
    yn = (yy + 0.5) / SIZE
    xn = (xx + 0.5) / SIZE

    head = soft_bool(yn <= HEAD_BOTTOM, 3.0)
    arm_l = soft(poly_mask(ARM_LEFT_POLY), 2.0)
    arm_r = soft(poly_mask(ARM_RIGHT_POLY), 2.0)
    tail = soft(poly_mask(TAIL_POLY), 2.0)
    foot_l = soft(ellipse_mask(FOOT_LEFT_BOX), 2.0)
    foot_r = soft(ellipse_mask(FOOT_RIGHT_BOX), 2.0)
    body_poly = soft(poly_mask(BODY_POLY), 2.0)
    neck_stub = soft(poly_mask(NECK_STUB_POLY), 3.0)
    body_region = np.maximum(body_poly, neck_stub)

    # 身体层补底：被头/臂/尾/脚遮住的部位用邻近绒毛纹理克隆
    body_rgb = rgb.copy()
    body_rgb = fill_from(rgb, body_rgb,
                         (body_region > 0.01) & (yn < HEAD_BOTTOM), 0.055, 0.0)
    body_rgb = fill_from(rgb, body_rgb,
                         (arm_l > 0.05) & (body_region > 0.01), 0.0, 0.09)
    body_rgb = fill_from(rgb, body_rgb,
                         (arm_r > 0.05) & (body_region > 0.01), 0.0, -0.09)
    # 尾巴在画面右侧：身体被尾巴遮住的部位从左侧（身体内侧）克隆绒毛
    body_rgb = fill_from(rgb, body_rgb,
                         (tail > 0.05) & (body_region > 0.01), 0.0, -0.07)
    body_rgb = fill_from(
        rgb, body_rgb,
        ((foot_l > 0.05) | (foot_r > 0.05)) & (body_region > 0.01), -0.05, 0.0)

    def save_layer(name, rgb_arr, alpha_arr):
        im = Image.fromarray(
            np.clip(rgb_arr, 0, 255).astype(np.uint8), "RGB").convert("RGBA")
        im.putalpha(Image.fromarray(
            np.clip(alpha_arr * 255, 0, 255).astype(np.uint8), "L"))
        im.save(os.path.join(OUT, name))
        return im

    def clipped(mask_arr):
        return np.clip(full_alpha * mask_arr, 0.0, 1.0)

    save_layer("huihui_tail.png", rgb, clipped(tail))
    save_layer("huihui_body.png", body_rgb, clipped(body_region))
    save_layer("huihui_foot_left.png", rgb, clipped(foot_l))
    save_layer("huihui_foot_right.png", rgb, clipped(foot_r))
    save_layer("huihui_arm_left.png", rgb, clipped(arm_l))
    save_layer("huihui_arm_right.png", rgb, clipped(arm_r))
    head_normal = save_layer("huihui_head_normal.png", rgb, clipped(head))

    def build_face(candidate, out_name, replace_mouth=True):
        path = os.path.join(RAW, candidate)
        if not os.path.exists(path):
            head_normal.save(os.path.join(OUT, out_name))
            print("WARN: 缺少 %s，%s 暂用正常表情" % (candidate, out_name))
            return
        cand = Image.open(path).convert("RGB").resize((SIZE, SIZE), Image.LANCZOS)
        eye_m = soft_bool(
            ((xn - EYE_CX) / EYE_RX) ** 2 + ((yn - EYE_CY) / EYE_RY) ** 2 <= 1.0,
            4.0)
        face_m = eye_m
        if replace_mouth:
            mouth_m = soft_bool(
                ((xn - MOUTH_CX) / MOUTH_RX) ** 2 +
                ((yn - MOUTH_CY) / MOUTH_RY) ** 2 <= 1.0,
                4.0)
            face_m = np.maximum(eye_m, mouth_m)
        br = np.asarray(head_normal.convert("RGB")).astype(np.float32)
        cr = np.asarray(cand).astype(np.float32)
        out_rgb = br * (1 - face_m[..., None]) + cr * face_m[..., None]
        out = Image.fromarray(
            np.clip(out_rgb, 0, 255).astype(np.uint8), "RGB").convert("RGBA")
        out.putalpha(head_normal.getchannel("A"))
        out.save(os.path.join(OUT, out_name))

    build_face("face_happy.png", "huihui_head_happy.png", replace_mouth=True)
    build_face("face_sleepy.png", "huihui_head_sleepy.png", replace_mouth=False)

    # 小勺（eat 动画时由 armRight 带动；握点在新右前爪处，勺头在嘴下方）
    spoon = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    d = ImageDraw.Draw(spoon)
    grip = (int(SPOON_GRIP[0] * SIZE), int(SPOON_GRIP[1] * SIZE))
    bowl = (int(SPOON_BOWL[0] * SIZE), int(SPOON_BOWL[1] * SIZE))
    d.line([grip, bowl], fill=(178, 126, 78, 255), width=int(0.020 * SIZE))
    d.ellipse([grip[0] - 10, grip[1] - 10, grip[0] + 10, grip[1] + 10],
              fill=(178, 126, 78, 255))
    r = int(0.042 * SIZE)
    bx, by = bowl
    d.ellipse([bx - r, by - r, bx + r, by + r], fill=(222, 176, 122, 255))
    d.ellipse([bx - r * 0.68, by - r * 0.68, bx + r * 0.68, by + r * 0.68],
              fill=(196, 142, 88, 255))
    fr = int(0.032 * SIZE)
    d.ellipse([bx - fr, by - r - fr * 0.8, bx + fr, by - r + fr * 1.2],
              fill=(244, 170, 80, 255))
    spoon.save(os.path.join(OUT, "huihui_spoon.png"))

    # 预览
    names = ["huihui_tail.png", "huihui_body.png", "huihui_foot_left.png",
             "huihui_foot_right.png", "huihui_arm_left.png", "huihui_arm_right.png",
             "huihui_head_normal.png", "huihui_head_happy.png",
             "huihui_head_sleepy.png", "huihui_spoon.png"]
    cell = 192
    contact = Image.new("RGB", (cell * 5, cell * 2), (245, 245, 245))
    for i, n in enumerate(names):
        im = Image.open(os.path.join(OUT, n)).convert("RGBA").resize(
            (cell, cell), Image.LANCZOS)
        bg = Image.new("RGBA", (cell, cell),
                       (251, 244, 232, 255) if i % 2 == 0 else (70, 70, 70, 255))
        bg.alpha_composite(im)
        contact.paste(bg.convert("RGB"), ((i % 5) * cell, (i // 5) * cell))
    contact.save(os.path.join(PREVIEW, "layers_contact.png"))

    stacked = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    for n in names[:9]:
        stacked.alpha_composite(Image.open(os.path.join(OUT, n)).convert("RGBA"))
    for bg_color, suffix in (((251, 244, 232, 255), "warm"), ((30, 30, 30, 255), "dark")):
        bg = Image.new("RGBA", (SIZE, SIZE), bg_color)
        bg.alpha_composite(stacked)
        bg.convert("RGB").resize((480, 480), Image.LANCZOS).save(
            os.path.join(PREVIEW, "stacked_%s.png" % suffix))
    print("layers written:", OUT)


if __name__ == "__main__":
    main()
