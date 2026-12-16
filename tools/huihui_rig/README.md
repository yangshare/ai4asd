# 灰灰分层绑定素材工具

把灰灰从「60 张独立 AI 序列帧」改为「1 张中性定稿 + 10 张对齐图层」，供 Flutter
`HuihuiRigView` 以 60fps 连续变换驱动。

## 生成结果

- 运行期素材：`assets/games/common/huihui/rig/huihui_{tail,body,foot_left,foot_right,arm_left,arm_right,head_normal,head_happy,head_sleepy,spoon}.png`（960×960 透明 PNG）
- 预览图：`tools/huihui_rig/preview/`（`layers_contact.png`、`stacked_warm.png`、`stacked_dark.png`）

## 定稿与表情来源（本机 LocModel flux-2-klein-4b）

- 中性定稿：`python tools/huihui_rig/gen_base.py base 33`
  使用 seed=33、denoise=0.9，从 `docs/游戏模块/平板游戏素材包V1.0/assets/common/huihui/huihui_idle/huihui_idle_0002.png`（白底 1024）img2img 生成；选中 `base_seed33.png` 另存为 `raw/base.png`。
- 表情候选：`python tools/huihui_rig/gen_base.py face happy 202` 与 `face sleepy 202`
  使用 denoise=0.85；选中 `face_happy_d85_s202.png` / `face_sleepy_d85_s202.png` 另存为 `raw/face_happy.png`、`raw/face_sleepy.png`。
- 切图时 happy 表情替换「眼部 + 嘴部」椭圆区域；sleepy 只替换「眼部」区域（保留原微笑嘴型，呈安静犯困状），头部轮廓 alpha 始终取自 `head_normal`。

## 切图命令

```powershell
python tools/huihui_rig/build_rig.py
```

脚本流程：
1. `matte()`：按「亮且近无色」从边缘连通识别白/灰背景（底部 y>0.8 放宽阈值并清除大面积地面阴影连通块），再用形态学腐蚀 1–2px 收缩轮廓并把边缘 RGB 拷贝为最近实心像素色，避免深色背景白边和锯齿。
2. 归一化多边形/椭圆蒙版切出 tail / body / foot_left / foot_right / arm_left / arm_right / head_normal。
3. 身体层被头/臂/尾/脚遮住的位置用邻近绒毛纹理克隆补底（`fill_from`）；`NECK_STUB_POLY` 在头下方留出颈部绒毛避免转头露洞。
4. 表情头在 `head_normal` 基础上仅混合候选图的眼/嘴区域（`EYE_*` / `MOUTH_*` 常量）。
5. 小勺用 Pillow 绘制在右手垂放位置（后续由 `armRight` 父级带动）。
6. 输出预览：10 图层联系表（暖底/深底交替）与叠回图（暖底/深底）。

## 调参

换定稿或发现某层切入过多/过少时，只改 `build_rig.py` 顶部 `HEAD_BOTTOM`、`ARM_*`、`TAIL_POLY`、`BODY_POLY`、`NECK_STUB_POLY`、`FOOT_*_BOX`、`EYE_*`、`MOUTH_*` 归一化常量，重新运行并查看 `preview/`。
