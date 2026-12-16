# ai4asd 灰灰换成灰蓝英短猫咪形象设计

- 日期：2026-12-16
- 状态：已确认（用户选择方案 A：按照片重做坐姿定稿 + 全量重切）
- 上游设计：`docs/superpowers/specs/2026-12-16-huihui-rig-animation-design.md`（分层绑定架构与 8 套动作语义）
- 参考形象：用户提供的灰蓝英短幼猫照片（正面坐姿、蓝眼、灰毛、尾巴在画面右侧）

## 1. 意图

用户要求把灰灰（当前奶橘毛绒猫）的形象换成参考照片里的灰蓝英短幼猫。除外观外，游戏玩法、动画接口、触发时机与动作语义全部保持不变。

## 2. 目标与非目标

### 2.1 目标

- 以参考照片为形象来源，生成白底 1024 正面坐姿中性定稿：灰毛、蓝眼、圆脸、正面坐姿、双前爪并拢在身前、尾巴从身体右侧伸出。
- 用同一套 `tools/huihui_rig/` 管线重切 10 张 960×960 透明图层（tail / body / foot_left / foot_right / arm_left / arm_right / head_normal / head_happy / head_sleepy / spoon）。
- 表情头 happy（眯眼张嘴笑）与 sleepy（闭眼困倦）由新定稿的眉眼/嘴区域重绘合成，轮廓与 `head_normal` 完全一致。
- 前爪作为「手臂」参与举爪、合掌、挥爪、举勺；后脚掌作为 `foot_left` / `foot_right` 参与交替轻抬；尾巴在画面右侧摆动/下垂。
- 更新 `huihui_rig.dart` 枢轴与必要的旋转方向/幅度，使 8 套动作在新坐姿下语义清晰、无穿帮。

### 4.2.1 实施调整（2026-12-16 审查后定）

- 坐姿前腿较长：`arm_left` / `arm_right` 只切肘部以下前臂+前爪（约 y≥0.635），枢轴取肘点 `(0.37, 0.68)` / `(0.60, 0.68)`，避免举爪时越出 960 画布；`clap` 幅度 42°→18°，`eat` 右臂 104°→125°（配合新勺位），`sleepy` 右侧尾巴下垂改为正向 +12°，`happy` 跳跃幅度 0.07→0.05 防止耳尖超出画布。
- `matte()` 底部用「低梯度平滑」剥离贴地阴影并做 15px 闭运算补锯齿；边缘用内缩 5px 的绒毛色外扩去除白边；身体层用胸口绒毛映射补底（头下/臂下/脚下）并在两前腿间加腹部补片，尾巴不改写身体原像素。
- 更新 `tools/huihui_rig/` 的生成脚本与 README、raw 与预览图。

### 2.2 非目标

- 不改 `HuihuiPlayer` 对外接口、`HuihuiRigView` 渲染结构、任何一种游戏控制器/布局/音频/记录/进度。
- 不改 `docs/游戏模块/` 原始素材包。
- 不新增依赖，不引入运行时网络请求。

## 3. 方案选择

- **A（选定）按照片重做坐姿定稿 + 全量重切**：以照片为参考用 LocModel img2img 生成干净白底坐姿定稿和表情候选，再用现有切图脚本重切、重定枢轴。兼顾与照片的相似度、8 套动画可表达性及补底质量。
- B 保留站姿只换毛色/脸：改动小，但不是照片里的坐姿猫。
- C 直接照片抠图切层：地板光影/遮挡/非正方形导致补底与表情重绘质量差，不采用。

## 4. 设计

### 4.1 定稿与表情生成

- `tools/huihui_rig/gen_base.py` 增加新参考图输入（复制用户照片到 `tools/huihui_rig/raw/ref_cat.png`），准备 1024×1024 白底居中 init（等比缩放 + 白边填充）。
- 以参考照片 img2img 生成多组候选（不同 denoise/seed），从中选出一张保留灰毛、蓝眼、圆脸特征的正面坐姿白底定稿存为 `raw/base.png`。
- 用 `raw/base.png` 以中等 denoise 生成 happy / sleepy 表情候选并择优存为 `raw/face_happy.png`、`raw/face_sleepy.png`。
- 提示词与种子写入脚本/README 以便复现。

### 4.2 图层切分与枢轴

- `build_rig.py` 的区域常量按新定稿轮廓重设：头部（含耳）、身体（躯干+后腿）、画面左右前腿（arm）、画面左右后脚掌（foot）、右侧尾巴（tail）。被遮挡区域沿用邻近绒毛纹理克隆补底。
- 表情头仅混合眼部/嘴部椭圆区域，alpha 取自 `head_normal` 保证轮廓一致；`EYE_*` / `MOUTH_*` 按新脸部位置重定。
- 小勺改画在右前爪握持位置，随 `armRight` 抬到嘴边。
- `huihui_rig.dart` 更新 `HuihuiRigPivots`（root/body/head/tail/armLeft/armRight/footLeft/footRight/spoon）；`sleepy` 尾巴下垂方向按右侧尾巴改为正向旋转，必要时微调各片段幅度；动作语义、循环无缝、一次性收尾姿态不变。

### 4.3 验证

- `python tools/huihui_rig/build_rig.py` 生成预览；肉眼核对 10 层内容、叠回图（暖底/深底）、表情轮廓一致。
- `flutter analyze` 无问题；`flutter test --concurrency=1` 全绿（若因右侧尾巴调整 sleepy 断言方向，同步更新该断言并保留语义）。
- 验证资产体积与文件数不变（10 张 rig 图层，`test/games/games_assets_test.dart` 保持通过）。
- 构建 debug APK 供真机验收（可选但默认执行）。

## 5. 文件范围

- 修改：`tools/huihui_rig/{gen_base.py,build_rig.py,README.md}`、`tools/huihui_rig/raw/*`、`tools/huihui_rig/preview/*`、`assets/games/common/huihui/rig/*.png`、`lib/features/games/core/assets/huihui_rig.dart`（以及若必要的测试断言）。
- 新增：本设计文档、实施计划文档。
