# g5 A 模式 A3 动物叫声重听设计

- 日期：2026-12-18
- 状态：已实施（2026-12-18）
- 关联：`docs/superpowers/specs/2026-12-15-game-module-design.md` §6.5（g5 灰灰音乐会）

## 1. 背景与目标

**现状**：g5 A 模式（动物叫声）点中动物后，A2 只播一遍该动物 `callSound`；播完进入 A3 等待家长确认（动物恢复常态图并轻微歪头，右下角「答对了」按钮）。A3 期间所有动物卡输入锁定、点年糕无反应（`tapHuihui` 空实现），只有家长点「答对了」进入 A4 后才会在「答对了」语音之后重播一遍叫声，而此时该动物已经算完成；A3 满 `timeoutSeconds`（10 秒）超时记 `incorrect` 并置灰该动物。孩子第一次没听清叫声时没有重听入口。

**目标**：A3 等待期，再点**当前正在等待确认的那只动物**即可重听它的叫声（声音 + 张嘴两帧动画）；不产生新事件、不改变事件字段，并重置 A3 的两个计时，避免孩子正听第二遍就被判超时。

**非目标**：

- 不新增按钮/图标/文字（不依赖识字）。
- 不改点年糕行为（g5 仍忽略）。
- 不改 A2 输入锁定、A4 奖励流程、Demo、B 模式、配置格式与其它游戏。

## 2. 交互规则

1. **可重听时机**：仅 A3，且只能点 `currentAnimal`（当前高亮的那只）。
   - A3 点其它动物、已完成动物、A2 期间点动物：一律忽略（与现状一致）。
2. **重听动作**：立即打断并重播该动物 `callSound`（走 voice 通道，`queue: false, interrupt: true`），同时 250ms 交替 `photo`/`callFrame` 两帧动画（同 A2）；叫声播完（或 1.2 秒兜底 / 资源缺失立即完成）后恢复 `photo` 并停止帧动画。
3. **连续点**：重听期间再次点同一动物，打断上一遍从头再播，并重新开始帧动画与计时。
4. **不改变 trial 结果**：不新增事件、不改 `trial`/`stimulus`/`prompt`/`vocal`；`duration_ms` 仍从第一次点中动物（A2 开始）计到家长确认或超时（遵循原规格 §6「重听不改变事件任何字段，也不单独计数」）。
5. **计时重置**：每次重听把 A3 的 `mode.wait` 呼吸提示计时与 `timeoutSeconds` 超时计时都从此刻重新开始，并清掉已出现的呼吸提示（`showPraiseHint = false`）。即重听后至少再过 `wait` 秒才提示「答对了」、再过 `timeoutSeconds` 秒才超时。
6. **关闭叫声 / 无资源**：`animalSoundsEnabled == false` 或 `callSound` 为空串时，点动物不触发重听，也不重置计时（保持现状）。
7. **重听期间离开 A3**：
   - 家长点「答对了」→ 按现有 A4 流程走：立即打断在途重听叫声，`yesVoice` 以 `interrupt: true` 紧跟 `praiseSfx` 播出，`callSound` 排队在 `yesVoice` 之后；清理重听状态与帧动画。
   - 超时（兜底计时路径）→ 按现有 A3 超时流程走，清理重听状态与帧动画。

## 3. 实现落点

- `lib/features/games/g5/g5_controller.dart`
  - 新增 `bool get isReplayingCall`（内部 `_replayingCall`）、`_replayToken`；统一兜底计时 `_callFallbackTimer` 与 `_playAnimalCall`（A2 与重听共用 1.2 秒兜底 + 播放 + 资源缺失判断）。
  - `tapAnimal(id)`：`a1` 走原逻辑；其余状态若点的是 `currentAnimal` 则交给 `_replayCall()`（内部自检 `_state == a3`）；其余忽略。
  - `_replayCall()`：检查开关与 `callSound` → token++、`_replayingCall = true`、`_callFrameIndex = 0` → 调 `_scheduleA3Timers(generation)` 重置计时 → 启动帧 ticker → 调 `_playAnimalCall` 播 `callSound`；完成回调（token 未变且仍在 a3）与 1.2 秒兜底计时都收尾到 `_endReplay()`。
  - `_cancelReplay()` 统一清理重听状态/代际/兜底计时（`_enterA3`、`_confirmA`、`_onA3Timeout`、`_completeAnimal`、`_startAMode`、`_endReplay` 复用）；`_confirmA` 的 `yesVoice` 带 `interrupt: true` 打断在途重听。
  - `_enterA3` 抽出 `_scheduleA3Timers(generation)` 供进入 A3 与重听复用；`_startFrameTicker` 放行 `a3 && _replayingCall`；`showCallFrame` 增加 `a3 && _replayingCall`。
  - `_confirmA` / `_onA3Timeout` / `_completeAnimal` / `_startAMode` / `dispose`：清理 `_replayingCall`、`_replayFallbackTimer` 与帧 ticker。
- `lib/features/games/g5/g5_screen.dart`
  - `_buildA` 的 `onTap` 条件改为：`a1` 且未完成，或 `a3` 且 `id == currentAnimal.id`；demo 与已完成动物仍锁定。
- 规格同步：`docs/superpowers/specs/2026-12-15-game-module-design.md` §6.5 A3 行补重听说明，§7 测试清单补用例。

## 4. 测试

- `test/games/g5_controller_test.dart`
  - A3 点当前动物重听：`voiceLog` 新增一次 `callSound`、state 仍 `a3`、帧动画 250ms 交替、播完回 `photo`；不产生事件。
  - 重听重置计时：A3 等若干秒后重听，原计时不触发呼吸提示/超时；从重听起重新等 `wait` 秒才提示、重新等 10 秒才超时。
  - 重听不改 `duration_ms`：仍从原 A2 起点计到确认。
  - A3 点其它动物无效、A2 点动物无效、已完成动物无效。
  - 连续点同一动物：打断上一遍并重新计时。
  - `animalSoundsEnabled=false` 或 `callSound` 为空：点动物无效、不重置计时。
  - 重听期间点「答对了」：立即打断重听、`yesVoice` 带 `interrupt: true` 先于复播叫声，正常进 A4 并记 1 条事件；重听兜底期间超时：正常走 `a3Timeout`。
- `test/games/g5_screen_test.dart`
  - A3 点当前动物触发重听（`voiceLog` 增一条、call 帧切换），A3 点其它动物不触发，A2 期间点动物不触发。
