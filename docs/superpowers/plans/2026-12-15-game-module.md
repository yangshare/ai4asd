# ai4asd 平板游戏模块 实现计划

> **面向 AI 代理的工作者：** 必需子技能：使用 superpowers:subagent-driven-development（推荐）或 superpowers:executing-plans 逐任务实现此计划。步骤使用复选框（`- [ ]`）语法来跟踪进度。

**目标：** 在现有 ai4asd App 内新增「游戏模块」子系统，跑通 Home + 五个游戏（全部配置关卡）核心玩法 + 公共骨架（配置/素材/音频/数据/生命周期/最小家长锁）+ 本地事件与进度记录。

**架构：** `lib/features/games/` 为独立子系统：纯 Dart 控制器（`gN_controller.dart`）持有规则与状态机，依赖注入 `GameScheduler` / `GameAudio` / `GameDataStore` / `GameProgressStore` / `GameConfig`；`gN_screen.dart` 是薄 UI，用 `GameStage`（1920×1200 设计坐标）渲染并把手势坐标转回设计坐标；`GameShellScreen` 统一加载配置、驱动 `GameLifecycleController`（Welcome→Demo→Trial→Reward→Bye）、挂载 `ParentLockHost` 与系统返回拦截；`ParentLockHost` 同时服务 Home 与各游戏页。

**技术栈：** Flutter 3.50.2 / Dart 3.14.2（SDK 位于 `E:\flutter`，每个 PowerShell 会话先执行 `$env:Path = "E:\flutter\bin;$env:Path"`）、Riverpod 3.5、go_router 18.2、audioplayers 6.8.1、path_provider 2.1.6、flutter_test + mocktail、PowerShell 7、Python 3.13（仅素材离线校准脚本用）。

**上游设计：** `docs/superpowers/specs/2026-12-15-game-module-design.md`

**执行分支：** `dev`（当前分支）。不推送、不建 PR；每个任务结束提交一次。

---

## 执行前必读

- 目标平台 Windows，统一用 **PowerShell 工具**与 Windows 原生路径；Python 用 `python`，Flutter 用 `$env:Path = "E:\flutter\bin;$env:Path"` 后的 `flutter`。
- 现有仓库 Dart 代码是旧版 `dart format`（short style）排版。**不要对整文件跑 `dart format`**；新增代码保持本节给出的排版即可。
- 中文仓库路径下 `flutter build apk --debug` 可能打印 `aapt` 的 `Illegal byte sequence` 日志，属已知非致命现象（见项目记忆），只看最终 `Built build\app\outputs\flutter-apk\app-debug.apk`。
- 游戏页面里的灰灰序列帧（`HuihuiPlayer`）与礼花粒子（`GameCelebration`）是持续动画；游戏模块的 widget 测试**不要用 `pumpAndSettle()`**，统一用 `await tester.pump()` / `await tester.pump(Duration(...))`，并在用例结束前 `await tester.pumpWidget(const SizedBox());` 卸载动画。
- 控制器测试与 widget 测试的异步完成统一用 `flush()`（连续 10 次 `await Future<void>.microtask(() {})`，纯微任务，widget 测试的 FakeAsync 也可推进，不用 `Future.delayed`）；手动调度器用 `scheduler.advance(Duration)` 推进，widget 测试重建帧用 `await tester.pump()`。
- 本计划中所有事件的 `ts`、`duration_ms` 都取自 `scheduler.now()`（`GameScheduler` 注入的时钟），不在控制器里调用 `DateTime.now()`。

## 文件结构

| 文件 | 动作 | 职责 |
|---|---|---|
| `assets/games/**` | 创建（从素材包复制） | 205 个素材文件 + 补充后的 5 份配置 |
| `tools/calibrate_g5_timings.py` | 创建 | 离线生成 g5 每句 `charTimingsMs` 与 `gapPositions` |
| `pubspec.yaml` | 修改 | 登记 `assets/games/` 下全部含文件目录 |
| `lib/features/games/core/lifecycle/game_scheduler.dart` | 创建 | `GameScheduler`/`GameTimer` 抽象 + 生产 `TimerGameScheduler` |
| `lib/features/games/core/config/game_settings.dart` | 创建 | `GameSettings` 表 5 默认模型 + `ConfigReader` 宽松解析助手 |
| `lib/features/games/core/config/g1_config.dart` … `g5_config.dart` | 创建 | 五个游戏的强类型配置模型 + `fromJson` + `fallback` |
| `lib/features/games/core/config/game_config_repository.dart` | 创建 | 覆盖层优先、bundled 兜底、损坏回退内置默认并写日志 |
| `lib/features/games/core/assets/game_asset_resolver.dart` | 创建 | 路径解析、灰灰帧表、缺素材去重日志 |
| `lib/features/games/core/assets/game_asset_image.dart` | 创建 | 图片加载 + 缺图占位 + `reportMissing` |
| `lib/features/games/core/assets/huihui_player.dart` | 创建 | 灰灰 8 套序列帧 12fps 播放器 |
| `lib/features/games/core/audio/game_audio.dart` | 创建 | 三通道音频抽象接口 |
| `lib/features/games/core/audio/audioplayers_game_audio.dart` | 创建 | audioplayers 实现（队列/去重/分段/后端可注入） |
| `lib/features/games/core/data/game_event.dart` | 创建 | 表 8 十二字段事件模型 + 本地时间戳格式化 |
| `lib/features/games/core/data/game_data_store.dart` | 创建 | 事件落盘 `events/YYYY-MM-DD.json` + 错误日志 |
| `lib/features/games/core/data/game_progress.dart` | 创建 | 进度模型 + 关卡推进纯函数 `settleRoundProgress` |
| `lib/features/games/core/data/game_progress_store.dart` | 创建 | 读写 `progress.json` |
| `lib/features/games/core/lifecycle/game_lifecycle.dart` | 创建 | 五阶段枚举、`GameRuntime` 接口、`GameLifecycleController` |
| `lib/features/games/core/lifecycle/game_shell_screen.dart` | 创建 | 统一壳：配置/进度加载、Runtime 装配、阶段覆盖层、家长锁、前后台 |
| `lib/features/games/core/stage/game_stage.dart` | 创建 | 1920×1200 letterbox + `inflateByPercent` 几何助手 |
| `lib/features/games/core/widgets/game_pressable.dart` | 创建 | 统一按下反馈（≤100ms） |
| `lib/features/games/core/widgets/game_praise_button.dart` | 创建 | 家长「答对了」/「继续」按钮 |
| `lib/features/games/core/widgets/game_placeholder.dart` | 创建 | 缺图占位块（带素材 ID） |
| `lib/features/games/core/widgets/game_skip_button.dart` | 创建 | Demo 左上角跳过按钮 |
| `lib/features/games/core/widgets/game_celebration.dart` | 创建 | 程序粒子（泡泡雨/礼花） |
| `lib/features/games/core/games_providers.dart` | 创建 | Riverpod providers（目录/时钟/配置/素材/音频/数据/进度/随机） |
| `lib/features/games/home/parent_lock.dart` | 创建 | `ParentGateHotspot`、`ParentPanel`、`ParentLockHost` |
| `lib/features/games/home/games_home_screen.dart` | 创建 | 五入口 Home + 家长锁 |
| `lib/features/games/g1/g1_controller.dart`、`g1_screen.dart` | 创建 | 我想要 |
| `lib/features/games/g2/g2_prompt_builder.dart`、`g2_controller.dart`、`g2_screen.dart` | 创建 | 听指令小管家 |
| `lib/features/games/g3/g3_controller.dart`、`g3_screen.dart` | 创建 | 泡泡轮流站 |
| `lib/features/games/g4/g4_controller.dart`、`g4_screen.dart` | 创建 | 照顾灰灰 |
| `lib/features/games/g5/g5_controller.dart`、`g5_screen.dart` | 创建 | 灰灰音乐会 |
| `lib/features/today/today_screen.dart` | 修改 | AppBar 增加「游戏」图标 |
| `lib/app/router.dart` | 修改 | 新增 `/games` 与 `/games/:gameId` |
| `lib/main.dart` | 修改 | override `gameDocumentsDirProvider` |
| `test/support/game_test_support.dart` | 创建/逐步扩展 | `ManualGameScheduler`、`FakeGameAudio`、`FakeGameAudioBackend`、`GameTestEnv`、`flush` |
| `test/games/games_assets_test.dart` | 创建 | 素材/配置完整性测试 |
| `test/games/game_config_test.dart` | 创建 | 配置解析/默认/损坏/覆盖层测试 |
| `test/games/game_asset_resolver_test.dart` | 创建 | 路径解析/帧表/缺图日志/占位测试 |
| `test/games/game_audio_controller_test.dart` | 创建 | 队列/中断/去重/音量/缺失/分段/重听测试 |
| `test/games/game_data_store_test.dart` | 创建 | 事件字段/落盘/跨天/写失败测试 |
| `test/games/game_progress_store_test.dart` | 创建 | 默认/round-trip/损坏/推进规则测试 |
| `test/games/game_lifecycle_test.dart` | 创建 | 五阶段/跳过/兜底/Reward 10 秒/Bye 覆盖测试 |
| `test/games/game_scheduler_test.dart` | 创建 | 手动调度器推进/暂停测试 |
| `test/games/parent_lock_test.dart` | 创建 | 长按 3000ms/松手重置测试 |
| `test/games/parent_lock_sheet_test.dart` | 创建 | Home 家长锁面板/关闭/退出测试 |
| `test/games/games_home_test.dart` | 创建 | 今日计划入口/Home 五入口/返回拦截测试 |
| `test/games/g1_controller_test.dart`、`g1_screen_test.dart` | 创建 | g1 控制器与屏幕测试 |
| `test/games/g2_prompt_builder_test.dart`、`g2_controller_test.dart`、`g2_screen_test.dart` | 创建 | g2 测试 |
| `test/games/g3_controller_test.dart`、`g3_screen_test.dart` | 创建 | g3 测试 |
| `test/games/g4_controller_test.dart`、`g4_screen_test.dart` | 创建 | g4 测试 |
| `test/games/g5_controller_test.dart`、`g5_screen_test.dart` | 创建 | g5 测试 |
| `test/games/game_shell_test.dart`、`games_error_handling_test.dart` | 创建 | 壳集成/未知 id/缺素材/缺音/损坏配置测试 |

---

### 任务 0：计划入库

**文件：**
- 创建：`docs/superpowers/plans/2026-12-15-game-module.md`

- [ ] **步骤 1：确认工作区状态**

  运行：`git status --porcelain`
  预期：只出现 `?? docs/superpowers/plans/2026-12-15-game-module.md`。

- [ ] **步骤 2：Commit 计划**

  ```powershell
  git add docs/superpowers/plans/2026-12-15-game-module.md
  git commit -m "docs(games): 平板游戏模块实现计划" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
  ```

  预期：提交成功；`git status --porcelain` 无输出。

---

### 任务 1：素材接入与配置副本

**文件：**
- 创建：`assets/games/**`（从 `docs/游戏模块/平板游戏素材包V1.0/assets/` 复制 205 个文件）
- 创建：`tools/calibrate_g5_timings.py`
- 修改：`assets/games/config/g2.json`、`g3.json`、`g5.json`
- 修改：`pubspec.yaml`
- 测试：`test/games/games_assets_test.dart`

- [ ] **步骤 1：先写素材完整性测试（TDD 红灯）**

  创建 `test/games/games_assets_test.dart`：

  ```dart
  import 'dart:convert';
  import 'dart:io';

  import 'package:flutter_test/flutter_test.dart';

  Map<String, dynamic> _config(String id) =>
      jsonDecode(File('assets/games/config/$id.json').readAsStringSync())
          as Map<String, dynamic>;

  String? _resolveRef(String ref) {
    if (ref.startsWith('assets/')) return ref;
    if (ref.contains('/')) return 'assets/games/$ref';
    if (ref.startsWith('voice_')) return 'assets/games/common/voice/$ref';
    if (ref.startsWith('sfx_')) return 'assets/games/common/sfx/$ref';
    if (ref.startsWith('ui_')) return 'assets/games/common/ui/$ref';
    return 'assets/games/$ref';
  }

  void _collectMedia(Object? node, List<String> out) {
    if (node is String) {
      if (node.endsWith('.png') ||
          node.endsWith('.jpg') ||
          node.endsWith('.wav')) {
        out.add(node);
      }
    } else if (node is List) {
      for (final item in node) {
        _collectMedia(item, out);
      }
    } else if (node is Map) {
      for (final value in node.values) {
        _collectMedia(value, out);
      }
    }
  }

  void main() {
    test('assets/games 共 205 个文件且未复制 _tools', () {
      final root = Directory('assets/games');
      expect(root.existsSync(), isTrue);
      final files = root
          .listSync(recursive: true)
          .whereType<File>()
          .toList();
      expect(files.length, 205);
      for (final file in files) {
        expect(file.path.contains('_tools'), isFalse, reason: file.path);
      }
    });

    test('五份配置引用的图片/音频均存在', () {
      for (final gameId in ['g1', 'g2', 'g3', 'g4', 'g5']) {
        final refs = <String>[];
        _collectMedia(_config(gameId), refs);
        expect(refs, isNotEmpty, reason: gameId);
        for (final ref in refs) {
          final path = _resolveRef(ref)!;
          expect(File(path).existsSync(), isTrue,
              reason: '$gameId 引用不存在: $ref -> $path');
        }
      }
    });

    test('灰灰 8 套序列帧帧数与路径齐全', () {
      const counts = {
        'idle': 2,
        'walk': 8,
        'happy': 8,
        'encourage': 6,
        'clap': 6,
        'eat': 10,
        'sleepy': 8,
        'dance': 12,
      };
      counts.forEach((name, count) {
        for (var i = 1; i <= count; i++) {
          final num = i.toString().padLeft(4, '0');
          final path =
              'assets/games/common/huihui/huihui_$name/huihui_${name}_$num.png';
          expect(File(path).existsSync(), isTrue, reason: path);
        }
      });
    });

    test('g2 配置补充字段完整', () {
      final data = _config('g2');
      expect(data['trialsPerRound'], 4);
      final askVoices = (data['askVoices'] as Map).keys.toSet();
      final askTexts = (data['askTexts'] as Map).keys.toSet();
      expect(data['askTexts'], isA<Map>());
      expect(askTexts, askVoices);
      expect(askTexts.length, 17);
      final items = (data['items'] as List).cast<Map>();
      for (final item in items) {
        expect(item['voiceKey'], isA<String>());
        expect((item['voiceKey'] as String).isNotEmpty, isTrue);
        expect(item['colorKey'], isA<String>());
        expect((item['colorKey'] as String).isNotEmpty, isTrue);
      }
    });

    test('g3 配置补充 bg 与各关 sway', () {
      final data = _config('g3');
      expect(data['bg'], 'g3/bg_fallback_sky.jpg');
      expect(File('assets/games/g3/bg_fallback_sky.jpg').existsSync(), isTrue);
      final levels = (data['levels'] as List).cast<Map>();
      final sw = {for (final l in levels) l['id'] as String: l['sway']};
      expect(sw, {'L1': 40, 'L2': 60, 'L3': 70, 'L4': 80});
    });

    test('g5 配置 gapPositions 与 charTimingsMs 合法', () {
      final data = _config('g5');
      final gapPositions = data['gapPositions'] as Map<String, dynamic>;
      expect(gapPositions.keys.toSet(), {'1', '2', '3'});
      expect(gapPositions['1'], [4]);
      expect(gapPositions['2'], [2, 4]);
      expect(gapPositions['3'], [2, 4, 5]);
      final songs = (data['songs'] as List).cast<Map>();
      expect(songs, isNotEmpty);
      for (final song in songs) {
        final lines = (song['lines'] as List).cast<Map>();
        for (final line in lines) {
          final text = line['text'] as String;
          final timings = (line['charTimingsMs'] as List).cast<int>();
          expect(timings.length, text.length + 1, reason: text);
          expect(timings.first, 0, reason: text);
          expect(timings.last, greaterThan(0), reason: text);
          for (var i = 1; i < timings.length; i++) {
            expect(timings[i], greaterThan(timings[i - 1]),
                reason: '$text 第 $i 项非严格递增');
          }
          for (final positions in gapPositions.values) {
            for (final p in (positions as List).cast<int>()) {
              expect(p, greaterThanOrEqualTo(1));
              expect(p, lessThan(text.length));
            }
          }
        }
      }
    });
  }
  ```

- [ ] **步骤 2：运行测试确认失败**

  运行：
  ```powershell
  $env:Path = "E:\flutter\bin;$env:Path"; flutter test test/games/games_assets_test.dart
  ```
  预期：FAIL，提示 `assets/games` 不存在或配置文件读取失败。

- [ ] **步骤 3：复制素材包 `assets/` 到 `assets/games/`**

  运行：
  ```powershell
  $src = "docs\游戏模块\平板游戏素材包V1.0\assets"
  $dst = "assets\games"
  if (Test-Path $dst) { Remove-Item -Recurse -Force $dst }
  New-Item -ItemType Directory -Force $dst | Out-Null
  Copy-Item -Recurse -Force "$src\*" $dst
  (Get-ChildItem -Recurse -File $dst).Count
  ```
  预期：输出 `205`；`assets/games/` 下没有 `_tools`。

- [ ] **步骤 4：创建 g5 离线校准脚本并运行**

  创建 `tools/calibrate_g5_timings.py`：

  ```python
  #!/usr/bin/env python3
  """离线校准 g5.json 每句 charTimingsMs，并写入顶层 gapPositions。

  用法（仓库根目录）：
      python tools/calibrate_g5_timings.py
  """
  import json
  import math
  import struct
  import wave
  from pathlib import Path

  ROOT = Path(__file__).resolve().parent.parent
  CONFIG = ROOT / "assets" / "games" / "config" / "g5.json"
  ASSETS_ROOT = ROOT / "assets" / "games"
  GAP_POSITIONS = {"1": [4], "2": [2, 4], "3": [2, 4, 5]}
  FRAME_MS = 20


  def read_wav(path: Path) -> tuple[list[float], int]:
      with wave.open(str(path), "rb") as w:
          sr = w.getframerate()
          channels = w.getnchannels()
          width = w.getsampwidth()
          frames = w.getnframes()
          raw = w.readframes(frames)
      if width != 2:
          raise ValueError(f"仅支持 16bit wav: {path}")
      samples = struct.unpack(f"<{frames * channels}h", raw)
      if channels > 1:
          mono = [
              sum(samples[i : i + channels]) / channels
              for i in range(0, len(samples), channels)
          ]
      else:
          mono = list(samples)
      return mono, sr


  def speech_span(samples: list[float], sr: int, total_ms: int) -> tuple[int, int]:
      hop = max(1, int(sr * FRAME_MS / 1000))
      rms: list[float] = []
      for i in range(0, len(samples) - hop + 1, hop):
          chunk = samples[i : i + hop]
          rms.append(math.sqrt(sum(x * x for x in chunk) / len(chunk)))
      if not rms:
          return 0, total_ms
      smooth = []
      for i in range(len(rms)):
          window = rms[max(0, i - 1) : min(len(rms), i + 2)]
          smooth.append(sum(window) / len(window))
      peak = max(smooth)
      if peak <= 0:
          return 0, total_ms
      threshold = peak * 0.10
      active = [i for i, v in enumerate(smooth) if v > threshold]
      if not active:
          return 0, total_ms
      start_ms = active[0] * FRAME_MS
      end_ms = min(total_ms, (active[-1] + 1) * FRAME_MS)
      return start_ms, end_ms


  def char_timings_ms(path: Path, text: str) -> list[int]:
      samples, sr = read_wav(path)
      total_ms = max(1, round(len(samples) * 1000 / sr))
      n = len(text)
      if n == 0:
          return [0, total_ms]
      start_ms, end_ms = speech_span(samples, sr, total_ms)
      if end_ms - start_ms < n * 40:
          start_ms, end_ms = 0, total_ms
      usable_end = min(end_ms, total_ms - 1)
      times = [0]
      for i in range(1, n):
          t = round(start_ms + (usable_end - start_ms) * i / n)
          t = max(t, times[-1] + 1)
          t = min(t, total_ms - (n - i + 1))
          if t <= times[-1]:
              # 音频过短，退化均匀分布
              return [0] + [round(total_ms * i / n) for i in range(1, n + 1)]
          times.append(t)
      times.append(total_ms)
      return times


  def main() -> None:
      data = json.loads(CONFIG.read_text(encoding="utf-8"))
      data["gapPositions"] = GAP_POSITIONS
      for song in data.get("songs", []):
          for line in song.get("lines", []):
              audio = ASSETS_ROOT / line["audio"]
              if not audio.exists():
                  raise FileNotFoundError(audio)
              line["charTimingsMs"] = char_timings_ms(audio, line["text"])
      CONFIG.write_text(
          json.dumps(data, ensure_ascii=False, indent=2) + "\n",
          encoding="utf-8",
      )
      for song in data.get("songs", []):
          for line in song.get("lines", []):
              print(line["audio"], line["text"], line["charTimingsMs"])


  if __name__ == "__main__":
      main()
  ```

  运行：
  ```powershell
  python tools/calibrate_g5_timings.py
  ```
  预期：打印 6 行 `g5/songs/star_l0N.wav ... [0, ..., 2xxx]`，数组长度 8、严格递增、首项 0、末项约 2400–2600。

- [ ] **步骤 5：为 g2、g3 配置补充 §4.3 字段**

  运行：
  ```powershell
  @'
  import json
  from pathlib import Path

  p = Path("assets/games/config/g2.json")
  data = json.loads(p.read_text(encoding="utf-8"))
  data["trialsPerRound"] = 4
  mapping = {
      "apple_red": ("apple", "red"),
      "apple_green": ("apple", "green"),
      "banana_yellow": ("banana", "yellow"),
      "car_blue": ("car", "blue"),
      "ball_red": ("ball", "red"),
      "block_colorful": ("block", "colorful"),
  }
  for item in data["items"]:
      vk, ck = mapping[item["id"]]
      item["voiceKey"] = vk
      item["colorKey"] = ck
  data["askTexts"] = {
      "tap_apple": "点苹果",
      "tap_banana": "点香蕉",
      "tap_car": "点小汽车",
      "tap_ball": "点皮球",
      "tap_block": "点积木",
      "putin_apple": "把苹果放进篮子",
      "putin_ball": "把皮球放进篮子",
      "give_car": "把小汽车给灰灰",
      "give_block": "把积木给灰灰",
      "color_red_apple": "红色的苹果",
      "color_green_apple": "绿色的苹果",
      "color_yellow_banana": "黄色的香蕉",
      "color_blue_car": "蓝色的小汽车",
      "seq_apple_banana": "先放苹果，再放香蕉",
      "seq_car_ball": "先放小汽车，再放皮球",
      "cat_eat": "把吃的东西给灰灰",
      "cat_toy": "把玩的东西给灰灰",
  }
  p.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

  p = Path("assets/games/config/g3.json")
  data = json.loads(p.read_text(encoding="utf-8"))
  data["bg"] = "g3/bg_fallback_sky.jpg"
  sway = {"L1": 40, "L2": 60, "L3": 70, "L4": 80}
  for level in data["levels"]:
      level["sway"] = sway[level["id"]]
  p.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
  print("g2/g3 config patched")
  '@ | python -
  ```
  预期：输出 `g2/g3 config patched`。

- [ ] **步骤 6：在 `pubspec.yaml` 登记全部素材目录**

  `pubspec.yaml` 的 `flutter: assets:` 在现有 6 条之后追加：

  ```yaml
      - assets/games/config/
      - assets/games/common/ui/
      - assets/games/common/sfx/
      - assets/games/common/voice/
      - assets/games/common/huihui/
      - assets/games/common/huihui/huihui_idle/
      - assets/games/common/huihui/huihui_walk/
      - assets/games/common/huihui/huihui_happy/
      - assets/games/common/huihui/huihui_encourage/
      - assets/games/common/huihui/huihui_clap/
      - assets/games/common/huihui/huihui_eat/
      - assets/games/common/huihui/huihui_sleepy/
      - assets/games/common/huihui/huihui_dance/
      - assets/games/g1/bg/
      - assets/games/g1/items/
      - assets/games/g1/givers/
      - assets/games/g2/bg/
      - assets/games/g2/items/
      - assets/games/g2/containers/
      - assets/games/g3/
      - assets/games/g3/avatars/
      - assets/games/g3/bubbles/
      - assets/games/g4/bg/
      - assets/games/g4/foods/
      - assets/games/g4/tools/
      - assets/games/g5/bg/
      - assets/games/g5/animals/
      - assets/games/g5/animals/sounds/
      - assets/games/g5/songs/
      - assets/games/g5/hints/
  ```

- [ ] **步骤 7：运行素材测试确认通过**

  运行：
  ```powershell
  $env:Path = "E:\flutter\bin;$env:Path"; flutter test test/games/games_assets_test.dart
  ```
  预期：全部 PASS（6 个用例）。

- [ ] **步骤 8：Commit**

  ```powershell
  git add assets/games tools/calibrate_g5_timings.py pubspec.yaml test/games/games_assets_test.dart
  git commit -m "feat(games): 接入平板游戏素材与配置副本" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
  ```

---

### 任务 2：调度器、配置模型与仓库

**文件：**
- 创建：`lib/features/games/core/lifecycle/game_scheduler.dart`
- 创建：`lib/features/games/core/config/game_settings.dart`
- 创建：`lib/features/games/core/config/g1_config.dart`、`g2_config.dart`、`g3_config.dart`、`g4_config.dart`、`g5_config.dart`
- 创建：`lib/features/games/core/config/game_config_repository.dart`
- 创建：`lib/features/games/core/games_providers.dart`
- 创建：`test/support/game_test_support.dart`
- 测试：`test/games/game_config_test.dart`、`test/games/game_scheduler_test.dart`

- [ ] **步骤 1：创建 `game_scheduler.dart`**

  ```dart
  import 'dart:async';

  /// 可取消的定时句柄。
  abstract class GameTimer {
    void cancel();
    bool get isActive;
  }

  /// 游戏模块统一调度器：延时 + 游戏时钟（暂停时时钟与计时一起冻结）。
  abstract class GameScheduler {
    DateTime now();
    GameTimer schedule(Duration delay, void Function() callback);
    void pause();
    void resume();
    void dispose();
  }

  /// 生产实现：基于 Timer；pause 时取消全部定时器，resume 按剩余时间重排。
  class TimerGameScheduler implements GameScheduler {
    TimerGameScheduler({DateTime Function()? now}) : _realNow = now ?? DateTime.now;

    final DateTime Function() _realNow;
    final List<_TimerEntry> _entries = [];
    Duration _frozen = Duration.zero;
    DateTime? _pausedReal;
    bool _disposed = false;

    @override
    DateTime now() {
      final current = _pausedReal ?? _realNow();
      return current.subtract(_frozen);
    }

    @override
    GameTimer schedule(Duration delay, void Function() callback) {
      final entry = _TimerEntry(now().add(delay), callback);
      if (_disposed) {
        entry.active = false;
        return entry;
      }
      _entries.add(entry);
      if (_pausedReal == null) _arm(entry);
      return entry;
    }

    void _arm(_TimerEntry entry) {
      if (entry.timer != null) return;
      final remaining = entry.due.difference(now());
      entry.timer = Timer(
        remaining <= Duration.zero ? Duration.zero : remaining,
        () => _fire(entry),
      );
    }

    void _fire(_TimerEntry entry) {
      entry.timer = null;
      if (_disposed || !entry.active || _pausedReal != null) return;
      entry.active = false;
      _entries.remove(entry);
      entry.callback();
    }

    @override
    void pause() {
      if (_pausedReal != null || _disposed) return;
      _pausedReal = _realNow();
      for (final entry in _entries) {
        entry.timer?.cancel();
        entry.timer = null;
      }
    }

    @override
    void resume() {
      final pausedReal = _pausedReal;
      if (pausedReal == null || _disposed) return;
      _frozen = _frozen + _realNow().difference(pausedReal);
      _pausedReal = null;
      for (final entry in _entries) {
        if (entry.active) _arm(entry);
      }
    }

    @override
    void dispose() {
      _disposed = true;
      for (final entry in _entries) {
        entry.timer?.cancel();
        entry.active = false;
      }
      _entries.clear();
    }
  }

  class _TimerEntry implements GameTimer {
    _TimerEntry(this.due, this.callback);

    final DateTime due;
    final void Function() callback;
    Timer? timer;
    bool active = true;

    @override
    bool get isActive => active;

    @override
    void cancel() {
      active = false;
      timer?.cancel();
      timer = null;
    }
  }
  ```

- [ ] **步骤 2：创建 `game_settings.dart`（表 5 默认值 + 配置解析助手）**

  ```dart
  /// 游戏配置公共接口。
  abstract class GameConfig {
    String get gameId;
    List<String> get levelIds;
  }

  /// 表 5 家长设置默认模型（本期只读，无 UI）。
  class GameSettings {
    const GameSettings({
      this.dailyLimitMinutes = 20,
      this.roundLimitMinutes = 8,
      this.voiceVolume = 70,
      this.sfxEnabled = true,
      this.animalSoundsEnabled = true,
      this.demoVoiceEnabled = true,
      this.vocalConfirmButton = false,
      this.flowChartEnabled = true,
      this.levelSelection = 'auto',
      this.givers = const [],
      this.reinforcers = const [],
      this.songGap = const {},
      this.resetData = false,
    });

    final int dailyLimitMinutes;
    final int roundLimitMinutes;
    final int voiceVolume;
    final bool sfxEnabled;
    final bool animalSoundsEnabled;
    final bool demoVoiceEnabled;
    final bool vocalConfirmButton;
    final bool flowChartEnabled;
    final String levelSelection;
    final List<String> givers;
    final List<String> reinforcers;
    final Map<String, Object?> songGap;
    final bool resetData;
  }

  /// 宽松读取 JSON 字段：缺失/类型不符时记入 [issues] 并返回默认值。
  class ConfigReader {
    ConfigReader(this.json, {List<String>? issues, this.prefix = ''})
        : issues = issues ?? [];

    final Map<String, dynamic> json;
    final List<String> issues;
    final String prefix;

    void issue(String message) => issues.add('$prefix$message');

    String string(String key, String fallback) {
      final v = json[key];
      if (v is String) return v;
      if (!json.containsKey(key) || v == null) {
        issue('$key 缺失，使用默认值');
      } else {
        issue('$key 类型不符，使用默认值');
      }
      return fallback;
    }

    String optionalString(String key, String fallback) {
      final v = json[key];
      if (!json.containsKey(key) || v == null) return fallback;
      if (v is String) return v;
      issue('$key 类型不符，使用默认值');
      return fallback;
    }

    String? nullableString(String key) {
      final v = json[key];
      if (!json.containsKey(key) || v == null) return null;
      if (v is String) return v;
      issue('$key 类型不符，按 null 处理');
      return null;
    }

    int integer(String key, int fallback, {int? min, int? max}) {
      final v = json[key];
      if (v is num) {
        var result = v.toInt();
        if (min != null && result < min) result = min;
        if (max != null && result > max) result = max;
        return result;
      }
      if (!json.containsKey(key) || v == null) {
        issue('$key 缺失，使用默认值');
      } else {
        issue('$key 类型不符，使用默认值');
      }
      return fallback;
    }

    int optionalInt(String key, int fallback, {int? min, int? max}) {
      final v = json[key];
      if (v == null) return fallback;
      if (v is num) {
        var result = v.toInt();
        if (min != null && result < min) result = min;
        if (max != null && result > max) result = max;
        return result;
      }
      issue('$key 类型不符，使用默认值');
      return fallback;
    }

    bool boolean(String key, bool fallback) {
      final v = json[key];
      if (v is bool) return v;
      if (!json.containsKey(key) || v == null) {
        issue('$key 缺失，使用默认值');
      } else {
        issue('$key 类型不符，使用默认值');
      }
      return fallback;
    }

    bool optionalBool(String key, bool fallback) {
      final v = json[key];
      if (v == null) return fallback;
      if (v is bool) return v;
      issue('$key 类型不符，使用默认值');
      return fallback;
    }

    List<dynamic> list(String key, List<dynamic> fallback) {
      final v = json[key];
      if (v is List) return v;
      if (!json.containsKey(key) || v == null) {
        issue('$key 缺失，使用默认值');
      } else {
        issue('$key 类型不符，使用默认值');
      }
      return fallback;
    }

    Map<String, String> stringMap(String key) {
      final v = json[key];
      if (v is Map) {
        final out = <String, String>{};
        v.forEach((k, value) {
          if (k is String && value is String && value.isNotEmpty) {
            out[k] = value;
          } else {
            issue('$key.$k 类型不符，已忽略');
          }
        });
        return out;
      }
      issue('$key 缺失或类型不符，使用空映射');
      return const {};
    }

    Map<String, dynamic> optionalMap(
      String key,
      Map<String, dynamic> fallback,
    ) {
      final v = json[key];
      if (v is Map<String, dynamic>) return v;
      if (v is Map) return v.map((k, value) => MapEntry(k.toString(), value));
      if (!json.containsKey(key) || v == null) {
        issue('$key 缺失，使用默认值');
      } else {
        issue('$key 类型不符，使用默认值');
      }
      return fallback;
    }

    List<int> optionalIntList(String key) {
      final v = json[key];
      if (v == null) return const [];
      if (v is List) {
        final out = <int>[];
        for (final item in v) {
          if (item is num) {
            out.add(item.toInt());
          } else {
            issue('$key 含非数字项，按空列表处理');
            return const [];
          }
        }
        return out;
      }
      issue('$key 类型不符，按空列表处理');
      return const [];
    }
  }
  ```

- [ ] **步骤 3：创建 `g1_config.dart`**

  ```dart
  import 'game_settings.dart';

  class G1Giver {
    const G1Giver({
      required this.name,
      required this.photo,
      required this.voice,
    });

    final String name;
    final String photo;
    final String voice;
  }

  class G1Item {
    const G1Item({
      required this.id,
      required this.label,
      required this.photo,
      this.voice = '',
    });

    final String id;
    final String label;
    final String photo;
    final String voice;
  }

  class G1Pass {
    const G1Pass({required this.type, this.count = 1});

    final String type;
    final int count;

    static G1Pass fromJson(
      Map<String, dynamic> json, {
      List<String>? issues,
      String prefix = '',
    }) {
      final r = ConfigReader(json, issues: issues, prefix: prefix);
      return G1Pass(
        type: r.optionalString('type', 'parent_judge'),
        count: r.optionalInt('count', 1, min: 1),
      );
    }
  }

  class G1Level {
    const G1Level({
      required this.id,
      required this.choices,
      required this.demo,
      required this.wait,
      required this.special,
      required this.pass,
      this.hourglass = 'ui_hourglass@2x.png',
    });

    final String id;
    final int choices;
    final bool demo;
    final int wait;
    final String special;
    final String hourglass;
    final G1Pass pass;

    static G1Level fromJson(
      Map<String, dynamic> json, {
      List<String>? issues,
      String prefix = '',
    }) {
      final out = issues ?? <String>[];
      final r = ConfigReader(json, issues: out, prefix: prefix);
      final passRaw = json['pass'];
      G1Pass pass = const G1Pass(type: 'parent_judge', count: 1);
      if (passRaw is Map<String, dynamic>) {
        pass = G1Pass.fromJson(passRaw, issues: out, prefix: '${prefix}pass.');
      } else {
        r.issue('pass 缺失，使用默认 parent_judge');
      }
      return G1Level(
        id: r.string('id', 'L1'),
        choices: r.integer('choices', 2, min: 1),
        demo: r.boolean('demo', false),
        wait: r.integer('wait', 0, min: 0),
        special: r.string('special', 'none'),
        hourglass: r.optionalString('hourglass', 'ui_hourglass@2x.png'),
        pass: pass,
      );
    }
  }

  const _defaultG1Givers = <G1Giver>[
    G1Giver(
      name: '妈妈',
      photo: 'g1/givers/g1_giver_mama_normal@2x.png',
      voice: 'voice_g1_give_mama.wav',
    ),
    G1Giver(
      name: '爸爸',
      photo: 'g1/givers/g1_giver_baba_normal@2x.png',
      voice: 'voice_g1_give_baba.wav',
    ),
    G1Giver(
      name: '奶奶',
      photo: 'g1/givers/g1_giver_nainai_normal@2x.png',
      voice: 'voice_g1_give_nainai.wav',
    ),
  ];

  const _defaultG1Items = <G1Item>[
    G1Item(
      id: 'bubble',
      label: '泡泡水',
      photo: 'g1/items/g1_item_bubble_normal@2x.png',
      voice: 'voice_g1_want_bubble.wav',
    ),
    G1Item(
      id: 'yogurt',
      label: '酸奶',
      photo: 'g1/items/g1_item_yogurt_normal@2x.png',
      voice: 'voice_g1_want_yogurt.wav',
    ),
    G1Item(
      id: 'cookie',
      label: '饼干',
      photo: 'g1/items/g1_item_cookie_normal@2x.png',
      voice: 'voice_g1_want_cookie.wav',
    ),
  ];

  const _defaultG1NoCard = G1Item(
    id: 'no',
    label: '不要',
    photo: 'g1/items/g1_item_no_normal@2x.png',
  );

  class G1Config implements GameConfig {
    const G1Config({
      required this.gameId,
      required this.trialsPerRound,
      required this.waitSeconds,
      required this.vocalConfirmButton,
      required this.bg,
      required this.askVoice,
      required this.praiseVoice,
      required this.waitVoice,
      required this.noVoice,
      required this.rewardSfx,
      required this.givers,
      required this.items,
      required this.noCard,
      required this.levels,
    });

    final String gameId;
    final int trialsPerRound;
    final int waitSeconds;
    final bool vocalConfirmButton;
    final String bg;
    final String askVoice;
    final String praiseVoice;
    final String waitVoice;
    final String noVoice;
    final String rewardSfx;
    final List<G1Giver> givers;
    final List<G1Item> items;
    final G1Item noCard;
    final List<G1Level> levels;

    @override
    List<String> get levelIds => levels.map((l) => l.id).toList();

    G1Level firstLevel() => levels.first;

    G1Level levelById(String? id) {
      for (final level in levels) {
        if (level.id == id) return level;
      }
      return levels.first;
    }

    static G1Config fallback() => G1Config(
          gameId: 'g1',
          trialsPerRound: 4,
          waitSeconds: 3,
          vocalConfirmButton: false,
          bg: 'g1/bg/g1_bg_home.jpg',
          askVoice: 'voice_g1_ask_01.wav',
          praiseVoice: 'voice_g1_praise_01.wav',
          waitVoice: 'voice_g1_wait_01.wav',
          noVoice: 'voice_g1_no_01.wav',
          rewardSfx: 'sfx_reward_jingle.wav',
          givers: _defaultG1Givers,
          items: _defaultG1Items,
          noCard: _defaultG1NoCard,
          levels: const [
            G1Level(
              id: 'L1',
              choices: 2,
              demo: false,
              wait: 0,
              special: 'none',
              pass: G1Pass(type: 'streak', count: 3),
            ),
          ],
        );

    static G1Config fromJson(
      Map<String, dynamic> json, {
      List<String>? issues,
    }) {
      final out = issues ?? <String>[];
      final r = ConfigReader(json, issues: out);
      final giversRaw = r.list('givers', const []);
      final givers = <G1Giver>[];
      for (var i = 0; i < giversRaw.length; i++) {
        final v = giversRaw[i];
        if (v is! Map<String, dynamic>) {
          r.issue('givers[$i] 类型不符，已忽略');
          continue;
        }
        final cr = ConfigReader(v, issues: out, prefix: 'givers[$i].');
        givers.add(G1Giver(
          name: cr.string('name', '妈妈'),
          photo: cr.string('photo', ''),
          voice: cr.string('voice', ''),
        ));
      }
      final itemsRaw = r.list('items', const []);
      final items = <G1Item>[];
      for (var i = 0; i < itemsRaw.length; i++) {
        final v = itemsRaw[i];
        if (v is! Map<String, dynamic>) {
          r.issue('items[$i] 类型不符，已忽略');
          continue;
        }
        final cr = ConfigReader(v, issues: out, prefix: 'items[$i].');
        items.add(G1Item(
          id: cr.string('id', 'item$i'),
          label: cr.string('label', '物品'),
          photo: cr.string('photo', ''),
          voice: cr.string('voice', ''),
        ));
      }
      var noCard = _defaultG1NoCard;
      final noCardRaw = json['noCard'];
      if (noCardRaw is Map<String, dynamic>) {
        final cr = ConfigReader(noCardRaw, issues: out, prefix: 'noCard.');
        noCard = G1Item(
          id: cr.string('id', 'no'),
          label: cr.string('label', '不要'),
          photo: cr.string('photo', _defaultG1NoCard.photo),
        );
      } else {
        r.issue('noCard 缺失，使用默认值');
      }
      final levelsRaw = r.list('levels', const []);
      final levels = <G1Level>[];
      for (var i = 0; i < levelsRaw.length; i++) {
        final v = levelsRaw[i];
        if (v is! Map<String, dynamic>) {
          r.issue('levels[$i] 类型不符，已忽略');
          continue;
        }
        levels.add(G1Level.fromJson(v, issues: out, prefix: 'levels[$i].'));
      }
      if (givers.isEmpty) r.issue('givers 为空，使用默认值');
      if (items.isEmpty) r.issue('items 为空，使用默认值');
      if (levels.isEmpty) r.issue('levels 为空，使用默认 L1');
      return G1Config(
        gameId: r.optionalString('gameId', 'g1'),
        trialsPerRound: r.integer('trialsPerRound', 4, min: 1),
        waitSeconds: r.integer('waitSeconds', 3, min: 0),
        vocalConfirmButton: r.boolean('vocalConfirmButton', false),
        bg: r.string('bg', 'g1/bg/g1_bg_home.jpg'),
        askVoice: r.string('askVoice', 'voice_g1_ask_01.wav'),
        praiseVoice: r.string('praiseVoice', 'voice_g1_praise_01.wav'),
        waitVoice: r.string('waitVoice', 'voice_g1_wait_01.wav'),
        noVoice: r.string('noVoice', 'voice_g1_no_01.wav'),
        rewardSfx: r.string('rewardSfx', 'sfx_reward_jingle.wav'),
        givers: givers.isEmpty ? _defaultG1Givers : givers,
        items: items.isEmpty ? _defaultG1Items : items,
        noCard: noCard,
        levels: levels.isEmpty
            ? [fallback().levels.first]
            : levels,
      );
    }
  }
  ```

- [ ] **步骤 4：创建 `g2_config.dart`**

  ```dart
  import 'game_settings.dart';

  class G2Container {
    const G2Container({
      required this.id,
      required this.label,
      required this.photo,
    });

    final String id;
    final String label;
    final String photo;
  }

  class G2HuihuiTarget {
    const G2HuihuiTarget({required this.label, required this.useCharacter});

    final String label;
    final bool useCharacter;
  }

  class G2Item {
    const G2Item({
      required this.id,
      required this.label,
      required this.photo,
      this.color = '',
      this.category = '',
      this.voiceKey = '',
      this.colorKey,
    });

    final String id;
    final String label;
    final String color;
    final String category;
    final String photo;
    final String voiceKey;
    final String? colorKey;
  }

  class G2LevelConfig {
    const G2LevelConfig({
      required this.id,
      required this.template,
      required this.choices,
      required this.drag,
    });

    final String id;
    final String template;
    final int choices;
    final bool drag;

    static G2LevelConfig fromJson(
      Map<String, dynamic> json, {
      List<String>? issues,
      String prefix = '',
    }) {
      final r = ConfigReader(json, issues: issues, prefix: prefix);
      return G2LevelConfig(
        id: r.string('id', 'L1'),
        template: r.string('template', 'tap'),
        choices: r.integer('choices', 2, min: 1),
        drag: r.boolean('drag', false),
      );
    }
  }

  const _defaultG2Items = <G2Item>[
    G2Item(
      id: 'apple_red',
      label: '苹果',
      color: '红色',
      category: 'eat',
      photo: 'g2/items/g2_item_apple_red_normal@2x.png',
      voiceKey: 'apple',
      colorKey: 'red',
    ),
    G2Item(
      id: 'apple_green',
      label: '苹果',
      color: '绿色',
      category: 'eat',
      photo: 'g2/items/g2_item_apple_green_normal@2x.png',
      voiceKey: 'apple',
      colorKey: 'green',
    ),
    G2Item(
      id: 'banana_yellow',
      label: '香蕉',
      color: '黄色',
      category: 'eat',
      photo: 'g2/items/g2_item_banana_yellow_normal@2x.png',
      voiceKey: 'banana',
      colorKey: 'yellow',
    ),
    G2Item(
      id: 'car_blue',
      label: '小汽车',
      color: '蓝色',
      category: 'toy',
      photo: 'g2/items/g2_item_car_blue_normal@2x.png',
      voiceKey: 'car',
      colorKey: 'blue',
    ),
    G2Item(
      id: 'ball_red',
      label: '皮球',
      color: '红色',
      category: 'toy',
      photo: 'g2/items/g2_item_ball_red_normal@2x.png',
      voiceKey: 'ball',
      colorKey: 'red',
    ),
    G2Item(
      id: 'block_colorful',
      label: '积木',
      color: '彩色',
      category: 'toy',
      photo: 'g2/items/g2_item_block_colorful_normal@2x.png',
      voiceKey: 'block',
      colorKey: 'colorful',
    ),
  ];

  const _defaultG2AskVoices = <String, String>{
    'tap_apple': 'voice_g2_ask_tap_apple.wav',
    'tap_banana': 'voice_g2_ask_tap_banana.wav',
  };

  const _defaultG2AskTexts = <String, String>{
    'tap_apple': '点苹果',
    'tap_banana': '点香蕉',
  };

  class G2Config implements GameConfig {
    const G2Config({
      required this.gameId,
      required this.trialsPerRound,
      required this.retryVoice,
      required this.bg,
      required this.containers,
      required this.huihuiTarget,
      required this.items,
      required this.askVoices,
      required this.askTexts,
      required this.levels,
    });

    final String gameId;
    final int trialsPerRound;
    final String retryVoice;
    final String bg;
    final List<G2Container> containers;
    final G2HuihuiTarget huihuiTarget;
    final List<G2Item> items;
    final Map<String, String> askVoices;
    final Map<String, String> askTexts;
    final List<G2LevelConfig> levels;

    @override
    List<String> get levelIds => levels.map((l) => l.id).toList();

    G2LevelConfig firstLevel() => levels.first;

    G2LevelConfig levelById(String? id) {
      for (final level in levels) {
        if (level.id == id) return level;
      }
      return levels.first;
    }

    G2Item? itemById(String? id) {
      if (id == null) return null;
      for (final item in items) {
        if (item.id == id) return item;
      }
      return null;
    }

    static G2Config fallback() => G2Config(
          gameId: 'g2',
          trialsPerRound: 4,
          retryVoice: 'voice_g2_retry_01.wav',
          bg: 'g2/bg/g2_bg_room.jpg',
          containers: const [
            G2Container(
              id: 'basket',
              label: '篮子',
              photo: 'g2/containers/g2_container_basket@2x.png',
            ),
          ],
          huihuiTarget: const G2HuihuiTarget(label: '灰灰', useCharacter: true),
          items: _defaultG2Items,
          askVoices: _defaultG2AskVoices,
          askTexts: _defaultG2AskTexts,
          levels: const [
            G2LevelConfig(id: 'L1', template: 'tap', choices: 2, drag: false),
          ],
        );

    static G2Config fromJson(
      Map<String, dynamic> json, {
      List<String>? issues,
    }) {
      final out = issues ?? <String>[];
      final r = ConfigReader(json, issues: out);
      final containersRaw = r.list('containers', const []);
      final containers = <G2Container>[];
      for (var i = 0; i < containersRaw.length; i++) {
        final v = containersRaw[i];
        if (v is! Map<String, dynamic>) {
          r.issue('containers[$i] 类型不符，已忽略');
          continue;
        }
        final cr = ConfigReader(v, issues: out, prefix: 'containers[$i].');
        containers.add(G2Container(
          id: cr.string('id', 'basket'),
          label: cr.string('label', '篮子'),
          photo: cr.string('photo', 'g2/containers/g2_container_basket@2x.png'),
        ));
      }
      var huihuiTarget = const G2HuihuiTarget(label: '灰灰', useCharacter: true);
      final hhRaw = json['huihuiTarget'];
      if (hhRaw is Map<String, dynamic>) {
        final cr = ConfigReader(hhRaw, issues: out, prefix: 'huihuiTarget.');
        huihuiTarget = G2HuihuiTarget(
          label: cr.string('label', '灰灰'),
          useCharacter: cr.optionalBool('useCharacter', true),
        );
      } else {
        r.issue('huihuiTarget 缺失，使用默认值');
      }
      final itemsRaw = r.list('items', const []);
      final items = <G2Item>[];
      for (var i = 0; i < itemsRaw.length; i++) {
        final v = itemsRaw[i];
        if (v is! Map<String, dynamic>) {
          r.issue('items[$i] 类型不符，已忽略');
          continue;
        }
        final cr = ConfigReader(v, issues: out, prefix: 'items[$i].');
        items.add(G2Item(
          id: cr.string('id', 'item$i'),
          label: cr.string('label', '物品'),
          color: cr.optionalString('color', ''),
          category: cr.optionalString('category', ''),
          photo: cr.string('photo', ''),
          voiceKey: cr.string('voiceKey', ''),
          colorKey: cr.nullableString('colorKey'),
        ));
      }
      final askVoices = r.stringMap('askVoices');
      final askTexts = r.stringMap('askTexts');
      final levelsRaw = r.list('levels', const []);
      final levels = <G2LevelConfig>[];
      for (var i = 0; i < levelsRaw.length; i++) {
        final v = levelsRaw[i];
        if (v is! Map<String, dynamic>) {
          r.issue('levels[$i] 类型不符，已忽略');
          continue;
        }
        levels.add(
          G2LevelConfig.fromJson(v, issues: out, prefix: 'levels[$i].'),
        );
      }
      if (containers.isEmpty) r.issue('containers 为空，使用默认值');
      if (items.isEmpty) r.issue('items 为空，使用默认值');
      if (askVoices.isEmpty) r.issue('askVoices 为空，使用默认抓取指令');
      if (askTexts.isEmpty) r.issue('askTexts 为空，使用默认抓取指令');
      if (levels.isEmpty) r.issue('levels 为空，使用默认 L1');
      return G2Config(
        gameId: r.optionalString('gameId', 'g2'),
        trialsPerRound: r.integer('trialsPerRound', 4, min: 1),
        retryVoice: r.string('retryVoice', 'voice_g2_retry_01.wav'),
        bg: r.string('bg', 'g2/bg/g2_bg_room.jpg'),
        containers: containers.isEmpty
            ? const [
                G2Container(
                  id: 'basket',
                  label: '篮子',
                  photo: 'g2/containers/g2_container_basket@2x.png',
                ),
              ]
            : containers,
        huihuiTarget: huihuiTarget,
        items: items.isEmpty ? _defaultG2Items : items,
        askVoices: askVoices.isEmpty ? _defaultG2AskVoices : askVoices,
        askTexts: askTexts.isEmpty ? _defaultG2AskTexts : askTexts,
        levels: levels.isEmpty ? [fallback().levels.first] : levels,
      );
    }
  }
  ```

- [ ] **步骤 5：创建 `g3_config.dart`**

  ```dart
  import 'game_settings.dart';

  class G3Player {
    const G3Player({
      required this.name,
      this.photo,
      this.turnVoice,
    });

    final String name;
    final String? photo;
    final String? turnVoice;
  }

  class G3Avatars {
    const G3Avatars({required this.frame, required this.players});

    final String frame;
    final List<G3Player> players;
  }

  class G3Bubbles {
    const G3Bubbles({required this.full, required this.pop});

    final String full;
    final String pop;
  }

  class G3LevelConfig {
    const G3LevelConfig({
      required this.id,
      required this.speed,
      required this.cue,
      required this.waitTurn,
      required this.avatars,
      required this.sway,
    });

    final String id;
    final int speed;
    final String cue;
    final int waitTurn;
    final int avatars;
    final int sway;

    static G3LevelConfig fromJson(
      Map<String, dynamic> json, {
      List<String>? issues,
      String prefix = '',
    }) {
      final r = ConfigReader(json, issues: issues, prefix: prefix);
      return G3LevelConfig(
        id: r.string('id', 'L1'),
        speed: r.integer('speed', 120, min: 1),
        cue: r.optionalString('cue', 'avatar+voice'),
        waitTurn: r.optionalInt('waitTurn', 0, min: 0),
        avatars: r.optionalInt('avatars', 2, min: 1),
        sway: r.optionalInt('sway', 40, min: 0),
      );
    }
  }

  const _defaultG3Players = <G3Player>[
    G3Player(name: '宝宝'),
    G3Player(
      name: '妈妈',
      photo: 'g3/avatars/g3_avatar_mama_normal@2x.png',
      turnVoice: 'voice_g3_turn_mama.wav',
    ),
    G3Player(
      name: '爸爸',
      photo: 'g3/avatars/g3_avatar_baba_normal@2x.png',
      turnVoice: 'voice_g3_turn_baba.wav',
    ),
    G3Player(
      name: '奶奶',
      photo: 'g3/avatars/g3_avatar_nainai_normal@2x.png',
      turnVoice: 'voice_g3_turn_nainai.wav',
    ),
  ];

  const _defaultG3NoteSfx = <String>[
    'sfx_bubble_note_01.wav',
    'sfx_bubble_note_02.wav',
    'sfx_bubble_note_03.wav',
    'sfx_bubble_note_04.wav',
    'sfx_bubble_note_05.wav',
  ];

  class G3Config implements GameConfig {
    const G3Config({
      required this.gameId,
      required this.bubblesPerRound,
      required this.waitSongVoice,
      required this.waitSongSeconds,
      required this.bg,
      required this.avatars,
      required this.bubbles,
      required this.noteSfx,
      required this.celebrationSfx,
      required this.levels,
    });

    final String gameId;
    final int bubblesPerRound;
    final String waitSongVoice;
    final int waitSongSeconds;
    final String bg;
    final G3Avatars avatars;
    final G3Bubbles bubbles;
    final List<String> noteSfx;
    final String celebrationSfx;
    final List<G3LevelConfig> levels;

    @override
    List<String> get levelIds => levels.map((l) => l.id).toList();

    G3LevelConfig firstLevel() => levels.first;

    G3LevelConfig levelById(String? id) {
      for (final level in levels) {
        if (level.id == id) return level;
      }
      return levels.first;
    }

    static G3Config fallback() => const G3Config(
          gameId: 'g3',
          bubblesPerRound: 10,
          waitSongVoice: 'voice_g3_song.wav',
          waitSongSeconds: 5,
          bg: 'g3/bg_fallback_sky.jpg',
          avatars: G3Avatars(
            frame: 'g3/avatars/g3_avatar_frame@2x.png',
            players: _defaultG3Players,
          ),
          bubbles: G3Bubbles(
            full: 'g3/bubbles/g3_bubble_full@2x.png',
            pop: 'g3/bubbles/g3_bubble_pop@2x.png',
          ),
          noteSfx: _defaultG3NoteSfx,
          celebrationSfx: 'sfx_firework.wav',
          levels: [
            G3LevelConfig(
              id: 'L1',
              speed: 120,
              cue: 'avatar+voice+arrow',
              waitTurn: 0,
              avatars: 2,
              sway: 40,
            ),
          ],
        );

    static G3Config fromJson(
      Map<String, dynamic> json, {
      List<String>? issues,
    }) {
      final out = issues ?? <String>[];
      final r = ConfigReader(json, issues: out);
      var avatars = const G3Avatars(
        frame: 'g3/avatars/g3_avatar_frame@2x.png',
        players: _defaultG3Players,
      );
      final avRaw = json['avatars'];
      if (avRaw is Map<String, dynamic>) {
        final ar = ConfigReader(avRaw, issues: out, prefix: 'avatars.');
        final frame =
            ar.string('frame', 'g3/avatars/g3_avatar_frame@2x.png');
        final playersRaw = ar.list('players', const []);
        final players = <G3Player>[];
        for (var i = 0; i < playersRaw.length; i++) {
          final v = playersRaw[i];
          if (v is! Map<String, dynamic>) {
            ar.issue('players[$i] 类型不符，已忽略');
            continue;
          }
          final pr =
              ConfigReader(v, issues: out, prefix: 'avatars.players[$i].');
          players.add(G3Player(
            name: pr.string('name', '玩家$i'),
            photo: pr.nullableString('photo'),
            turnVoice: pr.nullableString('turnVoice'),
          ));
        }
        if (players.isEmpty) ar.issue('players 为空，使用默认值');
        avatars = G3Avatars(
          frame: frame,
          players: players.isEmpty ? _defaultG3Players : players,
        );
      } else {
        r.issue('avatars 缺失，使用默认值');
      }
      var bubbles = const G3Bubbles(
        full: 'g3/bubbles/g3_bubble_full@2x.png',
        pop: 'g3/bubbles/g3_bubble_pop@2x.png',
      );
      final bRaw = json['bubbles'];
      if (bRaw is Map<String, dynamic>) {
        final br = ConfigReader(bRaw, issues: out, prefix: 'bubbles.');
        bubbles = G3Bubbles(
          full: br.string('full', 'g3/bubbles/g3_bubble_full@2x.png'),
          pop: br.string('pop', 'g3/bubbles/g3_bubble_pop@2x.png'),
        );
      } else {
        r.issue('bubbles 缺失，使用默认值');
      }
      final notesRaw = r.list('noteSfx', _defaultG3NoteSfx);
      final noteSfx = notesRaw
          .whereType<String>()
          .where((s) => s.isNotEmpty)
          .toList();
      final levelsRaw = r.list('levels', const []);
      final levels = <G3LevelConfig>[];
      for (var i = 0; i < levelsRaw.length; i++) {
        final v = levelsRaw[i];
        if (v is! Map<String, dynamic>) {
          r.issue('levels[$i] 类型不符，已忽略');
          continue;
        }
        levels.add(
          G3LevelConfig.fromJson(v, issues: out, prefix: 'levels[$i].'),
        );
      }
      if (levels.isEmpty) r.issue('levels 为空，使用默认 L1');
      return G3Config(
        gameId: r.optionalString('gameId', 'g3'),
        bubblesPerRound: r.integer('bubblesPerRound', 10, min: 1),
        waitSongVoice: r.string('waitSongVoice', 'voice_g3_song.wav'),
        waitSongSeconds: r.optionalInt('waitSongSeconds', 5, min: 0),
        bg: r.optionalString('bg', 'g3/bg_fallback_sky.jpg'),
        avatars: avatars,
        bubbles: bubbles,
        noteSfx: noteSfx.isEmpty ? _defaultG3NoteSfx : noteSfx,
        celebrationSfx: r.string('celebrationSfx', 'sfx_firework.wav'),
        levels: levels.isEmpty ? [fallback().levels.first] : levels,
      );
    }
  }
  ```

- [ ] **步骤 6：创建 `g4_config.dart`**

  ```dart
  import 'game_settings.dart';

  class G4FlowIcon {
    const G4FlowIcon({required this.step, required this.icon});

    final int step;
    final String icon;
  }

  class G4Food {
    const G4Food({
      required this.id,
      required this.label,
      required this.photo,
      required this.cut,
    });

    final String id;
    final String label;
    final String photo;
    final String cut;
  }

  class G4Tools {
    const G4Tools({required this.pot, required this.stove});

    final String pot;
    final String stove;
  }

  class G4ProgressRefs {
    const G4ProgressRefs({
      required this.barTrack,
      required this.barFill,
      required this.ringTrack,
      required this.ringFill,
    });

    final String barTrack;
    final String barFill;
    final String ringTrack;
    final String ringFill;
  }

  class G4LevelConfig {
    const G4LevelConfig({
      required this.id,
      required this.mode,
      required this.flowChart,
      required this.step1Cue,
    });

    final String id;
    final String mode;
    final String flowChart;
    final bool step1Cue;

    static G4LevelConfig fromJson(
      Map<String, dynamic> json, {
      List<String>? issues,
      String prefix = '',
    }) {
      final r = ConfigReader(json, issues: issues, prefix: prefix);
      return G4LevelConfig(
        id: r.string('id', 'L1'),
        mode: r.string('mode', 'full_input'),
        flowChart: r.optionalString('flowChart', 'on'),
        step1Cue: r.optionalBool('step1Cue', true),
      );
    }
  }

  const _defaultG4Foods = <G4Food>[
    G4Food(
      id: 'fish',
      label: '小鱼',
      photo: 'g4/foods/g4_food_fish_normal@2x.png',
      cut: 'g4/foods/g4_food_fish_cut@2x.png',
    ),
    G4Food(
      id: 'carrot',
      label: '胡萝卜',
      photo: 'g4/foods/g4_food_carrot_normal@2x.png',
      cut: 'g4/foods/g4_food_carrot_cut@2x.png',
    ),
    G4Food(
      id: 'strawberry',
      label: '草莓',
      photo: 'g4/foods/g4_food_strawberry_normal@2x.png',
      cut: 'g4/foods/g4_food_strawberry_cut@2x.png',
    ),
    G4Food(
      id: 'corn',
      label: '玉米',
      photo: 'g4/foods/g4_food_corn_normal@2x.png',
      cut: 'g4/foods/g4_food_corn_cut@2x.png',
    ),
  ];

  const _defaultG4Sfx = <String, String>{
    'select': 'sfx_ding.wav',
    'cut': 'sfx_cut.wav',
    'boil': 'sfx_boil.wav',
    'blow': 'sfx_blow.wav',
    'feed': 'sfx_chomp.wav',
    'purr': 'sfx_purr.wav',
    'heartBubble': 'sfx_heart.wav',
  };

  const _defaultG4FlowIcons = <G4FlowIcon>[
    G4FlowIcon(step: 1, icon: 'ui_flow_select@2x.png'),
    G4FlowIcon(step: 2, icon: 'ui_flow_cut@2x.png'),
    G4FlowIcon(step: 3, icon: 'ui_flow_cook@2x.png'),
    G4FlowIcon(step: 4, icon: 'ui_flow_blow@2x.png'),
    G4FlowIcon(step: 5, icon: 'ui_flow_feed@2x.png'),
  ];

  class G4Config implements GameConfig {
    const G4Config({
      required this.gameId,
      required this.bg,
      required this.boilSeconds,
      required this.blowHoldMs,
      required this.endVoice,
      required this.flowIcons,
      required this.foods,
      required this.tools,
      required this.sfx,
      required this.progress,
      required this.levels,
    });

    final String gameId;
    final String bg;
    final int boilSeconds;
    final int blowHoldMs;
    final String endVoice;
    final List<G4FlowIcon> flowIcons;
    final List<G4Food> foods;
    final G4Tools tools;
    final Map<String, String> sfx;
    final G4ProgressRefs progress;
    final List<G4LevelConfig> levels;

    @override
    List<String> get levelIds => levels.map((l) => l.id).toList();

    G4LevelConfig firstLevel() => levels.first;

    G4LevelConfig levelById(String? id) {
      for (final level in levels) {
        if (level.id == id) return level;
      }
      return levels.first;
    }

    G4Food? foodById(String id) {
      for (final food in foods) {
        if (food.id == id) return food;
      }
      return null;
    }

    static G4Config fallback() => const G4Config(
          gameId: 'g4',
          bg: 'g4/bg/g4_bg_kitchen.jpg',
          boilSeconds: 3,
          blowHoldMs: 1500,
          endVoice: 'voice_g4_end_01.wav',
          flowIcons: _defaultG4FlowIcons,
          foods: _defaultG4Foods,
          tools: G4Tools(
            pot: 'g4/tools/g4_tool_pot@2x.png',
            stove: 'g4/tools/g4_tool_stove@2x.png',
          ),
          sfx: _defaultG4Sfx,
          progress: G4ProgressRefs(
            barTrack: 'ui_progress_track@2x.png',
            barFill: 'ui_progress_fill@2x.png',
            ringTrack: 'ui_progress_ring_track@2x.png',
            ringFill: 'ui_progress_ring_fill@2x.png',
          ),
          levels: [
            G4LevelConfig(
              id: 'L1',
              mode: 'single_click_all',
              flowChart: 'on',
              step1Cue: true,
            ),
          ],
        );

    static G4Config fromJson(
      Map<String, dynamic> json, {
      List<String>? issues,
    }) {
      final out = issues ?? <String>[];
      final r = ConfigReader(json, issues: out);
      final flowRaw = r.list('flowIcons', const []);
      final flowIcons = <G4FlowIcon>[];
      for (var i = 0; i < flowRaw.length; i++) {
        final v = flowRaw[i];
        if (v is! Map<String, dynamic>) {
          r.issue('flowIcons[$i] 类型不符，已忽略');
          continue;
        }
        final cr = ConfigReader(v, issues: out, prefix: 'flowIcons[$i].');
        flowIcons.add(G4FlowIcon(
          step: cr.integer('step', i + 1, min: 1),
          icon: cr.string('icon', _defaultG4FlowIcons[i % 5].icon),
        ));
      }
      final foodsRaw = r.list('foods', const []);
      final foods = <G4Food>[];
      for (var i = 0; i < foodsRaw.length; i++) {
        final v = foodsRaw[i];
        if (v is! Map<String, dynamic>) {
          r.issue('foods[$i] 类型不符，已忽略');
          continue;
        }
        final cr = ConfigReader(v, issues: out, prefix: 'foods[$i].');
        foods.add(G4Food(
          id: cr.string('id', 'food$i'),
          label: cr.string('label', '食物'),
          photo: cr.string('photo', ''),
          cut: cr.string('cut', ''),
        ));
      }
      var tools = const G4Tools(
        pot: 'g4/tools/g4_tool_pot@2x.png',
        stove: 'g4/tools/g4_tool_stove@2x.png',
      );
      final toolsRaw = r.optionalMap('tools', const {});
      if (toolsRaw.isNotEmpty) {
        final tr = ConfigReader(toolsRaw, issues: out, prefix: 'tools.');
        tools = G4Tools(
          pot: tr.string('pot', tools.pot),
          stove: tr.string('stove', tools.stove),
        );
      }
      final sfxRaw = r.optionalMap('sfx', const {});
      final sfx = <String, String>{..._defaultG4Sfx};
      if (sfxRaw.isNotEmpty) {
        final sr = ConfigReader(sfxRaw, issues: out, prefix: 'sfx.');
        sfxRaw.forEach((key, value) {
          if (value is String && value.isNotEmpty) sfx[key] = value;
          else sr.issue('$key 类型不符，使用默认值');
        });
      }
      var progress = const G4ProgressRefs(
        barTrack: 'ui_progress_track@2x.png',
        barFill: 'ui_progress_fill@2x.png',
        ringTrack: 'ui_progress_ring_track@2x.png',
        ringFill: 'ui_progress_ring_fill@2x.png',
      );
      final progressRaw = r.optionalMap('progress', const {});
      if (progressRaw.isNotEmpty) {
        final pr = ConfigReader(progressRaw, issues: out, prefix: 'progress.');
        progress = G4ProgressRefs(
          barTrack: pr.string('barTrack', progress.barTrack),
          barFill: pr.string('barFill', progress.barFill),
          ringTrack: pr.string('ringTrack', progress.ringTrack),
          ringFill: pr.string('ringFill', progress.ringFill),
        );
      }
      final levelsRaw = r.list('levels', const []);
      final levels = <G4LevelConfig>[];
      for (var i = 0; i < levelsRaw.length; i++) {
        final v = levelsRaw[i];
        if (v is! Map<String, dynamic>) {
          r.issue('levels[$i] 类型不符，已忽略');
          continue;
        }
        levels.add(
          G4LevelConfig.fromJson(v, issues: out, prefix: 'levels[$i].'),
        );
      }
      if (flowIcons.isEmpty) r.issue('flowIcons 为空，使用默认值');
      if (foods.isEmpty) r.issue('foods 为空，使用默认值');
      if (levels.isEmpty) r.issue('levels 为空，使用默认 L1');
      return G4Config(
        gameId: r.optionalString('gameId', 'g4'),
        bg: r.string('bg', 'g4/bg/g4_bg_kitchen.jpg'),
        boilSeconds: r.integer('boilSeconds', 3, min: 1, max: 8),
        blowHoldMs: r.integer('blowHoldMs', 1500, min: 100),
        endVoice: r.string('endVoice', 'voice_g4_end_01.wav'),
        flowIcons: flowIcons.isEmpty ? _defaultG4FlowIcons : flowIcons,
        foods: foods.isEmpty ? _defaultG4Foods : foods,
        tools: tools,
        sfx: sfx,
        progress: progress,
        levels: levels.isEmpty ? [fallback().levels.first] : levels,
      );
    }
  }
  ```

- [ ] **步骤 7：创建 `g5_config.dart`**

  ```dart
  import 'game_settings.dart';

  class G5Animal {
    const G5Animal({
      required this.id,
      required this.label,
      required this.enabled,
      required this.photo,
      required this.callFrame,
      required this.callSound,
    });

    final String id;
    final String label;
    final bool enabled;
    final String photo;
    final String callFrame;
    final String callSound;
  }

  class G5SongLine {
    const G5SongLine({
      required this.audio,
      required this.text,
      this.gapAfterWord = 0,
      this.hint,
      this.charTimingsMs = const [],
    });

    final String audio;
    final String text;
    final int gapAfterWord;
    final String? hint;
    final List<int> charTimingsMs;
  }

  class G5Song {
    const G5Song({
      required this.songId,
      required this.title,
      this.note = '',
      required this.lines,
    });

    final String songId;
    final String title;
    final String note;
    final List<G5SongLine> lines;
  }

  class G5LevelConfig {
    const G5LevelConfig({
      required this.id,
      required this.mode,
      required this.gapPerLine,
      required this.wait,
    });

    final String id;
    final String mode;
    final int gapPerLine;
    final int wait;

    static G5LevelConfig fromJson(
      Map<String, dynamic> json, {
      List<String>? issues,
      String prefix = '',
    }) {
      final r = ConfigReader(json, issues: issues, prefix: prefix);
      return G5LevelConfig(
        id: r.string('id', 'L1'),
        mode: r.string('mode', 'A'),
        gapPerLine: r.optionalInt('gapPerLine', 0, min: 0),
        wait: r.optionalInt('wait', 3, min: 0),
      );
    }
  }

  const _defaultG5Animals = <G5Animal>[
    G5Animal(
      id: 'cat',
      label: '小猫',
      enabled: true,
      photo: 'g5/animals/g5_animal_cat_normal@2x.png',
      callFrame: 'g5/animals/g5_animal_cat_call@2x.png',
      callSound: 'g5/animals/sounds/sfx_animal_cat.wav',
    ),
    G5Animal(
      id: 'dog',
      label: '小狗',
      enabled: true,
      photo: 'g5/animals/g5_animal_dog_normal@2x.png',
      callFrame: 'g5/animals/g5_animal_dog_call@2x.png',
      callSound: 'g5/animals/sounds/sfx_animal_dog.wav',
    ),
    G5Animal(
      id: 'duck',
      label: '小鸭',
      enabled: true,
      photo: 'g5/animals/g5_animal_duck_normal@2x.png',
      callFrame: 'g5/animals/g5_animal_duck_call@2x.png',
      callSound: 'g5/animals/sounds/sfx_animal_duck.wav',
    ),
    G5Animal(
      id: 'sheep',
      label: '小羊',
      enabled: true,
      photo: 'g5/animals/g5_animal_sheep_normal@2x.png',
      callFrame: 'g5/animals/g5_animal_sheep_call@2x.png',
      callSound: 'g5/animals/sounds/sfx_animal_sheep.wav',
    ),
  ];

  const _defaultG5GapPositions = <int, List<int>>{
    1: [4],
    2: [2, 4],
    3: [2, 4, 5],
  };

  class G5Config implements GameConfig {
    const G5Config({
      required this.gameId,
      required this.bg,
      required this.yesVoice,
      required this.waitSeconds,
      required this.timeoutSeconds,
      required this.praiseSfx,
      required this.animals,
      required this.songs,
      required this.gapPositions,
      required this.levels,
    });

    final String gameId;
    final String bg;
    final String yesVoice;
    final int waitSeconds;
    final int timeoutSeconds;
    final String praiseSfx;
    final List<G5Animal> animals;
    final List<G5Song> songs;
    final Map<int, List<int>> gapPositions;
    final List<G5LevelConfig> levels;

    @override
    List<String> get levelIds => levels.map((l) => l.id).toList();

    G5LevelConfig firstLevel() => levels.first;

    G5LevelConfig levelById(String? id) {
      for (final level in levels) {
        if (level.id == id) return level;
      }
      return levels.first;
    }

    List<int> gapPositionsFor(int gapPerLine) =>
        gapPositions[gapPerLine] ?? const [];

    static G5Config fallback() => const G5Config(
          gameId: 'g5',
          bg: 'g5/bg/g5_bg_stage.jpg',
          yesVoice: 'voice_g5_yes_01.wav',
          waitSeconds: 3,
          timeoutSeconds: 10,
          praiseSfx: 'sfx_correct.wav',
          animals: _defaultG5Animals,
          songs: [],
          gapPositions: _defaultG5GapPositions,
          levels: [
            G5LevelConfig(id: 'L1', mode: 'A', gapPerLine: 1, wait: 6),
          ],
        );

    static G5Config fromJson(
      Map<String, dynamic> json, {
      List<String>? issues,
    }) {
      final out = issues ?? <String>[];
      final r = ConfigReader(json, issues: out);
      final animalsRaw = r.list('animals', const []);
      final animals = <G5Animal>[];
      for (var i = 0; i < animalsRaw.length; i++) {
        final v = animalsRaw[i];
        if (v is! Map<String, dynamic>) {
          r.issue('animals[$i] 类型不符，已忽略');
          continue;
        }
        final cr = ConfigReader(v, issues: out, prefix: 'animals[$i].');
        animals.add(G5Animal(
          id: cr.string('id', 'animal$i'),
          label: cr.string('label', '动物'),
          enabled: cr.optionalBool('enabled', true),
          photo: cr.string('photo', ''),
          callFrame: cr.string('callFrame', ''),
          callSound: cr.string('callSound', ''),
        ));
      }
      final songsRaw = r.list('songs', const []);
      final songs = <G5Song>[];
      for (var i = 0; i < songsRaw.length; i++) {
        final v = songsRaw[i];
        if (v is! Map<String, dynamic>) {
          r.issue('songs[$i] 类型不符，已忽略');
          continue;
        }
        final sr = ConfigReader(v, issues: out, prefix: 'songs[$i].');
        final linesRaw = sr.list('lines', const []);
        final lines = <G5SongLine>[];
        for (var j = 0; j < linesRaw.length; j++) {
          final lv = linesRaw[j];
          if (lv is! Map<String, dynamic>) {
            sr.issue('lines[$j] 类型不符，已忽略');
            continue;
          }
          final lr =
              ConfigReader(lv, issues: out, prefix: 'songs[$i].lines[$j].');
          lines.add(G5SongLine(
            audio: lr.string('audio', ''),
            text: lr.string('text', ''),
            gapAfterWord: lr.optionalInt('gapAfterWord', 0),
            hint: lr.nullableString('hint'),
            charTimingsMs: lr.optionalIntList('charTimingsMs'),
          ));
        }
        songs.add(G5Song(
          songId: sr.string('songId', 'song$i'),
          title: sr.string('title', '歌曲'),
          note: sr.optionalString('note', ''),
          lines: lines,
        ));
      }
      final gapPositions = <int, List<int>>{..._defaultG5GapPositions};
      final gapRaw = json['gapPositions'];
      if (gapRaw is Map) {
        gapPositions.clear();
        gapRaw.forEach((key, value) {
          final index = int.tryParse(key.toString());
          if (index == null || value is! List) {
            r.issue('gapPositions.$key 类型不符，已忽略');
            return;
          }
          final values = <int>[];
          for (final item in value) {
            if (item is num) {
              values.add(item.toInt());
            } else {
              r.issue('gapPositions.$key 含非数字项，已忽略');
              values.clear();
              break;
            }
          }
          if (values.isNotEmpty) {
            values.sort();
            gapPositions[index] = values;
          }
        });
      } else {
        r.issue('gapPositions 缺失，使用默认值');
      }
      final levelsRaw = r.list('levels', const []);
      final levels = <G5LevelConfig>[];
      for (var i = 0; i < levelsRaw.length; i++) {
        final v = levelsRaw[i];
        if (v is! Map<String, dynamic>) {
          r.issue('levels[$i] 类型不符，已忽略');
          continue;
        }
        levels.add(
          G5LevelConfig.fromJson(v, issues: out, prefix: 'levels[$i].'),
        );
      }
      if (animals.isEmpty) r.issue('animals 为空，使用默认值');
      if (levels.isEmpty) r.issue('levels 为空，使用默认 L1');
      return G5Config(
        gameId: r.optionalString('gameId', 'g5'),
        bg: r.string('bg', 'g5/bg/g5_bg_stage.jpg'),
        yesVoice: r.string('yesVoice', 'voice_g5_yes_01.wav'),
        waitSeconds: r.optionalInt('waitSeconds', 3, min: 0),
        timeoutSeconds: r.optionalInt('timeoutSeconds', 10, min: 1),
        praiseSfx: r.optionalString('praiseSfx', 'sfx_correct.wav'),
        animals: animals.isEmpty ? _defaultG5Animals : animals,
        songs: songs,
        gapPositions:
            gapPositions.isEmpty ? _defaultG5GapPositions : gapPositions,
        levels: levels.isEmpty ? [fallback().levels.first] : levels,
      );
    }
  }
  ```

- [ ] **步骤 8：创建 `game_config_repository.dart`**

  ```dart
  import 'dart:convert';
  import 'dart:io';

  import 'package:flutter/foundation.dart';
  import 'package:flutter/services.dart';

  import 'g1_config.dart';
  import 'g2_config.dart';
  import 'g3_config.dart';
  import 'g4_config.dart';
  import 'g5_config.dart';
  import 'game_settings.dart';

  typedef AssetTextLoader = Future<String> Function(String key);

  /// 配置加载：覆盖层优先 → bundled → 解析失败使用内置默认。
  ///
  /// 覆盖层：`documents/games/config/{gameId}.json`（本期只读，不主动写入）。
  /// 所有缺失/损坏写入 `documents/games/game_error.log` 并 debugPrint。
  class GameConfigRepository {
    GameConfigRepository({
      required this.gamesDir,
      AssetTextLoader? assetLoader,
    }) : assetLoader = assetLoader ?? rootBundle.loadString;

    final Directory gamesDir;
    final AssetTextLoader assetLoader;

    Future<GameConfig> load(String gameId) async {
      final override = File(
        '${gamesDir.path}${Platform.pathSeparator}config'
        '${Platform.pathSeparator}$gameId.json',
      );
      if (override.existsSync()) {
        try {
          final raw = override.readAsStringSync();
          final parsed = _parseText(raw, gameId, source: 'override');
          if (parsed != null) return parsed;
          _logError('$gameId 覆盖层配置不可解析，回退 bundled');
        } catch (e) {
          _logError('$gameId 覆盖层配置读取失败: $e');
        }
      }
      try {
        final raw = await assetLoader('assets/games/config/$gameId.json');
        final parsed = _parseText(raw, gameId, source: 'bundled');
        if (parsed != null) return parsed;
      } catch (e) {
        _logError('assets/games/config/$gameId.json 读取失败: $e');
      }
      _logError('$gameId 配置不可用，使用内置默认配置');
      return _fallback(gameId);
    }

    GameConfig? _parseText(
      String raw,
      String gameId, {
      required String source,
    }) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is! Map<String, dynamic>) {
          throw const FormatException('配置根节点不是对象');
        }
        final issues = <String>[];
        final config = _parseMap(gameId, decoded, issues);
        for (final issue in issues) {
          debugPrint('游戏配置[$gameId/$source]: $issue');
          _logError('$gameId[$source]: $issue');
        }
        return config;
      } catch (e) {
        _logError('$gameId[$source] 解析失败: $e');
        return null;
      }
    }

    GameConfig _parseMap(
      String gameId,
      Map<String, dynamic> map,
      List<String> issues,
    ) {
      switch (gameId) {
        case 'g1':
          return G1Config.fromJson(map, issues: issues);
        case 'g2':
          return G2Config.fromJson(map, issues: issues);
        case 'g3':
          return G3Config.fromJson(map, issues: issues);
        case 'g4':
          return G4Config.fromJson(map, issues: issues);
        case 'g5':
          return G5Config.fromJson(map, issues: issues);
        default:
          throw ArgumentError.value(gameId, 'gameId', '未知游戏');
      }
    }

    GameConfig _fallback(String gameId) {
      switch (gameId) {
        case 'g1':
          return G1Config.fallback();
        case 'g2':
          return G2Config.fallback();
        case 'g3':
          return G3Config.fallback();
        case 'g4':
          return G4Config.fallback();
        case 'g5':
          return G5Config.fallback();
        default:
          throw ArgumentError.value(gameId, 'gameId', '未知游戏');
      }
    }

    void _logError(String message) {
      debugPrint('游戏配置错误: $message');
      try {
        gamesDir.createSync(recursive: true);
        final log = File(
          '${gamesDir.path}${Platform.pathSeparator}game_error.log',
        );
        log.writeAsStringSync('$message\n', mode: FileMode.append, flush: true);
      } catch (_) {
        // 日志写失败不影响加载。
      }
    }
  }
  ```

- [ ] **步骤 9：创建 `games_providers.dart`（本任务先放基础 providers）**

  ```dart
  import 'dart:io';
  import 'dart:math';

  import 'package:flutter_riverpod/flutter_riverpod.dart';
  import 'package:flutter/services.dart';

  import '../../../core/clock.dart';
  import 'config/game_config_repository.dart';
  import 'config/game_settings.dart';
  import 'lifecycle/game_scheduler.dart';

  /// 游戏模块数据根目录 `documents/games/`，在 main.dart override 注入。
  final gameDocumentsDirProvider = Provider<Directory>((ref) {
    throw UnimplementedError('请在 main() 中 override gameDocumentsDirProvider');
  });

  final gameAssetLoaderProvider =
      Provider<AssetTextLoader>((ref) => rootBundle.loadString);

  final gameSchedulerProvider = Provider<GameScheduler>((ref) {
    final scheduler = TimerGameScheduler(now: ref.watch(nowProvider));
    ref.onDispose(scheduler.dispose);
    return scheduler;
  });

  final gameSettingsProvider =
      Provider<GameSettings>((ref) => const GameSettings());

  final gameConfigRepositoryProvider = Provider<GameConfigRepository>((ref) {
    return GameConfigRepository(
      gamesDir: ref.watch(gameDocumentsDirProvider),
      assetLoader: ref.watch(gameAssetLoaderProvider),
    );
  });

  final gameRandomProvider = Provider<Random>((ref) => Random());
  ```

- [ ] **步骤 10：创建测试支持 `test/support/game_test_support.dart`（调度器与配置读取助手）**

  ```dart
  import 'dart:async';
  import 'dart:io';

  import 'package:ai4asd/features/games/core/config/game_config_repository.dart';
  import 'package:ai4asd/features/games/core/lifecycle/game_scheduler.dart';

  /// 测试用手动调度器：advance 推进虚拟时钟并按到期顺序触发回调。
  class ManualGameScheduler implements GameScheduler {
    ManualGameScheduler({DateTime? start})
        : _now = start ?? DateTime(2026, 12, 20, 15, 30, 21);

    DateTime _now;
    bool _paused = false;
    final List<_ManualEntry> _entries = [];

    @override
    DateTime now() => _now;

    @override
    GameTimer schedule(Duration delay, void Function() callback) {
      final entry = _ManualEntry(_now.add(delay), callback);
      _entries.add(entry);
      return entry;
    }

    void advance(Duration delta) {
      if (_paused) return;
      final target = _now.add(delta);
      var guard = 0;
      while (guard++ < 100000) {
        _entries.removeWhere((e) => !e.active);
        _ManualEntry? next;
        for (final e in _entries) {
          if (!e.due.isAfter(target) &&
              (next == null || e.due.isBefore(next.due))) {
            next = e;
          }
        }
        if (next == null) break;
        if (next.due.isAfter(_now)) _now = next.due;
        next.active = false;
        _entries.remove(next);
        next.callback();
      }
      if (target.isAfter(_now)) _now = target;
    }

    bool get isPaused => _paused;

    @override
    void pause() => _paused = true;

    @override
    void resume() => _paused = false;

    @override
    void dispose() {
      _entries.clear();
    }
  }

  class _ManualEntry implements GameTimer {
    _ManualEntry(this.due, this.callback);

    final DateTime due;
    final void Function() callback;
    bool active = true;

    @override
    bool get isActive => active;

    @override
    void cancel() => active = false;
  }

  Future<void> flush() async {
    for (var i = 0; i < 10; i++) {
      await Future<void>.microtask(() {});
    }
  }

  /// 从仓库磁盘读取 bundled 配置；可写覆盖层文件。
  Future<GameConfig> loadShippedConfig(
    String gameId, {
    Directory? gamesDir,
    String? overrideText,
  }) async {
    final dir = gamesDir ??
        Directory.systemTemp.createTempSync('ai4asd_cfg_test_');
    if (overrideText != null) {
      final cfgDir = Directory('${dir.path}${Platform.pathSeparator}config')
        ..createSync(recursive: true);
      File('${cfgDir.path}${Platform.pathSeparator}$gameId.json')
          .writeAsStringSync(overrideText);
    }
    final repo = GameConfigRepository(
      gamesDir: dir,
      assetLoader: (key) async => File(key).readAsStringSync(),
    );
    return repo.load(gameId);
  }
  ```

- [ ] **步骤 11：编写配置与调度器测试**

  创建 `test/games/game_config_test.dart`：

  ```dart
  import 'dart:convert';
  import 'dart:io';

  import 'package:flutter_test/flutter_test.dart';

  import 'package:ai4asd/features/games/core/config/g1_config.dart';
  import 'package:ai4asd/features/games/core/config/g2_config.dart';
  import 'package:ai4asd/features/games/core/config/g3_config.dart';
  import 'package:ai4asd/features/games/core/config/g4_config.dart';
  import 'package:ai4asd/features/games/core/config/g5_config.dart';
  import 'package:ai4asd/features/games/core/config/game_config_repository.dart';

  import '../support/game_test_support.dart';

  void main() {
    test('g1 解析全部字段', () async {
      final c = await loadShippedConfig('g1') as G1Config;
      expect(c.trialsPerRound, 4);
      expect(c.waitSeconds, 3);
      expect(c.vocalConfirmButton, isFalse);
      expect(c.givers.map((g) => g.name).toList(), ['妈妈', '爸爸', '奶奶']);
      expect(c.items.map((i) => i.id).toList(), ['bubble', 'yogurt', 'cookie']);
      expect(c.noCard.id, 'no');
      expect(c.levels.map((l) => l.id).toList(), ['L1', 'L2', 'L3', 'L4', 'L5']);
      final l4 = c.levelById('L4');
      expect(l4.choices, 3);
      expect(l4.demo, isTrue);
      expect(l4.wait, 5);
      expect(l4.special, 'wait_card');
      expect(l4.hourglass, 'ui_hourglass@2x.png');
      expect(l4.pass.type, 'parent_judge');
      expect(c.levelById('L1').pass.type, 'streak');
      expect(c.levelById('L1').pass.count, 3);
      expect(c.levelById('L2').pass.type, 'vocal_or_calm');
      expect(c.levelById('L5').special, 'no_option');
    });

    test('g2 解析全部字段', () async {
      final c = await loadShippedConfig('g2') as G2Config;
      expect(c.trialsPerRound, 4);
      expect(c.askVoices.length, 17);
      expect(c.askTexts.length, 17);
      expect(c.items.length, 6);
      final apple = c.itemById('apple_red')!;
      expect(apple.voiceKey, 'apple');
      expect(apple.colorKey, 'red');
      expect(c.levelById('L1').template, 'tap');
      expect(c.levelById('L2').drag, isTrue);
      expect(c.levelById('L3').drag, isFalse);
      expect(c.levelById('L5').choices, 4);
    });

    test('g3 解析全部字段', () async {
      final c = await loadShippedConfig('g3') as G3Config;
      expect(c.bubblesPerRound, 10);
      expect(c.bg, 'g3/bg_fallback_sky.jpg');
      expect(c.avatars.players.length, 4);
      expect(c.avatars.players.first.photo, isNull);
      expect(c.avatars.players.first.turnVoice, isNull);
      expect(c.noteSfx.length, 5);
      expect(c.levelById('L1').sway, 40);
      expect(c.levelById('L4').sway, 80);
      expect(c.levelById('L3').waitTurn, 5);
      expect(c.levelById('L4').avatars, 3);
    });

    test('g4 解析全部字段', () async {
      final c = await loadShippedConfig('g4') as G4Config;
      expect(c.boilSeconds, 3);
      expect(c.blowHoldMs, 1500);
      expect(c.endVoice, 'voice_g4_end_01.wav');
      expect(c.foods.length, 4);
      expect(c.flowIcons.length, 5);
      expect(c.sfx['select'], 'sfx_ding.wav');
      expect(c.progress.ringFill, 'ui_progress_ring_fill@2x.png');
      expect(c.levelById('L1').mode, 'single_click_all');
      expect(c.levelById('L3').mode, 'listen_choose_step1');
      expect(c.levelById('L4').flowChart, 'half_then_off');
      expect(c.levelById('L4').step1Cue, isFalse);
      expect(c.levelById('L2').step1Cue, isTrue);
    });

    test('g5 解析全部字段', () async {
      final c = await loadShippedConfig('g5') as G5Config;
      expect(c.timeoutSeconds, 10);
      expect(c.animals.length, 4);
      expect(c.animals.every((a) => a.enabled), isTrue);
      expect(c.songs.length, 1);
      final song = c.songs.first;
      expect(song.songId, 'star');
      expect(song.lines.length, 6);
      expect(song.lines.first.charTimingsMs.length, 8);
      expect(song.lines.last.hint, isNull);
      expect(c.gapPositionsFor(1), [4]);
      expect(c.gapPositionsFor(3), [2, 4, 5]);
      expect(c.levelById('L1').mode, 'A');
      expect(c.levelById('L1').wait, 6);
      expect(c.levelById('L3').mode, 'B');
      expect(c.levelById('L5').gapPerLine, 3);
    });

    test('缺失字段使用默认值并写日志', () async {
      final dir = Directory.systemTemp.createTempSync('ai4asd_cfg_missing_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final repo = GameConfigRepository(
        gamesDir: dir,
        assetLoader: (key) async => '{}',
      );
      final config = await repo.load('g2') as G2Config;
      expect(config.trialsPerRound, 4);
      expect(config.levels, isNotEmpty);
      expect(config.levels.first.id, 'L1');
      final log = File('${dir.path}/game_error.log').readAsStringSync();
      expect(log, contains('trialsPerRound'));
      expect(log, contains('levels'));
    });

    test('损坏 JSON 回退内置默认并写日志', () async {
      final dir = Directory.systemTemp.createTempSync('ai4asd_cfg_bad_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final repo = GameConfigRepository(
        gamesDir: dir,
        assetLoader: (key) async => '{not json',
      );
      final config = await repo.load('g1') as G1Config;
      expect(config.gameId, 'g1');
      expect(config.levels.first.id, 'L1');
      expect(config.items, isNotEmpty);
      final log = File('${dir.path}/game_error.log').readAsStringSync();
      expect(log, contains('解析失败'));
      expect(log, contains('内置默认配置'));
    });

    test('覆盖层 documents/games/config 优先读取', () async {
      final dir = Directory.systemTemp.createTempSync('ai4asd_cfg_override_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final override = jsonEncode({
        'gameId': 'g1',
        'trialsPerRound': 9,
      });
      final config = await loadShippedConfig(
        'g1',
        gamesDir: dir,
        overrideText: override,
      ) as G1Config;
      expect(config.trialsPerRound, 9);
      expect(config.items, isNotEmpty);
    });

    test('g4 boilSeconds 夹在 1–8', () async {
      final config = G4Config.fromJson({
        'gameId': 'g4',
        'bg': 'g4/bg/g4_bg_kitchen.jpg',
        'boilSeconds': 99,
        'blowHoldMs': 1500,
        'endVoice': 'voice_g4_end_01.wav',
        'levels': [
          {'id': 'L1', 'mode': 'full_input'},
        ],
      });
      expect(config.boilSeconds, 8);
      expect(config.foods, isNotEmpty);
    });
  }
  ```

  创建 `test/games/game_scheduler_test.dart`：

  ```dart
  import 'package:flutter_test/flutter_test.dart';

  import 'package:ai4asd/features/games/core/lifecycle/game_scheduler.dart';

  import '../support/game_test_support.dart';

  void main() {
    test('ManualGameScheduler 按到期时间顺序触发并支持取消', () {
      final scheduler = ManualGameScheduler();
      final events = <String>[];
      scheduler.schedule(const Duration(milliseconds: 500), () => events.add('b'));
      final cancelled =
          scheduler.schedule(const Duration(milliseconds: 200), () => events.add('x'));
      scheduler.schedule(const Duration(milliseconds: 300), () => events.add('a'));
      scheduler.advance(const Duration(milliseconds: 250));
      expect(events, ['x']);
      cancelled.cancel();
      scheduler.advance(const Duration(milliseconds: 250));
      expect(events, ['x', 'a']);
      scheduler.advance(const Duration(milliseconds: 100));
      expect(events, ['x', 'a', 'b']);
    });

    test('ManualGameScheduler 暂停期间不推进时间与定时器', () {
      final scheduler = ManualGameScheduler();
      var fired = 0;
      scheduler.schedule(const Duration(seconds: 1), () => fired++);
      scheduler.pause();
      final before = scheduler.now();
      scheduler.advance(const Duration(seconds: 5));
      expect(fired, 0);
      expect(scheduler.now(), before);
      scheduler.resume();
      scheduler.advance(const Duration(seconds: 1));
      expect(fired, 1);
    });

    testWidgets('TimerGameScheduler 定时触发与暂停恢复', (tester) async {
      var now = DateTime(2026, 12, 20, 15, 30, 21);
      final scheduler = TimerGameScheduler(now: () => now);
      addTearDown(scheduler.dispose);
      var fired = 0;
      scheduler.schedule(const Duration(seconds: 1), () => fired++);
      now = now.add(const Duration(milliseconds: 999));
      await tester.pump(const Duration(milliseconds: 999));
      expect(fired, 0);
      now = now.add(const Duration(milliseconds: 1));
      await tester.pump(const Duration(milliseconds: 1));
      expect(fired, 1);

      scheduler.pause();
      var resumed = 0;
      scheduler.schedule(const Duration(seconds: 2), () => resumed++);
      now = now.add(const Duration(seconds: 5));
      await tester.pump(const Duration(seconds: 5));
      expect(resumed, 0);
      scheduler.resume();
      now = now.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(resumed, 0);
      now = now.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(resumed, 1);
    });
  }
  ```

- [ ] **步骤 12：运行测试确认通过**

  运行：
  ```powershell
  $env:Path = "E:\flutter\bin;$env:Path"; flutter test test/games/game_config_test.dart test/games/game_scheduler_test.dart
  ```
  预期：全部 PASS。

- [ ] **步骤 13：Commit**

  ```powershell
  git add lib/features/games/core/lifecycle/game_scheduler.dart lib/features/games/core/config lib/features/games/core/games_providers.dart test/support/game_test_support.dart test/games/game_config_test.dart test/games/game_scheduler_test.dart
  git commit -m "feat(games): 游戏调度器与配置模型/仓库" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
  ```

---

### 任务 3：AssetManager 与灰灰播放器

**文件：**
- 创建：`lib/features/games/core/assets/game_asset_resolver.dart`
- 创建：`lib/features/games/core/widgets/game_placeholder.dart`
- 创建：`lib/features/games/core/assets/game_asset_image.dart`
- 创建：`lib/features/games/core/assets/huihui_player.dart`
- 修改：`lib/features/games/core/games_providers.dart`（追加 `gameAssetResolverProvider`）
- 测试：`test/games/game_asset_resolver_test.dart`

- [ ] **步骤 1：创建 `game_placeholder.dart`**

  ```dart
  import 'package:material_ui/material_ui.dart';

  /// 缺图占位块：纯色圆角块 + 素材 ID 小字（仅占位时可见）。
  class GamePlaceholder extends StatelessWidget {
    const GamePlaceholder({
      super.key,
      required this.ref,
      required this.width,
      required this.height,
    });

    final String ref;
    final double width;
    final double height;

    static const List<Color> _palette = [
      Color(0xFFFFB74D),
      Color(0xFF81C784),
      Color(0xFF64B5F6),
      Color(0xFFE57373),
      Color(0xFFBA68C8),
      Color(0xFF4DD0E1),
      Color(0xFFFFD54F),
      Color(0xFFA1887F),
    ];

    @override
    Widget build(BuildContext context) {
      final color = _palette[ref.hashCode.abs() % _palette.length];
      return Container(
        width: width,
        height: height,
        padding: const EdgeInsets.all(12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(24),
        ),
        child: Text(
          ref,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
      );
    }
  }
  ```

- [ ] **步骤 2：创建 `game_asset_resolver.dart`**

  ```dart
  import 'dart:io';

  import 'package:flutter/foundation.dart';

  /// 素材路径解析 + 灰灰序列帧表 + 缺素材日志（同一路径只写一次）。
  class GameAssetResolver {
    GameAssetResolver({required this.gamesDir, this.onMissing}) {
      _loadLoggedRefs();
    }

    final Directory gamesDir;
    final void Function(String ref)? onMissing;
    final Set<String> _loggedMissing = {};

    static const Map<String, int> huihuiFrameCounts = {
      'idle': 2,
      'walk': 8,
      'happy': 8,
      'encourage': 6,
      'clap': 6,
      'eat': 10,
      'sleepy': 8,
      'dance': 12,
    };

    static const Map<String, bool> huihuiLooping = {
      'idle': true,
      'walk': false,
      'happy': false,
      'encourage': false,
      'clap': false,
      'eat': false,
      'sleepy': false,
      'dance': true,
    };

    /// 配置引用 → 相对 `assets/` 根的 key（`Image.asset` 可用）。
    String resolve(String ref) {
      final value = ref.trim();
      if (value.startsWith('assets/')) return value;
      if (value.contains('/')) return 'assets/games/$value';
      if (value.startsWith('voice_')) {
        return 'assets/games/common/voice/$value';
      }
      if (value.startsWith('sfx_')) {
        return 'assets/games/common/sfx/$value';
      }
      if (value.startsWith('ui_')) {
        return 'assets/games/common/ui/$value';
      }
      return 'assets/games/$value';
    }

    /// audioplayers `AssetSource` 需要的相对 assets 根路径。
    String assetKey(String ref) {
      final path = resolve(ref);
      return path.startsWith('assets/') ? path.substring(7) : path;
    }

    static String normalizeAnimId(String animId) {
      final id = animId.trim();
      return id.startsWith('huihui_') ? id.substring(7) : id;
    }

    static bool isHuihuiLoop(String animId) =>
        huihuiLooping[normalizeAnimId(animId)] ?? false;

    List<String> huihuiFrames(String animId) {
      final name = normalizeAnimId(animId);
      final count = huihuiFrameCounts[name];
      if (count == null) {
        reportMissing('huihui_$name');
        return const [];
      }
      final dir = 'huihui_$name';
      return [
        for (var i = 1; i <= count; i++)
          'assets/games/common/huihui/$dir/${dir}_${i.toString().padLeft(4, '0')}.png',
      ];
    }

    void reportMissing(String ref) {
      if (!_loggedMissing.add(ref)) return;
      onMissing?.call(ref);
      debugPrint('缺失素材: $ref');
      try {
        gamesDir.createSync(recursive: true);
        final log = File(
          '${gamesDir.path}${Platform.pathSeparator}manifest_missing.log',
        );
        log.writeAsStringSync('缺失素材: $ref\n', mode: FileMode.append, flush: true);
      } catch (_) {
        // 日志写失败不影响游戏。
      }
    }

    void _loadLoggedRefs() {
      try {
        final log = File(
          '${gamesDir.path}${Platform.pathSeparator}manifest_missing.log',
        );
        if (!log.existsSync()) return;
        for (final line in log.readAsLinesSync()) {
          const prefix = '缺失素材: ';
          if (line.startsWith(prefix)) {
            _loggedMissing.add(line.substring(prefix.length));
          }
        }
      } catch (_) {
        // 历史日志不可读时忽略。
      }
    }
  }
  ```

- [ ] **步骤 3：在 `games_providers.dart` 追加 resolver provider**

  ```dart
  import 'assets/game_asset_resolver.dart';
  ```
  ```dart
  final gameAssetResolverProvider = Provider<GameAssetResolver>((ref) {
    return GameAssetResolver(gamesDir: ref.watch(gameDocumentsDirProvider));
  });
  ```

- [ ] **步骤 4：创建 `game_asset_image.dart`**

  ```dart
  import 'package:material_ui/material_ui.dart';
  import 'package:flutter_riverpod/flutter_riverpod.dart';

  import '../games_providers.dart';
  import '../widgets/game_placeholder.dart';

  /// 图片加载：正常 `Image.asset`；缺图/解码失败渲染占位并记日志。
  class GameAssetImage extends StatelessWidget {
    const GameAssetImage({
      super.key,
      required String ref,
      required this.width,
      required this.height,
      this.fit = BoxFit.contain,
    }) : assetRef = ref;

    final String assetRef;
    final double width;
    final double height;
    final BoxFit fit;

    @override
    Widget build(BuildContext context) {
      return Consumer(
        builder: (context, ref, _) {
          final resolver = ref.watch(gameAssetResolverProvider);
          final path = resolver.resolve(assetRef);
          return Image.asset(
            path,
            width: width,
            height: height,
            fit: fit,
            errorBuilder: (_, __, ___) {
              resolver.reportMissing(assetRef);
              return GamePlaceholder(
                ref: assetRef,
                width: width,
                height: height,
              );
            },
          );
        },
      );
    }
  }
  ```

- [ ] **步骤 5：创建 `huihui_player.dart`**

  ```dart
  import 'package:material_ui/material_ui.dart';
  import 'package:flutter/scheduler.dart';
  import 'package:flutter_riverpod/flutter_riverpod.dart';

  import '../games_providers.dart';
  import '../widgets/game_placeholder.dart';
  import 'game_asset_image.dart';

  /// 灰灰序列帧播放器：12fps；循环动画（idle/dance）循环，其余播完停末帧。
  class HuihuiPlayer extends ConsumerStatefulWidget {
    const HuihuiPlayer({
      super.key,
      required this.animId,
      required this.size,
      this.afterAnimId,
    });

    final String animId;
    final double size;
    final String? afterAnimId;

    @override
    ConsumerState<HuihuiPlayer> createState() => _HuihuiPlayerState();
  }

  class _HuihuiPlayerState extends ConsumerState<HuihuiPlayer>
      with SingleTickerProviderStateMixin {
    late final Ticker _ticker;
    late String _anim;
    late List<String> _frames;
    int _frameIndex = 0;
    bool _finished = false;

    @override
    void initState() {
      super.initState();
      _anim = widget.animId;
      _frames = ref.read(gameAssetResolverProvider).huihuiFrames(_anim);
      _ticker = createTicker(_onTick)..start();
    }

    @override
    void didUpdateWidget(covariant HuihuiPlayer oldWidget) {
      super.didUpdateWidget(oldWidget);
      if (oldWidget.animId != widget.animId) {
        _switchAnim(widget.animId);
      }
    }

    void _switchAnim(String animId) {
      _anim = animId;
      _frames = ref.read(gameAssetResolverProvider).huihuiFrames(animId);
      _frameIndex = 0;
      _finished = false;
      _ticker.stop();
      _ticker.start();
      if (mounted) setState(() {});
    }

    void _onTick(Duration elapsed) {
      if (_frames.isEmpty) return;
      final rawIndex = (elapsed.inMicroseconds / (1000000 / 12)).floor();
      final loop = GameAssetResolver.isHuihuiLoop(_anim);
      if (!loop && rawIndex >= _frames.length) {
        if (_finished) return;
        _finished = true;
        final after = widget.afterAnimId;
        if (after != null && after.isNotEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _switchAnim(after);
          });
        } else {
          _ticker.stop();
          if (_frameIndex != _frames.length - 1) {
            setState(() => _frameIndex = _frames.length - 1);
          }
        }
        return;
      }
      final next = loop ? rawIndex % _frames.length : rawIndex;
      if (next != _frameIndex) {
        setState(() => _frameIndex = next);
      }
    }

    @override
    void dispose() {
      _ticker.dispose();
      super.dispose();
    }

    @override
    Widget build(BuildContext context) {
      if (_frames.isEmpty) {
        return GamePlaceholder(
          ref: 'huihui_$_anim',
          width: widget.size,
          height: widget.size,
        );
      }
      final index = _frameIndex.clamp(0, _frames.length - 1).toInt();
      return GameAssetImage(
        key: ValueKey('huihui-frame-$_anim-$index'),
        ref: _frames[index],
        width: widget.size,
        height: widget.size,
      );
    }
  }
  ```

- [ ] **步骤 6：编写 `test/games/game_asset_resolver_test.dart`**

  ```dart
  import 'dart:io';

  import 'package:flutter_riverpod/flutter_riverpod.dart';
  import 'package:flutter_test/flutter_test.dart';
  import 'package:material_ui/material_ui.dart';

  import 'package:ai4asd/features/games/core/assets/game_asset_image.dart';
  import 'package:ai4asd/features/games/core/assets/game_asset_resolver.dart';
  import 'package:ai4asd/features/games/core/games_providers.dart';
  import 'package:ai4asd/features/games/core/widgets/game_placeholder.dart';

  void main() {
    test('resolve 路径规则', () {
      final dir = Directory.systemTemp.createTempSync('ai4asd_resolve_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final resolver = GameAssetResolver(gamesDir: dir);
      expect(resolver.resolve('g1/bg/g1_bg_home.jpg'),
          'assets/games/g1/bg/g1_bg_home.jpg');
      expect(resolver.resolve('g3/bg_fallback_sky.jpg'),
          'assets/games/g3/bg_fallback_sky.jpg');
      expect(resolver.resolve('voice_g1_ask_01.wav'),
          'assets/games/common/voice/voice_g1_ask_01.wav');
      expect(resolver.resolve('sfx_correct.wav'),
          'assets/games/common/sfx/sfx_correct.wav');
      expect(resolver.resolve('ui_hourglass@2x.png'),
          'assets/games/common/ui/ui_hourglass@2x.png');
      expect(resolver.resolve('assets/games/g1/bg/g1_bg_home.jpg'),
          'assets/games/g1/bg/g1_bg_home.jpg');
      expect(resolver.resolve('other.wav'), 'assets/games/other.wav');
      expect(resolver.assetKey('voice_g1_ask_01.wav'),
          'games/common/voice/voice_g1_ask_01.wav');
    });

    test('huihuiFrames 帧数与命名', () {
      final dir = Directory.systemTemp.createTempSync('ai4asd_frames_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final resolver = GameAssetResolver(gamesDir: dir);
      const counts = {
        'idle': 2,
        'walk': 8,
        'happy': 8,
        'encourage': 6,
        'clap': 6,
        'eat': 10,
        'sleepy': 8,
        'dance': 12,
      };
      counts.forEach((name, count) {
        final frames = resolver.huihuiFrames('huihui_$name');
        expect(frames.length, count);
        expect(frames.first,
            'assets/games/common/huihui/huihui_$name/huihui_${name}_0001.png');
        expect(frames.last,
            'assets/games/common/huihui/huihui_$name/huihui_${name}_${count.toString().padLeft(4, '0')}.png');
      });
      expect(GameAssetResolver.isHuihuiLoop('idle'), isTrue);
      expect(GameAssetResolver.isHuihuiLoop('huihui_dance'), isTrue);
      expect(GameAssetResolver.isHuihuiLoop('walk'), isFalse);
      expect(resolver.huihuiFrames('unknown'), isEmpty);
    });

    test('reportMissing 去重写日志且可跨实例去重', () {
      final dir = Directory.systemTemp.createTempSync('ai4asd_missing_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final resolver = GameAssetResolver(gamesDir: dir);
      resolver.reportMissing('missing_a.png');
      resolver.reportMissing('missing_a.png');
      resolver.reportMissing('missing_b.png');
      final log = File('${dir.path}/manifest_missing.log');
      expect(log.readAsLinesSync(),
          ['缺失素材: missing_a.png', '缺失素材: missing_b.png']);
      final second = GameAssetResolver(gamesDir: dir);
      second.reportMissing('missing_a.png');
      expect(log.readAsLinesSync().length, 2);
    });

    testWidgets('GameAssetImage 缺图显示占位并写日志', (tester) async {
      final dir = Directory.systemTemp.createTempSync('ai4asd_image_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final resolver = GameAssetResolver(gamesDir: dir);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          gameAssetResolverProvider.overrideWithValue(resolver),
        ],
        child: const MaterialApp(
          home: Center(
            child: GameAssetImage(
              ref: 'ui_not_exist@2x.png',
              width: 200,
              height: 200,
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.byType(GamePlaceholder), findsOneWidget);
      expect(find.text('ui_not_exist@2x.png'), findsOneWidget);
      final log = File('${dir.path}/manifest_missing.log');
      expect(log.existsSync(), isTrue);
      expect(log.readAsStringSync(), contains('缺失素材: ui_not_exist@2x.png'));
    });
  }
  ```

- [ ] **步骤 7：运行测试**

  运行：
  ```powershell
  $env:Path = "E:\flutter\bin;$env:Path"; flutter test test/games/game_asset_resolver_test.dart
  ```
  预期：4 个用例全部 PASS。

- [ ] **步骤 8：Commit**

  ```powershell
  git add lib/features/games/core/assets lib/features/games/core/widgets/game_placeholder.dart lib/features/games/core/games_providers.dart test/games/game_asset_resolver_test.dart
  git commit -m "feat(games): 素材解析/占位/灰灰序列帧播放器" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
  ```

---

### 任务 4：AudioManager

**文件：**
- 创建：`lib/features/games/core/audio/game_audio.dart`
- 创建：`lib/features/games/core/audio/audioplayers_game_audio.dart`
- 修改：`lib/features/games/core/games_providers.dart`（追加 `gameAudioProvider`）
- 修改：`test/support/game_test_support.dart`（追加 `FakeGameAudioBackend`、`FakeGameAudio`）
- 测试：`test/games/game_audio_controller_test.dart`

- [ ] **步骤 1：创建 `game_audio.dart`**

  ```dart
  /// 游戏音频三通道接口：voice（语音/动物叫声）、sfx、reward。
  abstract class GameAudio {
    Duration? get lastVoiceDuration;
    String? get lastVoiceRef;

    Future<void> playVoice(
      String ref, {
      bool queue = true,
      bool interrupt = false,
    });

    Future<void> playVoiceSegment(
      String ref, {
      required int startMs,
      int? endMs,
      double playbackRate = 1.0,
    });

    Future<void> playSfx(String ref, {bool bypassDedupe = false});
    Future<void> playReward(String ref);
    void stopVoice();
    void stopAll();
    void replayLastVoice();
    Future<void> replayLastSfx();
    Future<void> pauseAll();
    Future<void> resumeAll();
    void setVoiceVolume(int volume);
    void setSfxEnabled(bool enabled);
    Future<void> dispose();
  }
  ```

- [ ] **步骤 2：创建 `audioplayers_game_audio.dart`**

  ```dart
  import 'dart:async';

  import 'package:audioplayers/audioplayers.dart';

  import '../assets/game_asset_resolver.dart';
  import '../config/game_settings.dart';
  import '../lifecycle/game_scheduler.dart';
  import 'game_audio.dart';

  /// 底层播放后端：生产为 audioplayers，测试可注入 fake。
  abstract class GameAudioBackend {
    void setCompletionCallback(String channel, void Function()? callback);

    Future<void> play(
      String channel,
      String assetKey, {
      required double volume,
      required double rate,
      Duration? position,
    });

    Future<Duration?> duration(String channel);
    Future<void> stop(String channel);
    Future<void> pause(String channel);
    Future<void> resume(String channel);
    Future<void> setPlaybackRate(String channel, double rate);
    Future<void> setVolume(String channel, double volume);
    Future<void> dispose();
  }

  class _AudioplayersBackend implements GameAudioBackend {
    _AudioplayersBackend() {
      for (final entry in _players.entries) {
        _subs[entry.key] = entry.value.onPlayerComplete.listen((_) {
          _callbacks[entry.key]?.call();
        });
      }
    }

    final Map<String, AudioPlayer> _players = {
      'voice': AudioPlayer(playerId: 'ai4asd_games_voice'),
      'sfx': AudioPlayer(playerId: 'ai4asd_games_sfx'),
      'reward': AudioPlayer(playerId: 'ai4asd_games_reward'),
    };
    final Map<String, StreamSubscription<void>> _subs = {};
    final Map<String, void Function()?> _callbacks = {};

    @override
    void setCompletionCallback(String channel, void Function()? callback) {
      _callbacks[channel] = callback;
    }

    @override
    Future<void> play(
      String channel,
      String assetKey, {
      required double volume,
      required double rate,
      Duration? position,
    }) async {
      final player = _players[channel]!;
      await player.setPlaybackRate(rate);
      if (channel == 'sfx') {
        await player.play(
          AssetSource(assetKey),
          volume: volume,
          mode: PlayerMode.lowLatency,
        );
      } else {
        await player.play(
          AssetSource(assetKey),
          volume: volume,
          position: position,
        );
      }
    }

    @override
    Future<Duration?> duration(String channel) async {
      try {
        return await _players[channel]!.getDuration();
      } catch (_) {
        return null;
      }
    }

    @override
    Future<void> stop(String channel) async {
      try {
        await _players[channel]!.stop();
      } catch (_) {}
    }

    @override
    Future<void> pause(String channel) async {
      try {
        await _players[channel]!.pause();
      } catch (_) {}
    }

    @override
    Future<void> resume(String channel) async {
      try {
        await _players[channel]!.resume();
      } catch (_) {}
    }

    @override
    Future<void> setPlaybackRate(String channel, double rate) async {
      try {
        await _players[channel]!.setPlaybackRate(rate);
      } catch (_) {}
    }

    @override
    Future<void> setVolume(String channel, double volume) async {
      try {
        await _players[channel]!.setVolume(volume);
      } catch (_) {}
    }

    @override
    Future<void> dispose() async {
      for (final sub in _subs.values) {
        await sub.cancel();
      }
      for (final player in _players.values) {
        try {
          await player.dispose();
        } catch (_) {}
      }
    }
  }

  class _VoiceItem {
    _VoiceItem(this.ref);

    final String ref;
    final Completer<void> done = Completer<void>();
  }

  class _Segment {
    _Segment(this.ref);

    final String ref;
    final Completer<void> done = Completer<void>();
    GameTimer? pauseTimer;
  }

  class AudioplayersGameAudio implements GameAudio {
    AudioplayersGameAudio({
      required this.resolver,
      required this.scheduler,
      GameSettings settings = const GameSettings(),
      GameAudioBackend? backend,
    })  : _voiceVolume = settings.voiceVolume.clamp(0, 100).toInt(),
          _sfxEnabled = settings.sfxEnabled,
          _backend = backend ?? _AudioplayersBackend() {
      _backend.setCompletionCallback('voice', _onVoiceChannelComplete);
    }

    final GameAssetResolver resolver;
    final GameScheduler scheduler;
    final GameAudioBackend _backend;

    int _voiceVolume;
    bool _sfxEnabled;
    bool _disposed = false;
    String? _lastVoiceRef;
    Duration? _lastVoiceDuration;
    String? _lastSfxRef;
    DateTime? _lastSfxAt;
    _VoiceItem? _currentVoice;
    final List<_VoiceItem> _voiceQueue = [];
    _Segment? _segment;

    @override
    String? get lastVoiceRef => _lastVoiceRef;

    @override
    Duration? get lastVoiceDuration => _lastVoiceDuration;

    @override
    Future<void> playVoice(
      String ref, {
      bool queue = true,
      bool interrupt = false,
    }) async {
      if (_disposed) return;
      final item = _VoiceItem(ref);
      if (interrupt || !queue) {
        await _resetVoiceChannel();
        _currentVoice = item;
        unawaited(_startVoice(item));
        await item.done.future;
        return;
      }
      if (_currentVoice != null || _voiceQueue.isNotEmpty) {
        _voiceQueue.add(item);
        await item.done.future;
        return;
      }
      _currentVoice = item;
      unawaited(_startVoice(item));
      await item.done.future;
    }

    Future<void> _resetVoiceChannel() async {
      _cancelSegment();
      final current = _currentVoice;
      _currentVoice = null;
      final queued = List<_VoiceItem>.from(_voiceQueue);
      _voiceQueue.clear();
      if (current != null && !current.done.isCompleted) {
        current.done.complete();
      }
      for (final item in queued) {
        if (!item.done.isCompleted) item.done.complete();
      }
      try {
        await _backend.stop('voice');
      } catch (_) {}
    }

    Future<void> _startVoice(_VoiceItem item) async {
      _lastVoiceRef = item.ref;
      try {
        await _backend.play(
          'voice',
          resolver.assetKey(item.ref),
          volume: _voiceVolume / 100,
          rate: 1.0,
        );
        final d = await _backend.duration('voice');
        if (d != null && d > Duration.zero) _lastVoiceDuration = d;
        if (!identical(_currentVoice, item)) {
          try {
            await _backend.stop('voice');
          } catch (_) {}
          if (!item.done.isCompleted) item.done.complete();
        }
      } catch (_) {
        resolver.reportMissing(item.ref);
        if (identical(_currentVoice, item)) {
          _finishCurrentVoice();
        } else if (!item.done.isCompleted) {
          item.done.complete();
        }
      }
    }

    void _finishCurrentVoice() {
      final item = _currentVoice;
      _currentVoice = null;
      if (item != null && !item.done.isCompleted) item.done.complete();
      _playNextVoice();
    }

    void _playNextVoice() {
      if (_disposed || _currentVoice != null) return;
      if (_voiceQueue.isEmpty) return;
      final next = _voiceQueue.removeAt(0);
      _currentVoice = next;
      unawaited(_startVoice(next));
    }

    void _onVoiceChannelComplete() {
      if (_segment != null) {
        _finishSegment();
        return;
      }
      _finishCurrentVoice();
    }

    void _cancelSegment() {
      final seg = _segment;
      _segment = null;
      seg?.pauseTimer?.cancel();
      if (seg != null && !seg.done.isCompleted) seg.done.complete();
    }

    void _finishSegment() {
      final seg = _segment;
      if (seg == null) return;
      _segment = null;
      seg.pauseTimer?.cancel();
      if (!seg.done.isCompleted) seg.done.complete();
    }

    Future<void> _pauseAndFinishSegment(_Segment seg) async {
      if (!identical(_segment, seg)) return;
      try {
        await _backend.pause('voice');
      } catch (_) {}
      if (!identical(_segment, seg)) return;
      _finishSegment();
    }

    @override
    Future<void> playVoiceSegment(
      String ref, {
      required int startMs,
      int? endMs,
      double playbackRate = 1.0,
    }) async {
      if (_disposed) return;
      await _resetVoiceChannel();
      final seg = _Segment(ref);
      _segment = seg;
      try {
        await _backend.setPlaybackRate('voice', playbackRate);
        await _backend.play(
          'voice',
          resolver.assetKey(ref),
          volume: _voiceVolume / 100,
          rate: playbackRate,
          position: Duration(milliseconds: startMs),
        );
        if (!identical(_segment, seg)) {
          await seg.done.future;
          return;
        }
        final d = await _backend.duration('voice');
        if (d != null && d > Duration.zero) _lastVoiceDuration = d;
        if (endMs != null) {
          final length = endMs - startMs;
          if (length <= 0) {
            _finishSegment();
          } else {
            seg.pauseTimer =
                scheduler.schedule(Duration(milliseconds: length), () {
              if (!identical(_segment, seg)) return;
              unawaited(_pauseAndFinishSegment(seg));
            });
          }
        }
      } catch (_) {
        resolver.reportMissing(ref);
        if (identical(_segment, seg)) _finishSegment();
      }
      await seg.done.future;
    }

    @override
    Future<void> playSfx(String ref, {bool bypassDedupe = false}) async {
      if (_disposed || !_sfxEnabled) return;
      final now = scheduler.now();
      if (!bypassDedupe &&
          _lastSfxRef == ref &&
          _lastSfxAt != null &&
          now.difference(_lastSfxAt!) < const Duration(milliseconds: 300)) {
        return;
      }
      _lastSfxRef = ref;
      _lastSfxAt = now;
      try {
        await _backend.play(
          'sfx',
          resolver.assetKey(ref),
          volume: 1.0,
          rate: 1.0,
        );
      } catch (_) {
        resolver.reportMissing(ref);
      }
    }

    @override
    Future<void> playReward(String ref) async {
      if (_disposed) return;
      try {
        await _backend.play(
          'reward',
          resolver.assetKey(ref),
          volume: _voiceVolume / 100,
          rate: 1.0,
        );
      } catch (_) {
        resolver.reportMissing(ref);
      }
    }

    void _clearVoiceQueue() {
      _cancelSegment();
      final current = _currentVoice;
      _currentVoice = null;
      final queued = List<_VoiceItem>.from(_voiceQueue);
      _voiceQueue.clear();
      if (current != null && !current.done.isCompleted) {
        current.done.complete();
      }
      for (final item in queued) {
        if (!item.done.isCompleted) item.done.complete();
      }
      unawaited(_backend.stop('voice'));
    }

    @override
    void stopVoice() => _clearVoiceQueue();

    @override
    void stopAll() {
      _clearVoiceQueue();
      unawaited(_backend.stop('sfx'));
      unawaited(_backend.stop('reward'));
    }

    @override
    void replayLastVoice() {
      final ref = _lastVoiceRef;
      if (ref == null || ref.isEmpty) return;
      unawaited(playVoice(ref, queue: false, interrupt: true));
    }

    @override
    Future<void> replayLastSfx() async {
      final ref = _lastSfxRef;
      if (ref == null || ref.isEmpty) return;
      await playSfx(ref, bypassDedupe: true);
    }

    @override
    Future<void> pauseAll() async {
      for (final channel in const ['voice', 'sfx', 'reward']) {
        try {
          await _backend.pause(channel);
        } catch (_) {}
      }
    }

    @override
    Future<void> resumeAll() async {
      for (final channel in const ['voice', 'sfx', 'reward']) {
        try {
          await _backend.resume(channel);
        } catch (_) {}
      }
    }

    @override
    void setVoiceVolume(int volume) {
      _voiceVolume = volume.clamp(0, 100).toInt();
      unawaited(_backend.setVolume('voice', _voiceVolume / 100));
      unawaited(_backend.setVolume('reward', _voiceVolume / 100));
    }

    @override
    void setSfxEnabled(bool enabled) => _sfxEnabled = enabled;

    @override
    Future<void> dispose() async {
      if (_disposed) return;
      _disposed = true;
      _cancelSegment();
      final current = _currentVoice;
      _currentVoice = null;
      if (current != null && !current.done.isCompleted) {
        current.done.complete();
      }
      for (final item in _voiceQueue) {
        if (!item.done.isCompleted) item.done.complete();
      }
      _voiceQueue.clear();
      await _backend.dispose();
    }
  }
  ```

- [ ] **步骤 3：在 `games_providers.dart` 追加 `gameAudioProvider`**

  需要顶部加 `import 'dart:async';` 与 `import 'audio/audioplayers_game_audio.dart';`、`import 'audio/game_audio.dart';`：

  ```dart
  final gameAudioProvider = Provider<GameAudio>((ref) {
    final audio = AudioplayersGameAudio(
      resolver: ref.watch(gameAssetResolverProvider),
      scheduler: ref.watch(gameSchedulerProvider),
      settings: ref.watch(gameSettingsProvider),
    );
    ref.onDispose(() => unawaited(audio.dispose()));
    return audio;
  });
  ```

- [ ] **步骤 4：在 `test/support/game_test_support.dart` 追加测试假实现**

  在文件 import 区增加：

  ```dart
  import 'package:ai4asd/features/games/core/audio/audioplayers_game_audio.dart';
  import 'package:ai4asd/features/games/core/audio/game_audio.dart';
  ```

  在文件末尾追加：

  ```dart
  class FakeGameAudioBackend implements GameAudioBackend {
    final Map<String, void Function()?> _callbacks = {};
    final List<Map<String, Object?>> played = [];
    final List<String> paused = [];
    final List<String> resumed = [];
    final List<String> stopped = [];
    final List<Map<String, Object?>> volumeCalls = [];
    final Map<String, double> lastRate = {};
    Duration? durationValue = const Duration(seconds: 2);
    bool failAll = false;
    final Set<String> failKeys = {};

    void complete(String channel) => _callbacks[channel]?.call();

    @override
    void setCompletionCallback(String channel, void Function()? callback) {
      _callbacks[channel] = callback;
    }

    @override
    Future<void> play(
      String channel,
      String assetKey, {
      required double volume,
      required double rate,
      Duration? position,
    }) async {
      if (failAll || failKeys.contains(assetKey)) {
        throw StateError('missing or broken asset $assetKey');
      }
      played.add({
        'channel': channel,
        'key': assetKey,
        'volume': volume,
        'rate': rate,
        'position': position,
      });
    }

    @override
    Future<Duration?> duration(String channel) async => durationValue;

    @override
    Future<void> stop(String channel) async => stopped.add(channel);

    @override
    Future<void> pause(String channel) async => paused.add(channel);

    @override
    Future<void> resume(String channel) async => resumed.add(channel);

    @override
    Future<void> setPlaybackRate(String channel, double rate) async {
      lastRate[channel] = rate;
    }

    @override
    Future<void> setVolume(String channel, double volume) async {
      volumeCalls.add({'channel': channel, 'volume': volume});
    }

    @override
    Future<void> dispose() async {}
  }

  /// 游戏控制器/界面测试用假音频：手动 complete 或 autoComplete 立即完成。
  class FakeGameAudio implements GameAudio {
    bool autoCompleteVoice = false;
    bool autoCompleteSegments = false;
    bool sfxEnabled = true;
    int voiceVolume = 70;
    Duration? lastVoiceDuration = const Duration(seconds: 2);
    String? lastVoiceRef;
    final List<String> voiceLog = [];
    final List<String> sfxLog = [];
    final List<String> rewardLog = [];
    final List<String> segmentLog = [];
    int stopVoiceCalls = 0;
    int stopAllCalls = 0;
    int pauseAllCalls = 0;
    int resumeAllCalls = 0;
    int replayVoiceCalls = 0;
    int replaySfxCalls = 0;
    final List<Completer<void>> _voicePending = [];
    final List<Completer<void>> _segmentPending = [];

    @override
    Future<void> playVoice(
      String ref, {
      bool queue = true,
      bool interrupt = false,
    }) {
      voiceLog.add(ref);
      lastVoiceRef = ref;
      if (autoCompleteVoice) return Future.value();
      final completer = Completer<void>();
      _voicePending.add(completer);
      return completer.future;
    }

    void completeNextVoice() {
      if (_voicePending.isNotEmpty) {
        final c = _voicePending.removeAt(0);
        if (!c.isCompleted) c.complete();
      }
    }

    void completeAllVoices() {
      for (final c in _voicePending) {
        if (!c.isCompleted) c.complete();
      }
      _voicePending.clear();
    }

    @override
    Future<void> playVoiceSegment(
      String ref, {
      required int startMs,
      int? endMs,
      double playbackRate = 1.0,
    }) {
      segmentLog.add('$ref:$startMs-${endMs ?? 'end'}@$playbackRate');
      if (autoCompleteSegments) return Future.value();
      final completer = Completer<void>();
      _segmentPending.add(completer);
      return completer.future;
    }

    void completeNextSegment() {
      if (_segmentPending.isNotEmpty) {
        final c = _segmentPending.removeAt(0);
        if (!c.isCompleted) c.complete();
      }
    }

    void completeAllSegments() {
      for (final c in _segmentPending) {
        if (!c.isCompleted) c.complete();
      }
      _segmentPending.clear();
    }

    @override
    Future<void> playSfx(String ref, {bool bypassDedupe = false}) async {
      if (!sfxEnabled) return;
      sfxLog.add(ref);
    }

    @override
    Future<void> playReward(String ref) async => rewardLog.add(ref);

    @override
    void stopVoice() => stopVoiceCalls++;

    @override
    void stopAll() => stopAllCalls++;

    @override
    void replayLastVoice() {
      replayVoiceCalls++;
      final ref = lastVoiceRef;
      if (ref != null) {
        playVoice(ref, queue: false, interrupt: true);
      }
    }

    @override
    Future<void> replayLastSfx() async => replaySfxCalls++;

    @override
    Future<void> pauseAll() async => pauseAllCalls++;

    @override
    Future<void> resumeAll() async => resumeAllCalls++;

    @override
    void setVoiceVolume(int volume) => voiceVolume = volume;

    @override
    void setSfxEnabled(bool enabled) => sfxEnabled = enabled;

    @override
    Future<void> dispose() async {}
  }
  ```

- [ ] **步骤 5：编写 `test/games/game_audio_controller_test.dart`**

  ```dart
  import 'dart:io';

  import 'package:flutter_test/flutter_test.dart';

  import 'package:ai4asd/features/games/core/assets/game_asset_resolver.dart';
  import 'package:ai4asd/features/games/core/audio/audioplayers_game_audio.dart';
  import 'package:ai4asd/features/games/core/config/game_settings.dart';

  import '../support/game_test_support.dart';

  void main() {
    late Directory dir;
    late ManualGameScheduler scheduler;
    late FakeGameAudioBackend backend;
    late AudioplayersGameAudio audio;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('ai4asd_audio_');
      scheduler = ManualGameScheduler();
      backend = FakeGameAudioBackend();
      audio = AudioplayersGameAudio(
        resolver: GameAssetResolver(gamesDir: dir),
        scheduler: scheduler,
        backend: backend,
      );
    });

    tearDown(() {
      scheduler.dispose();
      dir.deleteSync(recursive: true);
    });

    List<String> playedKeys([String? channel]) => backend.played
        .where((e) => channel == null || e['channel'] == channel)
        .map((e) => e['key'] as String)
        .toList();

    test('语音排队不打断且按顺序播放', () async {
      final first = audio.playVoice('voice_a.wav');
      final second = audio.playVoice('voice_b.wav');
      await flush();
      expect(playedKeys('voice'), ['games/common/voice/voice_a.wav']);
      backend.complete('voice');
      await flush();
      expect(playedKeys('voice'), [
        'games/common/voice/voice_a.wav',
        'games/common/voice/voice_b.wav',
      ]);
      backend.complete('voice');
      await flush();
      await first;
      await second;
      expect(backend.stopped, isEmpty);
    });

    test('interrupt 清空队列并立即播新语音', () async {
      final first = audio.playVoice('voice_a.wav');
      final second = audio.playVoice('voice_b.wav');
      await flush();
      final third = audio.playVoice('voice_c.wav', interrupt: true);
      await flush();
      expect(backend.stopped, contains('voice'));
      expect(playedKeys('voice').last, 'games/common/voice/voice_c.wav');
      expect(playedKeys('voice'), isNot(contains('games/common/voice/voice_b.wav')));
      await first;
      await second;
      backend.complete('voice');
      await flush();
      await third;
    });

    test('同音效 300ms 去重且 bypassDedupe 可绕过', () async {
      await audio.playSfx('sfx_a.wav');
      await audio.playSfx('sfx_a.wav');
      expect(playedKeys('sfx').length, 1);
      scheduler.advance(const Duration(milliseconds: 299));
      await audio.playSfx('sfx_a.wav');
      expect(playedKeys('sfx').length, 1);
      scheduler.advance(const Duration(milliseconds: 1));
      await audio.playSfx('sfx_a.wav');
      expect(playedKeys('sfx').length, 2);
      await audio.playSfx('sfx_a.wav', bypassDedupe: true);
      expect(playedKeys('sfx').length, 3);
      await audio.replayLastSfx();
      expect(playedKeys('sfx').length, 4);
    });

    test('音量默认 70 映射 0.70，奖励曲跟随语音音量', () async {
      final pending = audio.playVoice('voice_a.wav');
      await flush();
      expect(backend.played.first['volume'], closeTo(0.70, 0.0001));
      backend.complete('voice');
      await flush();
      await pending;
      await audio.playReward('sfx_reward_jingle.wav');
      final reward = backend.played.firstWhere((e) => e['channel'] == 'reward');
      expect(reward['volume'], closeTo(0.70, 0.0001));
      audio.setVoiceVolume(50);
      await flush();
      expect(
        backend.volumeCalls.map((e) => '${e['channel']}:${e['volume']}'),
        containsAll(['voice:0.5', 'reward:0.5']),
      );
      final pending2 = audio.playVoice('voice_b.wav');
      await flush();
      expect(backend.played.last['volume'], closeTo(0.50, 0.0001));
      backend.complete('voice');
      await flush();
      await pending2;
    });

    test('缺失音频静默完成并写 manifest_missing.log', () async {
      backend.failAll = true;
      await audio.playVoice('voice_missing.wav');
      await audio.playVoiceSegment('g5/songs/star_l01.wav', startMs: 0, endMs: 500);
      await audio.playSfx('sfx_missing.wav');
      await audio.playReward('sfx_reward_jingle.wav');
      final log = File('${dir.path}/manifest_missing.log').readAsStringSync();
      expect(log, contains('缺失素材: voice_missing.wav'));
      expect(log, contains('缺失素材: g5/songs/star_l01.wav'));
      expect(log, contains('缺失素材: sfx_missing.wav'));
      expect(log, contains('缺失素材: sfx_reward_jingle.wav'));
    });

    test('playVoiceSegment 按毫秒区间起播并在 endMs 暂停', () async {
      var done = false;
      final seg = audio
          .playVoiceSegment('g5/songs/star_l01.wav', startMs: 100, endMs: 500)
          .then((_) => done = true);
      await flush();
      expect(backend.played.single['position'], const Duration(milliseconds: 100));
      scheduler.advance(const Duration(milliseconds: 399));
      await flush();
      expect(done, isFalse);
      scheduler.advance(const Duration(milliseconds: 1));
      await flush();
      expect(done, isTrue);
      expect(backend.paused, contains('voice'));
      await seg;
    });

    test('playVoiceSegment endMs 为空时以自然播放完成', () async {
      var done = false;
      final seg = audio
          .playVoiceSegment('g5/songs/star_l01.wav', startMs: 0)
          .then((_) => done = true);
      await flush();
      expect(done, isFalse);
      backend.complete('voice');
      await flush();
      expect(done, isTrue);
      await seg;
    });

    test('stopVoice 让未完成 Future 正常结束并清空队列', () async {
      final first = audio.playVoice('voice_a.wav');
      final second = audio.playVoice('voice_b.wav');
      await flush();
      audio.stopVoice();
      await first;
      await second;
      expect(backend.stopped, contains('voice'));
      expect(playedKeys('voice'), ['games/common/voice/voice_a.wav']);
    });

    test('replayLastVoice 重播最近语音', () async {
      final first = audio.playVoice('voice_a.wav');
      await flush();
      backend.complete('voice');
      await flush();
      await first;
      audio.replayLastVoice();
      await flush();
      expect(playedKeys('voice'), [
        'games/common/voice/voice_a.wav',
        'games/common/voice/voice_a.wav',
      ]);
      backend.complete('voice');
      await flush();
    });

    test('setSfxEnabled(false) 静默音效', () async {
      audio.setSfxEnabled(false);
      await audio.playSfx('sfx_a.wav');
      expect(playedKeys('sfx'), isEmpty);
      audio.setSfxEnabled(true);
      await audio.playSfx('sfx_a.wav');
      expect(playedKeys('sfx').length, 1);
    });
  }
  ```

- [ ] **步骤 6：运行测试**

  运行：
  ```powershell
  $env:Path = "E:\flutter\bin;$env:Path"; flutter test test/games/game_audio_controller_test.dart
  ```
  预期：9 个用例全部 PASS。

- [ ] **步骤 7：Commit**

  ```powershell
  git add lib/features/games/core/audio lib/features/games/core/games_providers.dart test/support/game_test_support.dart test/games/game_audio_controller_test.dart
  git commit -m "feat(games): 三通道音频管理与分段播放" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
  ```

---

### 任务 5：DataStore 与进度存储

**文件：**
- 创建：`lib/features/games/core/data/game_event.dart`
- 创建：`lib/features/games/core/data/game_data_store.dart`
- 创建：`lib/features/games/core/data/game_progress.dart`
- 创建：`lib/features/games/core/data/game_progress_store.dart`
- 修改：`lib/features/games/core/games_providers.dart`（追加数据/进度 providers）
- 修改：`test/support/game_test_support.dart`（追加 `GameTestEnv` 并补 imports）
- 测试：`test/games/game_data_store_test.dart`、`test/games/game_progress_store_test.dart`

- [ ] **步骤 1：创建 `game_event.dart`**

  ```dart
  enum GameResult { independent, prompted, incorrect }

  /// 本地时间 ISO 8601 到秒（无时区/毫秒）：YYYY-MM-DDTHH:MM:SS。
  String formatGameTimestamp(DateTime time) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${time.year.toString().padLeft(4, '0')}-${two(time.month)}-'
        '${two(time.day)}T${two(time.hour)}:${two(time.minute)}:${two(time.second)}';
  }

  /// 表 8 十二字段事件（字段顺序与 toJson 插入顺序一致）。
  class GameEvent {
    const GameEvent({
      required this.ts,
      required this.game,
      required this.level,
      required this.trial,
      required this.stimulus,
      required this.result,
      required this.prompt,
      required this.vocal,
      this.vocalNote = '',
      required this.durationMs,
      this.giver = '',
      this.note = '',
    });

    static const List<String> fieldOrder = [
      'ts',
      'game',
      'level',
      'trial',
      'stimulus',
      'result',
      'prompt',
      'vocal',
      'vocal_note',
      'duration_ms',
      'giver',
      'note',
    ];

    final String ts;
    final String game;
    final String level;
    final int trial;
    final String stimulus;
    final GameResult result;
    final int prompt;
    final bool vocal;
    final String vocalNote;
    final int durationMs;
    final String giver;
    final String note;

    Map<String, dynamic> toJson() => {
          'ts': ts,
          'game': game,
          'level': level,
          'trial': trial,
          'stimulus': stimulus,
          'result': result.name,
          'prompt': prompt,
          'vocal': vocal,
          'vocal_note': vocalNote,
          'duration_ms': durationMs,
          'giver': giver,
          'note': note,
        };

    factory GameEvent.fromJson(Map<String, dynamic> json) {
      return GameEvent(
        ts: json['ts'] is String ? json['ts'] as String : '',
        game: json['game'] is String ? json['game'] as String : '',
        level: json['level'] is String ? json['level'] as String : '',
        trial: json['trial'] is num ? (json['trial'] as num).toInt() : 0,
        stimulus: json['stimulus'] is String ? json['stimulus'] as String : '',
        result: GameResult.values.firstWhere(
          (e) => e.name == json['result'],
          orElse: () => GameResult.incorrect,
        ),
        prompt: json['prompt'] is num ? (json['prompt'] as num).toInt() : 0,
        vocal: json['vocal'] == true,
        vocalNote: json['vocal_note'] is String ? json['vocal_note'] as String : '',
        durationMs:
            json['duration_ms'] is num ? (json['duration_ms'] as num).toInt() : 0,
        giver: json['giver'] is String ? json['giver'] as String : '',
        note: json['note'] is String ? json['note'] as String : '',
      );
    }
  }
  ```

- [ ] **步骤 2：创建 `game_data_store.dart`**

  ```dart
  import 'dart:convert';
  import 'dart:io';

  import 'package:flutter/foundation.dart';

  import 'game_event.dart';

  /// 事件落盘：`gamesDir/events/YYYY-MM-DD.json`（数组追加）+ 错误日志。
  ///
  /// 所有 I/O 异常被捕获并写 `game_error.log`，不向上抛、不阻塞游戏流程。
  class GameDataStore {
    GameDataStore({
      required this.gamesDir,
      this.onError,
      DateTime Function()? now,
    }) : _now = now ?? DateTime.now;

    final Directory gamesDir;
    final void Function(String message)? onError;
    final DateTime Function() _now;

    Directory get _eventsDir =>
        Directory('${gamesDir.path}${Platform.pathSeparator}events');

    File _dayFile(String day) => File(
          '${_eventsDir.path}${Platform.pathSeparator}$day.json',
        );

    Future<void> appendEvent(GameEvent event) async {
      final day = event.ts.length >= 10
          ? event.ts.substring(0, 10)
          : _dayString(_now());
      final file = _dayFile(day);
      try {
        _eventsDir.createSync(recursive: true);
        List<dynamic> list = [];
        if (file.existsSync()) {
          final raw = file.readAsStringSync().trim();
          if (raw.isNotEmpty) {
            try {
              final decoded = jsonDecode(raw);
              if (decoded is List) {
                list = List<dynamic>.from(decoded);
              } else {
                logError('事件文件 $day.json 不是数组，已重置为单条新记录');
              }
            } catch (e) {
              logError('事件文件 $day.json 解析失败，已重置为单条新记录: $e');
            }
          }
        }
        list.add(event.toJson());
        final text = jsonEncode(list);
        final tmp = File('${file.path}.tmp');
        try {
          tmp.writeAsStringSync(text, flush: true);
          if (file.existsSync()) file.deleteSync();
          tmp.renameSync(file.path);
        } catch (e) {
          logError('事件原子写入失败，改为直接覆盖写: $e');
          file.writeAsStringSync(text, flush: true);
        }
      } catch (e) {
        logError(
          '写入事件失败(${event.game}/${event.level}/trial ${event.trial}): $e',
        );
      }
    }

    Future<List<GameEvent>> loadEvents(String day) async {
      final file = _dayFile(day);
      if (!file.existsSync()) return const [];
      try {
        final raw = file.readAsStringSync().trim();
        if (raw.isEmpty) return const [];
        final decoded = jsonDecode(raw);
        if (decoded is! List) return const [];
        return decoded
            .whereType<Map<String, dynamic>>()
            .map(GameEvent.fromJson)
            .toList();
      } catch (e) {
        logError('读取事件文件 $day.json 失败: $e');
        return const [];
      }
    }

    void logError(String message) {
      onError?.call(message);
      debugPrint('游戏模块错误: $message');
      try {
        gamesDir.createSync(recursive: true);
        final log = File(
          '${gamesDir.path}${Platform.pathSeparator}game_error.log',
        );
        log.writeAsStringSync(
          '${formatGameTimestamp(_now())} $message\n',
          mode: FileMode.append,
          flush: true,
        );
      } catch (_) {
        // 日志写失败不影响游戏。
      }
    }

    String _dayString(DateTime time) =>
        '${time.year.toString().padLeft(4, '0')}-'
        '${time.month.toString().padLeft(2, '0')}-'
        '${time.day.toString().padLeft(2, '0')}';
  }
  ```

- [ ] **步骤 3：创建 `game_progress.dart`**

  ```dart
  import 'game_event.dart';

  /// 每游戏进度：当前关卡 id + g1 连续正确计数。
  class GameProgress {
    const GameProgress({required this.levelId, this.streak = 0});

    final String levelId;
    final int streak;

    Map<String, dynamic> toJson() => {'levelId': levelId, 'streak': streak};

    factory GameProgress.fromJson(Map<String, dynamic> json) {
      return GameProgress(
        levelId: json['levelId'] is String ? json['levelId'] as String : '',
        streak: json['streak'] is num ? (json['streak'] as num).toInt() : 0,
      );
    }

    GameProgress copyWith({String? levelId, int? streak}) => GameProgress(
          levelId: levelId ?? this.levelId,
          streak: streak ?? this.streak,
        );

    @override
    bool operator ==(Object other) =>
        other is GameProgress &&
        other.levelId == levelId &&
        other.streak == streak;

    @override
    int get hashCode => Object.hash(levelId, streak);
  }

  String _nextLevelId(List<String> levelIds, String currentLevelId) {
    if (levelIds.isEmpty) return currentLevelId;
    final index = levelIds.indexOf(currentLevelId);
    if (index < 0) return levelIds.first;
    if (index >= levelIds.length - 1) return levelIds.last;
    return levelIds[index + 1];
  }

  /// 一轮 Trial 结束后的进度结算（§5.8）。
  ///
  /// - `roundCompleted=false`：中途退出，不改变进度与 streak。
  /// - `passType` 为空（g2–g5）：完成一轮即过关。
  GameProgress settleRoundProgress({
    required List<String> levelIds,
    required GameProgress current,
    required bool roundCompleted,
    String? passType,
    int passCount = 0,
    List<GameEvent> roundEvents = const [],
    int trialsPerRound = 0,
  }) {
    if (!roundCompleted) return current;
    if (passType == null || passType.isEmpty) {
      return GameProgress(
        levelId: _nextLevelId(levelIds, current.levelId),
        streak: 0,
      );
    }
    switch (passType) {
      case 'streak':
        var streak = current.streak;
        for (final event in roundEvents) {
          if (event.result == GameResult.independent) {
            streak += 1;
          } else {
            streak = 0;
          }
        }
        final need = passCount <= 0 ? 1 : passCount;
        if (streak >= need) {
          return GameProgress(
            levelId: _nextLevelId(levelIds, current.levelId),
            streak: 0,
          );
        }
        return GameProgress(levelId: current.levelId, streak: streak);
      case 'vocal_or_calm':
        final anyVocal = roundEvents.any((e) => e.vocal);
        final allDone =
            trialsPerRound > 0 && roundEvents.length >= trialsPerRound;
        if (anyVocal || allDone) {
          return GameProgress(
            levelId: _nextLevelId(levelIds, current.levelId),
            streak: 0,
          );
        }
        return current;
      case 'parent_judge':
        return GameProgress(
          levelId: _nextLevelId(levelIds, current.levelId),
          streak: 0,
        );
      default:
        return GameProgress(
          levelId: _nextLevelId(levelIds, current.levelId),
          streak: 0,
        );
    }
  }
  ```

- [ ] **步骤 4：创建 `game_progress_store.dart`**

  ```dart
  import 'dart:convert';
  import 'dart:io';

  import 'game_progress.dart';

  /// 读写 `gamesDir/progress.json`；损坏/字段缺失回退默认并回调 onError。
  class GameProgressStore {
    GameProgressStore({required this.gamesDir, this.onError});

    final Directory gamesDir;
    final void Function(String message)? onError;

    File get _file => File(
          '${gamesDir.path}${Platform.pathSeparator}progress.json',
        );

    Map<String, GameProgress> _readAll() {
      if (!_file.existsSync()) return {};
      try {
        final raw = _file.readAsStringSync().trim();
        if (raw.isEmpty) return {};
        final decoded = jsonDecode(raw);
        if (decoded is! Map<String, dynamic>) {
          throw const FormatException('progress.json 根节点不是对象');
        }
        final result = <String, GameProgress>{};
        decoded.forEach((key, value) {
          if (value is Map<String, dynamic>) {
            final progress = GameProgress.fromJson(value);
            if (progress.levelId.isNotEmpty) result[key] = progress;
          }
        });
        return result;
      } catch (e) {
        onError?.call('progress.json 损坏或不可读，回退默认: $e');
        return {};
      }
    }

    Future<GameProgress> load(
      String gameId, {
      required String defaultLevelId,
    }) async {
      final all = _readAll();
      final progress = all[gameId];
      if (progress == null || progress.levelId.isEmpty) {
        return GameProgress(levelId: defaultLevelId);
      }
      return progress;
    }

    Future<void> save(String gameId, GameProgress progress) async {
      try {
        gamesDir.createSync(recursive: true);
        final all = _readAll();
        all[gameId] = progress;
        final map = <String, dynamic>{
          for (final entry in all.entries) entry.key: entry.value.toJson(),
        };
        final text = jsonEncode(map);
        final tmp = File('${_file.path}.tmp');
        try {
          tmp.writeAsStringSync(text, flush: true);
          if (_file.existsSync()) _file.deleteSync();
          tmp.renameSync(_file.path);
        } catch (_) {
          _file.writeAsStringSync(text, flush: true);
        }
      } catch (e) {
        onError?.call('写入 progress.json 失败: $e');
      }
    }
  }
  ```

- [ ] **步骤 5：在 `games_providers.dart` 追加数据/进度 providers**

  增加 imports：

  ```dart
  import 'data/game_data_store.dart';
  import 'data/game_progress_store.dart';
  ```

  追加：

  ```dart
  final gameDataStoreProvider = Provider<GameDataStore>((ref) {
    return GameDataStore(gamesDir: ref.watch(gameDocumentsDirProvider));
  });

  final gameProgressStoreProvider = Provider<GameProgressStore>((ref) {
    return GameProgressStore(
      gamesDir: ref.watch(gameDocumentsDirProvider),
      onError: ref.watch(gameDataStoreProvider).logError,
    );
  });
  ```

- [ ] **步骤 6：在 `test/support/game_test_support.dart` 追加 `GameTestEnv`**

  在 import 区增加：

  ```dart
  import 'dart:convert';
  import 'dart:math';

  import 'package:ai4asd/features/games/core/assets/game_asset_resolver.dart';
  import 'package:ai4asd/features/games/core/config/game_settings.dart';
  import 'package:ai4asd/features/games/core/data/game_data_store.dart';
  import 'package:ai4asd/features/games/core/data/game_event.dart';
  import 'package:ai4asd/features/games/core/data/game_progress_store.dart';
  ```

  在文件末尾追加：

  ```dart
  /// 控制器/Widget 测试公共环境：临时目录 + 手动调度器 + 假音频 + 随机种子。
  class GameTestEnv {
    GameTestEnv({DateTime? start}) {
      gamesDir = Directory.systemTemp.createTempSync('ai4asd_games_env_');
      scheduler = ManualGameScheduler(start: start);
      audio = FakeGameAudio();
    }

    late final Directory gamesDir;
    late final ManualGameScheduler scheduler;
    late final FakeGameAudio audio;
    final Random random = Random(7);
    final GameSettings settings = const GameSettings();
    late final GameAssetResolver resolver = GameAssetResolver(gamesDir: gamesDir);
    late final GameDataStore dataStore = GameDataStore(gamesDir: gamesDir);
    late final GameProgressStore progressStore =
        GameProgressStore(gamesDir: gamesDir);

    Future<GameConfig> loadConfig(String gameId, {String? overrideText}) async {
      if (overrideText != null) {
        final cfgDir = Directory('${gamesDir.path}${Platform.pathSeparator}config')
          ..createSync(recursive: true);
        File('${cfgDir.path}${Platform.pathSeparator}$gameId.json')
            .writeAsStringSync(overrideText);
      }
      final repo = GameConfigRepository(
        gamesDir: gamesDir,
        assetLoader: (key) async => File(key).readAsStringSync(),
      );
      return repo.load(gameId);
    }

    List<GameEvent> readEvents(DateTime day) {
      final file = File(
        '${gamesDir.path}${Platform.pathSeparator}events'
        '${Platform.pathSeparator}${_dayString(day)}.json',
      );
      if (!file.existsSync()) return const [];
      final decoded = jsonDecode(file.readAsStringSync()) as List;
      return decoded
          .cast<Map<String, dynamic>>()
          .map(GameEvent.fromJson)
          .toList();
    }

    List<GameEvent> get todayEvents => readEvents(scheduler.now());

    String _dayString(DateTime time) =>
        '${time.year.toString().padLeft(4, '0')}-'
        '${time.month.toString().padLeft(2, '0')}-'
        '${time.day.toString().padLeft(2, '0')}';

    void dispose() {
      scheduler.dispose();
      try {
        gamesDir.deleteSync(recursive: true);
      } catch (_) {}
    }
  }
  ```

- [ ] **步骤 7：编写数据与进度测试**

  创建 `test/games/game_data_store_test.dart`：

  ```dart
  import 'dart:convert';
  import 'dart:io';

  import 'package:flutter_test/flutter_test.dart';

  import 'package:ai4asd/features/games/core/data/game_data_store.dart';
  import 'package:ai4asd/features/games/core/data/game_event.dart';

  GameEvent _event({
    String ts = '2026-12-20T15:30:21',
    String game = 'g1',
    String level = 'L2',
    int trial = 3,
    String stimulus = 'bubble',
    GameResult result = GameResult.independent,
    int prompt = 0,
    bool vocal = true,
    int durationMs = 8200,
    String giver = '妈妈',
  }) {
    return GameEvent(
      ts: ts,
      game: game,
      level: level,
      trial: trial,
      stimulus: stimulus,
      result: result,
      prompt: prompt,
      vocal: vocal,
      vocalNote: '',
      durationMs: durationMs,
      giver: giver,
      note: '',
    );
  }

  void main() {
    late Directory dir;
    late GameDataStore store;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('ai4asd_data_');
      store = GameDataStore(gamesDir: dir, now: () => DateTime(2026, 12, 20));
    });

    tearDown(() {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });

    test('事件 12 字段与顺序、ts 本地 ISO 格式', () {
      expect(formatGameTimestamp(DateTime(2026, 12, 20, 15, 30, 21)),
          '2026-12-20T15:30:21');
      final json = _event().toJson();
      expect(json.keys.toList(), [
        'ts',
        'game',
        'level',
        'trial',
        'stimulus',
        'result',
        'prompt',
        'vocal',
        'vocal_note',
        'duration_ms',
        'giver',
        'note',
      ]);
      expect(json['result'], 'independent');
      expect(json['vocal'], isTrue);
      expect(json['duration_ms'], 8200);
      final roundTrip = GameEvent.fromJson(json);
      expect(roundTrip.stimulus, 'bubble');
      expect(roundTrip.result, GameResult.independent);
    });

    test('追加写入当天文件且保留字段顺序', () async {
      await store.appendEvent(_event());
      await store.appendEvent(_event(trial: 4, stimulus: 'yogurt'));
      final file = File('${dir.path}/events/2026-12-20.json');
      expect(file.existsSync(), isTrue);
      final raw = file.readAsStringSync();
      final decoded = jsonDecode(raw) as List;
      expect(decoded.length, 2);
      final first = decoded.first as Map<String, dynamic>;
      expect(first.keys.toList().take(4).toList(),
          ['ts', 'game', 'level', 'trial']);
      expect((decoded.last as Map)['trial'], 4);
      final loaded = await store.loadEvents('2026-12-20');
      expect(loaded.length, 2);
      expect(loaded.first.giver, '妈妈');
    });

    test('跨天分文件', () async {
      await store.appendEvent(_event(ts: '2026-12-20T23:59:59'));
      await store.appendEvent(_event(ts: '2026-12-21T00:00:01'));
      expect(File('${dir.path}/events/2026-12-20.json').existsSync(), isTrue);
      expect(File('${dir.path}/events/2026-12-21.json').existsSync(), isTrue);
    });

    test('写失败不抛异常并写 game_error.log', () async {
      File('${dir.path}/events').writeAsStringSync('not a directory');
      await store.appendEvent(_event());
      final log = File('${dir.path}/game_error.log');
      expect(log.existsSync(), isTrue);
      expect(log.readAsStringSync(), contains('写入事件失败'));
    });
  }
  ```

  创建 `test/games/game_progress_store_test.dart`：

  ```dart
  import 'dart:io';

  import 'package:flutter_test/flutter_test.dart';

  import 'package:ai4asd/features/games/core/data/game_event.dart';
  import 'package:ai4asd/features/games/core/data/game_progress.dart';
  import 'package:ai4asd/features/games/core/data/game_progress_store.dart';

  GameEvent _event({
    GameResult result = GameResult.independent,
    bool vocal = false,
  }) {
    return GameEvent(
      ts: '2026-12-20T15:30:21',
      game: 'g1',
      level: 'L1',
      trial: 1,
      stimulus: 'bubble',
      result: result,
      prompt: 0,
      vocal: vocal,
      durationMs: 1000,
    );
  }

  void main() {
    late Directory dir;
    late GameProgressStore store;
    final errors = <String>[];

    setUp(() {
      errors.clear();
      dir = Directory.systemTemp.createTempSync('ai4asd_progress_');
      store = GameProgressStore(gamesDir: dir, onError: errors.add);
    });

    tearDown(() {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });

    test('默认进度与读写 round-trip', () async {
      final initial = await store.load('g1', defaultLevelId: 'L1');
      expect(initial, const GameProgress(levelId: 'L1', streak: 0));
      await store.save('g1', const GameProgress(levelId: 'L2', streak: 2));
      await store.save('g2', const GameProgress(levelId: 'L3'));
      expect(await store.load('g1', defaultLevelId: 'L1'),
          const GameProgress(levelId: 'L2', streak: 2));
      expect(await store.load('g2', defaultLevelId: 'L1'),
          const GameProgress(levelId: 'L3', streak: 0));
    });

    test('损坏文件回退默认并回调错误', () async {
      File('${dir.path}/progress.json').writeAsStringSync('{broken');
      final p = await store.load('g1', defaultLevelId: 'L1');
      expect(p, const GameProgress(levelId: 'L1'));
      expect(errors, isNotEmpty);
    });

    test('g1 streak 过关与跨轮累计', () {
      final pass = settleRoundProgress(
        levelIds: ['L1', 'L2', 'L3', 'L4', 'L5'],
        current: const GameProgress(levelId: 'L1', streak: 0),
        roundCompleted: true,
        passType: 'streak',
        passCount: 3,
        roundEvents: [_event(), _event(), _event(), _event()],
      );
      expect(pass, const GameProgress(levelId: 'L2'));

      final fail = settleRoundProgress(
        levelIds: ['L1', 'L2', 'L3', 'L4', 'L5'],
        current: const GameProgress(levelId: 'L3', streak: 3),
        roundCompleted: true,
        passType: 'streak',
        passCount: 5,
        roundEvents: [_event()],
      );
      expect(fail, const GameProgress(levelId: 'L3', streak: 4));

      final reset = settleRoundProgress(
        levelIds: ['L1', 'L2', 'L3', 'L4', 'L5'],
        current: const GameProgress(levelId: 'L3', streak: 4),
        roundCompleted: true,
        passType: 'streak',
        passCount: 5,
        roundEvents: [
          _event(),
          _event(result: GameResult.prompted),
          _event(),
        ],
      );
      expect(reset, const GameProgress(levelId: 'L3', streak: 1));

      final crossRound = settleRoundProgress(
        levelIds: ['L1', 'L2', 'L3', 'L4', 'L5'],
        current: const GameProgress(levelId: 'L3', streak: 4),
        roundCompleted: true,
        passType: 'streak',
        passCount: 5,
        roundEvents: [_event()],
      );
      expect(crossRound, const GameProgress(levelId: 'L4', streak: 0));
    });

    test('g1 vocal_or_calm 与 parent_judge 过关规则', () {
      final vocalPass = settleRoundProgress(
        levelIds: ['L1', 'L2', 'L3'],
        current: const GameProgress(levelId: 'L2'),
        roundCompleted: true,
        passType: 'vocal_or_calm',
        roundEvents: [_event(vocal: true)],
      );
      expect(vocalPass.levelId, 'L3');

      final calmPass = settleRoundProgress(
        levelIds: ['L1', 'L2', 'L3'],
        current: const GameProgress(levelId: 'L2'),
        roundCompleted: true,
        passType: 'vocal_or_calm',
        trialsPerRound: 4,
        roundEvents: [_event(), _event(), _event(), _event()],
      );
      expect(calmPass.levelId, 'L3');

      final judgePass = settleRoundProgress(
        levelIds: ['L1', 'L2', 'L3', 'L4', 'L5'],
        current: const GameProgress(levelId: 'L4'),
        roundCompleted: true,
        passType: 'parent_judge',
        roundEvents: [_event()],
      );
      expect(judgePass, const GameProgress(levelId: 'L5'));
    });

    test('中途退出不结算；g2–g5 完成一轮即过关且末关封顶', () {
      final unchanged = settleRoundProgress(
        levelIds: ['L1', 'L2'],
        current: const GameProgress(levelId: 'L1', streak: 2),
        roundCompleted: false,
      );
      expect(unchanged, const GameProgress(levelId: 'L1', streak: 2));

      final g2 = settleRoundProgress(
        levelIds: ['L1', 'L2', 'L3'],
        current: const GameProgress(levelId: 'L1'),
        roundCompleted: true,
      );
      expect(g2.levelId, 'L2');

      final capped = settleRoundProgress(
        levelIds: ['L1', 'L2'],
        current: const GameProgress(levelId: 'L2'),
        roundCompleted: true,
      );
      expect(capped.levelId, 'L2');
    });
  }
  ```

- [ ] **步骤 8：运行测试**

  运行：
  ```powershell
  $env:Path = "E:\flutter\bin;$env:Path"; flutter test test/games/game_data_store_test.dart test/games/game_progress_store_test.dart
  ```
  预期：全部 PASS。

- [ ] **步骤 9：Commit**

  ```powershell
  git add lib/features/games/core/data lib/features/games/core/games_providers.dart test/support/game_test_support.dart test/games/game_data_store_test.dart test/games/game_progress_store_test.dart
  git commit -m "feat(games): 本地事件落盘与关卡进度存储" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
  ```

---

### 任务 6：生命周期、舞台与通用组件

**文件：**
- 创建：`lib/features/games/core/stage/game_stage.dart`
- 创建：`lib/features/games/core/widgets/game_pressable.dart`
- 创建：`lib/features/games/core/widgets/game_skip_button.dart`
- 创建：`lib/features/games/core/widgets/game_praise_button.dart`
- 创建：`lib/features/games/core/widgets/game_celebration.dart`
- 创建：`lib/features/games/core/lifecycle/game_lifecycle.dart`
- 测试：`test/games/game_lifecycle_test.dart`

- [ ] **步骤 1：创建 `game_stage.dart`（含 `inflateByPercent`）**

  ```dart
  import 'package:material_ui/material_ui.dart';

  /// 按矩形宽高的百分比向四周外扩（15%/20% 命中区判定共用）。
  Rect inflateByPercent(Rect rect, double percent) {
    final dx = rect.width * percent;
    final dy = rect.height * percent;
    return Rect.fromLTRB(
      rect.left - dx,
      rect.top - dy,
      rect.right + dx,
      rect.bottom + dy,
    );
  }

  /// 1920×1200 设计坐标舞台：等比例 contain 缩放 + 深色 letterbox。
  class GameStage extends StatelessWidget {
    const GameStage({super.key, required this.child});

    final Widget child;

    static const double width = 1920;
    static const double height = 1200;

    /// 全局坐标 → 1920×1200 设计坐标（用于需要从 RenderBox 换算的场景）。
    static Offset globalToDesign(BuildContext context, Offset globalOffset) {
      final render = context.findRenderObject();
      if (render is! RenderBox) return globalOffset;
      final local = render.globalToLocal(globalOffset);
      final scaleX = render.size.width / width;
      final scaleY = render.size.height / height;
      return Offset(local.dx / scaleX, local.dy / scaleY);
    }

    @override
    Widget build(BuildContext context) {
      return Center(
        child: FittedBox(
          fit: BoxFit.contain,
          child: SizedBox(width: width, height: height, child: child),
        ),
      );
    }
  }
  ```

- [ ] **步骤 2：创建 `game_pressable.dart`**

  ```dart
  import 'package:material_ui/material_ui.dart';

  /// 统一按下反馈：onTapDown 立即缩放（≤100ms），松手复原并回调 onTap。
  class GamePressable extends StatefulWidget {
    const GamePressable({
      super.key,
      required this.onTap,
      required this.child,
      this.pressedScale = 0.96,
      this.duration = const Duration(milliseconds: 80),
    });

    final VoidCallback? onTap;
    final Widget child;
    final double pressedScale;
    final Duration duration;

    @override
    State<GamePressable> createState() => _GamePressableState();
  }

  class _GamePressableState extends State<GamePressable> {
    bool _down = false;

    void _setDown(bool value) {
      if (_down == value || !mounted) return;
      setState(() => _down = value);
    }

    @override
    Widget build(BuildContext context) {
      final enabled = widget.onTap != null;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: enabled ? (_) => _setDown(true) : null,
        onTapUp: enabled ? (_) => _setDown(false) : null,
        onTapCancel: enabled ? () => _setDown(false) : null,
        onTap: enabled
            ? () {
                _setDown(false);
                widget.onTap!.call();
              }
            : null,
        child: AnimatedScale(
          scale: _down ? widget.pressedScale : 1.0,
          duration: widget.duration,
          child: widget.child,
        ),
      );
    }
  }
  ```

- [ ] **步骤 3：创建 `game_skip_button.dart`**

  ```dart
  import 'package:material_ui/material_ui.dart';

  import 'game_pressable.dart';

  /// Demo 左上角小号「跳过」按钮。
  class GameSkipButton extends StatelessWidget {
    const GameSkipButton({super.key, required this.onTap, this.label = '跳过'});

    final VoidCallback onTap;
    final String label;

    @override
    Widget build(BuildContext context) {
      return GamePressable(
        onTap: onTap,
        child: Container(
          width: 180,
          height: 80,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.85),
            borderRadius: BorderRadius.circular(40),
          ),
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.bold,
              color: Color(0xFF5D4037),
            ),
          ),
        ),
      );
    }
  }
  ```

- [ ] **步骤 4：创建 `game_praise_button.dart`**

  ```dart
  import 'package:material_ui/material_ui.dart';

  import 'game_pressable.dart';

  /// 成人风格确认按钮：「答对了」/「继续」/「听到啦」。
  class GamePraiseButton extends StatelessWidget {
    const GamePraiseButton({
      super.key,
      required this.onTap,
      this.label = '答对了',
      this.pulse = false,
      this.width = 360,
      this.height = 140,
    });

    final VoidCallback onTap;
    final String label;
    final bool pulse;
    final double width;
    final double height;

    @override
    Widget build(BuildContext context) {
      return GamePressable(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 500),
          width: width,
          height: height,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: pulse ? const Color(0xFFFFC107) : const Color(0xFF2E7D32),
            borderRadius: BorderRadius.circular(36),
            border: Border.all(color: Colors.white70, width: 6),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.35),
                blurRadius: pulse ? 36 : 16,
                spreadRadius: pulse ? 6 : 0,
              ),
            ],
          ),
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 52,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
        ),
      );
    }
  }
  ```

- [ ] **步骤 5：创建 `game_celebration.dart`**

  ```dart
  import 'dart:math' as math;

  import 'package:material_ui/material_ui.dart';

  import '../stage/game_stage.dart';

  /// 程序粒子（泡泡雨/礼花）：24 个彩色圆点循环上升飘落。
  class GameCelebration extends StatefulWidget {
    const GameCelebration({super.key, this.particleCount = 24});

    final int particleCount;

    @override
    State<GameCelebration> createState() => _GameCelebrationState();
  }

  class _GameCelebrationState extends State<GameCelebration>
      with SingleTickerProviderStateMixin {
    late final AnimationController _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..repeat();

    @override
    void dispose() {
      _controller.dispose();
      super.dispose();
    }

    @override
    Widget build(BuildContext context) {
      return IgnorePointer(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (_, __) => CustomPaint(
            size: const Size(GameStage.width, GameStage.height),
            painter: _CelebrationPainter(
              _controller.value,
              widget.particleCount,
            ),
          ),
        ),
      );
    }
  }

  class _CelebrationPainter extends CustomPainter {
    _CelebrationPainter(this.t, this.count);

    final double t;
    final int count;

    static const List<Color> _colors = [
      Color(0xFFFFD54F),
      Color(0xFFFF8A65),
      Color(0xFF4FC3F7),
      Color(0xFF81C784),
      Color(0xFFBA68C8),
    ];

    @override
    void paint(Canvas canvas, Size size) {
      final paint = Paint();
      for (var i = 0; i < count; i++) {
        final phase = (t + i / count) % 1.0;
        final seed = (i * 37 % 100) / 100.0;
        final x = size.width * (0.05 + 0.9 * seed) +
            40 * math.sin(phase * 6.28 + i);
        final y = size.height * (1.05 - 1.1 * phase);
        final radius = 14.0 + (i % 5) * 6.0;
        paint.color = _colors[i % _colors.length]
            .withValues(alpha: (1.0 - phase).clamp(0.0, 1.0).toDouble() * 0.9);
        canvas.drawCircle(Offset(x, y), radius, paint);
      }
    }

    @override
    bool shouldRepaint(covariant _CelebrationPainter oldDelegate) =>
        oldDelegate.t != t || oldDelegate.count != count;
  }
  ```

- [ ] **步骤 6：创建 `game_lifecycle.dart`**

  ```dart
  import 'dart:async';

  import 'package:material_ui/material_ui.dart';

  import '../audio/game_audio.dart';
  import '../config/game_settings.dart';
  import 'game_scheduler.dart';

  enum GamePhase { welcome, demo, trial, reward, bye, done }

  /// 每个游戏的场景/试次适配器（由 gN_screen.dart 实现）。
  abstract class GameRuntime {
    Widget buildScene(BuildContext context, GamePhase phase);
    void startDemo(VoidCallback onDone);
    void cancelDemo();
    void startTrial();
    void dispose();
  }

  /// 五阶段生命周期控制器：Welcome →（Demo）→ Trial → Reward → Bye。
  ///
  /// - Welcome/Bye 语音播完进入下一阶段；语音缺失（Future 立即完成）时按
  ///   固定 3 秒兜底计时。
  /// - Reward 固定 10 秒，不可跳过；g1 传 skipReward=true 不走 Reward。
  class GameLifecycleController extends ChangeNotifier {
    GameLifecycleController({
      required this.scheduler,
      required this.audio,
      required this.settings,
      required this.hasDemo,
      required this.skipReward,
      required this.byeVoice,
      this.welcomeVoice = 'voice_com_hello.wav',
      this.rewardSfx = 'sfx_reward_jingle.wav',
      this.welcomeFallback = const Duration(seconds: 3),
      this.byeFallback = const Duration(seconds: 3),
      this.rewardDuration = const Duration(seconds: 10),
      this.byeFadeDuration = const Duration(milliseconds: 500),
      required this.onStartDemo,
      required this.onCancelDemo,
      required this.onStartTrial,
      required this.onFinished,
    });

    final GameScheduler scheduler;
    final GameAudio audio;
    final GameSettings settings;
    final bool hasDemo;
    final bool skipReward;
    final String byeVoice;
    final String welcomeVoice;
    final String rewardSfx;
    final Duration welcomeFallback;
    final Duration byeFallback;
    final Duration rewardDuration;
    final Duration byeFadeDuration;
    final void Function(VoidCallback done) onStartDemo;
    final VoidCallback onCancelDemo;
    final VoidCallback onStartTrial;
    final VoidCallback onFinished;

    GamePhase _phase = GamePhase.welcome;
    bool _started = false;
    bool _disposed = false;
    bool _byeFading = false;

    GamePhase get phase => _phase;
    bool get byeFading => _byeFading;

    void start() {
      if (_started || _disposed) return;
      _started = true;
      _phase = GamePhase.welcome;
      notifyListeners();
      _awaitVoiceWithFallback(welcomeVoice, welcomeFallback, _afterWelcome);
    }

    void _afterWelcome() {
      if (_disposed) return;
      if (hasDemo) {
        _phase = GamePhase.demo;
        notifyListeners();
        onStartDemo(_finishDemo);
      } else {
        _enterTrial();
      }
    }

    void _finishDemo() {
      if (_disposed || _phase != GamePhase.demo) return;
      onCancelDemo();
      _enterTrial();
    }

    /// 跳过 Demo：仅 demo 阶段有效。
    void skipDemo() {
      if (_disposed || _phase != GamePhase.demo) return;
      onCancelDemo();
      _enterTrial();
    }

    void _enterTrial() {
      _phase = GamePhase.trial;
      notifyListeners();
      onStartTrial();
    }

    /// 游戏控制器在 Trial 全部题目结束时调用。
    void roundFinished({bool skipReward = false}) {
      if (_disposed || _phase != GamePhase.trial) return;
      if (skipReward || this.skipReward) {
        _enterBye();
        return;
      }
      _phase = GamePhase.reward;
      notifyListeners();
      unawaited(audio.playReward(rewardSfx));
      scheduler.schedule(rewardDuration, () {
        if (_disposed) return;
        _enterBye();
      });
    }

    void _enterBye() {
      _phase = GamePhase.bye;
      _byeFading = false;
      notifyListeners();
      _awaitVoiceWithFallback(byeVoice, byeFallback, () {
        if (_disposed) return;
        _byeFading = true;
        notifyListeners();
        scheduler.schedule(byeFadeDuration, () {
          if (_disposed) return;
          _phase = GamePhase.done;
          notifyListeners();
          onFinished();
        });
      });
    }

    void _awaitVoiceWithFallback(
      String ref,
      Duration fallback,
      VoidCallback next,
    ) {
      final started = scheduler.now();
      var fired = false;
      GameTimer? timer;
      void fire() {
        if (fired || _disposed) return;
        fired = true;
        timer?.cancel();
        next();
      }

      timer = scheduler.schedule(fallback, fire);
      unawaited(audio.playVoice(ref, queue: false, interrupt: true).then((_) {
        if (fired || _disposed) return;
        final elapsed = scheduler.now().difference(started);
        if (elapsed < const Duration(milliseconds: 50)) {
          // 立即完成视为资源缺失：保持 fallback 计时到固定时长。
          return;
        }
        fire();
      }));
    }

    @override
    void dispose() {
      _disposed = true;
      super.dispose();
    }
  }
  ```

- [ ] **步骤 7：编写 `test/games/game_lifecycle_test.dart`**

  ```dart
  import 'package:material_ui/material_ui.dart';
  import 'package:flutter_test/flutter_test.dart';

  import 'package:ai4asd/features/games/core/config/game_settings.dart';
  import 'package:ai4asd/features/games/core/lifecycle/game_lifecycle.dart';

  import '../support/game_test_support.dart';

  GameLifecycleController _controller({
    required ManualGameScheduler scheduler,
    required FakeGameAudio audio,
    bool hasDemo = true,
    bool skipReward = false,
    String byeVoice = 'voice_com_bye.wav',
    required void Function(VoidCallback done) onStartDemo,
    VoidCallback? onCancelDemo,
    VoidCallback? onStartTrial,
    VoidCallback? onFinished,
  }) {
    return GameLifecycleController(
      scheduler: scheduler,
      audio: audio,
      settings: const GameSettings(),
      hasDemo: hasDemo,
      skipReward: skipReward,
      byeVoice: byeVoice,
      onStartDemo: onStartDemo,
      onCancelDemo: onCancelDemo ?? () {},
      onStartTrial: onStartTrial ?? () {},
      onFinished: onFinished ?? () {},
    );
  }

  void main() {
    test('Welcome → Demo 跳过 → Trial → Reward 10 秒 → Bye → Home', () async {
      final scheduler = ManualGameScheduler();
      final audio = FakeGameAudio();
      var demos = 0;
      var cancels = 0;
      var trials = 0;
      var finished = 0;
      late VoidCallback demoDone;
      final lc = _controller(
        scheduler: scheduler,
        audio: audio,
        onStartDemo: (done) {
          demos++;
          demoDone = done;
        },
        onCancelDemo: () => cancels++,
        onStartTrial: () => trials++,
        onFinished: () => finished++,
      );
      addTearDown(lc.dispose);
      lc.start();
      expect(lc.phase, GamePhase.welcome);
      expect(audio.voiceLog, ['voice_com_hello.wav']);

      scheduler.advance(const Duration(seconds: 1));
      audio.completeNextVoice();
      await flush();
      expect(lc.phase, GamePhase.demo);
      expect(demos, 1);

      lc.skipDemo();
      expect(lc.phase, GamePhase.trial);
      expect(cancels, 1);
      expect(trials, 1);
      expect(demoDone, isNotNull);

      lc.roundFinished();
      expect(lc.phase, GamePhase.reward);
      expect(audio.rewardLog, ['sfx_reward_jingle.wav']);
      scheduler.advance(const Duration(seconds: 9));
      expect(lc.phase, GamePhase.reward);
      scheduler.advance(const Duration(seconds: 1));
      expect(lc.phase, GamePhase.bye);
      expect(audio.voiceLog.last, 'voice_com_bye.wav');

      scheduler.advance(const Duration(seconds: 1));
      audio.completeNextVoice();
      await flush();
      expect(lc.byeFading, isTrue);
      scheduler.advance(const Duration(milliseconds: 500));
      expect(lc.phase, GamePhase.done);
      expect(finished, 1);
    });

    test('Welcome 语音缺失时按固定 3 秒兜底', () async {
      final scheduler = ManualGameScheduler();
      final audio = FakeGameAudio()..autoCompleteVoice = true;
      final lc = _controller(
        scheduler: scheduler,
        audio: audio,
        hasDemo: false,
        onStartDemo: (_) {},
      );
      addTearDown(lc.dispose);
      lc.start();
      await flush();
      scheduler.advance(const Duration(milliseconds: 2999));
      expect(lc.phase, GamePhase.welcome);
      scheduler.advance(const Duration(milliseconds: 1));
      expect(lc.phase, GamePhase.trial);
    });

    test('g1 demo=false 直接进入 Trial；Demo 自动结束进入 Trial', () async {
      final scheduler = ManualGameScheduler();
      final audio = FakeGameAudio()..autoCompleteVoice = true;
      var cancels = 0;
      var trials = 0;
      late VoidCallback demoDone;
      final noDemo = _controller(
        scheduler: scheduler,
        audio: audio,
        hasDemo: false,
        onStartDemo: (_) {},
        onCancelDemo: () => cancels++,
        onStartTrial: () => trials++,
      );
      addTearDown(noDemo.dispose);
      noDemo.start();
      await flush();
      scheduler.advance(const Duration(seconds: 3));
      expect(noDemo.phase, GamePhase.trial);
      expect(trials, 1);
      expect(cancels, 0);

      final scheduler2 = ManualGameScheduler();
      final audio2 = FakeGameAudio()..autoCompleteVoice = true;
      final withDemo = _controller(
        scheduler: scheduler2,
        audio: audio2,
        onStartDemo: (done) => demoDone = done,
        onCancelDemo: () => cancels++,
      );
      addTearDown(withDemo.dispose);
      withDemo.start();
      await flush();
      scheduler2.advance(const Duration(seconds: 3));
      expect(withDemo.phase, GamePhase.demo);
      demoDone();
      expect(withDemo.phase, GamePhase.trial);
      expect(cancels, 1);
    });

    test('Bye 语音可覆盖（g4）且 skipReward 直接进 Bye', () async {
      final scheduler = ManualGameScheduler();
      final audio = FakeGameAudio();
      final lc = _controller(
        scheduler: scheduler,
        audio: audio,
        hasDemo: false,
        skipReward: true,
        byeVoice: 'voice_g4_end_01.wav',
        onStartDemo: (_) {},
      );
      addTearDown(lc.dispose);
      lc.start();
      scheduler.advance(const Duration(seconds: 1));
      audio.completeNextVoice();
      await flush();
      expect(lc.phase, GamePhase.trial);

      lc.roundFinished();
      expect(lc.phase, GamePhase.bye);
      expect(audio.rewardLog, isEmpty);
      expect(audio.voiceLog.last, 'voice_g4_end_01.wav');
    });

    test('Trial 阶段外 roundFinished 不生效', () async {
      final scheduler = ManualGameScheduler();
      final audio = FakeGameAudio();
      final lc = _controller(
        scheduler: scheduler,
        audio: audio,
        onStartDemo: (_) {},
      );
      addTearDown(lc.dispose);
      lc.roundFinished();
      expect(lc.phase, GamePhase.welcome);
    });
  }
  ```

- [ ] **步骤 8：运行测试**

  运行：
  ```powershell
  $env:Path = "E:\flutter\bin;$env:Path"; flutter test test/games/game_lifecycle_test.dart
  ```
  预期：5 个用例全部 PASS。

- [ ] **步骤 9：Commit**

  ```powershell
  git add lib/features/games/core/lifecycle/game_lifecycle.dart lib/features/games/core/stage lib/features/games/core/widgets/game_pressable.dart lib/features/games/core/widgets/game_skip_button.dart lib/features/games/core/widgets/game_praise_button.dart lib/features/games/core/widgets/game_celebration.dart test/games/game_lifecycle_test.dart
  git commit -m "feat(games): 五阶段生命周期与舞台通用组件" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
  ```

---

### 任务 7：最小家长锁、Home、入口与路由

**文件：**
- 创建：`lib/features/games/home/parent_lock.dart`
- 创建：`lib/features/games/home/games_home_screen.dart`
- 修改：`lib/features/today/today_screen.dart`
- 修改：`lib/app/router.dart`（本任务先加 `/games`）
- 修改：`lib/main.dart`
- 测试：`test/games/parent_lock_test.dart`、`parent_lock_sheet_test.dart`、`games_home_test.dart`

- [ ] **步骤 1：创建 `parent_lock.dart`**

  ```dart
  import 'dart:async';
  import 'dart:math' as math;

  import 'package:material_ui/material_ui.dart';
  import 'package:flutter_riverpod/flutter_riverpod.dart';

  import '../core/games_providers.dart';
  import '../core/lifecycle/game_scheduler.dart';

  /// 长按 3 秒热区：按下启动环形进度，松手/取消中断并归零，满时长触发一次。
  class ParentGateHotspot extends ConsumerStatefulWidget {
    const ParentGateHotspot({
      super.key,
      required this.onUnlocked,
      this.rect = const Rect.fromLTWH(1680, 0, 240, 240),
      this.ringRadius = 110,
      this.holdDuration = const Duration(milliseconds: 3000),
    });

    final VoidCallback onUnlocked;
    final Rect rect;
    final double ringRadius;
    final Duration holdDuration;

    @override
    ConsumerState<ParentGateHotspot> createState() =>
        _ParentGateHotspotState();
  }

  class _ParentGateHotspotState extends ConsumerState<ParentGateHotspot> {
    int? _pointerId;
    DateTime? _startedAt;
    double _progress = 0;
    GameTimer? _tick;
    bool _fired = false;

    void _onDown(PointerDownEvent event) {
      if (_pointerId != null) return;
      _pointerId = event.pointer;
      _fired = false;
      _startedAt = ref.read(gameSchedulerProvider).now();
      if (_progress != 0) setState(() => _progress = 0);
      _scheduleTick();
    }

    void _onUp(int pointer) {
      if (_pointerId != pointer) return;
      _cancelPress();
    }

    void _cancelPress() {
      _tick?.cancel();
      _tick = null;
      _pointerId = null;
      _startedAt = null;
      _fired = false;
      if (mounted && _progress != 0) setState(() => _progress = 0);
    }

    void _scheduleTick() {
      _tick?.cancel();
      final scheduler = ref.read(gameSchedulerProvider);
      _tick = scheduler.schedule(const Duration(milliseconds: 50), () {
        if (!mounted || _pointerId == null || _startedAt == null) return;
        final elapsed =
            ref.read(gameSchedulerProvider).now().difference(_startedAt!);
        final totalMs = widget.holdDuration.inMilliseconds;
        final progress = totalMs <= 0
            ? 1.0
            : (elapsed.inMilliseconds / totalMs).clamp(0.0, 1.0).toDouble();
        if (progress >= 1.0) {
          final shouldFire = !_fired;
          _fired = true;
          _tick?.cancel();
          _tick = null;
          _pointerId = null;
          _startedAt = null;
          if (mounted) setState(() => _progress = 0);
          if (shouldFire) widget.onUnlocked();
          return;
        }
        setState(() => _progress = progress);
        _scheduleTick();
      });
    }

    @override
    void dispose() {
      _tick?.cancel();
      super.dispose();
    }

    @override
    Widget build(BuildContext context) {
      return Positioned.fromRect(
        rect: widget.rect,
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _onDown,
          onPointerUp: (e) => _onUp(e.pointer),
          onPointerCancel: (e) => _onUp(e.pointer),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (_progress > 0)
                CustomPaint(
                  key: const ValueKey('parent-gate-ring'),
                  painter: _RingPainter(_progress, widget.ringRadius),
                ),
            ],
          ),
        ),
      );
    }
  }

  class _RingPainter extends CustomPainter {
    _RingPainter(this.progress, this.radius);

    final double progress;
    final double radius;

    @override
    void paint(Canvas canvas, Size size) {
      final center = Offset(size.width / 2, size.height / 2);
      final track = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 16
        ..color = Colors.white24;
      final arc = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 16
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFFFFC107);
      canvas.drawCircle(center, radius, track);
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        2 * math.pi * progress,
        false,
        arc,
      );
    }

    @override
    bool shouldRepaint(covariant _RingPainter oldDelegate) =>
        oldDelegate.progress != progress || oldDelegate.radius != radius;
  }

  /// 最小家长面板：仅两个按钮。
  class ParentPanel extends StatelessWidget {
    const ParentPanel({
      super.key,
      required this.onExitHome,
      required this.onClose,
    });

    final VoidCallback onExitHome;
    final VoidCallback onClose;

    @override
    Widget build(BuildContext context) {
      return ColoredBox(
        color: const Color(0xE6101418),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                '家长操作',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 56,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 64),
              _AdultButton(
                key: const ValueKey('parent-exit-home'),
                label: '退出回 ai4asd 训练首页',
                onTap: onExitHome,
              ),
              const SizedBox(height: 32),
              _AdultButton(
                key: const ValueKey('parent-close'),
                label: '关闭',
                onTap: onClose,
              ),
            ],
          ),
        ),
      );
    }
  }

  class _AdultButton extends StatelessWidget {
    const _AdultButton({super.key, required this.label, required this.onTap});

    final String label;
    final VoidCallback onTap;

    @override
    Widget build(BuildContext context) {
      return GestureDetector(
        onTap: onTap,
        child: Container(
          width: 720,
          height: 140,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: const Color(0xFF263238),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: Colors.white38, width: 4),
          ),
          child: Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 48,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      );
    }
  }

  /// 宿主：包裹页面内容 + 右上角热区 + 面板；打开面板时暂停调度器/音频/动画。
  class ParentLockHost extends ConsumerStatefulWidget {
    const ParentLockHost({
      super.key,
      required this.child,
      required this.onExitHome,
      this.onPanelChanged,
    });

    final Widget child;
    final VoidCallback onExitHome;
    final ValueChanged<bool>? onPanelChanged;

    @override
    ConsumerState<ParentLockHost> createState() => _ParentLockHostState();
  }

  class _ParentLockHostState extends ConsumerState<ParentLockHost> {
    bool _open = false;

    void _openPanel() {
      if (_open || !mounted) return;
      setState(() => _open = true);
      ref.read(gameSchedulerProvider).pause();
      unawaited(ref.read(gameAudioProvider).pauseAll());
      widget.onPanelChanged?.call(true);
    }

    void _closePanel() {
      if (!_open || !mounted) return;
      setState(() => _open = false);
      ref.read(gameSchedulerProvider).resume();
      unawaited(ref.read(gameAudioProvider).resumeAll());
      widget.onPanelChanged?.call(false);
    }

    void _exitHome() {
      final scheduler = ref.read(gameSchedulerProvider);
      final audio = ref.read(gameAudioProvider);
      scheduler.resume();
      audio.stopAll();
      widget.onPanelChanged?.call(false);
      widget.onExitHome();
    }

    @override
    Widget build(BuildContext context) {
      return Stack(
        children: [
          Positioned.fill(
            child: TickerMode(
              enabled: !_open,
              child: IgnorePointer(ignoring: _open, child: widget.child),
            ),
          ),
          if (!_open)
            ParentGateHotspot(
              key: const ValueKey('parent-gate-hotspot'),
              onUnlocked: _openPanel,
            ),
          if (_open)
            Positioned.fill(
              child: ParentPanel(
                onExitHome: _exitHome,
                onClose: _closePanel,
              ),
            ),
        ],
      );
    }
  }
  ```

- [ ] **步骤 2：创建 `games_home_screen.dart`**

  ```dart
  import 'dart:async';

  import 'package:material_ui/material_ui.dart';
  import 'package:flutter_riverpod/flutter_riverpod.dart';
  import 'package:go_router/go_router.dart';

  import '../../../core/audio/audio_assets.dart';
  import '../core/assets/game_asset_image.dart';
  import '../core/assets/huihui_player.dart';
  import '../core/stage/game_stage.dart';
  import '../core/widgets/game_pressable.dart';
  import 'parent_lock.dart';

  /// 游戏模块 Home：暖色背景 + 灰灰待机 + 五个固定入口 + 家长锁热区。
  class GamesHomeScreen extends ConsumerStatefulWidget {
    const GamesHomeScreen({super.key});

    @override
    ConsumerState<GamesHomeScreen> createState() => _GamesHomeScreenState();
  }

  class _GamesHomeScreenState extends ConsumerState<GamesHomeScreen> {
    @override
    void initState() {
      super.initState();
      final trainingAudio = ref.read(audioServiceProvider);
      unawaited(trainingAudio.stopBgm());
      unawaited(trainingAudio.stopQuestion());
    }

    @override
    Widget build(BuildContext context) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (_, __) {},
        child: Scaffold(
          backgroundColor: Colors.black,
          body: GameStage(
            child: ParentLockHost(
              onExitHome: () {
                if (mounted) context.go('/');
              },
              child: Stack(
                children: [
                  const Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xFFFFF3E0), Color(0xFFFFE0B2)],
                        ),
                      ),
                    ),
                  ),
                  const Positioned(
                    left: 750,
                    top: 40,
                    child: HuihuiPlayer(
                      key: ValueKey('home-huihui'),
                      animId: 'idle',
                      size: 420,
                    ),
                  ),
                  for (var i = 0; i < 5; i++)
                    Positioned(
                      left: 40 + i * 380,
                      top: 560,
                      width: 320,
                      height: 320,
                      child: _GameEntry(
                        key: ValueKey('game-entry-g${i + 1}'),
                        gameId: 'g${i + 1}',
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }
  }

  class _GameEntry extends StatelessWidget {
    const _GameEntry({super.key, required this.gameId});

    final String gameId;

    @override
    Widget build(BuildContext context) {
      return GamePressable(
        onTap: () => context.push('/games/$gameId'),
        child: GameAssetImage(
          ref: 'ui_home_icon_$gameId@2x.png',
          width: 320,
          height: 320,
        ),
      );
    }
  }
  ```

- [ ] **步骤 3：今日计划 AppBar 增加「游戏」入口**

  在 `lib/features/today/today_screen.dart` 的 `actions:` 列表最前面插入：

  ```dart
              IconButton(
                key: const ValueKey('today-games-entry'),
                tooltip: '游戏',
                icon: const Icon(Icons.sports_esports),
                onPressed: () => context.push('/games'),
              ),
  ```

- [ ] **步骤 4：`router.dart` 增加 `/games` 路由**

  import 区增加：

  ```dart
  import '../features/games/home/games_home_screen.dart';
  ```

  routes 列表首页路由之后增加：

  ```dart
      GoRoute(path: '/games', builder: (ctx, state) => const GamesHomeScreen()),
  ```

  注意：**不要**用 `_ParentGated` 包裹。

- [ ] **步骤 5：`main.dart` override 游戏数据根目录**

  增加 import：

  ```dart
  import 'features/games/core/games_providers.dart';
  ```

  `ProviderScope(overrides: [...])` 中追加：

  ```dart
        gameDocumentsDirProvider.overrideWithValue(
          Directory('${documents.path}${Platform.pathSeparator}games'),
        ),
  ```

- [ ] **步骤 6：编写家长锁与 Home 测试**

  创建 `test/games/parent_lock_test.dart`：

  ```dart
  import 'package:flutter_riverpod/flutter_riverpod.dart';
  import 'package:flutter_test/flutter_test.dart';
  import 'package:material_ui/material_ui.dart';

  import 'package:ai4asd/features/games/core/games_providers.dart';
  import 'package:ai4asd/features/games/home/parent_lock.dart';

  import '../support/game_test_support.dart';

  Future<void> _pumpHotspot(
    WidgetTester tester,
    ManualGameScheduler scheduler,
    VoidCallback onUnlocked,
  ) async {
    tester.view.physicalSize = const Size(1920, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(ProviderScope(
      overrides: [gameSchedulerProvider.overrideWithValue(scheduler)],
      child: MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              ParentGateHotspot(
                key: const ValueKey('hotspot'),
                onUnlocked: onUnlocked,
              ),
            ],
          ),
        ),
      ),
    ));
    await tester.pump();
  }

  void main() {
    testWidgets('长按不足 3000ms 不解锁，满 3000ms 触发一次', (tester) async {
      final scheduler = ManualGameScheduler();
      var unlocked = 0;
      await _pumpHotspot(tester, scheduler, () => unlocked++);

      final gesture = await tester.startGesture(const Offset(1800, 120));
      await tester.pump();
      expect(find.byKey(const ValueKey('parent-gate-ring')), findsOneWidget);
      scheduler.advance(const Duration(milliseconds: 2999));
      await tester.pump();
      expect(unlocked, 0);
      await gesture.up();
      await tester.pump();
      expect(find.byKey(const ValueKey('parent-gate-ring')), findsNothing);
      expect(unlocked, 0);

      final second = await tester.startGesture(const Offset(1800, 120));
      await tester.pump();
      scheduler.advance(const Duration(milliseconds: 3000));
      await tester.pump();
      expect(unlocked, 1);
      scheduler.advance(const Duration(seconds: 5));
      await tester.pump();
      expect(unlocked, 1);
      await second.up();
      await tester.pump();
    });

    testWidgets('松手后进度重置，重新计时满 3000ms 才解锁', (tester) async {
      final scheduler = ManualGameScheduler();
      var unlocked = 0;
      await _pumpHotspot(tester, scheduler, () => unlocked++);

      final first = await tester.startGesture(const Offset(1800, 120));
      await tester.pump();
      scheduler.advance(const Duration(milliseconds: 1500));
      await tester.pump();
      await first.up();
      await tester.pump();

      final second = await tester.startGesture(const Offset(1800, 120));
      await tester.pump();
      scheduler.advance(const Duration(milliseconds: 1500));
      await tester.pump();
      expect(unlocked, 0);
      scheduler.advance(const Duration(milliseconds: 1499));
      await tester.pump();
      expect(unlocked, 0);
      scheduler.advance(const Duration(milliseconds: 1));
      await tester.pump();
      expect(unlocked, 1);
      await second.up();
      await tester.pump();
    });
  }
  ```

  创建 `test/games/parent_lock_sheet_test.dart`：

  ```dart
  import 'dart:io';

  import 'package:flutter_riverpod/flutter_riverpod.dart';
  import 'package:flutter_test/flutter_test.dart';
  import 'package:go_router/go_router.dart';
  import 'package:material_ui/material_ui.dart';

  import 'package:ai4asd/core/audio/audio_assets.dart';
  import 'package:ai4asd/features/games/core/games_providers.dart';
  import 'package:ai4asd/features/games/home/games_home_screen.dart';

  import '../support/fake_audio.dart';
  import '../support/game_test_support.dart';

  void main() {
    testWidgets('Home 家长锁：长按 3 秒出两按钮面板；关闭恢复；退出回首页并停音频',
        (tester) async {
      final dir = Directory.systemTemp.createTempSync('ai4asd_home_lock_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final scheduler = ManualGameScheduler();
      final gameAudio = FakeGameAudio();
      final trainingAudio = FakeAudio();
      late GoRouter router;
      router = GoRouter(
        initialLocation: '/games',
        routes: [
          GoRoute(
            path: '/',
            builder: (_, __) => const Scaffold(body: Text('training-home')),
          ),
          GoRoute(path: '/games', builder: (_, __) => const GamesHomeScreen()),
        ],
      );
      await tester.pumpWidget(ProviderScope(
        overrides: [
          gameDocumentsDirProvider.overrideWithValue(dir),
          gameSchedulerProvider.overrideWithValue(scheduler),
          gameAudioProvider.overrideWithValue(gameAudio),
          audioServiceProvider.overrideWithValue(trainingAudio),
        ],
        child: MaterialApp.router(routerConfig: router),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(trainingAudio.stopQuestionCalls, 1);

      final hotspot = find.byKey(const ValueKey('parent-gate-hotspot'));
      final center = tester.getCenter(hotspot);
      final gesture = await tester.startGesture(center);
      await tester.pump();
      scheduler.advance(const Duration(milliseconds: 3000));
      await tester.pump();
      await gesture.up();
      await tester.pump();

      expect(find.text('家长操作'), findsOneWidget);
      expect(find.text('退出回 ai4asd 训练首页'), findsOneWidget);
      expect(find.text('关闭'), findsOneWidget);
      expect(find.byKey(const ValueKey('parent-exit-home')), findsOneWidget);
      expect(find.byKey(const ValueKey('parent-close')), findsOneWidget);
      expect(gameAudio.pauseAllCalls, 1);

      await tester.tap(find.byKey(const ValueKey('parent-close')));
      await tester.pump();
      expect(find.text('家长操作'), findsNothing);
      expect(gameAudio.resumeAllCalls, 1);

      final second = await tester.startGesture(center);
      await tester.pump();
      scheduler.advance(const Duration(milliseconds: 3000));
      await tester.pump();
      await second.up();
      await tester.pump();
      expect(find.text('家长操作'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('parent-exit-home')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('training-home'), findsOneWidget);
      expect(router.routerDelegate.currentConfiguration.uri.path, '/');
      expect(gameAudio.stopAllCalls, greaterThanOrEqualTo(1));
      await tester.pumpWidget(const SizedBox());
    });
  }
  ```

  创建 `test/games/games_home_test.dart`：

  ```dart
  import 'dart:io';

  import 'package:flutter_riverpod/flutter_riverpod.dart';
  import 'package:flutter_test/flutter_test.dart';
  import 'package:go_router/go_router.dart';
  import 'package:material_ui/material_ui.dart';
  import 'package:shared_preferences/shared_preferences.dart';

  import 'package:ai4asd/core/audio/audio_assets.dart';
  import 'package:ai4asd/core/audio/silent_audio_service.dart';
  import 'package:ai4asd/core/clock.dart';
  import 'package:ai4asd/core/eval/eval_store.dart';
  import 'package:ai4asd/core/record/record_store.dart';
  import 'package:ai4asd/core/storage/prefs_service.dart';
  import 'package:ai4asd/content/word_bank_repository.dart';
  import 'package:ai4asd/features/games/core/games_providers.dart';
  import 'package:ai4asd/features/games/home/games_home_screen.dart';
  import 'package:ai4asd/features/today/today_screen.dart';

  import '../support/game_test_support.dart';
  import '../support/test_data.dart';

  void main() {
    testWidgets('今日计划 AppBar 游戏图标进入 /games', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = PrefsService(await SharedPreferences.getInstance());
      final router = GoRouter(
        initialLocation: '/',
        routes: [
          GoRoute(path: '/', builder: (_, __) => const TodayScreen()),
          GoRoute(
            path: '/games',
            builder: (_, __) => const Scaffold(body: Text('games-stub')),
          ),
        ],
      );
      await tester.pumpWidget(ProviderScope(
        overrides: [
          sharedPrefsProvider.overrideWithValue(prefs),
          evalStoreProvider.overrideWithValue(InMemoryEvalStore()),
          recordStoreProvider.overrideWithValue(InMemoryRecordStore()),
          wordBankRepositoryProvider
              .overrideWithValue(const FakeWordBankRepository()),
          nowProvider.overrideWithValue(() => DateTime(2026, 12, 12, 9)),
          audioServiceProvider.overrideWithValue(SilentAudioService()),
        ],
        child: MaterialApp.router(routerConfig: router),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('开始今天的训练'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('today-games-entry')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('today-games-entry')));
      await tester.pumpAndSettle();
      expect(find.text('games-stub'), findsOneWidget);
    });

    testWidgets('Home 五入口固定渲染，点击进入对应游戏；系统返回被拦截',
        (tester) async {
      final dir = Directory.systemTemp.createTempSync('ai4asd_home_test_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final scheduler = ManualGameScheduler();
      final router = GoRouter(
        initialLocation: '/games',
        routes: [
          GoRoute(
            path: '/',
            builder: (_, __) => const Scaffold(body: Text('training-home')),
          ),
          GoRoute(path: '/games', builder: (_, __) => const GamesHomeScreen()),
          GoRoute(
            path: '/games/:gameId',
            builder: (_, state) => Scaffold(
              body: Text('stub-${state.pathParameters['gameId']}'),
            ),
          ),
        ],
      );
      await tester.pumpWidget(ProviderScope(
        overrides: [
          gameDocumentsDirProvider.overrideWithValue(dir),
          gameSchedulerProvider.overrideWithValue(scheduler),
          gameAudioProvider.overrideWithValue(FakeGameAudio()),
          audioServiceProvider.overrideWithValue(SilentAudioService()),
        ],
        child: MaterialApp.router(routerConfig: router),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      for (var i = 1; i <= 5; i++) {
        expect(find.byKey(ValueKey('game-entry-g$i')), findsOneWidget);
      }
      final centers = [
        for (var i = 1; i <= 5; i++)
          tester.getCenter(find.byKey(ValueKey('game-entry-g$i'))).dx,
      ];
      expect(centers, orderedEquals([...centers]..sort()));

      await tester.tap(find.byKey(const ValueKey('game-entry-g2')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('stub-g2'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('/games 页面系统返回键被 PopScope 拦截', (tester) async {
      final dir = Directory.systemTemp.createTempSync('ai4asd_home_back_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final scheduler = ManualGameScheduler();
      final router = GoRouter(
        initialLocation: '/games',
        routes: [
          GoRoute(
            path: '/',
            builder: (_, __) => const Scaffold(body: Text('training-home')),
          ),
          GoRoute(path: '/games', builder: (_, __) => const GamesHomeScreen()),
        ],
      );
      await tester.pumpWidget(ProviderScope(
        overrides: [
          gameDocumentsDirProvider.overrideWithValue(dir),
          gameSchedulerProvider.overrideWithValue(scheduler),
          gameAudioProvider.overrideWithValue(FakeGameAudio()),
          audioServiceProvider.overrideWithValue(SilentAudioService()),
        ],
        child: MaterialApp.router(routerConfig: router),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(router.routerDelegate.currentConfiguration.uri.path, '/games');
      expect(find.byKey(const ValueKey('game-entry-g1')), findsOneWidget);
      expect(find.text('training-home'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });
  }
  ```

- [ ] **步骤 7：运行测试与受影响的既有测试**

  运行：
  ```powershell
  $env:Path = "E:\flutter\bin;$env:Path"; flutter test test/games/parent_lock_test.dart test/games/parent_lock_sheet_test.dart test/games/games_home_test.dart test/today_screen_test.dart test/today_flow_test.dart
  ```
  预期：全绿。`games_home_test.dart` 的系统返回用例若因 GoRouter 在测试中对 `handlePopRoute` 的行为与真机不同而未走入 `PopScope`，以 `find.byType(PopScope)` 的 `canPop` 属性断言替代路由路径断言（只改测试，不改生产代码）；同时保留 Home 页面仍在 `/games` 的断言。

- [ ] **步骤 8：Commit**

  ```powershell
  git add lib/features/games/home lib/features/today/today_screen.dart lib/app/router.dart lib/main.dart test/games/parent_lock_test.dart test/games/parent_lock_sheet_test.dart test/games/games_home_test.dart
  git commit -m "feat(games): 家长锁、游戏 Home 与今日计划入口" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
  ```

---

### 任务 8：g1 我想要

**文件：**
- 创建：`lib/features/games/g1/g1_controller.dart`
- 创建：`lib/features/games/g1/g1_screen.dart`
- 测试：`test/games/g1_controller_test.dart`、`g1_screen_test.dart`

- [ ] **步骤 1：创建 `g1_controller.dart`**

  ```dart
  import 'dart:async';
  import 'dart:math';

  import 'package:material_ui/material_ui.dart';

  import '../core/audio/game_audio.dart';
  import '../core/config/g1_config.dart';
  import '../core/config/game_settings.dart';
  import '../core/data/game_data_store.dart';
  import '../core/data/game_event.dart';
  import '../core/data/game_progress.dart';
  import '../core/data/game_progress_store.dart';
  import '../core/lifecycle/game_scheduler.dart';

  enum G1State { idle, s1, s2, s2w, s3, s4, s5, s6 }

  class G1Option {
    const G1Option({required this.item, required this.isNo});

    final G1Item item;
    final bool isNo;
  }

  /// g1 我想要：S1 出题 → S2 等待选择 →（L4 S2W 沙漏）→ S3 示范 → S4 发声等待
  /// → S5 兑现提示 → S6 10 秒奖励。
  class G1Controller extends ChangeNotifier {
    G1Controller({
      required this.config,
      required this.level,
      required this.initialProgress,
      required this.scheduler,
      required this.audio,
      required this.dataStore,
      required this.progressStore,
      required this.settings,
      required this.onRoundFinished,
      Random? random,
    }) : random = random ?? Random();

    final G1Config config;
    final G1Level level;
    final GameProgress initialProgress;
    final GameScheduler scheduler;
    final GameAudio audio;
    final GameDataStore dataStore;
    final GameProgressStore progressStore;
    final GameSettings settings;
    final VoidCallback onRoundFinished;
    final Random random;

    G1State _state = G1State.idle;
    int _trial = 1;
    List<G1Option> _options = const [];
    G1Item? _selected;
    G1Giver? _giver;
    bool _vocal = false;
    double _highlightFraction = 0;
    int _durationMs = 0;
    bool _disposed = false;
    int _generation = 0;
    DateTime? _trialStartAt;
    GameTimer? _timer;
    GameTimer? _highlightTimer;
    final List<GameEvent> _roundEvents = [];
    final List<GameTimer> _demoTimers = [];
    bool _demoActive = false;
    String? _demoItemId;
    String? _demoLabel;

    G1State get state => _state;
    int get trial => _trial;
    List<G1Option> get options => _options;
    G1Item? get selectedItem => _selected;
    G1Giver? get giver => _giver;
    bool get vocal => _vocal;
    double get highlightFraction => _highlightFraction;
    int get durationMs => _durationMs;
    bool get demoActive => _demoActive;
    String? get demoItemId => _demoItemId;
    String? get demoLabel => _demoLabel;

    void startTrial() {
      _trial = 1;
      _roundEvents.clear();
      _beginTrial();
    }

    void _beginTrial({bool keepStart = false}) {
      _generation++;
      final generation = _generation;
      _selected = null;
      _vocal = false;
      _highlightFraction = 0;
      _durationMs = 0;
      _giver = config.givers[(_trial - 1) % config.givers.length];
      _options = _buildOptions();
      if (!keepStart) _trialStartAt = scheduler.now();
      _state = G1State.s1;
      notifyListeners();
      unawaited(
        audio.playVoice(config.askVoice, queue: false, interrupt: true).then((_) {
          if (_disposed || generation != _generation || _state != G1State.s1) {
            return;
          }
          _state = G1State.s2;
          notifyListeners();
        }),
      );
    }

    List<G1Option> _buildOptions() {
      final pool = [...config.items]..shuffle(random);
      final rawCount =
          level.special == 'no_option' ? level.choices - 1 : level.choices;
      final take = rawCount.clamp(1, pool.length).toInt();
      final options = pool
          .take(take)
          .map((item) => G1Option(item: item, isNo: false))
          .toList();
      if (level.special == 'no_option') {
        options.add(G1Option(item: config.noCard, isNo: true));
      }
      options.shuffle(random);
      return options;
    }

    void tapOption(G1Option option) {
      if (_state != G1State.s2) return;
      if (option.isNo) {
        _generation++;
        final generation = _generation;
        _state = G1State.s1;
        notifyListeners();
        unawaited(
          audio.playVoice(config.noVoice, queue: false, interrupt: true).then((_) {
            if (_disposed ||
                generation != _generation ||
                _state != G1State.s1) {
              return;
            }
            _beginTrial(keepStart: true);
          }),
        );
        return;
      }
      _selected = option.item;
      _durationMs =
          scheduler.now().difference(_trialStartAt!).inMilliseconds;
      if (_durationMs < 0) _durationMs = 0;
      if (level.special == 'wait_card') {
        _enterS2W();
      } else {
        _enterS3();
      }
    }

    void _enterS2W() {
      _generation++;
      final generation = _generation;
      _state = G1State.s2w;
      notifyListeners();
      unawaited(audio.playVoice(config.waitVoice, queue: false, interrupt: true));
      if (level.wait <= 0) {
        _enterS3();
        return;
      }
      _timer?.cancel();
      _timer = scheduler.schedule(Duration(seconds: level.wait), () {
        if (_disposed || generation != _generation || _state != G1State.s2w) {
          return;
        }
        _enterS3();
      });
    }

    void _enterS3() {
      _generation++;
      final generation = _generation;
      final selected = _selected;
      if (selected == null) return;
      _state = G1State.s3;
      _highlightFraction = 0;
      notifyListeners();
      _startHighlight();
      unawaited(
        audio.playVoice(selected.voice, queue: false, interrupt: true).then((_) {
          if (_disposed || generation != _generation || _state != G1State.s3) {
            return;
          }
          _stopHighlight();
          _enterS4();
        }),
      );
    }

    void _startHighlight() {
      _highlightTimer?.cancel();
      final started = scheduler.now();
      final rawTotal =
          (audio.lastVoiceDuration ?? const Duration(seconds: 2)).inMilliseconds;
      final total = rawTotal <= 0 ? 2000 : rawTotal;
      void tick() {
        if (_disposed || _state != G1State.s3) return;
        final elapsed = scheduler.now().difference(started).inMilliseconds;
        final value = (elapsed / total).clamp(0.0, 1.0).toDouble();
        if ((value - _highlightFraction).abs() >= 0.01 || value >= 1.0) {
          _highlightFraction = value;
          notifyListeners();
        }
        if (value < 1.0) {
          _highlightTimer =
              scheduler.schedule(const Duration(milliseconds: 50), tick);
        }
      }

      _highlightTimer =
          scheduler.schedule(const Duration(milliseconds: 50), tick);
    }

    void _stopHighlight() {
      _highlightTimer?.cancel();
      _highlightTimer = null;
    }

    void _enterS4() {
      _generation++;
      final generation = _generation;
      _vocal = false;
      if (level.wait <= 0) {
        _enterS5();
        return;
      }
      _state = G1State.s4;
      notifyListeners();
      _timer?.cancel();
      _timer = scheduler.schedule(Duration(seconds: level.wait), () {
        if (_disposed || generation != _generation || _state != G1State.s4) {
          return;
        }
        _vocal = false;
        _enterS5();
      });
    }

    /// D1 发声确认按钮（仅 vocalConfirmButton=true 时有效）。
    void confirmVocal() {
      if (_state != G1State.s4 || !config.vocalConfirmButton) return;
      _timer?.cancel();
      _generation++;
      _vocal = true;
      unawaited(audio.playVoice(config.praiseVoice, queue: false, interrupt: true));
      _enterS5();
    }

    void _enterS5() {
      _generation++;
      _state = G1State.s5;
      notifyListeners();
      final giver = _giver;
      if (giver != null) {
        unawaited(audio.playVoice(giver.voice, queue: true));
      }
    }

    void continueFromS5() {
      if (_state != G1State.s5) return;
      final selected = _selected;
      final giver = _giver;
      if (selected == null || giver == null) return;
      _generation++;
      final event = GameEvent(
        ts: formatGameTimestamp(scheduler.now()),
        game: 'g1',
        level: level.id,
        trial: _trial,
        stimulus: selected.id,
        result: GameResult.independent,
        prompt: 0,
        vocal: _vocal,
        vocalNote: '',
        durationMs: _durationMs,
        giver: giver.name,
        note: '',
      );
      _roundEvents.add(event);
      unawaited(dataStore.appendEvent(event));
      _enterS6();
    }

    void _enterS6() {
      _generation++;
      final generation = _generation;
      _state = G1State.s6;
      notifyListeners();
      unawaited(audio.playReward(config.rewardSfx));
      _timer?.cancel();
      _timer = scheduler.schedule(const Duration(seconds: 10), () {
        if (_disposed || generation != _generation || _state != G1State.s6) {
          return;
        }
        if (_trial < config.trialsPerRound) {
          _trial++;
          _beginTrial();
        } else {
          _finishRound();
        }
      });
    }

    void _finishRound() {
      final updated = settleRoundProgress(
        levelIds: config.levelIds,
        current: GameProgress(
          levelId: level.id,
          streak: initialProgress.streak,
        ),
        roundCompleted: true,
        passType: level.pass.type,
        passCount: level.pass.count,
        roundEvents: _roundEvents,
        trialsPerRound: config.trialsPerRound,
      );
      unawaited(progressStore.save('g1', updated));
      onRoundFinished();
    }

    /// 点灰灰重听当前题语音（不改变事件/状态）。
    void replayPrompt() {
      if (_state != G1State.s2 && _state != G1State.s2w) return;
      unawaited(audio.playVoice(config.askVoice, queue: false, interrupt: true));
    }

    void startDemo(VoidCallback onDone) {
      cancelDemo();
      _demoActive = true;
      final item = config.items.isEmpty
          ? null
          : config.items[random.nextInt(config.items.length)];
      _demoItemId = item?.id;
      _demoLabel = null;
      notifyListeners();
      if (item == null) {
        _demoTimers.add(scheduler.schedule(const Duration(seconds: 2), () {
          if (!_demoActive) return;
          cancelDemo();
          onDone();
        }));
        return;
      }
      if (settings.demoVoiceEnabled) {
        unawaited(
            audio.playVoice(config.askVoice, queue: false, interrupt: true));
      }
      _demoTimers.add(scheduler.schedule(const Duration(milliseconds: 800), () {
        if (!_demoActive) return;
        if (settings.demoVoiceEnabled) {
          unawaited(audio.playVoice(item.voice, queue: false, interrupt: true));
        }
        _demoLabel = '我想要${item.label}';
        notifyListeners();
      }));
      _demoTimers.add(
          scheduler.schedule(const Duration(milliseconds: 3600), () {
        if (!_demoActive) return;
        _demoLabel = null;
        notifyListeners();
      }));
      _demoTimers.add(scheduler.schedule(const Duration(seconds: 5), () {
        if (!_demoActive) return;
        cancelDemo();
        onDone();
      }));
    }

    void cancelDemo() {
      for (final timer in _demoTimers) {
        timer.cancel();
      }
      _demoTimers.clear();
      if (!_demoActive) return;
      _demoActive = false;
      _demoItemId = null;
      _demoLabel = null;
      audio.stopVoice();
      if (!_disposed) notifyListeners();
    }

    @override
    void dispose() {
      _disposed = true;
      _timer?.cancel();
      _highlightTimer?.cancel();
      for (final timer in _demoTimers) {
        timer.cancel();
      }
      _demoTimers.clear();
      super.dispose();
    }
  }
  ```

- [ ] **步骤 2：创建 `g1_screen.dart`**

  ```dart
  import 'dart:math';

  import 'package:material_ui/material_ui.dart';

  import '../core/assets/game_asset_image.dart';
  import '../core/assets/huihui_player.dart';
  import '../core/audio/game_audio.dart';
  import '../core/config/g1_config.dart';
  import '../core/config/game_settings.dart';
  import '../core/data/game_data_store.dart';
  import '../core/data/game_progress.dart';
  import '../core/data/game_progress_store.dart';
  import '../core/lifecycle/game_lifecycle.dart';
  import '../core/lifecycle/game_scheduler.dart';
  import '../core/widgets/game_celebration.dart';
  import '../core/widgets/game_praise_button.dart';
  import '../core/widgets/game_pressable.dart';
  import 'g1_controller.dart';

  class G1Runtime implements GameRuntime {
    G1Runtime({
      required G1Config config,
      required G1Level level,
      required GameProgress initialProgress,
      required GameScheduler scheduler,
      required GameAudio audio,
      required GameDataStore dataStore,
      required GameProgressStore progressStore,
      required GameSettings settings,
      required Random random,
      required VoidCallback onRoundFinished,
    }) : controller = G1Controller(
            config: config,
            level: level,
            initialProgress: initialProgress,
            scheduler: scheduler,
            audio: audio,
            dataStore: dataStore,
            progressStore: progressStore,
            settings: settings,
            random: random,
            onRoundFinished: onRoundFinished,
          );

    final G1Controller controller;

    @override
    Widget buildScene(BuildContext context, GamePhase phase) =>
        G1Screen(controller: controller, phase: phase);

    @override
    void startDemo(VoidCallback onDone) => controller.startDemo(onDone);

    @override
    void cancelDemo() => controller.cancelDemo();

    @override
    void startTrial() => controller.startTrial();

    @override
    void dispose() => controller.dispose();
  }

  class G1Screen extends StatelessWidget {
    const G1Screen({
      super.key,
      required this.controller,
      required this.phase,
    });

    final G1Controller controller;
    final GamePhase phase;

    @override
    Widget build(BuildContext context) {
      return AnimatedBuilder(
        animation: controller,
        builder: (context, _) => _build(context),
      );
    }

    Widget _build(BuildContext context) {
      final c = controller;
      final demo = phase == GamePhase.demo && c.demoActive;
      return Stack(
        children: [
          Positioned.fill(
            child: GameAssetImage(
              ref: c.config.bg,
              width: 1920,
              height: 1200,
              fit: BoxFit.cover,
            ),
          ),
          Positioned(
            left: 760,
            top: 10,
            width: 400,
            height: 300,
            child: GestureDetector(
              key: const ValueKey('g1-huihui'),
              onTap: c.replayPrompt,
              child: HuihuiPlayer(
                animId: c.vocal || c.state == G1State.s6 ? 'happy' : 'idle',
                size: 300,
              ),
            ),
          ),
          if (demo) ..._demoSlides(c) else ..._optionCards(c),
          if (!demo && c.state == G1State.s2w) _hourglass(c),
          if (!demo && c.state == G1State.s3) _wantText(c),
          if (!demo && c.state == G1State.s4 && c.config.vocalConfirmButton)
            Positioned(
              right: 80,
              bottom: 80,
              child: GamePraiseButton(
                key: const ValueKey('g1-vocal-confirm'),
                label: '听到啦',
                onTap: c.confirmVocal,
              ),
            ),
          if (!demo && c.state == G1State.s5) _giverOverlay(c),
          if (!demo && c.state == G1State.s6) ..._rewardOverlay(),
        ],
      );
    }

    List<Widget> _optionCards(G1Controller c, {bool demo = false}) {
      final items = demo
          ? c.config.items.map((item) => G1Option(item: item, isNo: false)).toList()
          : c.options;
      final visible = demo ||
          c.state == G1State.s1 ||
          c.state == G1State.s2 ||
          c.state == G1State.s2w ||
          c.state == G1State.s3;
      if (!visible || items.isEmpty) return const [];
      const cardSize = 560.0;
      final count = items.length;
      final gap = ((1920 - count * cardSize) / (count + 1)).clamp(20.0, 150.0);
      final total = count * cardSize + (count - 1) * gap;
      final left = (1920 - total) / 2;
      return [
        for (var i = 0; i < count; i++)
          Positioned(
            left: left + i * (cardSize + gap),
            top: 360,
            width: cardSize,
            height: cardSize,
            child: _OptionCard(
              key: ValueKey('g1-option-${items[i].item.id}'),
              option: items[i],
              selected: !demo && c.selectedItem?.id == items[i].item.id,
              pulse: demo && c.demoItemId == items[i].item.id,
              onTap: !demo && c.state == G1State.s2
                  ? () => c.tapOption(items[i])
                  : null,
            ),
          ),
      ];
    }

    List<Widget> _demoSlides(G1Controller c) {
      return [
        ..._optionCards(c, demo: true),
        if (c.demoLabel != null)
          Positioned(
            left: 360,
            top: 940,
            width: 1200,
            height: 140,
            child: Center(
              child: Text(
                c.demoLabel!,
                key: const ValueKey('g1-demo-label'),
                style: const TextStyle(
                  fontSize: 72,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF5D4037),
                ),
              ),
            ),
          ),
      ];
    }

    Widget _hourglass(G1Controller c) {
      return Positioned(
        left: 810,
        top: 340,
        child: _Hourglass(ref: c.level.hourglass),
      );
    }

    Widget _wantText(G1Controller c) {
      final selected = c.selectedItem;
      if (selected == null) return const SizedBox.shrink();
      final text = '我想要${selected.label}';
      final highlighted = (c.highlightFraction * text.length).ceil();
      return Positioned(
        left: 360,
        top: 960,
        width: 1200,
        height: 140,
        child: Center(
          child: Text.rich(
            TextSpan(
              children: [
                for (var i = 0; i < text.length; i++)
                  TextSpan(
                    text: text[i],
                    style: TextStyle(
                      fontSize: 72,
                      fontWeight: FontWeight.bold,
                      color: i < highlighted
                          ? const Color(0xFFFF6F00)
                          : const Color(0xFF5D4037),
                    ),
                  ),
              ],
            ),
            key: const ValueKey('g1-want-text'),
          ),
        ),
      );
    }

    Widget _giverOverlay(G1Controller c) {
      final giver = c.giver;
      final selected = c.selectedItem;
      if (giver == null) return const SizedBox.shrink();
      return Positioned.fill(
        child: ColoredBox(
          color: const Color(0xCCFFFFFF),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                GameAssetImage(ref: giver.photo, width: 420, height: 420),
                const SizedBox(height: 12),
                Text(
                  '拿给${giver.name}吧',
                  key: const ValueKey('g1-give-text'),
                  style: const TextStyle(
                    fontSize: 64,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF5D4037),
                  ),
                ),
                if (selected != null)
                  Text(
                    '我想要${selected.label}',
                    style: const TextStyle(
                      fontSize: 36,
                      color: Color(0xFF8D6E63),
                    ),
                  ),
                const SizedBox(height: 24),
                GamePraiseButton(
                  key: const ValueKey('g1-continue'),
                  label: '继续',
                  onTap: c.continueFromS5,
                ),
              ],
            ),
          ),
        ),
      );
    }

    List<Widget> _rewardOverlay() => const [
          Positioned.fill(child: GameCelebration()),
          Positioned(
            left: 760,
            top: 200,
            child: HuihuiPlayer(animId: 'dance', size: 400),
          ),
        ];
  }

  class _OptionCard extends StatelessWidget {
    const _OptionCard({
      super.key,
      required this.option,
      required this.selected,
      required this.pulse,
      required this.onTap,
    });

    final G1Option option;
    final bool selected;
    final bool pulse;
    final VoidCallback? onTap;

    @override
    Widget build(BuildContext context) {
      return AnimatedScale(
        scale: selected || pulse ? 1.2 : 1.0,
        duration: const Duration(milliseconds: 200),
        child: GamePressable(
          onTap: onTap,
          child: Stack(
            alignment: Alignment.center,
            children: [
              GameAssetImage(
                ref: 'ui_card_frame@2x.png',
                width: 560,
                height: 560,
              ),
              GameAssetImage(
                ref: option.item.photo,
                width: 420,
                height: 420,
              ),
            ],
          ),
        ),
      );
    }
  }

  class _Hourglass extends StatefulWidget {
    const _Hourglass({required this.ref});

    final String ref;

    @override
    State<_Hourglass> createState() => _HourglassState();
  }

  class _HourglassState extends State<_Hourglass> {
    int _nudges = 0;

    @override
    Widget build(BuildContext context) {
      return GestureDetector(
        key: const ValueKey('g1-hourglass'),
        onTap: () => setState(() => _nudges++),
        child: TweenAnimationBuilder<double>(
          key: ValueKey('hourglass-nudge-$_nudges'),
          tween: Tween(begin: _nudges.isEven ? 0.0 : -0.08, end: 0.0),
          duration: const Duration(milliseconds: 200),
          builder: (_, value, child) =>
              Transform.rotate(angle: value, child: child),
          child: GameAssetImage(ref: widget.ref, width: 280, height: 420),
        ),
      );
    }
  }
  ```

- [ ] **步骤 3：编写 `g1_controller_test.dart`**

  ```dart
  import 'dart:convert';
  import 'dart:io';
  import 'dart:math';

  import 'package:flutter_test/flutter_test.dart';

  import 'package:ai4asd/features/games/core/config/g1_config.dart';
  import 'package:ai4asd/features/games/core/data/game_progress.dart';
  import 'package:ai4asd/features/games/g1/g1_controller.dart';

  import '../support/game_test_support.dart';

  Future<G1Controller> _make(
    GameTestEnv env, {
    String levelId = 'L1',
    String? overrideText,
    void Function()? onFinished,
  }) async {
    final config =
        await env.loadConfig('g1', overrideText: overrideText) as G1Config;
    final level = config.levelById(levelId);
    return G1Controller(
      config: config,
      level: level,
      initialProgress: GameProgress(levelId: level.id),
      scheduler: env.scheduler,
      audio: env.audio,
      dataStore: env.dataStore,
      progressStore: env.progressStore,
      settings: env.settings,
      random: Random(1),
      onRoundFinished: onFinished ?? () {},
    );
  }

  void main() {
    test('S1 播 askVoice，语音播完进入 S2', () async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      final c = await _make(env);
      addTearDown(c.dispose);
      c.startTrial();
      expect(c.state, G1State.s1);
      expect(env.audio.voiceLog, ['voice_g1_ask_01.wav']);
      env.audio.completeNextVoice();
      await flush();
      expect(c.state, G1State.s2);
      expect(c.options.length, 2);
      expect(c.options.every((o) => !o.isNo), isTrue);
    });

    test('S1–S6 全流程与事件 12 字段', () async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      env.audio.autoCompleteVoice = true;
      final c = await _make(env);
      addTearDown(c.dispose);
      c.startTrial();
      await flush();
      expect(c.state, G1State.s2);
      env.scheduler.advance(const Duration(seconds: 2));
      final option = c.options.firstWhere((o) => !o.isNo);
      c.tapOption(option);
      expect(c.durationMs, 2000);
      expect(c.state, G1State.s3);
      expect(env.audio.voiceLog.last, option.item.voice);
      await flush();
      expect(c.state, G1State.s5);
      expect(c.giver!.name, '妈妈');
      expect(env.audio.voiceLog.last, c.giver!.voice);
      c.continueFromS5();
      expect(c.state, G1State.s6);
      expect(env.audio.rewardLog, ['sfx_reward_jingle.wav']);
      final events = env.todayEvents;
      expect(events.length, 1);
      final event = events.single;
      expect(event.game, 'g1');
      expect(event.level, 'L1');
      expect(event.trial, 1);
      expect(event.stimulus, option.item.id);
      expect(event.result.name, 'independent');
      expect(event.prompt, 0);
      expect(event.vocal, isFalse);
      expect(event.vocalNote, '');
      expect(event.durationMs, 2000);
      expect(event.giver, '妈妈');
      expect(event.note, '');
      expect(event.toJson().keys.length, 12);
    });

    test('一轮 4 题、兑现人轮换、streak 过关推进 L2', () async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      env.audio.autoCompleteVoice = true;
      var finished = 0;
      final c = await _make(env, onFinished: () => finished++);
      addTearDown(c.dispose);
      c.startTrial();
      await flush();
      for (var i = 0; i < 4; i++) {
        expect(c.state, G1State.s2);
        expect(c.trial, i + 1);
        c.tapOption(c.options.firstWhere((o) => !o.isNo));
        await flush();
        expect(c.state, G1State.s5);
        c.continueFromS5();
        expect(c.state, G1State.s6);
        env.scheduler.advance(const Duration(seconds: 10));
        await flush();
      }
      expect(finished, 1);
      final events = env.todayEvents;
      expect(events.length, 4);
      expect(events.map((e) => e.giver).toList(),
          ['妈妈', '爸爸', '奶奶', '妈妈']);
      expect(env.audio.rewardLog.length, 4);
      final progress =
          await env.progressStore.load('g1', defaultLevelId: 'L1');
      expect(progress.levelId, 'L2');
      expect(progress.streak, 0);
    });

    test('L3 跨轮 streak 累计：首轮 4 记 streak=4，次轮继续过关 L4', () async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      env.audio.autoCompleteVoice = true;
      final config = await env.loadConfig('g1') as G1Config;
      final level = config.levelById('L3');

      Future<int> playRound(GameProgress initial) async {
        var finished = 0;
        final c = G1Controller(
          config: config,
          level: level,
          initialProgress: initial,
          scheduler: env.scheduler,
          audio: env.audio,
          dataStore: env.dataStore,
          progressStore: env.progressStore,
          settings: env.settings,
          random: Random(1),
          onRoundFinished: () => finished++,
        );
        c.startTrial();
        await flush();
        for (var i = 0; i < 4; i++) {
          c.tapOption(c.options.firstWhere((o) => !o.isNo));
          await flush();
          c.continueFromS5();
          env.scheduler.advance(const Duration(seconds: 10));
          await flush();
        }
        c.dispose();
        return finished;
      }

      expect(await playRound(const GameProgress(levelId: 'L3', streak: 0)), 1);
      var progress =
          await env.progressStore.load('g1', defaultLevelId: 'L1');
      expect(progress, const GameProgress(levelId: 'L3', streak: 4));

      expect(await playRound(progress), 1);
      progress = await env.progressStore.load('g1', defaultLevelId: 'L1');
      expect(progress.levelId, 'L4');
      expect(progress.streak, 0);
    });

    test('L4 S2W 沙漏等待不可跳过且 duration 不含等待', () async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      env.audio.autoCompleteVoice = true;
      final c = await _make(env, levelId: 'L4');
      addTearDown(c.dispose);
      c.startTrial();
      await flush();
      env.scheduler.advance(const Duration(seconds: 2));
      final option = c.options.firstWhere((o) => !o.isNo);
      c.tapOption(option);
      expect(c.state, G1State.s2w);
      expect(c.durationMs, 2000);
      expect(env.audio.voiceLog, contains('voice_g1_wait_01.wav'));
      c.tapOption(option);
      expect(c.state, G1State.s2w);
      env.scheduler.advance(const Duration(seconds: 4));
      await flush();
      expect(c.state, G1State.s2w);
      env.scheduler.advance(const Duration(seconds: 1));
      await flush();
      expect(c.state, G1State.s4);
      env.scheduler.advance(const Duration(seconds: 5));
      await flush();
      expect(c.state, G1State.s5);
      c.continueFromS5();
      expect(env.todayEvents.single.durationMs, 2000);
    });

    test('L5 「不要」卡重开 S1、不计 trial、不写事件', () async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      env.audio.autoCompleteVoice = true;
      final c = await _make(env, levelId: 'L5');
      addTearDown(c.dispose);
      c.startTrial();
      await flush();
      expect(c.state, G1State.s2);
      expect(c.options.length, 3);
      final no = c.options.firstWhere((o) => o.isNo);
      expect(no.item.id, 'no');
      env.scheduler.advance(const Duration(seconds: 1));
      c.tapOption(no);
      expect(c.state, G1State.s1);
      await flush();
      expect(c.state, G1State.s2);
      expect(c.trial, 1);
      expect(env.todayEvents, isEmpty);
      expect(env.audio.voiceLog, contains('voice_g1_no_01.wav'));
      env.scheduler.advance(const Duration(seconds: 1));
      final item = c.options.firstWhere((o) => !o.isNo);
      c.tapOption(item);
      await flush();
      expect(c.state, G1State.s4);
      env.scheduler.advance(const Duration(seconds: 3));
      await flush();
      expect(c.state, G1State.s5);
      c.continueFromS5();
      final event = env.todayEvents.single;
      expect(event.trial, 1);
      expect(event.stimulus, item.item.id);
      expect(event.durationMs, 2000);
    });

    test('D1 发声确认按钮开/关控制 vocal 记录', () async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      final raw =
          jsonDecode(File('assets/games/config/g1.json').readAsStringSync())
              as Map<String, dynamic>;
      raw['vocalConfirmButton'] = true;
      final on = await _make(
        env,
        levelId: 'L2',
        overrideText: jsonEncode(raw),
      );
      addTearDown(on.dispose);
      env.audio.autoCompleteVoice = true;
      on.startTrial();
      await flush();
      on.tapOption(on.options.firstWhere((o) => !o.isNo));
      await flush();
      expect(on.state, G1State.s4);
      expect(on.config.vocalConfirmButton, isTrue);
      on.confirmVocal();
      expect(on.state, G1State.s5);
      expect(on.vocal, isTrue);
      expect(env.audio.voiceLog, contains('voice_g1_praise_01.wav'));
      on.continueFromS5();
      expect(env.todayEvents.last.vocal, isTrue);

      final env2 = GameTestEnv();
      addTearDown(env2.dispose);
      env2.audio.autoCompleteVoice = true;
      final off = await _make(env2, levelId: 'L2');
      addTearDown(off.dispose);
      off.startTrial();
      await flush();
      off.tapOption(off.options.firstWhere((o) => !o.isNo));
      await flush();
      expect(off.state, G1State.s4);
      off.confirmVocal();
      expect(off.state, G1State.s4);
      env2.scheduler.advance(const Duration(seconds: 3));
      await flush();
      expect(off.state, G1State.s5);
      expect(off.vocal, isFalse);
      off.continueFromS5();
      expect(env2.todayEvents.last.vocal, isFalse);
    });

    test('点灰灰重听不改变状态/事件字段', () async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      final c = await _make(env);
      addTearDown(c.dispose);
      c.startTrial();
      env.audio.completeNextVoice();
      await flush();
      expect(c.state, G1State.s2);
      final countBefore = env.audio.voiceLog.length;
      c.replayPrompt();
      expect(env.audio.voiceLog.length, countBefore + 1);
      expect(env.audio.voiceLog.last, 'voice_g1_ask_01.wav');
      expect(c.state, G1State.s2);
      expect(env.todayEvents, isEmpty);
      env.audio.completeAllVoices();
      await flush();
      expect(c.state, G1State.s2);
    });

    test('Demo 随机物品脉冲与文字，不写事件不改进度', () async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      final c = await _make(env, levelId: 'L2');
      addTearDown(c.dispose);
      var done = 0;
      c.startDemo(() => done++);
      expect(c.demoActive, isTrue);
      expect(c.demoItemId, isNotNull);
      env.scheduler.advance(const Duration(milliseconds: 800));
      expect(c.demoLabel, startsWith('我想要'));
      env.scheduler.advance(const Duration(seconds: 4));
      expect(done, 0);
      env.scheduler.advance(const Duration(milliseconds: 200));
      expect(done, 1);
      expect(c.demoActive, isFalse);
      expect(env.todayEvents, isEmpty);
      final progress =
          await env.progressStore.load('g1', defaultLevelId: 'L1');
      expect(progress.levelId, 'L1');
    });
  }
  ```

- [ ] **步骤 4：编写 `g1_screen_test.dart`**

  ```dart
  import 'dart:math';

  import 'package:flutter_riverpod/flutter_riverpod.dart';
  import 'package:flutter_test/flutter_test.dart';
  import 'package:material_ui/material_ui.dart';

  import 'package:ai4asd/features/games/core/config/g1_config.dart';
  import 'package:ai4asd/features/games/core/data/game_progress.dart';
  import 'package:ai4asd/features/games/core/games_providers.dart';
  import 'package:ai4asd/features/games/core/lifecycle/game_lifecycle.dart';
  import 'package:ai4asd/features/games/core/stage/game_stage.dart';
  import 'package:ai4asd/features/games/g1/g1_controller.dart';
  import 'package:ai4asd/features/games/g1/g1_screen.dart';

  import '../support/game_test_support.dart';

  void main() {
    testWidgets('g1 屏幕：点物品 → 示范文字 → 继续写事件', (tester) async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      env.audio.autoCompleteVoice = true;
      final config = await env.loadConfig('g1') as G1Config;
      final controller = G1Controller(
        config: config,
        level: config.levelById('L1'),
        initialProgress: const GameProgress(levelId: 'L1'),
        scheduler: env.scheduler,
        audio: env.audio,
        dataStore: env.dataStore,
        progressStore: env.progressStore,
        settings: env.settings,
        random: Random(1),
        onRoundFinished: () {},
      );
      addTearDown(controller.dispose);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          gameAssetResolverProvider.overrideWithValue(env.resolver),
        ],
        child: MaterialApp(
          home: GameStage(
            child: G1Screen(
              controller: controller,
              phase: GamePhase.trial,
            ),
          ),
        ),
      ));
      controller.startTrial();
      await flush();
      await tester.pump();
      expect(controller.state, G1State.s2);
      final option = controller.options.firstWhere((o) => !o.isNo);
      await tester.tap(find.byKey(ValueKey('g1-option-${option.item.id}')));
      await tester.pump();
      expect(controller.state, G1State.s3);
      expect(find.byKey(const ValueKey('g1-want-text')), findsOneWidget);
      await flush();
      await tester.pump();
      expect(controller.state, G1State.s5);
      expect(find.byKey(const ValueKey('g1-continue')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('g1-continue')));
      await tester.pump();
      expect(controller.state, G1State.s6);
      expect(env.todayEvents.length, 1);
      await tester.pumpWidget(const SizedBox());
    });
  }
  ```

- [ ] **步骤 5：运行测试**

  运行：
  ```powershell
  $env:Path = "E:\flutter\bin;$env:Path"; flutter test test/games/g1_controller_test.dart test/games/g1_screen_test.dart
  ```
  预期：g1 控制器 9 个用例 + 屏幕 1 个用例全部 PASS。

- [ ] **步骤 6：Commit**

  ```powershell
  git add lib/features/games/g1 test/games/g1_controller_test.dart test/games/g1_screen_test.dart
  git commit -m "feat(games): g1 我想要完整状态机与界面" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
  ```

---

### 任务 9：g2 听指令小管家

**文件：**
- 创建：`lib/features/games/g2/g2_prompt_builder.dart`
- 创建：`lib/features/games/g2/g2_controller.dart`
- 创建：`lib/features/games/g2/g2_screen.dart`
- 测试：`test/games/g2_prompt_builder_test.dart`、`g2_controller_test.dart`、`g2_screen_test.dart`

- [ ] **步骤 1：创建 `g2_prompt_builder.dart`**

  ```dart
  import 'dart:math';

  import '../core/config/g2_config.dart';

  class G2Prompt {
    const G2Prompt({
      required this.key,
      required this.voiceRef,
      required this.text,
      required this.action,
      required this.optionIds,
      required this.targetIds,
      required this.zone,
      required this.drag,
    });

    final String key;
    final String voiceRef;
    final String text;
    /// tap / putin / give / color / seq / category
    final String action;
    final List<String> optionIds;
    final List<String> targetIds;
    /// 'basket' | 'huihui' | null（点选）
    final String? zone;
    final bool drag;
  }

  /// 由 g2 配置推导 L1–L5 指令题；不可用指令键（askVoices/askTexts 缺一）跳过。
  class G2PromptBuilder {
    G2PromptBuilder({required this.config, Random? random})
        : random = random ?? Random();

    final G2Config config;
    final Random random;

    bool _usable(String key) =>
        config.askVoices.containsKey(key) && config.askTexts.containsKey(key);

    G2Prompt? build(G2LevelConfig level, {void Function(String)? onIssue}) {
      switch (level.template) {
        case 'tap':
          return _buildTap(level, onIssue);
        case 'putin_or_give':
          return _buildPutinOrGive(level, onIssue);
        case 'color':
          return _buildColor(level, onIssue);
        case 'seq':
          return _buildSeq(level, onIssue);
        case 'category':
          return _buildCategory(level, onIssue);
        default:
          onIssue?.call('g2 未知模板: ${level.template}');
          return null;
      }
    }

    G2Prompt? _make({
      required String key,
      required String action,
      required List<String> optionIds,
      required List<String> targetIds,
      required String? zone,
      required bool drag,
      void Function(String)? onIssue,
    }) {
      if (!_usable(key)) {
        onIssue?.call('g2 指令键不可用（askVoices/askTexts 缺一）: $key');
        return null;
      }
      final options = List<String>.from(optionIds)..shuffle(random);
      return G2Prompt(
        key: key,
        voiceRef: config.askVoices[key]!,
        text: config.askTexts[key]!,
        action: action,
        optionIds: options,
        targetIds: List<String>.from(targetIds),
        zone: zone,
        drag: drag,
      );
    }

    List<String> _pickDistractors({
      required List<G2Item> excludedLabels,
      required List<String> excludedIds,
      required int count,
    }) {
      if (count <= 0) return const [];
      final excludedLabelSet = excludedLabels.map((e) => e.label).toSet();
      final pool = config.items
          .where((item) =>
              !excludedIds.contains(item.id) &&
              !excludedLabelSet.contains(item.label))
          .toList()
        ..shuffle(random);
      return pool.take(count).map((e) => e.id).toList();
    }

    G2Item? _firstByVoiceKey(String voiceKey) {
      for (final item in config.items) {
        if (item.voiceKey == voiceKey) return item;
      }
      return null;
    }

    G2Prompt? _buildTap(G2LevelConfig level, void Function(String)? onIssue) {
      final candidates = <G2Item>[];
      for (final item in config.items) {
        if (item.voiceKey.isEmpty) continue;
        final key = 'tap_${item.voiceKey}';
        if (_usable(key)) {
          candidates.add(item);
        } else {
          onIssue?.call('g2 跳过不可用候选: $key');
        }
      }
      if (candidates.isEmpty) {
        onIssue?.call('g2 tap 无可用候选');
        return null;
      }
      final target = candidates[random.nextInt(candidates.length)];
      final distractors = _pickDistractors(
        excludedLabels: [target],
        excludedIds: [target.id],
        count: level.choices - 1,
      );
      if (distractors.length < level.choices - 1) {
        onIssue?.call('g2 tap 干扰项不足');
      }
      return _make(
        key: 'tap_${target.voiceKey}',
        action: 'tap',
        optionIds: [target.id, ...distractors],
        targetIds: [target.id],
        zone: null,
        drag: level.drag,
        onIssue: onIssue,
      );
    }

    G2Prompt? _buildPutinOrGive(
      G2LevelConfig level,
      void Function(String)? onIssue,
    ) {
      final candidates = <({G2Item item, String action, String key, String zone})>[];
      for (final item in config.items) {
        if (item.voiceKey.isEmpty) continue;
        final putinKey = 'putin_${item.voiceKey}';
        if (_usable(putinKey)) {
          candidates.add((
            item: item,
            action: 'putin',
            key: putinKey,
            zone: 'basket',
          ));
        }
        final giveKey = 'give_${item.voiceKey}';
        if (_usable(giveKey)) {
          candidates.add((
            item: item,
            action: 'give',
            key: giveKey,
            zone: 'huihui',
          ));
        }
      }
      if (candidates.isEmpty) {
        onIssue?.call('g2 putin_or_give 无可用候选');
        return null;
      }
      final chosen = candidates[random.nextInt(candidates.length)];
      final distractors = _pickDistractors(
        excludedLabels: [chosen.item],
        excludedIds: [chosen.item.id],
        count: level.choices - 1,
      );
      return _make(
        key: chosen.key,
        action: chosen.action,
        optionIds: [chosen.item.id, ...distractors],
        targetIds: [chosen.item.id],
        zone: chosen.zone,
        drag: level.drag,
        onIssue: onIssue,
      );
    }

    G2Prompt? _buildColor(G2LevelConfig level, void Function(String)? onIssue) {
      final candidates = <G2Item>[];
      for (final item in config.items) {
        final colorKey = item.colorKey;
        if (item.voiceKey.isEmpty || colorKey == null || colorKey.isEmpty) {
          continue;
        }
        final key = 'color_${colorKey}_${item.voiceKey}';
        if (_usable(key)) {
          candidates.add(item);
        } else {
          onIssue?.call('g2 跳过不可用候选: $key');
        }
      }
      if (candidates.isEmpty) {
        onIssue?.call('g2 color 无可用候选');
        return null;
      }
      final target = candidates[random.nextInt(candidates.length)];
      final distractors = _pickDistractors(
        excludedLabels: [target],
        excludedIds: [target.id],
        count: level.choices - 1,
      );
      return _make(
        key: 'color_${target.colorKey}_${target.voiceKey}',
        action: 'color',
        optionIds: [target.id, ...distractors],
        targetIds: [target.id],
        zone: null,
        drag: level.drag,
        onIssue: onIssue,
      );
    }

    G2Prompt? _buildSeq(G2LevelConfig level, void Function(String)? onIssue) {
      final seqKeys = config.askVoices.keys
          .where((key) => key.startsWith('seq_'))
          .toList()
        ..sort();
      final candidates = <({String key, G2Item a, G2Item b})>[];
      for (final key in seqKeys) {
        if (!_usable(key)) {
          onIssue?.call('g2 跳过不可用候选: $key');
          continue;
        }
        final parts = key.substring(4).split('_');
        if (parts.length != 2) {
          onIssue?.call('g2 seq 键格式非法: $key');
          continue;
        }
        final a = _firstByVoiceKey(parts[0]);
        final b = _firstByVoiceKey(parts[1]);
        if (a == null || b == null || a.id == b.id) {
          onIssue?.call('g2 seq 键找不到物品: $key');
          continue;
        }
        candidates.add((key: key, a: a, b: b));
      }
      if (candidates.isEmpty) {
        onIssue?.call('g2 seq 无可用候选');
        return null;
      }
      final chosen = candidates[random.nextInt(candidates.length)];
      final distractors = _pickDistractors(
        excludedLabels: [chosen.a, chosen.b],
        excludedIds: [chosen.a.id, chosen.b.id],
        count: max(0, level.choices - 2),
      );
      return _make(
        key: chosen.key,
        action: 'seq',
        optionIds: [chosen.a.id, chosen.b.id, ...distractors],
        targetIds: [chosen.a.id, chosen.b.id],
        zone: 'basket',
        drag: level.drag,
        onIssue: onIssue,
      );
    }

    G2Prompt? _buildCategory(
      G2LevelConfig level,
      void Function(String)? onIssue,
    ) {
      final categories = <String>[];
      for (final key in config.askVoices.keys) {
        if (!key.startsWith('cat_')) continue;
        if (!_usable(key)) {
          onIssue?.call('g2 跳过不可用候选: $key');
          continue;
        }
        final category = key.substring(4);
        if (!categories.contains(category)) categories.add(category);
      }
      if (categories.isEmpty) {
        onIssue?.call('g2 category 无可用候选');
        return null;
      }
      final category = categories[random.nextInt(categories.length)];
      final targetPool =
          config.items.where((item) => item.category == category).toList();
      final otherPool =
          config.items.where((item) => item.category != category).toList();
      if (targetPool.isEmpty || otherPool.isEmpty) {
        onIssue?.call('g2 category 物品池不足: $category');
        return null;
      }
      final chosen = <G2Item>[
        targetPool[random.nextInt(targetPool.length)],
        otherPool[random.nextInt(otherPool.length)],
      ];
      final rest = config.items.where((item) => !chosen.contains(item)).toList()
        ..shuffle(random);
      for (final item in rest) {
        if (chosen.length >= level.choices) break;
        chosen.add(item);
      }
      final targetIds = chosen
          .where((item) => item.category == category)
          .map((item) => item.id)
          .toList();
      return _make(
        key: 'cat_$category',
        action: 'category',
        optionIds: chosen.map((e) => e.id).toList(),
        targetIds: targetIds,
        zone: 'huihui',
        drag: level.drag,
        onIssue: onIssue,
      );
    }
  }
  ```

- [ ] **步骤 2：创建 `g2_controller.dart`**

  ```dart
  import 'dart:async';
  import 'dart:math';

  import 'package:material_ui/material_ui.dart';

  import '../core/audio/game_audio.dart';
  import '../core/config/g2_config.dart';
  import '../core/config/game_settings.dart';
  import '../core/data/game_data_store.dart';
  import '../core/data/game_event.dart';
  import '../core/data/game_progress.dart';
  import '../core/data/game_progress_store.dart';
  import '../core/lifecycle/game_scheduler.dart';
  import '../core/stage/game_stage.dart';
  import 'g2_prompt_builder.dart';

  enum G2State { idle, s1, s2, s3b, s3 }

  enum G2DropResult { accepted, placedFirst, rebound, wrong }

  /// g2 设计坐标布局（屏幕绘制与控制器命中判定共用）。
  class G2Layout {
    static const Rect basketRect = Rect.fromLTWH(432, 780, 480, 420);
    static const Rect huihuiRect = Rect.fromLTWH(1440, 380, 420, 420);
    static const double itemSize = 360;

    static List<Rect> itemRects(int count) {
      switch (count) {
        case 1:
          return const [Rect.fromLTWH(492, 280, 360, 360)];
        case 2:
          return const [
            Rect.fromLTWH(252, 280, 360, 360),
            Rect.fromLTWH(732, 280, 360, 360),
          ];
        case 3:
          return const [
            Rect.fromLTWH(132, 280, 360, 360),
            Rect.fromLTWH(492, 280, 360, 360),
            Rect.fromLTWH(852, 280, 360, 360),
          ];
        case 4:
          return const [
            Rect.fromLTWH(202, 100, 360, 360),
            Rect.fromLTWH(722, 100, 360, 360),
            Rect.fromLTWH(202, 450, 360, 360),
            Rect.fromLTWH(722, 450, 360, 360),
          ];
        default:
          return const [];
      }
    }
  }

  /// g2 听指令小管家：S1 两遍指令（第二遍高亮）→ S2 等待点选/拖拽 →
  /// S3b 选错（重播+目标轻晃，连错 2 次微光）→ S3 正确。
  class G2Controller extends ChangeNotifier {
    G2Controller({
      required this.config,
      required this.level,
      required this.initialProgress,
      required this.scheduler,
      required this.audio,
      required this.dataStore,
      required this.progressStore,
      required this.settings,
      required this.onRoundFinished,
      Random? random,
    }) : random = random ?? Random() {
      _builder = G2PromptBuilder(config: config, random: this.random);
    }

    final G2Config config;
    final G2LevelConfig level;
    final GameProgress initialProgress;
    final GameScheduler scheduler;
    final GameAudio audio;
    final GameDataStore dataStore;
    final GameProgressStore progressStore;
    final GameSettings settings;
    final VoidCallback onRoundFinished;
    final Random random;
    late final G2PromptBuilder _builder;

    G2State _state = G2State.idle;
    G2Prompt? _prompt;
    int _trial = 1;
    int _wrongCount = 0;
    bool _inGlow = false;
    int _seqStep = 0;
    double _highlightFraction = 0;
    int _reboundToken = 0;
    int _shakeToken = 0;
    DateTime? _trialStartAt;
    bool _shakeDone = false;
    bool _replayDone = false;
    bool _disposed = false;
    int _generation = 0;
    GameTimer? _timer;
    GameTimer? _highlightTimer;
    final List<GameEvent> _roundEvents = [];
    final List<GameTimer> _demoTimers = [];
    bool _demoActive = false;
    G2Prompt? _demoPrompt;
    bool _demoShowGhost = false;

    G2State get state => _state;
    int get trial => _trial;
    G2Prompt? get prompt => _prompt;
    G2Prompt? get displayPrompt => _demoPrompt ?? _prompt;
    int get wrongCount => _wrongCount;
    bool get inGlow => _inGlow;
    int get seqStep => _seqStep;
    int get reboundToken => _reboundToken;
    int get shakeToken => _shakeToken;
    double get highlightFraction => _highlightFraction;
    bool get demoActive => _demoActive;
    bool get demoShowGhost => _demoShowGhost;

    List<G2Item> get displayItems {
      final p = displayPrompt;
      if (p == null) return const [];
      final items = <G2Item>[];
      for (final id in p.optionIds) {
        final item = config.itemById(id);
        if (item != null) items.add(item);
      }
      return items;
    }

    String? get currentExpectedId {
      final p = _prompt;
      if (p == null || p.targetIds.isEmpty) return null;
      if (p.action == 'seq') {
        final index = _seqStep < p.targetIds.length
            ? _seqStep
            : p.targetIds.length - 1;
        return p.targetIds[index];
      }
      return p.targetIds.first;
    }

    bool isTargetOption(String itemId) {
      final p = _prompt;
      if (p == null) return false;
      if (p.action == 'category') return p.targetIds.contains(itemId);
      return currentExpectedId == itemId;
    }

    void _log(String message) => unawaited(dataStore.logError(message));

    void startTrial() {
      _trial = 1;
      _roundEvents.clear();
      _startTrial();
    }

    void _startTrial() {
      final prompt = _builder.build(level, onIssue: _log);
      if (prompt == null) {
        _log('g2 无法为 ${level.id} 生成题目');
        onRoundFinished();
        return;
      }
      _prompt = prompt;
      _state = G2State.s1;
      _wrongCount = 0;
      _inGlow = false;
      _seqStep = 0;
      _highlightFraction = 0;
      _trialStartAt = scheduler.now();
      _generation++;
      final generation = _generation;
      notifyListeners();
      unawaited(
        audio.playVoice(prompt.voiceRef, queue: false, interrupt: true).then((_) async {
          if (_disposed ||
              generation != _generation ||
              _state != G2State.s1) {
            return;
          }
          _highlightFraction = 0;
          notifyListeners();
          _startHighlight(generation);
          await audio.playVoice(prompt.voiceRef, queue: false, interrupt: true);
          if (_disposed ||
              generation != _generation ||
              _state != G2State.s1) {
            return;
          }
          _stopHighlight();
          _highlightFraction = 1;
          _state = G2State.s2;
          notifyListeners();
        }),
      );
    }

    void _startHighlight(int generation) {
      _highlightTimer?.cancel();
      final started = scheduler.now();
      final rawTotal =
          (audio.lastVoiceDuration ?? const Duration(seconds: 2)).inMilliseconds;
      final total = rawTotal <= 0 ? 2000 : rawTotal;
      void tick() {
        if (_disposed || generation != _generation) return;
        final elapsed = scheduler.now().difference(started).inMilliseconds;
        final value = (elapsed / total).clamp(0.0, 1.0).toDouble();
        if ((value - _highlightFraction).abs() >= 0.01 || value >= 1.0) {
          _highlightFraction = value;
          notifyListeners();
        }
        if (value < 1.0) {
          _highlightTimer =
              scheduler.schedule(const Duration(milliseconds: 50), tick);
        }
      }

      _highlightTimer =
          scheduler.schedule(const Duration(milliseconds: 50), tick);
    }

    void _stopHighlight() {
      _highlightTimer?.cancel();
      _highlightTimer = null;
    }

    /// 点灰灰重播当前指令一遍（带高亮），不改变 prompt/wrongCount。
    void replayPrompt() {
      if (_state != G2State.s2 || _prompt == null) return;
      _generation++;
      final generation = _generation;
      _highlightFraction = 0;
      notifyListeners();
      _startHighlight(generation);
      unawaited(
        audio.playVoice(_prompt!.voiceRef, queue: false, interrupt: true).then((_) {
          if (_disposed || generation != _generation) return;
          _stopHighlight();
          _highlightFraction = 1;
          notifyListeners();
        }),
      );
    }

    void tapItem(String itemId) {
      if (_state != G2State.s2 || _prompt == null) return;
      final p = _prompt!;
      if (p.action == 'seq') {
        if (itemId == currentExpectedId) {
          _seqStep++;
          if (_seqStep >= p.targetIds.length) {
            _enterS3();
          } else {
            notifyListeners();
          }
        } else {
          _enterS3b();
        }
        return;
      }
      if (p.action == 'category') {
        if (p.targetIds.contains(itemId)) {
          _enterS3();
        } else {
          _enterS3b();
        }
        return;
      }
      if (itemId == p.targetIds.first) {
        _enterS3();
      } else {
        _enterS3b();
      }
    }

    G2DropResult dropItem(String itemId, Offset dropPosition) {
      if (_state != G2State.s2 || _prompt == null) return G2DropResult.rebound;
      final p = _prompt!;
      final basketHit =
          inflateByPercent(G2Layout.basketRect, 0.20).contains(dropPosition);
      final huihuiHit =
          inflateByPercent(G2Layout.huihuiRect, 0.20).contains(dropPosition);
      String? zone;
      if (basketHit) {
        zone = 'basket';
      } else if (huihuiHit) {
        zone = 'huihui';
      }
      if (zone == null) {
        _reboundToken++;
        notifyListeners();
        return G2DropResult.rebound;
      }
      final expectedZone = switch (p.action) {
        'putin' || 'seq' => 'basket',
        'give' || 'category' => 'huihui',
        _ => null,
      };
      if (expectedZone == null || zone != expectedZone) {
        _enterS3b();
        return G2DropResult.wrong;
      }
      if (p.action == 'seq') {
        if (itemId == currentExpectedId) {
          _seqStep++;
          if (_seqStep >= p.targetIds.length) {
            _enterS3();
            return G2DropResult.accepted;
          }
          notifyListeners();
          return G2DropResult.placedFirst;
        }
        _enterS3b();
        return G2DropResult.wrong;
      }
      if (p.action == 'category') {
        if (p.targetIds.contains(itemId)) {
          _enterS3();
          return G2DropResult.accepted;
        }
        _enterS3b();
        return G2DropResult.wrong;
      }
      if (itemId == p.targetIds.first) {
        _enterS3();
        return G2DropResult.accepted;
      }
      _enterS3b();
      return G2DropResult.wrong;
    }

    void _enterS3b() {
      _wrongCount++;
      if (_wrongCount >= 2) _inGlow = true;
      _generation++;
      final generation = _generation;
      _stopHighlight();
      _state = G2State.s3b;
      _shakeDone = false;
      _replayDone = false;
      _shakeToken++;
      notifyListeners();
      _timer?.cancel();
      _timer = scheduler.schedule(const Duration(seconds: 3), () {
        if (_disposed || generation != _generation) return;
        _shakeDone = true;
        _maybeLeaveS3b(generation);
      });
      unawaited(
        audio.playVoice(config.retryVoice, queue: false, interrupt: true).then((_) async {
          if (_disposed ||
              generation != _generation ||
              _state != G2State.s3b) {
            return;
          }
          await audio.playVoice(_prompt!.voiceRef, queue: false, interrupt: true);
          if (_disposed ||
              generation != _generation ||
              _state != G2State.s3b) {
            return;
          }
          _replayDone = true;
          _maybeLeaveS3b(generation);
        }),
      );
    }

    void _maybeLeaveS3b(int generation) {
      if (_disposed ||
          generation != _generation ||
          _state != G2State.s3b) {
        return;
      }
      if (!_shakeDone || !_replayDone) return;
      _state = G2State.s2;
      notifyListeners();
    }

    void _enterS3() {
      _generation++;
      final generation = _generation;
      final p = _prompt!;
      final now = scheduler.now();
      final duration = now.difference(_trialStartAt!).inMilliseconds;
      final result =
          _wrongCount == 0 ? GameResult.independent : GameResult.prompted;
      final prompt = _wrongCount == 0 ? 0 : (_inGlow ? 2 : 1);
      final event = GameEvent(
        ts: formatGameTimestamp(now),
        game: 'g2',
        level: level.id,
        trial: _trial,
        stimulus: p.key,
        result: result,
        prompt: prompt,
        vocal: false,
        vocalNote: '',
        durationMs: duration < 0 ? 0 : duration,
        giver: '',
        note: '',
      );
      _roundEvents.add(event);
      unawaited(dataStore.appendEvent(event));
      _stopHighlight();
      _state = G2State.s3;
      _highlightFraction = 1;
      notifyListeners();
      unawaited(audio.playSfx('sfx_correct.wav'));
      _timer?.cancel();
      _timer = scheduler.schedule(const Duration(milliseconds: 1000), () {
        if (_disposed || generation != _generation) return;
        if (_trial < config.trialsPerRound) {
          _trial++;
          _startTrial();
        } else {
          _finishRound();
        }
      });
    }

    void _finishRound() {
      final updated = settleRoundProgress(
        levelIds: config.levelIds,
        current: GameProgress(
          levelId: level.id,
          streak: initialProgress.streak,
        ),
        roundCompleted: true,
      );
      unawaited(progressStore.save('g2', updated));
      onRoundFinished();
    }

    void startDemo(VoidCallback onDone) {
      cancelDemo();
      _demoActive = true;
      final prompt = _builder.build(level, onIssue: _log);
      _demoPrompt = prompt;
      _demoShowGhost = false;
      _highlightFraction = 0;
      notifyListeners();
      if (prompt != null && settings.demoVoiceEnabled) {
        final generation = ++_generation;
        _startHighlight(generation);
        unawaited(
            audio.playVoice(prompt.voiceRef, queue: false, interrupt: true));
      }
      _demoTimers.add(
          scheduler.schedule(const Duration(milliseconds: 2200), () {
        if (!_demoActive) return;
        _stopHighlight();
        _highlightFraction = 1;
        _demoShowGhost = _demoPrompt?.drag ?? false;
        notifyListeners();
      }));
      _demoTimers.add(scheduler.schedule(const Duration(seconds: 5), () {
        if (!_demoActive) return;
        cancelDemo();
        onDone();
      }));
    }

    void cancelDemo() {
      for (final timer in _demoTimers) {
        timer.cancel();
      }
      _demoTimers.clear();
      _stopHighlight();
      if (!_demoActive) return;
      _demoActive = false;
      _demoPrompt = null;
      _demoShowGhost = false;
      audio.stopVoice();
      if (!_disposed) notifyListeners();
    }

    @override
    void dispose() {
      _disposed = true;
      _timer?.cancel();
      _highlightTimer?.cancel();
      for (final timer in _demoTimers) {
        timer.cancel();
      }
      _demoTimers.clear();
      super.dispose();
    }
  }
  ```

- [ ] **步骤 3：创建 `g2_screen.dart`**

  ```dart
  import 'dart:math';

  import 'package:material_ui/material_ui.dart';

  import '../core/assets/game_asset_image.dart';
  import '../core/assets/huihui_player.dart';
  import '../core/audio/game_audio.dart';
  import '../core/config/g2_config.dart';
  import '../core/config/game_settings.dart';
  import '../core/data/game_data_store.dart';
  import '../core/data/game_progress.dart';
  import '../core/data/game_progress_store.dart';
  import '../core/lifecycle/game_lifecycle.dart';
  import '../core/lifecycle/game_scheduler.dart';
  import '../core/stage/game_stage.dart';
  import 'g2_controller.dart';
  import 'g2_prompt_builder.dart';

  class G2Runtime implements GameRuntime {
    G2Runtime({
      required G2Config config,
      required G2LevelConfig level,
      required GameProgress initialProgress,
      required GameScheduler scheduler,
      required GameAudio audio,
      required GameDataStore dataStore,
      required GameProgressStore progressStore,
      required GameSettings settings,
      required Random random,
      required VoidCallback onRoundFinished,
    }) : controller = G2Controller(
            config: config,
            level: level,
            initialProgress: initialProgress,
            scheduler: scheduler,
            audio: audio,
            dataStore: dataStore,
            progressStore: progressStore,
            settings: settings,
            random: random,
            onRoundFinished: onRoundFinished,
          );

    final G2Controller controller;

    @override
    Widget buildScene(BuildContext context, GamePhase phase) =>
        G2Screen(controller: controller, phase: phase);

    @override
    void startDemo(VoidCallback onDone) => controller.startDemo(onDone);

    @override
    void cancelDemo() => controller.cancelDemo();

    @override
    void startTrial() => controller.startTrial();

    @override
    void dispose() => controller.dispose();
  }

  class G2Screen extends StatefulWidget {
    const G2Screen({
      super.key,
      required this.controller,
      required this.phase,
    });

    final G2Controller controller;
    final GamePhase phase;

    @override
    State<G2Screen> createState() => _G2ScreenState();
  }

  class _G2ScreenState extends State<G2Screen> {
    int? _pointer;
    String? _dragItemId;
    Offset? _dragPosition;
    Offset? _dragStart;
    bool _dragMoved = false;
    String? _reboundItemId;
    Offset? _reboundStart;
    Offset? _reboundEnd;
    int _reboundSeq = 0;

    G2Controller get _c => widget.controller;

    String? _hitItem(Offset position) {
      final items = _c.displayItems;
      final rects = G2Layout.itemRects(items.length);
      for (var i = 0; i < items.length; i++) {
        if (inflateByPercent(rects[i], 0.15).contains(position)) {
          return items[i].id;
        }
      }
      return null;
    }

    Offset? _originCenter(String itemId) {
      final items = _c.displayItems;
      final rects = G2Layout.itemRects(items.length);
      for (var i = 0; i < items.length; i++) {
        if (items[i].id == itemId) return rects[i].center;
      }
      return null;
    }

    void _onDown(PointerDownEvent event) {
      if (widget.phase != GamePhase.trial || _c.state != G2State.s2) return;
      if (_pointer != null) return;
      final pos = event.localPosition;
      final id = _hitItem(pos);
      if (id == null) return;
      _pointer = event.pointer;
      _dragItemId = id;
      _dragStart = pos;
      _dragPosition = pos;
      _dragMoved = false;
    }

    void _onMove(PointerMoveEvent event) {
      if (_pointer != event.pointer || _dragItemId == null) return;
      final pos = event.localPosition;
      if ((pos - _dragStart!).distance > 12) _dragMoved = true;
      setState(() => _dragPosition = pos);
    }

    void _onUp(PointerUpEvent event) {
      if (_pointer != event.pointer) return;
      final id = _dragItemId;
      final moved = _dragMoved;
      final pos = _dragPosition ?? _dragStart!;
      final canDrag = _c.displayPrompt?.drag ?? false;
      _pointer = null;
      _dragItemId = null;
      _dragPosition = null;
      _dragStart = null;
      _dragMoved = false;
      if (id == null) {
        if (mounted) setState(() {});
        return;
      }
      if (!moved || !canDrag) {
        if (mounted) setState(() {});
        _c.tapItem(id);
        return;
      }
      final result = _c.dropItem(id, pos);
      if (mounted) {
        setState(() {
          if (result == G2DropResult.rebound ||
              result == G2DropResult.wrong) {
            _reboundItemId = id;
            _reboundStart = pos;
            _reboundEnd = _originCenter(id) ?? pos;
            _reboundSeq++;
          }
        });
      }
    }

    void _onCancel(PointerCancelEvent event) {
      if (_pointer != event.pointer) return;
      _pointer = null;
      _dragItemId = null;
      _dragPosition = null;
      _dragStart = null;
      _dragMoved = false;
      if (mounted) setState(() {});
    }

    @override
    Widget build(BuildContext context) {
      return AnimatedBuilder(
        animation: _c,
        builder: (context, _) => Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _onDown,
          onPointerMove: _onMove,
          onPointerUp: _onUp,
          onPointerCancel: _onCancel,
          child: _buildScene(context),
        ),
      );
    }

    Widget _buildScene(BuildContext context) {
      final c = _c;
      final demo = widget.phase == GamePhase.demo && c.demoActive;
      final prompt = c.displayPrompt;
      final items = c.displayItems;
      final rects = G2Layout.itemRects(items.length);
      final targetIds = prompt?.targetIds ?? const <String>[];
      final demoPulseId = demo && targetIds.isNotEmpty ? targetIds.first : null;
      final basketPhoto = c.config.containers.isEmpty
          ? 'g2/containers/g2_container_basket@2x.png'
          : c.config.containers.first.photo;
      return Stack(
        children: [
          Positioned.fill(
            child: GameAssetImage(
              ref: c.config.bg,
              width: 1920,
              height: 1200,
              fit: BoxFit.cover,
            ),
          ),
          Positioned.fromRect(
            rect: G2Layout.basketRect,
            child: GameAssetImage(
              key: const ValueKey('g2-basket'),
              ref: basketPhoto,
              width: G2Layout.basketRect.width,
              height: G2Layout.basketRect.height,
            ),
          ),
          Positioned.fromRect(
            rect: G2Layout.huihuiRect,
            child: GestureDetector(
              key: const ValueKey('g2-huihui'),
              onTap: c.replayPrompt,
              child: HuihuiPlayer(
                animId: c.state == G2State.s3 ? 'clap' : 'idle',
                size: 420,
              ),
            ),
          ),
          for (var i = 0; i < items.length; i++)
            if (!(_dragMoved && _dragItemId == items[i].id))
              Positioned.fromRect(
                rect: rects[i],
                child: _ItemCard(
                  key: ValueKey('g2-item-${items[i].id}'),
                  item: items[i],
                  glow: c.inGlow &&
                      c.state == G2State.s2 &&
                      c.isTargetOption(items[i].id),
                  shakeToken:
                      c.state == G2State.s3b && c.isTargetOption(items[i].id)
                          ? c.shakeToken
                          : 0,
                  scale: demoPulseId == items[i].id ? 1.2 : 1.0,
                ),
              ),
          Positioned(
            left: 1380,
            top: 60,
            width: 520,
            height: 280,
            child: _InstructionText(
              key: const ValueKey('g2-instruction-text'),
              text: prompt?.text ?? '',
              highlight: c.highlightFraction,
            ),
          ),
          Positioned(
            left: 1380,
            top: 1000,
            right: 40,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                for (var i = 0; i < c.config.trialsPerRound; i++)
                  Container(
                    width: 36,
                    height: 36,
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i < c.trial - 1
                          ? const Color(0xFFFF8A65)
                          : const Color(0x33FFFFFF),
                    ),
                  ),
              ],
            ),
          ),
          if (demo && c.demoShowGhost && prompt?.zone != null)
            Positioned(
              left: prompt!.zone == 'basket' ? 760 : 1320,
              top: 760,
              child: const Icon(
                Icons.touch_app,
                key: ValueKey('g2-demo-ghost'),
                size: 140,
                color: Color(0xCC5D4037),
              ),
            ),
          if (_dragItemId != null && _dragMoved && _dragPosition != null)
            _floatingCard(_dragItemId!, _dragPosition!),
          if (_reboundItemId != null &&
              _reboundStart != null &&
              _reboundEnd != null)
            TweenAnimationBuilder<Offset>(
              key: ValueKey('rebound-$_reboundSeq'),
              tween: Tween(begin: _reboundStart, end: _reboundEnd),
              duration: const Duration(milliseconds: 300),
              onEnd: () {
                if (mounted) {
                  setState(() => _reboundItemId = null);
                }
              },
              builder: (_, position, __) =>
                  _floatingCard(_reboundItemId!, position),
            ),
          if (!demo && c.state == G2State.s3 && prompt != null)
            _flyingItem(prompt, items, rects),
        ],
      );
    }

    Widget _floatingCard(String itemId, Offset center) {
      final item = _c.config.itemById(itemId);
      if (item == null) return const SizedBox.shrink();
      return Positioned(
        left: center.dx - G2Layout.itemSize / 2,
        top: center.dy - G2Layout.itemSize / 2,
        child: Transform.scale(
          scale: 1.1,
          child: GameAssetImage(
            ref: item.photo,
            width: G2Layout.itemSize,
            height: G2Layout.itemSize,
          ),
        ),
      );
    }

    Widget _flyingItem(
      G2Prompt prompt,
      List<G2Item> items,
      List<Rect> rects,
    ) {
      final targetId = prompt.targetIds.isEmpty ? null : prompt.targetIds.first;
      if (targetId == null) return const SizedBox.shrink();
      final index = items.indexWhere((e) => e.id == targetId);
      if (index < 0) return const SizedBox.shrink();
      final item = items[index];
      final start = rects[index].center;
      final target = switch (prompt.zone) {
        'basket' => G2Layout.basketRect.center,
        'huihui' => G2Layout.huihuiRect.center,
        _ => rects[index].center,
      };
      return TweenAnimationBuilder<Offset>(
        key: ValueKey('g2-fly-${prompt.key}'),
        tween: Tween(begin: start, end: target),
        duration: const Duration(milliseconds: 200),
        builder: (_, position, __) => _floatingCard(item.id, position),
      );
    }
  }

  class _ItemCard extends StatelessWidget {
    const _ItemCard({
      super.key,
      required this.item,
      required this.glow,
      required this.shakeToken,
      required this.scale,
    });

    final G2Item item;
    final bool glow;
    final int shakeToken;
    final double scale;

    @override
    Widget build(BuildContext context) {
      Widget card = AnimatedScale(
        scale: scale,
        duration: const Duration(milliseconds: 200),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            boxShadow: glow
                ? const [
                    BoxShadow(
                      color: Color(0x88FFC107),
                      blurRadius: 56,
                      spreadRadius: 16,
                    ),
                  ]
                : const [],
          ),
          child: GameAssetImage(
            ref: item.photo,
            width: G2Layout.itemSize,
            height: G2Layout.itemSize,
          ),
        ),
      );
      if (shakeToken > 0) {
        card = TweenAnimationBuilder<double>(
          key: ValueKey('shake-$shakeToken-${item.id}'),
          tween: Tween(begin: 0.0, end: 1.0),
          duration: const Duration(seconds: 3),
          builder: (_, t, child) => Transform.translate(
            offset: Offset(14 * sin(t * 6 * pi), 0),
            child: child,
          ),
          child: card,
        );
      }
      return card;
    }
  }

  class _InstructionText extends StatelessWidget {
    const _InstructionText({
      super.key,
      required this.text,
      required this.highlight,
    });

    final String text;
    final double highlight;

    @override
    Widget build(BuildContext context) {
      final highlighted = (highlight * text.length).ceil();
      return Center(
        child: Text.rich(
          TextSpan(
            children: [
              for (var i = 0; i < text.length; i++)
                TextSpan(
                  text: text[i],
                  style: TextStyle(
                    fontSize: 52,
                    fontWeight: FontWeight.bold,
                    color: i < highlighted
                        ? const Color(0xFFFF6F00)
                        : const Color(0xFF5D4037),
                  ),
                ),
            ],
          ),
        ),
      );
    }
  }
  ```

- [ ] **步骤 4：编写 prompt builder 与 controller 测试**

  创建 `test/games/g2_prompt_builder_test.dart`：

  ```dart
  import 'dart:convert';
  import 'dart:io';
  import 'dart:math';

  import 'package:flutter_test/flutter_test.dart';

  import 'package:ai4asd/features/games/core/config/g2_config.dart';
  import 'package:ai4asd/features/games/g2/g2_prompt_builder.dart';

  void main() {
    late G2Config config;
    late G2PromptBuilder builder;

    setUp(() async {
      final raw =
          jsonDecode(File('assets/games/config/g2.json').readAsStringSync())
              as Map<String, dynamic>;
      final issues = <String>[];
      config = G2Config.fromJson(raw, issues: issues);
      expect(issues, isEmpty);
      builder = G2PromptBuilder(config: config, random: Random(3));
    });

    test('tap 只选可用键、干扰项排除同 label、选项不重复', () {
      final level = config.levelById('L1');
      for (var i = 0; i < 60; i++) {
        final prompt = builder.build(level)!;
        expect(prompt.key, startsWith('tap_'));
        expect(config.askVoices.containsKey(prompt.key), isTrue);
        expect(config.askTexts.containsKey(prompt.key), isTrue);
        expect(prompt.action, 'tap');
        expect(prompt.optionIds.length, 2);
        expect(prompt.optionIds.toSet().length, 2);
        final target = config.itemById(prompt.targetIds.single)!;
        expect(prompt.optionIds, contains(target.id));
        for (final id in prompt.optionIds) {
          final item = config.itemById(id)!;
          if (id != target.id) expect(item.label, isNot(target.label));
        }
        expect(prompt.zone, isNull);
      }
    });

    test('putin_or_give 键与区域匹配', () {
      final level = config.levelById('L2');
      for (var i = 0; i < 60; i++) {
        final prompt = builder.build(level)!;
        expect(prompt.key, anyOf(startsWith('putin_'), startsWith('give_')));
        expect(prompt.drag, isTrue);
        expect(prompt.optionIds.length, 3);
        expect(prompt.optionIds.toSet().length, 3);
        expect(prompt.zone, prompt.key.startsWith('putin_') ? 'basket' : 'huihui');
        final target = config.itemById(prompt.targetIds.single)!;
        expect(prompt.optionIds, contains(target.id));
        for (final id in prompt.optionIds) {
          final item = config.itemById(id)!;
          if (id != target.id) expect(item.label, isNot(target.label));
        }
      }
    });

    test('color 题干扰项排除同 label 颜色变体', () {
      final level = config.levelById('L3');
      for (var i = 0; i < 60; i++) {
        final prompt = builder.build(level)!;
        expect(prompt.key, startsWith('color_'));
        expect(prompt.action, 'color');
        expect(prompt.optionIds.length, 3);
        final target = config.itemById(prompt.targetIds.single)!;
        expect(prompt.optionIds, contains(target.id));
        for (final id in prompt.optionIds) {
          final item = config.itemById(id)!;
          if (id != target.id) expect(item.label, isNot(target.label));
        }
        expect(prompt.zone, isNull);
      }
    });

    test('seq 题 2 目标 + 干扰项且顺序正确', () {
      final level = config.levelById('L4');
      for (var i = 0; i < 60; i++) {
        final prompt = builder.build(level)!;
        expect(prompt.key, startsWith('seq_'));
        expect(prompt.action, 'seq');
        expect(prompt.optionIds.length, 3);
        expect(prompt.optionIds.toSet().length, 3);
        expect(prompt.targetIds.length, 2);
        expect(prompt.targetIds[0], isNot(prompt.targetIds[1]));
        final first = config.itemById(prompt.targetIds[0])!;
        final second = config.itemById(prompt.targetIds[1])!;
        expect(prompt.optionIds, containsAll([first.id, second.id]));
        for (final id in prompt.optionIds) {
          final item = config.itemById(id)!;
          if (id != first.id && id != second.id) {
            expect(item.label, isNot(first.label));
            expect(item.label, isNot(second.label));
          }
        }
        expect(prompt.zone, 'basket');
        expect(prompt.drag, isTrue);
      }
    });

    test('category 题含目标与非目标、任一目标物品为正确', () {
      final level = config.levelById('L5');
      for (var i = 0; i < 60; i++) {
        final prompt = builder.build(level)!;
        expect(prompt.key, anyOf('cat_eat', 'cat_toy'));
        expect(prompt.action, 'category');
        expect(prompt.optionIds.length, 4);
        expect(prompt.optionIds.toSet().length, 4);
        final category = prompt.key.substring(4);
        final targetOptions = prompt.optionIds
            .map(config.itemById)
            .whereType<G2Item>()
            .where((e) => e.category == category)
            .map((e) => e.id)
            .toList();
        expect(targetOptions.length, greaterThanOrEqualTo(1));
        expect(prompt.targetIds.toSet(), targetOptions.toSet());
        expect(
          prompt.optionIds.any(
            (id) => config.itemById(id)!.category != category,
          ),
          isTrue,
        );
        expect(prompt.zone, 'huihui');
      }
    });

    test('不可用指令键被跳过并记日志', () {
      final raw =
          jsonDecode(File('assets/games/config/g2.json').readAsStringSync())
              as Map<String, dynamic>;
      (raw['askTexts'] as Map).remove('tap_car');
      final issues = <String>[];
      final patched = G2Config.fromJson(raw, issues: issues);
      final patchedBuilder =
          G2PromptBuilder(config: patched, random: Random(5));
      final level = patched.levelById('L1');
      for (var i = 0; i < 80; i++) {
        final prompt = patchedBuilder.build(level, onIssue: issues.add)!;
        expect(prompt.key, isNot('tap_car'));
      }
      expect(issues.any((e) => e.contains('tap_car')), isTrue);
    });
  }
  ```

  创建 `test/games/g2_controller_test.dart`：

  ```dart
  import 'dart:math';

  import 'package:flutter_test/flutter_test.dart';

  import 'package:ai4asd/features/games/core/config/g2_config.dart';
  import 'package:ai4asd/features/games/core/data/game_event.dart';
  import 'package:ai4asd/features/games/core/data/game_progress.dart';
  import 'package:ai4asd/features/games/g2/g2_controller.dart';

  import '../support/game_test_support.dart';

  Future<G2Controller> _make(
    GameTestEnv env, {
    String levelId = 'L1',
    void Function()? onFinished,
  }) async {
    final config = await env.loadConfig('g2') as G2Config;
    final level = config.levelById(levelId);
    return G2Controller(
      config: config,
      level: level,
      initialProgress: GameProgress(levelId: level.id),
      scheduler: env.scheduler,
      audio: env.audio,
      dataStore: env.dataStore,
      progressStore: env.progressStore,
      settings: env.settings,
      random: Random(3),
      onRoundFinished: onFinished ?? () {},
    );
  }

  void main() {
    test('S1 指令播两遍（第二遍高亮）后进入 S2', () async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      final c = await _make(env);
      addTearDown(c.dispose);
      c.startTrial();
      expect(c.state, G2State.s1);
      expect(env.audio.voiceLog.length, 1);
      env.audio.completeNextVoice();
      await flush();
      expect(c.state, G2State.s1);
      expect(env.audio.voiceLog.length, 2);
      env.scheduler.advance(const Duration(milliseconds: 500));
      expect(c.highlightFraction, greaterThan(0));
      env.audio.completeNextVoice();
      await flush();
      expect(c.state, G2State.s2);
      expect(c.highlightFraction, 1);
    });

    test('选错连错 2 次进微光；事件 result/prompt 口径（0/1/2）', () async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      env.audio.autoCompleteVoice = true;
      final c = await _make(env);
      addTearDown(c.dispose);
      c.startTrial();
      await flush();
      expect(c.state, G2State.s2);
      final target = c.prompt!.targetIds.first;
      final wrong =
          c.prompt!.optionIds.firstWhere((id) => id != target);

      c.tapItem(wrong);
      expect(c.state, G2State.s3b);
      expect(c.wrongCount, 1);
      expect(c.inGlow, isFalse);
      await flush();
      expect(c.state, G2State.s3b);
      env.scheduler.advance(const Duration(seconds: 3));
      await flush();
      expect(c.state, G2State.s2);

      c.tapItem(wrong);
      expect(c.wrongCount, 2);
      expect(c.inGlow, isTrue);
      await flush();
      env.scheduler.advance(const Duration(seconds: 3));
      await flush();
      expect(c.state, G2State.s2);
      c.tapItem(target);
      expect(c.state, G2State.s3);
      final event = env.todayEvents.single;
      expect(event.result, GameResult.prompted);
      expect(event.prompt, 2);
      expect(event.vocal, isFalse);
      expect(event.stimulus, c.prompt!.key);
    });

    test('一次选错后做对：result=prompted、prompt=1', () async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      env.audio.autoCompleteVoice = true;
      final c = await _make(env);
      addTearDown(c.dispose);
      c.startTrial();
      await flush();
      final target = c.prompt!.targetIds.first;
      final wrong = c.prompt!.optionIds.firstWhere((id) => id != target);
      c.tapItem(wrong);
      await flush();
      env.scheduler.advance(const Duration(seconds: 3));
      await flush();
      c.tapItem(target);
      final event = env.todayEvents.single;
      expect(event.result, GameResult.prompted);
      expect(event.prompt, 1);
    });

    test('点灰灰重听不改变 prompt/wrongCount，后续事件仍为 independent', () async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      final c = await _make(env);
      addTearDown(c.dispose);
      c.startTrial();
      env.audio.completeNextVoice();
      await flush();
      env.audio.completeNextVoice();
      await flush();
      expect(c.state, G2State.s2);
      final before = env.audio.voiceLog.length;
      c.replayPrompt();
      expect(env.audio.voiceLog.length, before + 1);
      expect(c.state, G2State.s2);
      expect(c.wrongCount, 0);
      env.audio.completeAllVoices();
      await flush();
      c.tapItem(c.prompt!.targetIds.first);
      final event = env.todayEvents.single;
      expect(event.result, GameResult.independent);
      expect(event.prompt, 0);
    });

    test('L2 拖拽判定：未入区回弹不算错、放错/错区进 S3b、正确区命中', () async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      env.audio.autoCompleteVoice = true;
      final c = await _make(env, levelId: 'L2');
      addTearDown(c.dispose);
      c.startTrial();
      await flush();
      expect(c.state, G2State.s2);
      final p = c.prompt!;
      final target = p.targetIds.first;
      final wrong = p.optionIds.firstWhere((id) => id != target);
      final zoneRect =
          p.zone == 'basket' ? G2Layout.basketRect : G2Layout.huihuiRect;
      final otherRect =
          p.zone == 'basket' ? G2Layout.huihuiRect : G2Layout.basketRect;

      expect(c.dropItem(target, const Offset(700, 200)), G2DropResult.rebound);
      expect(c.state, G2State.s2);
      expect(c.wrongCount, 0);
      expect(c.reboundToken, 1);

      expect(c.dropItem(wrong, zoneRect.center), G2DropResult.wrong);
      expect(c.state, G2State.s3b);
      expect(c.wrongCount, 1);
      await flush();
      env.scheduler.advance(const Duration(seconds: 3));
      await flush();

      expect(c.dropItem(target, otherRect.center), G2DropResult.wrong);
      expect(c.state, G2State.s3b);
      expect(c.wrongCount, 2);
      expect(c.inGlow, isTrue);
      await flush();
      env.scheduler.advance(const Duration(seconds: 3));
      await flush();

      expect(c.dropItem(target, zoneRect.center), G2DropResult.accepted);
      expect(c.state, G2State.s3);
      expect(env.todayEvents.single.prompt, 2);
    });

    test('L2 拖拽正确入区直接命中', () async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      env.audio.autoCompleteVoice = true;
      final c = await _make(env, levelId: 'L2');
      addTearDown(c.dispose);
      c.startTrial();
      await flush();
      final p = c.prompt!;
      final zoneRect =
          p.zone == 'basket' ? G2Layout.basketRect : G2Layout.huihuiRect;
      expect(c.dropItem(p.targetIds.first, zoneRect.center),
          G2DropResult.accepted);
      expect(c.state, G2State.s3);
      expect(env.todayEvents.single.result, GameResult.independent);
    });

    test('L4 顺序：先放第二步物品进 S3b，按顺序放两步才正确', () async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      env.audio.autoCompleteVoice = true;
      final c = await _make(env, levelId: 'L4');
      addTearDown(c.dispose);
      c.startTrial();
      await flush();
      final p = c.prompt!;
      expect(p.targetIds.length, 2);
      final first = p.targetIds[0];
      final second = p.targetIds[1];
      final basket = G2Layout.basketRect.center;

      expect(c.dropItem(second, basket), G2DropResult.wrong);
      expect(c.state, G2State.s3b);
      await flush();
      env.scheduler.advance(const Duration(seconds: 3));
      await flush();
      expect(c.state, G2State.s2);

      expect(c.dropItem(first, basket), G2DropResult.placedFirst);
      expect(c.state, G2State.s2);
      expect(c.seqStep, 1);
      expect(c.dropItem(second, basket), G2DropResult.accepted);
      expect(c.state, G2State.s3);
      expect(env.todayEvents.single.stimulus, p.key);
    });

    test('L5 类别题任一目标类别物品正确', () async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      env.audio.autoCompleteVoice = true;
      final c = await _make(env, levelId: 'L5');
      addTearDown(c.dispose);
      c.startTrial();
      await flush();
      final p = c.prompt!;
      expect(p.action, 'category');
      expect(c.dropItem(p.targetIds.first, G2Layout.huihuiRect.center),
          G2DropResult.accepted);
      expect(c.state, G2State.s3);
    });

    test('一轮 4 题完成推进 L2 并写 4 条事件（duration 含等待）', () async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      env.audio.autoCompleteVoice = true;
      var finished = 0;
      final c = await _make(env, onFinished: () => finished++);
      addTearDown(c.dispose);
      c.startTrial();
      await flush();
      for (var i = 0; i < 4; i++) {
        expect(c.state, G2State.s2);
        env.scheduler.advance(const Duration(milliseconds: 1200));
        c.tapItem(c.prompt!.targetIds.first);
        expect(c.state, G2State.s3);
        env.scheduler.advance(const Duration(milliseconds: 1000));
        await flush();
      }
      expect(finished, 1);
      final events = env.todayEvents;
      expect(events.length, 4);
      expect(events.map((e) => e.trial).toList(), [1, 2, 3, 4]);
      expect(events.every((e) => e.durationMs == 1200), isTrue);
      final progress =
          await env.progressStore.load('g2', defaultLevelId: 'L1');
      expect(progress.levelId, 'L2');
    });
  }
  ```

- [ ] **步骤 5：编写 `g2_screen_test.dart`**

  ```dart
  import 'dart:math';

  import 'package:flutter_riverpod/flutter_riverpod.dart';
  import 'package:flutter_test/flutter_test.dart';
  import 'package:material_ui/material_ui.dart';

  import 'package:ai4asd/features/games/core/config/g2_config.dart';
  import 'package:ai4asd/features/games/core/data/game_progress.dart';
  import 'package:ai4asd/features/games/core/games_providers.dart';
  import 'package:ai4asd/features/games/core/lifecycle/game_lifecycle.dart';
  import 'package:ai4asd/features/games/core/stage/game_stage.dart';
  import 'package:ai4asd/features/games/g2/g2_controller.dart';
  import 'package:ai4asd/features/games/g2/g2_screen.dart';

  import '../support/game_test_support.dart';

  void main() {
    testWidgets('g2 屏幕：显示指令/物品/篮子/灰灰，点选正确进入 S3', (tester) async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      env.audio.autoCompleteVoice = true;
      final config = await env.loadConfig('g2') as G2Config;
      final controller = G2Controller(
        config: config,
        level: config.levelById('L1'),
        initialProgress: const GameProgress(levelId: 'L1'),
        scheduler: env.scheduler,
        audio: env.audio,
        dataStore: env.dataStore,
        progressStore: env.progressStore,
        settings: env.settings,
        random: Random(3),
        onRoundFinished: () {},
      );
      addTearDown(controller.dispose);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          gameAssetResolverProvider.overrideWithValue(env.resolver),
        ],
        child: MaterialApp(
          home: GameStage(
            child: G2Screen(
              controller: controller,
              phase: GamePhase.trial,
            ),
          ),
        ),
      ));
      controller.startTrial();
      await flush();
      await tester.pump();
      expect(controller.state, G2State.s2);
      expect(find.byKey(const ValueKey('g2-instruction-text')), findsOneWidget);
      expect(find.byKey(const ValueKey('g2-basket')), findsOneWidget);
      expect(find.byKey(const ValueKey('g2-huihui')), findsOneWidget);
      final target = controller.prompt!.targetIds.first;
      await tester.tap(find.byKey(ValueKey('g2-item-$target')));
      await tester.pump();
      expect(controller.state, G2State.s3);
      expect(env.todayEvents.length, 1);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('g2 屏幕：L2 拖拽物品到目标区命中', (tester) async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      env.audio.autoCompleteVoice = true;
      final config = await env.loadConfig('g2') as G2Config;
      final controller = G2Controller(
        config: config,
        level: config.levelById('L2'),
        initialProgress: const GameProgress(levelId: 'L2'),
        scheduler: env.scheduler,
        audio: env.audio,
        dataStore: env.dataStore,
        progressStore: env.progressStore,
        settings: env.settings,
        random: Random(3),
        onRoundFinished: () {},
      );
      addTearDown(controller.dispose);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          gameAssetResolverProvider.overrideWithValue(env.resolver),
        ],
        child: MaterialApp(
          home: GameStage(
            child: G2Screen(
              controller: controller,
              phase: GamePhase.trial,
            ),
          ),
        ),
      ));
      controller.startTrial();
      await flush();
      await tester.pump();
      final prompt = controller.prompt!;
      final target = prompt.targetIds.first;
      final zoneKey = prompt.zone == 'basket'
          ? const ValueKey('g2-basket')
          : const ValueKey('g2-huihui');
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(ValueKey('g2-item-$target'))),
      );
      await gesture.moveTo(tester.getCenter(find.byKey(zoneKey)));
      await tester.pump();
      await gesture.up();
      await tester.pump();
      expect(controller.state, G2State.s3);
      await tester.pumpWidget(const SizedBox());
    });
  }
  ```

- [ ] **步骤 6：运行测试**

  运行：
  ```powershell
  $env:Path = "E:\flutter\bin;$env:Path"; flutter test test/games/g2_prompt_builder_test.dart test/games/g2_controller_test.dart test/games/g2_screen_test.dart
  ```
  预期：全部 PASS。

- [ ] **步骤 7：Commit**

  ```powershell
  git add lib/features/games/g2 test/games/g2_prompt_builder_test.dart test/games/g2_controller_test.dart test/games/g2_screen_test.dart
  git commit -m "feat(games): g2 听指令小管家指令生成/拖拽判定与界面" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
  ```

---

### 任务 10：g3 泡泡轮流站

**文件：**
- 创建：`lib/features/games/g3/g3_controller.dart`
- 创建：`lib/features/games/g3/g3_screen.dart`
- 测试：`test/games/g3_controller_test.dart`、`g3_screen_test.dart`

- [ ] **步骤 1：创建 `g3_controller.dart`**

  ```dart
  import 'dart:async';
  import 'dart:math' as math;

  import 'package:material_ui/material_ui.dart';

  import '../core/audio/game_audio.dart';
  import '../core/config/g3_config.dart';
  import '../core/config/game_settings.dart';
  import '../core/data/game_data_store.dart';
  import '../core/data/game_event.dart';
  import '../core/data/game_progress.dart';
  import '../core/data/game_progress_store.dart';
  import '../core/lifecycle/game_scheduler.dart';

  enum G3State { idle, waitTurn, spawning, stable, popping }

  /// g3 设计坐标布局。
  class G3Layout {
    static const double motionCenterX = 960;
    static const double bubbleSize = 320;
    static const double bubbleRadius = 160;
    static const double hitRadius = 184; // 160 × 1.15
    static const double spawnCenterY = 1200;
    static const double stableCenterY = 1120; // 顶部边缘越过 80% 线 y=960
    static const double minCenterY = 240; // 顶部留 80 边距（中心 = 80 + 160）
    static const Rect pauseHotspot = Rect.fromLTWH(0, 1080, 240, 120);
  }

  /// g3 泡泡轮流站：T3b 等待轮 → T1 出泡 → T2 有效戳 / T3 无效戳 → 下一回合。
  /// 一轮固定 bubblesPerRound 个泡泡。
  class G3Controller extends ChangeNotifier {
    G3Controller({
      required this.config,
      required this.level,
      required this.initialProgress,
      required this.scheduler,
      required this.audio,
      required this.dataStore,
      required this.progressStore,
      required this.settings,
      required this.onRoundFinished,
      math.Random? random,
    }) : random = random ?? math.Random();

    final G3Config config;
    final G3LevelConfig level;
    final GameProgress initialProgress;
    final GameScheduler scheduler;
    final GameAudio audio;
    final GameDataStore dataStore;
    final GameProgressStore progressStore;
    final GameSettings settings;
    final VoidCallback onRoundFinished;
    final math.Random random;

    static const int _tickMs = 50;

    G3State _state = G3State.idle;
    int _count = 0;
    int _playerIndex = 0;
    int _bubbleAgeMs = 0;
    Offset? _bubbleCenter;
    Offset? _popPosition;
    bool _bubbleStable = false;
    DateTime? _stableAt;
    int _lastNoteIndex = -1;
    int _wobbleToken = 0;
    bool _paused = false;
    bool _disposed = false;
    int _generation = 0;
    GameTimer? _tickTimer;
    GameTimer? _popTimer;
    final List<GameEvent> _roundEvents = [];
    final List<GameTimer> _demoTimers = [];
    bool _demoActive = false;
    bool _demoGhost = false;
    bool _demoPopped = false;
    Offset _demoBubble = const Offset(G3Layout.motionCenterX, 680);

    G3State get state => _state;
    int get count => _count;
    int get playerIndex => _playerIndex;
    Offset? get bubbleCenter => _bubbleCenter;
    Offset? get popPosition => _popPosition;
    bool get bubbleStable => _bubbleStable;
    int get wobbleToken => _wobbleToken;
    bool get paused => _paused;
    bool get demoActive => _demoActive;
    bool get demoGhost => _demoGhost;
    bool get demoPopped => _demoPopped;
    Offset get demoBubble => _demoBubble;
    double get bubbleOpacity {
      if (_state != G3State.spawning) return 1;
      return (_bubbleAgeMs / 200).clamp(0.0, 1.0).toDouble();
    }

    List<G3Player> get activePlayers {
      final players = config.avatars.players;
      if (players.isEmpty) return const [];
      final count = level.avatars.clamp(1, players.length).toInt();
      return players.take(count).toList();
    }

    G3Player? get currentPlayer {
      final players = activePlayers;
      if (players.isEmpty) return null;
      return players[_playerIndex % players.length];
    }

    void startTrial() {
      _count = 0;
      _playerIndex = 0;
      _roundEvents.clear();
      _startTurn();
    }

    void _startTurn() {
      _generation++;
      final generation = _generation;
      _bubbleCenter = null;
      _popPosition = null;
      _bubbleStable = false;
      _stableAt = null;
      _bubbleAgeMs = 0;
      _tickTimer?.cancel();
      _tickTimer = null;
      if (level.waitTurn > 0) {
        _state = G3State.waitTurn;
        notifyListeners();
        _playWaitSong(generation);
      } else {
        _spawnBubble(generation);
      }
    }

    void _playWaitSong(int generation) {
      final started = scheduler.now();
      var done = false;
      GameTimer? fallbackTimer;
      void proceed() {
        if (done || _disposed || generation != _generation) return;
        done = true;
        fallbackTimer?.cancel();
        _spawnBubble(generation);
      }

      unawaited(
        audio.playVoice(config.waitSongVoice, queue: false, interrupt: true).then((_) {
          if (_disposed || generation != _generation) return;
          final elapsed = scheduler.now().difference(started);
          if (elapsed < const Duration(milliseconds: 50)) {
            // 缺失兜底：按 waitSongSeconds 计时。
            fallbackTimer = scheduler.schedule(
              Duration(seconds: config.waitSongSeconds),
              proceed,
            );
          } else {
            proceed();
          }
        }),
      );
    }

    void _spawnBubble(int generation) {
      _state = G3State.spawning;
      _bubbleStable = false;
      _stableAt = null;
      _bubbleAgeMs = 0;
      _bubbleCenter =
          const Offset(G3Layout.motionCenterX, G3Layout.spawnCenterY);
      notifyListeners();
      final player = currentPlayer;
      final voice = player?.turnVoice;
      if (voice != null && voice.isNotEmpty) {
        unawaited(audio.playVoice(voice, queue: false, interrupt: true));
      }
      _startTicks(generation);
    }

    void _startTicks(int generation) {
      _tickTimer?.cancel();
      _tickTimer = scheduler.schedule(const Duration(milliseconds: _tickMs), () {
        if (_disposed || generation != _generation) return;
        if (_state != G3State.spawning && _state != G3State.stable) return;
        _bubbleAgeMs += _tickMs;
        _updateBubble();
        notifyListeners();
        _startTicks(generation);
      });
    }

    void _updateBubble() {
      final age = _bubbleAgeMs / 1000.0;
      final x = G3Layout.motionCenterX +
          level.sway * math.sin(2 * math.pi * age / 2.0);
      final rising = G3Layout.spawnCenterY - level.speed * age;
      final double y;
      if (rising > G3Layout.minCenterY) {
        y = rising;
      } else {
        y = G3Layout.minCenterY + 12 * math.sin(2 * math.pi * age / 1.6);
      }
      _bubbleCenter = Offset(x, y);
      if (!_bubbleStable && y <= G3Layout.stableCenterY) {
        _bubbleStable = true;
        _stableAt = scheduler.now();
        _state = G3State.stable;
      }
    }

    void tapAt(Offset point) {
      if (_paused || _disposed) return;
      final center = _bubbleCenter;
      if (center == null) return;
      if ((point - center).distance > G3Layout.hitRadius) return;
      if (_state == G3State.stable && _bubbleStable) {
        _popBubble();
      } else if (_state == G3State.spawning || _state == G3State.popping) {
        _wobbleToken++;
        notifyListeners();
      }
    }

    int _pickNoteIndex() {
      final length = config.noteSfx.length;
      if (length <= 1) return 0;
      var index = random.nextInt(length);
      if (index == _lastNoteIndex) {
        index = (index + 1) % length;
      }
      return index;
    }

    void _popBubble() {
      final generation = _generation;
      _tickTimer?.cancel();
      _tickTimer = null;
      _state = G3State.popping;
      _popPosition = _bubbleCenter;
      _count++;
      final now = scheduler.now();
      final noteIndex = _pickNoteIndex();
      _lastNoteIndex = noteIndex;
      if (config.noteSfx.isNotEmpty) {
        unawaited(audio.playSfx(config.noteSfx[noteIndex]));
      }
      final duration = _stableAt == null
          ? 0
          : now.difference(_stableAt!).inMilliseconds;
      final event = GameEvent(
        ts: formatGameTimestamp(now),
        game: 'g3',
        level: level.id,
        trial: _count,
        stimulus: 'bubble',
        result: GameResult.independent,
        prompt: 0,
        vocal: false,
        vocalNote: '',
        durationMs: duration < 0 ? 0 : duration,
        giver: '',
        note: '',
      );
      _roundEvents.add(event);
      unawaited(dataStore.appendEvent(event));
      notifyListeners();
      _popTimer?.cancel();
      _popTimer = scheduler.schedule(const Duration(milliseconds: 300), () {
        if (_disposed || generation != _generation) return;
        if (_count >= config.bubblesPerRound) {
          _finishRound();
          return;
        }
        final players = activePlayers;
        if (players.isNotEmpty) {
          _playerIndex = (_playerIndex + 1) % players.length;
        }
        _startTurn();
      });
    }

    void _finishRound() {
      _generation++;
      _state = G3State.idle;
      if (config.celebrationSfx.isNotEmpty) {
        unawaited(audio.playSfx(config.celebrationSfx));
      }
      final updated = settleRoundProgress(
        levelIds: config.levelIds,
        current: GameProgress(
          levelId: level.id,
          streak: initialProgress.streak,
        ),
        roundCompleted: true,
      );
      unawaited(progressStore.save('g3', updated));
      notifyListeners();
      onRoundFinished();
    }

    /// 点灰灰重播当前回合语音（等待轮重播短歌；空则忽略）。
    void replayCurrentVoice() {
      if (_paused || _disposed) return;
      if (_state == G3State.waitTurn) {
        if (config.waitSongVoice.isNotEmpty) {
          unawaited(
              audio.playVoice(config.waitSongVoice, queue: false, interrupt: true));
        }
        return;
      }
      final voice = currentPlayer?.turnVoice;
      if (voice == null || voice.isEmpty) return;
      unawaited(audio.playVoice(voice, queue: false, interrupt: true));
    }

    /// 左下角家长暂停：冻结调度器、音频与动画，保留状态。
    void pause() {
      if (_paused || _disposed) return;
      _paused = true;
      scheduler.pause();
      unawaited(audio.pauseAll());
      notifyListeners();
    }

    void resumeFromPause() {
      if (!_paused || _disposed) return;
      _paused = false;
      scheduler.resume();
      unawaited(audio.resumeAll());
      notifyListeners();
    }

    void startDemo(VoidCallback onDone) {
      cancelDemo();
      _demoActive = true;
      _demoGhost = false;
      _demoPopped = false;
      _demoBubble = const Offset(G3Layout.motionCenterX, 680);
      notifyListeners();
      _demoTimers.add(scheduler.schedule(const Duration(seconds: 1), () {
        if (!_demoActive) return;
        _demoGhost = true;
        notifyListeners();
      }));
      _demoTimers.add(
          scheduler.schedule(const Duration(milliseconds: 1800), () {
        if (!_demoActive) return;
        _demoPopped = true;
        notifyListeners();
      }));
      _demoTimers.add(scheduler.schedule(const Duration(seconds: 5), () {
        if (!_demoActive) return;
        cancelDemo();
        onDone();
      }));
    }

    void cancelDemo() {
      for (final timer in _demoTimers) {
        timer.cancel();
      }
      _demoTimers.clear();
      if (!_demoActive) return;
      _demoActive = false;
      _demoGhost = false;
      _demoPopped = false;
      if (!_disposed) notifyListeners();
    }

    @override
    void dispose() {
      _disposed = true;
      _tickTimer?.cancel();
      _popTimer?.cancel();
      for (final timer in _demoTimers) {
        timer.cancel();
      }
      _demoTimers.clear();
      super.dispose();
    }
  }
  ```

- [ ] **步骤 2：创建 `g3_screen.dart`**

  ```dart
  import 'dart:math';

  import 'package:material_ui/material_ui.dart';

  import '../core/assets/game_asset_image.dart';
  import '../core/assets/huihui_player.dart';
  import '../core/audio/game_audio.dart';
  import '../core/config/g3_config.dart';
  import '../core/config/game_settings.dart';
  import '../core/data/game_data_store.dart';
  import '../core/data/game_progress.dart';
  import '../core/data/game_progress_store.dart';
  import '../core/lifecycle/game_lifecycle.dart';
  import '../core/lifecycle/game_scheduler.dart';
  import '../core/widgets/game_praise_button.dart';
  import '../home/parent_lock.dart';
  import 'g3_controller.dart';

  class G3Runtime implements GameRuntime {
    G3Runtime({
      required G3Config config,
      required G3LevelConfig level,
      required GameProgress initialProgress,
      required GameScheduler scheduler,
      required GameAudio audio,
      required GameDataStore dataStore,
      required GameProgressStore progressStore,
      required GameSettings settings,
      required Random random,
      required VoidCallback onRoundFinished,
    }) : controller = G3Controller(
            config: config,
            level: level,
            initialProgress: initialProgress,
            scheduler: scheduler,
            audio: audio,
            dataStore: dataStore,
            progressStore: progressStore,
            settings: settings,
            random: random,
            onRoundFinished: onRoundFinished,
          );

    final G3Controller controller;

    @override
    Widget buildScene(BuildContext context, GamePhase phase) =>
        G3Screen(controller: controller, phase: phase);

    @override
    void startDemo(VoidCallback onDone) => controller.startDemo(onDone);

    @override
    void cancelDemo() => controller.cancelDemo();

    @override
    void startTrial() => controller.startTrial();

    @override
    void dispose() => controller.dispose();
  }

  class G3Screen extends StatelessWidget {
    const G3Screen({
      super.key,
      required this.controller,
      required this.phase,
    });

    final G3Controller controller;
    final GamePhase phase;

    @override
    Widget build(BuildContext context) {
      return AnimatedBuilder(
        animation: controller,
        builder: (context, _) => _build(context),
      );
    }

    Widget _build(BuildContext context) {
      final c = controller;
      final demo = phase == GamePhase.demo && c.demoActive;
      final players = c.activePlayers;
      final bubbleCenter = demo ? c.demoBubble : c.bubbleCenter;
      final showPop = demo ? c.demoPopped : c.state == G3State.popping;
      final arrow = c.level.cue.contains('arrow');
      return TickerMode(
        enabled: !c.paused,
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (event) {
            if (demo || c.paused) return;
            c.tapAt(event.localPosition);
          },
          child: Stack(
            children: [
              Positioned.fill(
                child: GameAssetImage(
                  ref: c.config.bg,
                  width: 1920,
                  height: 1200,
                  fit: BoxFit.cover,
                ),
              ),
              Positioned(
                left: 0,
                top: 20,
                right: 0,
                height: 230,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < players.length; i++)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: _Avatar(
                          key: ValueKey('g3-avatar-${players[i].name}'),
                          player: players[i],
                          frame: c.config.avatars.frame,
                          active: demo ? i == 0 : i == c.playerIndex,
                          cueArrow: arrow,
                        ),
                      ),
                  ],
                ),
              ),
              if (bubbleCenter != null &&
                  (demo ||
                      c.state == G3State.spawning ||
                      c.state == G3State.stable ||
                      c.state == G3State.popping))
                Positioned(
                  left: bubbleCenter.dx - G3Layout.bubbleSize / 2,
                  top: bubbleCenter.dy - G3Layout.bubbleSize / 2,
                  child: showPop
                      ? GameAssetImage(
                          key: const ValueKey('g3-bubble'),
                          ref: c.config.bubbles.pop,
                          width: G3Layout.bubbleSize,
                          height: G3Layout.bubbleSize,
                        )
                      : Opacity(
                          opacity: demo ? 1.0 : c.bubbleOpacity,
                          child: TweenAnimationBuilder<double>(
                            key: ValueKey('wobble-${c.wobbleToken}'),
                            tween: Tween(begin: 0.0, end: 1.0),
                            duration: const Duration(milliseconds: 250),
                            builder: (_, t, child) => Transform.translate(
                              offset: Offset(
                                  20 * sin(c.wobbleToken > 0 ? t * 2 * pi : 0), 0),
                              child: child,
                            ),
                            child: GameAssetImage(
                              key: const ValueKey('g3-bubble'),
                              ref: c.config.bubbles.full,
                              width: G3Layout.bubbleSize,
                              height: G3Layout.bubbleSize,
                            ),
                          ),
                        ),
                ),
              if (demo && c.demoGhost)
                Positioned(
                  left: G3Layout.motionCenterX + 120,
                  top: c.demoBubble.dy - 40,
                  child: const Icon(
                    Icons.touch_app,
                    key: ValueKey('g3-demo-ghost'),
                    size: 130,
                    color: Color(0xCC5D4037),
                  ),
                ),
              Positioned(
                left: 320,
                right: 320,
                bottom: 36,
                height: 72,
                child: Row(
                  key: const ValueKey('g3-count-bar'),
                  children: [
                    for (var i = 0; i < c.config.bubblesPerRound; i++)
                      Expanded(
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 6),
                          decoration: BoxDecoration(
                            color: i < c.count
                                ? const Color(0xFFFF8A65)
                                : Colors.white.withValues(alpha: 0.35),
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Positioned(
                left: 300,
                top: 950,
                child: GestureDetector(
                  key: const ValueKey('g3-huihui'),
                  onTap: c.replayCurrentVoice,
                  child: const HuihuiPlayer(animId: 'idle', size: 230),
                ),
              ),
              if (!demo)
                ParentGateHotspot(
                  key: const ValueKey('g3-pause-hotspot'),
                  rect: G3Layout.pauseHotspot,
                  ringRadius: 48,
                  onUnlocked: c.pause,
                ),
              if (c.paused)
                Positioned.fill(
                  child: ColoredBox(
                    color: const Color(0xAA000000),
                    child: Center(
                      child: GamePraiseButton(
                        key: const ValueKey('g3-continue'),
                        label: '继续',
                        onTap: c.resumeFromPause,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }
  }

  class _Avatar extends StatelessWidget {
    const _Avatar({
      super.key,
      required this.player,
      required this.frame,
      required this.active,
      required this.cueArrow,
    });

    final G3Player player;
    final String frame;
    final bool active;
    final bool cueArrow;

    @override
    Widget build(BuildContext context) {
      final size = active ? 200.0 : 160.0;
      final photo = player.photo;
      final Widget content;
      if (photo != null && photo.isNotEmpty) {
        content = ClipOval(
          child: GameAssetImage(
            ref: photo,
            width: size,
            height: size,
            fit: BoxFit.cover,
          ),
        );
      } else {
        content = Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: Color(0xFF90CAF9),
          ),
          child: Text(
            player.name,
            style: const TextStyle(
              fontSize: 34,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
        );
      }
      return AnimatedScale(
        scale: active ? 1.12 : 1.0,
        duration: const Duration(milliseconds: 200),
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            content,
            GameAssetImage(ref: frame, width: size + 16, height: size + 16),
            if (active && cueArrow)
              Positioned(
                bottom: -16,
                child: CustomPaint(
                  key: const ValueKey('g3-arrow'),
                  size: const Size(52, 40),
                  painter: _ArrowPainter(),
                ),
              ),
          ],
        ),
      );
    }
  }

  class _ArrowPainter extends CustomPainter {
    @override
    void paint(Canvas canvas, Size size) {
      final paint = Paint()..color = const Color(0xFFFFA000);
      final path = Path()
        ..moveTo(0, 0)
        ..lineTo(size.width, 0)
        ..lineTo(size.width / 2, size.height)
        ..close();
      canvas.drawPath(path, paint);
    }

    @override
    bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
  }
  ```

- [ ] **步骤 3：编写 `g3_controller_test.dart` 与 `g3_screen_test.dart`**

  创建 `test/games/g3_controller_test.dart`：

  ```dart
  import 'dart:math';

  import 'package:flutter_test/flutter_test.dart';

  import 'package:ai4asd/features/games/core/config/g3_config.dart';
  import 'package:ai4asd/features/games/core/data/game_progress.dart';
  import 'package:ai4asd/features/games/g3/g3_controller.dart';

  import '../support/game_test_support.dart';

  Future<G3Controller> _make(
    GameTestEnv env, {
    String levelId = 'L1',
    void Function()? onFinished,
  }) async {
    final config = await env.loadConfig('g3') as G3Config;
    final level = config.levelById(levelId);
    return G3Controller(
      config: config,
      level: level,
      initialProgress: GameProgress(levelId: level.id),
      scheduler: env.scheduler,
      audio: env.audio,
      dataStore: env.dataStore,
      progressStore: env.progressStore,
      settings: env.settings,
      random: Random(3),
      onRoundFinished: onFinished ?? () {},
    );
  }

  void main() {
    test('出泡→稳定→有效戳事件字段；锁定期间点击只晃动无事件', () async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      env.audio.autoCompleteVoice = true;
      final c = await _make(env);
      addTearDown(c.dispose);
      c.startTrial();
      expect(c.state, G3State.spawning);
      expect(c.bubbleCenter, isNotNull);

      env.scheduler.advance(const Duration(milliseconds: 600));
      expect(c.state, G3State.spawning);
      c.tapAt(c.bubbleCenter!);
      expect(c.wobbleToken, 1);
      expect(c.count, 0);
      expect(env.todayEvents, isEmpty);

      env.scheduler.advance(const Duration(milliseconds: 100));
      expect(c.state, G3State.stable);
      expect(c.bubbleCenter!.dy, lessThanOrEqualTo(G3Layout.stableCenterY));
      env.scheduler.advance(const Duration(milliseconds: 200));
      final center = c.bubbleCenter!;
      c.tapAt(center + const Offset(183, 0));
      expect(c.state, G3State.popping);
      expect(c.count, 1);
      final event = env.todayEvents.single;
      expect(event.game, 'g3');
      expect(event.level, 'L1');
      expect(event.trial, 1);
      expect(event.stimulus, 'bubble');
      expect(event.result.name, 'independent');
      expect(event.prompt, 0);
      expect(event.vocal, isFalse);
      expect(event.durationMs, 200);
      expect(event.giver, '');

      c.tapAt(c.popPosition!);
      expect(c.wobbleToken, 2);
      expect(env.todayEvents.length, 1);

      env.scheduler.advance(const Duration(milliseconds: 300));
      await flush();
      expect(c.count, 1);
      expect(c.state, G3State.spawning);
      expect(c.playerIndex, 1);
      expect(env.audio.sfxLog.length, 1);
      expect(env.audio.sfxLog.single, startsWith('sfx_bubble_note_'));
    });

    test('10 个泡泡一轮、2 头像轮流、事件 10 条且过关 L3', () async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      env.audio.autoCompleteVoice = true;
      var finished = 0;
      final c = await _make(env, levelId: 'L2', onFinished: () => finished++);
      addTearDown(c.dispose);
      c.startTrial();
      for (var i = 0; i < 10; i++) {
        expect(c.count, i);
        expect(c.currentPlayer!.name, ['宝宝', '妈妈'][i % 2]);
        env.scheduler.advance(const Duration(milliseconds: 500));
        expect(c.state, G3State.stable);
        c.tapAt(c.bubbleCenter!);
        expect(c.count, i + 1);
        env.scheduler.advance(const Duration(milliseconds: 300));
        await flush();
      }
      expect(finished, 1);
      final events = env.todayEvents;
      expect(events.length, 10);
      expect(events.map((e) => e.trial).toList(),
          [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]);
      expect(events.every((e) => e.stimulus == 'bubble'), isTrue);
      final notes = env.audio.sfxLog
          .where((ref) => ref.startsWith('sfx_bubble_note_'))
          .toList();
      expect(notes.length, 10);
      for (var i = 1; i < notes.length; i++) {
        expect(notes[i], isNot(notes[i - 1]));
      }
      expect(env.audio.sfxLog, contains('sfx_firework.wav'));
      final progress =
          await env.progressStore.load('g3', defaultLevelId: 'L1');
      expect(progress.levelId, 'L3');
    });

    test('L3 等待轮短歌锁输入，L4 三名头像依次轮换', () async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      final c = await _make(env, levelId: 'L4');
      addTearDown(c.dispose);
      expect(c.activePlayers.map((p) => p.name).toList(),
          ['宝宝', '妈妈', '爸爸']);
      c.startTrial();
      expect(c.state, G3State.waitTurn);
      expect(env.audio.voiceLog.last, 'voice_g3_song.wav');
      env.scheduler.advance(const Duration(seconds: 3));
      await flush();
      expect(c.state, G3State.waitTurn);
      c.tapAt(const Offset(960, 600));
      expect(env.todayEvents, isEmpty);
      expect(c.count, 0);

      env.audio.completeNextVoice();
      await flush();
      expect(c.state, G3State.spawning);
      env.scheduler.advance(const Duration(milliseconds: 500));
      expect(c.state, G3State.stable);
      c.tapAt(c.bubbleCenter!);
      env.scheduler.advance(const Duration(milliseconds: 300));
      await flush();
      expect(c.playerIndex, 1);
      expect(c.state, G3State.waitTurn);

      env.scheduler.advance(const Duration(seconds: 1));
      env.audio.completeNextVoice();
      await flush();
      env.scheduler.advance(const Duration(milliseconds: 500));
      c.tapAt(c.bubbleCenter!);
      env.scheduler.advance(const Duration(milliseconds: 300));
      await flush();
      expect(c.playerIndex, 2);
      expect(c.currentPlayer!.name, '爸爸');
    });

    test('命中半径 184（184 命中，185 忽略）', () async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      env.audio.autoCompleteVoice = true;
      final c = await _make(env);
      addTearDown(c.dispose);
      c.startTrial();
      env.scheduler.advance(const Duration(milliseconds: 700));
      expect(c.state, G3State.stable);
      final center = c.bubbleCenter!;
      c.tapAt(center + const Offset(185, 0));
      expect(c.count, 0);
      expect(c.state, G3State.stable);
      c.tapAt(center + const Offset(184, 0));
      expect(c.count, 1);
      expect(c.state, G3State.popping);
    });

    test('家长暂停/恢复保持状态并调用音频暂停恢复', () async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      env.audio.autoCompleteVoice = true;
      final c = await _make(env);
      addTearDown(c.dispose);
      c.startTrial();
      env.scheduler.advance(const Duration(milliseconds: 700));
      expect(c.state, G3State.stable);
      c.pause();
      expect(c.paused, isTrue);
      expect(env.audio.pauseAllCalls, 1);
      final frozen = c.bubbleCenter;
      env.scheduler.advance(const Duration(seconds: 5));
      expect(c.bubbleCenter, frozen);
      expect(c.state, G3State.stable);
      c.resumeFromPause();
      expect(c.paused, isFalse);
      expect(env.audio.resumeAllCalls, 1);
      env.scheduler.advance(const Duration(milliseconds: 200));
      c.tapAt(c.bubbleCenter!);
      expect(c.count, 1);
    });

    test('点灰灰重听：等待轮重播短歌，turnVoice 为空忽略', () async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      final c = await _make(env, levelId: 'L3');
      addTearDown(c.dispose);
      c.startTrial();
      expect(c.state, G3State.waitTurn);
      final before = env.audio.voiceLog.length;
      c.replayCurrentVoice();
      expect(env.audio.voiceLog.length, before + 1);
      expect(env.audio.voiceLog.last, 'voice_g3_song.wav');
      env.scheduler.advance(const Duration(seconds: 1));
      env.audio.completeNextVoice();
      await flush();
      expect(c.state, G3State.spawning);
      final afterSpawn = env.audio.voiceLog.length;
      c.replayCurrentVoice();
      expect(env.audio.voiceLog.length, afterSpawn);
    });
  }
  ```

  创建 `test/games/g3_screen_test.dart`：

  ```dart
  import 'dart:math';

  import 'package:flutter_riverpod/flutter_riverpod.dart';
  import 'package:flutter_test/flutter_test.dart';
  import 'package:material_ui/material_ui.dart';

  import 'package:ai4asd/features/games/core/config/g3_config.dart';
  import 'package:ai4asd/features/games/core/data/game_progress.dart';
  import 'package:ai4asd/features/games/core/games_providers.dart';
  import 'package:ai4asd/features/games/core/lifecycle/game_lifecycle.dart';
  import 'package:ai4asd/features/games/core/stage/game_stage.dart';
  import 'package:ai4asd/features/games/g3/g3_controller.dart';
  import 'package:ai4asd/features/games/g3/g3_screen.dart';

  import '../support/game_test_support.dart';

  void main() {
    testWidgets('g3 屏幕：头像/计数条/泡泡渲染，点泡泡爆裂，暂停显示继续',
        (tester) async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      env.audio.autoCompleteVoice = true;
      final config = await env.loadConfig('g3') as G3Config;
      final controller = G3Controller(
        config: config,
        level: config.levelById('L1'),
        initialProgress: const GameProgress(levelId: 'L1'),
        scheduler: env.scheduler,
        audio: env.audio,
        dataStore: env.dataStore,
        progressStore: env.progressStore,
        settings: env.settings,
        random: Random(3),
        onRoundFinished: () {},
      );
      addTearDown(controller.dispose);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          gameAssetResolverProvider.overrideWithValue(env.resolver),
          gameSchedulerProvider.overrideWithValue(env.scheduler),
          gameAudioProvider.overrideWithValue(env.audio),
        ],
        child: MaterialApp(
          home: GameStage(
            child: G3Screen(
              controller: controller,
              phase: GamePhase.trial,
            ),
          ),
        ),
      ));
      controller.startTrial();
      env.scheduler.advance(const Duration(milliseconds: 700));
      await tester.pump();
      expect(find.byKey(const ValueKey('g3-avatar-宝宝')), findsOneWidget);
      expect(find.byKey(const ValueKey('g3-count-bar')), findsOneWidget);
      expect(find.byKey(const ValueKey('g3-bubble')), findsOneWidget);
      expect(controller.state, G3State.stable);

      await tester.tapAt(tester.getCenter(find.byKey(const ValueKey('g3-bubble'))));
      await tester.pump();
      expect(controller.state, G3State.popping);
      expect(env.todayEvents.length, 1);

      env.scheduler.advance(const Duration(milliseconds: 300));
      await tester.pump();
      expect(controller.state, G3State.spawning);

      controller.pause();
      await tester.pump();
      expect(find.byKey(const ValueKey('g3-continue')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('g3-continue')));
      await tester.pump();
      expect(controller.paused, isFalse);
      await tester.pumpWidget(const SizedBox());
    });
  }
  ```

- [ ] **步骤 4：运行测试**

  运行：
  ```powershell
  $env:Path = "E:\flutter\bin;$env:Path"; flutter test test/games/g3_controller_test.dart test/games/g3_screen_test.dart
  ```
  预期：全部 PASS。

- [ ] **步骤 5：Commit**

  ```powershell
  git add lib/features/games/g3 test/games/g3_controller_test.dart test/games/g3_screen_test.dart
  git commit -m "feat(games): g3 泡泡轮流站回合/等待轮/无效戳与暂停" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
  ```

---

### 任务 11：g4 照顾灰灰

**文件：**
- 创建：`lib/features/games/g4/g4_controller.dart`
- 创建：`lib/features/games/g4/g4_screen.dart`
- 测试：`test/games/g4_controller_test.dart`、`g4_screen_test.dart`

- [ ] **步骤 1：创建 `g4_controller.dart`**

  ```dart
  import 'dart:async';
  import 'dart:math';

  import 'package:material_ui/material_ui.dart';

  import '../core/audio/game_audio.dart';
  import '../core/config/g4_config.dart';
  import '../core/config/game_settings.dart';
  import '../core/data/game_data_store.dart';
  import '../core/data/game_event.dart';
  import '../core/data/game_progress.dart';
  import '../core/data/game_progress_store.dart';
  import '../core/lifecycle/game_scheduler.dart';
  import '../core/stage/game_stage.dart';

  enum G4Step { select, cut, cook, blow, feed, done }

  /// g4 设计坐标布局与判定参数（表 15 参数量级）。
  class G4Layout {
    static const Rect foodCardRect = Rect.fromLTWH(780, 360, 360, 360);
    static const Rect huihuiRect = Rect.fromLTWH(1392, 300, 480, 480);
    static const Rect potStartRect = Rect.fromLTWH(360, 560, 300, 300);
    static const Rect stoveRect = Rect.fromLTWH(1020, 560, 320, 320);
    static const double cutLineHalfLength = 144; // 卡宽 80% = 288
    static const double cutBandHalfWidth = 40;
    static const double minCutTravel = 230.4; // 288 × 0.8
    static const Rect blowAreaRect = Rect.fromLTWH(760, 360, 400, 400);

    static Rect huihuiMouthRect() {
      final h = huihuiRect;
      final cx = h.center.dx;
      final base = Rect.fromLTRB(
        cx - h.width * 0.35,
        h.top + h.height * 0.10,
        cx + h.width * 0.35,
        h.top + h.height * 0.50,
      );
      return inflateByPercent(base, 0.20);
    }
  }

  /// g4 照顾灰灰：五步固定流程 选食物→切食物→煮一煮→吹一吹→喂灰灰。
  class G4Controller extends ChangeNotifier {
    G4Controller({
      required this.config,
      required this.level,
      required this.initialProgress,
      required this.scheduler,
      required this.audio,
      required this.dataStore,
      required this.progressStore,
      required this.settings,
      required this.onRoundFinished,
      Random? random,
    }) : random = random ?? Random();

    final G4Config config;
    final G4LevelConfig level;
    final GameProgress initialProgress;
    final GameScheduler scheduler;
    final GameAudio audio;
    final GameDataStore dataStore;
    final GameProgressStore progressStore;
    final GameSettings settings;
    final VoidCallback onRoundFinished;
    final Random random;

    G4Step _step = G4Step.select;
    G4Food? _selectedFood;
    G4Food? _targetFood;
    bool _step1Wrong = false;
    bool _transitioning = false;
    DateTime? _stepStartAt;
    final List<GameEvent> _roundEvents = [];
    bool _disposed = false;
    int _generation = 0;
    int _wobbleTargetToken = 0;
    int _reboundToken = 0;
    int _step1HintToken = 0;
    bool _cutting = false;
    final List<Offset> _cutSamples = [];
    double _cutTravel = 0;
    bool _cooking = false;
    bool _potSnapped = false;
    int _boilElapsedMs = 0;
    bool _blowing = false;
    int _blowMs = 0;
    bool _feedCelebrating = false;
    GameTimer? _transitionTimer;
    GameTimer? _boilTimer;
    GameTimer? _blowTimer;
    final List<GameTimer> _demoTimers = [];
    bool _demoActive = false;
    int _demoFlowIndex = 0;
    bool _demoFoodPulse = false;

    G4Step get step => _step;
    int get stepNumber => _step.index + 1;
    G4Food? get selectedFood => _selectedFood;
    String? get targetFoodId => _targetFood?.id;
    bool get step1WrongOccurred => _step1Wrong;
    bool get transitioning => _transitioning;
    bool get cutting => _cutting;
    bool get cooking => _cooking;
    bool get potSnapped => _potSnapped;
    double get boilProgress {
      final total = config.boilSeconds * 1000;
      if (total <= 0) return 1;
      return (_boilElapsedMs / total).clamp(0.0, 1.0).toDouble();
    }

    bool get blowing => _blowing;
    double get blowProgress {
      if (config.blowHoldMs <= 0) return 1;
      return (_blowMs / config.blowHoldMs).clamp(0.0, 1.0).toDouble();
    }

    bool get feedCelebrating => _feedCelebrating;
    int get wobbleTargetToken => _wobbleTargetToken;
    int get reboundToken => _reboundToken;
    int get step1HintToken => _step1HintToken;
    bool get step1CueVisible =>
        level.mode == 'listen_choose_step1' && level.step1Cue;
    bool get showFlowChart =>
        level.flowChart == 'on' ||
        (level.flowChart == 'half_then_off' && _step.index <= 1);
    bool get demoActive => _demoActive;
    int get demoFlowIndex => _demoFlowIndex;
    bool get demoFoodPulse => _demoFoodPulse;

    void startTrial() {
      _roundEvents.clear();
      _selectedFood = null;
      _step1Wrong = false;
      _feedCelebrating = false;
      _targetFood = level.mode == 'listen_choose_step1' && config.foods.isNotEmpty
          ? config.foods[random.nextInt(config.foods.length)]
          : null;
      _step = G4Step.select;
      _enterStep();
    }

    void _enterStep() {
      _generation++;
      _stepStartAt = scheduler.now();
      _transitioning = false;
      _cutting = false;
      _cutSamples.clear();
      _cutTravel = 0;
      _boilTimer?.cancel();
      _boilTimer = null;
      _boilElapsedMs = 0;
      _potSnapped = false;
      _cooking = false;
      _blowTimer?.cancel();
      _blowTimer = null;
      _blowMs = 0;
      _blowing = false;
      notifyListeners();
    }

    void selectFood(String foodId) {
      if (_transitioning || _step != G4Step.select) return;
      final food = config.foodById(foodId);
      if (food == null) return;
      if (level.mode == 'listen_choose_step1' &&
          _targetFood != null &&
          food.id != _targetFood!.id) {
        _step1Wrong = true;
        _wobbleTargetToken++;
        notifyListeners();
        return;
      }
      _selectedFood = food;
      unawaited(audio.playSfx(config.sfx['select'] ?? 'sfx_ding.wav'));
      final prompted = level.mode == 'listen_choose_step1' && _step1Wrong;
      _completeStep(prompted: prompted, promptLevel: prompted ? 1 : 0);
    }

    /// L1 单步简化：步骤 2–5 点主目标区域即完成。
    void singleTapStep() {
      if (level.mode != 'single_click_all' || _transitioning) return;
      switch (_step) {
        case G4Step.select:
          break;
        case G4Step.cut:
          unawaited(audio.playSfx(config.sfx['cut'] ?? 'sfx_cut.wav'));
          _completeStep();
          break;
        case G4Step.cook:
          unawaited(audio.playSfx(config.sfx['boil'] ?? 'sfx_boil.wav'));
          _completeStep();
          break;
        case G4Step.blow:
          unawaited(audio.playSfx(config.sfx['blow'] ?? 'sfx_blow.wav'));
          _completeStep();
          break;
        case G4Step.feed:
          _completeStep();
          break;
        case G4Step.done:
          break;
      }
    }

    void beginCutDrag(Offset point) {
      if (_transitioning ||
          _step != G4Step.cut ||
          level.mode == 'single_click_all') {
        return;
      }
      _cutting = true;
      _cutSamples.clear();
      _cutTravel = 0;
      _cutSamples.add(point);
      notifyListeners();
    }

    void updateCutDrag(Offset point) {
      if (!_cutting || _transitioning || _step != G4Step.cut) return;
      if (_cutSamples.isNotEmpty) {
        _cutTravel += (point - _cutSamples.last).distance;
      }
      _cutSamples.add(point);
      notifyListeners();
    }

    void endCutDrag() {
      if (!_cutting || _transitioning || _step != G4Step.cut) return;
      _cutting = false;
      final success = _cutCriteriaMet();
      _cutSamples.clear();
      _cutTravel = 0;
      if (success) {
        unawaited(audio.playSfx(config.sfx['cut'] ?? 'sfx_cut.wav'));
        _completeStep();
      } else {
        notifyListeners();
      }
    }

    bool _cutCriteriaMet() {
      if (_cutSamples.length < 2) return false;
      if (_cutTravel < G4Layout.minCutTravel) return false;
      final center = G4Layout.foodCardRect.center;
      final x0 = center.dx - G4Layout.cutLineHalfLength;
      final x1 = center.dx + G4Layout.cutLineHalfLength;
      var inBand = 0;
      for (final sample in _cutSamples) {
        final inRange = sample.dx >= x0 && sample.dx <= x1;
        final vertical =
            (sample.dy - center.dy).abs() <= G4Layout.cutBandHalfWidth;
        if (inRange && vertical) inBand++;
      }
      return inBand * 5 >= _cutSamples.length * 4; // ≥80%
    }

    void endPotDrop(Offset center) {
      if (_transitioning ||
          _step != G4Step.cook ||
          level.mode == 'single_click_all' ||
          _cooking) {
        return;
      }
      if (!inflateByPercent(G4Layout.stoveRect, 0.20).contains(center)) {
        _reboundToken++;
        notifyListeners();
        return;
      }
      _potSnapped = true;
      _cooking = true;
      _boilElapsedMs = 0;
      notifyListeners();
      _startBoilTicker();
    }

    void _startBoilTicker() {
      _generation++;
      final generation = _generation;
      _boilTimer?.cancel();
      const tickMs = 50;
      void tick() {
        if (_disposed ||
            generation != _generation ||
            _step != G4Step.cook ||
            !_cooking) {
          return;
        }
        _boilElapsedMs += tickMs;
        final totalMs = config.boilSeconds * 1000;
        if (_boilElapsedMs >= totalMs) {
          _boilElapsedMs = totalMs;
          unawaited(audio.playSfx(config.sfx['boil'] ?? 'sfx_boil.wav'));
          _completeStep();
          return;
        }
        notifyListeners();
        _boilTimer =
            scheduler.schedule(const Duration(milliseconds: tickMs), tick);
      }

      _boilTimer =
          scheduler.schedule(const Duration(milliseconds: tickMs), tick);
    }

    void startBlowHold() {
      if (_transitioning ||
          _step != G4Step.blow ||
          level.mode == 'single_click_all' ||
          _blowing) {
        return;
      }
      _blowing = true;
      notifyListeners();
      _blowTimer?.cancel();
      _blowTimer =
          scheduler.schedule(const Duration(milliseconds: 50), _onBlowTick);
    }

    void stopBlowHold() {
      if (!_blowing) return;
      _blowing = false;
      notifyListeners();
    }

    void _onBlowTick() {
      if (_disposed || _step != G4Step.blow || _transitioning) return;
      const tickMs = 50;
      if (_blowing) {
        _blowMs += tickMs;
        if (_blowMs >= config.blowHoldMs) {
          _blowMs = config.blowHoldMs;
          _blowing = false;
          notifyListeners();
          unawaited(audio.playSfx(config.sfx['blow'] ?? 'sfx_blow.wav'));
          _completeStep();
          return;
        }
      } else {
        _blowMs -= tickMs ~/ 2; // 0.5 倍速度回落
        if (_blowMs < 0) _blowMs = 0;
      }
      notifyListeners();
      if (_blowing || _blowMs > 0) {
        _blowTimer = scheduler.schedule(
          const Duration(milliseconds: tickMs),
          _onBlowTick,
        );
      }
    }

    void endFeedDrop(Offset center) {
      if (_transitioning ||
          _step != G4Step.feed ||
          level.mode == 'single_click_all') {
        return;
      }
      if (!G4Layout.huihuiMouthRect().contains(center)) {
        _reboundToken++;
        notifyListeners();
        return;
      }
      _completeStep();
    }

    void tapHuihui() {
      if (level.mode == 'listen_choose_step1' && _step == G4Step.select) {
        _wobbleTargetToken++;
        _step1HintToken++;
        notifyListeners();
      }
    }

    void _completeStep({bool prompted = false, int promptLevel = 0}) {
      if (_transitioning) return;
      final completed = _step;
      if (completed == G4Step.done) return;
      final now = scheduler.now();
      _writeStepEvent(
        completed,
        now,
        prompted: prompted,
        promptLevel: promptLevel,
      );
      _transitioning = true;
      _generation++;
      final generation = _generation;
      if (completed == G4Step.feed) {
        _feedCelebrating = true;
        unawaited(audio.playSfx(config.sfx['chomp'] ?? 'sfx_chomp.wav'));
        unawaited(audio.playSfx(config.sfx['purr'] ?? 'sfx_purr.wav'));
        unawaited(audio.playSfx(config.sfx['heartBubble'] ?? 'sfx_heart.wav'));
        _step = G4Step.done;
        _transitioning = false;
        notifyListeners();
        _finishRound();
        return;
      }
      final next = G4Step.values[completed.index + 1];
      if (completed == G4Step.select) {
        _transitionTimer?.cancel();
        _transitionTimer = scheduler.schedule(
          const Duration(milliseconds: 400),
          () {
            if (_disposed || generation != _generation) return;
            _transitioning = false;
            _step = next;
            _enterStep();
          },
        );
        notifyListeners();
      } else {
        _transitioning = false;
        _step = next;
        _enterStep();
      }
    }

    void _writeStepEvent(
      G4Step step,
      DateTime now, {
      required bool prompted,
      required int promptLevel,
    }) {
      final event = GameEvent(
        ts: formatGameTimestamp(now),
        game: 'g4',
        level: level.id,
        trial: step.index + 1,
        stimulus: _stimulusFor(step),
        result: prompted ? GameResult.prompted : GameResult.independent,
        prompt: promptLevel,
        vocal: false,
        vocalNote: '',
        durationMs: now.difference(_stepStartAt!).inMilliseconds,
        giver: '',
        note: '',
      );
      _roundEvents.add(event);
      unawaited(dataStore.appendEvent(event));
    }

    String _stimulusFor(G4Step step) {
      switch (step) {
        case G4Step.select:
          return 'select';
        case G4Step.cut:
          return 'cut';
        case G4Step.cook:
          return 'cook';
        case G4Step.blow:
          return 'blow';
        case G4Step.feed:
          return 'feed';
        case G4Step.done:
          return '';
      }
    }

    void _finishRound() {
      _generation++;
      final updated = settleRoundProgress(
        levelIds: config.levelIds,
        current: GameProgress(
          levelId: level.id,
          streak: initialProgress.streak,
        ),
        roundCompleted: true,
      );
      unawaited(progressStore.save('g4', updated));
      onRoundFinished();
    }

    void startDemo(VoidCallback onDone) {
      cancelDemo();
      _demoActive = true;
      _demoFlowIndex = 0;
      _demoFoodPulse = false;
      notifyListeners();
      for (var i = 1; i < 5; i++) {
        _demoTimers.add(scheduler.schedule(Duration(milliseconds: 800 * i), () {
          if (!_demoActive) return;
          _demoFlowIndex = i;
          notifyListeners();
        }));
      }
      _demoTimers.add(
          scheduler.schedule(const Duration(milliseconds: 4000), () {
        if (!_demoActive) return;
        _demoFoodPulse = true;
        notifyListeners();
      }));
      _demoTimers.add(scheduler.schedule(const Duration(seconds: 5), () {
        if (!_demoActive) return;
        cancelDemo();
        onDone();
      }));
    }

    void cancelDemo() {
      for (final timer in _demoTimers) {
        timer.cancel();
      }
      _demoTimers.clear();
      if (!_demoActive) return;
      _demoActive = false;
      _demoFlowIndex = 0;
      _demoFoodPulse = false;
      if (!_disposed) notifyListeners();
    }

    @override
    void dispose() {
      _disposed = true;
      _transitionTimer?.cancel();
      _boilTimer?.cancel();
      _blowTimer?.cancel();
      for (final timer in _demoTimers) {
        timer.cancel();
      }
      _demoTimers.clear();
      super.dispose();
    }
  }
  ```

- [ ] **步骤 2：创建 `g4_screen.dart`**

  ```dart
  import 'dart:math' as math;

  import 'package:material_ui/material_ui.dart';

  import '../core/assets/game_asset_image.dart';
  import '../core/assets/huihui_player.dart';
  import '../core/audio/game_audio.dart';
  import '../core/config/g4_config.dart';
  import '../core/config/game_settings.dart';
  import '../core/data/game_data_store.dart';
  import '../core/data/game_progress.dart';
  import '../core/data/game_progress_store.dart';
  import '../core/lifecycle/game_lifecycle.dart';
  import '../core/lifecycle/game_scheduler.dart';
  import 'g4_controller.dart';

  class G4Runtime implements GameRuntime {
    G4Runtime({
      required G4Config config,
      required G4LevelConfig level,
      required GameProgress initialProgress,
      required GameScheduler scheduler,
      required GameAudio audio,
      required GameDataStore dataStore,
      required GameProgressStore progressStore,
      required GameSettings settings,
      required math.Random random,
      required VoidCallback onRoundFinished,
    }) : controller = G4Controller(
            config: config,
            level: level,
            initialProgress: initialProgress,
            scheduler: scheduler,
            audio: audio,
            dataStore: dataStore,
            progressStore: progressStore,
            settings: settings,
            random: random,
            onRoundFinished: onRoundFinished,
          );

    final G4Controller controller;

    @override
    Widget buildScene(BuildContext context, GamePhase phase) =>
        G4Screen(controller: controller, phase: phase);

    @override
    void startDemo(VoidCallback onDone) => controller.startDemo(onDone);

    @override
    void cancelDemo() => controller.cancelDemo();

    @override
    void startTrial() => controller.startTrial();

    @override
    void dispose() => controller.dispose();
  }

  class G4Screen extends StatefulWidget {
    const G4Screen({
      super.key,
      required this.controller,
      required this.phase,
    });

    final G4Controller controller;
    final GamePhase phase;

    @override
    State<G4Screen> createState() => _G4ScreenState();
  }

  class _G4ScreenState extends State<G4Screen> {
    Offset _potDragDelta = Offset.zero;
    Offset? _potReboundFrom;
    Offset _feedDragDelta = Offset.zero;
    Offset? _feedReboundFrom;

    G4Controller get c => widget.controller;

    @override
    Widget build(BuildContext context) {
      return AnimatedBuilder(
        animation: c,
        builder: (context, _) => _buildScene(context),
      );
    }

    Widget _buildScene(BuildContext context) {
      final demo = widget.phase == GamePhase.demo && c.demoActive;
      final showFlow = demo || c.showFlowChart;
      return Stack(
        children: [
          Positioned.fill(
            child: GameAssetImage(
              ref: c.config.bg,
              width: 1920,
              height: 1200,
              fit: BoxFit.cover,
            ),
          ),
          Positioned.fromRect(
            rect: G4Layout.huihuiRect,
            child: GestureDetector(
              key: const ValueKey('g4-huihui'),
              onTap: c.tapHuihui,
              child: HuihuiPlayer(
                animId: c.feedCelebrating ? 'eat' : 'idle',
                size: 480,
              ),
            ),
          ),
          if (showFlow)
            Positioned(
              left: 0,
              top: 0,
              right: 0,
              height: 120,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < c.config.flowIcons.length; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: Opacity(
                        opacity: demo
                            ? (i <= c.demoFlowIndex ? 1.0 : 0.35)
                            : (i <= c.step.index ? 1.0 : 0.35),
                        child: Transform.scale(
                          scale: demo
                              ? (i == c.demoFlowIndex ? 1.15 : 1.0)
                              : (i == c.step.index ? 1.15 : 1.0),
                          child: GameAssetImage(
                            key: ValueKey(
                                'g4-flow-${c.config.flowIcons[i].step}'),
                            ref: c.config.flowIcons[i].icon,
                            width: 96,
                            height: 96,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          if (demo) ..._demoScene() else ..._stepScene(),
        ],
      );
    }

    List<Widget> _demoScene() {
      return [
        ..._foodCards(
          pulseId: c.demoFoodPulse && c.config.foods.isNotEmpty
              ? c.config.foods.first.id
              : null,
          onTap: null,
        ),
      ];
    }

    List<Widget> _stepScene() {
      switch (c.step) {
        case G4Step.select:
          return _selectScene();
        case G4Step.cut:
          return _cutScene();
        case G4Step.cook:
          return _cookScene();
        case G4Step.blow:
          return _blowScene();
        case G4Step.feed:
          return _feedScene();
        case G4Step.done:
          return const [];
      }
    }

    List<Widget> _foodCards({
      required String? pulseId,
      required void Function(String foodId)? onTap,
    }) {
      final foods = c.config.foods;
      if (foods.isEmpty) return const [];
      const size = 360.0;
      const gap = 60.0;
      final total = foods.length * size + (foods.length - 1) * gap;
      final left = (1920 - total) / 2;
      final targetId = c.step1CueVisible ? c.targetFoodId : null;
      return [
        for (var i = 0; i < foods.length; i++)
          Positioned(
            left: left + i * (size + gap),
            top: 360,
            width: size,
            height: size,
            child: _Shake(
              token: targetId == foods[i].id ? c.wobbleTargetToken : 0,
              child: AnimatedScale(
                scale: pulseId == foods[i].id ||
                        (targetId == foods[i].id && c.step == G4Step.select)
                    ? 1.1
                    : 1.0,
                duration: const Duration(milliseconds: 200),
                child: GestureDetector(
                  key: ValueKey('g4-food-${foods[i].id}'),
                  onTap: onTap == null ? null : () => onTap(foods[i].id),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(28),
                      boxShadow: targetId == foods[i].id
                          ? const [
                              BoxShadow(
                                color: Color(0x88FFC107),
                                blurRadius: 48,
                                spreadRadius: 12,
                              ),
                            ]
                          : const [],
                    ),
                    child: GameAssetImage(
                      ref: foods[i].photo,
                      width: size,
                      height: size,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ];
    }

    List<Widget> _selectScene() {
      final target = c.step1CueVisible && c.targetFoodId != null
          ? c.config.foodById(c.targetFoodId!)
          : null;
      return [
        ..._foodCards(
          pulseId: null,
          onTap: (id) => c.selectFood(id),
        ),
        if (target != null)
          Positioned(
            left: 560,
            top: 250,
            width: 800,
            height: 100,
            child: Center(
              child: Text(
                '选${target.label}',
                key: const ValueKey('g4-step1-text'),
                style: const TextStyle(
                  fontSize: 64,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF5D4037),
                ),
              ),
            ),
          ),
      ];
    }

    List<Widget> _cutScene() {
      final food = c.selectedFood ?? (c.config.foods.isEmpty ? null : c.config.foods.first);
      if (food == null) return const [];
      final l1 = c.level.mode == 'single_click_all';
      return [
        Positioned.fromRect(
          rect: G4Layout.foodCardRect,
          child: GameAssetImage(
            ref: food.photo,
            width: G4Layout.foodCardRect.width,
            height: G4Layout.foodCardRect.height,
          ),
        ),
        if (!l1)
          Positioned.fromRect(
            rect: G4Layout.foodCardRect.inflate(60),
            child: CustomPaint(
              key: const ValueKey('g4-cut-line'),
              painter: _DashedLinePainter(
                y: 240,
                left: 96,
                right: 384,
              ),
            ),
          ),
        Positioned.fill(
          child: GestureDetector(
            key: const ValueKey('g4-cut-area'),
            behavior: HitTestBehavior.opaque,
            onTap: l1 ? c.singleTapStep : null,
            onPanStart: l1 ? null : (d) => c.beginCutDrag(d.localPosition),
            onPanUpdate: l1 ? null : (d) => c.updateCutDrag(d.localPosition),
            onPanEnd: l1 ? null : (_) => c.endCutDrag(),
            onPanCancel: l1 ? null : c.endCutDrag,
          ),
        ),
      ];
    }

    List<Widget> _cookScene() {
      final l1 = c.level.mode == 'single_click_all';
      final snapped = c.potSnapped || c.cooking;
      final potTopLeft = snapped
          ? Offset(
              G4Layout.stoveRect.center.dx - 150,
              G4Layout.stoveRect.center.dy - 150,
            )
          : G4Layout.potStartRect.topLeft + _potDragDelta;
      Widget pot = GestureDetector(
        key: const ValueKey('g4-pot'),
        onPanStart: l1
            ? null
            : (_) {
                setState(() {
                  _potReboundFrom = null;
                });
              },
        onPanUpdate: l1
            ? null
            : (d) => setState(() => _potDragDelta += d.delta),
        onPanEnd: l1
            ? null
            : (_) {
                final center = G4Layout.potStartRect.center + _potDragDelta;
                final delta = _potDragDelta;
                final before = c.reboundToken;
                setState(() {
                  _potDragDelta = Offset.zero;
                });
                c.endPotDrop(center);
                if (c.reboundToken != before) {
                  setState(() => _potReboundFrom = delta);
                }
              },
        child: GameAssetImage(
          ref: c.config.tools.pot,
          width: 300,
          height: 300,
        ),
      );
      if (_potReboundFrom != null) {
        pot = TweenAnimationBuilder<Offset>(
          key: ValueKey('pot-rebound-${c.reboundToken}'),
          tween: Tween(begin: _potReboundFrom, end: Offset.zero),
          duration: const Duration(milliseconds: 300),
          onEnd: () {
            if (mounted) setState(() => _potReboundFrom = null);
          },
          builder: (_, delta, child) =>
              Transform.translate(offset: delta, child: child),
          child: pot,
        );
      }
      return [
        Positioned.fromRect(
          rect: G4Layout.stoveRect,
          child: GameAssetImage(
            key: const ValueKey('g4-stove'),
            ref: c.config.tools.stove,
            width: G4Layout.stoveRect.width,
            height: G4Layout.stoveRect.height,
          ),
        ),
        if (!snapped)
          Positioned(
            left: potTopLeft.dx,
            top: potTopLeft.dy,
            child: pot,
          )
        else
          Positioned(
            left: G4Layout.stoveRect.center.dx - 150,
            top: G4Layout.stoveRect.center.dy - 150,
            child: GameAssetImage(
              key: const ValueKey('g4-pot'),
              ref: c.config.tools.pot,
              width: 300,
              height: 300,
            ),
          ),
        if (c.cooking)
          Positioned(
            left: 720,
            top: 920,
            width: 480,
            height: 64,
            child: Stack(
              key: const ValueKey('g4-boil-progress'),
              fit: StackFit.expand,
              children: [
                GameAssetImage(
                  ref: c.config.progress.barTrack,
                  width: 480,
                  height: 64,
                ),
                ClipRect(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    widthFactor: c.boilProgress,
                    child: GameAssetImage(
                      ref: c.config.progress.barFill,
                      width: 480,
                      height: 64,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (l1)
          Positioned.fill(
            child: GestureDetector(
              key: const ValueKey('g4-cook-area'),
              behavior: HitTestBehavior.opaque,
              onTap: c.singleTapStep,
            ),
          ),
      ];
    }

    List<Widget> _blowScene() {
      final l1 = c.level.mode == 'single_click_all';
      return [
        if (c.selectedFood != null)
          Positioned.fromRect(
            rect: G4Layout.foodCardRect,
            child: GameAssetImage(
              ref: c.selectedFood!.cut,
              width: G4Layout.foodCardRect.width,
              height: G4Layout.foodCardRect.height,
            ),
          ),
        Positioned(
          left: 1000,
          top: 420,
          child: SizedBox(
            key: const ValueKey('g4-blow-progress'),
            width: 400,
            height: 400,
            child: Stack(
              fit: StackFit.expand,
              children: [
                GameAssetImage(
                  ref: c.config.progress.ringTrack,
                  width: 400,
                  height: 400,
                ),
                ClipPath(
                  clipper: _ArcClipper(c.blowProgress),
                  child: GameAssetImage(
                    ref: c.config.progress.ringFill,
                    width: 400,
                    height: 400,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (l1)
          Positioned.fill(
            child: GestureDetector(
              key: const ValueKey('g4-blow-area'),
              behavior: HitTestBehavior.opaque,
              onTap: c.singleTapStep,
            ),
          )
        else
          Positioned(
            left: 1000,
            top: 420,
            width: 400,
            height: 400,
            child: Listener(
              key: const ValueKey('g4-blow-area'),
              behavior: HitTestBehavior.opaque,
              onPointerDown: (_) => c.startBlowHold(),
              onPointerUp: (_) => c.stopBlowHold(),
              onPointerCancel: (_) => c.stopBlowHold(),
              child: const SizedBox.expand(),
            ),
          ),
      ];
    }

    List<Widget> _feedScene() {
      final l1 = c.level.mode == 'single_click_all';
      final food = c.selectedFood;
      final photo = food?.photo ?? '';
      final topLeft = G4Layout.foodCardRect.topLeft + _feedDragDelta;
      Widget item = GestureDetector(
        key: const ValueKey('g4-feed-item'),
        onPanStart: l1
            ? null
            : (_) {
                setState(() {
                  _feedReboundFrom = null;
                });
              },
        onPanUpdate: l1
            ? null
            : (d) => setState(() => _feedDragDelta += d.delta),
        onPanEnd: l1
            ? null
            : (_) {
                final center = G4Layout.foodCardRect.center + _feedDragDelta;
                final delta = _feedDragDelta;
                final before = c.reboundToken;
                setState(() {
                  _feedDragDelta = Offset.zero;
                });
                c.endFeedDrop(center);
                if (c.reboundToken != before) {
                  setState(() => _feedReboundFrom = delta);
                }
              },
        child: GameAssetImage(
          ref: photo,
          width: 360,
          height: 360,
        ),
      );
      if (_feedReboundFrom != null) {
        item = TweenAnimationBuilder<Offset>(
          key: ValueKey('feed-rebound-${c.reboundToken}'),
          tween: Tween(begin: _feedReboundFrom, end: Offset.zero),
          duration: const Duration(milliseconds: 300),
          onEnd: () {
            if (mounted) setState(() => _feedReboundFrom = null);
          },
          builder: (_, delta, child) =>
              Transform.translate(offset: delta, child: child),
          child: item,
        );
      }
      return [
        Positioned(left: topLeft.dx, top: topLeft.dy, child: item),
        if (l1)
          Positioned.fill(
            child: GestureDetector(
              key: const ValueKey('g4-feed-area'),
              behavior: HitTestBehavior.opaque,
              onTap: c.singleTapStep,
            ),
          ),
      ];
    }
  }

  class _Shake extends StatelessWidget {
    const _Shake({required this.token, required this.child});

    final int token;
    final Widget child;

    @override
    Widget build(BuildContext context) {
      if (token <= 0) return child;
      return TweenAnimationBuilder<double>(
        key: ValueKey('g4-shake-$token'),
        tween: Tween(begin: 0.0, end: 1.0),
        duration: const Duration(milliseconds: 400),
        builder: (_, t, c) => Transform.translate(
          offset: Offset(16 * math.sin(t * 4 * math.pi), 0),
          child: c,
        ),
        child: child,
      );
    }
  }

  class _DashedLinePainter extends CustomPainter {
    _DashedLinePainter({
      required this.y,
      required this.left,
      required this.right,
    });

    final double y;
    final double left;
    final double right;

    @override
    void paint(Canvas canvas, Size size) {
      final paint = Paint()
        ..color = const Color(0xFFFF6F00)
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round;
      const dash = 18.0;
      const gap = 12.0;
      var x = left;
      while (x < right) {
        final end = math.min(x + dash, right);
        canvas.drawLine(Offset(x, y), Offset(end, y), paint);
        x += dash + gap;
      }
    }

    @override
    bool shouldRepaint(covariant _DashedLinePainter oldDelegate) =>
        oldDelegate.y != y || oldDelegate.left != left || oldDelegate.right != right;
  }

  class _ArcClipper extends CustomClipper<Path> {
    _ArcClipper(this.progress);

    final double progress;

    @override
    Path getClip(Size size) {
      if (progress <= 0) return Path();
      if (progress >= 1) return Path()..addRect(Offset.zero & size);
      final center = Offset(size.width / 2, size.height / 2);
      final radius = math.max(size.width, size.height);
      return Path()
        ..moveTo(center.dx, center.dy)
        ..arcTo(
          Rect.fromCircle(center: center, radius: radius),
          -math.pi / 2,
          2 * math.pi * progress,
          false,
        )
        ..close();
    }

    @override
    bool shouldReclip(covariant _ArcClipper oldClipper) =>
        oldClipper.progress != progress;
  }
  ```

- [ ] **步骤 3：编写 `g4_controller_test.dart` 与 `g4_screen_test.dart`**

  创建 `test/games/g4_controller_test.dart`：

  ```dart
  import 'dart:math';

  import 'package:flutter_test/flutter_test.dart';

  import 'package:ai4asd/features/games/core/config/g4_config.dart';
  import 'package:ai4asd/features/games/core/data/game_event.dart';
  import 'package:ai4asd/features/games/core/data/game_progress.dart';
  import 'package:ai4asd/features/games/g4/g4_controller.dart';

  import '../support/game_test_support.dart';

  Future<G4Controller> _make(
    GameTestEnv env, {
    String levelId = 'L1',
    void Function()? onFinished,
  }) async {
    final config = await env.loadConfig('g4') as G4Config;
    final level = config.levelById(levelId);
    return G4Controller(
      config: config,
      level: level,
      initialProgress: GameProgress(levelId: level.id),
      scheduler: env.scheduler,
      audio: env.audio,
      dataStore: env.dataStore,
      progressStore: env.progressStore,
      settings: env.settings,
      random: Random(3),
      onRoundFinished: onFinished ?? () {},
    );
  }

  void _performCut(G4Controller c, {required int inBand, required int total}) {
    final center = G4Layout.foodCardRect.center;
    final x0 = center.dx - G4Layout.cutLineHalfLength;
    final x1 = center.dx + G4Layout.cutLineHalfLength;
    final points = <Offset>[];
    for (var i = 0; i < inBand; i++) {
      final t = inBand == 1 ? 0.5 : i / (inBand - 1);
      points.add(Offset(x0 + (x1 - x0) * t, center.dy));
    }
    for (var i = 0; i < total - inBand; i++) {
      points.add(Offset(x1, center.dy + (i.isEven ? 80 : 0)));
    }
    c.beginCutDrag(points.first);
    for (var i = 1; i < points.length; i++) {
      c.updateCutDrag(points[i]);
    }
    c.endCutDrag();
  }

  void _toCut(GameTestEnv env, G4Controller c) {
    c.startTrial();
    c.selectFood(c.config.foods.first.id);
    env.scheduler.advance(const Duration(milliseconds: 400));
    expect(c.step, G4Step.cut);
  }

  void _toCook(GameTestEnv env, G4Controller c) {
    _toCut(env, c);
    _performCut(c, inBand: 80, total: 100);
    expect(c.step, G4Step.cook);
  }

  void _toBlow(GameTestEnv env, G4Controller c) {
    _toCook(env, c);
    c.endPotDrop(G4Layout.stoveRect.center);
    env.scheduler.advance(const Duration(seconds: 3));
    expect(c.step, G4Step.blow);
  }

  void _toFeed(GameTestEnv env, G4Controller c) {
    _toBlow(env, c);
    c.startBlowHold();
    env.scheduler.advance(const Duration(milliseconds: 1500));
    expect(c.step, G4Step.feed);
  }

  void main() {
    test('L1 五步全单击，事件 5 条并推进 L2', () async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      var finished = 0;
      final c = await _make(env, levelId: 'L1', onFinished: () => finished++);
      addTearDown(c.dispose);
      c.startTrial();
      expect(c.step, G4Step.select);
      c.selectFood('fish');
      expect(c.step, G4Step.select);
      env.scheduler.advance(const Duration(milliseconds: 400));
      expect(c.step, G4Step.cut);
      c.singleTapStep();
      expect(c.step, G4Step.cook);
      c.singleTapStep();
      expect(c.step, G4Step.blow);
      c.singleTapStep();
      expect(c.step, G4Step.feed);
      c.singleTapStep();
      expect(c.step, G4Step.done);
      expect(finished, 1);
      final events = env.todayEvents;
      expect(events.length, 5);
      expect(events.map((e) => e.stimulus).toList(),
          ['select', 'cut', 'cook', 'blow', 'feed']);
      expect(events.map((e) => e.trial).toList(), [1, 2, 3, 4, 5]);
      expect(events.every((e) => e.result == GameResult.independent), isTrue);
      expect(events.every((e) => e.prompt == 0), isTrue);
      final progress =
          await env.progressStore.load('g4', defaultLevelId: 'L1');
      expect(progress.levelId, 'L2');
    });

    test('L2 切线：79% 带内失败、80% 带内成功且行程达标', () async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      final c = await _make(env, levelId: 'L2');
      addTearDown(c.dispose);
      _toCut(env, c);
      _performCut(c, inBand: 79, total: 100);
      expect(c.step, G4Step.cut);
      expect(env.todayEvents.length, 1); // 只有 select 事件
      _performCut(c, inBand: 80, total: 100);
      expect(c.step, G4Step.cook);
      expect(env.todayEvents.length, 2);
      expect(env.todayEvents.last.stimulus, 'cut');
    });

    test('L2 拖锅：外扩 20% 外回弹不算错；命中后 boilSeconds 进度条完成', () async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      final c = await _make(env, levelId: 'L2');
      addTearDown(c.dispose);
      _toCook(env, c);
      c.endPotDrop(const Offset(100, 100));
      expect(c.reboundToken, 1);
      expect(c.step, G4Step.cook);
      expect(c.cooking, isFalse);

      c.endPotDrop(G4Layout.stoveRect.center);
      expect(c.cooking, isTrue);
      env.scheduler.advance(const Duration(milliseconds: 1500));
      expect(c.boilProgress, closeTo(0.5, 0.001));
      env.scheduler.advance(const Duration(milliseconds: 1500));
      expect(c.step, G4Step.blow);
      expect(env.todayEvents.map((e) => e.stimulus).toList(),
          ['select', 'cut', 'cook']);
    });

    test('L2 吹气：长按 1500ms 填满；松手 0.5 倍回落不清零，再按继续', () async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      final c = await _make(env, levelId: 'L2');
      addTearDown(c.dispose);
      _toBlow(env, c);
      c.startBlowHold();
      env.scheduler.advance(const Duration(milliseconds: 750));
      expect(c.blowProgress, closeTo(0.5, 0.01));
      c.stopBlowHold();
      env.scheduler.advance(const Duration(milliseconds: 500));
      expect(c.blowProgress, closeTo(0.3333, 0.01));
      expect(c.blowProgress, greaterThan(0));
      c.startBlowHold();
      env.scheduler.advance(const Duration(milliseconds: 1000));
      expect(c.step, G4Step.feed);
      expect(env.todayEvents.map((e) => e.stimulus).toList(),
          ['select', 'cut', 'cook', 'blow']);
    });

    test('L2 喂食：嘴部区域外回弹；命中完成流程并推进 L3', () async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      var finished = 0;
      final c = await _make(env, levelId: 'L2', onFinished: () => finished++);
      addTearDown(c.dispose);
      _toFeed(env, c);
      c.endFeedDrop(const Offset(100, 100));
      expect(c.reboundToken, 1);
      expect(c.step, G4Step.feed);
      c.endFeedDrop(G4Layout.huihuiMouthRect().center);
      expect(c.step, G4Step.done);
      expect(finished, 1);
      expect(c.feedCelebrating, isTrue);
      final events = env.todayEvents;
      expect(events.length, 5);
      expect(events.map((e) => e.stimulus).toList(),
          ['select', 'cut', 'cook', 'blow', 'feed']);
      final progress =
          await env.progressStore.load('g4', defaultLevelId: 'L1');
      expect(progress.levelId, 'L3');
      expect(env.audio.sfxLog, containsAll(['sfx_chomp.wav', 'sfx_purr.wav', 'sfx_heart.wav']));
    });

    test('L3 步骤 1 听指令选：错点仅晃动且 result/prompt 标记 prompted/1', () async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      final c = await _make(env, levelId: 'L3');
      addTearDown(c.dispose);
      c.startTrial();
      expect(c.step1CueVisible, isTrue);
      final targetId = c.targetFoodId!;
      final wrong = c.config.foods.firstWhere((f) => f.id != targetId);
      c.selectFood(wrong.id);
      expect(c.step, G4Step.select);
      expect(c.step1WrongOccurred, isTrue);
      expect(c.wobbleTargetToken, 1);
      expect(env.todayEvents, isEmpty);
      c.tapHuihui();
      expect(c.step1HintToken, 1);
      expect(c.step1WrongOccurred, isTrue);
      c.selectFood(targetId);
      expect(c.step1WrongOccurred, isTrue);
      env.scheduler.advance(const Duration(milliseconds: 400));
      expect(c.step, G4Step.cut);
      _performCut(c, inBand: 80, total: 100);
      c.endPotDrop(G4Layout.stoveRect.center);
      env.scheduler.advance(const Duration(seconds: 3));
      c.startBlowHold();
      env.scheduler.advance(const Duration(milliseconds: 1500));
      c.endFeedDrop(G4Layout.huihuiMouthRect().center);
      final events = env.todayEvents;
      expect(events.length, 5);
      expect(events.first.trial, 1);
      expect(events.first.result, GameResult.prompted);
      expect(events.first.prompt, 1);
      expect(events.skip(1).every((e) => e.result == GameResult.independent), isTrue);
      expect(events.skip(1).every((e) => e.prompt == 0), isTrue);
    });

    test('L4 flowChart half_then_off：步骤 1–2 显示，步骤 3 起隐藏；step1Cue=false',
        () async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      final c = await _make(env, levelId: 'L4');
      addTearDown(c.dispose);
      c.startTrial();
      expect(c.step1CueVisible, isFalse);
      expect(c.showFlowChart, isTrue);
      c.selectFood('fish');
      env.scheduler.advance(const Duration(milliseconds: 400));
      expect(c.step, G4Step.cut);
      expect(c.showFlowChart, isTrue);
      _performCut(c, inBand: 80, total: 100);
      expect(c.step, G4Step.cook);
      expect(c.showFlowChart, isFalse);
      c.endPotDrop(G4Layout.stoveRect.center);
      env.scheduler.advance(const Duration(seconds: 3));
      c.startBlowHold();
      env.scheduler.advance(const Duration(milliseconds: 1500));
      c.endFeedDrop(G4Layout.huihuiMouthRect().center);
      expect(env.todayEvents.length, 5);
    });
  }
  ```

  创建 `test/games/g4_screen_test.dart`：

  ```dart
  import 'dart:math';

  import 'package:flutter_riverpod/flutter_riverpod.dart';
  import 'package:flutter_test/flutter_test.dart';
  import 'package:material_ui/material_ui.dart';

  import 'package:ai4asd/features/games/core/config/g4_config.dart';
  import 'package:ai4asd/features/games/core/data/game_progress.dart';
  import 'package:ai4asd/features/games/core/games_providers.dart';
  import 'package:ai4asd/features/games/core/lifecycle/game_lifecycle.dart';
  import 'package:ai4asd/features/games/core/stage/game_stage.dart';
  import 'package:ai4asd/features/games/g4/g4_controller.dart';
  import 'package:ai4asd/features/games/g4/g4_screen.dart';

  import '../support/game_test_support.dart';

  void main() {
    testWidgets('g4 屏幕 L1：五步单击走通并写 5 条事件', (tester) async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      final config = await env.loadConfig('g4') as G4Config;
      final controller = G4Controller(
        config: config,
        level: config.levelById('L1'),
        initialProgress: const GameProgress(levelId: 'L1'),
        scheduler: env.scheduler,
        audio: env.audio,
        dataStore: env.dataStore,
        progressStore: env.progressStore,
        settings: env.settings,
        random: Random(3),
        onRoundFinished: () {},
      );
      addTearDown(controller.dispose);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          gameAssetResolverProvider.overrideWithValue(env.resolver),
        ],
        child: MaterialApp(
          home: GameStage(
            child: G4Screen(
              controller: controller,
              phase: GamePhase.trial,
            ),
          ),
        ),
      ));
      controller.startTrial();
      await tester.pump();
      expect(find.byKey(const ValueKey('g4-flow-1')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('g4-food-fish')));
      await tester.pump();
      env.scheduler.advance(const Duration(milliseconds: 400));
      await tester.pump();
      expect(controller.step, G4Step.cut);
      await tester.tap(find.byKey(const ValueKey('g4-cut-area')));
      await tester.pump();
      expect(controller.step, G4Step.cook);
      await tester.tap(find.byKey(const ValueKey('g4-cook-area')));
      await tester.pump();
      expect(controller.step, G4Step.blow);
      await tester.tap(find.byKey(const ValueKey('g4-blow-area')));
      await tester.pump();
      expect(controller.step, G4Step.feed);
      await tester.tap(find.byKey(const ValueKey('g4-feed-area')));
      await tester.pump();
      expect(controller.step, G4Step.done);
      expect(env.todayEvents.length, 5);
      await tester.pumpWidget(const SizedBox());
    });
  }
  ```

- [ ] **步骤 4：运行测试**

  运行：
  ```powershell
  $env:Path = "E:\flutter\bin;$env:Path"; flutter test test/games/g4_controller_test.dart test/games/g4_screen_test.dart
  ```
  预期：全部 PASS。

- [ ] **步骤 5：Commit**

  ```powershell
  git add lib/features/games/g4 test/games/g4_controller_test.dart test/games/g4_screen_test.dart
  git commit -m "feat(games): g4 照顾灰灰五步流程与特殊关卡" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
  ```

---

### 任务 12：g5 灰灰音乐会

**文件：**
- 创建：`lib/features/games/g5/g5_controller.dart`
- 创建：`lib/features/games/g5/g5_screen.dart`
- 测试：`test/games/g5_controller_test.dart`、`g5_screen_test.dart`

- [ ] **步骤 1：创建 `g5_controller.dart`**

  ```dart
  import 'dart:async';
  import 'dart:math';

  import 'package:material_ui/material_ui.dart';

  import '../core/audio/game_audio.dart';
  import '../core/config/g5_config.dart';
  import '../core/config/game_settings.dart';
  import '../core/data/game_data_store.dart';
  import '../core/data/game_event.dart';
  import '../core/data/game_progress.dart';
  import '../core/data/game_progress_store.dart';
  import '../core/lifecycle/game_scheduler.dart';

  enum G5State {
    idle,
    a1,
    a2,
    a3,
    a4,
    a3Timeout,
    bPlaying,
    bPaused,
    bReplay,
    done,
  }

  /// g5 灰灰音乐会：A 模式（L1–L2 动物叫声+家长确认）与
  /// B 模式（L3–L5 儿歌填词按 charTimingsMs 暂停）。
  class G5Controller extends ChangeNotifier {
    G5Controller({
      required this.config,
      required this.level,
      required this.initialProgress,
      required this.scheduler,
      required this.audio,
      required this.dataStore,
      required this.progressStore,
      required this.settings,
      required this.onRoundFinished,
      Random? random,
    }) : random = random ?? Random();

    final G5Config config;
    final G5LevelConfig level;
    final GameProgress initialProgress;
    final GameScheduler scheduler;
    final GameAudio audio;
    final GameDataStore dataStore;
    final GameProgressStore progressStore;
    final GameSettings settings;
    final VoidCallback onRoundFinished;
    final Random random;

    G5State _state = G5State.idle;
    List<G5Animal> _activeAnimals = const [];
    final Set<String> _completedAnimalIds = {};
    G5Animal? _currentAnimal;
    int _aTrialNumber = 0;
    DateTime? _a2StartAt;
    int _callFrameIndex = 0;
    bool _showPraiseHint = false;
    int _a4DurationMs = 0;
    G5Song? _song;
    int _lineIndex = 0;
    List<int> _pausePositions = const [];
    int _currentPauseIndex = 0;
    int _gapIndex = 0;
    int _bTrialNumber = 0;
    int _highlightedChars = 0;
    DateTime? _pauseStartedAt;
    int _notesBurstToken = 0;
    bool _disposed = false;
    int _generation = 0;
    GameTimer? _timer;
    GameTimer? _timeoutTimer;
    GameTimer? _frameTicker;
    GameTimer? _highlightTimer;
    GameTimer? _a2FallbackTimer;
    final List<GameEvent> _roundEvents = [];
    final List<GameTimer> _demoTimers = [];
    bool _demoActive = false;
    String? _demoAnimalId;
    bool _demoPraisePulse = false;
    int _demoLineIndex = 0;
    bool _demoHintPulse = false;
    bool _demoCallFrame = false;

    bool get isAMode => level.mode == 'A';
    G5State get state => _state;
    List<G5Animal> get activeAnimals => _activeAnimals;
    Set<String> get completedAnimalIds => _completedAnimalIds;
    G5Animal? get currentAnimal => _currentAnimal;
    int get callFrameIndex => _callFrameIndex;
    bool get showPraiseHint => _showPraiseHint;
    bool get showCallFrame =>
        _callFrameIndex == 1 && (_state == G5State.a2 || _state == G5State.a4);
    G5Song? get song => _song;
    int get lineIndex => _lineIndex;
    List<int> get pausePositions => _pausePositions;
    int get currentPauseIndex => _currentPauseIndex;
    int get gapIndex => _gapIndex;
    int get bTrialNumber => _bTrialNumber;
    int get highlightedChars => _highlightedChars;
    int get notesBurstToken => _notesBurstToken;
    bool get praiseEnabled =>
        isAMode ? _state == G5State.a3 : _state == G5State.bPaused;
    bool get demoActive => _demoActive;
    String? get demoAnimalId => _demoAnimalId;
    bool get demoPraisePulse => _demoPraisePulse;
    int get demoLineIndex => _demoLineIndex;
    bool get demoHintPulse => _demoHintPulse;
    bool get demoCallFrame => _demoCallFrame;

    G5SongLine? get currentLine {
      final s = _song;
      if (s == null || _lineIndex < 0 || _lineIndex >= s.lines.length) {
        return null;
      }
      return s.lines[_lineIndex];
    }

    List<G5Animal> get _modeAnimals {
      final enabled = config.animals.where((a) => a.enabled).toList();
      return enabled.isEmpty ? List<G5Animal>.from(config.animals) : enabled;
    }

    void _log(String message) => unawaited(dataStore.logError(message));

    void startTrial() {
      _roundEvents.clear();
      _generation++;
      if (isAMode) {
        _startAMode();
      } else {
        _startBMode();
      }
    }

    // ---------- A 模式 ----------

    void _startAMode() {
      final enabled = config.animals.where((a) => a.enabled).toList();
      if (enabled.isEmpty) {
        _activeAnimals = List<G5Animal>.from(config.animals);
        if (config.animals.isNotEmpty) {
          _log('g5 所有动物 enabled=false，回退显示全部动物');
        }
      } else {
        _activeAnimals = enabled;
      }
      _completedAnimalIds.clear();
      _aTrialNumber = 0;
      _currentAnimal = null;
      _showPraiseHint = false;
      if (_activeAnimals.isEmpty) {
        _log('g5 无可用动物');
        _state = G5State.done;
        notifyListeners();
        _finishRound();
        return;
      }
      _state = G5State.a1;
      notifyListeners();
    }

    void tapAnimal(String id) {
      if (!isAMode || _state != G5State.a1) return;
      G5Animal? animal;
      for (final item in _activeAnimals) {
        if (item.id == id && !_completedAnimalIds.contains(id)) {
          animal = item;
          break;
        }
      }
      if (animal == null) return;
      _currentAnimal = animal;
      _generation++;
      final generation = _generation;
      _a2StartAt = scheduler.now();
      _state = G5State.a2;
      _callFrameIndex = 0;
      _showPraiseHint = false;
      notifyListeners();
      _startFrameTicker(generation);
      _playCallSound(animal, generation);
    }

    void _startFrameTicker(int generation) {
      _frameTicker?.cancel();
      _frameTicker = scheduler.schedule(const Duration(milliseconds: 250), () {
        if (_disposed || generation != _generation) return;
        if (_state != G5State.a2 && _state != G5State.a4) return;
        _callFrameIndex = 1 - _callFrameIndex;
        notifyListeners();
        _startFrameTicker(generation);
      });
    }

    void _playCallSound(G5Animal animal, int generation) {
      void done() {
        if (_disposed || generation != _generation || _state != G5State.a2) {
          return;
        }
        _enterA3(generation);
      }

      if (!settings.animalSoundsEnabled || animal.callSound.isEmpty) {
        _a2FallbackTimer?.cancel();
        _a2FallbackTimer = scheduler.schedule(
          const Duration(milliseconds: 1200),
          done,
        );
        return;
      }
      final started = scheduler.now();
      unawaited(
        audio.playVoice(animal.callSound, queue: false, interrupt: true).then((_) {
          if (_disposed ||
              generation != _generation ||
              _state != G5State.a2) {
            return;
          }
          final elapsed = scheduler.now().difference(started);
          if (elapsed < const Duration(milliseconds: 50)) {
            _a2FallbackTimer?.cancel();
            _a2FallbackTimer = scheduler.schedule(
              const Duration(milliseconds: 1200),
              done,
            );
          } else {
            done();
          }
        }),
      );
    }

    void _enterA3(int generation) {
      if (_disposed || generation != _generation) return;
      _a2FallbackTimer?.cancel();
      _state = G5State.a3;
      _showPraiseHint = false;
      notifyListeners();
      _timer?.cancel();
      _timer = scheduler.schedule(Duration(seconds: level.wait), () {
        if (_disposed || generation != _generation || _state != G5State.a3) {
          return;
        }
        _showPraiseHint = true;
        notifyListeners();
      });
      _timeoutTimer?.cancel();
      _timeoutTimer =
          scheduler.schedule(Duration(seconds: config.timeoutSeconds), () {
        if (_disposed || generation != _generation || _state != G5State.a3) {
          return;
        }
        _onA3Timeout();
      });
    }

    void _onA3Timeout() {
      _generation++;
      final generation = _generation;
      _timer?.cancel();
      _timeoutTimer?.cancel();
      final animal = _currentAnimal;
      if (animal == null || _a2StartAt == null) return;
      final now = scheduler.now();
      final duration = now.difference(_a2StartAt!).inMilliseconds;
      _state = G5State.a3Timeout;
      _showPraiseHint = false;
      notifyListeners();
      unawaited(audio.playSfx('sfx_ding.wav'));
      _timer = scheduler.schedule(const Duration(seconds: 1), () {
        if (_disposed ||
            generation != _generation ||
            _state != G5State.a3Timeout) {
          return;
        }
        _recordA(
          animal,
          result: GameResult.incorrect,
          vocal: false,
          durationMs: duration,
        );
        _completeAnimal(animal);
      });
    }

    void confirmYes() {
      if (isAMode) {
        _confirmA();
      } else {
        _confirmB();
      }
    }

    void _confirmA() {
      if (_state != G5State.a3) return;
      _generation++;
      final generation = _generation;
      _timer?.cancel();
      _timeoutTimer?.cancel();
      final animal = _currentAnimal;
      if (animal == null || _a2StartAt == null) return;
      final now = scheduler.now();
      final duration = now.difference(_a2StartAt!).inMilliseconds;
      _state = G5State.a4;
      _showPraiseHint = false;
      _a4DurationMs = duration < 0 ? 0 : duration;
      notifyListeners();
      unawaited(audio.playSfx(config.praiseSfx));
      unawaited(audio.playVoice(config.yesVoice, queue: true));
      if (settings.animalSoundsEnabled && animal.callSound.isNotEmpty) {
        unawaited(audio.playVoice(animal.callSound, queue: true));
      }
      _startFrameTicker(generation);
      _timer = scheduler.schedule(const Duration(seconds: 2), () {
        if (_disposed || generation != _generation || _state != G5State.a4) {
          return;
        }
        _recordA(
          animal,
          result: GameResult.independent,
          vocal: true,
          durationMs: _a4DurationMs,
        );
        _completeAnimal(animal);
      });
    }

    void _recordA(
      G5Animal animal, {
      required GameResult result,
      required bool vocal,
      required int durationMs,
    }) {
      _aTrialNumber++;
      final event = GameEvent(
        ts: formatGameTimestamp(scheduler.now()),
        game: 'g5',
        level: level.id,
        trial: _aTrialNumber,
        stimulus: animal.id,
        result: result,
        prompt: 0,
        vocal: vocal,
        vocalNote: '',
        durationMs: durationMs < 0 ? 0 : durationMs,
        giver: '',
        note: '',
      );
      _roundEvents.add(event);
      unawaited(dataStore.appendEvent(event));
    }

    void _completeAnimal(G5Animal animal) {
      _frameTicker?.cancel();
      _completedAnimalIds.add(animal.id);
      _currentAnimal = null;
      _showPraiseHint = false;
      final remaining =
          _activeAnimals.any((a) => !_completedAnimalIds.contains(a.id));
      if (remaining) {
        _state = G5State.a1;
        notifyListeners();
      } else {
        _state = G5State.done;
        notifyListeners();
        _finishRound();
      }
    }

    // ---------- B 模式 ----------

    void _startBMode() {
      _song = config.songs.isEmpty ? null : config.songs.first;
      if (_song == null || _song.lines.isEmpty) {
        _log('g5 B 模式无可用儿歌');
        _state = G5State.done;
        notifyListeners();
        _finishRound();
        return;
      }
      _lineIndex = 0;
      _bTrialNumber = 0;
      _highlightedChars = 0;
      _beginLine();
    }

    List<int> _computePausePositions(G5SongLine line) {
      final gapPerLine = level.gapPerLine;
      if (gapPerLine <= 0) return const [];
      final raw = config.gapPositionsFor(gapPerLine);
      final length = line.text.length;
      final positions =
          raw.where((p) => p > 0 && p < length).toSet().toList()..sort();
      return positions;
    }

    void _beginLine() {
      final line = _song!.lines[_lineIndex];
      _pausePositions = _computePausePositions(line);
      _currentPauseIndex = 0;
      _gapIndex = 0;
      _highlightedChars = 0;
      _playLineFrom(0, pauseCursor: 0);
    }

    List<int> _timingsForLine(G5SongLine line) {
      final n = line.text.length;
      final timings = line.charTimingsMs;
      if (timings.length == n + 1 && timings.isNotEmpty) {
        var valid = timings.first == 0;
        for (var i = 1; i < timings.length && valid; i++) {
          if (timings[i] <= timings[i - 1]) valid = false;
        }
        if (valid) return timings;
      }
      _log('g5 句「${line.text}」charTimingsMs 非法，按字数比例估算');
      return [for (var i = 0; i <= n; i++) i * 300];
    }

    int _charsForMs(List<int> timings, int ms) {
      var count = 0;
      for (var i = 1; i < timings.length; i++) {
        if (timings[i] <= ms) {
          count = i;
        } else {
          break;
        }
      }
      return count;
    }

    void _playLineFrom(int startMs, {required int pauseCursor}) {
      final song = _song;
      if (song == null) return;
      final line = song.lines[_lineIndex];
      final timings = _timingsForLine(line);
      final nextPauseIndex =
          pauseCursor < _pausePositions.length ? pauseCursor : -1;
      final endMs =
          nextPauseIndex >= 0 ? timings[_pausePositions[nextPauseIndex]] : null;
      _generation++;
      final generation = _generation;
      _gapIndex = nextPauseIndex + 1;
      _state = G5State.bPlaying;
      _highlightedChars = _charsForMs(timings, startMs);
      _timeoutTimer?.cancel();
      _timeoutTimer = null;
      notifyListeners();
      _startBHighlightTicker(generation, timings, startMs, endMs);
      unawaited(
        audio
            .playVoiceSegment(line.audio, startMs: startMs, endMs: endMs)
            .then((_) {
          if (_disposed || generation != _generation) return;
          _stopBHighlightTicker();
          if (nextPauseIndex >= 0) {
            _enterBPaused(nextPauseIndex);
          } else {
            _finishLine();
          }
        }),
      );
    }

    void _startBHighlightTicker(
      int generation,
      List<int> timings,
      int startMs,
      int? endMs,
    ) {
      _highlightTimer?.cancel();
      var elapsed = 0;
      void tick() {
        if (_disposed ||
            generation != _generation ||
            _state != G5State.bPlaying) {
          return;
        }
        elapsed += 50;
        var ms = startMs + elapsed;
        if (endMs != null && ms > endMs) ms = endMs;
        final chars = _charsForMs(timings, ms);
        if (chars != _highlightedChars) {
          _highlightedChars = chars;
          notifyListeners();
        }
        if (endMs == null || startMs + elapsed < endMs) {
          _highlightTimer =
              scheduler.schedule(const Duration(milliseconds: 50), tick);
        }
      }

      _highlightTimer =
          scheduler.schedule(const Duration(milliseconds: 50), tick);
    }

    void _stopBHighlightTicker() {
      _highlightTimer?.cancel();
      _highlightTimer = null;
    }

    void _enterBPaused(int pauseIndex) {
      _generation++;
      final generation = _generation;
      _state = G5State.bPaused;
      _currentPauseIndex = pauseIndex;
      _gapIndex = pauseIndex + 1;
      _highlightedChars = _pausePositions[pauseIndex];
      _pauseStartedAt = scheduler.now();
      notifyListeners();
      _timeoutTimer?.cancel();
      _timeoutTimer =
          scheduler.schedule(Duration(seconds: config.timeoutSeconds), () {
        if (_disposed ||
            generation != _generation ||
            _state != G5State.bPaused) {
          return;
        }
        _onBTimeout();
      });
    }

    void _confirmB() {
      if (_state != G5State.bPaused) return;
      _timeoutTimer?.cancel();
      _timeoutTimer = null;
      final now = scheduler.now();
      final duration = _pauseStartedAt == null
          ? 0
          : now.difference(_pauseStartedAt!).inMilliseconds;
      _recordB(
        result: GameResult.independent,
        vocal: true,
        prompt: 0,
        durationMs: duration,
      );
      unawaited(audio.playSfx(config.praiseSfx));
      _notesBurstToken++;
      final finishedPause = _currentPauseIndex;
      final timings = _timingsForLine(_song!.lines[_lineIndex]);
      final pauseMs = _pausePositions[finishedPause];
      _playLineFrom(pauseMs, pauseCursor: finishedPause + 1);
    }

    void _onBTimeout() {
      _timeoutTimer?.cancel();
      _timeoutTimer = null;
      final now = scheduler.now();
      final duration = _pauseStartedAt == null
          ? 0
          : now.difference(_pauseStartedAt!).inMilliseconds;
      _recordB(
        result: GameResult.prompted,
        vocal: false,
        prompt: 1,
        durationMs: duration,
      );
      _generation++;
      final generation = _generation;
      _state = G5State.bReplay;
      _stopBHighlightTicker();
      notifyListeners();
      final line = _song!.lines[_lineIndex];
      unawaited(
        audio
            .playVoiceSegment(
              line.audio,
              startMs: 0,
              endMs: null,
              playbackRate: 0.8,
            )
            .then((_) {
          if (_disposed ||
              generation != _generation ||
              _state != G5State.bReplay) {
            return;
          }
          _finishLine();
        }),
      );
    }

    void _finishLine() {
      _stopBHighlightTicker();
      _timeoutTimer?.cancel();
      _timeoutTimer = null;
      final song = _song!;
      final line = song.lines[_lineIndex];
      _highlightedChars = line.text.length;
      if (_lineIndex + 1 < song.lines.length) {
        _lineIndex++;
        _beginLine();
      } else {
        _generation++;
        _state = G5State.done;
        notifyListeners();
        _finishRound();
      }
    }

    void _recordB({
      required GameResult result,
      required bool vocal,
      required int prompt,
      required int durationMs,
    }) {
      _bTrialNumber++;
      final song = _song;
      if (song == null) return;
      final stimulus = '${song.songId}:L${_lineIndex + 1}:G$_gapIndex';
      final event = GameEvent(
        ts: formatGameTimestamp(scheduler.now()),
        game: 'g5',
        level: level.id,
        trial: _bTrialNumber,
        stimulus: stimulus,
        result: result,
        prompt: prompt,
        vocal: vocal,
        vocalNote: '',
        durationMs: durationMs < 0 ? 0 : durationMs,
        giver: '',
        note: '',
      );
      _roundEvents.add(event);
      unawaited(dataStore.appendEvent(event));
    }

    void _finishRound() {
      final updated = settleRoundProgress(
        levelIds: config.levelIds,
        current: GameProgress(
          levelId: level.id,
          streak: initialProgress.streak,
        ),
        roundCompleted: true,
      );
      unawaited(progressStore.save('g5', updated));
      onRoundFinished();
    }

    void tapHuihui() {
      // g5 无每题语音，点击忽略。
    }

    void startDemo(VoidCallback onDone) {
      cancelDemo();
      _demoActive = true;
      if (isAMode) {
        final animals = _modeAnimals;
        _demoAnimalId = animals.isEmpty ? null : animals.first.id;
        _demoPraisePulse = true;
        _demoCallFrame = false;
        if (settings.demoVoiceEnabled &&
            settings.animalSoundsEnabled &&
            animals.isNotEmpty &&
            animals.first.callSound.isNotEmpty) {
          unawaited(audio.playVoice(
            animals.first.callSound,
            queue: false,
            interrupt: true,
          ));
        }
        _demoTimers.add(scheduler.schedule(const Duration(milliseconds: 500), () {
          if (!_demoActive) return;
          _demoCallFrame = true;
          notifyListeners();
        }));
        _demoTimers.add(
            scheduler.schedule(const Duration(milliseconds: 1100), () {
          if (!_demoActive) return;
          _demoCallFrame = false;
          notifyListeners();
        }));
      } else {
        _demoLineIndex = 0;
        _demoHintPulse = true;
      }
      notifyListeners();
      _demoTimers.add(scheduler.schedule(const Duration(seconds: 5), () {
        if (!_demoActive) return;
        cancelDemo();
        onDone();
      }));
    }

    void cancelDemo() {
      for (final timer in _demoTimers) {
        timer.cancel();
      }
      _demoTimers.clear();
      if (!_demoActive) return;
      _demoActive = false;
      _demoAnimalId = null;
      _demoPraisePulse = false;
      _demoHintPulse = false;
      _demoCallFrame = false;
      if (!_disposed) notifyListeners();
    }

    @override
    void dispose() {
      _disposed = true;
      _timer?.cancel();
      _timeoutTimer?.cancel();
      _frameTicker?.cancel();
      _highlightTimer?.cancel();
      _a2FallbackTimer?.cancel();
      for (final timer in _demoTimers) {
        timer.cancel();
      }
      _demoTimers.clear();
      super.dispose();
    }
  }
  ```

- [ ] **步骤 2：创建 `g5_screen.dart`**

  ```dart
  import 'dart:math';

  import 'package:material_ui/material_ui.dart';

  import '../core/assets/game_asset_image.dart';
  import '../core/assets/huihui_player.dart';
  import '../core/audio/game_audio.dart';
  import '../core/config/g5_config.dart';
  import '../core/config/game_settings.dart';
  import '../core/data/game_data_store.dart';
  import '../core/data/game_progress.dart';
  import '../core/data/game_progress_store.dart';
  import '../core/lifecycle/game_lifecycle.dart';
  import '../core/lifecycle/game_scheduler.dart';
  import '../core/widgets/game_celebration.dart';
  import '../core/widgets/game_praise_button.dart';
  import 'g5_controller.dart';

  class G5Runtime implements GameRuntime {
    G5Runtime({
      required G5Config config,
      required G5LevelConfig level,
      required GameProgress initialProgress,
      required GameScheduler scheduler,
      required GameAudio audio,
      required GameDataStore dataStore,
      required GameProgressStore progressStore,
      required GameSettings settings,
      required Random random,
      required VoidCallback onRoundFinished,
    }) : controller = G5Controller(
            config: config,
            level: level,
            initialProgress: initialProgress,
            scheduler: scheduler,
            audio: audio,
            dataStore: dataStore,
            progressStore: progressStore,
            settings: settings,
            random: random,
            onRoundFinished: onRoundFinished,
          );

    final G5Controller controller;

    @override
    Widget buildScene(BuildContext context, GamePhase phase) =>
        G5Screen(controller: controller, phase: phase);

    @override
    void startDemo(VoidCallback onDone) => controller.startDemo(onDone);

    @override
    void cancelDemo() => controller.cancelDemo();

    @override
    void startTrial() => controller.startTrial();

    @override
    void dispose() => controller.dispose();
  }

  class G5Screen extends StatefulWidget {
    const G5Screen({
      super.key,
      required this.controller,
      required this.phase,
    });

    final G5Controller controller;
    final GamePhase phase;

    @override
    State<G5Screen> createState() => _G5ScreenState();
  }

  class _G5ScreenState extends State<G5Screen> {
    int _lastBurst = 0;
    bool _showBurst = false;
    GameTimer? _burstTimer;

    G5Controller get c => widget.controller;

    @override
    void initState() {
      super.initState();
      c.addListener(_onChanged);
    }

    void _onChanged() {
      if (c.notesBurstToken != _lastBurst) {
        _lastBurst = c.notesBurstToken;
        _showBurst = true;
        _burstTimer?.cancel();
        _burstTimer = c.scheduler.schedule(
          const Duration(milliseconds: 800),
          () {
            if (mounted) setState(() => _showBurst = false);
          },
        );
      }
      if (mounted) setState(() {});
    }

    @override
    void dispose() {
      c.removeListener(_onChanged);
      _burstTimer?.cancel();
      super.dispose();
    }

    @override
    Widget build(BuildContext context) {
      final demo = widget.phase == GamePhase.demo && c.demoActive;
      final showPraise =
          c.praiseEnabled || (demo && c.isAMode && c.demoPraisePulse);
      return Stack(
        children: [
          Positioned.fill(
            child: GameAssetImage(
              ref: c.config.bg,
              width: 1920,
              height: 1200,
              fit: BoxFit.cover,
            ),
          ),
          if (c.isAMode) ..._buildA(demo) else ..._buildB(demo),
          Positioned(
            left: 40,
            top: 860,
            child: GestureDetector(
              key: const ValueKey('g5-huihui'),
              onTap: c.tapHuihui,
              child: HuihuiPlayer(
                animId: c.state == G5State.a3Timeout ||
                        c.state == G5State.bReplay
                    ? 'encourage'
                    : (c.state == G5State.a4 ? 'happy' : 'idle'),
                size: 280,
              ),
            ),
          ),
          if (_showBurst)
            const Positioned.fill(child: GameCelebration()),
          if (showPraise)
            Positioned(
              right: 80,
              bottom: 80,
              child: GamePraiseButton(
                key: const ValueKey('g5-praise-button'),
                pulse: demo ? c.demoPraisePulse : c.showPraiseHint,
                onTap: demo ? () {} : c.confirmYes,
              ),
            ),
        ],
      );
    }

    List<Widget> _buildA(bool demo) {
      final animals =
          c.activeAnimals.isEmpty ? c.config.animals : c.activeAnimals;
      if (animals.isEmpty) return const [];
      const size = 400.0;
      final gap = ((1920 - animals.length * size) / (animals.length + 1))
          .clamp(20.0, 120.0);
      final total = animals.length * size + (animals.length - 1) * gap;
      final left = (1920 - total) / 2;
      final currentId = demo
          ? c.demoAnimalId
          : (c.currentAnimal?.id ?? c.demoAnimalId);
      final useDemoAnimal = demo && c.demoAnimalId != null;
      return [
        for (var i = 0; i < animals.length; i++)
          Positioned(
            left: left + i * (size + gap),
            top: 220,
            width: size,
            height: size,
            child: _AnimalCard(
              key: ValueKey('g5-animal-${animals[i].id}'),
              animal: animals[i],
              completed: !demo && c.completedAnimalIds.contains(animals[i].id),
              active: useDemoAnimal
                  ? animals[i].id == c.demoAnimalId
                  : currentId == animals[i].id && c.currentAnimal != null,
              useCallFrame: useDemoAnimal
                  ? animals[i].id == c.demoAnimalId && c.demoCallFrame
                  : !demo && currentId == animals[i].id && c.showCallFrame,
              scale: useDemoAnimal
                  ? (animals[i].id == c.demoAnimalId ? 1.15 : 1.0)
                  : (currentId == animals[i].id &&
                          (c.state == G5State.a2 || c.state == G5State.a4)
                      ? 1.12
                      : 1.0),
              state: c.state,
              onTap: demo ||
                      c.state != G5State.a1 ||
                      c.completedAnimalIds.contains(animals[i].id)
                  ? null
                  : () => c.tapAnimal(animals[i].id),
            ),
          ),
      ];
    }

    List<Widget> _buildB(bool demo) {
      final song = c.config.songs.isEmpty ? null : c.config.songs.first;
      final lines = song?.lines ?? const <G5SongLine>[];
      final line = demo
          ? (lines.isEmpty ? null : lines[c.demoLineIndex % lines.length])
          : c.currentLine;
      final text = line?.text ?? '';
      final highlighted = demo ? text.length : c.highlightedChars;
      final paused = demo || c.state == G5State.bPaused;
      final hint = line?.hint;
      final showHint = hint != null &&
          hint.isNotEmpty &&
          (paused || c.state == G5State.bReplay);
      return [
        Positioned(
          left: 240,
          top: 110,
          right: 240,
          height: 260,
          child: Center(
            child: _LyricsText(
              key: const ValueKey('g5-lyrics'),
              text: text,
              highlighted: highlighted,
              paused: paused,
            ),
          ),
        ),
        if (showHint)
          Positioned(
            left: 760,
            top: 420,
            child: AnimatedScale(
              scale: demo && c.demoHintPulse ? 1.08 : 1.0,
              duration: const Duration(milliseconds: 300),
              child: GameAssetImage(
                key: const ValueKey('g5-hint'),
                ref: hint,
                width: 400,
                height: 400,
              ),
            ),
          ),
      ];
    }
  }

  class _AnimalCard extends StatelessWidget {
    const _AnimalCard({
      super.key,
      required this.animal,
      required this.completed,
      required this.active,
      required this.useCallFrame,
      required this.scale,
      required this.state,
      required this.onTap,
    });

    final G5Animal animal;
    final bool completed;
    final bool active;
    final bool useCallFrame;
    final double scale;
    final G5State state;
    final VoidCallback? onTap;

    @override
    Widget build(BuildContext context) {
      final rotating = active && state == G5State.a3;
      return Opacity(
        opacity: completed ? 0.35 : 1.0,
        child: GestureDetector(
          onTap: completed ? null : onTap,
          child: AnimatedScale(
            scale: scale,
            duration: const Duration(milliseconds: 200),
            child: Transform.rotate(
              angle: rotating ? 0.05 : 0.0,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(32),
                  boxShadow: active
                      ? const [
                          BoxShadow(
                            color: Color(0x88FFC107),
                            blurRadius: 48,
                            spreadRadius: 12,
                          ),
                        ]
                      : const [],
                ),
                child: GameAssetImage(
                  ref: useCallFrame ? animal.callFrame : animal.photo,
                  width: 400,
                  height: 400,
                ),
              ),
            ),
          ),
        ),
      );
    }
  }

  class _LyricsText extends StatelessWidget {
    const _LyricsText({
      super.key,
      required this.text,
      required this.highlighted,
      required this.paused,
    });

    final String text;
    final int highlighted;
    final bool paused;

    @override
    Widget build(BuildContext context) {
      return Text.rich(
        TextSpan(
          children: [
            for (var i = 0; i < text.length; i++)
              TextSpan(
                text: i < highlighted ? text[i] : (paused ? '□' : text[i]),
                style: TextStyle(
                  fontSize: 84,
                  fontWeight: FontWeight.bold,
                  color: i < highlighted
                      ? const Color(0xFFFF6F00)
                      : const Color(0xFF5D4037),
                ),
              ),
          ],
        ),
      );
    }
  }
  ```

- [ ] **步骤 3：编写 `g5_controller_test.dart` 与 `g5_screen_test.dart`**

  创建 `test/games/g5_controller_test.dart`：

  ```dart
  import 'dart:convert';
  import 'dart:io';
  import 'dart:math';

  import 'package:flutter_test/flutter_test.dart';

  import 'package:ai4asd/features/games/core/config/g5_config.dart';
  import 'package:ai4asd/features/games/core/data/game_event.dart';
  import 'package:ai4asd/features/games/core/data/game_progress.dart';
  import 'package:ai4asd/features/games/g5/g5_controller.dart';

  import '../support/game_test_support.dart';

  Future<G5Controller> _make(
    GameTestEnv env, {
    String levelId = 'L1',
    String? overrideText,
    void Function()? onFinished,
  }) async {
    final config =
        await env.loadConfig('g5', overrideText: overrideText) as G5Config;
    final level = config.levelById(levelId);
    return G5Controller(
      config: config,
      level: level,
      initialProgress: GameProgress(levelId: level.id),
      scheduler: env.scheduler,
      audio: env.audio,
      dataStore: env.dataStore,
      progressStore: env.progressStore,
      settings: env.settings,
      random: Random(3),
      onRoundFinished: onFinished ?? () {},
    );
  }

  void main() {
    test('A 模式：点动物→叫声→等待→确认→事件 independent/vocal=true', () async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      final c = await _make(env, levelId: 'L1');
      addTearDown(c.dispose);
      c.startTrial();
      expect(c.state, G5State.a1);
      expect(c.activeAnimals.length, 4);
      c.tapAnimal('cat');
      expect(c.state, G5State.a2);
      expect(c.currentAnimal!.id, 'cat');
      expect(env.audio.voiceLog.last, c.currentAnimal!.callSound);
      env.scheduler.advance(const Duration(milliseconds: 500));
      env.audio.completeNextVoice();
      await flush();
      expect(c.state, G5State.a3);
      env.scheduler.advance(const Duration(seconds: 5));
      expect(c.showPraiseHint, isFalse);
      env.scheduler.advance(const Duration(seconds: 1));
      expect(c.showPraiseHint, isTrue);
      c.confirmYes();
      expect(c.state, G5State.a4);
      expect(env.audio.sfxLog, contains('sfx_correct.wav'));
      expect(env.audio.voiceLog, contains('voice_g5_yes_01.wav'));
      env.scheduler.advance(const Duration(seconds: 2));
      await flush();
      final event = env.todayEvents.single;
      expect(event.game, 'g5');
      expect(event.level, 'L1');
      expect(event.trial, 1);
      expect(event.stimulus, 'cat');
      expect(event.result, GameResult.independent);
      expect(event.prompt, 0);
      expect(event.vocal, isTrue);
      expect(event.durationMs, 6500);
      expect(c.completedAnimalIds, contains('cat'));
      expect(c.state, G5State.a1);
    });

    test('A 模式：完成全部启用动物后进 Reward 回调并推进 L2', () async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      env.audio.autoCompleteVoice = true;
      var finished = 0;
      final c = await _make(env, levelId: 'L1', onFinished: () => finished++);
      addTearDown(c.dispose);
      c.startTrial();
      for (final id in ['cat', 'dog', 'duck', 'sheep']) {
        c.tapAnimal(id);
        await flush();
        env.scheduler.advance(const Duration(milliseconds: 1200));
        await flush();
        expect(c.state, G5State.a3);
        c.confirmYes();
        env.scheduler.advance(const Duration(seconds: 2));
        await flush();
      }
      expect(finished, 1);
      expect(c.state, G5State.done);
      final events = env.todayEvents;
      expect(events.length, 4);
      expect(events.map((e) => e.trial).toList(), [1, 2, 3, 4]);
      expect(events.map((e) => e.stimulus).toList(),
          ['cat', 'dog', 'duck', 'sheep']);
      expect(events.every((e) => e.vocal), isTrue);
      final progress =
          await env.progressStore.load('g5', defaultLevelId: 'L1');
      expect(progress.levelId, 'L2');
    });

    test('A 模式超时兜底：10 秒未确认记 incorrect/vocal=false', () async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      env.audio.autoCompleteVoice = true;
      final c = await _make(env, levelId: 'L1');
      addTearDown(c.dispose);
      c.startTrial();
      c.tapAnimal('dog');
      await flush();
      env.scheduler.advance(const Duration(milliseconds: 1200));
      await flush();
      expect(c.state, G5State.a3);
      env.scheduler.advance(const Duration(seconds: 10));
      expect(c.state, G5State.a3Timeout);
      expect(env.audio.sfxLog, contains('sfx_ding.wav'));
      env.scheduler.advance(const Duration(seconds: 1));
      await flush();
      final event = env.todayEvents.single;
      expect(event.stimulus, 'dog');
      expect(event.result, GameResult.incorrect);
      expect(event.vocal, isFalse);
      expect(event.prompt, 0);
      expect(event.durationMs, 11200);
      expect(c.completedAnimalIds, contains('dog'));
      expect(c.state, G5State.a1);
    });

    test('A 模式全部 enabled=false 回退显示全部并记日志', () async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      final raw =
          jsonDecode(File('assets/games/config/g5.json').readAsStringSync())
              as Map<String, dynamic>;
      for (final animal in (raw['animals'] as List).cast<Map<String, dynamic>>()) {
        animal['enabled'] = false;
      }
      final c = await _make(env, overrideText: jsonEncode(raw));
      addTearDown(c.dispose);
      c.startTrial();
      expect(c.activeAnimals.length, 4);
      expect(c.state, G5State.a1);
      final log = File('${env.gamesDir.path}/game_error.log').readAsStringSync();
      expect(log, contains('enabled=false'));
    });

    test('B 模式 L3：每句 1 个暂停点，确认后继续播完，6 句事件并推进 L4',
        () async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      var finished = 0;
      final c = await _make(env, levelId: 'L3', onFinished: () => finished++);
      addTearDown(c.dispose);
      final song = c.config.songs.first;
      final firstLine = song.lines.first;
      final firstPauseMs = firstLine.charTimingsMs[4];
      c.startTrial();
      expect(c.state, G5State.bPlaying);
      expect(env.audio.segmentLog.first,
          '${firstLine.audio}:0-$firstPauseMs@1.0');
      for (var lineIdx = 0; lineIdx < 6; lineIdx++) {
        final currentLine = song.lines[lineIdx];
        final currentPauseMs = currentLine.charTimingsMs[4];
        env.audio.completeNextSegment();
        await flush();
        expect(c.state, G5State.bPaused);
        expect(c.gapIndex, 1);
        expect(c.highlightedChars, 4);
        expect(c.pausePositions, [4]);
        env.scheduler.advance(const Duration(seconds: 1));
        c.confirmYes();
        expect(c.state, G5State.bPlaying);
        expect(env.audio.segmentLog.last,
            startsWith('${currentLine.audio}:$currentPauseMs-'));
        env.audio.completeNextSegment();
        await flush();
        if (lineIdx < 5) {
          expect(c.state, G5State.bPlaying);
          expect(c.lineIndex, lineIdx + 1);
        }
      }
      expect(finished, 1);
      expect(c.state, G5State.done);
      final events = env.todayEvents;
      expect(events.length, 6);
      expect(events.map((e) => e.trial).toList(), [1, 2, 3, 4, 5, 6]);
      expect(events.map((e) => e.stimulus).toList(), [
        'star:L1:G1',
        'star:L2:G1',
        'star:L3:G1',
        'star:L4:G1',
        'star:L5:G1',
        'star:L6:G1',
      ]);
      expect(events.every((e) => e.result == GameResult.independent), isTrue);
      expect(events.every((e) => e.vocal), isTrue);
      expect(events.every((e) => e.prompt == 0), isTrue);
      expect(events.every((e) => e.durationMs == 1000), isTrue);
      final progress =
          await env.progressStore.load('g5', defaultLevelId: 'L1');
      expect(progress.levelId, 'L4');
    });

    test('B 模式 L4：暂停点 G1/G2；超时整句重播并跳过本句剩余暂停点', () async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      final c = await _make(env, levelId: 'L4');
      addTearDown(c.dispose);
      final song = c.config.songs.first;
      final t2 = song.lines[1].charTimingsMs;
      c.startTrial();
      expect(c.state, G5State.bPlaying);
      env.audio.completeNextSegment();
      await flush();
      expect(c.state, G5State.bPaused);
      expect(c.gapIndex, 1);
      expect(c.pausePositions, [2, 4]);
      env.scheduler.advance(const Duration(seconds: 10));
      expect(c.state, G5State.bReplay);
      expect(env.audio.segmentLog.last,
          '${song.lines[0].audio}:0-end@0.8');
      final event = env.todayEvents.single;
      expect(event.trial, 1);
      expect(event.stimulus, 'star:L1:G1');
      expect(event.result, GameResult.prompted);
      expect(event.vocal, isFalse);
      expect(event.prompt, 1);
      expect(event.durationMs, 10000);

      env.audio.completeNextSegment();
      await flush();
      expect(c.lineIndex, 1);
      expect(c.state, G5State.bPlaying);
      expect(env.audio.segmentLog.last,
          '${song.lines[1].audio}:0-${t2[2]}@1.0');
      env.audio.completeNextSegment();
      await flush();
      expect(c.state, G5State.bPaused);
      expect(c.gapIndex, 1);
      c.confirmYes();
      expect(env.audio.segmentLog.last,
          '${song.lines[1].audio}:${t2[2]}-${t2[4]}@1.0');
      env.audio.completeNextSegment();
      await flush();
      expect(c.state, G5State.bPaused);
      expect(c.gapIndex, 2);
      c.confirmYes();
      expect(env.audio.segmentLog.last,
          '${song.lines[1].audio}:${t2[4]}-end@1.0');
      env.audio.completeNextSegment();
      await flush();
      expect(c.lineIndex, 2);
      expect(env.todayEvents.map((e) => e.stimulus).toList(), [
        'star:L1:G1',
        'star:L2:G1',
        'star:L2:G2',
      ]);
    });

    test('B 模式 charTimingsMs 非法时按字数比例估算并记日志', () async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      final raw =
          jsonDecode(File('assets/games/config/g5.json').readAsStringSync())
              as Map<String, dynamic>;
      final song = (raw['songs'] as List).first as Map<String, dynamic>;
      final lines = song['lines'] as List;
      (lines.first as Map<String, dynamic>)['charTimingsMs'] = [];
      final c = await _make(env, levelId: 'L3', overrideText: jsonEncode(raw));
      addTearDown(c.dispose);
      c.startTrial();
      expect(env.audio.segmentLog.first,
          'g5/songs/star_l01.wav:0-1200@1.0');
      final log = File('${env.gamesDir.path}/game_error.log').readAsStringSync();
      expect(log, contains('charTimingsMs 非法'));
    });
  }
  ```

  创建 `test/games/g5_screen_test.dart`：

  ```dart
  import 'dart:math';

  import 'package:flutter_riverpod/flutter_riverpod.dart';
  import 'package:flutter_test/flutter_test.dart';
  import 'package:material_ui/material_ui.dart';

  import 'package:ai4asd/features/games/core/config/g5_config.dart';
  import 'package:ai4asd/features/games/core/data/game_progress.dart';
  import 'package:ai4asd/features/games/core/games_providers.dart';
  import 'package:ai4asd/features/games/core/lifecycle/game_lifecycle.dart';
  import 'package:ai4asd/features/games/core/stage/game_stage.dart';
  import 'package:ai4asd/features/games/g5/g5_controller.dart';
  import 'package:ai4asd/features/games/g5/g5_screen.dart';

  import '../support/game_test_support.dart';

  void main() {
    testWidgets('g5 屏幕 A 模式：动物卡渲染，点选→确认→记录事件', (tester) async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      env.audio.autoCompleteVoice = true;
      final config = await env.loadConfig('g5') as G5Config;
      final controller = G5Controller(
        config: config,
        level: config.levelById('L1'),
        initialProgress: const GameProgress(levelId: 'L1'),
        scheduler: env.scheduler,
        audio: env.audio,
        dataStore: env.dataStore,
        progressStore: env.progressStore,
        settings: env.settings,
        random: Random(3),
        onRoundFinished: () {},
      );
      addTearDown(controller.dispose);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          gameAssetResolverProvider.overrideWithValue(env.resolver),
        ],
        child: MaterialApp(
          home: GameStage(
            child: G5Screen(
              controller: controller,
              phase: GamePhase.trial,
            ),
          ),
        ),
      ));
      controller.startTrial();
      await tester.pump();
      expect(find.byKey(const ValueKey('g5-animal-cat')), findsOneWidget);
      expect(find.byKey(const ValueKey('g5-animal-sheep')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('g5-animal-cat')));
      await flush();
      env.scheduler.advance(const Duration(milliseconds: 1200));
      await flush();
      await tester.pump();
      expect(controller.state, G5State.a3);
      expect(find.byKey(const ValueKey('g5-praise-button')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('g5-praise-button')));
      await tester.pump();
      expect(controller.state, G5State.a4);
      env.scheduler.advance(const Duration(seconds: 2));
      await flush();
      await tester.pump();
      expect(env.todayEvents.length, 1);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('g5 屏幕 B 模式：歌词/提示图显示，暂停点确认', (tester) async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      final config = await env.loadConfig('g5') as G5Config;
      final controller = G5Controller(
        config: config,
        level: config.levelById('L3'),
        initialProgress: const GameProgress(levelId: 'L3'),
        scheduler: env.scheduler,
        audio: env.audio,
        dataStore: env.dataStore,
        progressStore: env.progressStore,
        settings: env.settings,
        random: Random(3),
        onRoundFinished: () {},
      );
      addTearDown(controller.dispose);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          gameAssetResolverProvider.overrideWithValue(env.resolver),
        ],
        child: MaterialApp(
          home: GameStage(
            child: G5Screen(
              controller: controller,
              phase: GamePhase.trial,
            ),
          ),
        ),
      ));
      controller.startTrial();
      await tester.pump();
      expect(find.byKey(const ValueKey('g5-lyrics')), findsOneWidget);
      env.audio.completeNextSegment();
      await flush();
      await tester.pump();
      expect(controller.state, G5State.bPaused);
      expect(find.byKey(const ValueKey('g5-hint')), findsOneWidget);
      expect(find.byKey(const ValueKey('g5-praise-button')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('g5-praise-button')));
      await tester.pump();
      expect(controller.state, G5State.bPlaying);
      expect(env.todayEvents.length, 1);
      await tester.pumpWidget(const SizedBox());
    });
  }
  ```

- [ ] **步骤 4：运行测试**

  运行：
  ```powershell
  $env:Path = "E:\flutter\bin;$env:Path"; flutter test test/games/g5_controller_test.dart test/games/g5_screen_test.dart
  ```
  预期：全部 PASS。

- [ ] **步骤 5：Commit**

  ```powershell
  git add lib/features/games/g5 test/games/g5_controller_test.dart test/games/g5_screen_test.dart
  git commit -m "feat(games): g5 灰灰音乐会 A/B 双模式与分段暂停" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
  ```

---

### 任务 13：GameShell、游戏路由与集成/容错测试

**文件：**
- 创建：`lib/features/games/core/lifecycle/game_shell_screen.dart`
- 修改：`lib/app/router.dart`（新增 `/games/:gameId`）
- 修改：`test/support/game_test_support.dart`（追加 `pumpGameShell` 助手）
- 测试：`test/games/game_shell_test.dart`、`games_error_handling_test.dart`

- [ ] **步骤 1：创建 `game_shell_screen.dart`**

  ```dart
  import 'dart:async';

  import 'package:material_ui/material_ui.dart';
  import 'package:flutter_riverpod/flutter_riverpod.dart';
  import 'package:go_router/go_router.dart';

  import '../config/g1_config.dart';
  import '../config/g2_config.dart';
  import '../config/g3_config.dart';
  import '../config/g4_config.dart';
  import '../config/g5_config.dart';
  import '../../g1/g1_screen.dart';
  import '../../g2/g2_screen.dart';
  import '../../g3/g3_screen.dart';
  import '../../g4/g4_screen.dart';
  import '../../g5/g5_screen.dart';
  import '../../home/parent_lock.dart';
  import '../stage/game_stage.dart';
  import '../widgets/game_celebration.dart';
  import '../widgets/game_skip_button.dart';
  import '../assets/huihui_player.dart';
  import '../audio/game_audio.dart';
  import '../games_providers.dart';
  import 'game_lifecycle.dart';
  import 'game_scheduler.dart';

  /// 五个游戏的统一壳：加载配置/进度、装配 Runtime 与生命周期、
  /// 阶段覆盖层、家长锁、前后台暂停与系统返回拦截。
  class GameShellScreen extends ConsumerStatefulWidget {
    const GameShellScreen({super.key, required this.gameId});

    final String gameId;

    @override
    ConsumerState<GameShellScreen> createState() => _GameShellScreenState();
  }

  class _GameShellScreenState extends ConsumerState<GameShellScreen>
      with WidgetsBindingObserver {
    static const Set<String> _knownGames = {'g1', 'g2', 'g3', 'g4', 'g5'};

    bool _loading = true;
    bool _invalid = false;
    GameRuntime? _runtime;
    GameLifecycleController? _lifecycle;
    bool _parentOpen = false;
    bool _appPaused = false;
    GameScheduler? _scheduler;
    GameAudio? _audio;

    @override
    void initState() {
      super.initState();
      WidgetsBinding.instance.addObserver(this);
      if (!_knownGames.contains(widget.gameId)) {
        _invalid = true;
        _loading = false;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) context.go('/games');
        });
        return;
      }
      _scheduler = ref.read(gameSchedulerProvider);
      _audio = ref.read(gameAudioProvider);
      unawaited(_bootstrap());
    }

    Future<void> _bootstrap() async {
      try {
        final repo = ref.read(gameConfigRepositoryProvider);
        final progressStore = ref.read(gameProgressStoreProvider);
        final config = await repo.load(widget.gameId);
        final progress = await progressStore.load(
          widget.gameId,
          defaultLevelId: config.levelIds.isNotEmpty
              ? config.levelIds.first
              : 'L1',
        );
        if (!mounted) return;
        final settings = ref.read(gameSettingsProvider);
        final dataStore = ref.read(gameDataStoreProvider);
        final random = ref.read(gameRandomProvider);
        final scheduler = _scheduler!;
        final audio = _audio!;
        late GameRuntime runtime;
        late GameLifecycleController lifecycle;
        late bool hasDemo;
        late bool skipReward;
        late String byeVoice;

        GameLifecycleController buildLifecycle() {
          return GameLifecycleController(
            scheduler: scheduler,
            audio: audio,
            settings: settings,
            hasDemo: hasDemo,
            skipReward: skipReward,
            byeVoice: byeVoice,
            onStartDemo: (done) => runtime.startDemo(done),
            onCancelDemo: () => runtime.cancelDemo(),
            onStartTrial: () => runtime.startTrial(),
            onFinished: () {
              if (mounted) context.go('/games');
            },
          );
        }

        switch (config) {
          case G1Config c:
            final level1 = c.levelById(progress.levelId);
            hasDemo = level.demo;
            skipReward = true;
            byeVoice = 'voice_com_bye.wav';
            lifecycle = buildLifecycle();
            runtime = G1Runtime(
              config: c,
              level: level1,
              initialProgress: progress,
              scheduler: scheduler,
              audio: audio,
              dataStore: dataStore,
              progressStore: progressStore,
              settings: settings,
              random: random,
              onRoundFinished: () => lifecycle.roundFinished(skipReward: true),
            );
            break;
          case G2Config c:
            final level2 = c.levelById(progress.levelId);
            hasDemo = true;
            skipReward = false;
            byeVoice = 'voice_com_bye.wav';
            lifecycle = buildLifecycle();
            runtime = G2Runtime(
              config: c,
              level: level2,
              initialProgress: progress,
              scheduler: scheduler,
              audio: audio,
              dataStore: dataStore,
              progressStore: progressStore,
              settings: settings,
              random: random,
              onRoundFinished: () => lifecycle.roundFinished(),
            );
            break;
          case G3Config c:
            final level3 = c.levelById(progress.levelId);
            hasDemo = true;
            skipReward = false;
            byeVoice = 'voice_com_bye.wav';
            lifecycle = buildLifecycle();
            runtime = G3Runtime(
              config: c,
              level: level3,
              initialProgress: progress,
              scheduler: scheduler,
              audio: audio,
              dataStore: dataStore,
              progressStore: progressStore,
              settings: settings,
              random: random,
              onRoundFinished: () => lifecycle.roundFinished(),
            );
            break;
          case G4Config c:
            final level4 = c.levelById(progress.levelId);
            hasDemo = true;
            skipReward = false;
            byeVoice = c.endVoice.isNotEmpty
                ? c.endVoice
                : 'voice_com_bye.wav';
            lifecycle = buildLifecycle();
            runtime = G4Runtime(
              config: c,
              level: level4,
              initialProgress: progress,
              scheduler: scheduler,
              audio: audio,
              dataStore: dataStore,
              progressStore: progressStore,
              settings: settings,
              random: random,
              onRoundFinished: () => lifecycle.roundFinished(),
            );
            break;
          case G5Config c:
            final level5 = c.levelById(progress.levelId);
            hasDemo = true;
            skipReward = false;
            byeVoice = 'voice_com_bye.wav';
            lifecycle = buildLifecycle();
            runtime = G5Runtime(
              config: c,
              level: level5,
              initialProgress: progress,
              scheduler: scheduler,
              audio: audio,
              dataStore: dataStore,
              progressStore: progressStore,
              settings: settings,
              random: random,
              onRoundFinished: () => lifecycle.roundFinished(),
            );
            break;
          default:
            throw StateError('未知配置类型: ${config.runtimeType}');
        }

        _lifecycle = lifecycle;
        _runtime = runtime;
        if (!mounted) return;
        setState(() => _loading = false);
        lifecycle.start();
      } catch (_) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _invalid = true;
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) context.go('/games');
        });
      }
    }

    @override
    void didChangeAppLifecycleState(AppLifecycleState state) {
      if (_lifecycle == null) return;
      if (state == AppLifecycleState.paused ||
          state == AppLifecycleState.hidden) {
        if (_parentOpen) return;
        _appPaused = true;
        _scheduler?.pause();
        final audio = _audio;
        if (audio != null) unawaited(audio.pauseAll());
      } else if (state == AppLifecycleState.resumed) {
        if (!_appPaused || _parentOpen) return;
        _appPaused = false;
        _scheduler?.resume();
        final audio = _audio;
        if (audio != null) unawaited(audio.resumeAll());
      }
    }

    @override
    void dispose() {
      WidgetsBinding.instance.removeObserver(this);
      _runtime?.dispose();
      _lifecycle?.dispose();
      _scheduler?.resume();
      _audio?.stopAll();
      super.dispose();
    }

    @override
    Widget build(BuildContext context) {
      final lifecycle = _lifecycle;
      final runtime = _runtime;
      if (_invalid || _loading || lifecycle == null || runtime == null) {
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (_, __) {},
          child: const Scaffold(
            backgroundColor: Colors.black,
            body: SizedBox.expand(),
          ),
        );
      }
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (_, __) {},
        child: Scaffold(
          backgroundColor: Colors.black,
          body: GameStage(
            child: ParentLockHost(
              onPanelChanged: (open) => _parentOpen = open,
              onExitHome: () {
                if (mounted) context.go('/');
              },
              child: AnimatedBuilder(
                animation: lifecycle,
                builder: (context, _) {
                  final phase = lifecycle.phase;
                  return Stack(
                    children: [
                      Positioned.fill(
                        child: runtime.buildScene(context, phase),
                      ),
                      if (phase == GamePhase.welcome) const _WelcomeOverlay(),
                      if (phase == GamePhase.demo)
                        Positioned(
                          left: 24,
                          top: 24,
                          child: GameSkipButton(
                            key: const ValueKey('game-skip-button'),
                            onTap: lifecycle.skipDemo,
                          ),
                        ),
                      if (phase == GamePhase.reward) const _RewardOverlay(),
                      if (phase == GamePhase.bye)
                        _ByeOverlay(fading: lifecycle.byeFading),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      );
    }
  }

  class _WelcomeOverlay extends StatelessWidget {
    const _WelcomeOverlay();

    @override
    Widget build(BuildContext context) {
      return const Positioned.fill(
        child: ColoredBox(
          color: Color(0x66000000),
          child: Center(
            child: HuihuiPlayer(
              key: ValueKey('game-welcome'),
              animId: 'walk',
              size: 480,
              afterAnimId: 'idle',
            ),
          ),
        ),
      );
    }
  }

  class _RewardOverlay extends StatelessWidget {
    const _RewardOverlay();

    @override
    Widget build(BuildContext context) {
      return const Positioned.fill(
        child: ColoredBox(
          color: Color(0x88000000),
          child: Stack(
            key: ValueKey('game-reward'),
            children: [
              Positioned.fill(child: GameCelebration()),
              Center(child: HuihuiPlayer(animId: 'dance', size: 520)),
            ],
          ),
        ),
      );
    }
  }

  class _ByeOverlay extends StatelessWidget {
    const _ByeOverlay({required this.fading});

    final bool fading;

    @override
    Widget build(BuildContext context) {
      return Positioned.fill(
        child: Stack(
          key: const ValueKey('game-bye'),
          children: [
            const Positioned.fill(
              child: ColoredBox(color: Color(0x88000000)),
            ),
            const Center(child: HuihuiPlayer(animId: 'sleepy', size: 480)),
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedOpacity(
                  opacity: fading ? 1 : 0,
                  duration: const Duration(milliseconds: 500),
                  child: const ColoredBox(color: Colors.black),
                ),
              ),
            ),
          ],
        ),
      );
    }
  }
  ```

- [ ] **步骤 2：`router.dart` 增加 `/games/:gameId`**

  增加 import：

  ```dart
  import '../features/games/core/lifecycle/game_shell_screen.dart';
  ```

  在 `/games` 路由之后增加：

  ```dart
      GoRoute(
        path: '/games/:gameId',
        builder: (ctx, state) => GameShellScreen(
          gameId: state.pathParameters['gameId'] ?? '',
        ),
      ),
  ```

- [ ] **步骤 3：在 `test/support/game_test_support.dart` 追加 `pumpGameShell` 助手**

  import 区增加：

  ```dart
  import 'package:ai4asd/features/games/core/games_providers.dart';
  import 'package:ai4asd/features/games/core/lifecycle/game_shell_screen.dart';
  import 'package:material_ui/material_ui.dart';
  import 'package:flutter_riverpod/flutter_riverpod.dart';
  import 'package:flutter_test/flutter_test.dart';
  import 'package:go_router/go_router.dart';
  ```

  末尾追加：

  ```dart
  Future<GoRouter> pumpGameShell(
    WidgetTester tester, {
    required String initialLocation,
    required Directory gamesDir,
    required GameScheduler scheduler,
    required GameAudio audio,
    required AssetTextLoader assetLoader,
    Random? random,
    GoRouter? router,
  }) async {
    final appRouter = router ??
        GoRouter(
          initialLocation: initialLocation,
          routes: [
            GoRoute(
              path: '/',
              builder: (_, __) => const Scaffold(body: Text('training-home')),
            ),
            GoRoute(
              path: '/games',
              builder: (_, __) => const Scaffold(body: Text('games-home-stub')),
            ),
            GoRoute(
              path: '/games/:gameId',
              builder: (_, state) => GameShellScreen(
                gameId: state.pathParameters['gameId'] ?? '',
              ),
            ),
          ],
        );
    await tester.pumpWidget(ProviderScope(
      overrides: [
        gameDocumentsDirProvider.overrideWithValue(gamesDir),
        gameConfigRepositoryProvider.overrideWithValue(
          GameConfigRepository(gamesDir: gamesDir, assetLoader: assetLoader),
        ),
        gameSchedulerProvider.overrideWithValue(scheduler),
        gameAudioProvider.overrideWithValue(audio),
        gameRandomProvider.overrideWithValue(random ?? Random(1)),
      ],
      child: MaterialApp.router(routerConfig: appRouter),
    ));
    await tester.pump();
    await flush();
    await tester.pump();
    await flush();
    await tester.pump(const Duration(milliseconds: 50));
    return appRouter;
  }
  ```

- [ ] **步骤 4：编写 `test/games/game_shell_test.dart`**

  ```dart
  import 'dart:io';

  import 'package:flutter_test/flutter_test.dart';
  import 'package:material_ui/material_ui.dart';

  import 'package:ai4asd/features/games/core/lifecycle/game_shell_screen.dart';

  import '../support/game_test_support.dart';

  void main() {
    testWidgets('GameShell g1 完整一轮：Welcome→Trial→S6→Bye→/games 并落盘',
        (tester) async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      env.audio.autoCompleteVoice = true;
      env.audio.autoCompleteSegments = true;
      final router = await pumpGameShell(
        tester,
        initialLocation: '/games/g1',
        gamesDir: env.gamesDir,
        scheduler: env.scheduler,
        audio: env.audio,
        assetLoader: (key) async => File(key).readAsStringSync(),
      );
      // Welcome 3 秒兜底（autoCompleteVoice 立即完成视为缺失）→ g1 L1 demo=false → Trial
      env.scheduler.advance(const Duration(seconds: 3));
      await flush();
      await tester.pump();
      await flush();
      await tester.pump();
      expect(find.byKey(const ValueKey('game-welcome')), findsNothing);

      Finder optionFinder() => find.byWidgetPredicate((w) {
            final key = w.key;
            return key is ValueKey<String> &&
                key.value.startsWith('g1-option-');
          });

      for (var trial = 0; trial < 4; trial++) {
        await flush();
        await tester.pump();
        expect(optionFinder(), findsWidgets, reason: 'trial ${trial + 1}');
        await tester.tap(optionFinder().first);
        await flush();
        await tester.pump();
        expect(find.byKey(const ValueKey('g1-continue')), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('g1-continue')));
        await flush();
        await tester.pump();
        env.scheduler.advance(const Duration(seconds: 10));
        await flush();
        await tester.pump();
      }
      // 最后一题 S6 结束 → g1 直接 Bye；bye 语音缺失 3 秒兜底 + 500ms 渐暗
      expect(find.byKey(const ValueKey('game-bye')), findsOneWidget);
      env.scheduler.advance(const Duration(seconds: 3));
      await tester.pump();
      env.scheduler.advance(const Duration(milliseconds: 500));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('games-home-stub'), findsOneWidget);
      expect(env.todayEvents.length, 4);
      final progress =
          await env.progressStore.load('g1', defaultLevelId: 'L1');
      expect(progress.levelId, 'L2');
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('未知 gameId 回 /games 不显示错误页', (tester) async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      final router = await pumpGameShell(
        tester,
        initialLocation: '/games/unknown',
        gamesDir: env.gamesDir,
        scheduler: env.scheduler,
        audio: env.audio,
        assetLoader: (key) async => File(key).readAsStringSync(),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('games-home-stub'), findsOneWidget);
      expect(router.routerDelegate.currentConfiguration.uri.path, '/games');
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('游戏页系统返回键被拦截', (tester) async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      env.audio.autoCompleteVoice = true;
      final router = await pumpGameShell(
        tester,
        initialLocation: '/games/g1',
        gamesDir: env.gamesDir,
        scheduler: env.scheduler,
        audio: env.audio,
        assetLoader: (key) async => File(key).readAsStringSync(),
      );
      expect(find.byType(GameShellScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(router.routerDelegate.currentConfiguration.uri.path, '/games/g1');
      expect(find.byType(GameShellScreen), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  }
  ```

- [ ] **步骤 5：编写 `test/games/games_error_handling_test.dart`**

  ```dart
  import 'dart:convert';
  import 'dart:io';

  import 'package:flutter_test/flutter_test.dart';
  import 'package:material_ui/material_ui.dart';

  import 'package:ai4asd/features/games/core/audio/audioplayers_game_audio.dart';
  import 'package:ai4asd/features/games/core/widgets/game_placeholder.dart';

  import '../support/game_test_support.dart';

  void main() {
    testWidgets('配置引用缺失图片：显示占位并写 manifest_missing.log',
        (tester) async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      env.audio.autoCompleteVoice = true;
      final raw =
          jsonDecode(File('assets/games/config/g1.json').readAsStringSync())
              as Map<String, dynamic>;
      raw['bg'] = 'g1/bg/not_exist_bg.jpg';
      final cfgDir = Directory('${env.gamesDir.path}/config')
        ..createSync(recursive: true);
      File('${cfgDir.path}/g1.json')
          .writeAsStringSync(jsonEncode(raw));
      await pumpGameShell(
        tester,
        initialLocation: '/games/g1',
        gamesDir: env.gamesDir,
        scheduler: env.scheduler,
        audio: env.audio,
        assetLoader: (key) async => File(key).readAsStringSync(),
      );
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(GamePlaceholder), findsWidgets);
      expect(tester.takeException(), isNull);
      final log = File('${env.gamesDir.path}/manifest_missing.log');
      expect(log.existsSync(), isTrue);
      expect(log.readAsStringSync(), contains('g1/bg/not_exist_bg.jpg'));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('音频全部缺失：流程仍可完成一题并落盘事件', (tester) async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      final backend = FakeGameAudioBackend()..failAll = true;
      final missingAudio = AudioplayersGameAudio(
        resolver: env.resolver,
        scheduler: env.scheduler,
        backend: backend,
      );
      addTearDown(() async => missingAudio.dispose());
      await pumpGameShell(
        tester,
        initialLocation: '/games/g1',
        gamesDir: env.gamesDir,
        scheduler: env.scheduler,
        audio: missingAudio,
        assetLoader: (key) async => File(key).readAsStringSync(),
      );
      env.scheduler.advance(const Duration(seconds: 3));
      await flush();
      await tester.pump();
      await flush();
      await tester.pump();
      final optionFinder = find.byWidgetPredicate((w) {
        final key = w.key;
        return key is ValueKey<String> && key.value.startsWith('g1-option-');
      });
      expect(optionFinder, findsWidgets);
      await tester.tap(optionFinder.first);
      await flush();
      await tester.pump();
      expect(find.byKey(const ValueKey('g1-continue')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('g1-continue')));
      await flush();
      await tester.pump();
      expect(env.todayEvents.length, 1);
      final log = File('${env.gamesDir.path}/manifest_missing.log');
      expect(log.existsSync(), isTrue);
      final content = log.readAsStringSync();
      expect(content, contains('voice_g1_ask_01.wav'));
      expect(content, contains('sfx_reward_jingle.wav'));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('配置损坏：使用内置默认配置进入游戏不白屏', (tester) async {
      final env = GameTestEnv();
      addTearDown(env.dispose);
      env.audio.autoCompleteVoice = true;
      final router = await pumpGameShell(
        tester,
        initialLocation: '/games/g1',
        gamesDir: env.gamesDir,
        scheduler: env.scheduler,
        audio: env.audio,
        assetLoader: (key) async => '{broken json',
      );
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('game-welcome')), findsOneWidget);
      expect(router.routerDelegate.currentConfiguration.uri.path, '/games/g1');
      final log = File('${env.gamesDir.path}/game_error.log');
      expect(log.existsSync(), isTrue);
      expect(log.readAsStringSync(), contains('解析失败'));
      await tester.pumpWidget(const SizedBox());
    });
  }
  ```

- [ ] **步骤 6：运行新测试**

  运行：
  ```powershell
  $env:Path = "E:\flutter\bin;$env:Path"; flutter test test/games/game_shell_test.dart test/games/games_error_handling_test.dart
  ```
  预期：6 个用例全部 PASS。若 g1 完整一轮中 `optionFinder` 因语音/状态微任务时序尚未到 s2，可在循环内等待 `await flush()` 后再断言并检查 `findsWidgets`；不要改用 `pumpAndSettle`。

- [ ] **步骤 7：运行全量测试与 analyze，修复受影响既有测试**

  运行：
  ```powershell
  $env:Path = "E:\flutter\bin;$env:Path"; flutter analyze
  $env:Path = "E:\flutter\bin;$env:Path"; flutter test --concurrency=1
  ```
  预期：analyze `No issues found!`；全量测试通过。若今日计划相关既有 widget 测试因 AppBar 新增按钮失败，只追加/更新必要断言（不改变既有行为）；当前仓库检查未发现断言 AppBar 按钮数量的用例。

- [ ] **步骤 8：Commit**

  ```powershell
  git add lib/features/games/core/lifecycle/game_shell_screen.dart lib/app/router.dart test/support/game_test_support.dart test/games/game_shell_test.dart test/games/games_error_handling_test.dart
  git commit -m "feat(games): 游戏统一壳、路由集成与容错测试" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
  ```

---

### 任务 14：质量门禁与验收

**文件：**
- 修改：必要时修复任务 13 暴露的测试/静态检查问题（仅小修，不改规格行为）

- [ ] **步骤 1：静态检查**

  运行：
  ```powershell
  $env:Path = "E:\flutter\bin;$env:Path"; flutter analyze
  ```
  预期：`No issues found!`

- [ ] **步骤 2：全量测试（默认并发 + 串行）**

  运行：
  ```powershell
  $env:Path = "E:\flutter\bin;$env:Path"; flutter test
  $env:Path = "E:\flutter\bin;$env:Path"; flutter test --concurrency=1
  ```
  预期：两次均全绿；`test/games/` 下全部测试与既有测试都通过。

- [ ] **步骤 3：debug APK 构建与素材入包检查**

  运行：
  ```powershell
  $env:Path = "E:\flutter\bin;$env:Path"; flutter build apk --debug
  ```
  预期：输出 `Built build\app\outputs\flutter-apk\app-debug.apk`（可能伴随中文路径 aapt 非致命日志）。随后检查：
  ```powershell
  Test-Path "build\app\intermediates\flutter\debug\flutter_assets\assets\games\config\g1.json"
  Test-Path "build\app\intermediates\flutter\debug\flutter_assets\assets\games\g5\songs\star_l01.wav"
  Test-Path "build\app\intermediates\flutter\debug\flutter_assets\assets\games\common\huihui\huihui_dance\huihui_dance_0012.png"
  ```
  预期：三条均为 `True`。

- [ ] **步骤 4：对照规格 §8 验收清单自检**

  逐项确认（真机手测项留给设备执行，其余由自动化覆盖）：
  1. 今日计划页「游戏」→ `/games`；Home 五入口固定且可进入；系统返回键在 Home 与游戏页均被 `PopScope` 拦截（`games_home_test`、`game_shell_test`）。
  2. 五游戏各配置关卡控制器逻辑覆盖：g1 L1–L5（`g1_controller_test`）、g2 L1–L5（`g2_prompt_builder_test`/`g2_controller_test`）、g3 L1–L4（`g3_controller_test`）、g4 L1–L4（`g4_controller_test`）、g5 A/B（`g5_controller_test`）。
  3. Welcome→（Demo）→Trial→Reward/Bye、Demo 跳过、Reward 10 秒、Bye 覆盖（`game_lifecycle_test`、`game_shell_test`）。
  4. 零失败表现：所有错误路径仅温和重试/自动继续且无红叉/扣分逻辑。
  5. 家长锁：长按 3000ms 才解锁、松手重置、面板仅两按钮、退出回 `/` 且停音频（`parent_lock_test`、`parent_lock_sheet_test`）。
  6. 事件 12 字段与进度跨重启持久化（`game_data_store_test`、`game_progress_store_test`、`game_shell_test`）。
  7. 容错：缺图占位+日志、缺音静默、配置损坏降级（`games_error_handling_test`、`game_config_test`）。
  8. 自动化三项已由步骤 1–3 验证；真机手测按规格 §8 执行（五游戏各关一轮、家长锁退出、事件落盘与升级、缺素材兜底）。

- [ ] **步骤 5：Commit（如有修复）**

  ```powershell
  git status --porcelain
  ```
  若有小修：
  ```powershell
  git add -A
  git commit -m "fix(games): 收尾质量门禁修复" -m "Co-Authored-By: Claude Code <noreply@anthropic.com>"
  ```
  预期：最终 `git status --porcelain` 无输出，工作区干净。

---

## 完成定义

- 规格 §2.1 全部 11 项交付内容有对应任务实现与测试；
- `flutter analyze` clean；`flutter test`（默认并发与 `--concurrency=1`）全绿；`flutter build apk --debug` 成功且 `assets/games/` 入包；
- 五游戏控制器与 Widget 测试、家长锁/Home/壳/容错测试全部通过；
- `docs/游戏模块/**` 原素材包与指导文档保持未修改（`git status` 无该类文件改动）。

