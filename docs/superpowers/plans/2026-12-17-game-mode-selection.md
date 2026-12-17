# 游戏模式选择 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 去掉游戏「关卡自动升级」，五个游戏改为孩子进入前在「模式选择页」用大图卡自选 18 个固定模式之一，不再读写 `progress.json`。

**Architecture:** 配置层把 `levels` 换成 `modes`（每模式含 `id/label/cardImage/voice` + 固定参数）；路由 `/games/:gameId` 变为模式选择页（`GameModeSelectScreen`），`/games/:gameId/:modeId` 进入 `GameShellScreen(gameId, modeId)`；删除 `GameProgress`/`GameProgressStore`/`settleRoundProgress`，控制器 `level` → `mode`，事件 `level` 字段写模式 id；新增 18 张模式卡片图与 16 条模式名语音。

**Tech Stack:** Flutter + Riverpod 3 + go_router；Python（PIL / edge-tts / ffmpeg）生成素材。

**Spec:** `docs/superpowers/specs/2026-12-17-game-mode-selection-design.md`

## Global Constraints

- 直接在 `dev` 分支开发，不建新分支或 worktree。
- 所有命令用 PowerShell；执行 Flutter 前先 `$env:Path = "E:\flutter\bin;$env:Path"`；全量测试用 `flutter test --concurrency=1`。
- 不修改 `docs/竞品分析/`（整目录不入库）。
- 配置驱动：模式清单只来自 `assets/games/config/gN.json`，代码里不硬编码模式列表（游戏 id 白名单 `g1..g5` 除外）。
- 素材包（`docs/游戏模块/平板游戏素材包V1.0/assets/`）与 app（`assets/games/`）两份副本必须字节一致，测试会校验。
- 事件 `level` 字段名与表 8 字段顺序不变，值写所选模式 `id`。
- 旧 `progress.json` 不迁移、不读取、不删除。
- 每次提交只包含本任务相关文件；提交信息中文，结尾带 `Co-Authored-By: Claude Code <noreply@anthropic.com>`。

## Review Focus

- **覆盖层旧配置缺 `modes`**：`documents/games/config/gN.json` 仍是旧 `levels` 结构时，不能崩溃；按缺字段回退成内置单模式配置并写 `game_error.log`（Task 3 `game_config_test`）。
- **模式语音缺失**：`voice_mode_*.wav` 不存在时，点卡片不能卡死——语音 Future 立即完成视为缺失，1.5 秒兜底后仍进入游戏（Task 4 模式选择页测试）。
- **连点/切换卡片**：语音未播完时点另一张卡只导航到最终选中的模式一次；重复点同一卡片不重复 push（Task 4 模式选择页测试）。
- **无效/缺失 modeId**：深链接 `/games/g5/not-a-mode` 回退到首模式正常开局，不白屏（Task 4 `game_shell_test`）。
- **语音播放中点返回**：立即停语音回 `/games`，迟到的语音完成不得再 push 进游戏（Task 4 模式选择页测试）。

---

### Task 1: 模式卡片图与模式名语音素材

**Files:**
- Create: `docs/游戏模块/平板游戏素材包V1.0/_tools/gen_mode_cards.py`
- Create（脚本输出）: `docs/游戏模块/平板游戏素材包V1.0/assets/common/ui/ui_mode_<gameId>_<modeId>@2x.png` ×18，复制到 `assets/games/common/ui/` ×18
- Modify: `docs/游戏模块/平板游戏素材包V1.0/_tools/voices.json`（追加 16 条）
- Create（脚本输出）: `docs/游戏模块/平板游戏素材包V1.0/assets/common/voice/voice_mode_*.wav` ×16，复制到 `assets/games/common/voice/` ×16
- Modify: `docs/游戏模块/平板游戏素材包V1.0/_tools/verify_assets.py`
- Modify（重生成）: `docs/游戏模块/平板游戏素材包V1.0/assets_manifest.csv`
- Modify: `docs/游戏模块/平板游戏素材包V1.0/素材接入说明.md`、`素材清单核对表.md`
- Test: `test/games/games_assets_test.dart`

**Interfaces:**
- Consumes: 现有素材包素材（`g1/items/*`、`g2/items/*`、`g2/containers/*`、`g3/bubbles/g3_bubble_full@2x.png`、`g3/avatars/g3_avatar_*_normal@2x.png`、`g4/foods/g4_food_fish_normal@2x.png`、`g4/tools/*`、`g5/animals/g5_animal_*_normal@2x.png`、`g5/hints/g5_hint_star@2x.png`、`common/ui/ui_flow_*@2x.png`、`common/ui/ui_home_icon_g*@2x.png`、`g1.json` 里的 `hourglass` 素材路径）。
- Produces: 18 张 `common/ui/ui_mode_<gameId>_<modeId>@2x.png`（640×640 透明底 PNG）与 16 条 `common/voice/voice_mode_*.wav`，供 Task 3 配置引用。

模式卡片名（18）：`g1_pick, g1_say, g1_wait, g1_no, g2_tap, g2_putin, g2_color, g2_seq, g2_category, g3_turn, g3_wait, g3_three, g4_click, g4_full, g4_listen, g4_flow, g5_animals, g5_song`。

模式语音名（16）：`voice_mode_pick.wav, voice_mode_say.wav, voice_mode_wait.wav, voice_mode_no.wav, voice_mode_tap.wav, voice_mode_putin.wav, voice_mode_color.wav, voice_mode_seq.wav, voice_mode_category.wav, voice_mode_turn.wav, voice_mode_three.wav, voice_mode_full.wav, voice_mode_listen.wav, voice_mode_flow.wav, voice_mode_animals.wav, voice_mode_song.wav`。

- [ ] **Step 1: 写失败的素材测试**

在 `test/games/games_assets_test.dart`：
- 把 `expect(files.length, 170)` 改为 `expect(files.length, 204)`。
- 新增常量与两个测试：

```dart
const _modeCards = [
  'g1_pick', 'g1_say', 'g1_wait', 'g1_no',
  'g2_tap', 'g2_putin', 'g2_color', 'g2_seq', 'g2_category',
  'g3_turn', 'g3_wait', 'g3_three',
  'g4_click', 'g4_full', 'g4_listen', 'g4_flow',
  'g5_animals', 'g5_song',
];

const _modeVoices = [
  'voice_mode_pick.wav', 'voice_mode_say.wav', 'voice_mode_wait.wav',
  'voice_mode_no.wav', 'voice_mode_tap.wav', 'voice_mode_putin.wav',
  'voice_mode_color.wav', 'voice_mode_seq.wav', 'voice_mode_category.wav',
  'voice_mode_turn.wav', 'voice_mode_three.wav', 'voice_mode_full.wav',
  'voice_mode_listen.wav', 'voice_mode_flow.wav', 'voice_mode_animals.wav',
  'voice_mode_song.wav',
];

test('模式卡片图 18 张齐全且与素材包副本一致', () {
  for (final name in _modeCards) {
    final file = 'ui_mode_$name@2x.png';
    final app = File('assets/games/common/ui/$file');
    final pkg = File('docs/游戏模块/平板游戏素材包V1.0/assets/common/ui/$file');
    expect(app.existsSync(), isTrue, reason: file);
    expect(pkg.existsSync(), isTrue, reason: file);
    expect(app.lengthSync(), greaterThan(10000), reason: file);
    expect(app.readAsBytesSync(), pkg.readAsBytesSync(), reason: file);
  }
});

test('模式名语音 16 条齐全且与素材包副本一致', () {
  for (final name in _modeVoices) {
    final app = File('assets/games/common/voice/$name');
    final pkg = File('docs/游戏模块/平板游戏素材包V1.0/assets/common/voice/$name');
    expect(app.existsSync(), isTrue, reason: name);
    expect(pkg.existsSync(), isTrue, reason: name);
    expect(app.lengthSync(), greaterThan(10000), reason: name);
    expect(app.readAsBytesSync(), pkg.readAsBytesSync(), reason: name);
  }
});
```

- [ ] **Step 2: 运行测试确认失败**

Run: `$env:Path = "E:\flutter\bin;$env:Path"; flutter test test/games/games_assets_test.dart`
Expected: FAIL — 文件数 170 ≠ 204，且模式素材不存在。

- [ ] **Step 3: 编写并运行卡片图生成脚本 `gen_mode_cards.py`**

脚本位于 `_tools/`，用 `../assets` 作素材根、输出到 `../assets/common/ui/`。画布 640×640 RGBA 透明；读取 `../assets/config/g1.json` 找 `hourglass` 字段（遍历 `levels` 或 `modes` 数组，取第一个非空 `hourglass`）作为沙漏素材。构图（可微调坐标/尺寸，保证每张清晰居中）：

| 卡片名 | 构图 |
|---|---|
| g1_pick | 横排三件物品：bubble、yogurt、cookie（每件约 170，间距 16） |
| g1_say | yogurt（约 320，居中偏左）+ 右上角绘制白色对话气泡（圆角矩形 + 尾巴 + 三个圆点） |
| g1_wait | 沙漏（约 520 高，居中） |
| g1_no | `g1_item_no_normal@2x.png`（约 480） |
| g2_tap | `g2_item_apple_red_normal@2x.png`（约 440） |
| g2_putin | 篮子（约 460）+ 红苹果（约 150）叠在篮子上方中央 |
| g2_color | 横排红苹果 + 绿苹果（各约 240） |
| g2_seq | 横排红苹果（约 200）+ 橙色箭头「→」（绘制）+ 香蕉（约 200） |
| g2_category | 2×2 宫格：红苹果、香蕉 / 小汽车、皮球（各约 230） |
| g3_turn | 泡泡 `g3_bubble_full`（约 440）+ 右下角叠妈妈头像（约 170） |
| g3_wait | 沙漏（约 520 高，居中） |
| g3_three | 横排妈妈、爸爸、奶奶头像（各约 190） |
| g4_click | `ui_flow_select@2x.png`（约 440） |
| g4_full | 横排 5 个流程图标 select/cut/cook/blow/feed（各约 112，间距 8） |
| g4_listen | 小鱼 `g4_food_fish_normal`（约 320）+ 右上角绘制喇叭符号（矩形 + 三角 + 两条声波弧） |
| g4_flow | 横排 5 个流程图标（各约 112），后 3 个降透明度（约 70/255）并叠绘「?」（字体 `C:/Windows/Fonts/arialbd.ttf`，缺失回退默认字体） |
| g5_animals | 2×2 宫格：猫、狗、鸭、羊（各约 260） |
| g5_song | `g5_hint_star@2x.png`（约 480） |

Run（在 `_tools` 目录）: `python gen_mode_cards.py`
Expected: `../assets/common/ui/` 生成 18 个 `ui_mode_*@2x.png`。
然后复制到 app：
```powershell
Copy-Item 'docs\游戏模块\平板游戏素材包V1.0\assets\common\ui\ui_mode_*@2x.png' 'assets\games\common\ui\' -Force
```

- [ ] **Step 4: 追加 16 条模式语音并生成**

在 `_tools/voices.json` 的 `items` 末尾追加（台词即模式名）：

```json
{"out": "voice_mode_pick.wav", "text": "选一选"},
{"out": "voice_mode_say.wav", "text": "说一说"},
{"out": "voice_mode_wait.wav", "text": "等一等"},
{"out": "voice_mode_no.wav", "text": "不要"},
{"out": "voice_mode_tap.wav", "text": "点一点"},
{"out": "voice_mode_putin.wav", "text": "放一放"},
{"out": "voice_mode_color.wav", "text": "看颜色"},
{"out": "voice_mode_seq.wav", "text": "按顺序"},
{"out": "voice_mode_category.wav", "text": "分分类"},
{"out": "voice_mode_turn.wav", "text": "轮流戳泡泡"},
{"out": "voice_mode_three.wav", "text": "三个人轮流"},
{"out": "voice_mode_full.wav", "text": "做一做"},
{"out": "voice_mode_listen.wav", "text": "听指令"},
{"out": "voice_mode_flow.wav", "text": "记流程"},
{"out": "voice_mode_animals.wav", "text": "动物叫声"},
{"out": "voice_mode_song.wav", "text": "儿歌填词"}
```

Run（在 `_tools` 目录，只生成这 16 条；需联网）:
`python gen_voice_edge.py voice_mode_pick.wav voice_mode_say.wav voice_mode_wait.wav voice_mode_no.wav voice_mode_tap.wav voice_mode_putin.wav voice_mode_color.wav voice_mode_seq.wav voice_mode_category.wav voice_mode_turn.wav voice_mode_three.wav voice_mode_full.wav voice_mode_listen.wav voice_mode_flow.wav voice_mode_animals.wav voice_mode_song.wav`
Expected: `../assets/common/voice/` 出现 16 个 `voice_mode_*.wav`。
然后复制到 app：
```powershell
Copy-Item 'docs\游戏模块\平板游戏素材包V1.0\assets\common\voice\voice_mode_*.wav' 'assets\games\common\voice\' -Force
```

- [ ] **Step 5: 更新 `verify_assets.py`、重生成清单、更新素材文档**

- `verify_assets.py`：新增 18 张卡片尺寸校验（`img("common/ui/ui_mode_%s@2x.png" % n, 640, 640)`），并把 16 个 `voice_mode_*` 加入 `voice_expect`（沿用 `maxsec=8.0`）。
- Run（在 `_tools` 目录）: `python verify_assets.py` → 期望 `PASS: 217 项` 且 `全部通过 ✓`。
- Run: `python gen_manifest.py` → 期望 `total files: 255`，`assets_manifest.csv` 更新。
- `素材接入说明.md`、`素材清单核对表.md` 各加一小段：18 张模式卡片图（`common/ui/ui_mode_<gameId>_<modeId>@2x.png`，640×640）与 16 条模式名语音（`common/voice/voice_mode_*.wav`，`voices.json` 同源）的用途说明。

- [ ] **Step 6: 运行素材测试确认通过**

Run: `$env:Path = "E:\flutter\bin;$env:Path"; flutter test test/games/games_assets_test.dart`
Expected: PASS。

- [ ] **Step 7: 提交（含已批准的设计文档与计划）**

```powershell
git add docs/superpowers/specs/2026-12-17-game-mode-selection-design.md docs/superpowers/plans/2026-12-17-game-mode-selection.md "docs/游戏模块/平板游戏素材包V1.0" assets/games/common/ui assets/games/common/voice test/games/games_assets_test.dart
git commit -m "feat(games): 新增 18 张模式卡片图与 16 条模式名语音素材" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 2: 去掉进度存储与自动升级

**Files:**
- Delete: `lib/features/games/core/data/game_progress.dart`、`lib/features/games/core/data/game_progress_store.dart`、`test/games/game_progress_store_test.dart`
- Modify: `lib/features/games/core/games_providers.dart`、`lib/features/games/core/lifecycle/game_shell_screen.dart`
- Modify: `lib/features/games/g1/g1_controller.dart`、`g1_screen.dart`、`g2/g2_controller.dart`、`g2_screen.dart`、`g3/g3_controller.dart`、`g3_screen.dart`、`g4/g4_controller.dart`、`g4_screen.dart`、`g5/g5_controller.dart`、`g5_screen.dart`
- Modify: `test/support/game_test_support.dart`、`test/games/g1_controller_test.dart`、`g2_controller_test.dart`、`g3_controller_test.dart`、`g4_controller_test.dart`、`g5_controller_test.dart`、`g1_screen_test.dart`、`g2_screen_test.dart`、`g3_screen_test.dart`、`g4_screen_test.dart`、`g5_screen_test.dart`、`game_shell_test.dart`

**Interfaces:**
- Consumes: 现有控制器/界面/Runtime 结构。
- Produces: 控制器构造不再需要 `initialProgress` / `progressStore`；`_finishRound()` 只调用 `onRoundFinished()`（g3 保留原有的 `_generation++`、`G3State.idle`、`celebrationSfx` 与 `notifyListeners`）；Shell 用 `config.firstLevel()` 进入（Task 3 改为 `firstMode()`）。

- [ ] **Step 1: 删除进度模块与 provider**

删除 `lib/features/games/core/data/game_progress.dart`、`game_progress_store.dart`、`test/games/game_progress_store_test.dart`；从 `games_providers.dart` 删除 `gameProgressStoreProvider` 与对应 import。

- [ ] **Step 2: 控制器与 Runtime 去进度**

对五个控制器（`g1`–`g5`）：
- 删除 `game_progress.dart`/`game_progress_store.dart` 的 import、`initialProgress` 与 `progressStore` 的构造参数与字段、`_roundEvents` 字段及其 `clear()`/`add()`（事件仍 `dataStore.appendEvent(event)` 落盘）。
- `_finishRound` 去掉 `settleRoundProgress` 与 `progressStore.save`：

```dart
// g1 / g2 / g5
void _finishRound() {
  onRoundFinished();
}
// g3（保留原有结算前逻辑）
void _finishRound() {
  _generation++;
  _state = G3State.idle;
  if (config.celebrationSfx.isNotEmpty) {
    unawaited(audio.playSfx(config.celebrationSfx));
  }
  notifyListeners();
  onRoundFinished();
}
// g4
void _finishRound() {
  _generation++;
  onRoundFinished();
}
```

五个 Runtime（`gN_screen.dart` 顶部）删除 `required GameProgress initialProgress`、`required GameProgressStore progressStore` 参数、转发与 import。

- [ ] **Step 3: Shell 与测试环境去进度**

- `game_shell_screen.dart`：删除 `progressStore` / `progressStore.load(...)`；五个 `case` 里 `c.levelById(progress.levelId)` 改为 `c.firstLevel()`；Runtime 构造删除 `initialProgress` / `progressStore`。
- `test/support/game_test_support.dart`：`GameTestEnv` 删除 `progressStore` 字段与相关 import。

- [ ] **Step 4: 更新测试**

- `test/games/game_shell_test.dart`：
  - 完整一轮用例末尾把进度断言换成 `expect(File('${env.gamesDir.path}/progress.json').existsSync(), isFalse);`。
  - 「Trial 中途返回」用例删除 `env.progressStore.save(...)` 准备与末尾 `progress` 断言，保留事件断言。
- `g1_controller_test.dart`：`_make` 去掉 `initialProgress`/`progressStore`；删除进度断言（全流程用例末尾）与整个「L3 跨轮 streak 累计…」用例（只验证进度）；「中途退出」类用例的进度断言删除。
- `g2_controller_test.dart`、`g3_controller_test.dart`、`g4_controller_test.dart`、`g5_controller_test.dart`：`_make` 去掉 `initialProgress`/`progressStore`，删除 `env.progressStore.load(...)` 断言。
- `g1_screen_test.dart`–`g5_screen_test.dart`：所有控制器构造删除 `initialProgress:`、`progressStore:`，删除不再使用的 `game_progress.dart` import。
- 在 `g1_controller_test.dart` 全流程用例末尾加：`expect(File('${env.gamesDir.path}/progress.json').existsSync(), isFalse);`（`dart:io` 已 import）。

- [ ] **Step 5: 分析并跑游戏测试**

Run: `$env:Path = "E:\flutter\bin;$env:Path"; flutter analyze`
Expected: No issues found!
Run: `flutter test test/games --concurrency=1`
Expected: 全部通过。

- [ ] **Step 6: 提交**

```powershell
git add lib/features/games test/games test/support/game_test_support.dart
git commit -m "refactor(games): 移除关卡进度存储与自动升级" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 3: 配置与控制器去关卡化（level → mode）

**Files:**
- Modify: `lib/features/games/core/config/game_settings.dart`、`g1_config.dart`、`g2_config.dart`、`g3_config.dart`、`g4_config.dart`、`g5_config.dart`
- Modify: `assets/games/config/g1.json`、`g2.json`、`g3.json`、`g4.json`、`g5.json` 与 `docs/游戏模块/平板游戏素材包V1.0/assets/config/g1.json`–`g5.json`
- Modify: `lib/features/games/g1/g1_controller.dart`、`g1_screen.dart`、`g2/g2_controller.dart`、`g2_prompt_builder.dart`、`g2_screen.dart`、`g3/g3_controller.dart`、`g3_screen.dart`、`g4/g4_controller.dart`、`g4_screen.dart`、`g5/g5_controller.dart`、`g5_screen.dart`
- Modify: `lib/features/games/core/lifecycle/game_shell_screen.dart`
- Test: `test/games/game_config_test.dart`、`test/games/games_assets_test.dart`、`g1_controller_test.dart`、`g2_controller_test.dart`、`g2_prompt_builder_test.dart`、`g3_controller_test.dart`、`g4_controller_test.dart`、`g5_controller_test.dart`、`g1_screen_test.dart`–`g5_screen_test.dart`

**Interfaces:**
- Produces（Task 4 使用）：

```dart
// game_settings.dart
class GameModeCard {
  const GameModeCard({
    required this.id,
    required this.label,
    required this.image,
    this.voice = '',
  });
  final String id;
  final String label;
  final String image;
  final String voice;
}

abstract class GameConfig {
  String get gameId;
  String get title;
  List<GameModeCard> get modeCards;
}
```

- 每个配置模型：`GxLevelConfig` → `GxModeConfig`（`G1Level` → `G1ModeConfig`），字段 `id, label, cardImage, voice` + 原参数 + `demoVoice`；配置类字段 `List<GxModeConfig> modes`、`String title`；方法 `GxModeConfig firstMode() => modes.first;`、`GxModeConfig modeById(String? id)`（找不到返回 `modes.first`）、`List<GameModeCard> get modeCards`。g1 删除 `G1Pass` 与 `pass`；g4/g5 的 `mode` 字段改名 `kind`。`GameSettings` 删除 `levelSelection`。
- 控制器/界面：构造参数与字段 `level` → `mode`（类型 `GxModeConfig`）；事件 `GameEvent(level: mode.id, ...)`；g4 `mode.kind`；g5 `isAMode => mode.kind == 'A'`；g2 `G2PromptBuilder.build(G2ModeConfig mode, ...)`。

- [ ] **Step 1: 更新配置测试（先失败）**

重写 `test/games/game_config_test.dart` 的解析断言为新模式结构：

```dart
// g1
expect(c.title, '我想要');
expect(c.modes.map((m) => m.id).toList(), ['pick', 'say', 'wait', 'no']);
expect(c.modes.map((m) => m.label).toList(), ['选一选', '说一说', '等一等', '不要']);
expect(c.modes.map((m) => m.cardImage).toList(), [
  'ui_mode_g1_pick@2x.png', 'ui_mode_g1_say@2x.png',
  'ui_mode_g1_wait@2x.png', 'ui_mode_g1_no@2x.png',
]);
expect(c.modeById('wait').choices, 3);
expect(c.modeById('wait').wait, 5);
expect(c.modeById('wait').special, 'wait_card');
expect(c.modeById('wait').hourglass, isNotEmpty);
expect(c.modeById('no').special, 'no_option');
expect(c.modeById('pick').demo, isTrue);
expect(c.modes.map((m) => m.demoVoice).toList(), [
  'voice_g1_demo_pick.wav', 'voice_g1_demo_say.wav',
  'voice_g1_demo_wait.wav', 'voice_g1_demo_no.wav',
]);
expect(c.modeCards.length, 4);
expect(c.modeCards.first.voice, 'voice_mode_pick.wav');

// g2
expect(c.title, '听指令小管家');
expect(c.modes.map((m) => m.id).toList(),
    ['tap', 'putin', 'color', 'seq', 'category']);
expect(c.modeById('tap').template, 'tap');
expect(c.modeById('putin').drag, isTrue);
expect(c.modeById('color').drag, isFalse);
expect(c.modeById('category').choices, 4);
expect(c.modes.map((m) => m.demoVoice).toList(), [
  'voice_g2_demo_tap.wav', 'voice_g2_demo_putin.wav', 'voice_g2_demo_color.wav',
  'voice_g2_demo_seq.wav', 'voice_g2_demo_category.wav',
]);

// g3
expect(c.title, '泡泡轮流站');
expect(c.modes.map((m) => m.id).toList(), ['turn', 'wait', 'three']);
expect(c.modeById('turn').sway, 60);
expect(c.modeById('three').sway, 80);
expect(c.modeById('wait').waitTurn, 5);
expect(c.modeById('three').avatars, 3);
expect(c.modes.map((m) => m.demoVoice).toList(), [
  'voice_g3_demo_turn.wav', 'voice_g3_demo_wait.wav', 'voice_g3_demo_wait.wav',
]);

// g4
expect(c.title, '照顾年糕');
expect(c.modes.map((m) => m.id).toList(), ['click', 'full', 'listen', 'flow']);
expect(c.modeById('click').kind, 'single_click_all');
expect(c.modeById('listen').kind, 'listen_choose_step1');
expect(c.modeById('flow').flowChart, 'half_then_off');
expect(c.modeById('flow').step1Cue, isFalse);
expect(c.modeById('full').step1Cue, isTrue);
expect(c.modes.map((m) => m.demoVoice).toList(), [
  'voice_g4_demo_click.wav', 'voice_g4_demo_full.wav',
  'voice_g4_demo_choose.wav', 'voice_g4_demo_full.wav',
]);

// g5
expect(c.title, '年糕音乐会');
expect(c.modes.map((m) => m.id).toList(), ['animals', 'song']);
expect(c.modeById('animals').kind, 'A');
expect(c.modeById('animals').wait, 6);
expect(c.modeById('song').kind, 'B');
expect(c.modeById('song').gapPerLine, 1);
expect(c.modes.map((m) => m.demoVoice).toList(), [
  'voice_g5_demo_animals.wav', 'voice_g5_demo_song.wav',
]);
```

同时把 `demoVoice` 缺省/fallback/缺失字段/损坏 JSON/覆盖层/g4 boilSeconds 用例改为 `GxModeConfig.fromJson({'id': 'pick'})` 等、`fallback().modes.first`、`config.modes.first.id` 断言（覆盖层缺 `modes` 时 `modes.first.id` 为首模式 id，日志含 `modes`；g4 boilSeconds 的 `modes` 条目写 `{'id': 'full', 'kind': 'full_input'}`）。

更新 `test/games/games_assets_test.dart` 的配置相关用例：
- 「五份配置每关都有 demoVoice 且 g1 L1 开启 Demo」→ 遍历 `modes`：每个 mode 的 `demoVoice` 非空、`label`/`cardImage`/`voice` 非空；g1 每个 mode `demo` 为 true。
- g3 sway 断言改为 `{for (final m in modes) m['id']: m['sway']}` 等于 `{'turn': 60, 'wait': 70, 'three': 80}`。
- 配置 `title` 断言（五份与上表一致）。

Run: `$env:Path = "E:\flutter\bin;$env:Path"; flutter test test/games/game_config_test.dart test/games/games_assets_test.dart`
Expected: FAIL（`modes` 不存在等）。

- [ ] **Step 2: 改五份配置 JSON（app 与素材包副本）**

顶层加 `"title"`，`"levels"` 替换为 `"modes"`（旧 `levels` 参数按设计文档 §2 取值）：

```json
// g1.json
"title": "我想要",
"modes": [
  { "id": "pick", "label": "选一选", "cardImage": "ui_mode_g1_pick@2x.png", "voice": "voice_mode_pick.wav", "choices": 2, "demo": true, "wait": 0, "special": "none", "demoVoice": "voice_g1_demo_pick.wav" },
  { "id": "say", "label": "说一说", "cardImage": "ui_mode_g1_say@2x.png", "voice": "voice_mode_say.wav", "choices": 2, "demo": true, "wait": 3, "special": "vocal_wait", "demoVoice": "voice_g1_demo_say.wav" },
  { "id": "wait", "label": "等一等", "cardImage": "ui_mode_g1_wait@2x.png", "voice": "voice_mode_wait.wav", "choices": 3, "demo": true, "wait": 5, "special": "wait_card", "hourglass": "<沿用原 L4 的 hourglass 值>", "demoVoice": "voice_g1_demo_wait.wav" },
  { "id": "no", "label": "不要", "cardImage": "ui_mode_g1_no@2x.png", "voice": "voice_mode_no.wav", "choices": 3, "demo": true, "wait": 3, "special": "no_option", "demoVoice": "voice_g1_demo_no.wav" }
]
```

```json
// g2.json
"title": "听指令小管家",
"modes": [
  { "id": "tap", "label": "点一点", "cardImage": "ui_mode_g2_tap@2x.png", "voice": "voice_mode_tap.wav", "template": "tap", "choices": 2, "drag": false, "demoVoice": "voice_g2_demo_tap.wav" },
  { "id": "putin", "label": "放一放", "cardImage": "ui_mode_g2_putin@2x.png", "voice": "voice_mode_putin.wav", "template": "putin_or_give", "choices": 3, "drag": true, "demoVoice": "voice_g2_demo_putin.wav" },
  { "id": "color", "label": "看颜色", "cardImage": "ui_mode_g2_color@2x.png", "voice": "voice_mode_color.wav", "template": "color", "choices": 3, "drag": false, "demoVoice": "voice_g2_demo_color.wav" },
  { "id": "seq", "label": "按顺序", "cardImage": "ui_mode_g2_seq@2x.png", "voice": "voice_mode_seq.wav", "template": "seq", "choices": 3, "drag": true, "demoVoice": "voice_g2_demo_seq.wav" },
  { "id": "category", "label": "分分类", "cardImage": "ui_mode_g2_category@2x.png", "voice": "voice_mode_category.wav", "template": "category", "choices": 4, "drag": true, "demoVoice": "voice_g2_demo_category.wav" }
]
```

```json
// g3.json
"title": "泡泡轮流站",
"modes": [
  { "id": "turn", "label": "轮流戳泡泡", "cardImage": "ui_mode_g3_turn@2x.png", "voice": "voice_mode_turn.wav", "speed": 200, "cue": "avatar+voice", "waitTurn": 0, "avatars": 2, "sway": 60, "demoVoice": "voice_g3_demo_turn.wav" },
  { "id": "wait", "label": "等一等", "cardImage": "ui_mode_g3_wait@2x.png", "voice": "voice_mode_wait.wav", "speed": 200, "cue": "avatar+voice", "waitTurn": 5, "avatars": 2, "sway": 70, "demoVoice": "voice_g3_demo_wait.wav" },
  { "id": "three", "label": "三个人轮流", "cardImage": "ui_mode_g3_three@2x.png", "voice": "voice_mode_three.wav", "speed": 200, "cue": "avatar+voice", "waitTurn": 5, "avatars": 3, "sway": 80, "demoVoice": "voice_g3_demo_wait.wav" }
]
```

```json
// g4.json
"title": "照顾年糕",
"modes": [
  { "id": "click", "label": "点一点", "cardImage": "ui_mode_g4_click@2x.png", "voice": "voice_mode_tap.wav", "kind": "single_click_all", "flowChart": "on", "step1Cue": true, "demoVoice": "voice_g4_demo_click.wav" },
  { "id": "full", "label": "做一做", "cardImage": "ui_mode_g4_full@2x.png", "voice": "voice_mode_full.wav", "kind": "full_input", "flowChart": "on", "step1Cue": true, "demoVoice": "voice_g4_demo_full.wav" },
  { "id": "listen", "label": "听指令", "cardImage": "ui_mode_g4_listen@2x.png", "voice": "voice_mode_listen.wav", "kind": "listen_choose_step1", "flowChart": "on", "step1Cue": true, "demoVoice": "voice_g4_demo_choose.wav" },
  { "id": "flow", "label": "记流程", "cardImage": "ui_mode_g4_flow@2x.png", "voice": "voice_mode_flow.wav", "kind": "full_input", "flowChart": "half_then_off", "step1Cue": false, "demoVoice": "voice_g4_demo_full.wav" }
]
```

```json
// g5.json
"title": "年糕音乐会",
"modes": [
  { "id": "animals", "label": "动物叫声", "cardImage": "ui_mode_g5_animals@2x.png", "voice": "voice_mode_animals.wav", "kind": "A", "gapPerLine": 1, "wait": 6, "demoVoice": "voice_g5_demo_animals.wav" },
  { "id": "song", "label": "儿歌填词", "cardImage": "ui_mode_g5_song@2x.png", "voice": "voice_mode_song.wav", "kind": "B", "gapPerLine": 1, "wait": 6, "demoVoice": "voice_g5_demo_song.wav" }
]
```

两份副本（`assets/games/config/` 与素材包 `assets/config/`）保持一致。

- [ ] **Step 3: 实现配置模型与共享接口**

`game_settings.dart`：新增 `GameModeCard`；`GameConfig` 改为 `gameId`/`title`/`modeCards`；`GameSettings` 删除 `levelSelection`。

五个配置模型按 Interfaces 改造：
- `fromJson` 字段默认：`id` 默认该游戏首模式 id（g1 `pick`、g2 `tap`、g3 `turn`、g4 `click`、g5 `animals`）；`label` 默认 `'模式'`；`cardImage` 默认 `''`；`voice` 默认 `''`；`title` 默认对应中文名（g1 `我想要`、g2 `听指令小管家`、g3 `泡泡轮流站`、g4 `照顾年糕`、g5 `年糕音乐会`）。
- `modes` 缺失：`r.list('modes', const [])` 记 issue；为空时 `r.issue('modes 为空，使用默认 ...')` 并用 `fallback().modes.first`。
- g1 `G1ModeConfig` 移除 `pass` 解析与 `G1Pass` 类；g4/g5 用 `kind` 字段（`r.string('kind', 'full_input')` / `r.string('kind', 'A')`）。
- `fallback()` 单模式：g1 `pick`、g2 `tap`、g3 `turn`、g4 `click`、g5 `animals`（带 `title`/`label`/`cardImage`/`voice` 与原参数、原 `demoVoice`）。

- [ ] **Step 4: 迁移控制器、界面、prompt builder 与 Shell**

- 五个控制器：`level` → `mode`（字段/构造参数）；所有 `level.xxx` → `mode.xxx`；`GameEvent(level: mode.id, ...)`；g4 `mode.kind`；g5 `isAMode => mode.kind == 'A'`。
- 五个 Runtime：`required GxModeConfig mode`，转发 `mode:`。
- 界面里 `c.level` → `c.mode`（g1_screen 的 `special == 'wait_card'`、g3_screen 的 `cue.contains('arrow')`、g4_screen 的 `mode.kind`）。
- `g2_prompt_builder.dart`：`build(G2ModeConfig mode, ...)`，内部 `level` → `mode`。
- `game_shell_screen.dart`：`c.firstLevel()` → `c.firstMode()`，Runtime 传 `mode:`。

- [ ] **Step 5: 迁移测试到模式 id**

映射表（旧 levelId → 新 modeId）：
- g1：`L1→pick`、`L2→say`、`L4→wait`、`L5→no`（`L3` 用例已在 Task 2 删除）。
- g2：`L1→tap`、`L2→putin`、`L3→color`、`L4→seq`、`L5→category`。
- g3：`L1/L2→turn`、`L3→wait`、`L4→three`。
- g4：`L1→click`、`L2→full`、`L3→listen`、`L4→flow`。
- g5：`L1→animals`、`L3→song`、`L4→song`。

具体改动：
- 各控制器测试 `_make(env, {String modeId = '<首模式 id>'})`：`config.modeById(modeId)`、构造传 `mode:`；事件断言 `event.level` 改为 mode id（如 g1 `'pick'`、g3 `'turn'`、g5 `'animals'`）。
- g3 首用例速度从 120 变 200（`turn` 模式）：出泡计时 `advance(600ms)` → `advance(300ms)`，其后的 `advance(100ms)` 保持（400ms 稳定）。
- g5「B 模式 L4：暂停点 G1/G2…」用例改为用 `overrideText` 把 `raw['modes']` 中 `song` 的 `gapPerLine` 改为 2，再 `_make(env, modeId: 'song', overrideText: jsonEncode(raw))`。
- `g2_prompt_builder_test.dart`：`levelById` → `modeById`，映射同上，`build(mode)`。
- 各 screen 测试：`config.levelById(...)` → `config.modeById(...)`，构造传 `mode:`，`_pumpG1Demo(..., 'L4'/'L5')` 改 `'wait'/'no'` 等。
- `game_shell_test.dart` 中若引用 `levelById` 一并改（如有）。

Run: `$env:Path = "E:\flutter\bin;$env:Path"; flutter analyze`
Expected: No issues found!
Run: `flutter test test/games --concurrency=1`
Expected: 全部通过。

- [ ] **Step 6: 提交**

```powershell
git add lib/features/games assets/games/config "docs/游戏模块/平板游戏素材包V1.0/assets/config" test/games
git commit -m "refactor(games): 关卡配置改为模式配置并重命名 level 为 mode" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 4: 模式选择页 + 路由 + Shell modeId

**Files:**
- Create: `lib/features/games/home/game_mode_select_screen.dart`
- Modify: `lib/app/router.dart`
- Modify: `lib/features/games/core/lifecycle/game_shell_screen.dart`
- Modify: `test/support/game_test_support.dart`
- Create: `test/games/game_mode_select_screen_test.dart`
- Modify: `test/games/game_shell_test.dart`、`test/games/games_error_handling_test.dart`

**Interfaces:**
- Consumes: `GameConfig.title` / `GameConfig.modeCards` / `GameModeCard`（Task 3）、`config.modeById(modeId)`（Task 3）、`gameAudioProvider`、`gameSchedulerProvider`、`gameConfigRepositoryProvider`、`GameBackButton`、`GamePressable`、`GameAssetImage`、`GameStage`、`GameModeCard`。
- Produces:
  - `class GameModeSelectScreen extends ConsumerStatefulWidget { const GameModeSelectScreen({super.key, required this.gameId}); final String gameId; }`
  - `GameShellScreen({super.key, required this.gameId, required this.modeId})`
  - 路由：`/games/:gameId` → `GameModeSelectScreen`；`/games/:gameId/:modeId` → `GameShellScreen`。

- [ ] **Step 1: 写模式选择页测试（先失败）**

新建 `test/games/game_mode_select_screen_test.dart`：

```dart
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ai4asd/features/games/core/config/game_config_repository.dart';
import 'package:ai4asd/features/games/core/games_providers.dart';
import 'package:ai4asd/features/games/home/game_mode_select_screen.dart';

import '../support/game_test_support.dart';

// 测试工具：pump 模式选择页（路由 /games 桩、/games/:gameId 选择页、/games/:gameId/:modeId 桩）
// _pumpPicker(tester, env, gameId) → 返回 GoRouter。
// 卡片断言 key：ValueKey('game-mode-$gameId-$modeId')；返回按钮 key：ValueKey('game-mode-back')。
```

测试用例（断言值）：
1. 五个游戏卡片数量与名称顺序：
   - g1：`选一选, 说一说, 等一等, 不要`（4）
   - g2：`点一点, 放一放, 看颜色, 按顺序, 分分类`（5）
   - g3：`轮流戳泡泡, 等一等, 三个人轮流`（3）
   - g4：`点一点, 做一做, 听指令, 记流程`（4）
   - g5：`动物叫声, 儿歌填词`（2）
   且对应 `game-mode-<gameId>-<modeId>` key 存在。
2. 点 g5「动物叫声」卡片：`env.audio.voiceLog.last == 'voice_mode_animals.wav'`；语音未完成时路径仍 `/games/g5`；`env.audio.completeNextVoice(); await flush(); await tester.pump(); await tester.pump(const Duration(milliseconds: 50));` 后路径 `/games/g5/animals`、显示 `shell-g5-animals`。
3. 语音未完成时点 A 再点 B（g5 animals → song）：`voiceLog.last == 'voice_mode_song.wav'`；`completeAllVoices()` 后只导航到 `/games/g5/song`。同一卡片连点两次再完成语音，也只导航一次（路径正确、shell 桩只出现一次）。
4. 语音缺失（`env.audio.autoCompleteVoice = true`，立即完成视为缺失）：点卡片后不立即导航；`env.scheduler.advance(const Duration(milliseconds: 1500))` + pump 后导航到对应模式。
5. 语音永不完成：`advance(1499ms)` 仍在选择页，再 `advance(1ms)` 导航。
6. 语音播放中点返回按钮：路径 `/games` 显示 `games-home-stub`；随后 `completeAllVoices()` 不再导航（路径仍 `/games`），且 `env.audio.stopVoiceCalls >= 1`。
7. 未知 gameId（`/games/unknown`）：重定向 `/games` 显示 `games-home-stub`，无异常，且 `game_error.log` 写入未知 gameId 日志。

Run: `$env:Path = "E:\flutter\bin;$env:Path"; flutter test test/games/game_mode_select_screen_test.dart`
Expected: FAIL（`game_mode_select_screen.dart` 不存在）。

- [ ] **Step 2: 实现 `GameModeSelectScreen`**

`lib/features/games/home/game_mode_select_screen.dart`（ConsumerStatefulWidget）：
- 状态：`GameConfig? _config`、`bool _invalid`、`String? _selectedModeId`、`bool _navigating`、`int _tapGeneration`、`bool _disposed`、`GameTimer? _fallbackTimer`；`late final GameAudio _audio = ref.read(gameAudioProvider);`、`late final GameScheduler _scheduler = ref.read(gameSchedulerProvider);`（在 `initState` 读取，供 `dispose` 使用）。
- `initState`：`gameId` 不在 `{'g1','g2','g3','g4','g5'}` → `_invalid = true`、`ref.read(gameDataStoreProvider).logError('未知游戏模式选择($gameId)')` 并 post-frame `context.go('/games')`；否则异步 `ref.read(gameConfigRepositoryProvider).load(gameId)`，成功 `setState(() => _config = config)`，异常 `debugPrint` + `ref.read(gameDataStoreProvider).logError('模式选择装配失败($gameId): $e')` + post-frame `context.go('/games')`。
- `_onTapMode(GameModeCard card)`：
  - `if (_navigating) return;` 记录 `generation = ++_tapGeneration`；取消旧 `_fallbackTimer`；`setState(() => _selectedModeId = card.id)`；`unawaited(_audio.playSfx('sfx_click.wav'));`
  - `go()`：`if (fired || _disposed || !mounted || generation != _tapGeneration) return; fired = true; _fallbackTimer?.cancel(); _navigating = true; context.push('/games/${widget.gameId}/${card.id}');`
  - `card.voice.isEmpty` → 直接 `go()`；否则 `_fallbackTimer = _scheduler.schedule(const Duration(milliseconds: 1500), go);` 并 `unawaited(_audio.playVoice(card.voice, queue: false, interrupt: true).then((_) { ... }))`：回调里 `if (fired || _disposed || generation != _tapGeneration) return; final elapsed = _scheduler.now().difference(started); if (elapsed < const Duration(milliseconds: 50)) return; go();`（与 `_awaitVoiceWithFallback` 同判定）。
- `_onBack()`（返回按钮 onTap）：`_tapGeneration++; _fallbackTimer?.cancel(); _audio.stopVoice(); context.go('/games');`（打断进行中的语音/兜底，避免路由转场期间迟到回调再 push）。
- `dispose`：`_disposed = true; _fallbackTimer?.cancel(); _audio.stopVoice(); super.dispose();`
- `build`：
  - `_config == null || _invalid` → `Scaffold(backgroundColor: Colors.black, body: SizedBox.expand())`。
  - `PopScope(canPop: false, onPopInvokedWithResult: (_, _) {}, child: Scaffold(backgroundColor: Colors.black, body: GameStage(child: Stack(...))))`。
  - 背景：`Positioned.fill` 暖色渐变 `[Color(0xFFFFF3E0), Color(0xFFFFE0B2)]`（topCenter→bottomCenter，同 GamesHome）。
  - 左上 `GameBackButton(key: ValueKey('game-mode-back'), onTap: _onBack)` 放在 `Positioned(left: 24, top: 24)`。
  - 顶部居中：`Positioned(left: 875, top: 22, child: GameAssetImage(ref: 'ui_home_icon_${widget.gameId}@2x.png', width: 170, height: 170))`；标题 `Positioned(left: 0, right: 0, top: 202, child: Text(config.title, textAlign: TextAlign.center, style: TextStyle(fontSize: 54, fontWeight: FontWeight.bold, color: Color(0xFF5D4037))))`。
  - 卡片行：`Positioned(left: 0, right: 0, top: 330, child: Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [...]))`；卡片尺寸：2 张 460、3 张 400、4 张 350、其余 300；间距 44。
  - `_ModeCard`（私有 StatelessWidget）：`GamePressable(key: ValueKey('game-mode-${gameId}-${card.id}'), onTap: ...)` → `Column(mainAxisSize: MainAxisSize.min)`：
    - `AnimatedScale(scale: selected ? 1.04 : 1.0, duration: 150ms)` 包裹 `Stack(alignment: Alignment.center)`：底层 `GameAssetImage(ref: <卡框素材 ref>, width: size, height: size)`（用 `g1_screen.dart:306` 同一个卡框素材 `ui_card_frame`），中层 `SizedBox(width: size * 0.66, height: size * 0.66, child: GameAssetImage(ref: card.image, width: size * 0.66, height: size * 0.66))`，选中时叠金色圆角描边（`Border.all(color: Color(0xFFFFB300), width: 8)`，圆角 `size * 0.12`）。
    - 下方标签：`Container(padding: EdgeInsets.symmetric(horizontal: 28, vertical: 6), decoration: BoxDecoration(color: selected ? Color(0xFFFFB300) : Color(0xE6FFFFFF), borderRadius: BorderRadius.circular(999)), child: Text(card.label, style: TextStyle(fontSize: 40, fontWeight: FontWeight.bold, color: selected ? Colors.white : Color(0xFF5D4037))))`。

- [ ] **Step 3: 路由与 Shell 接入**

`lib/app/router.dart`：

```dart
GoRoute(
  path: '/games/:gameId',
  builder: (ctx, state) => GameModeSelectScreen(
    gameId: state.pathParameters['gameId'] ?? '',
  ),
),
GoRoute(
  path: '/games/:gameId/:modeId',
  builder: (ctx, state) => GameShellScreen(
    gameId: state.pathParameters['gameId'] ?? '',
    modeId: state.pathParameters['modeId'] ?? '',
  ),
),
```

`game_shell_screen.dart`：构造 `required this.modeId`（`final String modeId;`）；`_bootstrap` 里五个 `case` 把 `c.firstMode()` 改为 `c.modeById(widget.modeId)`（无效回退 `modes.first`），Runtime 传 `mode: modeX`。

- [ ] **Step 4: 更新测试路由与 Shell 测试**

- `test/support/game_test_support.dart` `pumpGameShell` 路由：
  - `/games` → `games-home-stub`（不变）；
  - 新增 `/games/:gameId` → `Scaffold(body: Text('mode-select-stub-${state.pathParameters['gameId']}'))`；
  - `/games/:gameId/:modeId` → `GameShellScreen(gameId: ..., modeId: ...)`。
- `test/games/game_shell_test.dart`：所有 `initialLocation: '/games/gX'` 改为带 modeId：g1→`/games/g1/pick`、g3→`/games/g3/turn`、g4→`/games/g4/click`、g5→`/games/g5/animals`；「五个游戏 id 均显示返回按钮」与「Shell 覆盖层阶段全舞台仅一只灰灰」循环改为 `['/games/g1/pick','/games/g2/tap','/games/g3/turn','/games/g4/click','/games/g5/animals']`；「未知 gameId」用 `/games/unknown/pick`（期望回 `/games`）。
- 新增两个 Shell 用例：
  - `按 modeId 进入对应模式`：`/games/g5/animals` 过 Welcome（advance 3s）→ 跳过 Demo → `find.byKey(ValueKey('g5-animal-cat'))` 存在；重新 pump `/games/g5/song` → 同样流程 → `find.byKey(ValueKey('g5-lyrics'))` 存在且 `find.textContaining('一闪一闪亮晶晶')` 有结果。
  - `无效 modeId 回退首模式`：`/games/g5/not-a-mode` → 跳过 Demo 后显示动物卡 `g5-animal-cat`。
- `test/games/games_error_handling_test.dart`：三处 `initialLocation: '/games/g1'` → `'/games/g1/pick'`，损坏配置用例路径断言改 `/games/g1/pick`。

Run: `$env:Path = "E:\flutter\bin;$env:Path"; flutter analyze`
Expected: No issues found!
Run: `flutter test test/games --concurrency=1`
Expected: 全部通过（含新 `game_mode_select_screen_test.dart`）。

- [ ] **Step 5: 提交**

```powershell
git add lib/features/games/home/game_mode_select_screen.dart lib/app/router.dart lib/features/games/core/lifecycle/game_shell_screen.dart test/support/game_test_support.dart test/games
git commit -m "feat(games): 新增模式选择页与 /games/:gameId/:modeId 路由" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 5: 规格同步与全量验证

**Files:**
- Modify: `docs/superpowers/specs/2026-12-15-game-module-design.md`
- Verify: 全量测试、analyze、verify_assets、debug APK 构建与模拟器安装

**Interfaces:**
- Consumes: Task 1–4 全部产物。
- Produces: 旧规格同步说明；可安装的 debug APK。

- [ ] **Step 1: 最小同步旧规格 `2026-12-15-game-module-design.md`**

- 标题下加一段引用块：`> 2026-12-17 更新：关卡自动推进、levels 配置、progress.json 与 /games/:gameId 直达游戏已被 docs/superpowers/specs/2026-12-17-game-mode-selection-design.md 取代（改为 /games/:gameId 模式选择页 + modes 配置，每模式固定参数）。§6.x「关卡使用」保留作参数来源参考。`
- 把下列行的口径改为「见 2026-12-17-game-mode-selection-design.md」：§2.1 第 1 条（路由）、第 8 条（DataStore/进度）、§2.3 第 3 条（关卡推进）、§4.1 路由表行与返回键行（补 `/games/:gameId/:modeId`）、§5.2 最后一条（关卡以 levels 顺序）、§5.6 系统返回键行（三页 PopScope）、§5.8 标题（改为「已取代：关卡推进」）、§5.9 `levelSelection` 行、§8 第 6 条（进度写入）、§10.2 router 行。

- [ ] **Step 2: 全量验证**

```powershell
$env:Path = "E:\flutter\bin;$env:Path"
flutter analyze
flutter test --concurrency=1
Set-Location 'docs\游戏模块\平板游戏素材包V1.0\_tools'
python verify_assets.py
Set-Location 'E:\开源项目\自闭症\ai4asd'
```

Expected: analyze `No issues found!`；`flutter test --concurrency=1` 全绿（0 failures）；`verify_assets.py` `全部通过 ✓`。

- [ ] **Step 3: 重建 debug APK 并装模拟器**

```powershell
$env:Path = "E:\flutter\bin;$env:Path"
flutter build apk --debug
$pkg = (Select-String -Path 'android\app\build.gradle.kts' -Pattern 'applicationId\s*=\s*"([^"]+)"').Matches[0].Groups[1].Value
adb install -r build\app\outputs\flutter-apk\app-debug.apk
adb shell monkey -p $pkg -c android.intent.category.LAUNCHER 1
```

Expected: APK 构建成功（`build\app\outputs\flutter-apk\app-debug.apk` 时间戳更新）、安装成功、App 拉起。手测：Games Home 点每个游戏图标 → 出现模式选择页 → 点卡片播模式名语音并进入对应模式；玩完一轮回 Games Home；重复进入不再跳关。

- [ ] **Step 4: 提交文档**

```powershell
git add docs/superpowers/specs/2026-12-15-game-module-design.md
git commit -m "docs(games): 同步旧游戏规格并标注被模式选择设计取代的条目" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
```
