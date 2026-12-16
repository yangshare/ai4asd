# ai4asd 游戏 Demo 讲解 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 五个游戏的 Demo 阶段在现有动画前加上按当前关卡/玩法变体的语音讲解（16 条新 wav），讲解播完再播动画，动画播完进 Trial；讲解开关/缺失时有安全兜底。

**Architecture:** 配置驱动：五份配置的 `levels[].demoVoice` 指向 `assets/games/common/voice/` 的讲解 wav；新增公共函数 `playDemoNarration` 统一处理开关/空值/取消代际；五个控制器把现有 Demo 定时脚本拆成「讲解完成 → `_startDemoAnimation`」两段，并在动画结束（不再固定 5 秒）时调 `onDone`；少量屏幕补齐（g1 L4 沙漏、g1 L5 不要卡、g2 L4 两段幽灵、g5 B 答对了按钮）。

**Tech Stack:** Flutter/Dart（material_ui、riverpod、audioplayers），Python 3.13 + edge-tts + ffmpeg（离线素材脚本）。

**Spec:** `docs/superpowers/specs/2026-12-16-game-demo-narration-design.md`

## Global Constraints

- Windows PowerShell；Flutter 命令前先 `$env:Path = "E:\flutter\bin;$env:Path"`。全部路径用 Windows 原生格式。
- 直接在 `dev` 分支开发，不建新分支/worktree（用户偏好）。
- 基线：`dev` 分支当前 HEAD 为 `d66bb68`（含「灰灰 → 年糕」改名提交，工作区干净）；实现时基于该提交，不再回退旧名；`git add` 只列本任务涉及的文件。
- 讲解文案中的角色名统一用「年糕」（与当前工作区口径一致）；§4 的 16 条文本必须逐字使用（含标点）。
- 不新增依赖；不改 `docs/游戏模块/平板游戏素材包V1.0/assets/config/` 交付配置副本；不改 Trial/Reward/Bye 行为、事件字段与关卡推进。
- 每个提交只暂存本任务列出的文件，提交信息用给定文案。
- 单个测试命令默认并发即可；全量门禁用 `flutter test --concurrency=1`。

## Review Focus

1. **取消/跳过与迟到语音完成的竞态**：讲解进行中点「跳过」/返回/`cancelDemo`/`dispose` 后，语音 Future 完成不得再启动动画或调用 `onDone`（`_demoGeneration` 代际过滤，且 `cancelDemo` 先递增代际再 `stopVoice`）。
2. **讲解开关关闭 / 讲解语音缺失**：`GameSettings(demoVoiceEnabled: false)` 或 `demoVoice == ''` 时不得播放任何 Demo 语音，动画立即按定时脚本运行并结束；资源缺失（`playVoice` 立即完成）时直接进入动画。
3. **g1 L5 Demo 选项集合**：必须为 `level.choices - 1` 张随机物品卡 + `noCard`（交付配置 3 张，不越界），且 `demoItemId` 属于展示的物品卡；g1 L4 沙漏在 Demo 全程可见。
4. **g2 L4 顺序题两段幽灵**：第一段 1800ms + 间隔 200ms 后 `demoGhostStep=1`、`demoGhostToken` 递增，第二段拖向第二件物品；总时长 1800+200+1800+600=4400ms 才 `onDone`。
5. **重复 `startDemo` 与 Demo 期间不落数据**：连续调用 `startDemo` 旧代际讲解/定时器全部失效，`onDone` 只由最新一次触发一次；Demo 全程不写事件、不改 `progress.json`。

---

### Task 1: 16 条 Demo 讲解语音素材与校验

**Files:**
- Modify: `docs/游戏模块/平板游戏素材包V1.0/_tools/voices.json`（追加 16 条 + 头部元数据）
- Modify: `docs/游戏模块/平板游戏素材包V1.0/_tools/verify_assets.py`（`voice_expect` 追加 16 个名字）
- Create: `docs/游戏模块/平板游戏素材包V1.0/assets/common/voice/voice_g*_demo_*.wav`（16 个）
- Create: `docs/游戏模块/平板游戏素材包V1.0/_tools/tts_edge_raw/voice_g*_demo_*.mp3`（脚本产物，沿用仓库跟踪 raw mp3 的惯例）
- Create: `assets/games/common/voice/voice_g*_demo_*.wav`（16 个，素材包副本逐字节相同）
- Regenerate: `docs/游戏模块/平板游戏素材包V1.0/assets_manifest.csv`
- Modify: `docs/游戏模块/平板游戏素材包V1.0/素材清单核对表.md`、`素材接入说明.md`
- Test: `test/games/games_assets_test.dart`

**Interfaces:**
- Consumes: `_tools/gen_voice_edge.py`（已硬编码 zh-CN-XiaoxiaoNeural / `+0%`，忽略 voices.json 头部 `voice`/`rate`）。
- Produces: 16 个 wav 文件；`verify_assets.py` 期望 183 项通过；素材包文件 221、应用 `assets/games` 文件 170。

- [ ] **Step 1: 更新 `test/games/games_assets_test.dart`（先失败）**

把 `'assets/games 共 154 个文件且未复制 _tools'` 中的 154 改为 170，并新增测试：

```dart
const _demoVoices = [
  'voice_g1_demo_pick.wav', 'voice_g1_demo_say.wav',
  'voice_g1_demo_wait.wav', 'voice_g1_demo_no.wav',
  'voice_g2_demo_tap.wav', 'voice_g2_demo_putin.wav',
  'voice_g2_demo_color.wav', 'voice_g2_demo_seq.wav',
  'voice_g2_demo_category.wav',
  'voice_g3_demo_turn.wav', 'voice_g3_demo_wait.wav',
  'voice_g4_demo_click.wav', 'voice_g4_demo_full.wav',
  'voice_g4_demo_choose.wav',
  'voice_g5_demo_animals.wav', 'voice_g5_demo_song.wav',
];

test('Demo 讲解语音 16 条齐全且与素材包副本一致', () {
  for (final name in _demoVoices) {
    final app = File('assets/games/common/voice/$name');
    final pkg = File(
      'docs/游戏模块/平板游戏素材包V1.0/assets/common/voice/$name',
    );
    expect(app.existsSync(), isTrue, reason: name);
    expect(pkg.existsSync(), isTrue, reason: name);
    expect(app.lengthSync(), greaterThan(10000), reason: name);
    expect(app.readAsBytesSync(), pkg.readAsBytesSync(), reason: name);
  }
});
```

Run: `$env:Path = "E:\flutter\bin;$env:Path"; flutter test test/games/games_assets_test.dart`
Expected: FAIL（文件数 154≠170、16 条缺失）。

- [ ] **Step 2: 追加 voices.json 16 条并更正头部元数据**

`docs/游戏模块/平板游戏素材包V1.0/_tools/voices.json`：
- 头部 `"rate": -4` → `"rate": 0`，`"voice": "Microsoft Huihui Desktop"` → `"voice": "zh-CN-XiaoxiaoNeural"`；
- `items` 末尾追加（文本逐字）：

```json
{"out": "voice_g1_demo_pick.wav", "text": "年糕问你想要什么。点一张你喜欢的卡片，听年糕说一说。"},
{"out": "voice_g1_demo_say.wav", "text": "点一张你喜欢的卡片，听年糕说一遍，然后你大声跟着说。"},
{"out": "voice_g1_demo_wait.wav", "text": "点一张你喜欢的卡片，等沙漏走完，听年糕说，再大声跟着说。"},
{"out": "voice_g1_demo_no.wav", "text": "点一张你喜欢的卡片，大声说我想要。不想选，就点不要卡片。"},
{"out": "voice_g2_demo_tap.wav", "text": "听清年糕说的话，用手指点一点它说的东西。"},
{"out": "voice_g2_demo_putin.wav", "text": "听清年糕说的话，把东西拖进篮子，或者拖给年糕。"},
{"out": "voice_g2_demo_color.wav", "text": "听清年糕说的话，找出它说的颜色和东西，点一下。"},
{"out": "voice_g2_demo_seq.wav", "text": "听清年糕先说什么、再说什么，按顺序拖进篮子。"},
{"out": "voice_g2_demo_category.wav", "text": "听清年糕说的话，把吃的东西或者玩的东西拖给年糕。"},
{"out": "voice_g3_demo_turn.wav", "text": "轮流戳泡泡。轮到你的时候点一下泡泡，轮到别人就等一等。"},
{"out": "voice_g3_demo_wait.wav", "text": "轮流戳泡泡。先听年糕唱完歌，轮到你的时候，再点一下泡泡。"},
{"out": "voice_g4_demo_click.wav", "text": "选食物、切一切、煮一煮、吹一吹、喂年糕，每一步点一下。"},
{"out": "voice_g4_demo_full.wav", "text": "选食物，沿虚线划一划切开，把锅拖到灶上煮一煮，按住吹一吹，喂给年糕。"},
{"out": "voice_g4_demo_choose.wav", "text": "选好食物点一下。再划一划切开，把锅拖到灶上煮，按住吹一吹，喂给年糕。"},
{"out": "voice_g5_demo_animals.wav", "text": "点一只小动物，听它叫一叫。等爸爸妈妈点一下答对了，它就跳舞啦。"},
{"out": "voice_g5_demo_song.wav", "text": "听年糕唱儿歌。唱到停一停，等爸爸妈妈点一下答对了，歌就接着唱。"}
```

- [ ] **Step 3: 生成 wav 并复制到应用 assets**

```powershell
Push-Location "E:\开源项目\自闭症\ai4asd\docs\游戏模块\平板游戏素材包V1.0\_tools"
python gen_voice_edge.py voice_g1_demo_pick.wav voice_g1_demo_say.wav voice_g1_demo_wait.wav voice_g1_demo_no.wav voice_g2_demo_tap.wav voice_g2_demo_putin.wav voice_g2_demo_color.wav voice_g2_demo_seq.wav voice_g2_demo_category.wav voice_g3_demo_turn.wav voice_g3_demo_wait.wav voice_g4_demo_click.wav voice_g4_demo_full.wav voice_g4_demo_choose.wav voice_g5_demo_animals.wav voice_g5_demo_song.wav
Pop-Location
```

将素材包 `assets\common\voice\` 下这 16 个新 wav 复制到 `E:\开源项目\自闭症\ai4asd\assets\games\common\voice\`（不要动既有语音文件）：

```powershell
Get-ChildItem "E:\开源项目\自闭症\ai4asd\docs\游戏模块\平板游戏素材包V1.0\assets\common\voice\voice_g*_demo_*.wav" | Copy-Item -Destination "E:\开源项目\自闭症\ai4asd\assets\games\common\voice\"
```

用 python 逐个读 `wave` 确认时长 ≤ 8.0 秒（预期最长约 7.8s）；任一条超 8.0 秒则停下向用户报告，不要自行改文案。

- [ ] **Step 4: 更新 verify_assets.py 并跑通素材校验/清单**

`verify_assets.py` 的 `voice_expect` 追加 16 个不带 `.wav` 的名字：

```
voice_g1_demo_pick voice_g1_demo_say voice_g1_demo_wait voice_g1_demo_no
voice_g2_demo_tap voice_g2_demo_putin voice_g2_demo_color voice_g2_demo_seq voice_g2_demo_category
voice_g3_demo_turn voice_g3_demo_wait voice_g4_demo_click voice_g4_demo_full voice_g4_demo_choose
voice_g5_demo_animals voice_g5_demo_song
```

Run:
```powershell
Push-Location "E:\开源项目\自闭症\ai4asd\docs\游戏模块\平板游戏素材包V1.0\_tools"
python verify_assets.py
python gen_manifest.py
Pop-Location
```
Expected: `PASS: 183 项` + `全部通过 ✓`；`gen_manifest.py` 输出 `total files: 221`。

- [ ] **Step 5: 更新素材文档**

- `素材清单核对表.md`：文件总数 205→221、核验项 167→183；音频表「通用+游戏语音」行后新增一行「Demo 讲解语音（本次新增） | voice_g1_demo_* 4、voice_g2_demo_* 5、voice_g3_demo_* 2、voice_g4_demo_* 3、voice_g5_demo_* 2 | 16 | ⚠️ TTS占位（edge-tts晓晓，正常语速）」；第四节第 1 条补「Demo 讲解 16 条同样为 TTS 占位，正式版可真人覆盖同名 wav」。
- `素材接入说明.md` 占位素材表 `common/voice` 行说明补充「含 16 条 Demo 讲解语音（voice_g*_demo_*.wav，2026-12-16 新增）」。
- 应用侧文件数说明：`assets/games` 170、`assets/games/common/voice` 55（不是 54）。

- [ ] **Step 6: 跑测试并提交**

Run: `$env:Path = "E:\flutter\bin;$env:Path"; flutter test test/games/games_assets_test.dart`
Expected: PASS（全部用例）。

```powershell
$names = 'voice_g1_demo_pick.wav','voice_g1_demo_say.wav','voice_g1_demo_wait.wav','voice_g1_demo_no.wav','voice_g2_demo_tap.wav','voice_g2_demo_putin.wav','voice_g2_demo_color.wav','voice_g2_demo_seq.wav','voice_g2_demo_category.wav','voice_g3_demo_turn.wav','voice_g3_demo_wait.wav','voice_g4_demo_click.wav','voice_g4_demo_full.wav','voice_g4_demo_choose.wav','voice_g5_demo_animals.wav','voice_g5_demo_song.wav'
$paths = @('test/games/games_assets_test.dart','docs/游戏模块/平板游戏素材包V1.0/_tools/voices.json','docs/游戏模块/平板游戏素材包V1.0/_tools/verify_assets.py','docs/游戏模块/平板游戏素材包V1.0/assets_manifest.csv','docs/游戏模块/平板游戏素材包V1.0/素材清单核对表.md','docs/游戏模块/平板游戏素材包V1.0/素材接入说明.md')
$paths += $names | ForEach-Object { "assets/games/common/voice/$_" }
$paths += $names | ForEach-Object { "docs/游戏模块/平板游戏素材包V1.0/assets/common/voice/$_" }
$paths += $names | ForEach-Object { "docs/游戏模块/平板游戏素材包V1.0/_tools/tts_edge_raw/$($_.Replace('.wav','.mp3'))" }
git add -- $paths
git commit -m "feat(games): 新增 16 条 Demo 讲解语音素材"
```
（只 add 上面列出的文件；既有已提交语音与其它无关改动不要放进本次暂存区。）

---

### Task 2: 配置模型与应用配置增加 `demoVoice`（g1 L1 开启 Demo）

**Files:**
- Modify: `lib/features/games/core/config/g1_config.dart` … `g5_config.dart`
- Modify: `assets/games/config/g1.json` … `g5.json`
- Test: `test/games/game_config_test.dart`, `test/games/games_assets_test.dart`

**Interfaces:**
- Consumes: Task 1 的 16 个 wav 文件。
- Produces: `G1Level.demoVoice`、`G2LevelConfig.demoVoice`、`G3LevelConfig.demoVoice`、`G4LevelConfig.demoVoice`、`G5LevelConfig.demoVoice`（`String`，默认 `''`），供 Task 4–8 的控制器读取 `level.demoVoice`。

- [ ] **Step 1: 写失败测试**

`test/games/game_config_test.dart`（保留文件中已有的「年糕」相关断言，只在其基础上追加）：
- g1 用例增加：
```dart
expect(c.levelById('L1').demo, isTrue);
expect(c.levels.map((l) => l.demoVoice).toList(), [
  'voice_g1_demo_pick.wav',
  'voice_g1_demo_say.wav',
  'voice_g1_demo_say.wav',
  'voice_g1_demo_wait.wav',
  'voice_g1_demo_no.wav',
]);
```
- g2 用例增加：`expect(c.levels.map((l) => l.demoVoice).toList(), ['voice_g2_demo_tap.wav', 'voice_g2_demo_putin.wav', 'voice_g2_demo_color.wav', 'voice_g2_demo_seq.wav', 'voice_g2_demo_category.wav']);`
- g3 用例增加：`expect(c.levels.map((l) => l.demoVoice).toList(), ['voice_g3_demo_turn.wav', 'voice_g3_demo_turn.wav', 'voice_g3_demo_wait.wav', 'voice_g3_demo_wait.wav']);`
- g4 用例增加：`expect(c.levels.map((l) => l.demoVoice).toList(), ['voice_g4_demo_click.wav', 'voice_g4_demo_full.wav', 'voice_g4_demo_choose.wav', 'voice_g4_demo_full.wav']);`
- g5 用例增加：`expect(c.levels.map((l) => l.demoVoice).toList(), ['voice_g5_demo_animals.wav', 'voice_g5_demo_animals.wav', 'voice_g5_demo_song.wav', 'voice_g5_demo_song.wav', 'voice_g5_demo_song.wav']);`
- 新增用例：
```dart
test('demoVoice 缺省为空串且 fallback 带讲解', () {
  expect(G1Level.fromJson({'id': 'L1'}).demoVoice, '');
  expect(G2LevelConfig.fromJson({'id': 'L1'}).demoVoice, '');
  expect(G3LevelConfig.fromJson({'id': 'L1'}).demoVoice, '');
  expect(G4LevelConfig.fromJson({'id': 'L1'}).demoVoice, '');
  expect(G5LevelConfig.fromJson({'id': 'L1'}).demoVoice, '');
  expect(G1Config.fallback().levels.first.demo, isTrue);
  expect(G1Config.fallback().levels.first.demoVoice, 'voice_g1_demo_pick.wav');
  expect(G2Config.fallback().levels.first.demoVoice, 'voice_g2_demo_tap.wav');
  expect(G3Config.fallback().levels.first.demoVoice, 'voice_g3_demo_turn.wav');
  expect(G4Config.fallback().levels.first.demoVoice, 'voice_g4_demo_click.wav');
  expect(G5Config.fallback().levels.first.demoVoice, 'voice_g5_demo_animals.wav');
});
```
`test/games/games_assets_test.dart` 增加：
```dart
test('五份配置每关都有 demoVoice 且 g1 L1 开启 Demo', () {
  for (final gameId in ['g1', 'g2', 'g3', 'g4', 'g5']) {
    final levels = (_config(gameId)['levels'] as List).cast<Map>();
    for (final level in levels) {
      expect(level['demoVoice'], isA<String>(), reason: '$gameId ${level['id']}');
      expect((level['demoVoice'] as String).isNotEmpty, isTrue,
          reason: '$gameId ${level['id']}');
    }
  }
  final g1Levels = (_config('g1')['levels'] as List).cast<Map>();
  expect(g1Levels.first['demo'], isTrue);
});
```
Run: `flutter test test/games/game_config_test.dart test/games/games_assets_test.dart`
Expected: FAIL（字段/断言缺失）。

- [ ] **Step 2: 给五个配置模型加字段**

每个关卡类（`G1Level`/`G2LevelConfig`/`G3LevelConfig`/`G4LevelConfig`/`G5LevelConfig`）：
- 构造参数加 `this.demoVoice = ''`，字段 `final String demoVoice;`。
- `fromJson` 里加 `demoVoice: r.optionalString('demoVoice', ''),`。
- `fallback()` 的关卡补上 Step 1 断言中的 `demoVoice`；`G1Config.fallback()` 的 L1 同时把 `demo: false` → `demo: true`。
（`optionalString` 不写 issue，缺字段兼容旧配置。）

- [ ] **Step 3: 更新五份应用配置**

`assets/games/config/gN.json` 每个 level 加 `"demoVoice"`，映射与 Step 1 断言一致；`g1.json` 的 L1 `"demo"` 改 `true`。

- [ ] **Step 4: 跑测试并提交**

Run: `flutter test test/games/game_config_test.dart test/games/games_assets_test.dart`
Expected: PASS。

```powershell
git add lib/features/games/core/config assets/games/config test/games/game_config_test.dart test/games/games_assets_test.dart
git commit -m "feat(games): 关卡配置新增 demoVoice 讲解语音字段"
```

---

### Task 3: 公共讲解播放函数 `playDemoNarration`

**Files:**
- Create: `lib/features/games/core/lifecycle/demo_narration.dart`
- Test: `test/games/demo_narration_test.dart`

**Interfaces:**
- Produces（Task 4–8 使用）：
```dart
void playDemoNarration({
  required GameAudio audio,
  required GameSettings settings,
  required String voiceRef,
  required bool Function() isCurrent,
  required VoidCallback onDone,
});
```
`voiceRef` 为空或 `settings.demoVoiceEnabled == false` 时同步调用 `onDone()`；否则 `audio.playVoice(voiceRef, queue: false, interrupt: true)`，完成且 `isCurrent()` 为 true 时调用 `onDone()` 一次。

- [ ] **Step 1: 写失败测试 `test/games/demo_narration_test.dart`**

```dart
import 'package:flutter_test/flutter_test.dart';

import 'package:ai4asd/features/games/core/config/game_settings.dart';
import 'package:ai4asd/features/games/core/lifecycle/demo_narration.dart';

import '../support/game_test_support.dart';

void main() {
  test('讲解关闭或 voiceRef 为空时立即回调且不播音', () {
    final audio = FakeGameAudio();
    var called = 0;
    playDemoNarration(
      audio: audio,
      settings: const GameSettings(demoVoiceEnabled: false),
      voiceRef: 'voice_demo.wav',
      isCurrent: () => true,
      onDone: () => called++,
    );
    playDemoNarration(
      audio: audio,
      settings: const GameSettings(),
      voiceRef: '',
      isCurrent: () => true,
      onDone: () => called++,
    );
    expect(called, 2);
    expect(audio.voiceLog, isEmpty);
  });

  test('讲解播完才回调；isCurrent 为 false 时丢弃过期完成', () async {
    final audio = FakeGameAudio();
    var current = true;
    var called = 0;
    playDemoNarration(
      audio: audio,
      settings: const GameSettings(),
      voiceRef: 'voice_demo.wav',
      isCurrent: () => current,
      onDone: () => called++,
    );
    expect(audio.voiceLog, ['voice_demo.wav']);
    expect(called, 0);
    audio.completeNextVoice();
    await flush();
    expect(called, 1);

    var cancelledCalls = 0;
    playDemoNarration(
      audio: audio,
      settings: const GameSettings(),
      voiceRef: 'voice_demo2.wav',
      isCurrent: () => current,
      onDone: () => cancelledCalls++,
    );
    current = false;
    audio.completeNextVoice();
    await flush();
    expect(cancelledCalls, 0);
  });

  test('资源缺失立即完成时仍回调进入动画', () async {
    final audio = FakeGameAudio()..autoCompleteVoice = true;
    var called = 0;
    playDemoNarration(
      audio: audio,
      settings: const GameSettings(),
      voiceRef: 'voice_missing.wav',
      isCurrent: () => true,
      onDone: () => called++,
    );
    expect(called, 0);
    await flush();
    expect(called, 1);
  });
}
```

Run: `flutter test test/games/demo_narration_test.dart`
Expected: FAIL（文件/函数不存在）。

- [ ] **Step 2: 实现 `demo_narration.dart`**

```dart
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../audio/game_audio.dart';
import '../config/game_settings.dart';

/// 播放 Demo 讲解语音，语音播完（或跳过）后回调 [onDone]。
///
/// - [voiceRef] 为空或 [GameSettings.demoVoiceEnabled] 为 false 时同步回调；
/// - 回调前用 [isCurrent] 过滤取消/销毁后的过期完成；
/// - 资源缺失时底层 Future 立即完成，直接进入演示动画。
void playDemoNarration({
  required GameAudio audio,
  required GameSettings settings,
  required String voiceRef,
  required bool Function() isCurrent,
  required VoidCallback onDone,
}) {
  if (voiceRef.isEmpty || !settings.demoVoiceEnabled) {
    onDone();
    return;
  }
  unawaited(
    audio.playVoice(voiceRef, queue: false, interrupt: true).then((_) {
      if (!isCurrent()) return;
      onDone();
    }),
  );
}
```

Run: `flutter test test/games/demo_narration_test.dart`
Expected: PASS（3/3）。

- [ ] **Step 3: 提交**

```powershell
git add lib/features/games/core/lifecycle/demo_narration.dart test/games/demo_narration_test.dart
git commit -m "feat(games): 新增 Demo 讲解语音播放辅助函数"
```

---

### Task 4: g1 Demo 讲解/时序 + 沙漏与不要卡画面

**Files:**
- Modify: `lib/features/games/g1/g1_controller.dart`
- Modify: `lib/features/games/g1/g1_screen.dart`
- Test: `test/games/g1_controller_test.dart`, `test/games/g1_screen_test.dart`, `test/games/game_shell_test.dart`

**Interfaces:**
- Consumes: Task 2 的 `level.demoVoice`；Task 3 的 `playDemoNarration(...)`。
- Produces: `G1Controller.demoOptions`（`List<G1Option>`）；`startDemo(onDone)` 新时序。

- [ ] **Step 1: 更新 g1 控制器测试（先失败）**

`_make` 增加可选参数 `GameSettings settings = const GameSettings()` 并传入 `G1Controller(settings: settings, ...)`。
重写现有 Demo 用例为：

```dart
test('Demo：讲解→任务音→文字→结束，不写事件不改进度', () async {
  final env = GameTestEnv();
  addTearDown(env.dispose);
  final c = await _make(env, levelId: 'L2');
  addTearDown(c.dispose);
  var done = 0;
  c.startDemo(() => done++);
  expect(c.demoActive, isTrue);
  expect(c.demoItemId, isNotNull);
  expect(env.audio.voiceLog, ['voice_g1_demo_say.wav']);
  expect(c.demoLabel, isNull);
  env.scheduler.advance(const Duration(seconds: 10));
  expect(done, 0);

  env.audio.completeNextVoice(); // 讲解播完 → 播 askVoice
  await flush();
  expect(env.audio.voiceLog.last, 'voice_g1_ask_01.wav');
  expect(c.demoLabel, isNull);

  env.audio.completeNextVoice(); // ask 播完 → 播物品音 + 显示文字
  await flush();
  expect(c.demoLabel, startsWith('我想要'));
  expect(env.audio.voiceLog.last, startsWith('voice_g1_want_'));

  env.audio.completeNextVoice(); // 物品音播完 → 停 800ms
  await flush();
  env.scheduler.advance(const Duration(milliseconds: 799));
  expect(done, 0);
  env.scheduler.advance(const Duration(milliseconds: 1));
  expect(done, 1);
  expect(c.demoActive, isFalse);
  expect(env.todayEvents, isEmpty);
  final progress = await env.progressStore.load('g1', defaultLevelId: 'L1');
  expect(progress.levelId, 'L1');
});

test('Demo L5 选项为 2 张随机物品卡 + 不要卡', () async {
  final env = GameTestEnv();
  addTearDown(env.dispose);
  final c = await _make(env, levelId: 'L5');
  addTearDown(c.dispose);
  c.startDemo(() {});
  expect(c.demoOptions.length, 3);
  expect(c.demoOptions.where((o) => o.isNo).length, 1);
  expect(c.demoOptions.where((o) => !o.isNo).length, 2);
  expect(c.demoOptions.any((o) => o.item.id == c.demoItemId), isTrue);
});

test('Demo 语音关闭时不播音，动画立即按定时完成', () async {
  final env = GameTestEnv();
  addTearDown(env.dispose);
  final c = await _make(
    env,
    levelId: 'L2',
    settings: const GameSettings(demoVoiceEnabled: false),
  );
  addTearDown(c.dispose);
  var done = 0;
  c.startDemo(() => done++);
  expect(env.audio.voiceLog, isEmpty);
  env.scheduler.advance(const Duration(milliseconds: 800));
  expect(c.demoLabel, startsWith('我想要'));
  env.scheduler.advance(const Duration(milliseconds: 2200));
  expect(done, 1);
  expect(env.audio.voiceLog, isEmpty);
});

test('Demo 讲解期间取消：迟到完成不启动动画、不回调', () async {
  final env = GameTestEnv();
  addTearDown(env.dispose);
  final c = await _make(env, levelId: 'L2');
  addTearDown(c.dispose);
  var done = 0;
  c.startDemo(() => done++);
  c.cancelDemo();
  env.audio.completeAllVoices();
  await flush();
  env.scheduler.advance(const Duration(seconds: 10));
  expect(done, 0);
  expect(c.demoActive, isFalse);
  expect(c.demoLabel, isNull);
  expect(env.todayEvents, isEmpty);
});
```

`test/games/g1_screen_test.dart` 新增两个 Widget 测试（沿用现有 `GameStage + G1Screen(phase: GamePhase.demo)` 搭法）：
- L4：`startDemo(() {})` + `await tester.pump()`（讲解未完成也可）→ `expect(find.byKey(const ValueKey('g1-hourglass')), findsOneWidget);`。
- L5：`startDemo(() {})` + pump → `find.byKey(const ValueKey('g1-option-no'))` findsOneWidget，`g1-option-` 前缀 key 共 3 个。

Run: `flutter test test/games/g1_controller_test.dart test/games/g1_screen_test.dart`
Expected: FAIL。

- [ ] **Step 2: 实现 G1Controller**

- 字段：`int _demoGeneration = 0; List<G1Option> _demoOptions = const [];`，getter `List<G1Option> get demoOptions => _demoOptions;`。
- `startDemo(VoidCallback onDone)`：
  1. `cancelDemo(); _demoActive = true; final generation = ++_demoGeneration;`
  2. 选选项：
     - `level.special == 'no_option'`：`[...config.items]..shuffle(random)` 取 `take = pool.isEmpty ? 0 : (level.choices - 1).clamp(1, pool.length).toInt()` 张，`demoItem = shown.isEmpty ? null : shown.first`，`_demoOptions` = shown 的 `G1Option(isNo:false)` + `G1Option(item: config.noCard, isNo:true)`，再 `..shuffle(random)`；
     - 其它：`demoItem = items.isEmpty ? null : items[random.nextInt(items.length)]`；`_demoOptions = items.map((e) => G1Option(item: e, isNo: false)).toList()`。
  3. `_demoItemId = demoItem?.id; _demoLabel = null; notifyListeners();`
  4. 调 `playDemoNarration(audio: audio, settings: settings, voiceRef: level.demoVoice, isCurrent: () => _isDemoCurrent(generation), onDone: () => _startDemoAnimation(generation, demoItem, onDone));`
- `bool _isDemoCurrent(int generation) => !_disposed && _demoActive && generation == _demoGeneration;`
- `_startDemoAnimation(int generation, G1Item? demoItem, VoidCallback onDone)`：
  - 先判 `_isDemoCurrent`；`finish()` = 判 `_isDemoCurrent` 后 `cancelDemo(); onDone();`。
  - `demoItem == null` → 排 2 秒定时 `finish`。
  - `!settings.demoVoiceEnabled` → +800ms 设 `_demoLabel = '我想要${demoItem.label}'` + notify；+3000ms `finish`；不播任何音。
  - 否则：`audio.playVoice(config.askVoice, queue:false, interrupt:true).then`（判代际）→ 设 `_demoLabel='我想要${demoItem.label}'` + notify → 若 `demoItem.voice.isEmpty` 排 1200ms `finish`，否则 `audio.playVoice(demoItem.voice, queue:false, interrupt:true).then`（判代际）→ 排 800ms `finish`。
- `cancelDemo()`：**先** `_demoGeneration++;`，取消并清空 `_demoTimers`，若 `_demoActive` 则重置 `_demoActive/_demoItemId/_demoLabel/_demoOptions = const []`、`audio.stopVoice()`、notify。

- [ ] **Step 3: 实现 G1Screen 画面补齐**

- `_optionCards` 的 `items` 在 `demo` 时改为 `c.demoOptions`。
- `_build` 在 `if (demo) ..._demoSlides(c) else ..._optionCards(c),` 后加：
```dart
if (demo && c.level.special == 'wait_card') _hourglass(c),
```

- [ ] **Step 4: 更新依赖 g1 L1 无 Demo 的既有测试**

- `test/games/game_shell_test.dart`：
  - 「GameShell g1 完整一轮…」：Welcome 3 秒后现在进入 Demo，需 `tester.tap(find.byKey(const ValueKey('game-skip-button')))` + `flush/pump` 再进入 trial 循环（同步更新注释）；
  - 「Trial 中途返回…」：Welcome 3 秒后同样先点跳过按钮再点 `g1-option-*`；
  - 全文件搜索 `games/g1` 确认其它用例不受影响。
- `test/games/games_error_handling_test.dart`「音频全部缺失：流程仍可完成一题并落盘事件」：Welcome 3 秒后进入 Demo，需点 `game-skip-button`（再 `flush/pump`）进入 Trial 后再点 `g1-option-*`；其余断言不变（`contains` 仍成立）。

- [ ] **Step 5: 跑测试并提交**

Run: `flutter test test/games/g1_controller_test.dart test/games/g1_screen_test.dart test/games/game_shell_test.dart test/games/games_error_handling_test.dart`
Expected: PASS。

```powershell
git add lib/features/games/g1/g1_controller.dart lib/features/games/g1/g1_screen.dart test/games/g1_controller_test.dart test/games/g1_screen_test.dart test/games/game_shell_test.dart test/games/games_error_handling_test.dart
git commit -m "feat(games): g1 Demo 增加讲解并补齐沙漏/不要卡演示"
```

---

### Task 5: g2 Demo 讲解 + L4 两段顺序幽灵手指

**Files:**
- Modify: `lib/features/games/g2/g2_controller.dart`
- Modify: `lib/features/games/g2/g2_screen.dart`
- Test: `test/games/g2_controller_test.dart`, `test/games/g2_screen_test.dart`

**Interfaces:**
- Consumes: Task 2 `level.demoVoice`；Task 3 `playDemoNarration`。
- Produces: `G2Controller.demoGhostStep`（`int`）；`demoPraisePulse` 无关；g2 `startDemo` 新时序。

- [ ] **Step 1: 更新/新增 g2 控制器测试（先失败）**

改写现有 3 个 Demo 用例并新增：
- L5（category，drag）：「讲解→指令语音→幽灵→2400ms 后回调」：
  - `startDemo` → `voiceLog == ['voice_g2_demo_category.wav']`，`demoShowGhost` false；`advance(2s)` 仍无幽灵且只有 1 条 voice。
  - `completeNextVoice()` + flush → `voiceLog.length == 2`、`voiceLog.last == c.displayPrompt!.voiceRef`，幽灵 false。
  - `completeNextVoice()` + flush → 幽灵 true、`demoGhostToken == 1`、`demoGhostStep == 0`。
  - `advance(2399ms)` done 0；`advance(1ms)` done 1、`demoActive` false、`demoShowGhost` false；`expect(env.todayEvents, isEmpty)`。
- 取消用例保持断言（取消后 `completeAllVoices` + flush + advance 6s → done 0）。
- 语音关闭用例：`demoVoiceEnabled:false` → `voiceLog` 空；`advance(800ms)` 幽灵 true；`advance(2399ms)` done 0；`advance(1ms)` done 1。
- 新增 L4 顺序题用例：
```dart
test('Demo L4：幽灵分两步拖拽，4400ms 后回调', () async {
  final env = GameTestEnv();
  addTearDown(env.dispose);
  final c = await _make(env, levelId: 'L4');
  addTearDown(c.dispose);
  var done = 0;
  c.startDemo(() => done++);
  expect(env.audio.voiceLog, ['voice_g2_demo_seq.wav']);
  env.audio.completeNextVoice(); // 讲解
  await flush();
  expect(env.audio.voiceLog.last, c.displayPrompt!.voiceRef);
  env.audio.completeNextVoice(); // 指令
  await flush();
  expect(c.demoShowGhost, isTrue);
  expect(c.demoGhostStep, 0);
  final token = c.demoGhostToken;
  env.scheduler.advance(const Duration(milliseconds: 1999));
  expect(c.demoGhostStep, 0);
  env.scheduler.advance(const Duration(milliseconds: 1));
  expect(c.demoGhostStep, 1);
  expect(c.demoGhostToken, token + 1);
  env.scheduler.advance(const Duration(milliseconds: 2399));
  expect(done, 0);
  env.scheduler.advance(const Duration(milliseconds: 1));
  expect(done, 1);
  expect(c.demoActive, isFalse);
});
```
- 新增重复开始用例：
```dart
test('Demo 重复开始时旧代际回调被忽略', () async {
  final env = GameTestEnv();
  addTearDown(env.dispose);
  final c = await _make(env, levelId: 'L5');
  addTearDown(c.dispose);
  var first = 0;
  var second = 0;
  c.startDemo(() => first++);
  c.startDemo(() => second++);
  expect(env.audio.voiceLog, ['voice_g2_demo_category.wav', 'voice_g2_demo_category.wav']);
  env.audio.completeNextVoice(); // 旧讲解完成：忽略
  await flush();
  expect(first, 0);
  expect(c.demoShowGhost, isFalse);
  env.audio.completeNextVoice(); // 新讲解完成 → 指令语音
  await flush();
  expect(env.audio.voiceLog.length, 3);
  env.audio.completeNextVoice();
  await flush();
  expect(c.demoShowGhost, isTrue);
  env.scheduler.advance(const Duration(milliseconds: 2400));
  expect(second, 1);
  expect(first, 0);
});
```
注意 `FakeGameAudio.playVoice` 的 pending completer 是 FIFO，两次 startDemo 各自 logs 一次；第二次 `cancelDemo` 里 `audio.stopVoice()` 在 Fake 里只计数不完成 pending，所以手动 completeNextVoice 按顺序完成即可。

`test/games/g2_screen_test.dart`：两个现有 Demo 用例（L2 拖拽、L1 点选）在 `startDemo` 后第一次 `completeNextVoice()` 只完成讲解，需再 `completeNextVoice()` 完成指令语音后才出现幽灵；更新断言（第一次完成后仍 `findsNothing`）。新增 L4 顺序题屏幕用例：`levelId: 'L4'`，完成两次语音后幽灵出现在第一件目标物品中心；`env.scheduler.advance(const Duration(milliseconds: 2000)); await tester.pump();` 后幽灵重新出现在第二件目标物品中心（`tester.getCenter(ghost)` 与 `rects[index2].center` 距离 <1）。

Run: `flutter test test/games/g2_controller_test.dart test/games/g2_screen_test.dart`
Expected: FAIL。

- [ ] **Step 2: 实现 G2Controller**

- 字段 `int _demoGhostStep = 0;`，getter。
- `startDemo`：`cancelDemo(); _demoActive = true; final generation = ++_demoGeneration;` 构建 prompt、`_demoShowGhost=false`、`_demoGhostStep=0`、notify；调 `playDemoNarration(..., voiceRef: level.demoVoice, isCurrent: () => _isDemoCurrent(generation), onDone: () => _startDemoAnimation(generation, prompt, onDone))`。
- `_isDemoCurrent(int generation) => !_disposed && _demoActive && generation == _demoGeneration;`
- `_startDemoAnimation(generation, prompt, onDone)`：
  - `prompt == null` → 2000ms 后 `finish()`。
  - `settings.demoVoiceEnabled` → `audio.playVoice(prompt.voiceRef, queue:false, interrupt:true).then`（判代际）→ `_beginGhost`。
  - 否则 → 800ms 定时 `_beginGhost`（语音关闭时不播指令音）。
- `_beginGhost(generation, prompt, onDone)`：判代际；`_demoShowGhost = true; _demoGhostToken++; _demoGhostStep = 0; notifyListeners();`
  - `dragMs=1800, tapMs=1200, holdMs=600, gapMs=200`。
  - `twoStep = prompt.drag && prompt.action == 'seq' && prompt.targetIds.length >= 2`：2000ms 后判代际设 `_demoGhostStep=1; _demoGhostToken++; notify`；4400ms 后 `finish()`。
  - 否则 2400ms（drag）/1800ms（tap）后 `finish()`。
  - `finish()`：判代际 → `cancelDemo(); onDone();`。
- `cancelDemo`：已有 `_demoGeneration++`，补 `_demoGhostStep = 0;`（在重置字段处）。

- [ ] **Step 3: 实现 G2Screen**

- `_buildScene`：`final step = c.demoGhostStep.clamp(0, targetIds.isEmpty ? 0 : targetIds.length - 1);` `demoPulseId = demo && targetIds.isNotEmpty ? targetIds[step] : null;`
- `_demoGhostOverlay`：`targetId` 改为 `prompt.targetIds[c.demoGhostStep.clamp(0, prompt.targetIds.length - 1)]`（空列表提前返回 `SizedBox.shrink()`），其余动画代码与 key（含 `demoGhostToken`）不变。

- [ ] **Step 4: 跑测试并提交**

Run: `flutter test test/games/g2_controller_test.dart test/games/g2_screen_test.dart`
Expected: PASS。

```powershell
git add lib/features/games/g2/g2_controller.dart lib/features/games/g2/g2_screen.dart test/games/g2_controller_test.dart test/games/g2_screen_test.dart
git commit -m "feat(games): g2 Demo 增加讲解并支持顺序题两段幽灵示范"
```

---

### Task 6: g3 Demo 讲解/时序

**Files:**
- Modify: `lib/features/games/g3/g3_controller.dart`
- Test: `test/games/g3_controller_test.dart`

**Interfaces:**
- Consumes: Task 2 `level.demoVoice`；Task 3 `playDemoNarration`。
- Produces: g3 `startDemo` 新时序（讲解 → +1s 幽灵 / +1.8s 爆裂 / +3s 结束）。

- [ ] **Step 1: 新增 g3 Demo 测试（先失败）**

`_make` 增加可选 `GameSettings settings = const GameSettings()` 并传入控制器（import `game_settings.dart`）。新增：
```dart
test('Demo：先播讲解再演示幽灵戳泡泡，3 秒后回调', () async {
  final env = GameTestEnv();
  addTearDown(env.dispose);
  final c = await _make(env, levelId: 'L1');
  addTearDown(c.dispose);
  var done = 0;
  c.startDemo(() => done++);
  expect(c.demoActive, isTrue);
  expect(env.audio.voiceLog, ['voice_g3_demo_turn.wav']);
  env.scheduler.advance(const Duration(seconds: 2));
  expect(c.demoGhost, isFalse);

  env.audio.completeNextVoice();
  await flush();
  expect(c.demoGhost, isFalse);
  env.scheduler.advance(const Duration(milliseconds: 1000));
  expect(c.demoGhost, isTrue);
  expect(c.demoPopped, isFalse);
  env.scheduler.advance(const Duration(milliseconds: 800));
  expect(c.demoPopped, isTrue);
  env.scheduler.advance(const Duration(milliseconds: 1199));
  expect(done, 0);
  env.scheduler.advance(const Duration(milliseconds: 1));
  expect(done, 1);
  expect(c.demoActive, isFalse);
  expect(c.demoGhost, isFalse);
  expect(c.demoPopped, isFalse);
  expect(env.todayEvents, isEmpty);
});

test('Demo 语音关闭时立即播放动画且不播音', () async {
  final env = GameTestEnv();
  addTearDown(env.dispose);
  final c = await _make(
    env,
    levelId: 'L3',
    settings: const GameSettings(demoVoiceEnabled: false),
  );
  addTearDown(c.dispose);
  var done = 0;
  c.startDemo(() => done++);
  expect(env.audio.voiceLog, isEmpty);
  env.scheduler.advance(const Duration(seconds: 1));
  expect(c.demoGhost, isTrue);
  env.scheduler.advance(const Duration(seconds: 2));
  expect(done, 1);
  expect(env.audio.voiceLog, isEmpty);
});

test('Demo 讲解期间取消不启动动画不回调', () async {
  final env = GameTestEnv();
  addTearDown(env.dispose);
  final c = await _make(env, levelId: 'L3');
  addTearDown(c.dispose);
  var done = 0;
  c.startDemo(() => done++);
  expect(env.audio.voiceLog, ['voice_g3_demo_wait.wav']);
  c.cancelDemo();
  env.audio.completeAllVoices();
  await flush();
  env.scheduler.advance(const Duration(seconds: 5));
  expect(done, 0);
  expect(c.demoGhost, isFalse);
  expect(c.demoPopped, isFalse);
});
```

Run: `flutter test test/games/g3_controller_test.dart`
Expected: FAIL。

- [ ] **Step 2: 实现 G3Controller**

- 字段 `int _demoGeneration = 0;`；`cancelDemo()` 顶部加 `_demoGeneration++;`。
- `startDemo`：`cancelDemo(); _demoActive = true; final generation = ++_demoGeneration;` 重置 `_demoGhost/_demoPopped/_demoBubble` 并 notify；`playDemoNarration(..., voiceRef: level.demoVoice, isCurrent: () => _isDemoCurrent(generation), onDone: () => _startDemoAnimation(generation, onDone))`。
- `_isDemoCurrent` 同上。
- `_startDemoAnimation`：+1s `_demoGhost=true`+notify；+1800ms `_demoPopped=true`+notify；+3s `finish()`（判代际 → `cancelDemo(); onDone();`）；回调均带代际判断。

- [ ] **Step 3: 跑测试并提交**

Run: `flutter test test/games/g3_controller_test.dart`
Expected: PASS。

```powershell
git add lib/features/games/g3/g3_controller.dart test/games/g3_controller_test.dart
git commit -m "feat(games): g3 Demo 增加讲解语音并按时序衔接动画"
```

---

### Task 7: g4 Demo 讲解/时序

**Files:**
- Modify: `lib/features/games/g4/g4_controller.dart`
- Test: `test/games/g4_controller_test.dart`

**Interfaces:**
- Consumes: Task 2 `level.demoVoice`；Task 3 `playDemoNarration`。
- Produces: g4 `startDemo` 新时序（讲解 → 600ms×4 点亮 → 3000ms 脉冲 → 4000ms 结束）。

- [ ] **Step 1: 新增 g4 Demo 测试（先失败）**

`_make` 增加可选 `GameSettings settings = const GameSettings()` 并传入控制器。新增：
```dart
test('Demo：先播讲解再点亮流程图标与食物脉冲，4 秒后回调', () async {
  final env = GameTestEnv();
  addTearDown(env.dispose);
  final c = await _make(env, levelId: 'L2');
  addTearDown(c.dispose);
  var done = 0;
  c.startDemo(() => done++);
  expect(c.demoActive, isTrue);
  expect(env.audio.voiceLog, ['voice_g4_demo_full.wav']);
  env.scheduler.advance(const Duration(seconds: 5));
  expect(c.demoFlowIndex, 0);
  expect(c.demoFoodPulse, isFalse);

  env.audio.completeNextVoice();
  await flush();
  for (var i = 1; i <= 4; i++) {
    env.scheduler.advance(const Duration(milliseconds: 600));
    expect(c.demoFlowIndex, i);
  }
  expect(c.demoFoodPulse, isFalse);
  env.scheduler.advance(const Duration(milliseconds: 600));
  expect(c.demoFoodPulse, isTrue);
  env.scheduler.advance(const Duration(milliseconds: 999));
  expect(done, 0);
  env.scheduler.advance(const Duration(milliseconds: 1));
  expect(done, 1);
  expect(c.demoActive, isFalse);
  expect(c.demoFlowIndex, 0);
  expect(c.demoFoodPulse, isFalse);
  expect(env.todayEvents, isEmpty);
});

test('Demo 语音关闭时立即播放且不播音', () async {
  final env = GameTestEnv();
  addTearDown(env.dispose);
  final c = await _make(
    env,
    levelId: 'L3',
    settings: const GameSettings(demoVoiceEnabled: false),
  );
  addTearDown(c.dispose);
  var done = 0;
  c.startDemo(() => done++);
  expect(env.audio.voiceLog, isEmpty);
  env.scheduler.advance(const Duration(milliseconds: 600));
  expect(c.demoFlowIndex, 1);
  env.scheduler.advance(const Duration(milliseconds: 3400));
  expect(done, 1);
  expect(env.audio.voiceLog, isEmpty);
});

test('Demo 讲解期间取消不启动动画不回调', () async {
  final env = GameTestEnv();
  addTearDown(env.dispose);
  final c = await _make(env, levelId: 'L3');
  addTearDown(c.dispose);
  var done = 0;
  c.startDemo(() => done++);
  expect(env.audio.voiceLog, ['voice_g4_demo_choose.wav']);
  c.cancelDemo();
  env.audio.completeAllVoices();
  await flush();
  env.scheduler.advance(const Duration(seconds: 6));
  expect(done, 0);
  expect(c.demoFlowIndex, 0);
});
```

Run: `flutter test test/games/g4_controller_test.dart`
Expected: FAIL。

- [ ] **Step 2: 实现 G4Controller**

- 字段 `int _demoGeneration = 0;`；`cancelDemo()` 顶部加 `_demoGeneration++;`。
- `startDemo`：`cancelDemo(); _demoActive = true; final generation = ++_demoGeneration;` 重置 `_demoFlowIndex=0/_demoFoodPulse=false`、notify；`playDemoNarration(..., voiceRef: level.demoVoice, ... onDone: () => _startDemoAnimation(generation, onDone))`。
- `_startDemoAnimation`：`for (i = 1; i < 5; i++)` 在 `600 * i` ms 后判代际设 `_demoFlowIndex = i` + notify；3000ms 设 `_demoFoodPulse = true` + notify；4000ms `finish()`（判代际 → `cancelDemo(); onDone();`）。

- [ ] **Step 3: 跑测试并提交**

Run: `flutter test test/games/g4_controller_test.dart`
Expected: PASS。

```powershell
git add lib/features/games/g4/g4_controller.dart test/games/g4_controller_test.dart
git commit -m "feat(games): g4 Demo 增加讲解语音并压缩动画时序"
```

---

### Task 8: g5 Demo 讲解/时序 + B 模式答对了按钮演示

**Files:**
- Modify: `lib/features/games/g5/g5_controller.dart`
- Modify: `lib/features/games/g5/g5_screen.dart`
- Test: `test/games/g5_controller_test.dart`, `test/games/g5_screen_test.dart`

**Interfaces:**
- Consumes: Task 2 `level.demoVoice`；Task 3 `playDemoNarration`。
- Produces: g5 `startDemo` 新时序；B 模式 Demo `demoPraisePulse == true` 且屏幕显示 `g5-praise-button`。

- [ ] **Step 1: 新增 g5 测试（先失败）**

`_make` 增加可选 `GameSettings settings = const GameSettings()` 并传入控制器。新增控制器用例：
```dart
test('Demo A 模式：讲解播完才播动物叫声，2400ms 后回调', () async {
  final env = GameTestEnv();
  addTearDown(env.dispose);
  final c = await _make(env, levelId: 'L1');
  addTearDown(c.dispose);
  var done = 0;
  c.startDemo(() => done++);
  expect(env.audio.voiceLog, ['voice_g5_demo_animals.wav']);
  env.scheduler.advance(const Duration(seconds: 5));
  expect(env.audio.voiceLog, ['voice_g5_demo_animals.wav']);
  expect(c.demoCallFrame, isFalse);

  env.audio.completeNextVoice();
  await flush();
  expect(env.audio.voiceLog.length, 2);
  expect(env.audio.voiceLog.last, startsWith('g5/animals/sounds/sfx_animal_'));
  env.scheduler.advance(const Duration(milliseconds: 500));
  expect(c.demoCallFrame, isTrue);
  env.scheduler.advance(const Duration(milliseconds: 600));
  expect(c.demoCallFrame, isFalse);
  env.scheduler.advance(const Duration(milliseconds: 1299));
  expect(done, 0);
  env.scheduler.advance(const Duration(milliseconds: 1));
  expect(done, 1);
  expect(c.demoActive, isFalse);
  expect(env.todayEvents, isEmpty);
});

test('Demo B 模式：提示图与答对了脉冲，讲解后 2400ms 回调', () async {
  final env = GameTestEnv();
  addTearDown(env.dispose);
  final c = await _make(env, levelId: 'L3');
  addTearDown(c.dispose);
  var done = 0;
  c.startDemo(() => done++);
  expect(env.audio.voiceLog, ['voice_g5_demo_song.wav']);
  expect(c.demoHintPulse, isTrue);
  expect(c.demoPraisePulse, isTrue);
  env.scheduler.advance(const Duration(seconds: 5));
  expect(done, 0);
  env.audio.completeNextVoice();
  await flush();
  env.scheduler.advance(const Duration(milliseconds: 2399));
  expect(done, 0);
  env.scheduler.advance(const Duration(milliseconds: 1));
  expect(done, 1);
  expect(c.demoActive, isFalse);
  expect(c.demoHintPulse, isFalse);
  expect(c.demoPraisePulse, isFalse);
});

test('Demo 语音关闭时立即播放且不播音', () async {
  final env = GameTestEnv();
  addTearDown(env.dispose);
  final c = await _make(
    env,
    levelId: 'L1',
    settings: const GameSettings(demoVoiceEnabled: false),
  );
  addTearDown(c.dispose);
  var done = 0;
  c.startDemo(() => done++);
  expect(env.audio.voiceLog, isEmpty);
  env.scheduler.advance(const Duration(milliseconds: 500));
  expect(c.demoCallFrame, isTrue);
  env.scheduler.advance(const Duration(milliseconds: 1900));
  expect(done, 1);
  expect(env.audio.voiceLog, isEmpty);
});

test('Demo 讲解期间取消：迟到完成不启动动画不回调', () async {
  final env = GameTestEnv();
  addTearDown(env.dispose);
  final c = await _make(env, levelId: 'L1');
  addTearDown(c.dispose);
  var done = 0;
  c.startDemo(() => done++);
  expect(env.audio.voiceLog, ['voice_g5_demo_animals.wav']);
  c.cancelDemo();
  env.audio.completeAllVoices();
  await flush();
  env.scheduler.advance(const Duration(seconds: 5));
  expect(done, 0);
  expect(c.demoActive, isFalse);
  expect(c.demoCallFrame, isFalse);
  expect(env.todayEvents, isEmpty);
});
```
`g5_screen_test.dart` 新增 Widget 测试：B 模式（`levelId: 'L3'`，`phase: GamePhase.demo`）`startDemo(() {})` + pump → `find.byKey(const ValueKey('g5-praise-button'))` findsOneWidget，`find.byKey(const ValueKey('g5-hint'))` findsOneWidget。

Run: `flutter test test/games/g5_controller_test.dart test/games/g5_screen_test.dart`
Expected: FAIL。

- [ ] **Step 2: 实现 G5Controller**

- 字段 `int _demoGeneration = 0;`；`cancelDemo()` 顶部加 `_demoGeneration++;`。
- `startDemo`：`cancelDemo(); _demoActive = true; final generation = ++_demoGeneration;` 保留现有 A/B 分支的初始字段赋值（A：`_demoAnimalId = animals.first.id`、`_demoPraisePulse = true`、`_demoCallFrame = false`；B：`_demoLineIndex = 0`、`_demoHintPulse = true`、并新增 `_demoPraisePulse = true`）；notify；`playDemoNarration(..., voiceRef: level.demoVoice, ... onDone: () => _startDemoAnimation(generation, onDone))`。
- `_startDemoAnimation`：
  - 判代际；A 模式：若 `settings.demoVoiceEnabled && settings.animalSoundsEnabled && animals.isNotEmpty && animals.first.callSound.isNotEmpty` 则 `unawaited(audio.playVoice(callSound, queue:false, interrupt:true))`；+500ms 判代际 `_demoCallFrame=true`+notify；+1100ms 判代际 `_demoCallFrame=false`+notify；
  - B 模式无额外动作；
  - +2400ms `finish()`（判代际 → `cancelDemo(); onDone();`）。
- `cancelDemo` 重置字段保持（外加 `_demoPraisePulse = false` 已有）。

- [ ] **Step 3: 实现 G5Screen**

`showPraise` 改为 `c.praiseEnabled || (demo && c.demoPraisePulse)`（去掉 `c.isAMode &&`）；Demo 中 `onTap: demo ? () {} : c.confirmYes` 保持不可点。

- [ ] **Step 4: 跑测试并提交**

Run: `flutter test test/games/g5_controller_test.dart test/games/g5_screen_test.dart`
Expected: PASS。

```powershell
git add lib/features/games/g5/g5_controller.dart lib/features/games/g5/g5_screen.dart test/games/g5_controller_test.dart test/games/g5_screen_test.dart
git commit -m "feat(games): g5 Demo 增加讲解并展示 B 模式答对了按钮"
```

---

### Task 9: 规格同步 + 全量验证 + APK

**Files:**
- Modify: `docs/superpowers/specs/2026-12-15-game-module-design.md`
- Modify: `docs/superpowers/specs/2026-12-16-game-demo-narration-design.md`（状态改为已评审）

**Interfaces:**
- Consumes: Task 1–8 全部产物。

- [ ] **Step 1: 同步游戏模块规格**

- §4.3 补充字段表：增加五份配置 `levels[].demoVoice` 说明（Demo 讲解语音文件，缺省空串）与 `g1.json` L1 `demo: true`。
- §5.5 Demo 行与 Demo 脚本段：改为「先播本关讲解语音 `demoVoice`（受 `demoVoiceEnabled` 控制；空/关闭/缺失时直接播动画）→ 播本关原有演示动画与任务音 → 动画播完进入 Trial；不再固定 5 秒；跳过按钮保留；讲解期动画状态不动」；更新五游戏脚本要点为顺序式，补 §6.4 的四处画面补齐（g1 L4 沙漏、g1 L5 不要卡、g2 L4 两段幽灵、g5 B 答对了按钮）。
- §6.1 关卡表 g1 L1 `demo` false→true，并说明 L1 讲解文本；§6.4 g4 demo 时序 `0.6s×4 / 3.0s / 4.0s`；§6.5 g5 B Demo 同时脉冲提示图与「答对了」。
- §10.1 文件清单补 `lib/features/games/core/lifecycle/demo_narration.dart` 与 16 条 `voice_g*_demo_*.wav`。
- `2026-12-16-game-demo-narration-design.md` 头部状态：`待评审` → `已评审（2026-12-16 用户确认）`。

- [ ] **Step 2: 全量质量门禁**

```powershell
$env:Path = "E:\flutter\bin;$env:Path"
flutter analyze
flutter test --concurrency=1
Push-Location "E:\开源项目\自闭症\ai4asd\docs\游戏模块\平板游戏素材包V1.0\_tools"
python verify_assets.py
Pop-Location
```
Expected: `No issues found!`；全部测试通过；`PASS: 183 项` / `全部通过 ✓`。若失败，修到全绿再继续，不要跳过。

- [ ] **Step 3: 构建 debug APK（构建产物不入库）**

```powershell
$env:Path = "E:\flutter\bin;$env:Path"
flutter build apk --debug
```
Expected: 构建成功，输出 `build/app/outputs/flutter-apk/app-debug.apk`。记录 APK 时间与大小。

- [ ] **Step 4: 提交文档**

```powershell
git add docs/superpowers/specs/2026-12-15-game-module-design.md docs/superpowers/specs/2026-12-16-game-demo-narration-design.md
git commit -m "docs(games): 同步游戏模块规格与 Demo 讲解设计"
```

- [ ] **Step 5: 汇报**

汇报：新语音时长实测、各关 Demo 总时长（讲解 + 动画估算）、`flutter analyze`/全量测试结果、`verify_assets.py` 结果、APK 路径/时间/大小，以及真机手测提示（五游戏每关进入听讲解→看动画→进 Trial，试一次跳过、断网/删一条讲解语音确认兜底）。
