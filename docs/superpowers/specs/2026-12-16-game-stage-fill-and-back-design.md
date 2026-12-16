# 游戏模块全屏自适应舞台与可见返回按钮设计

- 日期：2026-12-16
- 状态：已评审（设计对话确认：背景铺满 + 内容安全区居中；可见返回箭头轻点返回；跳过改为右上角 180×120 胶囊）
- 上游规格：`docs/superpowers/specs/2026-12-15-game-module-design.md`
- 范围：只改游戏模块（`lib/features/games/`）的舞台适配与返回/跳过入口，不改任何游戏玩法、状态机、配置或数据记录口径

## 1. 背景与问题

1. **左右黑边**：`GameStage` 固定 1920×1200（16:10）并 `BoxFit.contain` 居中，`Scaffold` 黑色背景填充剩余区域。在 16:9 平板/模拟器上左右各出现约 5% 宽的黑边；其他比例（3:2、4:3 等）同样出现留白。
2. **无法退出**：退出游戏模块的唯一入口是右上角 240×240 隐形热区长按 3 秒唤出家长面板，界面上没有任何提示，家长找不到出口，无法回到 ai4asd 训练首页做任务；子游戏内也没有回到游戏模块主页的入口。

## 2. 目标与非目标

### 目标

- 游戏模块任意横屏比例（16:9 / 16:10 / 3:2 / 4:3 等）铺满整个屏幕：无黑边、不拉伸变形、不裁切按钮与可点区域。
- 游戏主页与五个子游戏所有阶段常驻可见返回箭头，轻点即可退出：
  - 子游戏内 → 游戏模块主页 `/games`；
  - 游戏主页 → ai4asd 训练首页 `/`。
- Demo 阶段右上角显示与返回箭头等高的胶囊形「跳过」按钮。
- 保持现有玩法命中判定、控制器逻辑与数据记录不变，自动化测试全绿。

### 非目标

- 不改任何游戏的布局设计、素材、配置、状态机与事件口径。
- 不改为响应式重排各游戏元素的坐标（内容仍按 1920×1200 设计稿布局）。
- 不支持竖屏（沿用 `main.dart` 横屏锁定与沉浸式全屏）。
- 不新增家长设置面板、CSV 导出等游戏二期项。

## 3. 全屏自适应舞台

### 3.1 `GameStage` 动态舞台

- 设计高度固定 `designHeight = 1200`；舞台设计宽度按当前约束比例动态计算：
  `stageWidth = designHeight × (可用宽度 / 可用高度)`。
- 用等比缩放让 `stageWidth × 1200` 的舞台精确铺满整个屏幕（宽高比一致，无拉伸）；舞台坐标空间为 `stageWidth × 1200`。
- 典型宽度：16:9 → 2133.3，16:10 → 1920，3:2 → 1800，4:3 → 1600。
- 保留 `designWidth = 1920` 常量作为内容安全区宽度与既有 1920 坐标基准。
- `Scaffold(backgroundColor: Colors.black)` 可保留作极端异常兜底，但正常渲染时舞台铺满屏幕，不再可见黑边。

### 3.2 `GameScene` 内容与背景分层

新增共享布局组件 `GameScene`（`lib/features/games/core/stage/game_scene.dart`）：

- **背景层**：`Positioned.fill` 铺满整个 `stageWidth × 1200` 舞台。
  - 游戏画面：`GameAssetImage(bg, fit: BoxFit.cover)` 铺满（图片不足比例时居中裁切背景，不裁切内容）；
  - 游戏主页：暖色渐变铺满整个舞台。
- **内容安全区**：宽度 1920、高度 1200 的 `Stack`，水平居中于舞台；用 `FittedBox(fit: BoxFit.scaleDown)` 保证：
  - 舞台宽 `≥ 1920`（16:10 及以上宽度比例）：内容按 1:1 居中，左右多出的宽度由背景延展；
  - 舞台宽 `< 1920`（3:2、4:3 等较窄横屏）：内容整体等比缩小居中，不裁切、不溢出。
- **交互坐标系不变**：内容子树（含手势监听器、拖拽/点击处理）位于 1920×1200 的 `FittedBox` 子节点内，`event.localPosition`、`d.localPosition` 仍为 1920×1200 设计坐标；`G2Layout` / `G3Layout` / `G4Layout` 与各控制器无需改动。
- **全屏遮罩层**（可选参数 `veil` / `overlay`）：
  - `veil`：覆盖整个舞台（不止 90% 宽安全区）的纯色遮罩，用于 g1「拿给谁」白幕（`0xCCFFFFFF`）与 g3 暂停黑幕（`0xAA000000`）；
  - `overlay`：与内容安全区同一缩放坐标系（居中 1920×1200 `FittedBox`）的覆盖内容，用于上述两处遮罩上的居中内容（giver 照片/文字/继续按钮、g3「继续」按钮）。
- 游戏主页与每个游戏画面的根 `Stack` 改为：背景移入 `GameScene.background`，其余内容原样保留在 `GameScene.child` 的 1920×1200 `Stack` 中。

### 3.3 涉及页面与覆盖层

| 位置 | 改动 |
|---|---|
| `GamesHomeScreen`（`games_home_screen.dart`） | 渐变背景改为全屏 `background`；灰灰与五个入口保留在 1920×1200 安全区 `Stack`；新增左上角返回按钮 |
| `G1Screen`–`G5Screen` | 背景图移入 `GameScene.background`；其余 `Positioned` 内容与手势包装（`Listener` / `GestureDetector` / `TickerMode`）整体保留在安全区 `Stack` 内；g1 giver 遮罩、g3 暂停遮罩改为 `veil` + `overlay` |
| `GameShellScreen` 覆盖层 | Welcome / Reward / Bye 覆盖层位于完整 `stageWidth × 1200` 舞台（铺满遮罩、灰灰居中于屏幕中心）；Demo 跳过按钮改为右上角胶囊（见 §4.2）；返回按钮置于最上层 |
| `GameStage` 调用方 | 仅 `GameShellScreen`、`GamesHomeScreen` 及测试 |

### 3.4 异常与边界

- 背景素材缺失：沿用 `GameAssetImage` 占位与 `reportMissing` 日志，背景层仍铺满。
- 未知 `gameId`、配置装配失败：沿用原加载/重定向逻辑（黑屏兜底后 `go('/games')`）。
- 系统返回键：仍需 `PopScope(canPop: false)` 拦截，不响应。
- 前后台切换暂停/恢复：逻辑不变；删除原家长面板导致的 `_parentOpen` 特判（面板已移除）。

## 4. 可见返回按钮与跳过按钮

### 4.1 返回按钮 `GameBackButton`

- 新增 `lib/features/games/core/widgets/game_back_button.dart`。
- 视觉：120×120 设计像素正圆，白色 88% 不透明底（`0xE0FFFFFF`），轻微阴影；中心为灰色 `#6D6D6D` 的 `Icons.reply`（左弯箭头，与你提供的图标一致），图标尺寸 64；无文字、无长按进度。
- 定位：舞台坐标系左上角 `left: 24, top: 24`；`Key('game-back-button')`；`Semantics(button: true, label: '返回')`；复用 `GamePressable` 点击反馈。
- 显示范围：
  - 游戏主页 `/games`：常驻左上角；
  - 五个子游戏 `/games/:gameId`：所有阶段（加载完成后 Welcome / Demo / Trial / Reward / Bye，以及 g3 暂停态）常驻最上层，可点。
- 行为：**轻点即返回**——
  - 子游戏内：先停止游戏音频（`stopAll`）、恢复调度器，再 `context.go('/games')`；路由释放触发 `runtime.dispose()` / `lifecycle.dispose()`。中途退出不结算本局进度（`streak` 与 `progress` 不变，沿用原规格 §5.8）；已写入的事件保留。
  - 游戏主页：停止游戏音频后 `context.go('/')` 回到 ai4asd 训练首页。
- 原「右上角 240×240 隐形长按热区 + 最小家长面板」从游戏主页与统一壳移除；`parent_lock.dart` 仅保留 g3 左下角暂停使用的 `ParentGateHotspot`（含 `_RingPainter`），删除 `ParentLockHost` / `ParentPanel` / `_AdultButton` 及相关测试；g3 左下角长按 3 秒暂停与「继续」按钮保持不变。

### 4.2 Demo 跳过按钮

- 位置：舞台坐标系右上角 `right: 24, top: 24`（与左上角返回按钮对称）。
- 视觉：胶囊形，**180×120** 设计像素（与返回按钮高度一致），圆角 60；白色 88% 不透明底 + 轻微阴影；灰色 `#6D6D6D` 粗体文字「跳过」字号 40。
- 保留 `Key('game-skip-button')` 与 `lifecycle.skipDemo` 行为不变，仅调整显示位置与尺寸。

## 5. 测试与验收

### 5.1 自动化测试

- 新增 `test/games/game_stage_test.dart`：
  - 16:9（如 1280×720）：背景层尺寸等于整屏；1920×1200 内容安全区按高度缩放后水平居中（显示宽 1152、高 720、左右各留 64 由背景填充）；无布局异常；
  - 16:10（如 1280×800）：内容安全区铺满屏幕；
  - 4:3（如 1024×768）：背景铺满；内容安全区等比缩小居中（1024×640，上下各 64 为背景），无溢出异常。
- 更新/新增返回按钮用例：
  - `games_home` 页面：显示 `game-back-button`，轻点后导航到 `/` 且调用游戏音频 `stopAll`；不再存在 `parent-gate-hotspot` / 家长面板；
  - `GameShellScreen`：五个 gameId 均显示返回按钮；Welcome / Demo / Trial / Reward 阶段及 g3 暂停遮罩下均存在且可点；轻点后导航到 `/games`、停止音频；中途退出后进度与 streak 不变；
  - 原 `parent_lock_sheet_test.dart` 改为上述游戏主页返回按钮测试；`game_shell_test.dart` 中依赖家长面板的断言删除/替换；`parent_lock_test.dart`（`ParentGateHotspot` 本体）保持不变。
- 回归：`g1`–`g5` 屏幕测试在默认 800×600 与 1920×1200 下坐标/命中不变；`flutter analyze` clean、`flutter test` 全量通过。

### 5.2 真机验收

1. 16:9 平板/模拟器进入 `/games` 与五个游戏：画面铺满、左右无黑边、元素无拉伸变形、按钮完整可点；16:10 设备同样铺满；4:3 设备无黑边且内容等比缩小居中。
2. 游戏主页左上角返回箭头轻点回到训练首页 `/`；子游戏内任意时刻（欢迎、Demo、Trial、Reward、Bye、g3 暂停）轻点返回箭头回到游戏主页 `/games`，音频立即停止；系统返回键仍无反应。
3. Demo 阶段右上角显示 180×120 胶囊「跳过」，与左上角返回箭头等高协调，轻点跳过 Demo 正常进入 Trial。
4. g3 左下角长按 3 秒暂停/继续仍正常；原右上角长按热区不再出现家长面板。
5. `flutter analyze` 无问题、全部测试通过、debug APK 构建成功。

## 6. 文件清单

### 6.1 修改

- `lib/features/games/core/stage/game_stage.dart`：动态舞台宽度与铺满缩放；保留 `designWidth` / `designHeight`。
- `lib/features/games/core/stage/game_scene.dart`：新增（背景层 + 1920×1200 安全区 + 可选 veil/overlay）。
- `lib/features/games/core/widgets/game_back_button.dart`：新增可见返回按钮。
- `lib/features/games/core/widgets/game_skip_button.dart`：改为右上角 180×120 胶囊样式。
- `lib/features/games/home/games_home_screen.dart`：使用 `GameScene` 全屏渐变背景 + 返回按钮；移除 `ParentLockHost`。
- `lib/features/games/core/lifecycle/game_shell_screen.dart`：接入 `GameScene`（各画面内部已完成）、全屏覆盖层、返回按钮、跳过按钮新位置；移除 `ParentLockHost` 与 `_parentOpen`。
- `lib/features/games/g1..g5/*_screen.dart`：背景移入 `GameScene.background`，内容放入安全区，g1/g3 全屏遮罩改用 `veil` / `overlay`。
- `lib/features/games/home/parent_lock.dart`：仅保留 `ParentGateHotspot`（删除 `ParentLockHost`、`ParentPanel`、`_AdultButton`）。
- `test/games/game_stage_test.dart`（新增）、`parent_lock_sheet_test.dart`、`game_shell_test.dart`、`games_home_test.dart` 及受影响的游戏屏幕测试。

### 6.2 与旧规格的关系

本设计替代 `2026-12-15-game-module-design.md` 中：

- §5.1「1920×1200 固定舞台 contain 缩放 + 深色留边」→ 改为 §3 动态宽度舞台 + 全屏背景 + 1920 安全区；
- §5.6「右上角隐形长按 3 秒热区 + 最小家长面板」→ 改为 §4 可见返回箭头轻点返回；系统返回键拦截、g3 暂停热区、中途退出不结算进度等其余规则保持不变。
