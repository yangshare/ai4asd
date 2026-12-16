# ai4asd 灰灰分层绑定动画设计

- 日期：2026-12-16
- 状态：已定稿（设计对话确认：方案 A 保留毛绒灰灰外观，分层绑定 + Flutter 60fps 骨骼动画）
- 上游规格：`docs/superpowers/specs/2026-12-15-game-module-design.md` §2 AssetManager、§6.1–§6.5 各游戏灰灰动画使用点；`docs/superpowers/specs/2026-12-15-huihui-double-cat-jitter-fix-design.md`（被本设计取代其序列帧播放部分）
- 范围：仅重做灰灰动画的素材与播放器，覆盖 idle / walk / happy / encourage / clap / eat / sleepy / dance 8 套动作；不改玩法、判定、音频、记录、进度与各页面布局

## 1. 背景与问题

真机验收后灰灰动画仍有「闪帧 / 抽搐」与「调慢后像幻灯片」问题。对 `assets/games/common/huihui/` 现有 60 张序列帧做去重与像素统计后确认：

| 动画 | 帧文件数 | 去重后不同画面数 | 备注 |
| --- | --- | --- | --- |
| idle | 2 | 2 | 举爪/垂爪、尾巴高度、体型都不同 |
| walk | 8 | 2 | 两张交替 |
| happy | 8 | 7 | 一致性较好，但仅跳跃位移 |
| encourage | 6 | 4 | 外接框宽度 774/696/670px 跳变 |
| clap | 6 | 3 | 外接框宽度 846/611/631px 跳变 |
| eat | 10 | 2 | 两张交替 |
| sleepy | 8 | 2 | 两张交替，重心左右差约 34px |
| dance | 12 | 4 | 外接框宽度 660–724px、重心左右差约 15px |

根因不是帧率或帧数，而是**每帧都是独立生成的 AI 图**：构图、角色大小、姿势、轮廓都不一致。把帧间隔调快就是抽搐，调慢就是幻灯片；继续用 AI 补帧也无法保证同一角色逐帧一致。因此改为真正的分层绑定：保留当前毛绒奶橘猫外观，把一张干净定稿拆成可独立运动的零件，用 Flutter 以 60fps 连续变换驱动，动作语义由骨骼关键帧表达，粒子特效改程序绘制。

## 2. 目标与非目标

### 2.1 目标

- 8 套灰灰动画全部改为分层绑定 + 连续插值，60fps 平滑，不出现整幅换图造成的闪烁/抽搐/幻灯片感。
- 保留现有毛绒奶橘猫（灰灰）美术外观与配色。
- 保留动作语义：idle 呼吸、walk 迈步、happy 跳起举手、encourage 歪头挥手、clap 胸前合掌、eat 举勺吃东西、sleepy 打瞌睡、dance 摇摆跳舞。
- 保留 `HuihuiPlayer` 对外接口与现有触发时机（含 `afterAnimId`、一次性播完停末帧、循环、`TickerMode` 暂停、缺素材占位、未知动画占位并记日志）。
- 不新增第三方依赖；素材离线、纯本地生成。

### 2.2 非目标

- 不改任何游戏控制器、状态机、布局、点击热区、音频、事件记录、关卡进度。
- 不改统一壳 Welcome/Reward/Bye 覆盖层结构与暗色遮罩。
- 不改其他素材（背景、物品、UI、动物、音频等）。
- 不做表情中途切换/眨眼等额外彩蛋（表情只在动画切换时变化）。

## 3. 素材方案

### 3.1 总体形态

所有图层均为 960×960 透明画布、与同一套画布坐标对齐（沿用原序列帧画布规格），叠放即得到完整灰灰；零件绕各自枢轴做平移/旋转/缩放。输出到 `assets/games/common/huihui/rig/`：

| 文件 | 内容 | 父级 | 初定枢轴（归一化画布坐标） |
| --- | --- | --- | --- |
| `huihui_tail.png` | 尾巴（含尾根，位于身体后方） | 根 | (0.36, 0.74) |
| `huihui_body.png` | 躯干 + 肚皮 + 双腿主体 | 根 | (0.50, 0.94) |
| `huihui_foot_left.png` | 画面左脚掌 | 根 | (0.41, 0.86) |
| `huihui_foot_right.png` | 画面右脚掌 | 根 | (0.59, 0.86) |
| `huihui_arm_left.png` | 画面左手臂（含爪） | 根 | (0.335, 0.53) |
| `huihui_arm_right.png` | 画面右手臂（含爪） | 根 | (0.665, 0.53) |
| `huihui_head_normal.png` | 头 + 耳 + 脸：睁眼微笑 | 根 | (0.50, 0.47) |
| `huihui_head_happy.png` | 同轮廓头：眯眼张嘴笑 | 根 | (0.50, 0.47) |
| `huihui_head_sleepy.png` | 同轮廓头：闭眼困倦 | 根 | (0.50, 0.47) |
| `huihui_spoon.png` | 吃动画用的小勺（含一小口食物） | `armRight` | 相对右臂爪部固定偏移，常量写在 rig 模型 |

- 枢轴常量全部集中在 `huihui_rig.dart`；上表为初定值，实现时以中性定稿为基准微调，但坐标体系与字段不开放给外部。
- 三个表情头部必须来自同一基础头部，只改眼睛和嘴，轮廓/大小/位置完全一致（换表情不产生轮廓跳变）。
- `spoon` 仅 `eat` 动画显示（透明度 0 隐藏），其余动画不绘制。
- 渲染层级从后到前：`tail` → `body` → `footLeft` → `footRight` → `head` → `armLeft` → `armRight` → `spoon` → 程序特效（手臂在头之上，举起时可见且不穿帮）。

### 3.2 定稿与图层制作流程

1. **中性定稿**：用本机 LocModel（`flux-2-klein-4b`，参考 `docs/游戏模块/平板游戏素材包V1.0/assets/common/huihui/huihui_model_sheet.png` 与 `huihui_idle/huihui_idle_0001.png`）生成或 img2img 微调一张正面中性站姿：双臂自然垂在身体两侧、尾巴在画面左侧、睁眼微笑、纯白底、1024×1024；要求与现有灰灰同一角色（奶橘毛色、粉耳、大眼睛、腮红、肚皮奶白）。
2. **切图层**：Python + Pillow/numpy 脚本去白底（沿用 `postprocess_ai.py` 的四角 floodfill + 羽化思路），用人工定义的蒙版把定稿切成上表 6 个身体零件；图层边缘做 1–2px 羽化并保留 6–10px 重叠带防止转动露缝。
3. **补底**：被遮住的区域（手臂后面的身体、尾巴根后面的身体/肚皮、脚掌后面的身体底部、脖子下方）用 LocModel 蒙版重绘（`mask_image`）或同色绒毛纹理补全，使零件转动后不出现透明洞。补底只在身体层上做，不改变定稿外观。
4. **表情变体**：以定稿头部为底，用 LocModel 蒙版重绘仅眼睛+嘴区域，生成 `happy`（眯眼张嘴笑）与 `sleepy`（闭眼、小嘴/困倦）两个头部；校验三者轮廓一致（alpha 掩膜外差异近零）。
5. **小勺**：生成或绘制与画风一致的木勺 + 一小口橘色食物，透明底，输出为 `huihui_spoon.png`。
6. **预览校验**：脚本输出合成对照图（各零件分解图 + 叠回完整图 + 黑底/暖底检查接缝），并把动画姿态预览（HTML 或 PNG 拼图）供实现时调枢轴与幅度。

工具与中间产物放 `tools/huihui_rig/`（`README.md`、切图脚本、raw 定稿/变体、预览图），不打包进 APK；最终图层输出到 `assets/games/common/huihui/rig/`。

### 3.3 旧素材清理

- 从 `assets/games/common/huihui/` 删除 8 个序列帧子目录（60 张 PNG）与 `huihui_model_sheet.png`；`docs/游戏模块/平板游戏素材包V1.0/` 中的原始素材包与生成脚本保留不动。
- `pubspec.yaml` 的 assets 中，把 `assets/games/common/huihui/` 及 8 个帧子目录替换为 `assets/games/common/huihui/rig/`。
- `assets/games` 文件总数由 205 变为 154（删 61、加 10），对应更新 `test/games/games_assets_test.dart`。

## 4. 运行时架构

### 4.1 模块划分

| 文件 | 职责 |
| --- | --- |
| `lib/features/games/core/assets/huihui_rig.dart` | 纯 Dart：零件/表情枚举、`HuihuiPartPose` / `HuihuiRigPose`、枢轴与图层引用表、8 个动画片段定义（时长、循环、表情、按时间求姿态的函数）、特效规格；无 Flutter widget 依赖，可纯单测 |
| `lib/features/games/core/assets/huihui_rig_view.dart` | 渲染：按姿态把各图层 `GameAssetImage` 套 `Transform` 叠放，叠加 `HuihuiRigEffects`（`CustomPainter` 程序粒子）；根节点带 `ValueKey('huihui-rig-<归一化animId>')` |
| `lib/features/games/core/assets/huihui_player.dart` | 对外 `HuihuiPlayer`（构造签名不变）：ticker/动画切换/一次性完成与 `afterAnimId`/缺省占位/预解码；内部驱动 `huihui_rig_view` |
| `lib/features/games/core/assets/game_asset_resolver.dart` | 删除序列帧帧表与帧时长相关常量/方法（`huihuiFrameCounts`、`huihuiLooping`、`huihuiFrames`、`isHuihuiLoop`、`huihuiFrameDuration` 及两个 Duration 常量）；保留 `resolve` / `reportMissing` / 日志去重；`normalizeAnimId` 迁入 `huihui_rig.dart` |

### 4.2 绑定数据模型与变换

```dart
enum HuihuiPart { tail, body, footLeft, footRight, armLeft, armRight, head, spoon }
enum HuihuiFace { normal, happy, sleepy }

class HuihuiPartPose {
  final double dx, dy;        // 画布归一化偏移（相对 size）
  final double rotation;      // 弧度
  final double scaleX, scaleY;
  final double opacity;
}

class HuihuiRigPose {
  final HuihuiPartPose root; // 整体变换，枢轴为脚底地面点
  final Map<HuihuiPart, HuihuiPartPose> parts;
  final HuihuiFace face;
}
```

- 每个零件有一个固定枢轴 `p`（归一化坐标，乘 `size` 得像素）；该零件的局部矩阵为
  `T(p + (dx,dy)*size) · R(rotation) · S(scaleX, scaleY) · T(-p)`，然后以左上角为原点作用在整张 960×960 图层上。
- 整体（root）枢轴为脚底地面点 (0.50, 0.94)，用于跳跃、摇摆、弹跳等全身运动；各零件世界矩阵 = `root` 世界矩阵 × 零件局部矩阵（图层叠放与枢轴均在不同层级合成）。
- 除 `spoon` 外所有零件直接挂在 root 下；`spoon` 的父级为 `armRight`，世界矩阵 = `armRight` 世界矩阵 × `spoon` 固定局部矩阵（偏移/旋转常量定义在 rig 模型），因此举勺时小勺跟随右手。
- 姿态函数为纯函数 `HuihuiRigPose poseAt(Duration elapsed)`，由闭式公式（sin/cos + 缓动）计算，不依赖随机数；同一 `elapsed` 必得同一姿态。
- 每个片段元数据：`id`（归一化名如 `idle`）、`duration`、`loop`、`face`、是否可用 `afterAnimId`（沿用播放器逻辑）。通过 `huihuiClipFor(String animId)` 解析，支持 `huihui_` 前缀；未知动画返回 null。
- 片段时长与循环：

| 动画 | 时长 | 循环 | 表情 | 特效用 | 收尾姿态 |
| --- | --- | --- | --- | --- | --- |
| idle | 3.2s | 是 | normal | 无 | 无缝循环 |
| walk | 1.2s | 否 | normal | 无 | 回到中性站姿（接 idle 无跳变） |
| happy | 1.0s | 否 | happy | stars | 定格举双手欢呼 |
| encourage | 1.2s | 否 | normal | sparkles | 回到中性站姿 |
| clap | 1.1s | 否 | happy | flash | 回到中性站姿 |
| eat | 2.0s | 否 | happy | hearts | 回到中性站姿 |
| sleepy | 2.4s | 否 | sleepy | zzz | 定格犯困低头（后半段保持轻微呼吸） |
| dance | 1.2s | 是 | happy | notes | 无缝循环 |

### 4.3 8 套动画动作设计

- **idle（呼吸）**：身体以底部为轴纵向缓慢缩放（约 ±2.5%）并带约 1% 横向补偿；头部小幅上下浮动 ±1°–2° 摆动；尾巴 ±7° 左右轻摆；双臂 ±2° 微摆；脚不动；表情 normal。全周期正弦平滑，起止姿态与速度一致。
- **walk（迈步）**：两个步态周期（左右各一步）：脚掌交替抬起（上移约 3% 高度、绕踝关节 ±10°）；身体随步态上下弹动并左右轻摆 ±3°；双臂前后反向摆动 ±18°；尾巴 ±10° 摆动；头部轻点头；结束回到中性站姿。
- **happy（欢呼）**：先短促下蹲蓄力（身体纵向压至约 0.96，0–0.15s），随后向上跳起（整体上移约 7% 高度、0.15–0.65s），双臂从垂臂向两侧上方抬到约 120°，头部略微左右倾斜，尾巴快速摆动；0.65–1.0s 落地并保持举双手姿态；表情 happy；星星粒子在跳起后出现。
- **encourage（歪头挥手）**：头固定歪向一侧约 7° 并轻微晃动；画面右臂抬到约 110° 并左右挥动（约 2.5 个周期、摆幅 ±20°）；左臂轻摆；身体 ±2° 轻摇；表情 normal；闪光粒子在头部两侧交替出现。
- **clap（拍手 3 次）**：双臂绕肩向内旋转约 42° 到身前合拢位（两爪在身前相遇）再分开，完成 3 次击掌（每拍约 0.36s）；每次合掌时身体轻微下沉弹动、头部轻点；表情 happy；每次合掌瞬间在双爪之间绘制一次短暂黄色闪光。
- **eat（吃东西）**：0–0.6s 画面右臂带着小勺（`spoon` 显示）抬到嘴边、头部前倾约 4°；0.6–1.7s 做 2 次咀嚼（头部上下点动并小幅左右晃、小勺随头部轻动、笑脸张嘴）；1.7–2.0s 右臂放回并隐藏小勺；表情 happy；每次咀嚼飘出粉色爱心粒子。
- **sleepy（犯困）**：前半段 0–1.2s 头部向前下垂（下移约 3%、旋转约 7°）、身体下沉（纵向 0.95、整体微下移）、尾巴下垂约 12°、双臂放松；表情 sleepy；1.2–2.4s 保持睡姿并做极缓呼吸（约 ±0.8%）；蓝色 Zzz 粒子在 0.5–2.4s 期间向右上飘起，定格后不再绘制。
- **dance（跳舞循环）**：整体左右摇摆（横移约 ±4.5%、旋转 ±5°）叠加两倍频上下弹跳；双臂交替斜举（约 18° 身侧下垂 ↔ 约 100° 侧上举，一臂举时另一臂垂，随相位平滑交替）；头部反向轻倾 ±5°；尾巴摆动 ±12°；脚掌交替轻抬；表情 happy；蓝色音符粒子随节拍循环飘起。`poseAt(0)` 与 `poseAt(duration)` 一致（浮点误差 1e-6 内），循环无接缝。

实现时为每个片段编写纯函数；上表数值为设计目标，允许在真机/预览微调幅度、时长与拍点，但循环无缝、一次性收尾姿态、表情分配与动作语义不得改变。

### 4.4 特效绘制

- `HuihuiRigEffects` 用 `CustomPainter` 在同一画布坐标系（按 `size/960` 缩放）绘制简单矢量粒子，颜色沿用既有配色：星星/闪光/爆闪 `#FFD166`，音符与 Zzz `#7EB2E4`，爱心 `#F78296`。
- 粒子位置、缩放、透明度由动画时间/循环相位闭式计算（固定位置序列，无随机数），`IgnorePointer` 且不拦截手势；一次性动画在结束时不再绘制粒子（只留定格姿态），循环动画粒子随周期无缝循环。
- 特效不加载任何图片素材。

### 4.5 HuihuiPlayer 行为（对外不变）

- 构造参数不变：`animId`、`size`、`afterAnimId`、`key`。各游戏/首页/壳的调用点零改动。
- 内部持有单一 `Ticker`（`SingleTickerProviderStateMixin`）与一个 `ValueNotifier<Duration>`：每帧更新 elapsed 并用 `AnimatedBuilder` 只重建绑定视图子树；首次依赖就绪与切换动画时对 10 张图层执行 `precacheImage(ResizeImage(AssetImage(path), width: decodePx), ...)`（错误忽略）。
- 解码尺寸沿用 `_decodePx = (size * 1.5).round().clamp(256, 960)`，全部图层以 `GameAssetImage(cacheWidth: decodePx, gaplessPlayback: true)` 渲染。
- 切换规则：
  - `didUpdateWidget`：`animId` 变化 → 切到新片段（elapsed 归零）；否则若 `afterAnimId` 由空变非空且当前一次性片段已播完 → 切到 `afterAnimId`（保持既有 g1 S4→S6 行为）。
  - 循环片段：elapsed 对时长取模，ticker 持续运行。
  - 一次性片段：播到时长后定格在 `poseAt(duration)`；若 `afterAnimId` 非空，在帧后回调切到该片段；否则停止 ticker，不再调度新帧。
- 未知动画：`huihuiClipFor` 返回 null 时停止 ticker，调用 `reportMissing('huihui_<归一化名>')`（同一 ref 只记一次），渲染 `GamePlaceholder(ref: 'huihui_$_anim', width: size, height: size)`。
- 缺失图层：由 `GameAssetImage.errorBuilder` 渲染该层占位并 `reportMissing`，播放器不崩溃、其余图层照常显示。
- 表情切换只发生在动画切换时（一次性片段内部不换头部图层），避免轮廓跳变；`gaplessPlayback` 防止首帧空白。
- 页面被 `TickerMode(enabled: false)` 冻结时，与其他 Ticker 一样暂停（沿用现有行为，不另加逻辑）。
- 绑定视图根节点使用 `Stack(clipBehavior: Clip.none)`，各动作幅度设计为不超出 960 画布范围；整体用 `RepaintBoundary` 包裹减少重绘范围。

### 4.6 性能与内存

- 10 张 960×960 图层 PNG 总大小预计 2–4MB（相比旧 60 张约 48MB 显著下降）；按显示尺寸解码后单实例约 10 × (decodePx² × 4) 字节（如 size=300 → decodePx=450 → 约 8MB），远低于旧方案 100MB 图片缓存压力。
- 每帧只重建绑定视图（约 10 个 `Transform` + `GameAssetImage`），无图片重新解码；60fps 刷新在平板上开销很小。
- 素材生成与切图脚本不进 APK。

## 5. 测试与验收

### 5.1 新增 `test/games/huihui_rig_test.dart`

- 片段解析：8 套动画（含 `huihui_` 前缀）均解析成功；`idle`/`dance` 循环，其余一次性；时长均 > 0；未知动画返回 null。
- 循环无缝：`idle`/`dance` 的 `poseAt(0)` 与 `poseAt(duration)` 各零件数值在 1e-6 内一致；所有片段采样 0/25%/50%/75%/100% 姿态数值有限（无 NaN）。
- 连续无跳变：所有片段按 1/60s 步长采样，逐帧各零件角度/位移/缩放变化量低于阈值（阈值按幅度设定，能拦截单帧突跳）。
- 动作语义：happy 中段整体上移且双臂抬起、表情 happy；clap 双臂合拢角度峰值出现 3 次且表情 happy；eat 中段右臂抬向嘴部且小勺仅在 eat 可见、表情 happy；sleepy 表情 sleepy 且头部下垂/身体下沉、尾巴下垂；dance 半周期内左右臂高低互换且表情 happy；walk 左右脚交替抬起；encourage 右臂抬起并往复摆动（多次采样峰谷差明显）且表情 normal；idle 表情 normal 且姿态近似中性。
- Widget 测试（保留/重写原 `HuihuiPlayer` 用例）：
  - 未知动画显示 `GamePlaceholder`、调用 `reportMissing` 一次、ticker 停止（`transientCallbackCount == 0`）。
  - 一次性片段播完后若 `afterAnimId` 非空自动切换（如 `happy` + `afterAnimId: 'dance'`，pump 超过 happy 时长后出现 `ValueKey('huihui-rig-dance')`）；`didUpdateWidget` 修改 `afterAnimId` 的既有分支仍生效。
  - 一次性片段无 `afterAnimId` 时播完定格并停止 ticker。
  - 循环动画连续变化：idle pump 0ms 与 100ms 后某零件 `Transform.transform` 矩阵不同；图层 widget 无逐帧重建 Key 抖动。
  - 表情图层：`happy` 使用 `huihui_head_happy.png`，`sleepy` 使用 `huihui_head_sleepy.png`，`idle` 使用 `huihui_head_normal.png`。
  - 渲染参数：图层为 `ResizeImage` 且 width 等于 `(size * 1.5).round().clamp(256, 960)`；`gaplessPlayback == true`。
  - 小勺可见性：`eat` 渲染 `huihui_spoon.png`，`idle` 不渲染。

### 5.2 更新既有测试

- `test/games/game_asset_resolver_test.dart`：删除 `huihuiFrames` 帧数/帧时长测试与旧 `HuihuiPlayer` 测试（迁入 `huihui_rig_test.dart`）；保留 resolve/reportMissing/占位测试。
- `test/games/g1_screen_test.dart`：S6 用例改为断言仅 1 个 `HuihuiPlayer`、`animId == 'happy'`、`afterAnimId == 'dance'`、`GameCelebration` 存在；pump 超过 happy 时长再 pump 一帧后出现 `ValueKey('huihui-rig-dance')`，再 pump 100ms 后零件变换矩阵发生变化。
- `test/games/games_assets_test.dart`：`assets/games` 文件总数断言改为 154；将「灰灰 8 套序列帧帧数与路径齐全」替换为「灰灰绑定图层齐全」（校验 10 个 rig 图层文件存在，旧序列帧目录不再存在）。

### 5.3 回归与验收

- `flutter analyze` 无问题；`flutter test --concurrency=1` 全绿。
- 真机验收：
  1. 首页与 g1–g5 待机灰灰为连续慢呼吸 + 尾巴/头部轻动，无换图闪烁、无幻灯片感；
  2. 开场 walk 迈步后平滑接 idle；Reward dance 连续摇摆循环；Bye sleepy 打瞌睡后定格，Zzz 粒子不残留；
  3. g1 S6 只有一只灰灰，happy 跳起庆祝后接 dance 循环；g1 S4「听到啦」happy 播完定格举举手；
  4. g2 答对 clap 合掌 3 次、g4 喂食 eat 举勺咀嚼、g5 encourage 歪头挥手、g5 答对 happy 动作语义清晰；
  5. 家长锁打开后动画冻结、关闭后继续；未知动画/缺图层仍显示占位并写 `manifest_missing.log`，不崩溃。
- 构建 debug APK 成功，包体因移除旧序列帧明显减小。

## 6. 文件清单

### 6.1 新增

- `assets/games/common/huihui/rig/huihui_{tail,body,foot_left,foot_right,arm_left,arm_right,head_normal,head_happy,head_sleepy,spoon}.png`
- `lib/features/games/core/assets/huihui_rig.dart`
- `lib/features/games/core/assets/huihui_rig_view.dart`
- `tools/huihui_rig/`（生成/切图脚本、README、raw 与预览图）
- `test/games/huihui_rig_test.dart`

### 6.2 修改

- `lib/features/games/core/assets/huihui_player.dart`
- `lib/features/games/core/assets/game_asset_resolver.dart`
- `pubspec.yaml`
- `test/games/game_asset_resolver_test.dart`
- `test/games/g1_screen_test.dart`
- `test/games/games_assets_test.dart`

### 6.3 删除

- `assets/games/common/huihui/huihui_{idle,walk,happy,encourage,clap,eat,sleepy,dance}/` 下 60 张旧序列帧
- `assets/games/common/huihui/huihui_model_sheet.png`

不改：`lib/features/games/{g1..g5,home,core/lifecycle,core/widgets}` 中除上述播放器与 resolver 外的任何文件；`docs/游戏模块/` 原始素材包；音频与配置。
