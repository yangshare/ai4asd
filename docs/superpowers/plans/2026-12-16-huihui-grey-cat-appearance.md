# 灰灰换成灰蓝英短猫咪形象 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [x]`) syntax for tracking.

**Goal:** 把灰灰的分层绑定素材从奶橘毛绒猫换成用户提供的灰蓝英短幼猫照片形象（正面坐姿），8 套动画语义与游戏逻辑保持不变。

**Architecture:** 沿用现有 `tools/huihui_rig/` 管线：本机 LocModel（flux-2-klein-4b）以参考照片 img2img 生成白底 1024 定稿与 happy/sleepy 表情候选 → `build_rig.py` 按新定稿蒙版切成 10 张 960×960 透明图层 → `huihui_rig.dart` 按坐姿更新枢轴/幅度。运行时只改静态 PNG 与枢轴常量。

**Tech Stack:** Python（Pillow / numpy / opencv / scipy）、本机 LocModel HTTP API（127.0.0.1:8790）、Flutter / Dart。

**Spec:** `docs/superpowers/specs/2026-12-16-huihui-grey-cat-appearance-design.md`

## Global Constraints

- 不改 `HuihuiPlayer` 构造签名与行为、不改 `HuihuiRigView` 结构、不改游戏控制器/布局/音频/记录/进度/配置。
- 不改 `docs/游戏模块/` 原始素材包与 `assets/games` 中除 `common/huihui/rig/` 之外的素材；rig 仍为 10 个文件、`assets/games` 文件总数保持 154。
- 三个表情头轮廓（alpha）必须与 `head_normal` 完全一致；表情仅混合眼/嘴区域。
- 8 套动画语义（idle 呼吸 / walk 交替抬脚 / happy 跳起举臂 / encourage 歪头挥臂 / clap 三次合掌 / eat 举勺 / sleepy 低头闭眼垂尾 / dance 双臂交替）、循环无缝、一次性收尾姿态不变。
- 所有素材离线、本地生成，不新增依赖。
- 直接在 `dev` 分支开发与提交，不建新分支或 worktree。

## Review Focus

1. 参考照片白地板/光影被 `matte()` 误判为前景或被地板灰线分割 → 定稿必须是干净纯白底（叠回预览暖底/深底无白边、无地板残留）。
2. 坐姿猫头大身短，旋转大幅度的零件（举臂/歪头/跳舞）可能露出补底接缝或露洞 → 预览检查各部件叠加与转动后的身体补底。
3. 右侧尾巴的旋转方向：sleepy 尾巴下垂必须是正向旋转（右侧尾巴顺时针向下），并更新对应语义断言。
4. `happy`/`sleepy` 表情生成时整图构图可能漂移 → 只取眼/嘴椭圆区域叠回 `head_normal`，轮廓 alpha 不变；需肉眼确认表情自然、无重影。
5. 小勺握持位置随新右前爪位置调整，eat 举勺时勺头应到嘴边而不是悬空/穿模。

---

### Task 1: 参考图与 LocModel 候选生成（定稿 + 表情）

**Files:**
- Create: `tools/huihui_rig/raw/ref_cat.png`（用户照片副本）
- Modify: `tools/huihui_rig/gen_base.py`
- Create: `tools/huihui_rig/raw/base.png`、`tools/huihui_rig/raw/face_happy.png`、`tools/huihui_rig/raw/face_sleepy.png`（由候选择优另存）
- Create（候选，保留供追溯）: `tools/huihui_rig/raw/base_d*_s*.png`、`tools/huihui_rig/raw/face_*_d*_s*.png`

**Interfaces:**
- Consumes: `E:\LocModel作品\LocModel_1797426237965_1.png`（896×1168）；本机 LocModel `http://127.0.0.1:8790/sdapi/v1/img2img`（模型 `flux-2-klein-4b-Q4_0.gguf`，步骤 8、cfg 1.0、euler/flux）。
- Produces: `raw/base.png`（1024×1024 白底正面坐姿灰蓝英短定稿）、`raw/face_happy.png`、`raw/face_sleepy.png`（同构图表情图）。

- [x] **Step 1: 复制参考图并改造 `gen_base.py`**

复制照片为 `tools/huihui_rig/raw/ref_cat.png`。`gen_base.py` 改动：
- `to_white_b64` 改为等比缩放 + 白底居中填充到 1024×1024（不拉伸），供参考照片使用。
- 定稿：`python tools/huihui_rig/gen_base.py base <denoise> <seed>...` 改为以 `raw/ref_cat.png` 为 init，输出 `raw/base_d<denoise>_s<seed>.png`；提示词描述：灰蓝英短幼猫、正面坐姿、两只前爪并拢放在身前、后脚掌在两侧露出、灰毛蓝眼圆脸、尾巴从画面右侧伸出、纯白背景无阴影、全身居中；负向词排除地板/瓷砖/背景/阴影/文字/多余肢体/侧脸。
- 表情：`python tools/huihui_rig/gen_base.py face happy|sleepy <denoise> <seed>...` 以 `raw/base.png` 为 init，输出 `raw/face_<kind>_d<denoise>_s<seed>.png`；happy=眯眼开心笑张嘴，sleepy=闭眼困倦安静，保持姿势构图一致；denoise 0.8–0.85。
- 删除旧的奶橘猫提示词与旧 `IDLE_REF` 依赖。

- [x] **Step 2: 生成并择优定稿**

运行多组候选（如 denoise 0.45 / 0.55 / 0.65 / 0.75 各 2 个 seed）。逐张查看候选：选出保留蓝眼灰毛圆脸、正面坐姿、前爪并拢、尾巴在右侧、纯白背景无地板/阴影且全身完整的一张，另存为 `raw/base.png`。

- [x] **Step 3: 生成并择优表情**

用选定 `raw/base.png` 生成 happy / sleepy 各若干 seed（denoise 0.85）。查看并选取眼睛/嘴巴表情清晰自然、头部位置未漂移的一张分别另存为 `raw/face_happy.png`、`raw/face_sleepy.png`。

**验证：** 三张 raw 图均为 1024×1024；肉眼看定稿白底干净、无地板线、全身完整。

---

### Task 2: 重切坐姿图层与预览

**Files:**
- Modify: `tools/huihui_rig/build_rig.py`
- Modify（输出）: `assets/games/common/huihui/rig/huihui_{tail,body,foot_left,foot_right,arm_left,arm_right,head_normal,head_happy,head_sleepy,spoon}.png`
- Modify（输出）: `tools/huihui_rig/preview/{layers_contact,stacked_warm,stacked_dark}.png`
- Modify: `tools/huihui_rig/README.md`

**Interfaces:**
- Consumes: Task 1 的 `raw/base.png`、`raw/face_happy.png`、`raw/face_sleepy.png`；`build_rig.py` 现有 `matte()`、`fill_from()`、`save_layer()`、`build_face()` 流程。
- Produces: 10 张 960×960 透明 PNG，图层语义：tail=画面右侧尾巴（从身体右后方伸出）；body=躯干/胸部/后腿主体；arm_left/arm_right=画面左右前腿+前爪（含爪，绕肩旋转）；foot_left/foot_right=画面左右后脚掌（在身体两侧露出，轻抬用）；head_*=头+耳+脸；spoon=右前爪握持的小勺。

- [x] **Step 1: 为新定稿测量并重设区域常量**

在 `build_rig.py` 顶部的归一化常量按 `raw/base.png` 实际坐标重写：`HEAD_BOTTOM`（颈部/下巴下缘）、`ARM_LEFT_POLY`/`ARM_RIGHT_POLY`（前腿从肩到爪）、`TAIL_POLY`（右侧尾巴含尾根）、`BODY_POLY`（躯干不含头/前腿/尾/后脚）、`NECK_STUB_POLY`、`FOOT_LEFT_BOX`/`FOOT_RIGHT_BOX`（两侧后脚掌）、`EYE_CX/CY/RX/RY` 与 `MOUTH_CX/CY/RX/RY`（新脸位置）。可按定稿像素坐标换算（如用 Python 打印/叠加网格辅助）。
- 身体补底偏移量按新轮廓微调，保证头/前腿/尾/后脚遮挡处被绒毛纹理填充。
- 小勺 grip/bowl 坐标改到右前爪位置，勺头朝向嘴部方向。

- [x] **Step 2: 运行切图并检查预览**

运行 `python tools/huihui_rig/build_rig.py`，查看 `preview/layers_contact.png` 与 `stacked_warm.png` / `stacked_dark.png`：10 层内容归属正确、无地板残留/白边、叠回与定稿一致、happy/sleepy 仅眼嘴变化且轮廓一致、暖底/深底均无接缝异常。按需迭代常量后重跑。

- [x] **Step 3: 更新 README**

更新 `tools/huihui_rig/README.md` 的定稿来源（参考照片路径、提示词、denoise/seed、候选文件）、新图层区域/枢轴说明与命令。

**验证：** 预览图中各层归属与叠回正确；10 个 rig PNG 均为 960×960 RGBA。

---

### Task 3: 更新绑定枢轴与姿态幅度

**Files:**
- Modify: `lib/features/games/core/assets/huihui_rig.dart`
- Test: `test/games/huihui_rig_test.dart`

**Interfaces:**
- Consumes: Task 2 图层的实际像素位置（肩、颈、尾根、后脚掌、右爪握勺点）。
- Produces: 新 `HuihuiRigPivots` 常量与适配坐姿的姿态函数；`HuihuiPart`/`HuihuiFace`/片段元数据与对外接口不变。

- [x] **Step 1: 更新枢轴与旋转方向**

按新图层位置更新 `HuihuiRigPivots`：`root`/`body` 为坐姿底部中心；`head` 为颈部；`armLeft`/`armRight` 为左右前腿肩部；`footLeft`/`footRight` 为左右后脚掌；`tail` 为右侧尾根；`spoon` 为右前爪握持点。右侧尾巴在 `_sleepyPose` 中改为正向旋转下垂（右侧尾巴顺时针向下），检查 `walk`/`dance`/`happy`/`encourage`/`clap`/`eat` 幅度在新坐姿下不穿帮（必要时微调，但保持语义与循环无缝/收尾姿态）。

- [x] **Step 2: 更新 sleepy 尾巴方向断言**

`test/games/huihui_rig_test.dart` 的「sleepy 低头闭眼、身体下沉、尾巴下垂」用例中，尾巴下垂断言由 `lessThan(-0.05)` 改为 `greaterThan(0.05)`（右侧尾巴向前/向下摆为正）。其余语义断言保持不变。

- [x] **Step 3: 运行静态检查与测试**

Run: `$env:Path = "E:\flutter\bin;$env:Path"; flutter analyze; flutter test --concurrency=1`
Expected: `No issues found!`，全部测试通过（含 `huihui_rig_test.dart`、`games_assets_test.dart`）。

**验证：** analyze clean；`flutter test --concurrency=1` 全绿。

---

### Task 4: 整体验证与提交

**Files:**
- No code changes（除非验证发现问题）。

- [x] **Step 1: 校验素材数量与图层规格**

确认 `assets/games` 文件数 154、rig 仅 10 个 PNG（960×960 RGBA）、旧 rig 图层均被新图替换。

- [x] **Step 2: 构建 debug APK（如环境允许）**

Run: `$env:Path = "E:\flutter\bin;$env:Path"; flutter build apk --debug`（中文路径可能有非致命 aapt 报错，见项目记忆）
Expected: `build/app/outputs/flutter-apk/app-debug.apk` 更新成功。

- [x] **Step 3: 提交**

```bash
git add docs/superpowers/specs/2026-12-16-huihui-grey-cat-appearance-design.md docs/superpowers/plans/2026-12-16-huihui-grey-cat-appearance.md tools/huihui_rig assets/games/common/huihui/rig lib/features/games/core/assets/huihui_rig.dart test/games/huihui_rig_test.dart
git commit -m "feat(games): 灰灰形象换成灰蓝英短坐姿猫咪并重切绑定图层"
```

**验证：** 工作区干净、提交包含上述范围。
