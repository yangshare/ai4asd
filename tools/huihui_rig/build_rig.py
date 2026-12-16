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
                 (0.31, 0.925), (0.335, 0.945), (0.40, 0.948), (0.442, 0.93),
                 (0.445, 0.86), (0.44, 0.78), (0.435, 0.70), (0.415, 0.655),
                 (0.37, 0.635)]
ARM_RIGHT_POLY = [(0.645, 0.655), (0.67, 0.70), (0.67, 0.78), (0.665, 0.86),
                  (0.66, 0.925), (0.635, 0.945), (0.57, 0.945), (0.532, 0.925),
                  (0.523, 0.86), (0.53, 0.80), (0.545, 0.73), (0.565, 0.66),
                  (0.61, 0.635)]
TAIL_POLY = [(0.66, 0.68), (0.74, 0.68), (0.80, 0.65), (0.88, 0.65),
             (0.93, 0.675), (0.93, 0.735), (0.88, 0.765), (0.80, 0.775),
             (0.75, 0.78), (0.68, 0.79), (0.66, 0.75)]
# 身体轮廓多留余量（最终 alpha 仍由实心剪影取交），保证肩/脸颊下方绒毛不被切掉
BODY_POLY = [(0.26, 0.43), (0.49, 0.42), (0.72, 0.43), (0.79, 0.52),
             (0.81, 0.62), (0.81, 0.72), (0.79, 0.79), (0.75, 0.84),
             (0.70, 0.87), (0.60, 0.85), (0.55, 0.835), (0.50, 0.83),
             (0.45, 0.835), (0.40, 0.85), (0.30, 0.87), (0.23, 0.84),
             (0.21, 0.78), (0.205, 0.70), (0.22, 0.60), (0.245, 0.52)]
NECK_STUB_POLY = [(0.285, 0.34), (0.70, 0.34), (0.74, 0.46), (0.24, 0.46)]
# 两前腿之间的腹部补片：抬爪时露出的身下空隙用胸口绒毛填实，避免露背景小洞
BELLY_PAD_POLY = [(0.43, 0.80), (0.55, 0.80), (0.55, 0.88), (0.525, 0.905),
                  (0.47, 0.905), (0.43, 0.88)]
FOOT_LEFT_BOX = (0.22, 0.77, 0.32, 0.87)
FOOT_RIGHT_BOX = (0.66, 0.775, 0.75, 0.87)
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
    """白底 -> 透明：纯白/近白从边缘连通识别背景；底部（y>0.80）再用
    「低梯度（平滑）+ 近无色」吸掉贴地软阴影（阴影平滑、绒毛高梯度），
    避免把地面阴影烘进脚掌/身体图层。边缘/透明像素的 RGB 替换为最近实心像素色。"""
    src = np.asarray(im.convert("RGB"))
    rgb = src.astype(np.int16)
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    mn = rgb.min(axis=2)
    rb = r - b
    gb = g - b
    gray = cv2.cvtColor(src, cv2.COLOR_RGB2GRAY).astype(np.float32)
    gx = cv2.Sobel(gray, cv2.CV_32F, 1, 0, ksize=3)
    gy = cv2.Sobel(gray, cv2.CV_32F, 0, 1, ksize=3)
    grad = cv2.blur(np.sqrt(gx * gx + gy * gy), (5, 5))
    yy = np.mgrid[0:rgb.shape[0], 0:rgb.shape[1]][0]
    yn = (yy + 0.5) / rgb.shape[0]
    bg_cand = (mn > 226) & (rb < 12) & (gb < 12)
    bottom = yn > 0.80
    bg_cand |= bottom & (grad < 50) & (rb < 35) & (gb < 25)
    lab, _ = ndimage.label(bg_cand)
    border = set(np.unique(np.concatenate(
        [lab[0, :], lab[-1, :], lab[:, 0], lab[:, -1]])))
    border.discard(0)
    bg = np.isin(lab, list(border))
    fg = (~bg).astype(np.uint8) * 255
    # 去掉孤立小前景噪点
    lab2, _ = ndimage.label(fg > 0)
    sizes = ndimage.sum(np.ones_like(lab2), lab2, range(1, int(lab2.max()) + 1))
    keep = np.zeros_like(fg)
    for i, s in enumerate(sizes, start=1):
        if s > 60:
            keep[lab2 == i] = 255
    fg = keep
    # 底部剪影做小核闭运算，补掉软阴影与浅色爪缘交界处的锯齿缺口（不碰脚掌间隙）
    closed = cv2.morphologyEx(
        fg, cv2.MORPH_CLOSE,
        cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (15, 15)))
    fg = np.where(yn > 0.78, closed, fg)
    # 形态学腐蚀 2px 作 solid，再向内 5px 作 core：把内部绒毛色外扩到边缘一圈，
    # 避免深色背景/旋转后露出白边和浅色光晕
    kernel = np.ones((3, 3), np.uint8)
    solid = cv2.erode(fg, kernel, iterations=2) > 0
    core = cv2.erode(fg, kernel, iterations=5) > 0
    _, (iy, ix) = ndimage.distance_transform_edt(~core, return_indices=True)
    out_rgb = src.copy()
    need = ~core
    out_rgb[need] = src[iy[need], ix[need]]
    alpha = Image.fromarray(solid.astype(np.uint8) * 255, "L").filter(
        ImageFilter.GaussianBlur(1.0))
    out = Image.fromarray(out_rgb, "RGB").convert("RGBA")
    out.putalpha(alpha)
    return out


def blend_fill(base, base_alpha, work, weight, dy_px=0, dx_px=0, y_map=None):
    """按权重把 base 采样纹理混入 work；源落在透明处时回退到胸口中心绒毛。
    y_map 可把归一化 y 映射到源 y（用于把胸口绒毛铺到手臂下方）。"""
    yy, xx = np.mgrid[0:SIZE, 0:SIZE]
    if y_map is not None:
        sy = (np.clip(y_map((yy + 0.5) / SIZE), 0.0, 0.999) * SIZE).astype(np.int32)
    else:
        sy = np.clip(yy + int(round(dy_px)), 0, SIZE - 1)
    sx = np.clip(xx + int(round(dx_px)), 0, SIZE - 1)
    src_px = base[sy, sx].copy()
    bad = base_alpha[sy, sx] < 0.5
    if np.any(bad):
        src_px[bad] = base[int(0.53 * SIZE), int(0.49 * SIZE)]
    w = weight[..., None]
    return work * (1 - w) + src_px * w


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

    # 身体层补底：被头/臂/脚遮住的部位用绒毛纹理补全（尾巴在身体后面，无需覆盖身体原像素）
    body_rgb = rgb.copy()
    head_hidden = soft_bool(
        (body_region > 0.01) & (yn < HEAD_BOTTOM), 3.0)
    body_rgb = blend_fill(rgb, full_alpha, body_rgb, head_hidden,
                          dy_px=0.055 * SIZE)

    def chest_map(v):
        t = (np.clip(v, 0.635, 0.90) - 0.635) / (0.90 - 0.635)
        return 0.47 + t * (0.62 - 0.47)

    arm_fill = soft_bool(
        ((arm_l > 0.01) | (arm_r > 0.01)) & (body_region > 0.01), 4.0)
    body_rgb = blend_fill(rgb, full_alpha, body_rgb, arm_fill, y_map=chest_map)
    foot_l_fill = soft_bool(
        (foot_l > 0.01) & (body_region > 0.01), 3.0)
    body_rgb = blend_fill(rgb, full_alpha, body_rgb, foot_l_fill,
                          dy_px=-0.10 * SIZE, dx_px=0.04 * SIZE)
    foot_r_fill = soft_bool(
        (foot_r > 0.01) & (body_region > 0.01), 3.0)
    body_rgb = blend_fill(rgb, full_alpha, body_rgb, foot_r_fill,
                          dy_px=-0.10 * SIZE, dx_px=-0.04 * SIZE)
    belly_pad = soft(poly_mask(BELLY_PAD_POLY), 3.0)

    def belly_map(v):
        t = (np.clip(v, 0.80, 0.905) - 0.80) / (0.905 - 0.80)
        return 0.60 + t * (0.72 - 0.60)

    body_rgb = blend_fill(rgb, full_alpha, body_rgb, belly_pad, y_map=belly_map)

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
    save_layer("huihui_body.png", body_rgb,
               np.maximum(clipped(body_region), belly_pad))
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
