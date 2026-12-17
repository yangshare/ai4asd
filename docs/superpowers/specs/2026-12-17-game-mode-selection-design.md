# 游戏模式选择设计（去掉关卡自动升级）

- 日期：2026-12-17
- 状态：待评审
- 关联：`docs/superpowers/specs/2026-12-15-game-module-design.md`（本设计取代其中关卡自动推进、`levels` 配置、`progress.json` 进度存储与 `/games/:gameId` 直达游戏的相关约定）

## 1. 背景与目标

**现状**：五个游戏用 `levels`（L1–L5）表示难度/题型序列；完成一轮后 `settleRoundProgress` 自动升到下一关，进度写入 `documents/games/progress.json`，下次进入直接打开存档关卡。g5「年糕音乐会」的 L1–L2 是动物叫声（四张动物卡），L3–L5 是儿歌填词（《小星星》歌词文字）；孩子第一次安装玩到 L1/L2，之后再打开已经自动升到 L3+，画面从「小动物」变成「一闪一闪亮晶晶」的文字，家长和孩子都困惑。另外 A/B 模式里每题 10 秒超时也会被记为完成并推进，挂着不动也可能升级。

**目标**：

- 去掉「关卡」概念和自动升级：不再有隐藏的难度序列，每个模式参数固定。
- 每次点 Games Home 的游戏图标，先进入「模式选择页」：孩子用大图卡自己挑想玩的模式（大图 + 模式名文字 + 点卡片播一句模式名语音，不依赖识字）。
- 五个游戏全部拆成模式（共 18 个，见 §2），让孩子有选择权、更有趣味性。

**非目标**：

- 不做家长设置面板、时长限制、家长调难度（原规格二期范围不变）。
- 不改游戏核心玩法状态机（只把参数来源从 `level` 改为 `mode`，并去掉进度结算）。
- 不做强退/断电恢复原题号（原规格 R8 未实现，保持不做）。
- 不迁移旧 `progress.json`：设备上已有文件不再读取、不删除，无副作用。

## 2. 模式清单（18 个）

模式内参数取原关卡最基础的一档（原 L1–L5 参数合并/选取），固定不随游玩变化；`demoVoice` 沿用原关卡讲解语音。

### g1 我想要（标题：我想要）

| id | 名称 | 参数（来自原关） | demoVoice | 卡片图构图（现有素材） |
|---|---|---|---|---|
| pick | 选一选 | choices 2, wait 0, special `none`, demo true | voice_g1_demo_pick.wav | 泡泡水 + 酸奶 + 饼干 三件物品 |
| say | 说一说 | choices 2, wait 3, special `vocal_wait`, demo true | voice_g1_demo_say.wav | 酸奶 + 对话气泡（脚本绘制） |
| wait | 等一等 | choices 3, wait 5, special `wait_card`, hourglass 原值, demo true | voice_g1_demo_wait.wav | 大数字 5（脚本绘制，与等待倒计时数字一致） |
| no | 不要 | choices 3, wait 3, special `no_option`, demo true | voice_g1_demo_no.wav | 「不要」卡（g1_item_no） |

原 L3（choices 3 / wait 3 / special none）并入「选一选」，不单独成模式。

### g2 听指令小管家（标题：听指令小管家）

| id | 名称 | template | choices | drag | demoVoice | 卡片图构图 |
|---|---|---|---|---|---|---|
| tap | 点一点 | tap | 2 | false | voice_g2_demo_tap.wav | 红苹果 |
| putin | 放一放 | putin_or_give | 3 | true | voice_g2_demo_putin.wav | 篮子 + 苹果 |
| color | 看颜色 | color | 3 | false | voice_g2_demo_color.wav | 红苹果 + 绿苹果 |
| seq | 按顺序 | seq | 3 | true | voice_g2_demo_seq.wav | 红苹果 → 香蕉（箭头） |
| category | 分分类 | category | 4 | true | voice_g2_demo_category.wav | 苹果、香蕉 / 小汽车、皮球 四宫格 |

### g3 泡泡轮流站（标题：泡泡轮流站）

| id | 名称 | speed | cue | waitTurn | avatars | sway | demoVoice | 卡片图构图 |
|---|---|---|---|---|---|---|---|---|
| turn | 轮流戳泡泡 | 200 | avatar+voice | 0 | 2 | 60 | voice_g3_demo_turn.wav | 泡泡 + 妈妈头像 |
| wait | 等一等 | 200 | avatar+voice | 5 | 2 | 70 | voice_g3_demo_wait.wav | 沙漏（hourglass 素材） |
| three | 三个人轮流 | 200 | avatar+voice | 5 | 3 | 80 | voice_g3_demo_wait.wav | 妈妈 + 爸爸 + 奶奶 三头像 |

原 L1（有箭头提示、speed 120）并入「轮流戳泡泡」，取 L2 参数（无箭头）。

### g4 照顾年糕（标题：照顾年糕）

| id | 名称 | kind（原 mode） | flowChart | step1Cue | demoVoice | 卡片图构图 |
|---|---|---|---|---|---|---|
| click | 点一点 | single_click_all | on | true | voice_g4_demo_click.wav | 选食物图标（ui_flow_select） |
| full | 做一做 | full_input | on | true | voice_g4_demo_full.wav | 五个流程图标横排 |
| listen | 听指令 | listen_choose_step1 | on | true | voice_g4_demo_choose.wav | 小鱼 + 喇叭符号（脚本绘制） |
| flow | 记流程 | full_input | half_then_off | false | voice_g4_demo_full.wav | 五个流程图标，后 3 个压暗/带「?」 |

### g5 年糕音乐会（标题：年糕音乐会）

| id | 名称 | kind（原 mode） | wait | gapPerLine | demoVoice | 卡片图构图 |
|---|---|---|---|---|---|---|
| animals | 动物叫声 | A | 6 | 1（A 模式不用） | voice_g5_demo_animals.wav | 小猫/小狗/小鸭/小羊 2×2 |
| song | 儿歌填词 | B | 6 | 1 | voice_g5_demo_song.wav | 星星提示图（g5_hint_star） |

### 模式名语音（16 条，重名共用）

| 文件 | 台词 | 使用模式 |
|---|---|---|
| voice_mode_pick.wav | 选一选 | g1 pick |
| voice_mode_say.wav | 说一说 | g1 say |
| voice_mode_wait.wav | 等一等 | g1 wait、g3 wait |
| voice_mode_no.wav | 不要 | g1 no |
| voice_mode_tap.wav | 点一点 | g2 tap、g4 click |
| voice_mode_putin.wav | 放一放 | g2 putin |
| voice_mode_color.wav | 看颜色 | g2 color |
| voice_mode_seq.wav | 按顺序 | g2 seq |
| voice_mode_category.wav | 分分类 | g2 category |
| voice_mode_turn.wav | 轮流戳泡泡 | g3 turn |
| voice_mode_three.wav | 三个人轮流 | g3 three |
| voice_mode_full.wav | 做一做 | g4 full |
| voice_mode_listen.wav | 听指令 | g4 listen |
| voice_mode_flow.wav | 记流程 | g4 flow |
| voice_mode_animals.wav | 动物叫声 | g5 animals |
| voice_mode_song.wav | 儿歌填词 | g5 song |

语音由 `_tools/voices.json` + `gen_voice_edge.py`（edge-tts，正常语速 +0%）生成，同步到素材包与 `assets/games/common/voice/`。

## 3. 配置结构

`assets/games/config/gN.json`（及素材包 `assets/config/gN.json` 副本）改动：

- 顶层新增 `"title"`：游戏显示名（见 §2 标题）。
- 删除 `"levels"`，改为 `"modes"` 数组；每个模式对象包含：
  - `id`：模式 id（游戏内唯一，见 §2）
  - `label`：模式显示名（卡片下方文字）
  - `cardImage`：卡片图引用，`ui_mode_<gameId>_<modeId>@2x.png`（解析到 `common/ui/`）
  - `voice`：模式名语音引用，`voice_mode_*.wav`（解析到 `common/voice/`）
  - 原关卡参数与 `demoVoice`（g1：`choices`/`demo`/`wait`/`special`/`hourglass`/`demoVoice`；g2：`template`/`choices`/`drag`/`demoVoice`；g3：`speed`/`cue`/`waitTurn`/`avatars`/`sway`/`demoVoice`；g4：`kind`/`flowChart`/`step1Cue`/`demoVoice`；g5：`kind`/`wait`/`gapPerLine`/`demoVoice`）。
- g1 删除 `pass` 字段（原只服务自动升级）；g4/g5 原 `mode` 字段改名 `kind`，避免与「模式」概念冲突。
- 旧覆盖层配置（`documents/games/config/gN.json` 里仍是 `levels`）按缺 `modes` 处理：写 issue 日志，该配置回退为内置单模式默认（与旧 `levels` 缺失的处理一致）；不做「回退 bundled 全量模式」的特殊处理。

Dart 模型：

- `game_settings.dart`：
  - 新增 `class GameModeCard { id, label, image, voice }`（模式选择页渲染用）。
  - `GameConfig` 接口改为：`String get gameId; String get title; List<GameModeCard> get modeCards;`（移除 `levelIds`）。
  - `GameSettings` 删除 `levelSelection`。
- 五个配置模型：
  - `G1Level` → `G1ModeConfig`；`G2LevelConfig` → `G2ModeConfig`；`G3LevelConfig` → `G3ModeConfig`；`G4LevelConfig` → `G4ModeConfig`；`G5LevelConfig` → `G5ModeConfig`。
  - 字段新增 `label`、`cardImage`、`voice`；`levels` → `modes`；`levelById` → `modeById(String? id)`（找不到回退 `modes.first`）；`firstLevel` → `firstMode`；实现 `title` 与 `modeCards`。
  - `fallback()` 改为单模式默认配置（含 `title`/`label`/`cardImage`/`voice`）。
  - `G4ModeConfig.mode` / `G5ModeConfig.mode` → `kind`。
  - g1 删除 `G1Pass` 类与 `pass` 解析。

## 4. 路由与页面

### 4.1 路由

- `/games` → `GamesHomeScreen`（不变，5 个入口 `context.push('/games/$gameId')`）。
- `/games/:gameId` → **`GameModeSelectScreen(gameId)`**（新页面，`lib/features/games/home/game_mode_select_screen.dart`）。
- `/games/:gameId/:modeId` → `GameShellScreen(gameId, modeId)`（原 `/games/:gameId` 加 `modeId` 路径参数）。

### 4.2 模式选择页

`GameModeSelectScreen`（ConsumerStatefulWidget）：

- **加载**：`gameConfigRepositoryProvider.load(gameId)`；未知 gameId 或加载异常 → 记日志并 `context.go('/games')`（与 GameShell 容错一致）。
- **布局**（`GameStage` 1920×1200，Scaffold 黑底）：
  - 背景：与 Games Home 相同的暖色渐变（`#FFF3E0 → #FFE0B2`）。
  - 左上 `GameBackButton`（24,24 120×120）→ `context.go('/games')`。
  - 顶部居中游戏图标 `ui_home_icon_<gameId>@2x.png`（170×170）+ 下方游戏名 `config.title`（54px 粗体 `#5D4037`）。
  - 中间一排模式卡片：每张卡片 = `ui_card_frame@2x.png` 作框（正方形）+ 框内 66% 区域居中显示 `cardImage` + 卡片下方白底圆角胶囊模式名（40px 粗体 `#5D4037`）。
  - 卡片尺寸自适应：2 个 → 460；3 个 → 400；4 个 → 350；5 个 → 300；间距 44，整行水平居中，垂直居中于标题下方区域。
  - 每张卡片 key：`ValueKey('game-mode-<gameId>-<modeId>')`；用 `GamePressable` 提供按压反馈。
- **点卡片**：
  - 立即选中该卡（高亮：缩放 1.04 + 金色描边/光晕 + 标签变金色），`interrupt: true` 播放 `card.voice` 模式名语音。
  - 语音播完（或资源缺失/超时 **1.5 秒**兜底）后 `context.push('/games/$gameId/$modeId')`。
  - 语音播放中再点另一张卡：切换选中、打断并重播新语音、重置兜底计时。
  - 已发起导航后忽略后续点击；页面 dispose 时取消计时并 `stopVoice()`。
  - 判定逻辑与 `GameLifecycleController._awaitVoiceWithFallback` 一致：语音 Future 完成且耗时 ≥50ms 视为播完；<50ms 视为资源缺失，等待兜底计时。
  - 语音用 `gameAudioProvider`，1.5 秒兜底计时用 `gameSchedulerProvider`（可注入 `ManualGameScheduler`，测试可控）。
- **返回**：页面套 `PopScope(canPop: false)` 拦截系统返回（与 Games Home / GameShell 一致，深链接启动也不会 pop 出 App）；左上返回按钮 → `context.go('/games')`。

### 4.3 GameShell

- 构造增加 `required String modeId`。
- `_bootstrap`：加载配置后 `final mode = config.modeById(widget.modeId)`（无效/缺失回退首模式）；不再读进度；各 Runtime 传 `mode`。
- 生命周期（Welcome→Demo→Trial→Reward→Bye）、跳过、前后台暂停、装配异常回 `/games`、返回按钮回 `/games`、结束后 `onFinished` 回 `/games` 均不变；一轮结束回 Games Home，不自动回模式选择页。

## 5. 去掉进度与自动升级

- 删除 `lib/features/games/core/data/game_progress.dart`、`game_progress_store.dart`；删除 `games_providers.dart` 的 `gameProgressStoreProvider`；删除 `test/games/game_progress_store_test.dart`。
- 五个控制器：删除 `initialProgress`、`progressStore` 字段与构造参数、`_roundEvents`（仅进度结算用）；`_finishRound()` 只调用 `onRoundFinished()`；不再调用 `settleRoundProgress`、不写 `progress.json`。
- 五个 Runtime（`gN_screen.dart`）同步去掉进度参数。
- 事件记录：`GameEvent.level` 字段名（表 8 字段顺序不变）写入所选模式 `id`（如 `g5` 的 `animals`/`song`）；`trial`/`stimulus` 等其余字段不变。
- 不再创建/读取 `documents/games/progress.json`。

## 6. 控制器与模型重命名

- 五个控制器构造参数与字段 `level` → `mode`；`level.xxx` → `mode.xxx`；`g2_prompt_builder.dart` 参数 `level` → `mode`；对应 screen 中 `c.level` → `c.mode`。
- 配置类与字段重命名见 §3。

## 7. 素材新增

1. **模式卡片图 18 张**：`docs/游戏模块/平板游戏素材包V1.0/_tools/gen_mode_cards.py`（PIL，复用现有素材拼图；透明底 640×640 PNG）生成到素材包 `assets/common/ui/ui_mode_<gameId>_<modeId>@2x.png`，同步到 `assets/games/common/ui/`。构图按 §2 表（实施时可微调构图）。
2. **模式名语音 16 条**：`_tools/voices.json` 追加 16 条 → `gen_voice_edge.py` 生成到素材包 `assets/common/voice/` → 同步到 `assets/games/common/voice/`。
3. 素材包 `assets/config/gN.json` 同步为 `modes` 结构（与 app 配置一致）。
4. 更新 `_tools/verify_assets.py`（新增 18 张卡片图 640×640 与 16 条语音格式/时长检查）、`_tools/gen_manifest.py` 重新生成 `assets_manifest.csv`；`素材接入说明.md`、`素材清单核对表.md` 补充模式卡/模式语音说明。

## 8. 测试

- **新增** `test/games/game_mode_select_screen_test.dart`：
  - 五个游戏各自渲染的模式卡片数量（2/5/3/4/2）、名称、顺序与配置一致，key 存在；
  - 点卡片播放 `voice` 语音，语音完成后导航到 `/games/:gameId/:modeId`；
  - 语音未完成时点另一张卡切换选中并重播；1.5 秒兜底也能导航；
  - 返回按钮回 `/games`；未知 gameId 回 `/games` 并写日志。
- **更新** `test/games/game_config_test.dart`：modes 解析（id/label/cardImage/voice/参数/demoVoice）、`modeById` 回退、fallback、缺 `modes` 默认。
- **更新** `test/games/games_assets_test.dart`：`assets/games` 文件数 170 → 204；18 张卡片图 + 16 条模式语音存在且与素材包一致；每份配置每个 mode 的 `cardImage`/`voice` 存在；`title` 非空。
- **更新** `test/games/game_shell_test.dart`：路由 `/games/:gameId/:modeId`；按 modeId 进入对应模式（如 `/games/g5/song` 显示歌词、`/games/g5/animals` 显示动物卡）；无效 modeId 回退首模式；一轮结束后 `progress.json` 不存在且回 `/games`。
- **更新** 五个控制器/界面测试：构造参数去掉 progress、`level:` → `mode:`、`config.modeById(<modeId>)`、事件 `level` 断言改为 mode id。
- **更新** `test/support/game_test_support.dart`：`pumpGameShell` 路由加 `/games/:gameId/:modeId`；`GameTestEnv` 去掉 `progressStore`。
- **删除** `test/games/game_progress_store_test.dart`。
- 验证：`flutter analyze` clean、`flutter test --concurrency=1` 全绿、`verify_assets.py` 全过、debug APK 构建并安装模拟器手测。

## 9. 规格与文档同步

- 本文件为本次设计权威文档；`docs/superpowers/specs/2026-12-15-game-module-design.md` 中冲突段落（§5.8 关卡推进、配置 `levels`、`/games/:gameId` 路由、`progress.json`、`levelSelection` 等）做最小更新并注明被本设计取代。
- 按仓库约定提交设计文档与实施计划；不改 `docs/竞品分析/`。

## 10. 备选方案（已否决）

- **方案二：不新增页面，进游戏壳后在 Welcome 前盖一层模式选择条**。模式选择混入五阶段生命周期，返回语义绕，扩展受限；否决。
- **方案三：Games Home 直接展开 19 个「游戏×模式」入口**。1920×1080 一屏放不下 19 张 320 卡，首页拥挤且失去五游戏简洁感；否决。
