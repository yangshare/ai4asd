# 灰灰分层绑定动画 实现计划

> **面向 AI 代理的工作者：** 必需子技能：使用 superpowers:subagent-driven-development（推荐）或 superpowers:executing-plans 逐任务实现此计划。步骤使用复选框（`- [ ]`）语法来跟踪进度。

**目标：** 把灰灰 8 套动画从「独立 AI 序列帧换图」改为「一张定稿拆成 10 张图层 + Flutter 60fps 连续变换骨骼」，消除闪帧/抽搐/幻灯片感，同时保留呼吸、迈步、欢呼、挥手、拍手、吃东西、犯困、跳舞的动作语义与现有 `HuihuiPlayer` 对外接口。

**架构：** 素材侧用本机 LocModel 生成正面中性定稿并用 Python 切成对齐的 960×960 透明图层（头三表情、身体、双臂、双脚、尾巴、小勺），放进 `assets/games/common/huihui/rig/`；代码侧新增纯 Dart 的 `huihui_rig.dart`（零件/枢轴/片段姿态纯函数）与 `huihui_rig_view.dart`（`Transform` 叠层 + 程序特效 `CustomPainter`），`HuihuiPlayer` 保留构造签名改为驱动绑定视图；删除旧序列帧帧表与 60 张旧帧。

**技术栈：** Flutter 3.50 / Dart 3.14 / material_ui / flutter_riverpod / flutter_test；本地 Python 3.13 + Pillow + numpy；本机 LocModel（`http://127.0.0.1:8790`，A1111 风格 `/sdapi/v1/img2img`，模型 `flux-2-klein-4b`）

**规格：** `docs/superpowers/specs/2026-12-16-huihui-rig-animation-design.md`

---

## 文件结构

- `tools/huihui_rig/gen_base.py`：调用 LocModel 生成中性定稿与表情候选，输出到 `tools/huihui_rig/raw/`。
- `tools/huihui_rig/build_rig.py`：去白底、蒙版切图、补底、合成表情头、画小勺、输出 10 张图层到 `assets/games/common/huihui/rig/` 并生成预览到 `tools/huihui_rig/preview/`。
- `assets/games/common/huihui/rig/huihui_{tail,body,foot_left,foot_right,arm_left,arm_right,head_normal,head_happy,head_sleepy,spoon}.png`：10 张 960×960 透明图层。
- `lib/features/games/core/assets/huihui_rig.dart`：纯 Dart 数据模型、图层路径与枢轴、8 套动画姿态函数、特效枚举；无 Flutter widget 依赖。
- `lib/features/games/core/assets/huihui_rig_view.dart`：`HuihuiRigView`（按姿态叠放 `Transform` + `GameAssetImage`）与 `HuihuiRigEffectPainter` 程序粒子。
- `lib/features/games/core/assets/huihui_player.dart`：`HuihuiPlayer` 对外接口不变，内部改为驱动 `HuihuiRigView`。
- `lib/features/games/core/assets/game_asset_resolver.dart`：删除旧序列帧帧表/帧时长 API。
- `test/games/huihui_rig_test.dart`：新增（片段纯函数测试 + 视图/播放器 widget 测试）。
- 修改：`pubspec.yaml`、`test/games/game_asset_resolver_test.dart`、`test/games/g1_screen_test.dart`、`test/games/games_assets_test.dart`。
- 删除：`assets/games/common/huihui/huihui_{idle,walk,happy,encourage,clap,eat,sleepy,dance}/` 下 60 张旧帧与 `assets/games/common/huihui/huihui_model_sheet.png`。

---

### Task 1：生成中性定稿与 10 张分层绑定素材，替换旧序列帧

**文件：**
- 创建：`tools/huihui_rig/gen_base.py`、`tools/huihui_rig/build_rig.py`、`tools/huihui_rig/README.md`
- 创建：`assets/games/common/huihui/rig/huihui_tail.png`、`huihui_body.png`、`huihui_foot_left.png`、`huihui_foot_right.png`、`huihui_arm_left.png`、`huihui_arm_right.png`、`huihui_head_normal.png`、`huihui_head_happy.png`、`huihui_head_sleepy.png`、`huihui_spoon.png`
- 修改：`pubspec.yaml:79-87`、`test/games/games_assets_test.dart`
- 删除：`assets/games/common/huihui/huihui_{idle,walk,happy,encourage,clap,eat,sleepy,dance}/`、`assets/games/common/huihui/huihui_model_sheet.png`

- [ ] **步骤 1：编写 `tools/huihui_rig/gen_base.py`**

```python
# -*- coding: utf-8 -*-
"""用本机 LocModel（127.0.0.1:8790，A1111 风格 API）生成灰灰中性定稿与表情候选。
用法：
  python tools/huihui_rig/gen_base.py base 33 44
  python tools/huihui_rig/gen_base.py face happy 11
  python tools/huihui_rig/gen_base.py face sleepy 11
输出到 tools/huihui_rig/raw/。
"""
import base64, json, os, sys, time, urllib.request
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
RAW = os.path.join(HERE, "raw")
os.makedirs(RAW, exist_ok=True)
API = "http://127.0.0.1:8790/sdapi/v1/img2img"
IDLE_REF = os.path.join(
    ROOT, "docs", "游戏模块", "平板游戏素材包V1.0", "assets", "common", "huihui",
    "huihui_idle", "huihui_idle_0002.png")

BASE_PROMPT = (
    "cute fluffy cream-orange kitten mascot, full body standing facing forward, "
    "both front paws hanging straight down at its sides, arms straight down, "
    "tail curled up on the left side, big round dark eyes, gentle smile, "
    "soft 3D plush toy, pure white background, centered, no text")
BASE_NEG = (
    "text, letters, watermark, signature, cropped, side view, raised paw, paw on belly, "
    "bent arm, hand on chest, extra limbs, background scenery, shadow, multiple objects")
FACE_PROMPTS = {
    "happy": (
        "same cute fluffy cream-orange plush kitten, exact same pose and framing, "
        "eyes closed in happy smiling arcs, mouth wide open in a big joyful smile, "
        "soft 3D plush toy, pure white background, no text"),
    "sleepy": (
        "same cute fluffy cream-orange plush kitten, exact same pose and framing, "
        "eyes gently closed, sleepy relaxed face, small closed mouth, drowsy, "
        "soft 3D plush toy, pure white background, no text"),
}
FACE_NEG = (
    "text, letters, watermark, signature, cropped, raised paw, extra limbs, "
    "background scenery, shadow")


def to_white_b64(path, size=1024):
    im = Image.open(path).convert("RGBA")
    bg = Image.new("RGBA", im.size, (255, 255, 255, 255))
    bg.alpha_composite(im)
    bg = bg.convert("RGB").resize((size, size), Image.LANCZOS)
    tmp = os.path.join(RAW, "_init_white.png")
    bg.save(tmp)
    return base64.b64encode(open(tmp, "rb").read()).decode("ascii")


def call(init_path, prompt, neg, denoise, seed, out_path):
    init = to_white_b64(init_path)
    payload = {
        "init_images": [init], "prompt": prompt, "negative_prompt": neg,
        "width": 1024, "height": 1024, "steps": 8, "cfg_scale": 1.0,
        "denoising_strength": denoise, "batch_size": 1,
        "sampler_name": "euler", "scheduler": "flux", "seed": seed,
    }
    req = urllib.request.Request(
        API, data=json.dumps(payload).encode("utf-8"),
        headers={"Content-Type": "application/json"})
    t0 = time.time()
    with urllib.request.urlopen(req, timeout=600) as r:
        data = json.loads(r.read().decode("utf-8"))
    open(out_path, "wb").write(base64.b64decode(data["images"][0]))
    print("%.1fs -> %s" % (time.time() - t0, out_path))


def main():
    mode = sys.argv[1]
    if mode == "base":
        seeds = [int(s) for s in sys.argv[2:]] or [33]
        for seed in seeds:
            call(IDLE_REF, BASE_PROMPT, BASE_NEG, 0.9, seed,
                 os.path.join(RAW, "base_seed%d.png" % seed))
    elif mode == "face":
        kind = sys.argv[2]
        base = os.path.join(RAW, "base.png")
        seeds = [int(s) for s in sys.argv[3:]] or [11]
        for seed in seeds:
            call(base, FACE_PROMPTS[kind], FACE_NEG, 0.55, seed,
                 os.path.join(RAW, "face_%s_seed%d.png" % (kind, seed)))
    else:
        raise SystemExit("unknown mode: %s" % mode)


if __name__ == "__main__":
    main()
```

- [ ] **步骤 2：运行生成中性定稿候选并挑选**

运行：

```powershell
python tools/huihui_rig/gen_base.py base 33 44 55
```

逐张查看 `tools/huihui_rig/raw/base_seed33.png` / `base_seed44.png` / `base_seed55.png`：要求正面全身、双臂自然垂在身侧、尾巴在画面左侧、睁眼微笑、纯白背景、与现有灰灰同为奶橘毛绒猫（若 55 不理想可继续试 `66 77`）。把最满意的一张复制为 `tools/huihui_rig/raw/base.png`。记录所选 seed 到 `tools/huihui_rig/README.md`。

- [ ] **步骤 3：生成表情候选**

运行：

```powershell
python tools/huihui_rig/gen_base.py face happy 11 22
python tools/huihui_rig/gen_base.py face sleepy 11 22
```

查看候选：`face_happy_*` 应保持同一姿势与构图、眼睛变成弯弯闭眼笑、张嘴大笑；`face_sleepy_*` 应闭眼、表情困倦放松。各挑一张最贴合的复制为 `tools/huihui_rig/raw/face_happy.png`、`tools/huihui_rig/raw/face_sleepy.png`（若表情变化不明显，可把脚本中对应 `denoise` 从 0.55 调到 0.62 重试并把命令写入 README）。

- [ ] **步骤 4：编写 `tools/huihui_rig/build_rig.py`**

```python
# -*- coding: utf-8 -*-
"""把 tools/huihui_rig/raw/base.png（1024 白底中性定稿）切成 10 张 960×960 透明图层，
输出到 assets/games/common/huihui/rig/，并在 tools/huihui_rig/preview/ 生成预览。
可选 raw/face_happy.png、raw/face_sleepy.png：仅替换脸部椭圆区域合成表情头。
"""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
RAW = os.path.join(HERE, "raw")
OUT = os.path.join(ROOT, "assets", "games", "common", "huihui", "rig")
PREVIEW = os.path.join(HERE, "preview")
SIZE = 960

# ---- 归一化区域（对应 960 画布，基于正面中性定稿；换定稿时按预览微调）----
HEAD_BOTTOM = 0.48
ARM_LEFT_POLY = [(0.385, 0.485), (0.33, 0.51), (0.275, 0.55), (0.25, 0.62),
                 (0.245, 0.69), (0.265, 0.735), (0.31, 0.745), (0.345, 0.715),
                 (0.37, 0.64), (0.39, 0.56), (0.405, 0.50)]
ARM_RIGHT_POLY = [(0.62, 0.485), (0.675, 0.51), (0.735, 0.55), (0.765, 0.62),
                  (0.775, 0.69), (0.755, 0.735), (0.71, 0.745), (0.67, 0.715),
                  (0.645, 0.64), (0.625, 0.56), (0.605, 0.50)]
TAIL_POLY = [(0.34, 0.56), (0.22, 0.56), (0.16, 0.60), (0.14, 0.68),
             (0.16, 0.75), (0.21, 0.80), (0.30, 0.82), (0.36, 0.82),
             (0.36, 0.70), (0.34, 0.62)]
BODY_POLY = [(0.355, 0.465), (0.50, 0.46), (0.645, 0.465), (0.675, 0.55),
             (0.685, 0.70), (0.665, 0.82), (0.64, 0.88), (0.54, 0.88),
             (0.525, 0.84), (0.475, 0.84), (0.46, 0.88), (0.35, 0.88),
             (0.325, 0.82), (0.315, 0.70), (0.325, 0.55)]
NECK_STUB_POLY = [(0.40, 0.42), (0.60, 0.42), (0.64, 0.49), (0.36, 0.49)]
FOOT_LEFT_BOX = (0.30, 0.855, 0.50, 0.955)
FOOT_RIGHT_BOX = (0.545, 0.855, 0.735, 0.955)
FACE_CX, FACE_CY, FACE_RX, FACE_RY = 0.505, 0.335, 0.155, 0.12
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


def remove_white(im):
    """白底->透明：与素材包 postprocess_ai.py 相同的四角 floodfill + 羽化。"""
    rgb = im.convert("RGB")
    w, h = rgb.size
    seeds = [(0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1),
             (w // 2, 0), (w // 2, h - 1), (0, h // 2), (w - 1, h // 2)]
    for th in (50, 80, 110):
        work = rgb.copy()
        cnt = 0
        for s in seeds:
            px = work.getpixel(s)
            if px != MARK[:3] and sum(px) > 660:
                ImageDraw.floodfill(work, s, MARK[:3], thresh=th)
        mask = Image.new("L", work.size, 255)
        mpx = mask.load()
        wpx = work.load()
        for y in range(h):
            for x in range(w):
                if wpx[x, y] == MARK[:3]:
                    mpx[x, y] = 0
                    cnt += 1
        if cnt / (w * h) >= 0.12:
            break
    out = im.convert("RGBA")
    alpha = out.getchannel("A")
    alpha = Image.composite(alpha, Image.new("L", work.size, 0), mask)
    out.putalpha(alpha.filter(ImageFilter.GaussianBlur(1.2)))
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
    full = remove_white(base)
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
                         (body_region > 0.01) & (yn < 0.495), 0.09, 0.0)
    body_rgb = fill_from(rgb, body_rgb,
                         (arm_l > 0.05) & (body_region > 0.01), 0.0, 0.09)
    body_rgb = fill_from(rgb, body_rgb,
                         (arm_r > 0.05) & (body_region > 0.01), 0.0, -0.09)
    body_rgb = fill_from(rgb, body_rgb,
                         (tail > 0.05) & (body_region > 0.01), 0.0, 0.07)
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

    def build_face(candidate, out_name):
        path = os.path.join(RAW, candidate)
        if not os.path.exists(path):
            head_normal.save(os.path.join(OUT, out_name))
            print("WARN: 缺少 %s，%s 暂用正常表情" % (candidate, out_name))
            return
        cand = Image.open(path).convert("RGB").resize((SIZE, SIZE), Image.LANCZOS)
        face_m = soft_bool(
            ((xn - FACE_CX) / FACE_RX) ** 2 + ((yn - FACE_CY) / FACE_RY) ** 2 <= 1.0,
            5.0)
        br = np.asarray(head_normal.convert("RGB")).astype(np.float32)
        cr = np.asarray(cand).astype(np.float32)
        out_rgb = br * (1 - face_m[..., None]) + cr * face_m[..., None]
        out = Image.fromarray(
            np.clip(out_rgb, 0, 255).astype(np.uint8), "RGB").convert("RGBA")
        out.putalpha(head_normal.getchannel("A"))
        out.save(os.path.join(OUT, out_name))

    build_face("face_happy.png", "huihui_head_happy.png")
    build_face("face_sleepy.png", "huihui_head_sleepy.png")

    # 小勺（eat 动画时由 armRight 带动）
    spoon = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    d = ImageDraw.Draw(spoon)
    grip = (int(0.72 * SIZE), int(0.70 * SIZE))
    bowl = (int(0.58 * SIZE), int(0.735 * SIZE))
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
```

- [ ] **步骤 5：运行切图并检查预览**

运行：

```powershell
python tools/huihui_rig/build_rig.py
```

打开 `tools/huihui_rig/preview/layers_contact.png`、`stacked_warm.png`、`stacked_dark.png` 检查：
- 叠回图与定稿外观一致，没有透明洞或白边；黑底图上各层边缘无残留白底或地板阴影；
- 头、双臂、尾巴、双脚各自完整、边缘连续；`head_happy.png` / `head_sleepy.png` 轮廓与 `head_normal.png` 完全一致且眼睛/嘴表情正确、没有错位或重影；
- 如某层区域切入过多/过少或补底露出白块，调整脚本顶部归一化区域/`fill_from` 偏移后重跑，直到预览通过。

- [ ] **步骤 6：删除旧序列帧并从 pubspec 切换资源目录**

运行：

```powershell
Remove-Item -Recurse -Force assets/games/common/huihui/huihui_idle, assets/games/common/huihui/huihui_walk, assets/games/common/huihui/huihui_happy, assets/games/common/huihui/huihui_encourage, assets/games/common/huihui/huihui_clap, assets/games/common/huihui/huihui_eat, assets/games/common/huihui/huihui_sleepy, assets/games/common/huihui/huihui_dance
Remove-Item -Force assets/games/common/huihui/huihui_model_sheet.png
```

在 `pubspec.yaml` 的 assets 区块，把以下 9 行（`assets/games/common/huihui/` 及其 8 个帧子目录）替换为一行 `- assets/games/common/huihui/rig/`：

```yaml
    - assets/games/common/huihui/rig/
```

- [ ] **步骤 7：更新资源测试 `test/games/games_assets_test.dart`**

把 `assets/games 共 205 个文件且未复制 _tools` 测试中的数字改为 `154`：

```dart
  test('assets/games 共 154 个文件且未复制 _tools', () {
    final root = Directory('assets/games');
    expect(root.existsSync(), isTrue);
    final files = root
        .listSync(recursive: true)
        .whereType<File>()
        .toList();
    expect(files.length, 154);
    for (final file in files) {
      expect(file.path.contains('_tools'), isFalse, reason: file.path);
    }
  });
```

把 `灰灰 8 套序列帧帧数与路径齐全` 整个测试替换为：

```dart
  test('灰灰绑定图层齐全且旧序列帧已移除', () {
    const rigDir = 'assets/games/common/huihui/rig';
    for (final name in [
      'huihui_tail.png',
      'huihui_body.png',
      'huihui_foot_left.png',
      'huihui_foot_right.png',
      'huihui_arm_left.png',
      'huihui_arm_right.png',
      'huihui_head_normal.png',
      'huihui_head_happy.png',
      'huihui_head_sleepy.png',
      'huihui_spoon.png',
    ]) {
      expect(File('$rigDir/$name').existsSync(), isTrue, reason: name);
    }
    expect(File('assets/games/common/huihui/huihui_model_sheet.png').existsSync(),
        isFalse);
    expect(Directory('assets/games/common/huihui/huihui_idle').existsSync(), isFalse);
  });
```

- [ ] **步骤 8：运行资源测试**

运行：

```powershell
$env:Path = "E:\flutter\bin;$env:Path"; flutter test test/games/games_assets_test.dart
```

预期：PASS（全部测试通过）。

- [ ] **步骤 9：创建 `tools/huihui_rig/README.md` 并 Commit**

README 写明：所选 base seed、表情 seed 与 denoise 值；生成命令 `python tools/huihui_rig/gen_base.py ...` 与切图命令 `python tools/huihui_rig/build_rig.py`；区域坐标调整说明。

```powershell
git add tools/huihui_rig assets/games/common/huihui pubspec.yaml test/games/games_assets_test.dart
git commit -m "feat(games): 生成灰灰分层绑定素材并移除旧序列帧" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 2：绑定数据模型、枢轴与 8 套动画姿态（纯 Dart）

**文件：**
- 创建：`lib/features/games/core/assets/huihui_rig.dart`
- 创建/修改：`test/games/huihui_rig_test.dart`（本任务先写纯函数测试）

- [ ] **步骤 1：编写失败的纯函数测试 `test/games/huihui_rig_test.dart`**

```dart
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/features/games/core/assets/huihui_rig.dart';

const _ids = [
  'idle',
  'walk',
  'happy',
  'encourage',
  'clap',
  'eat',
  'sleepy',
  'dance',
];

void _expectPoseClose(HuihuiPartPose a, HuihuiPartPose b,
    {double eps = 1e-6}) {
  expect(a.dx, closeTo(b.dx, eps));
  expect(a.dy, closeTo(b.dy, eps));
  expect(a.rotation, closeTo(b.rotation, eps));
  expect(a.scaleX, closeTo(b.scaleX, eps));
  expect(a.scaleY, closeTo(b.scaleY, eps));
  expect(a.opacity, closeTo(b.opacity, eps));
}

void _expectFinite(HuihuiPartPose p, String label) {
  for (final v in [p.dx, p.dy, p.rotation, p.scaleX, p.scaleY, p.opacity]) {
    expect(v.isFinite, isTrue, reason: '$label 出现非有限值');
  }
}

void _expectSmooth(String label, HuihuiPartPose a, HuihuiPartPose b) {
  expect((b.dx - a.dx).abs(), lessThan(0.02), reason: '$label dx 单帧突跳');
  expect((b.dy - a.dy).abs(), lessThan(0.02), reason: '$label dy 单帧突跳');
  expect((b.rotation - a.rotation).abs(), lessThan(0.3),
      reason: '$label rotation 单帧突跳');
  expect((b.scaleX - a.scaleX).abs(), lessThan(0.03),
      reason: '$label scaleX 单帧突跳');
  expect((b.scaleY - a.scaleY).abs(), lessThan(0.03),
      reason: '$label scaleY 单帧突跳');
  expect((b.opacity - a.opacity).abs(), lessThan(0.05),
      reason: '$label opacity 单帧突跳');
}

void main() {
  test('片段解析：8 套动画、循环标记与时长', () {
    for (final id in _ids) {
      final clip = huihuiClipFor(id);
      expect(clip, isNotNull, reason: id);
      expect(clip!.id, id);
      expect(clip.duration, greaterThan(Duration.zero), reason: id);
      expect(huihuiClipFor('huihui_$id')!.id, id);
      expect(clip.poseAt(Duration.zero).face, clip.face, reason: id);
    }
    expect(huihuiClipFor('idle')!.loop, isTrue);
    expect(huihuiClipFor('dance')!.loop, isTrue);
    for (final id in ['walk', 'happy', 'encourage', 'clap', 'eat', 'sleepy']) {
      expect(huihuiClipFor(id)!.loop, isFalse, reason: id);
    }
    expect(huihuiClipFor('unknown'), isNull);
    expect(normalizeHuihuiAnimId(' huihui_dance '), 'dance');
    expect(normalizeHuihuiAnimId('walk'), 'walk');
  });

  test('循环片段首尾姿态一致', () {
    for (final id in ['idle', 'dance']) {
      final clip = huihuiClipFor(id)!;
      final a = clip.poseAt(Duration.zero);
      final b = clip.poseAt(clip.duration);
      expect(a.face, b.face, reason: id);
      _expectPoseClose(a.root, b.root);
      for (final part in HuihuiPart.values) {
        _expectPoseClose(a.part(part), b.part(part));
      }
    }
  });

  test('所有片段姿态有限且无单帧突跳', () {
    for (final id in _ids) {
      final clip = huihuiClipFor(id)!;
      final total = clip.duration.inMicroseconds;
      var prev = clip.poseAt(Duration.zero);
      _expectFinite(prev.root, '$id root');
      for (final p in HuihuiPart.values) {
        _expectFinite(prev.part(p), '$id ${p.name}');
      }
      for (var us = 16667; us <= total; us += 16667) {
        final cur = clip.poseAt(Duration(microseconds: math.min(us, total)));
        _expectFinite(cur.root, '$id root');
        _expectSmooth('$id root', prev.root, cur.root);
        for (final part in HuihuiPart.values) {
          _expectFinite(cur.part(part), '$id ${part.name}');
          _expectSmooth('$id ${part.name}', prev.part(part), cur.part(part));
        }
        prev = cur;
      }
    }
  });

  test('动作语义：idle 呼吸、表情 normal、小勺隐藏', () {
    final clip = huihuiClipFor('idle')!;
    final start = clip.poseAt(Duration.zero);
    final mid = clip.poseAt(const Duration(milliseconds: 800));
    expect(start.face, HuihuiFace.normal);
    expect(start.part(HuihuiPart.body).scaleY, closeTo(1, 1e-6));
    expect(start.part(HuihuiPart.spoon).opacity, 0);
    expect(mid.part(HuihuiPart.body).scaleY, lessThan(0.995));
    expect(mid.part(HuihuiPart.head).rotation.abs(), greaterThan(0.01));
    expect(mid.part(HuihuiPart.spoon).opacity, 0);
  });

  test('动作语义：walk 左右脚交替抬起、结束回到中性', () {
    final clip = huihuiClipFor('walk')!;
    final leftStep = clip.poseAt(const Duration(milliseconds: 300));
    final rightStep = clip.poseAt(const Duration(milliseconds: 900));
    expect(leftStep.part(HuihuiPart.footLeft).dy, lessThan(-0.01));
    expect(leftStep.part(HuihuiPart.footRight).dy, closeTo(0, 1e-9));
    expect(rightStep.part(HuihuiPart.footRight).dy, lessThan(-0.01));
    expect(rightStep.part(HuihuiPart.footLeft).dy, closeTo(0, 1e-9));
    final end = clip.poseAt(clip.duration);
    _expectPoseClose(end.root, HuihuiPartPose.identity);
    for (final part in HuihuiPart.values) {
      if (part == HuihuiPart.spoon) {
        expect(end.part(part).opacity, 0);
      } else {
        _expectPoseClose(end.part(part), HuihuiPartPose.identity);
      }
    }
  });

  test('动作语义：happy 跳起举臂、表情 happy', () {
    final clip = huihuiClipFor('happy')!;
    final mid = clip.poseAt(const Duration(milliseconds: 500));
    expect(mid.face, HuihuiFace.happy);
    expect(mid.root.dy, lessThan(-0.01));
    expect(mid.part(HuihuiPart.armLeft).rotation, greaterThan(0.5));
    expect(mid.part(HuihuiPart.armRight).rotation, lessThan(-0.5));
    final end = clip.poseAt(clip.duration);
    expect(end.root.dy, closeTo(0, 1e-6));
    expect(end.part(HuihuiPart.armLeft).rotation, greaterThan(1.5));
    expect(end.part(HuihuiPart.armRight).rotation, lessThan(-1.5));
  });

  test('动作语义：encourage 歪头挥臂', () {
    final clip = huihuiClipFor('encourage')!;
    final samples = [
      for (var ms = 200; ms <= 900; ms += 50)
        clip.poseAt(Duration(milliseconds: ms))
            .part(HuihuiPart.armRight)
            .rotation
    ];
    expect(samples.reduce(math.max) - samples.reduce(math.min),
        greaterThan(0.4));
    final mid = clip.poseAt(const Duration(milliseconds: 600));
    expect(mid.face, HuihuiFace.normal);
    expect(mid.part(HuihuiPart.head).rotation, greaterThan(0.05));
    expect(mid.part(HuihuiPart.armRight).rotation, lessThan(-0.5));
    final end = clip.poseAt(clip.duration);
    expect(end.part(HuihuiPart.head).rotation, closeTo(0, 1e-6));
    expect(end.part(HuihuiPart.armRight).rotation, closeTo(0, 1e-6));
  });

  test('动作语义：clap 三次合掌、表情 happy', () {
    final clip = huihuiClipFor('clap')!;
    final peaks = <double>[];
    for (var ms = 0; ms <= clip.duration.inMilliseconds; ms += 5) {
      peaks.add(clip.poseAt(Duration(milliseconds: ms))
          .part(HuihuiPart.armLeft)
          .rotation
          .abs());
    }
    var count = 0;
    for (var i = 1; i < peaks.length - 1; i++) {
      if (peaks[i] > peaks[i - 1] &&
          peaks[i] >= peaks[i + 1] &&
          peaks[i] > 0.8) {
        count++;
      }
    }
    expect(count, 3);
    final meet = clip.poseAt(const Duration(milliseconds: 550));
    expect(meet.face, HuihuiFace.happy);
    expect(meet.part(HuihuiPart.armLeft).rotation, lessThan(-0.5));
    expect(meet.part(HuihuiPart.armRight).rotation, greaterThan(0.5));
  });

  test('动作语义：eat 举勺咀嚼、小勺仅 eat 可见、表情 happy', () {
    final clip = huihuiClipFor('eat')!;
    final mid = clip.poseAt(const Duration(milliseconds: 1000));
    expect(mid.face, HuihuiFace.happy);
    expect(mid.part(HuihuiPart.armRight).rotation, greaterThan(1.0));
    expect(mid.part(HuihuiPart.spoon).opacity, greaterThan(0));
    final end = clip.poseAt(clip.duration);
    expect(end.part(HuihuiPart.armRight).rotation, closeTo(0, 1e-6));
    expect(end.part(HuihuiPart.spoon).opacity, greaterThan(0));
    for (final id in ['idle', 'walk', 'happy', 'encourage', 'clap', 'sleepy', 'dance']) {
      expect(huihuiClipFor(id)!.poseAt(const Duration(milliseconds: 300))
          .part(HuihuiPart.spoon).opacity, 0, reason: id);
    }
  });

  test('动作语义：sleepy 低头闭眼、身体下沉、尾巴下垂', () {
    final clip = huihuiClipFor('sleepy')!;
    final done = clip.poseAt(clip.duration);
    expect(done.face, HuihuiFace.sleepy);
    expect(done.part(HuihuiPart.head).dy, greaterThan(0.01));
    expect(done.part(HuihuiPart.head).rotation, greaterThan(0.05));
    expect(done.part(HuihuiPart.body).scaleY, lessThan(0.97));
    expect(done.part(HuihuiPart.tail).rotation, lessThan(-0.05));
    expect(done.part(HuihuiPart.spoon).opacity, 0);
  });

  test('动作语义：dance 双臂交替、表情 happy', () {
    final clip = huihuiClipFor('dance')!;
    final q1 = clip.poseAt(const Duration(milliseconds: 300));
    final q3 = clip.poseAt(const Duration(milliseconds: 900));
    expect(q1.face, HuihuiFace.happy);
    expect(q1.part(HuihuiPart.armLeft).rotation.abs(),
        greaterThan(q1.part(HuihuiPart.armRight).rotation.abs()));
    expect(q3.part(HuihuiPart.armRight).rotation.abs(),
        greaterThan(q3.part(HuihuiPart.armLeft).rotation.abs()));
    expect(q1.part(HuihuiPart.armLeft).rotation, greaterThan(0.5));
    expect(q3.part(HuihuiPart.armRight).rotation, lessThan(-0.5));
  });
}
```

- [ ] **步骤 2：运行测试验证失败**

运行：

```powershell
$env:Path = "E:\flutter\bin;$env:Path"; flutter test test/games/huihui_rig_test.dart
```

预期：FAIL（编译错误：`huihui_rig.dart` 不存在）。

- [ ] **步骤 3：创建 `lib/features/games/core/assets/huihui_rig.dart`**

```dart
import 'dart:math' as math;

/// 灰灰绑定的零件；left/right 均为画面方向。
enum HuihuiPart { tail, body, footLeft, footRight, armLeft, armRight, head, spoon }

/// 头部表情图层。
enum HuihuiFace { normal, happy, sleepy }

/// 程序特效种类（由 HuihuiRigEffectPainter 绘制）。
enum HuihuiEffectKind { stars, sparkles, flash, hearts, zzz, notes }

/// 960×960 画布归一化坐标（0..1）。
class HuihuiPoint {
  const HuihuiPoint(this.x, this.y);

  final double x;
  final double y;
}

/// 单个零件绕枢轴的姿态；dx/dy 为相对画布 size 的归一化偏移。
class HuihuiPartPose {
  const HuihuiPartPose({
    this.dx = 0,
    this.dy = 0,
    this.rotation = 0,
    this.scaleX = 1,
    this.scaleY = 1,
    this.opacity = 1,
  });

  final double dx;
  final double dy;
  final double rotation;
  final double scaleX;
  final double scaleY;
  final double opacity;

  static const HuihuiPartPose identity = HuihuiPartPose();
  static const HuihuiPartPose hidden = HuihuiPartPose(opacity: 0);
}

/// 某一时刻的整体绑定姿态。
class HuihuiRigPose {
  const HuihuiRigPose({
    this.root = HuihuiPartPose.identity,
    required this.parts,
    required this.face,
  });

  final HuihuiPartPose root;
  final Map<HuihuiPart, HuihuiPartPose> parts;
  final HuihuiFace face;

  HuihuiPartPose part(HuihuiPart part) =>
      parts[part] ?? HuihuiPartPose.identity;
}

/// rig 图层路径与按零件/表情取路径。
abstract final class HuihuiRigAssets {
  static const String dir = 'assets/games/common/huihui/rig';
  static const String tail = '$dir/huihui_tail.png';
  static const String body = '$dir/huihui_body.png';
  static const String footLeft = '$dir/huihui_foot_left.png';
  static const String footRight = '$dir/huihui_foot_right.png';
  static const String armLeft = '$dir/huihui_arm_left.png';
  static const String armRight = '$dir/huihui_arm_right.png';
  static const String headNormal = '$dir/huihui_head_normal.png';
  static const String headHappy = '$dir/huihui_head_happy.png';
  static const String headSleepy = '$dir/huihui_head_sleepy.png';
  static const String spoon = '$dir/huihui_spoon.png';

  static const List<String> allRefs = [
    tail,
    body,
    footLeft,
    footRight,
    armLeft,
    armRight,
    headNormal,
    headHappy,
    headSleepy,
    spoon,
  ];

  static String refFor(HuihuiPart part, HuihuiFace face) => switch (part) {
        HuihuiPart.tail => tail,
        HuihuiPart.body => body,
        HuihuiPart.footLeft => footLeft,
        HuihuiPart.footRight => footRight,
        HuihuiPart.armLeft => armLeft,
        HuihuiPart.armRight => armRight,
        HuihuiPart.head => switch (face) {
            HuihuiFace.normal => headNormal,
            HuihuiFace.happy => headHappy,
            HuihuiFace.sleepy => headSleepy,
          },
        HuihuiPart.spoon => spoon,
      };
}

/// 各零件/整体的旋转枢轴（960 画布归一化坐标）。
abstract final class HuihuiRigPivots {
  static const HuihuiPoint root = HuihuiPoint(0.50, 0.94);
  static const HuihuiPoint tail = HuihuiPoint(0.35, 0.76);
  static const HuihuiPoint body = HuihuiPoint(0.50, 0.94);
  static const HuihuiPoint footLeft = HuihuiPoint(0.40, 0.875);
  static const HuihuiPoint footRight = HuihuiPoint(0.635, 0.875);
  static const HuihuiPoint armLeft = HuihuiPoint(0.365, 0.51);
  static const HuihuiPoint armRight = HuihuiPoint(0.635, 0.51);
  static const HuihuiPoint head = HuihuiPoint(0.50, 0.47);
  static const HuihuiPoint spoon = HuihuiPoint(0.72, 0.70);

  static HuihuiPoint of(HuihuiPart part) => switch (part) {
        HuihuiPart.tail => tail,
        HuihuiPart.body => body,
        HuihuiPart.footLeft => footLeft,
        HuihuiPart.footRight => footRight,
        HuihuiPart.armLeft => armLeft,
        HuihuiPart.armRight => armRight,
        HuihuiPart.head => head,
        HuihuiPart.spoon => spoon,
      };

  /// 只有小勺挂在右手臂上，其余零件直接挂在 root 下。
  static HuihuiPart? parentOf(HuihuiPart part) =>
      part == HuihuiPart.spoon ? HuihuiPart.armRight : null;
}

/// 一套灰灰动画片段：元数据 + 按时间求姿态的纯函数。
class HuihuiClip {
  const HuihuiClip({
    required this.id,
    required this.duration,
    required this.loop,
    required this.face,
    required this.effects,
    required this.poseAtSeconds,
  });

  final String id;
  final Duration duration;
  final bool loop;
  final HuihuiFace face;
  final List<HuihuiEffectKind> effects;
  final HuihuiRigPose Function(double seconds) poseAtSeconds;

  HuihuiRigPose poseAt(Duration elapsed) =>
      poseAtSeconds(elapsed.inMicroseconds / Duration.microsecondsPerSecond);
}

String normalizeHuihuiAnimId(String animId) {
  final id = animId.trim();
  return id.startsWith('huihui_') ? id.substring(7) : id;
}

HuihuiClip? huihuiClipFor(String animId) =>
    _huihuiClips[normalizeHuihuiAnimId(animId)];

const double _deg = math.pi / 180;
const double _twoPi = math.pi * 2;

double _clamp01(double v) => v.clamp(0.0, 1.0).toDouble();

double _easeInOut(double t) {
  final x = _clamp01(t);
  return x * x * (3 - 2 * x);
}

HuihuiRigPose _rigPose({
  HuihuiPartPose root = HuihuiPartPose.identity,
  HuihuiPartPose tail = HuihuiPartPose.identity,
  HuihuiPartPose body = HuihuiPartPose.identity,
  HuihuiPartPose footLeft = HuihuiPartPose.identity,
  HuihuiPartPose footRight = HuihuiPartPose.identity,
  HuihuiPartPose armLeft = HuihuiPartPose.identity,
  HuihuiPartPose armRight = HuihuiPartPose.identity,
  HuihuiPartPose head = HuihuiPartPose.identity,
  HuihuiPartPose spoon = HuihuiPartPose.hidden,
  required HuihuiFace face,
}) =>
    HuihuiRigPose(
      root: root,
      face: face,
      parts: {
        HuihuiPart.tail: tail,
        HuihuiPart.body: body,
        HuihuiPart.footLeft: footLeft,
        HuihuiPart.footRight: footRight,
        HuihuiPart.armLeft: armLeft,
        HuihuiPart.armRight: armRight,
        HuihuiPart.head: head,
        HuihuiPart.spoon: spoon,
      },
    );

HuihuiRigPose _idlePose(double seconds) {
  const d = 3.2;
  final u = _clamp01(seconds / d);
  final ph = _twoPi * u;
  final breath = (1 - math.cos(ph)) / 2;
  final sway = math.sin(ph);
  return _rigPose(
    face: HuihuiFace.normal,
    body: HuihuiPartPose(scaleX: 1 + 0.012 * breath, scaleY: 1 - 0.025 * breath),
    head: HuihuiPartPose(dy: 0.008 * breath, rotation: 1.5 * _deg * sway),
    tail: HuihuiPartPose(rotation: 7 * _deg * sway),
    armLeft: HuihuiPartPose(rotation: 2 * _deg * math.sin(ph + 0.5)),
    armRight: HuihuiPartPose(rotation: -2 * _deg * math.sin(ph + 0.5)),
  );
}

HuihuiRigPose _walkPose(double seconds) {
  const d = 1.2;
  final u = _clamp01(seconds / d);
  final ph = _twoPi * u;
  final s = math.sin(ph);
  final liftLeft = math.max(0.0, s);
  final liftRight = math.max(0.0, -s);
  return _rigPose(
    face: HuihuiFace.normal,
    root: HuihuiPartPose(dy: -0.02 * s * s),
    body: HuihuiPartPose(rotation: 3 * _deg * s),
    footLeft: HuihuiPartPose(dy: -0.03 * liftLeft, rotation: 10 * _deg * liftLeft),
    footRight: HuihuiPartPose(dy: -0.03 * liftRight, rotation: -10 * _deg * liftRight),
    armLeft: HuihuiPartPose(rotation: 12 * _deg * s),
    armRight: HuihuiPartPose(rotation: -12 * _deg * s),
    tail: HuihuiPartPose(rotation: 10 * _deg * s),
    head: HuihuiPartPose(rotation: 2 * _deg * s),
  );
}

HuihuiRigPose _happyPose(double seconds) {
  const d = 1.0;
  final t = seconds.clamp(0.0, d).toDouble();
  final anticip = math.sin(math.pi * _clamp01(t / 0.3));
  final j = _clamp01((t - 0.25) / 0.4);
  final jump = math.sin(math.pi * j);
  final raise = _easeInOut(_clamp01((t - 0.25) / 0.4));
  final armRot = 140 * _deg * raise;
  return _rigPose(
    face: HuihuiFace.happy,
    root: HuihuiPartPose(dy: -0.07 * jump),
    body: HuihuiPartPose(
      scaleX: 1 + 0.025 * anticip,
      scaleY: 1 - 0.05 * anticip,
    ),
    armLeft: HuihuiPartPose(rotation: armRot),
    armRight: HuihuiPartPose(rotation: -armRot),
    head: HuihuiPartPose(rotation: 4 * _deg * math.sin(_twoPi * j)),
    tail: HuihuiPartPose(rotation: 10 * _deg * jump),
  );
}

HuihuiRigPose _encouragePose(double seconds) {
  const d = 1.2;
  final t = seconds.clamp(0.0, d).toDouble();
  final u = t / d;
  final env = _easeInOut(_clamp01(t / 0.25)) *
      (1 - _easeInOut(_clamp01((t - 0.95) / 0.25)));
  final wave = math.sin(_twoPi * 2 * u);
  return _rigPose(
    face: HuihuiFace.normal,
    body: HuihuiPartPose(rotation: 2 * _deg * wave * env),
    armLeft: HuihuiPartPose(rotation: 3 * _deg * wave * env),
    armRight: HuihuiPartPose(rotation: -(110 + 20 * wave) * _deg * env),
    head: HuihuiPartPose(rotation: 7 * _deg * env),
    tail: HuihuiPartPose(rotation: 8 * _deg * wave * env),
  );
}

HuihuiRigPose _clapPose(double seconds) {
  const d = 1.1;
  final t = seconds.clamp(0.0, d).toDouble();
  final u = t / d;
  final meet = (1 - math.cos(_twoPi * 3 * u)) / 2;
  final armRot = 78 * _deg * meet;
  return _rigPose(
    face: HuihuiFace.happy,
    root: HuihuiPartPose(dy: 0.008 * meet),
    body: HuihuiPartPose(scaleY: 1 - 0.012 * meet),
    armLeft: HuihuiPartPose(rotation: -armRot),
    armRight: HuihuiPartPose(rotation: armRot),
    head: HuihuiPartPose(rotation: -2 * _deg * meet),
    tail: HuihuiPartPose(rotation: 4 * _deg * meet),
  );
}

HuihuiRigPose _eatPose(double seconds) {
  const d = 2.0;
  final t = seconds.clamp(0.0, d).toDouble();
  final raise = _easeInOut(_clamp01(t / 0.6)) *
      (1 - _easeInOut(_clamp01((t - 1.7) / 0.3)));
  final chewU = _clamp01((t - 0.6) / 1.1);
  final chew = (t >= 0.6 && t <= 1.7)
      ? math.sin(_twoPi * 2 * chewU) * math.sin(math.pi * chewU)
      : 0.0;
  return _rigPose(
    face: HuihuiFace.happy,
    body: HuihuiPartPose(scaleY: 1 - 0.01 * raise),
    armLeft: HuihuiPartPose(rotation: -8 * _deg * raise),
    armRight: HuihuiPartPose(rotation: (104 * raise + 4 * chew) * _deg),
    head: HuihuiPartPose(
      dy: 0.010 * raise + 0.008 * chew,
      rotation: 4 * _deg * raise + 2 * _deg * chew,
    ),
    tail: HuihuiPartPose(rotation: 5 * _deg * raise),
    spoon: const HuihuiPartPose(),
  );
}

HuihuiRigPose _sleepyPose(double seconds) {
  const d = 2.4;
  final t = seconds.clamp(0.0, d).toDouble();
  final settle = _easeInOut(_clamp01(t / 1.2));
  final breathU = _clamp01((t - 1.2) / 1.2);
  final breath =
      t > 1.2 ? (1 - math.cos(_twoPi * breathU)) / 2 : 0.0;
  return _rigPose(
    face: HuihuiFace.sleepy,
    root: HuihuiPartPose(dy: 0.010 * settle),
    body: HuihuiPartPose(
        scaleY: 1 - 0.05 * settle + 0.006 * breath * settle),
    head: HuihuiPartPose(
      dy: 0.028 * settle + 0.003 * breath * settle,
      rotation: 7 * _deg * settle,
    ),
    armLeft: HuihuiPartPose(rotation: 3 * _deg * settle),
    armRight: HuihuiPartPose(rotation: -3 * _deg * settle),
    tail: HuihuiPartPose(rotation: -12 * _deg * settle),
  );
}

HuihuiRigPose _dancePose(double seconds) {
  const d = 1.2;
  final t = seconds.clamp(0.0, d).toDouble();
  final ph = _twoPi * (t / d);
  final s = math.sin(ph);
  final bounce = (1 - math.cos(2 * ph)) / 2;
  final liftLeft = math.max(0.0, s);
  final liftRight = math.max(0.0, -s);
  return _rigPose(
    face: HuihuiFace.happy,
    root: HuihuiPartPose(
      dx: 0.045 * s,
      dy: -0.025 * bounce,
      rotation: 5 * _deg * s,
    ),
    body: HuihuiPartPose(scaleY: 1 - 0.012 * bounce),
    armLeft: HuihuiPartPose(rotation: (77.5 + 57.5 * s) * _deg),
    armRight: HuihuiPartPose(rotation: -(77.5 - 57.5 * s) * _deg),
    footLeft: HuihuiPartPose(
      dy: -0.02 * liftLeft,
      rotation: 6 * _deg * liftLeft,
    ),
    footRight: HuihuiPartPose(
      dy: -0.02 * liftRight,
      rotation: -6 * _deg * liftRight,
    ),
    head: HuihuiPartPose(rotation: -5 * _deg * s),
    tail: HuihuiPartPose(rotation: 12 * _deg * s),
  );
}

final Map<String, HuihuiClip> _huihuiClips = {
  'idle': HuihuiClip(
    id: 'idle',
    duration: const Duration(milliseconds: 3200),
    loop: true,
    face: HuihuiFace.normal,
    effects: const [],
    poseAtSeconds: _idlePose,
  ),
  'walk': HuihuiClip(
    id: 'walk',
    duration: const Duration(milliseconds: 1200),
    loop: false,
    face: HuihuiFace.normal,
    effects: const [],
    poseAtSeconds: _walkPose,
  ),
  'happy': HuihuiClip(
    id: 'happy',
    duration: const Duration(milliseconds: 1000),
    loop: false,
    face: HuihuiFace.happy,
    effects: const [HuihuiEffectKind.stars],
    poseAtSeconds: _happyPose,
  ),
  'encourage': HuihuiClip(
    id: 'encourage',
    duration: const Duration(milliseconds: 1200),
    loop: false,
    face: HuihuiFace.normal,
    effects: const [HuihuiEffectKind.sparkles],
    poseAtSeconds: _encouragePose,
  ),
  'clap': HuihuiClip(
    id: 'clap',
    duration: const Duration(milliseconds: 1100),
    loop: false,
    face: HuihuiFace.happy,
    effects: const [HuihuiEffectKind.flash],
    poseAtSeconds: _clapPose,
  ),
  'eat': HuihuiClip(
    id: 'eat',
    duration: const Duration(milliseconds: 2000),
    loop: false,
    face: HuihuiFace.happy,
    effects: const [HuihuiEffectKind.hearts],
    poseAtSeconds: _eatPose,
  ),
  'sleepy': HuihuiClip(
    id: 'sleepy',
    duration: const Duration(milliseconds: 2400),
    loop: false,
    face: HuihuiFace.sleepy,
    effects: const [HuihuiEffectKind.zzz],
    poseAtSeconds: _sleepyPose,
  ),
  'dance': HuihuiClip(
    id: 'dance',
    duration: const Duration(milliseconds: 1200),
    loop: true,
    face: HuihuiFace.happy,
    effects: const [HuihuiEffectKind.notes],
    poseAtSeconds: _dancePose,
  ),
};
```

- [ ] **步骤 4：运行测试验证通过**

运行：

```powershell
$env:Path = "E:\flutter\bin;$env:Path"; flutter test test/games/huihui_rig_test.dart
```

预期：PASS（本文件全部纯函数测试通过）。

- [ ] **步骤 5：Commit**

```powershell
git add lib/features/games/core/assets/huihui_rig.dart test/games/huihui_rig_test.dart
git commit -m "feat(games): 灰灰绑定姿态模型与 8 套动作片段" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 3：绑定视图与程序特效渲染

**文件：**
- 创建：`lib/features/games/core/assets/huihui_rig_view.dart`
- 修改：`test/games/huihui_rig_test.dart`（追加视图 widget 测试与 helper）

- [ ] **步骤 1：在 `test/games/huihui_rig_test.dart` 顶部补充 import 与 helper，并追加视图测试**

在文件 import 区补充：

```dart
import 'dart:io';

import 'package:flutter/painting.dart' show ResizeImage;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ai4asd/features/games/core/assets/game_asset_image.dart';
import 'package:ai4asd/features/games/core/assets/game_asset_resolver.dart';
import 'package:ai4asd/features/games/core/assets/huihui_rig_view.dart';
import 'package:ai4asd/features/games/core/games_providers.dart';
```

在 `main()` 之前新增 helper：

```dart
Widget _wrap(GameAssetResolver resolver, Widget child) => ProviderScope(
      overrides: [
        gameAssetResolverProvider.overrideWithValue(resolver),
      ],
      child: MaterialApp(home: Center(child: child)),
    );

String _partRef(WidgetTester tester, HuihuiPart part) {
  final image = tester.widget<GameAssetImage>(
    find.descendant(
      of: find.byKey(ValueKey('huihui-part-${part.name}')),
      matching: find.byType(GameAssetImage),
    ),
  );
  return image.assetRef;
}
```

在 `main()` 末尾（dance 语义测试之后）新增：

```dart
  testWidgets('HuihuiRigView 渲染图层、按尺寸解码并开启 gapless', (tester) async {
    final dir = Directory.systemTemp.createTempSync('ai4asd_rig_view_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final resolver = GameAssetResolver(gamesDir: dir);
    await tester.pumpWidget(_wrap(
      resolver,
      HuihuiRigView(
        clip: huihuiClipFor('idle')!,
        elapsed: Duration.zero,
        size: 300,
      ),
    ));
    await tester.pump();
    expect(find.byKey(const ValueKey('huihui-part-spoon')), findsNothing);
    expect(_partRef(tester, HuihuiPart.head), HuihuiRigAssets.headNormal);
    final images = tester
        .widgetList<Image>(find.descendant(
          of: find.byType(HuihuiRigView),
          matching: find.byType(Image),
        ))
        .toList();
    expect(images.length, 7);
    for (final image in images) {
      expect(image.gaplessPlayback, isTrue);
      expect(image.image, isA<ResizeImage>());
      expect((image.image as ResizeImage).width, 450);
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('HuihuiRigView 按表情/道具渲染并绘制特效', (tester) async {
    final dir = Directory.systemTemp.createTempSync('ai4asd_rig_view2_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final resolver = GameAssetResolver(gamesDir: dir);
    Future<void> pumpClip(String id,
        {Duration elapsed = Duration.zero, bool effectsVisible = true}) async {
      await tester.pumpWidget(_wrap(
        resolver,
        HuihuiRigView(
          clip: huihuiClipFor(id)!,
          elapsed: elapsed,
          size: 200,
          effectsVisible: effectsVisible,
        ),
      ));
      await tester.pump();
    }

    await pumpClip('happy', elapsed: const Duration(milliseconds: 500));
    expect(_partRef(tester, HuihuiPart.head), HuihuiRigAssets.headHappy);
    expect(
      find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter is HuihuiRigEffectPainter),
      findsOneWidget,
    );

    await pumpClip('eat', elapsed: const Duration(milliseconds: 1000));
    expect(find.byKey(const ValueKey('huihui-part-spoon')), findsOneWidget);
    expect(_partRef(tester, HuihuiPart.head), HuihuiRigAssets.headHappy);

    await pumpClip('sleepy', elapsed: const Duration(milliseconds: 2000));
    expect(_partRef(tester, HuihuiPart.head), HuihuiRigAssets.headSleepy);

    await pumpClip('idle');
    expect(
      find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter is HuihuiRigEffectPainter),
      findsNothing,
    );
    await tester.pumpWidget(const SizedBox());
  });
```

- [ ] **步骤 2：运行测试验证失败**

运行：

```powershell
$env:Path = "E:\flutter\bin;$env:Path"; flutter test test/games/huihui_rig_test.dart
```

预期：FAIL（`huihui_rig_view.dart` 不存在）。

- [ ] **步骤 3：创建 `lib/features/games/core/assets/huihui_rig_view.dart`**

```dart
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'game_asset_image.dart';
import 'huihui_rig.dart';

/// 灰灰绑定视图：按姿态把各图层套 Transform 叠放，并叠加程序特效。
class HuihuiRigView extends StatelessWidget {
  const HuihuiRigView({
    super.key,
    required this.clip,
    required this.elapsed,
    required this.size,
    this.effectsVisible = true,
  });

  final HuihuiClip clip;
  final Duration elapsed;
  final double size;
  final bool effectsVisible;

  static const double canvasSize = 960;

  static int decodeWidth(double size) =>
      ((size * 1.5).round().clamp(256, 960)).toInt();

  @override
  Widget build(BuildContext context) {
    final pose = clip.poseAt(elapsed);
    final decodePx = decodeWidth(size);
    final root = _localMatrix(HuihuiRigPivots.root, pose.root, size);

    Matrix4 world(HuihuiPart part, HuihuiPartPose p) {
      final local = _localMatrix(HuihuiRigPivots.of(part), p, size);
      final parent = HuihuiRigPivots.parentOf(part);
      if (parent == null) return _mul(root, local);
      return _mul(world(parent, pose.part(parent)), local);
    }

    const order = [
      HuihuiPart.tail,
      HuihuiPart.body,
      HuihuiPart.footLeft,
      HuihuiPart.footRight,
      HuihuiPart.armLeft,
      HuihuiPart.armRight,
      HuihuiPart.head,
      HuihuiPart.spoon,
    ];
    final children = <Widget>[];
    for (final part in order) {
      final p = pose.part(part);
      if (p.opacity <= 0) continue;
      children.add(Transform(
        key: ValueKey('huihui-part-${part.name}'),
        transform: world(part, p),
        alignment: Alignment.topLeft,
        child: Opacity(
          opacity: p.opacity.clamp(0.0, 1.0).toDouble(),
          child: GameAssetImage(
            ref: HuihuiRigAssets.refFor(part, pose.face),
            width: size,
            height: size,
            gaplessPlayback: true,
            cacheWidth: decodePx,
          ),
        ),
      ));
    }
    if (effectsVisible && clip.effects.isNotEmpty) {
      children.add(Positioned.fill(
        child: IgnorePointer(
          child: CustomPaint(
            painter: HuihuiRigEffectPainter(
              clip: clip,
              elapsed: elapsed,
              finished: !clip.loop && elapsed >= clip.duration,
            ),
          ),
        ),
      ));
    }
    return RepaintBoundary(
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(clipBehavior: Clip.none, children: children),
      ),
    );
  }
}

Matrix4 _localMatrix(HuihuiPoint pivot, HuihuiPartPose p, double size) {
  final px = pivot.x * size;
  final py = pivot.y * size;
  return Matrix4.identity()
    ..translateByDouble(px + p.dx * size, py + p.dy * size, 0, 1)
    ..rotateZ(p.rotation)
    ..scaleByDouble(p.scaleX, p.scaleY, 1, 1)
    ..translateByDouble(-px, -py, 0, 1);
}

Matrix4 _mul(Matrix4 a, Matrix4 b) => a.clone()..multiply(b);

/// 灰灰程序特效：星星、闪光、拍手爆闪、爱心、Zzz、音符。坐标按 960 画布绘制。
class HuihuiRigEffectPainter extends CustomPainter {
  const HuihuiRigEffectPainter({
    required this.clip,
    required this.elapsed,
    required this.finished,
  });

  final HuihuiClip clip;
  final Duration elapsed;
  final bool finished;

  static const Color _yellow = Color(0xFFFFD166);
  static const Color _blue = Color(0xFF7EB2E4);
  static const Color _pink = Color(0xFFF78296);
  static const double _twoPi = math.pi * 2;

  @override
  void paint(Canvas canvas, Size size) {
    if (finished || clip.effects.isEmpty) return;
    final scale = size.width / HuihuiRigView.canvasSize;
    canvas.save();
    canvas.scale(scale);
    final t = elapsed.inMicroseconds / Duration.microsecondsPerSecond;
    for (final effect in clip.effects) {
      switch (effect) {
        case HuihuiEffectKind.stars:
          _paintStars(canvas, t);
        case HuihuiEffectKind.sparkles:
          _paintSparkles(canvas, t);
        case HuihuiEffectKind.flash:
          _paintFlash(canvas, t);
        case HuihuiEffectKind.hearts:
          _paintHearts(canvas, t);
        case HuihuiEffectKind.zzz:
          _paintZzz(canvas, t);
        case HuihuiEffectKind.notes:
          _paintNotes(canvas, t);
      }
    }
    canvas.restore();
  }

  Paint _fill(Color color, double alpha) =>
      Paint()..color = color.withValues(alpha: alpha.clamp(0.0, 1.0).toDouble());

  double _clamp01(double v) => v.clamp(0.0, 1.0).toDouble();

  void _paintStars(Canvas canvas, double t) {
    final p = _clamp01((t - 0.25) / 0.7);
    final alpha = math.sin(math.pi * p);
    if (alpha <= 0.01) return;
    final paint = _fill(_yellow, alpha * 0.95);
    final rise = 40 * p;
    _drawStar(canvas, Offset(285, 300 - rise), 34, paint);
    _drawStar(canvas, Offset(675, 250 - rise), 28, paint);
    _drawStar(canvas, Offset(705, 400 - rise), 20, paint);
  }

  void _paintSparkles(Canvas canvas, double t) {
    for (var i = 0; i < 2; i++) {
      final phase = ((t / 0.6) + i * 0.5) % 1.0;
      final alpha = math.sin(math.pi * phase);
      if (alpha <= 0.02) continue;
      final center = i == 0 ? const Offset(300, 260) : const Offset(660, 240);
      final r = 22.0 + 10 * alpha;
      final paint = Paint()
        ..color = _yellow.withValues(alpha: alpha * 0.9)
        ..strokeWidth = 9
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(center - Offset(r, 0), center + Offset(r, 0), paint);
      canvas.drawLine(center - Offset(0, r), center + Offset(0, r), paint);
    }
  }

  void _paintFlash(Canvas canvas, double t) {
    for (var k = 0; k < 3; k++) {
      final peak = 1.1 * (k + 0.5) / 3;
      final dt = t - peak;
      if (dt < 0 || dt > 0.16) continue;
      final p = dt / 0.16;
      final alpha = 1 - p;
      final paint = Paint()
        ..color = _yellow.withValues(alpha: alpha * 0.95)
        ..strokeWidth = 10
        ..strokeCap = StrokeCap.round;
      const center = Offset(480, 560);
      final r = 36 + 34 * p;
      for (var i = 0; i < 6; i++) {
        final a = math.pi / 3 * i + 0.26;
        canvas.drawLine(
          center + Offset(math.cos(a) * r * 0.4, math.sin(a) * r * 0.4),
          center + Offset(math.cos(a) * r, math.sin(a) * r),
          paint,
        );
      }
    }
  }

  void _paintHearts(Canvas canvas, double t) {
    const starts = [0.8, 1.3];
    for (var i = 0; i < starts.length; i++) {
      final p = (t - starts[i]) / 0.45;
      if (p < 0 || p > 1) continue;
      final alpha = math.sin(math.pi * p);
      final paint = _fill(_pink, alpha * 0.9);
      final x = 560 + 40 * math.sin(math.pi * p) + i * 30;
      final y = 420 - 70 * p - i * 24;
      _drawHeart(canvas, Offset(x, y), 20 + 4 * math.sin(math.pi * p), paint);
    }
  }

  void _paintZzz(Canvas canvas, double t) {
    if (t < 0.5) return;
    for (var i = 0; i < 2; i++) {
      final p = ((t - 0.5) / 1.0 + i * 0.5) % 1.0;
      final alpha = math.sin(math.pi * p) * 0.85;
      if (alpha <= 0.02) continue;
      final s = 26.0 + 14 * p;
      final x = 610 + 60 * p + i * 40;
      final y = 360 - 120 * p + i * 30;
      final paint = Paint()
        ..color = _blue.withValues(alpha: alpha)
        ..strokeWidth = 9
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(x - s, y - s), Offset(x + s, y - s), paint);
      canvas.drawLine(Offset(x + s, y - s), Offset(x - s, y + s), paint);
      canvas.drawLine(Offset(x - s, y + s), Offset(x + s, y + s), paint);
    }
  }

  void _paintNotes(Canvas canvas, double t) {
    final durationSeconds = clip.duration.inMicroseconds / 1e6;
    final u = durationSeconds <= 0 ? 0.0 : (t / durationSeconds) % 1.0;
    const baseX = [300.0, 480.0, 660.0];
    for (var i = 0; i < 3; i++) {
      final p = (u + i / 3) % 1.0;
      final alpha = math.sin(math.pi * p) * 0.85;
      if (alpha <= 0.02) continue;
      final paint = _fill(_blue, alpha);
      final x = baseX[i] + 30 * math.sin(_twoPi * p + i);
      final y = 420 - 170 * p - i * 20;
      _drawNote(canvas, Offset(x, y), paint);
    }
  }

  void _drawStar(Canvas canvas, Offset c, double r, Paint paint) {
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final radius = i.isEven ? r : r * 0.45;
      final a = -math.pi / 2 + i * math.pi / 5;
      final p =
          Offset(c.dx + radius * math.cos(a), c.dy + radius * math.sin(a));
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    path.close();
    canvas.drawPath(path, paint);
  }

  void _drawHeart(Canvas canvas, Offset c, double r, Paint paint) {
    final path = Path()
      ..moveTo(c.dx, c.dy + r)
      ..cubicTo(c.dx - r * 1.6, c.dy - r * 0.2, c.dx - r * 0.9, c.dy - r * 1.1,
          c.dx, c.dy - r * 0.35)
      ..cubicTo(c.dx + r * 0.9, c.dy - r * 1.1, c.dx + r * 1.6, c.dy - r * 0.2,
          c.dx, c.dy + r)
      ..close();
    canvas.drawPath(path, paint);
  }

  void _drawNote(Canvas canvas, Offset c, Paint paint) {
    canvas.drawOval(Rect.fromCenter(center: c, width: 34, height: 24), paint);
    final stem = Paint()
      ..color = paint.color
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(c + const Offset(15, -4), c + const Offset(15, -64), stem);
    final flag = Path()
      ..moveTo(c.dx + 15, c.dy - 64)
      ..quadraticBezierTo(c.dx + 46, c.dy - 52, c.dx + 36, c.dy - 26)
      ..quadraticBezierTo(c.dx + 36, c.dy - 44, c.dx + 15, c.dy - 48)
      ..close();
    canvas.drawPath(flag, paint);
  }

  @override
  bool shouldRepaint(covariant HuihuiRigEffectPainter oldDelegate) =>
      oldDelegate.elapsed != elapsed ||
      oldDelegate.clip != clip ||
      oldDelegate.finished != finished;
}
```

- [ ] **步骤 4：运行测试验证通过**

运行：

```powershell
$env:Path = "E:\flutter\bin;$env:Path"; flutter test test/games/huihui_rig_test.dart
```

预期：PASS（本文件全部测试通过）。

- [ ] **步骤 5：Commit**

```powershell
git add lib/features/games/core/assets/huihui_rig_view.dart test/games/huihui_rig_test.dart
git commit -m "feat(games): 灰灰绑定视图与程序特效" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 4：HuihuiPlayer 切换到绑定播放器并清理旧帧表与旧测试

**文件：**
- 修改：`lib/features/games/core/assets/huihui_player.dart`（整文件）
- 修改：`lib/features/games/core/assets/game_asset_resolver.dart`（删除旧帧表 API）
- 修改：`test/games/huihui_rig_test.dart`（追加播放器测试与 import）
- 修改：`test/games/game_asset_resolver_test.dart`（删旧 huihui 测试）
- 修改：`test/games/g1_screen_test.dart`（S6 断言改为绑定片段）

- [ ] **步骤 1：在 `test/games/huihui_rig_test.dart` 追加播放器测试**

在 import 区补充：

```dart
import 'package:ai4asd/features/games/core/assets/huihui_player.dart';
import 'package:ai4asd/features/games/core/widgets/game_placeholder.dart';
```

在 helper 区新增：

```dart
Future<GameAssetResolver> _pumpPlayer(WidgetTester tester, Widget child) async {
  final dir = Directory.systemTemp.createTempSync('ai4asd_huihui_player_');
  addTearDown(() => dir.deleteSync(recursive: true));
  final resolver = GameAssetResolver(gamesDir: dir);
  await tester.pumpWidget(_wrap(resolver, child));
  return resolver;
}
```

在 `main()` 末尾追加：

```dart
  testWidgets('HuihuiPlayer 未知动画显示占位、记缺失并停止 ticker', (tester) async {
    final resolver = await _pumpPlayer(
        tester, const HuihuiPlayer(animId: 'unknown', size: 100));
    await tester.pump();
    expect(find.byType(GamePlaceholder), findsOneWidget);
    expect(tester.binding.transientCallbackCount, 0);
    final log = File('${resolver.gamesDir.path}/manifest_missing.log');
    expect(log.existsSync(), isTrue);
    expect(log.readAsStringSync(), contains('缺失素材: huihui_unknown'));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('HuihuiPlayer 一次性播完自动接续 afterAnimId', (tester) async {
    final resolver = await _pumpPlayer(
      tester,
      const HuihuiPlayer(animId: 'happy', size: 100, afterAnimId: 'dance'),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('huihui-rig-happy')), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1100));
    await tester.pump();
    expect(find.byKey(const ValueKey('huihui-rig-dance')), findsOneWidget);
    expect(find.byType(GamePlaceholder), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('HuihuiPlayer didUpdateWidget 响应 afterAnimId 变化', (tester) async {
    final resolver = await _pumpPlayer(
        tester, const HuihuiPlayer(animId: 'clap', size: 100));
    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pump();
    expect(find.byKey(const ValueKey('huihui-rig-clap')), findsOneWidget);
    await tester.pumpWidget(_wrap(resolver,
        const HuihuiPlayer(animId: 'clap', size: 100, afterAnimId: 'idle')));
    await tester.pump();
    expect(find.byKey(const ValueKey('huihui-rig-idle')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('HuihuiPlayer 一次性播完定格并停止 ticker', (tester) async {
    await _pumpPlayer(tester, const HuihuiPlayer(animId: 'clap', size: 100));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pump();
    expect(find.byKey(const ValueKey('huihui-rig-clap')), findsOneWidget);
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('HuihuiPlayer 循环动画连续变化而非换图', (tester) async {
    await _pumpPlayer(tester, const HuihuiPlayer(animId: 'idle', size: 100));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    List<double> body() => tester
        .widget<Transform>(find.byKey(const ValueKey('huihui-part-body')))
        .transform
        .storage
        .toList();
    final before = body();
    await tester.pump(const Duration(milliseconds: 200));
    expect(body(), isNot(equals(before)));
    expect(find.byKey(const ValueKey('huihui-rig-idle')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('HuihuiPlayer 按动画切换头部表情图层', (tester) async {
    final resolver = await _pumpPlayer(
        tester, const HuihuiPlayer(animId: 'idle', size: 100));
    await tester.pump();
    expect(_partRef(tester, HuihuiPart.head), HuihuiRigAssets.headNormal);
    await tester.pumpWidget(
        _wrap(resolver, const HuihuiPlayer(animId: 'happy', size: 100)));
    await tester.pump();
    expect(_partRef(tester, HuihuiPart.head), HuihuiRigAssets.headHappy);
    await tester.pumpWidget(
        _wrap(resolver, const HuihuiPlayer(animId: 'sleepy', size: 100)));
    await tester.pump();
    expect(_partRef(tester, HuihuiPart.head), HuihuiRigAssets.headSleepy);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('HuihuiPlayer 图层按尺寸解码、gapless 且小勺仅 eat 渲染', (tester) async {
    final resolver = await _pumpPlayer(
        tester, const HuihuiPlayer(animId: 'idle', size: 300));
    await tester.pump();
    final images = tester.widgetList<Image>(find.descendant(
      of: find.byType(HuihuiRigView),
      matching: find.byType(Image),
    ));
    expect(images, isNotEmpty);
    for (final image in images) {
      expect(image.gaplessPlayback, isTrue);
      expect(image.image, isA<ResizeImage>());
      expect((image.image as ResizeImage).width, 450);
    }
    expect(find.byKey(const ValueKey('huihui-part-spoon')), findsNothing);
    await tester.pumpWidget(
        _wrap(resolver, const HuihuiPlayer(animId: 'eat', size: 300)));
    await tester.pump();
    expect(find.byKey(const ValueKey('huihui-part-spoon')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
```

- [ ] **步骤 2：运行测试验证失败**

运行：

```powershell
$env:Path = "E:\flutter\bin;$env:Path"; flutter test test/games/huihui_rig_test.dart
```

预期：FAIL（旧 `HuihuiPlayer` 仍渲染序列帧，找不到 `huihui-rig-*` 与 `huihui-part-*`）。

- [ ] **步骤 3：重写 `lib/features/games/core/assets/huihui_player.dart`**

```dart
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/painting.dart' show ResizeImage;
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../games_providers.dart';
import '../widgets/game_placeholder.dart';
import 'huihui_rig.dart';
import 'huihui_rig_view.dart';

/// 灰灰分层绑定播放器：8 套动作由 HuihuiRigView 以 60fps 连续插值驱动。
/// 循环动画循环播放；一次性动画播完定格停帧，可接 [afterAnimId]；
/// 未知动画显示占位并记录缺失素材。
class HuihuiPlayer extends ConsumerStatefulWidget {
  const HuihuiPlayer({
    super.key,
    required this.animId,
    required this.size,
    this.afterAnimId,
  });

  final String animId;
  final double size;
  final String? afterAnimId;

  @override
  ConsumerState<HuihuiPlayer> createState() => _HuihuiPlayerState();
}

class _HuihuiPlayerState extends ConsumerState<HuihuiPlayer>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final ValueNotifier<Duration> _elapsed = ValueNotifier(Duration.zero);
  String _rawAnim = '';
  HuihuiClip? _clip;
  bool _completed = false;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    _loadAnim(widget.animId, notify: false);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _precacheLayers();
  }

  @override
  void didUpdateWidget(covariant HuihuiPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animId != widget.animId) {
      _loadAnim(widget.animId);
    } else if (oldWidget.afterAnimId != widget.afterAnimId &&
        _completed &&
        widget.afterAnimId != null &&
        widget.afterAnimId!.isNotEmpty) {
      _loadAnim(widget.afterAnimId!);
    } else if (oldWidget.size != widget.size) {
      _precacheLayers();
    }
  }

  void _loadAnim(String animId, {bool notify = true}) {
    final raw = animId.trim();
    final id = normalizeHuihuiAnimId(raw);
    final clip = huihuiClipFor(id);
    _rawAnim = raw;
    _clip = clip;
    _elapsed.value = Duration.zero;
    _completed = false;
    _ticker.stop();
    if (clip == null) {
      ref.read(gameAssetResolverProvider).reportMissing('huihui_$id');
    } else {
      _ticker.start();
    }
    if (notify) {
      _precacheLayers();
      if (mounted) setState(() {});
    }
  }

  void _precacheLayers() {
    if (!mounted) return;
    final decodePx = HuihuiRigView.decodeWidth(widget.size);
    for (final refPath in HuihuiRigAssets.allRefs) {
      unawaited(
        precacheImage(
          ResizeImage(AssetImage(refPath), width: decodePx),
          context,
          onError: (_, _) {},
        ),
      );
    }
  }

  void _onTick(Duration elapsed) {
    final clip = _clip;
    if (clip == null) {
      _ticker.stop();
      return;
    }
    if (clip.loop) {
      final micros = clip.duration.inMicroseconds;
      _elapsed.value = micros <= 0
          ? Duration.zero
          : Duration(microseconds: elapsed.inMicroseconds % micros);
      return;
    }
    if (elapsed >= clip.duration) {
      if (_completed) return;
      _completed = true;
      _elapsed.value = clip.duration;
      final after = widget.afterAnimId;
      if (after != null && after.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _loadAnim(after);
        });
      } else {
        _ticker.stop();
      }
      return;
    }
    _elapsed.value = elapsed;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _elapsed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final clip = _clip;
    if (clip == null) {
      return GamePlaceholder(
        ref: 'huihui_$_rawAnim',
        width: widget.size,
        height: widget.size,
      );
    }
    return AnimatedBuilder(
      animation: _elapsed,
      builder: (context, _) {
        final elapsed = _elapsed.value;
        return HuihuiRigView(
          key: ValueKey('huihui-rig-${clip.id}'),
          clip: clip,
          elapsed: elapsed,
          size: widget.size,
          effectsVisible: clip.loop || elapsed < clip.duration,
        );
      },
    );
  }
}
```

- [ ] **步骤 4：精简 `lib/features/games/core/assets/game_asset_resolver.dart`**

删除以下成员（保留 `resolve`、`assetKey`、`reportMissing`、`_loadLoggedRefs`、构造与字段）：
- `huihuiFrameCounts`、`huihuiLooping`、`huihuiDefaultFrameDuration`、`huihuiIdleFrameDuration`、`huihuiFrameDuration`、`normalizeAnimId`、`isHuihuiLoop`、`huihuiFrames`。

删除后 `game_asset_resolver.dart` 应为：

```dart
import 'dart:io';

import 'package:flutter/foundation.dart';

/// 素材路径解析 + 缺素材日志（同一路径只写一次）。
class GameAssetResolver {
  GameAssetResolver({required this.gamesDir, this.onMissing}) {
    _loadLoggedRefs();
  }

  final Directory gamesDir;
  final void Function(String ref)? onMissing;
  final Set<String> _loggedMissing = {};

  /// 配置引用 → 相对 `assets/` 根的 key（`Image.asset` 可用）。
  String resolve(String ref) {
    final value = ref.trim();
    if (value.startsWith('assets/')) return value;
    if (value.contains('/')) return 'assets/games/$value';
    if (value.startsWith('voice_')) {
      return 'assets/games/common/voice/$value';
    }
    if (value.startsWith('sfx_')) {
      return 'assets/games/common/sfx/$value';
    }
    if (value.startsWith('ui_')) {
      return 'assets/games/common/ui/$value';
    }
    return 'assets/games/$value';
  }

  /// audioplayers `AssetSource` 需要的相对 assets 根路径。
  String assetKey(String ref) {
    final path = resolve(ref);
    return path.startsWith('assets/') ? path.substring(7) : path;
  }

  void reportMissing(String ref) {
    if (!_loggedMissing.add(ref)) return;
    onMissing?.call(ref);
    debugPrint('缺失素材: $ref');
    try {
      gamesDir.createSync(recursive: true);
      final log = File(
        '${gamesDir.path}${Platform.pathSeparator}manifest_missing.log',
      );
      log.writeAsStringSync('缺失素材: $ref\n', mode: FileMode.append, flush: true);
    } catch (_) {
      // 日志写失败不影响游戏。
    }
  }

  void _loadLoggedRefs() {
    try {
      final log = File(
        '${gamesDir.path}${Platform.pathSeparator}manifest_missing.log',
      );
      if (!log.existsSync()) return;
      for (final line in log.readAsLinesSync()) {
        const prefix = '缺失素材: ';
        if (line.startsWith(prefix)) {
          _loggedMissing.add(line.substring(prefix.length));
        }
      }
    } catch (_) {
      // 历史日志不可读时忽略。
    }
  }
}
```

- [ ] **步骤 5：清理旧测试 `test/games/game_asset_resolver_test.dart`**

删除以下内容（旧序列帧逻辑与迁入 `huihui_rig_test.dart` 的 `HuihuiPlayer` 测试）：
- 顶部 `_currentRef` helper；
- import：`package:ai4asd/features/games/core/assets/huihui_player.dart`；
- 测试：`huihuiFrames 帧数与命名`、`huihuiFrameDuration：idle 1 秒/帧，其余 12fps`、`HuihuiPlayer 空帧表停止 ticker 不再调度帧`、`HuihuiPlayer didUpdateWidget 响应 afterAnimId 变化`、`HuihuiPlayer idle 按 1 秒/帧循环`、`HuihuiPlayer 非 idle 仍按 12fps`、`HuihuiPlayer 渲染参数：gapless 与按尺寸解码`。

保留：`resolve 路径规则`、`reportMissing 去重写日志且可跨实例去重`、`GameAssetImage 缺图显示占位并写日志`。其余 import（`game_asset_image.dart`、`game_asset_resolver.dart`、`games_providers.dart`、`game_placeholder.dart`）仍被保留测试使用，全部保留。

- [ ] **步骤 6：更新 `test/games/g1_screen_test.dart`**

顶部 import：删除 `import 'package:ai4asd/features/games/core/assets/game_asset_image.dart';`（已不再使用）。把 `_huihuiFrameRef` helper 替换为：

```dart
List<double> _bodyTransform(WidgetTester tester) {
  final transform = tester.widget<Transform>(
    find.descendant(
      of: find.byType(HuihuiPlayer),
      matching: find.byKey(const ValueKey('huihui-part-body')),
    ),
  );
  return transform.transform.storage.toList();
}
```

把 S6 测试末尾（`expect(find.byType(GameCelebration), findsOneWidget);` 之后）的帧路径断言替换为：

```dart
    await tester.pump(const Duration(milliseconds: 1100));
    await tester.pump();
    expect(find.byKey(const ValueKey('huihui-rig-dance')), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 100));
    final before = _bodyTransform(tester);
    await tester.pump(const Duration(milliseconds: 150));
    expect(_bodyTransform(tester), isNot(equals(before)));
    await tester.pumpWidget(const SizedBox());
```

- [ ] **步骤 7：运行定向测试**

运行：

```powershell
$env:Path = "E:\flutter\bin;$env:Path"; flutter test test/games/huihui_rig_test.dart test/games/game_asset_resolver_test.dart test/games/g1_screen_test.dart test/games/games_assets_test.dart
```

预期：全部 PASS。如 `HuihuiPlayer didUpdateWidget 响应 afterAnimId 变化` 因 `pumpWidget` 复用 State 差异失败，改为连续 `pumpWidget(_wrap(...))` 保持同一测试位置（同一 `ProviderScope` 元素更新），不要用新建进程式的两个 `MaterialApp` 包不同 Key。

- [ ] **步骤 8：全量回归**

运行：

```powershell
$env:Path = "E:\flutter\bin;$env:Path"; flutter analyze
$env:Path = "E:\flutter\bin;$env:Path"; flutter test --concurrency=1
```

预期：`flutter analyze` 输出 `No issues found!`；全量测试全部 PASS（原 484 例中删除旧 huihui 用例若干、新增新用例后全部通过）。

- [ ] **步骤 9：Commit**

```powershell
git add lib/features/games/core/assets/huihui_player.dart lib/features/games/core/assets/game_asset_resolver.dart test/games/huihui_rig_test.dart test/games/game_asset_resolver_test.dart test/games/g1_screen_test.dart
git commit -m "feat(games): 灰灰播放器切换到分层绑定动画并清理旧序列帧" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 5：全量验证、构建 APK 与真机验收清单

**文件：**
- 无新增代码文件；验证构建产物与真机表现。

- [ ] **步骤 1：静态检查与全量测试**

运行：

```powershell
$env:Path = "E:\flutter\bin;$env:Path"; flutter analyze
$env:Path = "E:\flutter\bin;$env:Path"; flutter test --concurrency=1
```

预期：`No issues found!`；全部测试 PASS。

- [ ] **步骤 2：构建 debug APK**

运行：

```powershell
$env:Path = "E:\flutter\bin;$env:Path"; flutter build apk --debug
```

预期：构建成功，产物 `build/app/outputs/flutter-apk/app-debug.apk`；包体较旧版（约 241MB）因移除 60 张 960×960 旧帧明显减小。

- [ ] **步骤 3：真机验收（按规格 §5.3）**

逐项手测并把结果回报：
1. 首页与 g1–g5 待机灰灰是连续呼吸 + 尾巴/头部轻动，无换图闪烁、无幻灯片感；
2. 开场 walk 迈步后平滑接 idle；Reward dance 连续摇摆循环；Bye sleepy 打瞌睡后定格且 Zzz 不残留；
3. g1 S6 只有一只灰灰，happy 跳起庆祝后接 dance 循环；g1 S4「听到啦」happy 播完定格举双手；
4. g2 答对 clap 合掌 3 次；g4 喂食 eat 举勺咀嚼；g5 encourage 歪头挥手；g5 答对 happy 动作清晰；
5. 家长锁打开动画冻结、关闭继续；未知动画/缺图层显示占位并写 `manifest_missing.log`，不崩溃。
6. 如发现枢轴/幅度/表情/接缝需要微调：只改 `huihui_rig.dart` 枢轴常量/姿态函数或 `tools/huihui_rig/build_rig.py` 区域后重新生成（必要时重建 APK），不改控制器与页面布局；调整后重跑 `flutter analyze`、`flutter test --concurrency=1` 并 commit。

---

## 自检记录

- 规格覆盖：§3.1 图层 10 张与层级 → 任务 1/2/3；§3.2 素材流程 → 任务 1；§3.3 旧素材清理与 pubspec → 任务 1；§4.1 模块划分 → 任务 2/3/4；§4.2 数据模型/枢轴/父子/spoon → 任务 2/3；§4.3 8 套动作 → 任务 2；§4.4 特效 → 任务 3；§4.5 播放器行为 → 任务 4；§4.6 性能 → 任务 3（ResizeImage/预解码/RepaintBoundary）；§5.1 新测试 → 任务 2/3/4；§5.2 旧测试更新 → 任务 1/4；§5.3 回归验收 → 任务 5。
- 占位符扫描：无 TODO/待定；素材脚本包含完整可运行代码，蒙版区域给出初值与调参步骤。
- 类型/命名一致性：`HuihuiPart`、`HuihuiFace`、`HuihuiPartPose`、`HuihuiRigPose`、`HuihuiRigAssets.allRefs/refFor`、`HuihuiRigPivots`、`HuihuiClip`、`huihuiClipFor`、`normalizeHuihuiAnimId`、`HuihuiRigView`、`HuihuiRigEffectPainter`、`ValueKey('huihui-rig-<id>')`、`ValueKey('huihui-part-<part>')` 在任务 2–4 中签名与用法一致。
