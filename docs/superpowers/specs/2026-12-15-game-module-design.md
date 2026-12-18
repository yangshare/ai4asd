# ai4asd 平板游戏模块设计规格

> 2026-12-17 更新：关卡自动推进、levels 配置、progress.json 与 /games/:gameId 直达游戏已被 docs/superpowers/specs/2026-12-17-game-mode-selection-design.md 取代（改为 /games/:gameId 模式选择页 + modes 配置，每模式固定参数）。§6.x「关卡使用」保留作参数来源参考。

- 日期：2026-12-15
- 状态：已评审（设计对话确认：并入 ai4asd 作为子模块、架构方案 A 独立游戏子系统、全游戏核心玩法先跑通、各游戏全部配置关卡、本地事件记录 + 最小家长锁）
- 上游资料：
  - `docs/游戏模块/自闭症儿童平板游戏开发指导文档V1.0.docx`（下称「指导文档」）
  - `docs/游戏模块/平板游戏素材包V1.0/`（下称「素材包」，含 `assets/` 221 文件、`素材接入说明.md`、`素材清单核对表.md`、`assets/config/g1–g5.json`）
- 范围：在现有 ai4asd App 内新增「游戏模块」子系统，跑通 Home + 五个游戏（全部配置关卡）核心玩法 + 通用生命周期 + 最小家长锁 + 本地事件/进度记录；完整家长设置面板、CSV 导出、时长限制等后续补齐。

## 1. 背景与目标

指导文档定义了一款单机离线的平板横屏游戏应用：主界面 Home 有五个固定入口、五个点击式小游戏（g1 我想要 / g2 听指令小管家 / g3 泡泡轮流站 / g4 照顾灰灰 / g5 灰灰音乐会）、家长设置面板与全局会话/音频/数据/素材模块，并给出 8 条红线 R1–R8 与 4 个里程碑。素材包 V1.0（2026-12-15）已交付全部图片、音频与 5 份初始配置。

本期目标是在现有 ai4asd（Flutter + Riverpod + go_router 横屏 App）内实现该游戏模块的第一阶段可用版本：

- 家长/孩子从今日计划页进入游戏 Home，五个游戏入口固定；
- 五个游戏按指导文档第 4–8 章的状态机与规则均可完整游玩，各游戏全部配置关卡可自动推进；
- 公共骨架（GameCore 生命周期、配置驱动、AssetManager、AudioManager、DataStore、最小家长锁）齐备；
- 每道题按指导文档表 8 字段写本地事件记录，进度跨重启保留；
- 遵守红线 R1 离线、R2 无商业化、R3 单机、R4 锁横屏与拦截返回、R5 家长锁隔离、R7 零失败；R6（时长上限）与 R8（强退恢复）本期明确后置。

**成功标准**：

- 今日计划页「游戏」图标可进入 `/games`，Home 五个入口图标固定且都可进入对应游戏；
- 五个游戏所有配置关卡可连续游玩一轮并走完 Welcome→（Demo）→Trial→Reward→Bye 流程（g1 见 §6.1 的奖励映射）；
- 长按右上角 3 秒进入最小家长面板，可退出回训练首页；返回键在模块内无效；
- 每道题在 `documents/games/events/YYYY-MM-DD.json` 落一条表 8 字段事件；通关后进度写入 `documents/games/progress.json` 并在下次进入生效；
- `flutter analyze` 无问题、全部测试通过、debug APK 可构建。

## 2. 范围

### 2.1 本期交付

1. **入口与路由**：今日计划 AppBar 新增「游戏」图标 → `/games`；路由与页面（`/games/:gameId` 模式选择页、`/games/:gameId/:modeId` 游戏壳）见 2026-12-17-game-mode-selection-design.md；未知 gameId 回 `/games`；模块内拦截系统返回键；退出走家长锁。进入模块前停止现有训练音频。
2. **游戏 Home**：五个固定素材入口（`ui_home_icon_g1–g5@2x.png`）+ 右上角家长锁热区；进入后按指导文档的视觉风格设计（暖色背景 + 灰灰待机装饰），无文字阅读依赖。
3. **素材接入**：将素材包 `assets/` 整体复制为应用 `assets/games/`（`_tools/` 不入包）；`pubspec.yaml` 登记全部子目录；应用内配置副本按 §5.2 补充少量字段；素材包原目录与文档保持不动。
4. **GameCore**：五阶段生命周期（Welcome / Demo / Trial / Reward / Bye）统一壳、Demo 跳过按钮、Reward 固定 10 秒大强化、Bye 仪式；模块内零失败表现（无红叉、无错误警报音、无倒计时压力、无扣分）。
5. **配置驱动**：五个游戏关卡参数、素材映射、文案/语音映射全部从应用内 `assets/games/config/gN.json` 读取；写入 `GameConfigRepository`，为后续家长面板写回预留 `documents/games/config/` 覆盖层读取逻辑。
6. **AssetManager**：统一素材路径解析、灰灰序列帧播放器、缺图占位（带素材 ID 的纯色圆角块）与 `manifest_missing.log`（去重记录）、缺音静默跳过并记日志；不崩溃不白屏。
7. **AudioManager**：语音/音效/奖励曲三通道，默认语音音量 70、音效开；语音排队不打断；同一音效 300ms 去重；点灰灰重听当前题语音；切后台挂起/恢复；动物叫声走语音通道。
8. **DataStore**：每道题写表 8 字段本地 JSON 事件；`progress.json` 进度存储已取消，见 2026-12-17-game-mode-selection-design.md。
9. **最小家长锁**：模块所有页面右上角 240×240 设计坐标隐形热区，长按 3000ms 显示环形进度；完成后面板仅两个按钮「退出回 ai4asd 训练首页」「关闭」。
10. **五个游戏**（详见 §6）：
    - g1 我想要：S1–S6 全状态机，L1–L5，含 L4 数字倒计时等待、L5「不要」卡、D1 发声确认按钮（按配置默认关）、兑现人轮换；
    - g2 听指令小管家：S1–S3c 状态机，L1–L5 五类指令，点选+拖拽判定，重听、重说与微光提示；
    - g3 泡泡轮流站：T0–T4 + T3b，L1–L4，轮流戳泡泡、等待轮短歌、家长暂停/恢复；
    - g4 照顾灰灰：五步固定流程，L1–L4，滑动切线、拖锅上灶+进度条、长按吹气进度环、拖到嘴边；
    - g5 灰灰音乐会：A 模式（L1–L2，动物叫声 + 家长「答对了」按钮）与 B 模式（L3–L5，儿歌填词，按校准时间戳暂停）。
11. **测试与验收**：§7 的全部单测/Widget 测试/素材完整性测试；`flutter analyze` 干净；debug APK 可构建。

### 2.2 本期不做（后续里程碑）

- 完整家长设置面板及设置 UI：每日时长上限、单轮时长上限、手动关卡选择、语音音量/音效开关 UI、示范语音开关、发声确认按钮开关、流程图提示开关、兑现人/强化物照片录入、儿歌填词位置设置、重置数据；
- CSV 导出与表头/UTF-8 BOM；`vocal_note`/`note` 输入；
- 每日/单轮时长上限（R6）、剩余 1 分钟顶部倒计时条、60 秒无操作重示范、连续 3 次无操作提示家长、切后台超 30 秒冻结题目、强退/断电恢复原游戏原关卡原题号（R8）；
- 家长面板的「通过本关」按钮、手动跳级/降级、g2 降关建议卡片；
- 素材替换（真人语音、实拍强化物/头像照片、真实动物叫声、清唱儿歌）与家长面板入口；
- 音频转 mp3 打包（本期直接使用交付 wav）；
- 素材尺寸不符校验、完整异常/性能打磨（安装包大小、30 分钟稳定性、存储写满提示等）；
- 其它游戏的 B 模式扩展、多首儿歌管理与排序。

### 2.3 与指导文档的偏差记录

本期有意偏离或收窄指导文档之处，均以本文档为准：

1. **产品形态**：不新建独立 App，而是作为 ai4asd 的子模块；游戏 Home 由今日计划 AppBar 图标进入（指导文档写的独立应用 Home 由本模块内 `/games` 承接）。
2. **家长面板**：仅实现长按 3 秒家长锁与「退出/关闭」最小面板；表 5 全部设置项与表 12/20 等家长判定按钮后置。
3. **关卡推进**：已改为模式选择、不再自动推进（无关卡概念、每模式固定参数），见 2026-12-17-game-mode-selection-design.md；原规则见 §5.8。
4. **生命周期**：g1 的 S6 泡泡雨按表 4 统一为每道题 10 秒，最后一题 S6 结束直接 Bye（不再重复 Reward）；其余游戏为 Trial → Reward（10 秒）→ Bye。
5. **g4 L3 步骤 1**：素材包未提供食物指令语音，本期用屏幕文字「选〔食物名〕」+ 目标卡高亮提示替代；待产品补语音后接入。
6. **g3 家长暂停**：按指导文档 §6.3 保留左下角家长锁式长按 3 秒暂停 + 继续按钮，与右上角全局家长锁互不替代。
7. **g5 B 模式**：交付配置的 `gapAfterWord` 与关卡 `gapPerLine` 无法同时严格解释，且整句音频无逐字时间戳；本期在应用配置中新增 `gapPositions` 与每句 `charTimingsMs`（离线校准），按关卡每句填词位个数在字词边界暂停；原 `gapAfterWord` 字段保留但本期不参与判定。
8. **音频格式**：保持交付 wav 直接打包，不做指导文档 §9.4 的 mp3 转码。
9. **家长锁入口**：除 Home 右上角外，所有游戏页面同样保留右上角隐形长按热区，便于中途由家长退出。
10. **g3 无效戳**：单块平板屏幕无法识别物理点击者身份；T3「非回合者点击」按「当前回合输入锁定期（T3b 等待轮、泡泡淡入稳定前、爆裂动画期间）点击泡泡」实现——仅让泡泡左右晃动，无音效、无提示、无惩罚。

## 3. 术语

| 术语 | 含义 |
|---|---|
| 游戏模块 | `lib/features/games/` 下的独立子系统 |
| GameStage | 游戏模块专用舞台，按 1920×1200 设计坐标等比缩放 |
| 题（trial） | 一次可独立作答的任务单元，也是事件记录最小粒度 |
| 轮（round） | 一次进入游戏后的完整题序列：g1/g2 为 `trialsPerRound` 题，g3 为 10 个泡泡，g4 为一个五步流程，g5 A 为全部启用动物各一次、B 为一首歌 |
| 关卡（level） | 配置中的 L1–L5（g3/g4 实际配置到 L4，各游戏以自身 `levels` 数组为准） |
| 零失败 | 不出现红叉、错误警报音、倒计时数字压力、扣分/扣星；选错/超时只做温和重试或自动继续 |
| 最小家长锁 | 长按 3 秒的环形进度热区 + 「退出回 ai4asd 训练首页 / 关闭」面板 |
| 大强化 | Reward 阶段 10 秒奖励动画 + `sfx_reward_jingle.wav` |
| 灰灰 | 原创灰猫吉祥物，8 套 PNG 序列帧（12fps，960×960 素材） |

## 4. 入口、路由与模块布局

### 4.1 与现有 App 的集成

| 位置 | 改动 |
|---|---|
| `lib/features/today/today_screen.dart` | AppBar actions 增加 `IconButton`（`key: ValueKey('today-games-entry')`，`tooltip: '游戏'`，`Icons.sports_esports`）→ `context.push('/games')`；放在现有图标序列最前或「补练」之后均可，不改变其它按钮行为 |
| `lib/app/router.dart` | 新增 `GoRoute(path: '/games', ... GamesHomeScreen)`、`GoRoute(path: '/games/:gameId', ... GameModeSelectScreen(gameId))` 与 `GoRoute(path: '/games/:gameId/:modeId', ... GameShellScreen(gameId, modeId))`（路由与页面见 2026-12-17-game-mode-selection-design.md）；**不**包裹现有 `_ParentGated` 算术门禁 |
| `pubspec.yaml` | assets 增加 `assets/games/` 下所有含文件的目录（含 `config/`、`common/ui/`、`common/sfx/`、`common/voice/`、`common/huihui/` 及其 8 个动画子目录、`g1/bg|items|givers/`、`g2/bg|items|containers/`、`g3/`、`g3/avatars|bubbles/`、`g4/bg|foods|tools/`、`g5/bg|animals|animals/sounds|songs|hints/`）；不引入新依赖 |
| 音频共存 | 进入 `/games` 时调用现有 `audioServiceProvider` 的 `stopBgm()` 与 `stopQuestion()`；退出模块/`GameShell` dispose 时停止游戏音频；不自动恢复训练音频 |
| 横屏/全屏 | 沿用 `main.dart` 已有的 `SystemChrome` 横屏锁定与沉浸式模式，不改动 |
| 返回键 | `/games`、`/games/:gameId` 与 `/games/:gameId/:modeId` 三页均以 `PopScope(canPop: false)` 拦截系统返回与返回手势（见 2026-12-17-game-mode-selection-design.md），不响应、不退出；退出只能通过家长锁面板按钮 |

### 4.2 模块目录结构（新增，位于 `lib/features/games/`）

```
lib/features/games/
  home/
    games_home_screen.dart        # 五入口 Home + 家长锁热区
    parent_lock.dart              # 长按 3 秒环形进度组件 + 最小家长面板
  core/
    config/
      game_settings.dart          # 表 5 默认值模型（本期只读）
      g1_config.dart … g5_config.dart
      game_config_repository.dart # 读取 bundled/覆盖配置、容错默认
    assets/
      game_asset_resolver.dart    # 配置引用 → 实际 asset 路径
      game_asset_image.dart       # 图片加载 + 缺图占位
      huihui_player.dart          # 灰灰 8 套序列帧播放器（12fps）
    audio/
      game_audio.dart             # 三通道抽象接口
      audioplayers_game_audio.dart# audioplayers 实现（voice/sfx/reward 三播放器）
    data/
      game_event.dart             # 表 8 字段模型 + JSON 编解码
      game_data_store.dart        # 事件落盘 documents/games/events/YYYY-MM-DD.json
      game_progress.dart          # 每游戏当前关卡 + streak
      game_progress_store.dart    # 读写 documents/games/progress.json
    lifecycle/
      game_scheduler.dart         # 可注入调度器（生产 Timer，测试手动推进）
      game_lifecycle.dart         # Welcome/Demo/Trial/Reward/Bye 枚举与通用控制器
      game_shell_screen.dart      # 统一壳：加载配置、阶段切换、家长锁、生命周期
    stage/
      game_stage.dart             # 1920×1200 设计坐标 letterbox
    widgets/
      game_praise_button.dart     # 家长「答对了」/「继续」按钮样式
      game_placeholder.dart       # 缺图占位块
      game_skip_button.dart       # Demo 跳过按钮
    games_providers.dart          # Riverpod providers（config/audio/data/progress）
  g1/g1_controller.dart, g1_screen.dart
  g2/g2_controller.dart, g2_prompt_builder.dart, g2_screen.dart
  g3/g3_controller.dart, g3_screen.dart
  g4/g4_controller.dart, g4_screen.dart
  g5/g5_controller.dart, g5_screen.dart
```

设计原则：

- **纯逻辑控制器**：五个游戏的规则、状态机、判定与事件产出放在各自 `*_controller.dart`（纯 Dart，可独立单测），依赖注入 `GameScheduler`、`GameAudio`、`GameConfig`、`GameDataStore`、`GameProgressStore`；不直接引用 `BuildContext`、`Image.asset` 或真实 `DateTime.now()`。
- **薄 UI**：`*_screen.dart` 仅把控制器状态映射为 `GameStage` 内的视觉与手势，把手势坐标换算回设计坐标/素材本地坐标后交给控制器。
- **时间与异步可测**：所有延时通过 `GameScheduler.schedule(Duration, callback)`；音频播放完成以 `Future`/回调进入控制器；测试用假调度器与假音频实现同步推进。
- **模块隔离**：游戏模块不依赖 `lib/features/training` 与 `lib/content`；除入口路由与停止音频外不修改现有训练逻辑。

### 4.3 素材复制与配置副本

- 将 `docs/游戏模块/平板游戏素材包V1.0/assets/` 下全部内容（`common/`、`config/`、`g1/`…`g5/`，221 文件）复制到 `assets/games/`，保持目录结构与文件名不变；**不**复制 `_tools/`；`docs/` 下原素材包保持只读原样。
- 配置路径约定：配置中形如 `g1/bg/g1_bg_home.jpg`、`g5/songs/star_l01.wav` 的字段相对 `assets/games/`；仅文件名（如 `voice_g1_ask_01.wav`、`sfx_correct.wav`、`ui_hourglass@2x.png`）按 §5.3 规则解析到 `common/` 下。
- 应用内 `assets/games/config/*.json` 在交付配置基础上做如下**唯一允许的补充**（其余字段原样保留）：

| 文件 | 补充字段 | 说明 |
|---|---|---|
| `g1.json` | 每个 `levels[]` 增 `demoVoice`；L1 `demo: true`（原 `false`）并增 `demoVoice: "voice_g1_demo_pick.wav"` | 交付配置已完整（`trialsPerRound`、`levels[].pass` 等）；Demo 讲解见下 |
| `g2.json` | `trialsPerRound: 4`；每个 `items[]` 增 `voiceKey`、`colorKey`；新增 `askTexts`（17 个 `askVoices` 键 → 中文显示文本，文本同素材包 `voices.json`）；每个 `levels[]` 增 `demoVoice` | `voiceKey`：apple/banana/car/ball/block；`colorKey`：red/green/yellow/blue/colorful。指令键由模板 + 字段拼接后查 `askVoices`/`askTexts` |
| `g3.json` | `bg: "g3/bg_fallback_sky.jpg"`；每个 `levels[]` 增 `sway`（L1=40，L2=60，L3=70，L4=80，单位设计像素）与 `demoVoice` | 背景使用素材包备用天空图；`sway` 为泡泡水平摆幅 |
| `g4.json` | 每个 `levels[]` 增 `demoVoice` | L3 指令语音缺失按 §2.3 决策处理 |
| `g5.json` | 顶层 `gapPositions: {"1":[4],"2":[2,4],"3":[2,4,5]}`；每句 `lines[]` 增 `charTimingsMs`（长度 = 该句文字字数 + 1，首个 0、末尾音频总时长 ms、单调递增，由离线校准脚本生成）；每个 `levels[]` 增 `demoVoice` | `gapPositions` 为「每句填词位个数 → 在句内第 N 个字后暂停」的位置表（按位置升序，均 ≥1 且 < 字数）；`charTimingsMs[i]` 为第 i 个字唱完时刻 |

- `levels[].demoVoice` 为 Demo 讲解语音文件名（仅文件名，按 §5.3 规则解析到 `common/voice/`），Demo 阶段先播该讲解再播本关原有演示动画；缺省空串表示无讲解（只播动画），受 `GameSettings.demoVoiceEnabled` 控制；各关语音映射见 `docs/superpowers/specs/2026-12-16-game-demo-narration-design.md` §4。

## 5. 全局骨架设计

### 5.1 GameStage

- 设计基准坐标系 1920×1200（16:10），所有布局尺寸、判定区域、动画位移均按设计坐标书写。
- `GameStage` 使用 `FittedBox(fit: BoxFit.contain)` 等比缩放到实际屏幕并居中，剩余边用深色纯色背景填充；不裁切内容。
- 触摸坐标统一换算到 1920×1200 设计坐标（用 `RenderBox` 全局变换 + 缩放比例），再交给命中判定。
- 页面根为 `Scaffold(backgroundColor: Colors.black, body: GameStage(...))`，无 Material AppBar、无文字阅读依赖（文本仅用于语音同步高亮与家长面板）。
- 模块内全局单指针保护（手掌误触/多点触控）：一次只跟踪首个落下的指针，多指同时落屏仅一次有效响应；同一控件 300ms 内重复触发去重。所有可点元素按下态视觉反馈在 100ms 内出现（缩放/高亮即时响应 `onTapDown`）。

### 5.2 配置模型与加载

- `GameConfigRepository.load(gameId)`：
  1. 若 `documents/games/config/{gameId}.json` 存在且可解析，优先使用（为后续家长面板写回预留）；本期不主动写入该目录；
  2. 否则读取 `assets/games/config/{gameId}.json`；
  3. 解析失败/字段缺失：使用模型内默认值补齐并调用 `debugPrint` + 写入 `documents/games/game_error.log`（每条错误一行）；如整份文件不可读，则使用内置最小默认配置（每游戏 L1 关卡参数、题数与默认素材路径；缺失素材按占位/静音处理），保证仍能进入界面而不崩溃、不白屏。
- 模型为强类型类（每游戏一个 `*Config` + `*LevelConfig`），`fromJson` 宽松解析（未知字段忽略、类型不符/缺失回落默认值）。
- 关键默认值（配置缺失时）：`trialsPerRound=4`、`waitSeconds=3`、`timeoutSeconds=10`、`bubblesPerRound=10`、`boilSeconds=3`（配置值夹在 1–8）、`blowHoldMs=1500`、`waitSongSeconds=5`。
- 已取代：关卡以 `levels` 数组顺序为准，当前关卡由进度存储的 id 匹配；找不到时回退到 `levels.first`。现改为 `modes` 配置、`modeById` 找不到回退 `modes.first`，见 2026-12-17-game-mode-selection-design.md。

### 5.3 AssetManager

- `GameAssetResolver.resolve(String ref)` 返回相对 `assets/` 的 key（供 `Image.asset`/`audioplayers AssetSource` 使用）：

| `ref` 形态 | 解析结果 |
|---|---|
| 已以 `assets/` 开头 | 去重后直接使用 |
| 含 `/`（如 `g1/bg/x.jpg`、`g5/songs/star_l01.wav`、`g3/bg_fallback_sky.jpg`） | `assets/games/{ref}` |
| 仅文件名，以 `voice_` 开头 | `assets/games/common/voice/{ref}` |
| 仅文件名，以 `sfx_` 开头 | `assets/games/common/sfx/{ref}` |
| 仅文件名，以 `ui_` 开头 | `assets/games/common/ui/{ref}` |
| 其它 | `assets/games/{ref}` |

- 灰灰序列帧：`huihuiFrames(animId)` 生成 `assets/games/common/huihui/{animId}/{animId}_NNNN.png`；帧数固定如下（来自指导文档表 9）：`idle 2（循环）`、`walk 8`、`happy 8`、`encourage 6`、`clap 6`、`eat 10`、`sleepy 8`、`dance 12`，统一 12fps，一次性动画播完停在末帧（`idle` 循环）。
- 图片加载统一走 `GameAssetImage(ref, width/height, fit)`：
  - 正常：`Image.asset(resolved, errorBuilder: ...)`；
  - 缺图/解码失败：渲染纯色圆角占位块（带素材 ID 小字，仅开发/占位可见）并调用 `AssetManager.reportMissing(ref)`；
  - `reportMissing` 写入 `documents/games/manifest_missing.log`（每路径只写一次，行格式 `缺失素材: {ref}`），并 `debugPrint`。
- 音频缺失/播放抛异常：由 `AudioManager` 捕获并 `reportMissing(ref)`，返回已完成的播放结果（不阻塞状态机）；模块任何素材问题都不得抛到 UI 导致崩溃或白屏。
- 素材尺寸校验（表 22 规格）与裁切校验本期不做，列入后续打磨。

### 5.4 AudioManager

- 接口 `GameAudio`（生产实现 `AudioplayersGameAudio` 使用 3 个独立 `AudioPlayer`：`voice`、`sfx`、`reward`；测试用 `FakeGameAudio`）：
  - `Future<void> playVoice(String ref, {bool queue = true, bool interrupt = false})`：语音通道；`queue=true` 时若正在播语音则排队依次播放、不打断；`interrupt=true` 用于切换场景/退出时立即停止当前并清空队列；返回该条语音播完的 Future（资源缺失时立即完成）；
  - `Future<void> playVoiceSegment(String ref, {required int startMs, int? endMs})`：供 g5 B 模式按毫秒区间播放/暂停/续播同一句音频；返回该区间播放结束或暂停点到达的 Future（资源缺失立即完成）；
  - `Future<void> playSfx(String ref, {bool bypassDedupe = false})`：音效通道；同一 `ref` 距上次播放 <300ms 时忽略并立即返回；支持重播上次音效接口 `replayLastSfx()`（供后续使用，本期仅实现方法）；
  - `Future<void> playReward(String ref)`：奖励曲通道，音量跟随语音音量；
  - `void stopVoice()`、`void stopAll()`、`void replayLastVoice()`、`Future<void> pauseAll()`、`Future<void> resumeAll()`、`Future<void> dispose()`；
  - 音量：语音通道（含奖励曲、g5 动物叫声）默认 0.70，音效通道默认 1.0；`setVoiceVolume(int 0..100)`、`setSfxEnabled(bool)` 由 `GameSettings` 初始化并在后续家长面板接入；g5 动物叫声另受 `animalSoundsEnabled`（默认 true）控制；
  - `lastVoiceRef` 记录最近一次语音，`replayLastVoice()` 重播之；点灰灰重听只重播、**不**改变当前题记录的 `prompt`。
- 播放完成通过 audioplayers 的 `onPlayerComplete`（或超时兜底）驱动；`stopVoice` 应让未完成 Future 正常结束而不抛异常。
- 三个播放器统一使用不申请 Android 音频焦点的 `AudioContext`（`AudioContextConfigFocus.mixWithOthers` / `AndroidAudioFocus.none`）：否则 `sfx`/`reward` 与 `voice` 同时播放时会互相抢焦点，导致被抢的通道被 audioplayers 暂停且不恢复（表现为「答对了」语音与重复叫声、g5 B 模式续播儿歌、模式名语音被音效打断无声）。
- 应用生命周期：`GameShellScreen` 监听 `AppLifecycleState.paused/hidden/resumed`，分别调用 `pauseAll()`/`resumeAll()`；切后台期间不推进游戏调度器（调度器可暂停，回前台继续）。
- 音效开关关闭时（本期固定为开）所有 `playSfx` 与动物叫声静默但流程照常；语音音量设置直接作用于 voice/reward 播放器。

### 5.5 GameCore 生命周期

| 阶段 | 进入动作 | 结束条件 | 说明 |
|---|---|---|---|
| Welcome | 播 `huihui_walk`（8 帧一次，播完转 `huihui_idle` 循环）；播 `voice_com_hello` | 问候语音播完（语音缺失时固定 3 秒） | 无输入，不可跳过；背景为当前游戏场景（或 Home 暖色背景） |
| Demo | 先播本关讲解语音 `demoVoice`（受 `demoVoiceEnabled` 控制；空/关闭/缺失时直接播动画）→ 播本关原有演示动画与任务音（下节）；左上角显示小号「跳过」按钮 | 讲解与动画脚本播完（约 6–12 秒）或点「跳过」 | g1 当关卡 `demo=false` 时直接跳过本阶段（当前 L1–L5 均为 `true`）；点击「跳过」立即进入 Trial；讲解期动画状态不动 |
| Trial | 进入游戏控制器，开始本轮题目循环 | 本轮题目全部完成（见 §6） | 各游戏状态机内部流转 |
| Reward | 播 `huihui_dance`（12 帧循环）+ 程序粒子（泡泡雨/礼花）+ 奖励曲 `sfx_reward_jingle.wav`（10.00 秒） | 固定 10 秒计时结束（含音频 10 秒或计时兜底） | 不可跳过；结束后进入 Bye；**g1 不使用本阶段**（见 §6.1） |
| Bye | 播 `huihui_sleepy`（8 帧一次）+ 再见语音 + 屏幕最后 500ms 渐暗 | 再见语音播完（缺失时固定 3 秒） | 再见语音默认 `voice_com_bye.wav`；g4 用 `voice_g4_end_01.wav`；结束后回 `/games` Home |

- Demo 脚本（顺序式：先讲解后动画；不写事件、不修改进度与计数；全部使用已交付素材）：
  - **公共**：进入 Demo 后先由 `playDemoNarration` 播当前关卡 `level.demoVoice`（`lib/features/games/core/lifecycle/demo_narration.dart`；受 `GameSettings.demoVoiceEnabled` 控制）；`demoVoice` 为空、开关关闭或语音资源缺失时立即回调进入动画。讲解期间 Demo 场景的初始静态画面保持可见，定时动画与帧切换不推进。讲解播完后按各游戏下述脚本播原有演示动画与任务音，动画结束统一走 `cancelDemo()` 再进入 Trial；不再固定 5 秒。各控制器以 `_demoGeneration` 代际过滤取消/重入后的迟到回调。
  - **g1**（`demo=true` 时，当前 L1–L5 均为 `true`）：随机一张物品卡脉冲高亮（L5 演示选项为 `choices-1` 张随机物品卡 + 「不要」卡；L4 Demo 在讲解与提问期（`demoLabel == null`）显示与 Trial 共用的等待画面——全屏深色蒙版 + 居中大数字 `wait`，出现示范文字「我想要〔label〕」后隐藏等待画面、露出卡片与文字，见 §6.1 S2W）。讲解播完播 `askVoice` → 播完播该物品 `voice` 并同步文字「我想要〔label〕」→ 播完停 800ms 结束（约 +3.0–3.2 秒）；`demoVoiceEnabled=false` 时 +800ms 显示文字、+3000ms 结束且不播任何语音；
  - **g2**：显示本关布局，目标物品卡脉冲；讲解播完播本关指令语音一遍（`demoVoiceEnabled=false` 时 +800ms 直接出幽灵手指），语音播完后叠加幽灵手指示意动画——`drag=true` 时从目标物品拖到目标区域（1800ms），`drag=false` 时在目标物品上轻点（1200ms），随后停 600ms 结束；L4 顺序题依次演示两段拖拽（第一件 1800ms + 间隔 200ms + 第二件 1800ms + 停 600ms，共 4400ms），目标卡脉冲跟随当前步；无可用题时 +2000ms 结束；
  - **g3**：显示当前关卡头像区，当前头像放大高亮（`cue` 含 `arrow` 时显示箭头）；讲解播完 +1000ms 幽灵手指出现，+1800ms 示意泡泡爆裂（不计数），+3000ms 结束；
  - **g4**：讲解播完，流程图五枚图标按 select→cut→cook→blow→feed 依次点亮（每 600ms 推进一枚：+600/+1200/+1800/+2400），+3000ms 第一张食物卡脉冲，+4000ms 结束；
  - **g5 A**：显示启用动物卡，第一只动物卡脉冲高亮，右下角「答对了」按钮脉冲；讲解播完播第一只启用动物叫声（受 `demoVoiceEnabled` 与 `animalSoundsEnabled` 控制），+500ms 切 call 帧、+1100ms 切回、+2400ms 结束；**g5 B**：显示第一句歌词文字与 hint 图，提示图与右下角「答对了」按钮同时脉冲（演示态不可点），讲解播完 +2400ms 结束。
- 阶段切换不硬切：任何阶段内部的动画（如泡泡爆裂、物品飞入）播完后再进入下一阶段。

### 5.6 最小家长锁与返回键

- `ParentGateHotspot` 组件：
  - 位置：设计坐标右上角 `Rect.fromLTWH(1680, 0, 240, 240)` 半透明不可见（无描边/无图标）；
  - 手势：`onLongPressStart` 启动 3000ms 计时并在热区中心显示环形进度（半径约 120 设计像素，进度随时间线性增加）；松手/取消时中断计时并隐藏进度；满 3000ms 触发解锁回调；
  - 计时与进度通过 `GameScheduler`/Ticker 实现，测试可用假调度器推进。
- 解锁回调：
  - Home 与各游戏页（默认）：暂停游戏调度器与音频，并用 `TickerMode(enabled: false)` 冻结页面动画，弹出最小家长面板（成人风格深色/大字）：
    - 标题「家长操作」；
    - 按钮一「退出回 ai4asd 训练首页」：关闭面板 → 停止游戏音频 → `context.go('/')`；
    - 按钮二「关闭」：关闭面板 → 恢复 `TickerMode`、游戏调度器与音频（若来自暂停状态则继续）。
  - 无其它设置项、无关闭热区穿帮。
- 系统返回键：`/games`、`/games/:gameId` 与 `/games/:gameId/:modeId` 三页外层 `PopScope(canPop:false, onPopInvokedWithResult: (_) {})`（三页 PopScope 见 2026-12-17-game-mode-selection-design.md）；不弹提示、不退出。
- 未知 `gameId`：`GameShellScreen` 在首帧后 `context.go('/games')`，不显示错误页。

### 5.7 DataStore：事件与进度

- 数据目录：`documents/games/`（由 `path_provider` 的应用文档目录 + `/games` 拼接；通过 provider 注入方便测试）：
  - 事件：`documents/games/events/YYYY-MM-DD.json`（本地日期）；
  - 进度：`documents/games/progress.json`；
  - 日志：`documents/games/manifest_missing.log`、`documents/games/game_error.log`。
- 事件模型（字段名、顺序与指导文档表 8 一致；每道题一条，JSON 数组追加）：

```json
{
  "ts": "2026-12-20T15:30:21",
  "game": "g1",
  "level": "L2",
  "trial": 3,
  "stimulus": "bubble",
  "result": "independent",
  "prompt": 0,
  "vocal": true,
  "vocal_note": "",
  "duration_ms": 8200,
  "giver": "妈妈",
  "note": ""
}
```

  - `ts`：本地时间 ISO 8601 到秒（`YYYY-MM-DDTHH:MM:SS`，不带时区与毫秒），由注入的 `DateTime Function()` 生成（复用 `core/clock.dart` 的 `nowProvider` 模式）；
  - `game`：`g1`–`g5`；`level`：`L1`–`L5`；
  - `trial`：本轮题号从 1 起（口径见 §6 各游戏）；`stimulus`：题目内容标识（口径见 §6）；
  - `result`：`independent` / `prompted` / `incorrect`；`prompt`：0–3 整数；
  - `vocal`：等待期是否发生发声事件（仅 g1、g5 为 true，其余游戏恒 false）；`vocal_note`：本期恒空串；
  - `duration_ms`：本题从出题到作出有效作答的毫秒数（口径见 §6）；
  - `giver`：仅 g1 填写兑现人称呼，其余恒空串；`note`：本期恒空串。
- 写入规则：先读当天文件（不存在则视为空数组）→ 追加 → 原子写回（先写临时文件再重命名，失败则直接覆盖写并记日志）；所有 I/O 异常被捕获并写 `game_error.log`，不阻塞游戏流程。
- 本期不做 CSV 导出（后续读取同一份 JSON 生成）。

**进度存储** `progress.json`：

```json
{
  "g1": { "levelId": "L2", "streak": 2 },
  "g2": { "levelId": "L1", "streak": 0 }
}
```

- 每游戏两项：`levelId`（当前关卡）与 `streak`（仅 g1 用于连续独立正确计数；其余恒 0）。
- 首次进入无记录 → `levels.first`、`streak=0`；文件损坏/字段缺失 → 回退默认并记日志。
- 每轮结束写入一次（同时写入 streak 更新后的值）；读取 API 为 `load(gameId)`，写入 `save(gameId, progress)`。

### 5.8 已取代：关卡推进

- 进入游戏读取该游戏进度得到当前关卡；每轮 Trial 全部结束后，按下列规则判定是否过关：
  - **g1**：按当前关卡配置的 `pass.type`：
    - `streak`：本轮每道题 `result==independent` 时 `streak+1`，出现 `prompted/incorrect` 则 `streak=0`（中途退出不结算、不改变 `streak`）；`streak >= pass.count` 即过关；过关后 `streak=0`；
    - `vocal_or_calm`：本轮任一道题 `vocal==true`，或本轮全部 `trialsPerRound` 题完成，即过关；
    - `parent_judge`：本轮完成（走完所有题目，含「不要」卡重开后的继续作答）即过关（后续由家长面板手动判定替代）。
  - **g2–g5**：无 `pass` 配置，完成一整轮即过关。
- 过关：推进到 `levels` 数组中的下一关；已是最后一关则保持最后一关。未过关：保持当前关卡（保留 streak）。
- 完整轮结束：先写进度再进入 Reward/Bye（g1 在最后一题 S6 后直接 Bye）。
- 本期无手动选关；后续家长面板通过配置/进度存储覆盖本规则。

### 5.9 GameSettings 默认模型（表 5）

`GameSettings` 不可变模型按指导文档表 5 建好全部默认值（本期只读，无 UI，后续面板读写并持久化）：

| 字段 | 默认值 | 本期使用情况 |
|---|---|---|
| `dailyLimitMinutes` | 20 | 未使用（R6 后置） |
| `roundLimitMinutes` | 8 | 未使用（R6 后置） |
| `voiceVolume` | 70 | 已用：AudioManager 语音/奖励/动物叫声音量 = 0.70 |
| `sfxEnabled` | true | 已用：AudioManager 音效通道总开关 |
| `animalSoundsEnabled` | true | 已用：g5 动物叫声走语音通道并受该开关控制（默认 true，无 UI） |
| `demoVoiceEnabled` | true | 已用：Demo 演示语音开关（关闭时不播 Demo 语音，动画与演示继续） |
| `vocalConfirmButton` | `false` | g1 以 `config.vocalConfirmButton` 为准（交付默认 false） |
| `flowChartEnabled` | `true` | g4 以关卡 `flowChart` 配置为准（`on` / `half_then_off`） |
| `levelSelection` | `auto` | 已删除，见 2026-12-17-game-mode-selection-design.md |
| `givers`/`reinforcers`/`songGap`/`resetData` | 见配置/空 | 面板与数据录入后置 |

## 6. 五个游戏详细规格

### 6.0 通用规则

- 所有游戏遵守：零失败、单指针保护与 300ms 防抖、按下态反馈 ≤100ms、点击灰灰重听当前题语音（不改变 `prompt`，不写事件）。
- 控制器状态机负责规则与事件；界面按状态渲染。所有等待/动画时序通过 `GameScheduler` 注入，测试替换为手动调度器。
- 关卡数值一律读取当前关卡配置；配置缺失时用 §5.2 默认值并记日志。
- 事件中的 `level` 为当前关卡 id；`duration_ms` 计时起点/终点见各游戏说明；写入失败不影响游戏。
- 各游戏页面的灰灰角色均可点击重听当前题语音（g1 重播 `askVoice`；g2 重播当前指令；g3 重播当前回合语音/等待轮短歌；g5 无当前题语音则忽略）；g4 无每题语音，点击灰灰仅重显 L3 步骤 1 的文字/目标高亮提示。重听不改变事件任何字段，也不单独计数。

### 6.1 g1 我想要

**布局**（1920×1200 设计坐标）：顶部 0–25% 灰灰区（`huihui_idle` + 语音气泡文字）；中部 30–75% 选项区（选项卡片 560×560，横排居中，间距 ≥150）；底部 80–100% 提示条（当前步骤文字/按钮）。

**状态机**（当前试次内）：

| 状态 | 进入动作 | 用户/系统事件 → 下一状态 |
|---|---|---|
| S1 出题 | 播 `askVoice`（`voice_g1_ask_01.wav`）；按关卡 `choices` 抽取选项：L1–L4 从 `items` 随机取 `choices` 张（随机左右位）；L5 取 `choices-1` 张物品 + `noCard`；选项淡入 | 语音播完 → S2 |
| S2 等待选择 | 等待点击；点击任何卡片即时按下态反馈 | 点中物品卡 →（L4 先转 S2W）S3；点中「不要」卡 → 播 `noVoice` 并重开 S1（不计事件、不计错误、不推进 trial）；灰灰点击重播 `askVoice`；trial 计时起点为 S1 开始，终点为点中物品卡时刻 |
| S2W 等一下（仅 L4） | 播放 `waitVoice`（`voice_g1_wait_01.wav`）；全屏深色半透明蒙版（`0x94000000`）+ 屏幕正中央暖黄色超大数字（`0xFFFFE082`，440px，无沙漏、无文字）；数字从 `wait`（L4=5）每秒减 1 倒计时（`G1Controller.waitRemaining` 5→4→3→2→1）；期间点击无效果、不跳过 | 倒计时结束（`wait` 秒）→ S3 |
| S3 示范 | 命中卡放大至 1.2 倍；播物品 `voice`（`voice_g1_want_{id}.wav`）；显示文字「我想要〔label〕」并随音频逐字高亮（高亮进度 = 已播时长/音频总时长 × 字数，误差目标 ≤200ms） | 播完 → S4 |
| S4 发声等待 | 静默等待 `wait` 秒（L1=0 时直接跳过 S4 进入 S5）；若 `vocalConfirmButton==true`，右下角显示半透明「听到啦」按钮 | 点「听到啦」→ 立即取消等待，播 `praiseVoice`（`voice_g1_praise_01.wav`）+ 灰灰 `happy` 动画，记 `vocal=true` → S5；停满 → S5（`vocal=false`） |
| S5 兑现提示 | 全屏大图标显示兑现人照片 + 文案「拿给〔称呼〕吧」；播兑现人 `voice`（`voice_g1_give_{giver}.wav`）；选项区锁定；仅「继续」按钮可点 | 家长点「继续」→ 写入本 trial 事件 → S6 |
| S6 奖励 | 泡泡雨粒子 + 灰灰 `happy`/`dance` 动画 + `sfx_reward_jingle.wav`，固定 10 秒（按表 4 大强化统一；不额外触发 GameCore Reward） | 10 秒到：本轮还有未完成 trial → S1（trial+1）；最后一题 → 写进度 → 进入 Bye |

**关卡使用**（全读 config `levels`）：

| 关卡 | choices | demo | wait | special | pass |
|---|---|---|---|---|---|
| L1 | 2 | true | 0 | none | streak 3 |
| L2 | 2 | true | 3 | vocal_wait | vocal_or_calm |
| L3 | 3 | true | 3 | none | streak 5 |
| L4 | 3 | true | 5 | wait_card（数字倒计时 5 秒） | parent_judge |
| L5 | 3 | true | 3 | no_option（混入「不要」卡） | parent_judge |

- 当前 L1–L5 `demo` 均为 `true`（`demo=false` 的关卡跳过 GameCore Demo）；`vocalConfirmButton` 取配置顶层字段（默认 false）。
- 各关 Demo 讲解语音由 `levels[].demoVoice` 指定（见 §5.5）；L1 讲解为 `voice_g1_demo_pick.wav`：「年糕问你想要什么。点一张你喜欢的卡片，听年糕说一说。」。
- 兑现人：每道 trial 按 `givers` 数组轮换（trial 1 用 `givers[0]`，依次循环），S5 使用对应 `photo` 与 `voice`，事件 `giver` 记其 `name`。
- 本游戏一轮 `trialsPerRound`（4）题；「不要」卡不计入 trial，不写事件。
- 事件：`trial` = 1..4；`stimulus` = 点中物品的 `id`（如 `bubble`/`yogurt`/`cookie`）；`result` = `independent`；`prompt` = 0；`vocal` = 是否点「听到啦」；`duration_ms` = S1 开始到点中物品卡的毫秒数（不含 S2W 等待）；`giver` = 兑现人称呼。
- 进度 streak 更新口径见 §5.8。

### 6.2 g2 听指令小管家

**布局**：左侧 0–70% 场景区（房间背景 `g2/bg/g2_bg_room.jpg`；物品卡 360×360 置于中部桌面；容器篮子 480×420 置底；`give` 类指令目标为右侧灰灰）；右侧 70–100% 灰灰区（灰灰 + 题号进度点；点击灰灰重听指令；不显示指令文字，训练不依赖识字）。

**指令生成（`g2_prompt_builder.dart`，全部由 config 推导）**：

- 所有指令键必须同时存在于 `askVoices` 与 `askTexts`，否则该候选题不参与抽取（并记日志）。
- 从当前关卡 `template` 与 `choices` 生成一道题：
  - `tap`（L1）：候选物品 = `voiceKey` 可拼出 `tap_{voiceKey}` 的物品；随机选目标物品；选项 = 目标 + `choices-1` 个干扰项（排除与目标 `label` 相同的物品）；点击目标即正确；`stimulus` = `tap_{voiceKey}`；目标区域 = 无（点选）。
  - `putin_or_give`（L2）：可选题 = 所有能拼出 `putin_{voiceKey}`（动作 putin，目标篮子）或 `give_{voiceKey}`（动作 give，目标灰灰）的物品；随机选动作与目标物品（同 `voiceKey` 多种颜色时取 config 中靠前者）；选项 = 目标 + `choices-1` 干扰项（排除同 `label`）；`drag=true`；`stimulus` = 指令键（如 `putin_apple`、`give_car`）。
  - `color`（L3）：候选物品 = 有 `colorKey` 且 `color_{colorKey}_{voiceKey}` 在 `askVoices` 的物品（apple_red/apple_green/banana_yellow/car_blue）；随机选目标；选项 = 目标 + `choices-1` 干扰项（排除同 `label` 的其它颜色物品）；`drag=false`（点选）；`stimulus` = `color_{colorKey}_{voiceKey}`。
  - `seq`（L4）：从 `askVoices` 中所有 `seq_` 键解析出两段物品（如 `seq_apple_banana` → apple_red、banana_yellow；`seq_car_ball` → car_blue、ball_red；每个 `voiceKey` 取 config 中靠前物品）；随机选一个序列题；选项 = 两个目标 + `choices-2` 个干扰项（L4 的 `choices=3` → 1 个干扰项；排除目标与同 `label` 干扰）；`drag=true`；必须按先 A 后 B 的顺序把两件物品放入篮子（`containers[0]`）；`stimulus` = 该 `seq_` 键。
  - `category`（L5）：类别键为 `cat_{category}`（`cat_eat` 吃的、`cat_toy` 玩的），目标区域 = 灰灰；随机选类别；选项共 `choices`（4）张，需同时包含目标类别至少 1 张与非目标类别至少 1 张（从 `items` 随机抽取后校验，不满足则重抽）；任意目标类别物品均为正确；`drag=true`；`stimulus` = `cat_{category}`。
- 选项位置每道 trial 随机排列，无固定答案位置；同一 trial 中物品不重复。

**状态机**：

| 状态 | 进入动作 | 事件 → 下一状态 |
|---|---|---|
| S1 指令播放 | 播指令语音一遍；输入锁定 | 播完 → S2 |
| S2 等待操作 | 等待点击或拖拽；点击灰灰 → 重播当前指令一遍（不改变 prompt） | 命中正确 → S3；选错/放错 → S3b；拖动未入目标区松手 → 物品 300ms 回弹，留在 S2（不算错误、无音效）；`drag=true` 时点选正确物品同样算命中（兼容低操作精度） |
| S3b 选错 | 无惩罚；播 `retryVoice`（`voice_g2_retry_01.wav`）后重播指令语音，目标物品轻晃 3 秒（左右摇晃动画）；本 trial `wrongCount+1`；若 `wrongCount>=2` 标记本 trial 进入微光状态；输入在重播期间忽略 | 重播/摇晃结束 → S2（微光状态在 S2 持续显示） |
| 微光（S2 叠加态） | 目标物品持续呼吸微光（无声音）直至作答 | 命中正确 → S3 |
| S3 正确 | 点选命中时物品从原位 200ms 飞入篮子或灰灰；拖拽命中时物品从松手处直接缩小落位（不再从原位重播飞入）；给灰灰的物品缩小（160px）停在灰灰下半身，不遮挡表情；S3 期间隐藏该物品原槽位（不重复显示、不飞回原位）；播 `sfx_correct.wav` + 灰灰 `clap` 动画（约 1 秒）；记录本 trial 事件 | 本轮未完成 →下一题 S1；本轮完成 → GameCore Reward → Bye |

**拖拽判定（表 15 参数，设计坐标）**：

- 拿起：按下点落在物品卡判定区（物品渲染矩形外扩 15%）即拿起，物品放大 1.1 倍跟随指针；同一物品 300ms 内重复点击只触发一次。
- 放置成功：松手时物品中心落入有效目标区 → 吸附落位（拖拽已到位，不再从原位重播 200ms 飞入；给灰灰的物品缩小停在灰灰下半身）；有效目标区：`putin_*` 为篮子矩形外扩 20%，`give_*`/`cat_*` 为灰灰渲染矩形外扩 20%。
- 放置偏移：松手未入任何目标区 → 300ms 回弹起点，不算错误、不播音效，留在 S2。
- 放错物品：目标为 A 却把 B 放入目标区 → 按 S3b 处理，容器不接收，物品回起点。
- L4 顺序：仅当前步目标物品可被目标区接收；若把第二步物品放入或点击/拖动第二步物品 → 按 S3b（重播指令+当前步目标轻晃）；第一步完成后才允许第二步；第二步完成后本 trial 正确。
- L3 颜色题干扰项排除同 label 物品，避免两个颜色苹果同时出现造成歧义。

**关卡参数**：L1 点选 2 选；L2 拖拽 3 选（放/给）；L3 点选 3 选（颜色）；L4 拖拽 3 选（顺序）；L5 拖拽 4 选（类别）；每轮 `trialsPerRound=4`（应用配置补充）。

**事件**：`trial` 1..4；`stimulus` 为指令键；`result` = 未发生 S3b/微光即正确为 `independent`，否则 `prompted`；`prompt` = 未发生 S3b 为 0，发生 S3b 但未到微光为 1，进入微光为 2；`vocal=false`；`duration_ms` = S1 开始到命中正确（S3 触发）的毫秒数（含重听/重播等待）；`giver=""`。

### 6.3 g3 泡泡轮流站

**布局**：顶部 0–20% 回合头像区（当前生效头像按 config `players` 顺序横排，均带 `g3_avatar_frame@2x.png` 圆形裁切，当前头像放大高亮；`cue` 含 `arrow` 时在当前头像旁显示程序绘制箭头）；中部 20–80% 泡泡运动区（背景 `bg` 即 `g3/bg_fallback_sky.jpg`）；底部 80–100% 计数条（10 格进度，按 `bubblesPerRound`）、左下角家长暂停热区（`Rect.fromLTWH(0, 1080, 240, 120)` 设计坐标，长按 3 秒）与暂停热区上方、计数条左侧的年糕待机（`huihui_idle`，可点击重听当前回合语音，不遮挡计数条）。

**回合与泡泡**：

- 每轮固定 `bubblesPerRound=10` 个泡泡，达到即结束（禁止无限模式）。
- 当前玩家：取 `players` 前 `level.avatars` 个（L1–L3 取 2 个：宝宝、妈妈；L4 取 3 个：宝宝、妈妈、爸爸）；初始玩家为列表第一个（宝宝）；每成功戳破一个泡泡后切换到下一个生效玩家（循环）。
- 头像素材：`photo` 为 null 或加载失败的玩家显示占位头像（圆形纯色块 + 玩家称呼文字，仅占位；不写 missing 日志若为配置显式 null）；`turnVoice` 为 null 时不播语音，只做高亮+箭头提示。
- 每次回合（T1）前若 `level.waitTurn > 0`（L3/L4 为 5）：进入 T3b，播 `waitSongVoice`（`voice_g3_song.wav`，约 5.3 秒；缺失时按 `waitSongSeconds=5` 计时），期间锁定所有输入，灰灰待机/轻摇；播完 → T1。
- T1 出泡：当前头像放大高亮；若 `turnVoice` 非空播该语音；按 `cue` 含 `arrow` 显示箭头；生成一个泡泡，从运动区底部边缘下方以 `level.speed` 设计像素/秒向上漂浮，水平方向按 `level.sway` 为振幅做正弦摆动；泡泡淡入 200ms；当泡泡完整进入运动区（顶部边缘越过 80% 分界线）后进入「稳定可输入」状态。
- 若泡泡一直未被戳破：到达运动区顶部附近（顶部留 80 设计像素边距）后进入悬浮态——不再上移，仅在原地做小幅上下浮动+水平摆动，仍然可被戳破，不会消失、不会超时、无任何惩罚。
- T2 有效戳：当前玩家在泡泡命中圆（中心为泡泡中心，半径 = 泡泡渲染宽/2 × 1.15 ≈ 184 设计像素，基于 `g3_bubble_full` 外扩 15%）内点击 → 切换为 `g3_bubble_pop` 贴图 300ms + 从 `noteSfx`（`sfx_bubble_note_01–05.wav`）中轮换随机播一个音符音效（同一轮相邻两次不重复，5 种循环）；计数 +1；写事件；输入锁定至爆裂表现结束；若计数 == `bubblesPerRound` → T4 Reward（礼花 + `celebrationSfx`=`sfx_firework.wav` + 10 秒大强化 + Reward 曲）→ Bye；否则切换下一玩家 → 下一次 T3b/T1。
- T3 无效戳：在当前回合输入锁定期（T3b 等待轮、泡泡淡入稳定前、爆裂动画 300ms 中）点击泡泡 → 泡泡仅做一次左右晃动动画（约 250ms，摆幅 20 设计像素），无音效、无提示、无惩罚、不计数、不切换玩家、不写事件，泡泡继续原运动轨迹；T1/T2 稳定可输入期间点击视为当前玩家有效戳。
- 家长暂停：左下角热区长按 3 秒（环形进度）解锁 → 暂停调度器、动画与音频，画面冻结，显示「继续」按钮；点「继续」恢复原状态继续（不重置当前回合/泡泡/计数）。暂停不写事件。
- 点灰灰重听：重播当前回合语音（`turnVoice` 或等待轮短歌）——若为空则忽略。

**关卡使用**（L1–L4，读取 config `levels`）：`speed`（120/200/200/200）、`cue`（L1 avatar+voice+arrow；其余 avatar+voice）、`waitTurn`（0/0/5/5）、`avatars`（2/2/2/3）、`sway`（40/60/70/80）。每轮完成 → 自动升级（L4 封顶）。

**事件**：每成功戳破一个泡泡写一条：`trial` = 1..10（累计计数）；`stimulus` = `"bubble"`；`result` = `independent`；`prompt` = 0；`vocal` = false；`duration_ms` = 泡泡进入「稳定可输入」到被戳破的毫秒数；`giver` = ""。无效戳不写事件。

### 6.4 g4 照顾灰灰

**布局**：顶部流程图条（高 120 设计像素，显示 `flowIcons` 五枚图标 `ui_flow_select/cut/cook/blow/feed@2x.png`，完成步点亮、当前步高亮）；场景区灰灰固定在右侧 30% 区域；操作区居中。背景 `g4/bg/g4_bg_kitchen.jpg`。

**五步流程（顺序固定，上一步未完成不可进入下一步）**：

| 步 | 名称 | 输入与判定（L2/L3/L4 完整输入；L1 见下） | 完成表现与音效 |
|---|---|---|---|
| 1 | 选食物 | 显示 `foods` 四张食物卡（360×360）。L1/L2/L4：点击任一食物卡即选中；L3（`mode=listen_choose_step1`）：随机指定目标食物，屏幕显示文字「选〔label〕」（无语音，按 §2.3），目标卡脉冲高亮作为视觉提示；点非目标卡仅让目标卡轻晃并保持本步（不记错误，本步最终若发生过错点则 result=`prompted`、prompt=1） | 选中卡 400ms 飞入备餐区 + `sfx_ding.wav`；记录 step 事件 |
| 2 | 切食物 | 显示所选食物 `photo`，叠加程序绘制虚线（横向穿过食物卡中央，长度 = 卡宽 80% = 288 设计像素，带宽 80 设计像素，即线两侧各 40）。沿虚线滑动：采样指针轨迹点（每次移动采样），满足「采样点 ≥80% 落在虚线带内（投影在线段范围内且垂直距离 ≤40）」且「累计轨迹行程 ≥ 虚线长 80%（230.4 设计像素）」→ 成功；松手未满足则清空本次轨迹，可重试，不算错误 | 贴图切为 `cut`（`g4_food_*_cut@2x.png`）+ `sfx_cut.wav`；记录 step 事件 |
| 3 | 煮一煮 | 显示锅 `g4/tools/g4_tool_pot@2x.png` 与灶 `g4/tools/g4_tool_stove@2x.png`；把锅拖到灶上，松手时锅中心落在灶矩形外扩 20% 内 → 吸附灶位（200ms），随后显示进度条（`progress.barTrack/barFill`，fill 按进度比例裁剪）开始按 `boilSeconds`（默认 3，夹在 1–8 秒）填充；松手未入灶位 → 锅 300ms 回弹，不算错误可重试 | 进度条满 → 播 `sfx_boil.wav` + 香气粒子 + 本步完成；记录 step 事件 |
| 4 | 吹一吹 | 显示长按进度环（`progress.ringTrack/ringFill`）与食物/锅；在操作区按住即按 `blowHoldMs`（1500ms）线性填充进度环，无倒计时数字；中途松手则进度以 0.5 倍速度回落（不瞬间清零，可回落到 0），再次按住从当前值继续（先反向回升）；进度到 1 → 成功；锁定输入 | 热气粒子散开 + `sfx_blow.wav`；记录 step 事件 |
| 5 | 喂灰灰 | 把食物/锅拖到灰灰嘴边：有效区域为灰灰头部区域——以灰灰渲染矩形（480×480）计算：宽为中心 ±35%、高为顶部 10%–50% 的子矩形，再外扩 20%；松手中心落入则成功；否则回弹可重试，不算错误 | 播 `huihui_eat`（10 帧一次）+ `sfx_chomp.wav` + `sfx_purr.wav` + 心形粒子（`sfx_heart.wav`）；记录 step 事件；本步完成即流程完成 |
| 末 | 结束仪式 | 五步完成自动触发：进入 GameCore Reward（10 秒大强化）→ Bye（再见语音用 `voice_g4_end_01.wav`） | 播放结束语 |

- **L1 简化**：五步全部为单击完成——每步只显示该步的主目标区域，任意位置点一下即播放该步完成表现与音效并前进（步骤 1 点任一食物卡；步骤 2 点食物；步骤 3 点锅/灶区域；步骤 4 点进度环区域；步骤 5 点灰灰区域）。不判定滑动/拖拽/长按。
- **L3**：步骤 1 按上表听指令选择；步骤 2–5 为完整输入。
- **L4**：`flowChart: "half_then_off"` 且 `step1Cue: false`：步骤 1–2 期间显示完整流程图并点亮进度；进入步骤 3 起撤除流程图（隐藏），步骤 1 不显示文字/目标高亮提示（与 L2 一样点任一食物卡即选中）；步骤 2–5 为完整输入。
- **流程图提示**：`flowChart=="on"` 时全程显示；完成步图标点亮、当前步高亮、未到步常态半透明。
- 点击灰灰重听：g4 无每题语音；L3 步骤 1 可重显文字/目标高亮提示（不改变 prompt）。
- 每完成一步写一条事件；步骤事件 `trial` = 步骤号 1..5；`stimulus` = `select`/`cut`/`cook`/`blow`/`feed`；`result` = 正常完成 `independent`（L3 步骤 1 发生错点则 `prompted`）；`prompt` = 0（L3 步骤 1 错点后为 1）；`vocal=false`；`duration_ms` = 该步开始到完成判定成立的毫秒数；`giver=""`。
- **Demo**：讲解播完后流程图五枚图标按 select→cut→cook→blow→feed 依次点亮（每 0.6 秒推进一枚，共 4 次：+0.6s/+1.2s/+1.8s/+2.4s，起始第 1 枚已亮），+3.0s 第一张食物卡脉冲，+4.0s Demo 结束并进入 Trial（见 §5.5 Demo 脚本）。
- 每轮完成一个五步流程 → 自动升级（L4 封顶）。

### 6.5 g5 灰灰音乐会

**布局**：背景 `g5/bg/g5_bg_stage.jpg`；顶部/中部按模式切换：A 模式横排启用动物卡（`animals[].photo`，设计 400×400，卡间距均匀居中；配置 `enabled=false` 的动物不显示）；B 模式上方为歌词文字区、中部/右上为 hint 图；右下角常驻家长确认按钮（「答对了」，仅 A 模式 A3 与 B 模式暂停点可用，样式同最小家长面板的成人风按钮，尺寸约 360×140）。

**A 模式（关卡 `mode=="A"`，L1 wait=6、L2 wait=4）**：

| 状态 | 进入动作 | 事件 → 下一状态 |
|---|---|---|
| A1 待点 | 显示全部启用动物卡（本轮尚未完成的）；已完成的动物卡置灰/移除且不可再点；可选顺序任意 | 点中某只动物 → A2 |
| A2 叫声 | 播该动物 `callSound`（走语音通道）；动物贴图 `photo` 与 `callFrame` 每 250ms 交替形成二帧动画 + 放大弹跳；输入锁定（除右上家长锁）；trial 计时起点为点中动物时刻 | 叫声播完（缺失时 1.2 秒兜底）→ A3 |
| A3 等待 | 动物恢复 `photo` 并轻微歪头（旋转 ±5° 动画）；前 `level.wait` 秒静默等待；超过 `wait` 秒仍未确认时右下角「答对了」按钮做轻微呼吸提示（无声、无压力表现）；总窗口从 A3 开始计 `timeoutSeconds`（10 秒）；再点当前动物可重听叫声（重播 `callSound` + 250ms 帧交替，重置 `wait` 呼吸提示与 `timeoutSeconds` 超时计时；不记事件、不改 `duration_ms`；关闭动物叫声或 `callSound` 为空时不重听） | 家长点「答对了」→ A4；满 `timeoutSeconds` → A3 超时兜底 |
| A4 奖励 | 播 `praiseSfx`（`sfx_correct.wav`）+ `voice_g5_yes_01.wav`；动物再播一次 `callSound` + call/normal 帧交替 + 旋转/弹跳跳舞 + 音符粒子（约 2 秒）；输入锁定 | 约 2 秒后：记录事件（`independent`, `vocal=true`, `prompt=0`）→ 标记该动物完成 → 若还有未完成启用动物 → A1；否则 → GameCore Reward → Bye |
| A3 超时 | 灰灰 `encourage` 动画 + 轻音 `sfx_ding`（无语音、无惩罚表现），约 1 秒 | 记录事件（`incorrect`, `vocal=false`, `prompt=0`）→ 标记该动物完成 → 若还有未完成 → A1；否则 → GameCore Reward → Bye |

- 若配置中所有动物 `enabled=false`：回退为全部动物并记日志，避免空界面。
- 事件：`trial` = 动物完成顺序号 1..N（N 为启用动物数）；`stimulus` = 动物 `id`（`cat`/`dog`/`duck`/`sheep`）；`result` = 家长确认 `independent` / 超时 `incorrect`；`prompt` = 0；`vocal` = 家长确认 `true` / 超时 `false`；`duration_ms` = 点中动物（A2 开始）到家长确认（A4 触发）或超时的毫秒数；`giver=""`。
- 每轮完成全部启用动物一次 → 自动升级（L2 封顶；下一关 L3 进入 B 模式）。

**B 模式（关卡 `mode=="B"`，L3–L5，`gapPerLine`=1/2/3；关卡 `wait` 字段仅 A 模式使用）**：

- 使用 `songs` 数组第一首歌（`songId: "star"`，6 句，每句有 `audio`、`text`、可选 `hint`）；`gapPerLine` 决定每句的填词位个数（0–3）；等待上限统一使用顶层 `timeoutSeconds`（10 秒）。
- 填词位：对每句，从配置 `gapPositions[gapPerLine]` 取位置列表（如 1 → `[4]`，2 → `[2,4]`，3 → `[2,4,5]`）；过滤掉 `位置 <= 0` 或 `位置 >= 该句字数` 的位置，剩余按升序作为本句暂停点。`gapPerLine==0` 或位置表缺失/为空 → 本句不暂停，整句播完。
- 每句处理流程：
  1. 从句子起点播放 `audio`，同时按 `charTimingsMs` 逐字高亮 `text` 已唱部分；
  2. 播放到第一个暂停点 `charTimingsMs[p]`（毫秒）时暂停音频（误差目标 ≤100ms）；显示已唱文字、未唱占位、该句 `hint` 图（若有）；显示可用「答对了」按钮；等待家长确认，超时计时 `timeoutSeconds`（10 秒）开始；
  3. 家长点「答对了」（未超时）：播 `praiseSfx`（`sfx_correct.wav`）+ 音符粒子；记录事件（`independent`, `vocal=true`, `prompt=0`）；从当前暂停点 `charTimingsMs[p]` 继续播放剩余音频；若还有下一个暂停点则到下一暂停点停止并重复第 2 步；否则播到句尾；
  4. 超时兜底：灰灰 `encourage` 动画；从本句开头重播整句音频作为示范（`setPlaybackRate(0.8)`，若平台不支持则 1.0）；记录事件（`prompted`, `vocal=false`, `prompt=1`）；示范播完后进入下一句（跳过本句剩余暂停点，不再停）；
  5. 一句播完（含所有填词位处理完毕）→ 下一句；最后一句结束 → GameCore Reward（10 秒）→ Bye。
- 音频控制：g5 B 模式通过 `GameAudio.playVoiceSegment(audio, startMs, endMs)` 实现分段播放（生产实现内部用 `AudioPlayer` 的 pause/seek/resume 驱动，暂停点由 `charTimingsMs` 提供）；`charTimingsMs` 长度必须等于 `text` 字数 + 1（由素材完整性测试校验），运行时若数据非法则退化为按字数比例估算并记日志。
- 事件：每个暂停点一条；`trial` = 本轮内暂停点顺序号（从 1 递增）；`stimulus` = `{songId}:L{句序号}:G{本句第几个暂停点}`（如 `star:L1:G1`）；`result` = 家长确认 `independent` / 超时重放 `prompted`；`prompt` = 确认 0 / 超时 1；`vocal` = 确认 true / 超时 false；`duration_ms` = 暂停开始到确认或超时的毫秒数；`giver=""`。
- 无 `hint` 的句子（如第 6 句）暂停时只显示文字，不显示 hint 图。
- **Demo**：A 模式显示启用动物卡，第一只动物卡脉冲并播一次叫声 + normal/call 帧切换示意（+500ms/+1100ms 切换，叫声受 `demoVoiceEnabled` 与 `animalSoundsEnabled` 控制），右下角「答对了」按钮脉冲，+2.4s 结束；B 模式显示第一句歌词文字与 hint 图，提示图与右下角「答对了」按钮同时脉冲（演示态不可点），+2.4s 结束（见 §5.5 Demo 脚本）。
- 每轮完成一首歌 → 自动升级（L5 封顶）。

## 7. 测试计划

### 7.1 单元测试（`test/games/`，纯 Dart，注入假调度器/假音频/临时目录）

- `game_config_test.dart`：五份配置解析全部字段；缺失字段默认值；损坏 JSON 回退内置默认并记日志；覆盖层 `documents/games/config` 优先读取。
- `game_asset_resolver_test.dart`：`voice_*`/`sfx_*`/`ui_*`/含 `/` 路径/灰灰序列帧路径解析；缺图占位触发 `reportMissing` 且同一路径只写一次日志。
- `game_audio_controller_test.dart`：语音排队不打断；`interrupt` 清空队列；同音效 300ms 去重；音量 70 映射 0.70；奖励曲跟语音音量；缺失资源静默完成；重听不改 prompt。
- `game_data_store_test.dart`：事件 12 字段与顺序、`ts` 本地 ISO 格式、追加写入当天文件、写失败不抛异常；跨天分文件。
- `game_progress_store_test.dart`：默认进度、读写 round-trip、损坏回退、自动升级规则（g1 streak/vocal_or_calm/parent_judge；g2–g5 完成一轮；末关封顶）。
- `game_lifecycle_test.dart`：Welcome→Demo（跳过/自动结束/g1 demo=false）→Trial→Reward（固定 10 秒）→Bye；Bye 语音覆盖（g4）；返回 Home 回调。
- `parent_lock_test.dart`：长按不足 3000ms 解锁不触发；满 3000ms 触发一次；松手重置进度。
- `g1_controller_test.dart`：S1–S6 全流程、L4 数字倒计时等待每秒递减且不可跳过、L5「不要」卡重开 S1 不计 trial、D1 按钮开/关时 vocal 记录、兑现人轮换、事件字段、每轮题数、streak 累计（含 L3 跨轮 5 连）。
- `g2_prompt_builder_test.dart` + `g2_controller_test.dart`：五类关卡指令生成只选可用键、干扰项排除同 label、选项随机不重复；点选/拖拽判定（外扩 15%/20%、未入区回弹不算错、放错进 S3b）；重听不改 prompt；连错 2 次进入微光；L4 顺序校验；L5 类别任一目标物品正确；事件 result/prompt。
- `g3_controller_test.dart`：10 个泡泡一轮、轮流顺序与 2/3 头像切换、T3 无效戳无事件无计数、泡泡稳定后可输入、命中半径 ×1.15、等待轮短歌锁输入、T4 结束、暂停/恢复保持状态；事件 10 条。
- `g4_controller_test.dart`：五步顺序锁定；L1 全单击；L2 滑动切线 80% 带内+80% 行程判定（边界用例：79% 失败、80% 成功）；拖锅吸附外扩 20%；吹气长按进度与松手回落不清零；喂食头部区域命中；L3 步骤 1 目标/错点提示与 result/prompt；L4 流程图半撤除与 step1Cue 关闭；事件 5 条。
- `g5_controller_test.dart`：A 模式点动物→叫声→等待→家长确认/超时两条路径、动物完成去重、全部完成进 Reward、`enabled=false` 不显示、事件字段；A3 点当前动物重听（帧动画/重置计时/连续点 token 守卫/重听期间确认与超时/关闭叫声或空 `callSound` 不重听）；B 模式按 `gapPerLine` 逐句暂停点、`charTimingsMs` 边界驱动暂停/继续、确认与 10 秒超时重放后继续、`hint` 显示、事件字段；`charTimingsMs` 长度校验。
- `games_assets_test.dart`：遍历五份配置里引用的全部图片/音频/灰灰序列帧路径均存在于 `assets/games/`；`g5.json` 每句 `charTimingsMs` 长度 = 字数+1、严格单调递增、首值为 0、末值为正；`gapPositions` 数值合法（均 ≥1 且 < 对应字数）。

### 7.2 Widget 测试（`test/games/`）

- `games_home_test.dart`：今日计划页 AppBar 游戏图标存在并跳转 `/games`；Home 五个入口按固定坐标/Key 渲染，点击进入对应游戏；未知 gameId 回 Home；返回键在 `/games` 与游戏页被拦截。
- `parent_lock_sheet_test.dart`：Home 右上角热区长按 3 秒出最小面板（仅两按钮）；关闭恢复；退出调用导航到 `/` 并停音频。
- `g1_screen_test.dart` … `g5_screen_test.dart`：用 fake 音频/调度器渲染每个游戏，跑通每关至少一轮主要路径（点击/拖拽/滑动/长按手势模拟），断言关键控件 Key 与状态文本/占位图片；缺图时显示占位且不抛异常；g5 另测 A3 点当前动物触发重听、点其它动物与 A2 期间不触发。
- `games_error_handling_test.dart`：素材缺失（配置引用不存在路径）显示占位并写日志；音频缺失流程仍可完成；配置损坏进入游戏不白屏。

### 7.3 回归与质量门禁

- 现有 ai4asd 全部既有测试继续通过（新增 AppBar 按钮后修正受影响的 widget 测试期望）。
- `flutter analyze` 0 issue。
- `flutter test` 全绿（默认并发与串行各跑一次）。
- `flutter build apk --debug` 成功；APK 内包含 `assets/games/` 全部目录（构建后检查 `build/app/intermediates/flutter/debug/flutter_assets/assets/games/config/g1.json` 等存在）。
- 真机（android 平板或 MuMu）手测：见 §8。

## 8. 验收标准

1. 从今日计划页点击「游戏」进入 `/games`；Home 五入口固定显示（五个图标素材可辨认）、点击可进入对应游戏；系统返回键在模块内无反应。
2. 五个游戏全部配置关卡可玩：
   - g1 L1–L5（含 L4 数字倒计时、L5 不要卡、D1 按钮按配置默认关）；
   - g2 L1–L5（点选/拖拽、重听、S3b/S3c、顺序与类别）；
   - g3 L1–L4（头像/语音/箭头提示、等待轮短歌、无效戳无反应、家长暂停/恢复、10 泡泡自动收尾）；
   - g4 L1–L4（单击简化、滑动切线、拖锅+进度条、长按进度环、喂食、L3/L4 特殊模式）；
   - g5 A（L1–L2 全部启用动物、家长确认/超时）与 B（L3–L5 逐句填词暂停与超时重放）。
3. 每局进入走完 Welcome→（Demo）→Trial→Reward→Bye（g1 规则见 §6.1）返回 Home；Reward 固定 10 秒；Demo 可跳过。
4. 零失败表现：全程无红叉、无错误警报音、无倒计时数字压力、无扣分扣星；所有错误路径温和重试或自动继续。
5. 家长锁：任意游戏页右上角长按 3 秒显示环形进度并弹出仅含「退出回 ai4asd 训练首页」「关闭」的面板；退出回到 `/` 且游戏音频停止；不足 3 秒松手不解锁。
6. 记录：每道题在 `documents/games/events/YYYY-MM-DD.json` 写入一条 12 字段事件，字段与 §5.7/§6 口径一致；进度写入 `documents/games/progress.json`，重启 App 后继续生效（下一轮进入使用升级后的关卡）→ 已取消进度写入，改为模式选择、每次重新选模式，见 2026-12-17-game-mode-selection-design.md。
7. 容错：删掉任一图片/音频后进入游戏不崩溃不白屏，缺图显示带 ID 占位块、缺音静默继续，并写 `manifest_missing.log`；配置损坏可降级运行。
8. 自动化：`flutter analyze` clean、全部测试通过、debug APK 构建成功；真机手测清单全部通过（五游戏各关一轮、家长锁退出、事件落盘与进度升级、缺素材兜底）。

## 9. 风险与取舍

- **g5 B 模式暂停精度**：依赖离线校准的 `charTimingsMs`；若校准误差超过 100ms，会表现为暂停点与唱词略错位，需在真机工位上复核；退化为按字数比例估算仅作兜底。本期不改动/重录交付音频，只读分析。
- **g4 L3 缺语音**：当前以文字+目标高亮替代「听指令」，与指导文档字面有差距；待产品补充 `voice_g4_ask_*` 语音后在配置接入，不改状态机。
- **自动升级≠指导文档双轨制**：本期无家长手动选关/判定；g1 L4/L5 的 `parent_judge` 被简化，后续家长面板上线后按文档恢复双轨。
- **事件口径细化**：指导文档未逐游戏定义 `trial`/`stimulus`/`prompt` 在特殊路径下的取值，本文档已逐游戏定死（§6）；后续 CSV 导出直接按此口径。
- **GameStage 16:10 vs 设备 16:9**：全局 iOS/Android 平板与现有设备存在安全区差异，采用 contain letterbox 不裁切；背景留边用深色纯色，真机观感在验收时确认。
- **音频保持 wav**：包体约增加 71MB（素材包实际 `assets` 体积）；若 release APK 超过 150MB 限制，再按指导文档 §9.4 转码 mp3 并在 AssetManager 增加 `.wav→.mp3` 回退映射。
- **素材包 `_tools` 不进包**：离线素材生成能力留存在 docs，不影响运行时；后续素材替换按 `素材接入说明.md` 覆盖同名文件即可。

## 10. 文件清单

### 10.1 新增

- `lib/features/games/home/games_home_screen.dart`
- `lib/features/games/home/parent_lock.dart`
- `lib/features/games/core/config/{game_settings,g1_config,g2_config,g3_config,g4_config,g5_config,game_config_repository}.dart`
- `lib/features/games/core/assets/{game_asset_resolver,game_asset_image,huihui_player}.dart`
- `lib/features/games/core/audio/{game_audio,audioplayers_game_audio}.dart`
- `lib/features/games/core/data/{game_event,game_data_store,game_progress,game_progress_store}.dart`
- `lib/features/games/core/lifecycle/{game_scheduler,game_lifecycle,game_shell_screen}.dart`
- `lib/features/games/core/lifecycle/demo_narration.dart`（Demo 讲解语音公共播放）
- `lib/features/games/core/stage/game_stage.dart`
- `lib/features/games/core/widgets/{game_praise_button,game_placeholder,game_skip_button}.dart`
- `lib/features/games/core/games_providers.dart`
- `lib/features/games/g1/{g1_controller,g1_screen}.dart`
- `lib/features/games/g2/{g2_controller,g2_prompt_builder,g2_screen}.dart`
- `lib/features/games/g3/{g3_controller,g3_screen}.dart`
- `lib/features/games/g4/{g4_controller,g4_screen}.dart`
- `lib/features/games/g5/{g5_controller,g5_screen}.dart`
- `assets/games/**`（从素材包 `assets/` 原样复制 + §4.3 配置补充）
- 16 条 Demo 讲解语音：`assets/games/common/voice/voice_g1_demo_{pick,say,wait,no}.wav`、`voice_g2_demo_{tap,putin,color,seq,category}.wav`、`voice_g3_demo_{turn,wait}.wav`、`voice_g4_demo_{click,full,choose}.wav`、`voice_g5_demo_{animals,song}.wav`（素材包副本同步新增，映射见 `2026-12-16-game-demo-narration-design.md` §4）
- `tools/calibrate_g5_timings.py`（离线校准 g5 每句 `charTimingsMs`，仅开发期使用，不打包）
- `test/games/*.dart`（见 §7）

### 10.2 修改

- `lib/features/today/today_screen.dart`：AppBar 增加游戏入口图标。
- `lib/app/router.dart`：新增 `/games`、`/games/:gameId`（模式选择页）、`/games/:gameId/:modeId` 路由（见 2026-12-17-game-mode-selection-design.md）。
- `pubspec.yaml`：登记 `assets/games/` 下目录。
- 受影响的现有测试：`test/today_screen_test.dart`（新增图标断言/不破坏现有断言）、`test/today_flow_test.dart` 等若因 AppBar 变化需同步。
- `docs/superpowers/specs/2026-12-15-game-module-design.md`（本规格）。

### 10.3 不修改

- `docs/游戏模块/**` 原素材包与指导文档不动。
- 现有训练引擎、每日三项、补练、评估、进步页、家长中心逻辑不动（仅 audio 停止调用与路由入口）。
