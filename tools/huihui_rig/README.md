# 灰灰分层绑定素材工具

把灰灰从「60 张独立 AI 序列帧」改为「1 张中性定稿 + 10 张对齐图层」，供 Flutter
`HuihuiRigView` 以 60fps 连续变换驱动。当前灰灰形象为**灰蓝英短幼猫坐姿**。

## 生成结果

- 运行期素材：`assets/games/common/huihui/rig/huihui_{tail,body,foot_left,foot_right,arm_left,arm_right,head_normal,head_happy,head_sleepy,spoon}.png`（960×960 透明 PNG）
- 预览图：`tools/huihui_rig/preview/`（`layers_contact.png`、`stacked_warm.png`、`stacked_dark.png`）

## 定稿与表情来源（本机 LocModel flux-2-klein-4b，127.0.0.1:8790）

- 参考照片：`raw/ref_cat.png`（用户提供的灰蓝英短幼猫照片，正面坐姿、蓝眼、尾巴在画面右侧）。
- 中性定稿：`python tools/huihui_rig/gen_base.py base 0.92 33 44 55 66`
  以参考照片（等比缩放 + 白底居中填充到 1024×1024）为 init 做 img2img，denoise=0.92；
  选中 `base_d0.92_s66.png` 另存为 `raw/base.png`（白底、双前爪落地、尾巴在右侧）。
- 表情候选：`python tools/huihui_rig/gen_base.py face happy 0.85 202 303` 与
  `python tools/huihui_rig/gen_base.py face sleepy 0.85 202 303`，denoise=0.85；
  选中 `face_happy_d0.85_s202.png` / `face_sleepy_d0.85_s202.png` 另存为
  `raw/face_happy.png`、`raw/face_sleepy.png`。
- 切图时 happy 表情替换「眼部 + 嘴部」椭圆区域；sleepy 只替换「眼部」区域（保留安静嘴型），
  头部轮廓 alpha 始终取自 `head_normal`。`EYE_*` / `MOUTH_*` 常量按新脸位置设定。
- 未保留的候选图可用上述命令随时重新生成（相同 seed/denoise 可复现）。

## 切图命令

```powershell
python tools/huihui_rig/build_rig.py
```

脚本流程：
1. `matte()`：按「亮且近无色」从边缘连通识别白底；底部 y>0.80 再用「低梯度（平滑）+ 近无色」吸掉贴地软阴影（阴影平滑、绒毛高梯度），底部剪影做 15px 闭运算补锯齿缺口；再形态学腐蚀 2px 作 solid 并把内缩 5px 的核心绒毛色外扩到边缘，避免深色背景白边和旋转露边。
2. 归一化多边形/椭圆蒙版切出 tail（画面右侧）/ body / foot_left / foot_right（两侧后脚掌）/ arm_left / arm_right（肘部以下前臂+前爪）/ head_normal。
3. 身体层被头/臂/脚遮住的部位用绒毛纹理补底（`blend_fill` 羽化混入）：头下方取自下方 0.055、手臂下方把胸口绒毛（y 0.47–0.62）按行映射铺下、后脚掌下方取自上方 0.10 并向内偏 0.04；两前腿之间加 `BELLY_PAD_POLY` 腹部补片（胸口绒毛）避免抬爪露背景；尾巴在身体之后渲染，身体原像素直接覆盖尾根，不做克隆。
4. 表情头在 `head_normal` 基础上仅混合候选图的眼/嘴区域（`EYE_*` / `MOUTH_*` 常量）。
5. 小勺用 Pillow 绘制在右前爪握持位置（`SPOON_GRIP` / `SPOON_BOWL`，eat 时由 `armRight` 旋转带到嘴边）。
6. 输出预览：10 图层联系表（暖底/深底交替）与叠回图（暖底/深底）。

## 调参

换定稿或发现某层切入过多/过少时，只改 `build_rig.py` 顶部 `HEAD_BOTTOM`、`ARM_*`、`TAIL_POLY`、`BODY_POLY`、`NECK_STUB_POLY`、`FOOT_*_BOX`、`EYE_*`、`MOUTH_*`、`SPOON_*` 归一化常量，重新运行并查看 `preview/`。
枢轴（肘/颈/尾根/后脚掌等）在 `lib/features/games/core/assets/huihui_rig.dart` 的 `HuihuiRigPivots`，换定稿时一并微调。
