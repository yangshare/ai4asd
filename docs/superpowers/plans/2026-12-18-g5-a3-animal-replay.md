# g5 A3 动物叫声重听 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [x]`) syntax for tracking.

**Goal:** g5 A 模式 A3 等待期再点当前动物即可重听叫声（声音 + 张嘴帧动画），重置 A3 计时且不改变事件字段。

**Architecture:** 只改 `G5Controller` 状态机（新增重听标志 `_replayingCall` + 抽出 `_scheduleA3Timers` 复用）与 `G5Screen._buildA` 的点击条件，不新增页面/配置/音频接口。

**Tech Stack:** Flutter / Dart，ChangeNotifier 控制器 + Widget 测试（`ManualGameScheduler` / `FakeGameAudio`）。

**Spec:** `docs/superpowers/specs/2026-12-18-g5-a3-animal-replay-design.md`

## Global Constraints

- 仅在 A3 且点 `currentAnimal` 时触发重听；A2 / 其它动物 / 已完成动物仍锁定。
- 重听不改事件任何字段：不新增事件，`duration_ms` 仍从首次点中动物（A2 开始）计到确认或超时（`_a2StartAt` 不被覆盖）。
- 每次重听重置 `mode.wait` 呼吸提示计时与 `timeoutSeconds`（10 秒）超时计时，并清掉 `showPraiseHint`。
- `animalSoundsEnabled == false` 或 `callSound` 为空串：点动物不重听、不重置计时。
- 不改点年糕（`tapHuihui` 仍空实现）、Demo、B 模式、配置、其它游戏。
- 动画帧切换仍为 250ms；叫声 `queue: false, interrupt: true`；兜底 1.2 秒；`playVoice` 立即完成（<50ms）视为资源缺失走兜底。

## Review Focus

- 重听期间连续点同一动物：旧一遍的 `playVoice` future 晚到不能结束新一遍（token 守卫）。
- 重听期间家长点「答对了」：进入 A4，旧重听回调/兜底计时不能干扰 A4 帧动画或状态。
- 重听期间超时（`timeoutSeconds` 配置很小或兜底窗口）：进入 a3Timeout 时重听状态与帧动画被清理，事件只记 1 条。
- 无叫声/关闭叫声：A3 点动物既不播音也不重置计时，原 wait 提示仍按 A2 进入 A3 时刻触发。
- 重听不改变 `duration_ms` 起点：`_a2StartAt` 不被重听覆盖。

---

### Task 1: G5Controller A3 重听

**Files:**
- Modify: `lib/features/games/g5/g5_controller.dart`
- Test: `test/games/g5_controller_test.dart`

**Interfaces:**
- Consumes: 现有 `GameAudio.playVoice(ref, queue: false, interrupt: true)`、`GameScheduler.schedule`、`ManualGameScheduler` / `FakeGameAudio`（`test/support/game_test_support.dart`）。
- Produces: `bool get isReplayingCall`；`void tapAnimal(String id)` 扩展为 A3 点 `currentAnimal?.id` 时触发重听。

- [x] **Step 1: Write the failing tests in `test/games/g5_controller_test.dart`**

```dart
test('A3 点当前动物重听叫声，不改事件且 duration_ms 仍从首次点中起算', () async {
  final env = GameTestEnv();
  addTearDown(env.dispose);
  final c = await _make(env, modeId: 'animals');
  addTearDown(c.dispose);
  c.startTrial();
  c.tapAnimal('cat');
  final callSound = c.currentAnimal!.callSound;
  env.scheduler.advance(const Duration(milliseconds: 500));
  env.audio.completeNextVoice();
  await flush();
  expect(c.state, G5State.a3);
  expect(env.audio.voiceLog, [callSound]);

  env.scheduler.advance(const Duration(seconds: 4));
  c.tapAnimal('cat');
  expect(c.state, G5State.a3);
  expect(c.isReplayingCall, isTrue);
  expect(c.callFrameIndex, 0);
  expect(env.audio.voiceLog, [callSound, callSound]);
  expect(env.todayEvents, isEmpty);

  env.scheduler.advance(const Duration(milliseconds: 250));
  expect(c.callFrameIndex, 1);
  expect(c.showCallFrame, isTrue);
  env.scheduler.advance(const Duration(milliseconds: 250));
  expect(c.callFrameIndex, 0);
  env.scheduler.advance(const Duration(milliseconds: 100));
  env.audio.completeNextVoice();
  await flush();
  expect(c.isReplayingCall, isFalse);
  expect(c.callFrameIndex, 0);
  expect(c.showCallFrame, isFalse);

  c.confirmYes();
  expect(c.state, G5State.a4);
  env.scheduler.advance(const Duration(seconds: 2));
  await flush();
  final event = env.todayEvents.single;
  expect(event.result, GameResult.independent);
  expect(event.durationMs, 5100);
});

test('A3 重听重置呼吸提示与 10 秒超时计时', () async {
  final env = GameTestEnv();
  addTearDown(env.dispose);
  final c = await _make(env, modeId: 'animals');
  addTearDown(c.dispose);
  c.startTrial();
  c.tapAnimal('cat');
  env.scheduler.advance(const Duration(milliseconds: 500));
  env.audio.completeNextVoice();
  await flush();
  expect(c.state, G5State.a3);

  env.scheduler.advance(const Duration(seconds: 4)); // t=4500
  c.tapAnimal('cat');
  env.scheduler.advance(const Duration(milliseconds: 600)); // t=5100
  env.audio.completeNextVoice();
  await flush();
  expect(c.isReplayingCall, isFalse);

  env.scheduler.advance(const Duration(seconds: 5)); // t=10100（距重听 5.6s）
  expect(c.showPraiseHint, isFalse);
  expect(c.state, G5State.a3);
  env.scheduler.advance(const Duration(seconds: 1)); // t=11100（距重听 6.6s）
  expect(c.showPraiseHint, isTrue);
  env.scheduler.advance(const Duration(milliseconds: 3399)); // t=14499
  expect(c.state, G5State.a3);
  env.scheduler.advance(const Duration(milliseconds: 1)); // t=14500（距重听 10s）
  expect(c.state, G5State.a3Timeout);
});

test('A3 点其它动物、A2 期间点动物、已完成动物均不重听', () async {
  final env = GameTestEnv();
  addTearDown(env.dispose);
  env.audio.autoCompleteVoice = true;
  final c = await _make(env, modeId: 'animals');
  addTearDown(c.dispose);
  c.startTrial();
  c.tapAnimal('cat');
  c.tapAnimal('cat');
  c.tapAnimal('dog');
  expect(c.state, G5State.a2);
  expect(env.audio.voiceLog.length, 1);
  await flush();
  env.scheduler.advance(const Duration(milliseconds: 1200));
  await flush();
  expect(c.state, G5State.a3);
  c.tapAnimal('dog');
  expect(c.isReplayingCall, isFalse);
  expect(env.audio.voiceLog.length, 1);
  expect(c.currentAnimal!.id, 'cat');
  c.confirmYes();
  env.scheduler.advance(const Duration(seconds: 2));
  await flush();
  expect(c.state, G5State.a1);
  expect(c.completedAnimalIds, contains('cat'));
  final before = env.audio.voiceLog.length;
  c.tapAnimal('cat');
  expect(c.state, G5State.a1);
  expect(c.isReplayingCall, isFalse);
  expect(env.audio.voiceLog.length, before);
});

test('重听期间再点同一动物：打断上一遍、旧完成不结束新一遍并重新计时', () async {
  final env = GameTestEnv();
  addTearDown(env.dispose);
  final c = await _make(env, modeId: 'animals');
  addTearDown(c.dispose);
  c.startTrial();
  c.tapAnimal('cat');
  env.scheduler.advance(const Duration(milliseconds: 500));
  env.audio.completeNextVoice();
  await flush();
  expect(c.state, G5State.a3);

  env.scheduler.advance(const Duration(seconds: 4)); // t=4500
  c.tapAnimal('cat'); // 第一遍重听
  expect(env.audio.voiceLog.length, 2);
  env.scheduler.advance(const Duration(milliseconds: 300)); // t=4800
  c.tapAnimal('cat'); // 第二遍重听
  expect(env.audio.voiceLog.length, 3);
  expect(c.callFrameIndex, 0);
  env.scheduler.advance(const Duration(milliseconds: 300)); // t=5100
  env.audio.completeNextVoice(); // 第一遍的迟到完成
  await flush();
  expect(c.isReplayingCall, isTrue);
  env.scheduler.advance(const Duration(milliseconds: 300)); // t=5400
  env.audio.completeNextVoice(); // 第二遍完成
  await flush();
  expect(c.isReplayingCall, isFalse);

  env.scheduler.advance(const Duration(milliseconds: 5399)); // t=10799（距第二遍 5.999s）
  expect(c.showPraiseHint, isFalse);
  env.scheduler.advance(const Duration(milliseconds: 1)); // t=10800（距第二遍 6s）
  expect(c.showPraiseHint, isTrue);
});

test('重听期间点答对了正常进 A4；重听期间超时正常走 a3Timeout', () async {
  final env = GameTestEnv();
  addTearDown(env.dispose);
  final c = await _make(env, modeId: 'animals');
  addTearDown(c.dispose);
  c.startTrial();
  c.tapAnimal('cat');
  env.scheduler.advance(const Duration(milliseconds: 500));
  env.audio.completeNextVoice();
  await flush();
  env.scheduler.advance(const Duration(seconds: 4)); // t=4500
  c.tapAnimal('cat');
  env.scheduler.advance(const Duration(milliseconds: 100)); // t=4600
  c.confirmYes();
  expect(c.state, G5State.a4);
  expect(c.isReplayingCall, isFalse);
  env.scheduler.advance(const Duration(seconds: 2));
  await flush();
  expect(env.todayEvents.single.durationMs, 4600);

  final raw =
      jsonDecode(File('assets/games/config/g5.json').readAsStringSync())
          as Map<String, dynamic>;
  raw['timeoutSeconds'] = 1;
  final env2 = GameTestEnv();
  addTearDown(env2.dispose);
  final c2 = await _make(env2, modeId: 'animals', overrideText: jsonEncode(raw));
  addTearDown(c2.dispose);
  c2.startTrial();
  c2.tapAnimal('cat');
  env2.scheduler.advance(const Duration(milliseconds: 500));
  env2.audio.completeNextVoice();
  await flush();
  expect(c2.state, G5State.a3); // t=500
  env2.scheduler.advance(const Duration(milliseconds: 800)); // t=1300
  c2.tapAnimal('cat');
  expect(c2.isReplayingCall, isTrue);
  env2.scheduler.advance(const Duration(milliseconds: 1000)); // t=2300 超时
  expect(c2.state, G5State.a3Timeout);
  expect(c2.isReplayingCall, isFalse);
  expect(c2.showCallFrame, isFalse);
  env2.scheduler.advance(const Duration(seconds: 1));
  await flush();
  final event = env2.todayEvents.single;
  expect(event.result, GameResult.incorrect);
  expect(event.durationMs, 2300);
});

test('关闭动物叫声或 callSound 为空时 A3 点动物不重听也不重置计时', () async {
  final env = GameTestEnv();
  addTearDown(env.dispose);
  final c = await _make(
    env,
    modeId: 'animals',
    settings: const GameSettings(animalSoundsEnabled: false),
  );
  addTearDown(c.dispose);
  c.startTrial();
  c.tapAnimal('cat');
  env.scheduler.advance(const Duration(milliseconds: 1200)); // t=1200 → a3
  expect(c.state, G5State.a3);
  expect(env.audio.voiceLog, isEmpty);
  env.scheduler.advance(const Duration(seconds: 5)); // t=6200
  c.tapAnimal('cat');
  expect(c.isReplayingCall, isFalse);
  expect(env.audio.voiceLog, isEmpty);
  env.scheduler.advance(const Duration(seconds: 1)); // t=7200 = 进入 A3 后 wait=6s
  expect(c.showPraiseHint, isTrue);

  final raw =
      jsonDecode(File('assets/games/config/g5.json').readAsStringSync())
          as Map<String, dynamic>;
  ((raw['animals'] as List).first as Map<String, dynamic>)['callSound'] = '';
  final env2 = GameTestEnv();
  addTearDown(env2.dispose);
  final c2 =
      await _make(env2, modeId: 'animals', overrideText: jsonEncode(raw));
  addTearDown(c2.dispose);
  c2.startTrial();
  c2.tapAnimal('cat');
  env2.scheduler.advance(const Duration(milliseconds: 1200));
  expect(c2.state, G5State.a3);
  c2.tapAnimal('cat');
  expect(c2.isReplayingCall, isFalse);
  expect(env2.audio.voiceLog, isEmpty);
});
```

- [x] **Step 2: Run tests to verify they fail**

Run: `$env:Path = "E:\flutter\bin;$env:Path"; flutter test test/games/g5_controller_test.dart`
Expected: FAIL（`isReplayingCall` 未定义 / A3 点动物无重听）。

- [x] **Step 3: Implement in `lib/features/games/g5/g5_controller.dart`**

- 新增字段：`bool _replayingCall = false;`、`int _replayToken = 0;`、`GameTimer? _replayFallbackTimer;`；getter `bool get isReplayingCall => _replayingCall;`。
- `showCallFrame` 改为 `_callFrameIndex == 1 && (_state == G5State.a2 || _state == G5State.a4 || (_state == G5State.a3 && _replayingCall))`。
- `_startFrameTicker` 的守卫放行 `a3 && _replayingCall`。
- 抽出 `void _scheduleA3Timers(int generation)`：`_showPraiseHint = false`；`_timer` 在 `mode.wait` 后置 `_showPraiseHint = true`；`_timeoutTimer` 在 `config.timeoutSeconds` 后调 `_onA3Timeout()`；回调均校验 `_disposed`、`generation != _generation`、`_state != G5State.a3`。`_enterA3` 调它（并置 `_replayingCall = false`）。
- `tapAnimal(String id)`：`isAMode` 且 `_state == G5State.a3` 时，仅 `id == _currentAnimal?.id` 调 `_replayCall()` 后返回；`_state != G5State.a1` 返回；其余走原逻辑。
- `_replayCall()`：`_currentAnimal` 为空、`!settings.animalSoundsEnabled` 或 `callSound.isEmpty` 直接返回；否则 `_replayToken++`、`_replayingCall = true`、`_callFrameIndex = 0`、`_scheduleA3Timers(_generation)`、`notifyListeners()`、`_startFrameTicker(_generation)`；取消旧 `_replayFallbackTimer` 后重新 schedule 1200ms 调 `_endReplay()`；`audio.playVoice(animal.callSound, queue: false, interrupt: true).then` 中若 `_disposed || token != _replayToken || _state != G5State.a3` 返回，若 `scheduler.now().difference(started) < 50ms` 返回（等兜底），否则 `_endReplay()`。
- `_endReplay()`：取消并清空 `_replayFallbackTimer`；若 `!_replayingCall` 返回；`_replayingCall = false`、`_callFrameIndex = 0`、`_frameTicker?.cancel()`，若仍在 `a3` 则 `notifyListeners()`。
- `_confirmA` / `_onA3Timeout` / `_completeAnimal` / `_startAMode`：置 `_replayingCall = false`、取消 `_replayFallbackTimer`（`_confirmA` 可同时 `_replayToken++`）；`_onA3Timeout` 同时取消 `_frameTicker`。`dispose` 取消 `_replayFallbackTimer`。

- [x] **Step 4: Run controller tests to verify they pass**

Run: `$env:Path = "E:\flutter\bin;$env:Path"; flutter test test/games/g5_controller_test.dart`
Expected: PASS（全部用例）。

- [x] **Step 5: Commit**

```powershell
git add lib/features/games/g5/g5_controller.dart test/games/g5_controller_test.dart
git commit -m "feat(games): g5 A3 再点当前动物可重听叫声"
```

---

### Task 2: G5Screen A3 点击接线

**Files:**
- Modify: `lib/features/games/g5/g5_screen.dart`（`_buildA`，约 173–205 行）
- Test: `test/games/g5_screen_test.dart`

**Interfaces:**
- Consumes: `G5Controller.isReplayingCall`、`G5Controller.currentAnimal`、`G5Controller.tapAnimal`、`G5State.a3`。
- Produces: A3 当前动物卡可点（触发 `tapAnimal`），其它卡仍 `onTap: null`。

- [x] **Step 1: Write the failing widget tests in `test/games/g5_screen_test.dart`**

```dart
testWidgets('g5 屏幕 A 模式：A3 点当前动物触发重听，点其它动物无效', (tester) async {
  final env = GameTestEnv();
  addTearDown(env.dispose);
  final config = await env.loadConfig('g5') as G5Config;
  final controller = G5Controller(
    config: config,
    mode: config.modeById('animals'),
    scheduler: env.scheduler,
    audio: env.audio,
    dataStore: env.dataStore,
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
        child: G5Screen(controller: controller, phase: GamePhase.trial),
      ),
    ),
  ));
  controller.startTrial();
  await tester.pump();
  await tester.tap(find.byKey(const ValueKey('g5-animal-cat')));
  await flush();
  env.scheduler.advance(const Duration(milliseconds: 500));
  env.audio.completeNextVoice();
  await flush();
  await tester.pump();
  expect(controller.state, G5State.a3);
  final cat = controller.currentAnimal!;
  final callsBefore = env.audio.voiceLog.length;

  await tester.tap(find.byKey(const ValueKey('g5-animal-dog')));
  await tester.pump();
  expect(controller.isReplayingCall, isFalse);
  expect(env.audio.voiceLog.length, callsBefore);

  await tester.tap(find.byKey(const ValueKey('g5-animal-cat')));
  await tester.pump();
  expect(controller.isReplayingCall, isTrue);
  expect(env.audio.voiceLog.length, callsBefore + 1);
  expect(env.audio.voiceLog.last, cat.callSound);
  env.scheduler.advance(const Duration(milliseconds: 250));
  await tester.pump();
  expect(controller.showCallFrame, isTrue);
  expect(
    find.byWidgetPredicate(
      (w) => w is GameAssetImage && w.assetRef == cat.callFrame,
    ),
    findsOneWidget,
  );
  env.scheduler.advance(const Duration(milliseconds: 500));
  env.audio.completeNextVoice();
  await flush();
  await tester.pump();
  expect(controller.isReplayingCall, isFalse);
  expect(
    find.byWidgetPredicate(
      (w) => w is GameAssetImage && w.assetRef == cat.callFrame,
    ),
    findsNothing,
  );
  await tester.pumpWidget(const SizedBox());
});

testWidgets('g5 屏幕 A 模式：A2 期间点动物不触发重听', (tester) async {
  final env = GameTestEnv();
  addTearDown(env.dispose);
  final config = await env.loadConfig('g5') as G5Config;
  final controller = G5Controller(
    config: config,
    mode: config.modeById('animals'),
    scheduler: env.scheduler,
    audio: env.audio,
    dataStore: env.dataStore,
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
        child: G5Screen(controller: controller, phase: GamePhase.trial),
      ),
    ),
  ));
  controller.startTrial();
  await tester.pump();
  await tester.tap(find.byKey(const ValueKey('g5-animal-cat')));
  await tester.pump();
  expect(controller.state, G5State.a2);
  await tester.tap(find.byKey(const ValueKey('g5-animal-cat')));
  await tester.pump();
  expect(controller.isReplayingCall, isFalse);
  expect(env.audio.voiceLog.length, 1);
  await tester.pumpWidget(const SizedBox());
});
```

Note: `g5_screen_test.dart` 需要 import `GameAssetImage`：`import 'package:ai4asd/features/games/core/assets/game_asset_image.dart';`（若已有则复用）。

- [x] **Step 2: Run widget tests to verify they fail**

Run: `$env:Path = "E:\flutter\bin;$env:Path"; flutter test test/games/g5_screen_test.dart`
Expected: FAIL（A3 点 cat 不触发重听）。

- [x] **Step 3: Implement `_buildA` onTap in `lib/features/games/g5/g5_screen.dart`**

把当前 `onTap` 条件改为：

```dart
final activeId = c.currentAnimal?.id;
final canReplay =
    c.state == G5State.a3 && activeId == animals[i].id;
...
onTap: demo ||
        c.completedAnimalIds.contains(animals[i].id) ||
        !(c.state == G5State.a1 || canReplay)
    ? null
    : () => c.tapAnimal(animals[i].id),
```

- [x] **Step 4: Run widget tests to verify they pass**

Run: `$env:Path = "E:\flutter\bin;$env:Path"; flutter test test/games/g5_screen_test.dart`
Expected: PASS（全部用例）。

- [x] **Step 5: Commit**

```powershell
git add lib/features/games/g5/g5_screen.dart test/games/g5_screen_test.dart
git commit -m "feat(games): g5 A3 当前动物卡可点重听"
```

---

### Task 3: 规格同步与全量验证

**Files:**
- Modify: `docs/superpowers/specs/2026-12-15-game-module-design.md`（§6.5 A3 行约 474 行；§7.1 g5_controller_test 行约 513 行；§7.2 g5_screen_test 行约 520 行）
- Modify: `docs/superpowers/specs/2026-12-18-g5-a3-animal-replay-design.md`（状态行）
- Modify: `docs/superpowers/plans/2026-12-18-g5-a3-animal-replay.md`（回填复选框）

**Interfaces:**
- Consumes: Task 1/2 的最终实现与测试。

- [x] **Step 1: Update the old spec**

- §6.5 A3 行「进入动作」补：`A3 期间再点当前动物可重听叫声（重播 callSound + 250ms 帧交替，重置 wait 呼吸提示与 timeoutSeconds 超时计时；不记事件、不改 duration_ms）；关闭动物叫声或 callSound 为空时不重听`。
- §7.1 `g5_controller_test.dart` 条目补：`A3 点当前动物重听（帧动画/重置计时/连续点 token 守卫/重听期间确认与超时/关闭叫声或空 callSound 不重听）`。
- §7.2 `g5_screen_test.dart` 条目补：`A3 点当前动物触发重听、点其它动物与 A2 期间不触发`。

- [x] **Step 2: Update the new spec status**

`2026-12-18-g5-a3-animal-replay-design.md` 状态改为 `已实施（2026-12-18）`。

- [x] **Step 3: Run full verification**

Run:
```powershell
$env:Path = "E:\flutter\bin;$env:Path"
flutter analyze
flutter test --concurrency=1
```
Expected: `No issues found!` 且全部测试通过（基线 561 + 新增约 8 个用例）。

- [x] **Step 4: Backfill plan checkboxes and commit**

把本计划所有已完成步骤的 `- [x]` 改为 `- [x]`，然后：

```powershell
git add docs/superpowers/specs/2026-12-15-game-module-design.md docs/superpowers/specs/2026-12-18-g5-a3-animal-replay-design.md docs/superpowers/plans/2026-12-18-g5-a3-animal-replay.md
git commit -m "docs(games): 同步 g5 A3 重听规格与计划"
```
